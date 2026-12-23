extends SceneTree
## Жесты Rocketbox -> assets/animations/gestures.glb на исправленной иерархии.
const Rig := preload("res://tools/rig.gd")
const FPS := 30.0
const LIMIT := 14.0

func load_fbx(p: String) -> Node:
	var d := FBXDocument.new()
	var s := FBXState.new()
	s.set_handle_binary_image_mode(GLTFState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES)
	d.append_from_file(ProjectSettings.globalize_path(p), s)
	return d.generate_scene(s)

func _init() -> void:
	var base := load_fbx("res://_source/characters/Male_Adult_07/Male_Adult_07.fbx")
	for n in base.find_children("*", "", true, false):
		if is_instance_valid(n) and (n is BoneAttachment3D or n is AnimationPlayer):
			n.get_parent().remove_child(n)
			n.free()
	var sk := Rig.fix(base)
	for mi: MeshInstance3D in base.find_children("*", "MeshInstance3D", true, false):
		mi.name = "Body"
		for i in mi.mesh.get_surface_count():
			mi.mesh.surface_set_material(i, null)
	var lib := AnimationLibrary.new()
	for file in DirAccess.get_files_at("res://_source/gestures"):
		var src := load_fbx("res://_source/gestures/" + file)
		var s: Skeleton3D = src.find_children("*", "Skeleton3D", true, false)[0]
		Rig.rename(src, s)
		var ap: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
		var name0 := ap.get_animation_list()[0]
		var from := ap.get_animation(name0)
		for t in from.get_track_count():
			var path := String(from.track_get_path(t))
			var bone := path.get_slice(":", 1)
			from.track_set_path(t, path.get_slice(":", 0) + ":" + Rig.names().get(bone, bone.replace("Bip01 ", "Face_")))
		var length := minf(from.length, LIMIT)
		var a := Animation.new()
		a.length = length
		var tr := {}
		for i in sk.get_bone_count():
			var b := sk.get_bone_name(i)
			if b == "Root" or s.find_bone(b) < 0:
				continue
			tr[i] = a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(tr[i], str(base.get_path_to(sk)) + ":" + b)
		var hips := sk.find_bone("Hips")
		var pt := a.add_track(Animation.TYPE_POSITION_3D)
		a.track_set_path(pt, str(base.get_path_to(sk)) + ":Hips")
		var start := Vector3.INF
		var rot := {}
		var pos := {}
		for t in from.get_track_count():
			var b := s.find_bone(String(from.track_get_path(t)).get_slice(":", 1))
			if b >= 0 and from.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				rot[b] = t
			elif b >= 0 and from.track_get_type(t) == Animation.TYPE_POSITION_3D:
				pos[b] = t
		for f in int(length * FPS) + 1:
			var time := f / FPS
			var g: Array[Transform3D] = []
			for b in s.get_bone_count():
				var l := s.get_bone_rest(b)
				if rot.has(b):
					l.basis = Basis(from.rotation_track_interpolate(rot[b], time))
				if pos.has(b):
					l.origin = from.position_track_interpolate(pos[b], time)
				var bp := s.get_bone_parent(b)
				g.append(l if bp < 0 else g[bp] * l)
			for i: int in tr:
				var pi := sk.get_bone_parent(i)
				var pg := Transform3D() if sk.get_bone_name(pi) == "Root" else g[s.find_bone(sk.get_bone_name(pi))]
				var l := pg.orthonormalized().affine_inverse() * g[s.find_bone(sk.get_bone_name(i))].orthonormalized()
				a.rotation_track_insert_key(tr[i], time, l.basis.get_rotation_quaternion())
				if i == hips:
					var h := g[s.find_bone("Hips")].origin
					if start == Vector3.INF:
						start = h
					h -= Vector3(start.x, 0, start.z)
					a.position_track_insert_key(pt, time, h)
		lib.add_animation(file.get_basename().trim_prefix("m_"), a)
		src.free()
	var out := AnimationPlayer.new()
	out.name = "AnimationPlayer"
	base.add_child(out)
	out.owner = base
	out.add_animation_library("", lib)
	var gd := GLTFDocument.new()
	var gs := GLTFState.new()
	print("жесты ", lib.get_animation_list().size(), " append ", gd.append_from_scene(base, gs), " write ", gd.write_to_filesystem(gs, ProjectSettings.globalize_path("res://assets/animations/gestures.glb")))
	quit()
