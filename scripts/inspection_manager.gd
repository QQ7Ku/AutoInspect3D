extends Node
class_name InspectionManager

signal current_step_changed(step: Dictionary, index: int, total: int)
signal step_record_updated(step: Dictionary)
signal steps_collection_changed()

const STEPS_CONFIG_PATH: String = "res://data/inspection_steps.json"
const SAVE_FILE_PATH: String = "user://inspection_progress.json"
const VALID_STATUSES: Array[String] = ["normal", "minor", "severe"]

var _steps: Array[Dictionary] = []
var _current_index: int = 0


func load_steps() -> bool:
	# 读取检测配置，并补齐运行时需要的记录字段
	if not FileAccess.file_exists(STEPS_CONFIG_PATH):
		push_error("找不到检测配置文件: %s" % STEPS_CONFIG_PATH)
		return false

	var json_text: String = FileAccess.get_file_as_string(STEPS_CONFIG_PATH)
	var parser: JSON = JSON.new()
	var parse_result: int = parser.parse(json_text)
	if parse_result != OK:
		push_error("检测配置解析失败，行 %d: %s" % [parser.get_error_line(), parser.get_error_message()])
		return false

	var parsed_data: Variant = parser.data
	if typeof(parsed_data) != TYPE_ARRAY:
		push_error("检测配置格式错误：根节点必须是数组")
		return false

	_steps.clear()
	for item in parsed_data:
		if typeof(item) == TYPE_DICTIONARY:
			_steps.append(_build_runtime_step(item as Dictionary))

	_steps.sort_custom(Callable(self, "_sort_by_order"))
	_current_index = 0
	load_progress()
	_current_index = clampi(_current_index, 0, max(_steps.size() - 1, 0))
	_emit_all_changed()
	return not _steps.is_empty()


func has_steps() -> bool:
	return not _steps.is_empty()


func get_total_steps() -> int:
	return _steps.size()


func get_current_index() -> int:
	return _current_index


func get_current_step() -> Dictionary:
	if _steps.is_empty():
		return {}
	return _steps[_current_index].duplicate(true)


func get_all_steps() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for step in _steps:
		result.append(step.duplicate(true))
	return result


func get_steps() -> Array[Dictionary]:
	return get_all_steps()


func get_issue_steps() -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	for step in _steps:
		var status: String = String(step.get("status", ""))
		if status == "minor" or status == "severe":
			issues.append(step.duplicate(true))
	return issues


func get_step_by_id(step_id: String) -> Dictionary:
	var index: int = _find_step_index(step_id)
	if index == -1:
		return {}
	return _steps[index].duplicate(true)


func get_index_for_step(step_id: String) -> int:
	return _find_step_index(step_id)


func go_to_step(index: int) -> void:
	if _steps.is_empty():
		return
	_current_index = clampi(index, 0, _steps.size() - 1)
	save_progress()
	_emit_current_step_changed()


func move_next() -> void:
	if _steps.is_empty():
		return
	go_to_step(_current_index + 1)


func move_prev() -> void:
	if _steps.is_empty():
		return
	go_to_step(_current_index - 1)


func reset_flow() -> void:
	if _steps.is_empty():
		return
	for i in _steps.size():
		_steps[i]["status"] = ""
		_steps[i]["notes"] = ""
		_steps[i]["completed"] = false
		_steps[i]["last_updated_at"] = ""
	_current_index = 0
	_remove_saved_progress()
	save_progress()
	_emit_all_changed()


func get_current_status() -> String:
	if _steps.is_empty():
		return ""
	return String(_steps[_current_index].get("status", ""))


func set_current_status(status: String) -> bool:
	if _steps.is_empty():
		return false
	var step_id: String = String(_steps[_current_index].get("id", ""))
	return update_step_record(step_id, status, String(_steps[_current_index].get("notes", "")))


func update_step_record(step_id: String, status: String, notes: String) -> bool:
	if not status.is_empty() and not VALID_STATUSES.has(status):
		return false

	var index: int = _find_step_index(step_id)
	if index == -1:
		return false

	_steps[index]["status"] = status
	_steps[index]["notes"] = notes.strip_edges()
	_steps[index]["completed"] = not status.is_empty()
	_steps[index]["last_updated_at"] = _make_timestamp()
	save_progress()
	step_record_updated.emit(_steps[index].duplicate(true))
	steps_collection_changed.emit()
	if index == _current_index:
		_emit_current_step_changed()
	return true


func save_progress() -> void:
	if _steps.is_empty():
		return

	var records: Dictionary = {}
	for step in _steps:
		var step_id: String = String(step.get("id", ""))
		records[step_id] = {
			"status": String(step.get("status", "")),
			"notes": String(step.get("notes", "")),
			"completed": bool(step.get("completed", false)),
			"last_updated_at": String(step.get("last_updated_at", ""))
		}

	var save_data: Dictionary = {
		"current_index": _current_index,
		"records": records
	}
	var file: FileAccess = FileAccess.open(SAVE_FILE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("无法写入进度文件: %s" % SAVE_FILE_PATH)
		return
	file.store_string(JSON.stringify(save_data))
	file.flush()


func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		return

	var save_text: String = FileAccess.get_file_as_string(SAVE_FILE_PATH)
	var parser: JSON = JSON.new()
	if parser.parse(save_text) != OK:
		push_warning("进度文件解析失败，将忽略旧进度")
		return

	var save_data: Variant = parser.data
	if typeof(save_data) != TYPE_DICTIONARY:
		return

	var save_dict: Dictionary = save_data as Dictionary
	var records_variant: Variant = save_dict.get("records", {})
	if typeof(records_variant) == TYPE_DICTIONARY:
		var records: Dictionary = records_variant as Dictionary
		for i in _steps.size():
			var step_id: String = String(_steps[i].get("id", ""))
			if records.has(step_id) and typeof(records[step_id]) == TYPE_DICTIONARY:
				var record: Dictionary = records[step_id] as Dictionary
				_steps[i]["status"] = String(record.get("status", ""))
				_steps[i]["notes"] = String(record.get("notes", ""))
				_steps[i]["completed"] = bool(record.get("completed", false))
				_steps[i]["last_updated_at"] = String(record.get("last_updated_at", ""))

	_current_index = int(save_dict.get("current_index", 0))


func _build_runtime_step(source: Dictionary) -> Dictionary:
	var step: Dictionary = source.duplicate(true)
	step["status"] = String(step.get("status", ""))
	step["notes"] = String(step.get("notes", ""))
	step["completed"] = not String(step.get("status", "")).is_empty()
	step["last_updated_at"] = String(step.get("last_updated_at", ""))
	return step


func _emit_all_changed() -> void:
	steps_collection_changed.emit()
	_emit_current_step_changed()


func _emit_current_step_changed() -> void:
	if _steps.is_empty():
		current_step_changed.emit({}, 0, 0)
		return
	current_step_changed.emit(get_current_step(), _current_index, _steps.size())


func _find_step_index(step_id: String) -> int:
	for i in _steps.size():
		if String(_steps[i].get("id", "")) == step_id:
			return i
	return -1


func _make_timestamp() -> String:
	var now: Dictionary = Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d %02d:%02d:%02d" % [
		int(now.get("year", 0)),
		int(now.get("month", 0)),
		int(now.get("day", 0)),
		int(now.get("hour", 0)),
		int(now.get("minute", 0)),
		int(now.get("second", 0))
	]


func _sort_by_order(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("order", 0)) < int(b.get("order", 0))


func _remove_saved_progress() -> void:
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		return
	var save_dir: DirAccess = DirAccess.open("user://")
	if save_dir == null:
		return
	save_dir.remove("inspection_progress.json")
