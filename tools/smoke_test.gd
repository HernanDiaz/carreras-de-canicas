extends Node
## Prueba rápida de todos los niveles (no se exporta: tools/ está excluido).
## Carga cada nivel, espera a que acabe la cuenta atrás y comprueba que la canica está apoyada
## en la salida y no se cae. Imprime "SMOKE OK" o "SMOKE FAIL ..." y sale con código 0 o 1.
##
## Uso: Godot --headless --path . --fixed-fps 60 res://tools/smoke_test.tscn

const GAME_SCENE := preload("res://scenes/game.tscn")
const FRAMES_AFTER_GO := 90

var _failures: Array[String] = []
## Nivel 11 que recorre el piloto (los pistones van con su reloj).
var _loop_level: Level


func _ready() -> void:
	# Nada de lo que pase en la prueba se guarda: el progreso del jugador queda intacto.
	GameState.persist = false
	GameState.show_ghost = false
	_check_cloud_merge()
	_check_ghost()
	_check_camera_lead()
	_check_wasd()
	_check_stick()
	_check_bad_save()
	_check_suggested()
	_check_bad_options()
	_check_bad_ghost()
	_check_voices()
	_check_rumble()
	_check_beacon()
	_check_net_state()
	_check_skins()
	_check_touch_stick()
	_check_unknown_level()
	_check_service_ids()
	await _check_respawn_protection()
	await _check_speed_trail()
	_check_catapult_aim()
	await _check_coaster_routes()
	await _check_loop_routes()
	await _check_overlay_fits()
	await _check_menu_fits()
	_check_custom_layout()
	await _check_editor()
	await _check_custom_game()
	for i in GameState.LEVELS.size():
		# Estrellas con sentido: 3 estrellas exige menos tiempo que 2, y ambas caben en el límite.
		var info: Dictionary = GameState.LEVELS[i]
		if not (0.0 < info.stars[0] and info.stars[0] < info.stars[1] and info.stars[1] < info.time):
			_failures.append("nivel %d: estrellas %s no encajan con el límite %s" % [i + 1, info.stars, info.time])
		await _check_level(i)
	await _check_endings()
	if _failures.is_empty():
		print("SMOKE OK (%d niveles)" % GameState.LEVELS.size())
	else:
		for failure in _failures:
			print("SMOKE FAIL ", failure)
	get_tree().quit(0 if _failures.is_empty() else 1)


## Circuitos del editor: las piezas encajan, se detecta lo que choca y lo leído del disco se revisa.
func _check_custom_layout() -> void:
	var p := func(types: Array) -> Array:
		return types.map(func(t: String) -> Dictionary: return {t = t, o = ""})
	# Recta y cuatro curvas a la derecha: la cuarta vuelve a la casilla de la recta.
	var loop := CustomLevel.layout(p.call(["straight", "right", "right", "right", "right"]))
	_expect(loop.clash == 4, "circuito: cuatro curvas a la derecha deben chocar en la 4.ª (sale %d)" % loop.clash)
	# Tres curvas: la meta caería sobre la recta.
	var three := CustomLevel.layout(p.call(["straight", "right", "right", "right"]))
	_expect(three.clash == 4, "circuito: con tres curvas la meta debe chocar (sale %d)" % three.clash)
	# Bajando lo bastante se puede pasar por debajo de otra parte del circuito.
	var under := CustomLevel.layout(p.call(["straight", "right", "down", "right", "down", "right", "down"]))
	_expect(under.clash == -1, "circuito: pasar por debajo bajando 4,5 m debe caber (choca %d)" % under.clash)
	var flat := CustomLevel.layout(p.call(["straight", "right", "down", "right", "right", "right"]))
	_expect(flat.clash >= 0, "circuito: pasar 1,5 m por debajo no debe caber")
	# Las piezas encajan: cada una empieza donde acaba la anterior y la meta detrás de la última.
	var all := CustomLevel.layout(_all_pieces())
	_expect(all.clash == -1, "circuito: el de todas las piezas choca en la %d" % all.clash)
	var entry := Vector3(0, 0, -3)
	for tile: Dictionary in all.tiles:
		_expect(tile.entry.is_equal_approx(entry), "circuito: %s empieza en %s y no en %s" % [tile.t, tile.entry, entry])
		entry = tile.exit
		# La salida queda en el borde de una casilla, mirando hacia donde sigue el circuito.
		var next: Vector3 = entry + CustomLevel.DIRS[tile.out_dir] * (CustomLevel.TILE / 2.0)
		_expect(is_equal_approx(fposmod(next.x, CustomLevel.TILE), 0.0) and is_equal_approx(fposmod(next.z + 1.0, CustomLevel.TILE), 0.0),
			"circuito: %s acaba fuera de la cuadrícula (%s)" % [tile.t, tile.exit])
	_expect(all.goal.center.is_equal_approx(entry + CustomLevel.DIRS[all.goal.dir] * (CustomLevel.TILE / 2.0)),
		"circuito: la meta no va detrás de la última pieza")
	# Cada pieza y cada obstáculo tiene su texto en el editor, y todos los obstáculos caben en alguna pieza.
	var keys: GDScript = load("res://scripts/editor.gd")
	for piece: String in CustomLevel.PIECES:
		_expect(CustomLevel.INFO.has(piece) and keys.PIECE_KEYS.has(piece), "circuito: pieza %s sin datos o sin texto" % piece)
	for obstacle: String in CustomLevel.OBSTACLES:
		_expect(keys.OBSTACLE_KEYS.has(obstacle) and not CustomLevel.OBSTACLES[obstacle].is_empty(), "circuito: obstáculo %s sin texto" % obstacle)
	# Los obstáculos altos y el pistón ocupan sitio: no se puede pasar por encima ni pegado.
	var around: Array = p.call(["straight", "right", "up", "up", "right", "right", "up", "up", "straight"])
	_expect(CustomLevel.layout(around).clash == -1, "circuito: pasar 4 m por encima de una recta debe caber")
	around[0].o = "pendulum"
	_expect(CustomLevel.layout(around).clash == 8, "circuito: deja pasar por encima de un péndulo (%d)" % CustomLevel.layout(around).clash)
	# Lo leído del disco: basura fuera, obstáculos que no caben quitados, nombre recortado.
	_expect(CustomLevel.sanitize_list("hola").is_empty() and CustomLevel.sanitize_list([1, null, "x"]).is_empty(),
		"circuito: datos basura no dan circuitos")
	var clean := CustomLevel.sanitize({name = "x".repeat(80), pieces = [{t = "down", o = "chaser"}, {t = "lava", o = ""},
		{t = "straight", o = "bumper"}, 7], verified = true, best = -3})
	_expect(clean.name.length() == CustomLevel.MAX_NAME and clean.pieces == [{t = "down", o = ""}, {t = "straight", o = "bumper"}]
		and clean.verified and clean.best == 0.0, "circuito: mal revisado %s" % [clean])
	var many := []
	for i in CustomLevel.MAX_PIECES + 10:
		many.append({t = "straight", o = ""})
	_expect(CustomLevel.sanitize({pieces = many}).pieces.size() == CustomLevel.MAX_PIECES, "circuito: no recorta las piezas de más")
	# Un circuito que choca consigo mismo no puede quedar como superado.
	_expect(not CustomLevel.sanitize({pieces = p.call(["straight", "right", "right", "right"]), verified = true}).verified,
		"circuito: uno que choca no puede estar superado")
	# Guardar y leer da lo mismo (JSON: los números vuelven como float).
	var saved := [CustomLevel.sanitize({name = "A", pieces = p.call(["straight", "left"]), verified = true, best = 12.5})]
	_expect(CustomLevel.sanitize_list(JSON.parse_string(JSON.stringify(saved))) == saved, "circuito: guardar y leer no coincide")


## Circuito con todas las piezas y todos los obstáculos (sin chocar).
func _all_pieces() -> Array:
	var pieces := []
	for spec in [["straight", "bumper"], ["conveyor", "acid"], ["left", "patroller"], ["right", "worm"], ["ice", "chaser"],
			["bridge", "spinner"], ["straight", "piston"], ["straight", "pendulum"], ["straight", "crusher"], ["down", "wind"],
			["waves", ""], ["valley", ""], ["bank_left", ""], ["bank_right", ""], ["crumble", ""], ["trapdoor", ""],
			["seesaw", ""], ["turntable", ""], ["moving", ""], ["jump", ""], ["barrels", ""], ["straight", "boost"], ["up", ""],
			["right", ""], ["straight", "crusher"], ["left", ""], ["loop", ""], ["spiral", ""], ["chute", ""], ["funnel", ""],
			["catapult", ""], ["tower", ""]]:
		pieces.append({t = spec[0], o = spec[1]})
	return pieces


## Editor: lista vacía, crear un circuito pieza a pieza, obstáculos, deshacer y que todo quepa.
func _check_editor() -> void:
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	add_child(editor)
	await get_tree().process_frame
	editor._levels = []
	editor._show_list()
	_expect(editor._list_screen.visible and not editor._edit_screen.visible, "editor: no empieza en la lista")
	editor._new_level()
	_expect(editor._edit_screen.visible and editor._data.pieces.is_empty() and editor._dirty, "editor: Nuevo circuito no abre el editor")
	var basic := ["straight", "left", "right", "down", "up", "bridge", "ice"]
	for piece: String in basic:
		editor._add_piece(piece)
	_expect(editor._data.pieces.size() == basic.size(), "editor: no añade todas las piezas (%d)" % editor._data.pieces.size())
	# Pestañas: cada una enseña su fila de botones.
	for tab: String in editor.TABS:
		editor._show_tab(tab)
		_expect(editor._strips[tab].visible and editor._tab_buttons[tab].button_pressed, "editor: la pestaña %s no se ve" % tab)
	editor._show_tab("track")
	# Hielo al final: admite bola de acero pero no hay seta en una bajada.
	editor._set_obstacle("chaser")
	_expect(editor._data.pieces.back().o == "chaser" and editor._obstacle_buttons["chaser"].button_pressed,
		"editor: no pone la bola de acero")
	editor._undo()
	editor._undo()
	editor._add_piece("down")
	editor._set_obstacle("bumper")
	_expect(editor._data.pieces.back().o == "", "editor: deja poner una seta en una bajada")
	_expect(editor._obstacle_buttons["bumper"].disabled and not editor._obstacle_buttons["wind"].disabled,
		"editor: botones de obstáculos mal activados en una bajada")
	# Lo que choca no se añade (dar la vuelta sobre sí mismo).
	var before: int = editor._data.pieces.size()
	for i in 4:
		editor._add_piece("right")
	_expect(editor._data.pieces.size() < before + 4 and CustomLevel.layout(editor._data.pieces).clash == -1,
		"editor: añade piezas que chocan")
	_expect(editor._preview != null and editor._preview.goal_center != Vector3.ZERO, "editor: la vista previa no tiene meta")
	# Cambiar piezas quita el "superado".
	editor._data.verified = true
	editor._add_piece("straight")
	_expect(not editor._data.verified, "editor: cambiar piezas no quita el superado")
	# Salir con cambios pide pulsar dos veces.
	editor._on_exit_pressed()
	_expect(editor._edit_screen.visible, "editor: sale sin avisar de los cambios sin guardar")
	editor._on_exit_pressed()
	_expect(editor._list_screen.visible, "editor: no sale al pulsar Salir dos veces")
	_check_share_codes(editor)
	# Todo cabe en 1280x720 en todos los idiomas (lista llena y editor).
	editor._levels = []
	for i in 6:
		editor._levels.append({name = "W".repeat(CustomLevel.MAX_NAME), pieces = [], verified = i % 2 == 0, best = 123.4})
	for locale in TranslationServer.get_loaded_locales():
		TranslationServer.set_locale(locale)
		editor.free()
		editor = load("res://scenes/editor.tscn").instantiate()
		add_child(editor)
		editor._levels = []
		for i in 6:
			editor._levels.append({name = "W".repeat(CustomLevel.MAX_NAME), pieces = [], verified = i % 2 == 0, best = 123.4})
		editor._show_list()
		await get_tree().process_frame
		var list_need: Vector2 = editor._list_screen.get_child(0).get_combined_minimum_size()
		_expect(list_need.x <= 1280.0 and list_need.y <= 720.0, "editor: la lista (%s) mide %s y no cabe" % [locale, list_need])
		# La pregunta de añadir un circuito recibido, con el nombre más largo posible.
		var long_code := CustomLevel.to_code({name = "W".repeat(CustomLevel.MAX_NAME), pieces = _all_pieces()})
		editor._offer_import(tr("SHARE_TEXT_FMT") % ["W", tr("GAME_TITLE"), long_code], true)
		_expect(editor._import_overlay != null, "editor: no pregunta si añadir el circuito (%s)" % locale)
		if editor._import_overlay != null:
			await get_tree().process_frame
			var ask_need: Vector2 = editor._import_overlay.get_child(1).get_child(0).get_combined_minimum_size()
			_expect(ask_need.x <= 1280.0 and ask_need.y <= 720.0, "editor: la pregunta de añadir (%s) mide %s y no cabe" % [locale, ask_need])
			editor._close_import()
		editor._open_edit({name = "W".repeat(CustomLevel.MAX_NAME), pieces = [{t = "straight", o = ""}], verified = true, best = 99.9}, 0, true)
		await get_tree().process_frame
		for bar: Control in editor._edit_screen.get_children():
			var need := bar.get_combined_minimum_size()
			_expect(need.x <= 1248.0, "editor: una barra (%s) mide %s y no cabe" % [locale, need])
	GameState.apply_language()
	editor.queue_free()
	await get_tree().process_frame


## Compartir circuitos: el código va y vuelve igual, se encuentra dentro del mensaje, los
## códigos estropeados o de versiones nuevas se rechazan, y el recibido se añade una sola vez.
func _check_share_codes(editor: Node) -> void:
	var original := {name = "Ñandú loco 🐦", pieces = _all_pieces(), verified = true, best = 12.5}
	var code := CustomLevel.to_code(original)
	_expect(code.begins_with(CustomLevel.CODE_PREFIX) and code.length() < 200, "código: formato o largo raro (%d): %s" % [code.length(), code])
	var back := CustomLevel.from_code("Mira esto: " + code + " ¡a ver si puedes!")
	_expect(back.error == "" and back.level.name == original.name and back.level.pieces == original.pieces,
		"código: no vuelve igual (%s)" % back.error)
	_expect(not back.level.verified and back.level.best == 0.0, "código: el recibido viene superado o con récord")
	_expect(CustomLevel.from_code("hola, ¿qué tal?").error == "none", "código: encuentra un código donde no lo hay")
	_expect(CustomLevel.from_code(code.left(code.length() - 3)).error == "bad", "código: acepta un código cortado")
	_expect(CustomLevel.from_code(code.replace("MR1-", "MR2-")).error == "newer", "código: no avisa de versión nueva")
	var body := code.trim_prefix(CustomLevel.CODE_PREFIX)
	var mid := int(body.length() / 2.0)
	var swapped := body.left(mid) + ("A" if body[mid] != "A" else "B") + body.substr(mid + 1)
	_expect(CustomLevel.from_code(CustomLevel.CODE_PREFIX + swapped).error != "", "código: acepta un código con una letra cambiada")
	# Compartir: solo los superados, y el mensaje lleva el código.
	editor._levels = [original.duplicate(true), {name = "Sin superar", pieces = [{t = "straight", o = ""}], verified = false, best = 0.0}]
	editor.shared_text = ""
	editor._share_saved(1)
	_expect(editor.shared_text == "", "compartir: deja compartir un circuito sin superar")
	editor._share_saved(0)
	_expect(CustomLevel.from_code(editor.shared_text).level.get("pieces", []) == original.pieces,
		"compartir: el mensaje no lleva el circuito: %s" % editor.shared_text)
	# Recibir: pregunta, se añade como recibido y una segunda vez ya no.
	var received := {name = "De un amigo", pieces = [{t = "straight", o = "bumper"}, {t = "loop", o = ""}], verified = true, best = 3.0}
	var message: String = tr("SHARE_TEXT_FMT") % [received.name, tr("GAME_TITLE"), CustomLevel.to_code(received)]
	editor._offer_import(message, true)
	_expect(editor._import_overlay != null, "recibir: no pregunta si añadirlo")
	editor._add_received(CustomLevel.from_code(message).level)
	var added: Dictionary = editor._levels.back()
	_expect(editor._levels.size() == 3 and added.name == received.name and added.pieces == received.pieces
		and added.received and not added.verified and editor._import_overlay == null, "recibir: no se añade bien: %s" % [added])
	_expect(CustomLevel.sanitize(added).received, "recibir: la marca de recibido no se guarda")
	editor._offer_import(message, true)
	_expect(editor._import_overlay == null, "recibir: deja añadir dos veces el mismo circuito")
	editor._offer_import("nada por aquí", true)
	_expect(editor._import_overlay == null, "recibir: pregunta sin haber código")
	editor._levels = []
	editor._show_list()


## Jugar un circuito del editor: se construye, la canica espera apoyada en la salida, la pausa
## lleva al editor y al ganar queda superado en el borrador del editor.
func _check_custom_game() -> void:
	var pieces := _all_pieces()
	var data := {name = "Prueba", pieces = pieces, verified = false, best = 0.0}
	GameState.editor_draft = {data = data, index = -1, dirty = false}
	GameState.custom = data.duplicate(true)
	GameState.custom_from_editor = true
	var game: Node = GAME_SCENE.instantiate()
	add_child(game)
	var frames := 0
	while game.state != game.State.PLAYING and frames < 400:
		await get_tree().physics_frame
		frames += 1
	for _i in FRAMES_AFTER_GO:
		await get_tree().physics_frame
	var marble: Marble = game.marble
	_expect(game.custom and game.level is CustomLevel, "circuito: la partida no carga el circuito")
	_expect(game.level_label.text == "Prueba" and game._goal_text() == "" and game._start_hint() == "",
		"circuito: cabecera, objetivo o pista de nivel normal (%s)" % game.level_label.text)
	_expect(is_equal_approx(game.time_left + game.elapsed, CustomLevel.time_for(data)), "circuito: tiempo límite mal puesto")
	_expect(marble.is_grounded() and marble.global_position.distance_to(game.level.spawn_point) < 3.0,
		"circuito: la canica no espera apoyada en la salida (%s)" % marble.global_position)
	_expect(game.level.chasers.size() == 1 and game.level.goal_center.distance_to(game.level.spawn_point) > 10.0,
		"circuito: falta la bola de acero o la meta")
	game._pause()
	var pause_texts := _texts(game._overlay)
	_expect(pause_texts.has(tr("BACK_TO_EDITOR")) and not pause_texts.has(tr("MAIN_MENU")), "circuito: la pausa no lleva al editor: %s" % [pause_texts])
	game._resume()
	var unlocked_before := GameState.unlocked
	var times_before: Dictionary = GameState.best_times.duplicate()
	game.elapsed = 21.5
	game._finish(true)
	_expect(GameState.editor_draft.data.verified and GameState.editor_draft.data.best == 21.5 and GameState.editor_draft.dirty,
		"circuito: ganar probándolo no lo marca como superado")
	_expect(GameState.unlocked == unlocked_before and GameState.best_times == times_before, "circuito: ganar cambia el progreso del juego")
	game.queue_free()
	await get_tree().process_frame
	GameState.custom = {}
	GameState.editor_draft = {}
	get_tree().paused = false
	Audio.duck_music(false)


## La pantalla de fin de nivel más cargada (4 botones, estrellas y 3 líneas) cabe en 1280x720,
## en todos los idiomas.
func _check_overlay_fits() -> void:
	var holder := Control.new()
	holder.theme = UI.make_theme()
	holder.size = Vector2(1280, 720)
	add_child(holder)
	for locale in TranslationServer.get_loaded_locales():
		TranslationServer.set_locale(locale)
		var subtitle := "%s   ·   %s\n%s  (-0.84)\n%s" % [tr("TIME_FMT") % 123.4, tr("FALLS_FMT") % 12,
			tr("NEW_RECORD"), tr("NEXT_STAR_FMT") % 45.0]
		var buttons := []
		for key in ["NEXT_LEVEL", "RETRY", "WORLD_RANKING", "MENU"]:
			buttons.append([tr(key), func() -> void: pass])
		var overlay := UI.overlay(tr("LEVEL_CLEARED"), subtitle, buttons, UI.stars(3, 64.0))
		holder.add_child(overlay)
		await get_tree().process_frame
		var panel: Control = overlay.get_child(1).get_child(0)
		var need := panel.get_combined_minimum_size()
		if need.y > 720.0 or need.x > 1280.0:
			_failures.append("pantalla de fin de nivel (%s) mide %s y no cabe en 1280x720" % [locale, need])
		overlay.free()
		# Tiempo agotado: 3 botones en una columna, sin estrellas, y el récord con la siguiente estrella.
		subtitle = "%s
%s
%s" % [tr("TRY_AGAIN"), tr("RECORD_FMT") % 123.4, tr("NEXT_STAR_FMT") % 45.0]
		overlay = UI.overlay(tr("TIME_UP"), subtitle, buttons.slice(1))
		holder.add_child(overlay)
		await get_tree().process_frame
		panel = overlay.get_child(1).get_child(0)
		need = panel.get_combined_minimum_size()
		if need.y > 720.0 or need.x > 1280.0:
			_failures.append("pantalla de tiempo agotado (%s) mide %s y no cabe en 1280x720" % [locale, need])
		overlay.free()
		# Pausa: nombre del nivel (todos), su consejo, récord y siguiente estrella, con 3 botones.
		for i in GameState.LEVELS.size():
			var tip_line := ""
			if GameState.LEVELS[i].has("tip"):
				tip_line = "
" + tr(GameState.LEVELS[i].tip)
			subtitle = "%d. %s%s
%s
%s" % [i + 1, tr(GameState.LEVELS[i].name), tip_line, tr("RECORD_FMT") % 123.4,
				tr("NEXT_STAR_FMT") % 45.0]
			var pause_buttons := []
			for key in ["RESUME", "RESTART_LEVEL", "MAIN_MENU"]:
				pause_buttons.append([tr(key), func() -> void: pass])
			overlay = UI.overlay(tr("PAUSE"), subtitle, pause_buttons)
			holder.add_child(overlay)
			await get_tree().process_frame
			panel = overlay.get_child(1).get_child(0)
			need = panel.get_combined_minimum_size()
			if need.y > 720.0 or need.x > 1280.0:
				_failures.append("pausa del nivel %d (%s) mide %s y no cabe en 1280x720" % [i + 1, locale, need])
			overlay.free()
	GameState.apply_language()
	holder.free()


## Todas las pantallas del menú caben en 1280x720 en todos los idiomas (con los botones de
## clasificación y logros visibles, el caso más ancho).
func _check_menu_fits() -> void:
	var menu_scene: PackedScene = load("res://scenes/menu.tscn")
	for locale in TranslationServer.get_loaded_locales():
		TranslationServer.set_locale(locale)
		var menu: Node = menu_scene.instantiate()
		add_child(menu)
		menu._ranking_button.visible = true
		menu._achievements_button.visible = true
		menu._continue_button.visible = true
		menu._continue_button.text = tr("CONTINUE_FMT") % 9
		# El aviso más largo de la pantalla de Wi-Fi.
		menu._net_status.text = tr("NET_VERSION_MISMATCH")
		# La carrera en un circuito del editor con el nombre más largo posible.
		menu._lobby_level.text = tr("RACE_CIRCUIT_FMT") % "W".repeat(CustomLevel.MAX_NAME)
		# Elegir nivel con dos estados: todo bloqueado/sin superar, y todo con récord.
		var saved := [GameState.best_times.duplicate(), GameState.unlocked]
		for full in [false, true]:
			GameState.unlocked = GameState.LEVELS.size() if full else 2
			GameState.best_times = {}
			if full:
				for i in GameState.LEVELS.size():
					GameState.best_times[i] = 123.4
			menu._fill_level_grid()
			menu._fill_ranking_grid()
			menu._fill_skin_grid()
			# Con más de 9 niveles salen flechas y puntos de página: también tienen que caber.
			for pager: Dictionary in menu._pagers:
				for node: Control in [pager.prev, pager.next, pager.dots]:
					node.visible = true
				pager.dots.text = "●  ○  ○"
			await get_tree().process_frame
			for screen_name: String in menu._screens:
				var screen: Control = menu._screens[screen_name]
				var need := (screen.get_child(0) as Control).get_combined_minimum_size()
				if need.y > 720.0 or need.x > 1280.0:
					_failures.append("menú %s (%s) mide %s y no cabe en 1280x720" % [screen_name, locale, need])
		GameState.best_times = saved[0]
		GameState.unlocked = saved[1]
		if locale == TranslationServer.get_loaded_locales()[0]:
			# Esc / B del mando: de Clasificación a Elegir nivel, de ahí al principal, y ahí nada.
			var cancel := InputEventAction.new()
			cancel.action = "ui_cancel"
			cancel.pressed = true
			var path := []
			menu._show("ranking")
			for _i in 3:
				menu._unhandled_input(cancel)
				path.append(menu._current)
			if path != ["levels", "main", "main"]:
				_failures.append("menú: Esc va por %s (debe levels, main, main)" % [path])
			# Teclas 1-9 en Elegir nivel: solo niveles desbloqueados, sin eco ni otras teclas.
			var saved_unlocked := GameState.unlocked
			GameState.unlocked = 2
			var got := []
			for c in [[KEY_1, false], [KEY_2, false], [KEY_3, false], [KEY_KP_2, false], [KEY_1, true], [KEY_A, false]]:
				var k := InputEventKey.new()
				k.physical_keycode = c[0]
				k.pressed = true
				k.echo = c[1]
				got.append(menu._level_for_key(k))
			GameState.unlocked = saved_unlocked
			if got != [0, 1, -1, 1, -1, -1]:
				_failures.append("menú: teclas de nivel dan %s (debe [0, 1, -1, 1, -1, -1])" % [got])
			# Páginas de 9 niveles.
			var pages := [menu.page_count(0), menu.page_count(9), menu.page_count(10), menu.page_count(18),
				menu.page_count(19), menu.page_of(8), menu.page_of(9), menu.page_range(1, 12), menu.page_range(0, 9)]
			if str(pages) != str([1, 1, 2, 2, 3, 0, 1, [9, 12], [0, 9]]):
				_failures.append("menú: cálculo de páginas %s" % [pages])
			var steps := []
			for c in [[JOY_BUTTON_LEFT_SHOULDER, 0], [JOY_BUTTON_RIGHT_SHOULDER, 0], [-1, KEY_PAGEUP], [-1, KEY_PAGEDOWN], [-1, KEY_A]]:
				var ev: InputEvent
				if c[0] >= 0:
					ev = InputEventJoypadButton.new()
					ev.button_index = c[0]
				else:
					ev = InputEventKey.new()
					ev.physical_keycode = c[1]
				ev.pressed = true
				steps.append(menu._page_step(ev))
			if steps != [-1, 1, -1, 1, 0]:
				_failures.append("menú: LB/RB y Re Pág/Av Pág dan %s" % [steps])
			# Con los 9 niveles de ahora: una página, sin flechas, con los 9 en las dos pantallas.
			menu._show("levels")
			menu._set_page(1)
			var cards: int = menu._level_grid.get_child_count()
			var ranking_cards: int = menu._ranking_grid.get_child_count()
			var arrows: bool = menu._pagers[0].prev.visible
			if GameState.LEVELS.size() > 9:
				# Página 2: los niveles del 10 en adelante, con flechas; la tecla 1 es el nivel 10.
				var saved_pages := [GameState.unlocked, menu._level_page]
				GameState.unlocked = GameState.LEVELS.size()
				var wanted := mini(GameState.LEVELS.size() - 9, 9)
				var page2: Array = [menu._level_page, cards, menu._pagers[0].prev.disabled, menu._pagers[0].next.disabled,
					menu._pagers[0].dots.text]
				var key1 := InputEventKey.new()
				key1.physical_keycode = KEY_1
				key1.pressed = true
				page2.append(menu._level_for_key(key1))
				if page2[0] != 1 or page2[1] != wanted or page2[2] or not arrows or page2[5] != 9:
					_failures.append("menú: página 2 = %s, flechas %s" % [page2, arrows])
				menu._set_page(0)
				if menu._level_grid.get_child_count() != 9 or not menu._pagers[0].prev.disabled:
					_failures.append("menú: al volver a la página 1 hay %d tarjetas" % menu._level_grid.get_child_count())
				# Actualización con niveles nuevos: el 10 sale con "¡Nuevo!" solo la primera vez.
				var saved_seen := GameState.levels_seen
				GameState.levels_seen = 9
				menu._show("levels")
				menu._set_page(1)
				var badge_first: bool = menu._level_grid.get_child(0).has_node("NewBadge")
				var seen_after := GameState.levels_seen
				menu._show("levels")
				menu._set_page(1)
				var badge_again: bool = menu._level_grid.get_child(0).has_node("NewBadge")
				if not badge_first or badge_again or seen_after != GameState.LEVELS.size():
					_failures.append("menú: marca de nivel nuevo: primera vez %s, otra vez %s, vistos %d"
						% [badge_first, badge_again, seen_after])
				GameState.levels_seen = saved_seen
				# Con 2 desbloqueados, el 3 dice cómo abrirlo (superar el 2) y el 4 solo "Bloqueado".
				GameState.unlocked = 2
				menu._set_page(0)
				menu._fill_level_grid()
				var next_text: String = (menu._level_grid.get_child(2) as Button).text
				var far_text: String = (menu._level_grid.get_child(3) as Button).text
				if not next_text.ends_with(tr("UNLOCK_BY_FMT") % 2) or not far_text.ends_with(tr("LOCKED")):
					_failures.append("menú: bloqueados dicen %s / %s" % [next_text.replace("\n", " "), far_text.replace("\n", " ")])
				GameState.unlocked = saved_pages[0]
				menu._fill_level_grid()
			if GameState.LEVELS.size() <= 9 and (menu._level_page != 0 or cards != GameState.LEVELS.size()
					or ranking_cards != GameState.LEVELS.size() or arrows):
				_failures.append("menú: con %d niveles, página %d, %d tarjetas (%d en clasificación), flechas %s"
					% [GameState.LEVELS.size(), menu._level_page, cards, ranking_cards, arrows])
			# Intro en el campo de IP intenta unirse (con una IP mala solo avisa; no conecta).
			menu._net_status.text = ""
			menu._ip_edit.text_submitted.emit(" no es una ip ")
			if menu._net_status.text != tr("INVALID_IP"):
				_failures.append("menú: Intro en el campo de IP no hace nada")
		menu.free()
	GameState.apply_language()


## Pantallas de final: superar el nivel 1 dos veces (la segunda sin batir el récord) y agotar
## el tiempo. Comprueba que salen los textos y botones esperados. Nada se guarda (persist=false).
func _check_endings() -> void:
	var gs := GameState
	var saved := [gs.best_times.duplicate(), gs.unlocked, gs.achievements.duplicate()]
	gs.best_times = {}
	gs.unlocked = 1
	for attempt in ["primera", "sin récord", "tiempo"]:
		gs.current_level = 0
		var game: Node = GAME_SCENE.instantiate()
		add_child(game)
		while game.state != game.State.PLAYING:
			await get_tree().physics_frame
		# El récord aparece bajo el contador solo si ya hay uno.
		var has_label: bool = game.has_node("HUD/Root/RecordLabel")
		if has_label != (attempt != "primera"):
			_failures.append("final (%s): etiqueta de récord en el HUD = %s" % [attempt, has_label])
		if has_label:
			# Por debajo del récord la etiqueta sigue viva; al pasarlo, se apaga.
			game.elapsed = 10.0
			game._update_record_label()
			var alive: bool = game._record_label.modulate.a > 0.5
			game.elapsed = 31.0
			game._update_record_label()
			for _i in 40:
				await get_tree().process_frame
			if not alive or game._record_label.modulate.a > 0.5:
				_failures.append("final (%s): la etiqueta de récord no se apaga al pasarlo" % attempt)
		game.elapsed = 30.0 if attempt == "primera" else 55.0
		if attempt == "tiempo":
			# Fantasma de 100 s que avanza 1 m por muestra: debe seguir moviéndose tras el final.
			var samples := PackedFloat32Array()
			for i in 2001:
				samples.append_array([float(i), 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0])
			game._ghost = Ghost.from_samples(samples, SphereMesh.new())
			game.add_child(game._ghost)
		game._finish(attempt != "tiempo")
		for _i in 120:  # el panel aparece a los 1.2-1.4 s
			await get_tree().process_frame
		if AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Audio.MUSIC_BUS)) > -5.0:
			_failures.append("final (%s): la música no baja" % attempt)
		if game._overlay == null:
			_failures.append("final (%s): no aparece el panel" % attempt)
		else:
			var text := _texts(game._overlay)
			var record := tr("RECORD_FMT") % 30.0
			match attempt:
				"primera":
					_expect_end(gs.best_times.get(0) == 30.0, attempt, "no guarda el récord")
					_expect_end(tr("NEXT_LEVEL") in text and tr("RETRY") in text, attempt, "faltan botones: " + str(text))
				"sin récord":
					_expect_end(gs.best_times.get(0) == 30.0, attempt, "un tiempo peor no debe ser récord")
					_expect_end(text.any(func(t: String) -> bool: return record in t and "+25.00" in t), attempt,
						"falta el récord con la diferencia: " + str(text))
					# Con 30 s ya tienes 2 estrellas: la siguiente es la 3.ª (menos de 25 s), no la 2.ª.
					var hint := tr("NEXT_STAR_FMT") % 25.0
					_expect_end(text.any(func(t: String) -> bool: return hint in t), attempt,
						"la siguiente estrella debe contar desde tu mejor marca: " + str(text))
				"tiempo":
					var ghost_x: float = game._ghost.position.x
					_expect_end(ghost_x > 55.0 * Ghost.RATE + 10.0, attempt, "el fantasma se queda congelado (x = %s)" % ghost_x)
					_expect_end(tr("NEXT_LEVEL") in text, attempt, "falta Siguiente nivel (ya desbloqueado)")
					# Igual que en la pausa: recuerda lo que hay que batir.
					var goal := tr("NEXT_STAR_FMT") % 25.0
					_expect_end(text.any(func(t: String) -> bool: return record in t and goal in t), attempt,
						"falta el récord y la siguiente estrella: " + str(text))
		game.queue_free()
		await get_tree().process_frame
	gs.best_times = saved[0]
	gs.unlocked = saved[1]
	gs.achievements = saved[2]
	Audio.duck_music(false)


func _expect_end(condition: bool, attempt: String, what: String) -> void:
	if not condition:
		_failures.append("final (%s): %s" % [attempt, what])


## Textos de todos los Label y Button bajo `node`.
func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child in node.find_children("*", "", true, false):
		if child is Label or child is Button:
			out.append(child.text)
	return out


## Fantasma: lo que se graba es lo que se reproduce, también tras guardarlo y leerlo del disco.
func _check_ghost() -> void:
	var body := Node3D.new()
	add_child(body)
	var recorder := Ghost.Recorder.new()
	recorder.record(0.0, body)
	body.position = Vector3(10, 2, -4)
	recorder.record(1.0, body)
	var ghost := Ghost.from_samples(recorder.samples, SphereMesh.new())
	if ghost == null:
		_failures.append("fantasma: no se crea con una vuelta de 1 s")
	else:
		ghost.seek(0.5 / Ghost.RATE)  # a medio camino entre la 1.ª y la 2.ª muestra
		if not ghost.position.is_equal_approx(Vector3(5, 1, -2)):
			_failures.append("fantasma: no interpola entre muestras (%s)" % ghost.position)
		ghost.seek(99.0)
		if not ghost.position.is_equal_approx(Vector3(10, 2, -4)):
			_failures.append("fantasma: al acabar no se queda en el último punto (%s)" % ghost.position)
		ghost.free()
	# Guardar y leer del disco (en un nivel que no existe, para no tocar los del jugador).
	const TEST_INDEX := 998
	GameState.persist = true
	GameState.save_ghost(TEST_INDEX, recorder.samples)
	GameState.persist = false
	var loaded := GameState.load_ghost(TEST_INDEX)
	DirAccess.remove_absolute(GameState._ghost_path(TEST_INDEX))
	if loaded != recorder.samples:
		_failures.append("fantasma: lo leído del disco no coincide con lo guardado")
	body.free()


## Sonidos: se usan voces libres antes de cortar uno que suena (la fanfarria no se corta).
## Mando: la vibración llega con la fuerza pedida (media si no se dice) y con la duración bien.
func _check_rumble() -> void:
	for c in [[-1.0, Vector2(0.5, 0.25)], [0.4, Vector2(0.4, 0.2)], [3.0, Vector2(1.0, 0.5)]]:
		Audio.rumble(0, 120, c[0])
		var got := Input.get_joy_vibration_strength(0)
		if not got.is_equal_approx(c[1]):
			_failures.append("vibración del mando con amplitud %s: %s" % [c[0], got])
		if not is_equal_approx(Input.get_joy_vibration_duration(0), 0.12):
			_failures.append("vibración del mando dura %s" % Input.get_joy_vibration_duration(0))
	Input.stop_joy_vibration(0)


## Anuncio de sala por Wi-Fi: nombres con "|", espacios o vacíos, y paquetes ajenos o rotos.
func _check_beacon() -> void:
	for c in [["Luis", 2, "Luis"], ["A|B", 3, "A|B"], ["  ", 1, "?"], ["|", 4, "|"],
			["Nombre larguísimo de verdad", 1, "Nombre larguísim"]]:
		var game := Net.parse_beacon(Net.beacon_text(Net.clean_name(c[0]), c[1]))
		if game.get("name") != c[2] or game.get("players") != c[1]:
			_failures.append("anuncio de sala de %s: %s" % [c[0], game])
	for bad in ["", "hola", "OTRO|Luis|2", Net.DISCOVERY_TAG + "|Luis", Net.DISCOVERY_TAG + "|Luis|x",
			Net.DISCOVERY_TAG + "|Luis|0", Net.DISCOVERY_TAG + "|Luis|99"]:
		if not Net.parse_beacon(bad).is_empty():
			_failures.append("anuncio de sala raro aceptado: %s" % bad)


## Estados de canica por red: los normales pasan; NaN, infinitos o rotación nula no.
func _check_net_state() -> void:
	var q := Quaternion.IDENTITY
	if not Net.state_ok(Vector3(1, 2, 3), Vector3.ZERO, q):
		_failures.append("red: un estado normal se descarta")
	for bad in [[Vector3(NAN, 0, 0), Vector3.ZERO, q], [Vector3.ZERO, Vector3(0, INF, 0), q],
			[Vector3.ZERO, Vector3.ZERO, Quaternion(0, 0, 0, 0)], [Vector3.ZERO, Vector3.ZERO, Quaternion(NAN, 0, 0, 1)]]:
		if Net.state_ok(bad[0], bad[1], bad[2]):
			_failures.append("red: estado raro aceptado %s" % [bad])


## Joystick táctil: arrastrar da la dirección (arriba = hacia delante), se limita al radio,
## solo cuenta el primer dedo y al soltar (o al ocultarse con la pausa) vuelve a cero.
func _check_touch_stick() -> void:
	var stick := TouchStick.new()
	stick.size = Vector2(1000, 600)
	var touch := func(index: int, pos: Vector2, pressed: bool) -> void:
		var e := InputEventScreenTouch.new()
		e.index = index
		e.position = pos
		e.pressed = pressed
		stick._gui_input(e)
	var drag := func(index: int, pos: Vector2) -> void:
		var e := InputEventScreenDrag.new()
		e.index = index
		e.position = pos
		stick._gui_input(e)
	touch.call(0, Vector2(300, 300), true)
	drag.call(0, Vector2(300 + TouchStick.RADIUS / 2.0, 300))
	if not stick.vector.is_equal_approx(Vector2(0.5, 0)):
		_failures.append("joystick: a la derecha da %s" % stick.vector)
	drag.call(0, Vector2(300, 300 - TouchStick.RADIUS * 3.0))
	if not stick.vector.is_equal_approx(Vector2(0, 1)):
		_failures.append("joystick: hacia arriba (fuera del radio) da %s" % stick.vector)
	touch.call(1, Vector2(900, 500), true)
	drag.call(1, Vector2(100, 500))
	if not stick.vector.is_equal_approx(Vector2(0, 1)):
		_failures.append("joystick: un segundo dedo lo mueve (%s)" % stick.vector)
	touch.call(1, Vector2(100, 500), false)
	if not stick.is_held():
		_failures.append("joystick: soltar el segundo dedo suelta el primero")
	touch.call(0, Vector2(300, 100), false)
	if stick.is_held() or stick.vector != Vector2.ZERO:
		_failures.append("joystick: al soltar no vuelve a cero")
	touch.call(0, Vector2(300, 300), true)
	drag.call(0, Vector2(400, 300))
	stick._notification(Control.NOTIFICATION_VISIBILITY_CHANGED)
	if stick.vector != Vector2.ZERO:
		_failures.append("joystick: al pausar sigue empujando")
	stick.free()


## Acabados de canica: se abren en orden con las estrellas, todos dan material, uno bloqueado
## no se usa aunque esté elegido, y en red un jugador sin acabado (versión vieja) sale clásico.
func _check_skins() -> void:
	var last := -1
	for i in Skins.count():
		var info: Dictionary = Skins.LIST[i]
		if info.stars <= last or info.stars > GameState.LEVELS.size() * 3 or (i == 0 and info.stars != 0):
			_failures.append("canicas: %s pide %d estrellas" % [info.name, info.stars])
		last = info.stars
		if tr(info.name) == info.name:
			_failures.append("canicas: falta la traducción de %s" % info.name)
		for color: Color in [Skins.solo_color(i), Net.COLORS[1]]:
			var mat := Skins.material(i, color, StandardMaterial3D.new())
			if mat == null or (i in [Skins.STRIPES, Skins.DOTS] and mat.albedo_texture == null):
				_failures.append("canicas: %s sin material" % info.name)
	var between := Skins.unlocked_between(Skins.stars_needed(1) - 1, Skins.stars_needed(2))
	if between != [1, 2] or not Skins.unlocked_between(0, 0).is_empty():
		_failures.append("canicas: se abren %s" % [between])
	var saved := [GameState.best_times.duplicate(), GameState.skin]
	GameState.best_times = {}
	GameState.skin = Skins.count() - 1
	if GameState.current_skin() != Skins.CLASSIC:
		_failures.append("canicas: se usa una bloqueada sin estrellas")
	for i in GameState.LEVELS.size():
		GameState.best_times[i] = 1.0
	if GameState.current_skin() != Skins.count() - 1:
		_failures.append("canicas: con todas las estrellas no se usa la elegida")
	GameState.best_times = saved[0]
	GameState.skin = saved[1]
	var saved_players: Dictionary = Net.players
	Net.players = {5: {name = "viejo", slot = 1}, 6: {name = "raro", slot = 2, skin = 99},
		7: {name = "texto", slot = 3, skin = "x"}, 8: {name = "bien", slot = 0, skin = Skins.METAL}}
	var skins := [Net.skin_of(5), Net.skin_of(6), Net.skin_of(7), Net.skin_of(8), Net.skin_of(42)]
	if skins != [0, 0, 0, Skins.METAL, 0]:
		_failures.append("canicas en red: %s" % [skins])
	Net.players = saved_players


## Anfitrión con una versión con más niveles: no se carga un nivel que no existe; se sale
## de la sala avisando.
func _check_unknown_level() -> void:
	var reasons := []
	var on_left := func(reason: String) -> void: reasons.append(reason)
	Net.left.connect(on_left)
	var level := GameState.current_level
	Net._sync_players({}, GameState.LEVELS.size())
	Net._start_race(-1)
	Net.left.disconnect(on_left)
	if reasons != ["NET_VERSION_MISMATCH", "NET_VERSION_MISMATCH"]:
		_failures.append("red: nivel desconocido da %s" % [reasons])
	if GameState.current_level != level or Net.in_race:
		_failures.append("red: se intenta cargar un nivel que no existe")
	# Carrera en un circuito del editor: llega su código y después el índice (tras los niveles).
	var shared := {name = "Carrera rara", pieces = [{t = "straight", o = ""}, {t = "loop", o = ""}, {t = "right", o = "bumper"}], verified = true, best = 9.9}
	reasons.clear()
	Net.left.connect(on_left)
	Net._use_circuit(CustomLevel.to_code(shared))
	Net._sync_players({}, GameState.LEVELS.size())
	if not reasons.is_empty() or Net.level_index != GameState.LEVELS.size() or Net.circuit.get("pieces", []) != shared.pieces:
		_failures.append("red: no recibe el circuito (%s, %s)" % [reasons, Net.circuit])
	if not Net.prepare_race(GameState.LEVELS.size()) or GameState.custom.get("pieces", []) != shared.pieces 			or GameState.custom.best != 0.0 or GameState.current_level != level or GameState.custom_from_editor:
		_failures.append("red: la carrera en el circuito no se prepara bien: %s" % [GameState.custom])
	# Y al volver a un nivel normal ya no se corre el circuito.
	if not Net.prepare_race(1) or not GameState.custom.is_empty() or GameState.current_level != 1:
		_failures.append("red: tras el circuito, un nivel normal sigue llevando el circuito")
	Net._use_circuit("MR9-xyz")
	Net.left.disconnect(on_left)
	if reasons != ["NET_VERSION_MISMATCH"] or not Net.circuit.is_empty():
		_failures.append("red: un circuito de una versión nueva no avisa: %s" % [reasons])
	Net.in_race = false
	Net.level_index = 0
	GameState.custom = {}
	GameState.current_level = level


## Clasificaciones de Game Center y Play Juegos: sin repetir ni vacías, como mucho una por nivel
## y las mismas en las dos tiendas. Un nivel nuevo puede no tenerla aún (se avisa); hay que
## crearla en las dos consolas. Y cada logro que se desbloquea existe.
func _check_service_ids() -> void:
	for ids in [GameServices.IOS_IDS, GameServices.ANDROID_IDS]:
		var unique := {}
		for id in ids:
			unique[id] = true
		if ids.size() > GameState.LEVELS.size() or unique.size() != ids.size() or unique.has(""):
			_failures.append("clasificaciones: %d identificadores (%d distintos) para %d niveles"
				% [ids.size(), unique.size(), GameState.LEVELS.size()])
	var review_at := GameServices.review_thresholds()
	if review_at.back() != GameState.LEVELS.size() or review_at.front() >= review_at.back():
		_failures.append("valoración: se pide con %s niveles de %d" % [review_at, GameState.LEVELS.size()])
	if GameServices.IOS_IDS.size() != GameServices.ANDROID_IDS.size():
		_failures.append("clasificaciones: %d en iOS y %d en Android" % [GameServices.IOS_IDS.size(), GameServices.ANDROID_IDS.size()])
	for i in GameState.LEVELS.size():
		if not GameServices.has_leaderboard(i):
			print("SMOKE aviso: el nivel %d aún no tiene clasificación en las tiendas" % (i + 1))
	var regex := RegEx.create_from_string(r'GameServices\.unlock\("([a-z_]+)"\)')
	for path in ["res://scripts/game.gd", "res://scripts/net.gd", "res://scripts/menu.gd", "res://scripts/game_services.gd"]:
		for m in regex.search_all(FileAccess.get_file_as_string(path)):
			if not GameServices.ACHIEVEMENTS.has(m.get_string(1)):
				_failures.append("logro desconocido en %s: %s" % [path.get_file(), m.get_string(1)])


## Recién reaparecida, una canica de acero al lado no la persigue; pasado el margen, sí.
func _check_respawn_protection() -> void:
	var marble := Marble.new()
	var chaser := Chaser.new()
	add_child(marble)
	add_child(chaser)
	marble.global_position = Vector3(2, 0, 0)
	var before := chaser._nearest_target()
	marble.respawn(Vector3(2, 0, 0))
	var protected := chaser._nearest_target()
	for _i in int(Marble.RESPAWN_PROTECTION * 60.0) + 5:
		marble._protection = maxf(marble._protection - 1.0 / 60.0, 0.0)
	var after := chaser._nearest_target()
	if absf(Marble.blink_loops() * Marble.BLINK_STEP * 2.0 - Marble.RESPAWN_PROTECTION) > Marble.BLINK_STEP * 2.0:
		_failures.append("el parpadeo al reaparecer (%d ciclos) no dura lo que la protección" % Marble.blink_loops())
	if before == Vector3.INF or protected != Vector3.INF or after == Vector3.INF:
		_failures.append("protección al reaparecer: antes %s, recién reaparecida %s, después %s" % [before, protected, after])
	marble.free()
	chaser.free()
	await get_tree().process_frame


## La catapulta calcula el tiro: integrando la caída con esa velocidad se llega al objetivo.
func _check_catapult_aim() -> void:
	var g := Vector3(0, -9.8, 0)
	var from := Vector3(0, 0.5, 0)
	var to := Vector3(3, 6.5, -20)
	var v := Level.catapult_velocity(from, to, 1.4, g)
	var end := from + v * 1.4 + g * 1.4 * 1.4 / 2.0
	if end.distance_to(to) > 0.01:
		_failures.append("catapulta: el tiro acaba en %s (debe %s)" % [end, to])


## Inclina como el mando: x a la derecha, y hacia delante (la cámara de la prueba mira a -z).
func _steer(v: Vector2) -> void:
	for pair in [["ui_right", v.x], ["ui_left", -v.x], ["ui_up", v.y], ["ui_down", -v.y]]:
		if pair[1] > 0.01:
			Input.action_press(pair[0], minf(pair[1], 1.0))
		else:
			Input.action_release(pair[0])


## Piloto de la espiral del nivel 10 (eje en (37, -84), radio 4): entra, sigue la vuelta a
## unos 7 m/s y al salir empuja hacia las colinas.
func _steer_spiral(p: Vector3, v: Vector3) -> Vector2:
	if (p.x < 36.0 and p.y > -17.3 and p.z > -89.0) or p.y < -30.0:
		return Vector2(1, 0)
	var r := Vector3(p.x - 37.0, 0.0, p.z + 84.0)
	var want := r.cross(Vector3.UP).normalized() * 7.0 + r.normalized() * (4.0 - r.length()) * 2.0
	var push := (want - Vector3(v.x, 0.0, v.z)) * 0.4
	return Vector2(push.x, -push.z).limit_length(1.0)


## Piloto de la curva peraltada del nivel 10: busca unos 5-6 m/s hacia la curva, por el arco
## (centro (76, -96), radio 8) y al salir, hacia la meta (a -x).
func _steer_banked_curve(p: Vector3, v: Vector3) -> Vector2:
	var want := Vector3.RIGHT * 5.0
	if p.x < 76.0 and p.z < -100.0:
		want = Vector3.LEFT * 4.0
	elif p.x >= 76.0 or p.z <= -92.0:
		var r := Vector3(p.x - 76.0, 0.0, p.z + 96.0)
		want = Vector3(r.z, 0.0, -r.x).normalized() * 6.0 + r.normalized() * (8.0 - r.length()) * 2.0
	var push := (want - Vector3(v.x, 0.0, v.z)) * 0.4
	return Vector2(push.x, -push.z).limit_length(1.0)


## Nivel 11 (Looping) a ciegas, tramo a tramo: hacia delante se baja por el tobogán, se pasan
## los dos loopings y se salta el vacío; a la derecha se entra en el embudo y se cae por el
## agujero al tobogán que lleva al cruce; de ahí, el sacacorchos (o el atajo del pilar); la
## subida con barriles, el puente con pistones y los dos saltos hasta la meta. Los loopings
## también tienen que salir sin empujar en la bajada (solo con los aceleradores).
func _check_loop_routes() -> void:
	var level: Level = load("res://levels/level_11.gd").new()
	var marble: Marble = load("res://scenes/marble.tscn").instantiate()
	var camera := Camera3D.new()
	level.marble = marble
	add_child(level)
	level.build()
	add_child(camera)
	add_child(marble)
	marble.camera = camera
	marble.release()
	_loop_level = level
	var goal := level.goal_center
	var on_floor := func(p: Vector3, y: float) -> bool: return absf(p.y - y - 0.5) < 0.15
	var after_loops := func(p: Vector3) -> bool: return p.z < -66.0 and absf(p.x - 6.9) < 4.5 and on_floor.call(p, -15.0)
	var past_loops := func(p: Vector3) -> bool: return p.x > 6.0 and p.z < -47.0 and p.y < -10.0
	var at_meet := func(p: Vector3) -> bool: return p.z < -106.0 and p.x > 28.5 and p.x < 40.0 and on_floor.call(p, -38.4)
	# [nombre, salida, piloto, segundos, comprobación, cuenta para el tiempo]
	var routes := [
		["loopings sin empujar", level.spawn_point, _steer_loop_idle, 16.0, past_loops, false],
		["bajada y loopings", level.spawn_point, _steer_loop_descent, 16.0, after_loops],
		["embudo", Vector3(6.9, -14.5, -70), _steer_loop_funnel, 20.0,
			func(p: Vector3) -> bool: return p.y < -24.9 and p.z < -78.0 and absf(p.x - 22.3) < 2.5],
		["tobogán y sacacorchos", Vector3(22.3, -23.9, -77), _steer_loop_screw, 20.0, at_meet],
		["atajo del pilar", Vector3(22.3, -28.9, -96), _steer_loop_shortcut, 10.0, at_meet, false],
		["barriles y pistones", Vector3(34.3, -37.9, -110.5), _steer_loop_obstacles, 24.0,
			func(p: Vector3) -> bool: return p.z < -156.0 and absf(p.x - 34.3) < 1.5 and p.y > -42.0],
		["saltos", Vector3(34.3, -39.9, -155), _steer_loop_jumps, 14.0,
			func(p: Vector3) -> bool: return Vector2(p.x - goal.x, p.z - goal.z).length() < 3.5 and on_floor.call(p, goal.y)],
	]
	var run_time := 0.0
	for route in routes:
		# Mismo reloj en cada tramo (barriles y pistones): el resultado no depende de lo anterior.
		level._time = 0.0
		marble.respawn(route[1])
		await get_tree().physics_frame
		var reached := false
		var frames := 0
		for _i in int(route[3] * 60.0):
			frames += 1
			_steer(route[2].call(marble.global_position, marble.linear_velocity))
			await get_tree().physics_frame
			if _i % 15 == 0 and OS.has_environment("TRACE_ROUTES"):
				print("TRACE %s %.2f %s v=%s" % [route[0], _i / 60.0, marble.global_position.snapped(Vector3.ONE * 0.01), marble.linear_velocity.snapped(Vector3.ONE * 0.1)])
			if route[4].call(marble.global_position):
				reached = true
				break
		_steer(Vector2.ZERO)
		var pos := marble.global_position
		if not reached:
			_failures.append("nivel 11, %s: acaba en %s" % [route[0], pos.snapped(Vector3.ONE * 0.1)])
		else:
			print("SMOKE nivel 11, %s: bien en %.1f s (%s)" % [route[0], frames / 60.0, pos.snapped(Vector3.ONE * 0.1)])
		if route.size() < 6 or route[5]:
			run_time += frames / 60.0
	var stars: Array = GameState.LEVELS[10].stars
	print("SMOKE nivel 11: recorrido en %.1f s (estrellas %s)" % [run_time, stars])
	if run_time > stars[0]:
		_failures.append("nivel 11: el piloto tarda %.1f s, más que las tres estrellas (%s)" % [run_time, stars[0]])
	marble.free()
	camera.free()
	level.free()


## Piloto que lleva la canica hacia `x` (centrada) a la velocidad `speed` en la dirección `dir`.
func _steer_towards(p: Vector3, v: Vector3, x_line: float, dir: Vector3, speed: float, z_line := INF) -> Vector2:
	var want := dir * speed
	if z_line != INF:
		want.z += (z_line - p.z) * 1.5
	else:
		want.x += (x_line - p.x) * 1.5
	var push := (want - Vector3(v.x, 0.0, v.z)) * 0.5
	return Vector2(push.x, -push.z).limit_length(1.0)


## Sin empujar en la bajada: solo hacia delante para salir de la plataforma y luego nada.
func _steer_loop_idle(p: Vector3, v: Vector3) -> Vector2:
	return _steer_towards(p, v, 0.0, Vector3.FORWARD, 6.0) if p.z > -12.0 else Vector2.ZERO


## Bajada y loopings: hacia delante a tope por el tobogán y, dentro de los rizos, sin tocar nada.
func _steer_loop_descent(p: Vector3, v: Vector3) -> Vector2:
	if (p.z < -35.5 and p.z > -40.0 and p.y > -9.6) or (p.z < -45.5 and p.z > -50.5 and p.y > -10.6):
		return Vector2.ZERO
	var x_line := 6.9 if p.x > 5.3 else (3.3 if p.x > 1.8 else 0.0)
	return _steer_towards(p, v, x_line, Vector3.FORWARD, 15.0)


## Embudo: a la derecha hasta saltar dentro, un poco hacia el centro para ir bajando y, al caer
## por el agujero, hacia delante.
func _steer_loop_funnel(p: Vector3, v: Vector3) -> Vector2:
	if p.x < 17.6 and p.y > -16.8:
		return _steer_towards(p, v, 0.0, Vector3.RIGHT, 7.0, -70.0)
	if p.y < -22.0:
		return Vector2(0, 1)
	var to_center := Vector3(22.3 - p.x, 0.0, -75.0 - p.z).normalized() * 0.6
	return Vector2(to_center.x, -to_center.z)


## Tobogán hasta el cruce y, a la derecha, el sacacorchos: dentro de la hélice (eje en
## (31.3, -101), radio 5) va a unos 5,5 m/s pegado al centro de la pista.
func _steer_loop_screw(p: Vector3, v: Vector3) -> Vector2:
	if p.z > -92.5:
		return _steer_towards(p, v, 22.3, Vector3.FORWARD, 7.0)
	if p.x < 31.0 and p.y > -29.6:
		return _steer_towards(p, v, 0.0, Vector3.RIGHT, 6.5, -96.0)
	var rel := Vector3(p.x - 31.3, 0.0, p.z + 101.0)
	if p.y > -38.2 and rel.length() > 2.5 and rel.length() < 8.0:
		var angle := atan2(rel.x, rel.z)
		var want := Vector3(cos(angle), 0.0, -sin(angle)) * 6.5 + rel.normalized() * (5.0 - rel.length()) * 1.5
		var push := (want - Vector3(v.x, 0.0, v.z)) * 0.5
		return Vector2(push.x, -push.z).limit_length(1.0)
	return _steer_towards(p, v, 36.3, Vector3.FORWARD, 4.0)


## Atajo: al trampolín del oeste del cruce y, en el aire o en el pilar, nada (salta solo).
func _steer_loop_shortcut(p: Vector3, v: Vector3) -> Vector2:
	if p.y < -28.8 and p.y > -29.6 and p.z > -99.5:
		return _steer_towards(p, v, 18.3, Vector3.FORWARD, 3.0)
	return Vector2.ZERO


## Barriles y pistones: en la subida va por el carril sin barril cerca (los barriles salen
## cada 2 s alternando carril y bajan 12,4 m en 2,4 s) y, antes del puente, espera parada a que
## se recoja el primer pistón (los tres van en ola verde).
func _steer_loop_obstacles(p: Vector3, v: Vector3) -> Vector2:
	var t := _loop_level._time
	if p.z < -137.5 and p.z > -141.5:
		var cycle := fposmod(t / 2.6, 1.0)
		if (cycle < 0.62 or cycle > 0.8) and p.z > -140.0:
			return _steer_towards(p, v, 34.3, Vector3.FORWARD, 0.0, -139.5)
	var x_line := 34.3
	if p.z > -137.0 and p.z < -118.0:
		var climbed := clampf(-124.5 - p.z, 0.0, 12.0)
		var lanes := [35.5, 33.1]
		var danger := [false, false]
		for lane in 2:
			var u := fposmod(t - lane * 2.0, 4.0)
			if u < 2.4:
				var gap := (12.0 - 5.2 * u) - climbed
				danger[lane] = gap > -0.8 and gap < 7.0
		var current := 0 if p.x > 34.3 else 1
		x_line = lanes[current] if not danger[current] or danger[1 - current] else lanes[1 - current]
	return _steer_towards(p, v, x_line, Vector3.FORWARD, 6.5)


func _steer_loop_jumps(p: Vector3, v: Vector3) -> Vector2:
	return _steer_towards(p, v, 34.3, Vector3.FORWARD, 9.0)


## Nivel 10 (Montaña rusa) recorrido a ciegas, tramo a tramo: inclinando hacia delante se baja
## por el tobogán, se pasa el trampolín y la catapulta te sube; el medio tubo te deja abajo, la
## espiral (o el atajo) en las colinas, y siguiendo la curva peraltada se llega a la meta.
func _check_coaster_routes() -> void:
	var level: Level = load("res://levels/level_10.gd").new()
	var marble: Marble = load("res://scenes/marble.tscn").instantiate()
	var camera := Camera3D.new()
	level.marble = marble
	add_child(level)
	level.build()
	add_child(camera)
	add_child(marble)
	marble.camera = camera
	marble.release()
	var goal := level.goal_center
	var marks := level.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return n.has_meta("catapult_target"))
	if marks.size() != 2 or (marks[0] as Node3D).position.distance_to(Vector3(0, -8.95, -86)) > 0.01:
		_failures.append("catapulta: la diana del aterrizaje no está donde cae (%s)" % [marks])
	# El arco de puntos sube y baja: el punto más alto queda por encima de la salida y de la diana.
	var arc := level.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return n.has_meta("catapult_arc"))
	var top := -INF
	for d: Node3D in arc:
		top = maxf(top, d.position.y)
	if arc.size() != 2 * (Level.CATAPULT_DOTS - 1) or top < -8.4:
		_failures.append("catapulta: arco de %d puntos, el más alto a %.1f" % [arc.size(), top])
	# [nombre, salida, acción, segundos, comprobación]
	var routes := [
		["tobogán, trampolín y catapulta", Vector3(0, 1, -7), "ui_up", 12.0,
			func(p: Vector3) -> bool: return p.z < -83.5 and p.y > -9.6 and absf(p.x) < 4.0],
		["catapulta", Vector3(0, -14, -62), "ui_up", 6.0,
			func(p: Vector3) -> bool: return p.z < -83.5 and p.y > -9.6 and absf(p.x) < 4.0],
		["medio tubo", Vector3(2, -8, -88), "ui_right", 8.0,
			func(p: Vector3) -> bool: return p.distance_to(Vector3(28, -16.5, -88)) < 3.5 and p.y > -17.6],
		# Espiral: un empujón para entrar y luego la gravedad la baja sola.
		["espiral", Vector3(28, -16, -88), _steer_spiral, 14.0,
			func(p: Vector3) -> bool: return p.x > 43.0 and p.y > -30.7 and absf(p.z + 89.0) < 5.0],
		# Atajo por el puente estrecho: la catapulta te deja en las colinas (alternativa a la espiral).
		["atajo", Vector3(28, -16, -89), "ui_up", 8.0,
			func(p: Vector3) -> bool: return p.x > 42.0 and p.x < 50.0 and absf(p.z + 89.0) < 5.0 and p.y > -30.7 and p.y < -30.0],
		["colinas", Vector3(44, -30, -88), "ui_right", 8.0,
			func(p: Vector3) -> bool: return p.x > 69.0 and p.y > -30.7 and absf(p.z + 88.0) < 4.0],
		["curva peraltada", Vector3(70, -30, -88), _steer_banked_curve, 14.0,
			func(p: Vector3) -> bool: return Vector2(p.x - goal.x, p.z - goal.z).length() < 3.5 and absf(p.y - goal.y - 0.5) < 0.15],
	]
	# Tiempo del recorrido entero (sin el tramo "catapulta", que repite parte del primero, ni el
	# atajo, que es la alternativa a la espiral).
	var run_time := 0.0
	for route in routes:
		marble.respawn(route[1])
		await get_tree().physics_frame
		if route[2] is String and route[2] != "":
			Input.action_press(route[2])
		var reached := false
		var frames := 0
		for _i in int(route[3] * 60.0):
			frames += 1
			if route[2] is Callable:
				_steer(route[2].call(marble.global_position, marble.linear_velocity))
			await get_tree().physics_frame
			if (_i % 15 == 0 or (marble.global_position.z < -32.0 and marble.global_position.z > -41.0 and marble.global_position.x < 2.0)) and OS.has_environment("TRACE_ROUTES"):
				print("TRACE %s %.2f %s v=%s suelo=%s" % [route[0], _i / 60.0, marble.global_position.snapped(Vector3.ONE * 0.01), marble.linear_velocity.snapped(Vector3.ONE * 0.1), marble.is_grounded()])
			if route[4].call(marble.global_position):
				reached = true
				break
		if route[2] is String and route[2] != "":
			Input.action_release(route[2])
		elif route[2] is Callable:
			_steer(Vector2.ZERO)
		var pos := marble.global_position
		if not reached:
			_failures.append("nivel 10, %s: acaba en %s" % [route[0], pos.snapped(Vector3.ONE * 0.1)])
		else:
			print("SMOKE nivel 10, %s: bien en %.1f s (%s)" % [route[0], frames / 60.0, pos.snapped(Vector3.ONE * 0.1)])
		if route[0] != "catapulta" and route[0] != "atajo":
			run_time += frames / 60.0
	# Las tres estrellas, a tiro: a ciegas (sin atajos ni girar bien) ya se baja de su tiempo.
	var stars: Array = GameState.LEVELS[9].stars
	print("SMOKE nivel 10: recorrido a ciegas en %.1f s (estrellas %s)" % [run_time, stars])
	if run_time > stars[0]:
		_failures.append("nivel 10: a ciegas tarda %.1f s, más que las tres estrellas (%s)" % [run_time, stars[0]])
	marble.free()
	camera.free()
	level.free()


## Estela de velocidad: sale yendo deprisa y no parada ni recién reaparecida.
func _check_speed_trail() -> void:
	var marble: Marble = load("res://scenes/marble.tscn").instantiate()
	add_child(marble)
	await get_tree().physics_frame
	var still := marble.is_trailing()
	marble.linear_velocity = Vector3(12, 0, 0)
	await get_tree().physics_frame
	var fast := marble.is_trailing()
	marble.respawn(Vector3(0, 5, 0))
	await get_tree().physics_frame
	var respawned := marble.is_trailing()
	if still or not fast or respawned:
		_failures.append("estela: parada %s, deprisa %s, al reaparecer %s" % [still, fast, respawned])
	# Polvo al aterrizar fuerte: sale bajo la canica, en el nivel, y se borra solo al acabar.
	var cloud := marble.puff(12.0)
	var under := cloud.global_position.distance_to(marble.global_position + Vector3(0, -0.4, 0)) < 0.01
	if cloud.get_parent() != self or not cloud.emitting or not under or not cloud.one_shot:
		_failures.append("polvo: padre %s, emitiendo %s, debajo %s" % [cloud.get_parent(), cloud.emitting, under])
	for _i in 40:
		await get_tree().physics_frame
	if is_instance_valid(cloud) and not cloud.is_queued_for_deletion():
		_failures.append("polvo: la nube no se borra al acabar")
	marble.free()


func _check_voices() -> void:
	var sound_was: bool = GameState.sound_on
	GameState.sound_on = true
	for v in Audio._voices:
		v.stop()
	Audio.play("win")
	var win_voice: AudioStreamPlayer = null
	for v in Audio._voices:
		if v.playing:
			win_voice = v
	if win_voice == null:
		print("SMOKE aviso: sin audio en este modo, no se comprueban las voces")
	else:
		# Llena las demás voces, libera una y suena otro golpe: por turno tocaría la fanfarria.
		for _i in Audio.VOICES - 1:
			Audio.play("tick", -80.0)
		for v in Audio._voices:
			if v != win_voice:
				v.stop()
				break
		Audio.play("tick", -80.0)
		if win_voice.stream != Audio.SOUNDS["win"] or not win_voice.playing:
			_failures.append("sonido: la fanfarria se corta aunque hay voces libres")
	for v in Audio._voices:
		v.stop()
	# Un nombre que no existe no rompe nada (ni cambia la música que suena).
	var music_before: String = Audio._music_name
	Audio.play("no_existe")
	Audio.play_music("no_existe")
	if Audio._music_name != music_before:
		_failures.append("sonido: una música desconocida cambia la actual")
	GameState.sound_on = sound_was


## Fantasmas con datos rotos (cortados, NaN, rotación nula) se descartan en vez de dar errores.
func _check_bad_ghost() -> void:
	var good := PackedFloat32Array([0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1])
	var mesh := SphereMesh.new()
	var ghost := Ghost.from_samples(good, mesh)
	if ghost == null:
		_failures.append("fantasma: uno válido se descarta")
	else:
		ghost.free()
	var cut := good.slice(0, 12)
	var nan := good.duplicate()
	nan[9] = NAN
	var zero_rot := good.duplicate()
	zero_rot[14] = 0.0
	for bad: PackedFloat32Array in [cut, nan, zero_rot]:
		var g := Ghost.from_samples(bad, mesh)
		if g != null:
			_failures.append("fantasma: se acepta uno roto (%d datos)" % bad.size())
			g.free()


## Opciones con tipos equivocados en el archivo: se ignoran (sin error) y lo válido se carga.
func _check_bad_options() -> void:
	var gs := GameState
	var fields := ["unlocked", "best_times", "achievements", "resets", "review_stage", "tilt_degrees",
		"tilt_custom", "invert_x", "invert_y", "show_debug", "show_ghost", "music_on", "sound_on",
		"vibration_on", "player_name", "language", "last_ip", "levels_seen", "camera_shake", "skin", "touch_stick"]
	var saved := {}
	for f in fields:
		var v: Variant = gs.get(f)
		saved[f] = v.duplicate() if v is Dictionary or v is Array else v
	gs.music_on = true
	gs.player_name = "Ana"
	var cfg := ConfigFile.new()
	cfg.set_value("progreso", "desbloqueados", "muchos")
	cfg.set_value("progreso", "logros", ["first_win", 7])
	cfg.set_value("opciones", "inclinacion", 90)
	cfg.set_value("opciones", "musica", "no")
	cfg.set_value("opciones", "nombre", 42)
	cfg.set_value("opciones", "idioma", "klingon")
	cfg.set_value("opciones", "canica", 99)
	cfg.set_value("opciones", "invertir_x", true)
	cfg.set_value("opciones", "ultima_ip", "999.1.2.3")
	gs._apply_config(cfg)
	# Sin "niveles_vistos" (partida de antes de la marca de nuevo) cuenta como 9 niveles vistos.
	var got := [gs.unlocked, gs.achievements, gs.tilt_degrees, gs.music_on, gs.player_name, gs.language, gs.invert_x, gs.last_ip, gs.levels_seen, gs.skin]
	var want := [1, ["first_win"], 35.0, true, "Ana", "", true, "", GameState.LEVELS_BEFORE_SEEN, 0]
	cfg.set_value("opciones", "ultima_ip", "192.168.1.20")
	gs._apply_config(cfg)
	if gs.last_ip != "192.168.1.20":
		_failures.append("opciones: la última IP buena no se carga (%s)" % gs.last_ip)
	if str(got) != str(want):
		_failures.append("opciones dañadas: se cargan %s (debe %s)" % [got, want])
	for f in fields:
		if f == "achievements":
			gs.achievements.assign(saved[f])
		else:
			gs.set(f, saved[f])


## Continuar: primero el nivel sin superar; con todos superados, el primero sin 3 estrellas.
func _check_suggested() -> void:
	var gs := GameState
	var saved := [gs.best_times.duplicate(), gs.unlocked, gs.current_level]
	var n: int = gs.LEVELS.size()
	gs.best_times = {0: 1.0, 1: 1.0}
	gs.unlocked = 3
	if gs.suggested_level() != 2:
		_failures.append("continuar: con 2 superados sugiere %d (debe 2)" % gs.suggested_level())
	gs.unlocked = n
	for i in n:
		gs.best_times[i] = 1.0  # 3 estrellas
	gs.best_times[4] = 9999.0  # 1 estrella
	gs.current_level = 7
	if gs.suggested_level() != 4:
		_failures.append("continuar: con todo superado sugiere %d (debe 4, sin 3 estrellas)" % gs.suggested_level())
	gs.best_times[4] = 1.0
	if gs.suggested_level() != 7:
		_failures.append("continuar: con todo a 3 estrellas sugiere %d (debe el último jugado)" % gs.suggested_level())
	gs.best_times = saved[0]
	gs.unlocked = saved[1]
	gs.current_level = saved[2]


## Un archivo guardado con basura no rompe nada: solo se cargan los récords válidos.
func _check_bad_save() -> void:
	var saved: Dictionary = GameState.best_times.duplicate()
	var cfg := ConfigFile.new()
	cfg.set_value("records", "0", 31.5)
	cfg.set_value("records", "1", 40)
	cfg.set_value("records", "99", 10.0)
	cfg.set_value("records", "-1", 10.0)
	cfg.set_value("records", "abc", 10.0)
	cfg.set_value("records", "2", "rapido")
	cfg.set_value("records", "3", 0.0)
	GameState._read_records(cfg)
	if GameState.best_times != {0: 31.5, 1: 40.0}:
		_failures.append("guardado dañado: se cargan %s" % GameState.best_times)
	GameState.total_stars()  # no debe salirse de la lista de niveles
	GameState.best_times = saved


## WASD mueve como las flechas (por posición física) y en diagonal no va más rápido.
func _check_wasd() -> void:
	var marble := Marble.new()
	if marble._wasd() != Vector2.ZERO:
		_failures.append("WASD: hay movimiento sin pulsar nada")
	for code in [KEY_W, KEY_D]:
		_press(code, true)
	var v: Vector2 = marble._wasd()
	if not v.is_equal_approx(Vector2(1, 1).normalized()):
		_failures.append("WASD: W+D da %s" % v)
	for code in [KEY_W, KEY_D]:
		_press(code, false)
	_press(KEY_S, true)
	if not marble._wasd().is_equal_approx(Vector2(0, -1)):
		_failures.append("WASD: S da %s" % marble._wasd())
	_press(KEY_S, false)
	marble.free()


## Stick: media palanca ya mueve (con ui_* no hacía nada), en reposo no, y a fondo da 1.
func _check_stick() -> void:
	var marble := Marble.new()
	var cases := [[Vector2(0, 0), 0.0, 0.0], [Vector2(0.1, 0), 0.0, 0.0], [Vector2(0.4, 0), 0.05, 0.5],
		[Vector2(1, 0), 0.99, 1.01], [Vector2(0, -1), 0.99, 1.01]]
	for c in cases:
		_tilt_stick(c[0])
		var v: Vector2 = marble._stick(0)
		if v.length() < c[1] or v.length() > c[2]:
			_failures.append("stick %s da %s" % [c[0], v])
	_tilt_stick(Vector2(0, -1))
	if marble._stick(0).y <= 0.0:
		_failures.append("stick hacia arriba no va hacia delante: %s" % marble._stick(0))
	_tilt_stick(Vector2.ZERO)
	marble.free()


func _tilt_stick(v: Vector2) -> void:
	for axis in [[JOY_AXIS_LEFT_X, v.x], [JOY_AXIS_LEFT_Y, v.y]]:
		var motion := InputEventJoypadMotion.new()
		motion.device = 0
		motion.axis = axis[0]
		motion.axis_value = axis[1]
		Input.parse_input_event(motion)
	Input.flush_buffered_events()


func _press(code: Key, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.pressed = pressed
	Input.parse_input_event(key)
	Input.flush_buffered_events()


## Cámara: centrada con la canica parada o congelada; se adelanta hacia donde rueda, con tope.
func _check_camera_lead() -> void:
	var camera := MarbleCamera.new()
	var body := RigidBody3D.new()
	camera.target = body
	if camera._lead() != Vector3.ZERO:
		_failures.append("cámara: se adelanta con la canica parada")
	body.linear_velocity = Vector3(4, -9, 0)
	var lead := camera._lead()
	if not lead.is_equal_approx(Vector3(4 * camera.lead_time, 0, 0)):
		_failures.append("cámara: adelanto incorrecto (%s); no debe contar la velocidad vertical" % lead)
	body.linear_velocity = Vector3(0, 0, -100)
	if camera._lead().length() > camera.max_lead + 0.001:
		_failures.append("cámara: el adelanto pasa del máximo")
	body.freeze = true
	if camera._lead() != Vector3.ZERO:
		_failures.append("cámara: se adelanta con la canica congelada (salida, meta)")
	# Temblor: dentro del tope mientras dura y vuelve a cero sin dejar la cámara desplazada.
	camera.target = null
	camera.shake(1.0)
	var moved := false
	for i in 30:
		camera._process(1.0 / 60.0)
		moved = moved or camera.h_offset != 0.0 or camera.v_offset != 0.0
		if absf(camera.h_offset) > camera.max_shake or absf(camera.v_offset) > camera.max_shake:
			_failures.append("cámara: el temblor pasa del tope")
			break
	if not moved:
		_failures.append("cámara: shake() no mueve la cámara")
	if camera.h_offset != 0.0 or camera.v_offset != 0.0:
		_failures.append("cámara: el temblor no se apaga (%s, %s)" % [camera.h_offset, camera.v_offset])
	# Zoom con la velocidad: igual parado y despacio, más lejos deprisa, con tope.
	var zooms := [camera.zoom_for(0.0), camera.zoom_for(camera.zoom_from), camera.zoom_for(12.0), camera.zoom_for(40.0)]
	if zooms[0] != camera._base_size or zooms[1] != zooms[0] or zooms[2] <= zooms[0] 			or not is_equal_approx(zooms[3], camera._base_size + camera.speed_zoom):
		_failures.append("cámara: zoom con la velocidad %s" % [zooms])
	# Con la opción de temblor quitada, shake() no hace nada.
	GameState.camera_shake = false
	camera.shake(1.0)
	camera._process(1.0 / 60.0)
	GameState.camera_shake = true
	if camera.h_offset != 0.0 or camera.v_offset != 0.0:
		_failures.append("cámara: tiembla con la opción de temblor quitada")
	camera.free()
	body.free()


func _expect(condition: bool, what: String) -> void:
	if not condition:
		_failures.append("nube: " + what)


## Mezcla del progreso de la nube (GameState.merge_cloud) con casos típicos y datos raros.
func _check_cloud_merge() -> void:
	var gs := GameState
	var saved := [gs.best_times.duplicate(), gs.achievements.duplicate(), gs.resets, gs.unlocked]
	gs.best_times = {0: 30.0, 1: 50.0}
	gs.achievements = ["a"]
	gs.resets = 0
	gs.unlocked = 3

	var remote := JSON.stringify({resets = 0, times = {"0": 25.0, "1": 60.0, "4": 40.0}, achievements = ["b"]})
	_expect(gs.merge_cloud(remote), "una mezcla con mejoras debería cambiar algo")
	_expect(is_equal_approx(gs.best_times[0], 25.0), "se queda con el mejor tiempo (nivel 1)")
	_expect(is_equal_approx(gs.best_times[1], 50.0), "no empeora un récord local (nivel 2)")
	_expect(gs.best_times.has(4) and gs.unlocked == 6, "un nivel nuevo de la nube desbloquea el siguiente")
	_expect(gs.achievements.has("a") and gs.achievements.has("b"), "une los logros")
	_expect(not gs.merge_cloud(remote), "mezclar dos veces lo mismo no cambia nada")

	_expect(not gs.merge_cloud("no es json"), "ignora texto que no es JSON")
	_expect(not gs.merge_cloud("[1, 2]"), "ignora JSON que no es un diccionario")
	gs.merge_cloud(JSON.stringify({resets = 0, times = {"x": 1.0, "99": 1.0, "2": -5.0}}))
	_expect(not gs.best_times.has(2) and not gs.best_times.has(99) and is_equal_approx(gs.best_times[0], 25.0),
		"ignora niveles inexistentes, claves no numéricas y tiempos no positivos")

	# Reinicio en otro aparato: se borran los récords de aquí y se adoptan los de la nube.
	gs.merge_cloud(JSON.stringify({resets = 1, times = {"0": 33.0}}))
	_expect(gs.resets == 1 and gs.best_times.size() == 1 and is_equal_approx(gs.best_times[0], 33.0),
		"un reinicio más reciente en la nube manda")
	_expect(gs.achievements.has("a"), "los logros sobreviven al reinicio")
	# Datos viejos (de antes del reinicio de aquí): no deben resucitar récords.
	_expect(not gs.merge_cloud(JSON.stringify({resets = 0, times = {"0": 10.0}})), "ignora récords anteriores al reinicio")

	gs.best_times = saved[0]
	gs.achievements = saved[1]
	gs.resets = saved[2]
	gs.unlocked = saved[3]


func _check_level(index: int) -> void:
	GameState.current_level = index
	var game: Node = GAME_SCENE.instantiate()
	add_child(game)
	var marble: Marble = game.marble
	if index == 0:
		# Sin sensor (PC, prueba sin cabeza) no tiene sentido el botón de recalibrar.
		await get_tree().process_frame
		if game.calibrate_button.visible:
			_failures.append("sin sensor no debe salir el botón de recalibrar")
		# Confeti en la meta: sale de la meta, de una vez, y se borra solo.
		var burst: CPUParticles3D = game._confetti(game.level.goal_center)
		if not burst.one_shot or not burst.emitting or burst.get_parent() != game.level 				or burst.global_position.distance_to(game.level.goal_center) > 1.0:
			_failures.append("confeti: no sale de la meta")
		burst.free()
		# Punto de control: anillo solo si cambia el sitio y no es la salida.
		var saved_state: int = game.state
		game.state = game.State.PLAYING
		var flashes := func() -> int:
			return game.level.find_children("*", "MeshInstance3D", true, false).filter(
				func(n: Node) -> bool: return n.has_meta("checkpoint_flash") and not n.is_queued_for_deletion()).size()
		var start: Vector3 = game.level.spawn_point
		game._on_checkpoint(start)
		var at_start: int = flashes.call()
		game._on_checkpoint(start + Vector3(0, 0, -10))
		var moved: int = flashes.call()
		game._on_checkpoint(start + Vector3(0, 0, -10))
		var same: int = flashes.call()
		game.state = saved_state
		if at_start != 0 or moved != 1 or same != 1 or game.respawn_point != start + Vector3(0, 0, -10):
			_failures.append("punto de control: anillos en salida %d, al cambiar %d, mismo sitio %d" % [at_start, moved, same])
		game.respawn_point = start
		# El contador redondea hacia arriba: rojo solo cuando ya marca menos de 10.
		# Pista al salir: en el PC (sin sensor) la del ratón; en carrera ninguna.
		if game._start_hint() != "
" + tr("MOUSE_HINT"):
			_failures.append("nivel 1: falta la pista del ratón al salir")
		game.race = true
		if game._start_hint() != "":
			_failures.append("nivel 1: en carrera no debe haber pista")
		game.race = false
		# Consejo de nivel: el del nivel 10 sale hasta superarlo; un nivel sin consejo, nada.
		var saved_best: Dictionary = GameState.best_times.duplicate()
		GameState.best_times.erase(9)
		GameState.current_level = 9
		var tip_before: String = game._start_hint()
		GameState.best_times[9] = 30.0
		var tip_after: String = game._start_hint()
		GameState.current_level = 0
		GameState.best_times = saved_best
		if tip_before != "\n" + tr("LEVEL_10_TIP") or tip_after != "":
			_failures.append("consejo de nivel: antes %s, después %s" % [tip_before, tip_after])
		# Todos los niveles menos el primero (que explica los controles) llevan consejo traducido.
		for i in range(1, GameState.LEVELS.size()):
			var key: String = GameState.LEVELS[i].get("tip", "")
			if key == "" or tr(key) == key:
				_failures.append("nivel %d: sin consejo (%s)" % [i + 1, key])
		# Los avisos grandes (¡Ya! + pista, nombre del nivel) caben en pantalla en todos los idiomas.
		var label: Label = game.message_label
		for locale in TranslationServer.get_loaded_locales():
			TranslationServer.set_locale(locale)
			var texts: Array[String] = [tr("GO") + "
" + tr("MOUSE_HINT"), tr("GO") + "
" + tr("TILT_HINT"), tr("GO") + "
" + tr("TOUCH_HINT"),
					"%s
3" % tr(GameState.LEVELS[8].name), tr("HOLD_FMT") % 3]
			for level_info: Dictionary in GameState.LEVELS:
				if level_info.has("tip"):
					texts.append(tr("GO") + "
" + tr(level_info.tip))
			for text in texts:
				label.text = text
				label.size = Vector2(label.offset_right - label.offset_left, 0.0)
				var need := Vector2(maxf(label.size.x, label.get_minimum_size().x), label.get_minimum_size().y)
				if need.x > 1280.0 or need.y > 400.0:
					_failures.append("aviso (%s) mide %s y no cabe: %s" % [locale, need, text.replace("
", " / ")])
			# Cabecera ("Nivel N / nombre") y botón de calibrar: ninguno pisa el contador.
			for i in GameState.LEVELS.size():
				game.level_label.text = tr("HUD_LEVEL_FMT") % [i + 1, tr(GameState.LEVELS[i].name)]
				var w: float = game.level_label.get_minimum_size().x
				if game.level_label.offset_left + w > 640.0 - 120.0:
					_failures.append("cabecera (%s) nivel %d mide %.0f px y pisa el contador" % [locale, i + 1, w])
			for key in ["RECALIBRATE", "CALIBRATED"]:
				game.calibrate_button.text = tr(key)
				var bw: float = game.calibrate_button.get_minimum_size().x
				# Crece hacia la izquierda: basta con que no llegue al contador.
				if 1280.0 + game.calibrate_button.offset_right - bw < 640.0 + 120.0:
					_failures.append("botón calibrar (%s) mide %.0f px y pisa el contador" % [locale, bw])
		# Modo espectador (carrera): la barra "< Viendo a ... >" con un nombre largo cabe.
		game._build_spectator_hud()
		var bar: Control = game._spectator_hud[0]
		for locale in TranslationServer.get_loaded_locales():
			TranslationServer.set_locale(locale)
			game._watch_label.text = tr("WATCHING_FMT") % ["WWWWWWWWWWWWWWWW", "  " + tr("AT_GOAL")]
			var bw: float = bar.get_combined_minimum_size().x
			if bw > 1280.0:
				_failures.append("barra de espectador (%s) mide %.0f px y no cabe" % [locale, bw])
		for node in game._spectator_hud:
			node.queue_free()
		game._spectator_hud.clear()
		GameState.apply_language()
		label.visible = false
		var time_before: float = game.time_left
		for case in [[60.0, "60.0", false], [9.96, "10.0", false], [9.9, "9.9", true], [0.04, "0.1", true], [0.0, "0.0", true]]:
			game.time_left = case[0]
			game._update_time_label()
			var red: bool = game.time_label.modulate == Color.RED
			if game.time_label.text != case[1] or red != case[2]:
				_failures.append("contador: con %s muestra %s (rojo %s)" % [case[0], game.time_label.text, red])
		game.time_left = time_before
		# Meta: un bote corto (menos de GOAL_GRACE) no reinicia la cuenta; salir de verdad, sí.
		game.level.marble_on_goal = true
		game._update_goal(1.0)
		game.level.marble_on_goal = false
		game._update_goal(0.1)
		var kept: float = game._goal_hold
		game._update_goal(0.2)
		if not is_equal_approx(kept, 1.0) or game._goal_hold != 0.0:
			_failures.append("meta: tras un bote queda %s (debe 1.0) y al salir %s (debe 0)" % [kept, game._goal_hold])
		# Tiempo agotado aguantando en la meta: la cuenta de la meta termina; fuera, se acabó.
		var time_saved: float = game.time_left
		game.time_left = 0.0
		var up := []
		for c in [[false, 0.0, 0.0], [true, 0.0, 0.0], [false, 1.0, 0.1], [false, 1.0, 0.3]]:
			game.level.marble_on_goal = c[0]
			game._goal_hold = c[1]
			game._off_goal = c[2]
			up.append(game._time_up())
		game.time_left = 5.0
		up.append(game._time_up())
		if up != [true, false, false, true, false]:
			_failures.append("tiempo agotado en la meta: %s (debe [true, false, false, true, false])" % [up])
		game.level.marble_on_goal = false
		game._goal_hold = 0.0
		game._off_goal = 0.0
		game.time_left = time_saved
		# R reinicia al momento, pero no si se mantiene pulsada (eco), con otra tecla ni en carrera.
		var key := InputEventKey.new()
		key.physical_keycode = KEY_R
		key.pressed = true
		if not game._is_quick_restart(key):
			_failures.append("nivel 1: R no reinicia")
		key.echo = true
		var echo_ok: bool = game._is_quick_restart(key)
		key.echo = false
		key.physical_keycode = KEY_T
		var other_ok: bool = game._is_quick_restart(key)
		key.physical_keycode = KEY_R
		game.race = true
		var race_ok: bool = game._is_quick_restart(key)
		game.race = false
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_BACK
		pad.pressed = true
		if not game._is_quick_restart(pad):
			_failures.append("nivel 1: Select/Back del mando no reinicia")
		pad.button_index = JOY_BUTTON_START
		if game._is_quick_restart(pad) or not game._is_joy(pad, JOY_BUTTON_START):
			_failures.append("nivel 1: Start del mando debe pausar, no reiniciar")
		if echo_ok or other_ok or race_ok:
			_failures.append("nivel 1: R reinicia cuando no debe (eco %s, otra tecla %s, carrera %s)" % [echo_ok, other_ok, race_ok])
		# Mandar la app al fondo en la cuenta atrás pausa la partida; al volver sigue.
		for _i in 30:
			await get_tree().physics_frame
		Input.joy_connection_changed.emit(0, false)
		if not get_tree().paused or game._overlay == null:
			_failures.append("nivel 1: no se pausa al desconectarse el mando")
		game._resume()
		game.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		if not get_tree().paused or game._overlay == null:
			_failures.append("nivel 1: no se pausa al ir al fondo en la cuenta atrás")
		var pause_texts := _texts(game._overlay)
		if not pause_texts.any(func(t: String) -> bool: return tr(GameState.LEVELS[0].name) in t):
			_failures.append("nivel 1: la pausa no dice en qué nivel estás: %s" % [pause_texts])
		var music_bus := AudioServer.get_bus_index(Audio.MUSIC_BUS)
		for _i in 30:
			await get_tree().process_frame
		if AudioServer.get_bus_volume_db(music_bus) > -5.0:
			_failures.append("nivel 1: la música no baja en la pausa")
		# Esc / Start con la pausa abierta (el foco está en un botón del panel) reanudan.
		var cancel := InputEventAction.new()
		cancel.action = "ui_cancel"
		cancel.pressed = true
		var focused: Control = get_viewport().gui_get_focus_owner()
		if focused == null or not game._overlay.is_ancestor_of(focused):
			_failures.append("nivel 1: la pausa no pone el foco en un botón")
			game._resume()
		else:
			focused.gui_input.emit(cancel)
			if get_tree().paused or game._overlay != null:
				_failures.append("nivel 1: Esc con la pausa abierta no reanuda")
				game._resume()
		for _i in 30:
			await get_tree().process_frame
		if absf(AudioServer.get_bus_volume_db(music_bus)) > 0.5:
			_failures.append("nivel 1: la música no vuelve a su volumen al reanudar")
	# Cuenta atrás (3 s a 60 fps fijos) y un rato rodando sin tocar nada.
	var frames := 0
	while game.state != game.State.PLAYING and frames < 400:
		await get_tree().physics_frame
		frames += 1
	for _i in FRAMES_AFTER_GO:
		await get_tree().physics_frame
	var level: Level = game.level
	var name := "nivel %d" % (index + 1)
	# Bloques iguales comparten malla (ver Level._add_box).
	var boxes := 0
	var unique := {}
	for node in level.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (node as MeshInstance3D).mesh
		if m is BoxMesh:
			boxes += 1
			unique[m] = true
	print("SMOKE %s: %d bloques, %d mallas" % [name, boxes, unique.size()])
	if boxes > 10 and unique.size() == boxes:
		_failures.append("%s: ningún bloque comparte malla" % name)
	# Canicas de acero y gusanos comparten mallas (ver Chaser._build_shared y Worm._segment_mesh).
	var chaser_meshes := {}
	for chaser in level.chasers:
		for node in chaser.find_children("*", "MeshInstance3D", false, false):
			chaser_meshes[(node as MeshInstance3D).mesh] = true
	if level.chasers.size() > 1 and chaser_meshes.size() > 2:
		_failures.append("%s: las canicas de acero no comparten malla (%d)" % [name, chaser_meshes.size()])
	var worm_meshes := {}
	var worms := level.find_children("*", "Worm", true, false)
	for worm in worms:
		for part in worm.find_children("*", "MeshInstance3D", true, false):
			worm_meshes[part.mesh] = true
	# 9 segmentos + agujero (2) + boca, ojo, pupila, antena y punta.
	if worms.size() > 1 and worm_meshes.size() > Worm.SEGMENTS + 7:
		_failures.append("%s: los gusanos no comparten malla (%d)" % [name, worm_meshes.size()])
	if level.goal_center == Vector3.ZERO or level.goal_center.distance_to(level.spawn_point) < 5.0:
		_failures.append("%s: la meta no está colocada (%s)" % [name, level.goal_center])
	if game.state != game.State.PLAYING:
		_failures.append("%s: no empieza (estado %d)" % [name, game.state])
	elif not marble.is_grounded():
		_failures.append("%s: la canica no está sobre el suelo en %s" % [name, marble.global_position])
	elif marble.global_position.distance_to(level.spawn_point) > 3.0:
		_failures.append("%s: la canica se ha movido sola hasta %s" % [name, marble.global_position])
	elif game._respawns > 0:
		_failures.append("%s: la canica ha reaparecido sin tocar nada" % name)
	elif index == 0:
		# Reaparición: vuelve al punto de control, se apoya y termina visible tras el parpadeo.
		game._respawn("FELL")
		for _i in 90:
			await get_tree().physics_frame
		var mesh: Node3D = marble.get_node("Mesh")
		if not marble.is_grounded() or not mesh.visible or not marble.visible:
			_failures.append("%s: tras reaparecer, suelo=%s visible=%s" % [name, marble.is_grounded(), mesh.visible])
	game.queue_free()
	await get_tree().process_frame
