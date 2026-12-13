extends Node3D
## NPC бункера: модели в стиле Fears to Fathom, появление по сюжету, расписания с позами
## (работает за столом, дремлет, читает, стоит в карауле), взгляд на игрока, визиты в помещение связи.

signal arrived_at(id: String, waypoint: String)   # дошёл до точки расписания
signal appeared(id: String, walked_in: bool)      # впервые появился в этой главе

const Content := preload("res://scripts/content.gd")
const CharModel := preload("res://scripts/char_model.gd")

# позы: сдвиг таза вниз, наклон корпуса, голова, бедро/колено, руки (плечо/локоть)
const POSES := {
	"stand": {"drop": 0.0, "spine": 0.0, "hx": 0.0, "thigh": 0.0, "knee": 0.0, "al": 0.0, "ar": 0.0, "el": 0.12, "er": 0.12},
	"guard": {"drop": 0.0, "spine": 0.04, "hx": 0.04, "thigh": 0.0, "knee": 0.0, "al": -0.12, "ar": -0.12, "el": 0.05, "er": 0.05},
	"write": {"drop": 0.0, "spine": -0.26, "hx": -0.3, "thigh": 0.0, "knee": 0.0, "al": 0.6, "ar": 0.95, "el": 0.9, "er": 1.0},
	"sit": {"drop": 0.37, "spine": 0.0, "hx": 0.0, "thigh": 1.5, "knee": -1.5, "al": 0.5, "ar": 0.5, "el": 1.0, "er": 1.0},
	"nap": {"drop": 0.37, "spine": 0.14, "hx": -0.6, "thigh": 1.5, "knee": -1.5, "al": 0.5, "ar": 0.5, "el": 1.5, "er": 1.5},
	"read": {"drop": 0.0, "spine": -0.08, "hx": -0.32, "thigh": 0.0, "knee": 0.0, "al": 1.0, "ar": 1.0, "el": 1.3, "er": 1.3},
	"work": {"drop": 0.0, "spine": -0.08, "hx": -0.1, "thigh": 0.0, "knee": 0.0, "al": 0.4, "ar": 1.25, "el": 0.3, "er": 0.3},
	"phone": {"drop": 0.37, "spine": 0.0, "hx": 0.05, "thigh": 1.5, "knee": -1.5, "al": 0.4, "ar": 0.5, "el": 1.0, "er": 2.3},
}

var world
var director: NPCDirector
var bunker
var actors := {}     # id -> Node3D
var parts := {}      # id -> части модели (CharModel.build)
var present := {}    # id -> bool
var poses := {}      # id -> [{start,end,pose,yaw,dx,dz,wp}]
var _sched_ch := {}  # id -> глава, для которой собрано расписание
var _joint := {}     # id -> {параметр: текущее значение}
var _was_moving := {}
var _t := 0.0
var talking_id := ""
var chapter := 1
var clock_min := 22 * 60


func setup(world_ref, bunker_ref) -> void:
	world = world_ref
	bunker = bunker_ref
	director = NPCDirector.new()
	director.name = "NPCDirector"
	bunker.add_child(director)
	for id in Content.NPCS.keys():
		_spawn(id)


func _spawn(id: String) -> void:
	var d: Dictionary = Content.NPCS[id]
	var actor := Node3D.new()
	actor.name = id
	bunker.add_child(actor)
	var agent := NavigationAgent3D.new()
	actor.add_child(agent)
	var model := CharModel.new().build(world, id, d)
	actor.add_child(model.root)
	parts[id] = model
	_joint[id] = POSES.stand.duplicate()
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
	bark.font = preload("res://assets/fonts/PressStart2P-Regular.ttf")
	bark.modulate = Color(0.95, 0.9, 0.6)
	bark.outline_size = 8
	bark.shaded = false
	bark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bark.position = Vector3(0, d.height + 0.35, 0)
	bark.visible = false
	actor.add_child(bark)
	actors[id] = actor
	present[id] = false
	actor.visible = false
	_set_colliders(id, false)
	var route: Array[String] = ["corr_e"]
	director.register_actor(id, actor, agent, route, d.speed)
	_build_schedule(id, 1)
	actor.position = bunker.wp(director.current_waypoint(id))


## Собрать маршрут и расписание персонажа для главы (визиты в помещение связи и т.д.).
func _build_schedule(id: String, ch: int) -> void:
	var sched: Array = Content.schedule_for(id, ch)
	var route: Array[String] = []
	var entries: Array[Dictionary] = []
	var plist: Array = []
	for e in sched:
		var wp: String = e[2]
		var idx := route.find(wp)
		if idx == -1:
			route.append(wp)
			idx = route.size() - 1
		entries.append({"start": e[0], "end": e[1], "route_index": idx})
		plist.append({"start": int(e[0]), "end": int(e[1]), "wp": wp, "pose": String(e[3]), "yaw": deg_to_rad(float(e[4])),
			"dx": float(e[5]), "dz": float(e[6])})
	poses[id] = plist
	_sched_ch[id] = ch
	director.replace_route(id, route, entries)


func _set_colliders(id: String, on: bool) -> void:
	for c in actors[id].get_children():
		if c is StaticBody3D:
			for cc in c.get_children():
				if cc is CollisionShape3D:
					cc.set_deferred("disabled", not on)


## Состояние на момент (глава, часы). Новые люди появляются: на старте/загрузке — сразу на месте,
## по ходу главы — входят с лестницы и идут к своей точке расписания.
func set_state(ch: int, clock: int, snap := false) -> void:
	chapter = ch
	clock_min = clock
	var mins := GameState.mins_in_chapter(clock)
	for id in actors.keys():
		if int(_sched_ch.get(id, 0)) != ch:
			_build_schedule(id, ch)
	director.set_story_clock(int(clock / 60) % 24, clock % 60)
	for id in actors.keys():
		var should := Content.is_present(id, ch, mins)
		if should == bool(present[id]):
			continue
		present[id] = should
		var a: Node3D = actors[id]
		a.visible = should
		_set_colliders(id, should)
		if should:
			if snap:
				director.snap_actor(id)
			else:
				a.global_position = bunker.wp("stairs_a")
				director.retarget(id)
			appeared.emit(id, not snap)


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


## Центр лица (для камеры разговора).
func face_point(id: String) -> Vector3:
	var p: Dictionary = parts[id]
	return (p.head as Node3D).global_position + (p.head as Node3D).global_transform.basis.y * (p.hc.y as float)


## Виден ли персонаж из точки без стен на пути.
func can_see(id: String, from: Vector3) -> bool:
	var a: Node3D = actors[id]
	if not a.visible:
		return false
	var target := face_point(id)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, target, 1)
	q.collide_with_bodies = true
	for c in a.get_children():
		if c is StaticBody3D:
			q.exclude.append((c as StaticBody3D).get_rid())
	return space.intersect_ray(q).is_empty()


func current_pose(id: String) -> Dictionary:
	var m := clock_min % 1440
	for e in poses.get(id, []):
		var inside: bool = (m >= e.start and m < e.end) if e.start <= e.end else (m >= e.start or m < e.end)
		if inside:
			return e
	return {"pose": "stand", "yaw": 0.0, "dx": 0.0, "dz": 0.0, "wp": ""}


func _process(delta: float) -> void:
	_t += delta
	var cam: Camera3D = world.walk_cam
	for id in actors.keys():
		var a: Node3D = actors[id]
		if not a.visible:
			continue
		var p: Dictionary = parts[id]
		var moving: bool = director.is_moving(id) and talking_id != id
		var j: Dictionary = _joint[id]
		var ent := current_pose(id)
		var at_spot := false
		if not moving:
			var wpp: Vector3 = bunker.wp(director.current_waypoint(id))
			at_spot = Vector2(a.global_position.x - wpp.x, a.global_position.z - wpp.z).length() < 0.6
		if bool(_was_moving.get(id, false)) and not moving and at_spot:
			arrived_at.emit(id, director.current_waypoint(id))
		_was_moving[id] = moving
		var tgt: Dictionary = POSES.stand
		var sw := 0.0
		var off := Vector3.ZERO
		if moving:
			sw = sin(_t * 7.0 + id.length()) * 0.55
		elif talking_id == id:
			tgt = POSES.stand
		elif at_spot:
			tgt = POSES[ent.pose]
			a.rotation.y = lerp_angle(a.rotation.y, ent.yaw, clampf(delta * 3.0, 0.0, 1.0))
			off = Vector3(ent.dx, 0, ent.dz)
		# плавный переход к целевой позе
		var k := clampf(delta * 5.0, 0.0, 1.0)
		for key in tgt.keys():
			j[key] = lerpf(float(j[key]), float(tgt[key]), k)
		var s: float = p.s
		var fid := float(id.length())
		# микродвижения по позе
		var pose_name: String = ent.pose if (at_spot and not moving and talking_id != id) else "stand"
		var er_add := 0.0
		var ar_add := 0.0
		var hx_add := sin(_t * 0.7 + fid) * 0.02
		match pose_name:
			"write":
				er_add = sin(_t * 6.0 + fid) * 0.08
				hx_add += sin(_t * 0.4 + fid) * 0.06
			"work":
				ar_add = sin(_t * 2.4 + fid) * 0.12
			"nap":
				hx_add += sin(_t * 0.9) * 0.05
			"read":
				hx_add += sin(_t * 0.3 + fid) * 0.05
		(p.hips as Node3D).position.y = 0.88 * s - float(j["drop"]) * s
		(p.spine as Node3D).rotation.x = float(j["spine"]) + sin(_t * 1.3 + fid) * 0.006
		(p.legl as Node3D).rotation.x = lerpf((p.legl as Node3D).rotation.x, float(j["thigh"]) + sw, 0.3)
		(p.legr as Node3D).rotation.x = lerpf((p.legr as Node3D).rotation.x, float(j["thigh"]) - sw, 0.3)
		(p.kneel as Node3D).rotation.x = lerpf((p.kneel as Node3D).rotation.x, float(j["knee"]) + (maxf(0.0, -sw) * 0.9 if moving else 0.0), 0.3)
		(p.kneer as Node3D).rotation.x = lerpf((p.kneer as Node3D).rotation.x, float(j["knee"]) + (maxf(0.0, sw) * 0.9 if moving else 0.0), 0.3)
		var al := float(j["al"]) + (-sw * 0.8 if moving else 0.0)
		var ar := float(j["ar"]) + (sw * 0.8 if moving else 0.0) + ar_add
		if talking_id == id:
			ar = -0.9 + sin(_t * 5.0 + fid) * 0.35
		(p.arml as Node3D).rotation.x = lerpf((p.arml as Node3D).rotation.x, al, 0.3)
		(p.armr as Node3D).rotation.x = lerpf((p.armr as Node3D).rotation.x, ar, 0.3)
		(p.armr as Node3D).rotation.z = -0.07
		(p.arml as Node3D).rotation.z = 0.07
		(p.elbl as Node3D).rotation.x = lerpf((p.elbl as Node3D).rotation.x, float(j["el"]), 0.3)
		(p.elbr as Node3D).rotation.x = lerpf((p.elbr as Node3D).rotation.x, float(j["er"]) + er_add + (0.5 if talking_id == id else 0.0), 0.3)
		# положение модели относительно точки (посадка на стул и т.п.)
		var mdl: Node3D = p.model
		var mp := mdl.position.lerp(off.rotated(Vector3.UP, -a.rotation.y), clampf(delta * 3.0, 0.0, 1.0))
		mp.y = absf(sin(_t * 7.0)) * 0.03 if moving else 0.0
		mdl.position = mp
		# взгляд на игрока
		var head: Node3D = p.head
		var want_y := 0.0
		var want_x := float(j["hx"]) + hx_add
		var looks := pose_name != "nap" and cam != null and cam.current
		if looks:
			var to := a.global_transform.affine_inverse() * cam.global_position
			if to.length() < 5.0 or talking_id == id:
				var horiz := Vector2(to.x, to.z).length()
				var yaw := atan2(-to.x, -to.z)
				if absf(yaw) < 1.9:
					want_y = clampf(yaw, -1.0, 1.0)
					want_x = clampf(atan2(to.y - 1.6 * s, maxf(horiz, 0.1)), -0.45, 0.45)
					if pose_name in ["write", "read"] and to.length() > 2.2:
						want_x = float(j["hx"]) + hx_add
						want_y *= 0.3
		head.rotation.y = lerp_angle(head.rotation.y, want_y, clampf(delta * 4.0, 0.0, 1.0))
		head.rotation.x = lerpf(head.rotation.x, want_x, clampf(delta * 4.0, 0.0, 1.0))


## Короткая реплика над головой. msg пустой — убрать.
func bark(id: String, msg: String, secs := 3.2) -> void:
	var b: Label3D = actors[id].get_node("Bark")
	b.text = msg
	b.visible = msg != ""
	if msg != "":
		get_tree().create_timer(secs).timeout.connect(func():
			if is_instance_valid(b) and b.text == msg:
				b.visible = false)
