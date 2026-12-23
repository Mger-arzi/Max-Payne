extends "res://tests/story.gd"
## Скриншоты для страницы игры: бот играет, в нужный момент кадр замирает и рисуется на «Ультра».
## godot --fixed-fps 30 --path . res://tests/promo.tscn -- <точка 0-3> <папка> [seed=N]
var busy := false
var dives := 0
var wait_dive := 0


func _ready() -> void:
	super()
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)


func _physics_process(delta: float) -> void:
	super(delta)
	if busy or not is_instance_valid(player) or level == null or level.director == null:
		return
	# Нырки снимаем в полёте, когда время уже замедлилось.
	if player.state == Player.State.DIVE and player._state_time > 0.22 and ticks > wait_dive and Game.enemies_left > 0:
		wait_dive = ticks + 60
		dives += 1
		snap("dive_%s_%d" % [last, dives])


func snap(title: String) -> void:
	var n := title.get_slice("_", title.get_slice_count("_") - 1)
	if busy or seen.has(title) or title.begins_with("walk") or title == "death" or (not title.begins_with("dive") and n.is_valid_int() and int(n) % 2 == 1):
		return
	seen[title] = true
	busy = true
	set_physics_process(false)
	var hud := level.director.hud
	hud.set_process(false)       # иначе на паузе интерфейс спрячется
	get_tree().paused = true
	Gfx.values = Gfx.PRESETS[3].duplicate()
	Gfx.apply()
	for i in 14:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [shots, title], 0.93)
	Gfx.values = Gfx.PRESETS[1].duplicate()
	Gfx.apply()
	get_tree().paused = false
	if is_instance_valid(hud):
		hud.set_process(true)
	set_physics_process(true)
	busy = false
