extends Node
## Звук: наборы вариантов, объёмные источники, музыка и приглушение мира в bullet time.

const DIR := "res://assets/audio/"
const VOICES := 24

var _bank := {}
var _flat: Array[AudioStreamPlayer] = []
var _space: Array[AudioStreamPlayer3D] = []
var _next := 0
var _next3 := 0
var _filter := AudioEffectLowPassFilter.new()
var _music := AudioStreamPlayer.new()
var _music_b := AudioStreamPlayer.new()
var _track := ""


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "World", "UI"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var world := AudioServer.get_bus_index("World")
	_filter.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(world, _filter)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limiter)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)
		var s := AudioStreamPlayer3D.new()
		s.bus = "World"
		s.unit_size = 9.0
		s.max_distance = 70.0
		s.attenuation_filter_cutoff_hz = 9000.0
		add_child(s)
		_space.append(s)
	for m: AudioStreamPlayer in [_music, _music_b]:
		m.bus = "Music"
		add_child(m)
	for file in ResourceLoader.list_directory(DIR):
		var key := file.get_basename()
		var cut := key.rfind("_")
		if cut > 0 and key.substr(cut + 1).is_valid_int():
			key = key.left(cut)
		if not _bank.has(key):
			_bank[key] = []
		_bank[key].append(DIR + file)


func has(sound: String) -> bool:
	return _bank.has(sound)


func _stream(sound: String) -> AudioStream:
	if not _bank.has(sound):
		push_warning("Нет звука: " + sound)
		return null
	return load(_bank[sound].pick_random())


func play(sound: String, db := 0.0, pitch := 1.0, bus := "UI") -> void:
	var s := _stream(sound)
	if s == null:
		return
	_next = (_next + 1) % VOICES
	var p := _flat[_next]
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.bus = bus
	p.play()


func play_at(sound: String, pos: Vector3, db := 0.0, pitch := 0.0) -> void:
	var s := _stream(sound)
	if s == null:
		return
	_next3 = (_next3 + 1) % VOICES
	var p := _space[_next3]
	p.stream = s
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = (pitch if pitch > 0.0 else randf_range(0.93, 1.07)) * lerpf(0.55, 1.0, _slow)
	p.play()

var _slow := 1.0


## 1 — обычное время, 0 — bullet time: мир звучит глухо и ниже.
func set_slow(ratio: float) -> void:
	if is_equal_approx(ratio, _slow):
		return
	_slow = ratio
	_filter.cutoff_hz = lerpf(900.0, 20000.0, ratio * ratio)
	_music.pitch_scale = lerpf(0.8, 1.0, ratio)


## Плавно меняет музыку. Пустое имя — тишина.
func music(track: String, db := -8.0, fade := 1.5) -> void:
	if track == _track:
		create_tween().tween_property(_music, "volume_db", db, fade)
		return
	_track = track
	var old := _music
	_music = _music_b
	_music_b = old
	var out := create_tween()
	out.tween_property(old, "volume_db", -60.0, fade)
	out.tween_callback(old.stop)
	if track == "":
		return
	var s := _stream(track)
	if s is AudioStreamOggVorbis:
		s.loop = true
	_music.stream = s
	_music.volume_db = -40.0
	_music.play()
	create_tween().tween_property(_music, "volume_db", db, fade)


func set_volume(bus: String, value: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(i, value <= 0.001)
