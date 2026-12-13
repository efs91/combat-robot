extends SceneTree
## Tests du mode Jeu de role : godot --headless --path . -s res://tests/test_rpg.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	_test_world()
	_test_manual()
	_test_program()
	_test_save()
	_test_shop_quest()
	print("TESTS RPG: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)


func new_world() -> RpgWorld:
	var w := RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	return w


func run(w: RpgWorld, seconds: float) -> void:
	for i in int(seconds / RpgWorld.DT):
		w.step()


func B(t: String, p := {}) -> Dictionary:
	return BlockDefs.make(t, p)


func _test_world() -> void:
	print("Monde")
	var w := new_world()
	var mobs := 0
	for e in w.ents.values():
		if e.kind == "mob":
			mobs += 1
	check(mobs >= 60, "monstres places (%d)" % mobs)
	check(w.npc_ids.size() == RpgData.section("pnj").size(), "PNJ places")
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var id := w.join(c)
	var e: RpgWorld.Ent = w.ents[id]
	check(w.in_town(e.pos), "apparition en ville")
	var t0 := Time.get_ticks_msec()
	run(w, 10.0)
	check(Time.get_ticks_msec() - t0 < 3000, "10 s de jeu en %d ms" % (Time.get_ticks_msec() - t0))


func _test_manual() -> void:
	print("Combat a la souris")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	check(w.command("p1", {"k": "equip", "i": 0}) == "", "equiper l'epee")
	check(c["eq"].has("arme"), "epee equipee")
	# le gloubi le plus proche
	var best: RpgWorld.Ent = null
	for o in w.ents.values():
		if o.kind == "mob" and o.type == "gloubi" and (best == null or o.pos.distance_to(e.pos) < best.pos.distance_to(e.pos)):
			best = o
	check(w.command("p1", {"k": "attack", "t": best.id}) == "", "ordre d'attaque")
	run(w, 40.0)
	check(best.dead or not w.ents.has(best.id), "gloubi battu")
	check(int(c["xp"]) > 0 or int(c["niveau"]) > 1, "XP gagnee (%d)" % int(c["xp"]))
	var drops := 0
	for o in w.ents.values():
		if o.kind == "drop":
			drops += 1
	check(drops > 0, "butin au sol (%d)" % drops)


func _test_program() -> void:
	print("Programme de chasse automatique")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	_equip_first(w, c)
	var loop := B("forever")
	var iff := B("if", {"cond": {"t": "not", "a": {"t": "g_has_target"}}})
	iff["c"] = [B("g_target_type", {"mo": "gloubi"})]
	loop["c"] = [iff, B("g_attack"), B("g_pickup", {"fi": "tout"}), B("g_pickup", {"fi": "tout"})]
	var pot := B("g_use", {"ob": "potion_vie_1"})
	var stat := B("g_stat", {"n": "3", "ca": "str"})
	c["programmes"] = {"principal": [
		BlockDefs.make_stack([B("start"), B("g_go_xy", {"x": "3080", "y": str(192 * 32 - 3700)}), loop], 0, 0),
		BlockDefs.make_stack([B("ev_hp_low", {"n": "40"}), pot], 0, 300),
		BlockDefs.make_stack([B("ev_level"), stat], 0, 400)]}
	c["quetes"] = {"q_premier_programme": {"etat": "en_cours", "n": 0}}
	w.join(c)
	check(w.vm.is_running("p1"), "programme lance")
	run(w, 300.0)
	print("   niveau %d, xp %d, or %d, monstres %d, morts %d, STR %d" % [int(c["niveau"]), int(c["xp"]), int(c["or"]),
		int(c["stats"]["monstres"]), int(c["stats"]["morts"]), int(c["str"])])
	check(int(c["stats"]["monstres"]) >= 5, "le programme bat des monstres tout seul")
	check(int(c["niveau"]) >= 2, "il gagne des niveaux")
	check(int(c["str"]) > 10, "points repartis par l'evenement niveau")
	check(int(c["quetes"]["q_premier_programme"]["n"]) >= 5, "quete de programmation validee")
	# boucle infinie vide : le monde continue
	c["programmes"] = {"principal": [BlockDefs.make_stack([B("start"), B("forever")], 0, 0)]}
	w.vm.load_program("p1")
	var t0 := w.time
	run(w, 2.0)
	check(w.time > t0, "boucle infinie : pas de blocage")
	# deconnexion : plus de programme
	w.leave("p1")
	check(not w.vm.is_running("p1"), "deconnexion : programme arrete")


func _equip_first(w: RpgWorld, c: Dictionary) -> void:
	c["eq"]["arme"] = c["inv"][0]
	c["inv"][0] = null


func _test_save() -> void:
	print("Sauvegarde")
	var dir := "user://test_rpg_%d" % Time.get_ticks_msec()
	var w := new_world()
	w.store = RpgStore.new(dir)
	var c := RpgWorld.new_character(w.store.new_id(), "compteA", "Bidule", "#ff0000", {})
	w.store.add_char(c)
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	e.pos += Vector2(64, 0)
	c["or"] = 777
	w.leave(str(c["id"]))
	var store2 := RpgStore.new(dir)
	var list := store2.chars_of("compteA")
	check(list.size() == 1, "personnage retrouve")
	var c2: Dictionary = list[0]
	check(int(c2["or"]) == 777, "or conserve")
	check(absf(float(c2["pos"][0]) - e.pos.x) < 1.0, "position conservee")
	var w2 := new_world()
	var e2: RpgWorld.Ent = w2.ents[w2.join(c2)]
	check(e2.pos.distance_to(e.pos) < 1.0, "retour au meme endroit")


func _test_shop_quest() -> void:
	print("Marchands et quetes")
	var w := new_world()
	var c := RpgWorld.new_character("p1", "a", "Bidule", "#ff0000", {})
	var e: RpgWorld.Ent = w.ents[w.join(c)]
	check(w.command("p1", {"k": "buy", "it": "potion_vie_1", "n": 2}) != "", "loin du marchand : refuse")
	var npc: RpgWorld.Ent = w.ents[w.npc_ids["marchand_potions"]]
	e.pos = npc.pos + Vector2(30, 0)
	w._regrid(e)
	var gold := int(c["or"])
	check(w.command("p1", {"k": "buy", "it": "potion_vie_1", "n": 2}) == "", "achat")
	check(int(c["or"]) == gold - 12 and w.count_item("p1", "potion_vie_1") == 7, "or paye, potions recues")
	var i := w.find_item("p1", "potion_vie_1")
	check(w.command("p1", {"k": "sell", "i": i, "n": 1}) == "", "vente")
	check(w.command("p1", {"k": "sell", "i": 99, "n": 1}) != "", "vendre une case vide : refuse")
	var qm: RpgWorld.Ent = w.ents[w.npc_ids["maitre_quetes"]]
	e.pos = qm.pos + Vector2(30, 0)
	w._regrid(e)
	check(w.command("p1", {"k": "quest_accept", "q": "q_bienvenue"}) == "", "quete acceptee")
	w.command("p1", {"k": "talk", "npc": "marchand_potions"})
	run(w, 8.0)
	check(w.quest_done("p1", "q_bienvenue"), "objectif parler rempli")
	e.pos = qm.pos + Vector2(30, 0)
	w._regrid(e)
	var xp := int(c["xp"])
	check(w.command("p1", {"k": "quest_done", "q": "q_bienvenue"}) == "", "quete rendue")
	check(int(c["xp"]) > xp or int(c["niveau"]) > 1, "recompense recue")
	check(w.command("p1", {"k": "quest_done", "q": "q_bienvenue"}) != "", "pas deux fois la recompense")
