extends Level
## Nivel 11 · Looping: una gran bajada en tobogán coge velocidad para un doble looping (el
## segundo, más grande), un salto sobre el vacío y un embudo en el que la canica da vueltas
## hasta caer por el agujero. Abajo hay un cruce: el sacacorchos (una hélice peraltada sin
## paredes, el camino seguro) o un atajo saltando a un pilar. Después, una subida con barriles
## que bajan rodando hacia ti, un puente con pistones y dos saltos hasta la meta.
## Si llegas lento a los loopings no subes: mejor no frenar en las bajadas.


func build() -> void:
	add_start()

	# Arranque con acelerador hasta el borde
	add_platform(Vector3(0, 0, -7), Vector3(6, 2, 8))
	add_boost(Vector3(0, 0, -9), Vector3.FORWARD, 6.0)

	# Gran bajada en tobogán con una ese, y al fondo el primer looping
	add_chute(PackedVector3Array([
		Vector3(0, 0, -11), Vector3(0, -0.15, -13), Vector3(0, -0.5, -15), Vector3(0, -1.2, -17),
		Vector3(0.4, -2.2, -19), Vector3(1.0, -3.6, -21.5), Vector3(0.9, -5.2, -24),
		Vector3(0.3, -6.8, -26.5), Vector3(0, -8.3, -29), Vector3(0, -9.4, -31.5),
		Vector3(0, -9.9, -33.5), Vector3(0, -10, -35),
	]), 3.0, 1.4)
	add_boost(Vector3(0, -10, -34.3), Vector3.FORWARD, 7.0, Vector2(2.4, 1.6))
	var out1 := add_loop(Vector3(0, -10, -35), Vector3.FORWARD, 2.3, 3.0, 3.3)

	# Un tramo corto con otro acelerador y el segundo looping, más grande
	add_chute(PackedVector3Array([
		out1, out1 + Vector3(0, -0.2, -1.5), out1 + Vector3(0, -0.8, -3.5),
		out1 + Vector3(0, -1, -5), out1 + Vector3(0, -1, -6),
	]), 3.0, 1.4)
	add_boost(out1 + Vector3(0, -1, -5.3), Vector3.FORWARD, 7.0, Vector2(2.4, 1.6))
	var out2 := add_loop(out1 + Vector3(0, -1, -6), Vector3.FORWARD, 2.8, 3.0, 3.6)

	# Trampolín a la salida y rampa de aterrizaje al otro lado del vacío
	add_ramp(out2, out2 + Vector3(0, 0.9, -3.5), 3.0)
	add_ramp(out2 + Vector3(0, -0.6, -6.2), out2 + Vector3(0, -4, -17), 9.0, S_CHUTE)
	var rest := out2 + Vector3(0, -4, -21)
	add_platform(rest, Vector3(10, 2, 8))
	add_block(rest + Vector3(0, 0.8, -4.25), Vector3(10.5, 0.8, 0.5), S_WALL)
	add_block(rest + Vector3(-5.25, 0.8, 0), Vector3(0.5, 0.8, 8), S_WALL)

	# Tobogán hacia el este que acaba por encima de la pared del embudo: la canica salta dentro
	# de lado y da vueltas bajando hasta caer por el agujero.
	var e := rest + Vector3(5, 0, 0)
	var center := e + Vector3(10.4, -2.9, -5)
	add_boost(rest + Vector3(3, 0, 0), Vector3.RIGHT, 4.0)
	add_chute(PackedVector3Array([
		e, e + Vector3(1.5, -0.3, 0), e + Vector3(3, -0.9, 0), e + Vector3(4.5, -1.3, 0),
		e + Vector3(5.94, -1.45, 0),
	]), 2.4, 1.0)
	add_funnel(center, 6.0, 1.7, 3.5, 0.7)

	# Por el agujero se cae a otro tobogán que baja hacia el sur hasta el cruce
	var below := center + Vector3(0, -6.5, 0)
	add_chute(PackedVector3Array([
		below + Vector3(0, 0.3, 2.5), below + Vector3(0, 0, 0), below + Vector3(0, -0.8, -3),
		below + Vector3(-0.6, -2, -6.5), below + Vector3(-1.2, -3.2, -10), below + Vector3(-0.6, -4.2, -13),
		below + Vector3(0, -4.8, -15.5), below + Vector3(0, -5, -17),
	]), 4.0, 1.4)

	# Cruce: al este, el sacacorchos; al oeste, el atajo del pilar (la pared de enfrente deja
	# libre solo ese lado).
	var cross := below + Vector3(0, -5, -21)
	add_platform(cross, Vector3(12, 2, 8))
	add_block(cross + Vector3(2.4, 0.8, -4.25), Vector3(7.7, 0.8, 0.5), S_WALL)
	add_block(cross + Vector3(-6.25, 0.8, 0), Vector3(0.5, 0.8, 8), S_WALL)

	# Sacacorchos: hélice peraltada de vuelta y cuarto, sin paredes. Muy rápido sales por
	# fuera; muy lento caes por dentro.
	var screw_in := cross + Vector3(6, 0, 0)
	add_ramp(screw_in, screw_in + Vector3(3, 0, 0), 3.6, S_CHUTE)
	var axis := screw_in + Vector3(3, 0, -5)
	add_banked_curve(axis, 5.0, 0.0, TAU * 1.25, 3.6, 30.0, 9.0)
	var screw_out := axis + Vector3(5, -9, 0)
	add_ramp(screw_out, screw_out + Vector3(0, 0, -3.5), 3.6, S_CHUTE)
	var meet := Vector3(axis.x + 3, axis.y - 9, axis.z - 8.5)
	add_platform(meet, Vector3(12, 2, 10))
	add_block(meet + Vector3(6.25, 0.8, 0), Vector3(0.5, 0.8, 10), S_WALL)

	# Atajo: un trampolín al oeste del cruce lleva a un pilar estrecho, y otro trampolín desde
	# el pilar hasta el final del sacacorchos. Más corto, pero si fallas el pilar te caes.
	var pillar := cross + Vector3(-4, -3.6, -16)
	add_jump_pad(cross + Vector3(-4, 0, -3), Vector3.FORWARD, 11.0, 5.0)
	add_platform(pillar, Vector3(3.2, 3, 3.2))
	add_jump_pad(pillar, Vector3.RIGHT, 7.5, 4.0)

	# Subida con barriles que bajan rodando hacia ti
	var dip := meet + Vector3(0, -5, -14)
	add_ramp(meet + Vector3(0, 0, -5), dip, 5.0, S_CHUTE)
	var top := dip + Vector3(0, 3, -12)
	add_ramp(dip, top, 5.0)
	add_barrels(top, dip, 5.0, 2.0, 2.4, 0.0, true, 2)

	# Puente estrecho y sin barandillas con pistones a los lados. Van en "ola verde": si sales
	# justo cuando el primero se recoge, pasas los tres sin parar.
	add_platform(top + Vector3(0, 0, -3), Vector3(6, 2, 6))
	var bridge := top + Vector3(0, 0, -6)
	add_block(bridge + Vector3(0, 0, -6), Vector3(2.6, 1, 12), S_BRIDGE)
	add_piston(bridge + Vector3(-1.95, 0, -3), Vector3.RIGHT, 2.6, 2.6)
	add_piston(bridge + Vector3(1.95, 0, -6.5), Vector3.LEFT, 2.6, 2.6, 0.77)
	add_piston(bridge + Vector3(-1.95, 0, -10), Vector3.RIGHT, 2.6, 2.6, 0.54)

	# Bajada y dos saltos seguidos
	var j0 := bridge + Vector3(0, 0, -12)
	add_ramp(j0, j0 + Vector3(0, -3, -8), 3.0, S_CHUTE)
	var j1 := j0 + Vector3(0, -3, -8)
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
