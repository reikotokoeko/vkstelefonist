extends Control
class_name RepairMinigame
## Универсальная мини-игра ремонта: последовательность диагностики, выбора детали и контрольной проверки.

signal completed(success: bool, repair_id: String)
signal closed

@export var repair_id := "ventilation"
@export var title_text := "НЕИСПРАВНОСТЬ ОБОРУДОВАНИЯ"
@export_multiline var description_text := "Определи неисправность и выбери подходящее действие."
@export var correct_action := "reseat"
@export var actions: Array[String] = ["reseat", "clean", "replace"]
@export var action_labels: Array[String] = ["Проверить разъём", "Очистить контакт", "Заменить узел"]

var _selected := -1
var _phase := 0
var _status: Label
var _buttons: VBoxContainer

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.88)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -220
	panel.offset_right = 220
	panel.offset_top = -145
	panel.offset_bottom = 145
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var heading := Label.new()
	heading.text = title_text
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var desc := Label.new()
	desc.text = description_text
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(desc)
	_status = Label.new()
	_status.text = "ЭТАП 1/2 — ДИАГНОСТИКА"
	column.add_child(_status)
	_buttons = VBoxContainer.new()
	column.add_child(_buttons)
	for i in actions.size():
		var b := Button.new()
		b.text = action_labels[i] if i < action_labels.size() else actions[i]
		b.pressed.connect(_choose.bind(i))
		_buttons.add_child(b)
	var close_button := Button.new()
	close_button.text = "ОТМЕНА"
	close_button.pressed.connect(func(): closed.emit(); queue_free())
	column.add_child(close_button)

func _choose(index: int) -> void:
	if _phase == 0:
		_selected = index
		_phase = 1
		_status.text = "ЭТАП 2/2 — КОНТРОЛЬНАЯ ПРОВЕРКА"
		for child in _buttons.get_children():
			if child is Button:
				child.disabled = true
		var check := Button.new()
		check.text = "ПРОВЕРИТЬ РЕЗУЛЬТАТ"
		check.pressed.connect(_finish)
		_buttons.add_child(check)

func _finish() -> void:
	var action := actions[_selected] if _selected >= 0 and _selected < actions.size() else ""
	var success := action == correct_action
	_status.text = "НЕИСПРАВНОСТЬ УСТРАНЕНА" if success else "ПРОВЕРКА НЕ ПРОЙДЕНА"
	completed.emit(success, repair_id)
	for child in _buttons.get_children():
		if child is Button:
			child.disabled = true
	var done := Button.new()
	done.text = "ЗАКРЫТЬ"
	done.pressed.connect(func(): closed.emit(); queue_free())
	_buttons.add_child(done)
