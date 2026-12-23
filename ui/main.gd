extends Node
## Точка входа: показывает заставку, пока уровень грузится, и перезапускает его.

const LEVEL := "res://world/level.tscn"

var level: Level
var _screen := CanvasLayer.new()
var _bar := ColorRect.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_screen.layer = 50
	add_child(_screen)
	var back := ColorRect.new()
	back.color = Style.NIGHT
	Style.full(back, _screen)
	var l := Style.label("МИГРЕНЬ", 64)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Style.full(l, _screen)
	var hint := Style.label("голова начинает болеть…", 20, Style.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_screen.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -300
	hint.offset_right = 300
	hint.offset_top = -120
	_bar.color = Style.RED
	_screen.add_child(_bar)
	ResourceLoader.load_threaded_request(LEVEL)
	var progress := []
	while ResourceLoader.load_threaded_get_status(LEVEL, progress) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_draw_bar(progress[0])
		await get_tree().process_frame
	_draw_bar(1.0)
	_start()


func _draw_bar(k: float) -> void:
	var v := get_viewport().get_visible_rect().size
	_bar.position = Vector2(v.x * 0.5 - 150, v.y - 70)
	_bar.size = Vector2(300 * k, 3)


func _start() -> void:
	_screen.show()
	get_tree().paused = false
	await get_tree().process_frame
	if level:
		level.queue_free()
		await level.tree_exited
	level = (ResourceLoader.load_threaded_get(LEVEL) if _packed == null else _packed).instantiate()
	if _packed == null:
		_packed = load(LEVEL)
	level.reload.connect(_start)
	add_child(level)
	# Пара кадров, чтобы прогрелись материалы и пробы отражений.
	for i in 8:
		await get_tree().process_frame
	_screen.hide()

var _packed: PackedScene
