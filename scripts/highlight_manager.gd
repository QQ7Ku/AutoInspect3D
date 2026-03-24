extends Node
class_name HighlightManager

const STATUS_COLORS: Dictionary = {
	"normal": Color(0.2, 0.85, 0.35, 0.6),
	"minor": Color(0.95, 0.78, 0.18, 0.6),
	"severe": Color(0.9, 0.22, 0.22, 0.65)
}
const ACTIVE_HINT_COLOR: Color = Color(0.22, 0.75, 1.0, 0.55)
const IDLE_HOTSPOT_COLOR: Color = Color(0.22, 0.75, 1.0, 0.95)

var _mesh_status_map: Dictionary = {}
var _current_mesh: MeshInstance3D
var _current_hotspot: MeshInstance3D


func clear_current_hint() -> void:
	if _current_mesh != null:
		_refresh_mesh_visual(_current_mesh)
		_current_mesh = null
	if _current_hotspot != null:
		_apply_hotspot_color(_current_hotspot, IDLE_HOTSPOT_COLOR)
		_current_hotspot = null


func set_current_mesh(mesh_node: MeshInstance3D) -> void:
	clear_current_hint()
	_current_mesh = mesh_node
	if _current_mesh != null:
		_apply_mesh_overlay(_current_mesh, ACTIVE_HINT_COLOR)


func set_current_hotspot(hotspot_marker: MeshInstance3D) -> void:
	clear_current_hint()
	_current_hotspot = hotspot_marker
	if _current_hotspot != null:
		_apply_hotspot_color(_current_hotspot, ACTIVE_HINT_COLOR)


func apply_status_to_mesh(mesh_node: MeshInstance3D, status: String) -> void:
	if mesh_node == null:
		return
	_mesh_status_map[mesh_node.get_instance_id()] = status
	_refresh_mesh_visual(mesh_node)


func apply_status_to_hotspot(hotspot_marker: MeshInstance3D, status: String) -> void:
	if hotspot_marker == null:
		return
	var color: Color = _status_to_color(status)
	_apply_hotspot_color(hotspot_marker, color)


func clear_all_statuses() -> void:
	for mesh_id in _mesh_status_map.keys():
		var obj: Variant = instance_from_id(int(mesh_id))
		if obj is MeshInstance3D:
			(obj as MeshInstance3D).material_overlay = null
	_mesh_status_map.clear()
	clear_current_hint()


func _refresh_mesh_visual(mesh_node: MeshInstance3D) -> void:
	if mesh_node == null:
		return
	var mesh_id: int = mesh_node.get_instance_id()
	if _current_mesh == mesh_node:
		_apply_mesh_overlay(mesh_node, ACTIVE_HINT_COLOR)
		return
	if _mesh_status_map.has(mesh_id):
		var status: String = String(_mesh_status_map[mesh_id])
		_apply_mesh_overlay(mesh_node, _status_to_color(status))
		return
	mesh_node.material_overlay = null


func _status_to_color(status: String) -> Color:
	if STATUS_COLORS.has(status):
		return STATUS_COLORS[status]
	return ACTIVE_HINT_COLOR


func _apply_mesh_overlay(mesh_node: MeshInstance3D, color: Color) -> void:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.6
	mesh_node.material_overlay = mat


func _apply_hotspot_color(marker: MeshInstance3D, color: Color) -> void:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.3
	marker.material_override = mat
