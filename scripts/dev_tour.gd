extends Node
## Служебный скрипт: облёт бункера со скриншотами (LASTLINE_TOUR=<папка>). В обычной игре не используется.

var m


func _ready() -> void:
	m = get_parent()
	_run.call_deferred()


func _shot(n: String) -> void:
	for i in 4:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(OS.get_environment("LASTLINE_TOUR").path_join(n + ".png"))
	print("SHOT ", n, " ", img.get_size())


func _at(pos: Vector3, yaw_deg: float, pitch_deg := 0.0) -> void:
	m.player.teleport(pos, deg_to_rad(yaw_deg))
	m.player.face(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await get_tree().create_timer(0.5).timeout


func _run() -> void:
	await get_tree().create_timer(1.5).timeout
	await _shot("00_menu")
	GameState.reset()
	GameState.chapter = 4
	GameState.set_flag("zone_key")
	m.menu.visible = false
	m.clock_label.visible = true
	m.set_clock("23:40")
	m.chapter_started()
	m.npcs.set_state(4, 23 * 60 + 40)
	m.npcs.snap_all()
	m.board.visible = true
	m.set_look(false)
	await get_tree().create_timer(0.6).timeout
	await _shot("01_desk")
	m.show_line("Погодин", "Телефонист. Связь держится? Докладывай, что слышишь на линии.")
	await get_tree().create_timer(3.0).timeout
	await _shot("01b_dialog")
	m.tapped.emit()
	await get_tree().create_timer(0.2).timeout
	m.choose(["Так точно, товарищ майор", "А если лампа 13?", "[УЙТИ]"])
	await get_tree().create_timer(0.4).timeout
	await _shot("01c_choice")
	m.choice_made.emit(0)
	await get_tree().create_timer(0.3).timeout
	m.dlg.visible = false
	m.tap_catcher.visible = false
	m.busy = false
	await m.enter_walk()
	m.hud.visible = false
	var views := [
		["02_comm_room", Vector3(0, 0, -0.45), 180, 0],
		["03_comm_door", Vector3(1.6, 0, 0.55), -90, 0],
		["04_corridor", Vector3(3.2, 0, 0.55), -90, 0],
		["05_corridor_mid", Vector3(7.0, 0, 0.55), -90, 0],
		["06_rest_room", Vector3(4.65, 0, 1.9), 180, -5],
		["07_apparatus", Vector3(9.35, 0, 1.9), 180, -3],
		["08_officer", Vector3(4.65, 0, -0.7), 0, -3],
		["09_guard", Vector3(9.35, 0, -0.7), 0, -3],
		["10_zone_door", Vector3(10.5, 0, 0.55), -90, 0],
		["11_zone", Vector3(13.2, 0, 0.55), -90, 0],
		["12_stairs", Vector3(11.7, 0, -0.7), 0, 0],
	]
	for v in views:
		m.world.bunker.set_door_open("rest", true, 0.01)
		m.world.bunker.set_door_open("apparatus", true, 0.01)
		m.world.bunker.set_door_open("officer", true, 0.01)
		m.world.bunker.set_door_open("guard", true, 0.01)
		m.world.bunker.set_door_open("zone", true, 0.01)
		m.world.bunker.set_door_open("stairs", true, 0.01)
		await _at(v[1], v[2], v[3])
		await _shot(v[0])
	# NPC крупным планом: каждого ставим в коридоре напротив игрока
	m.world.bunker.set_door_open("comm", true, 0.01)
	for id in m.npcs.actors.keys():
		var a: Node3D = m.npcs.actors[id]
		a.visible = true
		m.npcs.director.pause_actor(id, true)
	GameState.chapter = 4
	for t in ["k1","p1","sh1","se1","pl1","v1","s2","k2","sh2"]:
		GameState.set_flag("talk_" + t)
	for id in ["selezn", "pogodin", "kolenchenko", "malyuk", "shalaev", "vlasov"]:
		for o in m.npcs.actors.keys():
			(m.npcs.actors[o] as Node3D).global_position = Vector3(30, 0, 30)
		var a: Node3D = m.npcs.actors[id]
		a.global_position = Vector3(5.0, 0, 0.55)
		a.rotation.y = deg_to_rad(90)
		await _at(Vector3(4.0, 0, 0.55), -90, 0)
		m._talk(id)
		await get_tree().create_timer(1.3).timeout
		await _shot("30_talk_" + id)
		m.choice_made.emit(0)
		await get_tree().create_timer(0.3).timeout
		await _shot("31_answer_" + id)
		m.tapped.emit()
		await get_tree().create_timer(0.3).timeout
		m.choice_made.emit(2)
		await get_tree().create_timer(1.0).timeout
		m.dlg.visible = false
		m.tap_catcher.visible = false
		m.choice_box.visible = false
	get_tree().quit()
