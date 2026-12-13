extends Node3D
## Компактный связный уровень: помещение связи, коридор, комнаты, закрытая зона.
## Всё строится кодом из примитивов с коллизиями, дверями, интерактивами, навигацией.
## Слои физики: 1 — мир (блокирует игрока), 2 — интерактивные объекты (только луч).

const H := 2.5
const T := 0.1

var w                      # world.gd (материалы)
var doors := {}            # id -> {pivot, block, hit, open, ang, w}
var lamps: Array = []      # {pos: Vector3, mat: ShaderMaterial, base: float}
var waypoints: Node3D
var nav_region: NavigationRegion3D
var geo: Node3D            # геометрия для запекания навигации
var props: Node3D
var _mat_cache := {}
var _interact_pos := {}    # id -> Vector3 (для подсказок/тестов)


func setup(world_ref) -> void:
	w = world_ref
	geo = Node3D.new()
	geo.name = "Geometry"
	add_child(geo)
	props = Node3D.new()
	props.name = "Props"
	add_child(props)
	waypoints = Node3D.new()
	waypoints.name = "Waypoints"
	add_child(waypoints)
	_build_comm_colliders()
	_build_corridor()
	_build_rest_room()
	_build_apparatus()
	_build_officer()
	_build_guard()
	_build_stairs()
	_build_closed_zone()
	_build_waypoints()
	_bake_navigation()


# ---------- примитивы ----------

func m(tex: String, density := 0.6, tint := Color.WHITE) -> ShaderMaterial:
	return w._mat(tex, density, tint)


func _body(parent: Node, pos: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = layer
	sb.collision_mask = 0
	sb.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func solid(pos: Vector3, size: Vector3, mat: ShaderMaterial, collide := true, parent: Node = null, rot_y := 0.0) -> MeshInstance3D:
	var mi: MeshInstance3D = w._box(parent if parent else props, pos, size, mat, Vector3(0, rot_y, 0))
	if collide:
		var b := _body(parent if parent else props, pos, size, 1)
		b.rotation_degrees.y = rot_y
	return mi


func geo_box(pos: Vector3, size: Vector3, mat: ShaderMaterial, collide := true) -> void:
	var mi: MeshInstance3D = w._box(geo, pos, size, mat)
	if collide:
		_body(geo, pos, size, 1)
	mi.name = "g%d" % geo.get_child_count()


## Невидимый интерактивный объект (слой 2).
func hotspot(id: String, label: String, pos: Vector3, size := Vector3(0.5, 0.5, 0.5), locked := false) -> StaticBody3D:
	var sb := _body(props, pos, size, 2)
	sb.set_meta("interaction_id", id)
	sb.set_meta("interaction_label", label)
	sb.set_meta("interaction_locked", locked)
	_interact_pos[id] = pos
	return sb


func text3d(txt: String, pos: Vector3, rot_y := 0.0, px := 0.004, col := Color(0.8, 0.8, 0.7)) -> void:
	var l := Label3D.new()
	l.text = txt
	l.pixel_size = px
	l.font_size = 32
	l.modulate = col
	l.shaded = false
	l.double_sided = false
	l.no_depth_test = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = pos
	l.rotation_degrees.y = rot_y
	props.add_child(l)


## Стена по оси: axis "x" — идёт вдоль X на z=fixed, "z" — вдоль Z на x=fixed. gaps: [[a,b],...]
func wall_line(axis: String, fixed: float, a: float, b: float, mat: ShaderMaterial, gaps: Array = []) -> void:
	var cuts: Array = [a]
	var sorted_gaps := gaps.duplicate()
	sorted_gaps.sort_custom(func(p, q): return p[0] < q[0])
	for g in sorted_gaps:
		cuts.append(g[0])
		cuts.append(g[1])
	cuts.append(b)
	var i := 0
	while i < cuts.size():
		var s: float = cuts[i]
		var e: float = cuts[i + 1]
		if e - s > 0.001:
			_wall_piece(axis, fixed, s, e, 0.0, H, mat)
		i += 2
	for g in sorted_gaps:
		_wall_piece(axis, fixed, g[0], g[1], 2.05, H, mat)


func _wall_piece(axis: String, fixed: float, s: float, e: float, y0: float, y1: float, mat: ShaderMaterial) -> void:
	var len := e - s
	var mid := (s + e) * 0.5
	var size := Vector3(len, y1 - y0, T) if axis == "x" else Vector3(T, y1 - y0, len)
	var pos := Vector3(mid, (y0 + y1) * 0.5, fixed) if axis == "x" else Vector3(fixed, (y0 + y1) * 0.5, mid)
	geo_box(pos, size, mat)


func room_shell(x0: float, x1: float, z0: float, z1: float, wall: ShaderMaterial, floor_m: ShaderMaterial, ceil_m: ShaderMaterial) -> void:
	geo_box(Vector3((x0 + x1) * 0.5, -0.05, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.2, 0.1, z1 - z0 + 0.2), floor_m)
	geo_box(Vector3((x0 + x1) * 0.5, H + 0.05, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.2, 0.1, z1 - z0 + 0.2), ceil_m, false)


func ceiling_lamp(pos: Vector3, long := 1.0) -> void:
	var housing := m("metal", 1.0)
	w._box(props, Vector3(pos.x, H - 0.04, pos.z), Vector3(0.3 * long + 0.1, 0.06, 0.26), housing)
	var tube: ShaderMaterial = w._mat("lamp", 1.0, Color.WHITE, 1.0)
	w._lamp_meshes.append(tube)
	w._box(props, Vector3(pos.x, H - 0.08, pos.z), Vector3(0.3 * long, 0.03, 0.16), tube)
	lamps.append({"pos": Vector3(pos.x, H - 0.1, pos.z), "mat": tube})


## Дверь с петлёй в hinge, шириной width, полотно уходит в сторону dir (+1/-1) вдоль оси.
## axis "x": стена вдоль X (дверь в z=fixed), "z": стена вдоль Z.
func door(id: String, label: String, axis: String, fixed: float, hinge: float, width: float, swing_deg: float, tex := "ext_door") -> void:
	var pivot := Node3D.new()
	pivot.position = Vector3(hinge, 0, fixed) if axis == "x" else Vector3(fixed, 0, hinge)
	props.add_child(pivot)
	var sgn := 1.0 if width > 0.0 else -1.0
	var wd: float = absf(width)
	var size := Vector3(wd, 2.0, 0.07) if axis == "x" else Vector3(0.07, 2.0, wd)
	var cpos := Vector3(sgn * wd * 0.5, 1.0, 0) if axis == "x" else Vector3(0, 1.0, sgn * wd * 0.5)
	w._box(pivot, cpos, size, m(tex, 0.9, Color(0.8, 0.95, 0.85)))
	var knob_pos := Vector3(sgn * wd * 0.85, 1.0, 0.05) if axis == "x" else Vector3(0.05, 1.0, sgn * wd * 0.85)
	w._box(pivot, knob_pos, Vector3(0.06, 0.06, 0.06), m("brass", 1.0))
	var block := _body(pivot, cpos, size, 1)
	var hit := _body(pivot, cpos, size + Vector3(0.12, 0, 0.12), 2)
	hit.set_meta("interaction_id", "door_" + id)
	hit.set_meta("interaction_label", label)
	hit.set_meta("interaction_locked", false)
	var hp := pivot.global_position if pivot.is_inside_tree() else pivot.position
	_interact_pos["door_" + id] = hp + cpos
	doors[id] = {"pivot": pivot, "block": block, "hit": hit, "open": false, "swing": swing_deg, "axis": axis}


func set_door_open(id: String, open: bool, time := 0.6) -> void:
	if not doors.has(id):
		return
	var d: Dictionary = doors[id]
	d.open = open
	var pivot: Node3D = d.pivot
	var tw := create_tween()
	tw.tween_property(pivot, "rotation_degrees:y", d.swing if open else 0.0, time)
	(d.block.get_child(0) as CollisionShape3D).set_deferred("disabled", open)


func door_is_open(id: String) -> bool:
	return doors.has(id) and bool(doors[id].open)


# ---------- помещение связи: коллизии поверх визуальной геометрии world.gd ----------

func _build_comm_colliders() -> void:
	var inv := m("concrete")
	# пол помещения связи
	_body(geo, Vector3(0, -0.05, 0), Vector3(4.8, 0.1, 4.0), 1)
	# стены (повторяют размеры из world.gd)
	_body(geo, Vector3(0, 1.25, -2.05), Vector3(4.8, 2.5, 0.1), 1)
	_body(geo, Vector3(0, 1.25, 2.05), Vector3(4.8, 2.5, 0.1), 1)
	_body(geo, Vector3(-2.45, 1.25, 0), Vector3(0.1, 2.5, 4.0), 1)
	_body(geo, Vector3(2.45, 1.25, -1.0), Vector3(0.1, 2.5, 2.0), 1)
	_body(geo, Vector3(2.45, 1.25, 1.55), Vector3(0.1, 2.5, 0.9), 1)
	# мебель: стол, стеллаж, коммутатор
	_body(props, Vector3(0, 0.4, -1.3), Vector3(2.6, 0.8, 0.95), 1)
	_body(props, Vector3(-2.2, 0.9, -0.9), Vector3(0.4, 1.8, 1.0), 1)
	# дверь помещения связи (проём x=2.4..2.5, z=0..1.1)
	door("comm", "Дверь в коридор", "z", 2.36, 0.0, 1.1, 88.0)
	# интерактивы
	hotspot("board", "Сесть за коммутатор", Vector3(0, 1.5, -1.85), Vector3(2.4, 1.0, 0.2))
	hotspot("phone", "Телефонный аппарат", Vector3(0.75, 0.9, -1.05), Vector3(0.3, 0.2, 0.3))
	hotspot("journal", "Журнал смен", Vector3(-0.55, 0.85, -0.95), Vector3(0.4, 0.1, 0.3))
	hotspot("map", "Схема объекта", Vector3(-0.8, 1.45, 1.95), Vector3(1.1, 0.8, 0.1))
	hotspot("vent", "Вентиляционная решётка", Vector3(-2.38, 1.95, 0.9), Vector3(0.1, 0.4, 0.6))
	hotspot("shelf", "Стеллаж", Vector3(-2.0, 1.2, -0.9), Vector3(0.2, 1.4, 0.9))
	hotspot("repair_power", "Блок питания аппарата", Vector3(1.1, 0.35, -1.0), Vector3(0.4, 0.3, 0.3))
	hotspot("repair_indication", "Панель индикации коммутатора", Vector3(1.0, 1.05, -1.82), Vector3(0.6, 0.2, 0.2))
	hotspot("drawer", "Нижний ящик стола", Vector3(-0.2, 0.55, -0.82), Vector3(0.5, 0.2, 0.2))
	text3d("ПОМЕЩЕНИЕ СВЯЗИ", Vector3(2.38, 2.25, 0.55), -90, 0.003)
	ceiling_lamp(Vector3(0, 0, 0.0))


# ---------- коридор ----------

func _build_corridor() -> void:
	var conc := m("ext_concrete", 0.9, Color(0.78, 0.88, 0.8))
	var paint := m("ext_wall_plaster", 0.9, Color(0.72, 0.9, 0.76))
	var floor_m := m("ext_floor_terrazzo", 0.9, Color(0.9, 1.0, 0.9))
	var ceil_m := m("ext_ceiling", 0.8, Color(0.8, 0.85, 0.8))
	room_shell(2.5, 12.5, -0.25, 1.35, conc, floor_m, ceil_m)
	# южная и северная стены коридора с проёмами в комнаты
	wall_line("x", 1.4, 2.5, 12.55, paint, [[4.2, 5.1], [8.9, 9.8]])
	wall_line("x", -0.3, 2.5, 12.55, paint, [[4.2, 5.1], [8.9, 9.8], [11.2, 12.1]])
	# торцевая стена с тяжёлой дверью в закрытую зону
	wall_line("z", 12.55, -0.3, 1.4, conc, [[0.1, 1.0]])
	for x in [4.0, 6.5, 9.0, 11.5]:
		ceiling_lamp(Vector3(x, 0, 0.55), 0.8)
	# трубы и кабели вдоль потолка
	var pipe := m("ext_rust", 1.0, Color(0.8, 0.8, 0.8))
	solid(Vector3(7.5, 2.3, -0.1), Vector3(9.5, 0.1, 0.1), pipe, false)
	solid(Vector3(7.5, 2.2, -0.1), Vector3(9.5, 0.04, 0.04), m("cable", 1.0), false)
	# плакаты и таблички
	text3d("ВЫХОД ЗАКРЫТ", Vector3(12.45, 1.9, 0.55), 90, 0.003, Color(0.85, 0.3, 0.25))
	text3d("КАЗАРМЕННЫЙ УГОЛ", Vector3(4.65, 2.2, 1.34), 180, 0.003)
	text3d("УЗЕЛ СВЯЗИ", Vector3(9.35, 2.2, 1.34), 180, 0.003)
	text3d("ДЕЖУРНЫЙ ПО КП", Vector3(4.65, 2.2, -0.24), 0, 0.003)
	text3d("КАРАУЛ", Vector3(9.35, 2.2, -0.24), 0, 0.003)
	solid(Vector3(7.0, 1.4, -0.22), Vector3(0.5, 0.7, 0.05), m("metal", 1.0, Color(0.6, 0.7, 0.6)), false)
	hotspot("repair_light", "Щиток освещения и вентиляции", Vector3(7.0, 1.4, -0.2), Vector3(0.6, 0.8, 0.2))
	# двери комнат
	door("rest", "Дверь: казарменный угол", "x", 1.4, 4.2, 0.9, -88.0)
	door("apparatus", "Дверь: узел связи", "x", 1.4, 8.9, 0.9, -88.0)
	door("officer", "Дверь: дежурный по КП", "x", -0.3, 4.2, 0.9, 88.0)
	door("guard", "Дверь: караул", "x", -0.3, 8.9, 0.9, 88.0)
	door("stairs", "Лестница наверх", "x", -0.3, 11.2, 0.9, 88.0)
	door("zone", "Тяжёлая дверь", "z", 12.55, 0.1, 0.9, 88.0, "ext_metal_plate")
	# фигура-«силуэт» в коридоре остаётся в world.gd (show_figure)


# ---------- комната отдыха ----------

func _build_rest_room() -> void:
	var paint := m("ext_wall_plaster2", 0.9, Color(0.72, 0.9, 0.76))
	var floor_m := m("ext_floor_lino", 0.9, Color(0.95, 1.0, 0.9))
	room_shell(3.0, 6.6, 1.45, 4.6, paint, floor_m, m("ext_ceiling", 0.8, Color(0.8, 0.85, 0.8)))
	wall_line("x", 4.65, 2.95, 6.65, paint)   # южная стена (z=4.65)
	wall_line("z", 2.95, 1.4, 4.7, paint)
	wall_line("z", 6.65, 1.4, 4.7, paint)
	ceiling_lamp(Vector3(4.8, 0, 3.0))
	var wood := m("wood", 1.0, Color(0.75, 0.75, 0.7))
	var olive := m("olive", 1.0)
	# двухъярусные койки у западной и восточной стен
	for bx in [3.35, 6.25]:
		solid(Vector3(bx, 0.3, 3.5), Vector3(0.8, 0.5, 1.9), olive)
		solid(Vector3(bx, 1.3, 3.5), Vector3(0.8, 0.12, 1.9), olive, false)
		solid(Vector3(bx, 0.65, 2.6), Vector3(0.8, 1.3, 0.06), m("metal", 1.0), false)
	# стол и табуреты
	solid(Vector3(4.8, 0.7, 4.1), Vector3(1.4, 0.06, 0.7), wood)
	solid(Vector3(4.8, 0.35, 4.1), Vector3(0.1, 0.7, 0.5), wood, false)
	solid(Vector3(4.0, 0.25, 3.6), Vector3(0.35, 0.5, 0.35), wood)
	solid(Vector3(5.6, 0.25, 3.6), Vector3(0.35, 0.5, 0.35), wood)
	# чайник, кружка
	w._cyl(props, Vector3(4.8, 0.82, 4.1), 0.07, 0.16, m("metal", 1.0), Vector3.ZERO, 8)
	# тумбочка с личными вещами
	solid(Vector3(3.2, 0.4, 4.4), Vector3(0.5, 0.8, 0.4), wood)
	solid(Vector3(6.4, 0.4, 2.0), Vector3(0.5, 0.8, 0.4), wood)
	hotspot("bunk", "Койка (отдохнуть)", Vector3(3.35, 0.7, 3.5), Vector3(0.9, 0.9, 1.9))
	hotspot("footlocker", "Тумбочка с личными вещами", Vector3(3.2, 0.9, 4.4), Vector3(0.6, 0.4, 0.5))
	hotspot("rest_table", "Стол", Vector3(4.8, 0.9, 4.1), Vector3(1.4, 0.3, 0.7))
	hotspot("rest_poster", "Выцветший плакат", Vector3(4.8, 1.6, 4.6), Vector3(1.0, 0.8, 0.1))
	text3d("НЕ СПАТЬ НА ДЕЖУРСТВЕ", Vector3(4.8, 1.9, 4.58), 180, 0.003, Color(0.85, 0.3, 0.25))
	solid(Vector3(4.8, 1.55, 4.6), Vector3(0.9, 0.6, 0.03), m("paper", 1.0, Color(0.8, 0.75, 0.6)), false)


# ---------- аппаратная ----------

func _build_apparatus() -> void:
	var paint := m("ext_wall_plaster", 0.9, Color(0.7, 0.88, 0.75))
	var metal := m("ext_metal", 0.9, Color(0.75, 0.85, 0.78))
	room_shell(7.2, 11.6, 1.45, 5.0, paint, m("ext_floor_terrazzo", 0.9, Color(0.9, 1.0, 0.9)), m("ext_ceiling", 0.8, Color(0.8, 0.85, 0.8)))
	wall_line("x", 5.05, 7.15, 11.65, paint)
	wall_line("z", 7.15, 1.4, 5.1, paint)
	wall_line("z", 11.65, 1.4, 5.1, paint)
	ceiling_lamp(Vector3(9.4, 0, 3.3), 1.2)
	# стойки аппаратуры вдоль южной стены, красные индикаторы
	for i in 3:
		var x := 8.2 + i * 1.2
		solid(Vector3(x, 1.0, 4.75), Vector3(0.9, 2.0, 0.45), metal)
		w._box(props, Vector3(x, 1.3, 4.5), Vector3(0.7, 0.35, 0.02), m("ext_tech_meter" if i % 2 == 0 else "ext_tech_scope", 1.4, Color(0.9, 1.0, 0.9)))
		var led: ShaderMaterial = w._mat("lamp", 1.0, Color(0.9, 0.15, 0.1), 1.0)
		w._lamp_meshes.append(led)
		w._box(props, Vector3(x - 0.25, 1.7, 4.5), Vector3(0.05, 0.05, 0.02), led)
	# верстак с деталями
	solid(Vector3(11.1, 0.45, 3.0), Vector3(0.7, 0.9, 2.0), m("wood", 1.0, Color(0.7, 0.7, 0.65)))
	w._box(props, Vector3(11.1, 0.95, 2.5), Vector3(0.3, 0.06, 0.4), m("paper", 1.0))
	# кросс-панель (ремонт контактов)
	solid(Vector3(7.35, 1.3, 2.4), Vector3(0.12, 1.0, 1.1), m("board_panel", 0.8))
	hotspot("repair_contacts", "Кросс-панель разъёмов", Vector3(7.4, 1.3, 2.4), Vector3(0.3, 1.0, 1.1))
	# учебная линия (помехи)
	solid(Vector3(7.35, 1.2, 3.9), Vector3(0.12, 0.6, 0.7), m("ext_vent", 1.5, Color(0.8, 0.9, 0.85)))
	hotspot("repair_noise", "Учебная линия (помехи)", Vector3(7.4, 1.2, 3.9), Vector3(0.3, 0.7, 0.8))
	hotspot("workbench", "Верстак", Vector3(11.1, 1.0, 2.6), Vector3(0.7, 0.3, 0.6))
	hotspot("racks", "Стойки аппаратуры", Vector3(9.4, 1.2, 4.7), Vector3(3.6, 2.0, 0.5))
	text3d("КРОСС", Vector3(7.28, 2.0, 2.4), 90, 0.003)
	text3d("УЧЕБНАЯ ЛИНИЯ", Vector3(7.28, 1.75, 3.9), 90, 0.003)
	# трубы
	solid(Vector3(9.4, 2.3, 1.6), Vector3(4.0, 0.12, 0.12), m("ext_rust", 1.0, Color(0.8, 0.8, 0.8)), false)


# ---------- помещение дежурного ----------

func _build_officer() -> void:
	var paint := m("ext_wall_plaster2", 0.9, Color(0.72, 0.9, 0.76))
	var wood := m("ext_planks", 0.9, Color(0.8, 0.75, 0.65))
	room_shell(3.0, 6.6, -3.9, -0.35, paint, m("ext_floor_lino", 0.9, Color(0.95, 1.0, 0.9)), m("ext_ceiling", 0.8, Color(0.8, 0.85, 0.8)))
	wall_line("x", -3.95, 2.95, 6.65, paint)
	wall_line("z", 2.95, -4.0, -0.3, paint)
	wall_line("z", 6.65, -4.0, -0.3, paint)
	ceiling_lamp(Vector3(4.8, 0, -2.1))
	solid(Vector3(4.8, 0.4, -3.2), Vector3(2.0, 0.8, 0.9), wood)
	solid(Vector3(4.8, 0.82, -3.35), Vector3(0.3, 0.05, 0.25), m("bakelite", 1.0), false)
	solid(Vector3(4.8, 0.25, -2.6), Vector3(0.45, 0.5, 0.45), wood)
	# шкаф и доска расписаний
	solid(Vector3(3.3, 0.95, -1.2), Vector3(0.5, 1.9, 1.0), m("metal", 0.8, Color(0.7, 0.8, 0.7)))
	solid(Vector3(6.55, 1.5, -2.2), Vector3(0.05, 1.0, 1.4), m("paper", 1.0, Color(0.8, 0.75, 0.6)), false)
	hotspot("officer_desk", "Стол дежурного", Vector3(4.8, 0.9, -3.2), Vector3(2.0, 0.4, 0.9))
	hotspot("schedule_board", "Доска приказов", Vector3(6.5, 1.5, -2.2), Vector3(0.2, 1.0, 1.4))
	hotspot("officer_cabinet", "Шкаф", Vector3(3.5, 1.2, -1.2), Vector3(0.3, 1.5, 1.0))
	text3d("ПРИКАЗЫ", Vector3(6.52, 2.1, -2.2), -90, 0.003)


# ---------- караульное помещение ----------

func _build_guard() -> void:
	var paint := m("ext_wall_plaster", 0.9, Color(0.7, 0.88, 0.75))
	room_shell(7.2, 10.6, -3.9, -0.35, paint, m("ext_floor_lino", 0.9, Color(0.95, 1.0, 0.9)), m("ext_ceiling", 0.8, Color(0.8, 0.85, 0.8)))
	wall_line("x", -3.95, 7.15, 10.65, paint)
	wall_line("z", 7.15, -4.0, -0.3, paint)
	wall_line("z", 10.65, -4.0, -0.3, paint)
	ceiling_lamp(Vector3(8.9, 0, -2.1))
	var wood := m("ext_planks", 0.9, Color(0.8, 0.75, 0.65))
	solid(Vector3(9.0, 0.45, -3.4), Vector3(1.6, 0.9, 0.7), wood)
	solid(Vector3(10.3, 0.25, -2.4), Vector3(0.5, 0.5, 1.4), wood)
	solid(Vector3(7.6, 0.45, -3.3), Vector3(0.8, 0.9, 1.0), m("olive", 1.0))
	hotspot("guard_table", "Книга начальника караула", Vector3(9.0, 0.95, -3.4), Vector3(1.6, 0.3, 0.7))
	hotspot("guard_cot", "Раскладушка", Vector3(7.6, 0.9, -3.3), Vector3(0.8, 0.3, 1.0))
	text3d("КАРАУЛ", Vector3(8.9, 2.0, -3.92), 0, 0.004)


# ---------- лестница ----------

func _build_stairs() -> void:
	var conc := m("ext_concrete_form", 0.9, Color(0.75, 0.85, 0.78))
	room_shell(11.0, 12.4, -1.6, -0.35, conc, m("ext_floor_terrazzo", 0.9, Color(0.9, 1.0, 0.9)), m("ext_ceiling", 0.8, Color(0.8, 0.85, 0.8)))
	wall_line("x", -1.65, 10.95, 12.45, conc)
	wall_line("z", 10.95, -1.7, -0.3, conc)
	wall_line("z", 12.45, -1.7, -0.3, conc)
	ceiling_lamp(Vector3(11.7, 0, -1.0), 0.6)
	for i in 5:
		solid(Vector3(11.7, 0.1 + i * 0.2, -1.4 + i * 0.0), Vector3(1.0, 0.2 + i * 0.4, 0.2), m("concrete", 0.5), true, null)
	solid(Vector3(11.7, 1.2, -1.55), Vector3(1.0, 1.0, 0.06), m("metal", 1.0, Color(0.6, 0.65, 0.6)))
	hotspot("hatch", "Люк наверх", Vector3(11.7, 1.9, -1.55), Vector3(1.0, 0.8, 0.2))
	text3d("ВЫХОД НА ПОВЕРХНОСТЬ", Vector3(11.7, 2.2, -1.6), 0, 0.003, Color(0.85, 0.3, 0.25))


# ---------- закрытая зона ----------

func _build_closed_zone() -> void:
	var conc := m("ext_concrete_form", 0.9, Color(0.65, 0.75, 0.68))
	room_shell(12.6, 16.6, -0.9, 2.1, conc, m("ext_floor_terrazzo", 0.9, Color(0.75, 0.85, 0.75)), m("ext_ceiling", 0.8, Color(0.7, 0.75, 0.7)))
	wall_line("x", -0.95, 12.55, 16.65, conc)
	wall_line("x", 2.15, 12.55, 16.65, conc)
	wall_line("z", 16.65, -1.0, 2.2, conc)
	ceiling_lamp(Vector3(14.6, 0, 0.6), 1.0)
	# старый коммутатор: тот же, что в помещении связи, и тот же стол
	solid(Vector3(16.5, 1.4, 0.6), Vector3(0.14, 1.1, 2.0), m("board_panel", 0.8))
	solid(Vector3(16.2, 0.4, 0.6), Vector3(0.6, 0.8, 2.4), m("wood", 1.0, Color(0.7, 0.7, 0.65)))
	var l13: ShaderMaterial = w._mat("lamp", 1.0, Color(0.9, 0.2, 0.15), 0.0)
	w._lamp_meshes.append(l13)
	w._box(props, Vector3(16.42, 1.6, 0.6), Vector3(0.02, 0.06, 0.06), l13)
	# стеллажи с папками
	for z in [-0.4, 1.6]:
		solid(Vector3(14.0, 0.9, z), Vector3(2.4, 1.8, 0.4), m("metal", 0.8, Color(0.65, 0.7, 0.65)))
	hotspot("zone_board", "Старый коммутатор", Vector3(16.4, 1.4, 0.6), Vector3(0.3, 1.1, 2.0))
	hotspot("zone_shelves", "Стеллажи с папками", Vector3(14.0, 1.0, -0.35), Vector3(2.4, 1.6, 0.3))
	hotspot("zone_shelves2", "Нижние папки", Vector3(14.0, 0.7, 1.55), Vector3(2.4, 1.2, 0.3))
	text3d("АРХИВ СВЯЗИ", Vector3(12.62, 2.2, 0.55), -90, 0.003)


# ---------- маршрутные точки ----------

func _wp(name: String, x: float, z: float) -> void:
	var n := Node3D.new()
	n.name = name
	n.position = Vector3(x, 0.0, z)
	waypoints.add_child(n)


func _build_waypoints() -> void:
	_wp("comm", 1.4, 0.6)
	_wp("comm_door", 3.0, 0.55)
	_wp("corr_w", 3.6, 0.55)
	_wp("corr_m", 7.0, 0.55)
	_wp("corr_e", 11.6, 0.55)
	_wp("rest_a", 4.0, 3.0)
	_wp("rest_b", 5.6, 3.0)
	_wp("app_a", 9.4, 3.9)
	_wp("app_b", 10.4, 3.0)
	_wp("off_a", 4.8, -1.4)
	_wp("off_b", 3.9, -2.8)
	_wp("off_chair", 4.8, -2.0)
	_wp("off_cab", 3.9, -1.2)
	_wp("guard_a", 8.9, -1.6)
	_wp("guard_b", 9.0, -2.7)
	_wp("stairs_a", 11.7, -0.8)
	_wp("zone_a", 14.6, 0.6)


func wp(name: String) -> Vector3:
	var n := waypoints.get_node_or_null(name) as Node3D
	return n.position if n else Vector3.ZERO


# ---------- навигация ----------

func _bake_navigation() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "NavigationRegion3D"
	add_child(nav_region)
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.25
	nm.agent_height = 1.7
	nm.cell_size = 0.1
	nm.cell_height = 0.1
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, geo)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	nav_region.navigation_mesh = nm


func nav_ready() -> bool:
	return nav_region != null and nav_region.navigation_mesh != null and nav_region.navigation_mesh.get_polygon_count() > 0
