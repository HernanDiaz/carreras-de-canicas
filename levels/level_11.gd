extends Level
## Nivel 11 · Looping: una gran bajada en tobogán coge velocidad para el looping, un salto
## sobre el vacío, un embudo en el que la canica da vueltas hasta caer por el agujero a otro
## tobogán y dos saltos más hasta la meta.
## Si llegas lento al looping no subes: mejor no frenar en la bajada.


func build() -> void:
	add_start()

	# Arranque con acelerador hasta el borde
	add_platform(Vector3(0, 0, -7), Vector3(6, 2, 8))
	add_boost(Vector3(0, 0, -9), Vector3.FORWARD, 6.0)

	# Gran bajada en tobogán con una ese, y al fondo el looping
	add_chute(PackedVector3Array([
		Vector3(0, 0, -11), Vector3(0, -0.15, -13), Vector3(0, -0.5, -15), Vector3(0, -1.2, -17),
		Vector3(0.4, -2.2, -19), Vector3(1.0, -3.6, -21.5), Vector3(0.9, -5.2, -24),
		Vector3(0.3, -6.8, -26.5), Vector3(0, -8.3, -29), Vector3(0, -9.4, -31.5),
		Vector3(0, -9.9, -33.5), Vector3(0, -10, -35),
	]), 3.0, 1.4)
	add_boost(Vector3(0, -10, -34.3), Vector3.FORWARD, 7.0, Vector2(2.4, 1.6))
	var out := add_loop(Vector3(0, -10, -35), Vector3.FORWARD, 2.3, 3.0, 3.3)

	# Trampolín a la salida del looping y rampa de aterrizaje al otro lado del vacío
	add_ramp(out, out + Vector3(0, 0.9, -3.5), 3.0)
	add_ramp(out + Vector3(0, -0.6, -6.2), out + Vector3(0, -4, -17), 9.0, S_CHUTE)
	var rest := out + Vector3(0, -4, -21)
	add_platform(rest, Vector3(10, 2, 8))
	add_block(rest + Vector3(0, 0.8, -4.25), Vector3(10.5, 0.8, 0.5), S_WALL)
	add_block(rest + Vector3(-5.25, 0.8, 0), Vector3(0.5, 0.8, 8), S_WALL)

	# Tobogán hacia el este que acaba por encima de la pared del embudo: la canica salta dentro
	# de lado y da vueltas bajando hasta caer por el agujero.
	var e := rest + Vector3(5, 0, 0)
	var center := Vector3(18.6, -16.9, -65)
	add_boost(rest + Vector3(3, 0, 0), Vector3.RIGHT, 4.0)
	add_chute(PackedVector3Array([
		e, e + Vector3(1.5, -0.3, 0), e + Vector3(3, -0.9, 0), e + Vector3(4.5, -1.3, 0),
		e + Vector3(5.94, -1.45, 0),
	]), 2.4, 1.0)
	add_funnel(center, 6.0, 1.7, 3.5, 0.7)

	# Por el agujero se cae a otro tobogán que baja hacia el norte
	var below := center + Vector3(0, -6.5, 0)
	add_chute(PackedVector3Array([
		below + Vector3(0, 0.3, 2.5), below + Vector3(0, 0, 0), below + Vector3(0, -0.8, -3),
		below + Vector3(-0.6, -2, -6.5), below + Vector3(-1.2, -3.2, -10), below + Vector3(-0.6, -4.2, -13),
		below + Vector3(0, -4.8, -15.5), below + Vector3(0, -5, -17),
	]), 4.0, 1.4)

	# Dos saltos seguidos
	var j1 := below + Vector3(0, -5, -17)
	add_ramp(j1, j1 + Vector3(0, 0.8, -3), 3.0)
	add_ramp(j1 + Vector3(0, -0.6, -7.5), j1 + Vector3(0, -3, -15), 8.0, S_CHUTE)
	var j2 := j1 + Vector3(0, -3, -15)
	add_ramp(j2, j2 + Vector3(0, 0.8, -3), 3.0)
	add_ramp(j2 + Vector3(0, -0.6, -7.5), j2 + Vector3(0, -2.5, -13), 8.0, S_CHUTE)

	# Meta
	var goal := j2 + Vector3(0, -2.5, -17)
	add_platform(goal, Vector3(8, 2, 8))
	add_block(goal + Vector3(0, 0.8, -4.25), Vector3(8.5, 0.8, 0.5), S_WALL)
	add_block(goal + Vector3(-4.25, 0.8, 0), Vector3(0.5, 0.8, 8), S_WALL)
	add_block(goal + Vector3(4.25, 0.8, 0), Vector3(0.5, 0.8, 8), S_WALL)
	add_goal(goal + Vector3(0, 0, -1))
