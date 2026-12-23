extends SceneTree
## Rocketbox FBX + TGA -> assets/characters/<имя>/ (GLB и текстуры PNG: цвет, нормали, ORM).
## godot --headless --path . --script tools/build_characters.gd -- <имя ...>
const Rig := preload("res://tools/rig.gd")
const SRC := "res://_source/characters/"
const OUT := "res://assets/characters/"
const MAP := {"jack": "Male_Adult_07", "barman": "Business_Male_04", "suit": "Business_Male_02",
	"tracksuit": "Male_Adult_10", "hoodie": "Male_Adult_18", "jacket": "Male_Adult_04", "sweater": "Male_Adult_13"}

func _init() -> void:
	var want := OS.get_cmdline_user_args()
	for id: String in MAP:
		if want.is_empty() or id in want:
			build(id, MAP[id])
	quit()

func build(id: String, folder: String) -> void:
	var src := ProjectSettings.globalize_path(SRC + folder + "/")
	var out := ProjectSettings.globalize_path(OUT + id + "/")
	DirAccess.make_dir_recursive_absolute(out)
	var size := 2048 if id == "jack" else 1024
	for file in DirAccess.get_files_at(src):
		if not file.ends_with(".tga"):
			continue
		var part := "body" if "body" in file else ("head" if "head" in file else "opacity")
		var img := Image.load_from_file(src + file)
		img.clear_mipmaps()
		if part != "opacity" and img.get_width() > size:
			img.resize(size, size, Image.INTERPOLATE_LANCZOS)
		if "specular" in file:
			img.convert(Image.FORMAT_RGB8)
			var d := img.get_data()
			# Блик -> шероховатость: тёмный блик = матовая ткань, яркий = кожа и пряжки.
			for i in range(0, d.size(), 3):
				var s := maxi(d[i], maxi(d[i + 1], d[i + 2])) / 255.0
				d[i] = 255
				d[i + 1] = int(clampf(0.92 - s * 0.75, 0.3, 0.95) * 255.0)
				d[i + 2] = 0
			Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGB8, d).save_png(out + part + "_orm.png")
		else:
			img.save_png(out + part + ("_normal" if "normal" in file else "_color") + ".png")
	var doc := FBXDocument.new()
	var st := FBXState.new()
	st.set_handle_binary_image_mode(GLTFState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES)
	doc.append_from_file(src + folder + ".fbx", st)
	var scene := doc.generate_scene(st)
	scene.name = id
	for n in scene.find_children("*", "", true, false):
		if is_instance_valid(n) and (n is BoneAttachment3D or n is AnimationPlayer):
			n.get_parent().remove_child(n)
			n.free()
	Rig.fix(scene)
	var info := []
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		mi.name = "Body"
		for i in mi.mesh.get_surface_count():
			var part: String = mi.mesh.surface_get_material(i).resource_name
			var m := StandardMaterial3D.new()
			m.resource_name = "head" if "head" in part else ("opacity" if "opacity" in part else "body")
			mi.mesh.surface_set_material(i, m)
			info.append(m.resource_name + ":" + str(mi.mesh.surface_get_array_index_len(i) / 3))
	var gd := GLTFDocument.new()
	var gs := GLTFState.new()
	print(id, " ", info, " append ", gd.append_from_scene(scene, gs), " write ", gd.write_to_filesystem(gs, out + id + ".glb"))
