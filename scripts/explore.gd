extends "res://scripts/ui_base.gd"
## Исследовательская часть: прогулка по бункеру, двери, предметы, NPC, ремонт,
## свободное время между вызовами, пауза/настройки, атмосферные события.

const Content := preload("res://scripts/content.gd")
const NpcsScript := preload("res://scripts/npcs.gd")
const Chat := preload("res://scripts/chat.gd")
const TouchScript := preload("res://scripts/touch_controls.gd")
const PlayerScene := preload("res://scenes/player.tscn")

var menu: Control
var player
var touch
var npcs
var ambient: AmbientDirector
var walking := false
var interacting := false
var pause_open := false
var repair_open := false
var free_active := false
var free_left := 0.0
var in_call := false
var btn_stand: Button
var btn_wait: Button
var fade: ColorRect
var pause_layer: CanvasLayer
var _ctrl_state := false
var _call_wait := 0.0
var _door_idle := {}
var _amb_lock := false
var _bark_t := 0.0
var _sprint_warn_t := 0.0
var _jtab := "all"
var _jtabs_row: HBoxContainer
var _free_tick := 0.0
var _last_fatigue_flag := 0
var toast: Label
var _toast_t := 0.0
var _visit_queue: Array = []
var _met_t := 0.0
var _cam_saved := {}


func build_explore() -> void:
	player = PlayerScene.instantiate()
	world.add_child(player)
	player.position = Vector3(0, 0, -0.45)
	player.set_controls_enabled(false)
	world.set_walk_camera(player.get_node("Camera3D"))
	player.interact_requested.connect(_on_interact)
	player.focus_changed.connect(_on_focus)
	player.footstep.connect(func(): Sfx.play("step", -10.0, randf_range(0.85, 1.15)))
	touch = TouchScript.new()
	touch.player = player
	ui.add_child(touch)
	ui.move_child(touch, 1)
	touch.interact_pressed.connect(func(): player.try_interact())
	touch.desk_pressed.connect(func(): back_to_desk())
	touch.journal_pressed.connect(open_journal)
	touch.pause_pressed.connect(open_pause)
	npcs = NpcsScript.new()
	world.add_child(npcs)
	npcs.setup(world, world.bunker)
	npcs.arrived_at.connect(_on_npc_arrived)
	toast = _label("", 8, C_TEXT)
	toast.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast.offset_top = 40
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.visible = false
	ui.add_child(toast)
	btn_stand = _button("ВСТАТЬ")
	btn_stand.pressed.connect(func(): enter_walk())
	hud.add_child(btn_stand)
	btn_wait = _button("ЖДАТЬ ВЫЗОВ")
	btn_wait.pressed.connect(func(): free_left = 0.0)
	btn_wait.visible = false
	hud.add_child(btn_wait)
	hud.offset_right = 520
	var fl := CanvasLayer.new()
	fl.layer = 60
	add_child(fl)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fl.add_child(fade)
	ambient = AmbientDirector.new()
	ambient.enabled = false
	ambient.ambient_event.connect(_on_ambient)
	add_child(ambient)
	GameState.cons.value_changed.connect(_on_value)
	Settings.changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	player.mouse_sensitivity = 0.0022 * Settings.sensitivity
	player.touch_sensitivity = 0.004 * Settings.sensitivity
	if post_mat != null:
		post_mat.set_shader_parameter("vignette", 0.45 if Settings.quality == 0 else 0.6)
	for m in world._mats:
		m.set_shader_parameter("snap_res", [1000.0, 640.0, 240.0][Settings.quality])
		m.set_shader_parameter("affine_amount", [0.0, 0.0, 0.2][Settings.quality])
	if ambient != null:
		ambient.min_interval = [60.0, 38.0, 30.0][Settings.quality]
		ambient.max_interval = ambient.min_interval + 30.0


func _on_value(key: String, _v: int) -> void:
	if key == "composure" and post_mat != null:
		var c := GameState.value("composure")
		post_mat.set_shader_parameter("grain", 0.05 + 0.012 * GameState.chapter + (100 - c) * 0.0006)


# ---------- часы, усталость ----------

func set_clock(v: String) -> void:
	super.set_clock(v)
	if GameState.ch_start_ch != GameState.chapter:
		GameState.ch_start_ch = GameState.chapter
		GameState.ch_start = clock_min % 1440
	_after_clock(true)


func advance_clock(minutes: int) -> void:
	super.advance_clock(minutes)
	GameState.adjust("fatigue", maxi(1, minutes / 8))
	_after_clock(false)


func _after_clock(snap: bool) -> void:
	GameState.clock_min = clock_min
	if npcs != null:
		npcs.set_state(GameState.chapter, clock_min % 1440, snap)
		if snap:
			npcs.snap_all()
	var f := GameState.value("fatigue")
	if f >= 55 and _last_fatigue_flag < 1:
		_last_fatigue_flag = 1
		GameState.add_journal(clock_str(), "Глаза слипаются. Надо бы отдохнуть хоть немного.", false, "personal")
	if f >= 80 and _last_fatigue_flag < 2:
		_last_fatigue_flag = 2
		GameState.add_journal(clock_str(), "Строчки в журнале расплываются. Слышу то, чего нет?", false, "personal")
		GameState.adjust("composure", -5)
	if f < 40:
		_last_fatigue_flag = 0
	if f >= 60:
		GameState.adjust("composure", -1)


func chapter_started() -> void:
	_last_fatigue_flag = 0
	npcs.set_state(GameState.chapter, clock_min % 1440, true)
	npcs.snap_all()
	ambient.enabled = true


# ---------- вход/выход из режима прогулки ----------

func _fade_to(a: float, t := 0.3) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, t)
	await tw.finished


func enter_walk() -> void:
	if walking or busy or interacting:
		return
	interacting = true
	await _fade_to(1.0, 0.25)
	walking = true
	set_look(false)
	board.visible = false
	hint_label.visible = false
	world.use_walk_camera(true)
	player.teleport(Vector3(0, 0, -0.45), PI)
	_ctrl_state = false
	update_hud()
	await _fade_to(0.0, 0.25)
	interacting = false


func back_to_desk() -> void:
	if not walking or interacting:
		return
	interacting = true
	var far: float = player.global_position.distance_to(Vector3(0, 0, -0.45))
	await _fade_to(1.0, 0.25)
	walking = false
	world.use_walk_camera(false)
	world.focus_board()
	board.visible = true
	hint_label.visible = true
	touch.set_active(false)
	player.set_controls_enabled(false)
	if far > 6.0:
		advance_clock(1)
	update_hud()
	await _fade_to(0.0, 0.25)
	interacting = false


## Сюжетные сцены идут за пультом: перед ними игрок возвращается к столу.
func ensure_desk() -> void:
	while interacting:
		await get_tree().process_frame
	if walking:
		await back_to_desk()
		while interacting:
			await get_tree().process_frame


func update_hud() -> void:
	super.update_hud()
	if hud != null:
		hud.visible = not busy and not walking
		if btn_stand != null:
			btn_stand.visible = not look_mode
			btn_wait.visible = free_active


## Свободное время перед вызовом: можно ходить по бункеру или нажать «ЖДАТЬ ВЫЗОВ».
func free_time(secs: float) -> void:
	free_active = true
	free_left = secs
	_free_tick = 0.0
	hint_label.text = "СВОБОДНОЕ ВРЕМЯ: можно осмотреться, поговорить или починить"
	update_hud()
	while free_left > 0.0:
		await get_tree().create_timer(0.25).timeout
		if interacting or busy or pause_open or repair_open or journal_panel.visible:
			continue
		free_left -= 0.25
		_free_tick += 0.25
		if _free_tick >= 10.0:
			_free_tick = 0.0
			advance_clock(1)
	free_active = false
	hint_label.text = ""
	update_hud()


# ---------- покадровая логика ----------

func explore_process(delta: float) -> void:
	var in_menu := menu != null and menu.visible
	var can := walking and not busy and not interacting and not journal_panel.visible and not pause_open and not repair_open and not in_menu
	if can != _ctrl_state:
		_ctrl_state = can
		player.set_controls_enabled(can)
		touch.set_active(can)
	if walking:
		touch.call_alert = waiting_line > 0
		if waiting_line > 0 and not busy:
			_call_wait += delta
			if _call_wait > 35.0 and not GameState.has_flag("ignored_call"):
				GameState.set_flag("ignored_call")
				GameState.adjust("discipline", -2)
				GameState.adjust("suspicion", 2)
				GameState.add_journal(clock_str(), "Вызов остался без ответа слишком долго.", false, "service")
		else:
			_call_wait = 0.0
		_npc_reactions(delta)
		_door_autoclose(delta)
		_meet_check(delta)
	else:
		_call_wait = 0.0
	if _toast_t > 0.0:
		_toast_t -= delta
		toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
		if _toast_t <= 0.0:
			toast.visible = false
	_visit_tick()
	if ambient != null:
		ambient.enabled = (not in_menu) and not pause_open and GameState.chapter >= 1 and _running_game()


func _running_game() -> bool:
	return not (menu != null and menu.visible)


func _npc_reactions(delta: float) -> void:
	_bark_t -= delta
	_sprint_warn_t -= delta
	var near: Array = npcs.nearest_visible(player.global_position)
	var id: String = near[0]
	var dist: float = near[1]
	if id == "":
		return
	if dist < 2.8 and _bark_t <= 0.0 and not busy:
		_bark_t = 14.0
		var d: Dictionary = Content.NPCS[id]
		var msg: String = d.barks[randi() % d.barks.size()]
		if waiting_line > 0:
			msg = "Вам звонят, телефонист!"
		elif GameState.value("composure") < 30:
			msg = "Ты как? Бледный…"
		npcs.bark(id, msg)
	if dist < 2.2 and touch.sprint_on and _sprint_warn_t <= 0.0 and id in ["kolenchenko", "pogodin", "shalaev", "ponomarev"]:
		_sprint_warn_t = 60.0
		npcs.bark(id, "Не бегать!")
		GameState.adjust("discipline", -1)


func _door_autoclose(delta: float) -> void:
	var b = world.bunker
	for id in b.doors.keys():
		var d: Dictionary = b.doors[id]
		if not d.open:
			_door_idle.erase(id)
			continue
		var c: Vector3 = b._interact_pos["door_" + id]
		var near := false
		if player.global_position.distance_to(Vector3(c.x, 0, c.z)) < 2.2:
			near = true
		else:
			for nid in npcs.actors.keys():
				var a: Node3D = npcs.actors[nid]
				if a.visible and a.global_position.distance_to(Vector3(c.x, 0, c.z)) < 1.6:
					near = true
					break
		if near:
			_door_idle[id] = 0.0
		else:
			_door_idle[id] = float(_door_idle.get(id, 0.0)) + delta
			if _door_idle[id] > 4.0:
				b.set_door_open(id, false, 0.7)
				_door_idle.erase(id)


func _on_focus(target: Object) -> void:
	if target == null:
		touch.prompt = ""
		return
	var id: String = target.get_meta("interaction_id")
	touch.prompt = String(target.get_meta("interaction_label"))
	touch.prompt_locked = false
	if id.begins_with("door_"):
		var rule := Content.door_rule(id.substr(5), GameState.chapter, GameState)
		touch.prompt_locked = rule.state != "open"


# ---------- взаимодействие ----------

func _say_free(lines: Array) -> void:
	await say(lines)
	busy = false
	update_hud()


func _on_interact(c: Object) -> void:
	if busy or interacting or not walking or c == null or not c.has_meta("interaction_id"):
		return
	interacting = true
	touch.prompt = ""
	var id: String = c.get_meta("interaction_id")
	await _do_interact(id, c)
	busy = false
	update_hud()
	interacting = false


func _doc_for(hotspot: String) -> String:
	for k in Content.DOCS.keys():
		if Content.DOCS[k].hotspot == hotspot:
			return k
	return ""


func _do_interact(id: String, c: Object) -> void:
	if id.begins_with("door_"):
		await _door(id.substr(5), c)
	elif id.begins_with("npc_"):
		await _talk(id.substr(4))
	elif id.begins_with("repair_"):
		await _repair_hotspot(id)
	elif id == "board":
		interacting = false
		await back_to_desk()
		interacting = true
	elif id == "bunk":
		await _rest()
	elif id == "phone":
		await _phone()
	elif id == "zone_board":
		await _zone_board()
	else:
		var doc := _doc_for(id)
		if doc != "" and GameState.chapter >= int(Content.DOCS[doc].ch):
			await _read_doc(doc)
			if id == "hatch":
				await _say_free([["", "Люк заперт снаружи. Ручка не поворачивается."]])
			return
		var lines: Array = Content.examine(id, GameState.chapter)
		if lines.is_empty():
			lines = Story.examine(id, GameState.chapter)
		if lines.is_empty():
			lines = [["", "Ничего особенного."]]
		if id == "journal":
			open_journal()
			return
		await _say_free(lines)


func _door(id: String, c: Object) -> void:
	var rule := Content.door_rule(id, GameState.chapter, GameState)
	var b = world.bunker
	var pos: Vector3 = b._interact_pos["door_" + id]
	if rule.state != "open":
		Sfx.play_at("door_locked", pos, -2.0)
		await _say_free([["", rule.reason]])
		return
	var open: bool = b.door_is_open(id)
	b.set_door_open(id, not open)
	Sfx.play_at("door_open", pos, -4.0)


func _read_doc(id: String) -> void:
	var d: Dictionary = Content.DOCS[id]
	var first := GameState.find_doc(id)
	Sfx.play("page", -4.0)
	if first:
		GameState.add_journal(clock_str(), "Найдено: %s." % d.title, d.cat == "strange", d.cat)
		GameState.journal[GameState.journal.size() - 1]["doc"] = id
		if d.cat == "strange":
			GameState.adjust("composure", -2)
	await narr("«%s»\n\n%s" % [d.title, d.text])
	if first and GameState.docs_found.size() == 1:
		await _say_free([["", "Запись добавлена в журнал, раздел «Документы». Важное можно отметить звёздочкой."]])
	else:
		busy = false
		update_hud()


func show_toast(text: String, secs := 3.5) -> void:
	toast.text = text
	toast.visible = true
	toast.modulate.a = 1.0
	_toast_t = secs


## Первая встреча: человек в поле зрения и без стен — он попадает в «ЛИЦА» журнала.
func _meet_check(delta: float) -> void:
	_met_t += delta
	if _met_t < 0.5 or busy:
		return
	_met_t = 0.0
	var cam: Camera3D = world.walk_cam
	for id in npcs.actors.keys():
		if GameState.met.has(id) or not npcs.actors[id].visible:
			continue
		var dist: float = cam.global_position.distance_to(npcs.face_point(id))
		if dist > 7.0:
			continue
		var to: Vector3 = npcs.face_point(id) - cam.global_position
		if (-cam.global_transform.basis.z).dot(to.normalized()) < 0.5:
			continue
		if npcs.can_see(id, cam.global_position):
			_mark_met(id)


func _mark_met(id: String) -> void:
	if GameState.met.has(id):
		return
	GameState.met[id] = true
	var d: Dictionary = Content.NPCS[id]
	GameState.add_journal(clock_str(), "Увидел: %s %s." % [d.title, d.name], false, "service")
	show_toast("НОВОЕ ЛИЦО: %s %s" % [String(d.title).split(",")[0], d.name])
	Sfx.play("rustle", -12.0)


## Визит офицера в помещение связи: реплики по очереди, когда игрок свободен.
func _on_npc_arrived(id: String, wp: String) -> void:
	if wp != "comm":
		return
	var key := "visit_%s_%d" % [id, GameState.chapter]
	if GameState.has_flag(key) or Chat.visit_lines(id, GameState.chapter).is_empty():
		return
	GameState.set_flag(key)
	_visit_queue.append(id)


func _visit_tick() -> void:
	if _visit_queue.is_empty() or busy or interacting or repair_open or pause_open or journal_panel.visible or in_call:
		return
	if menu != null and menu.visible:
		return
	var id: String = _visit_queue.pop_front()
	_do_visit(id)


func _do_visit(id: String) -> void:
	interacting = true
	_mark_met(id)
	Sfx.play("door_open", -8.0)
	npcs.bark(id, "")
	var lines: Array = Chat.visit_lines(id, GameState.chapter)
	await _say_free(lines)
	if id == "pogodin":
		GameState.adjust("suspicion", 1)
	interacting = false


## Камера разговора: крупный план лица собеседника (узкий FOV, подсветка лица).
func _talk_cam(id: String, on: bool) -> void:
	var cam: Camera3D = world.walk_cam
	var parts: Dictionary = npcs.parts[id]
	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.set_trans(Tween.TRANS_SINE)
	if on:
		_cam_saved = {"xf": cam.transform, "fov": cam.fov, "near": cam.near}
		var fp: Vector3 = npcs.face_point(id)
		var pp: Vector3 = player.global_position
		var dir := Vector3(pp.x - fp.x, 0, pp.z - fp.z).normalized()
		var t := Transform3D(Basis.IDENTITY, fp + dir * 0.82 + Vector3(0, 0.02, 0))
		t = t.looking_at(fp + Vector3(0, -0.035, 0), Vector3.UP)
		tw.tween_property(cam, "global_transform", t, 0.55)
		tw.tween_property(cam, "fov", 34.0, 0.55)
		for m in parts.mats:
			(m as ShaderMaterial).set_shader_parameter("self_light", 0.2)
	else:
		for m in parts.mats:
			(m as ShaderMaterial).set_shader_parameter("self_light", 0.0)
		if not _cam_saved.is_empty():
			tw.tween_property(cam, "global_transform", player.global_transform * (_cam_saved.xf as Transform3D), 0.4)
			tw.tween_property(cam, "fov", _cam_saved.fov, 0.4)
	await tw.finished
	if not on and not _cam_saved.is_empty():
		cam.transform = _cam_saved.xf
		cam.fov = _cam_saved.fov
		_cam_saved = {}


func _talk(id: String) -> void:
	var d: Dictionary = Content.NPCS[id]
	npcs.talking_id = id
	npcs.director.pause_actor(id, true)
	npcs.face_player(id, player.global_position)
	npcs.bark(id, "")
	_mark_met(id)
	busy = true
	update_hud()
	await _talk_cam(id, true)
	var ch := GameState.chapter
	var pick := {}
	for t in Content.talks(id):
		if ch < int(t.ch[0]) or ch > int(t.ch[1]):
			continue
		if GameState.has_flag("talk_" + t.once):
			continue
		if t.has("need") and not GameState.has_flag(t.need):
			continue
		pick = t
		break
	GameState.note_talk(id)
	advance_clock(2)
	var who: String = d.name
	if not pick.is_empty():
		GameState.set_flag("talk_" + pick.once)
		await say(pick.lines)
		if pick.has("choice"):
			var labels: Array = []
			for o in pick.choice:
				labels.append(o.text)
			var idx: int = await choose(labels)
			await apply_opt(pick.choice[idx])
	# меню тем: каждая тема — один раз за главу
	var asked := 0
	while true:
		var labels: Array = []
		var keys: Array = []
		for tp in [["service", "КАК СЛУЖБА?"], ["rumor", "ЧТО СЛЫШНО?"]]:
			if not GameState.has_flag("c_%s_%s_%d" % [id, tp[0], ch]):
				labels.append(tp[1])
				keys.append(tp[0])
		if ch >= 3 and not GameState.has_flag("c_%s_about13" % id):
			labels.append("ПРО ЛИНИЮ 13")
			keys.append("about13")
		labels.append("[УЙТИ]")
		keys.append("leave")
		if keys.size() == 1 and asked == 0 and pick.is_empty():
			await say(Content.repeat_lines(id, ch, GameState))
			break
		var i: int = await choose(labels)
		var key: String = keys[i]
		if key == "leave":
			break
		asked += 1
		if key == "about13":
			GameState.set_flag("c_%s_about13" % id)
			var a13: Dictionary = Chat.DATA[id].about13
			await say([[who, a13.text]])
			await apply_opt({"trust": a13.trust, "flag": a13.flag, "fx": a13.fx})
		else:
			GameState.set_flag("c_%s_%s_%d" % [id, key, ch])
			await say([[who, Chat.topic_text(id, key, ch)]])
		advance_clock(1)
	await _talk_cam(id, false)
	busy = false
	update_hud()
	if id == "pogodin" and GameState.has_flag("opened_door") and not GameState.has_flag("pogodin_noted_door"):
		GameState.set_flag("pogodin_noted_door")
		GameState.adjust("suspicion", 4)
	npcs.talking_id = ""
	npcs.director.pause_actor(id, false)


## Применить выбранный вариант: доверие, флаг, параметры, ответные реплики.
func apply_opt(o: Dictionary) -> void:
	for k in o.get("trust", {}).keys():
		GameState.change_trust(k, o.trust[k])
	if o.get("flag", "") != "":
		GameState.set_flag(o.flag)
	for k in o.get("fx", {}).keys():
		GameState.adjust(k, int(o.fx[k]))
	var r: Array = o.get("reply", [])
	if not r.is_empty():
		await say(r)


func _rest() -> void:
	if waiting_line > 0:
		await _say_free([["", "Лампочка вызова горит. Сейчас не до сна."]])
		return
	var near: Array = npcs.nearest_visible(player.global_position)
	var caught: bool = near[0] in ["kolenchenko", "pogodin"] and float(near[1]) < 7.0
	await _fade_to(1.0, 0.4)
	Sfx.play("rustle", -4.0)
	await get_tree().create_timer(1.0).timeout
	advance_clock(20)
	GameState.adjust("fatigue", -30)
	GameState.adjust("composure", 8)
	GameState.set_flag("rested_once")
	await _fade_to(0.0, 0.4)
	if caught:
		GameState.adjust("discipline", -3)
		GameState.adjust("suspicion", 4)
		await _say_free([["", "Ты уснул на двадцать минут. Тебя заметили."], [Content.NPCS[near[0]].name, "Спать на дежурстве — под рапорт. Запомнил."]])
	else:
		await _say_free([["", "Ты прилёг на двадцать минут. Стало легче."]])


func _phone() -> void:
	var ch := GameState.chapter
	if ch >= int(Content.REPAIRS.power.ch) and GameState.repairs.get("power", "") != "ok":
		await _say_free([["", "Трубка молчит. Нет питания: блок под столом, надо проверить."]])
		return
	if ch < 2:
		await _say_free(Story.examine("phone", ch))
		return
	await say([["", "Прямая линия на дежурного. Гудок. Трубку снимает Погодин."], ["Погодин", "Слушаю."]])
	var idx: int = await choose(["Доложить о странных звонках", "Попросить смену на час", "Положить трубку"])
	match idx:
		0:
			await apply_opt({"reply": [["Вы", "Товарищ майор, на линию звонят с несуществующего номера."], ["Погодин", "Запишите. И не болтайте."]], "trust": {"pogodin": 1}, "fx": {"suspicion": 4, "discipline": 1}, "flag": "reported_phone"})
		1:
			await apply_opt({"reply": [["Погодин", "Через час. Не раньше."]], "trust": {}, "fx": {"fatigue": -10, "discipline": -1}, "flag": ""})
			advance_clock(10)
		_:
			Sfx.play("plug_out", -8.0)
	busy = false
	update_hud()


func _zone_board() -> void:
	if GameState.chapter < 4:
		await _say_free(Content.examine("zone_board", GameState.chapter))
		return
	await _read_doc("zone_tag")
	if GameState.has_flag("zone_cord_pulled"):
		return
	var idx: int = await choose(["Вынуть тёплый шнур из гнезда 13", "Не трогать"])
	if idx == 0:
		GameState.set_flag("zone_cord_pulled")
		GameState.set_flag("line13_open")
		GameState.adjust("composure", -10)
		GameState.adjust("suspicion", 3)
		Sfx.play("plug_out")
		world.flicker(1.2, 1.0)
		Sfx.play("whisper", -6.0)
		GameState.add_journal(clock_str(), "Я вынул шнур из тринадцатого гнезда старого коммутатора. Тринадцатая теперь слышит меня.", true)
		await _say_free([["Голос", "Спасибо. Теперь я знаю, где ты.", "!"]])
	else:
		busy = false
		update_hud()


# ---------- ремонт ----------

func _repair_hotspot(hid: String) -> void:
	var rid := ""
	for k in Content.REPAIRS.keys():
		if Content.REPAIRS[k].hotspot == hid:
			rid = k
	if rid == "":
		return
	var r: Dictionary = Content.REPAIRS[rid]
	if GameState.repairs.get(rid, "") == "ok":
		await _say_free([["", "Исправно. Работает."]])
		return
	if GameState.chapter < int(r.ch):
		await _say_free([["", "Пока исправно: %s." % r.title.to_lower()]])
		return
	var m := RepairMinigame.new()
	m.repair_id = rid
	m.kind = r.kind
	m.title_text = r.title
	m.description_text = r.desc
	repair_open = true
	ui.add_child(m)
	m.completed.connect(_on_repair_done)
	await m.closed
	repair_open = false


func _on_repair_done(ok: bool, rid: String) -> void:
	var r: Dictionary = Content.REPAIRS[rid]
	if ok:
		GameState.repairs[rid] = "ok"
		GameState.set_flag("repair_" + rid)
		GameState.adjust("discipline", 2)
		GameState.adjust("composure", 3)
		GameState.add_journal(clock_str(), "Устранена неисправность: %s." % r.title.to_lower(), false, "service")
		advance_clock(6)
		if rid == "vent_light":
			world.set_light_level(1.0)
	else:
		GameState.repairs[rid] = "fail"
		GameState.adjust("composure", -3)
		GameState.adjust("discipline", -1)
		GameState.add_journal(clock_str(), "Не удалось устранить: %s. Нужно вернуться." % r.title.to_lower(), false, "service")
		advance_clock(6)


# ---------- атмосферные события ----------

func _on_ambient(id: String, intensity: float) -> void:
	if _amb_lock or busy or pause_open or repair_open:
		return
	if not walking and look_mode:
		pass
	var pos: Vector3 = (player.global_position if walking else Vector3(0, 0, -0.45))
	match id:
		"pipe_tick":
			Sfx.play_at("pipe_tick", pos + Vector3(randf_range(-3, 3), 2.2, randf_range(-3, 3)), -8.0 + intensity * 4.0)
		"distant_steps":
			_amb_lock = true
			var at := Vector3(6.0, 1.0, 0.55) if walking and pos.x > 3.0 else Vector3(3.3, 1.0, 0.55)
			Sfx.play_at("steps_far", at, -6.0 + intensity * 4.0)
			await get_tree().create_timer(3.2).timeout
			_amb_lock = false
		"lamp_flicker":
			if GameState.repairs.get("vent_light", "") == "ok" and GameState.chapter < 5 and randf() < 0.7:
				return
			world.flicker(0.4 + intensity, 1.0)
			Sfx.play("buzz", -10.0)
		"radio_static":
			Sfx.play("radio_burst", -16.0 + intensity * 4.0)
			glitch(0.25, 0.6)
		"vent_pause":
			_amb_lock = true
			Sfx.play("vent_stop", -14.0)
			Sfx.loop_volume("hum_vent", -50.0, 0.4)
			await get_tree().create_timer(2.6 + intensity * 2.0).timeout
			Sfx.loop_volume("hum_vent", -14.0, 1.5)
			await get_tree().create_timer(1.6).timeout
			_amb_lock = false


# ---------- журнал с категориями и документами ----------

func open_journal() -> void:
	if _jtabs_row == null:
		_jtabs_row = HBoxContainer.new()
		_jtabs_row.add_theme_constant_override("separation", 4)
		var vb := journal_list.get_parent().get_parent()
		vb.add_child(_jtabs_row)
		vb.move_child(_jtabs_row, 1)
		for p in [["all", "ВСЕ"], ["service", "СЛУЖЕБНЫЕ"], ["personal", "ЛИЧНЫЕ"], ["strange", "НЕОБЪЯСНИМОЕ"], ["docs", "ДОКУМЕНТЫ"], ["people", "ЛИЦА"]]:
			var b := _button(p[1])
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 8)
			b.pressed.connect(func(): _jtab = p[0]; _fill_journal())
			_jtabs_row.add_child(b)
	_fill_journal()
	Sfx.play("page", -4.0)
	journal_panel.visible = true
	board.enabled = false


func _fill_journal() -> void:
	for c in journal_list.get_children():
		c.queue_free()
	var fs := body_size()
	if _jtab == "docs":
		if GameState.docs_found.is_empty():
			journal_list.add_child(_label("Документов пока нет. Осматривай помещения.", fs, Color(0.3, 0.2, 0.15)))
		for id in GameState.docs_found:
			var d: Dictionary = Content.DOCS[id]
			var row := HBoxContainer.new()
			var rb := _button(d.title)
			rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rb.pressed.connect(func(): await narr("«%s»\n\n%s" % [d.title, d.text]); busy = false)
			row.add_child(rb)
			var star := _button("★" if GameState.evidence_marked.has(id) else "☆")
			star.custom_minimum_size = Vector2(36, 26)
			star.pressed.connect(func(): GameState.toggle_evidence(id); star.text = "★" if GameState.evidence_marked.has(id) else "☆")
			row.add_child(star)
			journal_list.add_child(row)
		return
	if _jtab == "people":
		if GameState.met.is_empty():
			journal_list.add_child(_label("Вы пока никого не встретили. Выйдите из помещения связи.", fs, Color(0.3, 0.2, 0.15)))
		for id in Content.NPCS.keys():
			if not GameState.met.has(id):
				continue
			var d: Dictionary = Content.NPCS[id]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var tex := AtlasTexture.new()
			tex.atlas = load("res://assets/textures/chars/face_%s.png" % id)
			tex.region = Rect2(64, 34, 128, 100)
			var tr := TextureRect.new()
			tr.texture = tex
			tr.custom_minimum_size = Vector2(52, 40)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_SCALE
			row.add_child(tr)
			var l2 := _label("%s %s\n%s" % [String(d.title).split(",")[0], d.name, d.bio], fs, Color(0.12, 0.1, 0.2))
			l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l2)
			journal_list.add_child(row)
		return
	var shown := 0
	for e in GameState.journal:
		if _jtab != "all" and e.get("cat", "strange" if e.strange else "service") != _jtab:
			continue
		var l := _label("%s  %s" % [e.time, e.text], fs, Color(0.55, 0.12, 0.1) if e.strange else Color(0.12, 0.1, 0.2))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		journal_list.add_child(l)
		shown += 1
	if shown == 0:
		journal_list.add_child(_label("Записей пока нет.", fs, Color(0.3, 0.2, 0.15)))


# ---------- пауза и настройки ----------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and not (menu != null and menu.visible):
		if pause_open:
			close_pause()
		else:
			open_pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not (menu != null and menu.visible):
		if pause_open:
			close_pause()
		else:
			open_pause()


func safe_to_save() -> bool:
	return not in_call and waiting_line <= 0 and not busy and not repair_open


func open_pause() -> void:
	if pause_open:
		return
	pause_open = true
	get_tree().paused = true
	_build_pause()


func close_pause() -> void:
	pause_open = false
	get_tree().paused = false
	if pause_layer != null:
		pause_layer.queue_free()
		pause_layer = null
	Settings.save_settings()


func _pbox(title: String) -> VBoxContainer:
	if pause_layer != null:
		pause_layer.queue_free()
	pause_layer = CanvasLayer.new()
	pause_layer.layer = 80
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_layer.add_child(root)
	var sh := ColorRect.new()
	sh.color = Color(0, 0, 0, 0.85)
	sh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(sh)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 90
	panel.offset_right = -90
	panel.offset_top = 14
	panel.offset_bottom = -14
	panel.add_theme_stylebox_override("panel", _style(Color(0.03, 0.04, 0.03, 0.97), Color(0.45, 0.42, 0.3)))
	root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	var t := _label(title, 14, C_BRASS)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	return vb


func _build_pause() -> void:
	var vb := _pbox("ПАУЗА")
	var b1 := _button("ПРОДОЛЖИТЬ")
	b1.custom_minimum_size = Vector2(0, 36)
	b1.pressed.connect(close_pause)
	vb.add_child(b1)
	var b2 := _button("СОХРАНИТЬ" if safe_to_save() else "СОХРАНИТЬ (недоступно: идёт вызов или сцена)")
	b2.custom_minimum_size = Vector2(0, 36)
	b2.disabled = not safe_to_save()
	b2.pressed.connect(func():
		GameState.clock_min = clock_min
		GameState.save_game()
		b2.text = "СОХРАНЕНО")
	vb.add_child(b2)
	var b3 := _button("НАСТРОЙКИ")
	b3.custom_minimum_size = Vector2(0, 36)
	b3.pressed.connect(build_settings.bind(false))
	vb.add_child(b3)
	var b4 := _button("В МЕНЮ")
	b4.custom_minimum_size = Vector2(0, 36)
	b4.pressed.connect(_confirm_exit)
	vb.add_child(b4)


func _confirm_exit() -> void:
	var vb := _pbox("ВЫЙТИ В МЕНЮ?")
	vb.add_child(_label("Несохранённый прогресс текущей сцены будет потерян. Автосохранение сохранилось в начале главы или перед последним вызовом.", 12, C_TEXT))
	var y := _button("ДА, В МЕНЮ")
	y.custom_minimum_size = Vector2(0, 36)
	y.pressed.connect(func():
		close_pause()
		request_exit_to_menu())
	vb.add_child(y)
	var n := _button("НЕТ, НАЗАД")
	n.custom_minimum_size = Vector2(0, 36)
	n.pressed.connect(_build_pause)
	vb.add_child(n)


func request_exit_to_menu() -> void:
	get_tree().reload_current_scene()


func build_settings(from_menu: bool) -> void:
	if from_menu:
		pause_open = true
		get_tree().paused = true
	var vb := _pbox("НАСТРОЙКИ")
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	sc.add_child(list)
	for p in [["Master", "Общая громкость"], ["Ambience", "Фон (вентиляция, гул)"], ["Effects", "Эффекты"], ["Voices", "Голоса"], ["Music", "Музыка"]]:
		_slider(list, p[1], 0.0, 1.0, Settings.vol[p[0]], func(v): Settings.vol[p[0]] = v; Settings.apply())
	_slider(list, "Чувствительность камеры", 0.4, 2.5, Settings.sensitivity, func(v): Settings.sensitivity = v; Settings.apply())
	_slider(list, "Размер текста", 0.8, 1.6, Settings.text_scale, func(v): Settings.text_scale = v; Settings.apply())
	list.add_child(_label("Картинка", 12, C_BRASS))
	var qrow := HBoxContainer.new()
	list.add_child(qrow)
	var names := ["ЧИСТАЯ", "СТАНДАРТ", "РЕТРО (ДРОЖАНИЕ)"]
	for i in 3:
		var qb := _button(names[i] + (" ●" if Settings.quality == i else ""))
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.custom_minimum_size = Vector2(0, 34)
		qb.pressed.connect(func(): Settings.quality = i; Settings.apply(); build_settings(false if not from_menu else true))
		qrow.add_child(qb)
	var back := _button("НАЗАД")
	back.custom_minimum_size = Vector2(0, 36)
	back.pressed.connect(func():
		Settings.save_settings()
		if from_menu:
			close_pause()
		else:
			_build_pause())
	vb.add_child(back)


func _slider(parent: Control, text: String, lo: float, hi: float, val: float, cb: Callable) -> void:
	parent.add_child(_label(text, 12, C_TEXT))
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = val
	s.custom_minimum_size = Vector2(0, 28)
	s.value_changed.connect(cb)
	parent.add_child(s)
