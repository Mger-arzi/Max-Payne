class_name Bullet
extends Node3D
## Пуля — настоящий летящий объект, поэтому в bullet time от неё можно уйти.

const MASK_WORLD := 1
const MASK_PLAYER := 2
const MASK_ENEMY := 4
const MASK_PROPS := 16

var velocity := Vector3.ZERO
var damage := 20.0
var push := 3.0
var mask := 1
var shooter: CollisionObject3D
var _life := 2.0
var _whizzed := false
static var _mesh: Mesh
static var _trail: Mesh


static func spawn(parent: Node, from: Vector3, vel: Vector3, dmg: float, hit_mask: int, who: CollisionObject3D, push_ := 3.0) -> Bullet:
	var b := Bullet.new()
	b.velocity = vel
	b.damage = dmg
	b.mask = hit_mask | MASK_PROPS
	b.shooter = who
	b.push = push_
	b.position = from
	var up := Vector3.RIGHT if absf(vel.normalized().y) > 0.98 else Vector3.UP
	b.basis = Basis.looking_at(vel, up)
	parent.add_child(b)
	return b


func _ready() -> void:
	if _mesh == null:
		var slug := CapsuleMesh.new()
		slug.radius = 0.012
		slug.height = 0.07
		slug.radial_segments = 8
		slug.rings = 2
		slug.material = Fx.glow(Color(1.0, 0.72, 0.35), 5.0)
		_mesh = slug
		var ray := BoxMesh.new()
		ray.size = Vector3(0.012, 0.012, 1.1)
		var m := Fx.glow(Color(1.0, 0.7, 0.4, 0.35), 1.6)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ray.material = m
		_trail = ray
	var body := MeshInstance3D.new()
	body.mesh = _mesh
	body.rotation.x = PI / 2.0
	var tail := MeshInstance3D.new()
	tail.mesh = _trail
	tail.position.z = 0.58
	for n: MeshInstance3D in [body, tail]:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)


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
		_whiz(to)
		global_position = to
		return
	_impact(hit)
	queue_free()


## Свист пули рядом с головой героя.
func _whiz(to: Vector3) -> void:
	if _whizzed or not (mask & MASK_PLAYER) or Game.player == null:
		return
	var head: Vector3 = Game.player.global_position + Vector3.UP * 1.4
	if Geometry3D.get_closest_point_to_segment(head, global_position, to).distance_to(head) < 1.3:
		_whizzed = true
		Sfx.play_at("whiz", head, -6.0)


func _impact(hit: Dictionary) -> void:
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var target: Object = hit["collider"]
	var dir := velocity.normalized()
	var scene := get_parent()
	if target.has_method("take_hit"):
		target.call("take_hit", damage, point, dir, push)
		if not target.has_method("no_blood"):
			Fx.blood(scene, point, dir)
			Sfx.play_at("flesh", point, -2.0)
		return
	if target is PhysicalBone3D:
		(target as PhysicalBone3D).apply_central_impulse(dir * push * 6.0)
		Fx.blood(scene, point, dir)
		Sfx.play_at("flesh", point, -4.0)
		return
	if target is RigidBody3D:
		(target as RigidBody3D).apply_impulse(dir * push * 0.5, point - (target as Node3D).global_position)
	Fx.impact(scene, point, normal, Fx.surface_of(target), target is StaticBody3D)
