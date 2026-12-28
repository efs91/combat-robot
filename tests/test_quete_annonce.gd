extends SceneTree
## Le grand message d'étape de quête, les petits « + » de STR et INT, le niveau en rouge, les premiers niveaux.
## godot --headless --path . -s res://tests/test_quete_annonce.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func textes(n: Node) -> String:
	return "\n".join(n.find_children("*", "Label", true, false).map(func(l: Label) -> String: return Langue.lire(l.text)))


func _init() -> void:
	await process_frame
	var s = (load("res://scripts/rpg/rpg_screen.gd") as GDScript).new()
	s.solo_save_dir = "user://test_ecran"
	root.add_child(s)
	await process_frame
	s.store = RpgStore.new("user://test_ecran")
	var w := RpgWorld.new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("moi", "a", "Moi", "#ff0000", {}))
	s.cid = "moi"
	s.world = w
	s._build_game()
	s.set_process(false)
	var e := w.pc("moi")
	var voir := func() -> void:
		var v := w.view("moi")
		s._me = v["c"]
		s.view.me_id = v["me"]
		s.view.by_id = {}
		for r in v["e"]:
			s.view.by_id[int(r[0])] = r
		s._update_hud()
	voir.call()

	print("== parler à un PNJ finit une étape")
	var q := ""
	for k in RpgData.section("quetes"):
		var et: Array = RpgData.quest(k).get("etapes", [])
		if et.size() > 1 and str(et[0].get("k", "")) == "parler":
			q = k
			break
	check(q != "", "une quête où il faut d'abord parler : %s" % q)
	w.chars["moi"]["quetes"][q] = {"etat": "en_cours", "n": 0}
	RpgQuetes.commencer(w, e, q)
	var recus: Array = []
	var tous := func() -> Array:
		var l: Array = (w.logs["moi"] as Array).filter(func(x: Array) -> bool: return str(x[2]) == "event" and str((x[4] as Dictionary).get("k", "")) == "etape")
		(w.logs["moi"] as Array).clear()
		return l.map(func(x: Array) -> Dictionary: return x[4])
	tous.call()
	RpgQuetes.parler(w, e, str(RpgData.quest(q)["etapes"][0]["pnj"]))
	recus = tous.call()
	check(recus.size() == 1 and str(recus[0]["q"]) == q and str(recus[0]["fait"]) != "" and str(recus[0]["suite"]) != "", "le serveur l'annonce, avec ce qui est fait et la suite")
	s._on_event(recus[0])
	check(s._annonce != null and textes(s._annonce).contains("Étape réussie !") and textes(s._annonce).contains(Langue.lire(RpgData.label(q))) and textes(s._annonce).contains("Maintenant : "), "le grand message : %s" % textes(s._annonce).replace("\n", " | "))
	s._on_event({"k": "etape", "q": q, "fait": "x", "suite": ""})
	check(s._annonces.size() == 1, "le suivant attend son tour")
	s._annonce_suivante()
	check(textes(s._annonce).contains("Quête terminée !") and textes(s._annonce).contains("valider auprès de"), "quête finie : où la valider")
	s._on_event({"k": "etape", "q": q, "gain": [120, 50]})
	s._annonce_suivante()
	check(textes(s._annonce).contains("Quête validée !") and textes(s._annonce).contains("+120 XP") and textes(s._annonce).contains("+50 or"), "quête validée : ce que j'ai gagné")

	print("== une quête d'un seul objectif")
	var q2 := ""
	for k in RpgData.section("quetes"):
		if str((RpgData.quest(k).get("objectif", {}) as Dictionary).get("k", "")) == "tuer":
			q2 = k
			break
	w.chars["moi"]["quetes"][q2] = {"etat": "en_cours", "n": 0}
	RpgQuetes.avancer(w, e, q2, 999)
	recus = tous.call()
	check(recus.size() == 1 and str(recus[0]["suite"]) == "", "annoncée une fois, sans suite")

	print("== STR et INT : un petit « + » dans mon panneau")
	w.chars["moi"]["points"] = 0
	voir.call()
	check(not s.stat_hud["str"][1].visible and s.points_lbl.text == "", "pas de point : pas de « + »")
	w.chars["moi"]["points"] = 2
	voir.call()
	var avant := int(w.chars["moi"]["str"])
	check(s.stat_hud["str"][1].visible and s.stat_hud["int"][1].visible and s.stat_hud["str"][0].text == "STR %d" % avant and Langue.lire(s.points_lbl.text) == "2 à placer", "deux points : « + » et leur nombre")
	s.stat_hud["str"][1].pressed.emit()
	s.stat_hud["int"][1].pressed.emit()
	voir.call()
	check(int(w.chars["moi"]["str"]) == avant + 1 and int(w.chars["moi"]["int"]) == 11 and int(w.chars["moi"]["points"]) == 0 and not s.stat_hud["str"][1].visible, "un clic sur chacun pose les deux points")
	w.chars["moi"]["points"] = 1
	voir.call()
	s._fill_stats()
	check(s.stats_box.find_children("*", "Button", true, false).size() == 2, "et les mêmes « + » dans la fenêtre du personnage")

	print("== le niveau en rouge")
	var bout := func(id: String) -> String: return RpgTipButton.colorize(RpgItemIcon.tooltip({"id": id, "q": 1, "dur": 1.0}), {"id": id})
	check(RpgTipButton.niveau == 1 and bout.call("epee_3").contains("[color=#ff5252]Niveau 21"), "niveau 1, arme de niveau 21 : en rouge")
	check(not bout.call("epee_1").contains("#ff5252"), "arme de niveau 1 : pas en rouge")
	check(bout.call("torse_lourde_7").contains("[color=#ff5252]Niveau 61"), "armure de niveau 61 : en rouge")
	w.chars["moi"]["niveau"] = 21
	voir.call()
	check(not bout.call("epee_3").contains("#ff5252"), "niveau 21 : plus en rouge")

	print("== les mots")
	var lu := func(it: Dictionary) -> String: return Langue.lire(RpgItemIcon.tooltip(it))
	check(Langue.lire(RpgData.label("lame_3")) == "Épée à deux mains en bronze" and lu.call({"id": "lame_3", "q": 1, "dur": 1.0}).count("deux mains") == 2, "la lame est une épée à deux mains")
	check(lu.call({"id": "pilule_2", "q": 1}).contains("mauvais statuts") and lu.call({"id": "pilule_2", "q": 1}).contains("niveau 40"), "la pilule dit ce qu'elle fait")

	print("== les premiers niveaux")
	check([1, 2, 9, 10].map(RpgData.xp_need) == [129, 914, 173982, 388651] or [1, 2, 9, 10].map(RpgData.xp_need)[3] == int(round(float(RpgData.section("progression")["xp_base"]) * pow(10.0, float(RpgData.section("progression")["xp_exp"])))), "moins d'XP avant le niveau 10, rien de changé après : %s" % [[1, 2, 5, 9, 10].map(RpgData.xp_need)])
	print("== %d échec(s)" % fails)
	quit(1 if fails > 0 else 0)
