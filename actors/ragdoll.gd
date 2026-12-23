class_name Ragdoll
## Собирает физическое тело из костей в момент смерти.

const LAYER := 8
# кость, куда тянется, радиус, масса, тип сустава, размах, скручивание
const PARTS := [
	["Hips", "Spine", 0.13, 14.0, "none", 0, 0],
	["Chest", "Neck", 0.14, 18.0, "cone", 25, 15],
	["Head", "", 0.1, 5.0, "cone", 35, 25],
	["LeftUpperArm", "LeftLowerArm", 0.05, 2.5, "cone", 75, 30],
	["RightUpperArm", "RightLowerArm", 0.05, 2.5, "cone", 75, 30],
	["LeftLowerArm", "LeftHand", 0.042, 2.0, "cone", 55, 20],
	["RightLowerArm", "RightHand", 0.042, 2.0, "cone", 55, 20],
	["LeftUpperLeg", "LeftLowerLeg", 0.075, 8.0, "cone", 50, 15],
	["RightUpperLeg", "RightLowerLeg", 0.075, 8.0, "cone", 50, 15],
	["LeftLowerLeg", "LeftFoot", 0.055, 5.0, "cone", 45, 8],
	["RightLowerLeg", "RightFoot", 0.055, 5.0, "cone", 45, 8],
]


static func build(sk: Skeleton3D) -> PhysicalBoneSimulator3D:
	var sim := PhysicalBoneSimulator3D.new()
	sk.add_child(sim)
	for p in PARTS:
		var bone := sk.find_bone(p[0])
		var body := PhysicalBone3D.new()
		body.bone_name = p[0]
		var length := 0.2
		var dir := Vector3.UP
		if p[1] != "":
			var tip := sk.get_bone_global_rest(bone).affine_inverse() * sk.get_bone_global_rest(sk.find_bone(p[1])).origin
			length = tip.length()
			dir = tip.normalized()
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = p[2]
		capsule.height = maxf(length + p[2] * 0.6, p[2] * 2.05)
		shape.shape = capsule
		# Капсула вытянута вдоль Y, поворачиваем её по кости.
		var q := Quaternion(Vector3.UP, dir) if absf(dir.dot(Vector3.UP)) < 0.999 else Quaternion.IDENTITY
		body.body_offset = Transform3D(Basis(q), dir * length * 0.5)
		body.add_child(shape)
		body.mass = p[3]
		body.friction = 0.9
		body.linear_damp = 0.15
		body.angular_damp = 2.5
		body.collision_layer = LAYER
		body.collision_mask = 1
		if p[4] == "cone":
			body.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			body.joint_offset = Transform3D(Basis(Quaternion(Vector3.RIGHT, Vector3.UP)), Vector3(0, -length * 0.5, 0))
			body.set("joint_constraints/swing_span", float(p[5]))
			body.set("joint_constraints/twist_span", float(p[6]))
		sim.add_child(body)
	return sim


static func throw(sim: PhysicalBoneSimulator3D, velocity: Vector3, push: Vector3, point: Vector3) -> void:
	var nearest: PhysicalBone3D
	var best := INF
	for b: PhysicalBone3D in sim.get_children():
		b.linear_velocity = velocity + push * 0.35
		var d := b.global_position.distance_to(point)
		if d < best:
			best = d
			nearest = b
	if nearest:
		nearest.linear_velocity += push * 0.9


static func hips(sim: PhysicalBoneSimulator3D) -> PhysicalBone3D:
	return sim.get_child(0)


static func part(sim: PhysicalBoneSimulator3D, bone: String) -> PhysicalBone3D:
	for b: PhysicalBone3D in sim.get_children():
		if b.bone_name == bone:
			return b
	return null
