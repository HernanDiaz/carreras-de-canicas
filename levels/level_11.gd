extends Level
## Nivel 11 · Glaciar: todo resbala. Una bajada helada, una pista de hielo con parachoques y
## una canica de acero, un puente de hielo estrecho, un disco giratorio con barreras, un
## trampolín sobre una grieta, una bajada helada con rachas de viento y placas de hielo fino
## que se hunden antes de la meta.
## En el hielo la canica apenas frena: hay que empezar a girar antes de tiempo.

## Hielo fino: más claro y azulado que el resto, con baldosas pequeñas (parece agrietado).
const S_THIN_ICE := {pattern = 0, a = Color(0.93, 0.99, 1.0), b = Color(0.74, 0.9, 0.98), side = Color(0.45, 0.68, 0.85), edge = Color(1.0, 1.0, 1.0), tile_size = 0.5}


func build() -> void:
	add_start()

	# Bajada helada hasta la pista de hielo
	var slope := add_ramp(Vector3(0, 0, -3), Vector3(0, -3, -12), 5.0, S_ICE_RAMP)
	make_icy(slope)

	# Pista de hielo con paredes a los lados y una salida estrecha al fondo
	add_ice_platform(Vector3(0, -3, -18), Vector3(12, 2, 12))
	add_block(Vector3(-6.25, -2.2, -18), Vector3(0.5, 0.8, 12), S_WALL)
	add_block(Vector3(6.25, -2.2, -18), Vector3(0.5, 0.8, 12), S_WALL)
	add_block(Vector3(-4, -2.2, -24.25), Vector3(4.5, 0.8, 0.5), S_WALL)
	add_block(Vector3(4, -2.2, -24.25), Vector3(4.5, 0.8, 0.5), S_WALL)
	add_bumper(Vector3(-3.5, -3, -16))
	add_bumper(Vector3(3.5, -3, -16))
	add_bumper(Vector3(-2.2, -3, -21))
	add_bumper(Vector3(2.2, -3, -21))
	add_chaser(Vector3(-4.5, -3, -22.5), 5.0)

	# Puente de hielo estrecho y sin barandillas
	var bridge := add_block(Vector3(0, -3, -30.5), Vector3(2.4, 1, 12), S_ICE)
	make_icy(bridge)

	add_platform(Vector3(0, -3, -40.5), Vector3(8, 2, 8))
	add_block(Vector3(0, -2.2, -44.75), Vector3(8.5, 0.8, 0.5), S_WALL)
	add_block(Vector3(-4.25, -2.2, -40.5), Vector3(0.5, 0.8, 8), S_WALL)

	# Disco giratorio con dos barreras que barren hacia el borde
	add_turntable(Vector3(9, -3, -40.5), 5.0, 28.0, 2, 1.6)

	# Al otro lado, el trampolín salta una grieta hasta una plataforma de hielo con pared
	add_platform(Vector3(18, -3, -40.5), Vector3(8, 2, 8))
	add_jump_pad(Vector3(20.5, -3, -40.5), Vector3.RIGHT, 8.0, 6.0)
	add_ice_platform(Vector3(30, -3, -40.5), Vector3(8, 2, 8))
	add_block(Vector3(34.25, -2.2, -40.5), Vector3(0.5, 0.8, 8.5), S_WALL)
	add_block(Vector3(30, -2.2, -36.25), Vector3(8.5, 0.8, 0.5), S_WALL)

	# Bajada helada hacia la meta, con rachas de viento de costado
	var descent := add_ramp(Vector3(30, -3, -44.5), Vector3(30, -7, -56.5), 3.6, S_ICE_RAMP)
	make_icy(descent)
	add_wind(Vector3(30, -5, -48.5), Vector3(8, 5, 4), Vector3.LEFT, 10.0, 3.0)
	add_wind(Vector3(30, -6.3, -53), Vector3(8, 5, 4), Vector3.RIGHT, 10.0, 3.0, 0.5)

	add_platform(Vector3(30, -7, -60.5), Vector3(8, 2, 8))
	add_block(Vector3(30, -6.2, -64.75), Vector3(8.5, 0.8, 0.5), S_WALL)
	add_block(Vector3(25.75, -6.2, -60.5), Vector3(0.5, 0.8, 8), S_WALL)

	# Placas de hielo fino que se hunden al poco de pisarlas: no te pares
	for i in 3:
		add_crumble(Vector3(35.5 + i * 3.0, -7, -60.5), Vector3(3, 1, 3), 0.75, 3.0, S_THIN_ICE)

	add_platform(Vector3(47, -7, -60.5), Vector3(8, 2, 8))
	add_block(Vector3(51.25, -6.2, -60.5), Vector3(0.5, 0.8, 8.5), S_WALL)
	add_block(Vector3(47, -6.2, -64.75), Vector3(8.5, 0.8, 0.5), S_WALL)
	add_block(Vector3(47, -6.2, -56.25), Vector3(8.5, 0.8, 0.5), S_WALL)
	add_goal(Vector3(48, -7, -60.5))
