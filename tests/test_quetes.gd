extends SceneTree
## Les quêtes de l'histoire, sur la grande carte : chacune est prise, faite étape par étape et rendue.
## godot --headless --path . -s res://tests/test_quetes.gd [-- part/parts]     (ex. -- 1/4 : seulement le premier quart)

var fails := 0
var w
var e: RpgWorld.Ent
var c: Dictionary


func check(ok: bool, what: String) -> bool:
	if not ok:
		print("  FAIL " + what)
		fails += 1
	return ok


func _init() -> void:
	await process_frame
	var part := 1
	var parts := 1
	for a in OS.get_cmdline_user_args():
		if a.contains("/"):
			part = int(a.get_slice("/", 0))
			parts = int(a.get_slice("/", 1))
	w = load("res://scripts/rpg/monde_routes.gd").new()
	w.vm = RpgVM.new(w)
	w.setup()
	w.join(RpgWorld.new_character("p", "a", "P", "#ff0000", {}))
	e = w.pc("p")
	c = w.chars["p"]
	c["or"] = 0
	var toutes: Array = RpgData.section("quetes").keys().filter(func(q: String) -> bool:
		return RpgData.quest(q).has("fin") and not BlockDefs.BRIQUES.any(func(b: Array) -> bool: return b[0] == q))   # celles-la : test_briques.gd
	check(toutes.size() == 130, "130 quêtes de l'histoire (%d)" % toutes.size())
	if part == 1:
		_regles()
		_refus()
	var n := 0
	for i in toutes.size():
		if i % parts == part - 1:
			_quete(toutes[i])
			n += 1
	print("TESTS QUETES (%d quêtes): " % n + ("OK" if fails == 0 else "%d ECHEC(S)" % fails))
	quit(1 if fails > 0 else 0)


func _aller(p: Vector2) -> void:
	e.pos = p
	e.task = {"k": "idle"}
	e.path = []
	w._regrid(e)


func _chez(pnj: String) -> void:
	_aller(RpgQuetes.place(w, pnj) + Vector2(0, 24))


func _parler(pnj: String) -> Array:
	_chez(pnj)
	w._talk(e, w.ents[w.npc_ids[pnj]])
	for ev in _evenements():
		if str(ev.get("k", "")) == "npc":
			return ev.get("mots", [])
	return []


func _evenements() -> Array:
	var out: Array = []
	for m in w.view("p", 0).get("log", []):
		if str(m[2]) == "event":
			out.append(m[4])
	(w.logs["p"] as Array).clear()
	return out


func _attendre(pas := 6) -> void:
	for i in pas:
		e.hp = 1.0e9   # invulnérable : on teste les quêtes, pas les combats
		w.step()
		e.dead = false


func _tuer(m: RpgWorld.Ent) -> void:
	m.dmg_by[e.id] = m.hp_max
	w._die(m, e)


func _etat(q: String) -> Dictionary:
	return c["quetes"].get(q, {})


func _pret(q: String) -> void:
	var d := RpgData.quest(q)
	c["quetes"] = {}
	c["inv"].fill(null)
	c["metier"] = ""
	c["tenue"] = false
	c.erase("transport")
	if w.ents.has(e.cart):
		w._remove(w.ents[e.cart])
	e.cart = 0
	if d.get("apres") != null and str(d.get("apres", "")) != "":
		c["quetes"][str(d["apres"])] = {"etat": "finie"}
	c["niveau"] = maxi(int(d["niveau"]), 1)
	e.level = int(c["niveau"])
	e.dead = false
	e.hp = e.hp_max


func _quete(q: String) -> void:
	var avant := fails
	var d := RpgData.quest(q)
	_pret(q)
	_chez(str(d["pnj"]))
	check(w.quests_available("p").has(q), q + " : proposée")
	var err: String = w.command("p", {"k": "quest_accept", "q": q})
	if not check(err == "" and str(_etat(q).get("etat", "")) == "en_cours", q + " : acceptée " + err):
		return
	var etapes: Array = d.get("etapes", [d.get("objectif", {})])
	for i in etapes.size():
		var o: Dictionary = etapes[i]
		check(not w.quest_done("p", q), "%s.%d : pas déjà finie" % [q, i])
		check(int(_etat(q).get("e", 0)) == (i if d.has("etapes") else 0), "%s.%d : on est bien à cette étape" % [q, i])
		var s: Dictionary = RpgQuetes.suivi(w, e).get(q, {})
		check(not s.is_empty() and int(s["sur"]) >= 1, "%s.%d : suivi" % [q, i])
		_etape(q, i, o)
		var fini := int(_etat(q).get("e", 0)) == i + 1 if d.has("etapes") else bool(w.quest_done("p", q))
		if not check(fini, "%s.%d (%s) : étape faite %s" % [q, i, o["k"], _etat(q)]):
			return
	check(w.quests_ready("p").has(q), q + " : prête à rendre")
	var xp := int(c["xp"]) + int(c["niveau"]) * 1000000000
	var gold := int(c["or"])
	_chez(RpgQuetes.receveur(q))
	err = w.command("p", {"k": "quest_done", "q": q})
	check(err == "" and str(_etat(q).get("etat", "")) == "finie", q + " : rendue " + err)
	check(int(c["or"]) == gold + int(d["recompense"]["or"]), q + " : or reçu")
	check(int(c["niveau"]) >= 100 or int(c["xp"]) + int(c["niveau"]) * 1000000000 > xp, q + " : expérience reçue")
	for r in d["recompense"]["objets"]:
		check(w.count_item("p", str(r[0])) >= 1, "%s : %s reçu" % [q, r[0]])
	check(w.quete_run.is_empty(), q + " : rien ne reste dans le monde")
	for it in c["inv"]:
		check(it == null or not RpgQuetes.est_objet_de_quete(str(it["id"])), q + " : plus d'objet de quête dans le sac")
	if fails == avant:
		print("  ok   " + q)


func _etape(q: String, i: int, o: Dictionary) -> void:
	var n := int(o.get("n", 1))
	match str(o["k"]):
		"parler":
			var mots := _parler(str(o["pnj"]))
			check(not RpgData.quest(q).has("etapes") or mots.size() == 1, "%s.%d : il répond" % [q, i])
		"objet":
			w._add_item("p", {"id": str(o["objet"]), "q": n, "plus": 0, "rar": 0})
			if o.has("pnj"):
				_parler(str(o["pnj"]))
				check(w.count_item("p", str(o["objet"])) == 0, "%s.%d : objets donnés" % [q, i])
		"porter":
			if o.get("chercher", false):
				check(w.count_item("p", str(o["objet"])) == 0, "%s.%d : pas encore pris" % [q, i])
				_parler(str(o["de"]))
			check(w.count_item("p", str(o["objet"])) == 1, "%s.%d : objet dans le sac" % [q, i])
			var case: int = w.find_item("p", str(o["objet"]))
			w.command("p", {"k": "throw", "i": case})
			check(w.count_item("p", str(o["objet"])) == 1, "%s.%d : on ne le jette pas" % [q, i])
			_parler(str(o["pnj"]))
		"sol":
			_aller(RpgQuetes.place(w, str(o["lieu"])))
			_attendre()
			var choses: Dictionary = w.quete_run.get("p", {}).get(q, {}).get("choses", {}).duplicate()
			check(choses.size() == n, "%s.%d : %d choses au sol (%d)" % [q, i, n, choses.size()])
			for id in choses.values():
				var x: RpgWorld.Ent = w.ents[id]
				_aller(x.pos)
				var refus: String = w.command("p", {"k": "pickup", "t": id})
				_attendre(3)
				check(not w.ents.has(id), "%s.%d : ramassé %s K.O.=%s %s" % [q, i, refus, e.dead, w.tile_of(x.pos)])
		"tuer":
			if o.has("lieu"):
				_aller(RpgQuetes.place(w, str(o["lieu"])) + Vector2(0, 40))
				_attendre()
				var la: Array = w.quete_run.get("p", {}).get(q, {}).get("monstres", []).duplicate()
				check(la.size() == n, "%s.%d : %d gardiens (%d)" % [q, i, n, la.size()])
				for id in la:
					_tuer(w.ents[id])
			else:
				_aller(RpgQuetes.place(w, "flanelle"))
				var type := str(o.get("monstre", "loupiot"))
				if o.has("variante"):
					_tuer(RpgQuetes._monstre(w, e, type, e.pos, Vector2(60, 90)))
					check(int(_etat(q).get("n", 0)) == 0, "%s.%d : un petit ne compte pas" % [q, i])
				for k in n:
					_tuer(RpgQuetes._monstre(w, e, type, e.pos, Vector2(60, 90), str(o.get("variante", "normal"))))
		"bandits", "voler":
			if str(o["k"]) == "voler":
				c["metier"] = "voleur"
				c["tenue"] = true
			_aller(RpgQuetes.place(w, "zephyr"))
			for tour in 400:
				if int(_etat(q).get("n", 0)) >= n or w.quete_run.get("p", {}).is_empty() and tour > 60:
					break
				_aller(RpgQuetes.place(w, "zephyr") + Vector2(0, 250 if tour % 2 == 0 else -250))
				_attendre(5)
				var caisses := 0
				for id in w.quete_run.get("p", {}).get(q, {}).get("monstres", []).duplicate():
					if w.ents.has(id) and not w.ents[id].dead:
						_tuer(w.ents[id])
				if str(o["k"]) == "voler":
					for x: RpgWorld.Ent in w.near_ents(e.pos, 1):
						if x.kind == "drop" and w.is_goods(str(x.item["id"])):
							caisses += int(x.item["q"])
					if caisses >= n:
						c["transport"] = {"type": "transport_1", "vie": -1.0, "cargo": {}}
						w._spawn_cart(e)
						for x: RpgWorld.Ent in w.near_ents(e.pos, 1):
							if w.ents.has(x.id) and x.kind == "drop" and w.is_goods(str(x.item["id"])):
								check(w._load_crate(e, x) == "", q + " : caisse chargée")
						_chez("receleur")
						(w.ents[e.cart] as RpgWorld.Ent).pos = e.pos
						w._goods_sell(e, "")
						break
		"escorte":
			_aller(RpgQuetes.place(w, str(o["depart"])) + Vector2(0, 30))
			_attendre()
			var amis: Array = w.quete_run.get("p", {}).get(q, {}).get("amis", [])
			if not check(amis.size() == (o["groupe"] as Array).size(), "%s.%d : les compagnons sont là" % [q, i]):
				return
			var chef: RpgWorld.Ent = w.ents[amis[0]]
			var de: Vector2 = chef.pos
			var but: Vector2 = RpgQuetes.place(w, str(o["vers"]))
			for k in 40:
				w._walk(e, but, 10.0)
				_attendre(1)
			check(chef.pos.distance_to(de) > 100.0 or chef.pos.distance_to(e.pos) < 160.0, "%s.%d : ils suivent" % [q, i])
			w._talk(e, chef)
			_aller(e.pos + Vector2(4000, 0))
			_attendre()
			check(w.quete_run.get("p", {}).get(q, {}).get("amis", []).is_empty(), "%s.%d : semés, ils attendent" % [q, i])
			var p: Array = _etat(q).get("pos", [])
			_aller(Vector2(p[0], p[1]))
			_attendre()
			amis = w.quete_run.get("p", {}).get(q, {}).get("amis", [])
			check(not amis.is_empty(), "%s.%d : retrouvés" % [q, i])
			_aller(but)
			for id in amis:
				w.ents[id].pos = but
				w._regrid(w.ents[id])
			_attendre()
		"vagues":
			var lieu: Vector2 = RpgQuetes.place(w, str(o["lieu"]))
			_aller(lieu + Vector2(0, 40))
			_attendre()
			_aller(lieu + Vector2(0, 1400))
			_attendre()
			check(w.quete_run.get("p", {}).get(q, {}).get("monstres", []).is_empty(), "%s.%d : partir arrête la bataille" % [q, i])
			_aller(lieu + Vector2(0, 40))
			for tour in 60:
				if int(_etat(q).get("e", 0)) > i:
					break
				_attendre(10)
				_aller(lieu + Vector2(0, 40))
				for id in w.quete_run.get("p", {}).get(q, {}).get("monstres", []).duplicate():
					if w.ents.has(id) and not w.ents[id].dead:
						_tuer(w.ents[id])
		"lieu":
			_aller(RpgQuetes.place(w, str(o["lieu"])))
			_attendre()
		"choix":
			var l: Array = o["choix"]
			if o.get("ordre", false):
				var juste := range(l.size())
				var faux := juste.duplicate()
				faux.reverse()
				w.command("p", {"k": "quest_choix", "q": q, "c": faux})
				check(int(_etat(q).get("e", 0)) == i, "%s.%d : mauvais ordre refusé" % [q, i])
				w.command("p", {"k": "quest_choix", "q": q, "c": juste})
				return
			for k in l.size():
				if l[k].get("faux", false):
					w.command("p", {"k": "quest_choix", "q": q, "c": k})
					check(int(_etat(q).get("e", 0)) == i, "%s.%d : mauvaise réponse refusée" % [q, i])
			for k in l.size():
				if not l[k].get("faux", false):
					w.command("p", {"k": "quest_choix", "q": q, "c": k})
					return
		"vendre":
			c["metier"] = "marchand"
			c["tenue"] = true
			c["transport"] = {"type": "transport_1", "vie": -1.0, "cargo": {str(o["marchandise"]): n}}
			_chez("comptoir_" + str(o["ville"]).trim_prefix("ville_"))
			w._spawn_cart(e)
			(w.ents[e.cart] as RpgWorld.Ent).pos = e.pos
			check(w._goods_sell(e, "") == "", "%s.%d : vendu" % [q, i])
		_:
			for k in n:
				w._quest_progress(e, str(o["k"]))
	var temps: Dictionary = RpgQuetes.suivi(w, e).get(q, {})
	check(not temps.has("reste") or int(temps["reste"]) > 0, "%s.%d : chronomètre" % [q, i])


## Les règles sont complètes : chaque texte est un code connu dans les deux langues.
func _regles() -> void:
	for langue in ["fr", "en"]:
		var l: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://langues/%s.json" % langue))
		var manque := 0
		for q in RpgData.section("quetes"):
			var cle := "r.quetes.%s.label" % q
			if not l.has(cle):
				manque += 1
		check(manque == 0, "%s : %d quêtes sans titre" % [langue, manque])


func _refus() -> void:
	_pret("e1_1")
	_aller(RpgQuetes.place(w, "zephyr"))
	check(w.command("p", {"k": "quest_accept", "q": "e1_1"}) != "", "refusée loin du PNJ")
	_chez("maitre_quetes")
	w.command("p", {"k": "quest_accept", "q": "e1_1"})
	check(w.command("p", {"k": "quest_done", "q": "e1_1"}) != "", "pas rendue avant la fin")
	check(w.command("p", {"k": "quest_choix", "q": "e1_1", "c": 0}) != "", "pas de réponse quand il n'y a pas de question")
	w.command("p", {"k": "quest_drop", "q": "e1_1"})
	check(not c["quetes"].has("e1_1") and w.quete_run.is_empty(), "abandonnée")
	# le temps écoulé fait recommencer l'étape
	_pret("e1_5")
	_chez("flanelle")
	w.command("p", {"k": "quest_accept", "q": "e1_5"})
	_attendre()
	c["quetes"]["e1_5"]["reste"] = 0.2
	c["quetes"]["e1_5"]["faits"] = [0]
	c["quetes"]["e1_5"]["n"] = 1
	_attendre()
	check(int(c["quetes"]["e1_5"]["n"]) == 0 and float(c["quetes"]["e1_5"]["reste"]) > 500.0, "trop tard : l'étape recommence")
	_attendre()   # l'étape vient de recommencer : ses choses se reposent
	# les choses au sol ne sont vues que par leur joueur
	w.join(RpgWorld.new_character("z", "b", "Z", "#00ff00", {}))
	var z: RpgWorld.Ent = w.pc("z")
	z.pos = e.pos
	w._regrid(z)
	var vues := func(cid: String) -> int: return w.view(cid, 0)["e"].filter(func(r: Array) -> bool: return str(r[1]) == "drop").size()
	check(vues.call("p") > 0 and vues.call("z") == 0, "choses au sol personnelles")
	w.leave("z")
	w.command("p", {"k": "quest_drop", "q": "e1_5"})
	check(w.quete_run.is_empty(), "les choses partent avec la quête")
