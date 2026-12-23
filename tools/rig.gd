extends RefCounted
## Приводит скелет Rocketbox (3ds Max Biped) к виду SkeletonProfileHumanoid: имена и иерархия.

static func names() -> Dictionary:
	var m := {"Bip01": "Root", "Bip01 Pelvis": "Hips", "Bip01 Spine": "Spine", "Bip01 Spine1": "Chest", "Bip01 Spine2": "UpperChest",
		"Bip01 Neck": "Neck", "Bip01 Head": "Head", "Bip01 LEye": "LeftEye", "Bip01 REye": "RightEye", "Bip01 MJaw": "Jaw"}
	for s in [["L", "Left"], ["R", "Right"]]:
		var a := "Bip01 %s " % s[0]
		for b in [["Clavicle", "Shoulder"], ["UpperArm", "UpperArm"], ["Forearm", "LowerArm"], ["Hand", "Hand"], ["Thigh", "UpperLeg"], ["Calf", "LowerLeg"], ["Foot", "Foot"], ["Toe0", "Toes"]]:
			m[a + b[0]] = s[1] + b[1]
		var f := ["Thumb", "Index", "Middle", "Ring", "Little"]
		for i in 5:
			var j := ["Metacarpal", "Proximal", "Distal"] if i == 0 else ["Proximal", "Intermediate", "Distal"]
			for k in 3:
				m[a + "Finger%d%s" % [i, "" if k == 0 else str(k)]] = s[1] + f[i] + j[k]
	return m

## Бёдра висят на позвоночнике, а ключицы на шее: переносим на таз и грудь.
static func parents(sk: Skeleton3D) -> PackedInt32Array:
	var p := PackedInt32Array()
	for i in sk.get_bone_count():
		p.append(sk.get_bone_parent(i))
	for s in ["Left", "Right"]:
		p[sk.find_bone(s + "UpperLeg")] = sk.find_bone("Hips")
		p[sk.find_bone(s + "Shoulder")] = sk.find_bone("UpperChest")
	return p

static func rename(root: Node, sk: Skeleton3D) -> void:
	var m := names()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.skin:
			for i in mi.skin.get_bind_count():
				var n := mi.skin.get_bind_name(i)
				if m.has(String(n)):
					mi.skin.set_bind_name(i, m[String(n)])
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		sk.set_bone_name(i, m.get(n, n.replace("Bip01 ", "Face_")))

static func fix(root: Node) -> Skeleton3D:
	var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	rename(root, sk)
	var g: Array[Transform3D] = []
	for i in sk.get_bone_count():
		g.append(sk.get_bone_global_rest(i))
	# Корень ставим в ноль на уровень пола: тогда высота таза считается правильно.
	g[sk.find_bone("Root")] = Transform3D()
	var p := parents(sk)
	for i in p.size():
		sk.set_bone_parent(i, p[i])
		sk.set_bone_rest(i, g[i] if p[i] < 0 else g[p[i]].affine_inverse() * g[i])
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.skin.add_named_bind("Root", Transform3D())
	sk.reset_bone_poses()
	return sk
