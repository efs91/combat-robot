extends Node
## Les serveurs que l'on peut choisir avant de se connecter, et leur état. Chaque adresse garde ses propres comptes et personnages.
## S'il n'y en a qu'un, la page du choix n'apparaît pas. Dans Robot Combat, c'est seulement pour le jeu de rôle.

signal change   # l'état d'un serveur est arrivé

const LienRust := preload("res://scripts/net/lien_rust.gd")
## « entre » : le serveur où aller tout de suite après la connexion au compte.
const LISTE := [
	{"id": "nouveau", "nom": ["Nouveau serveur", "New server"], "adresse": "wss://jeu.rare-earth-road.fr/general", "entre": "jeu1"},
]
const REPONSE := 6.0            # secondes pour répondre
const ENCORE := 10.0            # puis on redemande

var _etats := {}                # id -> {ouvert, joueurs}
var _sondes := {}               # adresse -> [connexion, temps qui reste]
var _attente := 0.0


static func liste() -> Array:
	return LISTE


static func nom(s: Dictionary) -> String:
	return LienRust.phrase(s["nom"][0], s["nom"][1])


## Le dernier choisi, d'une partie à l'autre.
static func dernier() -> String:
	var c := ConfigFile.new()
	c.load(Net.SESSION)
	return str(c.get_value("session", "serveur", LISTE[0]["id"]))


static func retenir(s: Dictionary) -> void:
	var c := ConfigFile.new()
	c.load(Net.SESSION)
	c.set_value("session", "serveur", s["id"])
	c.save(Net.SESSION)


## « Nouveau serveur  ·  3 joueurs en jeu »
func texte(s: Dictionary) -> String:
	return "%s  ·  %s" % [nom(s), LienRust.etat(_etats[s["id"]]) if _etats.has(s["id"]) else "..."]


func ferme(s: Dictionary) -> bool:
	return _etats.has(s["id"]) and not _etats[s["id"]]["ouvert"]


func _process(delta: float) -> void:
	_attente -= delta
	if _attente <= 0.0:
		_attente = ENCORE
		if (get_parent() as Control).is_visible_in_tree():
			for s: Dictionary in liste():
				if not _sondes.has(s["adresse"]):
					_sondes[s["adresse"]] = [LienRust.Tuyau.new(s["adresse"]), REPONSE]
	for adresse: String in _sondes.keys():
		var t: LienRust.Tuyau = _sondes[adresse][0]
		_sondes[adresse][1] -= delta
		t.ws.poll()
		if t.ferme() or _sondes[adresse][1] <= 0.0:
			_noter(adresse, [])
		elif t.ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			if not adresse.ends_with(LienRust.FIN):
				_noter(adresse, [{"ouvert": true, "joueurs": -1}])   # l'ancien ne dit pas combien ils sont
				continue
			if not t.ouvert:
				t.ouvert = true
				t.dire("a_langue", [Langue.langue, Net.jeu])
				t.dire("a_serveurs")
			var m := t.lire()
			if not m.is_empty() and str(m[0]) == "s_serveurs":
				_noter(adresse, m[1])


## La réponse d'une adresse ; vide : elle ne répond pas.
func _noter(adresse: String, reponse: Array) -> void:
	(_sondes[adresse][0] as LienRust.Tuyau).ws.close()
	_sondes.erase(adresse)
	for s: Dictionary in liste():
		if s["adresse"] != adresse:
			continue
		var e := {"ouvert": false, "joueurs": -1}
		for r: Dictionary in reponse:
			if not s.has("entre") or str(r.get("id", "")) == s["entre"]:
				e = r
		_etats[s["id"]] = e
	change.emit()
