extends SceneTree
## Repaire des voleurs, sur la grande carte : godot --headless --path . -s res://tests/test_repaire.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	await process_frame
	var w = load("res://scripts/rpg/monde_routes.gd").new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("p", "a", "P", "#ff0000", {}))
	var e: RpgWorld.Ent = w.pc("p")
	var c: Dictionary = w.chars["p"]
	var pnj: Dictionary = w.layout.pnj
	# le repaire : loin de toutes les villes, accessible à pied
	var rec: RpgWorld.Ent = w.ents[w.npc_ids["receleur"]]
	var cell: Vector2i = w.tile_of(rec.pos)
	var near := INF
	for id in w.layout.villes:
		near = minf(near, Vector2(cell).distance_to(Vector2(w.layout.villes[id].x, w.layout.villes[id].y)))
	check(near > 1200.0 and w.passable(cell), "repaire a %d cases de la ville la plus proche" % int(near))
	check(w.navigation.get_point_path(cell / 4, Vector2i(75, 895)).size() > 0, "on peut aussi en repartir a pied")
	# un passeur dans chaque ville, et on peut lui acheter le parchemin
	c["or"] = 10000
	for i in range(1, 8):
		var pid := "passeur_%d" % i
		var p: RpgWorld.Ent = w.ents[w.npc_ids[pid]]
		e.pos = p.pos + Vector2(0, 20)
		w._regrid(e)
		var seller: RpgWorld.Ent = w.near_npc(e, "vend")
		check(w.town_at(p.pos) == str(pnj[pid].ville) and w.passable(w.tile_of(p.pos)) and seller != null and seller.type == pid, "passeur dans " + str(pnj[pid].ville))
	check(w.command("p", {"k": "buy", "it": "parchemin_repaire", "n": 3}) == "", "achat du parchemin")
	var i := w.find_item("p", "parchemin_repaire") as int
	check(i >= 0 and w.count_in(c["inv"], "parchemin_repaire") == 3, "trois parchemins dans le sac")
	var use := {"k": "use", "i": i}
	check(w.command("p", use).contains("voleurs") and e.depart == 0.0, "refuse si je ne suis pas voleur")
	c["metier"] = "voleur"
	c["tenue"] = true
	# dehors, avec un transport chargé
	var far: Vector2 = w._center(Vector2i(362, 802) + Vector2i(80, 0))
	e.pos = w._center(w._nearest_free(w.tile_of(far), true))
	w._regrid(e)
	c["transport"] = {"type": "transport_1", "vie": -1.0, "cargo": {}}
	w._spawn_cart(e)
	var g := ""
	for id in RpgData.section("objets"):
		if w.is_goods(id):
			g = id
			break
	c["transport"]["cargo"] = {g: 5}
	check(w.command("p", use) == "" and e.depart > w.time and w.count_in(c["inv"], "parchemin_repaire") == 3, "lance, pas encore depense")
	check(not w.can_load(e), "plus de caisses pendant l'attente")
	check(float(w.view("p", 0).c.repaire) > 290.0 if w.has_method("view") else true, "le temps restant est envoye au jeu")
	check(w.command("p", use) == "" and e.depart == 0.0, "l'utiliser encore l'annule")
	w.command("p", use)
	var from := e.pos
	for k in 20: w.step()
	check(e.pos.distance_to(from) < 200.0 and e.depart > 0.0, "il ne part pas tout de suite")
	# mi-temps : des bandits
	e.depart = w.time + 149.0
	w.step()
	var n := 0
	for m: RpgWorld.Ent in w.ents.values():
		if m.bandit_of == e.cart and m.bandit_of != 0: n += 1
	check(n > 0, "des bandits arrivent a mi-temps (%d)" % n)
	e.depart = w.time + 0.05
	w.step()
	w.step()
	check(w.near_npc(e, "receleur") != null, "arrive a cote du receleur")
	check((w.ents[e.cart] as RpgWorld.Ent).pos.distance_to(e.pos) < 100.0 and w.cargo_count("p") == 5, "le transport et ses caisses suivent")
	check(w.count_in(c["inv"], "parchemin_repaire") == 2, "un parchemin de moins")
	var gold := int(c["or"])
	w._goods_sell(e, "")
	check(w.cargo_count("p") == 0 and int(c["or"]) > gold, "butin vendu au receleur")
	check(w.command("p", {"k": "buy", "it": "parchemin_retour", "n": 1}) == "", "le receleur vend de quoi repartir")
	# en ville avec du butin, et K.O.
	c["transport"]["cargo"] = {g: 5}
	e.pos = w._town_spawn("ville_1")
	w._regrid(e)
	(w.ents[e.cart] as RpgWorld.Ent).pos = e.pos
	check(Langue.lire(w.command("p", use)).contains("ville") and e.depart == 0.0, "charge, refuse en ville")
	c["transport"]["cargo"] = {}
	check(w.command("p", use) == "" and e.depart > 0.0, "les mains vides, accepte en ville")
	w._die(e, null)
	check(e.depart == 0.0, "un K.O. l'annule")
	print("TESTS REPAIRE: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)
