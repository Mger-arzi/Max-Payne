extends Node3D
## Герой прячется в углах, куда не достаёт навигация: враги всё равно должны его найти.
## godot --headless --fixed-fps 60 --path . res://tests/corners.tscn
var level: Level
var hero: Player


func _ready() -> void:
	Game.test_mode = true
	seed(5)
	level = load("res://world/level.tscn").instantiate()
	level.story = false
	add_child(level)
	hero = level.player
	hero.scripted = true
	for d in ["BarDoor", "BackDoor"]:
		(level.get_node(d) as Door).open(true)
	for i in 90:
		await get_tree().physics_frame
	var spots := _spots()
	print("углов без навигации, куда помещается герой: ", spots.size())
	var bad := 0
	var worst := 0.0
	var step := maxi(1, ceili(spots.size() / 14.0))
	for i in range(0, spots.size(), step):
		var t := await _hunt(spots[i])
		worst = maxf(worst, t)
		if t > 25.0:
			bad += 1
		print("%s  угол %s: нашли за %.0f с" % ["ok  " if t <= 25.0 else "FAIL", spots[i].snapped(Vector3.ONE * 0.1), t])
	print("RESULT: %s, дольше всего %.0f с" % ["OK" if bad == 0 and not spots.is_empty() else "FAILED", worst])
	get_tree().quit(bad)


func _spots() -> Array[Vector3]:
	var list: Array[Vector3] = []
	var map := get_world_3d().navigation_map
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	var x := -5.7
	while x <= 10.8:
		var z := 19.5
		while z >= -35.7:
			var p := Vector3(x, 0.05, z)
			var near := NavigationServer3D.map_get_closest_point(map, p)
			var inside := (z < -26.6 and absf(x) < 5.7 and z > -32.0) or (absf(x) < 4.7 and z > -25.6)
			q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.9)
			var wall := not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(near + Vector3.UP, p + Vector3.UP, 1)).is_empty()
			if inside and (wall or Vector2(near.x - x, near.z - z).length() > 0.7) and get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
				if list.all(func(o: Vector3) -> bool: return o.distance_to(p) > 1.2):
					list.append(p)
			z -= 0.3
		x += 0.3
	return list


## Сколько секунд понадобилось, чтобы героя увидели все трое.
func _hunt(spot: Vector3) -> float:
	hero.global_position = spot
	var foes := level.release("e")
	var seen := {}
	for e in foes:
		e.alert()
	var t := 0.0
	while seen.size() < foes.size() and t < 26.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		hero.global_position = spot
		for e in foes:
			if e.can_see_player():
				seen[e] = true
	for e in foes:
		e._drop_token()
		e._leave_cover()
		e.free()
	Game.enemies_left = 0
	return t
