extends SceneTree
## Photos orthogonales, legerement penchees, des batiments d'une ville de Rare Earth Road Online (fond transparent).
## Lance par tools/batiments_2d.py, dans le projet 3D : il lit la scene sans rien y ecrire. args : dossier de sortie.

const ELEVATION := 65.0   # 90 : du dessus ; en dessous, on voit les facades
const PX := 64.0          # pixels par metre au rendu (l'image finale en garde la moitie : 64 par case de 2 m)
const GRANDS := ["Forge", "Coffre", "Armes", "Alchimie", "Portail", "Métiers", "Comptoir", "Transport", "Fruits", "Étoffes",
	"Fontaine du Gardien", "Puits des voyageurs"]

var vp: SubViewport
var cam: Camera3D


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var plan: GDScript = load("res://scripts/rpg/gloupville.gd")
	var routes = load("res://scripts/rpg/monde_routes.gd").new()
	routes.setup()
	var town: Dictionary = routes.layout.villes.ville_1
	var center := Vector2i(int(town.x), int(town.y))
	var world: Node = (load("res://scenes/grandes_routes_3d.scn") as PackedScene).instantiate()
	var city: Node3D = world.get_node("Villes/Gloupville")
	city.get_parent().remove_child(city)
	city.owner = null
	world.free()
	_studio()
	vp.add_child(city)
	city.position = Vector3.ZERO
	for n in city.find_children("*", "Decal", true, false):
		n.visible = false
	var decor: Node3D = city.get_node("Décor")
	var logis: Node3D = decor.get_node("Logis des artisans")
	var shops := {}
	for id in routes.layout.buildings:
		if routes.layout.buildings[id].town == "ville_1":
			shops[str(id)] = routes.layout.buildings[id].rect
	var ferns := decor.get_children().filter(func(n: Node) -> bool: return str(n.name).begins_with("Fougère"))
	var planters: Node3D = decor.get_node("Jardinières de la place")
	# [nom, noeuds a montrer, base au sol, cadre (vide : tout l'objet), case de la boutique]
	var list: Array = []
	for id in shops:
		list.append([id, [city.get_node(NodePath(id))], city.get_node(NodePath(id)).position, AABB(), shops[id].position])
	for i in logis.get_child_count():
		list.append(["logis_%d" % (i + 1), [logis.get_child(i)], logis.get_child(i).position, AABB(), null])
	for e: String in GRANDS:
		list.append([_simple(e), [decor.get_node(e)], decor.get_node(e).position, AABB(), null])
	for i in plan.JARDINIERES.size():
		var p: Vector2 = plan.JARDINIERES[i]
		var near := ferns.filter(func(n: Node3D) -> bool: return Vector2(n.position.x, n.position.z).distance_to(p) < 2.5)
		var y: float = near[0].position.y - 0.7
		list.append(["jardiniere_%d" % (i + 1), [planters] + near, Vector3(p.x, y, p.y), AABB(Vector3(p.x - 2, y - 0.3, p.y - 2), Vector3(4, 3, 4)), null])
	for n in city.get_children() + decor.get_children() + logis.get_children():
		if n is Node3D:
			n.visible = false
	decor.visible = true
	var photos: Array = []
	for row in list:
		logis.visible = str(row[0]).begins_with("logis")
		for n in row[1]:
			n.visible = true
		var photo := await _shot(row[1], row[2], row[3], "%s/%s.png" % [out, row[0]])
		photo["nom"] = row[0]
		photo["z"] = row[2].z
		if row[4] != null:
			photo["boutique"] = [row[4].x, row[4].y]
		photos.append(photo)
		for n in row[1]:
			n.visible = false
	# cases du plan que ces photos recouvrent ; 1 : il y a de l'herbe a cote (le sol dessous en sera aussi)
	var cells: Array = []
	for offset: Vector2i in plan.obstacles():
		var c := center + offset
		var grass := 0
		for y in range(-2, 3):
			for x in range(-2, 3):
				if routes.terr[(c.y + y) * routes.w + c.x + x] == routes.T_GRASS:
					grass = 1
		cells.append([c.x, c.y, grass])
	var f := FileAccess.open(out + "/info.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"centre": [center.x, center.y], "photos": photos, "cases": cells}))
	f.close()
	print("PHOTOS ", photos.size(), " cases ", cells.size())
	quit()


func _simple(s: String) -> String:
	return s.to_lower().replace("é", "e").replace("É", "e").replace(" ", "_")


func _studio() -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("cdd6e6")
	env.environment.ambient_light_energy = 0.75
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0d8")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200.0
	sun.rotation_degrees = Vector3(-52, -38, 0)
	vp.add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 1.0
	cam.far = 150.0
	vp.add_child(cam)


## Une photo. Rend sa place au sol, en metres depuis le centre de la ville (l'image est etiree : le sol y garde ses proportions).
func _shot(nodes: Array, base: Vector3, box: AABB, path: String) -> Dictionary:
	if box.size == Vector3.ZERO:
		var first := true
		for o: Node3D in nodes:
			for m: MeshInstance3D in o.find_children("*", "MeshInstance3D", true, false):
				if m.mesh != null and m.is_visible_in_tree():
					var b := m.global_transform * m.get_aabb()
					box = b if first else box.merge(b)
					first = false
	var e := deg_to_rad(ELEVATION)
	var c := box.get_center()
	vp.size = Vector2i(ceili((box.size.x + 0.5) * PX), ceili((box.size.z * sin(e) + box.size.y * cos(e) + 0.5) * PX))
	cam.size = vp.size.y / PX
	var dir := Vector3(0, -sin(e), -cos(e))
	cam.look_at_from_position(c - dir * 70.0, c, Vector3(0, cos(e), -sin(e)))
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	var w := vp.size.x / PX
	var h := vp.size.y / PX / sin(e)
	im.resize(roundi(w * PX / 2.0), roundi(h * PX / 2.0), Image.INTERPOLATE_LANCZOS)
	im.save_png(path)
	return {"x": c.x - w / 2.0, "y": c.z - h / 2.0 + (base.y - c.y) / tan(e)}
