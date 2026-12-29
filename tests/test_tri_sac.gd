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


## Tablettes et elements separes, niveau, « cet objet », equiper.
func _precis(c: Dictionary) -> void:
	print("alchimie separee")
	var alch := ["tablette_str", "elem_feu", "elixir_arme_4", "poudre_chance"]
	for t in [["tablettes", 0], ["elements", 1], ["elixirs", 2], ["poudre", 3]]:
		check(alch.filter(func(id: String) -> bool: return RpgWorld.tri_ok({"id": id}, t[0])) == [alch[t[1]]], str(t[0]))
	check(alch.all(func(id: String) -> bool: return RpgWorld.tri_ok({"id": id}, "alchimie")), "toute l'alchimie")
	check(RpgWorld.tri_ok({"id": "potion_vie_1"}, "pot_vie") and not RpgWorld.tri_ok({"id": "potion_vie_1"}, "pot_mana") and RpgWorld.tri_ok({"id": "pilule_1"}, "pilules"), "potions et pilules")
	check(RpgWorld.tri_ok({"id": "casque_lourde_1"}, "s_casque") and RpgWorld.tri_ok({"id": "anneau_1"}, "s_anneau") and not RpgWorld.tri_ok({"id": "anneau_1"}, "s_collier"), "par emplacement")
	h.pos = Vector2(100, 100)
	w.command("h", {"k": "use", "i": w._add_item("h", {"id": "sifflet_fouineur", "q": 1, "plus": 0, "rar": 0}) * 0 + w.find_item("h", "sifflet_fouineur")})
	check(w.ents.has(h.pet), "le fouineur est revenu")
	remplir([])
	for it in [["tablette_str", 3], ["elem_feu", 40]]:
		w._add_item("h", {"id": it[0], "q": it[1], "plus": 0, "rar": 0})
	play([B("g_pet_put_all", {"fs": "tablettes"})])
	check(w.count_item("h", "tablette_str") == 0 and w.count_item("h", "elem_feu") == 40, "les tablettes au familier, les elements restent")

	print("niveaux")
	var niv := func(n: String, mien := 30) -> Array:
		return ["arc_1", "arc_3", "arc_4", "arc_5"].filter(func(id: String) -> bool: return RpgWorld.tri_ok({"id": id}, "arc", "tout", n, mien))
	check(niv.call("n31") == ["arc_4"] and niv.call("max21") == ["arc_1", "arc_3"] and niv.call("min31") == ["arc_4", "arc_5"], "niveau 31, 21 ou moins, 31 ou plus")
	check(niv.call("porte") == ["arc_1", "arc_3"] and niv.call("porte", 31) == ["arc_1", "arc_3", "arc_4"], "que je peux porter")
	check(not RpgWorld.tri_ok({"id": "gelee"}, "tout", "tout", "max21") and RpgWorld.tri_ok({"id": "elixir_arme_4"}, "elixirs", "tout", "n31"), "la gelee n'a pas de niveau ; l'elixir de degre 4 est de niveau 31")

	print("j'ai un arc niveau 31 Seal of Sun : je l'equipe")
	c["niveau"] = 35
	c["eq"].clear()
	var si := func(cond: Dictionary, dedans: Array) -> Dictionary:
		var b := B("if", {"cond": cond})
		b["c"] = dedans
		return b
	var arc31 := {"t": "g_has_tri", "fs": "arc", "qs": "sun", "nv": "n31"}
	remplir([["arc_4", 1, 0], ["arc_3", 1, 3], ["epee_4", 1, 3]])
	play([si.call(arc31, [B("g_it_equip")])])
	check(c["eq"].is_empty(), "pas le bon arc : rien")
	remplir([["arc_4", 1, 0], ["arc_3", 1, 3], ["arc_4", 1, 3], ["epee_4", 1, 3]])
	play([si.call(arc31, [B("g_it_equip")])])
	check(str(c["eq"].get("arme", {}).get("id")) == "arc_4" and int(c["eq"]["arme"]["rar"]) == 3, "je porte l'arc niveau 31 Seal of Sun")
	play([si.call({"t": "g_wear_tri", "fs": "arc", "qs": "sun", "nv": "n31"}, [B("change_var", {"v": "a"})]), si.call({"t": "g_wear_tri", "fs": "epee"}, [B("change_var", {"v": "b"})])])
	check(w.vm.ctxs["h"].vars.has("a") and not w.vm.ctxs["h"].vars.has("b"), "« je porte » : l'arc, pas une epee")

	print("pour chaque objet")
	var chaque := func(p: Dictionary, dedans: Array) -> Dictionary:
		var b := B("g_each", p)
		b["c"] = dedans
		return b
	remplir([["arc_1", 1, 0, 3], ["arc_1", 1, 0], ["epee_1", 1, 0, 5], ["casque_lourde_1", 1, 0], ["potion_vie_1", 5, 0]])
	play([chaque.call({"fs": "equipement"}, [B("change_var", {"v": "nb", "n": "1"}), si.call({"t": "lt", "a": {"t": "g_it_plus"}, "b": "4"}, [B("g_it_break")])]), B("g_it_break")])
	check(ids(c["inv"]) == ["epee_1:0", "potion_vie_1:0"] and int(w.vm.ctxs["h"].vars["nb"]) == 4, "casser les equipements en dessous de +4 : %s" % [ids(c["inv"])])
	check(w.logs["h"].any(func(l: Array) -> bool: return str(l[1]).contains("je_n_ai_pas_cet_objet")), "apres la boucle, il n'y a plus de « cet objet »")
	remplir([["arc_1", 1, 0], ["epee_1", 1, 0]])
	c["inv"].filter(func(s: Variant) -> bool: return s != null)[0]["opt"] = {"str": 2}
	play([chaque.call({}, [si.call({"t": "gt", "a": {"t": "g_it_opt", "oi": "str"}, "b": "0"}, [B("set_var", {"v": "n", "n": {"t": "g_it_lvl"}}), B("g_it_pet")])])])
	check(ids(w.pet_bag("h")) == ["arc_1:0"] and int(w.vm.ctxs["h"].vars["n"]) == 1, "celui qui a de la Force va au familier")

	print("mieux que le mien")
	var mieux := func(id: String, rar := 0, plus := 0) -> bool: return w.mieux(h, {"id": id, "q": 1, "rar": rar, "plus": plus, "dur": 50.0})
	c["eq"] = {"arme": {"id": "arc_3", "q": 1, "rar": 0, "plus": 0, "dur": 50.0}}
	check(mieux.call("arc_4") and mieux.call("arc_3", 1) and mieux.call("arc_3", 0, 1), "plus haut, Seal of, ou +")
	check(not mieux.call("arc_3") and not mieux.call("arc_2") and not mieux.call("epee_4") and not mieux.call("arc_5") and not mieux.call("bouclier_1") and not mieux.call("potion_vie_1"), "pareil, plus faible, autre arme, trop haut, bouclier avec un arc, potion")
	check(mieux.call("casque_lourde_1"), "rien sur la tete : un casque est mieux")
	c["eq"] = {}
	remplir([["anneau_1", 1, 0], ["anneau_3", 1, 0], ["anneau_2", 1, 0], ["anneau_4", 1, 0], ["arc_1", 1, 0], ["arc_3", 1, 0], ["casque_lourde_2", 1, 0], ["casque_lourde_1", 1, 0]])
	var tours := B("forever")
	tours["c"] = [chaque.call({"nv": "porte"}, [si.call({"t": "g_it_better"}, [B("g_it_equip"), B("change_var", {"v": "nb", "n": "1"})])])]
	play([tours], 5.0)
	var porte: Array = c["eq"].values().map(func(s: Dictionary) -> String: return str(s["id"]))
	porte.sort()
	check(porte == ["anneau_3", "anneau_4", "arc_3", "casque_lourde_2"], "je m'equipe tout seul du meilleur : %s" % [porte])
	var fait := int(w.vm.ctxs["h"].vars["nb"])
	for i in int(3.0 / RpgWorld.DT):
		w.step()
	check(int(w.vm.ctxs["h"].vars["nb"]) == fait, "et je ne change plus sans arret (%d changements)" % fait)


func _bilan(c: Dictionary) -> void:
	print("bilan")
	play([B("g_run_zero")], 0.2)
	var or0 := int(c["or"])
	remplir([])
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "drop":
			w._remove(o)
	for it in [{"id": "or", "q": 50}, {"id": "arc_1", "q": 1, "plus": 0, "rar": 1, "dur": 50.0}, {"id": "gelee", "q": 3, "plus": 0, "rar": 0}]:
		w._drop(h.pos, it, "h")
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "drop":
			check(w._pickup(h, o) == "", "ramasse %s" % o.type)
	w._gold("h", -20, "achat")
	w._gold("h", -5, "guilde g1 or")
	w._gold("h", 5, "guilde g1 or")
	w.gain_xp(h, 1000, 100)
	var m: RpgWorld.Ent = null
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "mob" and not o.dead:
			m = o
			break
	var xp := w.bilan("h", "xp")
	m.dmg_by = {h.id: 10.0}
	c["maitrises"] = {"archerie": int(c["niveau"])}   # sans retard de maitrise
	w._die(m, h)
	var b := func(k: String) -> int: return int(w.bilan("h", k))
	check(b.call("or") == 50 and b.call("depense") == 20 and int(c["or"]) == or0 + 30, "50 or gagne, 20 depense, le coffre de guilde ne compte pas")
	check(b.call("objets") == 4 and b.call("sceaux") == 1 and b.call("ob:gelee") == 3, "4 objets, 1 Seal of, 3 gelees")
	check(xp == 1000.0 and b.call("xp") > 1000 and b.call("sp") >= 100, "XP et SP")
	check(b.call("monstres") == 1 and b.call("mo:" + m.type) == 1, "1 monstre battu, et je sais lequel")
	w.bilans["h"]["t0"] = w.time - 1800.0
	var rep := func(n: Dictionary) -> int: return int(w.vm._game_rep(w.vm.ctxs["h"], n))
	check(rep.call({"t": "g_run", "bi": "minutes"}) == 30 and rep.call({"t": "g_run_h", "bi": "or"}) == 100 and rep.call({"t": "g_run_mob", "mo": m.type}) == 1, "30 minutes, 100 or par heure")
	w.ecrire_bilan("h")
	for l in w.logs["h"].slice(-4):
		print("       ", Langue.lire(str(l[1])), "  |  ", Langue.lire(str(l[1]), "en"))
	w._die(h, null)
	check(b.call("ko") == 1, "1 fois K.O.")
	w.vm.load_program("h")
	check(b.call("xp") == 0 and b.call("minutes") == 0, "programme relance : nouveau bilan")


## Tous les nouveaux blocs ont leur texte, et la palette ne devient pas trop large.
func _largeur() -> void:
	print("palette")
	for cat in ["g_tri", "g_bilan", "g_familier", "g_sac"]:
		for e in BlockDefs.PALETTE[cat]:
			var n: Dictionary = BlockDefs.make_rep(e[0], e[1]) if BlockDefs.REPORTERS.has(e[0]) else B(e[0], e[1])
			var tx := BlockDefs.rep_text(n) if BlockDefs.REPORTERS.has(e[0]) else BlockDefs.block_text(n)
			check(not tx.contains("{") and not Langue.lire(tx, "en").contains("bloc."), Langue.lire(tx) + "  |  " + Langue.lire(tx, "en"))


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
	for k in ["fs", "fi", "qs", "nv", "bi", "oi"]:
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
	check(BlockDefs.sanitize(vieux)[0]["c"][1]["p"] == {"fi": "or", "qs": "tout", "nv": "tout"}, "« ramasser : l'or » reste pareil")
	_precis(c)
	_bilan(c)
	_largeur()
	print("TOUT EST BON" if fails == 0 else "%d ECHEC(S)" % fails)
	quit(1 if fails > 0 else 0)
