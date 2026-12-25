extends SceneTree
## Sac du familier, blocs du familier, mauvais statuts et fleches : godot --headless --path . -s res://tests/test_familier.gd

var fails := 0
var w: RpgWorld
var h: RpgWorld.Ent


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func B(t: String, p := {}) -> Dictionary:
	return BlockDefs.make(t, p)


func attendre(secondes: float) -> void:
	for t in int(secondes / RpgWorld.DT):
		w.step()


func total(id: String) -> int:
	return w.count_item("h", id) + RpgWorld.count_in(w.pet_bag("h"), id)


func play(blocks: Array, seconds := 2.0) -> void:
	w.chars["h"]["programmes"] = {"principal": BlockDefs.sanitize([BlockDefs.make_stack([B("start")] + blocks, 0, 0)])}
	w.vm.load_program("h")
	w.vm.set_running("h", true)
	for i in int(seconds / RpgWorld.DT):
		w.step()


func _init() -> void:
	await process_frame
	w = RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	var c := RpgWorld.new_character("h", "a", "H", "#ff0000", {})
	c["niveau"] = 30
	w.join(c)
	h = w.pc("h")
	for it in [["sifflet_fouineur", 1], ["potion_vie_1", 25], ["pilule_1", 6], ["arc_1", 1]]:
		w._add_item("h", {"id": it[0], "q": it[1], "plus": 0, "rar": 0, "dur": 50.0})
	var inv: Array = c["inv"]
	check(w.command("h", {"k": "pet_put", "i": 0}) != "", "pas de familier : refuse")
	w.command("h", {"k": "use", "i": w.find_item("h", "sifflet_fouineur")})
	check(w.ents.has(h.pet), "le fouineur est la")
	check(w.view("h")["c"]["fam"]["sac"].size() == 30, "la vue montre 30 cases")

	print("sac")
	var pv := total("potion_vie_1")
	var i := w.find_item("h", "potion_vie_1")
	check(w.command("h", {"k": "pet_put", "i": i, "to": 7, "n": 10}) == "" and int(w.pet_bag("h")[7]["q"]) == 10, "10 potions dans la case 7")
	check(total("potion_vie_1") == pv, "aucune potion perdue ni doublee")
	var bow := w.find_item("h", "arc_1")
	check(w.command("h", {"k": "pet_put", "i": bow, "to": 7}) == "" and str(w.pet_bag("h")[7]["id"]) == "arc_1" and str(inv[bow]["id"]) == "potion_vie_1", "case prise : les deux s'echangent")
	check(w.command("h", {"k": "pet_move", "a": 7, "b": 0}) == "" and w.pet_bag("h")[7] == null and str(w.pet_bag("h")[0]["id"]) == "arc_1", "deplacer dans son sac")
	check(w.command("h", {"k": "pet_put", "i": bow}) == "" and w.command("h", {"k": "pet_split", "i": 1, "n": 4}) == "" and int(w.pet_bag("h")[2]["q"]) == 4, "separer une pile")
	check(w.command("h", {"k": "pet_move", "a": 2, "b": 1}) == "" and int(w.pet_bag("h")[1]["q"]) == 10 and w.pet_bag("h")[2] == null, "regrouper deux piles")
	check(w.command("h", {"k": "pet_take", "i": 1}) == "" and w.command("h", {"k": "pet_take", "i": 0}) == "" and total("potion_vie_1") == w.count_item("h", "potion_vie_1") and w.count_item("h", "potion_vie_1") == pv, "tout reprendre")
	var uids := {}
	for s in inv + w.pet_bag("h"):
		if s != null:
			uids[int(s["uid"])] = int(uids.get(int(s["uid"]), 0)) + 1
	check(uids.values().all(func(n: int) -> bool: return n == 1), "un numero par objet")
	for k in 30:
		w.pet_bag("h")[k] = {"id": "epee_1", "q": 1, "uid": 9000 + k, "plus": 0, "rar": 0, "dur": 10.0}
	check(w.command("h", {"k": "pet_put", "i": bow if inv[bow] != null else w.find_item("h", "arc_1")}) != "" and total("arc_1") == 1, "plein : refuse, rien de perdu")
	(w.pet_bag("h") as Array).fill(null)

	print("pas de familier dans son sac")
	var sif := w.find_item("h", "sifflet_fouineur")
	check(w.command("h", {"k": "pet_put", "i": sif}) != "" and w.command("h", {"k": "pet_put", "i": sif, "to": 3}) != "" and w.find_item("h", "sifflet_fouineur") == sif, "le ranger : refuse")
	w.pet_bag("h")[0] = {"id": "epee_1", "q": 1, "uid": 9100, "plus": 0, "rar": 0, "dur": 10.0}
	check(w.command("h", {"k": "pet_take", "i": 0, "to": sif}) != "" and w.find_item("h", "sifflet_fouineur") == sif and str(w.pet_bag("h")[0]["id"]) == "epee_1", "l'echanger avec un objet de son sac : refuse")
	c["fam_garde"] = true
	var tombe := w._new_ent("drop", "sifflet_luciole", h.pos)
	tombe.item = {"id": "sifflet_luciole", "q": 1, "plus": 0, "rar": 0}
	check(w._pickup(h, tombe, true) == "" and w.count_item("h", "sifflet_luciole") == 1 and RpgWorld.count_in(w.pet_bag("h"), "sifflet_luciole") == 0, "il en ramasse un : il va dans mon sac")
	c["fam_garde"] = false
	w.pet_bag("h")[1] = inv[sif]
	inv[sif] = null
	w._pet_free("h")
	check(w.count_item("h", "sifflet_fouineur") == 1 and w.pet_bag("h")[1] == null and w.pet_bag("h")[0] != null, "un sifflet deja coince dans son sac revient dans le mien")
	inv[w.find_item("h", "sifflet_luciole")] = null
	(w.pet_bag("h") as Array).fill(null)

	print("butin")
	for garde in [true, false]:
		w.command("h", {"k": "pet_garde", "on": garde})
		var avant := [RpgWorld.count_in(w.pet_bag("h"), "gelee"), w.count_item("h", "gelee"), int(c["or"])]
		w._drop(h.pos + Vector2(60, 0), {"id": "gelee", "q": 3, "plus": 0, "rar": 0}, "")
		w._drop(h.pos + Vector2(50, 10), {"id": "or", "q": 12}, "")
		for t in int(8.0 / RpgWorld.DT):
			w.step()
		check(RpgWorld.count_in(w.pet_bag("h"), "gelee") - int(avant[0]) == (3 if garde else 0) and w.count_item("h", "gelee") - int(avant[1]) == (0 if garde else 3), "le butin va dans %s sac" % ("son" if garde else "mon"))
		check(int(c["or"]) == int(avant[2]) + 12, "l'or va toujours dans ma bourse")

	print("sacs pleins")
	var a_moi := inv.duplicate(true)
	var a_lui := w.pet_bag("h").duplicate(true)
	w.command("h", {"k": "pet_garde", "on": true})
	for k in 30:
		w.pet_bag("h")[k] = {"id": "epee_1", "q": 1, "uid": 9200 + k, "plus": 0, "rar": 0, "dur": 10.0}
	w.pet_bag("h")[0] = {"id": "gelee", "q": RpgData.stack_max("gelee") - 1, "uid": 9300, "plus": 0, "rar": 0}
	var moi := w.count_item("h", "gelee")
	w._drop(h.pos + Vector2(60, 0), {"id": "gelee", "q": 3, "plus": 0, "rar": 0}, "")
	w._drop(h.pos + Vector2(50, 10), {"id": "arc_2", "q": 1, "plus": 2, "rar": 1}, "")
	attendre(8.0)
	check(int(w.pet_bag("h")[0]["q"]) == RpgData.stack_max("gelee") and w.count_item("h", "gelee") == moi + 2, "son sac se remplit, le reste va dans le mien")
	check(w.count_item("h", "arc_2") == 1 and int(inv[w.find_item("h", "arc_2")]["plus"]) == 2, "son sac plein : l'arme va dans le mien")
	for k in inv.size():
		inv[k] = {"id": "epee_1", "q": 1, "uid": 9400 + k, "plus": 0, "rar": 0, "dur": 10.0}
	var or_avant := int(c["or"])
	w._drop(h.pos + Vector2(30, 0), {"id": "arc_2", "q": 1, "plus": 0, "rar": 0}, "")
	attendre(2.0)
	for k in 4:
		w._drop(h.pos + Vector2(60, 20), {"id": "or", "q": 5}, "")
	attendre(6.0)
	check(int(c["or"]) == or_avant + 20, "les deux pleins : il ramasse encore l'or, sans attendre")
	var au_sol := w.ents.values().filter(func(x: RpgWorld.Ent) -> bool: return x.kind == "drop" and x.type == "arc_2" or x.kind == "drop" and str(x.item.get("id", "")) == "arc_2")
	check(au_sol.size() == 1 and w.count_item("h", "arc_2") == 0, "les deux pleins : l'objet reste par terre")
	check(w.logs["h"].filter(func(m: Array) -> bool: return Langue.lire(str(m)).contains("les deux sacs sont pleins")).size() == 1, "il le dit une seule fois")
	inv[3] = null
	attendre(5.0)
	check(w.count_item("h", "arc_2") == 1, "une place se libere : il le ramasse")
	for k in inv.size():
		inv[k] = a_moi[k]
	for k in 30:
		w.pet_bag("h")[k] = a_lui[k]

	print("programme")
	play([B("g_pet_garde", {"ds": "sien"}), B("g_pet_take_all", {"fs": "butin"}), B("g_pet_put", {"n": "7", "ob": "potion_vie_1"}), B("g_pet_put_all", {"fs": "equipement"})])
	check(bool(c["fam_garde"]), "bloc : le butin dans son sac")
	check(w.count_item("h", "gelee") == 6, "bloc : reprendre le butin")
	check(RpgWorld.count_in(w.pet_bag("h"), "potion_vie_1") == 7, "bloc : donner 7 potions")
	check(RpgWorld.count_in(w.pet_bag("h"), "arc_1") == 1, "bloc : donner les equipements")
	play([B("g_pet_take", {"n": "3", "ob": "potion_vie_1"}), B("g_pet_home")])
	check(RpgWorld.count_in(w.pet_bag("h"), "potion_vie_1") == 4 and not w.ents.has(h.pet), "bloc : reprendre 3 potions, puis le renvoyer")
	play([B("g_pet_call", {"fa": "fouineur"})])
	check(w.ents.has(h.pet) and RpgWorld.count_in(w.pet_bag("h"), "potion_vie_1") == 4, "bloc : l'appeler, son sac est intact")

	print("mauvais statut")
	for k in RpgWorld.BAD_STATES:
		h.buffs.clear()
		check(not RpgWorld.bad_state(h, "tous"), "rien")
		h.buffs[k] = [-0.3 if k == "vitesse" else 1.0, w.time + 60.0, 0, "feu", 5]
		check(RpgWorld.bad_state(h, "tous") and RpgWorld.bad_state(h, k), k)
	h.buffs = {"vitesse": [0.3, w.time + 60.0]}
	check(not RpgWorld.bad_state(h, "tous"), "un bonus de vitesse n'est pas un mauvais statut")
	h.buffs = {"poison": [1.0, w.time + 60.0, 0, "poison", 5]}
	var pil := w.count_item("h", "pilule_1")
	var si := B("if", {"cond": {"t": "g_bad_state", "ms": "tous"}})
	si["c"] = [B("g_use", {"ob": "pilule_1"})]
	var loop := B("forever")
	loop["c"] = [si]
	play([loop], 3.0)
	check(not h.buffs.has("poison") and w.count_item("h", "pilule_1") == pil - 1, "programme : une seule pilule prise, poison soigne")

	print("fleche")
	for arme in ["arc", "epee"]:
		var m: RpgWorld.Ent = null
		for e: RpgWorld.Ent in w.ents.values():
			if e.kind == "mob" and not e.dead:
				m = e
				break
		m.hp = 1e6
		h.st["arme"] = arme
		var n0 := w.fx.size()
		w._hit(h, m, 5.0, 0.0)
		check(w.fx.size() > n0 and bool(w.fx.back().get("arc", false)) == (arme == "arc"), arme)

	print("ECHECS : %d" % fails if fails else "TOUT EST BON")
	quit(1 if fails else 0)
