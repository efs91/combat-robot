class_name RpgQuetes
extends RefCounted
## Quêtes à étapes, côté serveur. Une quête a soit un seul « objectif », soit des « etapes » à faire dans l'ordre (rpg/regles.json).
## Ce qui dure est dans la fiche du personnage : quetes[q] = {etat, e (étape), n (compteur), faits, reste (secondes), pris, pos}.
## Ce qui ne dure pas (objets au sol, compagnons, vagues de monstres) est dans RpgWorld.quete_run et se refabrique tout seul.
## Tous les textes sont des codes de langue. Fichier commun à Robot Combat et Rare Earth Road Online : le garder identique.

const PAS := 5                    # un passage toutes les 5 images de la simulation (0,5 s)
const VU := 1500.0                # distance à laquelle les choses d'une quête apparaissent (pixels)
const PERDU := 1500.0             # un compagnon trop loin s'arrête et attend là
const ABANDON := 1000.0           # on a quitté l'endroit qu'on défendait
const COMPAGNON := 1024           # drapeau d'une ligne de vue : ce PNJ m'accompagne
const FIN_LOIN := 1.0e12


# ============================================================ lire les règles

static func en_cours(w: RpgWorld, cid: String) -> Array:
	var out: Array = []
	var qs: Dictionary = w.chars[cid]["quetes"]
	for q in qs:
		if str(qs[q].get("etat", "")) == "en_cours" and not RpgData.quest(str(q)).is_empty():
			out.append(str(q))
	return out


## Ce qu'il faut faire maintenant ({} : toutes les étapes sont faites).
static func objectif(q: String, st: Dictionary) -> Dictionary:
	var d := RpgData.quest(q)
	if not d.has("etapes"):
		return d.get("objectif", {})
	var l: Array = d["etapes"]
	var i := int(st.get("e", 0))
	return l[i] if i < l.size() else {}


static func besoin(o: Dictionary) -> int:
	return int(o.get("n", 1))


## Où en est l'objectif en cours.
static func compte(inv: Array, o: Dictionary, st: Dictionary) -> int:
	if str(o.get("k", "")) == "objet":
		return mini(RpgWorld.count_in(inv, str(o["objet"])), besoin(o))
	return mini(int(st.get("n", 0)), besoin(o))


## Celui qui reçoit la quête finie (d'habitude, celui qui l'a donnée).
static func receveur(q: String) -> String:
	var d := RpgData.quest(q)
	return str(d.get("rend", d.get("pnj", "")))


## Position d'un lieu : un PNJ, une ville, ou un endroit de la section « lieux ».
static func place(w: RpgWorld, id: String) -> Vector2:
	if w.npc_ids.has(id):
		return (w.ents[w.npc_ids[id]] as RpgWorld.Ent).pos
	var t := w.map_town(id)
	if not t.is_empty():
		return w._center(Vector2i(int(t["x"]), int(t["y"])))
	return w.lieux.get(id, Vector2.INF)


static func nom_lieu(id: String) -> String:
	var d: Dictionary = RpgData.section("lieux").get(id, {})
	if not d.is_empty():
		return str(d["label"])
	return RpgData.label(id)


## Le repaire n'est marqué nulle part : c'est au joueur de le trouver.
static func cache(id: String) -> bool:
	var d := RpgData.npc(id)
	return d.get("cache", false) or d.get("repaire", false)


## Certaines quêtes donnent le droit d'aller au repaire sans être voleur.
static func invite_au_repaire(w: RpgWorld, cid: String) -> bool:
	return (w.chars[cid]["quetes"] as Dictionary).keys().any(func(q: Variant) -> bool: return RpgData.quest(str(q)).get("repaire", false))


## Un objet qui ne quitte pas mon sac : ceux des quêtes, et le parchemin de refonte offert (« lie »).
static func est_objet_de_quete(id: String) -> bool:
	return str(RpgData.item(id).get("type", "")) == "quete" or RpgData.item(id).get("lie", false)


# ============================================================ avancer

## Le compteur de l'étape monte. Renvoie la réplique si l'étape est finie.
static func avancer(w: RpgWorld, e: RpgWorld.Ent, q: String, par := 1) -> String:
	var st: Dictionary = w.chars[e.cid]["quetes"][q]
	var o := objectif(q, st)
	if o.is_empty():
		return ""
	var avant := int(st.get("n", 0))
	if avant >= besoin(o):
		return ""
	w._dirty[e.cid] = true
	st["n"] = mini(avant + par, besoin(o))
	if int(st["n"]) < besoin(o):
		return ""
	if RpgData.quest(q).has("etapes"):
		return _etape_finie(w, e, q, st, o)
	annoncer(w, e, q, o, {})
	_prete(w, e, q)
	return ""


## Ce qui vient d'être fait s'affiche en grand à l'écran, avec un son. « suite » : l'étape suivante ({} : la quête est finie).
static func annoncer(w: RpgWorld, e: RpgWorld.Ent, q: String, fait: Dictionary, suite: Dictionary) -> void:
	w.push_event(e.cid, {"k": "etape", "q": q, "fait": str(fait.get("texte", "")), "suite": str(suite.get("texte", ""))})


static func _prete(w: RpgWorld, e: RpgWorld.Ent, q: String) -> void:
	w.tell(e, Langue.m("jeu.quete_terminee_va_voir", [RpgData.label(q), RpgData.label(receveur(q))]), "ok")
	if w.vm != null:
		w.vm.fire(e, "ev_quest", {})


static func _etape_finie(w: RpgWorld, e: RpgWorld.Ent, q: String, st: Dictionary, o: Dictionary) -> String:
	ranger(w, e.cid, q)
	if str(o["k"]) == "porter":
		_reprendre(w, e.cid, str(o["objet"]))
	st["e"] = int(st.get("e", 0)) + 1
	st["n"] = 0
	for k in ["faits", "reste", "pris", "pos"]:
		st.erase(k)
	w._dirty[e.cid] = true
	for d in o.get("donne", []):
		if w._add_item(e.cid, {"id": str(d[0]), "q": int(d[1]), "plus": 0, "rar": 0}) > 0:
			w._drop(e.pos, {"id": str(d[0]), "q": int(d[1]), "plus": 0, "rar": 0}, e.cid)
	var mot := str(o.get("reponse", ""))
	var suite := objectif(q, st)
	annoncer(w, e, q, o, suite)
	if suite.is_empty():
		_prete(w, e, q)
	else:
		commencer(w, e, q)
		w.tell(e, Langue.m("jeu.quete_etape", [RpgData.label(q), str(suite.get("texte", ""))]), "ok")
	return mot


## Prépare l'étape en cours (chronomètre, objet à porter).
static func commencer(w: RpgWorld, e: RpgWorld.Ent, q: String) -> void:
	var st: Dictionary = w.chars[e.cid]["quetes"][q]
	var o := objectif(q, st)
	if o.is_empty():
		return
	if str(o["k"]) == "porter":
		st["pris"] = not o.get("chercher", false)
		if st["pris"]:
			_donner(w, e, str(o["objet"]))
	if o.has("min") and bool(st.get("pris", true)):
		st["reste"] = float(o["min"]) * 60.0


static func _donner(w: RpgWorld, e: RpgWorld.Ent, id: String, dire := true) -> void:
	if w.count_item(e.cid, id) == 0 and w._add_item(e.cid, {"id": id, "q": 1, "plus": 0, "rar": 0}) > 0 and dire:
		w.tell(e, Langue.m("jeu.quete_sac_plein", [RpgData.label(id)]), "warn")


static func _reprendre(w: RpgWorld, cid: String, id: String) -> void:
	var i := w.find_item(cid, id)
	if i >= 0:
		w._take(cid, i, w.count_item(cid, id))


## Prend n objets dans le sac, les moins précieux d'abord (une épée sans amélioration avant l'épée +5).
static func prendre(w: RpgWorld, cid: String, id: String, n: int) -> void:
	var cases: Array = []
	var inv := w._inv(cid)
	for i in inv.size():
		if inv[i] != null and str(inv[i]["id"]) == id:
			cases.append(i)
	cases.sort_custom(func(a: int, b: int) -> bool:
		return int(inv[a].get("plus", 0)) * 10 + int(inv[a].get("rar", 0)) < int(inv[b].get("plus", 0)) * 10 + int(inv[b].get("rar", 0)))
	for i: int in cases:
		if n <= 0:
			return
		var part := mini(n, int(inv[i]["q"]))
		w._take(cid, i, part)
		n -= part


# ============================================================ ce que fait le joueur

## Je parle à un PNJ (une étape par quête et par conversation). Renvoie [[quête, réplique]].
static func parler(w: RpgWorld, e: RpgWorld.Ent, pnj: String) -> Array:
	var out: Array = []
	for q: String in en_cours(w, e.cid):
		var st: Dictionary = w.chars[e.cid]["quetes"][q]
		var o := objectif(q, st)
		var k := str(o.get("k", ""))
		var ici := str(o.get("pnj", "")) == pnj
		var mot := ""
		if k == "parler" and ici:
			mot = avancer(w, e, q)
		elif k == "objet" and ici and o.has("reponse") and w.count_item(e.cid, str(o["objet"])) >= besoin(o):
			prendre(w, e.cid, str(o["objet"]), besoin(o))
			mot = avancer(w, e, q, besoin(o))
		elif k == "porter":
			if not st.get("pris", false):
				if str(o.get("de", "")) == pnj:
					st["pris"] = true
					w._dirty[e.cid] = true
					_donner(w, e, str(o["objet"]))
					if o.has("min"):
						st["reste"] = float(o["min"]) * 60.0
					mot = Langue.m("jeu.quete_tiens", [RpgData.label(str(o["objet"])), RpgData.label(str(o["pnj"]))])
			elif ici and w.count_item(e.cid, str(o["objet"])) > 0:
				mot = avancer(w, e, q)
		if mot != "":
			out.append([q, mot])
	return out


## Un monstre est battu.
static func battu(w: RpgWorld, e: RpgWorld.Ent, m: RpgWorld.Ent) -> void:
	for q: String in en_cours(w, e.cid):
		var o := objectif(q, w.chars[e.cid]["quetes"][q])
		var oui := false
		match str(o.get("k", "")):
			"tuer":
				var taille := str(o.get("variante", ""))
				oui = str(o.get("monstre", m.type)) == m.type \
					and (taille == "" or m.variant == taille or (taille == "champion" and m.variant == "geant"))
			"bandits":
				oui = m.type.begins_with("bandit_")
		if oui:
			raconter(w, e, q, avancer(w, e, q))


## Autres compteurs : programmes, alchimie, compétences.
static func progresser(w: RpgWorld, e: RpgWorld.Ent, quoi: String) -> void:
	for q: String in en_cours(w, e.cid):
		if str(objectif(q, w.chars[e.cid]["quetes"][q]).get("k", "")) == quoi:
			raconter(w, e, q, avancer(w, e, q))


## Des caisses sont vendues, au comptoir d'une ville ou au receleur.
static func vendu(w: RpgWorld, e: RpgWorld.Ent, marchandise: String, n: int, ou: String) -> void:
	for q: String in en_cours(w, e.cid):
		var o := objectif(q, w.chars[e.cid]["quetes"][q])
		var k := str(o.get("k", ""))
		if k == "voler" and ou == "receleur" or k == "vendre" and str(o["marchandise"]) == marchandise and str(o["ville"]) == ou:
			raconter(w, e, q, avancer(w, e, q, n))


## Une chose de quête ramassée, allumée, plantée... à l'endroit prévu.
static func ramasser(w: RpgWorld, e: RpgWorld.Ent, d: RpgWorld.Ent) -> String:
	var q := str(d.item.get("quete", ""))
	var st: Dictionary = w.chars[e.cid]["quetes"].get(q, {})
	var o := objectif(q, st) if not st.is_empty() else {}
	if d.cid != e.cid or str(o.get("k", "")) != "sol" or str(o["objet"]) != d.type:
		return Langue.m("jeu.l_objet_n_est_plus_la")
	var faits: Array = st.get("faits", [])
	faits.append(int(d.item["i"]))
	st["faits"] = faits
	w._fx(e.pos + Vector2(0, -24), Langue.m("jeu.quete_compte", [RpgData.label(d.type), faits.size(), besoin(o)]), "item")
	w._remove(d)
	raconter(w, e, q, avancer(w, e, q))
	return ""


## Réponse à une question ou à une énigme. c : le numéro choisi, ou la liste des numéros dans l'ordre.
static func choisir(w: RpgWorld, e: RpgWorld.Ent, q: String, c: Variant) -> String:
	var st: Dictionary = w.chars[e.cid]["quetes"].get(q, {})
	var o := objectif(q, st) if str(st.get("etat", "")) == "en_cours" else {}
	if str(o.get("k", "")) != "choix":
		return w._err(e, Langue.m("jeu.cette_quete_n_est_pas"))
	var l: Array = o["choix"]
	if o.get("ordre", false):
		var bien: bool = c is Array and (c as Array).size() == l.size()
		for i in l.size():
			bien = bien and (c[i] is int or c[i] is float) and int(c[i]) == i
		if not bien:
			raconter(w, e, q, Langue.m("jeu.quete_mauvais_ordre"))
			return ""
		raconter(w, e, q, avancer(w, e, q))
		return ""
	var i := int(c) if c is int or c is float else -1
	if i < 0 or i >= l.size():
		return w._err(e, Langue.m("jeu.cette_quete_n_est_pas"))
	var mot := str(l[i].get("reponse", ""))
	if l[i].get("faux", false):   # mauvaise réponse : on peut réessayer
		raconter(w, e, q, mot)
		return ""
	var fin := avancer(w, e, q)
	raconter(w, e, q, mot if mot != "" else fin)
	return ""


## Une phrase de l'histoire, montrée au joueur (hors d'une conversation).
static func raconter(w: RpgWorld, e: RpgWorld.Ent, q: String, mot: String) -> void:
	if mot != "":
		w.push_event(e.cid, {"k": "quete", "q": q, "txt": mot})


# ============================================================ ce qui se passe tout seul

static func _run(w: RpgWorld, cid: String, q: String) -> Dictionary:
	if not w.quete_run.has(cid):
		w.quete_run[cid] = {}
	if not w.quete_run[cid].has(q):
		w.quete_run[cid][q] = {}
	return w.quete_run[cid][q]


## Enlève du monde ce qui appartient à cette quête (toutes les quêtes si q est vide).
static func ranger(w: RpgWorld, cid: String, q := "") -> void:
	var runs: Dictionary = w.quete_run.get(cid, {})
	for k in runs.keys():
		if q != "" and k != q:
			continue
		for id in (runs[k].get("choses", {}) as Dictionary).values() + runs[k].get("amis", []) + runs[k].get("monstres", []):
			var o: RpgWorld.Ent = w.ents.get(int(id))
			if o != null and not o.dead:   # un monstre battu disparaît tout seul
				w._drop_aggro(o.id)
				w._remove(o)
		runs.erase(k)
	if runs.is_empty():
		w.quete_run.erase(cid)


static func abandonner(w: RpgWorld, cid: String, q: String) -> void:
	var st: Dictionary = w.chars[cid]["quetes"].get(q, {})
	if str(st.get("etat", "")) != "en_cours":
		return   # une quête finie ne s'abandonne pas (elle ne se refait pas)
	var o := objectif(q, st)
	ranger(w, cid, q)
	if str(o.get("k", "")) == "porter":
		_reprendre(w, cid, str(o["objet"]))
	(w.chars[cid]["quetes"] as Dictionary).erase(q)
	w._dirty[cid] = true


static func passage(w: RpgWorld, e: RpgWorld.Ent) -> void:
	for q: String in en_cours(w, e.cid):
		var st: Dictionary = w.chars[e.cid]["quetes"].get(q, {})
		var o := objectif(q, st)
		if o.is_empty():
			continue
		if st.has("reste"):
			st["reste"] = float(st["reste"]) - PAS * RpgWorld.DT
			if float(st["reste"]) <= 0.0:
				_trop_tard(w, e, q, st, o)
				continue
		match str(o.get("k", "")):
			"sol": _sol(w, e, q, st, o)
			"lieu":
				if not e.dead and e.pos.distance_to(place(w, str(o["lieu"]))) <= float(o.get("rayon", 5)) * w.tile:
					raconter(w, e, q, avancer(w, e, q))
			"porter":
				if st.get("pris", false):
					_donner(w, e, str(o["objet"]), false)   # sac plein au départ : dès qu'il y a une place
			"tuer":
				if o.has("lieu"):
					_gardiens(w, e, q, st, o)
			"bandits", "voler": _embuscade(w, e, q, st, o)
			"escorte": _escorte(w, e, q, st, o)
			"vagues": _vagues(w, e, q, st, o)


static func _trop_tard(w: RpgWorld, e: RpgWorld.Ent, q: String, st: Dictionary, o: Dictionary) -> void:
	ranger(w, e.cid, q)
	st["n"] = 0
	st.erase("faits")
	st.erase("pos")
	st["reste"] = float(o["min"]) * 60.0
	var mot := Langue.m("jeu.quete_trop_tard", [RpgData.label(q)])
	if str(o["k"]) == "porter" and o.has("de"):
		_reprendre(w, e.cid, str(o["objet"]))
		st["pris"] = false
		st.erase("reste")
		mot = Langue.m("jeu.quete_trop_tard_retourne", [RpgData.label(str(o["objet"])), RpgData.label(str(o["de"]))])
	w._dirty[e.cid] = true
	w.tell(e, mot, "bad")
	raconter(w, e, q, mot)


## Les choses à trouver : toujours aux mêmes endroits pour une étape, visibles seulement par ce joueur.
static func _sol(w: RpgWorld, e: RpgWorld.Ent, q: String, st: Dictionary, o: Dictionary) -> void:
	var run := _run(w, e.cid, q)
	var choses: Dictionary = run.get("choses", {})
	run["choses"] = choses
	var loin := e.pos.distance_to(place(w, str(o["lieu"]))) > VU
	var faits: Array = (st.get("faits", []) as Array).map(func(x: Variant) -> int: return int(x))
	if loin:
		if not choses.is_empty():
			ranger(w, e.cid, q)
		return
	var points := points_sol(w, q, int(st.get("e", 0)), o)
	for i in points.size():
		if faits.has(i) or w.ents.has(int(choses.get(i, 0))):
			continue
		var d := w._new_ent("drop", str(o["objet"]), points[i])
		d.cid = e.cid
		d.prio = e.cid
		d.expire = FIN_LOIN
		d.item = {"id": str(o["objet"]), "q": 1, "quete": q, "i": i}
		choses[i] = d.id


## Emplacements autour du lieu : accessibles à pied depuis lui, écartés les uns des autres, toujours les mêmes.
static func points_sol(w: RpgWorld, q: String, etape: int, o: Dictionary) -> Array:
	var cle := "%s|%d" % [q, etape]
	if w.quete_points.has(cle):
		return w.quete_points[cle]
	var centre := w._nearest_free(w.tile_of(place(w, str(o["lieu"]))))
	var rayon := int(o.get("rayon", 14))
	var cases: Array = []
	var vus := {centre: true}
	var file: Array = [centre]
	while not file.is_empty():
		var c: Vector2i = file.pop_front()
		cases.append(c)
		for v: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var p := c + v
			if not vus.has(p) and Vector2(p - centre).length() <= rayon and w.passable(p):
				vus[p] = true
				file.append(p)
	var r := RandomNumberGenerator.new()
	r.seed = hash(cle)
	var pris: Array = []
	var ecart := float(rayon) * 0.75
	while pris.size() < besoin(o) and not cases.is_empty():
		for essai in 80:
			var c: Vector2i = cases[r.randi_range(0, cases.size() - 1)]
			if c == centre and cases.size() > besoin(o) or pris.any(func(p: Vector2i) -> bool: return Vector2(p - c).length() < ecart):
				continue
			pris.append(c)
			if pris.size() >= besoin(o):
				break
		if ecart <= 0.0:
			break
		ecart = ecart - 1.0 if ecart > 1.0 else 0.0
	while pris.size() < besoin(o):   # endroit minuscule : plusieurs choses sur la même case
		pris.append(centre)
	w.quete_points[cle] = pris.map(func(c: Vector2i) -> Vector2: return w._center(c))
	return w.quete_points[cle]


static func _vivants(w: RpgWorld, ids: Array) -> Array:
	return ids.filter(func(id: int) -> bool:
		var m: RpgWorld.Ent = w.ents.get(id)
		return m != null and not m.dead)


## Un monstre de quête : il ne réapparaît pas, et s'en va avec la quête.
static func _monstre(w: RpgWorld, e: RpgWorld.Ent, type: String, centre: Vector2, ecart: Vector2, taille := "normal") -> RpgWorld.Ent:
	var d := RpgData.monster(type)
	var at := centre
	for essai in 12:
		at = centre + Vector2.from_angle(w.rng.randf() * TAU) * w.rng.randf_range(ecart.x, ecart.y)
		if w.passable(w.tile_of(at), true):
			break
	var c := w._nearest_free(w.tile_of(at), true)
	if d.is_empty() or c.x < 0:
		return null
	var v: Dictionary = RpgData.section("variantes").get(taille, {})
	var m := w._new_ent("mob", type, w._center(c))
	m.level = int(d["niveau"])
	m.variant = taille
	m.hp_max = float(d["vie"]) * float(v.get("vie", 1.0))
	m.hp = m.hp_max
	m.speed = float(d.get("vitesse", 80))
	m.name = str(d["label"])
	if str(v.get("label", "")) != "":
		m.name = Langue.m("jeu.variante", [d["label"], v["label"]])
	m.color = str(d.get("couleur", "#ffffff"))
	m.quete = e.cid
	return m


static func bandit_de_niveau(niveau: int) -> String:
	return "bandit_%d" % clampi(roundi(niveau / 5.0), 1, 20)


## Les champions qui gardent un endroit : ils apparaissent quand on approche.
static func _gardiens(w: RpgWorld, e: RpgWorld.Ent, q: String, st: Dictionary, o: Dictionary) -> void:
	var run := _run(w, e.cid, q)
	var la := _vivants(w, run.get("monstres", []))
	run["monstres"] = la
	var lieu := place(w, str(o["lieu"]))
	if e.dead or e.pos.distance_to(lieu) > VU * 0.6 or w.time < float(run.get("apres", 0.0)):
		return
	run["apres"] = w.time + 8.0   # tué par quelqu'un d'autre : un nouveau arrive
	for i in besoin(o) - int(st.get("n", 0)) - la.size():
		var m := _monstre(w, e, str(o["monstre"]), lieu, Vector2(90, 260), str(o.get("variante", "normal")))
		if m != null:
			la.append(m.id)


## Sur la route, des bandits attaquent celui qui les cherche. Étape « voler » : les gardes d'un convoi, avec leurs caisses.
static func _embuscade(w: RpgWorld, e: RpgWorld.Ent, q: String, st: Dictionary, o: Dictionary) -> void:
	var run := _run(w, e.cid, q)
	var la := _vivants(w, run.get("monstres", []))
	run["monstres"] = la
	var avant: Vector2 = run.get("ou", e.pos)
	run["ou"] = e.pos
	for id: int in la:   # semés : ils abandonnent
		var m: RpgWorld.Ent = w.ents[id]
		if m.pos.distance_to(e.pos) > VU:
			w._drop_aggro(m.id)
			w._remove(m)
	if e.dead or w.in_town(e.pos) or not _vivants(w, la).is_empty():
		return
	var vol := str(o["k"]) == "voler"
	if vol and w.job_of(e.cid) != "voleur":
		return
	if not run.has("route"):
		run["route"] = w.rng.randf_range(700.0, 1500.0)
	run["route"] = float(run["route"]) - minf(avant.distance_to(e.pos), 300.0)
	if float(run["route"]) > 0.0:
		return
	run.erase("route")
	var niveau := int(o.get("niveau", int(w.chars[e.cid]["niveau"])))
	la = []
	for i in mini(3, besoin(o) - int(st.get("n", 0))):
		var m := _monstre(w, e, bandit_de_niveau(niveau), e.pos, Vector2(240, 340))
		if m == null:
			continue
		m.target = e.id
		if vol:
			m.name = Langue.m("jeu.garde_du_convoi")
			m.caisses = 2
		la.append(m.id)
	run["monstres"] = la
	if not la.is_empty():
		w.tell(e, Langue.m("jeu.quete_convoi" if vol else "jeu.quete_bandits"), "bad")


## Le garde d'un convoi à l'étoile laisse tomber ses caisses.
static func caisses(w: RpgWorld, m: RpgWorld.Ent, killer: RpgWorld.Ent) -> void:
	var toutes: Array = []
	for id in RpgData.section("objets"):
		if RpgWorld.is_goods(str(id)):
			toutes.append(str(id))
	if m.caisses > 0 and not toutes.is_empty():
		w._drop(m.pos, {"id": toutes[w.rng.randi_range(0, toutes.size() - 1)], "q": m.caisses, "plus": 0, "rar": 0},
			killer.cid if killer != null and killer.kind == "pc" else m.quete)


## Accompagner quelqu'un : il suit, il attend si je m'éloigne, et l'étape est finie quand tout le monde est arrivé.
static func _escorte(w: RpgWorld, e: RpgWorld.Ent, q: String, st: Dictionary, o: Dictionary) -> void:
	var run := _run(w, e.cid, q)
	var amis := _vivants(w, run.get("amis", []))
	var nom := str(o.get("nom", RpgData.label(str(o["groupe"][0]))))
	var pos: Array = st.get("pos", [])
	var ici := Vector2(float(pos[0]), float(pos[1])) if pos.size() == 2 else place(w, str(o["depart"]))
	if amis.is_empty():
		if e.dead or e.pos.distance_to(ici) > VU * 0.5:
			return
		var i := 0
		for type in o["groupe"]:
			var c := w._nearest_free(w.tile_of(ici + Vector2(0, 42).rotated(i * 1.9)))
			var a := w._new_ent("npc", str(type), w._center(c) if c.x >= 0 else ici)
			a.owner = e.id
			a.name = nom if o["groupe"].size() == 1 else RpgData.label(str(type)) if o.get("noms", false) else nom
			a.hp = 1.0
			a.rang = i
			amis.append(a.id)
			i += 1
		run["amis"] = amis
		w.tell(e, Langue.m("jeu.quete_suit", [nom]), "ok")
	var chef: RpgWorld.Ent = w.ents[amis[0]]
	st["pos"] = [snappedf(chef.pos.x, 1.0), snappedf(chef.pos.y, 1.0)]
	if chef.pos.distance_to(e.pos) > PERDU:
		ranger(w, e.cid, q)
		w.tell(e, Langue.m("jeu.quete_attend", [nom]), "warn")
		return
	var vers := str(o["vers"])
	var arrive := w.town_at(e.pos) == vers and w.town_at(chef.pos) == vers if not w.map_town(vers).is_empty() \
		else chef.pos.distance_to(place(w, vers)) <= 9.0 * w.tile
	if arrive and not e.dead and chef.pos.distance_to(e.pos) < 700.0:
		raconter(w, e, q, avancer(w, e, q))
		return
	# la route n'est pas sûre
	var la := _vivants(w, run.get("monstres", []))
	run["monstres"] = la
	var avant: Vector2 = run.get("ou", e.pos)
	run["ou"] = e.pos
	if e.dead or w.in_town(e.pos) or not la.is_empty():
		return
	run["route"] = float(run.get("route", w.rng.randf_range(2500.0, 4000.0))) - minf(avant.distance_to(e.pos), 300.0)
	if float(run["route"]) > 0.0:
		return
	run.erase("route")
	for i in 2:
		var type := str(o.get("monstre", bandit_de_niveau(int(RpgData.quest(q).get("niveau", 1)))))
		var m := _monstre(w, e, type, e.pos, Vector2(240, 340))
		if m != null:
			m.target = e.id
			la.append(m.id)
	w.tell(e, Langue.m("jeu.quete_attaque", [nom]), "bad")


## Un compagnon marche derrière son guide (appelé à chaque image).
static func suivre(w: RpgWorld, a: RpgWorld.Ent) -> void:
	var e: RpgWorld.Ent = w.ents.get(a.owner)
	if e == null:
		w._remove(a)
		return
	var d := a.pos.distance_to(e.pos)
	var ecart := 62.0 + a.rang * 30.0
	a.speed = maxf(w.speed_of(e) * (1.0 if d < ecart + 90.0 else 1.25), 60.0)
	if e.dead or d <= ecart + 14.0 or d > PERDU:
		a.path = []
	else:
		w._walk(a, e.pos, ecart)


## Défendre un endroit : les vagues commencent quand j'arrive. Partir ou tomber K.O. fait tout recommencer.
static func _vagues(w: RpgWorld, e: RpgWorld.Ent, q: String, st: Dictionary, o: Dictionary) -> void:
	var run := _run(w, e.cid, q)
	var lieu := place(w, str(o["lieu"]))
	var la := _vivants(w, run.get("monstres", []))
	run["monstres"] = la
	var d := e.pos.distance_to(lieu)
	if e.dead or d > ABANDON:
		if run.get("lancee", false) or int(st.get("n", 0)) > 0:
			ranger(w, e.cid, q)
			st["n"] = 0
			w.tell(e, Langue.m("jeu.quete_defense_perdue", [nom_lieu(str(o["lieu"]))]), "bad")
		return
	if d > 420.0 and not run.get("lancee", false):
		return
	for x: RpgWorld.Ent in w.party_near(e):   # un ami de mon groupe défend déjà : c'est la même bataille
		if x != e and bool(w.quete_run.get(x.cid, {}).get(q, {}).get("lancee", false)) and not run.get("lancee", false):
			return
	if not la.is_empty():
		for id: int in la:
			var m: RpgWorld.Ent = w.ents[id]
			if m.target == 0:
				m.target = e.id
		return
	if run.get("lancee", false):
		run["lancee"] = false
		run["apres"] = w.time + 4.0
		var avec: Array = w.party_near(e)
		for x: RpgWorld.Ent in avec:
			var sx: Dictionary = w.chars[x.cid]["quetes"].get(q, {})
			if str(sx.get("etat", "")) == "en_cours" and int(sx.get("e", 0)) == int(st.get("e", 0)) and x != e:
				raconter(w, x, q, avancer(w, x, q))
		if int(st.get("n", 0)) + 1 < besoin(o):
			w.tell(e, Langue.m("jeu.quete_vague_finie", [int(st.get("n", 0)) + 1, besoin(o)]), "ok")
		raconter(w, e, q, avancer(w, e, q))
		return
	if w.time < float(run.get("apres", 0.0)):
		return
	var no := int(st.get("n", 0)) + 1
	run["lancee"] = true
	for i in int(o.get("nombre", 3)):
		var fort := no == besoin(o) and i == 0
		var m := _monstre(w, e, str(o["monstre"]), lieu, Vector2(250, 340), "champion" if fort else "normal")
		if m != null:
			m.home = lieu
			m.target = e.id
			la.append(m.id)
	run["monstres"] = la
	w.tell(e, Langue.m("jeu.quete_vague", [no, besoin(o)]), "bad")


# ============================================================ ce que voit le joueur

## Pour chaque quête en cours : où elle en est, et l'endroit où aller.
static func suivi(w: RpgWorld, e: RpgWorld.Ent) -> Dictionary:
	var out := {}
	for q: String in en_cours(w, e.cid):
		var st: Dictionary = w.chars[e.cid]["quetes"][q]
		var o := objectif(q, st)
		var row := {"n": compte(w._inv(e.cid), o, st), "sur": besoin(o)}
		var ou := Vector2.INF
		var k := str(o.get("k", ""))
		if w.quest_done(e.cid, q):
			ou = place(w, receveur(q))
			if cache(receveur(q)):
				ou = Vector2.INF
		elif cache(str(o.get("pnj", ""))):
			pass
		elif k == "porter" and not st.get("pris", false):
			ou = place(w, str(o.get("de", "")))
		elif k == "escorte":
			var suit: bool = not (w.quete_run.get(e.cid, {}).get(q, {}).get("amis", []) as Array).is_empty()
			row["suit"] = suit
			if suit:
				ou = place(w, str(o["vers"]))
			else:
				var pos: Array = st.get("pos", [])
				ou = Vector2(float(pos[0]), float(pos[1])) if pos.size() == 2 else place(w, str(o["depart"]))
		else:
			for c in ["pnj", "lieu", "ville"]:
				if o.has(c) and not ou.is_finite():
					ou = place(w, str(o[c]))
		if st.has("reste"):
			row["reste"] = ceili(float(st["reste"]))
		if ou.is_finite():
			row["x"] = roundf(ou.x)
			row["y"] = roundf(ou.y)
		out[q] = row
	return out


## Les quêtes d'un personnage, pour son écran : sans ce qui change à chaque instant (c'est dans suivi).
static func vues(quetes: Dictionary) -> Dictionary:
	var out := quetes.duplicate()
	for q in out:
		if out[q].has("reste") or out[q].has("pos"):
			out[q] = (out[q] as Dictionary).duplicate()
			out[q].erase("reste")
			out[q].erase("pos")
	return out


## Quêtes que je peux faire avancer en parlant à ce PNJ, d'après ma fiche (RpgWorld.view).
static func attendu(fiche: Dictionary, pnj: String) -> Array:
	var out: Array = []
	var miennes: Dictionary = fiche.get("quetes", {})
	for q: String in miennes:
		if str(miennes[q].get("etat", "")) != "en_cours":
			continue
		var o := objectif(q, miennes[q])
		var ici := str(o.get("pnj", "")) == pnj
		match str(o.get("k", "")):
			"parler":
				if ici and int(miennes[q].get("n", 0)) < 1:
					out.append(q)
			"porter":
				if ici if miennes[q].get("pris", false) else str(o.get("de", "")) == pnj:
					out.append(q)
			"objet":
				if ici and o.has("reponse") and RpgWorld.count_in(fiche.get("inv", []), str(o["objet"])) >= besoin(o):
					out.append(q)
	return out


## Le signe au-dessus d'un PNJ : "finie" (il m'attend), "nouvelle" (il a une quête pour moi), "en_cours" (j'ai une des siennes) ou "".
static func signe(fiche: Dictionary, pnj: String) -> String:
	if (fiche.get("pretes", []) as Array).any(func(q: Variant) -> bool: return receveur(str(q)) == pnj) or not attendu(fiche, pnj).is_empty():
		return "finie"
	var de_lui := func(q: Variant) -> bool: return str(RpgData.quest(str(q)).get("pnj", "")) == pnj
	if (fiche.get("dispo", []) as Array).any(de_lui):
		return "nouvelle"
	var miennes: Dictionary = fiche.get("quetes", {})
	for q: String in miennes:
		if str(miennes[q].get("etat", "")) == "en_cours" and de_lui.call(q):
			return "en_cours"
	return ""
