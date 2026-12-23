extends Node
## Бот проходит игру от меню до титров. godot --headless --fixed-fps 60 --path . res://tests/story.tscn -- [точка 0-3] [папка снимков] [seed=N]
var main: Node
var level: Level
var player: Player
var agent := NavigationAgent3D.new()
var shots := ""
var last := ""
var ticks := 0
var stuck := 0.0
var seen := {}
var deaths := 0
var start := 0
var quiet := 0.0              # сколько секунд боя никто никого не ранил
var worst_quiet := 0.0
var mark := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.test_mode = true
	var a := OS.get_cmdline_user_args()
	seed(3)
	if not a.is_empty() and a[-1].begins_with("seed="):
		seed(int(a[-1].trim_prefix("seed=")))
		a.remove_at(a.size() - 1)
	start = int(a[0]) if a.size() > 0 else 0
	shots = a[1] if a.size() > 1 else ""
	if shots != "":
		get_window().size = Vector2i(1280, 720)
		Gfx.values = Gfx.PRESETS[1].duplicate()
	if start > 0:
		Game.skip_menu = true
		Game.checkpoint = start
		Game.kit = ["pistol", "dual", "shotgun"]
	Game.subtitle.connect(func(who: String, text: String, _s: float) -> void: print("  %s: %s" % [who, text]))
	main = load("res://ui/main.tscn").instantiate()
	add_child(main)


func snap(title: String) -> void:
	if shots == "" or seen.has(title):
		return
	seen[title] = true
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s/story_%s.png" % [shots, title])


func hold(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)


func done(ok: bool, why: String) -> void:
	var s: Dictionary = Game.stats
	print("RESULT: ", "OK" if ok else "FAILED", " ", why, " | время %.0f с, убито %d, в голову %d, точность %d%%, смертей %d, самое долгое затишье %.0f с" % [s["time"], s["kills"], s["heads"], int(100.0 * s["hits"] / maxf(s["shots"], 1)), deaths, worst_quiet])
	set_physics_process(false)
	get_tree().quit(0 if ok else 1)


func _physics_process(delta: float) -> void:
	if level != main.level:
		level = main.level
		player = null
	if not is_instance_valid(level) or level.director == null:
		return
	ticks += 1
	if ticks > 60 * 60 * 9:
		done(false, "не успел, застрял на этапе %s у точки %s, врагов %d" % [last, player.global_position if player else Vector3.ZERO, Game.enemies_left])
		return
	if player == null:
		player = level.player
		agent = NavigationAgent3D.new()
		agent.path_desired_distance = 0.6
		agent.target_desired_distance = 0.7
		player.add_child(agent)
	var stage := level.director.stage
	if stage != last:
		print("[%.0f с] этап: %s" % [ticks / 60.0, stage])
		last = stage
	if stage == "menu" and level.director.menu.visible and ticks > 100:
		snap("menu")
		if ticks > 160:
			var b := level.director.menu.find_child("Начать", true, false) as Button
			b.pressed.emit()
		return
	if stage == "results":
		if level.director.menu.visible and Game.in_menu:
			snap("results")
			if shots == "" or ticks % 60 == 0:
				done(true, "финал достигнут")
		return
	if Game.in_menu and player.dead and level.director.menu.visible:
		snap("death")
		deaths += 1
		print("[%.0f с] погиб на этапе %s, точка %d" % [ticks / 60.0, stage, Game.checkpoint])
		for a in ["fire", "aim", "move_forward", "move_left", "move_right"]:
			hold(a, false)
		(level.director.menu.find_child("Ещё раз", true, false) as Button).pressed.emit()
		level.director.menu.hide()
		return
	if Game.cutscene or Game.in_menu:
		for a in ["fire", "aim", "move_forward", "move_left", "move_right"]:
			hold(a, false)
		if ticks % 100 == 0:
			snap("%s_%d" % [stage, ticks / 100])
		return
	_fight(delta, stage)


## Ищет тупики: бой идёт, а ни у кого не убывает здоровье.
func _watch(delta: float, stage: String) -> void:
	var sum := player.health
	var foes: Array[Enemy] = []
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not e.is_dead():
			sum += e.health
			if e.alerted:
				foes.append(e)
	if absf(sum - mark) > 0.5 or foes.is_empty():
		mark = sum
		quiet = 0.0
		return
	var before := quiet
	quiet += delta
	worst_quiet = maxf(worst_quiet, quiet)
	if int(quiet / 15.0) > int(before / 15.0):
		print("  ЗАТИШЬЕ %.0f с на этапе %s: герой %s" % [quiet, stage, player.global_position.snapped(Vector3.ONE * 0.1)])
		for e in foes:
			print("    %s %s режим %s, видит %s, потерял %.0f с, укрытие %s, цель %s, путь есть %s" % [e.kind, e.global_position.snapped(Vector3.ONE * 0.1), Enemy.Mode.keys()[e.mode], e.can_see_player(), e._lost, e._cover.global_position.snapped(Vector3.ONE * 0.1) if e._cover else null, e.agent.target_position.snapped(Vector3.ONE * 0.1), e.agent.is_target_reachable()])


func _fight(delta: float, stage: String) -> void:
	_watch(delta, stage)
	if player.health < 45.0:
		if player.painkillers > 0:
			tap("heal")
	var foe: Enemy
	var best := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en.is_dead():
			continue
		var d := en.global_position.distance_to(player.global_position)
		if en._clear(player.camera.global_position, en.global_position + Vector3.UP * 1.3):
			d -= 100.0
		if d < best:
			best = d
			foe = en
	var goal := player.global_position
	if foe and best < -60.0:
		var to := foe.body.bone_position("Chest") + foe.velocity * 0.12 - player.camera.global_position
		var d := to.normalized()
		player.yaw = lerp_angle(player.yaw, atan2(-d.x, -d.z), 0.2)
		player.pitch = lerpf(player.pitch, asin(d.y), 0.2)
		var on := (-player.camera.global_basis.z).dot(d) > 0.995
		hold("aim", true)
		hold("fire", on and ticks % 14 < 7)
		hold("move_forward", best > -96.0 and to.length() > 9.0)
		hold("move_left", ticks % 240 < 80)
		hold("move_right", ticks % 240 > 160)
		if ticks % 420 == 0:
			tap("dive")
		if ticks % 600 == 0:
			tap("bullet_time")
		if ticks % 260 == 0:
			tap("weapon_next")
		if ticks % 240 == 0:
			snap("fight_%s_%d" % [stage, ticks / 90])
		return
	hold("aim", false)
	hold("fire", false)
	hold("move_left", false)
	hold("move_right", false)
	if foe:
		goal = foe.global_position
	elif stage == "door":
		goal = Vector3(2.2, 0, -25.3)
	elif stage == "bar":
		goal = Vector3(-0.4, 0, -31.6)
	elif stage == "c" or stage == "b":
		goal = Vector3(0.5, 0, -14.5)
	if player.prompt.contains("Войти") or player.prompt.contains("Поговорить"):
		snap("prompt_" + stage)
		tap("interact")
		return
	agent.target_position = goal
	var next := agent.get_next_path_position()
	var dir := next - player.global_position
	dir.y = 0
	var far := player.global_position.distance_to(goal) > 0.8
	if dir.length() > 0.1:
		player.yaw = lerp_angle(player.yaw, atan2(-dir.x, -dir.z), 0.25)
	elif not far and stage in ["door", "bar"]:
		player.yaw = lerp_angle(player.yaw, 0.0, 0.2)
	player.pitch = lerpf(player.pitch, -0.05, 0.1)
	hold("move_forward", far)
	stuck = stuck + delta if far and Vector2(player.velocity.x, player.velocity.z).length() < 0.5 else 0.0
	if stuck > 1.0:
		stuck = 0.0
		tap("dive")
	if ticks % 200 == 0:
		snap("walk_%s_%d" % [stage, ticks / 200])
