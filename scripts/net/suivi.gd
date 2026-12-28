extends Node
## Serveur dédié : son état, écrit toutes les 5 secondes dans <data>/suivi/etat.json (qui est en ligne, avec quel jeu,
## et ce que consomme le serveur). Le site de suivi (dossier Rare-Earth-Online-telemetry) lit ce fichier.
## Rien ne part sur le réseau, rien ne change pour le jeu.
##
## Les cadeaux (objet, or, XP, SP) : le site dépose une demande dans <data>/suivi/demandes ; ici on la vérifie, puis on
## donne dès que le personnage est en jeu. La liste, avec ce qui a été donné, est dans <data>/suivi/cadeaux.json.
## Le personnage retient ce qu'il a reçu (c["cadeaux"]) : même si le serveur s'arrête au milieu, rien n'est donné deux fois.

const PAS := 5.0
const DELAI_3D := 10.0   # RERO dit « je suis la 3D » juste après être entré : avant ce délai, on ne tranche pas

const GARDER := 500      # cadeaux terminés gardés dans la liste
const PLUS_MAX := 15
const SCEAU_MAX := 3     # Seal of Sun
const PAS_DONNES := ["quete", "marchandise"]   # ces objets ne vont pas dans le sac n'importe comment

var dossier := ""
var _cadeaux: Array = []
var _t := 0.0
var _debut := Time.get_unix_time_from_system()
var _arrivee := {}       # connexion -> heure d'arrivée
var _entree := {}        # connexion -> [personnage, heure d'entrée dans le monde]
var _jeu := {}           # connexion -> "rero" ou "rero2d", une fois reconnu
var _avant := {}         # les compteurs de la fois d'avant


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dossier.path_join("demandes"))
	var chemin := dossier.path_join("cadeaux.json")
	if FileAccess.file_exists(chemin):
		var l: Variant = JSON.parse_string(FileAccess.get_file_as_string(chemin))
		if l is Array:
			_cadeaux = l


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = PAS
		_relever()
		_donner()
		_ecrire()


func _ecrire() -> void:
	var maintenant := Time.get_unix_time_from_system()
	var ici := multiplayer.get_peers()
	for d: Dictionary in [_arrivee, _entree, _jeu]:
		for pid: int in d.keys():
			if not ici.has(pid):
				d.erase(pid)
	var joueurs: Array = []
	for pid: int in ici:
		if not _arrivee.has(pid):
			_arrivee[pid] = maintenant
		if Net._peers.has(pid):
			joueurs.append(_joueur(pid, maintenant))
	var mondes: Array = []
	for wid: String in Net._rpg:
		var w: RpgWorld = Net._rpg[wid]["w"]
		mondes.append({"id": wid, "joueurs": w.pc_of.size(), "etres": w.ents.size()})
	var etat := {"heure": maintenant, "debut": _debut, "connexions": ici.size(), "joueurs": joueurs, "mondes": mondes,
		"mesures": _mesures(), "niveau_max": int(RpgData.num("progression", "niveau_max", 100)), "cadeaux": true}
	_enregistrer("etat.json", etat)


func _enregistrer(nom: String, valeur: Variant) -> bool:
	var tmp := dossier.path_join(nom + ".tmp")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(valeur))
	f.close()
	return DirAccess.rename_absolute(tmp, dossier.path_join(nom)) == OK


func _joueur(pid: int, maintenant: float) -> Dictionary:
	var p: Dictionary = Net._peers[pid]
	var langue_jeu: Array = Net._langue_de(pid)
	var jeu := str(langue_jeu[1])
	var salle: Dictionary = Net._rooms.get(str(p.get("room", "")), {})
	var eleve: Dictionary = (salle.get("students", {}) as Dictionary).get(str(p.get("key", "")), {})
	var out := {"compte": str(p.get("acc", "")), "nom": str(eleve.get("name", "")), "role": str(p.get("role", "")),
		"classe": str(p.get("room", "")), "langue": str(langue_jeu[0]), "depuis": int(_arrivee[pid]), "perso": null}
	if Net._rpg_peers.has(pid):
		var wid := str(Net._rpg_peers[pid]["wid"])
		var cid := str(Net._rpg_peers[pid]["cid"])
		var w: RpgWorld = Net._rpg[wid]["w"]
		if not _entree.has(pid) or str(_entree[pid][0]) != cid:
			_entree[pid] = [cid, maintenant]
		if jeu == "rero" and str(_jeu.get(pid, "")) != "rero":   # RERO et RERO 2D disent tous les deux « rero »
			if w.vue_3d.has(cid):
				_jeu[pid] = "rero"
			elif maintenant - float(_entree[pid][1]) >= DELAI_3D:
				_jeu[pid] = "rero2d"
		out["perso"] = _perso(w, wid, cid, int(_entree[pid][1]))
	else:
		_entree.erase(pid)
	out["jeu"] = str(_jeu.get(pid, "rero_inconnu")) if jeu == "rero" else jeu
	return out


func _perso(w: RpgWorld, wid: String, cid: String, depuis: int) -> Dictionary:
	var c: Dictionary = w.chars.get(cid, {})
	var lieu := ""
	var e := w.pc(cid)
	if e != null:
		var ville := w.town_at(e.pos)
		lieu = RpgData.label(ville) if ville != "" else str(w.region_at(e.pos).get("label", ""))
	return {"id": cid, "monde": wid, "nom": str(c.get("nom", "")), "niveau": RpgData.niveau_vu(c),
		"lieu": Langue.lire(lieu, "fr"), "depuis": depuis}


## Ce que consomme ce programme, et lui seul (sous Linux : /proc ; ailleurs on ne sait pas).
func _mesures() -> Dictionary:
	var m := {"cpu": null, "memoire": null, "recu": null, "envoye": null, "coeurs": OS.get_processor_count(),
		"tour_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1)}
	var stat := _lignes("/proc/self/stat")
	if stat.is_empty():
		return m
	var champs := stat[0].substr(stat[0].rfind(")") + 2).split(" ")
	for l in _lignes("/proc/self/status"):
		if l.begins_with("VmRSS:"):
			m["memoire"] = int(l.trim_prefix("VmRSS:").strip_edges().get_slice(" ", 0)) * 1024
	var recu := 0
	var envoye := 0
	for l in _lignes("/proc/net/dev"):
		var nom := l.get_slice(":", 0).strip_edges()
		if not l.contains(":") or nom == "lo":
			continue
		var n := l.get_slice(":", 1).split(" ", false)
		if n.size() >= 9:
			recu += int(n[0])
			envoye += int(n[8])
	var la := {"us": Time.get_ticks_usec(), "recu": recu, "envoye": envoye}
	if champs.size() > 12:
		la["cpu"] = int(champs[11]) + int(champs[12])   # temps de calcul, en centièmes de seconde
	if _avant.has("us") and la["us"] > _avant["us"]:
		var s := float(la["us"] - _avant["us"]) / 1000000.0
		if la.has("cpu") and _avant.has("cpu"):
			m["cpu"] = snappedf(float(la["cpu"] - _avant["cpu"]) / s, 0.1)   # % d'un cœur
		m["recu"] = int(maxi(0, recu - int(_avant["recu"])) / s)
		m["envoye"] = int(maxi(0, envoye - int(_avant["envoye"])) / s)
	_avant = la
	return m


static func _lignes(chemin: String) -> PackedStringArray:
	var out := PackedStringArray()
	var f: FileAccess = FileAccess.open(chemin, FileAccess.READ) if FileAccess.file_exists(chemin) else null
	while f != null and not f.eof_reached():
		out.append(f.get_line())
	return out


# ---------------------------------------------------------------- cadeaux

static func _attend(g: Dictionary) -> bool:
	return str(g.get("etat", "")) in ["attente", "partiel"]


## Prend les demandes du site. Un fichier n'est effacé qu'une fois la demande écrite dans la liste.
func _relever() -> void:
	var demandes := dossier.path_join("demandes")
	var lus: Array = []
	for nom in DirAccess.get_files_at(demandes):
		if not nom.ends_with(".json"):
			continue
		lus.append(nom)
		var id := nom.get_basename()
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(demandes.path_join(nom)))
		if d is Dictionary and not _cadeaux.any(func(g: Dictionary) -> bool: return str(g["id"]) == id):
			_cadeaux.append(_verifier(id, d))
	if lus.is_empty():
		return
	var finis := _cadeaux.filter(func(g: Dictionary) -> bool: return not _attend(g))
	for g: Dictionary in finis.slice(0, maxi(0, finis.size() - GARDER)):
		_cadeaux.erase(g)
	if _enregistrer("cadeaux.json", _cadeaux):
		for nom: String in lus:
			DirAccess.remove_absolute(demandes.path_join(nom))


## La demande remise au propre : montants bornés, objet connu.
func _verifier(id: String, d: Dictionary) -> Dictionary:
	var g := {"id": id, "monde": str(d.get("monde", "")).validate_filename(), "perso": str(d.get("perso", "")).validate_filename(),
		"nom": str(d.get("nom", "")).left(40), "quand": int(d.get("quand", 0)), "or": clampi(int(d.get("or", 0)), 0, 1000000000),
		"xp": clampi(int(d.get("xp", 0)), 0, 10000000000), "sp": clampi(int(d.get("sp", 0)), 0, 10000000),
		"objet": "", "q": 0, "plus": 0, "rar": 0, "donne": 0, "etat": "attente", "fin": 0}
	var objet := RpgData.item(str(d.get("objet", "")))
	if not objet.is_empty() and not PAS_DONNES.has(str(objet.get("type", ""))):
		g["objet"] = str(d["objet"])
		g["q"] = clampi(int(d.get("q", 1)), 1, 10000 if RpgData.stack_max(str(g["objet"])) > 1 else 30)
		if str(objet.get("type", "")) in ["arme", "armure", "bijou"]:
			g["plus"] = clampi(int(d.get("plus", 0)), 0, PLUS_MAX)
			g["rar"] = clampi(int(d.get("rar", 0)), 0, SCEAU_MAX)
	if g["objet"] == "" and int(g["or"]) + int(g["xp"]) + int(g["sp"]) <= 0:
		g["etat"] = "refuse"
		g["fin"] = int(Time.get_unix_time_from_system())
	return g


func _donner() -> void:
	for g: Dictionary in _cadeaux:
		if not _attend(g):
			continue
		var wid := str(g["monde"])
		var cid := str(g["perso"])
		var avant := [g["etat"], g["donne"]]
		if Net._rpg.has(wid) and (Net._rpg[wid]["w"] as RpgWorld).pc_of.has(cid):
			_appliquer(Net._rpg[wid]["w"], cid, g)
		elif cid == "" or not FileAccess.file_exists(Net._data_dir.path_join("rpg").path_join(wid).path_join("persos/%s.json" % cid)):
			g["etat"] = "refuse"   # personnage supprimé
			g["fin"] = int(Time.get_unix_time_from_system())
		if avant != [g["etat"], g["donne"]]:
			_enregistrer("cadeaux.json", _cadeaux)   # tout de suite : le cadeau suivant oublie celui-ci chez le personnage


## Le personnage est en jeu : or, XP et SP d'un coup, et autant d'objets que son sac peut en prendre. Le reste attend.
func _appliquer(w: RpgWorld, cid: String, g: Dictionary) -> void:
	var c: Dictionary = w.chars[cid]
	var e := w.pc(cid)
	if e == null:
		return
	if not c.get("cadeaux") is Dictionary:
		c["cadeaux"] = {}
	var recus: Dictionary = c["cadeaux"]
	var id := str(g["id"])
	var parts: Array = []
	var nouveau := not recus.has(id)
	if nouveau:
		recus[id] = 0
		if int(g["or"]) > 0:
			w._gold(cid, int(g["or"]), "+or cadeau")
			parts.append(Langue.m("jeu.or_2", [int(g["or"])]))
		if int(g["xp"]) > 0 or int(g["sp"]) > 0:
			w.gain_xp(e, int(g["xp"]), int(g["sp"]))
			if int(g["xp"]) > 0:
				parts.append(Langue.m("jeu.xp_3", [int(g["xp"])]))
			if int(g["sp"]) > 0:
				parts.append(Langue.m("jeu.sp", [int(g["sp"])]))
	var objet := str(g["objet"])
	var reste := int(g["q"]) - int(recus[id]) if objet != "" else 0
	var n := mini(reste, _place(w, cid, objet)) if reste > 0 else 0
	if n > 0:
		if int(g["rar"]) > 0:
			var mis := 0
			for i in n:   # un par un : chaque Seal of a son propre tirage
				mis += 1 - w._add_item(cid, _exemplaire(w, objet, 1, int(g["plus"]), int(g["rar"])))
			n = mis
		else:
			n -= w._add_item(cid, _exemplaire(w, objet, n, int(g["plus"]), 0))
		recus[id] = int(recus[id]) + n
		reste -= n
		parts.append("%d × %s" % [n, RpgData.label(objet)])
	if nouveau or n > 0:
		for k: String in recus.keys():   # les anciens cadeaux sont finis et notés dans la liste : plus besoin de les retenir
			if k != id and not _cadeaux.any(func(x: Dictionary) -> bool: return str(x["id"]) == k and _attend(x)):
				recus.erase(k)
		if w.store != null:
			w.store.save_char(c)   # avant la liste : si le serveur s'arrête entre les deux, rien n'est donné deux fois
		w.log_to(cid, Langue.m("jeu.cadeau") + " " + ", ".join(parts), "ok")
		w._fx(e.pos + Vector2(0, -64), Langue.m("jeu.cadeau"), "xp")
	g["donne"] = int(recus[id])
	g["etat"] = "partiel" if reste > 0 else "donne"
	if reste <= 0:
		g["fin"] = int(Time.get_unix_time_from_system())


## L'objet à donner. Un Seal of a ses stats et ses options tirées au hasard, comme sur un monstre (RpgWorld, butin).
static func _exemplaire(w: RpgWorld, id: String, q: int, plus: int, rar: int) -> Dictionary:
	var d := RpgData.item(id)
	var it := {"id": id, "q": q, "plus": plus, "rar": rar}
	if rar > 0:
		var en_plus := 1 if w.rng.randf() < float(RpgData.section("butin").get("option_en_plus", 0.0)) else 0
		RpgWorld.roll_options(it, rar + 1 + en_plus, w.rng)
		it["bs"] = RpgWorld.roll_base(d, rar, w.rng)
	if d.has("durabilite"):
		it["dur"] = RpgWorld.max_dur(it)
	return it


## Combien de ces objets le sac peut encore prendre (les piles entamées, les cases vides, et la case de la sacoche).
static func _place(w: RpgWorld, cid: String, id: String) -> int:
	var inv: Array = w._inv(cid)
	var pile := RpgData.stack_max(id)
	var sac := RpgWorld.bag_places()
	var out := 0
	for i in inv.size():
		if inv[i] == null:
			if i < sac or RpgWorld.slot_accepts(i, id):
				out += pile
		elif pile > 1 and str(inv[i]["id"]) == id:
			out += maxi(0, pile - int(inv[i]["q"]))
	return out
