extends Control
## Временная заглушка для проверки сборки. Будет заменена основной игрой.

func _ready() -> void:
	var l := Label.new()
	l.text = "ПОСЛЕДНЯЯ ЛИНИЯ\n(сборка работает)"
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(l)
	Sfx.loop("hum_vent", -10.0)
