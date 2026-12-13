class_name SoloCampaign
extends RefCounted

var _file := ConfigFile.new()
var _path: String
var courses := Maps.course_ids()


func _init(player_name: String) -> void:
	_path = "user://campagne_%s.cfg" % player_name.to_lower().validate_filename()
	_file.load(_path)


func unlocked(map_id: String) -> bool:
	var index := courses.find(map_id)
	return index <= 0 or best_time(courses[index - 1]) >= 0.0


func best_time(map_id: String) -> float:
	return float(_file.get_value("records", map_id, -1.0))


func record_time(map_id: String, seconds: float) -> void:
	if not courses.has(map_id) or not unlocked(map_id) or seconds <= 0.0:
		return
	var current := best_time(map_id)
	if current < 0.0 or seconds < current:
		_file.set_value("records", map_id, seconds)
		_file.save(_path)


func selected_map() -> String:
	var id := str(_file.get_value("campaign", "selected", courses[0]))
	return id if Maps.has_level(id) and unlocked(id) else courses[0]


func select(map_id: String) -> void:
	_file.set_value("campaign", "selected", map_id)
	_file.save(_path)


func program(map_id: String, fallback: Array = []) -> Array:
	return BlockDefs.sanitize(_file.get_value("programs", map_id, fallback))


func save_program(map_id: String, blocks: Array) -> void:
	_file.set_value("programs", map_id, blocks)
	_file.save(_path)
