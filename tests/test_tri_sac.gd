extends SceneTree
## Trier son sac avec des blocs : godot --headless --path . -s res://tests/test_tri_sac.gd

var fails := 0
var w: RpgWorld
var h: RpgWorld.Ent


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func B(t: String, p := {}) -> Dictionary:
	return BlockDefs.make(t, p)


func play(blocks: Array, seconds := 1.0) -> void:
	w.chars["h"]["programmes"] = {"principal": BlockDefs.sanitize([BlockDefs.make_stack([B("start")] + blocks, 0, 0)])}
	w.vm.set_running("h", true)
	for i in int(seconds / RpgWorld.DT):
		w.step()


func remplir(items: Array) -> void:
	for sac in [w.chars["h"]["inv"], w.pet_bag("h")]:
		for i in sac.size():
			sac[i] = null
	for it in items:
		w._add_item("h", {"id": it[0], "q": it[1], "plus": it[3] if it.size() > 3 else 0, "rar": it[2], "dur": 50.0})


func ids(sac: Array) -> Array:
	var out: Array = []
	for s in sac:
		if s != null and not RpgWorld.POCHE.has(str(s["id"])) and not str(s["id"]).begins_with("tablette_"):
			out.append("%s:%d" % [s["id"], int(s.get("rar", 0))])
	out.sort()
	return out


func _init() -> void:
	await process_frame
	w = RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	var c := RpgWorld.new_character("h", "a", "H", "#ff0000", {})
	c["niveau"] = 30
	w.join(c)
	h = w.pc("h")
	w._add_item("h", {"id": "sifflet_fouineur", "q": 1, "plus": 0, "rar": 0})
	w.command("h", {"k": "use", "i": w.find_item("h", "sifflet_fouineur")})
	check(w.ents.has(h.pet), "le fouineur est la")
	var sac := [["epee_1", 1, 0], ["epee_1", 1, 2], ["arc_1", 1, 0], ["arc_1", 1, 1], ["casque_lourde_1", 1, 0], ["bouclier_1", 1, 0], ["potion_vie_1", 5, 0], ["gelee", 3, 0]]

	print("menus")
	for k in ["fs", "fi", "qs"]:
		for ch in BlockDefs.CHOICES[k]:
			check(not Langue.lire(str(ch[1])).contains("bloc.") and str(ch[0]).length() <= 20, "%s %s : %s" % [k, ch[0], Langue.lire(str(ch[1]))])

	print("sortes et sceaux")
	var arc := {"id": "arc_1", "rar": 0, "q": 1}
	check(RpgWorld.tri_ok(arc, "arc") and not RpgWorld.tri_ok(arc, "pas_arc") and RpgWorld.tri_ok(arc, "pas_epee") and RpgWorld.tri_ok(arc, "arme"), "un arc")
	check(not RpgWorld.tri_ok({"id": "potion_vie_1"}, "pas_arc"), "une potion n'est pas « une arme sauf un arc »")
	check(not RpgWorld.tri_ok({"id": "bouclier_1"}, "armure") and RpgWorld.tri_ok({"id": "bouclier_1"}, "bouclier") and not RpgWorld.tri_ok({"id": "bouclier_1"}, "pas_lourde"), "un bouclier")
	check(RpgWorld.tri_ok({"id": "casque_lourde_1"}, "lourde") and RpgWorld.tri_ok({"id": "casque_lourde_1"}, "pas_legere"), "un casque lourd")
	for t in [["avec", [1, 2, 3, 4]], ["sans", [0]], ["star", [1]], ["moon", [2]], ["sun", [3, 4]], ["des_moon", [2, 3, 4]], ["sous_moon", [0, 1]], ["sous_sun", [0, 1, 2]], ["tout", [0, 1, 2, 3, 4]]]:
		check(range(5).filter(func(r: int) -> bool: return RpgWorld.tri_ok({"id": "arc_1", "rar": r}, "arme", t[0])) == t[1], "sceau %s" % t[0])
	check(not RpgWorld.tri_ok({"id": "arc_1", "rar": 0, "plus": 2}, "arme", "simple"), "un +2 n'est pas « sans + »")

	print("mettre les armes dans le familier")
	remplir(sac)
	play([B("g_pet_put_all", {"fs": "arme"})])
	check(ids(w.pet_bag("h")) == ["arc_1:0", "arc_1:1", "epee_1:0", "epee_1:2"], "les 4 armes : %s" % [ids(w.pet_bag("h"))])
	check(ids(c["inv"]) == ["bouclier_1:0", "casque_lourde_1:0", "gelee:0", "potion_vie_1:0"], "le reste n'a pas bouge")
	play([B("g_pet_take_all", {"fs": "arme", "qs": "avec"})])
	check(ids(w.pet_bag("h")) == ["arc_1:0", "epee_1:0"], "je reprends les Seal of")

	print("casser les armes sans Seal of")
	remplir(sac)
	play([B("g_break_tri", {"fs": "arme", "qs": "sans"})])
	check(ids(c["inv"]) == ["arc_1:1", "bouclier_1:0", "casque_lourde_1:0", "epee_1:2", "gelee:0", "potion_vie_1:0"], "il reste : %s" % [ids(c["inv"])])
	remplir(sac)
	play([B("g_break_tri", {"fs": "pas_arc", "qs": "tout"})])
	check(ids(c["inv"]) == ["arc_1:0", "arc_1:1", "bouclier_1:0", "casque_lourde_1:0", "gelee:0", "potion_vie_1:0"], "casser tout sauf les arcs : %s" % [ids(c["inv"])])
	remplir(sac)
	play([B("g_break_tri", {"fs": "tout", "qs": "sans"})])
	check(ids(c["inv"]) == ["arc_1:1", "epee_1:2", "potion_vie_1:0"], "casser tout : les potions restent")

	print("compter, vendre")
	remplir(sac)
	var dire := {"t": "g_count_tri", "fs": "arme", "qs": "sans"}
	play([B("set_var", {"v": "nb", "n": dire})])
	check(int(w.vm.ctxs["h"].vars.get("nb", -1)) == 2, "2 armes sans Seal of")
	play([B("g_sell_tri", {"fs": "arme", "qs": "sans"})])
	check(ids(c["inv"]).size() == 8, "loin d'un marchand : rien n'est vendu")
	var n: RpgWorld.Ent = null
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "npc" and RpgData.npc(o.type).has("vend") and w.in_town(o.pos):
			n = o
			break
	h.pos = n.pos + Vector2(0, 40)
	w._regrid(h)
	var gold := int(c["or"])
	play([B("g_sell_tri", {"fs": "arme", "qs": "sans"})], 0.3)
	check(ids(c["inv"]) == ["arc_1:1", "bouclier_1:0", "casque_lourde_1:0", "epee_1:2", "gelee:0", "potion_vie_1:0"] and int(c["or"]) > gold, "les 2 armes sans Seal of sont vendues")

	print("ramasser")
	var sol := func() -> Array:
		var out: Array = []
		for o: RpgWorld.Ent in w.near_ents(h.pos, 1):
			if o.kind == "drop":
				out.append("%s:%d" % [o.type, int(o.item.get("rar", 0))])
		out.sort()
		return out
	var poser := func() -> void:
		for o: RpgWorld.Ent in w.ents.values():
			if o.kind == "drop":
				w._remove(o)
		for it in [["arc_1", 0], ["epee_1", 0], ["epee_1", 3], ["potion_vie_1", 0]]:
			w._drop(h.pos, {"id": it[0], "q": 1, "plus": 0, "rar": it[1], "dur": 50.0}, "")
		w._drop(h.pos, {"id": "or", "q": 7}, "")
	remplir([])
	poser.call()
	play([B("g_pet_tri", {"fi": "arc"})], 12.0)
	check(sol.call() == ["epee_1:0", "epee_1:3", "potion_vie_1:0"], "le familier ne prend que l'arc et l'or : %s" % [sol.call()])
	remplir([])
	poser.call()
	play([B("g_pet_tri", {"fi": "arc"}), B("g_pet_tri_add", {"fi": "equipement", "qs": "avec"})], 12.0)
	check(sol.call() == ["epee_1:0", "potion_vie_1:0"], "et aussi les Seal of : %s" % [sol.call()])
	w.vm.set_running("h", false)
	for i in int(12.0 / RpgWorld.DT):
		w.step()
	check(sol.call() == [], "programme arrete : il ramasse tout")
	poser.call()
	play([B("g_pet_tri_add", {"fi": "arc"})], 12.0)
	check(sol.call() == [], "« ramasse aussi » tout seul : il ramasse toujours tout")
	w.command("h", {"k": "use", "i": w.find_item("h", "sifflet_fouineur")})
	remplir([])
	w._remove(w.ents[h.pet])
	poser.call()
	play([B("g_pickup", {"fi": "arme", "qs": "avec"}), B("g_pickup", {"fi": "arc"}), B("g_pickup", {"fi": "arc"})], 8.0)
	check(ids(c["inv"]) == ["arc_1:0", "epee_1:3"], "je ramasse l'arme Seal of, puis l'arc : %s" % [ids(c["inv"])])

	print("ancien programme")
	var vieux := [{"t": "stack", "id": 1, "x": 0, "y": 0, "c": [{"id": 2, "t": "start", "p": {}}, {"id": 3, "t": "g_pickup", "p": {"fi": "or"}}]}]
	check(BlockDefs.sanitize(vieux)[0]["c"][1]["p"] == {"fi": "or", "qs": "tout"}, "« ramasser : l'or » reste pareil")
	print("TOUT EST BON" if fails == 0 else "%d ECHEC(S)" % fails)
	quit(1 if fails > 0 else 0)
