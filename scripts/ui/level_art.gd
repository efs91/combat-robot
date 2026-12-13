@tool
class_name LevelArt
extends RefCounted

const RACE_GROUND := Color("244348")
const COMBAT_GROUND := Color("3c5066")
const TRACK := Color("60798b")
const WALL := Color("334760")
const METAL := Color("7896ae")
const AMBER := Color("f6ae45")
const CYAN := Color("64e5f1")
const MINT := Color("8deb9f")


static func draw_map(view: CanvasItem, map: Dictionary, scale: float, grid: bool,
		next_checkpoint: int = -1) -> void:
	var race: bool = map["mode"] == "race"
	view.draw_rect(Rect2(0, 0, 1000, 1000), RACE_GROUND if race else COMBAT_GROUND)
	for track: Rect2 in map["track"]:
		view.draw_rect(track, TRACK)
	if grid:
		for i in range(1, 20):
			var n := i * 50.0
			var ink := Color(0.82, 0.94, 1.0, 0.24 if i % 2 == 0 else 0.12)
			var width := 1.0 / maxf(scale, 0.01)
			view.draw_line(Vector2(n, 0), Vector2(n, 1000), ink, width)
			view.draw_line(Vector2(0, n), Vector2(1000, n), ink, width)
	for wall: Rect2 in map["walls"]:
		_draw_wall(view, wall)
	for hole: Rect2 in map["holes"]:
		_draw_hole(view, hole)
	for p: Vector2 in map["rocks"]:
		_draw_rock(view, p)
	for h: Rect2 in map["hospitals"]:
		view.draw_rect(Rect2(h.position + Vector2(0, 7), h.size), Color("263340"))
		view.draw_rect(h, Color("244e4a"))
		view.draw_rect(h.grow(-4), MINT, false, 4)
		var center := h.get_center()
		view.draw_rect(Rect2(center - Vector2(5, 17), Vector2(10, 34)), MINT)
		view.draw_rect(Rect2(center - Vector2(17, 5), Vector2(34, 10)), MINT)
	if race:
		for start: Array in map["starts"]:
			_draw_start(view, start[0], start[1])
		_draw_finish(view, map["finish"])
	else:
		for base: Array in map["bases"]:
			if not _within_hospital(base[0], map["hospitals"]):
				_draw_start(view, base[0], base[1])
	for i in map["checkpoints"].size():
		var rect: Rect2 = map["checkpoints"][i]
		var ink := CYAN if i == next_checkpoint else Color("8faaba")
		view.draw_rect(rect, Color(ink, 0.19))
		view.draw_rect(rect, ink, false, 4.0)
		var font := ThemeDB.fallback_font
		var text := str(i + 1)
		view.draw_string(font, rect.get_center() + Vector2(-7, 9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, ink)


static func _within_hospital(position: Vector2, hospitals: Array) -> bool:
	for h: Rect2 in hospitals:
		if h.has_point(position):
			return true
	return false


static func _draw_wall(view: CanvasItem, rect: Rect2) -> void:
	if not rect.has_area():
		return
	view.draw_rect(Rect2(rect.position + Vector2(0, 7), rect.size), Color("14242e"))
	view.draw_rect(rect, WALL)
	var horizontal := rect.size.x >= rect.size.y
	var top_edge := Vector2(rect.end.x, rect.position.y) if horizontal else Vector2(rect.position.x, rect.end.y)
	view.draw_line(rect.position, top_edge, METAL, 3.0)
	if minf(rect.size.x, rect.size.y) <= 6.0:
		return
	var length := rect.size.x if horizontal else rect.size.y
	for i in range(14, int(length) - 7, 56):
		var mark := rect.position + (Vector2(i, rect.size.y - 4) if horizontal else Vector2(rect.size.x - 4, i))
		var segment := Vector2(14, 0) if horizontal else Vector2(0, 14)
		view.draw_line(mark, mark + segment, AMBER, 4.0)


static func _draw_hole(view: CanvasItem, hole: Rect2) -> void:
	if not hole.has_area():
		return
	view.draw_rect(hole.grow(4.0), Color("a66b3b"))
	view.draw_rect(hole, Color("111c2a"))
	var rim := hole.grow(-minf(4.0, minf(hole.size.x, hole.size.y) * 0.2))
	view.draw_rect(rim, AMBER.darkened(0.24), false, 3.0)


static func _draw_rock(view: CanvasItem, p: Vector2) -> void:
	view.draw_circle(p + Vector2(0, 7), 21, Color(0.05, 0.11, 0.15, 0.65))
	var shape := PackedVector2Array([p + Vector2(-18, -10), p + Vector2(-5, -22),
		p + Vector2(13, -17), p + Vector2(21, 1), p + Vector2(11, 17), p + Vector2(-14, 15)])
	view.draw_colored_polygon(shape, Color("65767f"))
	view.draw_colored_polygon(PackedVector2Array([shape[0], shape[1], shape[2], p,
		shape[5]]), Color("9bafb4"))


static func _draw_start(view: CanvasItem, point: Vector2, angle: float) -> void:
	var direction := Vector2.from_angle(deg_to_rad(angle))
	var side := direction.orthogonal()
	view.draw_circle(point, 29, Color("1d525c"))
	view.draw_arc(point, 28, 0, TAU, 28, CYAN, 4.0)
	view.draw_colored_polygon(PackedVector2Array([point + direction * 19,
		point - direction * 9 + side * 11, point - direction * 9 - side * 11]), CYAN)


static func _draw_finish(view: CanvasItem, line: Rect2) -> void:
	if not line.has_area():
		return
	view.draw_rect(line.grow(3), AMBER)
	view.draw_rect(line, Color("243447"))
	var cell := 13.0
	for y in ceili(line.size.y / cell):
		for x in ceili(line.size.x / cell):
			if (x + y) % 2 == 0:
				var patch := Rect2(line.position + Vector2(x, y) * cell, Vector2.ONE * cell)
				view.draw_rect(patch.intersection(line), Color("f4f3e8"))
