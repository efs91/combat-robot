class_name ReporterStyle
extends StyleBox
## Forme des blocs a poser dans une case, comme Scratch :
##  - booleen (condition, capteur, et / ou / non) : hexagone (bouts pointus)
##  - valeur (variable, calcul) : arrondi (bouts ronds)

var color := Color.WHITE
var border := Color.BLACK
var hex := true


func _init(p_color: Color = Color.WHITE, p_hex: bool = true, p_border: Color = Color(0, 0, 0, 0)) -> void:
	color = p_color
	hex = p_hex
	border = p_border if p_border.a > 0.0 else p_color.darkened(0.3)
	content_margin_left = 14 if hex else 10
	content_margin_right = 14 if hex else 10
	content_margin_top = 3
	content_margin_bottom = 3


func _draw(ci: RID, rect: Rect2) -> void:
	var pts := shape(rect, hex)
	RenderingServer.canvas_item_add_polygon(ci, pts, PackedColorArray([color]))
	var ol := pts.duplicate()
	ol.append(pts[0])
	RenderingServer.canvas_item_add_polyline(ci, ol, PackedColorArray([border]), 1.5, true)


static func shape(rect: Rect2, p_hex: bool) -> PackedVector2Array:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var h := y1 - y0
	var pts := PackedVector2Array()
	if p_hex:
		var d := minf(h / 2.0, (x1 - x0) / 2.0)
		pts.append_array([Vector2(x0, y0 + h / 2.0), Vector2(x0 + d, y0), Vector2(x1 - d, y0),
			Vector2(x1, y0 + h / 2.0), Vector2(x1 - d, y1), Vector2(x0 + d, y1)])
		return pts
	var r := minf(h / 2.0, (x1 - x0) / 2.0)
	for i in 9:   # demi-cercle droit
		var a := -PI / 2.0 + PI * i / 8.0
		pts.append(Vector2(x1 - r, y0 + r) + Vector2.from_angle(a) * r)
	for i in 9:   # demi-cercle gauche
		var a := PI / 2.0 + PI * i / 8.0
		pts.append(Vector2(x0 + r, y0 + r) + Vector2.from_angle(a) * r)
	return pts
