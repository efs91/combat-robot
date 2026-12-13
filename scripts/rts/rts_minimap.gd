class_name RtsMinimap
extends Control
## Minimap : terrain, brouillard, points des entites, cadre de la camera.
## Clic / glisser = deplacer la camera ; clic droit = ordre a cet endroit.

signal right_clicked(world: Vector2)

var view: RtsView
var _tex: ImageTexture
var _drag := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(170, 170)


func refresh_terrain() -> void:
	if view == null or view.n == 0:
		return
	_tex = ImageTexture.create_from_image(RtsView.terrain_image(view.n, view.terr, view.biome, 1))
	queue_redraw()


func _map_rect() -> Rect2:
	var s := minf(size.x, size.y)
	return Rect2((size - Vector2(s, s)) / 2.0, Vector2(s, s))


func _to_mini(w: Vector2) -> Vector2:
	var r := _map_rect()
	return r.position + w / maxf(1.0, view.world_size()) * r.size.x


func _to_world(m: Vector2) -> Vector2:
	var r := _map_rect()
	return (m - r.position) / r.size.x * view.world_size()


func _gui_input(event: InputEvent) -> void:
	if view == null or view.n == 0:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
			if mb.pressed:
				view.center_on(_to_world(mb.position))
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			right_clicked.emit(_to_world(mb.position))
		accept_event()
	elif event is InputEventMouseMotion and _drag:
		view.center_on(_to_world((event as InputEventMouseMotion).position))
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0d1b2a"))
	if view == null or view.n == 0 or _tex == null:
		return
	var r := _map_rect()
	draw_texture_rect(_tex, r, false)
	if view._fog_tex != null:
		draw_texture_rect(view._fog_tex, r, false, Color.BLACK)
	var k := r.size.x / view.world_size()
	for id in view.known:
		var kn: Array = view.known[id]
		draw_rect(Rect2(_to_mini(Vector2(float(kn[1]), float(kn[2]))) - Vector2(2, 2), Vector2(4, 4)),
			Color(view.colors.get(int(kn[3]), Color.GRAY), 0.6))
	for e in view.ents:
		var t := str(e[1])
		var kind := RtsData.kind_of(t)
		var p := _to_mini(Vector2(float(e[3]), float(e[4])))
		if kind == "node":
			continue
		var col: Color = view.colors.get(int(e[2]), Color.GRAY)
		if kind == "building":
			var s := maxf(3.0, float(RtsData.building(t)["size"]) * view.tile * k)
			draw_rect(Rect2(p - Vector2(s, s) / 2.0, Vector2(s, s)), col)
		else:
			draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), col.lightened(0.3) if view.sel.has(int(e[0])) else col)
	var cr := Rect2(_to_mini(view.cam), view.size / view.zoom * k)
	draw_rect(cr.intersection(r) if cr.intersects(r) else cr, Color.WHITE, false, 1.0)
	draw_rect(r, Color(1, 1, 1, 0.3), false, 1.0)
