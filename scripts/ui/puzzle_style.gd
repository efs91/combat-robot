class_name PuzzleStyle
extends StyleBox
## Forme d'un bloc facon Scratch : pieces de puzzle.
##  - evenement ("chapeau") : arrondi en haut, creux (femelle) en dessous
##  - autres blocs : piece (male) au-dessus qui s'emboite dans le creux du bloc precedent,
##    et creux en dessous pour le bloc suivant.

const TX := 14.0    # debut de la piece (depuis la gauche)
const TW := 24.0    # largeur de la piece
const TH := 6.0     # hauteur de la piece
const R := 5.0      # arrondi des coins
const HAT_H := 12.0 # hauteur de l'arrondi du chapeau

var color := Color.WHITE
var border := Color.BLACK
var border_w := 2.0
var hat := false


func _init(p_color: Color = Color.WHITE, p_border: Color = Color.BLACK, p_border_w: float = 2.0, p_hat: bool = false) -> void:
	color = p_color
	border = p_border
	border_w = p_border_w
	hat = p_hat
	content_margin_left = 8
	content_margin_right = 8
	content_margin_top = HAT_H + 5.0 if hat else 6.0
	content_margin_bottom = TH + 4.0


func _draw(ci: RID, rect: Rect2) -> void:
	var pts := shape(rect, hat)
	RenderingServer.canvas_item_add_polygon(ci, pts, PackedColorArray([color]))
	var ol := pts.duplicate()
	ol.append(pts[0])
	RenderingServer.canvas_item_add_polyline(ci, ol, PackedColorArray([border]), border_w, true)


static func shape(rect: Rect2, p_hat: bool) -> PackedVector2Array:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var pts := PackedVector2Array()
	# bord du haut (de gauche a droite)
	if p_hat:
		var w := minf(110.0, x1 - x0 - R)
		pts.append(Vector2(x0, y0 + HAT_H))
		for i in range(1, 16):
			var t := i / 16.0
			pts.append(Vector2(x0 + w * t, y0 + HAT_H - sin(t * PI) * HAT_H))
		pts.append(Vector2(x0 + w, y0 + HAT_H))
		pts.append(Vector2(x1 - R, y0 + HAT_H))
		pts.append(Vector2(x1, y0 + HAT_H + R))
	else:
		pts.append(Vector2(x0, y0 + R))
		pts.append(Vector2(x0 + R, y0))
		pts.append(Vector2(x0 + TX, y0))
		pts.append(Vector2(x0 + TX + 4.0, y0 - TH))
		pts.append(Vector2(x0 + TX + TW - 4.0, y0 - TH))
		pts.append(Vector2(x0 + TX + TW, y0))
		pts.append(Vector2(x1 - R, y0))
		pts.append(Vector2(x1, y0 + R))
	# bord droit
	pts.append(Vector2(x1, y1 - R))
	pts.append(Vector2(x1 - R, y1))
	# bord du bas (de droite a gauche) avec le creux
	pts.append(Vector2(x0 + TX + TW, y1))
	pts.append(Vector2(x0 + TX + TW - 4.0, y1 - TH))
	pts.append(Vector2(x0 + TX + 4.0, y1 - TH))
	pts.append(Vector2(x0 + TX, y1))
	pts.append(Vector2(x0 + R, y1))
	pts.append(Vector2(x0, y1 - R))
	return pts


## Forme en C ("repeter", "si"...) : comme un bloc normal, mais avec une ou deux "bouches"
## ouvertes a droite. Le haut de chaque bouche a un creux pour la piece du premier bloc.
## mouths : [[x_bras, y_haut, y_bas], ...] dans le repere du bloc.
static func c_shape(size: Vector2, mouths: Array, cap: bool = false) -> PackedVector2Array:
	var x1 := size.x
	var y1 := size.y
	var pts := PackedVector2Array()
	pts.append(Vector2(0, R))
	pts.append(Vector2(R, 0))
	pts.append(Vector2(TX, 0))
	pts.append(Vector2(TX + 4.0, -TH))
	pts.append(Vector2(TX + TW - 4.0, -TH))
	pts.append(Vector2(TX + TW, 0))
	pts.append(Vector2(x1 - R, 0))
	pts.append(Vector2(x1, R))
	for m in mouths:
		var ax: float = m[0]
		var top: float = m[1]
		var bot: float = m[2]
		pts.append(Vector2(x1, top - R))
		pts.append(Vector2(x1 - R, top))
		# haut de la bouche (de droite a gauche), avec le creux
		pts.append(Vector2(ax + TX + TW, top))
		pts.append(Vector2(ax + TX + TW - 4.0, top - TH))
		pts.append(Vector2(ax + TX + 4.0, top - TH))
		pts.append(Vector2(ax + TX, top))
		pts.append(Vector2(ax + R, top))
		pts.append(Vector2(ax, top + R))
		# bras gauche puis bas de la bouche (de gauche a droite)
		pts.append(Vector2(ax, bot - R))
		pts.append(Vector2(ax + R, bot))
		pts.append(Vector2(x1 - R, bot))
		pts.append(Vector2(x1, bot + R))
	pts.append(Vector2(x1, y1 - R))
	pts.append(Vector2(x1 - R, y1))
	if not cap:   # creux pour le bloc suivant (un bloc « fin » a le dessous lisse)
		pts.append(Vector2(TX + TW, y1))
		pts.append(Vector2(TX + TW - 4.0, y1 - TH))
		pts.append(Vector2(TX + 4.0, y1 - TH))
		pts.append(Vector2(TX, y1))
	pts.append(Vector2(R, y1))
	pts.append(Vector2(0, y1 - R))
	return pts
