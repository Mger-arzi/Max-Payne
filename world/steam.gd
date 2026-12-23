extends GPUParticles3D
## Пар из люка. Подсвечивается вывесками.

func _ready() -> void:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.25
	m.direction = Vector3(0.15, 1, 0.05)
	m.spread = 12.0
	m.initial_velocity_min = 0.35
	m.initial_velocity_max = 0.7
	m.gravity = Vector3(0.05, 0.05, 0)
	m.angle_min = 0.0
	m.angle_max = 360.0
	m.angular_velocity_min = -12.0
	m.angular_velocity_max = 12.0
	var c := CurveTexture.new()
	c.curve = Fx._curve(0.5, 2.0)
	m.scale_curve = c
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	process_material = m
	amount = 12
	lifetime = 4.5
	preprocess = 4.0
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.95
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Fx._radial(64, func(r: float) -> Color: return Color(1, 1, 1, pow(clampf(1.0 - r, 0, 1), 2.0)))
	mat.albedo_color = Color(0.7, 0.75, 0.8, 0.28)
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.disable_receive_shadows = true
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 1.0
	mat.distance_fade_max_distance = 3.5
	q.material = mat
	draw_pass_1 = q
	visibility_aabb = AABB(Vector3(-2, 0, -2), Vector3(4, 5, 4))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
