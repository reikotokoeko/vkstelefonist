extends Node
class_name ConsequenceSystem
## Отдельный слой последствий. Может жить рядом с GameState и сохранять значения через его ConfigFile.

signal value_changed(key: String, value: int)
signal consequence_triggered(id: String)

var values := {"discipline": 0, "suspicion": 0, "fatigue": 0, "composure": 100}
var flags: Dictionary = {}

func adjust(key: String, amount: int) -> int:
	var old := int(values.get(key, 0))
	var value := old + amount
	if key == "composure" or key == "fatigue":
		value = clampi(value, 0, 100)
	else:
		value = clampi(value, -100, 100)
	values[key] = value
	value_changed.emit(key, value)
	return value

func set_flag(id: String, enabled := true) -> void:
	flags[id] = enabled

func has_flag(id: String) -> bool:
	return bool(flags.get(id, false))

func apply_choice(choice_id: String, effects: Dictionary) -> void:
	for key in effects:
		adjust(str(key), int(effects[key]))
	set_flag("choice_" + choice_id)

func evaluate_outcome() -> String:
	if has_flag("protected_operator") and int(values.composure) > 35:
		return "quiet_exit"
	if int(values.suspicion) >= 45:
		return "investigation"
	if int(values.composure) <= 15:
		return "breakdown"
	if has_flag("line_13_answered"):
		return "unknown_line"
	return "standard"

func snapshot() -> Dictionary:
	# флаги живут в GameState.flags (общий словарь), здесь только числа
	return {"values": values.duplicate(true)}

func restore(data: Dictionary) -> void:
	values = data.get("values", {"discipline": 0, "suspicion": 0, "fatigue": 0, "composure": 100}).duplicate(true)
	for key in values:
		value_changed.emit(str(key), int(values[key]))
