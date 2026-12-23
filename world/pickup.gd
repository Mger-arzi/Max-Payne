class_name Pickup
extends Area3D
## Предмет на земле: оружие или обезболивающее. Подбирается касанием.

@export_enum("pills", "shotgun", "dual") var what := "pills"

var _time := randf() * 6.0
var _view := Node3D.new()


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.9
	shape.shape = ball
	add_child(shape)
	add_child(_view)
	if what == "pills":
		_view.add_child(_pill_bottle())
	else:
		var w := WeaponModel.create("shotgun" if what == "shotgun" else "pistol")
		w.rotation = Vector3(0, 0, PI / 2.0)
		_view.add_child(w)
		if what == "dual":
			var w2 := WeaponModel.create("pistol")
			w2.transform = Transform3D(Basis(Vector3.UP, 1.1) * Basis(Vector3.BACK, PI / 2.0), Vector3(0.12, 0.03, 0.08))
			_view.add_child(w2)
	_view.position.y = 0.05
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.45) if what != "pills" else Color(0.5, 0.9, 1.0)
	light.omni_range = 1.6
	light.light_energy = 0.9
	light.position.y = 0.5
	add_child(light)
	body_entered.connect(_on_enter)


static func _pill_bottle() -> Node3D:
	var n := Node3D.new()
	for part in [[0.028, 0.07, 0.035, Color(0.95, 0.45, 0.08, 0.85)], [0.03, 0.018, 0.08, Color(0.95, 0.95, 0.95)], [0.0285, 0.035, 0.034, Color(0.92, 0.9, 0.85)]]:
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = part[0]
		c.bottom_radius = part[0]
		c.height = part[1]
		c.radial_segments = 24
		var m := StandardMaterial3D.new()
		m.albedo_color = part[3]
		m.roughness = 0.25
		c.material = m
		mi.mesh = c
		mi.position.y = part[2]
		n.add_child(mi)
	return n


func _process(delta: float) -> void:
	_time += delta
	_view.rotation.y = _time * 0.8


func _on_enter(b: Node3D) -> void:
	var p := b as Player
	if p == null or p.dead:
		return
	match what:
		"pills":
			if p.painkillers >= 5:
				return
			p.painkillers += 1
			Sfx.play("pill")
			Game.message.emit("Обезболивающее. Срок годности вышел, как и моё терпение.", 2.5)
		_:
			var had := p.arsenal.size()
			p.give(what)
			if p.arsenal.size() > had:
				Game.message.emit("%s [%d]" % [p.weapon.title, p.slot + 1], 2.5)
			Sfx.play("rack" if what == "shotgun" else "reload_pistol", -4.0)
	queue_free()
