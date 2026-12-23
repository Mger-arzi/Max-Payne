extends Node
## Все звуки синтезируются кодом: внешние файлы не нужны.

const RATE := 22050
var _streams := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	_streams["shot"] = _make(0.4, func(t: float, n: float) -> float:
		return n * exp(-t * 20.0) * 0.9 + sin(TAU * 75.0 * t) * exp(-t * 13.0) * 0.8, 0.6)
	_streams["impact"] = _make(0.12, func(t: float, n: float) -> float:
		return n * exp(-t * 55.0) * 0.7 + sin(TAU * 900.0 * t) * exp(-t * 60.0) * 0.2, 0.8)
	_streams["flesh"] = _make(0.18, func(t: float, n: float) -> float:
		return n * exp(-t * 35.0) * 0.5 + sin(TAU * 110.0 * t) * exp(-t * 25.0) * 0.7, 0.25)
	_streams["click"] = _make(0.05, func(t: float, n: float) -> float:
		return n * exp(-t * 130.0) * 0.6, 0.9)
	_streams["reload"] = _make(0.5, func(t: float, n: float) -> float:
		var second := maxf(t - 0.32, 0.0)
		return n * (exp(-t * 90.0) + (exp(-second * 90.0) if t > 0.32 else 0.0)) * 0.6, 0.8)
	_streams["heart"] = _make(0.5, func(t: float, _n: float) -> float:
		var second := maxf(t - 0.2, 0.0)
		return sin(TAU * 52.0 * t) * exp(-t * 22.0) \
			+ (sin(TAU * 46.0 * second) * exp(-second * 20.0) * 0.8), 1.0)
	_streams["slow_in"] = _make(0.7, func(t: float, n: float) -> float:
		return (n * 0.35 + sin(TAU * (260.0 - 210.0 * t) * t) * 0.35) * sin(PI * t / 0.7), 0.2)
	_streams["slow_out"] = _make(0.4, func(t: float, n: float) -> float:
		return (n * 0.3 + sin(TAU * (90.0 + 260.0 * t) * t) * 0.3) * sin(PI * t / 0.4), 0.25)
	_streams["heal"] = _make(0.3, func(t: float, n: float) -> float:
		return n * absf(sin(TAU * 14.0 * t)) * exp(-t * 9.0) * 0.4, 0.7)


## smooth: 1 — шум как есть, меньше — глуше.
func _make(length: float, wave: Callable, smooth: float) -> AudioStreamWAV:
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var noise := 0.0
	for i in count:
		noise = lerpf(noise, _rng.randf_range(-1.0, 1.0), smooth)
		var value: float = wave.call(float(i) / RATE, noise)
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream


func play(sound: String, volume := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _streams[sound]
	p.volume_db = volume
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()


func play_at(sound: String, pos: Vector3, volume := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[sound]
	p.volume_db = volume
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.unit_size = 12.0
	p.finished.connect(p.queue_free)
	add_child(p)
	p.global_position = pos
	p.play()
