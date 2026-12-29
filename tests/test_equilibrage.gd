extends SceneTree
## Les chiffres reglables (appli Rare-Earth-Road-Online-Balancing) : rien ne change sans eux, et chacun agit quand il est ecrit.
## godot --headless --path . -s res://tests/test_equilibrage.gd

var fails := 0
var w: RpgWorld


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func hero(cid: String, lvl: int) -> RpgWorld.Ent:
	var c := RpgWorld.new_character(cid, "a", cid, "#ff0000", {})
	c["niveau"] = lvl
	c["xp"] = -100000000
	return w.ents[w.join(c)]


func mob(lvl: int, pos: Vector2) -> RpgWorld.Ent:
	var m := w._new_ent("mob", "gloubi", pos)
	m.level = lvl
	m.hp_max = 1000.0
	m.hp = 1000.0
	return m


func gain(e: RpgWorld.Ent, m: RpgWorld.Ent, qui: RpgWorld.Ent = null) -> Array:
	var c: Dictionary = w.chars[(qui if qui != null else e).cid]
	var x := int(c["xp"])
	var s := int(c["sp"])
	m.dmg_by = {e.id: 10.0}
	w._reward(m, e)
	return [int(c["xp"]) - x, int(c["sp"]) - s]


func moyenne(a: RpgWorld.Ent, t: RpgWorld.Ent) -> float:
	var s := 0.0
	for i in 800:
		t.hp = 1e9
		s += w._hit_do(a, t, 1000.0, 0.0)
		w.fx.clear()
	return s / 800.0


## Les SP suivent la barre d'XP, les quetes en donnent plus, et une maitrise en retard fait gagner des SP a la place de l'XP.
func _sp(p: Dictionary) -> void:
	print("SP")
	var prix: Array = p["sp_niveau"]
	check(prix.size() == 100 and float(p["sp_chasse"]) > 0.0, "le prix de chaque niveau est dans les regles")
	var c := {"niveau": 50, "xp": 0}
	var part := float(p["sp_chasse"])
	check(is_equal_approx(RpgData.sp_pour(c, RpgData.xp_need(50)), prix[49] * part), "un niveau entier au niveau 50 : %d sp" % int(prix[49] * part))
	check(is_equal_approx(RpgData.sp_pour(c, RpgData.xp_need(50) + RpgData.xp_need(51)), (prix[49] + prix[50]) * part), "deux niveaux d'un coup : chacun sa part")
	c["xp"] = RpgData.xp_need(50) / 2
	check(absf(RpgData.sp_pour(c, RpgData.xp_need(50) / 2 + RpgData.xp_need(51)) - (prix[49] * 0.5 + prix[50]) * part) < 0.1, "a la moitie du niveau : la moitie, puis le suivant")
	check(is_equal_approx(RpgData.sp_pour({"niveau": 100, "xp": 5}, RpgData.xp_need(100) * 2.0), prix[99] * 2.0 * part), "au niveau 100 et apres : toujours le meme prix")
	check(RpgData.ecart_maitrise({"niveau": 1, "maitrises": {}}) == 0 and RpgData.ecart_maitrise({"niveau": 2, "maitrises": {}}) == 1, "aucun ecart au niveau 1")
	check(RpgData.ecart_maitrise({"niveau": 30, "maitrises": {"feu": 12, "archerie": 25}}) == 5, "l'ecart se compte sur la plus haute maitrise")
	# en jeu : le meme monstre, avec 0, 5, 9 et 15 niveaux d'ecart
	var e := hero("farmeur", 40)
	var f: Dictionary = w.chars["farmeur"]
	var m := mob(40, e.pos)
	var ref := 0.0
	for g: int in [0, 5, 9, 15]:
		f["maitrises"] = {"archerie": 40 - g}
		f["sp"] = 0
		f["sp_part"] = 0.0
		var x := 0
		for i in 200:
			x += int(gain(e, m)[0])
		var sp := float(f["sp"]) + float(f["sp_part"])
		if g == 0:
			ref = sp
			check(x == RpgData.xp_mob(40) * 200 and absf(sp - 200.0 * RpgData.xp_mob(40) / RpgData.xp_need(40) * prix[39] * part) < 0.01, "sans ecart : toute l'xp, %.2f sp par monstre, rien de perdu" % (sp / 200.0))
		var k := mini(g, 9)
		check(x == int(round(RpgData.xp_mob(40) * (1.0 - 0.1 * k))) * 200 and absf(sp / ref - (1.0 + 0.1 * k)) < 0.001, "ecart %d : xp x %.1f, sp x %.1f" % [g, 1.0 - 0.1 * k, sp / ref])
	# une quete : a xp egale, 2 fois plus que la chasse
	var q := ""
	for id: String in RpgData.section("quetes"):
		if str((RpgData.quest(id).get("objectif", {}) as Dictionary).get("k", "")) == "parler" and int((RpgData.quest(id)["recompense"] as Dictionary).get("xp", 0)) > 0:
			q = id
			break
	var d := RpgData.quest(q)
	var pnj: RpgWorld.Ent = null
	for n: RpgWorld.Ent in w.ents.values():
		if n.kind == "npc" and n.type == RpgQuetes.receveur(q):
			pnj = n
	e.pos = pnj.pos + Vector2(20, 0)
	f["niveau"] = 1
	f["xp"] = 0
	f["sp"] = 0
	f["sp_part"] = 0.0
	f["quetes"][q] = {"etat": "en_cours", "n": 1}
	var prevu := floori(RpgData.sp_pour(f, float(d["recompense"]["xp"])) * float(p["sp_quete"]))
	var dit := w._quest_finish(e, q)
	check(dit == "" and int(f["sp"]) == prevu and prevu > 0, "quete %s : %d xp et %d sp %s" % [q, int(d["recompense"]["xp"]), int(f["sp"]), dit])


func _init() -> void:
	RpgData.rules()
	RpgData._r = RpgData._r.duplicate(true)
	w = RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.rng.seed = 11
	var p: Dictionary = RpgData._r["progression"]
	var st: Dictionary = RpgData._r["stats"]
	var bt: Dictionary = RpgData._r["butin"]
	for k in ["fort_x", "fort_seuil", "fort_malus", "maitrise_arme", "maitrise_competence", "rang_puissance", "rang_effet"]:
		p.erase(k)
	for k in ["critique_x", "defense_a", "defense_b", "ecart_degats", "ecart_degats_libre", "ecart_degats_min", "poison_x", "poison_unique"]:
		st.erase(k)
	for k in ["sceau_tirage", "sceau_tout", "sceau_anciens"]:
		bt.erase(k)
	print("Sans reglage")
	check(is_equal_approx(RpgWorld.rank_power(3), 1.4) and is_equal_approx(RpgWorld.rank_effect(3), 1.2), "rangs : +20 % et +10 %")
	check(RpgWorld.ecart_degats(1, 100) == 1.0 and RpgWorld.trop_fort(1, 100) == 1.0, "aucune limite sur les monstres trop forts")
	var petit := hero("petit", 1)
	var grand := hero("grand", 90)
	var m := mob(90, petit.pos)
	var x90 := RpgData.xp_mob(90)
	var g := gain(petit, m)
	check(g[0] == int(round(x90 * 1.5)), "niveau 1 contre 90 : xp x 1,5")
	_sp(p)
	petit = w.ents[w.pc_of["petit"]]
	var avant := moyenne(petit, m)
	print("En groupe : chacun sa part de ce qu'il aurait gagne seul")
	var p4 := hero("p4", 4)
	var g100 := hero("g100", 100)
	for niv in [4, 98]:
		var cible := mob(niv, g100.pos)
		var seul4: int = gain(p4, cible)[0]
		var seul100: int = gain(g100, cible)[0]
		w.parties["essai"] = {"chef": "g100", "membres": ["g100", "p4"]}
		w.party_of["g100"] = "essai"
		w.party_of["p4"] = "essai"
		p4.pos = g100.pos
		var x4: int = gain(g100, cible, p4)[0]
		var x100: int = gain(g100, cible)[0]
		check(absf(x4 - seul4 * 0.55) <= 1.0 and absf(x100 - seul100 * 0.55) <= 1.0,
			"monstre %d tue par le niveau 100 : le niveau 4 gagne %d (%d seul), le 100 gagne %d (%d seul)" % [niv, x4, seul4, x100, seul100])
		w.parties.erase("essai")
		w.party_of.erase("g100")
		w.party_of.erase("p4")
	print("Avec reglages")
	p.merge({"fort_x": 1.0, "fort_seuil": 10, "fort_malus": 0.1}, true)
	g = gain(petit, m)
	check(g[0] == int(round(x90 * 0.05)), "niveau 1 contre 90 : il reste 5 %% de l'xp (%d)" % g[0])
	g = gain(grand, m)
	check(g[0] == int(round(x90 * 0.1)), "niveau 90 sans maitrise contre 90 : 10 % de l'xp")
	w.chars["grand"]["maitrises"] = {"archerie": 90}
	g = gain(grand, m)
	check(g[0] == x90, "avec sa maitrise a 90 : toute l'xp")
	w.parties["g"] = {"chef": "grand", "membres": ["grand", "petit"]}
	w.party_of = {"grand": "g", "petit": "g"}
	g = gain(grand, m, petit)
	check(g[0] <= x90 * 0.05, "en groupe, le niveau 1 qui suit un niveau 90 ne touche que sa part (%d)" % g[0])
	w.party_of.clear()
	st.merge({"ecart_degats": 0.05, "ecart_degats_libre": 5, "ecart_degats_min": 0.1}, true)
	var apres := moyenne(petit, m)
	check(absf(apres / avant - 0.1) < 0.02, "degats sur un monstre trop fort : %.0f au lieu de %.0f" % [apres, avant])
	check(RpgWorld.ecart_degats(61, 94) == 0.1 and is_equal_approx(RpgWorld.ecart_degats(90, 97), 0.9) and RpgWorld.ecart_degats(94, 61) == 1.0, "la limite grandit avec l'ecart")
	st.merge({"poison_x": 0.5, "poison_unique": 0.02}, true)
	check(is_equal_approx(w._poison_x(m, [0.1, 1.0, grand.id]), 0.5), "poison sur un monstre")
	m.variant = "unique"
	check(is_equal_approx(w._poison_x(m, [0.1, 1.0, grand.id]), 0.02), "poison sur un unique")
	check(w._poison_x(grand, [0.1, 1.0, m.id]) == 1.0, "poison sur un joueur : inchange")
	print("Apres le niveau maximum")
	var cent := hero("cent", 99)
	var f: Dictionary = w.chars["cent"]
	f["xp"] = RpgData.xp_need(99) - 1
	var pts := int(f["points"])
	w.gain_xp(cent, 1, 0)
	check(int(f["niveau"]) == 100 and int(f["xp"]) == 0 and int(f["points"]) == pts + 3 and RpgData.niveau_txt(RpgData.niveau_vu(f)) == "100", "99 -> 100, comme avant")
	var fort := [cent.hp_max, cent.mp_max, cent.st.duplicate(true)]
	w.gain_xp(cent, RpgData.xp_need(100) + 7, 0)
	check(int(f["niveau"]) == 100 and int(f["xp"]) == 7 and RpgData.niveau_txt(RpgData.niveau_vu(f)) == "100 (101)", "100 -> 100 (101), le reste de l'xp est garde")
	w.gain_xp(cent, RpgData.xp_need(101) + RpgData.xp_need(102), 0)
	check(int(f["niveaux_plus"]) == 3 and int(f["xp"]) == 7, "deux niveaux d'un coup : 100 (103)")
	check(int(f["points"]) == pts + 3 and cent.level == 100 and [cent.hp_max, cent.mp_max, cent.st] == fort, "ni points ni force en plus")
	w.gain_xp(cent, 1000000000 - 7, 0)
	var xp103 := int(f["xp"])
	w._die(cent, null)
	check(int(f["niveaux_plus"]) >= 3 and xp103 - int(f["xp"]) == mini(xp103, int(RpgData.xp_need(RpgData.niveau_vu(f)) * 0.02)), "K.O. : 2 % de l'xp du niveau, jamais un niveau")
	var vu: Dictionary = w.view("cent")["c"]
	check(int(vu["niveau"]) == 100 and int(vu["niveau_vu"]) == RpgData.niveau_vu(f) and int(vu["xp_need"]) == RpgData.xp_need(RpgData.niveau_vu(f)), "le jeu recoit le niveau a afficher et la bonne barre d'xp")
	check(Langue.lire(Langue.m("jeu.niveau", [RpgData.niveau_txt(101)]), "fr") == "Niveau 100 (101) !", "le texte s'ecrit bien")
	print("Arme cassee")
	var bras := hero("bras", 10)
	var z: Dictionary = w.zones[0]
	bras.pos = w._center(Vector2i(int(z["x"]), int(z["y"])))
	var proie := mob(10, bras.pos + Vector2(20, 0))
	proie.hp = 100000.0
	proie.hp_max = 100000.0
	var b: Dictionary = w.chars["bras"]
	b["eq"]["arme"] = {"id": "epee_1", "q": 1, "uid": 1, "plus": 0, "rar": 0, "dur": 0.0}
	var coup := ""
	var sort := ""
	for sid: String in RpgData.section("competences"):
		var sk := RpgData.skill(sid)
		if str(sk["type"]) == "attaque" and str(sk["arbre"]) == "epee":
			coup = sid
		if str(sk["type"]) == "attaque" and str(sk["arbre"]) == "feu":
			sort = sid
	b["competences"] = {coup: 1, sort: 1, "impregnation_feu": 1}
	w._derive(bras)
	bras.mp = bras.mp_max
	check(w.command("bras", {"k": "attack", "t": proie.id}).contains("casse_il") and str(bras.task.get("k", "idle")) == "idle", "cassee : pas de coup")
	check(w.skill_ready(bras, coup).contains("casse_il"), "cassee : pas de competence d'epee (%s)" % coup)
	check(w.skill_ready(bras, sort) == "" and w.skill_ready(bras, "impregnation_feu") == "", "cassee : la magie marche (%s)" % sort)
	var pv := proie.hp
	for i in 10:   # il peut esquiver
		bras.skill_cd.clear()
		bras.mp = bras.mp_max
		w._cast(bras, sort, proie)
	check(proie.hp < pv, "et elle touche (%d)" % int(pv - proie.hp))
	b["eq"]["arme"]["dur"] = 0.04
	w._derive(bras)
	check(w.command("bras", {"k": "attack", "t": proie.id}) == "" and str(bras.task["k"]) == "attack" and w.skill_ready(bras, coup) == "", "pas encore cassee : tout marche")
	for i in 400:
		proie.pos = bras.pos + Vector2(20, 0)
		bras.hp = bras.hp_max
		w._tick_pc(bras)
		if float(b["eq"]["arme"]["dur"]) <= 0.0 and i > 50:
			break
	check(float(b["eq"]["arme"]["dur"]) <= 0.0 and str(bras.task.get("k", "idle")) == "idle", "elle casse en plein combat : il arrete de frapper")
	b["eq"].erase("arme")
	w._derive(bras)
	check(w.command("bras", {"k": "attack", "t": proie.id}) == "", "sans arme : a mains nues, comme avant")
	print("Sceaux")
	bt["sceau_tirage"] = [[-5, 20], [25, 40], [45, 60], [65, 80], [90, 100]]
	bt["sceau_tout"] = true
	var d := RpgData.item("arc_5")
	var bon := true
	for i in 300:
		var bs := RpgWorld.roll_base(d, 2, w.rng)
		bon = bon and bs.size() == RpgWorld.base_keys(d).size() and bs.values().all(func(v: int) -> bool: return v >= 45 and v <= 60)
	check(bon, "un Seal of Moon : toutes ses stats entre +45 et +60 %")
	var vieux := {"id": "collier_5", "q": 1, "plus": 2, "rar": 1, "bs": {"abs_phys": 100}, "dur": 0.0}
	var c := RpgWorld.new_character("v", "a", "v", "#ff0000", {})
	c["inv"][0] = vieux
	RpgWorld.fix_tirage(c)
	check(vieux["bs"] == {"abs_phys": 100}, "un ancien objet ne bouge pas tant que ce n'est pas demande")
	bt["sceau_anciens"] = true
	RpgWorld.fix_tirage(c)
	check(vieux["bs"] == {"abs_phys": 40, "abs_mag": 25}, "demande : il revient dans ses limites %s" % str(vieux["bs"]))
	print("TESTS EQUILIBRAGE: " + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)
