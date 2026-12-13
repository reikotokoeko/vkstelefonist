extends Control
## Интерфейс: диалоги, экран-заставка, выбор, журнал, кнопки, постэффект, осмотр помещения.

const WorldScript := preload("res://scripts/world.gd")
const BoardScript := preload("res://scripts/board.gd")
const Story := preload("res://scripts/story.gd")
const POST := preload("res://shaders/post.gdshader")
const FONT := preload("res://assets/fonts/PressStart2P-Regular.ttf")

signal tapped
signal choice_made(index: int)
signal journal_closed

var world
var board
var ui: Control
var dlg: PanelContainer
var dlg_name: Label
var dlg_text: Label
var dlg_arrow: Label
var tap_catcher: Control
var choice_box: VBoxContainer
var narr_panel: ColorRect
var narr_label: Label
var journal_panel: PanelContainer
var journal_list: VBoxContainer
var hud: HBoxContainer
var btn_look: Button
var btn_journal: Button
var clock_label: Label
var hint_label: Label
var post_mat: ShaderMaterial

var clock_min := 22 * 60
var busy := false
var look_mode := false
var waiting_line := -1
var _typing := false
var _skip_type := false
var _dragging := false
var _drag_moved := 0.0

const C_TEXT := Color(0.93, 0.9, 0.6)   # кремово-жёлтый, как в Fears to Fathom
const C_BRASS := Color(0.85, 0.72, 0.35)
const C_RED := Color(0.95, 0.3, 0.25)


# ---------- построение интерфейса ----------

func build_scene() -> void:
	var pf: FontFile = FONT
	pf.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	pf.hinting = TextServer.HINTING_NONE
	pf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	var th := Theme.new()
	th.default_font = pf
	th.default_font_size = 8
	theme = th
	mouse_filter = Control.MOUSE_FILTER_STOP
	world = WorldScript.new()
	add_child(world)

	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)

	board = BoardScript.new()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(board)

	# подсказка и часы
	hint_label = _label("", 11, C_BRASS)
	hint_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint_label.offset_top = -66
	hint_label.offset_bottom = -40
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hint_label)

	clock_label = _label("", 12, Color(0.8, 0.35, 0.3))
	clock_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clock_label.offset_left = -70
	clock_label.offset_top = 8
	clock_label.offset_right = -8
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(clock_label)

	# кнопки HUD
	hud = HBoxContainer.new()
	hud.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hud.offset_left = 8
	hud.offset_top = -34
	hud.offset_bottom = -6
	hud.offset_right = 320
	hud.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.add_theme_constant_override("separation", 8)
	ui.add_child(hud)
	btn_journal = _button("ЖУРНАЛ")
	btn_journal.pressed.connect(open_journal)
	hud.add_child(btn_journal)
	btn_look = _button("ОСМОТРЕТЬСЯ")
	btn_look.pressed.connect(func(): set_look(not look_mode))
	hud.add_child(btn_look)

	# перехват касаний для диалогов
	tap_catcher = Control.new()
	tap_catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tap_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	tap_catcher.visible = false
	tap_catcher.gui_input.connect(_on_catcher_input)
	ui.add_child(tap_catcher)

	# диалоговая панель
	dlg = PanelContainer.new()
	dlg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dlg.offset_left = 8
	dlg.offset_right = -8
	dlg.offset_top = -92
	dlg.offset_bottom = -6
	dlg.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dlg.add_theme_stylebox_override("panel", _style(Color(0.0, 0.0, 0.0, 0.5), Color(0, 0, 0, 0)))
	dlg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dlg.visible = false
	ui.add_child(dlg)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	dlg.add_child(vb)
	dlg_name = _label("", 12, C_BRASS)
	vb.add_child(dlg_name)
	dlg_text = _label("", 12, C_TEXT)
	dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dlg_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(dlg_text)
	dlg_arrow = _label("▼", 10, C_BRASS)
	dlg_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dlg_arrow.visible = false
	vb.add_child(dlg_arrow)

	# выбор
	choice_box = VBoxContainer.new()
	choice_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	choice_box.offset_left = 110
	choice_box.offset_right = -20
	choice_box.offset_top = -170
	choice_box.offset_bottom = -22
	choice_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	choice_box.alignment = BoxContainer.ALIGNMENT_END
	choice_box.add_theme_constant_override("separation", 4)
	choice_box.visible = false
	ui.add_child(choice_box)

	_build_journal()
	_build_narr()
	_build_post()


func _build_narr() -> void:
	narr_panel = ColorRect.new()
	narr_panel.color = Color(0, 0, 0, 1)
	narr_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	narr_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	narr_panel.visible = false
	narr_panel.gui_input.connect(_on_catcher_input)
	ui.add_child(narr_panel)
	narr_label = _label("", 16, C_TEXT)
	narr_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	narr_label.offset_left = 40
	narr_label.offset_right = -40
	narr_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	narr_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	narr_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	narr_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	narr_panel.add_child(narr_label)


func _build_journal() -> void:
	journal_panel = PanelContainer.new()
	journal_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	journal_panel.offset_left = 40
	journal_panel.offset_right = -40
	journal_panel.offset_top = 14
	journal_panel.offset_bottom = -14
	journal_panel.add_theme_stylebox_override("panel", _style(Color(0.8, 0.75, 0.6), Color(0.35, 0.25, 0.15)))
	journal_panel.visible = false
	ui.add_child(journal_panel)
	var vb := VBoxContainer.new()
	journal_panel.add_child(vb)
	var title := _label("ЖУРНАЛ СМЕН", 13, Color(0.25, 0.15, 0.1))
	vb.add_child(title)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	journal_list = VBoxContainer.new()
	journal_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_list.add_theme_constant_override("separation", 4)
	sc.add_child(journal_list)
	var close := _button("ЗАКРЫТЬ")
	close.pressed.connect(close_journal)
	vb.add_child(close)


func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = POST
	rect.material = post_mat
	layer.add_child(rect)


# ---------- мелкие помощники ----------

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


## Пиксельный шрифт чёток на кратных 8: мелкий текст 8, заголовки 16/24.
static func fs(size: int) -> int:
	return 8 if size < 15 else (16 if size < 24 else 24)


func body_size() -> int:
	return 8 if Settings.text_scale < 1.1 else (10 if Settings.text_scale < 1.3 else 12)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs(size))
	if color.get_luminance() > 0.4:
		l.add_theme_constant_override("outline_size", 2)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 8)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_BRASS)
	b.add_theme_color_override("font_pressed_color", C_BRASS)
	b.add_theme_stylebox_override("normal", _style(Color(0.05, 0.07, 0.05, 0.92), Color(0.4, 0.38, 0.28)))
	b.add_theme_stylebox_override("hover", _style(Color(0.1, 0.12, 0.08, 0.95), C_BRASS))
	b.add_theme_stylebox_override("pressed", _style(Color(0.16, 0.14, 0.06, 0.95), C_BRASS))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.custom_minimum_size = Vector2(0, 24)
	b.pressed.connect(func(): Sfx.play("ui_click", -6.0))
	return b


func clock_str() -> String:
	var m := clock_min % (24 * 60)
	return "%02d:%02d" % [m / 60, m % 60]


func set_clock(v: String) -> void:
	var parts := v.split(":")
	clock_min = int(parts[0]) * 60 + int(parts[1])
	clock_label.text = clock_str()


func advance_clock(minutes: int) -> void:
	clock_min += minutes
	clock_label.text = clock_str()


func glitch(amount: float, time: float = 0.6) -> void:
	var tw := create_tween()
	tw.tween_property(post_mat, "shader_parameter/glitch", amount, 0.05)
	tw.tween_property(post_mat, "shader_parameter/glitch", 0.0, time)


func update_hud() -> void:
	hud.visible = not busy
	btn_look.text = "К ПУЛЬТУ" if look_mode else "ОСМОТРЕТЬСЯ"
	if waiting_line > 0 and look_mode:
		btn_look.text = "К ПУЛЬТУ (ВЫЗОВ!)"


func set_look(on: bool) -> void:
	look_mode = on
	board.visible = not on
	hint_label.visible = not on
	if on:
		world.enable_free_look()
	else:
		world.focus_board()
	update_hud()


# ---------- ввод ----------

func _on_catcher_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _typing:
			_skip_type = true
		else:
			tapped.emit()


func _gui_input(event: InputEvent) -> void:
	if not look_mode or busy:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_drag_moved = 0.0
		else:
			_dragging = false
			if _drag_moved < 10.0:
				on_world_tap(event.position)
	elif event is InputEventMouseMotion and _dragging:
		_drag_moved += event.relative.length()
		world.drag_look(event.relative)


func on_world_tap(_pos: Vector2) -> void:
	pass  # переопределяется в main.gd


# ---------- диалоги ----------

func _speaker_color(who: String) -> Color:
	match who:
		"Ковалёв", "Ковалёв (за стеной)":
			return Color(0.88, 0.8, 0.5)
		"Орлов":
			return Color(0.6, 0.8, 0.92)
		"Неизвестный", "Голос":
			return C_RED
		"Вы", "Ваш голос":
			return Color(0.7, 0.92, 0.7)
		"":
			return Color(0.6, 0.6, 0.55)
	return C_BRASS


var sl_dbg := ""


func show_line(who: String, text: String, strange: bool = false) -> void:
	sl_dbg = "start:" + text.left(12)
	tap_catcher.visible = true
	dlg.visible = true
	dlg_name.text = who
	dlg_name.add_theme_color_override("font_color", _speaker_color(who))
	dlg_text.text = text
	dlg_text.visible_characters = 0
	dlg_text.add_theme_color_override("font_color", C_RED if strange else (Color(0.72, 0.7, 0.55) if who == "" else C_TEXT))
	dlg_arrow.visible = false
	dlg_text.add_theme_font_size_override("font_size", body_size())
	dlg_name.add_theme_font_size_override("font_size", 8)
	if strange:
		GameState.adjust("composure", -2)
		glitch(0.9, 0.5)
		Sfx.play("static", -14.0)
	var voice := "" if who == "" else Story.voice_for(who)
	_typing = true
	_skip_type = false
	var n := text.length()
	var i := 0
	while i < n:
		if _skip_type:
			break
		i += 1
		dlg_text.visible_characters = i
		if voice != "" and i % 3 == 0 and text[i - 1] != " ":
			Sfx.voice(voice)
		await get_tree().create_timer(0.028).timeout
	dlg_text.visible_characters = -1
	_typing = false
	_skip_type = false
	dlg_arrow.visible = true
	sl_dbg = "wait_tap:" + text.left(12)
	await tapped
	sl_dbg = "done"
	dlg_arrow.visible = false


func say(lines: Array) -> void:
	busy = true
	update_hud()
	for l in lines:
		await show_line(l[0], l[1], l.size() > 2)
	dlg.visible = false
	tap_catcher.visible = false


func narr(text: String) -> void:
	busy = true
	update_hud()
	narr_label.text = text
	narr_panel.modulate.a = 0.0
	narr_panel.visible = true
	var tw := create_tween()
	tw.tween_property(narr_panel, "modulate:a", 1.0, 0.6)
	await tw.finished
	await tapped
	var tw2 := create_tween()
	tw2.tween_property(narr_panel, "modulate:a", 0.0, 0.5)
	await tw2.finished
	narr_panel.visible = false


func choose(options: Array) -> int:
	busy = true
	update_hud()
	for c in choice_box.get_children():
		c.queue_free()
	var head := _label("...", 8, C_TEXT)
	choice_box.add_child(head)
	var markers: Array = []
	for i in options.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var mk := _label("", 8, Color(1, 1, 1))
		mk.custom_minimum_size = Vector2(10, 0)
		markers.append(mk)
		row.add_child(mk)
		var b := Button.new()
		b.text = String(options[i])
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 20)
		b.add_theme_font_size_override("font_size", body_size())
		b.add_theme_constant_override("outline_size", 2)
		b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		for col in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(col, C_TEXT)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_entered.connect(func():
			for k in markers.size():
				markers[k].text = "■" if k == i else "")
		b.button_down.connect(func():
			for k in markers.size():
				markers[k].text = "■" if k == i else "")
		b.pressed.connect(func():
			Sfx.play("ui_click", -6.0)
			choice_made.emit(i))
		row.add_child(b)
		choice_box.add_child(row)
	if not markers.is_empty():
		markers[mini(1, markers.size() - 1)].text = "■"
	choice_box.visible = true
	var idx: int = await choice_made
	choice_box.visible = false
	for c in choice_box.get_children():
		c.queue_free()
	return idx


# ---------- журнал ----------

func open_journal() -> void:
	for c in journal_list.get_children():
		c.queue_free()
	if GameState.journal.is_empty():
		journal_list.add_child(_label("Записей пока нет.", 12, Color(0.3, 0.2, 0.15)))
	for e in GameState.journal:
		var l := _label("%s  %s" % [e.time, e.text], 12, Color(0.55, 0.12, 0.1) if e.strange else Color(0.12, 0.1, 0.2))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		journal_list.add_child(l)
	Sfx.play("page", -4.0)
	journal_panel.visible = true
	board.enabled = false


func close_journal() -> void:
	journal_panel.visible = false
	board.enabled = true
	journal_closed.emit()
