extends Node
## Нажимает каждый пункт каждого меню и проверяет, что он что-то меняет.
## godot --headless --path . res://tests/menus.tscn
var main: Node
var bad := 0
var count := 0
var shots := ""               # папка снимков, если передана


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.test_mode = true
	var a := OS.get_cmdline_user_args()
	if not a.is_empty():
		shots = a[0]
		get_window().size = Vector2i(1280, 720)
	main = load("res://ui/main.tscn").instantiate()
	add_child(main)
	await _until(func() -> bool: return main.level != null and main.level.director != null and _menu().visible)
	await _run()
	print("RESULT: %s, проверок %d, ошибок %d" % ["OK" if bad == 0 else "FAILED", count, bad])
	get_tree().quit(bad)


func _until(ready: Callable, seconds := 25.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if ready.call():
			return true
		await get_tree().process_frame
	return false


func _menu() -> Menu:
	return main.level.director.menu


func check(what: String, ok: bool) -> void:
	count += 1
	if not ok:
		bad += 1
	print("%s  %s" % ["ok  " if ok else "FAIL", what])


func buttons() -> Array[String]:
	var list: Array[String] = []
	for b in _menu().find_children("*", "Button", true, false):
		list.append(str(b.name))
	return list


func snap(title: String) -> void:
	if shots != "":
		for i in 12:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/ui_%s.png" % [shots, title])


## Ни одна кнопка не должна уходить за край экрана.
func fits(page: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var view := get_viewport().get_visible_rect()
	for c: Control in _menu().find_children("*", "Button", true, false) + _menu().find_children("*", "HSlider", true, false):
		if not view.encloses(c.get_global_rect()):
			check("%s: «%s» помещается, рамка %s" % [page, c.name, c.get_global_rect()], false)
			return
	check(page + ": всё помещается на экран", true)


func press(b: String) -> void:
	var node := _menu().find_child(b, true, false) as Button
	if node == null:
		check("есть кнопка " + b, false)
		return
	node.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame


func _run() -> void:
	check("главное меню: 5 пунктов " + str(buttons()), buttons().size() == 5)
	for page in ["Настройки", "Управление", "Титры"]:
		var before := buttons()
		await press(page)
		check(page + " открывается", buttons() != before and buttons().has("Назад"))
		await fits(page)
		await snap(page)
		if page == "Настройки":
			await _settings()
		await press("Назад")
		check(page + " → назад", buttons() == before)
	# Начать игру, пропустить вступление.
	await press("Начать")
	check("Начать: меню закрылось", not _menu().visible)
	await _until(func() -> bool: return main.level.director.stage == "intro")
	check("вступление началось", main.level.director.stage == "intro")
	var skipping := func() -> bool:
		main.level.director._skip = true
		return main.level.director.stage == "a"
	check("вступление пропускается", await _until(skipping))
	# Пауза.
	Game.set_paused(true)
	await get_tree().process_frame
	check("пауза: игра стоит, меню видно", get_tree().paused and _menu().visible and buttons().size() == 5)
	await fits("Пауза")
	await snap("Пауза")
	await press("Настройки")
	check("настройки из паузы", buttons().has("Назад"))
	await press("Назад")
	await press("Продолжить")
	check("Продолжить", not get_tree().paused and not _menu().visible)
	Game.set_paused(true)
	await get_tree().process_frame
	var old: int = main.level.get_instance_id()
	await press("С последней точки")
	check("С последней точки: уровень перезапущен", await _until(func() -> bool: return main.level != null and main.level.get_instance_id() != old and main.level.director != null and main.level.director.stage in ["intro", "a"]))
	# Смерть.
	await _until(skipping)
	main.level.player.take_hit(9999.0, main.level.player.global_position, Vector3.FORWARD)
	check("смерть открывает меню", await _until(func() -> bool: return _menu().visible and buttons().has("Ещё раз")))
	old = main.level.get_instance_id()
	await press("Ещё раз")
	check("Ещё раз", await _until(func() -> bool: return main.level != null and main.level.get_instance_id() != old and main.level.director != null and main.level.director.stage in ["intro", "a"]))
	await _until(skipping)
	Game.set_paused(true)
	await get_tree().process_frame
	old = main.level.get_instance_id()
	await press("В главное меню")
	check("В главное меню", await _until(func() -> bool: return main.level != null and main.level.get_instance_id() != old and main.level.director != null and main.level.director.stage == "menu" and _menu().visible))
	# Экран итогов.
	_menu().open(_menu().results)
	await get_tree().process_frame
	await fits("Итоги")
	check("итоги: 3 кнопки " + str(buttons()), buttons().size() == 3)
	await press("Титры")
	check("титры из итогов", buttons() == ["Назад"])
	await press("Назад")
	old = main.level.get_instance_id()
	await press("Сыграть ещё раз")
	check("Сыграть ещё раз", await _until(func() -> bool: return main.level != null and main.level.get_instance_id() != old and main.level.director != null and main.level.director.stage == "intro"))


func _settings() -> void:
	var state := func() -> String: return str(Gfx.values) + str(Gfx.other) + str(Gfx.preset)
	for b in buttons():
		if b == "Назад":
			continue
		var before: String = state.call()
		var text := (_menu().find_child(b, true, false) as Button).text
		await press(b)
		var now := (_menu().find_child(b, true, false) as Button).text
		check("настройка «%s»: %s → %s" % [b, text.strip_edges(), now.strip_edges()], state.call() != before and text != now)
	for s in _menu().find_children("*", "HSlider", true, false):
		var before: String = state.call()
		(s as HSlider).value = (s as HSlider).min_value + 0.1
		check("ползунок " + s.name, state.call() != before)
