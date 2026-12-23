class_name EnemySpawn
extends Marker3D
## Место появления врага. Сюжет выпускает их волнами.

@export_enum("gunman", "shotgunner", "brute") var kind := "gunman"
@export var look := "jacket"
@export var idle := "g/idle_neutral_01"
@export var wave := "a"
@export var rush := false


func spawn(parent: Node) -> Enemy:
	var e := Enemy.new()
	e.kind = kind
	e.look = look
	e.idle_clip = idle
	e.rush = rush
	e.transform = global_transform
	parent.add_child(e)
	return e
