class_name Destructible
extends StaticBody3D
## Предмет, который можно разнести: ящик, бутылка, стекло, лампа, баллон.

signal destroyed

@export_enum("crate", "bottle", "glass", "lamp", "tank", "box") var kind := "crate"
@export var health := 60.0
@export var lights: Array[NodePath] = []      # что гаснет вместе с предметом

var _gone := false


func _ready() -> void:
	set_meta("surface", {"crate": "wood", "box": "wood", "bottle": "glass", "glass": "glass", "lamp": "metal", "tank": "metal"}[kind])
	if kind == "glass":
		# Сквозь витрину можно прыгнуть: стекло разлетается от тела.
		var zone := Area3D.new()
		zone.collision_layer = 0
		zone.collision_mask = 2 | 4
		for c in get_children():
			if c is CollisionShape3D:
				zone.add_child(c.duplicate())
		add_child(zone)
		zone.body_entered.connect(func(b: Node3D) -> void:
			var v: Vector3 = (b as CharacterBody3D).velocity if b is CharacterBody3D else Vector3.ZERO
			take_hit(999.0, b.global_position + Vector3.UP, v.normalized()))


## По этому методу пуля понимает, что крови здесь быть не должно.
func no_blood() -> void:
	pass


func take_hit(damage: float, point: Vector3, dir: Vector3, _push := 3.0) -> void:
	if _gone:
		return
	health -= damage
	if health > 0.0:
		Fx.impact(Game.stage, point, -dir, get_meta("surface"), false)
		return
	_gone = true
	var scene := Game.stage
	var center := _center()
	match kind:
		"crate":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.36, 0.25, 0.16)
			m.roughness = 0.85
			Fx.debris(scene, center, dir * 0.5, m, 9, Vector3(0.09, 0.025, 0.5))
			Fx.smoke(scene, center, Vector3.UP, Color(0.4, 0.32, 0.24, 0.5), 8, 0.7)
			Sfx.play_at("wood_break", center, 0.0)
		"box":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.45, 0.33, 0.21)
			Fx.debris(scene, center, dir * 0.6, m, 5, Vector3(0.22, 0.01, 0.26), 2.5)
			Sfx.play_at("wood_hit", center, -3.0, 0.7)
		"bottle":
			Fx.shards(scene, center, dir, Color(0.25, 0.5, 0.3), 20)
			Fx.sparks(scene, center, dir, Color(0.5, 0.2, 0.15), 8, 3.0)
			Sfx.play_at("glass", center, -3.0, randf_range(1.0, 1.3))
		"glass":
			for i in 5:
				Fx.shards(scene, center + Vector3(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5), randf_range(-0.5, 0.5)), dir, Color(0.6, 0.8, 0.9), 22)
			Sfx.play_at("glass", center, 3.0, 0.85)
		"lamp":
			Fx.sparks(scene, center, Vector3.DOWN, Color(1.0, 0.8, 0.5), 26, 6.0)
			Fx.shards(scene, center, Vector3.DOWN, Color(0.9, 0.9, 0.8), 12)
			Sfx.play_at("glass", center, 0.0, 1.15)
		"tank":
			hide()
			collision_layer = 0
			Fx.explosion.call_deferred(scene, global_position, 5.5, 170.0)
	for p in lights:
		var l := get_node_or_null(p)
		if l:
			l.hide()
	destroyed.emit()
	queue_free()


func _center() -> Vector3:
	for c in get_children():
		if c is CollisionShape3D:
			return (c as CollisionShape3D).global_position
	return global_position
