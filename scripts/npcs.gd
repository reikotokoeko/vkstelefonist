extends Node3D
## NPC бункера: низкополигональные модели (разные у каждого), расписания, реплики-«бабблы».

const Content := preload("res://scripts/content.gd")

var world
var director: NPCDirector
var actors := {}     # id -> Node3D
var parts := {}      # id -> {legl, legr, arml, armr, model}
var _bark_cd := {}
var _prev_pos := {}
var _t := 0.0
var talking_id := ""
var chapter := 1
var clock_min := 22 * 60


func setup(world_ref, bunker) -> void:
	world = world_ref
	director = NPCDirector.new()
	director.name = "NPCDirector"
	bunker.add_child(director)
	for id in Content.NPCS.keys():
		_spawn(id, bunker)


func _spawn(id: String, bunker) -> void:
	var d: Dictionary = Content.NPCS[id]
	var actor := Node3D.new()
	actor.name = id
	bunker.add_child(actor)
	var agent := NavigationAgent3D.new()
	actor.add_child(agent)
	var model := _build_model(d)
	actor.add_child(model.root)
	parts[id] = model
	# коллайдеры: блокирует игрока + цель для разговора
	var block := StaticBody3D.new()
	block.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.5, 1.7, 0.5)
	cs.shape = bs
	cs.position.y = 0.85
	block.add_child(cs)
	actor.add_child(block)
	var talk := StaticBody3D.new()
	talk.collision_layer = 2
	var cs2 := CollisionShape3D.new()
	var bs2 := BoxShape3D.new()
	bs2.size = Vector3(0.9, 1.9, 0.9)
	cs2.shape = bs2
	cs2.position.y = 0.95
	talk.add_child(cs2)
	talk.set_meta("interaction_id", "npc_" + id)
	talk.set_meta("interaction_label", "Говорить: %s %s" % [d.title.split(",")[0], d.name])
	talk.set_meta("interaction_locked", false)
	actor.add_child(talk)
	# реплика над головой
	var bark := Label3D.new()
	bark.name = "Bark"
	bark.pixel_size = 0.0035
	bark.font_size = 30
	bark.modulate = Color(0.95, 0.9, 0.7)
	bark.outline_size = 8
	bark.shaded = false
	bark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bark.position = Vector3(0, d.height + 0.35, 0)
	bark.visible = false
	actor.add_child(bark)
	actors[id] = actor
	# маршрут и расписание
	var route: Array[String] = []
	var entries: Array[Dictionary] = []
	for e in d.sched:
		var wp: String = e[2]
		var idx := route.find(wp)
		if idx == -1:
			route.append(wp)
			idx = route.size() - 1
		entries.append({"start": e[0], "end": e[1], "route_index": idx})
	actor.position = bunker.wp(route[0])
	director.register_actor(id, actor, agent, route, d.speed)
	director.set_schedule(id, entries)


func _m(tex: String, tint: Color) -> ShaderMaterial:
	return world._mat(tex, 1.0, tint)


func _bx(parent: Node3D, pos: Vector3, size: Vector3, mat: ShaderMaterial) -> MeshInstance3D:
	return world._box(parent, pos, size, mat)


func _limb(parent: Node3D, pivot_pos: Vector3, size: Vector3, mat: ShaderMaterial) -> Node3D:
	var p := Node3D.new()
	p.position = pivot_pos
	parent.add_child(p)
	_bx(p, Vector3(0, -size.y * 0.5, 0), size, mat)
	return p


func _build_model(d: Dictionary) -> Dictionary:
	var h: float = d.height
	var s := h / 1.75
	var root := Node3D.new()
	var uniform := _m("olive", d.color)
	var dark := _m("olive", d.color * 0.55)
	var skin := _m("skin", Color(0.9, 0.85, 0.8))
	var hair := _m("cable", d.hair * 2.0)
	var model := Node3D.new()
	root.add_child(model)
	var legs_y := 0.85 * s
	var legl := _limb(model, Vector3(-0.1 * s, legs_y, 0), Vector3(0.16 * s, 0.85 * s, 0.2 * s), dark)
	var legr := _limb(model, Vector3(0.1 * s, legs_y, 0), Vector3(0.16 * s, 0.85 * s, 0.2 * s), dark)
	_bx(model, Vector3(0, legs_y + 0.3 * s, 0), Vector3(0.4 * s, 0.6 * s, 0.24 * s), uniform)
	var arml := _limb(model, Vector3(-0.27 * s, legs_y + 0.55 * s, 0), Vector3(0.12 * s, 0.6 * s, 0.14 * s), uniform)
	var armr := _limb(model, Vector3(0.27 * s, legs_y + 0.55 * s, 0), Vector3(0.12 * s, 0.6 * s, 0.14 * s), uniform)
	_bx(model, Vector3(0, legs_y + 0.65 * s, 0), Vector3(0.1 * s, 0.1 * s, 0.1 * s), skin)  # шея
	var head := _bx(model, Vector3(0, legs_y + 0.82 * s, 0), Vector3(0.22 * s, 0.26 * s, 0.22 * s), skin)
	var eye := _m("cable", Color(0.3, 0.3, 0.3))
	_bx(model, Vector3(-0.05 * s, legs_y + 0.84 * s, -0.115 * s), Vector3(0.04 * s, 0.03 * s, 0.01), eye)
	_bx(model, Vector3(0.05 * s, legs_y + 0.84 * s, -0.115 * s), Vector3(0.04 * s, 0.03 * s, 0.01), eye)
	_bx(model, Vector3(0, legs_y + 0.76 * s, -0.115 * s), Vector3(0.08 * s, 0.015 * s, 0.01), eye)
	# волосы / головной убор
	_bx(model, Vector3(0, legs_y + 0.93 * s, -0.01), Vector3(0.24 * s, 0.1 * s, 0.24 * s), hair)
	match d.hat:
		"cap":
			_bx(model, Vector3(0, legs_y + 0.99 * s, 0), Vector3(0.26 * s, 0.07 * s, 0.26 * s), uniform)
			_bx(model, Vector3(0, legs_y + 0.95 * s, -0.13 * s), Vector3(0.24 * s, 0.02 * s, 0.1 * s), dark)
		"peak":
			_bx(model, Vector3(0, legs_y + 1.0 * s, 0), Vector3(0.3 * s, 0.1 * s, 0.3 * s), uniform)
			_bx(model, Vector3(0, legs_y + 0.95 * s, -0.15 * s), Vector3(0.28 * s, 0.02 * s, 0.1 * s), dark)
			_bx(model, Vector3(0, legs_y + 1.0 * s, -0.15 * s), Vector3(0.06 * s, 0.04 * s, 0.01), _m("brass", Color.WHITE))
	# погоны по званию: больше звёзд — шире
	var rank: int = d.rank
	for sx in [-1.0, 1.0]:
		_bx(model, Vector3(sx * 0.25 * s, legs_y + 0.62 * s, 0), Vector3(0.12 * s, 0.03, (0.1 + rank * 0.02) * s), _m("brass", Color(0.9, 0.8, 0.5)))
	return {"root": root, "model": model, "legl": legl, "legr": legr, "arml": arml, "armr": armr, "head": head}


func set_state(ch: int, clock: int) -> void:
	chapter = ch
	clock_min = clock
	for id in actors.keys():
		var d: Dictionary = Content.NPCS[id]
		var present: bool = d.ch.has(ch)
		(actors[id] as Node3D).visible = present
		for c in actors[id].get_children():
			if c is StaticBody3D:
				for cc in c.get_children():
					if cc is CollisionShape3D:
						cc.set_deferred("disabled", not present)
	director.set_story_clock(int(clock / 60) % 24, clock % 60)


func snap_all() -> void:
	for id in actors.keys():
		director.snap_actor(id)


func nearest_visible(pos: Vector3) -> Array:
	var best := ""
	var bd := 1e9
	for id in actors.keys():
		var a: Node3D = actors[id]
		if not a.visible:
			continue
		var dd := a.global_position.distance_to(pos)
		if dd < bd:
			bd = dd
			best = id
	return [best, bd]


func face_player(id: String, target: Vector3) -> void:
	var a: Node3D = actors[id]
	var d := target - a.global_position
	d.y = 0
	if d.length() > 0.01:
		a.rotation.y = atan2(-d.x, -d.z)


func _process(delta: float) -> void:
	_t += delta
	for id in actors.keys():
		var a: Node3D = actors[id]
		if not a.visible:
			continue
		var p: Dictionary = parts[id]
		var moving: bool = director.is_moving(id) and talking_id != id
		var sw := sin(_t * 7.0) * 0.55 if moving else 0.0
		p.legl.rotation.x = lerpf(p.legl.rotation.x, sw, 0.3)
		p.legr.rotation.x = lerpf(p.legr.rotation.x, -sw, 0.3)
		if talking_id == id:
			p.armr.rotation.x = -0.9 + sin(_t * 5.0 + id.length()) * 0.35
			p.arml.rotation.x = lerpf(p.arml.rotation.x, 0.0, 0.2)
			p.head.rotation.y = sin(_t * 2.0) * 0.15
		else:
			p.armr.rotation.x = lerpf(p.armr.rotation.x, sw * -0.8 if moving else 0.0, 0.3)
			p.arml.rotation.x = lerpf(p.arml.rotation.x, sw * 0.8 if moving else 0.0, 0.3)
			p.head.rotation.y = 0.0
		p.model.position.y = absf(sin(_t * 7.0)) * 0.03 if moving else sin(_t * 1.5 + id.length()) * 0.004


## Короткая реплика над головой. msg пустой — убрать.
func bark(id: String, msg: String, secs := 3.2) -> void:
	var b: Label3D = actors[id].get_node("Bark")
	b.text = msg
	b.visible = msg != ""
	if msg != "":
		get_tree().create_timer(secs).timeout.connect(func():
			if is_instance_valid(b) and b.text == msg:
				b.visible = false)
