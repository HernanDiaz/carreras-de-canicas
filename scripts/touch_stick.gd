class_name TouchStick
extends Control
## Joystick táctil flotante (opción "Joystick táctil"): pon el dedo en cualquier sitio libre
## de la pantalla y arrastra; la distancia al punto de apoyo es la fuerza. Va detrás de los
## botones del HUD, así que pausa y recalibrar siguen funcionando. Con él se ignora el sensor.

## Píxeles de arrastre para empuje máximo.
const RADIUS := 130.0
## Dónde se dibuja el aviso del joystick cuando no hay dedo (fracción de la pantalla).
const HINT_POS := Vector2(0.18, 0.75)

## Dirección pedida: x a la derecha, y hacia delante (arriba en pantalla), longitud 0..1.
var vector := Vector2.ZERO

var _finger := -1
var _origin := Vector2.ZERO
var _offset := Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1:
			_press(event.index, event.position)
		elif not event.pressed and event.index == _finger:
			release()
		accept_event()
	elif event is InputEventScreenDrag:
		if event.index == _finger:
			_move(event.position)
		accept_event()
	# Ratón solo sin pantalla táctil (en el móvil llegarían repetidos los toques emulados).
	elif not DisplayServer.is_touchscreen_available():
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(0, event.position)
			else:
				release()
			accept_event()
		elif event is InputEventMouseMotion and _finger != -1:
			_move(event.position)
			accept_event()


func _notification(what: int) -> void:
	# Al pausar o perder el foco no se recibe el "soltar": se suelta aquí.
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release()


func is_held() -> bool:
	return _finger != -1


func release() -> void:
	_finger = -1
	_offset = Vector2.ZERO
	vector = Vector2.ZERO
	queue_redraw()


func _press(finger: int, pos: Vector2) -> void:
	_finger = finger
	_origin = pos
	_move(pos)


func _move(pos: Vector2) -> void:
	_offset = (pos - _origin).limit_length(RADIUS)
	vector = Vector2(_offset.x, -_offset.y) / RADIUS
	queue_redraw()


func _draw() -> void:
	var center := _origin if is_held() else size * HINT_POS
	var alpha := 1.0 if is_held() else 0.35
	draw_circle(center, RADIUS, Color(1, 1, 1, 0.08 * alpha))
	draw_arc(center, RADIUS, 0, TAU, 64, Color(1, 1, 1, 0.45 * alpha), 3.0)
	draw_circle(center + _offset, 44, Color(0.4, 0.8, 1, 0.75 * alpha))
