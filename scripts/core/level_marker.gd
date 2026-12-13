@tool
class_name LevelMarker
extends Node2D
## Objet déplaçable dans la vue 2D. Les rectangles s'étendent depuis l'origine du nœud.

enum Kind { TRACK, WALL, START, FINISH, ROCK, HOLE, CHECKPOINT, HOSPITAL, BASE, SPAWN }

@export var kind: Kind:
	set(value):
		kind = value
		_redraw_level()
@export var extent := Vector2(100, 100):
	set(value):
		extent = value.abs()
		_redraw_level()


func _ready() -> void:
	if Engine.is_editor_hint():
		set_notify_local_transform(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		_redraw_level()


func _redraw_level() -> void:
	if Engine.is_editor_hint() and get_parent() is Node2D:
		get_parent().queue_redraw()
		get_parent().update_configuration_warnings()
