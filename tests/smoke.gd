extends Node
## Автопроверка механик на полигоне. Запуск:
## godot --headless --fixed-fps 60 --path . res://tests/smoke.tscn -- [часть ...]
## Без имён выполняются все части.

const Arena = preload("res://tests/arena.tscn")
const PARTS := ["move", "jump", "dive", "walls", "roll", "weapons", "combat", "bodies", "crouch", "path", "cover", "brute", "danger", "props"]
var failed := 0
var main: Node3D
var player: Player
var outcome := []


func _ready() -> void:
	Game.test_mode = true
	seed(1)
	Game.finished.connect(func(won: bool) -> void: outcome.append(won))
	var chosen := OS.get_cmdline_user_args()
	for part: String in PARTS:
		if chosen.is_empty() or part in chosen:
			await call("_test_" + part)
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
	for a in ["move_forward", "move_back", "move_left", "move_right", "fire", "aim"]:
		Input.action_release(a)
	if main:
		main.queue_free()
		await frames(2)
	outcome.clear()
	main = Arena.instantiate()
	add_child(main)
	player = Game.player
	await frames(30)


func enemies() -> Array[Node]:
	return main.get_children().filter(func(n: Node) -> bool: return n is Enemy)


func alone() -> void:
	for e in enemies():
		e.free()
	Game.enemies_left = 0


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)


func aim_at(p: Vector3) -> void:
	for i in 14:
		var d: Vector3 = (p - player.camera.global_position).normalized()
		player.yaw = atan2(-d.x, -d.z)
		player.pitch = asin(d.y)
		await frames(1)


func _test_move() -> void:
	await fresh()
	check(enemies().size() == 8, "на полигоне 8 врагов")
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


func _test_dive() -> void:
	await fresh()
	alone()
	var start := player.global_position
	Input.action_press("move_right")
	await tap("dive")
	Input.action_release("move_right")
	check(Game.diving, "вбок + пробел включает замедление")
	var ticks := 0
	var tilt := 0.0
	while player.state != 0 and ticks < 600:
		ticks += 1
		tilt = maxf(tilt, 1.0 - absf(player.body.model.basis.y.y))
		await frames(1)
	var dist := start.distance_to(player.global_position)
	check(player.state == 0 and dist > 4.0, "прыжок %.1f м, на ногах через %.1f с" % [dist, ticks / 60.0])
	check(tilt > 0.75, "тело в прыжке летит горизонтально")
	await frames(60)
	check(is_equal_approx(Engine.time_scale, 1.0), "после прыжка время обычное")
	check(absf(player.body.model.basis.y.y) > 0.98, "после прыжка герой снова стоит прямо")


## Насколько кости тела выходят за правую стену первой комнаты (x = 6).
func _overshoot() -> float:
	var worst := -10.0
	for b in ["Head", "Hips", "LeftFoot", "RightFoot", "LeftToes", "RightToes", "Chest"]:
		worst = maxf(worst, player.body.bone_position(b).x - 6.0)
	return worst


func _test_walls() -> void:
	for x: float in [2.0, 4.5, 5.6]:
		await fresh()
		alone()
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
		check(worst < 0.03, "прыжок в стену с x=%.1f: тело за стеной на %.2f м" % [x, maxf(worst, 0.0)])
	await fresh()
	alone()
	player.global_position = Vector3(5.6, 0.05, 8)
	Input.action_press("move_left")
	await tap("dive")
	Input.action_release("move_left")
	var back := -10.0
	for i in 60:
		back = maxf(back, _overshoot())
		await frames(1)
	check(back < 0.03, "прыжок от стены: ноги за стеной на %.2f м" % maxf(back, 0.0))


func _test_roll() -> void:
	await fresh()
	alone()
	var start := player.global_position
	Input.action_press("move_forward")
	await tap("roll")
	check(player.state == Player.State.ROLL, "Ctrl запускает перекат")
	var low := 9.0
	for i in 60:
		low = minf(low, player.body.bone_position("Head").y)
		await frames(1)
		if player.state == 0:
			break
	Input.action_release("move_forward")
	check(low < 0.75, "в перекате голова опускается до %.2f м" % low)
	check(start.distance_to(player.global_position) > 3.0, "перекат на %.1f м" % start.distance_to(player.global_position))
	player.state = Player.State.ROLL
	player.take_hit(20.0, player.global_position, Vector3.BACK)
	check(is_equal_approx(player.health, 93.0), "в перекате урон меньше: осталось %.0f" % player.health)


func _test_weapons() -> void:
	await fresh()
	alone()
	player.give("dual")
	player.give("shotgun")
	check(player.arsenal.size() == 3 and player.weapon.id == "shotgun", "в арсенале три вида оружия")
	for i in 3:
		await tap("weapon_%d" % (i + 1))
		await frames(20)
		var want: String = ["pistol", "dual", "shotgun"][i]
		check(player.weapon.id == want and player.body.weapon != null, "клавиша %d: %s" % [i + 1, player.weapon.title])
		check((player.body.weapon_left != null) == (want == "dual"), "  вторая рука %s" % ("с пистолетом" if want == "dual" else "свободна или держит цевьё"))
		await aim_at(player.global_position + Vector3(0.6, 1.4, -8))
		Input.action_press("aim")
		await frames(40)
		var barrel := -player.body.weapon.global_basis.z.normalized()
		var off := rad_to_deg(barrel.angle_to(player._aim_vector()))
		check(off < 4.0, "  ствол смотрит в цель, отклонение %.1f°" % off)
		var before := player.rounds
		Input.action_press("fire")
		await frames(30)
		Input.action_release("fire")
		Input.action_release("aim")
		check(player.rounds < before, "  выстрелы тратят патроны: %d -> %d" % [before, player.rounds])
		await tap("reload")
		await frames(int(player.weapon.reload_time * 60) + 10)
		check(player.rounds == player.weapon.mag, "  перезарядка")


func _test_combat() -> void:
	await fresh()
	var foe: Enemy = enemies()[0]
	foe.global_position = Vector3(0, 0.05, 2)
	foe.set_physics_process(false)
	await aim_at(foe.global_position + Vector3.UP * 1.1)
	Input.action_press("fire")
	for i in 160:
		if Game.enemies_left < 8:
			break
		await frames(1)
	Input.action_release("fire")
	check(Game.enemies_left == 7, "враг убит, потрачено патронов: %d" % (player.weapon.mag - player.rounds))
	await fresh()
	foe = enemies()[0]
	foe.set_physics_process(false)
	var full := foe.health
	foe.take_hit(10.0, foe.body.bone_position("Head"), Vector3.FORWARD)
	var head := full - foe.health
	foe.take_hit(10.0, foe.body.bone_position("Chest"), Vector3.FORWARD)
	var chest := full - head - foe.health
	foe.take_hit(10.0, foe.body.bone_position("LeftLowerLeg") + Vector3.DOWN * 0.1, Vector3.FORWARD)
	var leg := full - head - chest - foe.health
	check(is_equal_approx(head, 30.0) and is_equal_approx(chest, 10.0) and is_equal_approx(leg, 6.0), "зоны урона: голова %.0f, торс %.0f, нога %.0f" % [head, chest, leg])


func _test_bodies() -> void:
	await fresh()
	# Стены, углы, край двери, ящики: тело нигде не должно остаться стоять или провалиться.
	var spots: Array[Vector3] = [Vector3(3, 0, 0.8), Vector3(5.4, 0, 0.8), Vector3(2.3, 0, 1.3), Vector3(1.4, 0, 0.7),
		Vector3(-5.4, 0, 11.4), Vector3(-3.8, 0, 3.7), Vector3(3.0, 0, 3), Vector3(5.5, 0, 6)]
	var foes := enemies()
	for i in spots.size():
		foes[i].global_position = spots[i] + Vector3.UP * 0.05
		foes[i].facing = Vector3.BACK.rotated(Vector3.UP, i)
	Game.cutscene = true
	await frames(20)
	for i in spots.size():
		foes[i].take_hit(500.0, foes[i].global_position + Vector3.UP * 1.2, Vector3.FORWARD.rotated(Vector3.UP, i * 0.9), 5.0)
	check(foes.all(func(f: Enemy) -> bool: return f.body.weapon == null), "мёртвые роняют оружие")
	await frames(600)
	var bad := 0
	for f: Enemy in foes:
		var chest := f.body.bone_position("Chest")
		if chest.y > 0.75 or chest.y < -0.1 or absf(chest.x) > 6.1:
			bad += 1
			print("  тело не так: ", chest)
	check(bad == 0, "8 тел у стен, в углах и у ящиков: не упали как надо %d" % bad)


func _test_crouch() -> void:
	await fresh()
	alone()
	await tap("crouch")
	await frames(40)
	check(player.body.bone_position("Head").y < 1.25, "герой присел, голова на %.2f м" % player.body.bone_position("Head").y)
	check(player._capsule.height < 1.3, "присевшего труднее задеть: рост %.2f м" % player._capsule.height)
	Input.action_press("aim")
	await frames(40)
	check(player.body.bone_position("Head").y > 1.4, "при прицеливании поднимается над укрытием")
	Input.action_release("aim")
	await frames(40)
	check(player.body.bone_position("Head").y < 1.25, "и снова прячется")


func _test_path() -> void:
	await fresh()
	var hunter: Enemy = enemies()[7]
	var before: float = hunter.global_position.distance_to(player.global_position)
	hunter.alert()
	await frames(300)
	var after: float = hunter.global_position.distance_to(player.global_position)
	check(before - after > 10.0, "враг идёт к герою через двери: %.0f -> %.0f м" % [before, after])


func _test_cover() -> void:
	await fresh()
	player.global_position = Vector3(0, 0.05, -13)
	player.painkillers = 0
	var hid := {}
	var peeked := {}
	var most := 0
	for i in 900:
		player.health = 100.0
		most = maxi(most, Game.shooters)
		for e: Enemy in enemies():
			if e.mode == Enemy.Mode.COVER and e.body.crouch > 0.8:
				hid[e] = true
			if e.mode == Enemy.Mode.PEEK and hid.has(e):
				peeked[e] = true
		await frames(1)
	check(hid.size() >= 2, "за укрытия спрятались: %d" % hid.size())
	check(peeked.size() >= 1, "высунулись и стреляли: %d" % peeked.size())
	check(most <= Enemy.MAX_SHOOTERS, "одновременно стреляли не больше %d" % most)


func _test_brute() -> void:
	await fresh()
	var foes := enemies()
	for e: Enemy in foes:
		if e.kind != "brute":
			e.free()
	var b: Enemy = enemies()[0]
	b.global_position = Vector3(0, 0.05, 3)
	b.alert()
	for i in 420:
		if player.health < 100.0:
			break
		await frames(1)
	check(player.health < 100.0, "громила добежал и ударил битой: осталось %.0f" % player.health)


func _test_danger() -> void:
	await fresh()
	await frames(300)
	check(player.health == 100.0, "на старте 5 секунд безопасно")
	player.global_position = Vector3(0, 0.05, -12)
	var ticks := 0
	for i in 2400:
		if player.dead:
			break
		ticks += 1
		await frames(1)
	check(player.health < 100.0, "враги замечают и ранят героя")
	check(player.dead and outcome == [false], "без защиты герой погибает за %.1f с" % (ticks / 60.0))
	await frames(240)
	check(is_equal_approx(Engine.time_scale, 1.0), "финальное замедление заканчивается")


func _prop(kind: String, at: Vector3, hp: float) -> Destructible:
	var d := Destructible.new()
	d.kind = kind
	d.health = hp
	d.collision_layer = 1 | 16
	var s := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.5, 0.6, 0.5)
	s.shape = b
	d.add_child(s)
	d.position = at + Vector3.UP * 0.3
	main.add_child(d)
	return d


func _test_props() -> void:
	await fresh()
	var foe: Enemy = enemies()[0]
	foe.global_position = Vector3(1.2, 0.05, 2)
	foe.set_physics_process(false)
	for kind in ["crate", "bottle", "glass", "lamp", "box"]:
		var d := _prop(kind, Vector3(-2, 0, 6), 30.0)
		await frames(2)
		await aim_at(d.global_position)
		Input.action_press("fire")
		for i in 60:
			if not is_instance_valid(d):
				break
			await frames(1)
		Input.action_release("fire")
		check(not is_instance_valid(d), "пули разносят предмет: " + kind)
		player.rounds = 18
	var tank := _prop("tank", Vector3(0, 0, 2), 30.0)
	await frames(2)
	tank.take_hit(50.0, tank.global_position, Vector3.FORWARD)
	await frames(5)
	check(foe._dead, "взрыв баллона убивает врага рядом")
