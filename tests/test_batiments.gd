extends SceneTree
## Batiments de Gloupville dans la vue 2D : godot --headless --path . -s res://tests/test_batiments.gd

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
	var town: Dictionary = world.layout.villes.ville_1
	var center := Vector2i(int(town.x), int(town.y))
	var v := RpgView.new()
	root.add_child(v)
	v.size = Vector2(1280, 720)
	var sector := 24
	v.setup(world.w, world.h, 32, sector, null, Routes.tile_biome)
	v.buildings = world.layout.buildings.values()
	for sy in range((center.y - 70) / sector, (center.y + 70) / sector + 1):
		for sx in range((center.x - 70) / sector, (center.x + 70) / sector + 1):
			var data := PackedByteArray()
			for y in sector:
				var at: int = (sy * sector + y) * world.w + sx * sector
				data.append_array(world.terr.slice(at, at + sector))
			v.set_sector(sx, sy, data)
	check(v._photos.size() == 61 and v._shop_photos.size() == 5, "61 photos, dont 5 boutiques")
	check(v._photos.all(func(p): return ResourceLoader.exists(p["tex"])), "toutes les images existent")
	check(v._photo_cells.keys().all(func(c): return world.terr[c.y * world.w + c.x] == RpgWorld.T_WALL), "les cases cachees sont toujours des murs pour le serveur")
	check(world.layout.buildings.values().filter(func(b): return b.town == "ville_1").all(func(b): return v._shop_photos.has(b.rect.position)), "chaque boutique a sa photo")
	# chaque obstacle recouvert est bien sous une photo, et il ne reste plus de barriere dans la ville
	var bare := 0
	for c: Vector2i in v._photo_cells:
		var p := (Vector2(c) + Vector2(0.5, 0.5)) * 32.0
		if not v._photos.any(func(ph): return (ph["body"] as Rect2).grow(16).has_point(p)):
			bare += 1
	check(bare == 0, "aucun obstacle invisible (%d)" % bare)
	var left := 0
	for y in range(-57, 58):
		for x in range(-57, 58):
			var c := center + Vector2i(x, y)
			if Vector2(x, y).length() < 57 and world.terr[c.y * world.w + c.x] == RpgWorld.T_WALL and not v._photo_cells.has(c) \
					and not world.layout.buildings.values().any(func(b): return b.rect.has_point(c)):
				left += 1
	check(left == 0, "plus aucune barriere dans la ville (%d)" % left)
	# dessin : partout dans la ville, derriere une maison, dans une boutique
	var house: Dictionary = v._photos.filter(func(p): return str(p["tex"]).ends_with("logis_1.webp"))[0]
	var behind := Vector2(house["body"].get_center().x, house["depth"] - 90.0)
	var front := Vector2(house["body"].get_center().x, house["depth"] + 120.0)
	await _stand(v, behind)
	check(is_equal_approx(house["alpha"], 0.4), "derriere une maison : elle devient transparente")
	await _stand(v, front)
	check(is_equal_approx(house["alpha"], 1.0), "devant : elle est pleine")
	var shop: Dictionary = world.layout.buildings["marchand_armes"]
	await _stand(v, (Vector2(shop.rect.get_center()) + Vector2(0.5, 0.5)) * 32.0)
	check(v._building_open(shop), "dans la boutique : l'interieur s'affiche")
	for a in 8:
		v.zoom = 0.5 if a % 2 == 0 else 2.0
		await _stand(v, (Vector2(center) + Vector2.from_angle(a * TAU / 8.0) * 35.0) * 32.0, 3)
	print("TESTS BATIMENTS: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)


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
