class_name Interactable
extends Marker3D
## Место, где работает клавиша E. Сюжет слушает сигнал used, реплики играют сами.

signal used

@export var prompt := "Осмотреть"
@export var reach := 1.9
@export var lines: PackedStringArray = []      # мысли героя по очереди
@export var once := false
@export var sound := ""
@export var active := true

var _i := 0


func _ready() -> void:
	add_to_group("interact")


func use() -> void:
	if sound != "":
		Sfx.play_at(sound, global_position)
	if not lines.is_empty():
		Game.subtitle.emit("Джек", lines[_i % lines.size()], 4.0)
		_i += 1
	if once:
		active = false
	used.emit()
