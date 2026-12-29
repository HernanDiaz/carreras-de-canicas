class_name CustomLevel
extends Level
## Circuito hecho con el editor: una cadena de piezas sobre una cuadrícula de TILE metros que
## sale de la plataforma de salida y acaba siempre en la meta (que va detrás de la última pieza).
##
## Datos de un circuito (lo que se guarda): {name, pieces = [{t = pieza, o = obstáculo}], verified, best}

## Lado de cada casilla de la cuadrícula (y ancho de la pista).
const TILE := 4.0
## Lo que baja una bajada y sube una subida.
const DROP := 1.5
const RISE := 1.0
## Grosor de las piezas: deja sitio para pasar por debajo de otra parte del circuito.
const THICKNESS := 1.0
## Hueco vertical mínimo entre dos piezas que comparten casilla (la canica mide 1).
const CLEARANCE := 3.0
const MAX_PIECES := 60
const MAX_LEVELS := 30
const MAX_NAME := 24
const BRIDGE_WIDTH := 1.6
## Radio (al centro de la pista) de la curva peraltada: entra y sale por casillas de la cuadrícula.
const BANK_RADIUS := 6.0
## Velocidad que da el salto (hacia delante y hacia arriba): cruza una casilla de vacío.
const JUMP_FORWARD := 6.0
const JUMP_UP := 6.0
## Lo que baja la espiral y el tobogán, y lo que baja el embudo hasta el tobogán de debajo.
const SPIRAL_DROP := 3.0
const FUNNEL_DROP := 6.0
const FUNNEL_RADIUS := 3.5
## Lo que sube la catapulta y la torre (con su ascensor).
const CATAPULT_RISE := 2.0
const TOWER_RISE := 4.0
## Radio del looping y de la espiral.
const LOOP_RADIUS := 2.3
## Velocidad a la que el acelerador de antes del looping pone la canica (la justa para subir,
## llegues como llegues).
const LOOP_SPEED := 14.0
## Lo que tarda en dar la vuelta desde el acelerador (sin mando mientras tanto).
const LOOP_RIDE := 1.3
const SAVE_PATH := "user://circuitos.json"

## Cómo es cada pieza: `len` casillas de largo, `turn` (-1 izquierda, 1 derecha), `rise` lo que
## sube (negativo si baja), `wide` si ocupa también la columna de al lado (la de la curva o, si no
## gira, la de la derecha), `shift` las columnas que se desplaza a la derecha al salir y
## `low`/`high` lo que sobresale por debajo/encima del suelo.
const INFO := {
	"straight": {}, "left": {turn = -1}, "right": {turn = 1},
	"down": {rise = -DROP}, "up": {rise = RISE}, "bridge": {}, "ice": {},
	"waves": {high = 0.5}, "valley": {rise = -DROP, high = 1.0},
	"bank_left": {len = 2, turn = -1, wide = true, low = 1.0, high = 1.0},
	"bank_right": {len = 2, turn = 1, wide = true, low = 1.0, high = 1.0},
	"conveyor": {}, "crumble": {}, "trapdoor": {}, "seesaw": {low = 0.8, high = 0.8}, "turntable": {},
	"moving": {len = 2}, "jump": {len = 2, high = 2.5}, "barrels": {len = 2, rise = 2.0 * RISE, high = 1.2},
	"loop": {len = 2, wide = true, shift = 1, high = 2.0 * LOOP_RADIUS + 1.0},
	"spiral": {len = 2, wide = true, rise = -SPIRAL_DROP, high = 1.0},
	"chute": {len = 2, wide = true, shift = 1, rise = -SPIRAL_DROP, high = 1.8},
	"funnel": {len = 2, wide = true, shift = 1, rise = -FUNNEL_DROP, high = 0.8},
	"catapult": {len = 3, rise = CATAPULT_RISE, high = 3.5},
	"tower": {len = 2, rise = TOWER_RISE, high = 0.6},
}
## Piezas de pista, por pestañas del editor (el orden es el de los botones).
const TRACK_PIECES := ["straight", "left", "right", "down", "up", "bridge", "ice", "waves", "valley", "bank_left", "bank_right"]
const TRAP_PIECES := ["conveyor", "crumble", "trapdoor", "seesaw", "turntable", "moving", "jump", "barrels"]
const BIG_PIECES := ["loop", "spiral", "chute", "funnel", "catapult", "tower"]
const PIECES := ["straight", "left", "right", "down", "up", "bridge", "ice", "waves", "valley", "bank_left", "bank_right",
	"conveyor", "crumble", "trapdoor", "seesaw", "turntable", "moving", "jump", "barrels",
	"loop", "spiral", "chute", "funnel", "catapult", "tower"]

## Piezas planas de una casilla donde cabe casi todo.
const _FLAT := ["straight", "left", "right", "ice", "conveyor"]
## Obstáculos que se pueden poner sobre una pieza ("" = ninguno) y en qué piezas caben.
const OBSTACLES := {
	"": PIECES,
	"bumper": ["straight", "left", "right", "ice"],
	"spinner": ["straight", "left", "right", "ice", "bridge"],
	"chaser": ["straight", "left", "right", "ice"],
	"patroller": _FLAT,
	"worm": ["straight", "left", "right", "ice"],
	"acid": _FLAT,
	"piston": ["straight", "bridge", "ice", "conveyor"],
	"pendulum": ["straight", "bridge", "ice", "conveyor", "down", "up"],
	"crusher": ["straight", "bridge", "ice", "conveyor"],
	"wind": ["straight", "left", "right", "down", "up", "bridge", "ice", "waves", "conveyor", "seesaw"],
	"boost": ["straight", "bridge", "ice"],
}
## Lo que los obstáculos altos sobresalen por encima de la pista (no puede pasar nada por ahí).
const OBSTACLE_HEIGHT := {"pendulum": 4.6, "crusher": 6.0}
## Direcciones de avance: 0 = -z (como sale la canica de la salida), 1 = +x, 2 = +z, 3 = -x.
const DIRS := [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]

var data := {}


func build() -> void:
	add_start()
	var plan := layout(data.get("pieces", []))
	for i in plan.tiles.size():
		_build_tile(plan.tiles[i], i)
	var goal: Dictionary = plan.goal
	add_platform(goal.center, Vector3(TILE, THICKNESS, TILE))
	# Pared al fondo de la meta, más alta que una barandilla: aunque llegues lanzado (al salir
	# de un looping vas a 12 m/s) no te tira.
	var back: Vector3 = DIRS[goal.dir]
	add_block(goal.center + back * (TILE / 2.0 - 0.2) + Vector3.UP * 1.4,
		_oriented(0.4, 1.4, TILE, absf(back.x) > 0.5), S_WALL)
	add_goal(goal.center)


## Segundos que da cada pieza para el tiempo límite (las que no están, PIECE_TIME_DEFAULT).
## Son unas dos veces lo que tarda el piloto automático de tools/piece_drive yendo con calma,
## más lo que hay que esperar: el ascensor de la torre, las plataformas móviles, las
## trampillas o el hueco entre barriles.
const PIECE_TIME_DEFAULT := 4.0
const PIECE_TIME := {
	"bank_left": 7.0, "bank_right": 7.0, "seesaw": 5.0, "turntable": 5.0,
	"trapdoor": 8.0, "moving": 14.0, "jump": 6.0, "barrels": 14.0,
	"loop": 7.0, "spiral": 12.0, "chute": 7.0, "funnel": 8.0, "catapult": 9.0, "tower": 13.0,
}
## Segundos de más por obstáculo: casi todos obligan a esperar el momento de pasar.
const OBSTACLE_TIME_DEFAULT := 2.0
const OBSTACLE_TIME := {"": 0.0, "boost": 0.0, "acid": 1.0, "wind": 1.0}


## Tiempo límite: la suma de lo que da cada pieza y cada obstáculo, más un margen fijo.
static func time_for(level_data: Dictionary) -> float:
	var total := 20.0
	for piece: Dictionary in level_data.get("pieces", []):
		total += PIECE_TIME.get(piece.t, PIECE_TIME_DEFAULT)
		total += OBSTACLE_TIME.get(piece.get("o", ""), OBSTACLE_TIME_DEFAULT)
	return clampf(total, 30.0, 300.0)


static func allows(piece: String, obstacle: String) -> bool:
	return OBSTACLES.has(obstacle) and piece in OBSTACLES[obstacle]


## Coloca las piezas una detrás de otra. Devuelve {tiles, goal, clash}: cada pieza con su
## centro (a ras de suelo), entrada, salida, direcciones y alturas; `clash` es el índice de la
## primera pieza que choca con otra parte del circuito (la meta es el índice pieces.size()), o -1.
static func layout(pieces: Array) -> Dictionary:
	var used := {}
	# La salida (6x6 alrededor del origen) ocupa estas casillas.
	for x in range(-1, 2):
		for z in range(0, 2):
			_occupy(used, Vector2i(x, z), 0.0, 0.0)
	var entry := Vector3(0, 0, -3)
	var dir := 0
	var tiles := []
	var clash := -1
	for i in pieces.size():
		var piece: Dictionary = pieces[i]
		var t: String = piece.t
		var o: String = piece.get("o", "")
		var info: Dictionary = INFO.get(t, {})
		var length: int = info.get("len", 1)
		var turn: int = info.get("turn", 0)
		var forward: Vector3 = DIRS[dir]
		var out_dir := (dir + turn + 4) % 4
		var side: Vector3 = DIRS[(dir + 1) % 4]
		var y_out: float = entry.y + info.get("rise", 0.0)
		# Casillas que ocupa (centros) y punto de salida.
		var cells: Array[Vector3] = []
		var exit: Vector3
		if info.get("wide", false):
			var toward: Vector3 = DIRS[out_dir] if turn != 0 else side
			for f in [2.0, 6.0]:
				for l in [0.0, 4.0]:
					cells.append(entry + forward * f + toward * l)
			if turn != 0:
				exit = entry + forward * BANK_RADIUS + toward * BANK_RADIUS
			else:
				exit = entry + forward * (TILE * length) + side * (TILE * info.get("shift", 0))
		elif turn != 0:
			cells.append(entry + forward * (TILE / 2.0))
			exit = cells[0] + DIRS[out_dir] * (TILE / 2.0)
		else:
			for k in length:
				cells.append(entry + forward * (TILE / 2.0 + TILE * k))
			exit = entry + forward * (TILE * length)
		exit.y = y_out
		var center := Vector3.ZERO
		for c in cells:
			center += c
		center /= cells.size()
		center.y = (entry.y + y_out) / 2.0
		var low: float = minf(entry.y, y_out) - info.get("low", 0.0)
		var high: float = maxf(entry.y, y_out) + info.get("high", 0.0)
		if allows(t, o):
			high += OBSTACLE_HEIGHT.get(o, 0.0)
		var fits := true
		for c in cells:
			fits = _occupy(used, _cell(c), low, high) and fits
		# El pistón asoma por el borde: su caja ocupa la casilla de al lado.
		var piston_side: Vector3 = side * (1.0 if i % 2 == 0 else -1.0)
		if o == "piston" and allows(t, o):
			fits = _occupy(used, _cell(cells[0] + piston_side * TILE), entry.y, entry.y + 2.0) and fits
		if not fits and clash < 0:
			clash = i
		tiles.append({t = t, o = o, center = center, entry = entry, exit = exit, dir = dir, out_dir = out_dir,
			y_in = entry.y, y_out = y_out, cells = cells, side = side, piston_side = piston_side})
		entry = exit
		dir = out_dir
	var goal_center: Vector3 = entry + DIRS[dir] * (TILE / 2.0)
	if not _occupy(used, _cell(goal_center), entry.y, entry.y) and clash < 0:
		clash = pieces.size()
	return {tiles = tiles, goal = {center = goal_center, dir = dir}, clash = clash}


static func _cell(center: Vector3) -> Vector2i:
	return Vector2i(roundi(center.x / TILE), roundi((center.z + 1.0) / TILE))


## Marca la casilla como ocupada entre las alturas `low` y `high`. false si ya había otra pieza
## sin hueco suficiente por encima o por debajo.
static func _occupy(used: Dictionary, cell: Vector2i, low: float, high: float) -> bool:
	var spans: Array = used.get(cell, [])
	var fits := true
	for span: Vector2 in spans:
		if low < span.y + CLEARANCE and span.x < high + CLEARANCE:
			fits = false
	spans.append(Vector2(low, high))
	used[cell] = spans
	return fits


func _build_tile(tile: Dictionary, index: int) -> void:
	var t: String = tile.t
	var center: Vector3 = tile.center
	var entry: Vector3 = tile.entry
	var exit: Vector3 = tile.exit
	var forward: Vector3 = DIRS[tile.dir]
	var side: Vector3 = tile.side
	var cells: Array = tile.cells
	var along_x := absf(forward.x) > 0.5
	var square := Vector3(TILE, THICKNESS, TILE)
	match t:
		"straight":
			add_platform(center, square)
		"ice":
			add_ice_platform(center, square)
		"bridge":
			add_block(center, _oriented(TILE, THICKNESS, BRIDGE_WIDTH, along_x), S_BRIDGE)
		"left", "right":
			add_platform(center, square)
			# Barandillas en la parte de fuera de la curva: al fondo y en el lado contrario a la salida.
			_add_rail(center, tile.dir)
			_add_rail(center, (tile.out_dir + 2) % 4)
		"down", "up":
			add_ramp(entry, exit, TILE, S_RAMP, THICKNESS)
		"waves":
			add_waves(entry, exit, TILE, 1, 0.5)
		"valley":
			# Canal en V que baja: el surco va a la altura de las piezas de antes y de después.
			add_valley(entry + Vector3.UP, exit + Vector3.UP, TILE, 1.0)
		"bank_left", "bank_right":
			_add_banked(tile)
		"conveyor":
			add_conveyor(entry, exit, TILE, 10.0)
		"crumble":
			# Cuatro baldosas que se caen al pisarlas.
			for f in [-1.0, 1.0]:
				for l in [-1.0, 1.0]:
					add_crumble(center + forward * f + side * l, Vector3(1.95, 0.6, 1.95))
		"trapdoor":
			# Cada trampilla se cierra 1 s después que la anterior (lo que se tarda en cruzar una
			# casilla): si hay varias seguidas y entras en la primera recién cerrada, pasas todas.
			add_trapdoor(center, square, 3.0, 1.0, -index / 3.0)
		"seesaw":
			add_seesaw(center, _oriented(TILE, 0.5, 2.4, along_x), forward, 25.0, 2.6, 0.29 * index)
		"turntable":
			add_turntable(center, TILE / 2.0, 40.0 if index % 2 == 0 else -40.0)
		"moving":
			# Va y viene entre las dos casillas: hay que esperarla y bajarse a tiempo. Cada una va
			# medio ciclo por detrás de la anterior: si hay dos seguidas, cuando una llega al
			# final la siguiente la está esperando.
			add_moving_platform(cells[0], cells[1], square, 6.0, 0.5 * index)
		"jump":
			# Se reaparece detrás del lanzador (no encima): si después hay una trampilla o una
			# plataforma móvil, hay que poder esperar el momento antes de saltar.
			add_platform(cells[0], square, S_FLOOR, -forward * 1.4)
			_add_rail(cells[0], (tile.dir + 1) % 4)
			_add_rail(cells[0], (tile.dir + 3) % 4)
			_add_launcher(cells[0] + forward * 0.6, forward)
		"barrels":
			add_ramp(entry, exit, TILE, S_RAMP, THICKNESS)
			add_barrels(exit, entry, TILE, 3.0, 2.6, 0.3 * index, true, 2)
		"loop":
			# Hace falta velocidad para llegar arriba: un acelerador antes del rizo. Debajo de la
			# entrada, una plataforma de toda la anchura: si no subes, vuelves a probar desde aquí.
			add_platform(cells[0] + Vector3.DOWN * 0.02, square, S_FLOOR, -forward * 1.6)
			# Un pelo más alto que lo de alrededor: a la salida, que va deprisa, la canica cae a la
			# pieza siguiente en vez de chocar con su canto (y salir volando).
			add_loop(entry + Vector3.UP * 0.03, forward, LOOP_RADIUS, 3.6, TILE, TILE, 0.9)
			_add_loop_booster(entry + forward * 1.4, forward, side)
		"spiral":
			add_spiral(entry, forward, LOOP_RADIUS, 1.0, SPIRAL_DROP, true, TILE, 2.8)
		"chute":
			# Paredes altas: la S es cerrada y, si llegas lanzado, te subirías por ellas.
			add_chute(PackedVector3Array(chute_points(tile)), 2.8, 1.8)
		"funnel":
			_add_funnel(tile)
		"catapult":
			var landing: Vector3 = cells[2]
			landing.y = tile.y_out
			for c: Vector3 in [cells[0], landing]:
				add_platform(c, square)
				_add_rail(c, (tile.dir + 1) % 4)
				_add_rail(c, (tile.dir + 3) % 4)
			add_catapult(cells[0], landing, 1.3, TILE - 0.4)
		"tower":
			_add_tower(tile, index)
	_add_obstacle(tile, index)


## Línea del tobogán (centro del suelo): baja haciendo una S hasta la columna de la derecha.
static func chute_points(tile: Dictionary) -> Array[Vector3]:
	var forward: Vector3 = DIRS[tile.dir]
	var points: Array[Vector3] = []
	var steps := 24
	for i in steps + 1:
		var t := float(i) / steps
		points.append(tile.entry + forward * (2.0 * TILE * t) + tile.side * (TILE * smoothstep(0.0, 1.0, t))
			+ Vector3.DOWN * (SPIRAL_DROP * t))
	return points


## Centro del embudo (a la altura de la entrada) y línea del tobogán de debajo, al que cae la canica.
static func funnel_center(tile: Dictionary) -> Vector3:
	return tile.entry + DIRS[tile.dir] * TILE + tile.side * (TILE / 2.0)


static func funnel_points(tile: Dictionary) -> Array[Vector3]:
	var forward: Vector3 = DIRS[tile.dir]
	var points: Array[Vector3] = []
	var steps := 16
	for i in steps + 1:
		var t := float(i) / steps
		var along := lerpf(TILE * 0.6, TILE * 2.0, t)
		var lateral := TILE / 2.0 * (1.0 + smoothstep(TILE, TILE * 2.0, along))
		points.append(tile.entry + forward * along + tile.side * lateral + Vector3.DOWN * lerpf(FUNNEL_DROP - 0.6, FUNNEL_DROP, t))
	return points


## Embudo: se entra cayendo desde un saliente, se dan vueltas hasta el agujero y se cae a un
## tobogán con paredes altas que lleva a la columna de la derecha, bastante más abajo.
func _add_funnel(tile: Dictionary) -> void:
	var forward: Vector3 = DIRS[tile.dir]
	var along_x := absf(forward.x) > 0.5
	var entry: Vector3 = tile.entry
	add_block(entry + forward * 0.7, _oriented(1.4, THICKNESS, 3.0, along_x), S_FLOOR)
	var center := funnel_center(tile)
	add_funnel(center + Vector3.DOWN, FUNNEL_RADIUS, 1.0, 2.5, 0.8)
	# Valla alta de cristal por todo el borde menos por donde se entra: aunque llegues deprisa,
	# no sales volando por el otro lado.
	var toward_entry := entry + forward * 1.1 - center
	toward_entry.y = 0.0
	_add_fence(center + Vector3.DOWN * 0.2, FUNNEL_RADIUS, 1.9, atan2(toward_entry.x, toward_entry.z), deg_to_rad(50.0))
	var points := funnel_points(tile)
	add_chute(PackedVector3Array(points), 3.0, 1.5)
	# Tope detrás de donde cae la canica, para que no se salga hacia atrás.
	add_block(points[0] - forward * 0.2 + Vector3.UP * 1.5, _oriented(0.4, 2.0, 3.4, along_x), S_WALL)


## Valla curva de cristal (radio `radius`, desde `base` hasta `height` más arriba) alrededor
## de `center`, con un hueco de `gap` radianes a cada lado del ángulo `open_angle` (0 es +z).
func _add_fence(base: Vector3, radius: float, height: float, open_angle: float, gap: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var steps := 40
	var span := TAU - 2.0 * gap
	var up := Vector3.UP * height
	for k in steps:
		var a0 := open_angle + gap + span * k / steps
		var a1 := open_angle + gap + span * (k + 1) / steps
		var p0 := base + Vector3(sin(a0), 0, cos(a0)) * radius
		var p1 := base + Vector3(sin(a1), 0, cos(a1)) * radius
		var inward := -Vector3(sin((a0 + a1) / 2.0), 0, cos((a0 + a1) / 2.0))
		_add_quad(tool, faces, [p0, p1, p1 + up, p0 + up], inward)
	var body := StaticBody3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = C_CHUTE_WALL
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.emission_enabled = true
	glass.emission = Color(C_CHUTE_WALL, 1.0)
	glass.emission_energy_multiplier = 0.4
	glass.roughness = 0.2
	tool.set_material(glass)
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(instance)
	add_child(body)


## Torre: un ascensor en una caja de paredes altas sube hasta lo alto de la torre de delante.
## Espera abajo; cuando te subes, sube, y arriba espera a que te bajes. Mientras no está abajo,
## una barrera cierra la entrada: no se puede caer por el hueco por llegar a destiempo.
func _add_tower(tile: Dictionary, _index: int) -> void:
	var forward: Vector3 = DIRS[tile.dir]
	var side: Vector3 = tile.side
	var along_x := absf(forward.x) > 0.5
	var cells: Array = tile.cells
	var entry: Vector3 = tile.entry
	var top: Vector3 = cells[1]
	top.y = tile.y_out
	add_platform(top, Vector3(TILE, THICKNESS, TILE), S_TOWER)
	add_tower(top + Vector3.DOWN * THICKNESS, Vector2(TILE, TILE), tile.y_in - 2.0)
	for s in [-1.0, 1.0]:
		add_block(cells[0] + side * (s * (TILE / 2.0 - 0.2)) + Vector3.UP * (TOWER_RISE + 0.6),
			_oriented(TILE, TOWER_RISE + 1.6, 0.4, along_x), S_WALL)
	# Ascensor: de 0,35 m de la entrada hasta casi la torre (delante de la barrera).
	var lift_length := TILE - 0.45
	var lift_width := TILE - 0.9
	var lift_size := _oriented(lift_length, 0.6, lift_width, along_x)
	var lift_top := entry + forward * (0.35 + lift_length / 2.0)
	var lift := AnimatableBody3D.new()
	lift.position = lift_top - Vector3(0, 0.3, 0)
	_add_box(lift, lift_size, S_MOVER)
	add_child(lift)
	# Barrera a la entrada: escondida bajo el suelo mientras el ascensor está abajo.
	var gate_size := _oriented(0.3, 1.0, TILE - 0.8, along_x)
	var gate_down := entry + forward * 0.15 + Vector3.DOWN * 0.6
	var gate := AnimatableBody3D.new()
	gate.position = gate_down - Vector3(0, 0.5, 0)
	_add_box(gate, gate_size, S_HAZARD)
	add_child(gate)
	var state := {mode = "bottom", k = 0.0, timer = 0.0, gate = 0.0, last = lift.position}
	_animators.append(func(_t: float) -> void:
		var dt := 1.0 / Engine.physics_ticks_per_second
		var on_board := false
		if marble != null and not marble.freeze:
			var rel: Vector3 = marble.global_position - (lift.position + Vector3(0, 0.3, 0))
			on_board = absf(rel.dot(forward)) < lift_length / 2.0 and absf(rel.dot(side)) < lift_width / 2.0 				and rel.y > 0.0 and rel.y < 1.3
		match state.mode:
			"bottom":
				# Sube cuando llevas un momento encima y del todo dentro (lejos de la barrera).
				var inside := on_board and (marble.global_position - entry).dot(forward) > 1.0
				state.timer = state.timer + dt if inside else 0.0
				if state.timer > 0.4:
					state.mode = "up"
			"up":
				state.k = minf(state.k + dt / 2.0, 1.0)
				if state.k >= 1.0:
					state.mode = "top"
					state.timer = 0.0
			"top":
				# Espera a que te bajes (o un rato, si te quedas encima sin moverte).
				state.timer += dt
				if (not on_board and state.timer > 1.0) or state.timer > 6.0:
					state.mode = "down"
			"down":
				state.k = maxf(state.k - dt / 2.0, 0.0)
				if state.k <= 0.0:
					state.mode = "bottom"
					state.timer = 0.0
		var pos: Vector3 = lift_top - Vector3(0, 0.3, 0) + Vector3.UP * (TOWER_RISE * smoothstep(0.0, 1.0, state.k))
		lift.set_meta("velocity", (pos - state.last) / dt)
		lift.position = pos
		state.last = pos
		# La barrera sube en cuanto el ascensor se va y baja cuando vuelve.
		var closed := 0.0 if state.mode == "bottom" else 1.0
		state.gate = move_toward(state.gate, closed, dt * 4.0)
		gate.position = gate_down - Vector3(0, 0.5, 0) + Vector3.UP * (1.6 * state.gate)
		gate.visible = state.gate > 0.01
	)


## Tamaño de una pieza alargada (largo en el sentido de avance, ancho de lado) según hacia dónde va.
static func _oriented(length: float, height: float, width: float, along_x: bool) -> Vector3:
	return Vector3(length, height, width) if along_x else Vector3(width, height, length)


## Curva peraltada de 90 grados (ocupa 2x2 casillas): entra y sale plana por la cuadrícula.
func _add_banked(tile: Dictionary) -> void:
	var entry: Vector3 = tile.entry
	var toward: Vector3 = DIRS[tile.out_dir]
	var forward: Vector3 = DIRS[tile.dir]
	var pivot := entry + toward * BANK_RADIUS
	var start := (entry - pivot) / BANK_RADIUS
	var from_angle := atan2(start.x, start.z)
	# Gira 90 grados hacia donde queda la salida.
	var to_angle := from_angle + PI / 2.0
	if Vector3(sin(to_angle), 0, cos(to_angle)).distance_to(forward) > 0.1:
		to_angle = from_angle - PI / 2.0
	add_banked_curve(pivot, BANK_RADIUS, from_angle, to_angle, TILE, 30.0)


## Lanzador del salto: toda la anchura de la pista, para que no se pueda pasar por un lado.
func _add_launcher(floor_pos: Vector3, forward: Vector3) -> void:
	var along_x := absf(forward.x) > 0.5
	var pad := BoxMesh.new()
	pad.size = _oriented(1.4, 0.08, TILE - 0.4, along_x)
	pad.material = _material(C_JUMP, 1.6)
	var instance := _add_mesh(self, pad, floor_pos + Vector3(0, 0.04, 0))
	_animators.append(func(t: float) -> void:
		instance.scale = Vector3.ONE * (1.0 + 0.04 * sin(t * 6.0))
	)
	var area := _add_area(floor_pos + Vector3(0, 0.4, 0), _oriented(1.4, 0.8, TILE, along_x))
	area.body_entered.connect(func(body_in: Node3D) -> void:
		var m := body_in as Marble
		if m != null:
			m.linear_velocity = forward * JUMP_FORWARD + Vector3.UP * JUMP_UP
			if m == marble:
				Audio.play("launch", -3.0, 1.15)
				Audio.vibrate(30)
	)


## Acelerador del looping: como el normal, pero en vez de un empujón fijo deja la canica
## yendo hacia delante a LOOP_SPEED (si iba más deprisa, no la frena).
func _add_loop_booster(floor_pos: Vector3, forward: Vector3, side: Vector3) -> void:
	var pad := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.4, 0.05, 2.0)
	mesh.material = _track_material(mesh.size, S_BOOST)
	pad.mesh = mesh
	pad.transform = Transform3D(Basis.looking_at(forward), floor_pos + Vector3(0, 0.05, 0))
	add_child(pad)
	# La zona llega hasta el fondo del rizo: si no subes y te quedas ahí, te vuelve a lanzar.
	var area := _add_area(floor_pos + forward * 1.1 + Vector3(0, 0.8, 0), _oriented(4.2, 1.6, 3.6, absf(forward.x) > 0.5))
	# Se mira en cada paso (no solo al entrar): llegue botando o vuelva rodando hacia atrás
	# desde el rizo, en cuanto la toca sale lanzada otra vez.
	_animators.append(func(_t: float) -> void:
		if marble == null or marble.freeze or not area.overlaps_body(marble):
			return
		var v := marble.linear_velocity
		if v.dot(forward) >= LOOP_SPEED - 0.5:
			return
		# En vez de lo que iba de lado, se la lleva hacia el centro: así entra recta en el rizo.
		var off := (marble.global_position - floor_pos).dot(side)
		marble.linear_velocity = forward * LOOP_SPEED + Vector3.UP * minf(v.y, 0.0) - side * off * 3.0
		# Por el rizo va sola, como en una montaña rusa: frenar o torcer ahí solo hace caerse.
		marble.rail_time = LOOP_RIDE
		Audio.play("launch", -6.0, 1.3)
	)


## Barandilla baja en el borde de la casilla que mira hacia `dir`.
func _add_rail(center: Vector3, dir: int) -> void:
	var side: Vector3 = DIRS[dir]
	var along_x := absf(side.z) > 0.5
	var size := Vector3(TILE, 0.6, 0.4) if along_x else Vector3(0.4, 0.6, TILE)
	add_block(center + side * (TILE / 2.0 - 0.2) + Vector3(0, 0.6, 0), size, S_WALL)


func _add_obstacle(tile: Dictionary, index: int) -> void:
	var o: String = tile.o
	if o == "" or not allows(tile.t, o):
		return
	var center: Vector3 = tile.center
	var forward: Vector3 = DIRS[tile.dir]
	var side: Vector3 = tile.side
	var along_x := absf(forward.x) > 0.5
	# Los obstáculos de un lado van alternando de lado de una pieza a otra.
	var flip := 1.0 if index % 2 == 0 else -1.0
	match o:
		"bumper":
			add_bumper(center)
		"spinner":
			add_spinner(center, TILE - 1.0, 70.0)
		"chaser":
			add_chaser(center)
		"wind":
			add_wind(center, Vector3(TILE, 4, TILE), side * flip, 14.0, 3.0, 0.3 * index)
		"boost":
			add_boost(center, forward, 6.0, Vector2(2.2, 2.2))
		"acid":
			var size := _oriented(2.6, 0, 2.0, along_x)
			add_acid(center + side * flip, Vector2(size.x, size.z))
		"patroller":
			add_patroller(center - side * 1.4, center + side * 1.4, 2.6, 0.29 * index)
		"worm":
			add_worm(center + (side * flip + forward) * 1.3, center, Vector2(TILE, TILE))
		"piston":
			var push: Vector3 = tile.piston_side
			add_piston(center + push * (TILE / 2.0), -push, 2.8, 2.8, 0.31 * index)
		"pendulum":
			add_pendulum(center, 3.5, 65.0, 2.8, forward, 0.27 * index)
		"crusher":
			_add_crusher(center, along_x, index)


## La prensa del juego tiene el pórtico a los lados en x: si la pista va en x, se gira con un
## nivel auxiliar que lleva su propio reloj y avisa si aplasta.
func _add_crusher(center: Vector3, along_x: bool, index: int) -> void:
	var size := Vector2(2.6, 2.2)
	var phase := 0.33 * index
	if not along_x:
		add_crusher(center, size, 2.6, phase)
		return
	var turned := Level.new()
	turned.marble = marble
	turned.position = center
	turned.rotation.y = PI / 2.0
	add_child(turned)
	turned.marble_killed.connect(func(reason: String) -> void: marble_killed.emit(reason))
	turned.add_crusher(Vector3.ZERO, size, 2.6, phase)


# --- Guardado -----------------------------------------------------------------

## Circuitos guardados (lista de datos ya revisados). Vacía si no hay o el archivo está mal.
static func load_all() -> Array:
	if not FileAccess.file_exists(SAVE_PATH):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	return sanitize_list(parsed)


static func save_all(levels: Array) -> void:
	if not GameState.persist:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(levels))


## Revisa lo leído del disco: descarta lo que no sea un circuito válido y recorta lo que sobre.
static func sanitize_list(value: Variant) -> Array:
	var result := []
	if not value is Array:
		return result
	for item: Variant in value:
		var level_data := sanitize(item)
		if not level_data.is_empty() and result.size() < MAX_LEVELS:
			result.append(level_data)
	return result


# --- Códigos para compartir ---------------------------------------------------
# Un circuito cabe en un texto corto: "MR1-" y, en base64 (con - y _ en vez de + y /), el
# nombre en UTF-8 con su longitud delante, el número de piezas, un byte por pieza (con el bit
# alto puesto si lleva obstáculo, que va en el byte siguiente) y una suma de control.

const CODE_PREFIX := "MR1-"
## Orden fijo de piezas y obstáculos en los códigos: solo se puede añadir al final, nunca
## cambiar el orden, o los códigos ya enviados cambiarían de circuito.
const CODE_PIECES := ["straight", "left", "right", "down", "up", "bridge", "ice", "waves", "valley",
	"bank_left", "bank_right", "conveyor", "crumble", "trapdoor", "seesaw", "turntable", "moving",
	"jump", "barrels", "loop", "spiral", "chute", "funnel", "catapult", "tower"]
const CODE_OBSTACLES := ["", "bumper", "spinner", "chaser", "patroller", "worm", "acid", "piston",
	"pendulum", "crusher", "wind", "boost"]


static func to_code(level_data: Dictionary) -> String:
	var bytes := PackedByteArray()
	var name_bytes := str(level_data.get("name", "")).left(MAX_NAME).to_utf8_buffer()
	bytes.append(name_bytes.size())
	bytes.append_array(name_bytes)
	var pieces: Array = level_data.get("pieces", [])
	bytes.append(pieces.size())
	for piece: Dictionary in pieces:
		var t := CODE_PIECES.find(piece.t)
		var o := CODE_OBSTACLES.find(piece.get("o", ""))
		if o > 0:
			bytes.append(t | 0x80)
			bytes.append(o)
		else:
			bytes.append(t)
	bytes.append(_checksum(bytes))
	var text := Marshalls.raw_to_base64(bytes).replace("+", "-").replace("/", "_").trim_suffix("=").trim_suffix("=")
	return CODE_PREFIX + text


## Busca un código de circuito en un texto (el mensaje entero que te han enviado). Devuelve
## {error, level}: error "" si está bien, "none" si no hay código, "newer" si es de una versión
## más nueva del juego (piezas que esta no tiene) y "bad" si está incompleto o mal copiado.
static func from_code(text: String) -> Dictionary:
	var regex := RegEx.create_from_string("MR([0-9]+)-([A-Za-z0-9_-]+)")
	var found := regex.search(text)
	if found == null:
		return {error = "none", level = {}}
	if found.get_string(1) != "1":
		return {error = "newer", level = {}}
	var body := found.get_string(2).replace("-", "+").replace("_", "/")
	if body.length() % 4 == 1:
		return {error = "bad", level = {}}
	while body.length() % 4 != 0:
		body += "="
	var bytes := Marshalls.base64_to_raw(body)
	if bytes.size() < 3 or _checksum(bytes.slice(0, bytes.size() - 1)) != bytes[bytes.size() - 1]:
		return {error = "bad", level = {}}
	var name_size := bytes[0]
	var at := 1 + name_size
	if at >= bytes.size() - 1:
		return {error = "bad", level = {}}
	var level_name := bytes.slice(1, at).get_string_from_utf8()
	var count := bytes[at]
	at += 1
	var pieces := []
	for i in count:
		if at >= bytes.size() - 1:
			return {error = "bad", level = {}}
		var t := bytes[at] & 0x7f
		var o := 0
		if bytes[at] & 0x80:
			at += 1
			if at >= bytes.size() - 1:
				return {error = "bad", level = {}}
			o = bytes[at]
		at += 1
		if t >= CODE_PIECES.size() or o >= CODE_OBSTACLES.size():
			return {error = "newer", level = {}}
		pieces.append({t = CODE_PIECES[t], o = CODE_OBSTACLES[o]})
	if at != bytes.size() - 1 or pieces.is_empty():
		return {error = "bad", level = {}}
	var level := sanitize({name = level_name, pieces = pieces})
	if level.is_empty() or level.name == "":
		return {error = "bad", level = {}}
	return {error = "", level = level}


static func _checksum(bytes: PackedByteArray) -> int:
	var sum := 7
	for b in bytes:
		sum = (sum * 31 + b) % 251
	return sum


static func sanitize(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var raw: Dictionary = value
	var name := str(raw.get("name", "")).strip_edges().left(MAX_NAME)
	var pieces := []
	var raw_pieces: Variant = raw.get("pieces", [])
	if not raw_pieces is Array:
		return {}
	for p: Variant in raw_pieces:
		if not p is Dictionary or pieces.size() >= MAX_PIECES:
			continue
		var t := str(p.get("t", ""))
		var o := str(p.get("o", ""))
		if not t in PIECES:
			continue
		pieces.append({t = t, o = o if allows(t, o) else ""})
	var best: Variant = raw.get("best", 0.0)
	var best_time := float(best) if (best is float or best is int) and float(best) > 0.0 else 0.0
	# Un circuito que choca consigo mismo no se puede jugar bien: se guarda, pero sin superar.
	var verified: bool = raw.get("verified", false) == true and layout(pieces).clash < 0
	return {name = name, pieces = pieces, verified = verified, best = best_time if verified else 0.0,
		received = raw.get("received", false) == true}
