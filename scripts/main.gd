extends "res://scripts/explore.gd"
## Главный сценарий игры: меню, смены, звонки, события, концовки.

signal _wj

var _wj_id := -1
var _wj_done := false
var _ring_gen := 0
var _mistakes := 0
var _running := false


func _ready() -> void:
	GameState.load_endings_only()
	build_scene()
	build_explore()
	board.jack_pressed.connect(func(_id): Sfx.play("relay_click", -10.0))
	_build_menu()
	show_menu()
	if OS.has_environment("LASTLINE_BOT"):
		add_child(preload("res://scripts/dev_bot.gd").new())
	elif OS.has_environment("LASTLINE_TOUR"):
		add_child(preload("res://scripts/dev_tour.gd").new())
	elif OS.has_environment("LASTLINE_SHOTS"):
		add_child(preload("res://scripts/shots.gd").new())


func _process(delta: float) -> void:
	explore_process(delta)
	if menu != null and menu.visible:
		var t := Time.get_ticks_msec() * 0.001
		world.target_yaw = sin(t * 0.12) * 0.6
		world.target_pitch = -0.05 + sin(t * 0.2) * 0.04


# ---------- меню ----------

func _build_menu() -> void:
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(menu)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.72)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(bg)
	var title := _label("ПОСЛЕДНЯЯ ЛИНИЯ", 24, Color(0.85, 0.3, 0.25))
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.offset_left = -200
	title.offset_right = 200
	title.offset_top = 38
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(title)
	var sub := _label("психологический хоррор", 11, Color(0.6, 0.6, 0.55))
	sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sub.offset_left = -200
	sub.offset_right = 200
	sub.offset_top = 82
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(sub)
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.offset_left = -110
	vb.offset_right = 110
	vb.offset_top = -40
	vb.offset_bottom = 150
	vb.add_theme_constant_override("separation", 8)
	menu.add_child(vb)
	var b_new := _button("НАЧАТЬ СМЕНУ")
	b_new.custom_minimum_size = Vector2(0, 32)
	b_new.pressed.connect(func(): _start(true))
	vb.add_child(b_new)
	var b_cont := _button("ПРОДОЛЖИТЬ")
	b_cont.custom_minimum_size = Vector2(0, 32)
	b_cont.pressed.connect(func(): _start(false))
	b_cont.name = "ContinueButton"
	vb.add_child(b_cont)
	var b_set := _button("НАСТРОЙКИ")
	b_set.custom_minimum_size = Vector2(0, 32)
	b_set.pressed.connect(func(): build_settings(true))
	vb.add_child(b_set)
	var b_end := _button("КОНЦОВКИ")
	b_end.custom_minimum_size = Vector2(0, 32)
	b_end.pressed.connect(_show_endings)
	vb.add_child(b_end)


func show_menu() -> void:
	busy = true
	update_hud()
	hud.visible = false
	board.visible = false
	hint_label.visible = false
	clock_label.visible = false
	menu.visible = true
	var cont := menu.find_child("ContinueButton", true, false)
	if cont != null:
		cont.visible = GameState.has_save()
	Sfx.stop_all_loops()
	Sfx.loop("drone_title", -8.0)
	world.enable_free_look()
	world.set_light_level(1.0)
	post_mat.set_shader_parameter("tint_amount", 0.0)


func _show_endings() -> void:
	var lines := "КОНЦОВКИ\n\n"
	for id in GameState.ENDINGS:
		if GameState.unlocked_endings.has(id):
			lines += Story.ending(id).title + "\n"
		else:
			lines += "???\n"
	menu.visible = false
	await narr(lines)
	menu.visible = true
	busy = true
	update_hud()
	hud.visible = false


# ---------- запуск игры ----------

func _start(new_game: bool) -> void:
	if _running:
		return
	_running = true
	var resumed := false
	if new_game:
		GameState.reset()
	else:
		resumed = GameState.load_game()
		if not resumed:
			GameState.reset()
	menu.visible = false
	Sfx.stop_all_loops()
	Sfx.loop("hum_vent", -14.0)
	Sfx.loop("buzz", -28.0)
	board.visible = true
	board.enabled = true
	board.clear_plugs()
	board.clear_lamps()
	clock_label.visible = true
	hint_label.visible = true
	hint_label.text = ""
	_mistakes = 0
	waiting_line = -1
	busy = false
	walking = false
	interacting = false
	in_call = false
	world.use_walk_camera(false)
	set_look(false)
	world.set_light_level(1.0)
	world.lamps_off_all()
	world.show_figure(false)
	world.door_angle(0.0, 0.1)
	set_clock(clock_str_from(GameState.clock_min) if resumed else "22:00")
	await _run_game(resumed)
	_running = false
	show_menu()


func clock_str_from(minutes: int) -> String:
	var m := minutes % (24 * 60)
	return "%02d:%02d" % [m / 60, m % 60]


func _run_game(resumed: bool = false) -> void:
	var first := true
	while GameState.chapter <= 5:
		GameState.clock_min = clock_min
		GameState.save_game()
		post_mat.set_shader_parameter("grain", 0.05 + 0.012 * GameState.chapter + (100 - GameState.value("composure")) * 0.0006)
		var steps := Story.chapter(GameState.chapter)
		var start := GameState.step if (resumed and first) else 0
		first = false
		chapter_started()
		for i in range(start, steps.size()):
			var s: Dictionary = steps[i]
			GameState.step = i
			if s.get("if", "") != "" and not GameState.has_flag(s["if"]):
				continue
			if s.get("unless", "") != "" and GameState.has_flag(s["unless"]):
				continue
			if s.t in ["call", "choice", "final"]:
				GameState.clock_min = clock_min
				GameState.save_game()
			var r: String = await _run_step(s)
			_last_t = s.t
			if r == "ended":
				return
			GameState.step = i + 1
		GameState.step = 0
		GameState.chapter += 1


var _last_t := ""


func _run_step(s: Dictionary) -> String:
	if s.t in ["narr", "say", "event", "choice", "final"]:
		await ensure_desk()
	match s.t:
		"narr":
			await narr(s.text)
		"say":
			await say(s.lines)
			busy = false
			update_hud()
		"clock":
			set_clock(s.v)
		"wait":
			await get_tree().create_timer(s.s).timeout
		"event":
			await _run_event(s)
		"choice":
			await _run_choice(s.options)
			busy = false
			update_hud()
		"call":
			await _run_call(s)
		"ghost":
			await _run_ghost(s)
		"fx":
			for k in s.fx.keys():
				GameState.adjust(k, int(s.fx[k]))
		"final":
			await _run_final()
			return "ended"
	return ""


# ---------- осмотр ----------

func on_world_tap(pos: Vector2) -> void:
	var id: String = world.pick(pos)
	if id == "":
		return
	if id == "board":
		set_look(false)
		return
	world.look_at_point(id)
	if id == "journal":
		open_journal()
		return
	var lines: Array = Story.examine(id, GameState.chapter)
	if lines.is_empty():
		return
	await say(lines)
	busy = false
	update_hud()


# ---------- ожидание нажатия на гнездо ----------

func _on_jack(id: int) -> void:
	if not _wj_done:
		_wj_done = true
		_wj_id = id
		_wj.emit()


func _on_wj_timeout() -> void:
	if not _wj_done:
		_wj_done = true
		_wj_id = -1
		_wj.emit()


func _wait_jack(timeout: float = -1.0) -> int:
	_wj_done = false
	_wj_id = -1
	board.jack_pressed.connect(_on_jack)
	var tm: SceneTreeTimer = null
	if timeout > 0.0:
		tm = get_tree().create_timer(timeout)
		tm.timeout.connect(_on_wj_timeout)
	await _wj
	board.jack_pressed.disconnect(_on_jack)
	if tm != null and tm.timeout.is_connected(_on_wj_timeout):
		tm.timeout.disconnect(_on_wj_timeout)
	return _wj_id


func _ring_loop(line: int, gen: int) -> void:
	while waiting_line == line and gen == _ring_gen:
		Sfx.play("lamp_call", -4.0)
		world.set_lamp(line, true)
		await get_tree().create_timer(2.6).timeout


func _wait_for_answer(line: int) -> void:
	waiting_line = line
	board.set_lamp(line, true)
	world.set_lamp(line, true)
	busy = false
	update_hud()
	_ring_gen += 1
	_ring_loop(line, _ring_gen)
	hint_label.text = "ВХОДЯЩИЙ ВЫЗОВ: нажми на горящую лампочку"
	while true:
		var id: int = await _wait_jack()
		if id == line:
			break
		Sfx.play("error_buzz", -12.0)
	waiting_line = -1
	board.set_lamp(line, false)
	world.set_lamp(line, false)
	board.plug_front(line)
	Sfx.play("plug_in")
	Sfx.play("relay_click", -6.0)
	hint_label.text = ""
	if look_mode:
		set_look(false)


func _hangup() -> void:
	Sfx.play("plug_out")
	Sfx.play("relay_click", -8.0)
	board.clear_plugs()
	hint_label.text = ""


func _do_connect(target: int, front: int) -> void:
	hint_label.text = "СОЕДИНИ С: %02d %s" % [target, board.NAMES.get(target, "?")]
	busy = false
	update_hud()
	while true:
		var id: int = await _wait_jack()
		if id == target:
			break
		if id == front:
			continue
		board.plug_rear(id)
		Sfx.play("plug_in")
		await get_tree().create_timer(0.5).timeout
		Sfx.play("error_buzz", -8.0)
		_mistakes += 1
		if id == 13:
			await say([["", "Гнезда нет. Заглушка."]])
		else:
			await say([["", "Абонент: «Вы ошиблись. Это не ко мне.»"]])
		busy = false
		update_hud()
		board.plug_rear(-1)
	board.plug_rear(target)
	Sfx.play("plug_in")
	Sfx.play("relay_click", -6.0)
	hint_label.text = ""
	await get_tree().create_timer(0.6).timeout


# ---------- звонки ----------

func _call_prelude(line: int) -> void:
	if _last_t != "call":
		await free_time(randf_range(16.0, 26.0))
	await _wait_for_answer(line)
	if GameState.has_flag("ignored_call") and not GameState.has_flag("ignored_noted"):
		GameState.set_flag("ignored_noted")
		await say([["Погодин", "Телефонист, где вы ходите? Вызов горел."], ["Вы", "Виноват."]])


var dbg := ""


func _run_call(s: Dictionary) -> void:
	var line: int = s.line
	dbg = "prelude"
	await _call_prelude(line)
	await ensure_desk()
	in_call = true
	dbg = "req"
	await say(s.req)
	dbg = "after_req"
	if s.has("ask"):
		await _run_choice(s.ask)
	if s.get("strange_end", false):
		Sfx.play("static", -2.0)
		glitch(1.0, 1.0)
		await get_tree().create_timer(1.0).timeout
	var target: int = s.target
	if target > 0:
		dbg = "connect"
		await _do_connect(target, line)
		dbg = "talk"
		await say(s.talk)
	if s.has("after"):
		await say(s.after)
	_hangup()
	if s.jr != "":
		advance_clock(randi_range(3, 9))
		GameState.add_journal(clock_str(), s.jr)
	else:
		advance_clock(randi_range(3, 9))
	in_call = false
	busy = false
	update_hud()
	await get_tree().create_timer(0.8).timeout


func _run_ghost(s: Dictionary) -> void:
	var line: int = s.line
	await _call_prelude(line)
	await ensure_desk()
	in_call = true
	await say(s.talk)
	_hangup()
	if s.jr != "":
		advance_clock(randi_range(3, 9))
		GameState.add_journal(clock_str(), s.jr)
	in_call = false
	busy = false
	update_hud()
	await get_tree().create_timer(0.8).timeout


func _run_choice(options: Array) -> void:
	var labels: Array = []
	for o in options:
		labels.append(o.text)
	var idx: int = await choose(labels)
	await apply_opt(options[idx])


# ---------- события ----------

func _run_event(s: Dictionary) -> void:
	match s.name:
		"flicker":
			var flen: float = s.get("len", 1.0)
			world.flicker(flen)
			Sfx.play("buzz", -6.0)
			glitch(0.4, flen)
			await get_tree().create_timer(flen + 0.3).timeout
		"knock":
			set_look(true)
			world.look_at_point("door")
			await get_tree().create_timer(0.8).timeout
			world.door_knock()
			await get_tree().create_timer(2.0).timeout
		"static":
			var len2: float = s.get("len", 1.0)
			Sfx.play("static", -4.0)
			glitch(0.8, len2)
			await get_tree().create_timer(len2).timeout
		"lamp13":
			if s.get("secret", false):
				await _secret13(s.get("secs", 30.0))
			else:
				board.set_lamp(13, true)
				world.set_lamp(13, true)
				Sfx.play("lamp_call", -4.0)
				await get_tree().create_timer(float(s.get("secs", 6.0))).timeout
		"selfconnect":
			board.plug_front(s.a)
			Sfx.play("plug_in")
			await get_tree().create_timer(0.6).timeout
			board.plug_rear(s.b)
			Sfx.play("plug_in")
			Sfx.play("whisper", -8.0)
			await say(s.talk)
			_hangup()
			busy = false
			update_hud()
		"journal_strange":
			GameState.add_journal(s.time, s.text, true)
			Sfx.play("page", -2.0)
			glitch(0.6, 0.8)
			await get_tree().create_timer(0.8).timeout
		"show_journal":
			busy = true
			update_hud()
			open_journal()
			await journal_closed
			busy = false
			update_hud()
		"door_check":
			if GameState.has_flag("opened_door"):
				set_look(true)
				world.look_at_point("door")
				world.door_angle(75.0, 1.4)
				Sfx.play("door_creak", -4.0)
				await get_tree().create_timer(2.0).timeout
				Sfx.play("thud_far", -6.0)
				await get_tree().create_timer(1.4).timeout
				world.door_angle(0.0, 1.2)
				await get_tree().create_timer(1.4).timeout
			else:
				await get_tree().create_timer(1.0).timeout
			set_look(false)
			busy = false
			update_hud()


func _secret13(secs: float) -> void:
	board.set_lamp(13, true)
	world.set_lamp(13, true)
	waiting_line = 13
	busy = false
	update_hud()
	_ring_gen += 1
	_ring_loop(13, _ring_gen)
	var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
	while true:
		var remaining := float(t_end - Time.get_ticks_msec()) / 1000.0
		if remaining <= 0.0:
			break
		var id: int = await _wait_jack(remaining)
		if id == -1:
			break
		if id != 13:
			Sfx.play("error_buzz", -14.0)
			continue
		waiting_line = -1
		board.set_lamp(13, false)
		world.set_lamp(13, false)
		board.plug_front(13)
		Sfx.play("plug_in")
		var id2: int = await _wait_jack(12.0)
		if id2 == 13:
			board.plug_rear(13)
			Sfx.play("plug_in")
			Sfx.play("whisper", -6.0)
			GameState.set_flag("line13_open")
			await say([
				["Неизвестный", "Наконец-то. Ты первый, кто догадался.", "!"],
				["Неизвестный", "Не говори им. Пока.", "!"],
			])
			GameState.add_journal(clock_str(), "Л.13 соединена сама с собой. Кто-то ответил.", true)
		_hangup()
		busy = false
		update_hud()
		break
	waiting_line = -1
	board.set_lamp(13, false)
	world.set_lamp(13, false)
	hint_label.text = ""


# ---------- финал ----------

func _run_final() -> void:
	GameState.clock_min = clock_min
	GameState.save_game()
	if GameState.value("composure") <= 15:
		await narr("Ты смотришь на дверь, на шнуры, на лампу.\nВыбрать не получается. Руки не слушаются.\n\nСтук становится ровным, как пульс.")
		await _play_ending("sryv")
		return
	var opts: Array = ["Выдернуть шнур и ждать утра", "Ответить на последний вызов", "Открыть дверь"]
	var ids: Array = ["dembel", "smena", "soedinenie"]
	if GameState.has_flag("line13_open"):
		opts.append("Соединить тринадцатую с тринадцатой")
		ids.append("line13")
	if GameState.docs_found.size() >= 5 and GameState.docs_found.has("zone_ledger") and GameState.value("suspicion") < 45:
		opts.append("Составить рапорт и передать найденные журналы")
		ids.append("otchet")
	if GameState.value("suspicion") >= 45:
		opts.append("Впустить комиссию, которая стучит")
		ids.append("proverka")
	var idx: int = await choose(opts)
	await _play_ending(ids[idx])


func _ending_extra(id: String) -> String:
	var t := ""
	match id:
		"dembel":
			if GameState.has_flag("unplugged") and int(GameState.trust.selezn) >= 2:
				t = "\n\nНа КПП тебя ждёт капитан Селезнёв с чайником. Он единственный, кто помнит, что ты здесь был."
			elif not GameState.has_flag("unplugged"):
				t = "\n\nШнуры, которые ты не стал трогать раньше, к утру всё равно оказались выдернуты."
		"smena":
			if GameState.has_flag("kept_line") and int(GameState.trust.pogodin) >= 2:
				t = "\n\nПогодин лично вписывает тебя в график. Смена: ночная. Без даты окончания."
		"soedinenie":
			if GameState.has_flag("opened_door"):
				t = "\n\nЭту дверь ты уже открывал однажды. Теперь она ждала именно тебя."
		"line13":
			if GameState.has_flag("zone_cord_pulled"):
				t += "\n\nВ закрытой зоне старый коммутатор звонит одновременно с твоим."
	if GameState.repairs.values().count("ok") >= 3 and id != "sryv":
		t += "\n\nАппаратура работала безупречно до самого конца. Это тоже кто-то заметил."
	return t


func _play_ending(id: String) -> void:
	var e: Dictionary = Story.ending(id)
	world.flicker(1.6, 0.0)
	Sfx.play("static", -4.0)
	glitch(1.0, 1.5)
	await get_tree().create_timer(1.8).timeout
	await narr(e.text + _ending_extra(id))
	await narr("КОНЕЦ\n\n" + e.title)
	GameState.unlock_ending(id)
	GameState.chapter = 1
	GameState.step = 0
	GameState.clock_min = 22 * 60
	GameState.save_game()
