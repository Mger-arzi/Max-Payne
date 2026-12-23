extends Node3D
## Пуля — настоящий летящий объект, поэтому в bullet time от неё можно уйти.

const Fx = preload("res://scripts/fx.gd")

var velocity := Vector3.ZERO
var damage := 20.0
var mask := 1
var shooter: CollisionObject3D
var _life := 2.5


static func spawn(parent: Node, from: Vector3, vel: Vector3, dmg: float, hit_mask: int, who: CollisionObject3D) -> void:
	var b: Node3D = load("res://scripts/bullet.gd").new()
	b.velocity = vel
	b.damage = dmg
	b.mask = hit_mask
	b.shooter = who
	parent.add_child(b)
	var up := Vector3.RIGHT if absf(vel.normalized().y) > 0.98 else Vector3.UP
	b.global_transform = Transform3D(Basis.looking_at(vel, up), from)


func _ready() -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.025, 0.025, 0.7)
	mesh.material = Fx.glow(Color(1.0, 0.85, 0.55), 3.0)
	mi.mesh = mesh
	mi.position.z = 0.35
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	var to := global_position + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(global_position, to, mask)
	if is_instance_valid(shooter):
		q.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position = to
		return
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var target: Object = hit["collider"]
	var scene := get_parent()
	if target.has_method("take_hit"):
		target.call("take_hit", damage, point, velocity.normalized())
		Fx.blood(scene, point, velocity.normalized())
		Sfx.play_at("flesh", point)
	elif target is RigidBody3D:
		(target as RigidBody3D).apply_impulse(velocity.normalized() * 4.0, point - (target as Node3D).global_position)
		Fx.blood(scene, point, velocity.normalized())
	else:
		Fx.burst(scene, point, normal, Color(1.0, 0.7, 0.35), 10, 5.0)
		Fx.hole(scene, point, normal)
		Sfx.play_at("impact", point, -6.0)
	queue_free()
