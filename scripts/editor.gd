extends Node3D
## Editor de circuitos: lista de "Mis circuitos" y editor de piezas.
##
## El circuito se va construyendo pieza a pieza desde la salida (CustomLevel); la meta va sola
## detrás de la última. Se ve en vista isométrica: arrastrar mueve la vista, pellizcar o la
## rueda del ratón acercan, y los botones giran la vista de 90 en 90 grados.

const CAMERA_OFFSET := Vector3(14, 16, 14)
const MIN_ZOOM := 10.0
const MAX_ZOOM := 70.0
const DEFAULT_ZOOM := 26.0
## Iconos de las piezas y obstáculos (claves de traducción).
const PIECE_KEYS := {
	"straight": "PIECE_STRAIGHT", "left": "PIECE_LEFT", "right": "PIECE_RIGHT", "down": "PIECE_DOWN",
	"up": "PIECE_UP", "bridge": "PIECE_BRIDGE", "ice": "PIECE_ICE", "waves": "PIECE_WAVES",
	"valley": "PIECE_VALLEY", "bank_left": "PIECE_BANK_LEFT", "bank_right": "PIECE_BANK_RIGHT",
	"conveyor": "PIECE_CONVEYOR", "crumble": "PIECE_CRUMBLE", "trapdoor": "PIECE_TRAPDOOR",
	"seesaw": "PIECE_SEESAW", "turntable": "PIECE_TURNTABLE", "moving": "PIECE_MOVING",
	"jump": "PIECE_JUMP", "barrels": "PIECE_BARRELS", "loop": "PIECE_LOOP", "spiral": "PIECE_SPIRAL",
	"chute": "PIECE_CHUTE", "funnel": "PIECE_FUNNEL", "catapult": "PIECE_CATAPULT", "tower": "PIECE_TOWER",
}
const OBSTACLE_KEYS := {
	"": "OBS_NONE", "bumper": "OBS_BUMPER", "spinner": "OBS_SPINNER", "chaser": "OBS_CHASER",
	"patroller": "OBS_PATROLLER", "worm": "OBS_WORM", "acid": "OBS_ACID", "piston": "OBS_PISTON",
	"pendulum": "OBS_PENDULUM", "crusher": "OBS_CRUSHER", "wind": "OBS_WIND", "boost": "OBS_BOOST",
}
## Pestañas de la barra de abajo.
const TABS := ["track", "traps", "big", "obstacles"]
const TAB_KEYS := {"track": "TAB_TRACK", "traps": "TAB_TRAPS", "big": "TAB_BIG", "obstacles": "TAB_OBSTACLES"}
const TOOL_WIDTH := 150.0
const BOTTOM_HEIGHT := 186.0

## Circuitos guardados.
var _levels: Array = []
## Circuito que se está editando: {name, pieces, verified, best}.
var _data := {}
## Su posición en _levels (-1 = nuevo, aún sin guardar).
var _index := -1
## Hay cambios sin guardar.
var _dirty := false
var _preview: CustomLevel
var _marker: MeshInstance3D
var _t := 0.0

# Vista
var _angle := 0.0
var _shown_angle := 0.0
var _zoom := DEFAULT_ZOOM
var _focus := Vector3.ZERO
## Al añadir piezas la vista sigue el final del circuito; al arrastrar deja de seguirlo.
var _follow := true
var _touches := {}
var _pinch_distance := 0.0
var _mouse_drag := false

# Interfaz
var _list_screen: Control
var _edit_screen: Control
var _list_box: VBoxContainer
var _empty_label: Label
var _new_button: Button
var _name_edit: LineEdit
var _count_label: Label
var _status_label: Label
var _message: Label
var _message_time := 0.0
var _exit_button: Button
var _exit_armed := 0.0
var _undo_button: Button
var _piece_buttons := {}
var _obstacle_buttons := {}
var _tab_buttons := {}
var _strips := {}
var _scroll: ScrollContainer
var _on_last_label: Label
## Ventana de "¿Añadir el circuito recibido?" (null si no está abierta).
var _import_overlay: Control
## Último texto copiado con Compartir (para las pruebas: en modo headless no hay portapapeles).
var shared_text := ""

@onready var ui_root: Control = $UI/Root
@onready var pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera


func _ready() -> void:
	ui_root.theme = UI.make_theme()
	UI.fit_safe_area(ui_root)
	Audio.play_music("menu")
	_levels = CustomLevel.load_all()
	_list_screen = _build_list()
	_edit_screen = _build_edit()
	ui_root.add_child(_list_screen)
	ui_root.add_child(_edit_screen)
	_message = UI.label("", 30, UI.C_ACCENT)
	_message.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_message.offset_left = -600.0
	_message.offset_right = 600.0
	_message.offset_top = 110.0
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Con fondo propio, para que se lea aunque quede encima de la lista o de la pista.
	var message_box := StyleBoxFlat.new()
	message_box.bg_color = UI.C_PANEL
	message_box.border_color = UI.C_ACCENT
	message_box.set_border_width_all(2)
	message_box.set_corner_radius_all(16)
	message_box.content_margin_left = 20.0
	message_box.content_margin_right = 20.0
	message_box.content_margin_top = 8.0
	message_box.content_margin_bottom = 8.0
	_message.add_theme_stylebox_override("normal", message_box)
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.visible = false
	ui_root.add_child(_message)
	_marker = _make_marker()
	add_child(_marker)

	# Al volver de probar el circuito se sigue editándolo.
	var draft: Dictionary = GameState.editor_draft
	GameState.editor_draft = {}
	if draft.has("data"):
		_open_edit(draft.data, draft.get("index", -1), draft.get("dirty", true))
		if draft.data.get("verified", false):
			_show_message(tr("LEVEL_VERIFIED"))
	else:
		_show_list()
		# Si te acaban de enviar un circuito y has copiado el mensaje, te ofrece añadirlo nada
		# más entrar. En iOS no: leer el portapapeles sin pedirlo saca un aviso del sistema.
		if OS.get_name() != "iOS" and DisplayServer.clipboard_has():
			var clip := DisplayServer.clipboard_get()
			var found := CustomLevel.from_code(clip)
			if found.error == "" and CustomLevel.to_code(found.level) != GameState.offered_code:
				_offer_import(clip, false)
	_shown_angle = _angle
	pivot.position = _focus
	_update_camera(1.0)


func _process(delta: float) -> void:
	_t += delta
	_update_camera(delta)
	_marker.position.y = _marker.get_meta("base_y", 0.0) + 0.25 * sin(_t * 4.0)
	_marker.rotation.y = _t * 1.5
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			_message.visible = false
	if _exit_armed > 0.0:
		_exit_armed -= delta
		if _exit_armed <= 0.0:
			_exit_button.text = tr("EXIT")


func _update_camera(delta: float) -> void:
	var k := 1.0 - exp(-8.0 * delta)
	pivot.position = pivot.position.lerp(_focus, k)
	_shown_angle = lerp_angle(_shown_angle, _angle, k)
	camera.size = lerpf(camera.size, _zoom, k)
	# En el editor la barra de piezas tapa la parte de abajo: lo que se mira sube un poco.
	camera.v_offset = -camera.size * 0.08 if _edit_screen.visible else 0.0
	camera.position = CAMERA_OFFSET.rotated(Vector3.UP, _shown_angle)
	camera.look_at(pivot.global_position, Vector3.UP)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()
		return
	if not _edit_screen.visible and not _list_screen.visible:
		return
	# Pantalla táctil: un dedo mueve la vista, dos dedos acercan o alejan.
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_touches[touch.index] = touch.position
		else:
			_touches.erase(touch.index)
		_pinch_distance = _touch_spread()
		return
	var drag := event as InputEventScreenDrag
	if drag != null:
		_touches[drag.index] = drag.position
		if _touches.size() >= 2:
			var spread := _touch_spread()
			if _pinch_distance > 0.0 and spread > 0.0:
				_set_zoom(_zoom * _pinch_distance / spread)
			_pinch_distance = spread
		else:
			_pan(drag.relative)
		return
	# Ratón (en el móvil los toques también llegan como ratón: esos se ignoran).
	var button := event as InputEventMouseButton
	if button != null and button.device != InputEvent.DEVICE_ID_EMULATION:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			_set_zoom(_zoom / 1.15)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			_set_zoom(_zoom * 1.15)
		elif button.button_index == MOUSE_BUTTON_LEFT:
			_mouse_drag = button.pressed
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _mouse_drag and motion.device != InputEvent.DEVICE_ID_EMULATION:
		_pan(motion.relative)
	var magnify := event as InputEventMagnifyGesture
	if magnify != null and magnify.factor > 0.0:
		_set_zoom(_zoom / magnify.factor)


func _touch_spread() -> float:
	if _touches.size() < 2:
		return 0.0
	var points: Array = _touches.values()
	return (points[0] as Vector2).distance_to(points[1])


## Mueve la vista con el dedo: lo que hay bajo el dedo le sigue.
func _pan(relative: Vector2) -> void:
	var per_pixel := camera.size / maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var right := camera.global_basis.x
	right.y = 0.0
	var forward := -camera.global_basis.z
	forward.y = 0.0
	# El suelo se ve inclinado: un píxel en vertical abarca más terreno que en horizontal.
	var tilt := absf(camera.global_basis.z.y)
	var depth := 1.0 / maxf(sin(acos(tilt)) if tilt < 1.0 else 1.0, 0.3)
	_focus -= right.normalized() * relative.x * per_pixel
	_focus += forward.normalized() * relative.y * per_pixel * depth
	_follow = false


func _set_zoom(value: float) -> void:
	_zoom = clampf(value, MIN_ZOOM, MAX_ZOOM)


func _rotate_view(step: int) -> void:
	_angle += step * PI / 2.0


func _go_back() -> void:
	if _import_overlay != null:
		_close_import()
		_show_list()
	elif _edit_screen.visible:
		_on_exit_pressed()
	else:
		GameState.go_to_menu(GameState.editor_back)


func _show_message(text: String, seconds := 2.5) -> void:
	# En la lista, arriba del todo (más abajo taparía el título); editando, bajo la barra de arriba.
	_message.offset_top = 12.0 if _list_screen.visible else 110.0
	_message.offset_bottom = _message.offset_top
	_message.text = text
	_message.visible = true
	_message_time = seconds


# --- Lista de circuitos ------------------------------------------------------

func _build_list() -> Control:
	var screen := Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	box.add_child(UI.label(tr("MY_LEVELS"), 52, UI.C_ACCENT))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1000, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_list_box)
	_empty_label = UI.label(tr("NO_LEVELS_YET"), 30, UI.C_MUTED)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.custom_minimum_size.x = 900
	box.add_child(_empty_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.add_child(UI.button(tr("BACK"), func() -> void: GameState.go_to_menu(GameState.editor_back), 260.0))
	row.add_child(UI.button(tr("PASTE_CODE"), func() -> void: _offer_import(DisplayServer.clipboard_get(), true), 300.0))
	_new_button = UI.button(tr("NEW_LEVEL"), _new_level, 340.0)
	row.add_child(_new_button)
	box.add_child(row)
	return screen


func _show_list() -> void:
	_edit_screen.visible = false
	_list_screen.visible = true
	_fill_list()
	# Detrás de la lista se ve el último circuito.
	_set_preview(_levels.back() if not _levels.is_empty() else {pieces = []})
	_focus = _middle_of_preview()
	_zoom = DEFAULT_ZOOM
	_new_button.grab_focus.call_deferred()


func _fill_list() -> void:
	for child in _list_box.get_children():
		child.queue_free()
	_empty_label.visible = _levels.is_empty()
	for i in _levels.size():
		var level_data: Dictionary = _levels[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		# Nombre y, debajo, el récord (o si está sin superar, o si te lo han enviado).
		var texts := VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.alignment = BoxContainer.ALIGNMENT_CENTER
		texts.add_theme_constant_override("separation", 0)
		texts.custom_minimum_size.x = 290
		row.add_child(texts)
		var name_label := UI.label(level_data.name, 32)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		texts.add_child(name_label)
		var status := tr("NOT_VERIFIED")
		var status_color := UI.C_MUTED
		if level_data.verified:
			status = tr("RECORD_FMT") % level_data.best
			status_color = UI.C_STAR
		elif level_data.get("received", false):
			status = tr("RECEIVED")
			status_color = UI.C_ACCENT
		var status_label := UI.label(status, 22, status_color)
		status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		status_label.clip_text = true
		status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		texts.add_child(status_label)
		var play := UI.button(tr("MENU_PLAY"), _play_saved.bind(i), 150.0)
		play.custom_minimum_size.y = 72
		play.focus_entered.connect(_preview_saved.bind(i))
		play.mouse_entered.connect(_preview_saved.bind(i))
		row.add_child(play)
		var edit := UI.button(tr("EDIT"), func() -> void: _open_edit(_levels[i].duplicate(true), i, false), 150.0)
		edit.custom_minimum_size.y = 72
		edit.focus_entered.connect(_preview_saved.bind(i))
		row.add_child(edit)
		var share := UI.button(tr("SHARE"), _share_saved.bind(i), 150.0)
		share.custom_minimum_size.y = 72
		share.focus_entered.connect(_preview_saved.bind(i))
		row.add_child(share)
		var delete := UI.confirm_button(tr("DELETE"), tr("DELETE_CONFIRM"), _delete_saved.bind(i), 140.0)
		delete.custom_minimum_size.y = 72
		row.add_child(delete)
		_list_box.add_child(row)


func _preview_saved(index: int) -> void:
	if index < _levels.size() and _preview != null and _preview.data.pieces != _levels[index].pieces:
		_set_preview(_levels[index])
		_focus = _middle_of_preview()


func _play_saved(index: int) -> void:
	var level_data: Dictionary = _levels[index].duplicate(true)
	level_data.index = index
	GameState.editor_draft = {}
	GameState.play_custom(level_data, false)


## Copia al portapapeles un mensaje con el código del circuito, listo para pegarlo en
## cualquier aplicación. Solo los superados: así quien lo recibe sabe que se puede terminar.
func _share_saved(index: int) -> void:
	if index >= _levels.size():
		return
	var level_data: Dictionary = _levels[index]
	if not level_data.verified:
		_show_message(tr("SHARE_NEEDS_VERIFIED"), 4.0)
		return
	var text: String = tr("SHARE_TEXT_FMT") % [level_data.name, tr("GAME_TITLE"), CustomLevel.to_code(level_data)]
	DisplayServer.clipboard_set(text)
	shared_text = text
	_show_message(tr("SHARE_COPIED"), 4.0)


## Si `text` lleva un código de circuito, pregunta si añadirlo a la lista. `explicit` es que lo
## ha pedido el jugador (botón Pegar código): entonces también avisa si no hay código o está mal.
func _offer_import(text: String, explicit: bool) -> void:
	var result := CustomLevel.from_code(text)
	if result.error != "":
		if explicit:
			_show_message(tr({none = "CODE_NONE", newer = "CODE_NEWER", bad = "CODE_BAD"}[result.error]), 4.0)
		return
	var level_data: Dictionary = result.level
	for saved: Dictionary in _levels:
		if saved.name == level_data.name and saved.pieces == level_data.pieces:
			if explicit:
				_show_message(tr("CODE_DUPLICATE") % level_data.name, 4.0)
			return
	if _levels.size() >= CustomLevel.MAX_LEVELS:
		_show_message(tr("MAX_LEVELS_FMT") % CustomLevel.MAX_LEVELS)
		return
	GameState.offered_code = CustomLevel.to_code(level_data)
	_set_preview(level_data)
	_focus = _middle_of_preview()
	_close_import()
	_import_overlay = UI.overlay(tr("CODE_RECEIVED"), tr("CODE_ASK_FMT") % [level_data.name, level_data.pieces.size()], [
		[tr("CODE_ADD"), _add_received.bind(level_data)],
		[tr("NOT_NOW"), func() -> void:
			_close_import()
			_show_list()],
	])
	# Con un nombre largo la pregunta no cabe en una línea: que baje a la siguiente.
	var ask: Label = _import_overlay.get_child(1).get_child(0).get_child(0).get_child(1)
	ask.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ask.custom_minimum_size.x = 900.0
	ui_root.add_child(_import_overlay)


func _add_received(level_data: Dictionary) -> void:
	_close_import()
	var added := level_data.duplicate(true)
	added.received = true
	added.verified = false
	added.best = 0.0
	_levels.append(added)
	CustomLevel.save_all(_levels)
	_show_list()
	_set_preview(added)
	_focus = _middle_of_preview()
	_show_message(tr("CODE_ADDED_FMT") % added.name, 4.0)


func _close_import() -> void:
	if _import_overlay != null:
		_import_overlay.queue_free()
		_import_overlay = null


func _delete_saved(index: int) -> void:
	if index >= _levels.size():
		return
	_levels.remove_at(index)
	CustomLevel.save_all(_levels)
	_show_list()


func _new_level() -> void:
	if _levels.size() >= CustomLevel.MAX_LEVELS:
		_show_message(tr("MAX_LEVELS_FMT") % CustomLevel.MAX_LEVELS)
		return
	_open_edit({name = _free_name(), pieces = [], verified = false, best = 0.0}, -1, true)
	_show_message(tr("EDITOR_HINT"), 4.0)


## "Circuito N" con el primer número que no esté usado.
func _free_name() -> String:
	var names := _levels.map(func(d: Dictionary) -> String: return d.name)
	var n := _levels.size() + 1
	while tr("CUSTOM_NAME_FMT") % n in names:
		n += 1
	return tr("CUSTOM_NAME_FMT") % n


# --- Editor --------------------------------------------------------------------

func _build_edit() -> Control:
	var screen := Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Arriba: nombre, número de piezas y estado; Probar, Guardar y Salir.
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16.0
	top.offset_right = -16.0
	top.offset_top = 12.0
	top.add_theme_constant_override("separation", 12)
	screen.add_child(top)
	_name_edit = LineEdit.new()
	_name_edit.custom_minimum_size = Vector2(300, 72)
	_name_edit.max_length = CustomLevel.MAX_NAME
	_name_edit.placeholder_text = tr("LEVEL_NAME")
	_name_edit.add_theme_font_size_override("font_size", 28)
	_name_edit.text_changed.connect(func(text: String) -> void:
		_data.name = text.strip_edges()
		_dirty = true
	)
	top.add_child(_name_edit)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	_count_label = UI.label("", 24, UI.C_MUTED)
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_child(_count_label)
	_status_label = UI.label("", 24)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_status_label.clip_text = true
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.custom_minimum_size.x = 120
	info.add_child(_status_label)
	for spec in [["TEST_LEVEL", _test_level], ["SAVE", _save_level], ["EXIT", _on_exit_pressed]]:
		var b := UI.button(tr(spec[0]), spec[1], 170.0)
		b.custom_minimum_size.y = 72
		top.add_child(b)
		if spec[0] == "EXIT":
			_exit_button = b

	# A la derecha: girar la vista y acercar/alejar.
	var view := VBoxContainer.new()
	view.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	view.offset_left = -96.0
	view.offset_right = -16.0
	view.offset_top = -170.0
	view.offset_bottom = 120.0
	view.add_theme_constant_override("separation", 10)
	screen.add_child(view)
	for spec in [["↺", _rotate_view.bind(-1)], ["↻", _rotate_view.bind(1)],
			["+", func() -> void: _set_zoom(_zoom / 1.3)], ["−", func() -> void: _set_zoom(_zoom * 1.3)]]:
		var b := UI.button(spec[0], spec[1], 80.0)
		b.custom_minimum_size.y = 64
		b.theme_type_variation = UI.SECONDARY
		b.add_theme_font_size_override("font_size", 34)
		view.add_child(b)

	# Abajo: pestañas (Pista, Trampas, Obstáculos) y una fila de botones que se desliza.
	var bottom := PanelContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 8.0
	bottom.offset_right = -8.0
	bottom.offset_top = -BOTTOM_HEIGHT
	bottom.offset_bottom = -8.0
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(UI.C_PANEL, 0.85)
	flat.set_corner_radius_all(18)
	flat.set_content_margin_all(10)
	bottom.add_theme_stylebox_override("panel", flat)
	screen.add_child(bottom)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	bottom.add_child(rows)
	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 8)
	rows.add_child(tabs_row)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 84
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows.add_child(scroll)
	# Una sola fila dentro del desplazable: en ella solo se ve la tira de la pestaña elegida.
	var holder := HBoxContainer.new()
	scroll.add_child(holder)
	_scroll = scroll
	var group := ButtonGroup.new()
	for tab: String in TABS:
		var tab_button := UI.button(tr(TAB_KEYS[tab]), _show_tab.bind(tab), 180.0)
		tab_button.custom_minimum_size.y = 56
		tab_button.toggle_mode = true
		tab_button.button_group = group
		tab_button.add_theme_font_size_override("font_size", 24)
		tabs_row.add_child(tab_button)
		_tab_buttons[tab] = tab_button
		var strip := HBoxContainer.new()
		strip.add_theme_constant_override("separation", 8)
		strip.visible = false
		holder.add_child(strip)
		_strips[tab] = strip
	for piece: String in CustomLevel.TRACK_PIECES:
		_add_tool(_strips.track, piece, PIECE_KEYS[piece], _add_piece.bind(piece), _piece_buttons)
	for piece: String in CustomLevel.TRAP_PIECES:
		_add_tool(_strips.traps, piece, PIECE_KEYS[piece], _add_piece.bind(piece), _piece_buttons)
	for piece: String in CustomLevel.BIG_PIECES:
		_add_tool(_strips.big, piece, PIECE_KEYS[piece], _add_piece.bind(piece), _piece_buttons)
	for obstacle: String in CustomLevel.OBSTACLES:
		var b := _add_tool(_strips.obstacles, obstacle, OBSTACLE_KEYS[obstacle], _set_obstacle.bind(obstacle), _obstacle_buttons)
		b.toggle_mode = true
	_on_last_label = UI.label(tr("ON_LAST_PIECE"), 22, UI.C_MUTED)
	_on_last_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_on_last_label.clip_text = true
	_on_last_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_on_last_label.custom_minimum_size.x = 60
	tabs_row.add_child(_on_last_label)
	_undo_button = UI.button(tr("UNDO"), _undo, 180.0)
	_undo_button.custom_minimum_size.y = 56
	_undo_button.theme_type_variation = UI.SECONDARY
	tabs_row.add_child(_undo_button)
	_show_tab("track")
	return screen


## Botón de la fila de piezas u obstáculos (al menos TOOL_WIDTH de ancho; si el nombre es largo,
## crece: la fila se desliza). Deja pasar el arrastre a la fila, para poder deslizarla con el dedo.
func _add_tool(strip: HBoxContainer, key: String, text_key: String, on_pressed: Callable, into: Dictionary) -> Button:
	var text := tr(text_key)
	var b := UI.button(text, on_pressed, TOOL_WIDTH)
	b.custom_minimum_size.y = 76
	b.add_theme_font_size_override("font_size", 22)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	strip.add_child(b)
	into[key] = b
	return b


func _show_tab(tab: String) -> void:
	for key: String in _strips:
		_strips[key].visible = key == tab
	for key: String in _tab_buttons:
		_tab_buttons[key].set_pressed_no_signal(key == tab)
	_on_last_label.visible = tab == "obstacles"
	_scroll.scroll_horizontal = 0


func _open_edit(level_data: Dictionary, index: int, dirty: bool) -> void:
	_data = level_data
	_index = index
	_dirty = dirty
	_list_screen.visible = false
	_edit_screen.visible = true
	_name_edit.text = _data.name
	_follow = true
	_zoom = DEFAULT_ZOOM
	_refresh()


func _add_piece(piece: String) -> void:
	var pieces: Array = _data.pieces
	if pieces.size() >= CustomLevel.MAX_PIECES:
		_show_message(tr("MAX_PIECES_FMT") % CustomLevel.MAX_PIECES)
		return
	var trial := pieces.duplicate()
	trial.append({t = piece, o = ""})
	if CustomLevel.layout(trial).clash >= 0:
		_show_message(tr("NO_ROOM"))
		Audio.play("zap")
		return
	pieces.append({t = piece, o = ""})
	Audio.play("beep", -6.0, 1.3)
	_changed()


func _set_obstacle(obstacle: String) -> void:
	var pieces: Array = _data.pieces
	if pieces.is_empty():
		return
	var last: Dictionary = pieces.back()
	if not CustomLevel.allows(last.t, obstacle):
		_show_message(tr("NOT_HERE"))
		_refresh()
		return
	var trial: Array = pieces.duplicate(true)
	trial.back().o = obstacle
	if CustomLevel.layout(trial).clash >= 0:
		_show_message(tr("NO_ROOM"))
		Audio.play("zap")
		_refresh()
		return
	last.o = obstacle
	Audio.play("beep", -6.0, 1.6)
	_changed()


func _undo() -> void:
	var pieces: Array = _data.pieces
	if pieces.is_empty():
		return
	pieces.pop_back()
	_changed()


## Cualquier cambio en las piezas obliga a volver a superar el circuito.
func _changed() -> void:
	_dirty = true
	_data.verified = false
	_data.best = 0.0
	_follow = true
	_refresh()


func _refresh() -> void:
	_set_preview(_data)
	var pieces: Array = _data.pieces
	_count_label.text = tr("PIECES_FMT") % [pieces.size(), CustomLevel.MAX_PIECES]
	if _data.verified:
		_status_label.text = tr("RECORD_FMT") % _data.best
		_status_label.add_theme_color_override("font_color", UI.C_STAR)
	else:
		_status_label.text = tr("NOT_VERIFIED")
		_status_label.add_theme_color_override("font_color", UI.C_MUTED)
	_undo_button.disabled = pieces.is_empty()
	var last_type: String = pieces.back().t if not pieces.is_empty() else ""
	var last_obstacle: String = pieces.back().o if not pieces.is_empty() else ""
	for obstacle: String in _obstacle_buttons:
		var b: Button = _obstacle_buttons[obstacle]
		b.disabled = last_type == "" or not CustomLevel.allows(last_type, obstacle)
		b.set_pressed_no_signal(last_type != "" and obstacle == last_obstacle)
	var full := pieces.size() >= CustomLevel.MAX_PIECES
	for piece: String in _piece_buttons:
		_piece_buttons[piece].disabled = full
	# La flecha señala la última pieza (la que recibe los obstáculos) o la salida.
	var plan := CustomLevel.layout(pieces)
	var spot: Vector3 = plan.tiles.back().center if not pieces.is_empty() else Vector3.ZERO
	_marker.position = spot
	_marker.set_meta("base_y", spot.y + 2.2)
	if _follow:
		_focus = plan.goal.center.lerp(spot, 0.5)


func _set_preview(level_data: Dictionary) -> void:
	if _preview != null:
		_preview.queue_free()
	_preview = CustomLevel.new()
	_preview.data = level_data
	add_child(_preview)
	_preview.build()


## Centro aproximado del circuito que se ve (para encuadrarlo entero).
func _middle_of_preview() -> Vector3:
	var plan := CustomLevel.layout(_preview.data.get("pieces", []))
	var box := AABB(Vector3.ZERO, Vector3.ZERO)
	for tile: Dictionary in plan.tiles:
		box = box.expand(tile.center)
	box = box.expand(plan.goal.center)
	return box.get_center()


func _make_marker() -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.55
	cone.bottom_radius = 0.0
	cone.height = 1.1
	var material := StandardMaterial3D.new()
	material.albedo_color = UI.C_ACCENT
	material.emission_enabled = true
	material.emission = UI.C_ACCENT
	material.emission_energy_multiplier = 1.5
	cone.material = material
	var marker := MeshInstance3D.new()
	marker.mesh = cone
	return marker


func _test_level() -> void:
	GameState.editor_draft = {data = _data, index = _index, dirty = _dirty}
	GameState.play_custom(_data, true)


func _save_level() -> void:
	if _data.name == "":
		_data.name = _free_name()
		_name_edit.text = _data.name
	if _index < 0:
		if _levels.size() >= CustomLevel.MAX_LEVELS:
			_show_message(tr("MAX_LEVELS_FMT") % CustomLevel.MAX_LEVELS)
			return
		_levels.append(_data.duplicate(true))
		_index = _levels.size() - 1
	else:
		_levels[_index] = _data.duplicate(true)
	CustomLevel.save_all(_levels)
	_dirty = false
	_show_message(tr("SAVED"))
	Audio.play("star")


## Salir del editor a la lista. Con cambios sin guardar hay que pulsar dos veces.
func _on_exit_pressed() -> void:
	if _dirty and _exit_armed <= 0.0:
		_exit_armed = 3.0
		_exit_button.text = tr("EXIT_UNSAVED")
		_show_message(tr("UNSAVED_CHANGES"))
		return
	_exit_armed = 0.0
	_exit_button.text = tr("EXIT")
	_dirty = false
	_show_list()
