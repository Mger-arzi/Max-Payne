extends Node3D
## Полигон из серых блоков: быстрая проверка механик без тяжёлой сцены.

const ENEMIES := [
	[Vector3(0.8, 0, -8.5), "gunman", "jacket"],
	[Vector3(-8, 0, -19), "gunman", "tracksuit"], [Vector3(9, 0, -22), "gunman", "sweater"], [Vector3(-3, 0, -29), "shotgunner", "suit"],
	[Vector3(11, 0, -35), "gunman", "jacket"], [Vector3(-11, 0, -37), "brute", "hoodie"],
	[Vector3(-4, 0, -50), "gunman", "tracksuit"], [Vector3(5, 0, -51), "shotgunner", "suit"],
]

var region := NavigationRegion3D.new()
var _concrete: StandardMaterial3D
var _wall: StandardMaterial3D
var _wood: StandardMaterial3D


func _ready() -> void:
	Game.reset()
	Fx.prepare()
	_concrete = _grid_material(Color(0.3, 0.31, 0.33), 0.5)
	_wall = _grid_material(Color(0.36, 0.35, 0.36), 0.5)
	_wood = _grid_material(Color(0.42, 0.3, 0.19), 1.0)
	add_child(region)
	_build_rooms()
	_build_props()
	_build_lights()
	_bake_navigation()

	var player := Player.new()
	player.position = Vector3(0, 0.05, 9)
	add_child(player)
	for e in ENEMIES:
		var foe := Enemy.new()
		foe.kind = e[1]
		foe.look = e[2]
		foe.position = e[0] + Vector3.UP * 0.05
		if e[0].z > -10.0:
			foe.rotation.y = PI   # первый стоит спиной — подарок игроку
		add_child(foe)


func _grid_material(color: Color, scale: float) -> StandardMaterial3D:
	var img := Image.create(128, 128, true, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for y in 128:
		for x in 128:
			var shade := rng.randf_range(0.92, 1.0)
			if x < 2 or y < 2:
				shade *= 0.6
			img.set_pixel(x, y, Color(color.r * shade, color.g * shade, color.b * shade))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.85
	return m


## Блок задаётся двумя противоположными углами.
func _block(a: Vector3, b: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = (a + b) * 0.5
	var size := (b - a).abs()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	body.add_child(mi)
	if mat == _wood:
		body.set_meta("surface", "wood")
	region.add_child(body)


## Поперечная стена с дверным проёмом шириной 3 м посередине.
func _door_wall(z: float, half: float, height: float) -> void:
	_block(Vector3(-half, 0, z - 0.2), Vector3(-1.5, height, z + 0.2), _wall)
	_block(Vector3(1.5, 0, z - 0.2), Vector3(half, height, z + 0.2), _wall)
	_block(Vector3(-1.5, 2.6, z - 0.2), Vector3(1.5, height, z + 0.2), _wall)


func _room(half: float, z_far: float, z_near: float, height: float) -> void:
	_block(Vector3(-half, -0.4, z_far), Vector3(half, 0, z_near), _concrete)
	_block(Vector3(-half, height, z_far), Vector3(half, height + 0.4, z_near), _wall)
	_block(Vector3(-half - 0.4, 0, z_far), Vector3(-half, height, z_near), _wall)
	_block(Vector3(half, 0, z_far), Vector3(half + 0.4, height, z_near), _wall)


func _build_rooms() -> void:
	_room(6, 0, 12, 4)
	_room(2.5, -10, 0, 4)
	_room(15, -42, -10, 7)
	_room(8, -54, -42, 4)
	_block(Vector3(-6, 0, 12), Vector3(6, 4, 12.4), _wall)
	_door_wall(0, 6, 4)
	_door_wall(-10, 15, 7)
	_door_wall(-42, 15, 7)
	_block(Vector3(-8, 0, -54.4), Vector3(8, 4, -54), _wall)


func _crate(x: float, z: float, w: float, h: float, d: float) -> void:
	_block(Vector3(x - w / 2, 0, z - d / 2), Vector3(x + w / 2, h, z + d / 2), _wood)
	for side: Vector3 in [Vector3(w / 2 + 0.6, 0, 0), Vector3(-w / 2 - 0.6, 0, 0), Vector3(0, 0, d / 2 + 0.6), Vector3(0, 0, -d / 2 - 0.6)]:
		var m := Marker3D.new()
		m.position = Vector3(x, 0, z) + side
		m.add_to_group("cover")
		add_child(m)


func _build_props() -> void:
	_crate(-3.8, 5, 1.4, 1.1, 1.4)
	_crate(4.2, 3, 1.6, 1.6, 1.6)
	for z in [-18.0, -26.0, -34.0]:
		for x in [-6.0, 6.0]:
			_block(Vector3(x - 0.45, 0, z - 0.45), Vector3(x + 0.45, 7, z + 0.45), _wall)
	_crate(-2.5, -15.5, 3.0, 1.1, 1.0)
	_crate(4.0, -20, 1.2, 1.1, 3.0)
	_crate(-10.5, -16, 2.4, 2.4, 2.4)
	_crate(11, -17, 2.4, 2.4, 5.0)
	_crate(-9.5, -24, 4.0, 1.1, 1.2)
	_crate(1.0, -25, 3.4, 1.1, 1.2)
	_crate(10.0, -28, 3.6, 1.1, 1.2)
	_crate(-3.5, -33, 1.4, 2.2, 3.6)
	_crate(3.2, -36, 3.0, 1.1, 1.2)
	_crate(-10.5, -32, 2.4, 2.4, 4.0)
	_crate(-4, -47, 3.0, 1.0, 1.3)
	_crate(4.5, -48, 3.0, 1.0, 1.3)


func _lamp(pos: Vector3, color: Color, energy: float, radius: float, shadow: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.shadow_enabled = shadow
	add_child(l)
	var bulb := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.9, 0.06, 0.2)
	mesh.material = Fx.glow(color, 2.0)
	bulb.mesh = mesh
	bulb.position = pos + Vector3.UP * 0.2
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bulb)
	return l


func _build_lights() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.55, 0.75)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.08, 0.12)
	env.fog_density = 0.012
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.add_to_group("world_env")
	we.environment = env
	add_child(we)

	var warm := Color(1.0, 0.78, 0.5)
	var cold := Color(0.6, 0.78, 1.0)
	_lamp(Vector3(0, 3.6, 6), warm, 2.2, 11, true)
	_lamp(Vector3(0, 3.6, -5), cold, 1.6, 9, false)
	_lamp(Vector3(-8, 6.2, -18), warm, 3.0, 14, true)
	_lamp(Vector3(8, 6.2, -24), cold, 2.6, 14, false)
	_lamp(Vector3(-7, 6.2, -32), cold, 2.6, 14, false)
	_lamp(Vector3(6, 6.2, -37), warm, 3.0, 14, true)
	_lamp(Vector3(0, 3.6, -48), Color(1.0, 0.35, 0.25), 2.4, 13, true)


func _bake_navigation() -> void:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.agent_radius = 0.5
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.25
	region.navigation_mesh = mesh
	region.bake_navigation_mesh(false)
