extends SceneTree
## Photos orthogonales, legerement penchees, des batiments d'une ville de Rare Earth Road Online (fond transparent).
## Lance par tools/batiments_2d.py, dans le projet 3D : il lit la scene sans rien y ecrire. args : dossier de sortie, puis les villes.

const ELEVATION := 65.0   # 90 : du dessus ; en dessous, on voit les facades
const PX := 64.0          # pixels par metre au rendu (l'image finale en garde la moitie : 64 par case de 2 m)
const GRANDS := ["Forge", "Coffre", "Armes", "Alchimie", "Portail", "Métiers", "Comptoir", "Transport", "Fruits", "Étoffes",
	"Fontaine du Gardien", "Puits des voyageurs"]

var vp: SubViewport
var cam: Camera3D


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var routes = load("res://scripts/rpg/monde_routes.gd").new()
	routes.setup()
	if args[1] == "stands":
		_studio()
		await _stands(routes, args[0])
		quit()
		return
	var world: Node = (load("res://scenes/grandes_routes_3d.scn") as PackedScene).instantiate()
	_studio()
	for id in args.slice(1):
		var town: Dictionary = routes.layout.villes[id]
		var city: Node3D = world.get_node("Villes/" + str(town.label).validate_node_name())
		city.get_parent().remove_child(city)
		city.owner = null
		vp.add_child(city)
		city.position = Vector3.ZERO
		await _ville(id, city, routes, args[0])
		city.free()
	world.free()
	quit()


## Le stand du marche des joueurs dans chaque ville : le meme modele, tourne comme en 3D (rpg_town_buildings.gd, MARCHES).
func _stands(routes, out: String) -> void:
	# lu directement : il n'a pas besoin d'avoir deja ete importe par l'editeur
	var modele := GLTFDocument.new()
	var lu := GLTFState.new()
	if modele.append_from_file("res://models/marche/marche_stand.glb", lu) != OK:
		return
	DirAccess.make_dir_recursive_absolute(out + "/stands")
	var places: Dictionary = load("res://scripts/rpg/rpg_town_buildings.gd").MARCHES
	var info := {}
	for id: String in places:
		var place: Array = places[id]
		var stand: Node3D = modele.generate_scene(lu)
		vp.add_child(stand)
		stand.position = Vector3(place[0], 0, place[1])
		stand.rotation.y = place[2]
		var photo := await _shot([stand], stand.position, AABB(), "%s/stands/%s.png" % [out, id])
		photo.merge({"nom": id, "z": place[1], "genre": "stand"})
		var town: Dictionary = routes.layout.villes[id]
		info[id] = {"centre": [int(town.x), int(town.y)], "photo": photo}
		stand.free()
	var f := FileAccess.open(out + "/stands/info.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()


func _ville(id: String, city: Node3D, routes, out: String) -> void:
	var town: Dictionary = routes.layout.villes[id]
	var center := Vector2i(int(town.x), int(town.y))
	for n in city.find_children("*", "Decal", true, false):
		n.visible = false
	var decor: Node3D = city.get_node("Décor")
	# [nom, noeuds a montrer, base au sol, cadre (vide : tout l'objet), genre]
	var list: Array = []
	var shops := {}
	for bid in routes.layout.buildings:
		if routes.layout.buildings[bid].town == id:
			shops[str(bid)] = routes.layout.buildings[bid].rect
			var shop: Node3D = city.get_node(NodePath(str(bid)))
			list.append([str(bid), [shop], shop.position, AABB(), "boutique"])
	var ponds := {}   # cases d'eau des mares
	var obstacles: Array[Vector2i] = []
	if id == "ville_1":
		var plan: GDScript = load("res://scripts/rpg/gloupville.gd")
		obstacles = plan.obstacles()
		_gloupville(list, decor, plan)
	else:
		var VP: GDScript = load("res://scripts/rpg/villes_plan.gd")
		var plan: Dictionary = VP.plan(id, routes.layout, routes.gates(center))
		obstacles = VP.obstacles(plan)
		for group in [["Maisons", "maison"], ["Étals", "etal"], ["Mares", "mare"]]:
			var parent := decor.get_node_or_null(NodePath(group[0]))
			if parent != null:
				for i in parent.get_child_count():
					var n: Node3D = parent.get_child(i)
					list.append(["%s_%d" % [group[1], i + 1], [n], n.position, AABB(), group[1]])
					if n.has_node("Eau"):
						n.get_node("Eau").free()   # l'eau animee du jeu la remplace : la photo garde nenuphars et ponton
		for one in ["Monument", "Emblème"]:
			var n: Node3D = decor.get_node_or_null(NodePath(one))
			if n != null:
				list.append([_simple(one), [n], n.position, AABB(), ""])
		for w: Array in plan.mares:
			var middle := Vector2(w[0], w[1]) / 2.0
			for y in range(floori(middle.y - 5), ceili(middle.y + 5) + 1):
				for x in range(floori(middle.x - 5), ceili(middle.x + 5) + 1):
					if Vector2(x, y).distance_to(middle) <= float(w[2]) * 0.45:
						ponds[Vector2i(x, y)] = true
	for n in city.get_children() + decor.get_children():
		if n is Node3D:
			n.visible = false
	for row in list:
		for n in row[1]:
			n.visible = false
	decor.visible = true
	DirAccess.make_dir_recursive_absolute(out + "/" + id)
	var photos: Array = []
	for row in list:
		var shown: Array = row[1].duplicate()
		for n in row[1]:
			if n.get_parent() != decor and n.get_parent() != city:
				shown.append(n.get_parent())
		for n in shown:
			n.visible = true
		var photo := await _shot(row[1], row[2], row[3], "%s/%s/%s.png" % [out, id, row[0]])
		photo["nom"] = row[0]
		photo["z"] = row[2].z
		photo["genre"] = row[4]
		if row[4] == "boutique":
			photo["boutique"] = [shops[row[0]].position.x, shops[row[0]].position.y]
		photos.append(photo)
		for n in shown:
			n.visible = false
	# cases du plan que ces photos recouvrent ; 1 : il y a de l'herbe a cote (le sol dessous en sera aussi) ; 2 : de l'eau
	var cells: Array = []
	for offset: Vector2i in ponds:
		cells.append([center.x + offset.x, center.y + offset.y, 2])
	var done := ponds.duplicate()
	for offset: Vector2i in obstacles:
		if done.has(offset):
			continue
		done[offset] = true
		var c := center + offset
		var grass := 0
		for y in range(-2, 3):
			for x in range(-2, 3):
				if routes.terr[(c.y + y) * routes.w + c.x + x] == routes.T_GRASS:
					grass = 1
		cells.append([c.x, c.y, grass])
	var f := FileAccess.open(out + "/" + id + "/info.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"centre": [center.x, center.y], "photos": photos, "cases": cells}))
	f.close()
	print("PHOTOS ", id, " ", photos.size(), " cases ", cells.size())


## Gloupville a son plan a elle (et ses jardinieres sont d'un seul bloc : on cadre chacune).
func _gloupville(list: Array, decor: Node3D, plan: GDScript) -> void:
	var logis: Node3D = decor.get_node("Logis des artisans")
	var ferns := decor.get_children().filter(func(n: Node) -> bool: return str(n.name).begins_with("Fougère"))
	var planters: Node3D = decor.get_node("Jardinières de la place")
	for i in logis.get_child_count():
		list.append(["logis_%d" % (i + 1), [logis.get_child(i)], logis.get_child(i).position, AABB(), ""])
	for e: String in GRANDS:
		list.append([_simple(e), [decor.get_node(e)], decor.get_node(e).position, AABB(), ""])
	for i in plan.JARDINIERES.size():
		var p: Vector2 = plan.JARDINIERES[i]
		var near := ferns.filter(func(n: Node3D) -> bool: return Vector2(n.position.x, n.position.z).distance_to(p) < 2.5)
		var y: float = near[0].position.y - 0.7
		list.append(["jardiniere_%d" % (i + 1), [planters] + near, Vector3(p.x, y, p.y), AABB(Vector3(p.x - 2, y - 0.3, p.y - 2), Vector3(4, 3, 4)), ""])


func _simple(s: String) -> String:
	return s.to_lower().replace("é", "e").replace("è", "e").replace("É", "e").replace(" ", "_")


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
