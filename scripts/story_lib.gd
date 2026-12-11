extends RefCounted
## Помощники для записи сценария. Реплика: [кто, текст] или [кто, текст, "!"] (странная реплика).

static func narr(text: String) -> Dictionary:
	return {"t": "narr", "text": text}


static func say(lines: Array) -> Dictionary:
	return {"t": "say", "lines": lines}


static func clock(v: String) -> Dictionary:
	return {"t": "clock", "v": v}


static func wait(s: float) -> Dictionary:
	return {"t": "wait", "s": s}


static func ev(name: String, args: Dictionary = {}) -> Dictionary:
	var d := {"t": "event", "name": name}
	d.merge(args)
	return d


static func choice(options: Array) -> Dictionary:
	return {"t": "choice", "options": options}


## Вариант выбора: текст кнопки, ответные реплики, эффекты.
static func opt(text: String, reply: Array = [], trust: Dictionary = {}, flag: String = "", fx: Dictionary = {}) -> Dictionary:
	return {"text": text, "reply": reply, "trust": trust, "flag": flag, "fx": fx}


## Условный шаг: выполняется только если флаг if_flag установлен / unless_flag нет.
static func cond(step: Dictionary, if_flag: String = "", unless_flag: String = "") -> Dictionary:
	step["if"] = if_flag
	step["unless"] = unless_flag
	return step


## Изменение скрытых параметров (дисциплина, подозрение, усталость, самообладание).
static func fx(values: Dictionary) -> Dictionary:
	return {"t": "fx", "fx": values}


## Звонок: лампочка на гнезде line, реплики звонящего req, просьба соединить с target,
## подслушанный разговор talk, запись в журнал jr. extra: ask (выбор), after (реплики после).
static func ring(line: int, who: String, req: Array, target: int, talk: Array, jr: String, extra: Dictionary = {}) -> Dictionary:
	var d := {"t": "call", "line": line, "who": who, "req": req, "target": target, "talk": talk, "jr": jr}
	d.merge(extra)
	return d


static func ghost(line: int, talk: Array, jr: String = "") -> Dictionary:
	return {"t": "ghost", "line": line, "talk": talk, "jr": jr}
