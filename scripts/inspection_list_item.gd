extends Button
class_name InspectionListItem

signal item_clicked(step_id: String)

const STATUS_TEXTS: Dictionary = {
	"": "未完成",
	"normal": "已完成",
	"minor": "有问题",
	"severe": "有问题"
}

const STATUS_COLORS: Dictionary = {
	"": Color(0.6, 0.64, 0.72, 1.0),
	"normal": Color(0.18, 0.8, 0.4, 1.0),
	"minor": Color(0.95, 0.78, 0.18, 1.0),
	"severe": Color(0.92, 0.28, 0.26, 1.0)
}

var _step_id: String = ""


func _ready() -> void:
	flat = true
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	clip_text = true
	focus_mode = Control.FOCUS_NONE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0.0, 64.0)
	pressed.connect(_on_pressed)


func setup(step: Dictionary, show_order: bool, include_notes: bool) -> void:
	_step_id = String(step.get("id", ""))
	var label: String = String(step.get("label", "未命名步骤"))
	var status: String = String(step.get("status", ""))
	var note_text: String = String(step.get("notes", ""))
	var prefix: String = ""
	if show_order:
		prefix = "%02d. " % int(step.get("order", 0))

	var suffix: String = STATUS_TEXTS.get(status, "未完成")
	var content: String = "%s%s  [%s]" % [prefix, label, suffix]
	if include_notes and not note_text.is_empty():
		content += "\n备注：%s" % note_text

	text = content
	modulate = STATUS_COLORS.get(status, Color.WHITE)


func _on_pressed() -> void:
	item_clicked.emit(_step_id)
