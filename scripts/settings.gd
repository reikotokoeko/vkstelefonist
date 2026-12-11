extends Node
## Настройки: громкость по шинам, чувствительность, размер текста, качество. Хранятся в user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"
const BUSES := ["Ambience", "Effects", "Voices", "Music"]

var vol := {"Master": 1.0, "Ambience": 1.0, "Effects": 1.0, "Voices": 1.0, "Music": 1.0}
var sensitivity := 1.0
var text_scale := 1.0
var quality := 1   # 0 низкое, 1 среднее, 2 высокое


func _ready() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in vol.keys():
		vol[k] = clampf(float(cfg.get_value("audio", k, 1.0)), 0.0, 1.0)
	sensitivity = clampf(float(cfg.get_value("input", "sensitivity", 1.0)), 0.4, 2.5)
	text_scale = clampf(float(cfg.get_value("ui", "text_scale", 1.0)), 0.8, 1.6)
	quality = clampi(int(cfg.get_value("video", "quality", 1)), 0, 2)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in vol.keys():
		cfg.set_value("audio", k, vol[k])
	cfg.set_value("input", "sensitivity", sensitivity)
	cfg.set_value("ui", "text_scale", text_scale)
	cfg.set_value("video", "quality", quality)
	cfg.save(PATH)


func apply() -> void:
	for k in vol.keys():
		var i := AudioServer.get_bus_index(k)
		if i != -1:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(vol[k], 0.0001)))
			AudioServer.set_bus_mute(i, vol[k] <= 0.001)
	changed.emit()
