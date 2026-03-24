extends Node3D

const MODEL_PATH: String = "res://assets/models/qin_2019.glb"
const TAP_MAX_DISTANCE: float = 14.0
const TAP_MAX_DURATION_MS: int = 260
const LIST_ITEM_SCENE: PackedScene = preload("res://scenes/ui/inspection_list_item.tscn")

@onready var vehicle_root: Node3D = $WorldRoot/VehicleRoot
@onready var camera_3d: Camera3D = $WorldRoot/CameraRig/CameraPivot/Camera3D

@onready var current_step_label: Label = $CanvasLayer/InspectionUI/TopBar/TopMargin/TopColumn/TopRow/CurrentStepLabel
@onready var progress_label: Label = $CanvasLayer/InspectionUI/TopBar/TopMargin/TopColumn/TopRow/ProgressLabel
@onready var status_label: Label = $CanvasLayer/InspectionUI/TopBar/TopMargin/TopColumn/StatusLabel
@onready var issue_summary_label: Label = $CanvasLayer/InspectionUI/MainContent/ContentRow/IssuePanel/IssueMargin/IssueColumn/IssueSummaryLabel
@onready var checklist_summary_label: Label = $CanvasLayer/InspectionUI/MainContent/ContentRow/ChecklistPanel/ChecklistMargin/ChecklistColumn/ChecklistSummaryLabel
@onready var hint_label: Label = $CanvasLayer/InspectionUI/BottomPanel/BottomMargin/BottomColumn/HintLabel

@onready var issue_list: VBoxContainer = $CanvasLayer/InspectionUI/MainContent/ContentRow/IssuePanel/IssueMargin/IssueColumn/IssueScroll/IssueList
@onready var checklist_list: VBoxContainer = $CanvasLayer/InspectionUI/MainContent/ContentRow/ChecklistPanel/ChecklistMargin/ChecklistColumn/ChecklistScroll/ChecklistList

@onready var modal_overlay: ColorRect = $CanvasLayer/InspectionUI/ModalOverlay
@onready var edit_dialog: EditStepDialog = $CanvasLayer/InspectionUI/ModalOverlay/EditStepDialog

@onready var normal_button: Button = $CanvasLayer/InspectionUI/BottomPanel/BottomMargin/BottomColumn/BottomRow/NormalButton
@onready var minor_button: Button = $CanvasLayer/InspectionUI/BottomPanel/BottomMargin/BottomColumn/BottomRow/MinorButton
@onready var severe_button: Button = $CanvasLayer/InspectionUI/BottomPanel/BottomMargin/BottomColumn/BottomRow/SevereButton
@onready var prev_button: Button = $CanvasLayer/InspectionUI/BottomPanel/BottomMargin/BottomColumn/BottomRow/PrevButton
@onready var next_button: Button = $CanvasLayer/InspectionUI/BottomPanel/BottomMargin/BottomColumn/BottomRow/NextButton
@onready var reset_button: Button = $CanvasLayer/InspectionUI/BottomPanel/BottomMargin/BottomColumn/BottomRow/ResetButton

var _inspection_manager: InspectionManager
var _part_selector: PartSelector
var _highlight_manager: HighlightManager

var _press_started: bool = false
var _press_start_pos: Vector2 = Vector2.ZERO
var _press_start_ms: int = 0


func _ready() -> void:
	_setup_helpers()
	_setup_manager()
	_setup_buttons()
	_setup_dialog()
	_load_vehicle_model()
	_refresh_lists()
	_apply_current_step()


func _setup_helpers() -> void:
	_part_selector = PartSelector.new()
	add_child(_part_selector)
	_part_selector.configure(vehicle_root, camera_3d)
	_part_selector.selection_changed.connect(_on_target_selection_changed)
	_part_selector.target_resolved.connect(_on_target_resolved)

	_highlight_manager = HighlightManager.new()
	add_child(_highlight_manager)


func _setup_manager() -> void:
	_inspection_manager = InspectionManager.new()
	add_child(_inspection_manager)
	_inspection_manager.current_step_changed.connect(_on_current_step_changed)
	_inspection_manager.steps_collection_changed.connect(_refresh_lists)
	_inspection_manager.load_steps()


func _setup_buttons() -> void:
	prev_button.pressed.connect(_on_prev_pressed)
	next_button.pressed.connect(_on_next_pressed)
	reset_button.pressed.connect(_on_reset_pressed)
	normal_button.pressed.connect(_on_status_pressed.bind("normal"))
	minor_button.pressed.connect(_on_status_pressed.bind("minor"))
	severe_button.pressed.connect(_on_status_pressed.bind("severe"))


func _setup_dialog() -> void:
	edit_dialog.save_requested.connect(_on_dialog_save_requested)
	edit_dialog.cancel_requested.connect(_close_dialog)
	modal_overlay.gui_input.connect(_on_modal_overlay_gui_input)


func _load_vehicle_model() -> void:
	if not ResourceLoader.exists(MODEL_PATH):
		push_warning("模型不存在: %s" % MODEL_PATH)
		_create_placeholder_vehicle()
	else:
		var model_resource: Resource = load(MODEL_PATH)
		if model_resource is PackedScene:
			var instance: Node = (model_resource as PackedScene).instantiate()
			vehicle_root.add_child(instance)
		else:
			push_warning("模型资源类型不是 PackedScene: %s" % MODEL_PATH)
			_create_placeholder_vehicle()

	_part_selector.rebuild_mesh_index()
	_restore_saved_visual_statuses()


func _create_placeholder_vehicle() -> void:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.mesh = BoxMesh.new()
	mesh_instance.scale = Vector3(1.6, 0.6, 3.8)
	vehicle_root.add_child(mesh_instance)


func _restore_saved_visual_statuses() -> void:
	if _inspection_manager == null:
		return
	for step in _inspection_manager.get_all_steps():
		var status: String = String(step.get("status", ""))
		if status.is_empty():
			continue
		var step_mode: String = String(step.get("target_mode", ""))
		if step_mode != "mesh":
			continue
		var target_name: String = String(step.get("target_name", ""))
		var mesh_node: MeshInstance3D = _part_selector.find_mesh_for_target_name(target_name)
		if mesh_node != null:
			_highlight_manager.apply_status_to_mesh(mesh_node, status)


func _on_current_step_changed(step: Dictionary, index: int, total: int) -> void:
	if total <= 0:
		current_step_label.text = "当前步骤：无"
		progress_label.text = "进度：0/0"
		status_label.text = "当前状态：未标记"
		return

	current_step_label.text = "当前步骤：%s" % String(step.get("label", "未命名步骤"))
	progress_label.text = "进度：%d/%d" % [index + 1, total]
	_update_status_label(String(step.get("status", "")))
	_apply_current_step()


func _apply_current_step() -> void:
	if _inspection_manager == null or not _inspection_manager.has_steps():
		return
	var current_step: Dictionary = _inspection_manager.get_current_step()
	_part_selector.prepare_step(current_step)
	_update_hint("", false)


func _on_target_resolved(resolved_mode: String, fallback_used: bool) -> void:
	_highlight_manager.clear_current_hint()
	if resolved_mode == "mesh":
		_highlight_manager.set_current_mesh(_part_selector.get_current_mesh())
	elif resolved_mode == "hotspot":
		_highlight_manager.set_current_hotspot(_part_selector.get_hotspot_marker())

	if fallback_used:
		_update_hint("当前步骤未找到精确 mesh，已自动降级为 hotspot/说明模式", true)
	else:
		_update_hint("", false)

	_refresh_status_buttons()


func _on_target_selection_changed(selected: bool) -> void:
	if selected:
		_update_hint("", false)
	_refresh_status_buttons()


func _refresh_status_buttons() -> void:
	var can_submit: bool = _part_selector.is_ready_for_status() and not modal_overlay.visible
	normal_button.disabled = not can_submit
	minor_button.disabled = not can_submit
	severe_button.disabled = not can_submit


func _on_prev_pressed() -> void:
	_inspection_manager.move_prev()
	_update_hint("", false)


func _on_next_pressed() -> void:
	_inspection_manager.move_next()
	_update_hint("", false)


func _on_reset_pressed() -> void:
	_inspection_manager.reset_flow()
	_highlight_manager.clear_all_statuses()
	_close_dialog()
	_update_hint("流程已重置", true)


func _on_status_pressed(status: String) -> void:
	if not _part_selector.is_ready_for_status():
		_update_hint("请先点击当前步骤对应部位，再标记状态", true)
		return

	var current_step: Dictionary = _inspection_manager.get_current_step()
	var step_id: String = String(current_step.get("id", ""))
	var notes: String = String(current_step.get("notes", ""))
	var changed: bool = _inspection_manager.update_step_record(step_id, status, notes)
	if not changed:
		return

	_apply_status_visual_for_step(current_step, status)
	_inspection_manager.move_next()


func _apply_status_visual_for_step(step: Dictionary, status: String) -> void:
	var resolved_mode: String = _part_selector.get_resolved_mode()
	var step_id: String = String(step.get("id", ""))
	var current_step_id: String = String(_inspection_manager.get_current_step().get("id", ""))
	if step_id == current_step_id:
		if resolved_mode == "mesh":
			_highlight_manager.apply_status_to_mesh(_part_selector.get_current_mesh(), status)
		elif resolved_mode == "hotspot":
			_highlight_manager.apply_status_to_hotspot(_part_selector.get_hotspot_marker(), status)
		return

	var step_mode: String = String(step.get("target_mode", ""))
	if step_mode == "mesh":
		var target_name: String = String(step.get("target_name", ""))
		var mesh_node: MeshInstance3D = _part_selector.find_mesh_for_target_name(target_name)
		if mesh_node != null:
			_highlight_manager.apply_status_to_mesh(mesh_node, status)


func _update_status_label(status: String) -> void:
	match status:
		"normal":
			status_label.text = "当前状态：正常"
		"minor":
			status_label.text = "当前状态：轻伤"
		"severe":
			status_label.text = "当前状态：严重"
		_:
			status_label.text = "当前状态：未标记"


func _update_hint(text: String, visible: bool) -> void:
	hint_label.text = text
	hint_label.visible = visible


func _refresh_lists() -> void:
	_rebuild_issue_list()
	_rebuild_checklist()


func _rebuild_issue_list() -> void:
	_clear_container(issue_list)
	var issues: Array[Dictionary] = _inspection_manager.get_issue_steps()
	issue_summary_label.text = "当前异常 %d 项" % issues.size()
	if issues.is_empty():
		_add_empty_label(issue_list, "暂无异常部位")
		return

	for step in issues:
		var item: InspectionListItem = LIST_ITEM_SCENE.instantiate() as InspectionListItem
		item.setup(step, false, true)
		item.item_clicked.connect(_on_issue_item_clicked)
		issue_list.add_child(item)


func _rebuild_checklist() -> void:
	_clear_container(checklist_list)
	var all_steps: Array[Dictionary] = _inspection_manager.get_all_steps()
	var completed_count: int = 0
	var issue_count: int = 0
	for step in all_steps:
		var status: String = String(step.get("status", ""))
		if not status.is_empty():
			completed_count += 1
		if status == "minor" or status == "severe":
			issue_count += 1
		var item: InspectionListItem = LIST_ITEM_SCENE.instantiate() as InspectionListItem
		item.setup(step, true, false)
		item.item_clicked.connect(_on_checklist_item_clicked)
		checklist_list.add_child(item)
	checklist_summary_label.text = "已完成 %d / %d，异常 %d 项" % [completed_count, all_steps.size(), issue_count]


func _clear_container(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _add_empty_label(container: VBoxContainer, text_value: String) -> void:
	var empty_label: Label = Label.new()
	empty_label.text = text_value
	empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_label.modulate = Color(0.8, 0.84, 0.95, 0.8)
	container.add_child(empty_label)


func _on_issue_item_clicked(step_id: String) -> void:
	_focus_step_and_open_dialog(step_id)


func _on_checklist_item_clicked(step_id: String) -> void:
	_focus_step_and_open_dialog(step_id)


func _focus_step_and_open_dialog(step_id: String) -> void:
	var index: int = _inspection_manager.get_index_for_step(step_id)
	if index == -1:
		return
	_inspection_manager.go_to_step(index)
	var step: Dictionary = _inspection_manager.get_step_by_id(step_id)
	_open_dialog_for_step(step)


func _open_dialog_for_step(step: Dictionary) -> void:
	if step.is_empty():
		return
	modal_overlay.visible = true
	edit_dialog.open_for_step(step, _part_selector.get_resolved_mode())
	_refresh_status_buttons()


func _close_dialog() -> void:
	edit_dialog.close_dialog()
	modal_overlay.visible = false
	_refresh_status_buttons()


func _on_dialog_save_requested(step_id: String, status: String, notes: String) -> void:
	var changed: bool = _inspection_manager.update_step_record(step_id, status, notes)
	if not changed:
		_update_hint("弹窗保存失败，请检查状态是否有效", true)
		return

	var step: Dictionary = _inspection_manager.get_step_by_id(step_id)
	_apply_status_visual_for_step(step, status)
	_close_dialog()


func _on_modal_overlay_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			if not edit_dialog.get_global_rect().has_point(mouse_event.global_position):
				_close_dialog()


func _unhandled_input(event: InputEvent) -> void:
	if modal_overlay.visible:
		return

	if event is InputEventScreenTouch:
		_handle_touch_event(event as InputEventScreenTouch)
	elif event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and not mouse_event.pressed:
			_try_select_target(mouse_event.position)


func _handle_touch_event(event: InputEventScreenTouch) -> void:
	if event.index != 0:
		return
	if event.pressed:
		_press_started = true
		_press_start_pos = event.position
		_press_start_ms = Time.get_ticks_msec()
		return
	if not _press_started:
		return
	_press_started = false
	var elapsed: int = Time.get_ticks_msec() - _press_start_ms
	var drag_distance: float = _press_start_pos.distance_to(event.position)
	if elapsed <= TAP_MAX_DURATION_MS and drag_distance <= TAP_MAX_DISTANCE:
		_try_select_target(event.position)


func _try_select_target(screen_pos: Vector2) -> void:
	var selected: bool = _part_selector.try_select_screen_position(screen_pos)
	if not selected and _part_selector.get_resolved_mode() != "instruction":
		_update_hint("点击未命中当前目标，请重试", true)
