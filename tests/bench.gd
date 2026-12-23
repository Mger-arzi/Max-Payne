extends Node
## Скорость на пресете: полёт камеры по уровню. godot --path . res://tests/bench.tscn -- <пресет 0-3>
const PATH := [Vector3(0.8, 1.7, 17), Vector3(1.6, 1.7, 8), Vector3(0, 1.7, 0), Vector3(3.4, 1.7, -3), Vector3(0.5, 1.7, -14), Vector3(2.2, 1.7, -23.5), Vector3(2.2, 1.7, -27.5), Vector3(-3, 1.7, -29)]
const LOOK := [Vector3(0, 1.5, 0), Vector3(-1, 1.5, -10), Vector3(6, 1.5, -10), Vector3(9, 1.2, -10), Vector3(0, 2, -26), Vector3(2, 1.5, -30), Vector3(-1, 1.3, -33), Vector3(2, 1.3, -30)]
func _ready() -> void:
	Game.test_mode = true
	var a := OS.get_cmdline_user_args()
	Gfx.values = Gfx.PRESETS[int(a[0])].duplicate()
	for kv in a.slice(1):
		var p := kv.split("=")
		Gfx.values[p[0]] = str_to_var(p[1])
	Engine.max_fps = 0
	Gfx.other["fps"] = 0
	get_window().mode = Window.MODE_FULLSCREEN
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var level: Node3D = load("res://world/level.tscn").instantiate()
	level.set("story", false)
	add_child(level)
	var pl: Player = level.get("player")
	pl.scripted = true
	# Как в бою: шестеро врагов в кадре.
	Game.cutscene = true
	for w in ["a", "b", "c"]:
		level.call("release", w)
	var cam := Camera3D.new()
	add_child(cam)
	cam.cull_mask = Level.CAMERA_MASK
	cam.fov = 66
	cam.current = true
	cam.position = PATH[0]
	cam.look_at(LOOK[0])
	await get_tree().create_timer(3.0).timeout
	var times: Array[float] = []
	var parts := []
	for i in PATH.size() - 1:
		var t0 := Time.get_ticks_usec()
		var n := 0
		var t := 0.0
		while t < 1.6:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var dt := (now - t0) / 1e6
			t0 = now
			t += dt
			n += 1
			times.append(dt)
			var k := smoothstep(0.0, 1.0, minf(t / 1.6, 1.0))
			cam.position = (PATH[i] as Vector3).lerp(PATH[i + 1], k)
			cam.look_at((LOOK[i] as Vector3).lerp(LOOK[i + 1], k))
		parts.append("%.0f" % (n / t))
	times.sort()
	var sum := 0.0
	for x in times:
		sum += x
	print("%s %s: среднее %.0f FPS, худший 1%% %.0f мс, участки %s, окно %s" % [Gfx.NAMES[int(a[0])], " ".join(a.slice(1)), times.size() / sum, times[int(times.size() * 0.99)] * 1000.0, " ".join(parts), get_window().size])
	get_tree().quit()
