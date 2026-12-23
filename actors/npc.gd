class_name Npc
extends Node3D
## Мирный персонаж: стоит, говорит, жестикулирует, прячется.

var body := Character.new()
var facing := Vector3.BACK
var _clip := ""


func setup(id: String, wet := 0.0) -> void:
	add_child(body)
	body.setup(id, wet)
	play("g/idle_neutral_01")


func play(clip: String, speed := 1.0) -> void:
	if clip != _clip:
		_clip = clip
		body.play_custom(clip, speed)


func talk(on: bool) -> void:
	body.rig.talking = on


func _physics_process(delta: float) -> void:
	body.animate(delta, Vector3.ZERO, facing, "custom", facing)
