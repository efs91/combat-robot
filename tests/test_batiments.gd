extends SceneTree
## Batiments des villes dans la vue 2D : godot --headless --path . -s res://tests/test_batiments.gd

const S := 24
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	await process_frame
	var Routes = load("res://scripts/rpg/monde_routes.gd")
	var world = Routes.new()
	world.setup()
	var v := RpgView.new()
	root.add_child(v)
	v.size = Vector2(1280, 720)
	v.setup(world.w, world.h, 32, S, null, Routes.tile_biome)
	v.buildings = world.layout.buildings.values()
	check(v._photo_towns.size() == 7, "7 villes")
	var n := 0
	for id in world.layout.villes:
		var town: Dictionary = world.layout.villes[id]
		var center := Vector2i(int(town.x), int(town.y))
		var mine: Dictionary = {}
		for t: Dictionary in v._photo_towns:
			if (t["rect"] as Rect2).has_point(Vector2(center) * 32.0):
				mine = t
		n += mine["photos"].size()
		_ville(v, world, center, str(id), mine["photos"])
		# on s'y promene : tout se charge et se dessine
		for a in 4:
			await _stand(v, (Vector2(center) + Vector2.from_angle(a * TAU / 4.0) * 30.0) * 32.0, 14)
		var house: Dictionary = mine["photos"].filter(func(p): return "/maison_1." in str(p["tex"]) or "/logis_1." in str(p["tex"]))[0]
		await _stand(v, Vector2(house["body"].get_center().x, house["depth"] - 90.0))
		check(is_equal_approx(house["alpha"], 0.4) and v._textures.has(house["tex"]), "derriere une maison : transparente")
		await _stand(v, Vector2(house["body"].get_center().x, house["depth"] + 150.0))
		check(is_equal_approx(house["alpha"], 1.0), "devant : pleine")
		var others: bool = v._textures.keys().any(func(k): return "batiments/" in str(k) and not "/portail." in str(k) and not ("/%s/" % id) in str(k))
		check(not others, "les images des villes quittees sont liberees")
	var shop: Dictionary = world.layout.buildings["marchand_armes"]
	await _stand(v, (Vector2(shop.rect.get_center()) + Vector2(0.5, 0.5)) * 32.0, 5)
	check(v._building_open(shop), "dans une boutique : l'interieur s'affiche")
	print("  ", n, " photos")
	print("TESTS BATIMENTS: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)


## Les obstacles du serveur et les photos d'une ville se correspondent.
func _ville(v: RpgView, world, center: Vector2i, id: String, photos: Array) -> void:
	print(id)
	for sy in range((center.y - 70) / S, (center.y + 70) / S + 1):
		for sx in range((center.x - 70) / S, (center.x + 70) / S + 1):
			var data := PackedByteArray()
			for y in S:
				var at: int = (sy * S + y) * world.w + sx * S
				data.append_array(world.terr.slice(at, at + S))
			v.set_sector(sx, sy, data)
	check(photos.all(func(p): return ResourceLoader.exists(p["tex"])), "toutes les images existent")
	check(world.layout.buildings.values().filter(func(b): return b.town == id).all(func(b): return v._shop_photos.has(b.rect.position)), "chaque boutique a sa photo")
	var bare := 0
	var free := 0
	var left := 0
	var shops: Array = world.layout.buildings.values().filter(func(b): return b.town == id)
	for y in range(-57, 58):
		for x in range(-57, 58):
			var c := center + Vector2i(x, y)
			var wall: bool = world.terr[c.y * world.w + c.x] == RpgWorld.T_WALL
			if v._photo_cells.has(c):
				if v._photo_cells[c] == 2:
					if v._terrain_pixels[(c.y * v.w + c.x) * 2] != RpgWorld.T_WATER:
						bare += 1
				else:
					if not wall:
						free += 1
					var p := (Vector2(c) + Vector2(0.5, 0.5)) * 32.0
					if not v._planters.has(c) and not photos.any(func(ph): return (ph["body"] as Rect2).grow(20).has_point(p)):
						bare += 1
			elif wall and Vector2(x, y).length() < 57 and not shops.any(func(b): return b.rect.has_point(c)):
				left += 1
	check(free == 0, "les cases cachees sont des murs pour le serveur (%d)" % free)
	check(bare == 0, "aucun obstacle invisible (%d)" % bare)
	check(left == 0, "plus aucune barriere (%d)" % left)


func _stand(v: RpgView, p: Vector2, frames := 60) -> void:
	v.me_id = 1
	v.rows = [[1, "pc", "", p.x, p.y, 1, 1, 1, 0, 1, "", "", "#ffffff", ""]]
	v.by_id = {1: v.rows[0]}
	v._from = {1: p}
	v._to = {1: p}
	v._disp = {1: p}
	v.cam = p
	for i in frames:
		v.queue_redraw()
		await process_frame
