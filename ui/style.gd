class_name Style
## Единый вид интерфейса: шрифты, цвета, кнопки.

const RED := Color(0.86, 0.13, 0.16)
const PAPER := Color(0.93, 0.9, 0.84)
const DIM := Color(0.93, 0.9, 0.84, 0.55)
const NIGHT := Color(0.015, 0.02, 0.035)

static var font: FontFile = load("res://assets/fonts/Oswald.ttf")
static var script_font: FontFile = load("res://assets/fonts/Pacifico.ttf")


static func label(text: String, size: int, color := PAPER, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", f if f else font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 6)
	return l


static func full(c: Control, parent: Node) -> Control:
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


## Пункт меню: без рамки, при наведении краснеет и сдвигается.
static func item(text: String, size := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", PAPER)
	for s in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(s, Color(1.0, 0.3, 0.3))
	var plain := StyleBoxFlat.new()
	plain.bg_color = Color(0, 0, 0, 0)
	plain.content_margin_left = 4
	plain.content_margin_right = 18
	plain.content_margin_top = 2
	plain.content_margin_bottom = 2
	var hot := plain.duplicate() as StyleBoxFlat
	hot.border_color = RED
	hot.border_width_left = 4
	hot.content_margin_left = 18
	hot.bg_color = Color(0.86, 0.13, 0.16, 0.1)
	b.add_theme_stylebox_override("normal", plain)
	b.add_theme_stylebox_override("disabled", plain)
	b.add_theme_stylebox_override("focus", hot)
	b.add_theme_stylebox_override("hover", hot)
	b.add_theme_stylebox_override("pressed", hot)
	b.mouse_entered.connect(func() -> void:
		Sfx.play("ui_move", -14.0)
		b.grab_focus())
	b.pressed.connect(func() -> void: Sfx.play("ui_click", -8.0))
	return b
