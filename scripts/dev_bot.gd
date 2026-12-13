extends Node
## Служебный автотест: бот проходит игру целиком (LASTLINE_BOT=<seed>). В обычной игре не используется.

var m
var rng := RandomNumberGenerator.new()
var last_progress := ""
var stall := 0.0
var explored := {}
var log_lines: Array = []


func _ready() -> void:
	m = get_parent()
	rng.seed = int(OS.get_environment("LASTLINE_BOT"))
	Engine.time_scale = 12.0
	_main.call_deferred()


func _log(s: String) -> void:
	print("BOT ", s)


func _main() -> void:
	await get_tree().create_timer(1.0).timeout
	var cont := OS.has_environment("LASTLINE_BOT_CONTINUE")
	m._start(not cont)
	_explore_loop.call_deferred()
	var t := 0.0
	while true:
		await get_tree().create_timer(0.05).timeout
		t += 0.05
		_tick()
		var prog := "%d:%d:%s:%s" % [GameState.chapter, GameState.step, str(m.waiting_line), m.dlg_text.text.left(20)]
		if prog == last_progress:
			stall += 0.05
		else:
			stall = 0.0
			last_progress = prog
		var stop_ch := int(OS.get_environment("LASTLINE_BOT_STOPCH")) if OS.has_environment("LASTLINE_BOT_STOPCH") else 0
		if stop_ch > 0 and GameState.chapter == stop_ch and GameState.step >= 3 and m.safe_to_save():
			GameState.clock_min = m.clock_min
			GameState.save_game()
			_log("SAVED ch=%d step=%d clock=%d flags=%d docs=%d" % [GameState.chapter, GameState.step, m.clock_min, GameState.flags.size(), GameState.docs_found.size()])
			get_tree().quit(0)
			return
		if stall > 25.0:
			_log("STALL at %s busy=%s walking=%s interacting=%s free=%s repair=%s dlg=%s narr=%s choice=%s tap=%s typing=%s hint=%s clk=%s dbg=%s sl=%s fl=%s incall=%s tl=%s" % [prog, m.busy, m.walking, m.interacting, m.free_active, m.repair_open, m.dlg.visible, m.narr_panel.visible, m.choice_box.visible, m.tap_catcher.visible, m._typing, m.hint_label.text, m.clock_label.text, m.dbg, m.sl_dbg, m.free_left, m.in_call, m.get_tree().get_node_count() if false else m.board.visible])
			get_tree().quit(2)
			return
		if not m._running and t > 3.0:
			_log("FINISHED endings=%s trust=%s cons=%s docs=%d flags=%d repairs=%s" % [GameState.unlocked_endings, GameState.trust, GameState.cons.values, GameState.docs_found.size(), GameState.flags.size(), GameState.repairs])
			get_tree().quit(0)
			return


func _tick() -> void:
	if OS.has_environment("LASTLINE_BOT_FORCE") and GameState.chapter == 5 and GameState.step >= 1 and not GameState.has_flag("_forced"):
		GameState.set_flag("_forced")
		match OS.get_environment("LASTLINE_BOT_FORCE"):
			"sryv": GameState.cons.values["composure"] = 5
			"proverka": GameState.cons.values["suspicion"] = 60
	# повторяющиеся нажатия
	if m.repair_open:
		for c in m.ui.get_children():
			if c is RepairMinigame and not c.is_queued_for_deletion():
				if rng.randf() < 0.6:
					c._finish(true)
				else:
					c._close()
		return
	if m.choice_box.visible and m.choice_box.get_child_count() > 1:
		var n: int = m.choice_box.get_child_count() - 1
		if OS.has_environment("LASTLINE_BOT_FORCE") and GameState.chapter == 5 and n >= 4:
			_log("FINAL_OPTIONS=%d" % n)
			m.choice_made.emit(n - 1)
		else:
			m.choice_made.emit(rng.randi_range(0, n - 1))
		return
	if m.tap_catcher.visible or m.narr_panel.visible:
		if m._typing:
			m._skip_type = true
		else:
			m.tapped.emit()
		return
	if m.journal_panel.visible:
		m.close_journal()
		return
	if m.free_active and not m.walking and not m.interacting and rng.randf() < 0.02:
		m.free_left = 0.0
	if m.waiting_line > 0 and not m.walking:
		m.board.jack_pressed.emit(m.waiting_line)
		return
	var h: String = m.hint_label.text
	if h.begins_with("СОЕДИНИ С: "):
		var id := int(h.substr(11, 2))
		m.board.jack_pressed.emit(id)


func _explore_loop() -> void:
	while true:
		await get_tree().create_timer(0.7).timeout
		if not m._running or m.busy or m.interacting:
			continue
		if m.free_active and not m.walking and rng.randf() < 0.5:
			await m.enter_walk()
		if m.walking and not m.interacting and not m.busy:
			var all: Array = _targets()
			if all.is_empty():
				continue
			var c: Object = all[rng.randi() % all.size()]
			explored[c.get_meta("interaction_id")] = true
			await m._on_interact(c)
			if rng.randf() < 0.25 and m.waiting_line <= 0:
				m.back_to_desk()
		elif m.walking and m.waiting_line > 0 and not m.interacting:
			await m.back_to_desk()


func _targets() -> Array:
	var out: Array = []
	for n in m.world.bunker.props.get_children():
		if n is StaticBody3D and n.has_meta("interaction_id"):
			out.append(n)
	for id in m.world.bunker.doors.keys():
		out.append(m.world.bunker.doors[id].hit)
	for id in m.npcs.actors.keys():
		var a: Node3D = m.npcs.actors[id]
		if a.visible:
			for c in a.get_children():
				if c is StaticBody3D and c.has_meta("interaction_id"):
					out.append(c)
	return out
