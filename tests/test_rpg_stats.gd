extends SceneTree
## Stats des equipements facon Silkroad (renforts, taux, options magiques) :
## godot --headless --path . -s res://tests/test_rpg_stats.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func near(a: float, b: float, tol := 0.01) -> bool:
	return absf(a - b) <= tol * maxf(1.0, absf(b))


func _init() -> void:
	var w := RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	_test_items()
	_test_derive(w)
	_test_combat(w)
	_test_options(w)
	_test_critique(w)
	_test_rolls()
	_test_elixirs(w)
	_test_old_items()
	await process_frame   # la fiche se sert de Sfx, charge apres _init
	_test_ui(w)
	print("TESTS STATS: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)


func hero(w: RpgWorld, cid: String, lvl: int, s: int, i: int, ids: Array) -> RpgWorld.Ent:
	var c := RpgWorld.new_character(cid, "a", cid, "#ff0000", {})
	c["niveau"] = lvl
	c["str"] = s
	c["int"] = i
	c["eq"] = {}
	for id in ids:
		var d := RpgData.item(str(id))
		var slot := "arme" if d["type"] == "arme" else str(d["slot"])
		c["eq"]["anneau1" if slot == "anneau" else slot] = {"id": id, "q": 1, "plus": 0, "rar": 0, "dur": float(d.get("durabilite", 0))}
	return w.ents[w.join(c)]


func _test_items() -> void:
	print("Objets : toutes les stats demandees")
	var want := {"arme": ["degats", "magie", "durabilite", "taux_attaque", "critique", "renf_phys", "renf_mag"],
		"armure": ["def_phys", "def_mag", "renf_phys", "renf_mag", "parade", "durabilite"],
		"bouclier": ["def_phys", "def_mag", "renf_phys", "renf_mag", "taux_blocage", "durabilite"], "bijou": ["abs_phys", "abs_mag"]}
	var bad: Array = []
	for id in RpgData.section("objets"):
		var d := RpgData.item(id)
		for k in want.get(RpgWorld.opt_kind(d), []):
			if float(d.get(k, 0.0)) <= 0.0:
				bad.append("%s.%s" % [id, k])
	check(bad.is_empty(), "armes, armures, boucliers et bijoux complets %s" % str(bad.slice(0, 5)))
	var opts := {"arme": 9, "armure": 10, "bouclier": 8, "bijou": 9}
	for id in ["epee_5", "torse_lourde_5", "bouclier_5", "collier_5"]:
		var d := RpgData.item(id)
		check(RpgWorld.options_for(d).size() == opts[RpgWorld.opt_kind(d)], "%s : %s" % [id, ", ".join(RpgWorld.options_for(d))])
	for k in RpgData.section("options"):
		if RpgData.item("tablette_" + k).is_empty() or RpgItemIcon.image_path("tablette_" + k) == "":
			check(false, "tablette ou image absente : " + k)


## Memes degats qu'avec l'ancienne formule arme x (1 + STR / 50) : l'equilibre avec les monstres ne bouge pas.
func _test_derive(w: RpgWorld) -> void:
	print("Stats du personnage")
	for deg in [1, 5, 10]:
		var lvl: int = (deg - 1) * 10 + 1
		var s := 10 + 3 * (lvl - 1)
		var e := hero(w, "f%d" % deg, lvl, s, 10, ["epee_%d" % deg])
		check(near(float(e.st["phys"]), float(RpgData.item("epee_%d" % deg)["degats"]) * (1.0 + s / 50.0)), "epee degre %d : %d degats comme avant" % [deg, int(e.st["phys"])])
		var m := hero(w, "m%d" % deg, lvl, 10, s, ["baton_%d" % deg])
		check(near(float(m.st["mag"]), float(RpgData.item("baton_%d" % deg)["magie"]) * (1.0 + s / 50.0)), "baton degre %d : %d comme avant" % [deg, int(m.st["mag"])])
	var e := hero(w, "g", 91, 280, 10, ["epee_10", "torse_lourde_10", "bouclier_10"])
	var seen := e.st.duplicate()
	w.command("g", {"k": "unequip", "slot": "torse"})
	check(e.st["def_phys"] < seen["def_phys"] and e.st["parade"] < seen["parade"], "retirer le plastron baisse defense et parade tout de suite")
	w.command("g", {"k": "equip", "i": w.find_item("g", "torse_lourde_10")})
	check(near(e.st["def_phys"], seen["def_phys"]) and near(e.st["parade"], seen["parade"]), "le remettre les rend")
	w.chars["g"]["points"] = 5
	w.command("g", {"k": "stat", "s": "str", "n": 5})
	check(near(float(e.st["def_phys"]) - float(seen["def_phys"]), 5.0 * (float(RpgData.item("torse_lourde_10")["renf_phys"]) + float(RpgData.item("bouclier_10")["renf_phys"])) / 100.0),
		"+5 STR : defense + 5 x renfort (%.2f -> %.2f)" % [seen["def_phys"], e.st["def_phys"]])
	check(near(e.st["blocage"], 0.17) and near(e.st["critique"], 0.06), "blocage du bouclier et critique de l'epee")
	var o: Dictionary = w.chars["g"]["eq"]["arme"]
	var ph := float(e.st["phys"])
	o["bs"] = {"renf_phys": 50, "taux_attaque": 100}
	w._derive(e)
	check(near(float(e.st["phys"]) - ph, 285.0 * float(RpgData.item("epee_10")["renf_phys"]) * 0.5 / 100.0), "renfort +50 % : pris en compte")
	check(w.view("g")["c"]["st"] == e.st, "le joueur recoit ses nouvelles stats")


func _rate(w: RpgWorld, a: RpgWorld.Ent, t: RpgWorld.Ent, n := 4000) -> float:
	var miss := 0
	for i in n:
		t.hp = t.hp_max
		if w._hit(a, t, 10.0, 0.0) == 0.0:
			miss += 1
	return float(miss) / n


func _mob(w: RpgWorld, near_lvl: int) -> RpgWorld.Ent:
	var best: RpgWorld.Ent = null
	for x in w.ents.values():
		if x.kind == "mob" and not x.dead and x.variant == "normal" and (best == null or absi(x.level - near_lvl) < absi(best.level - near_lvl)):
			best = x
	return best


func _test_combat(w: RpgWorld) -> void:
	print("Combat")
	w.rng.seed = 7
	var arm: Array = []
	for s in ["casque", "epaules", "torse", "gants", "pantalon", "bottes"]:
		arm.append(s + "_legere_5")
	var m := _mob(w, 45)
	var e := hero(w, "c1", 45, 100, 40, ["epee_5"] + arm)
	var nu := hero(w, "c2", 45, 100, 40, [])
	var a := _rate(w, m, e)
	var b := _rate(w, m, nu)
	check(a > b * 1.5, "la parade fait esquiver : %.1f %% contre %.1f %% sans armure (monstre niveau %d)" % [a * 100, b * 100, m.level])
	var c := _rate(w, e, m)
	var d := _rate(w, nu, m)
	check(c < d, "le taux d'attaque fait toucher : %.1f %% rates contre %.1f %% sans arme" % [c * 100, d * 100])
	var o: Dictionary = w.chars["c1"]["eq"]["arme"]
	# critiques et resistance du bouclier
	var res := []
	nu.hp_max = 1.0e6
	for v in [0, 60]:
		nu.st["crit_parade"] = float(v)
		e.st["critique"] = 0.5
		var crits := 0
		for i in 3000:
			nu.hp = nu.hp_max
			o["dur"] = 100.0
			if w._hit(e, nu, 1000.0, 0.0) > 1000.0 * 1.1 * (1.0 - float(nu.st["def_phys"]) / (float(nu.st["def_phys"]) + 400.0)) + 1.0:
				crits += 1
		res.append(crits / 3000.0)
	check(res[0] > 0.4 and res[1] < res[0] * 0.5, "resistance aux critiques 60 %% : %.0f %% -> %.0f %%" % [res[0] * 100, res[1] * 100])
	# resistances des bijoux
	for el in ["feu", "glace", "foudre", "terre"]:
		var got := []
		for v in [0, 75]:
			nu.st[RpgWorld.RESISTANCES[el]] = float(v)
			var n := 0
			for i in 2000:
				nu.buffs = {}
				w._apply_status(e, nu, el, 50.0, 1.0)
				if nu.buffs.has(str(RpgData.section("etats")[el]["etat"])):
					n += 1
			got.append(n)
		check(got[0] > 100 and got[1] < got[0] * 0.4, "resistance %s 75 %% : %d etats au lieu de %d" % [el, got[1], got[0]])
	nu.buffs = {}


func _test_options(w: RpgWorld) -> void:
	print("Options : autant qu'il en existe, et alchimie")
	var e := hero(w, "o", 50, 50, 50, [])
	w._add_item("o", {"id": "bouclier_1", "q": 1, "plus": 0, "rar": 0, "dur": 70.0})
	var i := w.find_item("o", "bouclier_1")
	var it: Dictionary = w.chars["o"]["inv"][i]
	for k in RpgWorld.options_for(RpgData.item("bouclier_1")):
		for n in 60:
			if (it.get("opt", {}) as Dictionary).has(k):
				break
			w._add_item("o", {"id": "tablette_" + k, "q": 1})
			w._add_item("o", {"id": "elem_" + str(RpgData.section("options")[k]["element"]), "q": 5})
			w.command("o", {"k": "imbue", "i": i, "x": w.find_item("o", "tablette_" + k)})
	check((it.get("opt", {}) as Dictionary).size() == 8, "les 8 options du bouclier sur le meme objet : %s" % str(it.get("opt")))
	w._add_item("o", {"id": "tablette_vie", "q": 1})
	check(w.command("o", {"k": "imbue", "i": i, "x": w.find_item("o", "tablette_vie")}) != "", "vie sur un bouclier : refuse")
	# refaire un tirage : l'ancienne valeur est remplacee, parfois par moins bien ; une option ne disparait jamais
	var worse := 0
	var done := 0
	for n in 60:
		RpgWorld.set_option(it, "crit_parade", 61)
		w._add_item("o", {"id": "tablette_crit_parade", "q": 1})
		w._add_item("o", {"id": "elem_pierre", "q": 5})
		if w.command("o", {"k": "imbue", "i": i, "x": w.find_item("o", "tablette_crit_parade")}) == "":
			done += 1
			if int(it["optq"]["crit_parade"]) < 61:
				worse += 1
	check(done > 15 and done < 45 and worse > done / 2, "retenter : %d reussites sur 60, dont %d moins bonnes" % [done, worse])
	for n in 8:
		w._add_item("o", {"id": "tablette_stable", "q": 1})
		w._add_item("o", {"id": "elem_pierre", "q": 5})
		w.command("o", {"k": "imbue", "i": i, "x": w.find_item("o", "tablette_stable")})
	check(int(it["opt"]["stable"]) == 6, "stabilite : 6 charges au maximum")
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var ok := true
	for id in ["epee_4", "gants_legere_4", "bouclier_4", "anneau_4"]:
		for n in 200:
			var bs := RpgWorld.roll_base(RpgData.item(id), 0, r)
			ok = ok and bs.keys().all(func(k: String) -> bool: return RpgWorld.base_keys(RpgData.item(id)).has(k)) and bs.size() >= 2
			var drop := {"id": id}
			RpgWorld.roll_options(drop, 5, r)
			ok = ok and (drop["opt"] as Dictionary).size() == 5
	check(ok, "butin : stats et options toujours valables")


func _test_rolls() -> void:
	print("Tirage des tablettes")
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for tries in [1, 2]:
		var n := {}
		for i in 100000:
			var q := RpgWorld.roll_quality(r, tries)
			n[q] = int(n.get(q, 0)) + 1
		var txt := ""
		var ok := true
		var below := 0.0
		for row in RpgData.section("alchimie")["qualites"]:
			var want := pow(below + float(row[1]), tries) - pow(below, tries)
			below += float(row[1])
			var got := int(n.get(int(row[0]), 0)) / 100000.0
			ok = ok and absf(got - want) < 0.006
			txt += "  %d %% : %.2f" % [int(row[0]), got * 100.0]
		check(ok, ("avec poudre" if tries == 2 else "sans poudre") + txt)
	var tab := {"str": [["epee_1", [1, 1, 1, 2, 2, 2]], ["epee_5", [1, 3, 5, 6, 8, 10]], ["epee_10", [1, 5, 9, 13, 16, 20]]],
		"vie": [["torse_lourde_5", [25, 42, 57, 71, 86, 100]], ["torse_lourde_10", [50, 83, 113, 142, 172, 200]]],
		"res_feu": [["collier_3", [5, 14, 22, 29, 37, 45]]], "durabilite": [["epee_3", [10, 52, 90, 126, 164, 200]]]}
	for k in tab:
		for row in tab[k]:
			var got: Array = [0, 22, 42, 61, 81, 100].map(func(q: int) -> int: return RpgWorld.option_value(k, RpgData.item(row[0]), q))
			check(got == row[1], "%s sur %s : %s" % [k, row[0], str(got)])


func _test_elixirs(w: RpgWorld) -> void:
	print("Elixirs : charges de Chance et de Stabilite")
	var e := hero(w, "x", 50, 50, 50, [])
	w._add_item("x", {"id": "epee_1", "q": 1, "plus": 7, "rar": 0, "dur": 70.0})
	var i := w.find_item("x", "epee_1")
	var it: Dictionary = w.chars["x"]["inv"][i]
	var try := func() -> String:
		it["plus"] = 7
		w._add_item("x", {"id": "elixir_arme_1", "q": 1})
		return w.command("x", {"k": "enhance", "i": i, "x": w.find_item("x", "elixir_arme_1")})
	it["opt"] = {"chance": 3, "stable": 6}
	check(near(RpgWorld.with_luck(it, 0.3), 0.35), "une charge de chance : +5 %")
	for n in 3:
		try.call()
	check(not it["opt"].has("chance") and near(RpgWorld.with_luck(it, 0.3), 0.3), "une charge par essai, puis plus rien")
	it["opt"] = {"stable": 6}
	var fail := 0
	while it["opt"].has("stable") and fail < 200:
		fail += 1 if try.call() == "rate" else 0
	check(not it.has("abime") and near(RpgWorld.max_dur(it), 70.0) and fail > 6, "stabilite : 6 pertes evitees en %d rates" % fail)
	for n in 60:
		try.call()
	check(int(it["abime"]) == 70 and near(RpgWorld.max_dur(it), 21.0) and float(it["dur"]) <= 21.0, "sans stabilite : la solidite maximum baisse (70 -> %d), jamais plus de 70 %%" % int(RpgWorld.max_dur(it)))
	var low := {"id": "epee_1", "q": 1, "plus": 4, "dur": 70.0}
	for n in 50:
		w._damage_item(e, low, 4)
	check(not low.has("abime"), "rien d'abime avant +5")


func _test_critique(w: RpgWorld) -> void:
	print("Critique et renforts en bleu")
	var e := hero(w, "k", 50, 50, 50, [])
	var c: Dictionary = w.chars["k"]
	c["eq"]["arme"] = {"id": "arc_5", "q": 1, "plus": 0, "rar": 0, "dur": 100.0}
	c["eq"]["collier"] = {"id": "collier_5", "q": 1, "plus": 0, "rar": 0}
	w._derive(e)
	var sans := float(e.st["critique"])
	for slot in ["arme", "collier"]:
		RpgWorld.set_option(c["eq"][slot], "critique", 100)
	w._derive(e)
	check(near(float(e.st["critique"]) - sans, 0.08), "+4 %% sur l'arc et +4 %% sur le collier : de %.1f a %.1f %%" % [sans * 100.0, float(e.st["critique"]) * 100.0])
	# renfort en bleu : la part de la Force monte, le tirage de l'objet (en blanc) ne bouge pas
	var arc: Dictionary = c["eq"]["arme"]
	arc["bs"] = {"renf_phys": 20}
	w._derive(e)
	var phys := float(e.st["phys"])
	var part := float(e.st["str"]) * float(RpgWorld.item_stats(arc)["renf_phys"]) / 100.0
	RpgWorld.set_option(arc, "renf_phys", 100)
	w._derive(e)
	check(near(float(e.st["phys"]) - phys, part * 0.15) and arc["bs"] == {"renf_phys": 20}, "renfort physique +15 %% sur l'arc : attaque de %.0f a %.0f" % [phys, float(e.st["phys"])])
	w._add_item("k", {"id": "bouclier_1", "q": 1, "plus": 0, "rar": 0, "dur": 70.0})
	w._add_item("k", {"id": "tablette_critique", "q": 1})
	check(w.command("k", {"k": "imbue", "i": w.find_item("k", "bouclier_1"), "x": w.find_item("k", "tablette_critique")}) != "", "pas sur un bouclier")
	var m := w._new_ent("mob", "gloubi", e.pos)
	m.level = 50
	for n in 6000:
		w._loot(m)
	var nb := 0
	for g: RpgWorld.Ent in w.ents.values():
		if g.kind == "drop" and g.type == "tablette_critique":
			nb += 1
	check(nb >= 8, "les monstres en donnent : %d sur 6000" % nb)


func _test_old_items() -> void:
	print("Anciens objets")
	var c := RpgWorld.new_character("v", "a", "Vieux", "#ff0000", {})
	c["eq"] = {"arme": {"id": "epee_5", "plus": 2, "rar": 1, "dur": 50.0, "bs": {"degats": 40, "cadence": 10}, "opt": {"degats": 14, "critique": 3, "str": 5}, "optn": {"degats": 2}},
		"secondaire": {"id": "bouclier_5", "dur": 50.0, "bs": {"blocage": 20}, "opt": {"vie": 50, "protection": 8}},
		"collier": {"id": "collier_5", "opt": {"vie": 50, "mana": 50, "critique": 3, "esquive": 2}}}
	c["stock"] = [null, {"id": "tablette_degats", "q": 3}]
	RpgWorld.fix_items(c)
	var a: Dictionary = c["eq"]["arme"]
	check(a["bs"] == {"degats": 40, "renf_phys": 40, "taux_attaque": 10}, "stats de base gardees : %s" % str(a["bs"]))
	check(a["opt"].keys().size() == 3 and a["opt"]["str"] == 5 and a["opt"]["taux_attaque"] == 26 and not a.has("optn"), "options de l'arme : %s" % str(a["opt"]))
	check((c["eq"]["collier"]["opt"] as Dictionary).size() == 4 and (c["eq"]["secondaire"]["opt"] as Dictionary).size() == 2, "aucune option perdue")
	check(a["opt"]["critique"] == 3 and (c["eq"]["collier"]["opt"] as Dictionary).get("critique", 0) == 3, "le critique en bleu des anciens objets reste")
	check(str(c["stock"][1]["id"]) == "tablette_taux_attaque" and int(c["stock"][1]["q"]) == 3, "tablettes converties")
	var again := c.duplicate(true)
	RpgWorld.fix_items(c)
	check(c == again, "une seule conversion")


func _test_ui(w: RpgWorld) -> void:
	print("Infobulles")
	for it in [{"id": "epee_10", "q": 1, "plus": 3, "rar": 2, "dur": 150.4, "bs": {"renf_phys": 20, "dur": 12}, "opt": {"str": 13, "chance": 2}, "optq": {"str": 61}},
			{"id": "torse_robe_10" if RpgData.item("torse_robe_10").size() > 0 else "torse_legere_10", "q": 1, "dur": 160.0}, {"id": "bouclier_10", "q": 1, "dur": 160.0}, {"id": "collier_10", "q": 1, "opt": {"res_feu": 14}}]:
		var t := RpgItemIcon.tooltip(it)
		print(t.indent("    "))
		check(RpgTipButton.colorize(t, it).contains("Options magiques"), "couleurs")
	var scr: GDScript = load("res://scripts/rpg/rpg_screen.gd")
	var s = scr.new()
	s._me = w.view("g")["c"]
	print("\n".join(s._stat_lines(s._me["st"])).indent("    "))
	check(s._stat_lines(s._me["st"]).size() >= 8, "fiche du personnage")
	# fenetre d'alchimie, sans l'afficher : une tablette sur une belle option, un elixir a +5
	s.alc_box = VBoxContainer.new()
	var it := {"id": "epee_5", "q": 1, "plus": 5, "rar": 0, "dur": 90.0, "opt": {"taux_attaque": 63, "stable": 1}, "optq": {"taux_attaque": 61}}
	s._me = {"inv": [it, {"id": "tablette_taux_attaque", "q": 1}, {"id": "elixir_arme_5", "q": 1}, {"id": "elem_vent", "q": 9}, {"id": "poudre_chance", "q": 4}, {"id": "tablette_stable", "q": 1}]}
	for tool in [1, 2, 5]:
		s._alc_eq = 0
		s._alc_tool = tool
		s._fill_alc()
		for l in s.alc_box.find_children("*", "Label", true, false):
			if not l.is_queued_for_deletion() and l.get_parent() == s.alc_box and not Langue.lire(l.text).begins_with("Glisse"):
				print("    | " + Langue.lire(l.text).replace("\n", "\n    | "))
		var btn: Array = s.alc_box.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return Langue.lire(b.text) == "Lancer l'alchimie")
		check((btn.size() == 1) == (tool != 5) or tool == 5, "bouton de lancement")
		for n in s.alc_box.get_children():
			n.free()
	s.alc_box.free()
	s.free()
