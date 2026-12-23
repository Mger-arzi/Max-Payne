class_name Player
extends CharacterBody3D
## Герой: движение, камера из-за плеча, оружие, прыжок с замедлением, перекат, укрытия.

signal hurt(from: Vector3)
signal hit_confirmed(head: bool)
signal weapon_changed

enum State { NORMAL, DIVE, PRONE, ROLL }

const RUN_SPEED := 5.4
const AIM_SPEED := 3.2
const CROUCH_SPEED := 2.1
const SLOW_BOOST := 1.7        # в bullet time герой быстрее мира
const GRAVITY := 13.0
const JUMP_UP := 5.7           # высота около 1.2 м
const JUMP_FORWARD := 6.6
const AIR_CONTROL := 2.5
const DIVE_ARMOR := 0.5        # доля урона, проходящая во время прыжка с замедлением
const ROLL_ARMOR := 0.35
const BODY_LENGTH := 2.0       # длина тела в горизонтальном полёте
const DIVE_SPEED := 8.5
const DIVE_UP := 4.6
const ROLL_TIME := 0.68
const ROLL_SPEED := 7.2
const SENSITIVITY := 0.0022
const HIT_MASK := 1 | 4 | 8

var state := State.NORMAL
var health := 100.0
var painkillers := 3
var dead := false
var crouched := false
var scripted := false          # управление у сценария
var act_move := Vector3.ZERO   # куда идти в сцене
var act_look := Vector3.FORWARD
var act_clip := ""             # клип на всё тело, пусто — обычная стойка
var prompt := ""
var yaw := 0.0
var pitch := -0.05
var reloading := 0.0
var arsenal: Array[WeaponData] = []
var ammo: Array[int] = []
var slot := 0
var aiming := false

var _cooldown := 0.0
var _state_time := 0.0
var _dive_dir := Vector3.FORWARD
var _recoil := 0.0
var _shake := 0.0
var _heart := 0.0
var _aim := 0.0                # плавный переход камеры в прицеливание
var _ready_time := 0.0         # сколько ещё держать оружие поднятым после выстрела
var _was_floor := true
var _shell_timer := 0.0

var body := Character.new()
var pivot := Node3D.new()
var arm := SpringArm3D.new()
var camera := Camera3D.new()
var _shape := CollisionShape3D.new()
var _capsule := CapsuleShape3D.new()

## Удобно для HUD и тестов: текущее оружие и патроны.
var weapon: WeaponData:
	get: return arsenal[slot] if slot < arsenal.size() else null
var rounds: int:
	get: return ammo[slot] if slot < ammo.size() else 0
	set(v): ammo[slot] = v


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	Game.player = self
	add_to_group("player")
	_capsule.radius = 0.32
	_shape.shape = _capsule
	add_child(_shape)
	_fit_shape(1.0)
	add_child(body)
	body.setup("jack", 0.7)
	body.footstep.connect(_on_step)
	give("pistol")

	add_child(pivot)
	pivot.position.y = 1.55
	pivot.add_child(arm)
	arm.spring_length = 2.5
	arm.margin = 0.12
	arm.collision_mask = 1
	var ball := SphereShape3D.new()
	ball.radius = 0.16
	arm.shape = ball
	arm.add_excluded_object(get_rid())
	arm.add_child(camera)
	camera.fov = 66.0
	camera.near = 0.06
	camera.far = 160.0
	camera.cull_mask = Level.CAMERA_MASK
	camera.current = true
	# Слабый холодный контур, чтобы силуэт героя читался в темноте.
	var fill := OmniLight3D.new()
	fill.light_cull_mask = 2
	fill.light_color = Color(0.6, 0.75, 1.0)
	fill.light_energy = 0.35
	fill.omni_range = 5.0
	fill.light_specular = 0.3
	fill.position = Vector3(0.9, 1.0, 0.2)
	camera.add_child(fill)
	_update_camera(1.0)


## Добавляет оружие; если уже есть — пополняет магазин.
func give(id: String) -> void:
	var d: WeaponData = load("res://weapons/data/%s.tres" % id)
	var at := arsenal.find(d)
	if at >= 0:
		ammo[at] = d.mag
	else:
		arsenal.append(d)
		ammo.append(d.mag)
		at = arsenal.size() - 1
	select(at)


func select(i: int) -> void:
	if i < 0 or i >= arsenal.size() or (i == slot and body.data == arsenal[i]):
		return
	slot = i
	if reloading > 0.0:
		reloading = 0.0
		body.stop_reload()
	_cooldown = 0.25
	body.equip(arsenal[i])
	Sfx.play("empty", -8.0, 0.8)
	weapon_changed.emit()


## Стоя — вертикальная капсула, в полёте и лёжа — горизонтальная вдоль тела,
## чтобы голова и ноги упирались в стены.
func _fit_shape(own: float) -> void:
	if dead:
		_capsule.radius = 0.2
		_capsule.height = 0.4
		_shape.transform = Transform3D(Basis.IDENTITY, Vector3.UP * 0.2)
		return
	if state == State.NORMAL or state == State.ROLL:
		var tall := 1.8
		if state == State.ROLL:
			tall = 0.9
		elif crouched and not _peeking():
			tall = 1.15
		_capsule.radius = 0.32
		_capsule.height = tall
		_shape.transform = Transform3D(Basis.IDENTITY, Vector3.UP * tall * 0.5)
		return
	if _capsule.height > BODY_LENGTH or _shape.position.y > 0.5:
		_capsule.height = 0.7
	_capsule.radius = 0.3
	_capsule.height = lerpf(_capsule.height, BODY_LENGTH, 1.0 - exp(-own * 20.0))
	var side := _dive_dir.cross(Vector3.UP).normalized()
	_shape.transform = Transform3D(Basis(side, _dive_dir, side.cross(_dive_dir)), Vector3.UP * 0.31)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not dead and not scripted:
		var motion: Vector2 = (event as InputEventMouseMotion).relative
		var k: float = SENSITIVITY * Gfx.other["mouse"] * lerpf(1.0, 0.62, _aim)
		yaw -= motion.x * k
		pitch = clampf(pitch - motion.y * k, -1.2, 1.1)


func aim_direction() -> Vector3:
	return -camera.global_basis.z


## Точка в мире под прицелом. Луч начинается за спиной камеры уже на уровне героя,
## чтобы не цеплять предметы между камерой и героем.
func aim_point() -> Vector3:
	var dir := aim_direction()
	var from := camera.global_position + dir * arm.get_hit_length()
	var to := from + dir * 120.0
	var q := PhysicsRayQueryParameters3D.create(from, to, HIT_MASK | Bullet.MASK_PROPS)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return to if hit.is_empty() else hit["position"]


func _process(_delta: float) -> void:
	_update_camera(1.0 - exp(-Game.real_delta * 10.0))
	if Game.time_ratio() < 0.5 and not dead and not scripted:
		_heart -= Game.real_delta
		if _heart <= 0.0:
			_heart = 0.95
			Sfx.play("heart", -3.0)


func shake(power: float) -> void:
	_shake = maxf(_shake, power)


func _update_camera(blend: float) -> void:
	_recoil = lerpf(_recoil, 0.0, blend)
	_shake = lerpf(_shake, 0.0, blend * 0.5)
	_aim = lerpf(_aim, 1.0 if aiming and state == State.NORMAL else 0.0, blend)
	pivot.rotation = Vector3(0, yaw, 0)
	var t := Time.get_ticks_msec() * 0.001
	arm.rotation.x = pitch + _recoil + _shake * 0.05 * sin(t * 51.0)
	camera.rotation.z = _shake * 0.05 * sin(t * 43.0)
	var height := 1.55
	if dead or state == State.DIVE or state == State.PRONE:
		height = 0.9
	elif state == State.ROLL or (crouched and not _peeking()):
		height = 1.15
	pivot.position.y = lerpf(pivot.position.y, height, blend)
	arm.spring_length = lerpf(lerpf(2.5, 1.25, _aim), 3.0, 1.0 if state == State.DIVE else 0.0)
	camera.fov = lerpf(66.0, 46.0, _aim) + (1.0 - Game.time_ratio()) * 5.0 * (1.0 - _aim)
	# Смещение за правое плечо; у стены прячем, чтобы не смотреть сквозь неё.
	var side := pivot.global_basis.x
	var origin := global_position + Vector3.UP * pivot.position.y
	var q := PhysicsRayQueryParameters3D.create(origin, origin + side * 0.9, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var want := lerpf(0.55, 0.48, _aim)
	var room := want if hit.is_empty() else maxf(origin.distance_to(hit["position"]) - 0.25, 0.0)
	arm.position.x = lerpf(arm.position.x, minf(room, want), blend)


## Из-за укрытия герой высовывается, только когда целится или стреляет.
func _peeking() -> bool:
	return aiming or _ready_time > 0.6


func _physics_process(delta: float) -> void:
	if dead:
		_fit_shape(delta)
		velocity = Vector3(0, velocity.y - GRAVITY * delta, 0)
		move_and_slide()
		return
	if scripted:
		_act(delta)
		return

	var boost := lerpf(SLOW_BOOST, 1.0, Game.time_ratio())
	var own := delta * boost
	_state_time += delta
	_cooldown -= own
	_ready_time -= own

	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := Basis(Vector3.UP, yaw) * Vector3(stick.x, 0, stick.y)
	aiming = Input.is_action_pressed("aim") and state != State.ROLL and not Game.over

	if Input.is_action_just_pressed("bullet_time") and not Game.over:
		Game.set_bullet_time(not Game.bullet_time)
	_interact()
	if Input.is_action_just_pressed("heal"):
		_heal()
	if Input.is_action_just_pressed("crouch") and state == State.NORMAL:
		crouched = not crouched
	for i in 3:
		if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
			select(i)
	if Input.is_action_just_pressed("weapon_next"):
		select((slot + 1) % arsenal.size())
	if Input.is_action_just_pressed("weapon_prev"):
		select((slot - 1 + arsenal.size()) % arsenal.size())

	match state:
		State.NORMAL:
			var speed := RUN_SPEED
			if crouched and not _peeking():
				speed = CROUCH_SPEED
			elif aiming:
				speed = AIM_SPEED
			var target := wish * speed * boost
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
			elif Input.is_action_just_pressed("roll") and is_on_floor():
				_start_roll(wish)
		State.DIVE:
			velocity.y -= GRAVITY * delta
			if _state_time > 0.15 and is_on_floor():
				state = State.PRONE
				_state_time = 0.0
				Game.diving = false
				Sfx.play_at("body", global_position, -4.0)
		State.PRONE:
			velocity.x = move_toward(velocity.x, 0.0, delta * 16.0)
			velocity.z = move_toward(velocity.z, 0.0, delta * 16.0)
			velocity.y -= GRAVITY * delta
			# Лёжа можно продолжать стрелять, движение поднимает на ноги.
			var firing := (Input.is_action_pressed("fire") or aiming) and stick == Vector2.ZERO
			if _state_time > (4.0 if firing else 0.45):
				state = State.NORMAL
		State.ROLL:
			var part := _state_time * boost / ROLL_TIME
			velocity.x = _dive_dir.x * ROLL_SPEED * boost * (1.0 if part < 0.75 else 0.6)
			velocity.z = _dive_dir.z * ROLL_SPEED * boost * (1.0 if part < 0.75 else 0.6)
			velocity.y -= GRAVITY * delta
			if part >= 1.0:
				state = State.NORMAL
	_fit_shape(own)
	move_and_slide()
	_push_props()
	if is_on_floor() and not _was_floor and state == State.NORMAL:
		Sfx.play_at("step", global_position, 0.0, 0.8)
	_was_floor = is_on_floor()

	_update_weapon(own)
	_pose(own, boost)


## Герой в сюжетной сцене.
func _act(delta: float) -> void:
	prompt = ""
	aiming = false
	state = State.NORMAL
	crouched = false
	_fit_shape(delta)
	velocity = Vector3(act_move.x, velocity.y - GRAVITY * delta, act_move.z)
	move_and_slide()
	body.aiming = lerpf(body.aiming, 0.0, 1.0 - exp(-delta * 8.0))
	body.crouch = 0.0
	if act_clip != "" and act_clip != _playing:
		body.play_custom(act_clip)
	_playing = act_clip
	body.animate(delta, act_move, act_look, "custom" if act_clip != "" else "move", act_look)

var _playing := ""


func show_weapon(on: bool) -> void:
	for w: WeaponModel in [body.weapon, body.weapon_left]:
		if w:
			w.visible = on


func _interact() -> void:
	var best: Interactable
	var near := INF
	# В бою мелочи вроде телефона не отвлекают.
	var fight := get_tree().get_nodes_in_group("enemies").any(func(e: Enemy) -> bool: return e.alerted and not e.is_dead())
	for i: Interactable in get_tree().get_nodes_in_group("interact"):
		var d := i.global_position.distance_to(global_position + Vector3.UP * 1.2)
		if i.active and not fight and d < i.reach and d < near and (i.global_position - camera.global_position).dot(aim_direction()) > 0.0:
			near = d
			best = i
	prompt = "[E]  " + best.prompt if best else ""
	if best and Input.is_action_just_pressed("interact"):
		best.use()


func _pose(own: float, boost: float) -> void:
	var up := aiming or _ready_time > 0.0 or state in [State.DIVE, State.PRONE]
	body.aiming = lerpf(body.aiming, 1.0 if up else 0.0, 1.0 - exp(-own * 14.0))
	body.crouch = lerpf(body.crouch, 1.0 if crouched and not _peeking() and state == State.NORMAL else 0.0, 1.0 - exp(-own * 12.0))
	var mode := "move"
	var lie := Vector3.ZERO
	match state:
		State.DIVE:
			mode = "dive"
			lie = _dive_dir
		State.PRONE:
			mode = "prone"
			lie = _dive_dir
		State.ROLL:
			mode = "roll"
			lie = _dive_dir
		_:
			mode = "move" if is_on_floor() or velocity.y > -1.0 and _was_floor else "air"
	body.animate(own, velocity / boost, _aim_vector(), mode, lie)


## Направление ствола: от плеча к точке под прицелом, без рывков на ближних предметах.
func _aim_vector() -> Vector3:
	var to := aim_point() - _chest()
	var dir := aim_direction()
	if to.length() < 1.2 or to.normalized().dot(dir) < 0.6:
		return dir
	return to.normalized()


func _push_props() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb:
			rb.apply_impulse(-c.get_normal() * 0.6, c.get_position() - rb.global_position)


func _jump(wish: Vector3) -> void:
	crouched = false
	velocity = wish.normalized() * JUMP_FORWARD + Vector3.UP * JUMP_UP
	Sfx.play_at("step", global_position, -2.0, 1.15)


func _start_dive(wish: Vector3) -> void:
	crouched = false
	_dive_dir = wish.normalized()
	velocity = _dive_dir * DIVE_SPEED + Vector3.UP * DIVE_UP
	state = State.DIVE
	_state_time = 0.0
	Game.diving = not Game.over
	Sfx.play("slow_in", -2.0)


func _start_roll(wish: Vector3) -> void:
	_dive_dir = wish.normalized() if wish.length() > 0.1 else -Basis(Vector3.UP, yaw).z
	state = State.ROLL
	_state_time = 0.0
	if reloading > 0.0:
		reloading = 0.0
		body.stop_reload()
	body.play_roll(ROLL_TIME)
	Sfx.play_at("body", global_position, -10.0, 1.3)


func _chest() -> Vector3:
	var h := 1.38
	if state == State.DIVE or state == State.PRONE:
		h = 0.4
	elif crouched and not _peeking():
		h = 0.95
	return global_position + Vector3.UP * h


func _update_weapon(own: float) -> void:
	if weapon == null or state == State.ROLL:
		return
	if reloading > 0.0:
		reloading -= own
		if weapon.id == "shotgun":
			_shell_timer -= own
			if _shell_timer <= 0.0:
				_shell_timer = 0.45
				Sfx.play_at("shell", _chest(), -4.0)
		if reloading <= 0.0:
			rounds = weapon.mag
			if weapon.id == "shotgun":
				Sfx.play_at("rack", _chest(), -2.0)
		return
	var trigger := Input.is_action_pressed("fire") if weapon.automatic or weapon.fire_delay > 0.1 else Input.is_action_just_pressed("fire")
	if Input.is_action_just_pressed("reload") and rounds < weapon.mag:
		reload()
	elif trigger and _cooldown <= 0.0:
		if rounds > 0:
			fire()
		else:
			Sfx.play("empty", -4.0)
			reload()


func reload() -> void:
	reloading = weapon.reload_time
	_shell_timer = 0.3
	body.play_reload(weapon.reload_time)
	if weapon.id != "shotgun":
		Sfx.play_at("reload_pistol", _chest(), -2.0, 1.0)


func fire() -> void:
	rounds -= 1
	Game.stats["shots"] += weapon.pellets
	_cooldown = weapon.fire_delay
	_ready_time = 1.4
	var from := body.muzzle_position()
	# Если ствол оказался за стеной, пуля вылетает от груди.
	var q := PhysicsRayQueryParameters3D.create(_chest(), from, 1)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty() or from.distance_to(_chest()) > 1.6:
		from = _chest()
	var to := aim_point()
	var dir := (to - from).normalized()
	if from.distance_to(to) < 0.6 or dir.dot(aim_direction()) < 0.3:
		dir = aim_direction()
	var wide := weapon.spread * (0.6 if aiming else 1.4)
	for i in weapon.pellets:
		var d := (dir + Vector3(randfn(0, wide), randfn(0, wide), randfn(0, wide))).normalized()
		Bullet.spawn(get_parent(), from, d * weapon.bullet_speed, weapon.damage, HIT_MASK, self, weapon.push)
	Fx.muzzle(get_parent(), from, dir, 1.5 if weapon.pellets > 1 else 1.0)
	Fx.shell(get_parent(), body.eject_transform(), velocity * 0.5, weapon.id == "shotgun")
	Sfx.play_at(weapon.sound, from, 1.0)
	if weapon.id == "shotgun":
		get_tree().create_timer(0.3).timeout.connect(func() -> void: Sfx.play_at("rack", global_position + Vector3.UP, -5.0))
	Game.noise.emit(global_position, weapon.noise)
	body.fired()
	_recoil += weapon.recoil
	shake(0.12 * weapon.kick)


func _heal() -> void:
	if painkillers > 0 and health < 100.0:
		painkillers -= 1
		health = minf(health + 40.0, 100.0)
		Sfx.play("pill")


func confirm_hit(head := false) -> void:
	Game.stats["hits"] += 1
	hit_confirmed.emit(head)


func _on_step() -> void:
	Sfx.play_at("step", global_position, -9.0 if not crouched else -18.0)


func take_hit(damage: float, point: Vector3, dir: Vector3, push := 3.0) -> void:
	if dead or Game.over or scripted:
		return
	var armor := 1.0
	if state == State.DIVE:
		armor = DIVE_ARMOR
	elif state == State.ROLL:
		armor = ROLL_ARMOR
	health -= damage * armor
	hurt.emit(-dir)
	shake(0.3)
	if state == State.NORMAL:
		body.play_hit(dir, false)
	if health <= 0.0:
		health = 0.0
		dead = true
		body.go_limp(velocity * 0.6, (dir + Vector3.UP * 0.3) * push, point)
		get_tree().create_timer(1.0).timeout.connect(func() -> void: Fx.pool(get_parent(), Ragdoll.hips(body.ragdoll).global_position))
		Game.player_died()
