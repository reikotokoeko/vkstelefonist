extends Node3D
class_name NPCDirector
## Управляет NPC без привязки к конкретным моделям. Для каждого NPC задайте Node3D с NavigationAgent3D.

signal npc_spoken(npc_id: String, line: String)
signal npc_arrived(npc_id: String, waypoint: String)

@export var update_interval := 0.35
var actors: Dictionary = {}
var schedules: Dictionary = {}
var _clock_minutes := 22 * 60

func register_actor(npc_id: String, actor: Node3D, agent: NavigationAgent3D, route: Array[String], speed := 1.0) -> void:
	agent.path_desired_distance = 0.25
	agent.target_desired_distance = 0.3
	actors[npc_id] = {"actor": actor, "agent": agent, "route": route, "route_index": 0, "speed": speed, "wait": 0.0, "paused": false}
	if not route.is_empty():
		agent.target_position = _waypoint_position(route[0])

## Заменить маршрут и расписание (смена главы): точки route и записи entries.
func replace_route(npc_id: String, route: Array[String], entries: Array[Dictionary]) -> void:
	if not actors.has(npc_id):
		return
	actors[npc_id].route = route
	actors[npc_id].route_index = clampi(int(actors[npc_id].route_index), 0, maxi(route.size() - 1, 0))
	schedules[npc_id] = entries.duplicate(true)

## Текущая точка маршрута актёра.
func current_waypoint(npc_id: String) -> String:
	if not actors.has(npc_id) or actors[npc_id].route.is_empty():
		return ""
	return actors[npc_id].route[clampi(int(actors[npc_id].route_index), 0, actors[npc_id].route.size() - 1)]

## Пересчитать цель по текущей точке расписания (после смены маршрута/появления).
func retarget(npc_id: String) -> void:
	if not actors.has(npc_id):
		return
	var data: Dictionary = actors[npc_id]
	if data.route.is_empty():
		return
	data.agent.target_position = _waypoint_position(current_waypoint(npc_id))

func set_schedule(npc_id: String, entries: Array[Dictionary]) -> void:
	schedules[npc_id] = entries.duplicate(true)

func set_story_clock(hour: int, minute: int) -> void:
	_clock_minutes = posmod(hour * 60 + minute, 1440)
	for id in schedules:
		for entry in schedules[id]:
			var start := int(entry.get("start", 0))
			var finish := int(entry.get("end", 1440))
			var inside := (_clock_minutes >= start and _clock_minutes < finish) if start <= finish else (_clock_minutes >= start or _clock_minutes < finish)
			if inside:
				var idx := int(entry.get("route_index", 0))
				if actors.has(id) and int(actors[id].route_index) != idx:
					_set_route_index(str(id), idx)
				break

func pause_actor(npc_id: String, paused: bool) -> void:
	if actors.has(npc_id):
		actors[npc_id].paused = paused

## Мгновенно поставить актёра на текущую точку расписания.
func snap_actor(npc_id: String) -> void:
	if not actors.has(npc_id):
		return
	var data: Dictionary = actors[npc_id]
	if data.route.is_empty():
		return
	var pos := _waypoint_position(data.route[int(data.route_index)])
	(data.actor as Node3D).global_position = pos
	data.agent.target_position = pos

func is_moving(npc_id: String) -> bool:
	if not actors.has(npc_id):
		return false
	var data: Dictionary = actors[npc_id]
	return not data.paused and not data.agent.is_navigation_finished()

func _process(delta: float) -> void:
	for npc_id in actors:
		var data: Dictionary = actors[npc_id]
		var actor: Node3D = data.actor
		var agent: NavigationAgent3D = data.agent
		if actor == null or agent == null or not is_instance_valid(actor) or not actor.visible:
			continue
		if data.paused or data.route.is_empty():
			continue
		if agent.is_navigation_finished():
			if schedules.has(npc_id):
				continue  # по расписанию стоит на точке
			data.wait = float(data.wait) + delta
			if data.wait > 4.0:
				_advance_route(npc_id)
			continue
		var next := agent.get_next_path_position()
		var flat := next - actor.global_position
		flat.y = 0.0
		if flat.length() > 0.02:
			var step := minf(flat.length(), float(data.speed) * 1.3 * delta)
			actor.global_position += flat.normalized() * step
			var want := atan2(-flat.x, -flat.z)
			actor.rotation.y = lerp_angle(actor.rotation.y, want, clampf(delta * 8.0, 0.0, 1.0))

func _advance_route(npc_id: String) -> void:
	var data: Dictionary = actors[npc_id]
	data.wait = 0.0
	data.route_index = (int(data.route_index) + 1) % data.route.size()
	var point_id: String = data.route[data.route_index]
	data.agent.target_position = _waypoint_position(point_id)
	npc_arrived.emit(npc_id, point_id)

func _set_route_index(npc_id: String, index: int) -> void:
	if not actors.has(npc_id):
		return
	var data: Dictionary = actors[npc_id]
	if data.route.is_empty():
		return
	data.route_index = clampi(index, 0, data.route.size() - 1)
	data.wait = 0.0
	data.agent.target_position = _waypoint_position(data.route[data.route_index])

func _waypoint_position(point_id: String) -> Vector3:
	var node := get_node_or_null(NodePath("../Waypoints/" + point_id)) as Node3D
	return node.global_position if node else global_position

func speak(npc_id: String, line: String) -> void:
	npc_spoken.emit(npc_id, line)
