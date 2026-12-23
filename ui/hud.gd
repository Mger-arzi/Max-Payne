class_name Hud
extends CanvasLayer
## Интерфейс в бою: капсулы здоровья и времени, патроны, прицел, субтитры, полосы кино.

const SHADER := "
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float slow = 0.0;
uniform float hurt = 0.0;
uniform float fade = 0.0;
uniform float real_time = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 d = SCREEN_UV - 0.5;
	float shift = (0.0012 + slow * 0.004) * dot(d, d) * 4.0;
	vec3 c = vec3(texture(screen, SCREEN_UV - d * shift).r, texture(screen, SCREEN_UV).g, texture(screen, SCREEN_UV + d * shift).b);
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	// В замедлении мир теряет цвет, но кровь и неон остаются.
	float red = smoothstep(0.45, 0.75, (c.r - max(c.g, c.b)) / (c.r + 0.02));
	c = mix(c, vec3(g) * vec3(1.14, 1.02, 0.82), slow * 0.62 * (1.0 - red));
	float v = smoothstep(0.35, 0.9, length(d));
	c *= 1.0 - v * (0.45 + 0.35 * slow);
	c = mix(c, vec3(0.4, 0.0, 0.0), clamp(hurt * (0.05 + v * 0.85), 0.0, 0.75));
	c += (hash(SCREEN_UV * 900.0 + fract(real_time) * 50.0) - 0.5) * 0.035;
	COLOR = vec4(c * (1.0 - fade), 1.0);
}"

class Crosshair extends Control:
	var hit := 0.0
	var head := false
	var gap := 7.0
	func _draw() -> void:
		var c := size * 0.5
		var color := Color(1, 1, 1, 0.85)
		draw_circle(c, 1.5, color, true, -1.0, true)
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * gap, c + d * (gap + 6.0), color, 1.5, true)
		if hit > 0.0:
			var k := 15.0 if head else 11.0
			for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(c + d * 6.0, c + d * k, Color(1, 0.2, 0.18, hit), 3.0 if head else 2.0, true)

## Две стеклянные капсулы: красная — здоровье, голубая — запас замедления.
class Capsules extends Control:
	var health := 1.0
	var slow := 1.0
	var beat := 0.0
	func _pill(at: Vector2, w: float, h: float, k: float, color: Color) -> void:
		var r := w * 0.5
		_shape(at, w, h, 0.0, 1.0, Color(0.02, 0.02, 0.03, 0.62))
		if k > 0.0:
			_shape(at + Vector2(3, 3), w - 6, h - 6, 0.0, k, color)
		draw_line(at + Vector2(2, h * 0.5), at + Vector2(w - 2, h * 0.5), Color(1, 1, 1, 0.35), 1.0)
		draw_arc(at + Vector2(r, r), r, PI, TAU, 16, Color(1, 1, 1, 0.55), 1.5, true)
		draw_arc(at + Vector2(r, h - r), r, 0, PI, 16, Color(1, 1, 1, 0.55), 1.5, true)
		draw_line(at + Vector2(0, r), at + Vector2(0, h - r), Color(1, 1, 1, 0.55), 1.5, true)
		draw_line(at + Vector2(w, r), at + Vector2(w, h - r), Color(1, 1, 1, 0.55), 1.5, true)
		draw_line(at + Vector2(w * 0.28, r), at + Vector2(w * 0.28, h - r), Color(1, 1, 1, 0.22), 2.0, true)
	## Капсула, залитая снизу до доли k.
	func _shape(at: Vector2, w: float, h: float, _a: float, k: float, color: Color) -> void:
		var r := w * 0.5
		var top := h * (1.0 - k)
		var pts := PackedVector2Array()
		var left := PackedVector2Array()
		for i in 25:
			var y := lerpf(top, h, i / 24.0)
			var x := r
			if y < r:
				x = sqrt(maxf(r * r - (r - y) * (r - y), 0.0))
			elif y > h - r:
				x = sqrt(maxf(r * r - (y - h + r) * (y - h + r), 0.0))
			x = maxf(x, 0.05)
			pts.append(at + Vector2(r + x, y + i * 0.001))
			left.append(at + Vector2(r - x, y + i * 0.001))
		left.reverse()
		pts.append_array(left)
		if h * k > 1.0:
			draw_colored_polygon(pts, color)
	func _draw() -> void:
		var low := clampf(1.0 - health * 2.2, 0.0, 1.0)
		var c := Color(0.86, 0.13, 0.16).lerp(Color(1.0, 0.35, 0.25), low * (0.5 + 0.5 * sin(beat * 9.0)))
		_pill(Vector2(0, 0), 34, 112, health, c)
		_pill(Vector2(44, 30), 22, 82, slow, Color(0.45, 0.8, 1.0))

## Красные дуги: откуда стреляли.
class Hurt extends Control:
	var hits: Array = []
	func _draw() -> void:
		for h in hits:
			draw_arc(size * 0.5, 120.0, h[0] - PI / 2 - 0.28, h[0] - PI / 2 + 0.28, 14, Color(0.95, 0.12, 0.1, h[1] * 0.85), 7.0, true)

var player: Player
var fade := 1.0
var _material := ShaderMaterial.new()
var _cross := Crosshair.new()
var _pills := Capsules.new()
var _hits := Hurt.new()
var _play := Control.new()
var _bars := [ColorRect.new(), ColorRect.new()]
var _ammo := Style.label("", 44)
var _weapon := Style.label("", 17, Style.DIM)
var _heals := Style.label("", 22)
var _goal := Style.label("", 20)
var _prompt := Style.label("", 22)
var _message := Style.label("", 24)
var _sub := RichTextLabel.new()
var _skip := Style.label("Пробел — дальше", 17, Style.DIM)
var _message_time := 0.0
var _sub_time := 0.0
var _goal_time := 0.0
var _hurt := 0.0
var _cine := 0.0
var _clock := 0.0


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	var screen := ColorRect.new()
	screen.material = _material
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Style.full(screen, self)
	Style.full(_play, self)
	for c: Control in [_play, _cross, _hits]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Style.full(_cross, _play)
	Style.full(_hits, _play)
	_pills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corner(_pills, Vector2(36, -148), Vector2(80, 112), Control.PRESET_BOTTOM_LEFT)
	_corner(_heals, Vector2(116, -72), Vector2(200, 34), Control.PRESET_BOTTOM_LEFT)
	_corner(_ammo, Vector2(-256, -112), Vector2(220, 60), Control.PRESET_BOTTOM_RIGHT)
	_corner(_weapon, Vector2(-256, -56), Vector2(220, 26), Control.PRESET_BOTTOM_RIGHT)
	_corner(_goal, Vector2(36, 32), Vector2(520, 30), Control.PRESET_TOP_LEFT)
	_corner(_prompt, Vector2(-200, 90), Vector2(400, 34), Control.PRESET_CENTER)
	_corner(_message, Vector2(-400, 120), Vector2(800, 60), Control.PRESET_CENTER_TOP)
	for l: Label in [_ammo, _weapon]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for l: Label in [_prompt, _message]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 2:
		var b: ColorRect = _bars[i]
		b.color = Color.BLACK
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(b)
	_sub.bbcode_enabled = true
	_sub.scroll_active = false
	_sub.fit_content = true
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.add_theme_font_override("normal_font", Style.font)
	_sub.add_theme_font_size_override("normal_font_size", 25)
	_sub.add_theme_color_override("default_color", Style.PAPER)
	_sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_sub.add_theme_constant_override("shadow_outline_size", 9)
	_sub.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_sub)
	add_child(_skip)
	_sub.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_sub.offset_left = 170
	_sub.offset_right = -170
	_sub.offset_top = -118
	_sub.offset_bottom = -30

	Game.message.connect(show_message)
	Game.subtitle.connect(show_subtitle)
	Game.objective.connect(func(t: String) -> void:
		_goal.text = t
		_goal_time = 7.0)
	player.hurt.connect(_on_hurt)
	player.hit_confirmed.connect(func(head: bool) -> void:
		_cross.hit = 1.0
		_cross.head = head)


func _corner(c: Control, pos: Vector2, box: Vector2, preset: Control.LayoutPreset) -> void:
	_play.add_child(c)
	c.set_anchors_preset(preset)
	c.offset_left = pos.x
	c.offset_top = pos.y
	c.offset_right = pos.x + box.x
	c.offset_bottom = pos.y + box.y


func show_message(text: String, seconds: float) -> void:
	_message.text = text
	_message_time = seconds


func show_subtitle(who: String, text: String, seconds: float) -> void:
	if not Gfx.other["subtitles"]:
		return
	var color: String = {"Джек": "e8dcc0", "Бармен": "8fd0ff"}.get(who, "ff8a7a")
	_sub.text = "[center][color=#%s]%s:[/color] %s[/center]" % [color, who, text]
	_sub_time = seconds


func clear_subtitle() -> void:
	_sub_time = 0.0


func _on_hurt(from: Vector3) -> void:
	_hurt = 1.0
	var cam := player.camera.global_basis
	_hits.hits.append([atan2(from.dot(cam.x), from.dot(-cam.z)), 1.0])


## Затемнение и выход из него.
func fade_to(value: float, time: float) -> Tween:
	var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	t.tween_property(self, "fade", value, time)
	return t


func _process(_delta: float) -> void:
	var real: float = Game.real_delta
	_clock += real
	_hurt = move_toward(_hurt, 0.0, real * 1.6)
	_cross.hit = move_toward(_cross.hit, 0.0, real * 4.0)
	_cross.gap = lerpf(_cross.gap, 4.0 if player.aiming else 8.0 + player.velocity.length() * 0.8, 1.0 - exp(-real * 12.0))
	_play.visible = not Game.cutscene and not Game.in_menu and not get_tree().paused
	_cross.visible = not player.dead and player.state != Player.State.ROLL
	_cross.queue_redraw()
	for h in _hits.hits:
		h[1] -= real * 0.9
	_hits.hits = _hits.hits.filter(func(h: Array) -> bool: return h[1] > 0.0)
	_hits.queue_redraw()
	_material.set_shader_parameter("slow", 1.0 - Game.time_ratio())
	_material.set_shader_parameter("hurt", _hurt + (0.7 if player.dead else clampf(0.35 - player.health / 100.0, 0.0, 0.35) * 1.6))
	_material.set_shader_parameter("fade", fade)
	_material.set_shader_parameter("real_time", _clock)
	_pills.health = lerpf(_pills.health, player.health / 100.0, 1.0 - exp(-real * 10.0))
	_pills.slow = Game.meter / 100.0
	_pills.beat = _clock
	_pills.queue_redraw()
	_heals.text = "× %d   [Q]" % player.painkillers
	if player.weapon:
		_ammo.text = "· · ·" if player.reloading > 0.0 else "%d / %d" % [player.rounds, player.weapon.mag]
		_ammo.modulate = Color(1, 0.35, 0.3) if player.rounds <= player.weapon.mag / 4 and player.reloading <= 0.0 else Color.WHITE
		_weapon.text = player.weapon.title.to_upper()
	_goal_time -= real
	_goal.modulate.a = clampf(_goal_time, 0.0, 1.0)
	if not get_tree().paused:
		_message_time -= real
	_message.modulate.a = clampf(_message_time, 0.0, 1.0)
	if not get_tree().paused:
		_sub_time -= real
	_sub.modulate.a = clampf(_sub_time * 4.0, 0.0, 1.0)
	_prompt.text = player.prompt
	_cine = lerpf(_cine, 1.0 if Game.cutscene and not Game.in_menu else 0.0, 1.0 - exp(-real * 5.0))
	var view := get_viewport().get_visible_rect().size
	var h := view.y * 0.125 * _cine
	(_bars[0] as ColorRect).size = Vector2(view.x, h)
	(_bars[1] as ColorRect).size = Vector2(view.x, h)
	(_bars[1] as ColorRect).position.y = view.y - h
	_skip.visible = _cine > 0.5
	_skip.position = Vector2(view.x - 170, h * 0.5 - 13)
	# В кино субтитры стоят целиком на чёрной полосе, в игре — над нижним краем.
	var text := float(_sub.get_content_height())
	var top := view.y - h * 0.5 - text * 0.5 if _cine > 0.5 else view.y - 52.0 - text
	_sub.position = Vector2(100, top)
	_sub.size = Vector2(view.x - 200, text)
