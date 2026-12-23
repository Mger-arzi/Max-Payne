extends Node3D
## Дождь над переулком: струи, всплески на земле, капли с карнизов.

@export var amount := 9000
@export var splashes := 1400

var _drops: Array[GPUParticles3D] = []
var _hits: Array[GPUParticles3D] = []
@export var areas: Array[AABB] = []


func _ready() -> void:
	add_to_group("rain")
	var total := 0.0
	for a in areas:
		total += a.size.x * a.size.z
	for a in areas:
		var part := a.size.x * a.size.z / total
		_drops.append(_streaks(a, int(amount * part)))
		_hits.append(_splash(a, int(splashes * part)))
	set_density(Gfx.values.get("rain", 0.6))


func set_density(k: float) -> void:
	for p in _drops + _hits:
		p.amount_ratio = k


func _streaks(a: AABB, count: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(a.size.x * 0.5, 0.5, a.size.z * 0.5)
	m.direction = Vector3(0.06, -1, 0.03)
	m.spread = 1.0
	m.initial_velocity_min = 15.0
	m.initial_velocity_max = 18.0
	m.gravity = Vector3.ZERO
	p.process_material = m
	p.amount = maxi(count, 1)
	p.lifetime = a.size.y / 16.0
	p.preprocess = 1.0
	p.fixed_fps = 0
	p.interpolate = false
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var q := QuadMesh.new()
	q.size = Vector2(0.007, 0.5)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.albedo_color = Color(0.75, 0.82, 0.95, 0.34)
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.13, 0.18)
	mat.disable_receive_shadows = true
	# Капли у самого объектива не рисуем, иначе они похожи на палки.
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 1.2
	mat.distance_fade_max_distance = 4.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = mat
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(-a.size * 0.5 - Vector3(1, a.size.y * 0.5, 1), a.size + Vector3(2, 1, 2))
	p.position = Vector3(a.get_center().x, a.end.y, a.get_center().z)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _splash(a: AABB, count: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(a.size.x * 0.5, 0.0, a.size.z * 0.5)
	m.gravity = Vector3.ZERO
	m.initial_velocity_min = 0.0
	m.initial_velocity_max = 0.0
	m.scale_min = 0.6
	m.scale_max = 1.4
	var c := CurveTexture.new()
	c.curve = Fx._curve(0.3, 1.0)
	m.scale_curve = c
	var g := GradientTexture1D.new()
	g.gradient = Fx._fade()
	m.color_ramp = g
	p.process_material = m
	p.amount = maxi(count, 1)
	p.lifetime = 0.28
	p.randomness = 1.0
	p.fixed_fps = 0
	p.interpolate = false
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.07)
	q.center_offset = Vector3(0, 0.03, 0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.albedo_color = Color(0.8, 0.88, 1.0, 0.5)
	mat.albedo_texture = _crown()
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission = Color(0.05, 0.06, 0.08)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	q.material = mat
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(-a.size * 0.5, Vector3(a.size.x, 2, a.size.z))
	p.position = Vector3(a.get_center().x, a.position.y + 0.02, a.get_center().z)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## Корона брызг: тонкие лучи вверх из точки.
static func _crown() -> ImageTexture:
	var img := Image.create(48, 40, false, Image.FORMAT_RGBA8)
	for y in 40:
		for x in 48:
			var p := Vector2(x - 23.5, 38 - y)
			var a := 0.0
			for i in 7:
				var dir := Vector2.from_angle(PI * (0.12 + 0.76 * i / 6.0))
				var along := p.dot(dir)
				var off := absf(p.cross(dir))
				var reach := 17.0 + 7.0 * sin(i * 2.4)
				if along > 2.0 and along < reach:
					a = maxf(a, clampf(1.1 - off * 0.9, 0, 1) * (1.0 - along / reach * 0.5))
			a = maxf(a, clampf(1.0 - absf(Vector2(p.x / 3.4, p.y).length() - 3.5) * 0.8, 0, 1) * 0.8)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
