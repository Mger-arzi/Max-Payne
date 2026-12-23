extends CanvasLayer
## Интерфейс: шкалы, прицел, сообщения и цветовой эффект замедления.

const SHADER := "
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float slow = 0.0;
uniform float hurt = 0.0;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	// В замедлении мир теряет цвет, но кровь остаётся красной.
	float red = smoothstep(0.6, 0.8, (c.r - max(c.g, c.b)) / (c.r + 0.02));
	c = mix(c, vec3(g) * vec3(1.12, 1.0, 0.8), slow * 0.7 * (1.0 - red));
	float v = smoothstep(0.35, 0.85, distance(SCREEN_UV, vec2(0.5)));
	c *= 1.0 - v * (0.4 + 0.35 * slow);
	c = mix(c, vec3(0.45, 0.0, 0.0), clamp(hurt * (0.06 + v * 0.8), 0.0, 0.7));
	COLOR = vec4(c, 1.0);
}"

class Crosshair extends Control:
	var hit := 0.0
	func _draw() -> void:
		var c := size * 0.5
		var color := Color(1, 1, 1, 0.85)
		draw_circle(c, 1.6, color)
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * 7.0, c + d * 13.0, color, 1.5)
		if hit > 0.0:
			for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(c + d * 6.0, c + d * 12.0, Color(1, 0.25, 0.2, hit), 2.5)

var player: CharacterBody3D
var _material := ShaderMaterial.new()
var _cross := Crosshair.new()
var _health: ProgressBar
var _slow: ProgressBar
var _ammo := Label.new()
var _info := Label.new()
var _message := Label.new()
var _pause := Label.new()
var _message_time := 0.0
var _hurt := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	var screen := ColorRect.new()
	screen.material = _material
	_full(screen)
	_full(_cross)

	_health = _bar(Color(0.72, 0.12, 0.1), -58)
	_slow = _bar(Color(0.85, 0.72, 0.4), -34)
	_label(_info, 17, Control.PRESET_BOTTOM_LEFT, Vector2(24, -92))
	_label(_ammo, 30, Control.PRESET_BOTTOM_RIGHT, Vector2(-190, -66))
	_ammo.custom_minimum_size.x = 166
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for l: Label in [_message, _pause]:
		_label(l, 24, Control.PRESET_FULL_RECT, Vector2.ZERO)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.offset_top = 90
	_pause.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pause.text = "ПАУЗА\n\nЩелчок мышью — продолжить\nQ — выйти из игры"

	Game.message.connect(show_message)
	Game.finished.connect(_on_finished)
	player.hurt.connect(func() -> void: _hurt = 1.0)
	player.hit_confirmed.connect(func() -> void: _cross.hit = 1.0)


func _full(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _label(l: Label, font_size: int, preset: Control.LayoutPreset, pos: Vector2) -> void:
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	l.set_anchors_preset(preset)
	l.offset_left = pos.x
	l.offset_top = pos.y


func _bar(color: Color, y: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	b.add_theme_stylebox_override("background", back)
	b.add_theme_stylebox_override("fill", fill)
	add_child(b)
	b.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	b.offset_left = 24
	b.offset_right = 264
	b.offset_top = y
	b.offset_bottom = y + 16
	return b


func show_message(text: String, seconds: float) -> void:
	_message.text = text
	_message_time = seconds


func _on_finished(won: bool) -> void:
	if won:
		show_message("Тишина. Только гильзы ещё катились по бетону.\n\nEnter — сыграть снова", 9999.0)
	else:
		show_message("Город забрал ещё одного.\n\nEnter — начать заново", 9999.0)


func _process(_delta: float) -> void:
	var real: float = Game.real_delta
	_pause.visible = get_tree().paused
	_hurt = move_toward(_hurt, 0.0, real * 1.8)
	_cross.hit = move_toward(_cross.hit, 0.0, real * 4.0)
	_cross.visible = not player.dead
	_cross.queue_redraw()
	_material.set_shader_parameter("slow", 1.0 - Game.time_ratio())
	_material.set_shader_parameter("hurt", _hurt + (0.6 if player.dead else 0.0))
	_health.value = player.health
	_slow.value = Game.meter
	_ammo.text = "перезарядка" if player.reloading > 0.0 else "%d / %d" % [player.ammo, player.MAG]
	_ammo.add_theme_font_size_override("font_size", 20 if player.reloading > 0.0 else 30)
	_info.text = "Обезболивающее: %d     Врагов: %d" % [player.painkillers, maxi(Game.enemies_left, 0)]
	_message_time -= real
	_message.modulate.a = clampf(_message_time, 0.0, 1.0)
