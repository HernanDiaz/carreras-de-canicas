extends Node
## Vídeo de demostración del editor de circuitos: un "dedo" pulsa los botones de verdad
## (Elegir nivel → Crear circuitos → Nuevo circuito → piezas y obstáculos → Probar), un piloto
## automático juega el circuito hasta la meta, y luego se guarda.
##
## Se graba con el Movie Maker de Godot (fotogramas PNG + audio WAV):
##   godot --path . --fixed-fps 30 --write-movie build/demo/f.png res://tools/editor_demo.tscn
## y se une con ffmpeg (ver el final de este archivo).

## Circuito que se construye: [pieza, obstáculo]. Lo que hay entre corchetes vacíos no lleva nada.
const COURSE := [
	["straight", ""], ["straight", "bumper"], ["right", ""], ["down", ""], ["down", ""],
	["straight", "boost"], ["left", ""], ["bridge", ""], ["left", ""], ["ice", ""], ["straight", ""],
]

var _finger: Control
var _finger_pos := Vector2(640, 800)
var _finger_press := 0.0
var _caption: Label
var _band: ColorRect
var _waypoints: Array[Vector3] = []
var _waypoint := 0
var _driving := false


func _ready() -> void:
	GameState.persist = false
	GameState.show_ghost = false
	# Este nodo sobrevive a los cambios de escena: se cuelga de la raíz, como un autoload.
	var root := get_tree().root
	get_parent().remove_child.call_deferred(self)
	root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	await get_tree().process_frame
	_build_overlay()
	GameState.open_screen = "levels"
	get_tree().change_scene_to_file(GameState.MENU_SCENE)
	await _wait(1.6)
	_say("Mira cómo funciona el editor de circuitos")
	await _wait(1.6)
	await _tap(_find_button(get_tree().current_scene, tr("CREATE_LEVELS")))
	await _wait(1.2)
	var editor: Node = get_tree().current_scene
	editor._levels = []
	editor._show_list()
	await _wait(0.8)
	await _tap(editor._new_button)
	await _wait(0.8)
	_say("Añade piezas: encajan solas una detrás de otra")
	for step: Array in COURSE:
		await _tap(editor._piece_buttons[step[0]], 0.25)
		if step[1] != "":
			if step[1] == "bumper":
				_say("Pon obstáculos en la última pieza")
			await _wait(0.3)
			await _tap(editor._obstacle_buttons[step[1]], 0.25)
		await _wait(0.35)
	# Lo que chocaría con otra parte del circuito no se puede poner.
	_say("Si una pieza choca con el circuito, no cabe")
	var added := 0
	for i in 3:
		var before: int = editor._data.pieces.size()
		await _tap(editor._piece_buttons["right"], 0.2)
		added += editor._data.pieces.size() - before
		await _wait(0.5)
	print("demo: curvas aceptadas %d de 3" % added)
	await _wait(1.0)
	for i in added:
		await _tap(editor._undo_button, 0.2)
		await _wait(0.3)
	_say("Gira y acerca la vista")
	await _tap(_find_button(editor._edit_screen, "↻"), 0.2)
	await _wait(1.0)
	await _tap(_find_button(editor._edit_screen, "−"), 0.2)
	await _wait(1.2)
	_say("Pruébalo al momento")
	await _tap(_find_button(editor._edit_screen, tr("TEST_LEVEL")))
	await _wait(0.2)
	_hide_say()
	var game: Node = get_tree().current_scene
	_waypoints = _route(GameState.custom.pieces)
	_waypoint = 0
	while game.state != game.State.PLAYING:
		await get_tree().process_frame
	_driving = true
	while game.state != game.State.ENDED:
		await get_tree().process_frame
		if get_tree().paused and game._overlay != null:
			game._resume()
	_driving = false
	_release()
	print("demo: fin de partida, tiempo %.1f, caídas %d, ganado %s" % [game.elapsed, game._respawns, GameState.editor_draft.data.verified])
	await _wait(2.6)
	_say("¡Superado! Vuelve al editor y guárdalo")
	await _wait(1.6)
	await _tap(_find_button(game._overlay, tr("BACK_TO_EDITOR")))
	await _wait(1.4)
	editor = get_tree().current_scene
	await _tap(_find_button(editor._edit_screen, tr("SAVE")))
	await _wait(1.2)
	await _tap(_find_button(editor._edit_screen, tr("EXIT")))
	await _wait(0.6)
	_say("Tus circuitos quedan en «Mis circuitos»")
	await _wait(3.0)
	get_tree().quit()


func _physics_process(_delta: float) -> void:
	if not _driving:
		return
	var game: Node = get_tree().current_scene
	if game == null or not "marble" in game or game.state != game.State.PLAYING:
		_release()
		return
	var m: RigidBody3D = game.marble
	var target: Vector3 = _waypoints[_waypoint]
	var to := target - m.global_position
	to.y = 0.0
	var last := _waypoint == _waypoints.size() - 1
	var desired: Vector3
	if last:
		desired = to * 2.0
	else:
		desired = to.normalized() * 3.6
		if to.length() < 1.2:
			_waypoint += 1
	var vel := m.linear_velocity
	vel.y = 0.0
	var err := desired - vel
	var cam: Camera3D = game.camera
	var right := cam.global_basis.x
	right.y = 0.0
	var forward := -cam.global_basis.z
	forward.y = 0.0
	_press(clampf(err.dot(right.normalized()) * 1.5, -1, 1), clampf(err.dot(forward.normalized()) * 1.5, -1, 1))


## Puntos de paso: el centro de cada pieza (apartándose de las setas) y la meta.
func _route(pieces: Array) -> Array[Vector3]:
	var plan := CustomLevel.layout(pieces)
	var points: Array[Vector3] = []
	for tile: Dictionary in plan.tiles:
		var p: Vector3 = tile.center
		if tile.o == "bumper":
			p += CustomLevel.DIRS[(tile.dir + 1) % 4] * 1.3
		points.append(p)
	points.append(plan.goal.center)
	return points


func _press(x: float, y: float) -> void:
	_release()
	if x > 0.0:
		Input.action_press("ui_right", x)
	elif x < 0.0:
		Input.action_press("ui_left", -x)
	if y > 0.0:
		Input.action_press("ui_up", y)
	elif y < 0.0:
		Input.action_press("ui_down", -y)


func _release() -> void:
	for action in ["ui_left", "ui_right", "ui_up", "ui_down"]:
		Input.action_release(action)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true).timeout


## El dedo va hasta el botón, lo pulsa (se ve el toque) y el botón hace lo suyo.
func _tap(button: BaseButton, travel := 0.4) -> void:
	if button == null:
		push_error("demo: botón no encontrado")
		return
	var target := button.get_global_rect().get_center()
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(self, "_finger_pos", target, travel).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	_finger_press = 1.0
	var press := create_tween()
	press.tween_property(self, "_finger_press", 0.0, 0.25)
	await _wait(0.08)
	button.pressed.emit()


func _process(_delta: float) -> void:
	if _finger != null:
		_finger.queue_redraw()


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	_band = ColorRect.new()
	_band.color = Color(0.05, 0.02, 0.13, 0.8)
	_band.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_band.offset_left = -520.0
	_band.offset_right = 520.0
	_band.offset_top = 104.0
	_band.offset_bottom = 170.0
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.visible = false
	layer.add_child(_band)
	_caption = UI.label("", 36, Color(1.0, 0.92, 0.5))
	_caption.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_band.add_child(_caption)
	_finger = Control.new()
	_finger.set_anchors_preset(Control.PRESET_FULL_RECT)
	_finger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_finger.draw.connect(func() -> void:
		var r := 26.0 + 10.0 * _finger_press
		_finger.draw_circle(_finger_pos, r, Color(1, 1, 1, 0.35 + 0.3 * _finger_press))
		_finger.draw_arc(_finger_pos, r, 0, TAU, 40, Color(1, 1, 1, 0.9), 3.0, true)
		if _finger_press > 0.0:
			_finger.draw_arc(_finger_pos, r + 30.0 * (1.0 - _finger_press), 0, TAU, 40,
				Color(0.45, 1.0, 0.9, _finger_press), 4.0, true)
	)
	layer.add_child(_finger)


func _say(text: String) -> void:
	_caption.text = text
	_band.visible = true


func _hide_say() -> void:
	_band.visible = false


func _find_button(node: Node, text: String) -> BaseButton:
	if node == null:
		return null
	if node is BaseButton and node.text == text and node.is_visible_in_tree():
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null

# Unir el vídeo (30 fps, con el audio grabado):
#   ffmpeg -framerate 30 -i build/demo/f%08d.png -i build/demo/f.wav -c:v libx264 -pix_fmt yuv420p
#          -crf 20 -c:a aac -shortest demo_editor.mp4
