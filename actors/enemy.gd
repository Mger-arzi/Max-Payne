class_name Enemy
extends CharacterBody3D
## Противник трёх видов: стрелок, дробовик и громила с битой.
## Замечает героя, поднимает своих, ищет укрытие, высовывается, обходит с фланга.

signal died(enemy: Enemy)
signal alerted_now(enemy: Enemy)

enum Mode { IDLE, COVER, PEEK, PUSH, MELEE, STAGGER }

const GRAVITY := 13.0
const SIGHT := 32.0
const CALL_RADIUS := 16.0      # на каком расстоянии поднимает своих
const MAX_SHOOTERS := 3        # больше троих сразу не стреляют
const KINDS := {
	"gunman": {"weapon": "enemy_pistol", "health": 115.0, "speed": 4.4, "near": 6.0, "far": 18.0},
	"shotgunner": {"weapon": "enemy_shotgun", "health": 160.0, "speed": 4.0, "near": 3.5, "far": 9.0},
	"brute": {"weapon": "bat", "health": 230.0, "speed": 5.0, "near": 0.0, "far": 0.0},
}

@export var kind := "gunman"
@export var look := "jacket"
@export var idle_clip := "g/idle_neutral_01"
@export var rush := false               # сразу идёт в атаку, например из засады

var dormant := false           # ждёт своей волны, на чужой шум не бежит
var health := 115.0
var alerted := false
var facing := Vector3.BACK
var mode := Mode.IDLE
var data: WeaponData
var body := Character.new()
var agent := NavigationAgent3D.new()

var _k: Dictionary
var _dead := false
var _timer := 0.0
var _reaction := 0.0
var _burst := 0
var _shot_timer := 0.0
var _rounds := 0
var _reload := 0.0
var _path_timer := 0.0
var _lost := 0.0               # сколько не видит героя
var _last_seen := Vector3.ZERO
var _cover: Node3D
var _cover_timer := 0.0
var _has_token := false
var _strafe := 0.0
var _swing := 0.0
var _struck := false
var _shape := CollisionShape3D.new()
var _capsule := CapsuleShape3D.new()


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	_k = KINDS[kind]
	health = _k["health"]
	data = load("res://weapons/data/%s.tres" % _k["weapon"])
	_rounds = data.mag
	_capsule.radius = 0.32
	_capsule.height = 1.8
	_shape.shape = _capsule
	_shape.position.y = 0.9
	add_child(_shape)
	add_child(body)
	body.setup(look, 0.5)
	body.equip(data)
	body.footstep.connect(func() -> void: Sfx.play_at("step", global_position, -7.0, 0.85))
	facing = global_basis.z
	body.rotation.y = 0.0
	global_basis = Basis.IDENTITY
	body._yaw = atan2(facing.x, facing.z)
	body.play_custom(idle_clip, 1.0, randf() * 3.0)
	agent.path_desired_distance = 0.5
	agent.target_desired_distance = 0.4
	agent.radius = 0.4
	add_child(agent)
	Game.noise.connect(_on_noise)
	Game.enemy_added()
	if rush:
		alert.call_deferred()


func _on_noise(pos: Vector3, radius: float) -> void:
	if not dormant and global_position.distance_to(pos) < radius:
		alert()


func alert() -> void:
	if alerted or _dead:
		return
	alerted = true
	_reaction = randf_range(0.35, 0.75)
	if Game.player:
		_last_seen = Game.player.global_position
	body.reset_state()
	mode = Mode.MELEE if kind == "brute" else (Mode.PUSH if rush or kind == "shotgunner" else Mode.COVER)
	dormant = false
	alerted_now.emit(self)
	Game.noise.emit(global_position, CALL_RADIUS)


func is_dead() -> bool:
	return _dead


func _eye(low := false) -> Vector3:
	return global_position + Vector3.UP * (0.85 if low else 1.45)


func _target() -> Vector3:
	var p := Game.player as Player
	var h := 1.15
	if p.state == Player.State.DIVE or p.state == Player.State.PRONE:
		h = 0.35
	elif p.state == Player.State.ROLL or p.crouched and not p._peeking():
		h = 0.75
	return p.global_position + Vector3.UP * h


func _clear(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func can_see_player() -> bool:
	if Game.player == null or Game.cutscene:
		return false
	var to := _target()
	if _eye().distance_to(to) > SIGHT:
		return false
	if not alerted and facing.dot((to - _eye()).normalized()) < 0.35:
		return false
	return _clear(_eye(), to)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	velocity.y -= GRAVITY * delta
	var player := Game.player as Player
	var active: bool = player != null and not player.dead and not Game.cutscene
	var sees := active and can_see_player()
	if sees and not alerted:
		alert()
	var move := Vector3.ZERO
	var aim := false
	var crouch := false
	_timer -= delta
	_reload -= delta
	if alerted and active:
		_reaction -= delta
		if sees:
			_lost = 0.0
			_last_seen = player.global_position
		else:
			_lost += delta
		var to_player := _target() - _eye()
		match mode:
			Mode.COVER:
				move = _go_cover(delta)
				if move == Vector3.ZERO:
					crouch = true
					facing = Vector3(to_player.x, 0, to_player.z).normalized()
					if _timer <= 0.0 and _reload <= 0.0 and _take_token():
						mode = Mode.PEEK
						_burst = randi_range(3, 5) if data.pellets == 1 else 1
						_timer = 3.2
						_shot_timer = 0.35
				elif sees and _reaction < 0.0:
					# По дороге в укрытие огрызается.
					aim = true
					facing = to_player.normalized()
					if _take_token():
						_shoot(delta)
			Mode.PEEK:
				aim = true
				facing = to_player.normalized()
				if sees:
					_shoot(delta)
				if _burst <= 0 or _timer <= 0.0:
					_drop_token()
					_timer = randf_range(0.7, 1.7)
					# Потерял героя надолго или засиделся — обходит.
					var flank := _lost > 2.5 or randf() < 0.3
					mode = Mode.PUSH if flank and randf() < 0.75 else Mode.COVER
					if flank:
						_leave_cover()
						_timer = randf_range(3.0, 5.0)
			Mode.PUSH:
				move = _push(delta, sees, to_player)
				if sees:
					aim = true
					facing = to_player.normalized()
					if _reaction <= 0.0 and _take_token():
						_shoot(delta)
				elif move.length() > 0.1:
					facing = move.normalized()
				if _timer <= 0.0 and kind != "shotgunner":
					_drop_token()
					mode = Mode.COVER
					_timer = 0.5
			Mode.MELEE:
				move = _melee(delta, to_player)
			Mode.STAGGER:
				if _timer <= 0.0:
					body.reset_state()
					mode = Mode.MELEE if kind == "brute" else Mode.COVER
	elif mode != Mode.IDLE:
		_drop_token()
	if mode == Mode.STAGGER:
		move = Vector3.ZERO
	var grip := 1.0 - exp(-delta * (9.0 if mode != Mode.STAGGER else 4.0))
	velocity.x = lerpf(velocity.x, move.x, grip)
	velocity.z = lerpf(velocity.z, move.z, grip)
	move_and_slide()

	body.aiming = lerpf(body.aiming, 1.0 if aim else 0.0, 1.0 - exp(-delta * 10.0))
	body.crouch = lerpf(body.crouch, 1.0 if crouch else 0.0, 1.0 - exp(-delta * 9.0))
	_capsule.height = 1.8 if body.crouch < 0.6 else 1.15
	_shape.position.y = _capsule.height * 0.5
	var pose := "move"
	if mode == Mode.IDLE or mode == Mode.STAGGER or _swing > 0.0:
		pose = "custom"
	body.animate(delta, velocity, facing, pose, facing if pose == "custom" else Vector3.ZERO)


# --- движение -----------------------------------------------------------------

func _walk_to(delta: float, goal: Vector3, speed: float) -> Vector3:
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) == 0:
		return Vector3.ZERO
	_path_timer -= delta
	if _path_timer <= 0.0 or agent.target_position.distance_to(goal) > 2.0:
		_path_timer = randf_range(0.3, 0.45)
		agent.target_position = goal
	if agent.is_navigation_finished():
		return Vector3.ZERO
	var step := agent.get_next_path_position() - global_position
	step.y = 0.0
	return step.normalized() * speed


## Идёт к герою. Герой может стоять там, куда навигация не достаёт: в углу за мебелью.
## Ближайшая к нему точка пути бывает за стеной, поэтому ищем место, откуда его видно.
func _chase(delta: float, speed: float) -> Vector3:
	var goal: Vector3 = Game.player.global_position
	var near := NavigationServer3D.map_get_closest_point(agent.get_navigation_map(), goal)
	if Vector2(near.x - goal.x, near.z - goal.z).length() < 0.7 and _clear(near + Vector3.UP, goal + Vector3.UP):
		return _walk_to(delta, goal, speed)
	if _lost < 0.3:
		var flat := goal - global_position
		flat.y = 0.0
		return flat.normalized() * speed
	_hunt_timer -= delta
	if _hunt_timer <= 0.0:
		_hunt_timer = 1.2
		_hunt = goal
		var best := INF
		for c: Node3D in get_tree().get_nodes_in_group("cover"):
			var d := c.global_position.distance_to(goal)
			if d < best and _clear(c.global_position + Vector3.UP * 1.45, goal + Vector3.UP * 1.15):
				best = d
				_hunt = c.global_position
	return _walk_to(delta, _hunt, speed)

var _hunt := Vector3.ZERO
var _hunt_timer := 0.0


func _go_cover(delta: float) -> Vector3:
	_cover_timer -= delta
	if _cover_timer <= 0.0:
		_cover_timer = randf_range(1.0, 1.6)
		if _cover == null or not _is_safe(_cover):
			_pick_cover()
	if _cover == null:
		mode = Mode.PUSH
		_timer = 3.0
		return Vector3.ZERO
	var flat := _cover.global_position - global_position
	flat.y = 0.0
	if flat.length() < 0.45:
		return Vector3.ZERO
	return _walk_to(delta, _cover.global_position, _k["speed"])


## Точка годится, если присевшего там не видно с позиции героя.
func _is_safe(c: Node3D) -> bool:
	return not _clear(c.global_position + Vector3.UP * 0.7, _last_seen + Vector3.UP * 1.4)


func _pick_cover() -> void:
	_leave_cover()
	var best := INF
	for c: Node3D in get_tree().get_nodes_in_group("cover"):
		if c.has_meta("taken") and is_instance_valid(c.get_meta("taken")):
			continue
		var d := c.global_position.distance_to(_last_seen)
		var mine := c.global_position.distance_to(global_position)
		if d < _k["near"] or mine > 16.0 or not _is_safe(c):
			continue
		# Ближе бежать, на удобной дистанции и лучше с выходом на линию огня.
		var score := mine + absf(d - _k["far"] * 0.7) * 0.6
		if not _clear(c.global_position + Vector3.UP * 1.45, _last_seen + Vector3.UP * 1.2):
			score += 6.0
		if score < best:
			best = score
			_cover = c
	if _cover:
		_cover.set_meta("taken", self)


func _leave_cover() -> void:
	if _cover:
		_cover.remove_meta("taken")
	_cover = null


func _push(delta: float, sees: bool, to_player: Vector3) -> Vector3:
	var speed: float = _k["speed"]
	var flat := Vector3(to_player.x, 0, to_player.z)
	if not sees or flat.length() > _k["far"]:
		return _walk_to(delta, _last_seen, speed) if _lost < 4.0 and _lost > 0.0 else _chase(delta, speed)
	if randf() < delta * 1.2:
		_strafe = [-1.0, 0.0, 1.0].pick_random()
	var forward := flat.normalized()
	var move := forward.cross(Vector3.UP) * _strafe * 0.55
	if flat.length() > _k["near"]:
		move += forward * 0.45
	elif flat.length() < _k["near"] * 0.7:
		move -= forward * 0.5
	return move * speed


# --- стрельба ------------------------------------------------------------------

func _take_token() -> bool:
	if _has_token:
		return true
	if Game.shooters >= MAX_SHOOTERS:
		return false
	_has_token = true
	Game.shooters += 1
	return true


func _drop_token() -> void:
	if _has_token:
		_has_token = false
		Game.shooters -= 1


func _shoot(delta: float) -> void:
	if _reload > 0.0:
		return
	_shot_timer -= delta
	if _shot_timer > 0.0 or body.aiming < 0.7:
		return
	if _rounds <= 0:
		_rounds = data.mag
		_reload = data.reload_time
		body.play_reload(data.reload_time)
		Sfx.play_at("reload_pistol" if data.pellets == 1 else "rack", global_position, -3.0)
		_drop_token()
		return
	if _burst <= 0:
		_burst = randi_range(3, 5) if data.pellets == 1 else 1
	_burst -= 1
	_rounds -= 1
	_shot_timer = data.fire_delay if _burst > 0 else randf_range(0.7, 1.4)
	var from := body.muzzle_position()
	if not _clear(_eye(), from):
		from = _eye()
	var to := _target()
	var player := Game.player as Player
	if player.state == Player.State.NORMAL:
		# С упреждением по бегущему; прыжок и перекат сбивают прицел.
		to += Vector3(player.velocity.x, 0, player.velocity.z) * from.distance_to(to) / data.bullet_speed * 0.6
	var dir := (to - from).normalized()
	for i in data.pellets:
		var d := dir + Vector3(randfn(0, data.spread), randfn(0, data.spread), randfn(0, data.spread))
		Bullet.spawn(Game.stage, from, d.normalized() * data.bullet_speed, data.damage, Bullet.MASK_WORLD | Bullet.MASK_PLAYER, self, data.push)
	Fx.muzzle(Game.stage, from, dir, 1.4 if data.pellets > 1 else 1.0)
	Fx.shell(Game.stage, body.eject_transform(), velocity * 0.5, data.pellets > 1)
	Sfx.play_at(data.sound, from, 0.0, randf_range(0.85, 0.95))
	body.fired()


# --- бита -----------------------------------------------------------------------

func _melee(delta: float, to_player: Vector3) -> Vector3:
	var flat := Vector3(to_player.x, 0, to_player.z)
	if _swing > 0.0:
		_swing -= delta
		facing = flat.normalized()
		if not _struck and _swing < 0.62:
			_struck = true
			Sfx.play_at("whiz", global_position + Vector3.UP, 2.0, 0.6)
			if flat.length() < 1.9 and absf(to_player.y) < 1.6:
				(Game.player as Player).take_hit(data.damage, _target(), flat.normalized(), 6.0)
				Sfx.play_at("bat", _target(), 2.0)
		if _swing <= 0.0:
			body.reset_state()
		return flat.normalized() * 1.2 if flat.length() > 1.2 else Vector3.ZERO
	facing = flat.normalized() if _lost < 0.5 else facing
	if flat.length() < 1.75 and _timer <= 0.0:
		_struck = false
		_swing = body.play_custom(["c/two_handed_horizontal_swing", "c/two_handed_overhead_slam"].pick_random(), 1.5)
		_timer = _swing + 0.35
		return Vector3.ZERO
	var move := _chase(delta, _k["speed"])
	if move.length() > 0.1 and flat.length() > 2.5:
		facing = move.normalized()
	return move


# --- урон ------------------------------------------------------------------------

func take_hit(damage: float, point: Vector3, dir: Vector3, push := 3.0) -> void:
	if _dead:
		return
	var head := point.distance_to(body.bone_position("Head") + Vector3.UP * 0.06) < 0.23
	if head:
		damage *= 3.0
	elif minf(point.distance_to(body.bone_position("LeftLowerLeg")), point.distance_to(body.bone_position("RightLowerLeg"))) < 0.35:
		damage *= 0.6
	health -= damage
	(Game.player as Player).confirm_hit(head)
	alert()
	if health <= 0.0:
		_die(dir, point, push, head)
		return
	body.play_hit(dir, head)
	if damage > 45.0 and mode != Mode.STAGGER and _swing <= 0.0:
		mode = Mode.STAGGER
		_drop_token()
		velocity += dir * 2.5
		_timer = body.play_custom("c/hit_chest", 0.75) + 0.1
	elif mode == Mode.PEEK and randf() < 0.45:
		mode = Mode.COVER
		_drop_token()
		_timer = randf_range(0.8, 1.6)


func _die(dir: Vector3, point: Vector3, push: float, head: bool) -> void:
	_dead = true
	_drop_token()
	_leave_cover()
	collision_layer = 0
	collision_mask = 0
	Game.noise.disconnect(_on_noise)
	body.go_limp(velocity * 0.7, (dir + Vector3.UP * 0.25) * push, point)
	Sfx.play_at("body", global_position, -6.0, 0.8)
	died.emit(self)
	Game.enemy_killed(head)
	_drop_ammo()
	var t := create_tween()
	t.tween_interval(1.6)
	t.tween_callback(func() -> void: Fx.pool(Game.stage, Ragdoll.hips(body.ragdoll).global_position))
	t.tween_interval(6.0)
	t.tween_callback(_freeze)


## Успокоившееся тело больше не считается физикой.
func _freeze() -> void:
	set_physics_process(false)
	body.freeze()


func _drop_ammo() -> void:
	var what := ""
	if kind == "shotgunner":
		what = "shotgun"
	elif randf() < 0.22:
		what = "pills"
	if what != "":
		var p := Pickup.new()
		p.what = what
		p.position = global_position + Vector3.UP * 0.1
		Game.stage.add_child.call_deferred(p)
