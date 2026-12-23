class_name Door
extends Node3D
## Дверь на петле. Начало координат — на петле.

@export var open_angle := 105.0
var is_open := false


func open(fast := false) -> void:
	if is_open:
		return
	is_open = true
	Sfx.play_at("door_slam" if fast else "door_open", global_position + Vector3.UP, 0.0)
	var t := create_tween()
	t.tween_property(self, "rotation_degrees:y", rotation_degrees.y + open_angle, 0.18 if fast else 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not is_open:
		return
	is_open = false
	create_tween().tween_property(self, "rotation_degrees:y", rotation_degrees.y - open_angle, 0.6).set_trans(Tween.TRANS_CUBIC)
	Sfx.play_at("door_slam", global_position + Vector3.UP, -4.0)
