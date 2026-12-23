extends Node
## Общее состояние: замедление времени, счёт врагов, пауза, управление, контрольные точки.

signal enemies_changed(left: int)
signal message(text: String, seconds: float)
signal subtitle(who: String, text: String, seconds: float)
signal objective(text: String)
signal finished(won: bool)
signal wave_cleared
signal noise(pos: Vector3, radius: float)
signal paused_changed(on: bool)

const SLOW := 0.28            # скорость мира в bullet time
const CINEMATIC := 0.15       # скорость мира при последнем убийстве
const DRAIN := 11.0           # расход шкалы за реальную секунду
const REGEN := 2.5            # медленное восстановление
const KILL_REWARD := 25.0

var bullet_time := false
var diving := false
var meter := 100.0
var cinematic := 0.0
var enemies_left := 0
var shooters := 0             # сколько врагов стреляет одновременно
var over := false
var cutscene := false
var in_menu := false
var real_delta := 0.0         # длительность кадра без учёта замедления
var test_mode := false        # включают автотесты
var checkpoint := 0
var kit := []                 # оружие на момент последней точки
var saved_stats := {}
var skip_menu := false        # после смерти сразу в бой, без главного меню
var stats := {"kills": 0, "heads": 0, "shots": 0, "hits": 0, "slow": 0.0, "time": 0.0}
var player: CharacterBody3D
## Корень уровня: сюда попадают пули, гильзы, кровь и осколки.
var stage: Node3D:
	get: return player.get_parent() as Node3D if is_instance_valid(player) else null


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Физические коды клавиш: управление работает и в русской раскладке.
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("move_forward", KEY_UP)
	_key("move_back", KEY_DOWN)
	_key("move_left", KEY_LEFT)
	_key("move_right", KEY_RIGHT)
	_key("dive", KEY_SPACE)
	_key("bullet_time", KEY_SHIFT)
	_key("roll", KEY_CTRL)
	_key("crouch", KEY_C)
	_key("interact", KEY_E)
	_key("reload", KEY_R)
	_key("heal", KEY_Q)
	_key("restart", KEY_ENTER)
	_key("pause", KEY_ESCAPE)
	_key("weapon_1", KEY_1)
	_key("weapon_2", KEY_2)
	_key("weapon_3", KEY_3)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("aim", MOUSE_BUTTON_RIGHT)
	_mouse("weapon_next", MOUSE_BUTTON_WHEEL_DOWN)
	_mouse("weapon_prev", MOUSE_BUTTON_WHEEL_UP)


func _key(action: String, code: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var e := InputEventKey.new()
	e.physical_keycode = code
	InputMap.action_add_event(action, e)


func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var e := InputEventMouseButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)


func reset() -> void:
	bullet_time = false
	diving = false
	meter = 100.0
	cinematic = 0.0
	enemies_left = 0
	shooters = 0
	over = false
	cutscene = false
	in_menu = false
	Engine.time_scale = 1.0
	Sfx.set_slow(1.0)


func reset_stats() -> void:
	stats = {"kills": 0, "heads": 0, "shots": 0, "hits": 0, "slow": 0.0, "time": 0.0}


## 0 — полное замедление, 1 — обычное время.
func time_ratio() -> float:
	return clampf(inverse_lerp(SLOW, 1.0, Engine.time_scale), 0.0, 1.0)


func _process(delta: float) -> void:
	real_delta = delta / Engine.time_scale
	if get_tree().paused:
		return
	if bullet_time:
		meter -= DRAIN * real_delta
		stats["slow"] += real_delta
		if meter <= 0.0:
			meter = 0.0
			set_bullet_time(false)
	elif not diving:
		meter = minf(meter + REGEN * real_delta, 100.0)
	cinematic = maxf(cinematic - real_delta, 0.0)

	var target := 1.0
	if cinematic > 0.0:
		target = CINEMATIC
	elif (diving or bullet_time) and not cutscene:
		target = SLOW
	Engine.time_scale = lerpf(Engine.time_scale, target, 1.0 - exp(-real_delta * 12.0))
	if absf(Engine.time_scale - target) < 0.005:
		Engine.time_scale = target
	Sfx.set_slow(time_ratio())


func set_bullet_time(on: bool) -> void:
	if on == bullet_time or (on and meter < 5.0):
		return
	bullet_time = on
	Sfx.play("slow_in" if on else "slow_out", -2.0)


func enemy_added() -> void:
	enemies_left += 1
	enemies_changed.emit(enemies_left)


func enemy_killed(head := false) -> void:
	enemies_left -= 1
	stats["kills"] += 1
	stats["heads"] += int(head)
	meter = minf(meter + KILL_REWARD, 100.0)
	enemies_changed.emit(enemies_left)
	if enemies_left <= 0 and not over:
		# Последний в группе падает красиво.
		cinematic = 1.4
		bullet_time = false
		wave_cleared.emit()


func player_died() -> void:
	if not over:
		cinematic = 1.5
		finish(false)


func finish(won: bool) -> void:
	over = true
	bullet_time = false
	diving = false
	finished.emit(won)


func capture_mouse(on: bool) -> void:
	if not test_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func set_paused(on: bool) -> void:
	if in_menu:
		return
	get_tree().paused = on
	capture_mouse(not on)
	paused_changed.emit(on)


func _unhandled_input(event: InputEvent) -> void:
	if test_mode or in_menu:
		return
	if event.is_action_pressed("pause"):
		set_paused(not get_tree().paused)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not test_mode and not in_menu and is_inside_tree() and not get_tree().paused:
		set_paused(true)
