extends Node
## Служебный скрипт: делает скриншоты игры в CI (включается переменной окружения LASTLINE_SHOTS).
## В обычной игре не используется.

var m


func _ready() -> void:
	m = get_parent()
	_run.call_deferred()


func _save(shot_name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var dir := OS.get_environment("LASTLINE_SHOTS")
	img.save_png(dir.path_join(shot_name + ".png"))
	print("SHOT ", shot_name, " ", img.get_size())


func _pause(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run() -> void:
	await _pause(2.0)
	await _save("01_menu")
	m.menu.visible = false
	m.board.visible = true
	m.clock_label.visible = true
	m.set_clock("02:14")
	m.set_look(false)
	m.board.set_lamp(5, true)
	m.board.set_lamp(13, true)
	m.board.plug_front(1)
	m.board.plug_rear(2)
	m.world.set_lamp(5, true)
	await _pause(1.0)
	await _save("02_board")
	m.show_line("Ковалёв", "Проходи, молодой. Я прапорщик Ковалёв. Здесь будешь сидеть ты.")
	await _pause(4.5)
	await _save("03_dialogue")
	m.tapped.emit()
	await _pause(0.3)
	m.dlg.visible = false
	m.tap_catcher.visible = false
	m.set_look(true)
	for id in ["door", "shelf", "vent", "map", "phone", "board"]:
		m.world.look_at_point(id)
		await _pause(1.6)
		await _save("look_" + id)
	m.world.show_figure(true)
	m.world.door_angle(75.0, 0.1)
	m.world.look_at_point("door")
	await _pause(1.6)
	await _save("look_door_open_figure")
	m.world.show_figure(false)
	m.world.door_angle(0.0, 0.1)
	m.world.flicker(0.5, 0.0)
	m.world.look_at_point("board")
	await _pause(1.2)
	await _save("dark_blackout")
	m.world.set_light_level(1.0)
	m.set_look(false)
	GameState.add_journal("02:14", "Звонок с линии 13?? Голос... не записывать.")
	GameState.add_journal("03:33", "Не отвечай ему. Он знает, что ты слушаешь.", true)
	m.open_journal()
	await _pause(0.6)
	await _save("04_journal")
	m.close_journal()
	m.narr("ГЛАВА I\n«ПРИБЫТИЕ»")
	await _pause(1.5)
	await _save("05_narr")
	get_tree().quit()
