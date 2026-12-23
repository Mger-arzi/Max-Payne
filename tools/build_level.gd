extends Node
## Собирает уровень «переулок + бар» в обычную сцену world/level.tscn.
## godot --headless --path . res://tools/build_level.tscn
## После сборки сцену можно открывать и править в редакторе.

const OUT := "res://world/level.tscn"
const MOD := "res://assets/modules/"
const W := PI / 2.0

var root: Node3D
var nav: NavigationRegion3D
var _meshes := {}
var _mats := {}
var _src := {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(get_tree().quit.bind(2))
	rng.seed = 1997
	for old in DirAccess.get_files_at(MOD + "generated"):
		DirAccess.remove_absolute(MOD + "generated/" + old)
	for d in ["", "materials", "generated"]:
		DirAccess.make_dir_recursive_absolute(MOD + d)
	root = Node3D.new()
	root.name = "Level"
	root.set_script(load("res://world/level.gd"))
	nav = NavigationRegion3D.new()
	nav.name = "Static"
	root.add_child(nav)
	for step in [_ground, _facades, _bar_shell, _bar_inside, _alley_props, _signs, _lights, _environment, _story_points, _navigation]:
		var t := Time.get_ticks_msec()
		step.call()
		print(step.get_method(), " ", Time.get_ticks_msec() - t, " мс")
	_own(root)
	var p := PackedScene.new()
	print("pack ", p.pack(root))
	print("save ", ResourceSaver.save(p, OUT))
	var n := root.find_children("*", "MeshInstance3D", true, false)
	var tris := 0
	for m: MeshInstance3D in n:
		for s in m.mesh.get_surface_count():
			tris += m.mesh.surface_get_array_index_len(s) / 3 if m.mesh is ArrayMesh else 2
	print("мешей: %d, треугольников без LOD: %d, полигонов навигации: %d" % [n.size(), tris, nav.navigation_mesh.get_polygon_count()])
	get_tree().quit()


func _own(n: Node) -> void:
	for c in n.get_children():
		c.owner = root
		_own(c)


# --- материалы и модели --------------------------------------------------------

func tex(id: String, tint := Color.WHITE, tile := 0.5, rough := 1.0, normal := 1.0) -> StandardMaterial3D:
	var key := "%s_%s_%s_%s" % [id, tint.to_html(false), tile, rough]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	var base := "res://assets/textures/%s/%s_" % [id, id]
	m.albedo_texture = load(base + "diff_2k.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_scale = normal
	m.normal_texture = load(base + "nor_gl_2k.jpg")
	if ResourceLoader.exists(base + "arm_2k.jpg"):
		var arm: Texture2D = load(base + "arm_2k.jpg")
		m.ao_enabled = true
		m.ao_texture = arm
		m.roughness_texture = arm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	else:
		m.roughness_texture = load(base + "rough_2k.jpg")
	m.roughness = rough
	m.uv1_scale = Vector3(tile, tile, 1)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _keep(m, key.replace(".", "_"))


func plain(name_: String, color: Color, rough := 0.6, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	if _mats.has(name_):
		return _mats[name_]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return _keep(m, name_)


func _keep(m: Material, name_: String) -> Material:
	var path := MOD + "materials/%s.tres" % name_
	ResourceSaver.save(m, path)
	m.take_over_path(path)
	_mats[name_] = m
	return m


func _source(prop: String) -> Node3D:
	if not _src.has(prop):
		_src[prop] = load("res://assets/props/%s/%s.gltf" % [prop, prop]).instantiate()
	return _src[prop]


## Деталь по имени: в одних наборах у имён есть приставка с названием набора, в других нет.
func _node(prop: String, node: String) -> MeshInstance3D:
	for n: MeshInstance3D in _source(prop).find_children("*", "MeshInstance3D", true, false):
		if n.name == node or prop + "_" + n.name == node:
			return n
	return null


## Меш из набора как отдельный файл: одинаковые детали рисуются одним вызовом.
func part(prop: String, node: String, wet := true) -> ArrayMesh:
	var key := prop + "/" + node + ("" if wet else "_dry")
	if _meshes.has(key):
		return _meshes[key]
	var mi := _node(prop, node)
	if mi == null:
		push_error("нет детали " + key)
		return null
	var mesh := mi.mesh as ArrayMesh
	if not wet:
		mesh = mesh.duplicate()
	for i in mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
		var mk := prop + "_" + (src.resource_name if src.resource_name != "" else str(i)) + ("" if wet else "_dry")
		if src.resource_path.begins_with(MOD):
			mk = src.resource_path.get_file().get_basename() + ("" if wet else "_dry")
		if not _mats.has(mk):
			var m := src.duplicate() as StandardMaterial3D
			if wet:
				# Влажные поверхности темнее и глаже.
				m.albedo_color = Color(m.albedo_color.r * 0.78, m.albedo_color.g * 0.78, m.albedo_color.b * 0.8, m.albedo_color.a)
				m.roughness *= 0.68
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			_keep(m, mk)
		mesh.surface_set_material(i, _mats[mk])
	var path := MOD + key.replace("/", "__").replace(".", "_") + ".res"
	ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	mesh.take_over_path(path)
	_meshes[key] = mesh
	return mesh


func put(prop: String, node: String, at: Transform3D, parent: Node = null, wet := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node.trim_prefix(prop + "_").validate_node_name().capitalize().replace(" ", "")
	mi.mesh = part(prop, node, wet)
	mi.transform = at
	(parent if parent else nav).add_child(mi, true)
	return mi


## Предмет целиком, все детали на своих местах.
func prop(id: String, pos: Vector3, yaw := 0.0, scale_ := 1.0, parent: Node = null, wet := true, only: Array = []) -> Node3D:
	var holder := Node3D.new()
	holder.name = id.capitalize().replace(" ", "")
	holder.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_), pos)
	(parent if parent else nav).add_child(holder, true)
	var src := _source(id)
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		if not only.is_empty() and not only.any(func(s: String) -> bool: return str(mi.name) == s):
			continue
		var t := mi.transform
		var p := mi.get_parent()
		while p != src and p is Node3D:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		put(id, mi.name, t, holder, wet)
	return holder


# --- геометрия ------------------------------------------------------------------

## Коробка с развёрткой в метрах, чтобы текстуры не тянулись.
func box_mesh(size: Vector3, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var i := 0
	for f: Array in [[Vector3.RIGHT, Vector3.BACK], [Vector3.LEFT, Vector3.FORWARD], [Vector3.BACK, Vector3.LEFT], [Vector3.FORWARD, Vector3.RIGHT], [Vector3.UP, Vector3.LEFT], [Vector3.DOWN, Vector3.LEFT]]:
		var n: Vector3 = f[0]
		var r: Vector3 = -f[1]
		var u := n.cross(r)
		var w := absf(r.dot(size))
		var v := absf(u.dot(size))
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(n)
			st.set_tangent(Plane(r, 1.0))
			st.set_uv(Vector2(c.x * w, (1.0 - c.y) * v))
			st.add_vertex(n * absf(n.dot(h)) + r * (c.x - 0.5) * w + u * (c.y - 0.5) * v)
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.add_index(i + k)
		i += 4
	var mesh := st.commit()
	mesh.lightmap_unwrap(Transform3D.IDENTITY, 0.12)
	mesh.surface_set_material(0, mat)
	return _file(mesh, "box")


func _file(mesh: Mesh, title: String) -> Mesh:
	var path := MOD + "generated/%s_%d.res" % [title, _file_id]
	_file_id += 1
	ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	mesh.take_over_path(path)
	return mesh

var _file_id := 0


func box(a: Vector3, b: Vector3, mat: Material, solid := true, surface := "stone", parent: Node = null, title := "Block") -> Node3D:
	var size := (b - a).abs()
	var mi := MeshInstance3D.new()
	mi.name = title
	mi.mesh = box_mesh(size, mat)
	if solid:
		var body := collider(a, b, surface, parent, title)
		body.add_child(mi)
		return body
	mi.position = (a + b) * 0.5
	(parent if parent else nav).add_child(mi, true)
	return mi


func collider(a: Vector3, b: Vector3, surface := "stone", parent: Node = null, title := "Wall") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = (a + b) * 0.5
	body.set_meta("surface", surface)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = (b - a).abs()
	cs.shape = sh
	body.add_child(cs)
	(parent if parent else nav).add_child(body, true)
	return body


## Невидимый коллайдер вокруг предмета, заданный размером и поворотом.
func hull(pos: Vector3, size: Vector3, yaw: float, surface := "stone", title := "Hull") -> StaticBody3D:
	var b := collider(pos - Vector3(size.x, 0, size.z) * 0.5, pos + Vector3(size.x * 0.5, size.y, size.z * 0.5), surface, null, title)
	b.rotation.y = yaw
	return b


func breakable(kind: String, pos: Vector3, size: Vector3, yaw: float, hp: float, layer := 17) -> Destructible:
	var d := Destructible.new()
	d.name = kind.capitalize()
	d.kind = kind
	d.health = hp
	d.collision_layer = layer
	d.collision_mask = 0
	d.position = pos
	d.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position.y = size.y * 0.5
	d.add_child(cs)
	nav.add_child(d, true)
	return d


## Точки, где можно присесть за предметом: по всем сторонам.
func cover(pos: Vector3, size: Vector3, yaw := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw)
	for side: Vector3 in [Vector3(size.x * 0.5 + 0.55, 0, 0), Vector3(-size.x * 0.5 - 0.55, 0, 0), Vector3(0, 0, size.z * 0.5 + 0.55), Vector3(0, 0, -size.z * 0.5 - 0.55)]:
		var m := Marker3D.new()
		m.name = "Cover"
		m.position = pos + b * side
		m.add_to_group("cover", true)
		root.add_child(m, true)


func decal_text(text: String, pos: Vector3, yaw: float, size: float, color: Color, font := "Oswald", parent: Node = null, lit := true) -> Label3D:
	var l := Label3D.new()
	l.name = "Text"
	l.text = text
	l.font = load("res://assets/fonts/%s.ttf" % font)
	l.font_size = 64
	l.pixel_size = size / 64.0
	l.modulate = color
	l.outline_size = 0
	l.shaded = lit
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD if size > 0.3 else Label3D.ALPHA_CUT_DISABLED
	l.position = pos
	l.rotation.y = yaw
	l.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else nav).add_child(l, true)
	return l


## Провисающий провод между двумя точками.
func wire(a: Vector3, b: Vector3, sag: float, radius := 0.012) -> void:
	var p := PackedVector3Array()
	for i in 13:
		var t := i / 12.0
		p.append(a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	var mi := MeshInstance3D.new()
	mi.name = "Wire"
	mi.mesh = _file(Neon.tube3([p] as Array[PackedVector3Array], radius, false, 5), "wire")
	mi.material_override = plain("cable", Color(0.02, 0.02, 0.022), 0.4)
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	nav.add_child(mi, true)


# --- земля ------------------------------------------------------------------------

func _ground_plane(a: Vector2, b: Vector2) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Asphalt"
	var pm := PlaneMesh.new()
	pm.size = (b - a).abs()
	pm.add_uv2 = true
	pm.lightmap_size_hint = Vector2i(pm.size * 8.0)
	mi.mesh = pm
	mi.position = Vector3((a.x + b.x) * 0.5, 0, (a.y + b.y) * 0.5)
	mi.material_override = _mats["wet_ground"]
	nav.add_child(mi, true)


func _ground() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	var nt := NoiseTexture2D.new()
	nt.noise = noise
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.normalize = true
	nt.generate_mipmaps = true
	var sm := ShaderMaterial.new()
	sm.shader = load("res://world/shaders/wet_ground.gdshader")
	var base := "res://assets/textures/worn_asphalt/worn_asphalt_"
	sm.set_shader_parameter("albedo_tex", load(base + "diff_2k.jpg"))
	sm.set_shader_parameter("normal_tex", load(base + "nor_gl_2k.jpg"))
	sm.set_shader_parameter("arm_tex", load(base + "arm_2k.jpg"))
	sm.set_shader_parameter("puddle_tex", nt)
	sm.set_shader_parameter("tile", 0.36)
	sm.set_shader_parameter("puddles", 0.46)
	sm.set_shader_parameter("tint", Color(0.62, 0.64, 0.68))
	_keep(sm, "wet_ground")
	_ground_plane(Vector2(-6, -26), Vector2(6, 2))
	_ground_plane(Vector2(-6, 2), Vector2(6, 30))
	_ground_plane(Vector2(6, -15), Vector2(12, -1))
	collider(Vector3(-7, -0.5, -26), Vector3(13, 0, 32), "stone", null, "Floor")
	# Тротуары с бордюром вдоль стен.
	var walk := tex("concrete_pavement", Color(0.5, 0.52, 0.56), 0.5, 0.55)
	for s: Array in [[-5.0, -3.9, -26.0, -3.0], [-5.0, -3.9, 0.0, 22.0], [3.9, 5.0, 4.0, 22.0], [3.9, 5.0, -26.0, -15.0]]:
		box(Vector3(s[0], 0, s[2]), Vector3(s[1], 0.08, s[3]), walk, true, "stone", null, "Sidewalk")
	for p: Vector3 in [Vector3(-1.2, 0.0, 8.0), Vector3(1.6, 0.0, -5.0), Vector3(-0.6, 0.0, -17.5)]:
		prop("water_manhole_cover", p, rng.randf() * TAU)
		var st := GPUParticles3D.new()
		st.name = "Steam"
		st.set_script(load("res://world/steam.gd"))
		st.position = p + Vector3.UP * 0.1
		root.add_child(st, true)


# --- фасады ---------------------------------------------------------------------

## Ряд модулей по 3 м. from — правый край первого модуля, yaw — куда смотрит фасад.
func _row(kit: String, from: Vector3, yaw: float, names: Array) -> void:
	var b := Basis(Vector3.UP, yaw)
	var at := from
	for n: String in names:
		if n != "":
			var t := Transform3D(b, at)
			put(kit, kit + "_wall_" + n, t)
			if not n.begins_with("standard"):
				var opening := kit + "_" + n
				if _node(kit, opening):
					put(kit, opening, t)
				if n.begins_with("window") and rng.randf() < 0.9:
					_glow(t, n)
		at -= b.x * 3.0


## За стеклом — тёмная комната или тёплый свет с занавеской.
func _glow(t: Transform3D, n: String) -> void:
	var lit := rng.randf() < 0.17
	var q := MeshInstance3D.new()
	q.name = "Room"
	var m := QuadMesh.new()
	m.size = Vector2(2.7, 2.2)
	q.mesh = m
	q.transform = t * Transform3D(Basis.IDENTITY, Vector3(-1.5, 1.4, -0.3))
	if lit:
		var c: Color = [Color(1.0, 0.62, 0.3), Color(1.0, 0.75, 0.45), Color(0.45, 0.65, 1.0)][rng.randi() % 3]
		q.material_override = _room_material(c, rng.randi() % 3)
	else:
		q.material_override = plain("dark_room", Color(0.012, 0.014, 0.02), 0.5)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	nav.add_child(q, true)
	if lit:
		var l := OmniLight3D.new()
		l.name = "WindowSpill"
		l.light_color = (q.material_override as StandardMaterial3D).emission
		l.light_energy = 0.55
		l.omni_range = 4.0
		l.light_bake_mode = Light3D.BAKE_STATIC
		l.transform = t * Transform3D(Basis.IDENTITY, Vector3(-1.5, 1.4, 0.6))
		nav.add_child(l, true)


func _room_material(c: Color, style: int) -> StandardMaterial3D:
	var key := "room_%s_%d" % [c.to_html(false), style]
	if _mats.has(key):
		return _mats[key]
	var img := Image.create(128, 96, false, Image.FORMAT_RGB8)
	for y in 96:
		for x in 128:
			var u := x / 127.0
			var v := y / 95.0
			var k := 0.35 + 0.65 * exp(-Vector2((u - 0.5) * 1.6, v - 0.2).length_squared() * 3.0)
			if style != 1:
				var fold := 0.75 + 0.25 * sin(u * 70.0)
				if u < 0.27 or u > 0.73:
					k *= 0.38 * fold
			if style == 1:
				k *= 0.55 + 0.45 * float(int(v * 26.0) % 2)
			if style == 2 and v > 0.55 and absf(u - 0.42) < 0.05 + (v - 0.55) * 0.18:
				k *= 0.12
			img.set_pixel(x, y, Color(c.r * k, c.g * k, c.b * k))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.emission_enabled = true
	m.emission = c
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission_texture = ImageTexture.create_from_image(img)
	m.emission_energy_multiplier = 1.5
	return _keep(m, key)


func _facades() -> void:
	const A := "modular_urban_apartments_facade"
	const F := "modular_factory_facade"
	var pick := func(list: Array) -> String: return list[rng.randi() % list.size()]
	var upA := ["window_centered_small_02", "window_centered_large_02", "window_centered_double_02", "window_centered_small_02", "standard_standard_01"]
	var upF := ["window_centered_large_01", "window_centered_medium_01", "window_centered_double_01", "window_centered_large_01", "standard_standard_01"]
	# Запад: жилой дом, z от -26 до 22.
	var ground: Array = []
	for i in 16:
		ground.append("standard_standard_01")
	ground[2] = "door_centered_small_01"
	ground[7] = "door_centered_small_02"
	ground[11] = "window_centered_large_01"
	ground[13] = "door_centered_small_01"
	_row(A, Vector3(-5, 0, -26), W, ground)
	for f in 3:
		var names := []
		for i in 16:
			names.append(pick.call(upA))
		_row(A, Vector3(-5, 3.0 * (f + 1), -26), W, names)
	for i in 16:
		var at := Transform3D(Basis(Vector3.UP, W), Vector3(-5, 0, -26 + 3 * i))
		if ground[i].begins_with("standard"):
			put(A, A + "_base_standard_01", at)
		put(A, A + "_cornice_standard_standard_01", at.translated(Vector3(0, 2.92, 0)))
		put(A, A + "_crown_standard_standard_01", at.translated(Vector3(0, 11.8, 0)))
	collider(Vector3(-6, 0, -26), Vector3(-5, 12, 23), "stone", null, "WestWall")
	collider(Vector3(-5, 0, -26), Vector3(-4.8, 0.75, 22), "stone", null, "WestBase")
	# Восток до двора, двор, восток после двора.
	_east(F, Vector3(5, 0, 22), -W, 8, {2: "door_centered_small_01", 5: "window_centered_large_01"}, upF, pick)
	_east(F, Vector3(5, 0, -2), PI, 2, {}, upF, pick)
	_east(F, Vector3(11, 0, -2), -W, 4, {}, upF, pick, [0])
	_east(F, Vector3(11, 0, -14), 0.0, 2, {1: "door_centered_small_01"}, upF, pick)
	_east(F, Vector3(5, 0, -14), -W, 4, {1: "window_centered_medium_01"}, upF, pick)
	# Ворота гаража во дворе занимают два модуля: z от -5 до -11.
	var g := Transform3D(Basis(Vector3.UP, -W), Vector3(11, 0, -5))
	put(F, F + "_wall_door_garage_centered_01", g)
	put(F, F + "_door_garage_centered_01", g)
	collider(Vector3(5, 0, -2), Vector3(12, 12, 23), "stone", null, "EastWall")
	collider(Vector3(11, 0, -14), Vector3(12, 12, -2), "stone", null, "YardWall")
	collider(Vector3(5, 0, -26), Vector3(12, 12, -14), "stone", null, "EastWall2")
	# Верх над баром.
	for f in range(1, 4):
		_row(F, Vector3(6, 3.0 * f, -26), 0.0, [pick.call(upF), pick.call(upF), pick.call(upF), pick.call(upF)])
	for i in 4:
		put(F, F + "_crown_standard_standard_01", Transform3D(Basis.IDENTITY, Vector3(6 - 3 * i, 12, -26)))
	collider(Vector3(-6, 3, -27), Vector3(6, 12, -26), "stone", null, "AboveBar")
	# Южный край: сетка и дом через улицу.
	for f in 4:
		_row(F, Vector3(-7.5, 3.0 * f, 33), PI, [pick.call(upF), pick.call(upF), pick.call(upF), pick.call(upF), pick.call(upF)])
	const C := "modular_chainlink_fence"
	for i in 5:
		put(C, C + "_double", Transform3D(Basis.IDENTITY, Vector3(-3.0 + i * 2.0, 0, 20.5)))
		put(C, C + "_post", Transform3D(Basis.IDENTITY, Vector3(-3.0 + i * 2.0, 0, 20.5)))
	collider(Vector3(-6, 0, 20.4), Vector3(6, 5, 20.6), "metal", null, "Fence")
	# Углы двора прикрываем водостоками.
	for c: Vector3 in [Vector3(4.9, 0, -2.1), Vector3(4.9, 0, -13.9), Vector3(-4.88, 0, -25.8), Vector3(-4.88, 0, 1.0), Vector3(4.88, 0, 10.0), Vector3(-4.88, 0, 13.0)]:
		_gutter(c)


func _east(kit: String, from: Vector3, yaw: float, count: int, special: Dictionary, up: Array, pick: Callable, skip: Array = []) -> void:
	var b := Basis(Vector3.UP, yaw)
	var garage := count == 4 and from.x > 10.0
	for f in 4:
		var names := []
		for i in count:
			if f == 0:
				names.append("" if garage and i in [1, 2] else special.get(i, "standard_standard_01"))
			else:
				names.append(pick.call(up))
		_row(kit, from + Vector3.UP * 3.0 * f, yaw, names)
	for i in count:
		var at := Transform3D(b, from - b.x * 3.0 * i)
		if not special.has(i) and not (garage and i in [1, 2]):
			put(kit, kit + "_base_standard_standard_01", at)
		put(kit, kit + "_cornice02_standard_standard_01", at.translated(Vector3(0, 2.95, 0)))
		put(kit, kit + "_crown_standard_standard_01", at.translated(Vector3(0, 12.0, 0)))


func _gutter(at: Vector3) -> void:
	const G := "modular_metal_gutter"
	for i in 12:
		put(G, G + "_section", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.3 + i, 0)))
		if i % 4 == 1:
			put(G, G + "_coupler", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.25 + i, 0)))
	put(G, G + "_funnel", Transform3D(Basis.IDENTITY, at + Vector3(0, 11.9, 0)))


# --- бар: стены и вход ----------------------------------------------------------

const BZ := -26.0         # фасад
const BB := -36.0         # задняя стена
const H := 3.5            # потолок

func _bar_shell() -> void:
	var brick := tex("dark_brick_wall", Color(0.85, 0.8, 0.8), 1.0, 0.6)
	var wood := tex("old_wood_floor", Color(0.42, 0.24, 0.16), 0.6, 0.55)
	var inner := tex("painted_brick", Color(0.55, 0.27, 0.22), 0.8, 0.9)
	var plaster := tex("worn_plaster_wall", Color(0.5, 0.4, 0.32), 0.4)
	var ceil_ := tex("old_wood_floor", Color(0.22, 0.15, 0.11), 0.5)
	var floor_ := tex("old_wood_floor", Color(0.72, 0.55, 0.42), 0.5, 0.42)
	var z1 := BZ - 0.35
	# Фасад: стена с окном (x -4..0.4) и дверью (x 1.6..2.8).
	for r: Array in [[-6.0, -4.0, 0.0, 3.0], [-4.0, 0.4, 0.0, 0.85], [-4.0, 0.4, 2.45, 3.0], [0.4, 1.6, 0.0, 3.0], [1.6, 2.8, 2.35, 3.0], [2.8, 6.0, 0.0, 3.0]]:
		box(Vector3(r[0], r[2], z1), Vector3(r[1], r[3], BZ), brick, true, "stone", null, "BarFront")
	# Деревянные наличники и переплёт.
	for r: Array in [[-4.1, 0.5, 0.78, 0.9], [-4.1, 0.5, 2.4, 2.52], [-4.1, -3.98, 0.9, 2.4], [0.38, 0.5, 0.9, 2.4], [-2.6, -2.52, 0.9, 2.4], [-1.1, -1.02, 0.9, 2.4], [1.48, 1.62, 0.0, 2.45], [2.78, 2.92, 0.0, 2.45], [1.48, 2.92, 2.33, 2.47]]:
		box(Vector3(r[0], r[2], z1 - 0.05), Vector3(r[1], r[3], BZ + 0.06), wood, false, "wood", null, "Trim")
	for x: float in [-4.0, -2.52, -1.02]:
		var w := 1.4 if x < -3.0 else (1.42 if x < -2.0 else 1.4)
		var d := breakable("glass", Vector3(x + w * 0.5, 0.9, BZ - 0.17), Vector3(w, 1.5, 0.05), 0.0, 5.0, 16)
		var mi := MeshInstance3D.new()
		mi.name = "Pane"
		var bm := BoxMesh.new()
		bm.size = Vector3(w, 1.5, 0.015)
		mi.mesh = bm
		mi.position.y = 0.75
		mi.material_override = _glass()
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.add_child(mi)
	# Дверь.
	var door := Door.new()
	door.name = "BarDoor"
	door.position = Vector3(1.62, 0, BZ - 0.2)
	_door_leaf(door, 1.16, 2.33, tex("painted_metal_shutter", Color(0.5, 0.12, 0.1), 0.6, 0.6), true)
	root.add_child(door)
	# Коробка зала.
	box(Vector3(-6, -0.2, BB), Vector3(6, 0.0, BZ), floor_, true, "wood", null, "BarFloor")
	box(Vector3(-6, H, BB), Vector3(6, H + 0.2, z1), ceil_, true, "wood", null, "BarCeiling")
	box(Vector3(-6.3, 0, BB), Vector3(-6, H, z1), inner, true, "stone", null, "BarWest")
	box(Vector3(6, 0, BB), Vector3(6.3, H, z1), inner, true, "stone", null, "BarEast")
	box(Vector3(-6, 3.0, z1 - 0.02), Vector3(6, H, z1 + 0.05), plaster, false, "stone", null, "Lintel")
	# Внутренняя сторона фасада.
	for r: Array in [[-6.0, -4.05, 0.0, 3.0], [-4.05, 0.45, 0.0, 0.85], [-4.05, 0.45, 2.45, 3.0], [0.45, 1.55, 0.0, 3.0], [1.55, 2.85, 2.4, 3.0], [2.85, 6.0, 0.0, 3.0]]:
		box(Vector3(r[0], r[2], z1 - 0.03), Vector3(r[1], r[3], z1), inner, false, "stone", null, "BarFrontIn")
	# Задняя стена с проёмом служебной двери x 4.2..5.3.
	for r: Array in [[-6.0, 4.2, 0.0, H], [4.2, 5.3, 2.2, H], [5.3, 6.0, 0.0, H]]:
		box(Vector3(r[0], r[2], BB - 0.3), Vector3(r[1], r[3], BB), inner, true, "stone", null, "BarBack")
	var back := Door.new()
	back.name = "BackDoor"
	back.open_angle = -110.0
	back.position = Vector3(5.3, 0, BB - 0.15)
	back.rotation.y = PI
	_door_leaf(back, 1.1, 2.2, tex("rusty_metal_02", Color(0.5, 0.5, 0.5), 0.5, 0.8), false)
	root.add_child(back)
	# Подсобка за дверью.
	var grey := tex("concrete_wall_008", Color(0.4, 0.42, 0.45), 0.4)
	box(Vector3(2.6, -0.2, BB - 5), Vector3(6, 0, BB), grey, true, "stone", null, "StoreFloor")
	box(Vector3(2.6, 2.8, BB - 5), Vector3(6, 3.0, BB - 0.3), grey, true, "stone", null, "StoreCeil")
	box(Vector3(2.4, 0, BB - 5), Vector3(2.6, 2.8, BB - 0.3), grey, true, "stone", null, "StoreWest")
	box(Vector3(6, 0, BB - 5), Vector3(6.2, 2.8, BB - 0.3), grey, true, "stone", null, "StoreEast")
	box(Vector3(2.4, 0, BB - 5.2), Vector3(6.2, 2.8, BB - 5), grey, true, "stone", null, "StoreBack")
	# Деревянная панель понизу и балки.
	for s: Array in [[Vector3(-6, 0, BB), Vector3(-5.94, 1.05, z1)], [Vector3(5.94, 0, BB), Vector3(6, 1.05, z1)], [Vector3(-6, 0, BB), Vector3(4.1, 1.05, BB + 0.06)]]:
		box(s[0], s[1], wood, false, "wood", null, "Wainscot")
	for s: Array in [[Vector3(-6, 1.05, BB), Vector3(-5.9, 1.12, z1)], [Vector3(5.9, 1.05, BB), Vector3(6, 1.12, z1)]]:
		box(s[0], s[1], wood, false, "wood", null, "Rail")
	for z: float in [-28.6, -31.0, -33.6]:
		box(Vector3(-6, H - 0.22, z - 0.11), Vector3(6, H, z + 0.11), wood, false, "wood", null, "Beam")
	for c: Vector3 in [Vector3(-2.0, 0, -29.6), Vector3(2.7, 0, -29.6)]:
		box(c + Vector3(-0.24, 0, -0.24), c + Vector3(0.24, H, 0.24), brick, true, "stone", null, "Column")
		box(c + Vector3(-0.29, 0, -0.29), c + Vector3(0.29, 1.1, 0.29), wood, true, "wood", null, "ColumnWood")
		cover(c, Vector3(0.58, 1, 0.58))


func _glass() -> StandardMaterial3D:
	if not _mats.has("bar_glass"):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.45, 0.55, 0.6, 0.14)
		m.roughness = 0.06
		m.metallic_specular = 0.9
		_keep(m, "bar_glass")
	return _mats["bar_glass"]


func _door_leaf(door: Door, w: float, h: float, mat: Material, window: bool) -> void:
	var body := StaticBody3D.new()
	body.name = "Leaf"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", "wood" if window else "metal")
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(w, h, 0.06)
	cs.shape = sh
	cs.position = Vector3(w * 0.5, h * 0.5, 0)
	body.add_child(cs)
	door.add_child(body)
	var add := func(a: Vector3, b: Vector3, m: Material) -> void:
		var mi := MeshInstance3D.new()
		mi.name = "Panel"
		mi.mesh = box_mesh((b - a).abs(), m)
		mi.position = (a + b) * 0.5
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		body.add_child(mi, true)
	if window:
		for r: Array in [[0.0, w, 0.0, 1.25], [0.0, w, 1.95, h], [0.0, 0.28, 1.25, 1.95], [w - 0.28, w, 1.25, 1.95]]:
			add.call(Vector3(r[0], r[2], -0.03), Vector3(r[1], r[3], 0.03), mat)
		add.call(Vector3(0.28, 1.25, -0.006), Vector3(w - 0.28, 1.95, 0.006), _glass())
	else:
		add.call(Vector3(0, 0, -0.03), Vector3(w, h, 0.03), mat)
	var brass := plain("brass", Color(0.8, 0.58, 0.25), 0.3, 1.0)
	for s: float in [-1.0, 1.0]:
		add.call(Vector3(w - 0.12, 0.95, 0.05 * s), Vector3(w - 0.09, 1.2, 0.08 * s), brass)


# --- бар: обстановка ---------------------------------------------------------------

const BAR := -32.4        # линия стойки

func _bar_inside() -> void:
	var wood := tex("old_wood_floor", Color(0.36, 0.2, 0.13), 0.7, 0.45)
	var top := tex("old_wood_floor", Color(0.55, 0.32, 0.2), 0.9, 0.22)
	# Стойка с медной подножкой.
	box(Vector3(-4.8, 0, BAR - 0.3), Vector3(2.6, 1.02, BAR + 0.25), wood, true, "wood", null, "Counter")
	box(Vector3(-4.95, 1.02, BAR - 0.4), Vector3(2.75, 1.1, BAR + 0.38), top, true, "wood", null, "CounterTop")
	box(Vector3(-4.95, 0, BB + 0.9), Vector3(-4.4, 1.1, BAR - 0.3), wood, true, "wood", null, "CounterSide")
	for x in range(-4, 3):
		box(Vector3(x - 0.55, 0.16, BAR + 0.25), Vector3(x + 0.25, 0.86, BAR + 0.275), top, false, "wood", null, "CounterPanel")
	var rail := MeshInstance3D.new()
	rail.name = "FootRail"
	rail.mesh = _file(Neon.tube3([PackedVector3Array([Vector3(-4.8, 0.2, BAR + 0.45), Vector3(2.6, 0.2, BAR + 0.45)])] as Array[PackedVector3Array], 0.025, false, 10), "rail")
	rail.material_override = plain("brass", Color(0.8, 0.58, 0.25), 0.3, 1.0)
	nav.add_child(rail)
	cover(Vector3(-1.1, 0, BAR), Vector3(7.4, 1, 0.6))
	for x: float in [-3.6, -2.3, -1.0, 1.4]:
		prop("bar_chair_round_01", Vector3(x, 0, BAR + 0.95), rng.randf() * TAU, 1.0, null, false)
		hull(Vector3(x, 0, BAR + 0.95), Vector3(0.4, 0.75, 0.4), 0.0, "wood", "Stool")
	# Полки за стойкой с бутылками и подсветкой.
	var shelf := tex("old_wood_floor", Color(0.3, 0.17, 0.11), 0.7, 0.4)
	for y: float in [1.15, 1.6, 2.05]:
		box(Vector3(-3.9, y, BB + 0.02), Vector3(2.4, y + 0.035, BB + 0.3), shelf, false, "wood", null, "Shelf")
	for x: float in [-3.95, -1.85, 0.3, 2.4]:
		box(Vector3(x - 0.03, 1.0, BB + 0.02), Vector3(x + 0.03, 2.5, BB + 0.3), shelf, false, "wood", null, "ShelfSide")
	box(Vector3(-3.98, 0, BB + 0.02), Vector3(2.43, 0.95, BB + 0.42), wood, true, "wood", null, "BackCabinet")
	var kinds := ["bordeaux", "alsace", "burgundy", "champagne"]
	for y: float in [1.185, 1.635, 2.085]:
		var x := -3.75
		while x < 2.3:
			if absf(fposmod(x + 3.95, 2.12) - 0.0) > 0.12 and rng.randf() < 0.86:
				_bottle(kinds[rng.randi() % 4], Vector3(x, y, BB + 0.14 + rng.randf() * 0.06))
			x += rng.randf_range(0.13, 0.24)
	for x: float in [-3.2, -0.4, 0.9, 2.2]:
		_bottle(kinds[rng.randi() % 4], Vector3(x, 1.1, BAR - 0.05 + rng.randf() * 0.2))
	_mirror(Vector3(-0.8, 1.75, BB + 0.012))
	prop("boombox", Vector3(1.95, 1.1, BAR - 0.12), 0.25, 0.85, null, false)
	prop("cigarette_pack", Vector3(-1.4, 1.1, BAR + 0.12), 1.1, 1.0, null, false)
	# Столики, стулья, диваны.
	for t: Array in [[Vector3(-4.2, 0, -28.3), 0.1], [Vector3(0.6, 0, -28.6), 0.6], [Vector3(4.6, 0, -31.6), 1.4]]:
		_table(t[0], t[1])
	prop("sofa_02", Vector3(-5.45, 0, -30.6), W, 1.0, null, false)
	hull(Vector3(-5.45, 0, -30.6), Vector3(1.8, 0.7, 0.8), W, "wood", "Sofa")
	prop("small_wooden_table_01", Vector3(-4.3, 0, -30.7), W + 0.05, 1.0, null, false)
	hull(Vector3(-4.3, 0, -30.7), Vector3(0.92, 0.53, 0.44), W, "wood", "LowTable")
	_bottle("burgundy", Vector3(-4.35, 0.53, -30.5))
	prop("sofa_02", Vector3(5.5, 0, -28.6), -W, 1.0, null, false)
	hull(Vector3(5.5, 0, -28.6), Vector3(1.8, 0.7, 0.8), W, "wood", "Sofa")
	# Стены.
	prop("dartboard", Vector3(5.93, 1.75, -30.6), -W, 1.0, null, false)
	prop("wall_clock", Vector3(3.3, 2.5, BB + 0.02), 0.0, 1.5, null, false)
	for p: Array in [[Vector3(-5.97, 1.85, -29.2), W], [Vector3(-5.97, 1.9, -31.6), W], [Vector3(5.97, 1.9, -28.0), -W], [Vector3(5.97, 1.85, -33.4), -W]]:
		prop("fancy_picture_frame_02", p[0], p[1], 1.0, null, false)
	prop("television_02", Vector3(-4.7, 1.1, BB + 0.6 + 0.35), 0.55, 1.0, null, false)
	prop("standing_chalkboard_01", Vector3(3.75, 0, -27.3), PI - 0.45, 1.0, null, false)
	hull(Vector3(3.75, 0, -27.3), Vector3(0.9, 1.5, 0.5), -0.45, "wood", "Chalkboard")
	decal_text("СЕГОДНЯ\nвиски — есть\nзакуска — нет\nтаблетки —\nне спрашивать", Vector3(3.75, 0.93, -27.3) + Basis(Vector3.UP, PI - 0.45) * Vector3(0.02, 0, 0.235), PI - 0.45, 0.085, Color(0.85, 0.85, 0.8)).rotation.x = -0.2
	prop("wooden_display_shelves_01", Vector3(5.75, 0, -34.6), -W, 1.0, null, false)
	hull(Vector3(5.75, 0, -34.6), Vector3(1.08, 1.56, 0.4), W, "wood", "Shelves")
	for i in 3:
		var pos := Vector3(3.2 + i * 0.5, 0, BB - 4.3 + i * 0.4)
		prop("plastic_crate_01", pos, rng.randf(), 1.2, null, false)
	prop("cardboard_box_01", Vector3(3.1, 0, BB - 1.4), 0.4, 1.2, null, false)
	var fan := prop("ceiling_fan", Vector3(0.4, H - 0.2, -30.2), 0.0, 1.0, null, false, ["ceiling_fan"])
	var blades := Node3D.new()
	blades.name = "Blades"
	blades.set_script(load("res://world/spinner.gd"))
	fan.add_child(blades)
	var bl := _node("ceiling_fan", "ceiling_fan_blades")
	put("ceiling_fan", "ceiling_fan_blades", bl.transform, blades, false).gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC


func _mirror(at: Vector3) -> void:
	var q := MeshInstance3D.new()
	q.name = "Mirror"
	var m := QuadMesh.new()
	m.size = Vector2(6.2, 1.4)
	q.mesh = m
	q.position = at
	q.material_override = plain("mirror", Color(0.55, 0.5, 0.45), 0.08, 1.0)
	q.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	nav.add_child(q)


func _bottle(kind: String, pos: Vector3) -> void:
	var d := breakable("bottle", pos, Vector3(0.09, 0.32, 0.09), rng.randf() * TAU, 1.0, 16)
	var src := _node("wine_bottles_01", "wine_bottles_01_" + kind)
	var mi := put("wine_bottles_01", "wine_bottles_01_" + kind, Transform3D(src.transform.basis, Vector3.ZERO), d, false)
	mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Прозрачное стекло из набора здесь выходит белым: заменяем на тёмное бутылочное.
	for i in mi.mesh.get_surface_count():
		var name_ := src.mesh.surface_get_material(i).resource_name
		if name_.contains("_glass_"):
			mi.set_surface_override_material(i, _dark_glass(name_.get_slice("_glass_", 1)))
		elif name_.contains("_wine_"):
			mi.set_surface_override_material(i, _dark_glass("wine"))


func _dark_glass(id: String) -> StandardMaterial3D:
	var key := "bottle_" + id
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = {"orange": Color(0.2, 0.075, 0.015), "yellow": Color(0.17, 0.12, 0.025), "clear": Color(0.1, 0.12, 0.12), "green": Color(0.015, 0.07, 0.03), "wine": Color(0.05, 0.006, 0.008)}.get(id, Color(0.03, 0.07, 0.04))
		m.roughness = 0.06
		m.metallic_specular = 0.9
		_keep(m, key)
	return _mats[key]


## Перекрашивает предмет: своя копия материала с другим оттенком.
func _tint(holder: Node3D, key: String, color: Color) -> void:
	for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var id := "%s_%d" % [key, i]
			if not _mats.has(id):
				var m := mi.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
				m.albedo_color = color
				_keep(m, id)
			mi.set_surface_override_material(i, _mats[id])


func _table(pos: Vector3, yaw: float) -> void:
	var top := tex("old_wood_floor", Color(0.5, 0.3, 0.19), 0.9, 0.3)
	var leg := plain("iron", Color(0.05, 0.05, 0.055), 0.45, 0.8)
	var t := MeshInstance3D.new()
	t.name = "TableTop"
	var c := CylinderMesh.new()
	c.top_radius = 0.45
	c.bottom_radius = 0.45
	c.height = 0.04
	c.radial_segments = 32
	c.add_uv2 = true
	t.mesh = c
	t.material_override = top
	t.position = pos + Vector3.UP * 0.74
	nav.add_child(t, true)
	for p: Array in [[0.03, 0.72, 0.36], [0.25, 0.03, 0.015]]:
		var l := MeshInstance3D.new()
		l.name = "TableLeg"
		var cm := CylinderMesh.new()
		cm.top_radius = p[0]
		cm.bottom_radius = p[0]
		cm.height = p[1]
		cm.radial_segments = 20
		cm.add_uv2 = true
		l.mesh = cm
		l.material_override = leg
		l.position = pos + Vector3.UP * p[2]
		nav.add_child(l, true)
	hull(pos, Vector3(0.8, 0.76, 0.8), yaw, "wood", "Table")
	cover(pos, Vector3(0.9, 1, 0.9), yaw)
	_bottle(["bordeaux", "burgundy"][rng.randi() % 2], pos + Vector3(0.12, 0.76, 0.05))
	for i in 2:
		var a := yaw + PI * i + 0.3
		var at := pos + Vector3(sin(a), 0, cos(a)) * 0.78
		_tint(prop("painted_wooden_chair_01", at, a + PI + rng.randf_range(-0.3, 0.3), 1.0, null, false), "chair_dark", Color(0.3, 0.16, 0.09))
		hull(at, Vector3(0.45, 0.9, 0.45), a, "wood", "Chair")


# --- переулок: предметы ----------------------------------------------------------

func _barrier(pos: Vector3, yaw: float) -> void:
	prop("concrete_road_barrier_02", pos, yaw)
	hull(pos, Vector3(1.57, 1.1, 0.44), yaw, "stone", "Barrier")
	cover(pos, Vector3(1.57, 1, 0.44), yaw)


func _crates(pos: Vector3, yaw: float, stack: int) -> void:
	for i in stack:
		var y := 0.455 * i
		var turn := yaw + rng.randf_range(-0.12, 0.12)
		var d := breakable("crate", pos + Vector3.UP * y, Vector3(0.53, 0.455, 1.17), turn, 90.0)
		for n in ["wooden_crate_02_crate", "wooden_crate_02_lid"]:
			var src := _node("wooden_crate_02", n)
			put("wooden_crate_02", n, src.transform, d)


func _tank(pos: Vector3) -> void:
	var d := breakable("tank", pos, Vector3(0.34, 0.95, 0.34), rng.randf() * TAU, 40.0)
	var src := _node("propane_tank", "propane_tank")
	put("propane_tank", "propane_tank", Transform3D(src.transform.basis.scaled(Vector3.ONE * 1.7), Vector3.ZERO), d)


func _barrels(list: Array) -> void:
	for p: Vector3 in list:
		prop("barrel_03", p, rng.randf() * TAU)
		hull(p, Vector3(0.58, 0.93, 0.58), 0.0, "metal", "Barrel")


func _alley_props() -> void:
	_barrier(Vector3(-1.7, 0, 10.2), 0.12)
	_barrier(Vector3(2.4, 0, 6.6), -0.1)
	_barrier(Vector3(-2.6, 0, -0.6), 0.06)
	_barrier(Vector3(0.6, 0, -9.2), -0.16)
	_barrier(Vector3(-2.2, 0, -16.6), 0.1)
	_barrier(Vector3(2.0, 0, -20.2), -0.08)
	_barrier(Vector3(6.6, 0, -4.6), W + 0.2)
	for c: Array in [[Vector3(-3.0, 0, 5.2), 0.3, 2], [Vector3(-3.55, 0, 5.4), 0.12, 3], [Vector3(2.9, 0, 1.2), 1.4, 2], [Vector3(8.6, 0, -11.6), 1.2, 3], [Vector3(9.0, 0, -10.8), 1.5, 2], [Vector3(3.2, 0, -16.0), 0.2, 2], [Vector3(-3.4, 0, -21.6), 1.3, 3], [Vector3(-3.0, 0, -10.6), 0.1, 2]]:
		_crates(c[0], c[1], c[2])
		cover(c[0], Vector3(0.7, 1, 1.3), c[1])
	for t: Vector3 in [Vector3(8.2, 0, -7.0), Vector3(8.65, 0, -7.2), Vector3(-3.5, 0, -1.6), Vector3(3.4, 0, -21.6)]:
		_tank(t)
	_barrels([Vector3(4.2, 0.08, 9.0), Vector3(4.35, 0.08, 9.75), Vector3(3.7, 0.0, 9.5), Vector3(-4.3, 0.08, -14.3), Vector3(-4.25, 0.08, -15.0), Vector3(9.9, 0, -3.2), Vector3(10.3, 0, -3.9)])
	cover(Vector3(4.1, 0, 9.4), Vector3(1, 1, 1.4))
	cover(Vector3(-4.2, 0, -14.6), Vector3(1, 1, 1.4))
	for car: Array in [[Vector3(-3.0, 0.0, 16.4), 0.06], [Vector3(9.4, 0.0, -13.0 + 5.4), 0.0]]:
		if car[0].x > 5.0:
			continue
		prop("covered_car", car[0], car[1])
		hull(car[0], Vector3(1.75, 1.35, 4.3), car[1], "metal", "Car")
		cover(car[0], Vector3(1.75, 1, 4.3), car[1])
	for t: Array in [[Vector3(4.3, 0.08, 3.6), -W], [Vector3(-4.2, 0.08, 9.0), W], [Vector3(4.35, 0.08, -23.8), -W]]:
		prop("metal_trash_can", t[0], t[1])
		hull(t[0], Vector3(1.8, 0.9, 0.55), t[1], "metal", "TrashCans")
	for p: Vector3 in [Vector3(-4.4, 0.08, 10.6), Vector3(-4.1, 0.08, 11.1), Vector3(4.4, 0.08, 5.1), Vector3(4.2, 0.08, 5.7), Vector3(-4.3, 0.08, -19.0), Vector3(4.5, 0.08, -22.3), Vector3(5.5, 0, -13.4), Vector3(6.1, 0, -13.5)]:
		prop("trashbag", p, rng.randf() * TAU, rng.randf_range(0.9, 1.25))
	for i in 5:
		var d := breakable("box", Vector3([-4.3, -4.25, 4.45, 9.9, 10.2][i], [0.08, 0.42, 0.08, 0.0, 0.0][i], [2.6, 2.65, -17.6, -12.6, -11.9][i]), Vector3(0.4, 0.34, 0.5), rng.randf_range(-0.4, 0.4), 12.0)
		var src := _node("cardboard_box_01", "cardboard_box_01")
		put("cardboard_box_01", "cardboard_box_01", src.transform, d)
	# Стены: кондиционеры, щиты, трубы, лестницы.
	for a: Array in [[Vector3(-4.83, 3.7, 8.6), W], [Vector3(-4.83, 6.6, -4.4), W], [Vector3(4.83, 3.8, 12.4), -W], [Vector3(4.83, 6.8, -17.4), -W], [Vector3(-4.83, 3.7, -13.4), W], [Vector3(4.83, 6.7, 3.0), -W]]:
		prop("exterior_aircon_unit", a[0], a[1], 1.0, null, true, ["exterior_aircon_unit" if rng.randf() < 0.5 else "exterior_aircon_unit_rusted"])
	for a: Array in [[Vector3(4.93, 1.5, 12.0), -W], [Vector3(-4.75, 1.5, -11.0), W], [Vector3(10.95, 1.5, -12.6), -W]]:
		prop("power_box_01", a[0], a[1])
	prop("utility_box_01", Vector3(4.6, 0.08, 16.6), -W)
	hull(Vector3(4.6, 0.08, 16.6), Vector3(0.52, 1.12, 0.43), W, "metal", "UtilityBox")
	prop("korean_public_payphone_01", Vector3(4.86, 1.05, 14.6), -W)
	const P := "modular_pipes"
	for c: Array in [[Vector3(4.86, 0.1, 8.0), 5], [Vector3(4.86, 0.1, 8.16), 5], [Vector3(-4.7, 0.8, 4.4), 5], [Vector3(-4.88, 0.1, -8.0), 5], [Vector3(4.86, 0.1, -15.4), 5]]:
		for i: int in c[1]:
			put(P, P + "_pipe_200cm_metal", Transform3D(Basis.IDENTITY, c[0] + Vector3.UP * 2.0 * i))
	const D := "modular_airduct_rectangular_01"
	for i in 5:
		put(D, D + "_tripple_01", Transform3D(Basis.IDENTITY, Vector3(4.55, 3.55, -24.6 + 1.8 * i)))
	const E := "modular_fire_escape"
	for e: Array in [[-4.35, 4.0], [-4.35, -7.0]]:
		for f in 3:
			var y := 3.6 + 3.0 * f
			var b := Basis(Vector3.UP, W)
			put(E, E + "_platform_middle", Transform3D(b, Vector3(e[0], y, e[1])))
			put(E, E + "_railing_middle", Transform3D(b, Vector3(e[0], y + 0.95, e[1])))
			if f < 2:
				put(E, E + "_stairs", Transform3D(b, Vector3(e[0] - 0.1, y + 2.35, e[1])))
		put(E, E + "_ladder_bottom", Transform3D(Basis(Vector3.UP, W), Vector3(e[0] + 0.45, 5.6, e[1] - 1.6)))
	for w: Array in [[Vector3(-5, 7.2, 13), Vector3(5, 6.6, 11.5), 0.9], [Vector3(-5, 6.8, 11.8), Vector3(5, 7.6, 14), 0.7], [Vector3(-5, 8.6, 1), Vector3(5, 7.8, -1.6), 1.0], [Vector3(-5, 5.9, -11.5), Vector3(5, 6.1, -15), 0.8], [Vector3(-5, 9.0, -19), Vector3(5, 8.4, -18), 1.1], [Vector3(-5, 5.4, 2.4), Vector3(5, 5.5, 2.4), 0.5], [Vector3(-5, 5.5, -13.6), Vector3(5, 5.5, -14.4), 0.5]]:
		wire(w[0], w[1], w[2])
	# Аптека: закрытая витрина.
	prop("rollershutter_door", Vector3(-4.97, 0.0, 9.5 - 26 + 21.5 - 1.0), W, 1.0, null, true, ["rollershutter_door"])
	_poster(Vector3(-4.78, 1.75, 6.8), W, "РАЗЫСКИВАЕТСЯ\nАСПИРИН", "последний раз видели в 1997 году")
	_poster(Vector3(4.985, 1.75, 6.2), -W, "БОЛИТ ГОЛОВА?", "у нас тоже")
	_poster(Vector3(-4.985, 1.8, -17.0), W, "ПРОПАЛА СОВЕСТЬ", "нашедшего просим оставить себе")
	_poster(Vector3(4.985, 1.8, -24.4), -W, "НЕ СТРЕЛЯТЬ", "после 23:00")
	_poster(Vector3(10.985, 1.8, -3.4), -W, "СКЛАД №9", "обезболивающее не хранится")


func _poster(pos: Vector3, yaw: float, title: String, small: String) -> void:
	var b := Basis(Vector3.UP, yaw)
	var q := MeshInstance3D.new()
	q.name = "Poster"
	var m := QuadMesh.new()
	m.size = Vector2(0.62, 0.88)
	m.add_uv2 = true
	q.mesh = m
	q.material_override = tex("worn_plaster_wall", Color(0.62, 0.56, 0.44), 0.7, 0.7)
	q.transform = Transform3D(b * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05)), pos)
	nav.add_child(q, true)
	decal_text(title, Vector3(0, 0.12, 0.004), 0.0, 0.085 if title.length() < 14 else 0.07, Color(0.45, 0.05, 0.04), "Oswald", q).width = 480
	var s := decal_text(small, Vector3(0, -0.22, 0.004), 0.0, 0.042, Color(0.08, 0.07, 0.06), "Oswald", q)
	s.width = 780
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# --- вывески ---------------------------------------------------------------------

func _tube(parent: Node3D, paths: Array[PackedVector2Array], color: Color, energy: float, radius: float, at := Vector3.ZERO, own_mat := true) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Tube"
	mi.mesh = _file(Neon.tube(paths, radius), "neon")
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.resource_local_to_scene = own_mat
	mi.material_override = m
	mi.position = at
	mi.set_meta("tube", true)
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi, true)
	# Толстый двойник виден только пробам отражений: вывеска читается в лужах.
	var twin := MeshInstance3D.new()
	twin.name = "Reflection"
	twin.mesh = _file(Neon.tube(paths, 0.045, true, 4), "glow")
	twin.material_override = plain("reflect_" + color.to_html(false), color, 1.0, 0.0, energy * 2.2)
	twin.layers = Level.REFLECTION_LAYER
	twin.position = at
	twin.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(twin, true)



func _sign(pos: Vector3, yaw: float, flicker := 0.0) -> Neon:
	var n := Neon.new()
	n.name = "Neon"
	n.position = pos
	n.rotation.y = yaw
	n.flicker = flicker
	n.hum = flicker > 0.0
	root.add_child(n, true)
	return n


static func _capsule(w: float, r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 13:
		p.append(Vector2(w * 0.5 - r, 0) + Vector2.from_angle(-PI / 2 + PI * i / 12.0) * r)
	for i in 13:
		p.append(Vector2(-w * 0.5 + r, 0) + Vector2.from_angle(PI / 2 + PI * i / 12.0) * r)
	return p


func _signs() -> void:
	var script_ := load("res://assets/fonts/Pacifico.ttf") as FontFile
	var bold := load("res://assets/fonts/Oswald.ttf") as FontFile
	var plate := plain("sign_plate", Color(0.035, 0.035, 0.04), 0.75, 0.2)
	# Бар «Последняя таблетка».
	box(Vector3(-4.3, 2.95, BZ), Vector3(3.5, 4.75, BZ + 0.16), plate, false, "metal", null, "SignPlate")
	var s := _sign(Vector3(-0.9, 0, BZ + 0.24), 0.0)
	_tube(s, Neon.outlines(script_, "Последняя", 0.46), Color(1.0, 0.13, 0.28), 5.0, 0.016, Vector3(-0.8, 4.05, 0))
	_tube(s, Neon.outlines(bold, "ТАБЛЕТКА", 0.62, 0.07), Color(0.35, 0.85, 1.0), 4.2, 0.018, Vector3(-0.1, 3.14, 0))
	var pill := _sign(Vector3(2.5, 4.15, BZ + 0.24), 0.0, 0.7)
	pill.rotation.z = 0.5
	_tube(pill, [_capsule(1.15, 0.24)] as Array[PackedVector2Array], Color(1.0, 0.75, 0.35), 4.5, 0.018)
	_tube(pill, [PackedVector2Array([Vector2(0, -0.24), Vector2(0, 0.24), Vector2(0.004, 0.0)])] as Array[PackedVector2Array], Color(1.0, 0.75, 0.35), 4.5, 0.016)
	# Аптека напротив: мигает и давно закрыта.
	box(Vector3(-5.0, 2.62, 1.9), Vector3(-4.72, 3.42, 5.9), plate, false, "metal", null, "SignPlate")
	var ap := _sign(Vector3(-4.66, 2.78, 3.6), W, 0.35)
	_tube(ap, Neon.outlines(bold, "АПТЕКА", 0.46, 0.06), Color(0.15, 1.0, 0.45), 4.0, 0.015)
	var cross := _sign(Vector3(-4.2, 4.2, 6.4), 0.0, 0.5)
	var c := PackedVector2Array()
	for p: Vector2 in [Vector2(-1, -3), Vector2(1, -3), Vector2(1, -1), Vector2(3, -1), Vector2(3, 1), Vector2(1, 1), Vector2(1, 3), Vector2(-1, 3), Vector2(-1, 1), Vector2(-3, 1), Vector2(-3, -1), Vector2(-1, -1)]:
		c.append(p * 0.12)
	_tube(cross, [c] as Array[PackedVector2Array], Color(0.15, 1.0, 0.45), 4.5, 0.016)
	_tube(cross, [_scaled(c, 0.7)] as Array[PackedVector2Array], Color(0.15, 1.0, 0.45), 3.0, 0.012)
	box(Vector3(-5.0, 4.18, 6.37), Vector3(-4.5, 4.22, 6.41), plate, false, "metal", null, "Arm")
	# Ломбард, вертикально над переулком.
	box(Vector3(4.1, 3.7, 0.52), Vector3(4.72, 8.0, 0.64), plate, false, "metal", null, "SignPlate")
	for y: float in [4.1, 7.6]:
		box(Vector3(4.7, y, 0.55), Vector3(5.0, y + 0.05, 0.61), plate, false, "metal", null, "Arm")
	for side in 2:
		var lom := _sign(Vector3(4.41, 0, 0.7 if side == 0 else 0.46), 0.0 if side == 0 else PI, 0.0)
		var word := "ЛОМБАРД"
		for i in word.length():
			_tube(lom, Neon.outlines(bold, word[i], 0.4), Color(0.25, 0.5, 1.0) if i != 3 else Color(0.7, 0.35, 1.0), 4.0, 0.014, Vector3(0, 7.45 - i * 0.56, 0))
	# «Скупка таблеток» во дворе.
	var y := _sign(Vector3(8.0, 3.35, -13.86), 0.0, 0.25)
	_tube(y, Neon.outlines(bold, "СКУПКА", 0.36, 0.05), Color(1.0, 0.45, 0.1), 4.0, 0.014)
	box(Vector3(6.6, 3.2, -14.0), Vector3(9.4, 3.9, -13.93), plate, false, "metal", null, "SignPlate")
	# В зале.
	var inb := _sign(Vector3(-0.8, 2.62, BB + 0.12), 0.0)
	_tube(inb, Neon.outlines(script_, "Лечим временем", 0.3), Color(1.0, 0.25, 0.4), 3.4, 0.011)
	var beer := _sign(Vector3(-5.86, 2.3, -28.0), W, 0.3)
	_tube(beer, Neon.outlines(bold, "ПИВО", 0.3, 0.05), Color(1.0, 0.7, 0.2), 3.2, 0.011)
	# Обратный отсчёт: табличка у входа.
	decal_text("Дней без перестрелки: 0", Vector3(3.95, 1.75, BZ + 0.02), 0.0, 0.13, Color(0.9, 0.85, 0.7))


static func _scaled(p: PackedVector2Array, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in p:
		out.append(v * k)
	return out


# --- свет ---------------------------------------------------------------------------

func omni(title: String, pos: Vector3, color: Color, energy: float, radius: float, shadow := 9, spec := 1.0, size := 0.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.omni_range = radius
	l.omni_attenuation = 1.3
	_light(l, title, pos, color, energy, shadow, spec, size)
	return l


func spot(title: String, pos: Vector3, to: Vector3, color: Color, energy: float, radius: float, angle: float, shadow := 9, spec := 1.0) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.spot_range = radius
	l.spot_angle = angle
	l.spot_angle_attenuation = 0.8
	l.spot_attenuation = 1.1
	var d := (to - pos).normalized()
	l.basis = Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
	_light(l, title, pos, color, energy, shadow, spec, 0.05)
	return l


func _light(l: Light3D, title: String, pos: Vector3, color: Color, energy: float, shadow: int, spec: float, size: float) -> void:
	l.name = title
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.light_specular = spec
	l.light_size = size
	l.light_bake_mode = Light3D.BAKE_DYNAMIC
	l.shadow_bias = 0.05
	l.light_indirect_energy = 2.0
	l.distance_fade_enabled = true
	l.distance_fade_begin = 34.0
	l.distance_fade_length = 8.0
	if shadow < 9:
		l.set_meta("shadow", shadow)
		l.add_to_group("shadow_light", true)
	root.add_child(l, true)


func _lamp(pos: Vector3, color: Color, energy: float, radius: float, shadow: int, scale_ := 1.0) -> void:
	var l := spot("HangingLight", pos + Vector3(0, -1.2 * scale_, 0), pos + Vector3(0, -5, 0), color, energy, radius, 62.0, shadow)
	var d := breakable("lamp", pos + Vector3(0, -1.34 * scale_, 0), Vector3(0.5, 0.4, 0.5) * scale_, 0.0, 10.0, 16)
	var src := _node("hanging_industrial_lamp", "hanging_industrial_lamp")
	var mi := put("hanging_industrial_lamp", "hanging_industrial_lamp", Transform3D(src.transform.basis.scaled(Vector3.ONE * scale_), Vector3(0, 1.34 * scale_, 0)), d, false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bulb := MeshInstance3D.new()
	bulb.name = "Bulb"
	var sm := SphereMesh.new()
	sm.radius = 0.12 * scale_
	sm.height = 0.2 * scale_
	sm.radial_segments = 16
	sm.rings = 8
	bulb.mesh = sm
	bulb.position.y = -0.02
	bulb.material_override = plain("bulb_" + color.to_html(false), color, 0.5, 0.0, 7.0)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulb.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	d.add_child(bulb)
	d.lights = [NodePath("../../" + str(l.name))] as Array[NodePath]


func _lights() -> void:
	var warm := Color(1.0, 0.68, 0.36)
	var cold := Color(0.55, 0.72, 1.0)
	# Уличный фонарь у начала.
	prop("street_lamp_01", Vector3(4.3, 0.08, 12.6), W, 1.15)
	hull(Vector3(4.3, 0.08, 12.6), Vector3(0.25, 4.0, 0.25), 0.0, "metal", "LampPost")
	spot("StreetLamp", Vector3(3.9, 4.35, 12.6), Vector3(2.4, 0, 12.4), warm, 9.0, 10.0, 58.0, 1)
	omni("StreetLampGlow", Vector3(3.6, 3.6, 12.6), warm, 0.9, 6.0)
	# Холодный контровой с улицы: рисует силуэты и дождь.
	spot("Backlight", Vector3(1.0, 7.5, 27.0), Vector3(-0.3, 0.5, 6.0), cold, 14.0, 34.0, 24.0, 5, 0.6)
	# Вывески.
	omni("BarNeonRed", Vector3(-1.6, 3.9, -24.6), Color(1.0, 0.14, 0.27), 3.4, 9.0, 9, 0.6)
	omni("BarNeonBlue", Vector3(-0.8, 3.0, -24.2), Color(0.3, 0.75, 1.0), 1.6, 7.0, 9, 0.6)
	omni("PharmacyGreen", Vector3(-3.9, 3.2, 4.4), Color(0.15, 1.0, 0.45), 2.0, 7.0, 9, 0.6)
	omni("PawnBlue", Vector3(3.6, 5.2, 0.6), Color(0.28, 0.42, 1.0), 2.8, 8.5, 9, 0.6)
	omni("YardOrange", Vector3(8.0, 3.0, -13.0), Color(1.0, 0.45, 0.12), 1.8, 6.5)
	# Лампы на проводах и прожектор двора.
	_lamp(Vector3(0.3, 5.0, 2.4), warm, 7.0, 8.0, 2)
	_lamp(Vector3(-0.6, 5.0, -14.0), Color(0.75, 0.88, 1.0), 6.5, 8.0, 3)
	prop("security_light", Vector3(10.8, 4.0, -8.0), -W, 1.4)
	spot("YardFlood", Vector3(10.4, 4.0, -8.0), Vector3(5.4, 0, -7.4), Color(0.85, 0.93, 1.0), 9.0, 13.0, 52.0, 4)
	# Свет из окна бара на мостовую.
	spot("WindowLight", Vector3(-1.8, 2.3, -26.8), Vector3(-1.8, 0, -23.4), Color(1.0, 0.6, 0.28), 5.0, 7.0, 55.0)
	# Зал.
	for x: float in [-3.3, -0.9, 1.5]:
		_lamp(Vector3(x, H, BAR + 0.1), Color(1.0, 0.7, 0.4), 3.6, 4.5, 6 if x != -0.9 else 0, 0.8)
	_lamp(Vector3(0.6, H, -28.6), Color(1.0, 0.66, 0.36), 4.2, 5.0, 7, 0.9)
	_lamp(Vector3(-4.2, H, -28.8), Color(1.0, 0.6, 0.3), 3.6, 4.6, 8, 0.9)
	_lamp(Vector3(4.6, H, -31.4), Color(1.0, 0.62, 0.32), 3.6, 4.6, 8, 0.9)
	omni("ShelfRed", Vector3(-0.8, 2.3, -35.2), Color(1.0, 0.25, 0.32), 1.5, 5.0)
	omni("StoreLight", Vector3(4.4, 2.4, -39.0), Color(0.7, 0.9, 1.0), 2.0, 5.0)
	# Запечённая подсветка: на скорость не влияет, но убирает чёрные провалы.
	for p: Array in [[Vector3(-3.6, 2.7, -30.0), 1.5], [Vector3(3.8, 2.7, -33.4), 1.6], [Vector3(0.4, 2.9, -28.0), 1.3], [Vector3(-1.0, 2.6, -34.0), 1.2]]:
		var l := omni("Fill", p[0], Color(1.0, 0.6, 0.35), p[1], 6.5)
		l.light_bake_mode = Light3D.BAKE_STATIC
	omni("TvLight", Vector3(-4.4, 1.5, -34.6), Color(0.5, 0.7, 1.0), 0.7, 2.6)


func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/textures/night.hdr")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 0.35
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.42, 0.68)
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.5
	env.tonemap_agx_contrast = 1.35
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_strength = 1.05
	env.glow_bloom = 0.03
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.13, 0.22)
	env.fog_density = 0.012
	env.fog_sky_affect = 0.6
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.022
	env.volumetric_fog_albedo = Color(0.75, 0.82, 0.95)
	env.volumetric_fog_length = 44.0
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_ambient_inject = 0.1
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 1.8
	env.ssr_max_steps = 48
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.name = "World"
	we.environment = env
	we.add_to_group("world_env", true)
	root.add_child(we)
	# Отражения: по пробе на отрезок переулка, двор и зал.
	for a: Array in [["ProbeStart", Vector3(0, 4, 14), Vector3(10, 8, 16), false], ["ProbeMid", Vector3(0, 4, -1), Vector3(10, 8, 14), false], ["ProbeYard", Vector3(8, 4, -8), Vector3(6, 8, 12), false], ["ProbeBarFront", Vector3(0, 4, -17), Vector3(10, 8, 18), false], ["ProbeBar", Vector3(0, 1.75, -31.2), Vector3(12, 3.5, 9.6), true]]:
		var p := ReflectionProbe.new()
		p.name = a[0]
		p.position = a[1]
		p.size = a[2] + Vector3(0.6, 0.4, 0.6)
		p.origin_offset = Vector3(0, 1.6 - (a[1] as Vector3).y, 0)
		p.box_projection = true
		p.interior = a[3]
		p.max_distance = 60.0
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.enable_shadows = false
		p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		p.add_to_group("probe", true)
		root.add_child(p)
	var rain := Node3D.new()
	rain.name = "Rain"
	rain.set_script(load("res://world/rain.gd"))
	rain.set("areas", [AABB(Vector3(-5, 0, -25.8), Vector3(10, 11, 23.8)), AABB(Vector3(-5, 0, -2), Vector3(10, 11, 23)), AABB(Vector3(5, 0, -14), Vector3(6, 11, 12))] as Array[AABB])
	root.add_child(rain)
	# Отсечение невидимого: из зала не видно переулок и наоборот.
	for a: Array in [[Vector3(-4.0, 6, -26.2), Vector3(12, 12, 0.2)], [Vector3(-5.6, 6, -1.5), Vector3(0.6, 12, 49)], [Vector3(8.5, 6, 10.5), Vector3(6.4, 12, 24.4)], [Vector3(8.5, 6, -20), Vector3(6.4, 12, 11.4)]]:
		var o := OccluderInstance3D.new()
		o.name = "Occluder"
		var bo := BoxOccluder3D.new()
		bo.size = a[1]
		o.occluder = bo
		o.position = a[0]
		if (a[0] as Vector3).z < -26.0:
			o.position = Vector3(0, 7.6, -26.5)
			bo.size = Vector3(12, 9, 0.8)
		root.add_child(o, true)
	var lm := LightmapGI.new()
	lm.name = "Lightmap"
	lm.quality = LightmapGI.BAKE_QUALITY_LOW
	lm.bounces = 2
	lm.directional = false
	lm.interior = false
	lm.use_denoiser = true
	lm.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_SUBDIV_8
	lm.environment_mode = LightmapGI.ENVIRONMENT_MODE_CUSTOM_COLOR
	lm.environment_custom_color = Color(0.3, 0.42, 0.7)
	lm.environment_custom_energy = 0.5
	lm.max_texture_size = 2048
	if ResourceLoader.exists("res://world/level.lmbake"):
		lm.light_data = load("res://world/level.lmbake")   # прежний свет, пока не запечём новый
	root.add_child(lm)


# --- сюжет: точки ------------------------------------------------------------------

func _spawn(wave: String, pos: Vector3, yaw: float, kind: String, look: String, idle := "g/idle_neutral_01", rush := false) -> void:
	var s := EnemySpawn.new()
	s.name = "Spawn_%s" % wave
	s.position = pos
	s.rotation.y = yaw
	s.kind = kind
	s.look = look
	s.idle = idle
	s.wave = wave
	s.rush = rush
	root.add_child(s, true)


func _use(title: String, pos: Vector3, prompt: String, lines: Array = [], sound := "") -> Interactable:
	var i := Interactable.new()
	i.name = title
	i.position = pos
	i.prompt = prompt
	i.lines = PackedStringArray(lines)
	i.sound = sound
	root.add_child(i)
	return i


func _story_points() -> void:
	_marker("PlayerStart", Vector3(0.6, 0.05, 15.4), 0.0)
	_spawn("a", Vector3(0.1, 0.02, 1.4), 0.5, "gunman", "tracksuit", "g/gestic_talk_relaxed_01")
	_spawn("a", Vector3(1.1, 0.02, 2.5), 0.5 + PI, "gunman", "jacket", "g/gestic_listen_neutral_01")
	_spawn("b", Vector3(8.4, 0.02, -5.0), -W, "gunman", "sweater", "g/idle_nervous_01")
	_spawn("b", Vector3(6.4, 0.02, -11.4), 0.3, "gunman", "jacket", "g/idle_look_around_01")
	_spawn("b", Vector3(9.4, 0.02, -8.6), -W, "brute", "hoodie", "g/idle_angry_01")
	_spawn("c", Vector3(0.9, 0.02, -23.4), 0.0, "shotgunner", "suit", "g/idle_angry_01")
	_spawn("c", Vector3(-3.2, 0.02, -23.8), 0.3, "gunman", "tracksuit", "g/idle_nervous_01")
	_spawn("c", Vector3(3.4, 0.02, -18.4), -0.4, "gunman", "sweater", "g/idle_look_around_01")
	_spawn("d", Vector3(4.8, 0.02, -37.6), 0.0, "shotgunner", "suit", "g/idle_angry_01", true)
	_spawn("d", Vector3(4.2, 0.02, -39.4), 0.0, "gunman", "jacket", "g/idle_nervous_01", true)
	_spawn("e", Vector3(2.2, 0.02, -23.6), PI, "gunman", "tracksuit", "g/idle_nervous_01", true)
	_spawn("e", Vector3(0.6, 0.02, -22.8), PI, "brute", "hoodie", "g/idle_angry_01", true)
	_spawn("e", Vector3(3.2, 0.02, -22.0), PI, "gunman", "sweater", "g/idle_nervous_01", true)
	_marker("Barman", Vector3(-0.4, 0.0, BAR - 0.85), 0.0)
	_marker("BarmanHide", Vector3(-3.6, 0.0, BAR - 0.9), 0.0)
	_marker("TalkSpot", Vector3(-0.4, 0.0, BAR + 0.9), PI)
	_use("UseBarDoor", Vector3(2.2, 1.2, BZ + 0.3), "Войти в бар").active = false
	_use("UseBarman", Vector3(-0.4, 1.2, BAR + 0.3), "Поговорить").active = false
	_use("Payphone", Vector3(4.7, 1.4, 14.6), "Позвонить", ["Я набрал номер полиции. Там ответили, что тоже ищут аспирин.", "Гудки. Единственный честный голос в этом городе.", "Аппарат проглотил монету. Хоть кто-то сегодня поел."], "ui_click")
	_use("Pharmacy", Vector3(-4.6, 1.3, 4.5), "Постучать", ["Аптека. Закрыта с девяносто седьмого. Как и моя личная жизнь.", "На двери объявление: «Обезболивающего нет. Держитесь». Держусь."], "metal_hit")
	_use("Chalkboard", Vector3(3.6, 1.2, -27.4), "Прочитать", ["Меню короткое, как жизнь в этом районе."])
	_use("Dartboard", Vector3(5.7, 1.6, -30.6), "Осмотреть", ["Дартс. Все дротики в стене. Местные стреляют так же."])
	_use("Boombox", Vector3(1.95, 1.3, BAR + 0.3), "Переключить музыку", [], "ui_click")
	for p: Array in [["pills", Vector3(4.2, 0.1, 11.0)], ["dual", Vector3(-2.0, 0.02, 1.0)], ["pills", Vector3(-4.2, 0.1, -9.0)], ["pills", Vector3(10.2, 0.02, -10.0)], ["pills", Vector3(-4.3, 0.1, -24.6)], ["pills", Vector3(-5.2, 0.02, -34.6)], ["shotgun", Vector3(-3.9, 0.02, -18.0)]]:
		var k := Pickup.new()
		k.name = "Pickup"
		k.what = p[0]
		k.position = p[1]
		root.add_child(k, true)


func _marker(title: String, pos: Vector3, yaw: float) -> void:
	var m := Marker3D.new()
	m.name = title
	m.position = pos
	m.rotation.y = yaw
	root.add_child(m)


func _navigation() -> void:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.cell_size = 0.15
	mesh.cell_height = 0.1
	mesh.agent_radius = 0.45
	mesh.agent_height = 1.9
	mesh.agent_max_climb = 0.2
	mesh.filter_baking_aabb = AABB(Vector3(-7, -1, -42), Vector3(19, 3.5, 64))
	nav.navigation_mesh = mesh
	# Считаем по копиям коллайдеров: сам уровень в дерево не входит, чтобы не запустилась его логика.
	var src := NavigationMeshSourceGeometryData3D.new()
	var temp := Node3D.new()
	add_child(temp)
	for body: Node3D in nav.find_children("*", "StaticBody3D", true, false):
		if body.collision_layer & 1 == 0:
			continue
		var copy := StaticBody3D.new()
		var t := body.transform
		var p := body.get_parent()
		while p != nav and p is Node3D:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		copy.transform = t
		for c in body.get_children():
			if c is CollisionShape3D:
				copy.add_child(c.duplicate())
		temp.add_child(copy)
	NavigationServer3D.parse_source_geometry_data(mesh, src, temp)
	NavigationServer3D.bake_from_source_geometry_data(mesh, src)
	temp.free()
	ResourceSaver.save(mesh, MOD + "generated/nav.res")
	mesh.take_over_path(MOD + "generated/nav.res")
