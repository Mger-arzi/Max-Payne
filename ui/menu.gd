class_name Menu
extends CanvasLayer
## Все меню игры: главное, пауза, настройки, управление, титры, смерть, итоги.

signal play
signal retry
signal to_menu

const HELP := [["WASD", "движение"], ["Мышь", "прицел"], ["ЛКМ / ПКМ", "огонь / прицелиться"], ["Пробел", "прыжок; вбок — нырок в замедлении"],
	["Shift", "замедлить время"], ["Ctrl", "перекат"], ["C", "присесть за укрытие"], ["1 2 3, колесо", "оружие"], ["R", "перезарядка"], ["Q", "обезболивающее"], ["E", "взаимодействие"], ["Esc", "пауза"]]

var _shade := TextureRect.new()
var _box := VBoxContainer.new()
var _stack: Array[Callable] = []
var _current: Callable
var _in_game := false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(Style.NIGHT, 0.93), Color(Style.NIGHT, 0.72), Color(Style.NIGHT, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.75])
	var t := GradientTexture2D.new()
	t.gradient = g
	_shade.texture = t
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	Style.full(_shade, self)
	add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_box.offset_left = 72
	_box.offset_right = 760
	_box.offset_top = 48
	_box.offset_bottom = -40
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", 6)
	Game.paused_changed.connect(func(on: bool) -> void:
		if on:
			open(pause)
		elif visible:
			hide())
	hide()


func open(screen: Callable) -> void:
	_stack.clear()
	_go(screen)


func _go(screen: Callable) -> void:
	_box.add_theme_constant_override("separation", 0 if screen.get_method() == "settings" else 6)
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_current = screen
	show()
	screen.call()
	for c in _box.find_children("*", "Button", true, false):
		(c as Button).grab_focus()
		break


func _next(screen: Callable) -> void:
	_stack.append(_current)
	_go(screen)


func _back() -> void:
	Gfx.save()
	if not _stack.is_empty():
		_go(_stack.pop_back())


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause") and not _stack.is_empty():
		get_viewport().set_input_as_handled()
		_back()


func _button(text: String, action: Callable, size := 30) -> Button:
	var b := Style.item(text, size)
	b.name = text.validate_node_name()
	b.pressed.connect(action)
	_box.add_child(b)
	return b


func _gap(h: int) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = h
	_box.add_child(c)


func _title(text: String, note := "") -> void:
	_box.add_child(Style.label(text, 46))
	if note != "":
		_box.add_child(Style.label(note, 18, Style.DIM))
	_gap(14)


# --- экраны ------------------------------------------------------------------------

func main() -> void:
	_in_game = false
	var logo := Style.label("МИГРЕНЬ", 112)
	logo.add_theme_color_override("font_shadow_color", Color(0.86, 0.1, 0.16, 0.55))
	logo.add_theme_constant_override("shadow_outline_size", 26)
	_box.add_child(logo)
	var tag := Style.label("нуар с побочными эффектами", 26, Color(1.0, 0.36, 0.42), Style.script_font)
	_box.add_child(tag)
	_gap(38)
	_button("Начать", func() -> void:
		hide()
		play.emit())
	_button("Настройки", _next.bind(settings))
	_button("Управление", _next.bind(help))
	_button("Титры", _next.bind(credits))
	_button("Выйти", func() -> void: get_tree().quit())


func pause() -> void:
	_in_game = true
	_title("Пауза", "Дождь подождёт.")
	_button("Продолжить", func() -> void: Game.set_paused(false))
	_button("С последней точки", func() -> void:
		Game.set_paused(false)
		retry.emit())
	_button("Настройки", _next.bind(settings))
	_button("Управление", _next.bind(help))
	_button("В главное меню", func() -> void:
		get_tree().paused = false
		to_menu.emit())


func death() -> void:
	_title("Боль прошла", ["Вместе со всем остальным.", "Не так он представлял себе покой.", "Врачи предупреждали: свинец не лечит."].pick_random())
	_button("Ещё раз", func() -> void: retry.emit())
	_button("Настройки", _next.bind(settings))
	_button("В главное меню", func() -> void: to_menu.emit())


func results() -> void:
	_title("Конец", "Голова болит. Но уже привычно.")
	var s: Dictionary = Game.stats
	var sec := int(s.get("time", 0.0))
	for r in [["Время", "%d:%02d" % [sec / 60, sec % 60]], ["Врагов", str(s["kills"])], ["Из них в голову", str(s["heads"])],
		["Точность", "%d%%" % int(100.0 * s["hits"] / maxf(s["shots"], 1.0))], ["В замедлении", "%d с" % int(s["slow"])], ["Таблеток найдено", "1, просрочена"]]:
		_row(r[0], Style.label(r[1], 24))
	_gap(18)
	_button("Сыграть ещё раз", func() -> void:
		Game.checkpoint = 0
		retry.emit())
	_button("Титры", _next.bind(credits))
	_button("В главное меню", func() -> void: to_menu.emit())


func help() -> void:
	_title("Управление")
	for h: Array in HELP:
		_row(h[0], Style.label(h[1], 21, Style.PAPER))
	_gap(14)
	_button("Назад", _back)


func credits() -> void:
	_title("Титры", "Полный список файлов и лицензий — в файле CREDITS рядом с игрой")
	for r in [["Персонажи и жесты", "Microsoft Rocketbox, MIT"], ["Боевые анимации", "Mesh2Motion и Quaternius, CC0"], ["Здания, предметы, материалы", "Poly Haven, CC0"],
		["Звуки", "авторы OpenGameArt, CC0"], ["Музыка", "GrimFrenzy «Coffee Black», CC-BY 3.0"], ["", "Alexandr Zhelanov «Noire Crime Time», CC-BY 3.0"], ["Шрифты", "Oswald, Pacifico, OFL"], ["Движок", "Godot, MIT"]]:
		_row(r[0], Style.label(r[1], 20))
	_gap(14)
	_button("Назад", _back)


func _row(title: String, value: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Style.label(title, 18 if _current.get_method() == "settings" else 21, Style.DIM)
	l.custom_minimum_size.x = 270
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	h.add_child(value)
	_box.add_child(h)
	return h


# --- настройки -------------------------------------------------------------------------

func settings() -> void:
	_title("Настройки")
	_choice("Графика", Gfx.NAMES.slice(0, 5 if Gfx.preset == 4 else 4), Gfx.preset, func(i: int) -> void:
		if i < 4:
			Gfx.use_preset(i))
	_choice("Чёткость 3D", ["50%", "67%", "85%", "100%"], [0.5, 0.67, 0.85, 1.0].find(Gfx.values["scale"]), func(i: int) -> void: Gfx.set_value("scale", [0.5, 0.67, 0.85, 1.0][i]))
	_choice("Лампы с тенями", ["1", "2", "4", "8"], [1, 2, 4, 8].find(Gfx.values["shadows"]), func(i: int) -> void: Gfx.set_value("shadows", [1, 2, 4, 8][i]))
	_choice("Туман", ["нет", "лёгкий", "полный"], Gfx.values["fog"], func(i: int) -> void: Gfx.set_value("fog", i))
	_choice("Затенение углов (SSAO)", ["нет", "да"], int(Gfx.values["ssao"]), func(i: int) -> void: Gfx.set_value("ssao", i == 1))
	_choice("Отражения экрана (SSR)", ["нет", "да"], int(Gfx.values["ssr"]), func(i: int) -> void: Gfx.set_value("ssr", i == 1))
	_choice("Непрямой свет (SSIL)", ["нет", "да"], int(Gfx.values["ssil"]), func(i: int) -> void: Gfx.set_value("ssil", i == 1))
	_choice("Сглаживание", ["FXAA", "MSAA 2×", "MSAA 4×"], Gfx.values["msaa"], func(i: int) -> void: Gfx.set_value("msaa", i))
	_choice("Дождь", ["30%", "60%", "100%"], [0.3, 0.6, 1.0].find(Gfx.values["rain"]), func(i: int) -> void: Gfx.set_value("rain", [0.3, 0.6, 1.0][i]))
	_choice("Кадров не больше", ["30", "60", "120", "без предела"], [30, 60, 120, 0].find(Gfx.other["fps"]), func(i: int) -> void: Gfx.set_value("fps", [30, 60, 120, 0][i]))
	_choice("Полный экран", ["нет", "да"], int(Gfx.other["fullscreen"]), func(i: int) -> void: Gfx.set_value("fullscreen", i == 1))
	_choice("Субтитры", ["нет", "да"], int(Gfx.other["subtitles"]), func(i: int) -> void: Gfx.set_value("subtitles", i == 1))
	_slider("Громкость", "master", 0.0, 1.0)
	_slider("Музыка", "music", 0.0, 1.0)
	_slider("Мышь", "mouse", 0.3, 2.5)
	_gap(4)
	_button("Назад", _back, 26)


## Строка «название — значение»: щелчок или стрелки листают варианты.
func _choice(title: String, options: Array, index: int, changed: Callable) -> void:
	var b := Style.item("", 18)
	b.name = title.validate_node_name()
	b.custom_minimum_size.x = 190
	var state := {"i": index}
	var paint := func() -> void: b.text = "‹  %s  ›" % (options[state["i"]] if state["i"] >= 0 and state["i"] < options.size() else "своё")
	var step := func(by: int) -> void:
		state["i"] = posmod(state["i"] + by, options.size())
		changed.call(state["i"])
		Gfx.save()
		_go.call_deferred(settings)
		_focus.call_deferred(b.name)
	b.pressed.connect(step.bind(1))
	b.gui_input.connect(func(e: InputEvent) -> void:
		if e.is_action_pressed("ui_left") or e.is_action_pressed("ui_right"):
			b.accept_event()
			step.call(-1 if e.is_action_pressed("ui_left") else 1))
	paint.call()
	_row(title, b).add_theme_constant_override("separation", 0)


func _focus(button: String) -> void:
	var b := _box.find_child(button, true, false) as Button
	if b:
		b.grab_focus()


func _slider(title: String, key: String, from: float, to: float) -> void:
	var s := HSlider.new()
	s.name = key
	s.min_value = from
	s.max_value = to
	s.step = 0.05
	s.value = Gfx.other[key]
	s.custom_minimum_size = Vector2(240, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.18)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Style.RED
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.value_changed.connect(func(v: float) -> void: Gfx.set_value(key, v))
	s.drag_ended.connect(func(_c: bool) -> void: Gfx.save())
	_row(title, s)
