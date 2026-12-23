class_name Director
extends Node
## Ведёт историю: меню, вступление, волны врагов, разговор в баре, засада, финал.

var level: Level
var player: Player
var hud: Hud
var menu: Menu
var ambience := Ambience.new()
var cam := Camera3D.new()
var stage := ""                # где мы сейчас: нужно тестам и точкам сохранения
var barman := Npc.new()

var _skip := false
var _bark := 0.0
var _shot: Tween
var _alive := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ambience)
	add_child(cam)
	cam.cull_mask = Level.CAMERA_MASK
	cam.near = 0.05
	cam.far = 160.0
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = true
	attr.dof_blur_far_distance = 9.0
	attr.dof_blur_far_transition = 8.0
	attr.dof_blur_amount = 0.05
	cam.attributes = attr
	menu.play.connect(func() -> void: _begin(0))
	menu.retry.connect(func() -> void: _reload(false))
	menu.to_menu.connect(func() -> void: _reload(true))
	Game.finished.connect(_on_finished)
	var spot := level.get_node("Barman") as Marker3D
	level.add_child(barman)
	barman.global_position = spot.global_position
	barman.setup("barman")
	barman.play("g/work_table")
	var box := level.get_node("Boombox") as Interactable
	box.used.connect(func() -> void:
		ambience.bar_music = not ambience.bar_music
		if stage in ["bar", "end"]:
			ambience.mood("bar"))
	if Game.skip_menu:
		_begin(Game.checkpoint)
	else:
		_menu()


func _exit_tree() -> void:
	_alive = false


func _reload(with_menu: bool) -> void:
	Game.skip_menu = not with_menu
	if with_menu:
		Game.checkpoint = 0
	Engine.time_scale = 1.0
	await hud.fade_to(1.0, 0.35).finished
	level.reload.emit()


func _process(delta: float) -> void:
	_bark -= delta
	if not Game.cutscene and not Game.in_menu and not Game.over:
		Game.stats["time"] = Game.stats.get("time", 0.0) + Game.real_delta


func _input(event: InputEvent) -> void:
	if Game.cutscene and not get_tree().paused and (event.is_action_pressed("dive") or event.is_action_pressed("fire") or event.is_action_pressed("interact") or event.is_action_pressed("restart")):
		_skip = true


# --- инструменты кино ------------------------------------------------------------

## Пауза, которую можно пропустить. Считает реальное время, замедление не мешает.
func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not _skip and _alive:
		await get_tree().process_frame
		if not get_tree().paused:
			left -= Game.real_delta
	_skip = false


func _say(who: String, text: String) -> void:
	Game.subtitle.emit(who, text, Lines.hold(text) + 0.3)
	if who == "Бармен":
		barman.talk(true)
	elif stage == "talk" or stage == "end":
		player.body.rig.talking = true
	await _wait(Lines.hold(text))
	if _alive:
		barman.talk(false)
		player.body.rig.talking = false


## План: камера плавно идёт от a к b, глядя с la на lb.
func _frame(a: Vector3, b: Vector3, la: Vector3, lb: Vector3, fov: float, time: float, focus := 6.0) -> void:
	if _shot:
		_shot.kill()
	cam.current = true
	cam.fov = fov
	(cam.attributes as CameraAttributesPractical).dof_blur_far_distance = focus
	var move := func(k: float) -> void:
		cam.global_position = a.lerp(b, k)
		cam.look_at(la.lerp(lb, k))
	move.call(0.0)
	_shot = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_shot.tween_method(move, 0.0, 1.0, time)


func _cut(on: bool) -> void:
	Game.cutscene = on
	Game.set_bullet_time(false)
	player.scripted = on
	player.act_move = Vector3.ZERO
	player.act_clip = ""
	if on:
		_skip = false
	else:
		if _shot:
			_shot.kill()
		player.camera.current = true
		hud.clear_subtitle()


# --- меню и вступление --------------------------------------------------------------

func _menu() -> void:
	stage = "menu"
	Game.in_menu = true
	Game.cutscene = true
	Game.capture_mouse(false)
	player.scripted = true
	player.act_clip = "g/idle_breathe_01"
	player.global_position = Vector3(1.3, 0.05, 11.4)
	player.act_look = Vector3(-0.35, 0, -1).normalized()
	player.show_weapon(false)
	ambience.mood("menu")
	hud.fade_to(0.0, 1.8)
	menu.open(menu.main)
	while stage == "menu" and _alive:
		_frame(Vector3(-0.6, 1.25, 14.6), Vector3(0.0, 1.5, 14.9), Vector3(-0.4, 1.75, 0), Vector3(-0.1, 1.85, 0), 48, 16.0, 12.0)
		await _shot.finished
		if stage != "menu" or not _alive:
			return
		_frame(Vector3(0.0, 1.5, 14.9), Vector3(-0.6, 1.25, 14.6), Vector3(-0.1, 1.85, 0), Vector3(-0.4, 1.75, 0), 48, 16.0, 12.0)
		await _shot.finished


func _begin(point: int) -> void:
	Game.checkpoint = point
	stage = "start"
	menu.hide()
	Game.capture_mouse(true)
	if point == 0:
		Game.reset_stats()
		Game.kit = []
	elif not Game.saved_stats.is_empty():
		Game.stats = Game.saved_stats.duplicate()   # неудачная попытка в счёт не идёт
		if not Game.in_menu:
			hud.fade = 1.0
	await hud.fade_to(1.0, 0.5 if Game.in_menu else 0.01).finished
	Game.in_menu = false
	_restore()
	if point == 0:
		await _intro()
	if not _alive:
		return
	_cut(false)
	hud.fade_to(0.0, 0.8)
	match point:
		0:
			_wave_a()
		1:
			_place(Vector3(0.6, 0.05, -11.2), 0.0)
			_wave_c()
		2:
			_place(Vector3(2.2, 0.05, -24.6), 0.0)
			_open_bar()
		3:
			_place(Vector3(-0.4, 0.05, -31.3), PI)
			_ambush()


func _place(pos: Vector3, yaw: float) -> void:
	player.global_position = pos
	player.yaw = yaw
	player.pitch = -0.05


func _restore() -> void:
	player.scripted = false
	player.act_clip = ""
	player.show_weapon(true)
	_place((level.get_node("PlayerStart") as Node3D).global_position, 0.0)
	for id in Game.kit:
		player.give(id)
	if not Game.kit.is_empty():
		player.painkillers = maxi(player.painkillers, 3)


func _save(point: int) -> void:
	Game.checkpoint = point
	Game.kit = player.arsenal.map(func(d: WeaponData) -> String: return d.id)
	Game.saved_stats = Game.stats.duplicate()


func _intro() -> void:
	stage = "intro"
	_cut(true)
	ambience.mood("calm")
	player.show_weapon(false)
	player.global_position = Vector3(2.5, 0.05, 12.0)
	player.act_look = Vector3(-0.3, 0, -1).normalized()
	player.act_clip = "g/idle_breathe_01"
	var skipped := [false]
	var plan := [
		func() -> void: _frame(Vector3(-1.0, 9.0, 21.0), Vector3(-0.6, 3.2, 18.0), Vector3(0.6, 5.0, -8), Vector3(0.4, 1.8, -8), 58, 6.0, 30.0),
		func() -> void:
			player.act_clip = "g/idle_touch_face_01"
			_frame(Vector3(1.55, 1.62, 10.7), Vector3(1.75, 1.64, 10.9), Vector3(2.5, 1.58, 12.0), Vector3(2.5, 1.6, 12.0), 34, 7.0, 2.4),
		func() -> void: _frame(Vector3(-1.6, 0.5, 7.4), Vector3(-1.2, 0.55, 7.0), Vector3(-3.6, 2.6, 3.0), Vector3(-3.6, 2.9, 2.6), 46, 7.5, 9.0),
		func() -> void: _frame(Vector3(-0.6, 0.45, -16.0), Vector3(-0.8, 0.7, -19.0), Vector3(-0.8, 2.9, -26), Vector3(-0.8, 3.2, -26), 42, 6.0, 14.0),
		func() -> void:
			player.act_clip = ""
			player.act_look = Vector3(-0.2, 0, -1).normalized()
			player.act_move = Vector3(-0.25, 0, -1.2)
			player.show_weapon(true)
			_frame(Vector3(3.1, 1.75, 14.6), Vector3(2.4, 1.8, 13.4), Vector3(1.6, 1.4, 5), Vector3(0.5, 1.5, 0), 50, 5.0, 16.0),
	]
	hud.fade_to(0.0, 1.6)
	for i in plan.size():
		(plan[i] as Callable).call()
		Game.subtitle.emit("Джек", Lines.INTRO[i], Lines.hold(Lines.INTRO[i]) + 0.5)
		await _wait(Lines.hold(Lines.INTRO[i]) + 0.4)
		if not _alive:
			return
	await hud.fade_to(1.0, 0.35).finished
	player.yaw = 0.0
	player.global_position = Vector3(1.6, 0.05, 10.8)
	player.show_weapon(true)


# --- бои в переулке --------------------------------------------------------------------

func _release(wave: String, dormant := false) -> Array[Enemy]:
	var list := level.release(wave)
	for e in list:
		e.dormant = dormant
		e.alerted_now.connect(_on_alert)
		e.set_meta("wave", wave)
	return list


func _on_alert(e: Enemy) -> void:
	ambience.mood("fight")
	if _bark <= 0.0 and not Game.over:
		_bark = 6.0
		Game.subtitle.emit("Бандит", (Lines.BRUTE if e.kind == "brute" else Lines.BARKS).pick_random(), 2.4)


func _dead(list: Array[Enemy]) -> bool:
	return list.all(func(e: Variant) -> bool: return not is_instance_valid(e) or (e as Enemy).is_dead())


func _until_dead(list: Array[Enemy]) -> void:
	while _alive and not _dead(list):
		await get_tree().process_frame


func _wake(list: Array[Enemy]) -> void:
	for e: Enemy in list:
		if is_instance_valid(e) and not e.is_dead():
			e.dormant = false
			e.alert()


func _wave_a() -> void:
	stage = "a"
	ambience.mood("calm")
	Game.objective.emit("Дойти до бара «Последняя таблетка»")
	Game.message.emit("ПКМ — целиться    A/D + Пробел — нырок в замедлении    Ctrl — перекат    C — укрытие", 9.0)
	var a := _release("a")
	var b := _release("b", true)
	await _until_dead(a)
	if not _alive or Game.over:
		return
	await _quiet(Lines.AFTER_A, 1.6)
	stage = "b"
	# Дальше поднимаем вторую группу: когда герой подошёл или заждался.
	var t := 0.0
	while _alive and t < 14.0 and player.global_position.z > -0.5 and not b.any(func(e: Variant) -> bool: return is_instance_valid(e) and (e as Enemy).alerted):
		await get_tree().process_frame
		t += get_process_delta_time()
	if not _alive or Game.over:
		return
	_wake(b)
	await _until_dead(b)
	if not _alive or Game.over:
		return
	await _quiet(Lines.AFTER_B, 1.6)
	_save(1)
	_wave_c()


func _wave_c() -> void:
	stage = "c"
	var c := _release("c", true)
	while _alive and not Game.over and player.global_position.z > -13.0 and not c.any(func(e: Variant) -> bool: return is_instance_valid(e) and (e as Enemy).alerted):
		await get_tree().process_frame
	if not _alive or Game.over:
		return
	_wake(c)
	await _until_dead(c)
	if not _alive or Game.over:
		return
	await _quiet(Lines.AFTER_C, 2.0)
	_open_bar()


## Затишье: музыка падает, герой комментирует.
func _quiet(line: String, delay: float) -> void:
	ambience.mood("calm")
	await _pause(delay)
	if _alive and not Game.over:
		Game.subtitle.emit("Джек", line, Lines.hold(line))


func _pause(seconds: float) -> void:
	var left := seconds
	while left > 0.0 and _alive:
		await get_tree().process_frame
		if not get_tree().paused:
			left -= Game.real_delta


# --- бар -----------------------------------------------------------------------------------

func _open_bar() -> void:
	stage = "door"
	_save(2)
	ambience.mood("calm")
	Game.objective.emit("Войти в бар")
	var use := level.get_node("UseBarDoor") as Interactable
	use.once = true
	use.active = true
	await use.used
	if not _alive:
		return
	(level.get_node("BarDoor") as Door).open()
	stage = "bar"
	ambience.mood("bar")
	Game.objective.emit("Поговорить с барменом")
	barman.play("g/idle_neutral_01")
	var talk := level.get_node("UseBarman") as Interactable
	talk.once = true
	talk.active = true
	await talk.used
	if _alive:
		_talk()


func _talk() -> void:
	stage = "talk"
	_cut(true)
	await hud.fade_to(1.0, 0.25).finished
	(level.get_node("BarDoor") as Door).close()
	_pose_talk()
	hud.fade_to(0.0, 0.4)
	var spot := player.global_position
	var him := barman.global_position
	var clips := ["g/gestic_talk_neutral_01", "g/gestic_talk_relaxed_01", "g/gestic_shrug_01", "g/gestic_thoughtful_01"]
	for i in Lines.TALK.size():
		var l: Array = Lines.TALK[i]
		if l[0] == "Бармен":
			barman.play(clips[i / 2 % clips.size()])
			player.act_clip = "g/gestic_listen_neutral_01"
			if i == 0:
				_frame(spot + Vector3(2.6, 1.9, 2.4), spot + Vector3(1.8, 1.75, 1.9), him + Vector3(0, 1.2, 0), him + Vector3(0, 1.3, 0), 48, 5.0, 5.0)
			elif i % 4 == 2:
				_frame(him + Vector3(0.75, 1.62, 1.25), him + Vector3(0.65, 1.62, 1.15), him + Vector3(0, 1.56, 0), him + Vector3(0, 1.57, 0), 34, 6.0, 1.8)
			else:
				_frame(spot + Vector3(0.62, 1.68, 0.75), spot + Vector3(0.55, 1.66, 0.65), him + Vector3(0, 1.45, 0), him + Vector3(0.05, 1.45, 0), 36, 6.0, 3.0)
		else:
			barman.play("g/idle_neutral_01")
			player.act_clip = "g/idle_touch_face_01" if i == 7 else ("g/gestic_talk_cool" if i % 4 == 1 else "g/gestic_talk_neutral_01")
			if i % 4 == 3:
				_frame(spot + Vector3(-0.8, 1.6, -1.05), spot + Vector3(-0.7, 1.6, -0.95), spot + Vector3(0, 1.56, 0), spot + Vector3(0, 1.58, 0), 34, 6.0, 1.8)
			else:
				_frame(him + Vector3(-0.6, 1.66, -0.7), him + Vector3(-0.52, 1.64, -0.62), spot + Vector3(0, 1.45, 0), spot + Vector3(0, 1.48, 0), 36, 6.0, 3.0)
		await _say(l[0], l[1])
		if not _alive:
			return
	# Передышка у стойки: в засаду герой входит целым.
	player.health = 100.0
	player.painkillers = maxi(player.painkillers, 3)
	_save(3)
	_ambush()


func _pose_talk() -> void:
	var spot := level.get_node("TalkSpot") as Marker3D
	player.global_position = spot.global_position
	player.act_look = Vector3.FORWARD
	player.body._yaw = PI
	player.show_weapon(false)


func _ambush() -> void:
	stage = "ambush"
	var hide_ := level.get_node("BarmanHide") as Marker3D
	Game.cutscene = true
	player.show_weapon(true)
	ambience.mood("silence")
	barman.play("c/crouch_idle")
	create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP).tween_property(barman, "global_position", hide_.global_position, 0.7)
	var back := level.get_node("BackDoor") as Door
	player.scripted = true
	player.act_clip = ""
	player.act_look = Vector3(0.8, 0, -0.6).normalized()
	_frame(Vector3(1.6, 1.5, -31.2), Vector3(2.2, 1.45, -31.9), Vector3(4.8, 1.2, -36), Vector3(4.8, 1.3, -36), 50, 1.4, 12.0)
	await _pause(0.5)
	if not _alive:
		return
	Sfx.play_at("wood_hit", back.global_position + Vector3.UP, 4.0, 0.6)
	await _pause(0.6)
	if not _alive:
		return
	var d := _release("d")
	back.open(true)
	await _pause(0.45)
	if not _alive:
		return
	_place(Vector3(-0.4, 0.05, -31.2), -2.4)
	_cut(false)
	Game.objective.emit("Пережить засаду")
	Game.meter = 100.0
	# Вторая группа входит, когда первая легла, но не позже чем через 14 секунд.
	var t := 0.0
	while _alive and t < 14.0 and not _dead(d):
		await _pause(0.25)
		t += 0.25
	await _pause(1.5)
	if not _alive or Game.over:
		return
	var front := level.get_node("BarDoor") as Door
	Sfx.play_at("glass", Vector3(-1.8, 1.5, -26.2), 2.0)
	front.open(true)
	var e := _release("e")
	var all: Array[Enemy] = []
	all.append_array(d)
	all.append_array(e)
	await _until_dead(all)
	if _alive and not Game.over:
		_ending()


# --- финал ----------------------------------------------------------------------------------

func _ending() -> void:
	stage = "end"
	await _pause(2.6)
	if not _alive or Game.over:
		return
	await hud.fade_to(1.0, 0.8).finished
	_cut(true)
	Game.over = true
	ambience.mood("bar")
	barman.global_position = (level.get_node("Barman") as Marker3D).global_position
	barman.play("g/idle_nervous_01")
	_pose_talk()
	player.act_clip = "g/idle_breathe_01"
	var spot := player.global_position
	var him := barman.global_position
	hud.fade_to(0.0, 1.0)
	_frame(spot + Vector3(-3.0, 2.1, 3.2), spot + Vector3(-2.4, 1.9, 2.7), him + Vector3(0, 1.1, 0), him + Vector3(0, 1.2, 0), 50, 7.0, 7.0)
	var pill := _pill()
	for i in Lines.FINAL.size():
		var l: Array = Lines.FINAL[i]
		if i == 1:
			player.act_clip = "g/gestic_shrug_01"
			_frame(him + Vector3(-0.6, 1.66, -0.7), him + Vector3(-0.52, 1.64, -0.62), spot + Vector3(0, 1.45, 0), spot + Vector3(0, 1.48, 0), 36, 6.0, 3.0)
		elif i == 2:
			barman.play("g/gestic_talk_neutral_01")
			_frame(spot + Vector3(0.62, 1.68, 0.75), spot + Vector3(0.55, 1.66, 0.65), him + Vector3(0, 1.45, 0), him + Vector3(0, 1.45, 0), 36, 6.0, 3.0)
		elif i == 3:
			pill.show()
			Sfx.play("pill", -4.0)
			var p := pill.global_position
			_frame(p + Vector3(0.05, 0.16, 0.34), p + Vector3(0.02, 0.1, 0.24), p + Vector3(0, 0.035, 0), p + Vector3(0, 0.04, 0), 32, 5.0, 0.5)
		elif i == 4:
			_frame(him + Vector3(0.75, 1.62, 1.25), him + Vector3(0.65, 1.62, 1.15), him + Vector3(0, 1.56, 0), him + Vector3(0, 1.57, 0), 34, 6.0, 1.8)
		await _say(l[0], l[1])
		if not _alive:
			return
	await hud.fade_to(1.0, 0.7).finished
	ambience.mood("menu")
	player.global_position = Vector3(0.4, 0.05, -23.6)
	player.act_look = Vector3(-0.05, 0, 1).normalized()
	player.act_move = Vector3(-0.04, 0, 0.8)
	player.act_clip = ""
	hud.fade_to(0.0, 1.0)
	_frame(Vector3(1.2, 1.0, -15.0), Vector3(0.7, 1.35, -13.2), Vector3(0.9, 1.9, -24), Vector3(0.6, 2.2, -24), 46, 11.0, 14.0)
	for text: String in Lines.EPILOGUE:
		await _say("Джек", text.format({"n": Game.stats["kills"]}))
		if not _alive:
			return
	await hud.fade_to(0.85, 1.2).finished
	stage = "results"
	Game.in_menu = true
	Game.capture_mouse(false)
	menu.open(menu.results)


## Флакон с последней таблеткой на стойке.
func _pill() -> Node3D:
	var n := Pickup._pill_bottle()
	level.add_child(n)
	n.global_position = barman.global_position + Vector3(0.25, 1.1, 0.75)
	var l := Label3D.new()
	l.text = "ГОДЕН ДО\nМАРТ 1997"
	l.font = Style.font
	l.font_size = 48
	l.pixel_size = 0.00017
	l.modulate = Color(0.12, 0.1, 0.1)
	l.outline_size = 0
	l.position = Vector3(0, 0.036, 0.0295)
	n.add_child(l)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.55)
	light.light_energy = 0.25
	light.omni_range = 0.8
	light.position = Vector3(0.15, 0.25, 0.3)
	n.add_child(light)
	n.hide()
	return n


func _on_finished(won: bool) -> void:
	if won:
		return
	ambience.mood("silence")
	await _pause(2.6)
	if not _alive:
		return
	Game.in_menu = true
	Game.capture_mouse(false)
	menu.open(menu.death)
