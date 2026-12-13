extends RefCounted
## Сборка модели персонажа в стиле Fears to Fathom / PS2: округлая голова с «фото»-лицом,
## форма с погонами, двухзвенные руки и ноги, фуражка. Текстуры — assets/textures/chars (tools/gen_characters.py).

const SKIN := {
	"selezn": Color8(214, 176, 150), "holodenov": Color8(226, 190, 166), "kolenchenko": Color8(205, 160, 136),
	"pogodin": Color8(222, 184, 160), "shalaev": Color8(208, 176, 156), "ponomarev": Color8(200, 156, 132),
	"malyuk": Color8(228, 214, 204), "sergeev": Color8(214, 178, 152), "polyakov": Color8(222, 180, 156),
	"vlasov": Color8(206, 166, 140),
}
const BAND := {"cap": Color(0.22, 0.28, 0.22), "peak": Color(0.1, 0.17, 0.3)}

var world


## Эллиптический усечённый конус от y=0 вниз до y=-h. Перед — -Z, u=0.5 на передней стороне.
static func tube(rx0: float, rz0: float, rx1: float, rz1: float, h: float, seg := 10, caps := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: Array = []
	var bot: Array = []
	for i in seg + 1:
		var a := float(i) / seg * TAU
		var sx := sin(a)
		var cz := -cos(a)
		var u := 0.5 + float(i) / seg
		var n := Vector3(sx / maxf(rx0, 0.001), 0, cz / maxf(rz0, 0.001)).normalized()
		top.append([Vector3(sx * rx0, 0, cz * rz0), Vector2(u, 0.0), n])
		bot.append([Vector3(sx * rx1, -h, cz * rz1), Vector2(u, 1.0), n])
	for i in seg:
		var A: Array = top[i]
		var B: Array = top[i + 1]
		var C: Array = bot[i]
		var D: Array = bot[i + 1]
		for t in [[B, A, C], [B, C, D]]:
			for v in t:
				st.set_normal(v[2])
				st.set_uv(v[1])
				st.add_vertex(v[0])
	if caps:
		for i in seg:
			var p: Array = top[i]
			var q: Array = top[i + 1]
			for v in [[Vector3(0, 0, 0), Vector2(0.5, 0.0)], [p[0], p[1]], [q[0], q[1]]]:
				st.set_normal(Vector3.UP)
				st.set_uv(v[1])
				st.add_vertex(v[0])
			var p2: Array = bot[i]
			var q2: Array = bot[i + 1]
			for v in [[Vector3(0, -h, 0), Vector2(0.5, 1.0)], [q2[0], q2[1]], [p2[0], p2[1]]]:
				st.set_normal(Vector3.DOWN)
				st.set_uv(v[1])
				st.add_vertex(v[0])
	return st.commit()


static func _face_u(a: float) -> float:
	# a: 0..PI — от лица к затылку; лицо (±70°) занимает половину текстуры
	var lim := deg_to_rad(70.0)
	if a <= lim:
		return 0.25 * a / lim
	return 0.25 + 0.25 * (a - lim) / (PI - lim)


## Голова-эллипсоид (центр в 0,0,0), v=0.5-φ/π, u — по азимуту (лицо в центре).
static func head_mesh(rx := 0.088, ry := 0.118, rz := 0.1, jaw := 0.3, lon := 8, lat := 10) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for half in [0, 1]:
		var grid: Array = []
		for j in lat + 1:
			var phi := PI * 0.5 - float(j) / lat * PI
			var row: Array = []
			for i in lon + 1:
				var a := float(i) / lon * PI  # 0..PI
				var side := 1.0 if half == 0 else -1.0
				var cp := cos(phi)
				var low := maxf(0.0, -sin(phi))
				var tx := 1.0 - jaw * pow(low, 1.1)
				var tz := 1.0 - jaw * 0.55 * pow(low, 1.1)
				var x := rx * cp * sin(a) * side * tx
				var z := -rz * cp * cos(a) * tz
				var y := ry * sin(phi)
				if phi > 0.0:
					y *= 0.96
				var n := Vector3(x / (rx * rx), y / (ry * ry), z / (rz * rz)).normalized()
				var u := 0.5 + side * _face_u(a)
				var v := 0.5 - phi / PI
				row.append([Vector3(x, y, z), Vector2(u, v), n])
			grid.append(row)
		for j in lat:
			for i in lon:
				var A: Array = grid[j][i]
				var B: Array = grid[j][i + 1]
				var C: Array = grid[j + 1][i]
				var D: Array = grid[j + 1][i + 1]
				# половина 0: a растёт в сторону +X (вправо от наблюдателя за персонажем = влево на экране)
				var order: Array = [[B, A, C], [B, C, D]] if half == 0 else [[A, B, C], [B, D, C]]
				for t in order:
					for v in t:
						st.set_normal(v[2])
						st.set_uv(v[1])
						st.add_vertex(v[0])
	return st.commit()


func _cm(tex: String, tint := Color.WHITE) -> ShaderMaterial:
	var m: ShaderMaterial = world._mat("chars/" + tex, 1.0, tint)
	m.set_shader_parameter("use_uv", 1.0)
	m.set_shader_parameter("albedo_lin", load("res://assets/textures/chars/%s.png" % tex))
	return m


func _mi(parent: Node3D, mesh: Mesh, mat: ShaderMaterial, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: ShaderMaterial, rot := Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := _mi(parent, bm, mat, pos)
	mi.rotation_degrees = rot
	return mi


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	parent.add_child(p)
	return p


func build(world_ref, id: String, d: Dictionary) -> Dictionary:
	world = world_ref
	var s: float = float(d.height) / 1.75
	var root := Node3D.new()
	var model := Node3D.new()
	root.add_child(model)
	var skin_col: Color = SKIN.get(id, Color(0.85, 0.7, 0.6))
	var hand := _cm("hand", skin_col * 0.8)
	var face := _cm("face_" + id)
	var body := _cm("body_" + id)
	var sleeve := _cm("sleeve_" + id)
	var pants := _cm("pants_" + id)
	var leather := _cm("leather")

	var hip_h := 0.88 * s
	var hips := _pivot(model, Vector3(0, hip_h, 0))
	# ноги: бедро -> колено -> голень -> ботинок
	var legs := {}
	for side in [-1, 1]:
		var hip := _pivot(hips, Vector3(side * 0.095 * s, -0.02 * s, 0))
		_mi(hip, tube(0.088 * s, 0.092 * s, 0.07 * s, 0.072 * s, 0.43 * s, 8), pants)
		var knee := _pivot(hip, Vector3(0, -0.43 * s, 0))
		_mi(knee, tube(0.07 * s, 0.072 * s, 0.056 * s, 0.058 * s, 0.43 * s, 8), pants)
		_box(knee, Vector3(0, -0.45 * s, -0.04 * s), Vector3(0.105 * s, 0.09 * s, 0.27 * s), leather)
		legs[side] = [hip, knee]
	var spine := _pivot(hips, Vector3(0, 0.0, 0))
	# торс от пояса к плечам
	var torso_h := 0.6 * s
	_mi(spine, tube(0.215 * s, 0.118 * s, 0.176 * s, 0.108 * s, torso_h + 0.06 * s, 12), body, Vector3(0, torso_h, 0))
	var sh_y := torso_h - 0.02 * s
	# погоны
	var pg := _cm("pogon_" + id)
	for side in [-1, 1]:
		_box(spine, Vector3(side * 0.165 * s, torso_h + 0.015 * s, 0), Vector3(0.095 * s, 0.014 * s, 0.14 * s), pg, Vector3(0, 0, side * 14.0))
	# руки
	var arms := {}
	for side in [-1, 1]:
		var sh := _pivot(spine, Vector3(side * 0.255 * s, sh_y, 0))
		_mi(sh, tube(0.062 * s, 0.062 * s, 0.05 * s, 0.05 * s, 0.29 * s, 8), sleeve)
		var elb := _pivot(sh, Vector3(0, -0.29 * s, 0))
		_mi(elb, tube(0.05 * s, 0.05 * s, 0.04 * s, 0.04 * s, 0.26 * s, 8), sleeve)
		_box(elb, Vector3(0, -0.31 * s, 0), Vector3(0.075 * s, 0.09 * s, 0.04 * s), hand)
		arms[side] = [sh, elb]
	# шея и голова
	var neck_y := torso_h + 0.01 * s
	_mi(spine, tube(0.052 * s, 0.056 * s, 0.058 * s, 0.06 * s, 0.1 * s, 8), hand, Vector3(0, neck_y + 0.04 * s, 0))
	var head := _pivot(spine, Vector3(0, neck_y + 0.04 * s, 0))
	var ry := 0.118 * s
	_mi(head, head_mesh(0.088 * s, ry, 0.1 * s, 0.16), face, Vector3(0, ry * 0.9, 0))
	var hc := Vector3(0, ry * 0.9, 0)
	# нос, уши
	_box(head, hc + Vector3(0, -0.022 * s, -0.096 * s), Vector3(0.02 * s, 0.034 * s, 0.026 * s), hand, Vector3(-18, 0, 0))
	for side in [-1, 1]:
		_box(head, hc + Vector3(side * 0.088 * s, -0.005 * s, 0.006 * s), Vector3(0.012 * s, 0.05 * s, 0.032 * s), hand, Vector3(0, side * -10.0, 0))
	# головной убор
	var cloth := _cm("cloth", d.color * 1.1)
	match d.hat:
		"cap":
			var band := _cm("cloth", BAND.cap)
			_mi(head, tube(0.098 * s, 0.108 * s, 0.096 * s, 0.106 * s, 0.045 * s, 12), band, hc + Vector3(0, 0.058 * s, 0.0))
			_mi(head, tube(0.104 * s, 0.114 * s, 0.098 * s, 0.108 * s, 0.05 * s, 12), cloth, hc + Vector3(0, 0.103 * s, -0.004 * s))
			_box(head, hc + Vector3(0, 0.045 * s, -0.12 * s), Vector3(0.14 * s, 0.006 * s, 0.06 * s), leather, Vector3(10, 0, 0))
			_box(head, hc + Vector3(0, 0.07 * s, -0.109 * s), Vector3(0.016 * s, 0.016 * s, 0.006 * s), _cm("cloth", Color(0.8, 0.2, 0.15)))
		"peak":
			var band2 := _cm("cloth", BAND.peak)
			_mi(head, tube(0.098 * s, 0.108 * s, 0.096 * s, 0.106 * s, 0.04 * s, 12), band2, hc + Vector3(0, 0.06 * s, 0.0))
			_mi(head, tube(0.132 * s, 0.14 * s, 0.098 * s, 0.108 * s, 0.065 * s, 12), cloth, hc + Vector3(0, 0.125 * s, -0.004 * s))
			_box(head, hc + Vector3(0, 0.044 * s, -0.125 * s), Vector3(0.17 * s, 0.006 * s, 0.07 * s), leather, Vector3(12, 0, 0))
			_box(head, hc + Vector3(0, 0.074 * s, -0.109 * s), Vector3(0.026 * s, 0.026 * s, 0.006 * s), world._mat("brass", 1.0, Color(1.2, 1.0, 0.6)))
	return {"root": root, "model": model, "hips": hips, "spine": spine, "head": head, "hc": hc,
		"legl": legs[-1][0], "kneel": legs[-1][1], "legr": legs[1][0], "kneer": legs[1][1],
		"arml": arms[-1][0], "elbl": arms[-1][1], "armr": arms[1][0], "elbr": arms[1][1],
		"s": s, "mats": [face, body, sleeve, pants, hand, pg, cloth]}
