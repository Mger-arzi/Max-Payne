class_name Clips
## Библиотека анимаций: готовые клипы плюс позы, которые из них собираются.

const UPPER: Array[String] = ["Spine", "Chest", "UpperChest", "Neck", "Head"]
const SIDE_UPPER: Array[String] = ["Shoulder", "UpperArm", "LowerArm", "Hand", "ThumbMetacarpal", "ThumbProximal", "ThumbDistal",
	"IndexProximal", "IndexIntermediate", "IndexDistal", "MiddleProximal", "MiddleIntermediate", "MiddleDistal",
	"RingProximal", "RingIntermediate", "RingDistal", "LittleProximal", "LittleIntermediate", "LittleDistal"]
const SK := "%GeneralSkeleton:"

static var _combat: AnimationLibrary
static var _gestures: AnimationLibrary


static func upper_bones() -> Array[String]:
	var out := UPPER.duplicate()
	for b in SIDE_UPPER:
		out.append("Left" + b)
		out.append("Right" + b)
	return out


static func install(mixer: AnimationMixer) -> void:
	if _combat == null:
		_build()
	mixer.add_animation_library("c", _combat)
	mixer.add_animation_library("g", _gestures)


static func _build() -> void:
	_combat = (load("res://assets/animations/combat_clips.glb") as AnimationLibrary).duplicate()
	_gestures = (load("res://assets/animations/gestures.glb") as AnimationLibrary).duplicate()
	for n in ["walk_cool_01", "walk_neutral_01", "run_neutral_01"]:
		var a: Animation = _gestures.get_animation(n).duplicate(true)
		_in_place(a)
		_gestures.remove_animation(n)
		_gestures.add_animation(n, a)
	_combat.add_animation("jog_back", _reversed(_combat.get_animation("jog")))
	# Полёт боком: руки держат прицел, ноги вытянуты, как в кадре полёта из переката.
	_combat.add_animation("dive", _mix_pose("pistol_idle_aim", 0.0, "roll", 0.36, 0.0))
	_combat.add_animation("side_prone", _mix_pose("pistol_idle_aim", 0.0, "jump_air", 0.6, 0.35))


## Убирает перемещение вперёд: героя двигает код, а не клип.
static func _in_place(a: Animation) -> void:
	var t := a.find_track(NodePath(SK + "Hips"), Animation.TYPE_POSITION_3D)
	if t < 0:
		return
	var n := a.track_get_key_count(t)
	var first: Vector3 = a.track_get_key_value(t, 0)
	var last: Vector3 = a.track_get_key_value(t, n - 1)
	for k in n:
		var p: Vector3 = a.track_get_key_value(t, k)
		var part := a.track_get_key_time(t, k) / a.length
		a.track_set_key_value(t, k, Vector3(p.x - lerpf(first.x, last.x, part), p.y, p.z - lerpf(first.z, last.z, part)))
	a.loop_mode = Animation.LOOP_LINEAR


static func _reversed(src: Animation) -> Animation:
	var a := Animation.new()
	a.length = src.length
	a.loop_mode = Animation.LOOP_LINEAR
	for t in src.get_track_count():
		var type := src.track_get_type(t)
		var i := a.add_track(type)
		a.track_set_path(i, src.track_get_path(t))
		for k in range(src.track_get_key_count(t) - 1, -1, -1):
			var at := src.length - src.track_get_key_time(t, k)
			if type == Animation.TYPE_ROTATION_3D:
				a.rotation_track_insert_key(i, at, src.track_get_key_value(t, k))
			elif type == Animation.TYPE_POSITION_3D:
				a.position_track_insert_key(i, at, src.track_get_key_value(t, k))
	return a


## Поза: верх тела и таз из одного клипа, ноги из другого (soft приближает их к первому).
static func _mix_pose(top: String, top_at: float, legs: String, legs_at: float, soft: float) -> Animation:
	var a := Animation.new()
	a.length = 1.0
	a.loop_mode = Animation.LOOP_LINEAR
	var from := _combat.get_animation(top)
	var low := _combat.get_animation(legs)
	for t in from.get_track_count():
		var path := from.track_get_path(t)
		var bone := path.get_concatenated_subnames()
		var i := a.add_track(from.track_get_type(t))
		a.track_set_path(i, path)
		if from.track_get_type(t) == Animation.TYPE_POSITION_3D:
			a.position_track_insert_key(i, 0.0, from.position_track_interpolate(t, top_at))
		elif from.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			var q := from.rotation_track_interpolate(t, top_at)
			if bone.ends_with("Leg") or bone.ends_with("Foot") or bone.ends_with("Toes"):
				var lt := low.find_track(path, Animation.TYPE_ROTATION_3D)
				if lt >= 0:
					q = low.rotation_track_interpolate(lt, legs_at).slerp(q, soft)
			a.rotation_track_insert_key(i, 0.0, q)
	return a
