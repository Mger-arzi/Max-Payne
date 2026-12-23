class_name Character
extends Node3D
## Тело любого персонажа: модель, дерево анимаций, оружие в руках, реакции и ragdoll.
## Игрок и враги только говорят, что делать, а не как двигать кости.

signal footstep

const JOG_SPEED := 4.75       # скорость, под которую снят клип бега
const WALK_SPEED := 1.4
const TURN := 1.05            # на сколько ноги могут развернуться относительно прицела

var id := "jack"
var model: Node3D
var skeleton: Skeleton3D
var mesh: MeshInstance3D
var tree := AnimationTree.new()
var rig := AimRig.new()
var data: WeaponData
var weapon: WeaponModel
var weapon_left: WeaponModel
var ragdoll: PhysicalBoneSimulator3D

var aiming := 0.0             # 0 — расслаблен, 1 — целится
var crouch := 0.0
var limp := false
var scripted := false         # управление забрал сценарий

var _yaw := 0.0
var _hold := 0.0
var _state := ""
var _speed := 0.0
var _kick := 0.0
var _flinch := Vector3.ZERO
var _reload_left := 0.0
var _left_shot := false
var _hand := BoneAttachment3D.new()
var _hand_left := BoneAttachment3D.new()
var _custom: AnimationNodeAnimation
var _aim_node: AnimationNodeAnimation
var _idle_node: AnimationNodeAnimation
var _reload_node: AnimationNodeAnimation
var _hit_node: AnimationNodeAnimation
var _step_phase := 0.0
var _roll := 0.0              # завал тела набок в прыжке
var _lean_axis := Vector3.FORWARD


func setup(character_id: String, wet := 0.0) -> void:
	id = character_id
	model = load("res://assets/characters/%s/%s.glb" % [id, id]).instantiate()
	add_child(model)
	mesh = CharacterLook.apply(model, id, wet)
	mesh.layers = 2     # отдельный слой: следы пуль и кровь на стенах не ложатся на людей
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_hand.bone_name = "RightHand"
	_hand_left.bone_name = "LeftHand"
	skeleton.add_child(_hand)
	skeleton.add_child(_hand_left)
	skeleton.add_child(rig)
	_build_tree()


# --- дерево анимаций -------------------------------------------------------

func _anim(clip: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = clip
	return n


func _filter(n: AnimationNode) -> void:
	n.filter_enabled = true
	for b in Clips.upper_bones():
		n.set_filter_path(NodePath(Clips.SK + b), true)


func _build_tree() -> void:
	Clips.install(tree)
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = -1.0
	loco.max_space = 1.0
	loco.sync = true
	_idle_node = _anim("c/pistol_idle")
	loco.add_blend_point(_anim("c/jog_back"), -1.0, -1, "p_1_0")
	loco.add_blend_point(_anim("c/walk_backwards"), -0.35, -1, "p_0_35")
	loco.add_blend_point(_idle_node, 0.0, -1, "p0_0")
	loco.add_blend_point(_anim("c/walk"), 0.35, -1, "p0_35")
	loco.add_blend_point(_anim("c/jog"), 1.0, -1, "p1_0")
	bt.add_node("loco", loco)
	bt.add_node("loco_ts", AnimationNodeTimeScale.new())
	bt.connect_node("loco_ts", 0, "loco")
	var low := AnimationNodeBlendSpace1D.new()
	low.min_space = 0.0
	low.max_space = 1.0
	low.sync = true
	low.add_blend_point(_anim("c/crouch_idle"), 0.0, -1, "p0_0")
	low.add_blend_point(_anim("c/crouch_walk"), 1.0, -1, "p1_0")
	bt.add_node("low", low)
	bt.add_node("low_ts", AnimationNodeTimeScale.new())
	bt.connect_node("low_ts", 0, "low")
	bt.add_node("stand", AnimationNodeBlend2.new())
	bt.connect_node("stand", 0, "loco_ts")
	bt.connect_node("stand", 1, "low_ts")

	var state := AnimationNodeTransition.new()
	state.xfade_time = 0.14
	var names := ["move", "air", "dive", "prone", "roll", "custom"]
	for n in names:
		state.add_input(n)
	_custom = _anim("g/idle_neutral_01")
	bt.add_node("air", _anim("c/jump_running"))
	bt.add_node("dive", _anim("c/dive"))
	bt.add_node("prone", _anim("c/side_prone"))
	bt.add_node("roll", _anim("c/roll"))
	bt.add_node("roll_ts", AnimationNodeTimeScale.new())
	bt.add_node("roll_seek", AnimationNodeTimeSeek.new())
	bt.connect_node("roll_seek", 0, "roll")
	bt.connect_node("roll_ts", 0, "roll_seek")
	bt.add_node("custom", _custom)
	bt.add_node("custom_seek", AnimationNodeTimeSeek.new())
	bt.add_node("custom_ts", AnimationNodeTimeScale.new())
	bt.connect_node("custom_seek", 0, "custom")
	bt.connect_node("custom_ts", 0, "custom_seek")
	bt.add_node("state", state)
	for i in names.size():
		bt.connect_node("state", i, ["stand", "air", "dive", "prone", "roll_ts", "custom_ts"][i])

	var hold := AnimationNodeBlend2.new()
	_filter(hold)
	_aim_node = _anim("c/pistol_idle_aim")
	bt.add_node("aim", _aim_node)
	bt.add_node("hold", hold)
	bt.connect_node("hold", 0, "state")
	bt.connect_node("hold", 1, "aim")
	_reload_node = _anim("c/pistol_reload")
	_hit_node = _anim("c/hit_chest")
	_one_shot(bt, "reload", _reload_node, "hold", 0.12, 0.2)
	_one_shot(bt, "hit", _hit_node, "reload", 0.04, 0.22)
	bt.connect_node("output", 0, "hit")
	tree.tree_root = bt
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	model.add_child(tree)
	tree.root_node = NodePath("..")
	tree.active = true
	_set_state("move")


func _one_shot(bt: AnimationNodeBlendTree, name_: String, clip: AnimationNodeAnimation, input: String, fade_in: float, fade_out: float) -> void:
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = fade_in
	shot.fadeout_time = fade_out
	_filter(shot)
	bt.add_node(name_, shot)
	bt.add_node(name_ + "_clip", clip)
	bt.add_node(name_ + "_ts", AnimationNodeTimeScale.new())
	bt.connect_node(name_ + "_ts", 0, name_ + "_clip")
	bt.connect_node(name_, 0, input)
	bt.connect_node(name_, 1, name_ + "_ts")


func _set_state(s: String) -> void:
	if s != _state:
		_state = s
		tree["parameters/state/transition_request"] = s


func _length(clip: String) -> float:
	return tree.get_animation(clip).length


# --- оружие -----------------------------------------------------------------

func equip(d: WeaponData) -> void:
	for w: WeaponModel in [weapon, weapon_left]:
		if w:
			w.queue_free()
	weapon = null
	weapon_left = null
	data = d
	if d == null:
		rig.left_weight = 0.0
		return
	weapon = WeaponModel.create(d.id)
	var hold: String = {"pistol": "c/pistol_idle_aim", "dual": "c/pistol_idle_aim", "rifle": "c/rifle_fire", "bat": "c/two_handed_horizontal_swing"}[d.hold]
	_aim_node.animation = hold
	_idle_node.animation = {"pistol": "g/idle_breathe_01", "dual": "g/idle_breathe_01", "rifle": "c/rifle_idle", "bat": "c/two_handed_horizontal_swing"}[d.hold]
	_reload_node.animation = "c/rifle_reload" if d.hold == "rifle" else "c/pistol_reload"
	_hand.add_child(weapon)
	var right := _sample(hold, "RightHand")
	var left := _sample(hold, "LeftHand")
	rig.left_grip = right.affine_inverse() * left
	rig.dual = d.hold == "dual"
	weapon.transform = _grip(hold, d.hold)
	rig.weapon_basis = weapon.transform.basis
	if d.hold == "rifle":
		# Левая ладонь ложится снизу на цевьё: пальцы обхватывают его вправо-вверх.
		rig.left_grip = weapon.transform * _support_hand(weapon.support, Vector3(0.62, 0.3, -0.7), Vector3(-0.25, 1.0, 0.1))
	if d.hold == "dual":
		weapon_left = WeaponModel.create(d.id)
		_hand_left.add_child(weapon_left)
		# Зеркально правой руке.
		var m := Basis.from_scale(Vector3(-1, 1, 1))
		weapon_left.transform = Transform3D(m * weapon.transform.basis * m, m * weapon.transform.origin)


## Оружие ложится в ладонь так, чтобы в позе прицеливания ствол смотрел вперёд.
func _grip(clip: String, hold: String) -> Transform3D:
	var hand := _sample(clip, "RightHand")
	if hold == "bat":
		var a := _sample(clip, "RightLittleProximal").origin
		var b := _sample(clip, "RightIndexProximal").origin
		var axis := hand.basis.inverse() * (b - a).normalized()
		return Transform3D(Basis.looking_at(axis, Vector3.RIGHT), Vector3(0.0, 0.085, 0.025))
	var forward := Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
	return Transform3D(hand.basis.inverse() * forward, Vector3(-0.012, 0.075, 0.03))


## Поза левой кисти в пространстве оружия: куда смотрят пальцы и куда ладонь.
func _support_hand(palm: Vector3, fingers: Vector3, normal: Vector3) -> Transform3D:
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone("LeftHand")).basis.orthonormalized()
	# В T-позе пальцы левой руки смотрят вдоль +X, ладонь вниз.
	var from := Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.RIGHT.cross(Vector3.DOWN))
	var x := fingers.normalized()
	var y := (normal - x * normal.dot(x)).normalized()
	var to := Basis(x, y, x.cross(y))
	return Transform3D(to * from.inverse() * rest, palm - x * 0.085 - y * 0.028)


## Положение кости в клипе, считается прямо по ключам.
func _sample(clip: String, bone: String, at := 0.0) -> Transform3D:
	var a := tree.get_animation(clip)
	var out := Transform3D.IDENTITY
	var b := skeleton.find_bone(bone)
	while b >= 0:
		var path := NodePath(Clips.SK + skeleton.get_bone_name(b))
		var local := skeleton.get_bone_rest(b)
		var r := a.find_track(path, Animation.TYPE_ROTATION_3D)
		var p := a.find_track(path, Animation.TYPE_POSITION_3D)
		if r >= 0:
			local.basis = Basis(a.rotation_track_interpolate(r, at))
		if p >= 0:
			local.origin = a.position_track_interpolate(p, at) * skeleton.motion_scale
		out = local * out
		b = skeleton.get_bone_parent(b)
	return out.orthonormalized()


func muzzle_position() -> Vector3:
	var w := weapon_left if _left_shot and weapon_left else weapon
	return w.muzzle.global_position if w else global_position + Vector3.UP * 1.4


func eject_transform() -> Transform3D:
	var w := weapon_left if _left_shot and weapon_left else weapon
	return w.eject.global_transform


func fired() -> void:
	_kick = data.kick
	var w := weapon_left if _left_shot and weapon_left else weapon
	w.cycle()
	if weapon_left:
		_left_shot = not _left_shot


func play_reload(time: float) -> void:
	_reload_left = time
	tree["parameters/reload_ts/scale"] = _length(_reload_node.animation) / time
	tree["parameters/reload/request"] = AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE


func stop_reload() -> void:
	_reload_left = 0.0
	tree["parameters/reload/request"] = AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT


func play_hit(dir: Vector3, head: bool) -> void:
	_hit_node.animation = "c/hit_head" if head else "c/hit_chest"
	tree["parameters/hit_ts/scale"] = 1.1
	tree["parameters/hit/request"] = AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE
	_flinch += Vector3.UP.cross(dir) * 0.4


## Проигрывает клип на всё тело: удар, вставание, жест.
func play_custom(clip: String, speed := 1.0, from := 0.0) -> float:
	_custom.animation = clip
	tree["parameters/custom_ts/scale"] = speed
	tree["parameters/custom_seek/seek_request"] = from
	_set_state("custom")
	return (_length(clip) - from) / speed


func play_roll(time: float) -> void:
	tree["parameters/roll_seek/seek_request"] = 0.12
	tree["parameters/roll_ts/scale"] = 1.3 / time
	_set_state("roll")


func reset_state() -> void:
	_set_state("move")


# --- каждый кадр --------------------------------------------------------------

## mode: move, air, dive, prone, roll, custom. lie — куда направлена голова в прыжке боком.
func animate(delta: float, velocity: Vector3, aim: Vector3, mode: String, lie := Vector3.ZERO) -> void:
	if limp:
		return
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-delta * 16.0))
	_flinch = _flinch.lerp(Vector3.ZERO, 1.0 - exp(-delta * 9.0))
	_reload_left = maxf(_reload_left - delta, 0.0)
	var ease_ := 1.0 - exp(-delta * 12.0)
	var flat := Vector3(velocity.x, 0, velocity.z)
	var speed := flat.length()
	var aim_yaw := atan2(aim.x, aim.z)
	var want_yaw := aim_yaw
	var signed := 0.0

	if mode == "move" or mode == "air":
		var off := angle_difference(aim_yaw, atan2(flat.x, flat.z)) if speed > 0.3 else 0.0
		var back := absf(off) > 1.85
		if speed > 0.3:
			if back:
				off = angle_difference(aim_yaw + PI, atan2(flat.x, flat.z))
			# С опущенным оружием бежит лицом вперёд, при прицеливании корпус держит цель.
			var free := lerpf(1.85, TURN, aiming)
			want_yaw = aim_yaw + clampf(off, -free, free)
			signed = -speed if back else speed
	elif mode == "roll" or mode == "custom":
		want_yaw = atan2(lie.x, lie.z) if lie != Vector3.ZERO else _yaw
	_yaw = lerp_angle(_yaw, want_yaw, 1.0 - exp(-delta * (18.0 if mode == "roll" else 11.0)))
	_speed = lerpf(_speed, signed, ease_)

	var run := absf(_speed)
	var blend := run / WALK_SPEED * 0.35 if run < WALK_SPEED else remap(minf(run, JOG_SPEED), WALK_SPEED, JOG_SPEED, 0.35, 1.0)
	tree["parameters/loco/blend_position"] = blend * signf(_speed)
	tree["parameters/loco_ts/scale"] = clampf(run / JOG_SPEED, 1.0, 1.6)
	tree["parameters/low/blend_position"] = clampf(run / 1.2, 0.0, 1.0)
	tree["parameters/low_ts/scale"] = clampf(run / 0.9, 1.0, 3.2)
	tree["parameters/stand/blend_amount"] = crouch

	if mode != "custom" or _state != "custom":
		_set_state(mode)
	var armed := data != null and data.hold != "bat"
	var hold := 0.0
	if armed and mode != "roll" and mode != "custom":
		hold = 1.0 if mode in ["dive", "prone"] or data.hold == "rifle" else maxf(aiming, crouch * 0.8)
	_hold = lerpf(_hold, hold, ease_)
	tree["parameters/hold/blend_amount"] = _hold
	rig.aim_weight = _hold * (0.25 if _reload_left > 0.0 else 1.0)
	rig.kick = _kick
	rig.flinch = _flinch
	rig.aim_dir = aim
	var two := armed and _reload_left <= 0.0
	rig.left_weight = lerpf(rig.left_weight, _hold if two else 0.0, ease_)
	rig.look_weight = lerpf(rig.look_weight, 0.0 if mode in ["roll", "custom"] else 0.6, ease_)
	_place(delta, mode, lie, aim)
	_steps(delta, mode, run)


## Ставит модель в мир; в прыжке боком заваливает всё тело вокруг линии прицела.
func _place(delta: float, mode: String, lie: Vector3, aim: Vector3) -> void:
	var down := mode == "dive" or mode == "prone"
	_roll = lerpf(_roll, 1.0 if down else 0.0, 1.0 - exp(-delta * (13.0 if down else 9.0)))
	var upright := Basis(Vector3.UP, _yaw)
	if _roll < 0.01:
		model.transform = Transform3D(upright, Vector3.ZERO)
		return
	if down:
		var side := Vector3(lie.x, 0, lie.z).normalized()
		var ahead := Vector3(aim.x, 0, aim.z).normalized()
		_lean_axis = side.cross(Vector3.UP).normalized()
		if ahead.dot(_lean_axis) < 0.0:
			_lean_axis = -_lean_axis
		_yaw = lerp_angle(_yaw, atan2(_lean_axis.x, _lean_axis.z), 1.0 - exp(-delta * 14.0))
		upright = Basis(Vector3.UP, _yaw)
	# Голова уходит в сторону прыжка, центр тела остаётся в центре капсулы.
	var turn := 1.42 * _roll
	var head_side := Vector3(lie.x, 0, lie.z).normalized() if down else _last_side
	if down:
		_last_side = head_side
	var axis := Vector3.UP.cross(head_side).normalized()
	var tilt := Basis(axis, turn) if axis.is_finite() and axis != Vector3.ZERO else Basis.IDENTITY
	var center := Vector3.UP * 0.92
	var height := lerpf(0.92, 0.27, _roll)
	model.transform = Transform3D(tilt * upright, Vector3.UP * height - tilt * center)

var _last_side := Vector3.RIGHT


func _steps(delta: float, mode: String, run: float) -> void:
	if mode != "move" or run < 0.6:
		return
	var stride := lerpf(0.75, 2.4, clampf(run / JOG_SPEED, 0.0, 1.0))
	_step_phase += run * delta / stride
	if _step_phase >= 1.0:
		_step_phase = 0.0
		footstep.emit()


func bone_position(bone: String) -> Vector3:
	if ragdoll:
		# Скелет отдаёт позу до физики, поэтому у мёртвого спрашиваем сами тела.
		var part := Ragdoll.part(ragdoll, bone)
		if part:
			return (part.global_transform * part.body_offset.affine_inverse()).origin
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


# --- смерть ---------------------------------------------------------------------

## Тело переходит под управление физики.
func go_limp(velocity: Vector3, push: Vector3, point: Vector3) -> void:
	if limp:
		return
	limp = true
	rig.active = false
	ragdoll = Ragdoll.build(skeleton)
	tree.active = false
	ragdoll.active = true
	ragdoll.physical_bones_start_simulation()
	Ragdoll.throw(ragdoll, velocity, push, point)
	drop_weapon(velocity + push * 0.15)


## Успокоившееся тело запоминает позу и больше не нагружает физику.
func freeze() -> void:
	if ragdoll == null:
		return
	var poses := {}
	var inv := skeleton.global_transform.affine_inverse()
	for p in Ragdoll.PARTS:
		var part := Ragdoll.part(ragdoll, p[0])
		poses[skeleton.find_bone(p[0])] = inv * part.global_transform * part.body_offset.affine_inverse()
	ragdoll.physical_bones_stop_simulation()
	ragdoll.active = false
	ragdoll.queue_free()
	ragdoll = null
	for b: int in poses:
		skeleton.set_bone_global_pose(b, poses[b])


func drop_weapon(velocity: Vector3) -> void:
	for w: WeaponModel in [weapon, weapon_left]:
		if w == null or not is_inside_tree():
			continue
		var body := RigidBody3D.new()
		body.collision_layer = 16
		body.collision_mask = 1
		body.mass = 1.2
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.05, 0.14, 0.9) if data.hold in ["rifle", "bat"] else Vector3(0.04, 0.13, 0.22)
		shape.shape = box
		body.add_child(shape)
		var at := w.global_transform.orthonormalized()
		(Game.stage if Game.stage else get_tree().current_scene).add_child(body)
		body.global_transform = at
		w.reparent(body, true)
		body.linear_velocity = velocity * 0.6 + Vector3.UP * 1.2
		body.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
	weapon = null
	weapon_left = null
