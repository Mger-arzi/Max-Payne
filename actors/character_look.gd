class_name CharacterLook
## Материалы персонажей: кожа, ткань, волосы и влажность от дождя.

const DIR := "res://assets/characters/"
static var _cache := {}

static func apply(model: Node, id: String, wet := 0.0) -> MeshInstance3D:
	var body: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	for i in body.mesh.get_surface_count():
		var part := body.mesh.surface_get_material(i).resource_name
		body.set_surface_override_material(i, material(id, part, wet))
	return body

static func material(id: String, part: String, wet := 0.0) -> StandardMaterial3D:
	var key := "%s/%s/%.1f" % [id, part, wet]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	var base := DIR + id + "/" + part
	m.albedo_texture = load(base + "_color.png")
	# Мокрая ткань темнеет и блестит, мокрая кожа почти не темнеет.
	var dark := 1.0 - wet * (0.3 if part == "body" else 0.12)
	m.albedo_color = Color(dark, dark, dark)
	if part == "opacity":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.35
		m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.75 - wet * 0.15
		m.albedo_color = Color(1.5, 1.45, 1.4)      # пряди светлее, вровень с макушкой
	else:
		m.normal_enabled = true
		m.normal_texture = load(base + "_normal.png")
		m.roughness_texture = load(base + "_orm.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.roughness = 1.0 - wet * (0.2 if part == "head" else 0.45)
		if part == "head":
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_strength = 0.15
			m.subsurf_scatter_skin_mode = true
	m.rim_enabled = true
	m.rim = 0.15 + wet * (0.35 if part == "body" else 0.1)
	m.rim_tint = 0.4
	_cache[key] = m
	return m
