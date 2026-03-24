extends Node3D

@export var rotate_speed: float = 0.01
@export var zoom_speed: float = 0.02
@export var min_distance: float = 2.0
@export var max_distance: float = 12.0
@export var min_pitch: float = -0.9
@export var max_pitch: float = 0.3

@onready var _pivot: Node3D = $CameraPivot
@onready var _camera: Camera3D = $CameraPivot/Camera3D

var _yaw: float = 0.0
var _pitch: float = -0.2
var _distance: float = 6.0
var _touch_points: Dictionary = {}
var _last_pinch_distance: float = 0.0


func _ready() -> void:
	_update_transform()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		# 方便在编辑器内调试
		_rotate_camera((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.pressed:
			if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom_camera(-6.0)
			elif mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_camera(6.0)


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touch_points[event.index] = event.position
	else:
		_touch_points.erase(event.index)
		_last_pinch_distance = 0.0


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	_touch_points[event.index] = event.position
	if _touch_points.size() == 1:
		_rotate_camera(event.relative)
		return

	if _touch_points.size() >= 2:
		var keys: Array = _touch_points.keys()
		var p1: Vector2 = _touch_points[keys[0]]
		var p2: Vector2 = _touch_points[keys[1]]
		var current_distance: float = p1.distance_to(p2)
		if _last_pinch_distance > 0.0:
			var delta: float = current_distance - _last_pinch_distance
			_zoom_camera(-delta)
		_last_pinch_distance = current_distance


func _rotate_camera(relative: Vector2) -> void:
	_yaw -= relative.x * rotate_speed
	_pitch = clampf(_pitch - relative.y * rotate_speed, min_pitch, max_pitch)
	_update_transform()


func _zoom_camera(delta: float) -> void:
	_distance = clampf(_distance + delta * zoom_speed, min_distance, max_distance)
	_update_transform()


func _update_transform() -> void:
	rotation.y = _yaw
	_pivot.rotation.x = _pitch
	_camera.position = Vector3(0.0, 0.0, _distance)
