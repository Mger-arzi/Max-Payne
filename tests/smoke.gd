extends Node
## Автопроверка механик. Запуск:
## godot --headless --fixed-fps 60 --path . res://tests/smoke.tscn -- [move jump dive walls combat path danger win]
## Без имён выполняются все части.

const Main = preload("res://scenes/main.tscn")
var failed := 0
var main: Node3D
var player: CharacterBody3D
var outcome := []


func _ready() -> void:
	Game.test_mode = true
	seed(1)
	Game.finished.connect(func(won: bool) -> void: outcome.append(won))
	await _run()
	print("RESULT: ", "OK" if failed == 0 else "FAILED %d" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if not ok:
		failed += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func fresh() -> void:
	if main:
		main.queue_free()
		await frames(2)
	outcome.clear()
	main = Main.instantiate()
	add_child(main)
	player = Game.player
	await frames(30)


func enemies() -> Array[Node]:
	return main.get_children().filter(func(n: Node) -> bool: return n.has_method("can_see_player"))


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)


func aim_at(p: Vector3) -> void:
	for i in 12:
		var d: Vector3 = (p - player.camera.global_position).normalized()
		player.yaw = atan2(-d.x, -d.z)
		player.pitch = asin(d.y)
		await frames(1)


func _run() -> void:
	var chosen := OS.get_cmdline_user_args()
	for part: String in ["move", "jump", "dive", "walls", "combat", "path", "danger", "win"]:
		if chosen.is_empty() or part in chosen:
			await call("_test_" + part)


func _test_move() -> void:
	await fresh()
	check(enemies().size() == 8, "на уровне 8 врагов")
	check(main.region.navigation_mesh.get_polygon_count() > 0, "сетка пути построена")
	check(player.is_on_floor(), "герой стоит на полу")
	check(enemies().all(func(e: Node) -> bool: return e.is_on_floor()), "враги стоят на полу")

	var z := player.global_position.z
	Input.action_press("move_forward")
	await frames(60)
	Input.action_release("move_forward")
	check(z - player.global_position.z > 4.0, "бег вперёд: %.1f м за секунду" % (z - player.global_position.z))

	await tap("bullet_time")
	await frames(60)
	check(is_equal_approx(Engine.time_scale, Game.SLOW), "bullet time замедляет мир")
	check(Game.meter < 95.0, "шкала расходуется: %.0f" % Game.meter)
	await tap("bullet_time")
	await frames(60)
	check(is_equal_approx(Engine.time_scale, 1.0), "время возвращается к норме")


func _test_dive() -> void:
	await fresh()
	var start := player.global_position
	Input.action_press("move_right")
	await tap("dive")
	Input.action_release("move_right")
	check(Game.diving, "вбок + пробел включает замедление")
	var ticks := 0
	while player.state != 0 and ticks < 600:
		ticks += 1
		await frames(1)
	var dist := start.distance_to(player.global_position)
	check(player.state == 0 and dist > 4.0, "прыжок %.1f м, на ногах через %.1f с" % [dist, ticks / 60.0])
	await frames(60)
	check(is_equal_approx(Engine.time_scale, 1.0), "после прыжка время обычное")


func _test_combat() -> void:
	await fresh()
	var foe: Node = enemies()[0]
	foe.global_position = Vector3(0, 0.05, 2)
	foe.set_physics_process(false)
	await aim_at(foe.global_position + Vector3.UP * 1.1)
	Input.action_press("fire")
	for i in 120:
		if Game.enemies_left < 8:
			break
		await frames(1)
	Input.action_release("fire")
	check(Game.enemies_left == 7, "враг убит, потрачено патронов: %d" % (player.MAG - player.ammo))
	await fresh()
	# Стены, углы, край двери, ящики: тело нигде не должно остаться стоять.
	var spots: Array[Vector3] = [Vector3(3, 0, 0.8), Vector3(5.4, 0, 0.8), Vector3(2.3, 0, 1.3), Vector3(1.4, 0, 0.7),
		Vector3(-5.4, 0, 11.4), Vector3(-3.8, 0, 3.7), Vector3(3.0, 0, 3), Vector3(5.5, 0, 6)]
	var foes := enemies()
	for i in spots.size():
		foes[i].global_position = spots[i] + Vector3.UP * 0.05
		foes[i].set_physics_process(false)
	await frames(2)
	for i in spots.size():
		foes[i].take_hit(500.0, foes[i].global_position + Vector3.UP * 1.2, Vector3.FORWARD.rotated(Vector3.UP, i * 0.9))
	await frames(480)
	var standing := 0
	for n in main.get_children():
		if n is RigidBody3D and absf(n.global_basis.y.y) > 0.5:
			standing += 1
			print("  стоит: ", n.global_position)
	check(standing == 0, "8 тел у стен, в углах и у ящиков: осталось стоять %d" % standing)
	await fresh()
	player.ammo = 5
	await tap("reload")
	await frames(90)
	check(player.ammo == player.MAG, "перезарядка")


func _test_path() -> void:
	await fresh()
	var hunter: Node = enemies()[7]
	var before: float = hunter.global_position.distance_to(player.global_position)
	hunter.alert()
	await frames(300)
	var after: float = hunter.global_position.distance_to(player.global_position)
	check(before - after > 10.0, "враг идёт к герою через двери: %.0f -> %.0f м" % [before, after])


func _test_danger() -> void:
	await fresh()
	await frames(300)
	check(player.health == 100.0, "на старте 5 секунд безопасно")
	player.global_position = Vector3(0, 0.05, -12)
	var ticks := 0
	for i in 1200:
		if player.dead:
			break
		ticks += 1
		await frames(1)
	check(player.health < 100.0, "враги замечают и ранят героя")
	check(player.dead and outcome == [false], "без защиты герой погибает за %.1f с" % (ticks / 60.0))


func _test_win() -> void:
	await fresh()
	for e in enemies():
		e.take_hit(500.0, e.global_position + Vector3.UP, Vector3.FORWARD)
	await frames(5)
	check(outcome == [true], "победа после последнего врага")
	await frames(240)
	check(is_equal_approx(Engine.time_scale, 1.0), "финальное замедление заканчивается")


func _test_jump() -> void:
	for key: String in ["", "move_forward"]:
		await fresh()
		var start := player.global_position
		var top := 0.0
		if key != "":
			Input.action_press(key)
		await tap("dive")
		var slowed: bool = Game.diving
		for i in 70:
			top = maxf(top, player.global_position.y - start.y)
			await frames(1)
			if i > 5 and player.is_on_floor():
				break
		if key != "":
			Input.action_release(key)
		var moved := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
		check(top > 0.9 and not slowed and player.state == 0, "обычный прыжок [%s]: высота %.1f м, без замедления" % [key, top])
		check(moved < 0.2 if key == "" else moved > 3.5, "сдвиг в прыжке [%s]: %.1f м" % [key, moved])


## Насколько точки тела выходят за правую стену первой комнаты (x = 6).
func _overshoot() -> float:
	var worst := -10.0
	for y: float in [0.95, 0.5, 0.0, -0.45, -0.88]:
		worst = maxf(worst, model_point(Vector3(0, y, 0)).x - 6.0)
	return worst


func model_point(p: Vector3) -> Vector3:
	return player.model.body.to_global(p)


func _test_walls() -> void:
	for x: float in [2.0, 4.5, 5.6]:
		await fresh()
		player.global_position = Vector3(x, 0.05, 8)
		await frames(3)
		Input.action_press("move_right")
		await tap("dive")
		Input.action_release("move_right")
		var worst := -10.0
		for i in 300:
			worst = maxf(worst, _overshoot())
			if player.state == 0:
				break
			await frames(1)
		check(worst < 0.06, "прыжок в стену с x=%.1f: тело за стеной на %.2f м" % [x, maxf(worst, 0.0)])
	await fresh()
	player.global_position = Vector3(5.6, 0.05, 8)
	Input.action_press("move_left")
	await tap("dive")
	Input.action_release("move_left")
	var back := -10.0
	for i in 60:
		back = maxf(back, _overshoot())
		await frames(1)
	check(back < 0.06, "прыжок от стены: ноги за стеной на %.2f м" % maxf(back, 0.0))
	await fresh()
	player.yaw = -PI / 2
	player.global_position = Vector3(5, 0.05, 8)
	Input.action_press("move_forward")
	await frames(60)
	Input.action_release("move_forward")
	var gun: float = player.model.muzzle.global_position.x - 6.0
	check(gun < 0.02, "вплотную к стене: ствол за стеной на %.2f м" % maxf(gun, 0.0))
