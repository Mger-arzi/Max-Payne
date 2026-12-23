class_name Ambience
extends Node
## Дождь снаружи, глухой дождь внутри, капли из водостока, музыка по накалу боя.

var _rain := AudioStreamPlayer.new()
var _gutter := AudioStreamPlayer3D.new()
var _muffle := AudioEffectLowPassFilter.new()
var _inside := 0.0
var bar_music := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bus := AudioServer.get_bus_index("Rain")
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Rain")
		AudioServer.set_bus_send(bus, "World")
	while AudioServer.get_bus_effect_count(bus) > 0:
		AudioServer.remove_bus_effect(bus, 0)
	AudioServer.add_bus_effect(bus, _muffle)
	var loop: AudioStreamOggVorbis = load("res://assets/audio/rain.ogg")
	loop.loop = true
	_rain.stream = loop
	_rain.bus = "Rain"
	_rain.volume_db = -10.0
	add_child(_rain)
	_rain.play()
	var drip: AudioStreamMP3 = load("res://assets/audio/gutter.mp3")
	drip.loop = true
	_gutter.stream = drip
	_gutter.bus = "Rain"
	_gutter.position = Vector3(4.6, 0.6, -2.2)
	_gutter.unit_size = 3.0
	_gutter.max_distance = 16.0
	add_child(_gutter)
	_gutter.play()


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var want := 1.0 if cam.global_position.z < -26.2 else 0.0
	_inside = lerpf(_inside, want, 1.0 - exp(-Game.real_delta * 3.0))
	_muffle.cutoff_hz = lerpf(16000.0, 650.0, sqrt(_inside))
	_rain.volume_db = lerpf(-10.0, -20.0, _inside)


## calm, fight, bar, silence
func mood(m: String) -> void:
	match m:
		"calm":
			Sfx.music("music_noir", -17.0, 2.5)
		"menu":
			Sfx.music("music_noir", -8.0, 1.0)
		"fight":
			Sfx.music("music_noir", -5.0, 0.6)
		"bar":
			Sfx.music("music_bar" if bar_music else "", -12.0, 1.5)
		_:
			Sfx.music("", -40.0, 0.8)
