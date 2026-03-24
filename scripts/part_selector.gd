extends Node
class_name PartSelector

signal selection_changed(selected: bool)
signal target_resolved(resolved_mode: String, fallback_used: bool)

const HOTSPOT_PICK_RADIUS: float = 42.0
const PICK_DISTANCE: float = 200.0

var _vehicle_root: Node3D
var _camera: Camera3D
var _mesh_lookup: Dictionary = {}
var _collider_to_mesh: Dictionary = {}

var _current_step: Dictionary = {}
var _resolved_mode: String = "instruction"
var _current_mesh: MeshInstance3D
var _hotspot_marker: MeshInstance3D
var _selected: bool = false


func configure(vehicle_root: Node3D, camera: Camera3D) -> void:
	_vehicle_root = vehicle_root
	_camera = camera
	_ensure_hotspot_marker()


func rebuild_mesh_index() -> void:
	_mesh_lookup.clear()
	_collider_to_mesh.clear()
	if _vehicle_root == null:
		return
	_index_mesh_nodes(_vehicle_root)


func prepare_step(step: Dictionary) -> void:
	_current_step = step
	_selected = false
	_current_mesh = null
	_set_hotspot_visible(false)

	var mode: String = String(step.get("target_mode", "instruction"))
	var fallback_used: bool = false

	match mode:
		"mesh":
			var mesh_target: MeshInstance3D = _find_mesh_by_target_name(String(step.get("target_name", "")))
			if mesh_target != null:
				_resolved_mode = "mesh"
				_current_mesh = mesh_target
			elif _apply_hotspot_from_step(step):
				_resolved_mode = "hotspot"
				fallback_used = true
			else:
				_resolved_mode = "instruction"
				fallback_used = true
		"hotspot":
			if _apply_hotspot_from_step(step):
				_resolved_mode = "hotspot"
			else:
				_resolved_mode = "instruction"
				fallback_used = true
		_:
			_resolved_mode = "instruction"

	if _resolved_mode == "instruction":
		_selected = true

	target_resolved.emit(_resolved_mode, fallback_used)
	selection_changed.emit(_selected)


func get_resolved_mode() -> String:
	return _resolved_mode


func get_current_mesh() -> MeshInstance3D:
	return _current_mesh


func get_hotspot_marker() -> MeshInstance3D:
	return _hotspot_marker


func is_selected() -> bool:
	return _selected


func is_ready_for_status() -> bool:
	if _resolved_mode == "instruction":
		return true
	return _selected


func find_mesh_for_target_name(target_name: String) -> MeshInstance3D:
	return _find_mesh_by_target_name(target_name)


func try_select_screen_position(screen_pos: Vector2) -> bool:
	var is_hit: bool = false
	match _resolved_mode:
		"mesh":
			is_hit = _try_select_mesh(screen_pos)
		"hotspot":
			is_hit = _try_select_hotspot(screen_pos)
		_:
			is_hit = true
	if is_hit:
		_selected = true
		selection_changed.emit(true)
	return is_hit


func _index_mesh_nodes(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node.mesh != null:
			var normalized_name: String = _normalize_name(mesh_node.name)
			_mesh_lookup[normalized_name] = mesh_node
			_ensure_pick_collider(mesh_node)

	for child in node.get_children():
		_index_mesh_nodes(child)


func _ensure_pick_collider(mesh_node: MeshInstance3D) -> void:
	var existing: Node = mesh_node.get_node_or_null("_pick_body")
	if existing is StaticBody3D:
		_collider_to_mesh[(existing as StaticBody3D).get_instance_id()] = mesh_node
		return

	var aabb: AABB = mesh_node.mesh.get_aabb()
	if aabb.size.length() <= 0.001:
		return

	var body: StaticBody3D = StaticBody3D.new()
	body.name = "_pick_body"
	mesh_node.add_child(body)
	body.owner = mesh_node.owner

	var shape_node: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(
		maxf(aabb.size.x, 0.01),
		maxf(aabb.size.y, 0.01),
		maxf(aabb.size.z, 0.01)
	)
	shape_node.shape = shape
	shape_node.position = aabb.position + (aabb.size * 0.5)
	body.add_child(shape_node)
	shape_node.owner = mesh_node.owner

	_collider_to_mesh[body.get_instance_id()] = mesh_node


func _find_mesh_by_target_name(target_name: String) -> MeshInstance3D:
	if target_name.is_empty():
		return null
	var normalized_target: String = _normalize_name(target_name)
	if _mesh_lookup.has(normalized_target):
		return _mesh_lookup[normalized_target] as MeshInstance3D

	for key in _mesh_lookup.keys():
		var key_str: String = String(key)
		if key_str.contains(normalized_target) or normalized_target.contains(key_str):
			return _mesh_lookup[key] as MeshInstance3D
	return null


func _normalize_name(source: String) -> String:
	return source.to_lower().replace(" ", "").replace("_", "").replace("-", "")


func _apply_hotspot_from_step(step: Dictionary) -> bool:
	var hotspot_value: Variant = step.get("hotspot_position", null)
	if typeof(hotspot_value) != TYPE_ARRAY:
		return false
	var hotspot_arr: Array = hotspot_value as Array
	if hotspot_arr.size() != 3:
		return false
	var hotspot_pos: Vector3 = Vector3(
		float(hotspot_arr[0]),
		float(hotspot_arr[1]),
		float(hotspot_arr[2])
	)
	_hotspot_marker.position = hotspot_pos
	_set_hotspot_visible(true)
	return true


func _ensure_hotspot_marker() -> void:
	if _vehicle_root == null or _hotspot_marker != null:
		return
	_hotspot_marker = MeshInstance3D.new()
	_hotspot_marker.name = "CurrentHotspotMarker"
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.08
	sphere.height = 0.16
	_hotspot_marker.mesh = sphere
	_vehicle_root.add_child(_hotspot_marker)
	_hotspot_marker.visible = false


func _set_hotspot_visible(visible: bool) -> void:
	if _hotspot_marker == null:
		return
	_hotspot_marker.visible = visible


func _try_select_hotspot(screen_pos: Vector2) -> bool:
	if _camera == null or _hotspot_marker == null or not _hotspot_marker.visible:
		return false
	var world_pos: Vector3 = _hotspot_marker.global_position
	if _camera.is_position_behind(world_pos):
		return false
	var projected: Vector2 = _camera.unproject_position(world_pos)
	return projected.distance_to(screen_pos) <= HOTSPOT_PICK_RADIUS


func _try_select_mesh(screen_pos: Vector2) -> bool:
	if _camera == null or _current_mesh == null:
		return false
	var origin: Vector3 = _camera.project_ray_origin(screen_pos)
	var normal: Vector3 = _camera.project_ray_normal(screen_pos)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + normal * PICK_DISTANCE)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var result: Dictionary = _camera.get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return false
	var collider_obj: Variant = result.get("collider", null)
	if collider_obj == null or not (collider_obj is Node):
		return false
	var collider_node: Node = collider_obj as Node
	var mesh_node: MeshInstance3D = _resolve_mesh_from_collider(collider_node)
	return mesh_node == _current_mesh


func _resolve_mesh_from_collider(collider: Node) -> MeshInstance3D:
	var collider_id: int = collider.get_instance_id()
	if _collider_to_mesh.has(collider_id):
		return _collider_to_mesh[collider_id] as MeshInstance3D
	var parent: Node = collider.get_parent()
	if parent is MeshInstance3D:
		return parent as MeshInstance3D
	return null
