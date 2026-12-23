extends "res://tests/smoke.gd"
## Снимки экрана для визуальной проверки и замер FPS.
## godot --path . res://tests/shots.tscn -- <папка для снимков>

func snap(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(file + ".png"))


func _run() -> void:
	await fresh()
	Game.message.emit("", 0.0)
	var foe: Node = enemies()[0]
	foe.set_physics_process(false)
	foe.global_position = Vector3(2.3, 0.05, 1.3)
	foe.facing = Vector3.BACK
	player.global_position = Vector3(1.4, 0.05, 6)
	await aim_at(Vector3(2.3, 1.2, 1.3))
	await tap("bullet_time")
	await frames(30)
	Input.action_press("fire")
	while foe.health > 100.0:
		await frames(1)
	await frames(12)
	await snap("1_hit")
	while Game.enemies_left == 8:
		await frames(1)
	Input.action_release("fire")
	Game.set_bullet_time(false)
	await frames(260)
	await snap("2_pool")
	player.global_position = Vector3(4.6, 0.05, 8)
	await frames(5)
	Input.action_press("move_right")
	await tap("dive")
	Input.action_release("move_right")
	await frames(75)
	await snap("3_wall_dive")
	await frames(150)
	player.global_position = Vector3(0, 0.05, 6)
	Input.action_press("move_forward")
	await tap("dive")
	await frames(16)
	await snap("4_jump")
	Input.action_release("move_forward")
	player.health = 100000.0
	player.global_position = Vector3(0, 0.05, -11.5)
	await aim_at(Vector3(-3, 1.2, -29))
	var t := Time.get_ticks_usec()
	var drawn := Engine.get_frames_drawn()
	Input.action_press("fire")
	await frames(240)
	Input.action_release("fire")
	print("FPS в бою: %.0f" % ((Engine.get_frames_drawn() - drawn) * 1e6 / (Time.get_ticks_usec() - t)))
	await snap("5_fight")
