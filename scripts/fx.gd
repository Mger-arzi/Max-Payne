extends RefCounted
## Короткие эффекты: вспышки, искры, кровь, следы пуль.

const MAX_HOLES := 60
const MAX_STAINS := 90
const BLOOD := Color(0.62, 0.01, 0.015)
static var _holes: Array[Node3D] = []
static var _stains: Array[Node3D] = []
static var _splats: Array[StandardMaterial3D] = []


static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func burst(parent: Node, pos: Vector3, dir: Vector3, color: Color, amount: int, speed: float, size := 0.035) -> void:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	mesh.material = glow(color)
	p.mesh = mesh
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.5
	p.direction = dir
	p.spread = 40.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9, 0)
	p.finished.connect(p.queue_free)
	# Место задаём до появления в сцене, иначе частицы вылетят из центра уровня.
	p.emitting = false
	p.position = pos
	parent.add_child(p)
	p.emitting = true


static func muzzle(parent: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.4)
	light.light_energy = 3.0
	light.omni_range = 7.0
	root.add_child(light)
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.14
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh.material = glow(Color(1.0, 0.85, 0.5), 4.0)
	ball.mesh = mesh
	root.add_child(ball)
	parent.add_child(root)
	root.global_position = pos
	var t := root.create_tween()
	t.tween_interval(0.045)
	t.tween_callback(root.queue_free)


static func hole(parent: Node, pos: Vector3, normal: Vector3) -> void:
	var q := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 0.09
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.03, 0.03)
	mesh.material = m
	q.mesh = mesh
	parent.add_child(q)
	var up := Vector3.FORWARD if absf(normal.y) > 0.9 else Vector3.UP
	q.global_transform = Transform3D(Basis.looking_at(-normal, up), pos + normal * 0.012)
	_remember(_holes, q, MAX_HOLES)


static func _remember(list: Array[Node3D], node: Node3D, limit: int) -> void:
	list.append(node)
	if list.size() > limit:
		var old: Variant = list.pop_front()
		if is_instance_valid(old):
			old.queue_free()


## Брызги из раны, облачко и пятна на стене позади и на полу.
static func blood(parent: Node3D, pos: Vector3, dir: Vector3) -> void:
	burst(parent, pos, dir + Vector3.UP * 0.35, BLOOD, 26, 6.0, 0.055)
	burst(parent, pos, -dir + Vector3.UP * 0.5, BLOOD, 12, 3.0, 0.045)
	_mist(parent, pos, dir)
	var space := parent.get_world_3d().direct_space_state
	var side := dir.cross(Vector3.UP)
	for i in 2:
		var spray := (dir + side * randf_range(-0.25, 0.25) + Vector3.UP * randf_range(-0.35, 0.1)).normalized()
		_stain_ray(parent, space, pos, pos + spray * 4.5, randf_range(0.45, 1.0))
	var ground := pos + dir * randf_range(0.2, 1.1) + side * randf_range(-0.4, 0.4)
	_stain_ray(parent, space, ground, ground + Vector3.DOWN * 3.0, randf_range(0.35, 0.75))


## Лужа, которая растекается под телом.
static func pool(body: Node3D) -> void:
	var from := body.global_position + Vector3.UP * 0.2
	var q := _stain_ray(body.get_parent(), body.get_world_3d().direct_space_state, from, from + Vector3.DOWN * 3.0, 1.9)
	if q:
		var full := q.scale
		q.scale = full * 0.15
		q.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).tween_property(q, "scale", full, 5.0)


static func _stain_ray(parent: Node, space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, size: float) -> Node3D:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if hit.is_empty():
		return null
	var normal: Vector3 = hit["normal"]
	if normal == Vector3.ZERO:
		return null
	var point: Vector3 = hit["position"]
	var q := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * size
	mesh.material = _splats.pick_random()
	q.mesh = mesh
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(q)
	var up := Vector3.FORWARD if absf(normal.y) > 0.9 else Vector3.UP
	var turn := Basis(normal, randf() * TAU) * Basis.looking_at(-normal, up)
	# Разная высота над поверхностью, чтобы пятна не мерцали друг в друге.
	q.global_transform = Transform3D(turn, point + normal * randf_range(0.008, 0.02))
	_remember(_stains, q, MAX_STAINS)
	return q


static func _mist(parent: Node, pos: Vector3, dir: Vector3) -> void:
	var p := CPUParticles3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 0.4
	var m: StandardMaterial3D = _splats[0].duplicate()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(BLOOD, 0.75)
	mesh.material = m
	p.mesh = mesh
	p.amount = 4
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.22
	p.direction = dir
	p.spread = 50.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.0
	p.angle_max = 360.0
	p.finished.connect(p.queue_free)
	# Место задаём до появления в сцене, иначе частицы вылетят из центра уровня.
	p.emitting = false
	p.position = pos
	parent.add_child(p)
	p.emitting = true


## Рисует несколько разных клякс: крупное пятно и капли вокруг.
static func prepare() -> void:
	_holes.clear()
	_stains.clear()
	if not _splats.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for variant in 4:
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		for i in 9:
			_blob(img, Vector2(64, 64) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0, 17), rng.randf_range(9, 18))
		for i in 26:
			var far := rng.randf_range(24, 58)
			_blob(img, Vector2(64, 64) + Vector2.from_angle(rng.randf() * TAU) * far, rng.randf_range(1.2, 6.5 - far * 0.07))
		img.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.albedo_color = Color(0.5, 0.008, 0.012)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.3
		m.emission_enabled = true
		m.emission = Color(0.16, 0.0, 0.0)
		_splats.append(m)


static func _blob(img: Image, center: Vector2, radius: float) -> void:
	for y in range(maxi(int(center.y - radius) - 1, 0), mini(int(center.y + radius) + 2, 128)):
		for x in range(maxi(int(center.x - radius) - 1, 0), mini(int(center.x + radius) + 2, 128)):
			var a := clampf(radius - center.distance_to(Vector2(x, y)) + 0.5, 0.0, 1.0)
			if a > img.get_pixel(x, y).a:
				img.set_pixel(x, y, Color(1, 1, 1, a))
