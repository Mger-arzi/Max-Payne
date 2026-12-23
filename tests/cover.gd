extends Node3D
## Обложка страницы игры. godot --path . res://tests/cover.tscn -- <папка> [имя варианта]
# имя: [где герой, куда смотрит, клип, секунда клипа, камера, точка взгляда, угол, размер кадра, размер заголовка]
const SETS := {
	"a": [Vector3(0.28, 0.05, -18.45), Vector3(-0.25, 0, 1), "g/idle_touch_face_01", 1.5, Vector3(-0.35, 1.4, -17.0), Vector3(-0.3, 1.72, -20), 54.0, Vector2i(1260, 1000), 250],
	"b": [Vector3(0.28, 0.05, -18.45), Vector3(-0.25, 0, 1), "g/idle_touch_face_01", 1.9, Vector3(-0.35, 1.4, -17.0), Vector3(-0.3, 1.72, -20), 54.0, Vector2i(1260, 1000), 250],
	"c": [Vector3(0.28, 0.05, -18.45), Vector3(-0.25, 0, 1), "g/idle_touch_face_01", 2.3, Vector3(-0.35, 1.4, -17.0), Vector3(-0.3, 1.72, -20), 54.0, Vector2i(1260, 1000), 250],
	"d": [Vector3(0.28, 0.05, -18.45), Vector3(-0.25, 0, 1), "g/idle_touch_face_01", 3.6, Vector3(-0.35, 1.4, -17.0), Vector3(-0.3, 1.72, -20), 54.0, Vector2i(1260, 1000), 250],
	"banner": [Vector3(1.0, 0.05, -18.3), Vector3(-0.45, 0, 1), "g/idle_touch_face_01", 1.9, Vector3(-0.35, 1.45, -16.2), Vector3(-0.35, 1.62, -20), 36.0, Vector2i(1920, 720), 210],
}


func _ready() -> void:
	Game.test_mode = true
	var a := OS.get_cmdline_user_args()
	Gfx.values = Gfx.PRESETS[3].duplicate()
	get_window().borderless = true
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var level: Level = load("res://world/level.tscn").instantiate()
	level.story = false
	add_child(level)
	var hero := level.player
	hero.scripted = true
	var cam := Camera3D.new()
	add_child(cam)
	cam.cull_mask = Level.CAMERA_MASK
	cam.current = true
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = true
	attr.dof_blur_far_distance = 4.5
	attr.dof_blur_far_transition = 7.0
	attr.dof_blur_amount = 0.035
	cam.attributes = attr
	# Рисующий свет для портрета: тёплый спереди, красный контур от вывески.
	var key := OmniLight3D.new()
	key.light_color = Color(1.0, 0.78, 0.58)
	key.light_energy = 2.4
	key.omni_range = 5.0
	add_child(key)
	var rim := OmniLight3D.new()
	rim.light_color = Color(1.0, 0.2, 0.32)
	rim.light_energy = 5.0
	rim.omni_range = 4.0
	rim.shadow_enabled = true      # иначе красный свет проходит сквозь лицо
	add_child(rim)
	for n: String in (a.slice(1) if a.size() > 1 else PackedStringArray(SETS.keys())):
		var v: Array = SETS[n]
		get_window().size = v[7]
		hero.global_position = v[0]
		hero.act_look = (v[1] as Vector3).normalized()
		hero.act_clip = ""
		await get_tree().create_timer(0.3).timeout
		hero.act_clip = v[2]        # каждый раз с начала жеста
		hero.show_weapon(v[2] == "")
		key.position = v[0] + Vector3(-1.0, 2.0, 1.3)
		rim.position = v[0] + Vector3(0.9, 2.1, -1.0)
		cam.fov = v[6]
		cam.position = v[4]
		cam.look_at(v[5])
		await get_tree().create_timer(v[3]).timeout
		var ui := _title(v[8], n == "banner")
		for i in 6:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/cover_%s.png" % [a[0], n])
		ui.queue_free()
	get_tree().quit()


func _title(size: int, wide: bool) -> CanvasLayer:
	var c := CanvasLayer.new()
	add_child(c)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(Style.NIGHT, 0.0), Color(Style.NIGHT, 0.55), Color(Style.NIGHT, 0.95)])
	g.offsets = PackedFloat32Array([0.45, 0.68, 1.0])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.texture = t
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	Style.full(shade, c)
	# Свечение букв: несколько слоёв обводки от широкой прозрачной к узкой плотной.
	var l: Label
	for glow: Array in [[90, 0.07], [66, 0.1], [44, 0.14], [26, 0.2], [12, 0.55]]:
		l = Style.label("МИГРЕНЬ", size)
		l.add_theme_color_override("font_shadow_color", Color(0.95, 0.06, 0.13, glow[1]))
		l.add_theme_constant_override("shadow_outline_size", glow[0])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if wide else HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(l)
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		l.offset_left = 90 if wide else 0
		l.offset_top = -int(size * 1.72)
		l.offset_bottom = -92
		if wide:
			l.offset_top -= 18
			l.offset_bottom -= 18
	var s := Style.label("нуар с побочными эффектами", 62, Color(1.0, 0.42, 0.46), Style.script_font)
	s.horizontal_alignment = l.horizontal_alignment
	c.add_child(s)
	s.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	s.offset_left = 100 if wide else 0
	s.offset_top = -138
	s.offset_bottom = -34
	return c
