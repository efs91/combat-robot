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
	var opts := {"arme": 6, "armure": 8, "bouclier": 6, "bijou": 8}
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
	# solidite : l'option Stabilite freine l'usure
	var o: Dictionary = w.chars["c1"]["eq"]["arme"]
	o["dur"] = 100.0
	w._wear(e, "arme", 1.0)
	var u1 := 100.0 - float(o["dur"])
	o["dur"] = 100.0
	o["opt"] = {"stable": 40}
	w._wear(e, "arme", 1.0)
	check(near(u1, 1.0) and near(100.0 - float(o["dur"]), 0.6), "stabilite 40 % : usure 0,6 au lieu de 1")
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
			if RpgWorld.attr_level(it, k) > 0:
				break
			w._add_item("o", {"id": "tablette_" + k, "q": 1})
			w._add_item("o", {"id": "elem_" + str(RpgData.section("options")[k]["element"]), "q": 5})
			w.command("o", {"k": "imbue", "i": i, "x": w.find_item("o", "tablette_" + k)})
	check((it.get("opt", {}) as Dictionary).size() == 6, "les 6 options du bouclier sur le meme objet : %s" % str(it.get("opt")))
	w._add_item("o", {"id": "tablette_vie", "q": 1})
	check(w.command("o", {"k": "imbue", "i": i, "x": w.find_item("o", "tablette_vie")}) != "", "vie sur un bouclier : refuse")
	check(near(RpgWorld.with_luck({"id": "epee_1", "opt": {"chance": 12}}, 0.5), 0.62), "chance +12 % a l'alchimie")
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var ok := true
	for id in ["epee_4", "gants_legere_4", "bouclier_4", "anneau_4"]:
		for n in 200:
			var bs := RpgWorld.roll_base(RpgData.item(id), 0, r)
			ok = ok and bs.keys().all(func(k: String) -> bool: return RpgWorld.base_keys(RpgData.item(id)).has(k)) and bs.size() >= 2
			ok = ok and RpgWorld.roll_options(RpgData.item(id), 5, r).size() == 5
	check(ok, "butin : stats et options toujours valables")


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
	check(a["opt"].keys().size() == 3 and a["opt"]["str"] == 5 and a["optn"] == {"taux_attaque": 2}, "options de l'arme : %s" % str(a["opt"]))
	check((c["eq"]["collier"]["opt"] as Dictionary).size() == 4 and (c["eq"]["secondaire"]["opt"] as Dictionary).size() == 2, "aucune option perdue")
	check(str(c["stock"][1]["id"]) == "tablette_taux_attaque" and int(c["stock"][1]["q"]) == 3, "tablettes converties")
	var again := c.duplicate(true)
	RpgWorld.fix_items(c)
	check(c == again, "une seule conversion")


func _test_ui(w: RpgWorld) -> void:
	print("Infobulles")
	for it in [{"id": "epee_10", "q": 1, "plus": 3, "rar": 2, "dur": 150.4, "bs": {"renf_phys": 20, "dur": 12}, "opt": {"str": 15, "chance": 3}},
			{"id": "torse_robe_10" if RpgData.item("torse_robe_10").size() > 0 else "torse_legere_10", "q": 1, "dur": 160.0}, {"id": "bouclier_10", "q": 1, "dur": 160.0}, {"id": "collier_10", "q": 1, "opt": {"res_feu": 6}}]:
		var t := RpgItemIcon.tooltip(it)
		print(t.indent("    "))
		check(RpgTipButton.colorize(t, it).contains("Options magiques"), "couleurs")
	var scr: GDScript = load("res://scripts/rpg/rpg_screen.gd")
	var s = scr.new()
	s._me = w.view("g")["c"]
	print("\n".join(s._stat_lines(s._me["st"])).indent("    "))
	check(s._stat_lines(s._me["st"]).size() >= 8, "fiche du personnage")
	check(s._inv_sig == "" , "fiche creee")
	s.free()
