class_name WeaponModel
extends Node3D
## Видимое оружие. Ствол смотрит вдоль -Z, начало координат в ладони.

var muzzle := Marker3D.new()
var eject := Marker3D.new()
var support := Vector3(0, -0.01, -0.33)   # где держит вторая рука
var _slide: Node3D
var _slide_rest := Vector3.ZERO
var _magazine: Node3D


static func create(id: String) -> WeaponModel:
	var w := WeaponModel.new()
	match id:
		"shotgun":
			w._shotgun()
		"bat":
			w._bat()
		_:
			w._pistol()
	w.add_child(w.muzzle)
	w.add_child(w.eject)
	return w


func _pistol() -> void:
	var src: Node = load("res://assets/props/service_pistol/service_pistol.gltf").instantiate()
	var root := Node3D.new()
	# В исходнике ствол смотрит вдоль +X, рукоять чуть позади нуля.
	root.rotation.y = PI / 2.0
	add_child(root)
	var shift := Vector3(0.018, -0.004, 0.0)
	for part in ["pistol_a", "slide_a", "hammer_a", "trigger_a", "magazine_loaded"]:
		var n: Node3D = src.find_child("service_pistol_" + part, true, false)
		n.get_parent().remove_child(n)
		n.owner = null
		root.add_child(n)
		if part == "magazine_loaded":
			n.position = Vector3(-0.017, -0.002, 0.0)
			_magazine = n
		n.position += shift
		if part == "slide_a":
			_slide = n
			_slide_rest = n.position
	src.free()
	muzzle.position = Vector3(0, 0.06, -0.2)
	eject.position = Vector3(0.015, 0.075, -0.05)


func _shotgun() -> void:
	var src: Node3D = load("res://assets/weapons/shotgun.glb").instantiate()
	add_child(src)
	src.position = Vector3(0, -0.005, 0)
	muzzle.position = Vector3(0, 0.045, -0.74)
	eject.position = Vector3(0.03, 0.05, -0.2)


func _bat() -> void:
	var src: Node3D = load("res://assets/props/baseball_bat/baseball_bat.gltf").instantiate()
	add_child(src)
	muzzle.position = Vector3(0, 0, -0.65)


## Затвор отходит назад и возвращается.
func cycle(own_speed := 1.0) -> void:
	if _slide == null:
		return
	_slide.position = _slide_rest + Vector3(-0.032, 0, 0)
	create_tween().tween_property(_slide, "position", _slide_rest, 0.07 / own_speed)


func show_magazine(on: bool) -> void:
	if _magazine:
		_magazine.visible = on
