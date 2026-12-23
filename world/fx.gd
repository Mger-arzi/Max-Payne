class_name Fx
## Эффекты: вспышки, искры, кровь, следы пуль, гильзы, взрывы.

const MAX_MARKS := 48
const MAX_STAINS := 40
const MAX_SHELLS := 24
const BLOOD := Color(0.42, 0.004, 0.008)

static var _marks: Array[Node] = []
static var _stains: Array[Node] = []
static var _shells: Array[Node] = []
static var _splats: Array[ImageTexture] = []
static var _wet: ImageTexture
static var _hole: ImageTexture
static var _soft: ImageTexture
static var _flash: ImageTexture
static var _mats := {}


static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, color.a)
	return m


## Готовит картинки один раз; списки чистит при каждом запуске уровня.
static func prepare() -> void:
	_marks.clear()
	_stains.clear()
	_shells.clear()
	if not _splats.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for variant in 4:
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		img.fill(Color(BLOOD, 0))
		for i in 9:
			_blob(img, Vector2(64, 64) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0, 17), rng.randf_range(9, 18), BLOOD)
		for i in 30:
			var far := rng.randf_range(24, 58)
			_blob(img, Vector2(64, 64) + Vector2.from_angle(rng.randf() * TAU) * far, rng.randf_range(1.2, 6.5 - far * 0.07), BLOOD)
		img.generate_mipmaps()
		_splats.append(ImageTexture.create_from_image(img))
	var orm := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	orm.fill(Color(1.0, 0.12, 0.0, 1.0))
	_wet = ImageTexture.create_from_image(orm)
	_hole = _radial(64, func(r: float) -> Color: return Color(0.02, 0.02, 0.02, clampf((0.42 - r) * 9.0, 0, 1)) if r < 0.45 else Color(0.35, 0.34, 0.33, clampf((0.95 - r) * 0.9, 0, 1) * 0.8))
	_soft = _radial(64, func(r: float) -> Color: return Color(1, 1, 1, pow(clampf(1.0 - r, 0, 1), 2.0)))
	var fl := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var p := Vector2(x - 63.5, y - 63.5) / 63.5
			var ray := pow(absf(cos(p.angle() * 2.5 + 0.4)), 9.0) * 0.75 + 0.3
			var a := clampf(1.0 - p.length() / ray, 0.0, 1.0)
			fl.set_pixel(x, y, Color(1.0, lerpf(0.55, 0.95, a), lerpf(0.2, 0.75, a), a))
	fl.generate_mipmaps()
	_flash = ImageTexture.create_from_image(fl)


static func _radial(size: int, f: Callable) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			img.set_pixel(x, y, f.call(Vector2(x - size / 2.0 + 0.5, y - size / 2.0 + 0.5).length() / (size / 2.0)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _blob(img: Image, center: Vector2, radius: float, c: Color) -> void:
	for y in range(maxi(int(center.y - radius) - 1, 0), mini(int(center.y + radius) + 2, 128)):
		for x in range(maxi(int(center.x - radius) - 1, 0), mini(int(center.x + radius) + 2, 128)):
			var a := clampf(radius - center.distance_to(Vector2(x, y)) + 0.5, 0.0, 1.0)
			if a > img.get_pixel(x, y).a:
				img.set_pixel(x, y, Color(c, a))


static func _remember(list: Array[Node], node: Node, limit: int) -> void:
	list.append(node)
	if list.size() > limit:
		var old: Variant = list.pop_front()
		if is_instance_valid(old):
			old.queue_free()


# --- частицы -----------------------------------------------------------------

static func _billboard(tex: Texture2D, color: Color, additive: bool) -> StandardMaterial3D:
	var key := "%s%s%s" % [tex.get_rid().get_id(), color, additive]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.albedo_color = color
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		_mats[key] = m
	return _mats[key]


static func _emit(parent: Node, pos: Vector3, dir: Vector3, mesh: Mesh, amount: int, life: float, speed: float, spread: float, gravity := Vector3(0, -9, 0)) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = maxi(amount, 1)
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = life
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = gravity
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.finished.connect(p.queue_free)
	# Место задаём до появления в сцене, иначе частицы вылетят из центра уровня.
	p.emitting = false
	p.position = pos
	parent.add_child(p)
	p.emitting = true
	return p


static func sparks(parent: Node, pos: Vector3, dir: Vector3, color: Color, amount: int, speed: float) -> void:
	var key := "spark%s" % color
	if not _mats.has(key):
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.012, 0.06, 0.012)
		mesh.material = glow(color, 4.0)
		_mats[key] = mesh
	var p := _emit(parent, pos, dir, _mats[key], amount, 0.45, speed, 42.0)
	p.particle_flag_align_y = true


static func smoke(parent: Node, pos: Vector3, dir: Vector3, color: Color, amount: int, size: float, life := 0.9, speed := 0.8) -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * size
	mesh.material = _billboard(_soft, color, false)
	var p := _emit(parent, pos, dir, mesh, amount, life, speed, 35.0, Vector3(0, 0.5, 0))
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_curve = _curve(0.5, 1.8)
	p.color_ramp = _fade()


static func _curve(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.max_value = maxf(a, b)
	c.add_point(Vector2(0, a))
	c.add_point(Vector2(1, b))
	return c


static func _fade() -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	return g


# --- оружие --------------------------------------------------------------------

static func muzzle(parent: Node, pos: Vector3, dir: Vector3, power := 1.0) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.68, 0.35)
	light.light_energy = 4.0 * power
	light.omni_range = 8.0
	light.position = pos + dir * 0.1
	parent.add_child(light)
	for i in 2:
		var q := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2.ONE * (0.34 if i == 0 else 0.22) * power * randf_range(0.85, 1.2)
		mesh.material = _flash_material()
		q.mesh = mesh
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		light.add_child(q)
		q.position = dir * (0.02 + 0.12 * i)
		q.rotation.z = randf() * TAU
	var t := light.create_tween()
	t.tween_interval(0.035)
	t.tween_callback(func() -> void:
		for c in light.get_children():
			c.hide())
	t.tween_property(light, "light_energy", 0.0, 0.06)
	t.tween_callback(light.queue_free)
	smoke(parent, pos + dir * 0.12, dir, Color(0.6, 0.62, 0.68, 0.16), 3, 0.22 * power, 0.8, 1.2)
	sparks(parent, pos, dir, Color(1.0, 0.7, 0.3), int(4 * power), 7.0)


static func _flash_material() -> StandardMaterial3D:
	if not _mats.has("flash"):
		var m := _billboard(_flash, Color(3.2, 2.6, 2.0), true).duplicate() as StandardMaterial3D
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["flash"] = m
	return _mats["flash"]


static func shell(parent: Node, at: Transform3D, velocity: Vector3, shotgun: bool) -> void:
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.02
	body.continuous_cd = true
	var shape := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.012
	shape.shape = s
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.009 if shotgun else 0.005
	mesh.bottom_radius = mesh.top_radius
	mesh.height = 0.06 if shotgun else 0.02
	mesh.radial_segments = 8
	mesh.rings = 0
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.05, 0.03) if shotgun else Color(0.9, 0.66, 0.28)
	m.metallic = 0.0 if shotgun else 1.0
	m.roughness = 0.3
	mesh.material = m
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	body.transform = at.orthonormalized()
	parent.add_child(body)
	body.linear_velocity = velocity + at.basis.x.normalized() * randf_range(1.6, 2.6) + Vector3.UP * randf_range(1.2, 2.0)
	body.angular_velocity = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))
	_remember(_shells, body, MAX_SHELLS)


# --- попадания --------------------------------------------------------------------

static func surface_of(target: Object) -> String:
	return target.get_meta("surface", "stone") if target else "stone"


static func impact(parent: Node, point: Vector3, normal: Vector3, surface: String, mark := true) -> void:
	match surface:
		"metal":
			sparks(parent, point, normal, Color(1.0, 0.75, 0.4), 14, 7.0)
			Sfx.play_at("metal_hit", point, -5.0)
		"wood":
			smoke(parent, point, normal, Color(0.35, 0.25, 0.17, 0.5), 5, 0.22, 0.6, 1.5)
			Sfx.play_at("wood_hit", point, -4.0)
		"glass":
			sparks(parent, point, normal, Color(0.7, 0.85, 1.0), 10, 4.0)
			Sfx.play_at("glass", point, -6.0)
		_:
			smoke(parent, point, normal, Color(0.5, 0.48, 0.46, 0.45), 6, 0.3, 0.8, 1.6)
			sparks(parent, point, normal, Color(1.0, 0.7, 0.35), 5, 5.0)
			Sfx.play_at("stone_hit", point, -5.0)
	if mark and surface != "glass":
		_decal(parent, point, normal, _hole, 0.13, _marks, MAX_MARKS, false)


static func _decal(parent: Node, point: Vector3, normal: Vector3, tex: Texture2D, size: float, list: Array[Node], limit: int, wet: bool) -> Decal:
	var d := Decal.new()
	d.size = Vector3(size, 0.3, size)
	d.texture_albedo = tex
	if wet:
		d.texture_orm = _wet
	d.cull_mask = 1
	d.normal_fade = 0.35
	d.upper_fade = 0.01
	d.lower_fade = 0.01
	d.distance_fade_enabled = true
	d.distance_fade_begin = 22.0
	d.distance_fade_length = 8.0
	# Декаль проецируется вдоль своей оси Y вниз.
	var side := normal.cross(Vector3.FORWARD if absf(normal.y) > 0.9 else Vector3.UP).normalized()
	var basis := Basis(side, normal, side.cross(normal)) * Basis(Vector3.UP, randf() * TAU)
	d.transform = Transform3D(basis, point)
	parent.add_child(d)
	_remember(list, d, limit)
	return d


## Брызги из раны, облачко и пятна на стене позади и на полу.
static func blood(parent: Node3D, pos: Vector3, dir: Vector3) -> void:
	if not _mats.has("drop"):
		var mesh := SphereMesh.new()
		mesh.radius = 0.008
		mesh.height = 0.034
		mesh.radial_segments = 10
		mesh.rings = 5
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.45, 0.0, 0.01)
		m.roughness = 0.1
		m.emission_enabled = true
		m.emission = Color(0.12, 0.0, 0.0)
		mesh.material = m
		_mats["drop"] = mesh
	_emit(parent, pos, dir + Vector3.UP * 0.35, _mats["drop"], 22, 0.6, 5.5, 32.0).particle_flag_align_y = true
	_emit(parent, pos, -dir + Vector3.UP * 0.5, _mats["drop"], 9, 0.5, 2.8, 40.0).particle_flag_align_y = true
	var mist := QuadMesh.new()
	mist.size = Vector2.ONE * 0.4
	mist.material = _billboard(_soft, Color(0.45, 0.0, 0.01, 0.6), false)
	_emit(parent, pos, dir, mist, 4, 0.28, 1.8, 50.0, Vector3.ZERO).color_ramp = _fade()
	var space := parent.get_world_3d().direct_space_state
	var side := dir.cross(Vector3.UP)
	var spray := (dir + side * randf_range(-0.25, 0.25) + Vector3.UP * randf_range(-0.35, 0.1)).normalized()
	_stain(parent, space, pos, pos + spray * 4.0, randf_range(0.5, 1.0))
	var ground := pos + dir * randf_range(0.2, 1.1) + side * randf_range(-0.4, 0.4)
	_stain(parent, space, ground, ground + Vector3.DOWN * 3.0, randf_range(0.35, 0.75))


static func _stain(parent: Node, space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, size: float) -> Decal:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if hit.is_empty() or hit["normal"] == Vector3.ZERO:
		return null
	return _decal(parent, hit["position"], hit["normal"], _splats.pick_random(), size, _stains, MAX_STAINS, true)


## Лужа, которая растекается под телом.
static func pool(parent: Node3D, pos: Vector3) -> void:
	var from := pos + Vector3.UP * 0.3
	var d := _stain(parent, parent.get_world_3d().direct_space_state, from, from + Vector3.DOWN * 3.0, 1.7)
	if d:
		var full := d.size
		d.size = Vector3(0.3, 0.3, 0.3)
		d.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).tween_property(d, "size", full, 6.0)


## Осколки: куски заданного материала разлетаются и лежат на полу.
static func debris(parent: Node, pos: Vector3, dir: Vector3, material: Material, count: int, size: Vector3, speed := 3.5) -> void:
	for i in count:
		var body := RigidBody3D.new()
		body.collision_layer = 0
		body.collision_mask = 1
		body.mass = 0.3
		var k := size * Vector3(randf_range(0.5, 1.2), randf_range(0.5, 1.2), randf_range(0.5, 1.2))
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = k
		shape.shape = b
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = k
		mesh.material = material
		mi.mesh = mesh
		body.add_child(shape)
		body.add_child(mi)
		body.position = pos + Vector3(randf_range(-0.2, 0.2), randf_range(-0.1, 0.2), randf_range(-0.2, 0.2))
		body.rotation = Vector3(randf(), randf(), randf()) * TAU
		parent.add_child(body)
		body.linear_velocity = (dir + Vector3(randf_range(-0.8, 0.8), randf_range(0.2, 1.0), randf_range(-0.8, 0.8))) * speed * randf_range(0.5, 1.2)
		body.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		var t := body.create_tween()
		t.tween_interval(randf_range(7.0, 10.0))
		t.tween_callback(body.queue_free)


static func shards(parent: Node, pos: Vector3, dir: Vector3, color: Color, amount := 26) -> void:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.035, 0.05, 0.004)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.metallic_specular = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = m
	var p := _emit(parent, pos, dir + Vector3.UP * 0.4, mesh, amount, 0.9, 4.5, 60.0)
	p.angular_velocity_min = -700.0
	p.angular_velocity_max = 700.0
	p.angle_max = 360.0


static func explosion(parent: Node3D, pos: Vector3, radius: float, damage: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 14.0
	light.omni_range = radius * 3.0
	light.position = pos + Vector3.UP * 0.6
	parent.add_child(light)
	var t := light.create_tween()
	t.tween_property(light, "light_energy", 0.0, 0.7).set_ease(Tween.EASE_OUT)
	t.tween_callback(light.queue_free)
	var fire := QuadMesh.new()
	fire.size = Vector2.ONE * 1.7
	fire.material = _billboard(_soft, Color(4.0, 1.5, 0.35, 0.9), true)
	var p := _emit(parent, pos + Vector3.UP * 0.5, Vector3.UP, fire, 18, 0.55, 5.5, 80.0, Vector3(0, 2, 0))
	p.color_ramp = _fade()
	p.damping_min = 6.0
	p.damping_max = 9.0
	smoke(parent, pos + Vector3.UP, Vector3.UP, Color(0.08, 0.08, 0.09, 0.75), 16, 2.0, 2.6, 2.6)
	sparks(parent, pos + Vector3.UP * 0.4, Vector3.UP, Color(1.0, 0.6, 0.25), 60, 13.0)
	Sfx.play_at("explosion", pos, 6.0, randf_range(0.9, 1.0))
	Game.noise.emit(pos, 40.0)
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = radius
	q.shape = ball
	q.transform.origin = pos
	q.collision_mask = 2 | 4 | 8 | 16
	var space := parent.get_world_3d().direct_space_state
	for hit in space.intersect_shape(q, 32):
		var body: Node3D = hit["collider"]
		if not is_instance_valid(body):
			continue
		var center := body.global_position + (Vector3.UP * 0.9 if body is CharacterBody3D else Vector3.ZERO)
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.4, center, 1))
		if not wall.is_empty() and wall["collider"] != body:
			continue
		var away := (center - pos).normalized() + Vector3.UP * 0.5
		var part := clampf(1.1 - center.distance_to(pos) / radius, 0.15, 1.0)
		if body.has_method("take_hit"):
			body.call("take_hit", damage * part, center, away.normalized(), 9.0 * part)
		elif body is RigidBody3D:
			(body as RigidBody3D).apply_central_impulse(away * 7.0 * part * (body as RigidBody3D).mass)
		elif body is PhysicalBone3D:
			(body as PhysicalBone3D).apply_central_impulse(away * 30.0 * part)
	if Game.player and Game.player.has_method("shake"):
		Game.player.call("shake", clampf(1.4 - Game.player.global_position.distance_to(pos) / 14.0, 0.0, 1.0))
