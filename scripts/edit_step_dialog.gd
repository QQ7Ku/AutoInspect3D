extends PanelContainer
class_name EditStepDialog

signal save_requested(step_id: String, status: String, notes: String)
signal cancel_requested()

@onready var title_label: Label = $DialogMargin/DialogColumn/HeaderRow/TitleLabel
@onready var mode_label: Label = $DialogMargin/DialogColumn/MetaRow/ModeLabel
@onready var time_label: Label = $DialogMargin/DialogColumn/MetaRow/TimeLabel
@onready var normal_check: CheckBox = $DialogMargin/DialogColumn/StatusRow/NormalCheck
@onready var minor_check: CheckBox = $DialogMargin/DialogColumn/StatusRow/MinorCheck
@onready var severe_check: CheckBox = $DialogMargin/DialogColumn/StatusRow/SevereCheck
@onready var notes_edit: TextEdit = $DialogMargin/DialogColumn/NotesEdit
@onready var save_button: Button = $DialogMargin/DialogColumn/ActionRow/SaveButton
@onready var cancel_button: Button = $DialogMargin/DialogColumn/ActionRow/CancelButton

var _current_step_id: String = ""
var _selected_status: String = ""
var _lock_status_events: bool = false


func _ready() -> void:
	visible = false
	save_button.pressed.connect(_on_save_pressed)
	cancel_button.pressed.connect(_on_cancel_pressed)
	normal_check.toggled.connect(_on_normal_toggled)
	minor_check.toggled.connect(_on_minor_toggled)
	severe_check.toggled.connect(_on_severe_toggled)


func open_for_step(step: Dictionary, resolved_mode: String) -> void:
	_current_step_id = String(step.get("id", ""))
	title_label.text = String(step.get("label", "编辑检查项"))
	mode_label.text = "目标模式：%s" % resolved_mode
	time_label.text = "最近更新：%s" % String(step.get("last_updated_at", "未修改"))
	notes_edit.text = String(step.get("notes", ""))
	_apply_status(String(step.get("status", "")))
	visible = true


func close_dialog() -> void:
	visible = false


func _apply_status(status: String) -> void:
	_lock_status_events = true
	_selected_status = status
	normal_check.button_pressed = status == "normal"
	minor_check.button_pressed = status == "minor"
	severe_check.button_pressed = status == "severe"
	_lock_status_events = false


func _on_normal_toggled(pressed: bool) -> void:
	if pressed:
		_set_selected_status("normal")
	elif not _lock_status_events and _selected_status == "normal":
		_set_selected_status("")


func _on_minor_toggled(pressed: bool) -> void:
	if pressed:
		_set_selected_status("minor")
	elif not _lock_status_events and _selected_status == "minor":
		_set_selected_status("")


func _on_severe_toggled(pressed: bool) -> void:
	if pressed:
		_set_selected_status("severe")
	elif not _lock_status_events and _selected_status == "severe":
		_set_selected_status("")


func _set_selected_status(status: String) -> void:
	_lock_status_events = true
	_selected_status = status
	normal_check.button_pressed = status == "normal"
	minor_check.button_pressed = status == "minor"
	severe_check.button_pressed = status == "severe"
	_lock_status_events = false


func _on_save_pressed() -> void:
	save_requested.emit(_current_step_id, _selected_status, notes_edit.text)


func _on_cancel_pressed() -> void:
	cancel_requested.emit()
