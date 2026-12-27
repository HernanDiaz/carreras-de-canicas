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
const SAVE_PATH := "user://circuitos.json"

## Piezas de pista, en el orden de la barra del editor.
const PIECES := ["straight", "left", "right", "down", "up", "bridge", "ice"]
## Obstáculos que se pueden poner sobre una pieza ("" = ninguno) y en qué piezas caben.
const OBSTACLES := {
	"": ["straight", "left", "right", "down", "up", "bridge", "ice"],
	"bumper": ["straight", "left", "right", "ice"],
	"spinner": ["straight", "left", "right", "ice", "bridge"],
	"chaser": ["straight", "left", "right", "ice"],
	"wind": ["straight", "left", "right", "down", "up", "bridge", "ice"],
	"boost": ["straight", "bridge", "ice"],
}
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
	# Barandilla al fondo de la meta: llegar con prisa no te tira.
	_add_rail(goal.center, goal.dir)
	add_goal(goal.center)


## Tiempo límite: más piezas, más tiempo.
static func time_for(level_data: Dictionary) -> float:
	return clampf(20.0 + 4.0 * level_data.get("pieces", []).size(), 30.0, 300.0)


static func allows(piece: String, obstacle: String) -> bool:
	return OBSTACLES.has(obstacle) and piece in OBSTACLES[obstacle]


## Coloca las piezas una detrás de otra. Devuelve {tiles, goal, clash}: cada casilla con su
## centro (a ras de suelo), dirección de entrada y salida y alturas; `clash` es el índice de la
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
		var center: Vector3 = entry + DIRS[dir] * (TILE / 2.0)
		var out_dir := dir
		if t == "left":
			out_dir = (dir + 3) % 4
		elif t == "right":
			out_dir = (dir + 1) % 4
		var y_out := entry.y
		if t == "down":
			y_out -= DROP
		elif t == "up":
			y_out += RISE
		center.y = (entry.y + y_out) / 2.0
		tiles.append({t = t, o = piece.o, center = center, entry = entry, dir = dir, out_dir = out_dir,
			y_in = entry.y, y_out = y_out})
		if not _occupy(used, _cell(center), minf(entry.y, y_out), maxf(entry.y, y_out)) and clash < 0:
			clash = i
		entry = center + DIRS[out_dir] * (TILE / 2.0)
		entry.y = y_out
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
	var forward: Vector3 = DIRS[tile.dir]
	match t:
		"straight":
			add_platform(center, Vector3(TILE, THICKNESS, TILE))
		"ice":
			add_ice_platform(center, Vector3(TILE, THICKNESS, TILE))
		"bridge":
			var along_x := absf(forward.x) > 0.5
			var size := Vector3(TILE, THICKNESS, BRIDGE_WIDTH) if along_x else Vector3(BRIDGE_WIDTH, THICKNESS, TILE)
			add_block(center, size, S_BRIDGE)
		"left", "right":
			add_platform(center, Vector3(TILE, THICKNESS, TILE))
			# Barandillas en la parte de fuera de la curva: al fondo y en el lado contrario a la salida.
			_add_rail(center, tile.dir)
			_add_rail(center, (tile.out_dir + 2) % 4)
		"down", "up":
			var exit: Vector3 = center + forward * (TILE / 2.0)
			exit.y = tile.y_out
			add_ramp(tile.entry, exit, TILE, S_RAMP, THICKNESS)
	_add_obstacle(tile, index)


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
	match o:
		"bumper":
			add_bumper(center)
		"spinner":
			add_spinner(center, TILE - 1.0, 70.0)
		"chaser":
			add_chaser(center)
		"wind":
			# Viento de costado, alternando el lado de una pieza a otra.
			var across: Vector3 = DIRS[(tile.dir + (1 if index % 2 == 0 else 3)) % 4]
			add_wind(center, Vector3(TILE, 4, TILE), across, 14.0, 3.0, 0.3 * index)
		"boost":
			add_boost(center, forward, 6.0, Vector2(2.2, 2.2))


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
	return {name = name, pieces = pieces, verified = verified, best = best_time if verified else 0.0}
