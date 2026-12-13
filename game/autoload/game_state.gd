extends Node
## Global settings singleton: graphics preset, audio toggles and persistent
## preferences. Kept intentionally tiny and dependency-free so it loads before
## any scene and works on a low-end Android device.

signal settings_changed

const SAVE_PATH := "user://sandstorm_settings.cfg"

var graphics_preset: int = 1 # 0 Low, 1 Medium, 2 High
var master_volume: float = 0.8
var fx_volume: float = 0.8
var show_fps: bool = false
var last_map: String = "dunes"
var last_faction: String = "usa"
var last_difficulty: String = "normal"


func _ready() -> void:
	_load()
	_apply()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	graphics_preset = int(cfg.get_value("video", "preset", graphics_preset))
	master_volume = float(cfg.get_value("audio", "master", master_volume))
	fx_volume = float(cfg.get_value("audio", "fx", fx_volume))
	show_fps = bool(cfg.get_value("video", "fps", show_fps))
	last_map = String(cfg.get_value("match", "map", last_map))
	last_faction = String(cfg.get_value("match", "faction", last_faction))
	last_difficulty = String(cfg.get_value("match", "difficulty", last_difficulty))


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "preset", graphics_preset)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "fx", fx_volume)
	cfg.set_value("video", "fps", show_fps)
	cfg.set_value("match", "map", last_map)
	cfg.set_value("match", "faction", last_faction)
	cfg.set_value("match", "difficulty", last_difficulty)
	cfg.save(SAVE_PATH)


func set_graphics_preset(value: int) -> void:
	graphics_preset = clampi(value, 0, 2)
	_apply()
	save()
	settings_changed.emit()


func _apply() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	# Low preset cuts shadows and reduces the 3D scale; medium keeps a cheap
	# shadow map; high enables full shadows and higher resolution.
	match graphics_preset:
		0:
			vp.scaling_3d_scale = 0.68
			vp.msaa_3d = Viewport.MSAA_DISABLED
		1:
			vp.scaling_3d_scale = 0.85
			vp.msaa_3d = Viewport.MSAA_DISABLED
		_:
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X
	var master := AudioServer.get_bus_index("Master")
	if master >= 0:
		AudioServer.set_bus_volume_db(master, linear_to_db(maxf(master_volume, 0.0001)))
