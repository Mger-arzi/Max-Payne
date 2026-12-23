extends CharacterBody3D
## Герой: бег, камера из-за плеча, стрельба, прыжок с замедлением.

const Humanoid = preload("res://scripts/humanoid.gd")
const Bullet = preload("res://scripts/bullet.gd")
const Fx = preload("res://scripts/fx.gd")

signal hurt
signal hit_confirmed

enum State { NORMAL, DIVE, PRONE }

const RUN_SPEED := 5.6
const SLOW_BOOST := 1.7        # в bullet time герой быстрее мира
const GRAVITY := 13.0
const JUMP_UP := 5.7           # высота около 1.2 м: можно запрыгнуть на низкий ящик
const JUMP_FORWARD := 6.6
const AIR_CONTROL := 2.5
const DIVE_ARMOR := 0.5        # доля урона, проходящая во время прыжка с замедлением
const BODY_LENGTH := 2.0       # длина тела в горизонтальном полёте
const DIVE_SPEED := 8.5
const DIVE_UP := 4.6
const FIRE_DELAY := 0.17
const MAG := 18
const RELOAD_TIME := 1.1
const BULLET_SPEED := 95.0
const DAMAGE := 34.0
const SENSITIVITY := 0.0022

var state := State.NORMAL
var health := 100.0
var painkillers := 3
var ammo := MAG
var reloading := 0.0
var dead := false
var yaw := 0.0
var pitch := -0.05

var _cooldown := 0.0
var _state_time := 0.0
var _dive_dir := Vector3.FORWARD
var _recoil := 0.0
var _heart := 0.0

var model: Node3D
var pivot := Node3D.new()
var arm := SpringArm3D.new()
var camera := Camera3D.new()
var _shape := CollisionShape3D.new()
var _capsule := CapsuleShape3D.new()


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	_capsule.radius = 0.35
	_shape.shape = _capsule
	add_child(_shape)
	_fit_shape(1.0)

	model = Humanoid.new()
	model.render_layers = 1 | 2
	add_child(model)
	model.build(Color(0.34, 0.25, 0.18), Color(0.75, 0.75, 0.72), true)

	add_child(pivot)
	pivot.position.y = 1.6
	pivot.add_child(arm)
	arm.spring_length = 2.9
	arm.margin = 0.15
	arm.collision_mask = 1
	var ball := SphereShape3D.new()
	ball.radius = 0.18
	arm.shape = ball
	arm.add_excluded_object(get_rid())
	arm.add_child(camera)
	camera.fov = 68.0
	camera.near = 0.06
	camera.current = true
	# Слабый свет от камеры только на героя, чтобы силуэт читался в темноте.
	var fill := OmniLight3D.new()
	fill.light_cull_mask = 2
	fill.light_color = Color(0.75, 0.85, 1.0)
	fill.light_energy = 0.9
	fill.omni_range = 6.0
	fill.light_specular = 0.0
	fill.position = Vector3(0.8, 0.9, 0)
	camera.add_child(fill)
	_update_camera(1.0)


## Стоя — вертикальная капсула, в полёте и лёжа — горизонтальная вдоль тела,
## чтобы голова и ноги упирались в стены. Вытягивается вместе с анимацией.
func _fit_shape(own: float) -> void:
	if state == State.NORMAL and not dead:
		_capsule.radius = 0.35
		_capsule.height = 1.8
		_shape.transform = Transform3D(Basis.IDENTITY, Vector3.UP * 0.9)
		return
	if _capsule.height > BODY_LENGTH or _shape.position.y > 0.5:
		_capsule.height = 0.7
	_capsule.radius = 0.3
	_capsule.height = lerpf(_capsule.height, BODY_LENGTH, 1.0 - exp(-own * 20.0))
	var side := _dive_dir.cross(Vector3.UP).normalized()
	_shape.transform = Transform3D(Basis(side, _dive_dir, side.cross(_dive_dir)), Vector3.UP * 0.31)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not dead:
		var motion: Vector2 = (event as InputEventMouseMotion).relative
		yaw -= motion.x * SENSITIVITY
		pitch = clampf(pitch - motion.y * SENSITIVITY, -1.2, 1.1)


func aim_direction() -> Vector3:
	return -camera.global_basis.z


## Точка в мире под прицелом. Луч начинается за спиной камеры уже на уровне героя,
## чтобы не цеплять предметы между камерой и героем.
func aim_point() -> Vector3:
	var dir := aim_direction()
	var from := camera.global_position + dir * arm.get_hit_length()
	var to := from + dir * 120.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return to if hit.is_empty() else hit["position"]


func _process(_delta: float) -> void:
	_update_camera(1.0 - exp(-Game.real_delta * 10.0))
	if Game.time_ratio() < 0.5 and not dead:
		_heart -= Game.real_delta
		if _heart <= 0.0:
			_heart = 0.95
			Sfx.play("heart", 2.0, 1.6)


func _update_camera(blend: float) -> void:
	_recoil = lerpf(_recoil, 0.0, blend)
	pivot.rotation = Vector3(0, yaw, 0)
	arm.rotation.x = pitch + _recoil
	var low := state != State.NORMAL or dead
	pivot.position.y = lerpf(pivot.position.y, 0.95 if low else 1.6, blend)
	# Смещение за правое плечо; у стены прячем, чтобы не смотреть сквозь неё.
	var side := pivot.global_basis.x
	var origin := global_position + Vector3.UP * pivot.position.y
	var q := PhysicsRayQueryParameters3D.create(origin, origin + side * 0.9, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var room := 0.65 if hit.is_empty() else maxf(origin.distance_to(hit["position"]) - 0.25, 0.0)
	arm.position.x = lerpf(arm.position.x, minf(room, 0.65), blend)


func _physics_process(delta: float) -> void:
	if dead:
		_fit_shape(delta)
		velocity.y -= GRAVITY * delta
		velocity.x = move_toward(velocity.x, 0.0, delta * 8.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 8.0)
		move_and_slide()
		model.animate(delta, Vector3.ZERO, aim_direction(), false, _dive_dir)
		return

	var boost := lerpf(SLOW_BOOST, 1.0, Game.time_ratio())
	var own := delta * boost
	_state_time += delta
	_cooldown -= own

	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := Basis(Vector3.UP, yaw) * Vector3(stick.x, 0, stick.y)

	if Input.is_action_just_pressed("bullet_time") and not Game.over:
		Game.set_bullet_time(not Game.bullet_time)
	if Input.is_action_just_pressed("heal"):
		_heal()

	match state:
		State.NORMAL:
			var target := wish * RUN_SPEED * boost
			var grip := 1.0 - exp(-own * (14.0 if is_on_floor() else AIR_CONTROL))
			velocity.x = lerpf(velocity.x, target.x, grip)
			velocity.z = lerpf(velocity.z, target.z, grip)
			velocity.y -= GRAVITY * delta
			if Input.is_action_just_pressed("dive") and is_on_floor():
				# Вбок — прыжок с замедлением, на месте и вперёд-назад — обычный.
				if absf(stick.x) > 0.1:
					_start_dive(wish)
				else:
					_jump(wish)
		State.DIVE:
			velocity.y -= GRAVITY * delta
			if _state_time > 0.15 and is_on_floor():
				state = State.PRONE
				_state_time = 0.0
				Game.diving = false
				Sfx.play("flesh", -4.0, 0.7)
		State.PRONE:
			velocity.x = move_toward(velocity.x, 0.0, delta * 16.0)
			velocity.z = move_toward(velocity.z, 0.0, delta * 16.0)
			velocity.y -= GRAVITY * delta
			# Лёжа можно продолжать стрелять, движение поднимает на ноги.
			var firing := Input.is_action_pressed("fire") and stick == Vector2.ZERO
			if _state_time > (2.5 if firing else 0.45):
				state = State.NORMAL
	_fit_shape(own)
	move_and_slide()
	model.airborne = state == State.NORMAL and not is_on_floor()

	_update_weapon(own)
	var lie := Vector3.ZERO if state == State.NORMAL else _dive_dir
	var look := (aim_point() - _chest()).normalized()
	model.animate(own, velocity / boost, look, reloading <= 0.0, lie)


func _jump(wish: Vector3) -> void:
	velocity = wish.normalized() * JUMP_FORWARD + Vector3.UP * JUMP_UP
	Sfx.play("flesh", -10.0, 1.4)


func _start_dive(wish: Vector3) -> void:
	_dive_dir = wish.normalized()
	velocity = _dive_dir * DIVE_SPEED + Vector3.UP * DIVE_UP
	state = State.DIVE
	_state_time = 0.0
	Game.diving = not Game.over
	Sfx.play("slow_in")


func _chest() -> Vector3:
	return global_position + Vector3.UP * (1.4 if state == State.NORMAL else 0.4)


func _update_weapon(own: float) -> void:
	if reloading > 0.0:
		reloading -= own
		if reloading <= 0.0:
			ammo = MAG
		return
	if Input.is_action_just_pressed("reload") and ammo < MAG:
		_reload()
	elif Input.is_action_pressed("fire") and _cooldown <= 0.0:
		if ammo > 0:
			_fire()
		else:
			Sfx.play("click")
			_reload()


func _reload() -> void:
	reloading = RELOAD_TIME
	Sfx.play("reload")


func _fire() -> void:
	ammo -= 1
	_cooldown = FIRE_DELAY
	var from: Vector3 = model.muzzle.global_position
	# Если ствол оказался за стеной, пуля вылетает от груди.
	var q := PhysicsRayQueryParameters3D.create(_chest(), from, 1)
	if model.blocked or not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		from = _chest()
	var to := aim_point()
	var dir := (to - from).normalized()
	if from.distance_to(to) < 0.6 or dir.dot(aim_direction()) < 0.3:
		dir = aim_direction()
	Bullet.spawn(get_parent(), from, dir * BULLET_SPEED, DAMAGE, 1 | 4 | 8, self)
	Fx.muzzle(get_parent(), from)
	Sfx.play("shot", -3.0, randf_range(0.95, 1.05))
	Game.noise.emit(global_position, 15.0)
	model.kick()
	_recoil += 0.012


func _heal() -> void:
	if painkillers > 0 and health < 100.0:
		painkillers -= 1
		health = minf(health + 40.0, 100.0)
		Sfx.play("heal")


func confirm_hit() -> void:
	hit_confirmed.emit()


func take_hit(damage: float, _point: Vector3, dir: Vector3) -> void:
	if dead or Game.over:
		return
	health -= damage * (DIVE_ARMOR if state == State.DIVE else 1.0)
	hurt.emit()
	if health <= 0.0:
		health = 0.0
		dead = true
		_dive_dir = Vector3(dir.x, 0, dir.z).normalized()
		velocity = _dive_dir * 3.0 + Vector3.UP * 2.0
		Game.player_died()
