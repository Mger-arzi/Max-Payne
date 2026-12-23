extends Node
## Глобальное состояние: замедление времени, счёт врагов, пауза, управление.

signal enemies_changed(left: int)
signal message(text: String, seconds: float)
signal finished(won: bool)
signal noise(pos: Vector3, radius: float)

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
var over := false
var real_delta := 0.0         # длительность кадра без учёта замедления
var test_mode := false        # включают автотесты
var player: CharacterBody3D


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
	_key("reload", KEY_R)
	_key("heal", KEY_Q)
	_key("restart", KEY_ENTER)
	_key("pause", KEY_ESCAPE)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("bullet_time", MOUSE_BUTTON_RIGHT)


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
	over = false
	Engine.time_scale = 1.0
	AudioServer.playback_speed_scale = 1.0


## 0 — полное замедление, 1 — обычное время.
func time_ratio() -> float:
	return clampf(inverse_lerp(SLOW, 1.0, Engine.time_scale), 0.0, 1.0)


func _process(delta: float) -> void:
	real_delta = delta / Engine.time_scale
	if get_tree().paused:
		return
	if bullet_time:
		meter -= DRAIN * real_delta
		if meter <= 0.0:
			meter = 0.0
			set_bullet_time(false)
	elif not diving:
		meter = minf(meter + REGEN * real_delta, 100.0)
	cinematic = maxf(cinematic - real_delta, 0.0)

	var target := 1.0
	if cinematic > 0.0:
		target = CINEMATIC
	elif diving or bullet_time:
		target = SLOW
	Engine.time_scale = lerpf(Engine.time_scale, target, 1.0 - exp(-real_delta * 12.0))
	if absf(Engine.time_scale - target) < 0.005:
		Engine.time_scale = target
	AudioServer.playback_speed_scale = lerpf(0.5, 1.0, time_ratio())


func set_bullet_time(on: bool) -> void:
	if on == bullet_time or (on and meter < 5.0):
		return
	bullet_time = on
	Sfx.play("slow_in" if on else "slow_out")


func enemy_killed() -> void:
	enemies_left -= 1
	meter = minf(meter + KILL_REWARD, 100.0)
	enemies_changed.emit(enemies_left)
	if enemies_left <= 0 and not over:
		cinematic = 2.2
		_finish(true)


func player_died() -> void:
	if not over:
		cinematic = 1.5
		_finish(false)


func _finish(won: bool) -> void:
	over = true
	bullet_time = false
	diving = false
	finished.emit(won)


func set_paused(on: bool) -> void:
	get_tree().paused = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if test_mode:
		return
	if event.is_action_pressed("pause"):
		set_paused(not get_tree().paused)
	elif get_tree().paused:
		if event.is_action_pressed("fire"):
			set_paused(false)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("heal"):
			get_tree().quit()
	elif over and event.is_action_pressed("restart"):
		get_tree().reload_current_scene()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not test_mode and is_inside_tree():
		set_paused(true)
