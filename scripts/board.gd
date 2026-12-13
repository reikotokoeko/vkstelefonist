extends Control
## Коммутатор: гнёзда, лампочки вызова, шнуровые пары. Рисуется кодом, управляется касанием.

signal jack_pressed(id: int)

const NAMES := {
	1: "КАРАУЛ", 2: "ДЕЖУРНЫЙ", 3: "КАЗАРМА", 4: "СКЛАД", 5: "ТЕХОТДЕЛ", 6: "КОТЕЛЬНАЯ", 7: "МЕДПУНКТ",
	8: "ПОСТ 1", 9: "ПОСТ 2", 10: "ПОСТ 4", 11: "ШТАБ", 12: "КПП", 14: "ГОРОД",
}
# порядок на панели: 2 ряда по 7; на месте тринадцатого — пустая заглушка
const GRID := [
	[1, 2, 3, 4, 5, 6, 7],
	[8, 9, 10, 11, 12, 13, 14],
]

var lamps := {}
var front := -1
var rear := -1
var blink := 0.0
var enabled := true
var _centers := {}
var _panel := Rect2()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_relayout)
	_relayout()


func _process(delta: float) -> void:
	blink += delta
	if visible:
		queue_redraw()


func _relayout() -> void:
	var w := minf(size.x - 16.0, 560.0)
	var h := minf(size.y - 130.0, 214.0)
	_panel = Rect2((size.x - w) * 0.5, 6.0, w, h)
	_centers.clear()
	var cols := 7
	var step := w / float(cols)
	for r in 2:
		for c in cols:
			var id: int = GRID[r][c]
			var cx := _panel.position.x + step * (c + 0.5)
			var cy := _panel.position.y + h * (0.36 + 0.40 * r)
			_centers[id] = Vector2(cx, cy)


func set_lamp(id: int, on: bool) -> void:
	lamps[id] = on


func clear_lamps() -> void:
	lamps.clear()


func plug_front(id: int) -> void:
	front = id


func plug_rear(id: int) -> void:
	rear = id


func clear_plugs() -> void:
	front = -1
	rear = -1


func _gui_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var best := -1
		var best_d := 34.0
		for id in _centers.keys():
			var d: float = (_centers[id] as Vector2).distance_to(event.position)
			if d < best_d:
				best_d = d
				best = id
		if best != -1:
			jack_pressed.emit(best)
			accept_event()


func _draw() -> void:
	var font := preload("res://assets/fonts/PressStart2P-Regular.ttf")
	# корпус
	draw_rect(_panel, Color(0.07, 0.09, 0.07))
	draw_rect(_panel, Color(0.28, 0.3, 0.26), false, 2.0)
	draw_rect(Rect2(_panel.position + Vector2(4, 4), _panel.size - Vector2(8, 8)), Color(0.04, 0.05, 0.04), false, 1.0)
	# гнёзда
	for id in _centers.keys():
		var p: Vector2 = _centers[id]
		var lit: bool = lamps.get(id, false)
		var lamp_on := lit and (fmod(blink, 0.7) < 0.4)
		var lamp_col := Color(1.0, 0.25, 0.15) if lamp_on else Color(0.25, 0.06, 0.05)
		draw_circle(p + Vector2(0, -24), 5.0, lamp_col)
		if lamp_on:
			draw_circle(p + Vector2(0, -24), 9.0, Color(1.0, 0.2, 0.1, 0.18))
		if id == 13:
			# пустая заглушка без гнезда
			draw_rect(Rect2(p - Vector2(13, 13), Vector2(26, 26)), Color(0.1, 0.11, 0.1))
			draw_line(p + Vector2(-9, -9), p + Vector2(9, 9), Color(0.16, 0.17, 0.15), 1.0)
			draw_line(p + Vector2(9, -9), p + Vector2(-9, 9), Color(0.16, 0.17, 0.15), 1.0)
			continue
		var busy: bool = (id == front or id == rear)
		draw_circle(p, 13.0, Color(0.02, 0.02, 0.02))
		draw_circle(p, 13.0, Color(0.45, 0.42, 0.3), false, 1.5)
		draw_circle(p, 5.0, Color(0.0, 0.0, 0.0) if not busy else Color(0.6, 0.5, 0.2))
		var label := "%02d %s" % [id, NAMES.get(id, "")]
		draw_string(font, p + Vector2(-34, 28), label, HORIZONTAL_ALIGNMENT_CENTER, 68.0, 8, Color(0.72, 0.74, 0.62))
	# шнуры
	var base_y := _panel.end.y + 14.0
	if front != -1 and _centers.has(front):
		_draw_cord(_centers[front], Vector2(_panel.position.x + _panel.size.x * 0.38, base_y), Color(0.78, 0.62, 0.2))
	if rear != -1 and _centers.has(rear):
		_draw_cord(_centers[rear], Vector2(_panel.position.x + _panel.size.x * 0.62, base_y), Color(0.55, 0.12, 0.1))


func _draw_cord(from: Vector2, to: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	var mid := (from + to) * 0.5 + Vector2(0, 26)
	for i in 13:
		var t := i / 12.0
		pts.append(from.lerp(mid, t).lerp(mid.lerp(to, t), t))
	draw_polyline(pts, Color(0.02, 0.02, 0.02), 4.0)
	draw_polyline(pts, col.darkened(0.35), 2.0)
	draw_rect(Rect2(from - Vector2(4, 4), Vector2(8, 8)), col)
