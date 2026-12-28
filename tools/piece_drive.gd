extends Node
## Prueba de jugabilidad de las piezas del editor: para cada pieza monta el circuito
## [recta, pieza, recta] y un piloto automático lo recorre hasta la meta. Imprime por pieza si
## llega, en cuánto tiempo y cuántas veces se ha caído.
##
## Uso: godot --headless --path . --fixed-fps 60 res://tools/piece_drive.tscn [-- pieza ...]
## Un argumento con comas es un circuito entero (p. ej. "straight,right,loop,straight"); con
## "@N" al final el piloto va a N m/s, con "!" nunca frena (como quien suelta el mando cuando
## va deprisa) y con "+N" espera N s al llegar a la segunda casilla.

const LIMIT := 90.0

var _points: Array[Vector3] = []
var _point := 0
var _game: Node
var _speed := 4.0
## Segundos que espera el piloto al final de la primera pieza antes de seguir.
var _hold := 0.0
## El piloto no frena: si ya va más deprisa de lo que quiere, suelta.
var _no_brake := false


func _ready() -> void:
	GameState.persist = false
	GameState.show_ghost = false
	var only := Array(OS.get_cmdline_user_args())
	var results := []
	for arg: String in only:
		if "," in arg:
			var spec := arg
			var speed := -1.0
			var wait := 0.0
			_no_brake = spec.ends_with("!")
			spec = spec.trim_suffix("!")
			if "+" in spec:
				wait = float(spec.get_slice("+", 1))
				spec = spec.get_slice("+", 0)
			if "@" in spec:
				speed = float(spec.get_slice("@", 1))
				spec = spec.get_slice("@", 0)
			var course: Array = Array(spec.split(",")).map(func(t: String) -> Dictionary: return {t = t, o = ""})
			var clash: int = CustomLevel.layout(course).clash
			if clash >= 0:
				results.append("CIRCUITO %s  CHOCA en la pieza %d" % [arg, clash])
				continue
			results.append(await _drive_course(course, arg, 0.0, wait, speed))
	for piece: String in CustomLevel.PIECES:
		if only.any(func(a: String) -> bool: return "," in a):
			break
		if not only.is_empty() and not piece in only:
			continue
		if piece == "barrels":
			# Los barriles hay que esquivarlos: se prueba a esperar abajo distintos ratos y por
			# cada carril; basta con que alguna forma llegue arriba.
			var passed := ""
			for lane in [1.0, -1.0]:
				for wait in [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0, 5.5]:
					var line: String = await _drive(piece, lane, wait)
					if "OK" in line and passed == "":
						passed = line + "  (carril %+d, espera %.1f s)" % [lane, wait]
			results.append(passed if passed != "" else "PIEZA barrels    FALLA en todos los intentos")
			continue
		results.append(await _drive(piece))
	for line: String in results:
		print(line)
	get_tree().quit()


func _drive(piece: String, lane := 0.0, wait := 0.0) -> String:
	var pieces := [{t = "straight", o = ""}, {t = piece, o = ""}, {t = "straight", o = ""}]
	var line := await _drive_course(pieces, piece, lane, wait, -1.0)
	return line.replace("CIRCUITO", "PIEZA")


func _drive_course(pieces: Array, title: String, lane: float, wait: float, speed: float) -> String:
	var piece: String = pieces[1].t
	for p: Dictionary in pieces:
		if p.t in ["loop", "jump", "catapult"]:
			piece = p.t
	GameState.custom = {name = title, pieces = pieces, verified = false, best = 0.0}
	GameState.custom_from_editor = false
	_game = load("res://scenes/game.tscn").instantiate()
	add_child(_game)
	_points = _route(pieces)
	_point = 0
	if lane != 0.0:
		var side: Vector3 = CustomLevel.layout(pieces).tiles[1].side
		for i in _points.size():
			_points[i] += side * lane
	_hold = wait
	_speed = {"jump": 7.0, "loop": 12.0, "catapult": 6.0}.get(piece, 4.0) if speed < 0.0 else speed
	while _game.state != _game.State.PLAYING:
		await get_tree().physics_frame
	var spent := 0.0
	var last_respawns := 0
	while _game.state == _game.State.PLAYING and spent < LIMIT:
		await get_tree().physics_frame
		spent += 1.0 / 60.0
		# Tras caerse se vuelve a la última plataforma: el piloto retoma desde el punto más cercano.
		if OS.has_environment("DRIVE_TRACE") and int(spent * 60.0) % 15 == 0:
			print("  t=%.2f pos=%s vel=%s punto=%d" % [spent, _game.marble.global_position.snapped(Vector3.ONE * 0.1), _game.marble.linear_velocity.snapped(Vector3.ONE * 0.1), _point])
		if _game._respawns != last_respawns:
			last_respawns = _game._respawns
			_point = _nearest_point(_game.marble.global_position)
	_release()
	var won: bool = _game.state == _game.State.ENDED and _game.level.marble_on_goal
	var line := "CIRCUITO %-10s %s  %.1f s  caídas %d" % [title, "OK  " if won else "FALLA", _game.elapsed, _game._respawns]
	_game.queue_free()
	await get_tree().process_frame
	GameState.custom = {}
	get_tree().paused = false
	return line


func _route(pieces: Array) -> Array[Vector3]:
	var plan := CustomLevel.layout(pieces)
	var points: Array[Vector3] = []
	for tile: Dictionary in plan.tiles:
		if tile.t in ["bank_left", "bank_right"]:
			var toward: Vector3 = CustomLevel.DIRS[tile.out_dir]
			var forward: Vector3 = CustomLevel.DIRS[tile.dir]
			var pivot: Vector3 = tile.entry + toward * CustomLevel.BANK_RADIUS
			for i in range(1, 6):
				var a := PI / 2.0 * i / 6.0
				points.append(pivot - toward * CustomLevel.BANK_RADIUS * cos(a) + forward * CustomLevel.BANK_RADIUS * sin(a))
		elif tile.t == "loop":
			# Recto hacia el rizo: la propia vía lo lleva de lado hasta la salida.
			var f: Vector3 = CustomLevel.DIRS[tile.dir]
			points.append(tile.entry + f * 6.0)
		elif tile.t == "spiral":
			var f: Vector3 = CustomLevel.DIRS[tile.dir]
			var start: Vector3 = tile.entry + f * CustomLevel.TILE
			var r := CustomLevel.LOOP_RADIUS
			for i in range(0, 13):
				var a := TAU * i / 12.0
				points.append(start + tile.side * r + (-tile.side * cos(a) + f * sin(a)) * r + Vector3.DOWN * CustomLevel.SPIRAL_DROP * i / 12.0)
		elif tile.t == "chute":
			points.append_array(CustomLevel.chute_points(tile))
		elif tile.t == "funnel":
			points.append(tile.entry + CustomLevel.DIRS[tile.dir] * 1.5)
			points.append(CustomLevel.funnel_center(tile))
			points.append_array(CustomLevel.funnel_points(tile).slice(4))
		else:
			for c: Vector3 in tile.cells:
				points.append(c)
		points.append(tile.exit)
	points.append(plan.goal.center)
	return points


func _nearest_point(p: Vector3) -> int:
	var best := 0
	for i in _points.size():
		if p.distance_to(_points[i]) < p.distance_to(_points[best]):
			best = i
	return best


func _physics_process(_delta: float) -> void:
	if _game == null or not is_instance_valid(_game) or _game.state != _game.State.PLAYING:
		return
	var m: RigidBody3D = _game.marble
	var target: Vector3 = _points[_point]
	var to := target - m.global_position
	to.y = 0.0
	var last := _point == _points.size() - 1
	var desired := to * 2.0 if last else to.normalized() * _speed
	if _point == 1 and _hold > 0.0:
		_hold -= 1.0 / 60.0
		desired = to * 2.0
		_press_towards(desired, m)
		return
	if not last and to.length() < 1.0:
		_point += 1
	elif not last:
		# Si se ha pasado puntos deprisa (está más cerca de alguno de los siguientes), no vuelve a por ellos.
		for k in range(_point + 1, mini(_point + 4, _points.size())):
			var to_k := _points[k] - m.global_position
			to_k.y = 0.0
			if to_k.length() < to.length() and absf(_points[k].y - m.global_position.y) < 2.0:
				_point = k
				break
	_press_towards(desired, m)


func _press_towards(desired: Vector3, m: RigidBody3D) -> void:
	var vel := m.linear_velocity
	vel.y = 0.0
	if _no_brake and vel.length() > _speed:
		_release()
		return
	var err := desired - vel
	var cam: Camera3D = _game.camera
	var right := cam.global_basis.x
	right.y = 0.0
	var forward := -cam.global_basis.z
	forward.y = 0.0
	_press(clampf(err.dot(right.normalized()) * 1.5, -1, 1), clampf(err.dot(forward.normalized()) * 1.5, -1, 1))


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
