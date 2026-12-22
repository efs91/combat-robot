extends Control
## Recharge d'une case de la barre (sort, potion) : voile gris qui s'efface en tournant, comme une horloge.
## Le serveur donne le temps restant ; entre deux vues, le voile continue tout seul pour rester fluide.

const SHADE := Color(0.03, 0.04, 0.07, 0.72)

var left := 0.0
var total := 1.0
var number: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	number = UiTheme.label("", 20, Color.WHITE)
	number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.add_theme_color_override("font_outline_color", Color.BLACK)
	number.add_theme_constant_override("outline_size", 5)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(number)
	_show()


## Temps restant selon le serveur. Un petit ecart (la vue arrive avec du retard) est ignore : pas d'a-coups.
func sync(seconds: float, full: float) -> void:
	total = maxf(maxf(full, seconds), 0.01)
	if seconds <= 0.0:
		if left > 0.0:
			left = 0.0
			_show()
	elif absf(seconds - left) > 0.3:
		left = seconds
		_show()


func _process(delta: float) -> void:
	left = maxf(0.0, left - delta)
	_show()


func _show() -> void:
	visible = left > 0.0
	set_process(visible)
	number.text = "%d" % ceili(left) if total > 1.5 else ""   # une potion (1 s) : le voile suffit
	queue_redraw()


func _draw() -> void:
	var from := (1.0 - clampf(left / total, 0.0, 1.0)) * TAU
	var angles: Array = [from]
	for k in 4:
		var corner := (k + 0.5) * TAU / 4.0
		if corner > from:
			angles.append(corner)
	angles.append(TAU)
	var mid := size * 0.5
	for k in angles.size() - 1:
		draw_primitive([mid, _edge(angles[k]), _edge(angles[k + 1])], [SHADE, SHADE, SHADE], [])


## Point du bord de la case a cet angle (0 : en haut, puis dans le sens des aiguilles).
func _edge(a: float) -> Vector2:
	var d := Vector2(sin(a), -cos(a))
	return size * 0.5 + d / maxf(absf(d.x), absf(d.y)) * size * 0.5
