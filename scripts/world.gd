extends Node3D
## 3D-помещение связи в стиле PS1. Всё строится кодом из примитивов.

const SHADER := preload("res://shaders/psx.gdshader")
const TEX := "res://assets/textures/%s.png"
const EXT := "res://assets/external/textures/wrad/%s.png"
const BunkerScript := preload("res://scripts/bunker.gd")

var bunker
var walk_cam: Camera3D
var _lamp_slot := -1

var camera: Camera3D
var yaw := 0.0
var pitch := -0.1
var target_yaw := 0.0
var target_pitch := -0.1
var look_free := false

var _mats: Array[ShaderMaterial] = []
var _lamp_meshes: Array[ShaderMaterial] = []
var _door_pivot: Node3D
var _figure: Node3D
var _time := 0.0
var _flicker_tw: Tween
var _interact := {}  # id -> Vector3 (мировая точка)

const CAM_POS := Vector3(0.0, 1.2, -0.5)


func _ready() -> void:
	_build_environment()
	_build_room()
	_build_board()
	_build_desk()
	_build_corridor()
	bunker = BunkerScript.new()
	bunker.name = "Bunker"
	add_child(bunker)
	bunker.setup(self)
	_door_pivot = bunker.doors["comm"].pivot
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 30.0
	camera.position = CAM_POS
	add_child(camera)
	_apply_cam()


func _process(delta: float) -> void:
	_time += delta
	if walk_cam != null and walk_cam.current:
		_track_lamp(walk_cam.global_position)
	yaw = lerp_angle(yaw, target_yaw, clampf(delta * 7.0, 0.0, 1.0))
	pitch = lerpf(pitch, target_pitch, clampf(delta * 7.0, 0.0, 1.0))
	_apply_cam()


func _apply_cam() -> void:
	if camera == null:
		return
	camera.rotation = Vector3(pitch + sin(_time * 0.9) * 0.002, yaw, 0.0)
	camera.position = CAM_POS + Vector3(0.0, sin(_time * 1.1) * 0.004, 0.0)


# ---------- материалы и примитивы ----------

var _mat_cache := {}


func _mat(tex: String, density: float = 0.5, tint: Color = Color.WHITE, emit: float = 0.0) -> ShaderMaterial:
	var key := "%s|%s|%s" % [tex, density, tint]
	var cacheable := emit == 0.0 and tex != "lamp"
	if cacheable and _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_tex", load((EXT if tex.begins_with("ext_") else TEX) % tex))
	m.set_shader_parameter("density", density)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("emit", emit)
	_mats.append(m)
	if cacheable:
		_mat_cache[key] = m
	return m


func _box(parent: Node, pos: Vector3, size: Vector3, mat: ShaderMaterial, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _cyl(parent: Node, pos: Vector3, radius: float, height: float, mat: ShaderMaterial, rot_deg: Vector3 = Vector3.ZERO, segs: int = 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


# ---------- сборка сцены ----------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _build_room() -> void:
	var wall := _mat("wall_paint", 0.55)
	var conc := _mat("concrete", 0.5)
	var floor_m := _mat("floor", 0.9)
	var ceil_m := _mat("ceiling", 0.6)
	# пол и потолок
	_box(self, Vector3(0, -0.05, 0), Vector3(4.8, 0.1, 4.0), floor_m)
	_box(self, Vector3(0, 2.55, 0), Vector3(4.8, 0.1, 4.0), ceil_m)
	# стены
	_box(self, Vector3(0, 1.25, -2.05), Vector3(4.8, 2.5, 0.1), wall)   # север (коммутатор)
	_box(self, Vector3(0, 1.25, 2.05), Vector3(4.8, 2.5, 0.1), wall)    # юг
	_box(self, Vector3(-2.45, 1.25, 0), Vector3(0.1, 2.5, 4.0), wall)   # запад
	# восточная стена с проёмом под дверь: левая и правая части + перемычка
	_box(self, Vector3(2.45, 1.25, -1.0), Vector3(0.1, 2.5, 2.0), wall)
	_box(self, Vector3(2.45, 1.25, 1.55), Vector3(0.1, 2.5, 0.9), wall)
	_box(self, Vector3(2.45, 2.25, 0.55), Vector3(0.1, 0.5, 1.1), wall)
	# светильник на потолке
	var housing := _mat("metal", 1.0)
	_box(self, Vector3(0, 2.46, 0.0), Vector3(1.3, 0.06, 0.28), housing)
	var tube_m := _mat("lamp", 1.0, Color.WHITE, 1.0)
	_lamp_meshes.append(tube_m)
	_box(self, Vector3(0, 2.425, 0.0), Vector3(1.2, 0.03, 0.18), tube_m)
	# трубы под потолком
	var pipe := _mat("rust", 1.0)
	_cyl(self, Vector3(-1.6, 2.35, 0), 0.07, 4.0, pipe, Vector3(90, 0, 0))
	_cyl(self, Vector3(-1.3, 2.38, 0), 0.04, 4.0, pipe, Vector3(90, 0, 0))
	# вентиляционная решётка на западной стене
	var vent := _box(self, Vector3(-2.38, 1.95, 0.9), Vector3(0.05, 0.4, 0.6), housing)
	for i in 5:
		_box(self, Vector3(-2.35, 1.80 + i * 0.075, 0.9), Vector3(0.03, 0.02, 0.54), _mat("bakelite", 1.0))
	_interact["vent"] = vent.position
	# шкаф-стеллаж у западной стены
	var shelf := _box(self, Vector3(-2.2, 0.9, -0.9), Vector3(0.4, 1.8, 1.0), _mat("metal", 0.8, Color(0.7, 0.8, 0.7)))
	for i in 4:
		_box(self, Vector3(-2.0, 0.35 + i * 0.45, -0.9), Vector3(0.02, 0.03, 0.95), _mat("bakelite", 1.0))
	_interact["shelf"] = shelf.position + Vector3(0.2, 0.3, 0.0)
	# карта на южной стене
	var map := _box(self, Vector3(-0.8, 1.45, 1.98), Vector3(1.1, 0.8, 0.03), _mat("map", 1.0))
	_interact["map"] = map.position
	# дверь
	_door_pivot = Node3D.new()
	_door_pivot.position = Vector3(2.36, 0.0, 0.0)
	add_child(_door_pivot)
	_interact["door"] = Vector3(2.36, 1.1, 0.55)
	# рама двери
	var frame := _mat("metal", 1.0, Color(0.5, 0.55, 0.5))
	_box(self, Vector3(2.4, 1.0, -0.02), Vector3(0.14, 2.0, 0.06), frame)
	_box(self, Vector3(2.4, 1.0, 1.12), Vector3(0.14, 2.0, 0.06), frame)
	# нижняя «утопленность» двери нужна, чтобы проём не светился
	_box(self, Vector3(2.4, 0.02, 0.55), Vector3(0.14, 0.04, 1.1), frame)


func _build_board() -> void:
	var panel := _mat("board_panel", 0.8)
	var jack := _mat("bakelite", 1.0)
	var brass := _mat("brass", 1.0)
	# корпус коммутатора
	_box(self, Vector3(0, 1.55, -1.93), Vector3(2.4, 1.1, 0.14), panel)
	_box(self, Vector3(0, 0.95, -1.78), Vector3(2.4, 0.08, 0.45), _mat("wood", 1.0, Color(0.7, 0.7, 0.7)))
	# гнёзда и лампочки: 2 ряда по 7
	for r in 2:
		for c in 7:
			var x := -1.0 + c * 0.333
			var y := 1.78 - r * 0.38
			_cyl(self, Vector3(x, y, -1.85), 0.045, 0.03, jack, Vector3(90, 0, 0))
			_cyl(self, Vector3(x, y, -1.835), 0.018, 0.02, brass, Vector3(90, 0, 0))
			var lm := _mat("lamp", 1.0, Color(0.9, 0.2, 0.15), 0.0)
			_lamp_meshes.append(lm)
			_box(self, Vector3(x, y + 0.11, -1.855), Vector3(0.05, 0.05, 0.02), lm)
	# шнуры, свисающие со стола
	var cable := _mat("cable", 1.0)
	for i in 4:
		_box(self, Vector3(-0.6 + i * 0.4, 0.82, -1.62), Vector3(0.018, 0.018, 0.34), cable, Vector3(10, 0, 0))
	_interact["board"] = Vector3(0, 1.5, -1.85)


func _build_desk() -> void:
	var wood := _mat("wood", 1.0)
	_box(self, Vector3(0, 0.78, -1.3), Vector3(2.6, 0.06, 0.95), wood)
	for sx in [-1.2, 1.2]:
		_box(self, Vector3(sx, 0.38, -1.3), Vector3(0.08, 0.76, 0.85), _mat("wood", 1.0, Color(0.7, 0.7, 0.7)))
	# телефонный аппарат
	var bake := _mat("bakelite", 1.0)
	_box(self, Vector3(0.75, 0.84, -1.05), Vector3(0.22, 0.07, 0.26), bake)
	_box(self, Vector3(0.75, 0.9, -1.05), Vector3(0.05, 0.04, 0.24), bake)
	_interact["phone"] = Vector3(0.75, 0.9, -1.05)
	# журнал
	_box(self, Vector3(-0.55, 0.815, -0.95), Vector3(0.34, 0.02, 0.24), _mat("paper", 1.0), Vector3(0, 8, 0))
	_interact["journal"] = Vector3(-0.55, 0.82, -0.95)
	# настольная лампа
	var shade := _mat("olive", 1.0, Color(0.5, 0.75, 0.5), 0.35)
	_cyl(self, Vector3(1.0, 1.05, -1.45), 0.08, 0.1, shade, Vector3.ZERO, 8)
	_cyl(self, Vector3(1.0, 0.93, -1.45), 0.012, 0.22, _mat("metal", 1.0), Vector3.ZERO, 6)
	# кружка
	_cyl(self, Vector3(-1.0, 0.84, -1.05), 0.04, 0.09, _mat("metal", 1.0), Vector3.ZERO, 8)


func _build_corridor() -> void:
	# силуэт в коридоре (скрыт по умолчанию)
	_figure = Node3D.new()
	_figure.position = Vector3(5.2, 0, 0.55)
	_figure.visible = false
	add_child(_figure)
	var dark := _mat("cable", 1.0, Color(0.5, 0.5, 0.5))
	_box(_figure, Vector3(0, 0.95, 0), Vector3(0.45, 1.0, 0.25), dark)
	_box(_figure, Vector3(0, 1.62, 0), Vector3(0.24, 0.26, 0.24), dark)
	_box(_figure, Vector3(0, 0.25, 0), Vector3(0.35, 0.5, 0.2), dark)


# ---------- управление ----------

func focus_board() -> void:
	look_free = false
	target_yaw = 0.0
	target_pitch = -0.12


func enable_free_look() -> void:
	look_free = true


func drag_look(rel: Vector2) -> void:
	if not look_free:
		return
	target_yaw = clampf(target_yaw - rel.x * 0.006, -PI * 0.97, PI * 0.97)
	target_pitch = clampf(target_pitch - rel.y * 0.005, -0.6, 0.6)


func look_at_point(id: String) -> void:
	if not _interact.has(id):
		return
	var d: Vector3 = _interact[id] - CAM_POS
	target_yaw = atan2(-d.x, -d.z)
	target_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.6, 0.6)


func pick(screen_pos: Vector2) -> String:
	var best := ""
	var best_d := 52.0
	for id in _interact.keys():
		var wp: Vector3 = _interact[id]
		if camera.is_position_behind(wp):
			continue
		var sp := camera.unproject_position(wp)
		var d := sp.distance_to(screen_pos)
		if d < best_d:
			best_d = d
			best = id
	return best


# ---------- события в комнате ----------

func set_lamp(idx: int, on: bool) -> void:
	# idx 0 — потолочный светильник; лампочки коммутатора идут с индекса 1
	if idx < 0 or idx >= _lamp_meshes.size():
		return
	var m := _lamp_meshes[idx]
	m.set_shader_parameter("emit", 1.0 if on else 0.0)


func lamps_off_all() -> void:
	for i in range(1, 15):
		set_lamp(i, false)


func set_light_level(v: float) -> void:
	for m in _mats:
		m.set_shader_parameter("lamp1_level", v)
	if _lamp_meshes.size() > 0:
		_lamp_meshes[0].set_shader_parameter("emit", clampf(v, 0.0, 1.0))
	if bunker != null:
		for l in bunker.lamps:
			l.mat.set_shader_parameter("emit", clampf(v, 0.0, 1.0))


func flicker(duration: float = 1.2, end_level: float = 1.0) -> void:
	if _flicker_tw and _flicker_tw.is_valid():
		_flicker_tw.kill()
	_flicker_tw = create_tween()
	var steps := int(duration / 0.08)
	for i in steps:
		_flicker_tw.tween_callback(set_light_level.bind(randf_range(0.0, 1.0) if randf() < 0.7 else 0.05))
		_flicker_tw.tween_interval(randf_range(0.03, 0.12))
	_flicker_tw.tween_callback(set_light_level.bind(end_level))


func blackout(on: bool) -> void:
	set_light_level(0.0 if on else 1.0)


func door_angle(deg: float, time: float = 0.8) -> void:
	var tw := create_tween()
	tw.tween_property(_door_pivot, "rotation_degrees:y", deg, time)


func door_knock() -> void:
	Sfx.play("knock", 0.0)
	var tw := create_tween()
	for i in 6:
		tw.tween_property(_door_pivot, "rotation_degrees:y", randf_range(-1.2, 1.2), 0.04)
	tw.tween_property(_door_pivot, "rotation_degrees:y", 0.0, 0.05)


func show_figure(on: bool) -> void:
	_figure.visible = on


# ---------- режим прогулки ----------

func set_walk_camera(cam: Camera3D) -> void:
	walk_cam = cam


func use_walk_camera(on: bool) -> void:
	if walk_cam == null:
		return
	if on:
		walk_cam.make_current()
	else:
		camera.make_current()
		_set_lamp_pos(Vector3(0.0, 2.35, 0.0))


func _track_lamp(p: Vector3) -> void:
	var best := -1
	var best_d := 1e9
	for i in bunker.lamps.size():
		var d: float = (bunker.lamps[i].pos as Vector3).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	if best != _lamp_slot:
		_lamp_slot = best
		_set_lamp_pos(bunker.lamps[best].pos)


func _set_lamp_pos(pos: Vector3) -> void:
	for m in _mats:
		m.set_shader_parameter("lamp1_pos", pos)
		m.set_shader_parameter("lamp1_range", 7.0)
