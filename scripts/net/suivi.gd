extends Node
## Serveur dédié : son état, écrit toutes les 5 secondes dans <data>/suivi/etat.json (qui est en ligne, avec quel jeu,
## et ce que consomme le serveur). Le site de suivi (dossier Rare-Earth-Online-telemetry) lit ce fichier.
## Rien ne part sur le réseau, rien ne change pour le jeu.

const PAS := 5.0
const DELAI_3D := 10.0   # RERO dit « je suis la 3D » juste après être entré : avant ce délai, on ne tranche pas

var dossier := ""
var _t := 0.0
var _debut := Time.get_unix_time_from_system()
var _arrivee := {}       # connexion -> heure d'arrivée
var _entree := {}        # connexion -> [personnage, heure d'entrée dans le monde]
var _jeu := {}           # connexion -> "rero" ou "rero2d", une fois reconnu
var _avant := {}         # les compteurs de la fois d'avant


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dossier)


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = PAS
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
		"mesures": _mesures(), "niveau_max": int(RpgData.num("progression", "niveau_max", 100))}
	var tmp := dossier.path_join("etat.json.tmp")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(etat))
	f.close()
	DirAccess.rename_absolute(tmp, dossier.path_join("etat.json"))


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
