class_name Level
extends Node3D
## Корень уровня: ставит героя и запускает сюжет.

const REFLECTION_LAYER := 1 << 19       # видно только пробам отражений
const CAMERA_MASK := 0xFFFFF & ~REFLECTION_LAYER

var player: Player
@export var story := true



func _ready() -> void:
	Game.reset()
	Fx.prepare()
	player = Player.new()
	player.name = "Player"
	player.position = ($PlayerStart as Node3D).position
	add_child(player)
	Gfx.apply()


func release(wave: String) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for s in find_children("*", "EnemySpawn", false, false):
		if (s as EnemySpawn).wave == wave:
			out.append((s as EnemySpawn).spawn(self))
	return out
