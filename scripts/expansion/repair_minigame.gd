extends Control
class_name RepairMinigame
## Абстрактные ремонтные головоломки (условные детали, не инструкции к реальной технике).
## kind: power | contacts | indication | noise | pattern. Варианты неисправностей случайные.

signal completed(success: bool, repair_id: String)
signal closed

@export var repair_id := "power"
@export var kind := "power"
@export var title_text := "НЕИСПРАВНОСТЬ ОБОРУДОВАНИЯ"
@export_multiline var description_text := ""

const C_TEXT := Color(0.86, 0.86, 0.78)
const C_BRASS := Color(0.85, 0.72, 0.35)

var _rng := RandomNumberGenerator.new()
var _status: Label
var _area: VBoxContainer
var _attempts := 0
var _max_attempts := 3
var _done := false
var _hint_btn: Button
var _hints_used := 0
var _hint_cb: Callable
# power
var _weights: Array = []
var _on: Array = []
var _target := 0
var _sum_label: Label
var _power_btns: Array = []
var _hint_idx := -1
# contacts
var _dirty: Array = []
var _probed: Array = []
var _cleaned: Array = []
var _tool := "probe"
var _contact_btns: Array = []
var _errors := 0
# indication
var _fault := 0
var _readings := {}
var _ind_info: Label
# noise
var _coarse: HSlider
var _fine: HSlider
var _c_goal := 0.0
var _f_goal := 0.0
var _noise_bar: ProgressBar
var _locks := 0
# pattern
var _seq: Array = []
var _input: Array = []
var _lamp_btns: Array = []
var _showing := false
const LAMP_COL := [Color(0.9, 0.25, 0.2), Color(0.3, 0.8, 0.3), Color(0.3, 0.5, 0.95), Color(0.95, 0.8, 0.25)]


func _ready() -> void:
	_rng.randomize()
	_build_ui()
	match kind:
		"power": _setup_power()
		"contacts": _setup_contacts()
		"indication": _setup_indication()
		"noise": _setup_noise()
		"pattern": _setup_pattern()


func _style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


func _btn(text: String, min_h := 34.0) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_BRASS)
	b.add_theme_color_override("font_pressed_color", C_BRASS)
	b.add_theme_stylebox_override("normal", _style(Color(0.05, 0.07, 0.05, 0.95), Color(0.4, 0.38, 0.28)))
	b.add_theme_stylebox_override("hover", _style(Color(0.1, 0.12, 0.08, 0.95), C_BRASS))
	b.add_theme_stylebox_override("pressed", _style(Color(0.16, 0.14, 0.06, 0.95), C_BRASS))
	b.add_theme_stylebox_override("disabled", _style(Color(0.03, 0.03, 0.03, 0.9), Color(0.2, 0.2, 0.18)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.custom_minimum_size = Vector2(0, min_h)
	b.pressed.connect(func(): Sfx.play("ui_click", -6.0))
	return b


func _lbl(text: String, size := 12, col := C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.9)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = 10
	panel.offset_bottom = -10
	panel.add_theme_stylebox_override("panel", _style(Color(0.03, 0.04, 0.03, 0.97), Color(0.45, 0.42, 0.3)))
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	var h := _lbl(title_text, 13, C_BRASS)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(h)
	col.add_child(_lbl(description_text, 11, Color(0.7, 0.7, 0.64)))
	_status = _lbl("", 12, Color(0.6, 0.85, 0.6))
	col.add_child(_status)
	_area = VBoxContainer.new()
	_area.add_theme_constant_override("separation", 6)
	_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_area)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	_hint_btn = _btn("ПОДСКАЗКА")
	_hint_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_btn.pressed.connect(_on_hint)
	row.add_child(_hint_btn)
	var cancel := _btn("ОТОЙТИ")
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close)
	row.add_child(cancel)


func _close() -> void:
	closed.emit()
	queue_free()


func _finish(ok: bool) -> void:
	if _done:
		return
	_done = true
	_status.text = "НЕИСПРАВНОСТЬ УСТРАНЕНА." if ok else "ЗАЩИТА СРАБОТАЛА. Нужно вернуться позже."
	_status.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6) if ok else Color(0.95, 0.4, 0.3))
	Sfx.play("relay_click" if ok else "error_buzz", -4.0)
	completed.emit(ok, repair_id)
	for c in _area.get_children():
		if c is Button:
			c.disabled = true
	_hint_btn.disabled = true
	var done := _btn("ЗАКРЫТЬ")
	done.pressed.connect(_close)
	_area.add_child(done)


func _fail_attempt(msg: String) -> void:
	_attempts += 1
	_status.add_theme_color_override("font_color", Color(0.95, 0.5, 0.35))
	Sfx.play("error_buzz", -8.0)
	if _attempts >= _max_attempts:
		_finish(false)
	else:
		_status.text = "%s Попыток осталось: %d" % [msg, _max_attempts - _attempts]


func _on_hint() -> void:
	_hints_used += 1
	if _hint_cb.is_valid():
		_hint_cb.call()


# ---------- 1. питание ----------

func _setup_power() -> void:
	var pool := [1, 2, 3, 4, 5, 6, 7, 8, 9]
	pool.shuffle()
	_weights = pool.slice(0, 4)
	_on = [false, false, false, false]
	var idxs := [0, 1, 2, 3]
	idxs.shuffle()
	var k := _rng.randi_range(2, 3)
	_target = 0
	for i in k:
		_target += _weights[idxs[i]]
	_hint_idx = idxs[0]
	_max_attempts = 4
	_status.text = "Нужное напряжение: %d В. Тумблеры подают разное напряжение." % _target
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	_area.add_child(grid)
	for i in 4:
		var b := _btn("К%d  +%d В\nВЫКЛ" % [i + 1, _weights[i]], 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_toggle_power.bind(i))
		grid.add_child(b)
		_power_btns.append(b)
	_sum_label = _lbl("На выходе: 0 В", 13, C_BRASS)
	_area.add_child(_sum_label)
	var go := _btn("ПОДАТЬ ПИТАНИЕ")
	go.pressed.connect(_power_go)
	_area.add_child(go)
	_hint_cb = func():
		if _hints_used > 2:
			_status.text = "Подсказка: «К%d» точно нужен." % (_hint_idx + 1)
		else:
			_status.text = "Подсказка: сумма из %s тумблеров." % ("двух" if _count_target() == 2 else "трёх")


func _count_target() -> int:
	for a in 4:
		if _weights[a] == _target:
			return 1
	for a in 4:
		for b in range(a + 1, 4):
			if _weights[a] + _weights[b] == _target:
				return 2
	return 3


func _toggle_power(i: int) -> void:
	_on[i] = not _on[i]
	_power_btns[i].text = "К%d  +%d В\n%s" % [i + 1, _weights[i], "ВКЛ" if _on[i] else "ВЫКЛ"]
	var s := 0
	for j in 4:
		if _on[j]:
			s += _weights[j]
	_sum_label.text = "На выходе: %d В" % s


func _power_go() -> void:
	var s := 0
	for j in 4:
		if _on[j]:
			s += _weights[j]
	if s == _target:
		_finish(true)
	elif s > _target:
		_fail_attempt("Перегрузка: %d В." % s)
	else:
		_fail_attempt("Недостаточно: %d В." % s)


# ---------- 2. контакты ----------

func _setup_contacts() -> void:
	var n := 6
	var all := [0, 1, 2, 3, 4, 5]
	all.shuffle()
	_dirty = all.slice(0, _rng.randi_range(2, 3))
	_probed = []
	_cleaned = []
	_max_attempts = 2
	_status.text = "Зондом измерь сопротивление, затем очисти только окисленные."
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_area.add_child(row)
	var bp := _btn("ЗОНД")
	bp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bp.pressed.connect(func(): _tool = "probe"; _status.text = "Инструмент: зонд.")
	row.add_child(bp)
	var bc := _btn("ЧИСТКА")
	bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bc.pressed.connect(func(): _tool = "clean"; _status.text = "Инструмент: чистка. Чистый контакт можно испортить.")
	row.add_child(bc)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_area.add_child(grid)
	for i in n:
		var b := _btn("К%d\n?" % (i + 1), 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_contact.bind(i))
		grid.add_child(b)
		_contact_btns.append(b)
	var fin := _btn("ЗАВЕРШИТЬ ПРОВЕРКУ")
	fin.pressed.connect(_contacts_done)
	_area.add_child(fin)
	_hint_cb = func():
		var pick: int = _dirty[_rng.randi() % _dirty.size()]
		_status.text = "Подсказка: проверь контакт К%d." % (pick + 1)


func _contact(i: int) -> void:
	if _tool == "probe":
		if not _probed.has(i):
			_probed.append(i)
		var dirty: bool = _dirty.has(i) and not _cleaned.has(i)
		_contact_btns[i].text = "К%d\n%d Ом" % [i + 1, (_rng.randi_range(420, 560) if dirty else _rng.randi_range(8, 16))]
	else:
		if _dirty.has(i) and not _cleaned.has(i):
			_cleaned.append(i)
			_contact_btns[i].text = "К%d\nочищен" % (i + 1)
			Sfx.play("relay_click", -8.0)
		else:
			_errors += 1
			_contact_btns[i].text = "К%d\nпотёрт" % (i + 1)
			_fail_attempt("Чистый контакт повреждён.")


func _contacts_done() -> void:
	if _cleaned.size() == _dirty.size():
		_finish(true)
	else:
		_fail_attempt("Остались окисленные контакты.")


# ---------- 3. индикация ----------

const PARTS := ["Предохранитель", "Лампа", "Проводка", "Гнездо"]


func _setup_indication() -> void:
	_fault = _rng.randi_range(0, 3)
	_max_attempts = 2
	_status.text = "Измеряй напряжение в точках T0–T4, затем замени виновный элемент."
	_ind_info = _lbl("Цепь: T0 → [предохранитель] → T1 → [лампа] → T2 → [проводка] → T3 → [гнездо] → T4", 11, Color(0.7, 0.75, 0.65))
	_area.add_child(_ind_info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_area.add_child(row)
	for i in 5:
		var b := _btn("T%d" % i, 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_measure.bind(i, b))
		row.add_child(b)
	_area.add_child(_lbl("Заменить:", 11, C_BRASS))
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 4)
	_area.add_child(row2)
	for i in 4:
		var b := _btn(PARTS[i], 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_replace.bind(i))
		row2.add_child(b)
	_hint_cb = func():
		_status.text = "Подсказка: напряжение пропадает сразу за виновником."


func _measure(i: int, b: Button) -> void:
	# напряжение есть до неисправного элемента включительно по узлам, дальше 0
	var v := 12 if i <= _fault else 0
	b.text = "T%d\n%d В" % [i, v]
	Sfx.play("relay_click", -10.0)


func _replace(i: int) -> void:
	if i == _fault:
		_finish(true)
	else:
		_fail_attempt("Замена «%s» не помогла." % PARTS[i])


# ---------- 4. помехи ----------

func _setup_noise() -> void:
	_c_goal = _rng.randf_range(15.0, 85.0)
	_f_goal = _rng.randf_range(15.0, 85.0)
	_max_attempts = 8
	_status.text = "Подстрой грубо и точно: шум должен упасть ниже 10%."
	_area.add_child(_lbl("Грубая настройка", 11, C_BRASS))
	_coarse = HSlider.new()
	_coarse.min_value = 0
	_coarse.max_value = 100
	_coarse.step = 1
	_coarse.custom_minimum_size = Vector2(0, 30)
	_coarse.value_changed.connect(func(_v): _update_noise())
	_area.add_child(_coarse)
	_area.add_child(_lbl("Точная настройка", 11, C_BRASS))
	_fine = HSlider.new()
	_fine.min_value = 0
	_fine.max_value = 100
	_fine.step = 1
	_fine.custom_minimum_size = Vector2(0, 30)
	_fine.value_changed.connect(func(_v): _update_noise())
	_area.add_child(_fine)
	_noise_bar = ProgressBar.new()
	_noise_bar.max_value = 100
	_noise_bar.custom_minimum_size = Vector2(0, 22)
	_area.add_child(_noise_bar)
	var lock := _btn("ЗАФИКСИРОВАТЬ")
	lock.pressed.connect(_noise_lock)
	_area.add_child(lock)
	_update_noise()
	_hint_cb = func():
		_status.text = "Подсказка: грубая — около %d, точная — около %d." % [int(round(_c_goal / 10.0) * 10), int(round(_f_goal / 10.0) * 10)]


func _noise_level() -> float:
	var dc := absf(_coarse.value - _c_goal)
	var df := absf(_fine.value - _f_goal)
	return clampf(dc * 1.1 + df * 0.5, 0.0, 100.0)


func _update_noise() -> void:
	_noise_bar.value = _noise_level()
	Sfx.play("static", -30.0 + (100.0 - _noise_bar.value) * -0.1, 1.0 + _noise_bar.value * 0.004)


func _noise_lock() -> void:
	if _noise_level() < 10.0:
		_finish(true)
	else:
		_fail_attempt("Шум %d%%." % int(_noise_level()))


# ---------- 5. последовательность ----------

func _setup_pattern() -> void:
	_max_attempts = 3
	var n := _rng.randi_range(4, 5)
	for i in n:
		_seq.append(_rng.randi_range(0, 3))
	_status.text = "Запомни последовательность индикаторов и повтори."
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_area.add_child(row)
	for i in 4:
		var b := _btn("●", 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_color_override("font_color", LAMP_COL[i])
		b.pressed.connect(_lamp_input.bind(i))
		row.add_child(b)
		_lamp_btns.append(b)
	var show := _btn("ПОКАЗАТЬ ЕЩЁ РАЗ")
	show.pressed.connect(_show_seq)
	_area.add_child(show)
	_hint_cb = func(): _show_seq()
	_show_seq.call_deferred()


func _flash(i: int) -> void:
	var b: Button = _lamp_btns[i]
	b.add_theme_stylebox_override("normal", _style(LAMP_COL[i] * 0.7, LAMP_COL[i]))
	Sfx.play("relay_click", -8.0, 0.8 + i * 0.15)
	await get_tree().create_timer(0.4).timeout
	b.add_theme_stylebox_override("normal", _style(Color(0.05, 0.07, 0.05, 0.95), Color(0.4, 0.38, 0.28)))
	await get_tree().create_timer(0.15).timeout


func _show_seq() -> void:
	if _showing or _done:
		return
	_showing = true
	_input.clear()
	_status.text = "Смотри…"
	for s in _seq:
		if not is_inside_tree():
			return
		await _flash(s)
	_showing = false
	_status.text = "Теперь повтори."


func _lamp_input(i: int) -> void:
	if _showing or _done:
		return
	_flash(i)
	_input.append(i)
	var k := _input.size() - 1
	if _input[k] != _seq[k]:
		_fail_attempt("Не та последовательность.")
		if not _done:
			await get_tree().create_timer(0.8).timeout
			_show_seq()
	elif _input.size() == _seq.size():
		_finish(true)
