extends CharacterBody3D
## Противник: стоит на посту, замечает героя, ищет путь, стреляет очередями.

const Humanoid = preload("res://scripts/humanoid.gd")
const Bullet = preload("res://scripts/bullet.gd")
const Fx = preload("res://scripts/fx.gd")

const SPEED := 4.3
const GRAVITY := 13.0
const SIGHT := 30.0
const PREFERRED := 13.0
const BULLET_SPEED := 50.0
const DAMAGE := 10.0
const SPREAD := 0.038
const CALL_RADIUS := 14.0      # на каком расстоянии поднимает своих

var health := 130.0
var alerted := false
var facing := Vector3.BACK

var _reaction := 0.0
var _burst := 0
var _shot_timer := 0.0
var _strafe := 1.0
var _strafe_timer := 0.0
var _path_timer := 0.0
var _dead := false

var model: Node3D
var agent := NavigationAgent3D.new()


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.85
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.925
	add_child(shape)
	model = Humanoid.new()
	add_child(model)
	var coats: Array[Color] = [Color(0.25, 0.27, 0.32), Color(0.32, 0.26, 0.2), Color(0.2, 0.28, 0.24)]
	model.build(coats.pick_random(), Color(0.6, 0.58, 0.5), false)
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 1.0
	add_child(agent)
	Game.noise.connect(_on_noise)


func _on_noise(pos: Vector3, radius: float) -> void:
	if global_position.distance_to(pos) < radius:
		alert()


func alert() -> void:
	if alerted or _dead:
		return
	alerted = true
	_reaction = randf_range(0.3, 0.6)
	Game.noise.emit(global_position, CALL_RADIUS)


func _eye() -> Vector3:
	return global_position + Vector3.UP * 1.45


func _target() -> Vector3:
	var low: bool = Game.player.state != 0
	return Game.player.global_position + Vector3.UP * (0.4 if low else 1.15)


func can_see_player() -> bool:
	var to := _target()
	if _eye().distance_to(to) > SIGHT:
		return false
	if not alerted and facing.dot((to - _eye()).normalized()) < 0.35:
		return false
	var q := PhysicsRayQueryParameters3D.create(_eye(), to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _physics_process(delta: float) -> void:
	if _dead:
		return
	velocity.y -= GRAVITY * delta
	var move := Vector3.ZERO
	var sees: bool = not Game.player.dead and can_see_player()
	if sees and not alerted:
		alert()
	if alerted and not Game.player.dead:
		_reaction -= delta
		var to_player := _target() - _eye()
		if sees:
			facing = to_player.normalized()
			move = _combat_move(delta, to_player)
			if _reaction <= 0.0:
				_shoot(delta)
		else:
			move = _chase(delta)
			if move.length() > 0.1:
				facing = move.normalized()
	velocity.x = lerpf(velocity.x, move.x, 1.0 - exp(-delta * 9.0))
	velocity.z = lerpf(velocity.z, move.z, 1.0 - exp(-delta * 9.0))
	move_and_slide()
	model.animate(delta, velocity, facing, alerted)


func _combat_move(delta: float, to_player: Vector3) -> Vector3:
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(0.8, 1.9)
		_strafe = [-1.0, 0.0, 1.0].pick_random()
	var flat := Vector3(to_player.x, 0, to_player.z)
	var forward := flat.normalized()
	var move := forward.cross(Vector3.UP) * _strafe * 0.6
	if flat.length() > PREFERRED:
		move += forward * 0.7
	elif flat.length() < 4.0:
		move -= forward * 0.6
	return move * SPEED


func _chase(delta: float) -> Vector3:
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) == 0:
		return Vector3.ZERO
	_path_timer -= delta
	if _path_timer <= 0.0:
		_path_timer = 0.35
		agent.target_position = Game.player.global_position
	if agent.is_navigation_finished():
		return Vector3.ZERO
	var step := agent.get_next_path_position() - global_position
	step.y = 0.0
	return step.normalized() * SPEED


func _shoot(delta: float) -> void:
	_shot_timer -= delta
	if _shot_timer > 0.0:
		return
	if _burst <= 0:
		_burst = randi_range(3, 5)
	_burst -= 1
	_shot_timer = 0.16 if _burst > 0 else randf_range(0.6, 1.3)
	var from: Vector3 = model.muzzle.global_position
	var q := PhysicsRayQueryParameters3D.create(_eye(), from, 1)
	if model.blocked or not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		from = _eye()
	var to := _target()
	if Game.player.state == 0:
		# Стреляет с упреждением по бегущему; прыжок с замедлением сбивает прицел.
		var run: Vector3 = Game.player.velocity
		to += Vector3(run.x, 0, run.z) * from.distance_to(to) / BULLET_SPEED * 0.6
	var dir := (to - from).normalized()
	dir += Vector3(randfn(0, SPREAD), randfn(0, SPREAD), randfn(0, SPREAD))
	Bullet.spawn(get_parent(), from, dir.normalized() * BULLET_SPEED, DAMAGE, 1 | 2, self)
	Fx.muzzle(get_parent(), from)
	Sfx.play_at("shot", from, -2.0, 0.82)
	model.kick()


func take_hit(damage: float, point: Vector3, dir: Vector3) -> void:
	if _dead:
		return
	if point.y - global_position.y > 1.5:
		damage *= 3.0   # в голову
	health -= damage
	Game.player.confirm_hit()
	alerted = true
	if health <= 0.0:
		_die(dir)


## Если тело застряло стоя у стены или ящика, ноги уезжают и оно сползает вниз.
static func settle(corpse: RigidBody3D) -> void:
	var axis := corpse.global_basis.y
	if absf(axis.y) < 0.4:
		return
	var lean := Vector3(axis.x, 0, axis.z) * signf(axis.y)
	if lean.length() < 0.05:
		lean = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	lean = lean.normalized()
	if corpse.physics_material_override == null:
		corpse.physics_material_override = PhysicsMaterial.new()
		corpse.physics_material_override.friction = 0.05
	corpse.sleeping = false
	corpse.linear_velocity += -lean * 1.6
	corpse.angular_velocity += Vector3.UP.cross(lean) * 2.0


## Падает от выстрела, а если там стена или ящик — в свободную сторону.
func _fall_direction(dir: Vector3) -> Vector3:
	var back := Vector3(dir.x, 0, dir.z).normalized()
	if back == Vector3.ZERO:
		back = -facing
	var side := back.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
	var from := global_position + Vector3.UP * 0.6
	for way: Vector3 in [back, (back + side).normalized(), side, -side, -back]:
		var q := PhysicsRayQueryParameters3D.create(from, from + way * 2.0, 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return way
	return -back


func _die(dir: Vector3) -> void:
	_dead = true
	collision_layer = 0
	# Тело превращается в физический объект и падает от импульса пули.
	var corpse := RigidBody3D.new()
	corpse.collision_layer = 8
	corpse.collision_mask = 1
	corpse.mass = 8.0
	corpse.angular_damp = 1.5
	corpse.continuous_cd = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 1.75, 0.3)
	shape.shape = box
	corpse.add_child(shape)
	get_parent().add_child(corpse)
	var turn: Basis = model.body.global_basis.orthonormalized()
	corpse.global_transform = Transform3D(turn, global_position + Vector3.UP * 0.92)
	model.reparent(corpse, false)
	model.position = Vector3(0, -0.92, 0)
	model.body.basis = Basis.IDENTITY
	model.go_limp()
	var fall := _fall_direction(dir)
	corpse.linear_velocity = Vector3(velocity.x, 0, velocity.z) * 0.5 + fall * 2.2 + Vector3.UP * 0.8
	corpse.angular_velocity = Vector3.UP.cross(fall) * 3.2 + Vector3.UP * randf_range(-1.0, 1.0)
	var self_script: GDScript = load("res://scripts/enemy.gd")
	var settle := corpse.create_tween().set_loops(12)
	settle.tween_interval(0.35)
	settle.tween_callback(self_script.settle.bind(corpse))
	var t := corpse.create_tween()
	t.tween_interval(1.2)
	t.tween_callback(Fx.pool.bind(corpse))
	Game.enemy_killed()
	queue_free()
