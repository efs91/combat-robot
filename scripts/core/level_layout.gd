@tool
class_name LevelLayout
extends Node2D

const SIZE := 1000.0
const GRID := 25
const WALL_WIDTH := 12.0

enum Mode { RACE, COMBAT }

@export var title := ""
@export var objective := ""
@export var mode: Mode:
	set(value):
		mode = value
		queue_redraw()


func _ready() -> void:
	if Engine.is_editor_hint():
		child_order_changed.connect(queue_redraw)


func _draw() -> void:
	if Engine.is_editor_hint():
		LevelArt.draw_map(self, to_map(), 1.0, true)


func to_map() -> Dictionary:
	var map := {
		"name": title, "objective": objective, "mode": "race" if mode == Mode.RACE else "combat",
		"track": [], "walls": world_walls(), "rocks": [], "holes": [], "checkpoints": [],
		"finish": Rect2(), "starts": [], "hospitals": [], "bases": [],
		"spawns": [], "sources": [], "depot": Rect2(), "goal": 0,
	}
	for node in get_children():
		var marker := node as LevelMarker
		if marker == null:
			continue
		var point := marker.position
		var rect := Rect2(point, marker.extent)
		var heading := wrapf(marker.rotation_degrees, -180.0, 180.0)
		match marker.kind:
			LevelMarker.Kind.TRACK:
				var first := point.snapped(Vector2.ONE * GRID)
				var last := rect.end.snapped(Vector2.ONE * GRID)
				var track := Rect2(first, last - first).intersection(Rect2(0, 0, SIZE, SIZE))
				if track.has_area():
					map["track"].append(track)
			LevelMarker.Kind.WALL: map["walls"].append(rect)
			LevelMarker.Kind.START: map["starts"].append([point, heading])
			LevelMarker.Kind.FINISH: map["finish"] = rect
			LevelMarker.Kind.ROCK: map["rocks"].append(point)
			LevelMarker.Kind.HOLE: map["holes"].append(rect)
			LevelMarker.Kind.CHECKPOINT: map["checkpoints"].append(rect)
			LevelMarker.Kind.HOSPITAL: map["hospitals"].append(rect)
			LevelMarker.Kind.BASE: map["bases"].append([point, heading])
			LevelMarker.Kind.SPAWN: map["spawns"].append(point)
	map["walls"].append_array(_track_walls(map["track"]))
	return map


static func world_walls() -> Array:
	return [Rect2(0, 0, SIZE, 6), Rect2(0, SIZE - 6, SIZE, 6),
		Rect2(0, 0, 6, SIZE), Rect2(SIZE - 6, 0, 6, SIZE)]


## Trace les murs uniquement sur le contour extérieur de l'union des sections de piste.
func _track_walls(sections: Array) -> Array:
	if sections.is_empty():
		return []
	var side := int(SIZE / GRID)
	var cells := {}
	for rect: Rect2 in sections:
		for y in range(int(rect.position.y / GRID), int(rect.end.y / GRID)):
			for x in range(int(rect.position.x / GRID), int(rect.end.x / GRID)):
				cells[Vector2i(x, y)] = true
	var walls := []
	for horizontal in [false, true]:
		for edge in range(side + 1):
			var first := -1
			for i in range(side + 1):
				var before := Vector2i(i, edge - 1) if horizontal else Vector2i(edge - 1, i)
				var after := Vector2i(i, edge) if horizontal else Vector2i(edge, i)
				var boundary := cells.has(before) != cells.has(after)
				if boundary and first < 0:
					first = i
				elif not boundary and first >= 0:
					var offset := edge * GRID - WALL_WIDTH / 2.0
					var span := (i - first) * GRID
					if horizontal:
						walls.append(Rect2(first * GRID, offset, span, WALL_WIDTH))
					else:
						walls.append(Rect2(offset, first * GRID, WALL_WIDTH, span))
					first = -1
	return walls


func _get_configuration_warnings() -> PackedStringArray:
	var map := to_map()
	var warnings := PackedStringArray()
	if title.is_empty():
		warnings.append("Donne un titre à la carte.")
	if mode == Mode.RACE:
		if map["track"].is_empty():
			warnings.append("Ajoute une section de piste pour générer les murs.")
		if map["starts"].is_empty() or not map["finish"].has_area():
			warnings.append("Place un départ et une arrivée.")
		elif map["starts"].size() > 1:
			warnings.append("Une course utilise un seul point de départ.")
	elif map["bases"].is_empty() or map["spawns"].is_empty():
		warnings.append("Place des bases et des points d'apparition.")
	return warnings
