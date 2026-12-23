extends Node
## Снимки сцены с заданных точек. godot --path . res://tests/views.tscn -- <папка> [пресет] [имя ...]
const VIEWS := {
	"start": [Vector3(1.0, 1.7, 18.0), Vector3(-0.3, 1.5, 0), 60],
	"mid": [Vector3(1.8, 1.7, 8.0), Vector3(-1.0, 1.6, -10), 60],
	"yard": [Vector3(3.6, 1.7, -1.4), Vector3(8.6, 1.4, -11), 65],
	"bar": [Vector3(0.6, 1.7, -14.5), Vector3(-0.4, 2.1, -26), 60],
	"back": [Vector3(-1.0, 1.7, -20.0), Vector3(0.4, 1.7, 5), 60],
	"inside": [Vector3(3.6, 1.7, -27.6), Vector3(-1.6, 1.2, -33.5), 65],
	"inside2": [Vector3(-5.0, 1.7, -34.8), Vector3(2.0, 1.2, -27), 65],
	"ground": [Vector3(-1.4, 0.35, -18.8), Vector3(-0.8, 1.6, -26), 55],
	"top": [Vector3(0.0, 11.5, 14.0), Vector3(0.3, 0, -8), 70],
}
func _ready() -> void:
	Game.test_mode = true
	var a := OS.get_cmdline_user_args()
	Gfx.values = Gfx.PRESETS[int(a[1]) if a.size() > 1 else 1].duplicate()
	get_window().size = Vector2i(1600, 900)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var level: Node3D = load("res://world/level.tscn").instantiate()
	level.set("story", false)
	add_child(level)
	var p: Player = level.get("player")
	p.scripted = true
	var cam := Camera3D.new()
	add_child(cam)
	cam.cull_mask = Level.CAMERA_MASK
	cam.current = true
	p.visible = false
	var sheet := Image.create(1600, 1350, false, Image.FORMAT_RGB8)
	var k := 0
	var names := a.slice(2) if a.size() > 2 else PackedStringArray(VIEWS.keys())
	for n in names:
		var v: Array = VIEWS[n]
		cam.fov = v[2]
		cam.position = v[0]
		cam.look_at(v[1])
		for i in 14:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/view_%s.png" % [a[0], n])
		img.convert(Image.FORMAT_RGB8)
		img.resize(800, 450)
		sheet.blit_rect(img, Rect2i(0, 0, 800, 450), Vector2i(k % 2 * 800, k / 2 * 450))
		k += 1
		print(n, " объектов ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME), " треугольников ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " вызовов ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	sheet.save_png("%s/sheet.png" % a[0])
	get_tree().quit()
