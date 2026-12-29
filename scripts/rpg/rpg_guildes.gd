extends RefCounted
## Guildes, côté serveur : création, invitation, niveau, dons de SP, coffre partagé. Les chiffres sont dans regles.json (« guilde »).
## Une guilde : {id, nom, chef, niveau, points (vers le niveau suivant), cree, uid, membres: {cid: {nom, niveau, points, sp, depuis}},
## coffre: [pages], or}. Elle est gardée dans <monde>/guildes/<id>.json ; c'est elle qui sait qui en est membre.
## Chargé par RpgWorld (RpgWorld.RpgGuildes). Tous les textes sont des codes de langue. Fichier commun à Robot Combat et Rare Earth Road Online : le garder identique.


static func regle(k: String, def := 0.0) -> float:
	return RpgData.num("guilde", k, def)


static func niveau_max() -> int:
	return int(regle("niveau_max", 100))


## Points pour passer du niveau n au suivant.
static func besoin(n: int) -> int:
	return int(round(regle("points_base", 3400) * pow(float(n), regle("points_exp", 1.5))))


## Pages du coffre à ce niveau : 1, puis une de plus tous les 20 niveaux, jusqu'à 5.
static func pages(niveau: int) -> int:
	return clampi(1 + niveau / int(regle("niveaux_par_page", 20)), 1, int(regle("pages_max", 5)))


# ============================================================ lire et garder

static func lire(w: RpgWorld) -> void:
	if w.guildes_lues:
		return
	w.guildes_lues = true
	if w.store == null:
		return
	for g: Dictionary in w.store.guildes():
		w.guildes[str(g["id"])] = g
		for cid in (g["membres"] as Dictionary).keys():
			w.guilde_de[str(cid)] = str(g["id"])
	for cid in w.guilde_de.keys():
		if not w.store.existe(cid):   # personnage supprimé
			oublier(w, cid)


## Ma guilde ({} : je n'en ai pas).
static func de(w: RpgWorld, cid: String) -> Dictionary:
	lire(w)
	return w.guildes.get(str(w.guilde_de.get(cid, "")), {})


## Le nom de sa guilde, affiché au-dessus du sien ("" : aucune).
static func nom(w: RpgWorld, cid: String) -> String:
	return str(de(w, cid).get("nom", ""))


## À écrire sur le disque : tout de suite, ou à la prochaine sauvegarde automatique (l'expérience qui monte à chaque combat).
static func noter(w: RpgWorld, g: Dictionary, vite := true) -> void:
	w.guildes_sales[str(g["id"])] = vite or bool(w.guildes_sales.get(str(g["id"]), false))


static func garder(w: RpgWorld, tout := false) -> void:
	for id in w.guildes_sales.keys():
		if not tout and not bool(w.guildes_sales[id]):
			continue
		w.guildes_sales.erase(id)
		if w.store == null:
			continue
		if w.guildes.has(id):
			w.store.save_guilde(w.guildes[id])
		else:
			w.store.delete_guilde(id)


static func dire(w: RpgWorld, g: Dictionary, txt: String, lvl := "ok") -> void:
	for cid in g["membres"]:
		var e := w.pc(str(cid))
		if e != null:
			w.tell(e, txt, lvl)


# ============================================================ créer, inviter, quitter

static func _pres(w: RpgWorld, e: RpgWorld.Ent) -> bool:
	return w.near_npc(e, "guilde") != null


## Le nom demandé, nettoyé ; "" s'il ne va pas.
static func nom_propre(t: String) -> String:
	t = Langue.brut(t).strip_edges()
	while t.contains("  "):
		t = t.replace("  ", " ")
	var r := RegEx.create_from_string("^[\\p{L}\\p{N}][\\p{L}\\p{N} '’-]*$")
	if t.length() < int(regle("nom_min", 3)) or t.length() > int(regle("nom_max", 20)) or r.search(t) == null:
		return ""
	return t


static func creer(w: RpgWorld, e: RpgWorld.Ent, demande: String) -> String:
	if not _pres(w, e):
		return w._err(e, Langue.m("jeu.guilde_pas_pres"))
	if not de(w, e.cid).is_empty():
		return w._err(e, Langue.m("jeu.guilde_deja"))
	var nom := nom_propre(demande)
	if nom == "":
		return w._err(e, Langue.m("jeu.guilde_nom", [int(regle("nom_min", 3)), int(regle("nom_max", 20))]))
	var refus: String = preload("res://scripts/net/noms.gd").refus(nom, str(w.langues.get(e.cid, Langue.DEFAUT)))
	if refus != "":
		return w._err(e, refus)
	for g in w.guildes.values():
		if str(g["nom"]).to_lower() == nom.to_lower():
			return w._err(e, Langue.m("jeu.guilde_nom_pris", [nom]))
	var prix := int(regle("prix", 10000))
	if int(w.chars[e.cid]["or"]) < prix:
		return w._err(e, Langue.m("jeu.guilde_trop_cher", [prix]))
	w._gold(e.cid, -prix, "guilde")
	var id := w.store.new_guilde_id() if w.store != null else "g%d" % (w.guildes.size() + 1)
	var g := {"id": id, "nom": nom, "chef": e.cid, "niveau": 1, "points": 0.0, "cree": Time.get_unix_time_from_system(), "uid": 1,
		"membres": {}, "coffre": [[]], "or": 0}
	w.guildes[id] = g
	_entrer(w, e, g)
	if w.store != null:
		w.store.journal(e.cid, "guilde creee", {"id": id, "nom": nom})
	w.tell(e, Langue.m("jeu.guilde_creee", [nom]), "ok")
	return ""


static func _entrer(w: RpgWorld, e: RpgWorld.Ent, g: Dictionary) -> void:
	g["membres"][e.cid] = {"nom": e.name, "niveau": RpgData.niveau_vu(w.chars[e.cid]), "points": 0.0, "sp": 0,
		"depuis": Time.get_unix_time_from_system()}
	w.guilde_de[e.cid] = str(g["id"])
	w.guilde_asks.erase(e.cid)
	e.gcoffre = 0
	w._dirty[e.cid] = true
	noter(w, g)


## Secondes à attendre avant de pouvoir rejoindre une guilde (0 : tout de suite).
static func attente(w: RpgWorld, cid: String) -> float:
	var parti := float(w.chars.get(cid, {}).get("guilde_quittee", 0.0))
	return maxf(0.0, parti + regle("attente", 86400) - Time.get_unix_time_from_system()) if parti > 0.0 else 0.0


## Pourquoi t ne peut pas rejoindre g ("" : il peut).
static func _refus(w: RpgWorld, t: RpgWorld.Ent, g: Dictionary) -> String:
	if not de(w, t.cid).is_empty():
		return Langue.m("jeu.guilde_a_deja", [t.name])
	if attente(w, t.cid) > 0.0:
		return Langue.m("jeu.guilde_attend", [t.name, ceili(attente(w, t.cid) / 3600.0)])
	if (g["membres"] as Dictionary).size() >= int(regle("membres_max", 50)):
		return Langue.m("jeu.guilde_pleine", [int(regle("membres_max", 50))])
	return ""


static func inviter(w: RpgWorld, e: RpgWorld.Ent, t: RpgWorld.Ent) -> String:
	if t == null or t.kind != "pc" or t == e:
		return w._err(e, Langue.m("jeu.il_faut_choisir_un_autre_2"))
	var g := de(w, e.cid)
	if g.is_empty():
		return w._err(e, Langue.m("jeu.guilde_aucune"))
	var non := _refus(w, t, g)
	if non != "":
		return w._err(e, non)
	w.guilde_asks[t.cid] = e.cid
	w.tell(e, Langue.m("jeu.invitation_envoyee_a", [t.name]), "info")
	w.tell(t, Langue.m("jeu.guilde_invite", [e.name, g["nom"]]), "ok")
	w.push_event(t.cid, {"k": "guilde", "from": e.name})
	return ""


static func accepter(w: RpgWorld, e: RpgWorld.Ent) -> String:
	var g := de(w, str(w.guilde_asks.get(e.cid, "")))
	w.guilde_asks.erase(e.cid)
	if g.is_empty():
		return w._err(e, Langue.m("jeu.cette_invitation_n_est_plus"))
	var non := _refus(w, e, g)
	if non != "":
		return w._err(e, non)
	_entrer(w, e, g)
	dire(w, g, Langue.m("jeu.guilde_rejoint", [e.name, g["nom"]]))
	return ""


static func refuser(w: RpgWorld, e: RpgWorld.Ent) -> String:
	var o := w.pc(str(w.guilde_asks.get(e.cid, "")))
	w.guilde_asks.erase(e.cid)
	if o != null:
		w.tell(o, Langue.m("jeu.guilde_refuse", [e.name]), "info")
	return ""


static func quitter(w: RpgWorld, e: RpgWorld.Ent) -> String:
	if not _pres(w, e):
		return w._err(e, Langue.m("jeu.guilde_pas_pres"))
	var g := de(w, e.cid)
	if g.is_empty():
		return w._err(e, Langue.m("jeu.guilde_aucune"))
	var reste := int(g.get("or", 0)) > 0 or (g["coffre"] as Array).any(func(p: Array) -> bool: return not p.is_empty())
	if reste and (g["membres"] as Dictionary).size() == 1:
		return w._err(e, Langue.m("jeu.guilde_coffre_a_vider"))   # le dernier parti, plus personne n'y aurait accès
	oublier(w, e.cid)
	w.chars[e.cid]["guilde_quittee"] = Time.get_unix_time_from_system()
	w._dirty[e.cid] = true
	w.tell(e, Langue.m("jeu.guilde_quittee", [g["nom"], roundi(regle("attente", 86400) / 3600.0)]), "ok")
	return ""


## Ce personnage n'est plus dans sa guilde (parti, ou supprimé). Le chef laisse sa place au plus ancien ; vide, la guilde disparaît.
static func oublier(w: RpgWorld, cid: String) -> void:
	var g := de(w, cid)
	w.guilde_de.erase(cid)
	if g.is_empty():
		return
	var m: Dictionary = g["membres"]
	var nom := str(m.get(cid, {}).get("nom", ""))
	m.erase(cid)
	if w.store != null:
		w.store.journal(cid, "guilde quittee", {"id": g["id"], "reste": m.size()})
	if m.is_empty():
		w.guildes.erase(str(g["id"]))
	else:
		dire(w, g, Langue.m("jeu.guilde_parti", [nom]), "info")
		if str(g["chef"]) == cid:
			var anciens := m.keys()
			anciens.sort_custom(func(a: Variant, b: Variant) -> bool: return float(m[a]["depuis"]) < float(m[b]["depuis"]))
			g["chef"] = str(anciens[0])
			dire(w, g, Langue.m("jeu.guilde_chef", [m[anciens[0]]["nom"]]))
	noter(w, g)


# ============================================================ points et niveau

## L'expérience gagnée par un membre : une petite part va aussi à sa guilde, sans rien lui prendre.
static func xp_gagnee(w: RpgWorld, e: RpgWorld.Ent, xp: int) -> void:
	var g := de(w, e.cid)
	if g.is_empty():
		return
	g["membres"][e.cid]["niveau"] = RpgData.niveau_vu(w.chars[e.cid])
	_ajouter(w, g, e.cid, xp * regle("part_xp", 0.02))


static func _ajouter(w: RpgWorld, g: Dictionary, cid: String, pts: float) -> void:
	if pts <= 0.0 or int(g["niveau"]) >= niveau_max():
		return
	g["membres"][cid]["points"] = float(g["membres"][cid]["points"]) + pts
	g["points"] = float(g["points"]) + pts
	var avant := int(g["niveau"])
	while int(g["niveau"]) < niveau_max() and float(g["points"]) >= besoin(int(g["niveau"])):
		g["points"] = float(g["points"]) - besoin(int(g["niveau"]))
		g["niveau"] = int(g["niveau"]) + 1
	if int(g["niveau"]) >= niveau_max():
		g["points"] = 0.0
	if int(g["niveau"]) > avant:
		dire(w, g, Langue.m("jeu.guilde_niveau", [g["nom"], int(g["niveau"])]))
		if pages(int(g["niveau"])) > pages(avant):
			dire(w, g, Langue.m("jeu.guilde_page", [pages(int(g["niveau"]))]))
	noter(w, g, int(g["niveau"]) > avant)


## Points de guilde pour 1 SP de ce personnage : le sixième de l'expérience qu'il lui faut pour gagner ce SP en chassant (x « points_par_sp »).
static func par_sp(c: Dictionary) -> int:
	var sp := RpgData.sp_pour({"niveau": c["niveau"], "xp": 0}, 1.0)   # SP pour 1 XP à ce niveau
	return maxi(1, roundi(regle("points_par_sp", 1.0) / 6.0 / sp)) if sp > 0.0 else 1


static func donner_sp(w: RpgWorld, e: RpgWorld.Ent, n: int) -> String:
	if not _pres(w, e):
		return w._err(e, Langue.m("jeu.guilde_pas_pres"))
	var g := de(w, e.cid)
	if g.is_empty():
		return w._err(e, Langue.m("jeu.guilde_aucune"))
	if int(g["niveau"]) >= niveau_max():
		return w._err(e, Langue.m("jeu.guilde_au_max"))
	var c: Dictionary = w.chars[e.cid]
	if n < 1 or n > int(c["sp"]):
		return w._err(e, Langue.m("jeu.guilde_sp_combien", [int(c["sp"])]))
	var vaut := par_sp(c)
	var reste := -float(g["points"])   # au niveau 100, plus rien ne servirait : on ne prend que ce qu'il faut
	for i in range(int(g["niveau"]), niveau_max()):
		reste += besoin(i)
	n = mini(n, ceili(reste / vaut))
	c["sp"] = int(c["sp"]) - n
	w._dirty[e.cid] = true
	g["membres"][e.cid]["sp"] = int(g["membres"][e.cid]["sp"]) + n
	if w.store != null:
		w.store.journal(e.cid, "guilde sp", {"id": g["id"], "sp": n})
	dire(w, g, Langue.m("jeu.guilde_sp", [e.name, n, n * vaut]))
	_ajouter(w, g, e.cid, n * vaut)
	noter(w, g)
	return ""


# ============================================================ coffre et vue

## Pourquoi je ne peux pas toucher au coffre de ma guilde ("" : je peux).
static func coffre_non(w: RpgWorld, e: RpgWorld.Ent) -> String:
	if not _pres(w, e):
		return Langue.m("jeu.guilde_pas_pres")
	return Langue.m("jeu.guilde_aucune") if de(w, e.cid).is_empty() else ""


static func nb_pages(w: RpgWorld, cid: String) -> int:
	var g := de(w, cid)
	return maxi(pages(int(g["niveau"])), (g["coffre"] as Array).size()) if not g.is_empty() else 0


static func page(w: RpgWorld, cid: String, p: int) -> Array:
	var l: Array = de(w, cid)["coffre"]
	while l.size() < nb_pages(w, cid):
		l.append([])
	return l[clampi(p, 0, l.size() - 1)]


## Mettre de l'or dans le coffre de ma guilde, ou en prendre.
static func bouger_or(w: RpgWorld, e: RpgWorld.Ent, n: int, prendre: bool) -> String:
	var non := coffre_non(w, e)
	if non != "":
		return w._err(e, non)
	var g := de(w, e.cid)
	var dispo := int(g.get("or", 0)) if prendre else int(w.chars[e.cid]["or"])
	if n < 1:
		return w._err(e, Langue.m("ecran.tape_un_nombre_de_pieces_d_or"))
	if n > dispo:
		return w._err(e, Langue.m("jeu.guilde_or_que" if prendre else "jeu.je_n_ai_que_pieces_d_or", [dispo]))
	g["or"] = int(g.get("or", 0)) + (-n if prendre else n)
	w._gold(e.cid, n if prendre else -n, "guilde %s or" % g["id"])
	w._dirty[e.cid] = true   # la guilde et le personnage sont sauvegardés ensemble
	noter(w, g)
	w.tell(e, Langue.m("jeu.guilde_or_pris" if prendre else "jeu.guilde_or_mis", [n]), "ok")
	return ""


## Ce que je vois de ma guilde ; pres : le maître de guilde est à côté, avec la liste des membres et le coffre.
static func vue(w: RpgWorld, e: RpgWorld.Ent, pres: bool) -> Dictionary:
	var g := de(w, e.cid)
	if g.is_empty():
		return {}
	var n := int(g["niveau"])
	var v := {"nom": g["nom"], "niveau": n, "points": int(g["points"]), "besoin": besoin(n) if n < niveau_max() else 0}
	if pres:
		var membres: Array = []
		for cid in g["membres"]:
			var m: Dictionary = g["membres"][cid]
			membres.append([m["nom"], int(m["niveau"]), int(m["points"]), w.pc_of.has(cid), str(g["chef"]) == str(cid)])
		membres.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
		v["membres"] = membres
		var nb := nb_pages(w, e.cid)
		v["or"] = int(g.get("or", 0))
		v["stock"] = page(w, e.cid, e.gcoffre)
		v["coffre"] = [clampi(e.gcoffre, 0, nb - 1), range(nb).map(func(p: int) -> int: return page(w, e.cid, p).size())]
	return v
