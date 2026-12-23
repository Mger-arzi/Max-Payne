extends Node3D
## Раскадровка анимаций. godot --path . res://tests/clips.tscn -- <папка> <персонаж> <клип ...>
const COLS := 6
func _ready() -> void:
	Game.test_mode = true   # иначе потеря фокуса ставит игру на паузу
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var who := args[1]
	get_window().size = Vector2i(1500, 1000)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.32, 0.34, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.75, 0.8, 0.9); env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 35, 0); sun.light_energy = 1.6; sun.shadow_enabled = true; add_child(sun)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; add_child(cam)
	var clips := args.slice(2)
	var row := 0
	for clip in clips:
		for c in COLS:
			var m: Node3D = load("res://assets/characters/%s/%s.glb" % [who, who]).instantiate()
			add_child(m)
			m.position = Vector3(c * 1.9, -row * 2.25, 0)
			m.rotation_degrees.y = 55
			CharacterLook.apply(m, who)
			var ap := AnimationPlayer.new(); m.add_child(ap)
			ap.add_animation_library("c", load("res://assets/animations/combat_clips.glb"))
			ap.add_animation_library("g", load("res://assets/animations/gestures.glb"))
			var n := ("c/" if ap.has_animation("c/" + clip) else "g/") + clip
			ap.play(n); ap.seek(ap.get_animation(n).length * c / (COLS - 0.99), true); ap.pause()
		var l := Label3D.new(); l.text = clip; l.font_size = 40; l.pixel_size = 0.005; l.position = Vector3(-1.0, -row * 2.25 + 2.0, 0); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; add_child(l)
		row += 1
	cam.size = row * 2.25 + 0.1; cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.position = Vector3((COLS - 1) * 0.95, 2.1 - row * 1.125, 12)
	get_window().size = Vector2i(int(1000.0 * 11.8 / cam.size) if cam.size > 8 else 1500, 1000)
	for i in 20: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/clips_" + clips[0] + ".png")
	get_tree().quit()
