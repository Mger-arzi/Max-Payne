extends Node3D
## Примерочная: персонаж в разных состояниях. godot --path . res://tests/poses.tscn -- <папка> <набор>
var list: Array = []
var out := ""
var set_name := ""

func _ready() -> void:
	Game.test_mode = true   # иначе потеря фокуса ставит игру на паузу
	var args := OS.get_cmdline_user_args()
	out = args[0]; set_name = args[1] if args.size() > 1 else "aim"
	get_window().size = Vector2i(1600, 900)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.2, 0.22, 0.26)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.6, 0.7, 0.9); env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, 40, 0); sun.light_energy = 2.0; sun.shadow_enabled = true; add_child(sun)
	var rim := DirectionalLight3D.new(); rim.rotation_degrees = Vector3(-20, 200, 0); rim.light_color = Color(1, 0.3, 0.4); rim.light_energy = 1.5; add_child(rim)
	var ground := StaticBody3D.new(); var cs := CollisionShape3D.new(); cs.shape = WorldBoundaryShape3D.new(); ground.add_child(cs); add_child(ground)
	var fm := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); fm.mesh = pm; var m := StandardMaterial3D.new(); m.albedo_color = Color(0.3, 0.3, 0.32); fm.material_override = m; add_child(fm)
	var f := Vector3.BACK
	var sets := {
		"aim": [["jack", "pistol", "move", Vector3.ZERO, f, 1], ["jack", "pistol", "move", Vector3.ZERO, Vector3(0, 0.5, 1), 1], ["jack", "pistol", "move", Vector3.ZERO, Vector3(0.3, -0.45, 1), 1], ["jack", "pistol", "move", Vector3.ZERO, f, 0],
			["jack", "dual", "move", Vector3.ZERO, f, 1], ["suit", "shotgun", "move", Vector3.ZERO, f, 1], ["hoodie", "bat", "move", Vector3.ZERO, f, 0], ["jack", "pistol", "crouch", Vector3.ZERO, f, 1]],
		"run": [["jack", "pistol", "move", f * 5.2, f, 0], ["jack", "pistol", "move", f * 5.2, f, 1], ["jack", "pistol", "move", Vector3(5.2, 0, 0), f, 1], ["jack", "pistol", "move", Vector3(-5.2, 0, 0), f, 1], ["jack", "pistol", "move", -f * 4.0, f, 1], ["suit", "shotgun", "move", f * 4, f, 1], ["jack", "dual", "move", f * 5, f, 1], ["tracksuit", "enemy_pistol", "move", f * 1.4, f, 0]],
		"dive": [["jack", "pistol", "dive", Vector3.ZERO, f, 1, Vector3.RIGHT], ["jack", "pistol", "dive", Vector3.ZERO, f, 1, Vector3.LEFT], ["jack", "dual", "dive", Vector3.ZERO, Vector3(0.4, 0.1, 1), 1, Vector3.RIGHT], ["jack", "pistol", "prone", Vector3.ZERO, f, 1, Vector3.RIGHT], ["jack", "shotgun", "dive", Vector3.ZERO, f, 1, Vector3.LEFT], ["jack", "pistol", "roll", Vector3.ZERO, f, 0, f], ["jack", "pistol", "air", f * 5, f, 0]],
		"dead": [["jack", "pistol", "limp", Vector3.ZERO, f, 1], ["suit", "enemy_shotgun", "limp", Vector3.ZERO, f, 1], ["hoodie", "bat", "limp", Vector3.ZERO, f, 1], ["tracksuit", "enemy_pistol", "limp", Vector3.ZERO, f, 1]],
	}
	var i := 0
	for e in sets[set_name]:
		var c := Character.new(); add_child(c)
		c.position = Vector3((i % 4) * -2.6 + 3.9, 0, -(i / 4) * 3.4)
		c.setup(e[0]); c.equip(load("res://weapons/data/%s.tres" % e[1]))
		list.append([c, e]); i += 1
	var cam := Camera3D.new(); add_child(cam); cam.fov = 42
	cam.position = Vector3(3.6, 2.6, 7.6); cam.look_at(Vector3(0.0, 0.75, -1.3))
	await get_tree().create_timer(1.3).timeout
	await _shot("a")
	if set_name == "dead":
		for x in list: x[0].go_limp(Vector3.ZERO, Vector3(randf_range(-1, 1), 0.6, -3.5), x[0].global_position + Vector3.UP * 1.35)
		await get_tree().create_timer(0.35).timeout
		await _shot("b")
		await get_tree().create_timer(2.5).timeout
		await _shot("c")
	elif set_name == "aim":
		cam.position = list[0][0].position + Vector3(-1.1, 1.55, 1.25); cam.look_at(list[0][0].position + Vector3(0.05, 1.38, 0.3))
		await _shot("close1")
		cam.position = list[4][0].position + Vector3(-1.0, 1.6, 1.5); cam.look_at(list[4][0].position + Vector3(0, 1.35, 0.3))
		await _shot("close2")
		cam.position = list[5][0].position + Vector3(-1.4, 1.5, 1.0); cam.look_at(list[5][0].position + Vector3(0, 1.25, 0.3))
		await _shot("close3")
	get_tree().quit()

func _shot(n: String) -> void:
	for k in 3: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s/pose_%s_%s.png" % [out, set_name, n])

func _physics_process(delta: float) -> void:
	for x in list:
		var c: Character = x[0]; var e: Array = x[1]
		if e[2] == "limp" and c.limp: continue
		c.aiming = e[5]; c.crouch = 1.0 if e[2] == "crouch" else 0.0
		var mode: String = "move" if e[2] in ["crouch", "limp"] else e[2]
		c.animate(delta, e[3], (e[4] as Vector3).normalized(), mode, e[6] if e.size() > 6 else Vector3.ZERO)
