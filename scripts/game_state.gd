extends Node
## Состояние игры: глава, флаги, доверие, последствия, журнал, документы, сохранение.

signal journal_changed
signal doc_found(id: String)

const SAVE_PATH := "user://lastline_save.cfg"
const SAVE_VERSION := 2
const ENDINGS := ["dembel", "smena", "soedinenie", "line13", "otchet", "proverka", "sryv"]

var chapter: int = 1
var trust := {"selezn": 0, "pogodin": 0, "unknown": 0}
var flags := {}
## {time, text, strange, cat}; cat: "service" | "personal" | "strange"
var journal: Array = []
var unlocked_endings: Array = []
var docs_found: Array = []
var evidence_marked: Array = []
var npc_talks := {}      # npc_id -> сколько раз говорили
var repairs := {}        # repair_id -> "ok" | "fail"
var clock_min := 22 * 60
var ch_start := 1200       # минуты суток, когда началась глава (первая установка часов)
var ch_start_ch := 0
var met := {}              # id -> true: вы уже видели этого человека
var step := 0   # индекс шага внутри главы (для продолжения)
var manual_save_chapter := 0
var cons: ConsequenceSystem


func _ready() -> void:
	cons = ConsequenceSystem.new()
	add_child(cons)
	cons.flags = flags


func reset() -> void:
	chapter = 1
	trust = {"selezn": 0, "pogodin": 0, "unknown": 0}
	flags = {}
	journal = []
	docs_found = []
	evidence_marked = []
	npc_talks = {}
	repairs = {}
	clock_min = 22 * 60
	ch_start = 1200
	ch_start_ch = 0
	met = {}
	step = 0
	cons.restore({})
	cons.values = {"discipline": 0, "suspicion": 0, "fatigue": 0, "composure": 100}
	cons.flags = flags
	journal_changed.emit()


## Сколько минут прошло с начала главы (по часам смены).
func mins_in_chapter(clock: int) -> int:
	if ch_start_ch != chapter:
		return 0
	return posmod(clock - ch_start, 1440)


func add_journal(time_str: String, text: String, strange: bool = false, cat: String = "") -> void:
	if cat == "":
		cat = "strange" if strange else "service"
	journal.append({"time": time_str, "text": text, "strange": strange, "cat": cat})
	journal_changed.emit()


func set_flag(key: String, value: bool = true) -> void:
	flags[key] = value


func has_flag(key: String) -> bool:
	return bool(flags.get(key, false))


func change_trust(who: String, delta: int) -> void:
	trust[who] = int(trust.get(who, 0)) + delta


func adjust(key: String, amount: int) -> int:
	return cons.adjust(key, amount)


func value(key: String) -> int:
	return int(cons.values.get(key, 0))


func find_doc(id: String) -> bool:
	if docs_found.has(id):
		return false
	docs_found.append(id)
	doc_found.emit(id)
	return true


func toggle_evidence(id: String) -> void:
	if evidence_marked.has(id):
		evidence_marked.erase(id)
	else:
		evidence_marked.append(id)


func note_talk(npc_id: String) -> int:
	npc_talks[npc_id] = int(npc_talks.get(npc_id, 0)) + 1
	return int(npc_talks[npc_id])


func unlock_ending(id: String) -> void:
	if not unlocked_endings.has(id):
		unlocked_endings.append(id)
	save_game()


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("save", "version", SAVE_VERSION)
	cfg.set_value("save", "chapter", chapter)
	cfg.set_value("save", "trust", trust)
	cfg.set_value("save", "flags", flags)
	cfg.set_value("save", "journal", journal)
	cfg.set_value("save", "endings", unlocked_endings)
	cfg.set_value("save", "docs", docs_found)
	cfg.set_value("save", "evidence", evidence_marked)
	cfg.set_value("save", "talks", npc_talks)
	cfg.set_value("save", "repairs", repairs)
	cfg.set_value("save", "clock", clock_min)
	cfg.set_value("save", "step", step)
	cfg.set_value("save", "ch_start", ch_start)
	cfg.set_value("save", "ch_start_ch", ch_start_ch)
	cfg.set_value("save", "met", met)
	cfg.set_value("save", "cons", cons.snapshot())
	cfg.save(SAVE_PATH)


func has_save() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var cfg := ConfigFile.new()
	return cfg.load(SAVE_PATH) == OK and int(cfg.get_value("save", "chapter", 1)) >= 1 and cfg.has_section_key("save", "version")


func load_game() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK or not cfg.has_section_key("save", "version"):
		return false
	chapter = clampi(int(cfg.get_value("save", "chapter", 1)), 1, 5)
	trust = cfg.get_value("save", "trust", trust)
	flags = cfg.get_value("save", "flags", {})
	journal = cfg.get_value("save", "journal", [])
	unlocked_endings = cfg.get_value("save", "endings", [])
	docs_found = cfg.get_value("save", "docs", [])
	evidence_marked = cfg.get_value("save", "evidence", [])
	npc_talks = cfg.get_value("save", "talks", {})
	repairs = cfg.get_value("save", "repairs", {})
	clock_min = int(cfg.get_value("save", "clock", 22 * 60))
	step = int(cfg.get_value("save", "step", 0))
	ch_start = int(cfg.get_value("save", "ch_start", 1200))
	ch_start_ch = int(cfg.get_value("save", "ch_start_ch", 0))
	met = cfg.get_value("save", "met", {})
	cons.restore(cfg.get_value("save", "cons", {}))
	cons.flags = flags
	for k in ["selezn", "pogodin", "unknown"]:
		if not trust.has(k):
			trust[k] = 0
	journal_changed.emit()
	return true


func load_endings_only() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		unlocked_endings = cfg.get_value("save", "endings", [])
