class_name Skins
## Acabados de canica que se desbloquean con estrellas. Solo cambian el aspecto: la física es
## la misma para todas. En solitario cada acabado tiene su color; en las carreras por Wi-Fi se
## tiñe con el color del jugador para que se siga distinguiendo quién es quién.

enum { CLASSIC, GLASS, STRIPES, METAL, DOTS, GLOW }

## Nombre (clave de traducción), estrellas para desbloquearlo y color en solitario.
const LIST := [
	{name = "SKIN_CLASSIC", stars = 0, color = Color(0.7, 0.85, 1.0)},
	{name = "SKIN_GLASS", stars = 4, color = Color(0.35, 0.55, 1.0)},
	{name = "SKIN_STRIPES", stars = 8, color = Color(1.0, 0.35, 0.35)},
	{name = "SKIN_METAL", stars = 14, color = Color(1.0, 0.8, 0.4)},
	{name = "SKIN_DOTS", stars = 20, color = Color(0.65, 0.45, 1.0)},
	{name = "SKIN_GLOW", stars = 27, color = Color(1.0, 0.3, 0.85)},
]

static func count() -> int:
	return LIST.size()


static func valid(skin: int) -> int:
	return skin if skin >= 0 and skin < LIST.size() else CLASSIC


static func stars_needed(skin: int) -> int:
	return LIST[valid(skin)].stars


static func is_unlocked(skin: int, stars: int) -> bool:
	return stars >= stars_needed(skin)


static func solo_color(skin: int) -> Color:
	return LIST[valid(skin)].color


## Acabados que se abren al pasar de `before` a `after` estrellas.
static func unlocked_between(before: int, after: int) -> Array[int]:
	var result: Array[int] = []
	for i in LIST.size():
		if LIST[i].stars > before and LIST[i].stars <= after:
			result.append(i)
	return result


## Material de la canica con este acabado y color. `base` es el material de la escena de la
## canica (el clásico, con su textura de ruido), que se copia sin tocarlo.
static func material(skin: int, color: Color, base: StandardMaterial3D) -> StandardMaterial3D:
	var mat: StandardMaterial3D
	match valid(skin):
		GLASS:
			mat = StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(color, 0.7)
			mat.metallic = 0.3
			mat.roughness = 0.02
			mat.rim_enabled = true
			mat.rim = 1.0
			mat.rim_tint = 0.2
			mat.clearcoat_enabled = true
			mat.clearcoat_roughness = 0.0
		STRIPES:
			mat = StandardMaterial3D.new()
			mat.albedo_texture = _texture(STRIPES, color)
			mat.roughness = 0.25
			mat.clearcoat_enabled = true
			mat.clearcoat_roughness = 0.1
		METAL:
			mat = StandardMaterial3D.new()
			# Sin cielo que reflejar, un metal puro se ve negro: medio metálico y con brillo.
			mat.albedo_color = color.lerp(Color.WHITE, 0.2)
			mat.metallic = 0.7
			mat.metallic_specular = 1.0
			mat.roughness = 0.22
			mat.rim_enabled = true
			mat.rim = 0.8
			mat.rim_tint = 0.8
			mat.clearcoat_enabled = true
			mat.clearcoat_roughness = 0.05
		DOTS:
			mat = StandardMaterial3D.new()
			mat.albedo_texture = _texture(DOTS, color)
			mat.roughness = 0.3
			mat.clearcoat_enabled = true
			mat.clearcoat_roughness = 0.1
		GLOW:
			mat = base.duplicate()
			mat.albedo_color = color.darkened(0.3)
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 0.55
		_:
			mat = base.duplicate()
			mat.albedo_color = color
	return mat


## Pone el acabado a una malla de canica (la del jugador, la de otro en la carrera o la del menú).
static func apply(ball: MeshInstance3D, skin: int, color: Color) -> void:
	var base: StandardMaterial3D = (ball.mesh as SphereMesh).material
	ball.material_override = material(skin, color, base)


## Textura dibujada a mano (rayas de balón de playa o lunares) ya con el color dentro, para que
## lo blanco siga blanco (128x64, se hace en un momento al cargar el nivel).
static func _texture(skin: int, color: Color) -> ImageTexture:
	const W := 128
	const H := 64
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			var c := Color.WHITE
			if skin == STRIPES:
				# 8 gajos por vuelta, uno de color y otro blanco.
				if (x * 8 / W) % 2 == 0:
					c = color
			else:
				# Lunares blancos sobre el color, en filas alternas.
				c = color
				var row := y / 16
				var cx := (x + (8 if row % 2 == 1 else 0)) % 16 - 8
				var cy := y % 16 - 8
				if cx * cx + cy * cy < 18:
					c = Color.WHITE
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)
