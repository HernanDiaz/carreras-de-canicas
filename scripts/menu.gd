extends Node3D
## Menú principal con fondo 3D animado: portada, selección de nivel, carrera Wi-Fi y opciones.

## Niveles por página en Elegir nivel y Clasificaciones (la cuadrícula de 3x3 que cabe en
## 1280x720). Con más niveles aparecen flechas < > y puntos de página.
const LEVELS_PER_PAGE := 9

var _screens := {}
var _current := ""
var _t := 0.0
var _marble_visual: MeshInstance3D
var _level_grid: GridContainer
var _ranking_grid: GridContainer
## Página que se ve en Elegir nivel y en Clasificaciones (la misma en las dos).
var _level_page := 0
## Flechas y puntos de página de cada pantalla: {prev, next, dots}.
var _pagers: Array[Dictionary] = []
var _suggested_card: Button
## Los niveles desde este índice llevan la marca "¡Nuevo!" mientras está abierta Elegir nivel.
var _new_from := GameState.LEVELS.size()
var _continue_button: Button
var _stars_total: Label
var _ranking_button: Button
var _achievements_button: Button
var _reset_button: Button
var _reset_armed := false
var _name_edit: LineEdit
var _ip_edit: LineEdit
var _net_status: Label
var _games_list: VBoxContainer
var _lobby_info: Label
var _lobby_players: VBoxContainer
var _lobby_level: Label
var _level_prev: Button
var _level_next: Button
var _start_button: Button
var _waiting_box: HBoxContainer
var _waiting_label: Label
var _skin_grid: GridContainer
var _skin_stars: Label
var _skin_preview: MeshInstance3D
var _skin_preview_name: Label

@onready var ui_root: Control = $UI/Root
@onready var pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera


func _ready() -> void:
	ui_root.theme = UI.make_theme()
	UI.fit_safe_area(ui_root)
	_build_background()
	camera.look_at(pivot.global_position, Vector3.UP)

	Audio.play_music("menu")
	_screens.main = _build_main()
	_screens.levels = _build_levels()
	_screens.ranking = _build_ranking()
	_screens.options = _build_options()
	_screens.marbles = _build_marbles()
	_screens.multi = _build_multi()
	_screens.lobby = _build_lobby()
	for screen in _screens.values():
		ui_root.add_child(screen)

	Net.games_changed.connect(func() -> void:
		if _current == "multi":
			_refresh_games()
	)
	Net.players_changed.connect(func() -> void:
		if _current == "lobby":
			_refresh_lobby()
	)
	# Puede llegar progreso de la nube (otro aparato) con el menú abierto.
	GameState.progress_changed.connect(func() -> void:
		if _current == "levels":
			_fill_level_grid()
	)
	GameServices.availability_changed.connect(func() -> void:
		_ranking_button.visible = GameServices.available()
		_achievements_button.visible = GameServices.available()
	)
	Net.joined.connect(func() -> void: _show("lobby"))
	Net.left.connect(func(reason: String) -> void:
		_show("multi")
		_net_status.text = tr(reason)
	)

	var screen: String = GameState.open_screen
	if screen == "lobby" and not Net.is_online():
		screen = "multi"
	_show(screen if _screens.has(screen) else "main")
	GameState.open_screen = ""


func _process(delta: float) -> void:
	_t += delta
	pivot.rotation.y = _t * 0.1
	# Canica decorativa dando vueltas por la plataforma
	var angle := _t * 0.8
	_marble_visual.position = Vector3(cos(angle) * 3.0, 0.5, sin(angle) * 3.0)
	_marble_visual.basis = Basis(Vector3(cos(angle), 0, sin(angle)), -angle * 3.0 / 0.5)
	if _current == "marbles":
		_skin_preview.rotation = Vector3(0.35, _t * 1.2, 0.0)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and _current == "options":
		# Si se cierra o se manda al fondo la app con las opciones abiertas, no perderlas.
		GameState.save_data()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _current == "main":
			get_tree().quit()
		else:
			_go_back()


## Esc o el botón B del mando vuelven atrás como el atrás de Android (sin salir del juego
## desde el menú principal: para eso está el botón Salir).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _current != "main":
		get_viewport().set_input_as_handled()
		_go_back()
	elif _current == "levels" and _level_for_key(event) >= 0:
		get_viewport().set_input_as_handled()
		GameState.play(_level_for_key(event))
	elif _current in ["levels", "ranking"] and _page_step(event) != 0:
		get_viewport().set_input_as_handled()
		_set_page(_level_page + _page_step(event), true)


## LB/RB del mando o Re Pág/Av Pág: -1 o +1 para cambiar de página; 0 si no es ninguna.
func _page_step(event: InputEvent) -> int:
	var joy := event as InputEventJoypadButton
	if joy != null and joy.pressed:
		if joy.button_index == JOY_BUTTON_LEFT_SHOULDER:
			return -1
		if joy.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			return 1
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_PAGEUP:
			return -1
		if key.physical_keycode == KEY_PAGEDOWN:
			return 1
	return 0


## En Elegir nivel, las teclas 1-9 (también las del teclado numérico) abren el nivel que ocupa
## ese hueco en la página que se ve, si está desbloqueado. Devuelve el índice, o -1.
func _level_for_key(event: InputEvent) -> int:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return -1
	var code := key.physical_keycode
	var index := -1
	if code >= KEY_1 and code <= KEY_9:
		index = code - KEY_1
	elif code >= KEY_KP_1 and code <= KEY_KP_9:
		index = code - KEY_KP_1
	if index >= 0:
		index += _level_page * LEVELS_PER_PAGE
	if index < 0 or index >= GameState.LEVELS.size() or not GameState.is_unlocked(index):
		return -1
	return index


func _go_back() -> void:
	if _current == "lobby":
		_leave_lobby()
	elif _current == "ranking":
		_show("levels")
	else:
		_show("main")


func _show(screen_name: String) -> void:
	# Las opciones se guardan al salir de la pantalla, sea con "Volver" o con el botón atrás.
	if _current == "options" and screen_name != "options":
		GameState.save_data()
	if _current == "multi" and screen_name != "multi":
		Net.stop_discovery()
	if screen_name == "multi":
		_net_status.text = ""
		Net.start_discovery()
		_refresh_games()
	if screen_name == "lobby":
		_refresh_lobby()
	if screen_name == "levels":
		# Se abre en la página del nivel que toca jugar.
		_level_page = page_of(GameState.suggested_level())
		_new_from = GameState.levels_seen
		GameState.mark_levels_seen()
		_fill_level_grid()
	if screen_name == "ranking":
		_fill_ranking_grid()
	if screen_name == "marbles":
		_fill_skin_grid()
	if _current == "marbles" and screen_name != "marbles":
		GameState.save_data()
	if screen_name == "main":
		_continue_button.visible = not GameState.best_times.is_empty()
		_continue_button.text = tr("CONTINUE_FMT") % (GameState.suggested_level() + 1)
	if screen_name == "options":
		_reset_armed = false
		_reset_button.text = tr("RESET_PROGRESS")
	for key in _screens:
		_screens[key].visible = key == screen_name
	_current = screen_name
	var first := _first_button(_screens[screen_name])
	if screen_name == "levels" and _suggested_card != null:
		first = _suggested_card
	if screen_name == "marbles" and GameState.current_skin() < _skin_grid.get_child_count():
		first = _skin_grid.get_child(GameState.current_skin())
	if first != null:
		first.grab_focus()


# --- Pantallas --------------------------------------------------------------

func _build_main() -> Control:
	var box := _screen_box()
	var title := tr("GAME_TITLE").to_upper()
	box.add_child(UI.label(title, 92 if title.length() <= 18 else 76, UI.C_ACCENT))
	box.add_child(UI.spacer(24))
	# Un toque para seguir donde lo dejaste (solo si ya has superado algún nivel).
	_continue_button = UI.button("", func() -> void: GameState.play(GameState.suggested_level()))
	box.add_child(_continue_button)
	box.add_child(UI.button(tr("MENU_PLAY"), func() -> void: _show("levels")))
	# Carrera Wi‑Fi y el editor de circuitos en la misma fila: el editor se ve desde la portada
	# sin que el menú crezca.
	var modes := HBoxContainer.new()
	modes.alignment = BoxContainer.ALIGNMENT_CENTER
	modes.add_theme_constant_override("separation", 16)
	box.add_child(modes)
	var wifi := UI.button(tr("MENU_WIFI"), func() -> void: _show("multi"), 282.0)
	wifi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modes.add_child(wifi)
	var create := UI.button(tr("CREATE_LEVELS"), _open_editor.bind("main"), 282.0)
	create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modes.add_child(create)
	# Opciones y Salir en una fila, para que el menú (con Continuar) quepa en 720 px de alto.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var marbles := UI.button(tr("MENU_MARBLES"), func() -> void: _show("marbles"), 182.0)
	marbles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(marbles)
	var options := UI.button(tr("MENU_OPTIONS"), func() -> void: _show("options"), 182.0)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(options)
	# En iOS las apps no pueden cerrarse solas (norma de la App Store): sin botón Salir.
	if OS.get_name() != "iOS":
		var quit := UI.button(tr("MENU_QUIT"), func() -> void: get_tree().quit(), 182.0)
		quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(quit)
	box.add_child(UI.spacer(8))
	var lang := UI.button(_language_text(), _on_language_pressed, 380.0)
	lang.theme_type_variation = UI.SECONDARY
	lang.custom_minimum_size.y = 60
	lang.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(lang)
	return box.get_parent()


func _build_levels() -> Control:
	var box := _screen_box()
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 12)
	title_row.add_child(UI.label(tr("CHOOSE_LEVEL"), 56, UI.C_ACCENT))
	title_row.add_child(UI.spacer(0))
	var star := UI.stars(1, 40.0, 1)
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(star)
	_stars_total = UI.label("", 34, UI.C_STAR)
	title_row.add_child(_stars_total)
	# Editor de circuitos (Mis circuitos), junto al título: abajo ya no cabe otro botón.
	title_row.add_child(UI.spacer(0))
	var create := UI.button(tr("CREATE_LEVELS"), _open_editor.bind("levels"), 240.0)
	create.custom_minimum_size.y = 64
	create.theme_type_variation = UI.SECONDARY
	create.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(create)
	box.add_child(title_row)
	_level_grid = GridContainer.new()
	_level_grid.columns = 3
	_level_grid.add_theme_constant_override("h_separation", 16)
	_level_grid.add_theme_constant_override("v_separation", 16)
	box.add_child(_paged(_level_grid))
	box.add_child(UI.spacer(8))
	var bottom_row := HBoxContainer.new()
	bottom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_row.add_theme_constant_override("separation", 16)
	bottom_row.add_child(UI.button(tr("BACK"), func() -> void: _show("main"), 300.0))
	# Solo si hay clasificaciones y logros en este aparato (Game Center / Play Juegos).
	_ranking_button = UI.button(tr("WORLD_RANKING"), func() -> void: _show("ranking"), 300.0)
	_ranking_button.visible = GameServices.available()
	bottom_row.add_child(_ranking_button)
	_achievements_button = UI.button(tr("ACHIEVEMENTS"), GameServices.show_achievements, 300.0)
	_achievements_button.visible = GameServices.available()
	bottom_row.add_child(_achievements_button)
	box.add_child(bottom_row)
	return box.get_parent()


func _open_editor(back: String) -> void:
	GameState.editor_back = back
	GameState.editor_draft = {}
	GameState.open_editor()


## Elige de qué nivel ver la clasificación mundial (se abre la pantalla del sistema).
func _build_ranking() -> Control:
	var box := _screen_box()
	var title := UI.label(tr("WORLD_RANKING"), 56, UI.C_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	_ranking_grid = grid
	box.add_child(_paged(grid))
	box.add_child(UI.spacer(8))
	var back := UI.button(tr("BACK"), func() -> void: _show("levels"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(back)
	return box.get_parent()


## Cuántas páginas hacen falta para `total` niveles (al menos una).
static func page_count(total: int) -> int:
	return maxi(ceili(float(total) / LEVELS_PER_PAGE), 1)


## Página en la que está el nivel `index`.
static func page_of(index: int) -> int:
	return maxi(index, 0) / LEVELS_PER_PAGE


## Niveles de la página `page`: [primero, último + 1).
static func page_range(page: int, total: int) -> Array[int]:
	return [mini(page * LEVELS_PER_PAGE, total), mini((page + 1) * LEVELS_PER_PAGE, total)]


## Cuadrícula entre flechas < >, con los puntos de página debajo. Con una sola página no se
## ven ni las flechas ni los puntos.
func _paged(grid: GridContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	var prev := UI.button("<", func() -> void: _set_page(_level_page - 1), 72.0)
	var next := UI.button(">", func() -> void: _set_page(_level_page + 1), 72.0)
	prev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(prev)
	row.add_child(grid)
	row.add_child(next)
	column.add_child(row)
	# Fondo oscuro detrás de los puntos: sin él se pierden sobre el suelo claro del decorado.
	var dots := UI.label("", 26, UI.C_ACCENT)
	dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dots.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var pill := StyleBoxFlat.new()
	pill.bg_color = UI.C_PANEL
	pill.set_corner_radius_all(14)
	pill.content_margin_left = 14
	pill.content_margin_right = 14
	pill.content_margin_top = 0
	pill.content_margin_bottom = 2
	dots.add_theme_stylebox_override("normal", pill)
	column.add_child(dots)
	_pagers.append({prev = prev, next = next, dots = dots})
	return column


func _update_pagers() -> void:
	var pages := page_count(GameState.LEVELS.size())
	var marks: Array[String] = []
	for i in pages:
		marks.append("●" if i == _level_page else "○")
	for pager in _pagers:
		for node: Control in [pager.prev, pager.next, pager.dots]:
			node.visible = pages > 1
		pager.prev.disabled = _level_page <= 0
		pager.next.disabled = _level_page >= pages - 1
		pager.dots.text = "  ".join(marks)


## Cambia de página (las dos pantallas a la vez). Si el foco se queda en una flecha que ya no
## sirve (o se ha cambiado con LB/RB), pasa a la primera tarjeta de la página.
func _set_page(page: int, focus_cards := false) -> void:
	page = clampi(page, 0, page_count(GameState.LEVELS.size()) - 1)
	if page == _level_page:
		return
	_level_page = page
	_fill_level_grid()
	_fill_ranking_grid()
	var owner := get_viewport().gui_get_focus_owner()
	if focus_cards or owner == null or (owner is BaseButton and (owner as BaseButton).disabled):
		var grid := _ranking_grid if _current == "ranking" else _level_grid
		var first := _first_button(grid)
		if first != null:
			first.grab_focus()


func _clear(node: Node) -> void:
	# Fuera del árbol ya: así _first_button no encuentra las tarjetas viejas.
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _fill_ranking_grid() -> void:
	_clear(_ranking_grid)
	var span := page_range(_level_page, GameState.LEVELS.size())
	for i in range(span[0], span[1]):
		var index := i
		var card := UI.button("%d. %s" % [i + 1, tr(GameState.LEVELS[i].name)], func() -> void: GameServices.show_level(index), 330.0)
		card.custom_minimum_size.y = 110
		card.add_theme_font_size_override("font_size", 26)
		card.disabled = not GameServices.has_leaderboard(i)
		_ranking_grid.add_child(card)
	_update_pagers()


func _fill_level_grid() -> void:
	_clear(_level_grid)
	# El foco empieza en el nivel que toca jugar (si está en esta página).
	var suggested := GameState.suggested_level()
	_suggested_card = null
	var span := page_range(_level_page, GameState.LEVELS.size())
	for i in range(span[0], span[1]):
		var info: Dictionary = GameState.LEVELS[i]
		var detail: String
		if i == GameState.unlocked:
			# El siguiente por abrir dice cómo: superar el de antes.
			detail = tr("UNLOCK_BY_FMT") % i
		elif not GameState.is_unlocked(i):
			detail = tr("LOCKED")
		elif GameState.best_times.has(i):
			detail = tr("RECORD_FMT") % GameState.best_times[i]
		else:
			detail = tr("NOT_COMPLETED")
		var index := i
		var card := UI.button("%d. %s\n%s" % [i + 1, tr(info.name), detail], func() -> void: GameState.play(index), 330.0)
		card.custom_minimum_size.y = 130
		card.add_theme_font_size_override("font_size", 26)
		card.disabled = not GameState.is_unlocked(i)
		if GameState.is_unlocked(i):
			# Estrellas en la esquina de arriba a la derecha de la tarjeta.
			var stars := UI.stars(GameState.stars_of(i), 22.0)
			stars.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			stars.offset_left = -84.0
			stars.offset_top = 8.0
			stars.offset_right = -10.0
			stars.offset_bottom = 30.0
			card.add_child(stars)
			if i == suggested:
				_suggested_card = card
			if i >= _new_from:
				card.add_child(_new_badge())
		_level_grid.add_child(card)
	_stars_total.text = "%d / %d" % [GameState.total_stars(), GameState.LEVELS.size() * 3]
	_update_pagers()


## Marca "¡Nuevo!" en la esquina de arriba a la izquierda de una tarjeta de nivel.
func _new_badge() -> Label:
	var badge := UI.label(tr("NEW_BADGE"), 20, UI.C_PANEL)
	badge.add_theme_constant_override("outline_size", 0)
	var pill := StyleBoxFlat.new()
	pill.bg_color = UI.C_STAR
	pill.set_corner_radius_all(10)
	pill.content_margin_left = 10
	pill.content_margin_right = 10
	badge.add_theme_stylebox_override("normal", pill)
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.position = Vector2(10, 8)
	badge.name = "NewBadge"
	return badge


## Elegir canica: los acabados se abren con estrellas. A la izquierda, la canica girando con
## el acabado de la tarjeta que tiene el foco (también las bloqueadas, para ver qué te espera).
func _build_marbles() -> Control:
	var box := _screen_box()
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 12)
	title_row.add_child(UI.label(tr("MENU_MARBLES"), 56, UI.C_ACCENT))
	title_row.add_child(UI.spacer(0))
	var star := UI.stars(1, 40.0, 1)
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(star)
	_skin_stars = UI.label("", 34, UI.C_STAR)
	title_row.add_child(_skin_stars)
	box.add_child(title_row)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	var preview_box := VBoxContainer.new()
	preview_box.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(preview_box)
	var view_box := SubViewportContainer.new()
	view_box.custom_minimum_size = Vector2(260, 260)
	view_box.stretch = true
	preview_box.add_child(view_box)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	view_box.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = (load("res://scenes/environment.tres") as Environment).duplicate()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	view.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -30, 0)
	view.add_child(light)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 2.4)
	cam.fov = 40.0
	view.add_child(cam)
	_skin_preview = MeshInstance3D.new()
	_skin_preview.mesh = _marble_visual.mesh
	view.add_child(_skin_preview)
	_skin_preview_name = UI.label("", 30)
	preview_box.add_child(_skin_preview_name)

	_skin_grid = GridContainer.new()
	_skin_grid.columns = 2
	_skin_grid.add_theme_constant_override("h_separation", 16)
	_skin_grid.add_theme_constant_override("v_separation", 16)
	row.add_child(_skin_grid)
	box.add_child(UI.spacer(4))
	var back := UI.button(tr("BACK"), func() -> void: _show("main"), 300.0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(back)
	return box.get_parent()


func _fill_skin_grid() -> void:
	_clear(_skin_grid)
	var stars := GameState.total_stars()
	var current := GameState.current_skin()
	for i in Skins.count():
		var detail: String
		if not Skins.is_unlocked(i, stars):
			detail = tr("SKIN_NEED_FMT") % Skins.stars_needed(i)
		elif i == current:
			detail = tr("SKIN_IN_USE")
		else:
			detail = ""
		var index := i
		var card := UI.button("%s\n%s" % [tr(Skins.LIST[i].name), detail], func() -> void: _choose_skin(index), 300.0)
		card.custom_minimum_size.y = 100
		card.add_theme_font_size_override("font_size", 26)
		# Bloqueadas: se pueden mirar (foco) pero no elegir.
		card.modulate = Color.WHITE if Skins.is_unlocked(i, stars) else Color(1, 1, 1, 0.55)
		card.focus_entered.connect(func() -> void: _preview_skin(index))
		card.mouse_entered.connect(func() -> void: _preview_skin(index))
		_skin_grid.add_child(card)
	_skin_stars.text = "%d / %d" % [stars, GameState.LEVELS.size() * 3]
	_preview_skin(current)


func _preview_skin(skin: int) -> void:
	Skins.apply(_skin_preview, skin, Skins.solo_color(skin))
	_skin_preview_name.text = tr(Skins.LIST[skin].name)


func _choose_skin(skin: int) -> void:
	if not Skins.is_unlocked(skin, GameState.total_stars()):
		_preview_skin(skin)
		return
	GameState.skin = skin
	Skins.apply(_marble_visual, skin, Skins.solo_color(skin))
	_fill_skin_grid()
	_skin_grid.get_child(skin).grab_focus()


func _build_options() -> Control:
	var box := _screen_box()
	# Muchas opciones: menos separación para que quepan en la altura de un móvil.
	box.add_theme_constant_override("separation", 8)
	box.add_child(UI.label(tr("MENU_OPTIONS"), 56, UI.C_ACCENT))

	var tilt_label := UI.label("", 28)
	var slider := HSlider.new()
	slider.min_value = 10
	slider.max_value = 35
	slider.step = 1
	slider.value = GameState.tilt_degrees
	slider.custom_minimum_size = Vector2(440, 40)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var refresh := func() -> void:
		var mode := tr("OPT_AUTO_MODE") if not GameState.tilt_custom else tr("OPT_MANUAL_MODE")
		tilt_label.text = tr("OPT_TILT_FMT") % [int(GameState.tilt_degrees), mode]
	refresh.call()
	# Mover el deslizador fija el valor; "Auto" vuelve al recomendado para este aparato.
	var setting := {auto = false}
	slider.value_changed.connect(func(value: float) -> void:
		GameState.tilt_degrees = value
		GameState.tilt_custom = not setting.auto
		refresh.call()
	)
	var auto := UI.button(tr("OPT_AUTO"), func() -> void:
		setting.auto = true
		slider.value = GameState.default_tilt()
		setting.auto = false
		GameState.tilt_custom = false
		refresh.call()
	, 110.0)
	auto.theme_type_variation = UI.SECONDARY
	auto.custom_minimum_size.y = 56
	var tilt_row := HBoxContainer.new()
	tilt_row.add_theme_constant_override("separation", 16)
	tilt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tilt_row.add_child(slider)
	tilt_row.add_child(auto)
	box.add_child(tilt_label)
	box.add_child(tilt_row)

	box.add_child(_check(tr("OPT_TOUCH"), GameState.touch_stick,
		func(on: bool) -> void: GameState.touch_stick = on))
	# Los dos ejes en una fila para que quepa también el joystick táctil.
	var invert_row := HBoxContainer.new()
	invert_row.add_theme_constant_override("separation", 16)
	invert_row.alignment = BoxContainer.ALIGNMENT_CENTER
	invert_row.add_child(_check(tr("OPT_INVERT_X"), GameState.invert_x,
		func(on: bool) -> void: GameState.invert_x = on, 272.0))
	invert_row.add_child(_check(tr("OPT_INVERT_Y"), GameState.invert_y,
		func(on: bool) -> void: GameState.invert_y = on, 272.0))
	box.add_child(invert_row)
	box.add_child(_check(tr("OPT_GHOST"), GameState.show_ghost,
		func(on: bool) -> void: GameState.show_ghost = on))
	box.add_child(_check(tr("OPT_SENSOR"), GameState.show_debug,
		func(on: bool) -> void: GameState.show_debug = on))
	# Música, sonidos, vibración y temblor en una fila (más estrechos) para no alargar la pantalla.
	var sound_row := HBoxContainer.new()
	sound_row.add_theme_constant_override("separation", 12)
	sound_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sound_row.add_child(_check(tr("OPT_MUSIC"), GameState.music_on, func(on: bool) -> void:
		GameState.music_on = on
		Audio.apply_settings()
	, 260.0))
	sound_row.add_child(_check(tr("OPT_SOUND"), GameState.sound_on, func(on: bool) -> void:
		GameState.sound_on = on
		Audio.apply_settings()
	, 260.0))
	sound_row.add_child(_check(tr("OPT_VIBRATION"), GameState.vibration_on, func(on: bool) -> void:
		GameState.vibration_on = on
		Audio.vibrate(40)
	, 260.0))
	sound_row.add_child(_check(tr("OPT_SHAKE"), GameState.camera_shake,
		func(on: bool) -> void: GameState.camera_shake = on, 260.0))
	box.add_child(sound_row)

	# Los dos últimos botones van en fila para que la pantalla quepa en la altura de un móvil.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_reset_button = UI.button(tr("RESET_PROGRESS"), _on_reset_pressed, 272.0)
	_reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_reset_button)
	var back := UI.button(tr("BACK"), func() -> void: _show("main"), 272.0)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(back)
	box.add_child(row)
	return box.get_parent()


func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset_button.text = tr("CONFIRM_AGAIN")
		return
	GameState.reset_progress()
	_reset_armed = false
	_reset_button.text = tr("PROGRESS_RESET")


func _language_text() -> String:
	var text := tr("LANGUAGE") + ": "
	if GameState.language == "":
		text += "%s (%s)" % [tr("LANGUAGE_AUTO"), tr("LANGUAGE_NAME")]
	else:
		text += tr("LANGUAGE_NAME")
	# Para quien no entienda el idioma actual, "Language" siempre aparece en inglés.
	if not TranslationServer.get_locale().begins_with("en"):
		text += "  ·  Language"
	return text


func _on_language_pressed() -> void:
	GameState.cycle_language()
	GameState.open_screen = "main"
	# Reconstruir el menú con los textos en el idioma nuevo.
	get_tree().reload_current_scene()


# --- Carrera Wi-Fi --------------------------------------------------------------

func _build_multi() -> Control:
	var box := _screen_box()
	box.add_child(UI.label(tr("MENU_WIFI"), 56, UI.C_ACCENT))

	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 16)
	_name_edit = _line_edit(GameState.player_name, tr("YOUR_NAME"))
	_name_edit.max_length = 16
	_name_edit.text_changed.connect(func(text: String) -> void: GameState.player_name = text.strip_edges())
	host_row.add_child(_name_edit)
	host_row.add_child(UI.button(tr("CREATE_GAME"), _on_host_pressed, 300.0))
	box.add_child(host_row)

	box.add_child(UI.label(tr("GAMES_ON_NETWORK"), 26, UI.C_MUTED))
	_games_list = VBoxContainer.new()
	_games_list.add_theme_constant_override("separation", 10)
	box.add_child(_games_list)

	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 16)
	_ip_edit = _line_edit(GameState.last_ip, tr("HOST_IP"))
	ip_row.add_child(_ip_edit)
	# Intro en el PC o "Hecho" en el teclado del móvil: igual que pulsar el botón.
	_ip_edit.text_submitted.connect(func(text: String) -> void: _join(text.strip_edges()))
	ip_row.add_child(UI.button(tr("JOIN_BY_IP"), func() -> void: _join(_ip_edit.text.strip_edges()), 300.0))
	box.add_child(ip_row)

	_net_status = UI.label("", 24, Color(1.0, 0.75, 0.5))
	box.add_child(_net_status)
	var back := UI.button(tr("BACK"), func() -> void:
		GameState.save_data()
		_show("main")
	)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(back)
	return box.get_parent()


func _refresh_games() -> void:
	for child in _games_list.get_children():
		child.queue_free()
	if Net.found_games.is_empty():
		_games_list.add_child(UI.label(tr("SEARCHING"), 24, UI.C_MUTED))
		return
	for ip in Net.found_games:
		var game: Dictionary = Net.found_games[ip]
		var full: bool = game.players >= Net.MAX_PLAYERS
		var text := tr("JOIN_GAME_FMT") % [game.name, game.players, Net.MAX_PLAYERS]
		var b := UI.button(text, func() -> void: _join(ip), 616.0)
		b.disabled = full
		_games_list.add_child(b)


func _on_host_pressed() -> void:
	GameState.save_data()
	if Net.host(_player_name()) != OK:
		_net_status.text = tr("HOST_FAILED")
		return
	_show("lobby")


func _join(ip: String) -> void:
	if not ip.is_valid_ip_address():
		_net_status.text = tr("INVALID_IP")
		return
	GameState.last_ip = ip
	GameState.save_data()
	if Net.join(ip, _player_name()) != OK:
		_net_status.text = tr("CONNECT_FAILED")
		return
	_net_status.text = tr("CONNECTING_FMT") % ip


func _player_name() -> String:
	var n := _name_edit.text.strip_edges()
	return n if n != "" else tr("DEFAULT_PLAYER")


func _build_lobby() -> Control:
	var box := _screen_box()
	# Dentro de un panel para que la lista de jugadores se lea sobre el fondo animado.
	var center := box.get_parent()
	center.remove_child(box)
	var panel := PanelContainer.new()
	center.add_child(panel)
	panel.add_child(box)
	box.add_child(UI.label(tr("LOBBY_TITLE"), 52, UI.C_ACCENT))
	_lobby_info = UI.label("", 24, UI.C_MUTED)
	box.add_child(_lobby_info)
	_lobby_players = VBoxContainer.new()
	box.add_child(_lobby_players)

	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 12)
	level_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_level_prev = UI.button("<", func() -> void: Net.select_level(Net.level_index - 1), 88.0)
	_lobby_level = UI.label("", 30)
	# Ancho fijo y en dos líneas si hace falta: el nombre de un circuito del editor puede ser largo.
	_lobby_level.custom_minimum_size.x = 700
	_lobby_level.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_level_next = UI.button(">", func() -> void: Net.select_level(Net.level_index + 1), 88.0)
	level_row.add_child(_level_prev)
	level_row.add_child(_lobby_level)
	level_row.add_child(_level_next)
	box.add_child(level_row)

	# Invitados: espera bien visible, con un reloj animado.
	_waiting_box = HBoxContainer.new()
	_waiting_box.add_theme_constant_override("separation", 20)
	_waiting_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_waiting_box.add_child(WaitSpinner.new())
	_waiting_label = UI.label("", 34, UI.C_ACCENT)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_waiting_box.add_child(_waiting_label)
	box.add_child(_waiting_box)

	_start_button = UI.button(tr("START_RACE"), func() -> void: Net.start_race(), 420.0)
	_start_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_start_button)
	# Salir es discreto y pide confirmación para no hacerlo sin querer.
	box.add_child(UI.confirm_button(tr("LEAVE_LOBBY"), tr("LEAVE_CONFIRM"), _leave_lobby))
	return center


func _refresh_lobby() -> void:
	var host := Net.is_host()
	if host:
		var ips := Net.local_ips()
		_lobby_info.text = tr("LOBBY_HOST_IP_FMT") % (", ".join(ips.slice(0, 2)) if not ips.is_empty() else tr("UNKNOWN"))
	else:
		_lobby_info.text = tr("LOBBY_JOINED")
		_waiting_label.text = tr("WAITING_HOST_FMT") % Net.players.get(1, {}).get("name", "?")
	_waiting_box.visible = not host

	for child in _lobby_players.get_children():
		child.queue_free()
	var ids := Net.players.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return Net.players[a].slot < Net.players[b].slot)
	for id in ids:
		var suffix := "  " + tr("HOST_TAG") if id == 1 else ""
		if id == Net.my_id():
			suffix += "  " + tr("YOU_TAG")
		_lobby_players.add_child(UI.label("●  " + Net.players[id].name + suffix, 28, Net.color_of(id)))
	for i in Net.MAX_PLAYERS - ids.size():
		_lobby_players.add_child(UI.label("·  " + tr("FREE_SLOT"), 28, UI.C_MUTED))

	if Net.is_circuit(Net.level_index):
		_lobby_level.text = tr("CIRCUIT_FMT" if host else "RACE_CIRCUIT_FMT") % Net.circuit.get("name", "?")
	else:
		var info: Dictionary = GameState.LEVELS[Net.level_index]
		_lobby_level.text = tr("LEVEL_FMT" if host else "RACE_LEVEL_FMT") % [Net.level_index + 1, tr(info.name)]
	_level_prev.visible = host
	_level_next.visible = host
	_start_button.visible = host


func _leave_lobby() -> void:
	Net.leave()
	_show("multi")


# --- Utilidades -------------------------------------------------------------

func _line_edit(text: String, placeholder: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = text
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(300, 88)
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	return edit


## Crea una pantalla centrada y devuelve su VBox (la pantalla es su padre).
func _screen_box() -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	return box


## Botón de activar/desactivar que muestra "Sí"/"No" (más claro en pantalla táctil que una casilla).
func _check(text: String, value: bool, on_toggled: Callable, min_width := 560.0) -> Button:
	var toggle := UI.button("", func() -> void: pass, min_width)
	toggle.custom_minimum_size.y = 68
	toggle.toggle_mode = true
	toggle.button_pressed = value
	var refresh := func(on: bool) -> void:
		toggle.text = "%s:  %s" % [text, tr("YES") if on else tr("NO")]
	refresh.call(value)
	toggle.toggled.connect(func(on: bool) -> void:
		refresh.call(on)
		on_toggled.call(on)
	)
	return toggle


func _first_button(node: Node) -> BaseButton:
	for child in node.get_children():
		if child is BaseButton and not child.disabled and child.visible:
			return child
		var found := _first_button(child)
		if found != null:
			return found
	return null


## Pequeño circuito decorativo que se ve detrás del menú.
func _build_background() -> void:
	var decor := Level.new()
	add_child(decor)
	decor.add_platform(Vector3(0, 0, 0), Vector3(10, 2, 10))
	decor.add_spinner(Vector3(0, 0, 0), 3.4, 60.0, 2)
	for corner in [Vector3(-3.8, 0, -3.8), Vector3(3.8, 0, -3.8), Vector3(-3.8, 0, 3.8), Vector3(3.8, 0, 3.8)]:
		decor.add_bumper(corner)
	decor.add_ramp(Vector3(0, 0, -5), Vector3(0, -3, -12), 3.0)
	decor.add_platform(Vector3(0, -3, -16), Vector3(8, 2, 8), Level.S_ICE)
	decor.add_patroller(Vector3(-3, -3, -16), Vector3(3, -3, -16), 3.0)
	decor.add_block(Vector3(8, 0, 0), Vector3(6, 1, 2), Level.S_BRIDGE)
	decor.add_platform(Vector3(15, 0, 0), Vector3(8, 2, 8))
	decor.add_goal(Vector3(15, 0, 0))

	var marble_scene: Node = load("res://scenes/marble.tscn").instantiate()
	_marble_visual = MeshInstance3D.new()
	_marble_visual.mesh = marble_scene.get_node("Mesh").mesh
	marble_scene.free()
	add_child(_marble_visual)
	var skin := GameState.current_skin()
	Skins.apply(_marble_visual, skin, Skins.solo_color(skin))
