extends CharacterBody3D
class_name ExplorationController
## Контроллер исследовательской части. Подключить к CharacterBody3D с CollisionShape3D и Camera3D.

signal interact_requested(hit: Object)
signal movement_state_changed(is_moving: bool)

@export var walk_speed := 2.2
@export var sprint_speed := 3.25
@export var acceleration := 10.0
@export var gravity := 12.0
@export var mouse_sensitivity := 0.0022
@export var touch_sensitivity := 0.004
@export var interact_distance := 2.2
@export var look_camera: Camera3D
@export var controls_enabled := true

var _look_delta := Vector2.ZERO
var _touch_look_id := -1
var _sprint_touch := false
var _touch_move := Vector2.ZERO
var _was_moving := false
var _pitch := 0.0
var _yaw := 0.0

func _ready() -> void:
	if look_camera == null:
		look_camera = get_node_or_null("Camera3D") as Camera3D
		if look_camera == null:
			push_warning("ExplorationController: assign Camera3D to look_camera")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func set_controls_enabled(value: bool) -> void:
	controls_enabled = value
	velocity = Vector3.ZERO

func set_touch_move(axis: Vector2) -> void:
	_touch_move = axis.limit_length(1.0)


## Поворот камеры от сенсорной области (пиксели вьюпорта).
func add_look(rel: Vector2) -> void:
	if controls_enabled:
		_look_delta += rel * (touch_sensitivity / maxf(mouse_sensitivity, 0.0001)) * 0.5


func set_sprint(on: bool) -> void:
	_sprint_touch = on


func face(yaw: float, pitch := 0.0) -> void:
	_yaw = yaw
	_pitch = pitch
	rotation.y = _yaw
	if look_camera:
		look_camera.rotation.x = _pitch

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_delta += event.relative
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventKey and event.pressed and event.keycode == KEY_E:
		try_interact()

func _physics_process(delta: float) -> void:
	if not controls_enabled:
		velocity = Vector3.ZERO
		return
	_yaw -= _look_delta.x * mouse_sensitivity
	_pitch = clampf(_pitch - _look_delta.y * mouse_sensitivity, deg_to_rad(-72), deg_to_rad(72))
	_look_delta = Vector2.ZERO
	rotation.y = _yaw
	if look_camera:
		look_camera.rotation.x = _pitch
	var axis := Vector2.ZERO
	axis.x = float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	axis.y = float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
	axis = axis.limit_length(1.0)
	if _touch_move.length() > axis.length():
		axis = _touch_move
	var local := Vector3(axis.x, 0.0, axis.y)
	var direction := (global_transform.basis * local).normalized()
	var speed := sprint_speed if (Input.is_key_pressed(KEY_SHIFT) or _sprint_touch) else walk_speed
	var target := direction * speed
	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	var moving := Vector2(velocity.x, velocity.z).length() > 0.12
	if moving != _was_moving:
		_was_moving = moving
		movement_state_changed.emit(moving)

## Что находится перед глазами: интерактивный объект (слой 2), не закрытый стеной (слой 1).
func probe() -> Object:
	if look_camera == null or not is_inside_tree():
		return null
	var from := look_camera.global_position
	var to := from + -look_camera.global_transform.basis.z * interact_distance
	var space := get_world_3d().direct_space_state
	var q1 := PhysicsRayQueryParameters3D.create(from, to, 1)
	var h1 := space.intersect_ray(q1)
	var d1 := from.distance_to(h1.position) if not h1.is_empty() else 1e9
	var q2 := PhysicsRayQueryParameters3D.create(from, to, 2)
	var h2 := space.intersect_ray(q2)
	if h2.is_empty():
		return null
	if from.distance_to(h2.position) <= d1 + 0.05:
		var c: Object = h2.get("collider")
		if c != null and c.has_meta("interaction_id"):
			return c
	return null


func try_interact() -> void:
	var c := probe()
	if c != null:
		interact_requested.emit(c)
