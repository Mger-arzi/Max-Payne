class_name WeaponData
extends Resource
## Описание оружия. Новое оружие добавляется файлом .tres без правки кода.

@export var id := "pistol"
@export var title := "Пистолет"
@export_enum("pistol", "dual", "rifle", "bat") var hold := "pistol"
@export var damage := 34.0
@export var pellets := 1
@export var spread := 0.004          # разброс в радианах
@export var fire_delay := 0.17
@export var automatic := false
@export var mag := 18
@export var reload_time := 1.5
@export var recoil := 0.012
@export var kick := 0.7
@export var bullet_speed := 95.0
@export var sound := "shot_pistol"
@export var noise := 16.0
@export var push := 3.0              # импульс, который получает тело
