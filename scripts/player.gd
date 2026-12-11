extends ExplorationController
## Игрок: ходьба, шаги, подсказка по предмету перед глазами.

signal focus_changed(target: Object)
signal footstep

var focus: Object = null
var _probe_t := 0.0
var _step_t := 0.0


func _ready() -> void:
	super._ready()
	collision_layer = 4
	collision_mask = 1
	if look_camera:
		look_camera.near = 0.05
		look_camera.far = 30.0
		look_camera.fov = 72.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_probe_t += delta
	if _probe_t >= 0.1:
		_probe_t = 0.0
		var f := probe() if controls_enabled else null
		if f != focus:
			focus = f
			focus_changed.emit(f)
	var spd := Vector2(velocity.x, velocity.z).length()
	if spd > 0.3 and is_on_floor():
		_step_t += delta * spd
		if _step_t > 1.5:
			_step_t = 0.0
			footstep.emit()


func teleport(pos: Vector3, yaw: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	face(yaw, 0.0)
