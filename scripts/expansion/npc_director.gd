extends Node3D
class_name NPCDirector
## Управляет NPC без привязки к конкретным моделям. Для каждого NPC задайте Node3D с NavigationAgent3D.

signal npc_spoken(npc_id: String, line: String)
signal npc_arrived(npc_id: String, waypoint: String)

@export var update_interval := 0.35
var actors: Dictionary = {}
var schedules: Dictionary = {}
var _clock_minutes := 22 * 60
var _accum := 0.0

func register_actor(npc_id: String, actor: Node3D, agent: NavigationAgent3D, route: Array[String], speed := 1.0) -> void:
	actors[npc_id] = {"actor": actor, "agent": agent, "route": route, "route_index": 0, "speed": speed, "wait": 0.0, "paused": false}
	if not route.is_empty():
		agent.target_position = _waypoint_position(route[0])

func set_schedule(npc_id: String, entries: Array[Dictionary]) -> void:
	schedules[npc_id] = entries.duplicate(true)

func set_story_clock(hour: int, minute: int) -> void:
	_clock_minutes = posmod(hour * 60 + minute, 1440)
	for id in schedules:
		for entry in schedules[id]:
			var start := int(entry.get("start", 0))
			var finish := int(entry.get("end", 1440))
			if _clock_minutes >= start and _clock_minutes < finish:
				_set_route_index(str(id), int(entry.get("route_index", 0)))
				break

func pause_actor(npc_id: String, paused: bool) -> void:
	if actors.has(npc_id):
		actors[npc_id].paused = paused

func _process(delta: float) -> void:
	_accum += delta
	if _accum < update_interval:
		return
	var step := _accum
	_accum = 0.0
	for npc_id in actors:
		var data: Dictionary = actors[npc_id]
		if data.paused or data.route.is_empty():
			continue
		var actor: Node3D = data.actor
		var agent: NavigationAgent3D = data.agent
		if actor == null or agent == null or not is_instance_valid(actor):
			continue
		if agent.is_navigation_finished():
			data.wait = float(data.wait) + step
			if data.wait > 1.5:
				_advance_route(npc_id)
			continue
		var next := agent.get_next_path_position()
		var flat := next - actor.global_position
		flat.y = 0.0
		if flat.length() > 0.08:
			actor.global_position += flat.normalized() * float(data.speed) * step
			actor.look_at(Vector3(next.x, actor.global_position.y, next.z), Vector3.UP)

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
