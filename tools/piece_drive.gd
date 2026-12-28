extends Node
## Prueba de jugabilidad de las piezas del editor: para cada pieza monta el circuito
## [recta, pieza, recta] y un piloto automático lo recorre hasta la meta. Imprime por pieza si
## llega, en cuánto tiempo y cuántas veces se ha caído.
##
## Uso: godot --headless --path . --fixed-fps 60 res://tools/piece_drive.tscn [-- pieza ...]
## Un argumento con comas es un circuito entero (p. ej. "straight,right,loop,straight"); con
## "@N" al final el piloto va a N m/s, con "!" nunca frena (como quien suelta el mando cuando
## va deprisa) y con "+N" espera N s al llegar a la segunda casilla.
## "pairs" prueba cada pieza grande delante y detrás de cada pieza; "random:N:L:S" prueba N
## circuitos al azar (semilla S) de L piezas más una recta al principio y otra al final.

const LIMIT := 90.0

var _points: Array[Vector3] = []
## Velocidad a la que va el piloto hacia cada punto (según la pieza a la que pertenece).
var _point_speeds: Array[float] = []
## Pieza (índice y tipo) a la que pertenece cada punto, para decir dónde se cae.
var _point_tiles: Array[String] = []
## Caídas por tipo de pieza en una tanda (pairs o random).
var _falls_by_piece := {}
## Circuitos que no llegan, por la pieza donde estaba al acabarse el tiempo.
var _stuck_by_piece := {}
## Si no es negativa, la velocidad para todo el circuito (argumento "@N").
var _fixed_speed := -1.0
var _point := 0
var _game: Node
var _speed := 4.0
## Segundos que espera el piloto al final de la primera pieza antes de seguir.
var _hold := 0.0
## El piloto no frena: si ya va más deprisa de lo que quiere, suelta.
var _no_brake := false
var _pause := 0.0
## Punto hacia el que ya ha arrancado (no vuelve a esperar por él).
var _committed := -1
var _rng := RandomNumberGenerator.new()
## El menor margen (parte del tiempo límite que sobra) entre los circuitos que llegan.
var _tightest := 1.0


func _ready() -> void:
	GameState.persist = false
	GameState.show_ghost = false
	var only := Array(OS.get_cmdline_user_args())
	var results := []
	for arg: String in only:
		if arg == "pairs" or arg.begins_with("random:"):
			var courses := _pairs() if arg == "pairs" else _random_courses(arg)
			var ok := 0
			var falls := 0
			_falls_by_piece.clear()
			_stuck_by_piece.clear()
			for course: Array in courses:
				var title := ",".join(course.map(func(p: Dictionary) -> String: return p.t))
				var line: String = await _drive_course(course, title, 0.0, 0.0, -1.0)
				print(line)
				if " OK " in line:
					ok += 1
				falls += int(line.get_slice("caídas ", 1).get_slice(" ", 0))
			results.append("RESUMEN %s: %d de %d llegan, %d caídas en total" % [arg, ok, courses.size(), falls])
			results.append("RESUMEN   caídas por pieza: %s" % [_sorted(_falls_by_piece)])
			results.append("RESUMEN   sin llegar, atascado en: %s" % [_sorted(_stuck_by_piece)])
			results.append("RESUMEN   margen mínimo de tiempo: %.0f %%" % [_tightest * 100.0])
			_tightest = 1.0
			continue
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
		if only.any(func(a: String) -> bool: return "," in a or a == "pairs" or a.begins_with("random:")):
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


func _sorted(counts: Dictionary) -> String:
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	return ", ".join(keys.map(func(k: String) -> String: return "%s %d" % [k, counts[k]]))


func _course(types: Array) -> Array:
	return types.map(func(t: String) -> Dictionary: return {t = t, o = ""})


## Cada pieza grande delante y detrás de cada pieza (sin las que chocan).
func _pairs() -> Array:
	var courses := []
	for big: String in CustomLevel.BIG_PIECES:
		for other: String in CustomLevel.PIECES:
			for order in [[big, other], [other, big]]:
				if order[0] == order[1] and order[0] != big:
					continue
				var course := _course(["straight"] + order + ["straight"])
				if CustomLevel.layout(course).clash < 0 and not courses.has(course):
					courses.append(course)
	return courses


## Circuitos al azar que no chocan: pasan por todas las direcciones, alturas y por debajo o por
## encima de otras partes del circuito.
func _random_courses(arg: String) -> Array:
	var count := int(arg.get_slice(":", 1))
	var length := int(arg.get_slice(":", 2))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(arg.get_slice(":", 3))
	var courses := []
	var tries := 0
	while courses.size() < count and tries < count * 500:
		tries += 1
		var types := ["straight"]
		for i in length:
			# Más piezas grandes y curvas de lo que tocaría: son las que se quieren probar.
			var pool: Array = CustomLevel.BIG_PIECES if rng.randf() < 0.4 else CustomLevel.PIECES
			types.append(pool[rng.randi_range(0, pool.size() - 1)])
		types.append("straight")
		var course := _course(types)
		if CustomLevel.layout(course).clash < 0:
			courses.append(course)
	return courses


func _drive(piece: String, lane := 0.0, wait := 0.0) -> String:
	var pieces := [{t = "straight", o = ""}, {t = piece, o = ""}, {t = "straight", o = ""}]
	var line := await _drive_course(pieces, piece, lane, wait, -1.0)
	return line.replace("CIRCUITO", "PIEZA")


func _drive_course(pieces: Array, title: String, lane: float, wait: float, speed: float) -> String:
	GameState.custom = {name = title, pieces = pieces, verified = false, best = 0.0}
	GameState.custom_from_editor = false
	_game = load("res://scenes/game.tscn").instantiate()
	add_child(_game)
	_points = _route(pieces, lane)
	_point = 0
	_hold = wait
	_pause = 0.0
	_committed = -1
	_rng.seed = hash(title)
	_fixed_speed = speed
	while _game.state != _game.State.PLAYING:
		await get_tree().physics_frame
	var spent := 0.0
	var last_respawns := 0
	var course_falls := {}
	while _game.state == _game.State.PLAYING and spent < LIMIT:
		await get_tree().physics_frame
		spent += 1.0 / 60.0
		# Tras caerse se vuelve a la última plataforma: el piloto retoma desde el punto más cercano.
		if OS.has_environment("DRIVE_TRACE") and int(spent * 60.0) % 15 == 0:
			print("  t=%.2f pos=%s vel=%s punto=%d" % [spent, _game.marble.global_position.snapped(Vector3.ONE * 0.1), _game.marble.linear_velocity.snapped(Vector3.ONE * 0.1), _point])
		if _game._respawns != last_respawns:
			var where := _point_tiles[mini(_point, _point_tiles.size() - 1)]
			if OS.has_environment("DRIVE_FALLS"):
				print("  caída en %s" % where)
			var kind := where.get_slice(":", 1) if ":" in where else where
			_falls_by_piece[kind] = _falls_by_piece.get(kind, 0) + 1
			course_falls[where] = course_falls.get(where, 0) + 1
			last_respawns = _game._respawns
			_point = _nearest_point(_game.marble.global_position)
			# Tras caerse espera un rato al azar: si no, llegaría siempre en el mismo momento a
			# las trampas con ritmo (trampillas, plataformas) y se caería una y otra vez igual.
			_pause = _rng.randf_range(0.0, 1.5)
	_release()
	var won: bool = _game.state == _game.State.ENDED and _game.level.marble_on_goal
	if not won:
		var where := _point_tiles[mini(_point, _point_tiles.size() - 1)]
		var kind := where.get_slice(":", 1) if ":" in where else where
		_stuck_by_piece[kind] = _stuck_by_piece.get(kind, 0) + 1
	var limit := CustomLevel.time_for(GameState.custom)
	var line := "CIRCUITO %-10s %s  %.1f s de %.0f  caídas %d" % [title, "OK  " if won else "FALLA", _game.elapsed, limit, _game._respawns]
	if won:
		_tightest = minf(_tightest, (limit - _game.elapsed) / limit)
	if not course_falls.is_empty():
		line += "  [%s]" % _sorted(course_falls)
	if not won:
		line += "  (atascado en %s)" % _point_tiles[mini(_point, _point_tiles.size() - 1)]
	_game.queue_free()
	await get_tree().process_frame
	GameState.custom = {}
	get_tree().paused = false
	return line


## Puntos por los que pasa el piloto. `lane` desplaza de lado los de los barriles (con 0, por
## el carril +1, que es por donde pasan sin esperar).
func _route(pieces: Array, lane := 0.0) -> Array[Vector3]:
	var plan := CustomLevel.layout(pieces)
	var points: Array[Vector3] = []
	_point_speeds.clear()
	_point_tiles.clear()
	for tile: Dictionary in plan.tiles:
		var first := points.size()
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
		if tile.t == "barrels":
			var shift: Vector3 = tile.side * (lane if lane != 0.0 else 1.0)
			for i in range(first, points.size() - 1):
				points[i] += shift
		var speed: float = {"jump": 7.0, "loop": 12.0}.get(tile.t, 4.0)
		for i in points.size() - first:
			_point_speeds.append(speed)
			_point_tiles.append("%d:%s" % [plan.tiles.find(tile), tile.t])
	# Antes de una plataforma móvil o una trampilla se llega despacio al borde, por si hay que
	# esperar (con una cinta empujando, frenar en el último momento no da tiempo).
	for i in range(1, points.size()):
		var kind := _point_tiles[i].get_slice(":", 1)
		if kind in ["moving", "trapdoor"] and _point_tiles[i - 1] != _point_tiles[i] and not _point_tiles[i - 1].ends_with(":" + kind):
			_point_speeds[i - 1] = 1.5
	points.append(plan.goal.center)
	_point_speeds.append(4.0)
	_point_tiles.append("meta")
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
	_speed = _fixed_speed if _fixed_speed >= 0.0 else _point_speeds[_point]
	if _pause > 0.0:
		_pause -= 1.0 / 60.0
		_press_towards(Vector3.ZERO, m)
		return
	# Mira antes de pisar: si el siguiente punto es de una plataforma móvil o una trampilla y
	# ahí no hay suelo, espera (quieto respecto a lo que pisa) a que vuelva.
	var kind := _point_tiles[_point].get_slice(":", 1) if ":" in _point_tiles[_point] else ""
	var wait_trapdoor := false
	# (Solo antes de la primera de una fila: encima de una trampilla no se para a esperar.)
	if kind == "trapdoor" and to.length() > 1.5 and _point > 0 and not _point_tiles[_point - 1].ends_with(":trapdoor"):
		# Como quien mira el parpadeo: entra solo si la trampilla acaba de cerrarse (mismo
		# ritmo que CustomLevel: periodo 3 s, desfase -índice/3).
		var index := int(_point_tiles[_point].get_slice(":", 0))
		var p := fposmod(_game.level._time / 3.0 - index / 3.0, 1.0)
		# Una vez que arranca hacia ella, no se vuelve a parar.
		wait_trapdoor = p > 0.15 and _committed != _point
		if not wait_trapdoor:
			_committed = _point
	if kind == "moving" and to.length() > 0.6 and _point > 0 and _point_tiles[_point - 1] != _point_tiles[_point] 			and not _point_tiles[_point - 1].ends_with(":moving"):
		# Igual con la plataforma móvil: sube solo si acaba de llegar (ritmo de CustomLevel:
		# periodo 6 s, desfase índice/2, parada en el origen el primer 20 % del ciclo).
		var index := int(_point_tiles[_point].get_slice(":", 0))
		var p := fposmod(_game.level._time / 6.0 + index * 0.5, 1.0)
		wait_trapdoor = p > 0.08 and _committed != _point
		if not wait_trapdoor:
			_committed = _point
	if wait_trapdoor or (kind in ["moving", "trapdoor"] and to.length() > 0.6 and not _floor_at(target, m)):
		var hold: Vector3 = m.get("_ground_velocity")
		hold.y = 0.0
		var riding := _point > 0 and _point_tiles[_point - 1].ends_with(":moving") and _point_tiles[_point] == _point_tiles[_point - 1]
		if riding or _point == 0:
			# Encima de la plataforma móvil: quieto respecto a ella, que lo lleva.
			_press_towards(hold - to.normalized() * 0.5, m)
		else:
			# Si no, se espera en el punto anterior (aguantando una cinta o una giratoria).
			# (Un poco antes del punto anterior: no al borde mismo del hueco.)
			var along := _points[_point] - _points[_point - 1]
			along.y = 0.0
			var back := _points[_point - 1] - along.normalized() * 1.2 - m.global_position
			back.y = 0.0
			_press_towards(back * 2.0, m)
		return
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


func _floor_at(point: Vector3, m: RigidBody3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 1.2, point + Vector3.DOWN * 1.5)
	query.exclude = [m.get_rid()]
	return not m.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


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
