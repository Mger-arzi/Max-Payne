class_name AimRig
extends SkeletonModifier3D
## Доводит позу после анимации: ствол смотрит точно в цель, левая рука держит оружие,
## голова следит за целью, лицо моргает и говорит.

var aim_dir := Vector3.FORWARD          # в мировых координатах
var aim_weight := 0.0
var look_weight := 0.6
var left_weight := 1.0                  # насколько левая рука держит оружие
var dual := false
var kick := 0.0                         # отдача, 0..1
var weapon_basis := Basis.IDENTITY      # поворот оружия относительно кисти
var left_grip := Transform3D.IDENTITY   # левая кисть относительно правой
var talking := 0.0
var flinch := Vector3.ZERO              # рывок корпуса от попадания, мировые оси

const TWIST := [["Spine", 0.28], ["Chest", 0.42], ["UpperChest", 0.6]]

var _b := {}
var _blink := 2.0
var _time := 0.0


func _bone(name_: String) -> int:
	if not _b.has(name_):
		_b[name_] = get_skeleton().find_bone(name_)
	return _b[name_]


func _turn(bone: int, q: Quaternion) -> void:
	var sk := get_skeleton()
	var p := sk.get_bone_global_pose(bone)
	sk.set_bone_global_pose(bone, Transform3D(Basis(q) * p.basis, p.origin))


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_time += delta
	var inv := sk.global_basis.orthonormalized().inverse()
	var want := (inv * aim_dir).normalized()
	var right := _bone("RightHand")
	if flinch.length_squared() > 0.0001:
		var f := inv * flinch
		_turn(_bone("Chest"), Quaternion(f.normalized(), minf(f.length(), 0.6)))
	if aim_weight > 0.01 and want.is_finite():
		# Отдача подбрасывает ствол вокруг горизонтальной оси.
		var side := want.cross(Vector3.UP)
		if side.length() > 0.05:
			want = want.rotated(side.normalized(), kick * 0.13)
		for step in TWIST:
			_aim_bone(_bone(step[0]), right, want, step[1] * aim_weight)
		_aim_bone(_bone("RightUpperArm"), right, want, aim_weight)
	if look_weight > 0.01:
		_look(inv * aim_dir)
	if dual and aim_weight > 0.01:
		_left_dual(want)
	elif left_weight > 0.01:
		_reach_left(sk.get_bone_global_pose(right) * left_grip, left_weight)
	_face(delta)


func _aim_bone(bone: int, hand: int, want: Vector3, weight: float) -> void:
	var sk := get_skeleton()
	var now := (sk.get_bone_global_pose(hand).basis.orthonormalized() * weapon_basis * Vector3.FORWARD).normalized()
	var q := Quaternion(now, want) if now.dot(want) > -0.99 else Quaternion(Vector3.UP, PI)
	_turn(bone, Quaternion.IDENTITY.slerp(q, clampf(weight, 0.0, 1.0)))


func _look(want: Vector3) -> void:
	var sk := get_skeleton()
	for step in [["Neck", 0.35], ["Head", 0.75]]:
		var b := _bone(step[0])
		var now := sk.get_bone_global_pose(b).basis.z.normalized()
		var angle := now.angle_to(want)
		if angle < 0.01 or angle > 2.4:
			continue
		var q := Quaternion(now, want)
		_turn(b, Quaternion.IDENTITY.slerp(q, minf(step[1] * look_weight, 0.9 / angle)))


## Вторая рука целится сама: зеркальная копия правой.
func _left_dual(want: Vector3) -> void:
	var sk := get_skeleton()
	var shoulder := sk.get_bone_global_pose(_bone("LeftUpperArm")).origin
	var frame := Basis.looking_at(want, Vector3.UP if absf(want.y) < 0.95 else Vector3.RIGHT)
	var mirror := Basis.from_scale(Vector3(-1, 1, 1))
	var rel := frame.inverse() * sk.get_bone_global_pose(_bone("RightHand")).basis.orthonormalized()
	var basis := frame * (mirror * rel * mirror)
	_reach_left(Transform3D(basis, shoulder + want * 0.5 + frame.x * 0.06 - frame.y * 0.05), aim_weight)


func _reach_left(target: Transform3D, weight: float) -> void:
	var sk := get_skeleton()
	var ua := _bone("LeftUpperArm")
	var la := _bone("LeftLowerArm")
	var ha := _bone("LeftHand")
	var s := sk.get_bone_global_pose(ua).origin
	var e := sk.get_bone_global_pose(la).origin
	var h := sk.get_bone_global_pose(ha)
	var goal := h.origin.lerp(target.origin, weight)
	var a := s.distance_to(e)
	var b := e.distance_to(h.origin)
	var to := goal - s
	var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.005)
	var dir := to.normalized()
	var pole := (e - s) - dir * (e - s).dot(dir)
	if pole.length() < 0.02:
		pole = Vector3.DOWN - dir * Vector3.DOWN.dot(dir)
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var elbow := s + dir * along + pole.normalized() * sqrt(maxf(a * a - along * along, 0.0))
	_turn(ua, Quaternion((e - s).normalized(), (elbow - s).normalized()))
	var e2 := sk.get_bone_global_pose(la).origin
	var h2 := sk.get_bone_global_pose(ha).origin
	_turn(la, Quaternion((h2 - e2).normalized(), (s + dir * d - e2).normalized()))
	var hp := sk.get_bone_global_pose(ha)
	var q := hp.basis.get_rotation_quaternion().slerp(target.basis.get_rotation_quaternion(), weight)
	sk.set_bone_global_pose(ha, Transform3D(Basis(q), hp.origin))


func _face(delta: float) -> void:
	var sk := get_skeleton()
	_blink -= delta
	if _blink < 0.0:
		_blink = randf_range(1.8, 4.5)
	var lid := clampf(1.0 - absf(_blink - 0.09) / 0.09, 0.0, 1.0)
	if lid > 0.0:
		for n in ["Face_LEyeBlinkTop", "Face_REyeBlinkTop"]:
			var b := _bone(n)
			if b >= 0:
				var p := sk.get_bone_global_pose(b)
				p.origin += sk.get_bone_global_pose(_bone("Head")).basis.y.normalized() * -0.011 * lid
				sk.set_bone_global_pose(b, p)
	if talking > 0.01:
		var open := (0.5 + 0.5 * sin(_time * 17.0)) * (0.55 + 0.45 * sin(_time * 6.3)) * talking
		var axis := sk.get_bone_global_pose(_bone("Head")).basis.x.normalized()
		_turn(_bone("Jaw"), Quaternion(axis, open * 0.16))
