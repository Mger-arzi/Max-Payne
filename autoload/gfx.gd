extends Node
## Настройки: графика по уровням, громкость, мышь. Хранятся в user://settings.cfg.

signal changed

const FILE := "user://settings.cfg"
const NAMES := ["Низкое", "Среднее", "Высокое", "Ультра", "Своё"]
const PRESETS := [
	{"scale": 0.5, "shadows": 1, "fog": 0, "ssao": false, "ssr": false, "ssil": false, "rain": 0.3, "msaa": 0, "reflections": 0},
	{"scale": 0.67, "shadows": 2, "fog": 1, "ssao": false, "ssr": false, "ssil": false, "rain": 0.6, "msaa": 0, "reflections": 1},
	{"scale": 0.85, "shadows": 4, "fog": 2, "ssao": true, "ssr": true, "ssil": false, "rain": 1.0, "msaa": 1, "reflections": 1},
	{"scale": 1.0, "shadows": 8, "fog": 2, "ssao": true, "ssr": true, "ssil": true, "rain": 1.0, "msaa": 2, "reflections": 1},
]

var preset := 1
var values := {}
var other := {"fps": 60, "vsync": true, "fullscreen": true, "mouse": 1.0, "master": 0.9, "music": 0.7, "world": 1.0, "subtitles": true}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var c := ConfigFile.new()
	if c.load(FILE) == OK:
		preset = clampi(c.get_value("graphics", "preset", 1), 0, 4)
		values = PRESETS[mini(preset, 3)].duplicate()
		for k in values:
			values[k] = c.get_value("graphics", k, values[k])
		for k in other:
			other[k] = c.get_value("other", k, other[k])
	else:
		preset = detect()
		values = PRESETS[preset].duplicate()
	apply.call_deferred()


## Встроенная видеокарта — «Среднее», отдельная — «Высокое».
static func detect() -> int:
	return 2 if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU else 1


func use_preset(i: int) -> void:
	preset = i
	if i < 4:
		values = PRESETS[i].duplicate()
	apply()


func set_value(key: String, value: Variant) -> void:
	if values.has(key):
		values[key] = value
		preset = PRESETS.find(values)
		if preset < 0:
			preset = 4
	else:
		other[key] = value
	apply()


func save() -> void:
	if Game.test_mode:
		return
	var c := ConfigFile.new()
	c.set_value("graphics", "preset", preset)
	for k in values:
		c.set_value("graphics", k, values[k])
	for k in other:
		c.set_value("other", k, other[k])
	c.save(FILE)


func apply() -> void:
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if values["scale"] < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = values["scale"]
	vp.fsr_sharpness = 0.3
	vp.msaa_3d = values["msaa"] as Viewport.MSAA
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if values["msaa"] == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.positional_shadow_atlas_size = [1024, 2048, 4096, 4096][clampi(values["shadows"] / 2, 0, 3)]
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW if values["shadows"] < 4 else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	RenderingServer.environment_set_volumetric_fog_volume_size(48 if values["fog"] == 1 else 96, 32 if values["fog"] == 1 else 64)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW if values["scale"] < 0.8 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50, 300)
	RenderingServer.environment_glow_set_use_bicubic_upscale(values["scale"] > 0.8)
	for w: WorldEnvironment in get_tree().get_nodes_in_group("world_env"):
		var e := w.environment
		e.ssao_enabled = values["ssao"]
		e.ssr_enabled = values["ssr"]
		e.ssil_enabled = values["ssil"]
		e.volumetric_fog_enabled = values["fog"] > 0
	_lights()
	for r in get_tree().get_nodes_in_group("rain"):
		r.call("set_density", values["rain"])
	Engine.max_fps = other["fps"]
	if DisplayServer.get_name() != "headless" and not Game.test_mode:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if other["vsync"] else DisplayServer.VSYNC_DISABLED)
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if other["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
	Sfx.set_volume("Master", other["master"])
	Sfx.set_volume("Music", other["music"])
	Sfx.set_volume("World", other["world"])
	changed.emit()


## Тени получают только самые важные лампы: порядок задаёт мета "shadow" у источника.
func _lights() -> void:
	var list := get_tree().get_nodes_in_group("shadow_light")
	list.sort_custom(func(a: Node, b: Node) -> bool: return a.get_meta("shadow", 9) < b.get_meta("shadow", 9))
	for i in list.size():
		(list[i] as Light3D).shadow_enabled = i < values["shadows"]
