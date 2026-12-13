extends Control
## Сенсорное управление для прогулки: стик слева, свайп камеры справа, крупные кнопки.
## Работает на сырых событиях касаний (мультитач), на ПК мышь превращается в касания проектом.

signal interact_pressed
signal desk_pressed
signal journal_pressed
signal pause_pressed

var player
var active := false
var call_alert := false
var prompt := ""
var prompt_locked := false
var sprint_on := false

var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _look_id := -1
var _btn_id := {}   # touch index -> имя кнопки
var _t := 0.0
const STICK_R := 44.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_active(on: bool) -> void:
	active = on
	visible = on
	if not on:
		_release_all()


func _release_all() -> void:
	_stick_id = -1
	_look_id = -1
	_btn_id.clear()
	sprint_on = false
	if player:
		player.set_touch_move(Vector2.ZERO)
		player.set_sprint(false)


func _rects() -> Dictionary:
	var s := size
	return {
		"interact": Rect2(s.x - 96, s.y - 96, 84, 84),
		"sprint": Rect2(s.x - 170, s.y - 70, 60, 58),
		"desk": Rect2(8, 6, 96, 34),
		"journal": Rect2(110, 6, 80, 34),
		"pause": Rect2(s.x - 128, 6, 56, 34),
	}


func _btn_at(p: Vector2) -> String:
	var r := _rects()
	for k in r.keys():
		if (r[k] as Rect2).grow(6.0).has_point(p):
			return k
	return ""


func _input(event: InputEvent) -> void:
	if not active or player == null:
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			var b := _btn_at(p)
			if b != "":
				_btn_id[event.index] = b
				_press(b, true)
			elif p.x < size.x * 0.42 and p.y > size.y * 0.25 and _stick_id == -1:
				_stick_id = event.index
				_stick_origin = p
				_stick_pos = p
			elif _look_id == -1 and p.x >= size.x * 0.42:
				_look_id = event.index
		else:
			if _btn_id.has(event.index):
				_press(_btn_id[event.index], false)
				_btn_id.erase(event.index)
			if event.index == _stick_id:
				_stick_id = -1
				player.set_touch_move(Vector2.ZERO)
			if event.index == _look_id:
				_look_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _stick_id:
			_stick_pos = event.position
			var d := (_stick_pos - _stick_origin)
			if d.length() > STICK_R:
				_stick_origin = _stick_pos - d.normalized() * STICK_R
				d = _stick_pos - _stick_origin
			player.set_touch_move(Vector2(d.x, d.y) / STICK_R)
		elif event.index == _look_id:
			player.add_look(event.relative)


func _press(name: String, down: bool) -> void:
	match name:
		"interact":
			if down:
				interact_pressed.emit()
		"sprint":
			sprint_on = down
			player.set_sprint(down)
		"desk":
			if down:
				desk_pressed.emit()
		"journal":
			if down:
				journal_pressed.emit()
		"pause":
			if down:
				pause_pressed.emit()


func _process(delta: float) -> void:
	_t += delta
	if active:
		queue_redraw()


func _draw() -> void:
	if not active:
		return
	var font := preload("res://assets/fonts/PressStart2P-Regular.ttf")
	var r := _rects()
	# прицел
	var c := size * 0.5
	draw_circle(c, 1.6, Color(0.9, 0.9, 0.8, 0.7 if prompt == "" else 1.0))
	# стик
	if _stick_id != -1:
		draw_arc(_stick_origin, STICK_R, 0, TAU, 24, Color(0.85, 0.85, 0.75, 0.35), 2.0)
		draw_circle(_stick_pos, 14.0, Color(0.85, 0.85, 0.75, 0.45))
	else:
		var hint := Vector2(70, size.y - 70)
		draw_arc(hint, STICK_R, 0, TAU, 24, Color(0.85, 0.85, 0.75, 0.15), 2.0)
		draw_circle(hint, 12.0, Color(0.85, 0.85, 0.75, 0.15))
	# кнопки
	for k in r.keys():
		var rc: Rect2 = r[k]
		var col := Color(0.05, 0.07, 0.05, 0.6)
		var border := Color(0.5, 0.47, 0.33, 0.9)
		var label := ""
		match k:
			"interact":
				label = "ДЕЙСТВИЕ"
				if prompt != "":
					border = Color(0.95, 0.8, 0.35) if not prompt_locked else Color(0.9, 0.35, 0.3)
					col = Color(0.14, 0.12, 0.05, 0.75)
			"sprint":
				label = "БЕГ"
				if sprint_on:
					col = Color(0.2, 0.18, 0.06, 0.8)
			"desk":
				label = "К ПУЛЬТУ"
				if call_alert and fmod(_t, 0.8) < 0.45:
					col = Color(0.5, 0.08, 0.05, 0.85)
					label = "ВЫЗОВ!"
			"journal":
				label = "ЖУРНАЛ"
			"pause":
				label = "II"
		if k == "interact" or k == "sprint":
			var ctr := rc.get_center()
			draw_circle(ctr, rc.size.x * 0.5, col)
			draw_arc(ctr, rc.size.x * 0.5, 0, TAU, 28, border, 2.0)
		else:
			draw_rect(rc, col)
			draw_rect(rc, border, false, 1.5)
		var fs := 8
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string(font, rc.get_center() + Vector2(-tw * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.88, 0.86, 0.76))
	# подсказка по предмету
	if prompt != "":
		var fs2 := 8
		var txt := prompt + ("  [заперто]" if prompt_locked else "")
		var w2 := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs2).x
		var pos := Vector2(size.x * 0.5 - w2 * 0.5, size.y * 0.5 + 34.0)
		draw_rect(Rect2(pos + Vector2(-6, -fs2), Vector2(w2 + 12, fs2 + 8)), Color(0, 0, 0, 0.6))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(0.95, 0.85, 0.5) if not prompt_locked else Color(0.95, 0.5, 0.4))
