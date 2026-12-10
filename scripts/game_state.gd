extends Node
## Состояние игры: глава, флаги, доверие, журнал смен, сохранение.

signal journal_changed

const SAVE_PATH := "user://lastline_save.cfg"

var chapter: int = 1
var trust := {"kovalev": 0, "orlov": 0, "unknown": 0}
var flags := {}
var journal: Array = []  # {time: String, text: String, strange: bool}
var unlocked_endings: Array = []


func reset() -> void:
	chapter = 1
	trust = {"kovalev": 0, "orlov": 0, "unknown": 0}
	flags = {}
	journal = []
	journal_changed.emit()


func add_journal(time_str: String, text: String, strange: bool = false) -> void:
	journal.append({"time": time_str, "text": text, "strange": strange})
	journal_changed.emit()


func set_flag(key: String, value: bool = true) -> void:
	flags[key] = value


func has_flag(key: String) -> bool:
	return bool(flags.get(key, false))


func change_trust(who: String, delta: int) -> void:
	trust[who] = int(trust.get(who, 0)) + delta


func unlock_ending(id: String) -> void:
	if not unlocked_endings.has(id):
		unlocked_endings.append(id)
	save_game()


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("save", "chapter", chapter)
	cfg.set_value("save", "trust", trust)
	cfg.set_value("save", "flags", flags)
	cfg.set_value("save", "journal", journal)
	cfg.set_value("save", "endings", unlocked_endings)
	cfg.save(SAVE_PATH)


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func load_game() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	chapter = int(cfg.get_value("save", "chapter", 1))
	trust = cfg.get_value("save", "trust", trust)
	flags = cfg.get_value("save", "flags", {})
	journal = cfg.get_value("save", "journal", [])
	unlocked_endings = cfg.get_value("save", "endings", [])
	journal_changed.emit()
	return true


func load_endings_only() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		unlocked_endings = cfg.get_value("save", "endings", [])
