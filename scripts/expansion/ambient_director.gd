extends Node
class_name AmbientDirector
## Атмосферные события: безопасные визуально-звуковые акценты без жёстких скримеров.

signal ambient_event(id: String, intensity: float)

@export var min_interval := 28.0
@export var max_interval := 65.0
@export var enabled := true
var _timer := 0.0
var _next := 40.0
var _rng := RandomNumberGenerator.new()
var _events: Array[String] = ["pipe_tick", "distant_steps", "lamp_flicker", "radio_static", "vent_pause"]

func _ready() -> void:
	_rng.randomize()
	_schedule()

func _process(delta: float) -> void:
	if not enabled:
		return
	_timer += delta
	if _timer >= _next:
		_timer = 0.0
		_schedule()
		var event_id := _events[_rng.randi_range(0, _events.size() - 1)]
		ambient_event.emit(event_id, _rng.randf_range(0.25, 0.7))

func _schedule() -> void:
	_next = _rng.randf_range(min_interval, max_interval)

func trigger(id: String, intensity := 0.5) -> void:
	ambient_event.emit(id, clampf(intensity, 0.0, 1.0))
