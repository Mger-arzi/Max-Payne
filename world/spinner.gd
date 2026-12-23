extends Node3D
## Вращение: лопасти вентилятора.
@export var speed := 2.4
func _process(delta: float) -> void:
	rotate_y(speed * delta)
