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
	# NPC крупным планом
	m.npcs.talking_id = "pogodin"
	await _at(m.npcs.actors["pogodin"].global_position + Vector3(0, 0, 1.6), 0, 0)
	await _shot("13_npc_pogodin")
	get_tree().quit()
