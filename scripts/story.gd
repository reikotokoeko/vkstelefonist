extends RefCounted
## Точка входа сценария и тексты осмотра помещения.

const A := preload("res://scripts/story_a.gd")
const B := preload("res://scripts/story_b.gd")

const VOICES := {
	"Селезнёв": "selezn", "Селезнёв (за стеной)": "selezn", "Погодин": "pogodin", "Неизвестный": "unknown",
	"Вы": "player", "Ваш голос": "player", "Караул": "soldier", "Солдат": "soldier", "Голос": "unknown",
	"Женщина": "caller", "Холоденов": "pogodin", "Коленченко": "pogodin", "Шалаев": "selezn", "Пономарёв": "selezn", "Малюк": "soldier", "Сергеев": "soldier", "Поляков": "soldier", "Власов": "selezn",
}


static func chapter(n: int) -> Array:
	match n:
		1: return A.ch1()
		2: return A.ch2()
		3: return B.ch3()
		4: return B.ch4()
		5: return B.ch5()
	return []


static func ending(id: String) -> Dictionary:
	return B.ending(id)


static func voice_for(who: String) -> String:
	return VOICES.get(who, "caller")


static func examine(id: String, chapter_no: int) -> Array:
	match id:
		"door":
			if chapter_no >= 4:
				return [["", "Дверь заперта. Но замок щёлкает. Изнутри. Хотя ты к нему не прикасался."]]
			if chapter_no >= 2:
				return [["", "Железная дверь. За ней тихо. Слишком тихо для объекта, где всегда кто-то ходит."]]
			return [["", "Железная дверь в коридор. Ключ у старшего смены."]]
		"vent":
			if chapter_no >= 3:
				return [["", "Из решётки доносится шёпот. Когда прислушиваешься, это просто воздух."]]
			return [["", "Вентиляционная решётка. Постоянный гул."]]
		"shelf":
			if chapter_no >= 5:
				return [["", "На нижней полке — журналы прежних смен. Все с одинаковой последней записью."]]
			return [["", "Стеллаж с запчастями, схемами и ржавыми штекерами."]]
		"map":
			if chapter_no >= 4:
				return [["", "Схема объекта. Помещение связи на ней обведено карандашом. Рядом пометка: «отсутствует»."]]
			return [["", "Схема объекта. Подземные уровни, коридоры. Помещение связи — в самом низу."]]
		"phone":
			if chapter_no >= 3:
				return [["", "Телефонный аппарат на столе. Ты уверен, что он стоял ровнее."]]
			return [["", "Старый телефонный аппарат. Прямая линия на дежурного."]]
		"journal":
			return [["", "Журнал смен. Нажми «ЖУРНАЛ» внизу, чтобы открыть."]]
		"board":
			return [["", "Коммутатор. Между двенадцатым и четырнадцатым гнёздом — пустая заглушка."]]
	return []
