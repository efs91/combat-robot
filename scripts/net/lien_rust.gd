extends Node
## Le nouveau serveur, écrit en Rust (projet Rare-Earth-Road-Online-Server). Quand l'adresse finit par « /general », Net passe par ici :
## 1. le serveur général garde les comptes et donne la liste des serveurs ;
## 2. on entre dans le serveur choisi avec un ticket. Si c'est l'ancien, la suite passe par Godot comme avant.
## Un message : un octet (0 : tel quel, 1 : compressé, avec sa taille), puis [ordre, valeurs...]. Les ordres portent les noms des
## fonctions de Net : le reste du jeu ne voit pas la différence.

signal serveurs_changes          # la liste, ou celui que j'ai choisi
signal entre                     # je suis dans le serveur choisi
signal absent                    # un serveur ne répond pas ou ne me laisse pas entrer : peut-être une mise à jour (maintenance.gd)

const FIN := "/general"
const PATIENCE := 12.0           # secondes pour entrer dans un serveur
const REPONSE := 6.0             # secondes pour joindre le serveur général
const GROUPES := "robot"         # l'ancien serveur, pour les groupes de Robot Combat : on y entre avec le compte du serveur général
const ORDRES_GROUPES := ["a_join_class", "a_class_create", "a_invite", "a_exit_class"]

var serveurs: Array = []         # {id, nom, genre (rust | godot), ouvert, joueurs (-1 : inconnu)}
var choisi := {}                 # le serveur où je suis, ou bien où j'entre
var dedans := false
var voulu := ""                  # le serveur où entrer dès que mon compte est ouvert, sans montrer la liste
var groupes := {}                # ce que l'ancien serveur ajoute à mon compte : groupes, messages, professeur ou non
var sans_groupes := false        # il ne répond pas : le reste du jeu marche sans lui
var choix := false               # plusieurs adresses proposées avant la connexion (scripts/net/serveurs.gd)
var _general: Tuyau
var _jeu: Tuyau
var _attente := 0.0
var _monde: Monde
var _eleve: Array = []           # la demande d'un professeur, le temps que les deux serveurs se mettent d'accord


## Une connexion qui donne des messages entiers.
class Tuyau:
	var ws := WebSocketPeer.new()
	var ouvert := false

	func _init(adresse: String) -> void:
		ws.inbound_buffer_size = 8 * 1024 * 1024
		ws.outbound_buffer_size = 2 * 1024 * 1024
		ws.max_queued_packets = 8192
		ws.connect_to_url(adresse)

	func dire(ordre: String, args: Array = []) -> void:
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			var m := PackedByteArray([0])
			m.append_array(var_to_bytes([ordre] + args))
			ws.send(m)

	func ferme() -> bool:
		return ws.get_ready_state() == WebSocketPeer.STATE_CLOSED

	## Le prochain message, ou [] s'il n'y en a plus.
	func lire() -> Array:
		if ws.get_available_packet_count() == 0:
			return []
		var m := ws.get_packet()
		if m.size() < 2:
			return []
		var v: Variant = bytes_to_var(m.slice(1) if m[0] == 0 else m.slice(5).decompress(m.decode_u32(1), FileAccess.COMPRESSION_ZSTD))
		return v if v is Array and not v.is_empty() else ["?"]


## Ce que je vois. Le serveur n'envoie que ce qui change, secteur par secteur ; ici on refait la vue complète (RpgWorld.view).
class Monde:
	const X := 3
	const Y := 4
	const DRAPEAUX := 8
	const FACE := 9
	const RESERVE := 15   # par terre seulement : à qui c'est réservé, puis jusqu'à quand
	const ACTION := 15
	const DIRECTION := 17
	const COUP := 18
	const CHUTE := 19
	const CORPS := 26
	const BONUS := 28
	const GARDER := 1.5   # secondes : le jeu peut sauter une vue, pas un effet

	static var _n := 0

	var moi := ""         # mon personnage
	var lignes := {}      # id -> ligne, avec les heures du monde
	var ou := {}          # id -> secteur
	var numeros := {}     # secteur -> n° du dernier message
	var corps := {}       # n° -> morphologie 3D
	var fiche := {}       # mon personnage
	var perdu := false    # il manque un message : tout redemander
	var effets: Array = []   # dégâts, soins, compétences : le serveur ne les envoie qu'une fois
	var _neufs: Array = []
	var _pretes := {}     # id -> ligne donnée au jeu, tant qu'elle reste vraie
	var _jusqua := {}     # id -> heure où elle ne changera plus toute seule

	func secteur(m: Array) -> void:
		var s: int = m[1]
		if m[3]:
			for id: int in ou.keys():
				if ou[id] == s:
					_oublier(id)
			perdu = false
		elif int(m[2]) != int(numeros.get(s, -1)) + 1:
			perdu = true
			return
		numeros[s] = m[2]
		corps.merge(m[8], true)
		_neufs.append_array(m[9])
		for l: Array in m[4]:
			lignes[l[0]] = l
			ou[l[0]] = s
			_pretes.erase(l[0])
		var mv: PackedInt32Array = m[5]
		for i in range(0, mv.size(), 4):
			if lignes.has(mv[i]):
				var l: Array = lignes[mv[i]]
				l[X] = mv[i + 1] / 10.0
				l[Y] = mv[i + 2] / 10.0
				l[FACE] = 1.0 if mv[i + 3] & 1 else -1.0
				l[DIRECTION] = Vector2.from_angle((mv[i + 3] >> 1) / 10000.0)
				_pretes.erase(mv[i])
		for c: Array in m[6]:
			if lignes.has(c[0]):
				for i in range(1, c.size(), 2):
					lignes[c[0]][c[i]] = c[i + 1]
				_pretes.erase(c[0])
		for id: int in m[7]:
			if ou.get(id) == s:   # sinon il est déjà dans le secteur d'à côté
				_oublier(id)

	func _oublier(id: int) -> void:
		for d: Dictionary in [lignes, ou, _pretes, _jusqua]:
			d.erase(id)

	## Un effet arrive en liste, sans sa fin quand elle est vide : [x, y, texte, genre, 1 flèche + 2 calé, qui frappe, qui est touché, compétence].
	static func _effet(l: Array, t: float) -> Dictionary:
		_n += 1
		var f := {"id": _n, "t": t, "x": float(l[0]), "y": float(l[1]), "txt": l[2], "k": l[3]}
		if l.size() > 4 and l[4] & 1:
			f["arc"] = true
		if l.size() > 4 and l[4] & 2:
			f["cale"] = true
		if l.size() > 5 and l[5] != 0:
			f.merge({"a": l[5], "v": l[6]})
		if l.size() > 7:
			var s: Array = l[7]
			f["skill"] = {"id": s[0], "from": s[2], "at": s[3], "follow": s[4], "links": s[5]}
			if s[1] != "":
				f["skill"]["sid"] = s[1]
		return f

	## Ma partie : [_, heure, moi, ce qui change dans ma fiche, messages, secteurs regardés (null : les mêmes)].
	func vue(m: Array) -> Dictionary:
		if m[5] != null:
			for s: int in numeros.keys():
				if not m[5].has(s):
					numeros.erase(s)
			for id: int in ou.keys():
				if not numeros.has(ou[id]):
					_oublier(id)
		if not (m[3] as Dictionary).is_empty():
			fiche = fiche.duplicate()   # le jeu a peut-être gardé celle d'avant
			fiche.merge(m[3], true)
		var t: float = m[1]
		var e: Array = []
		for id: int in lignes:
			if not _pretes.has(id) or t < float(_jusqua.get(id, 0.0)):
				_pretes[id] = _ligne(id, lignes[id], t)
			e.append(_pretes[id])
		for x: Array in fiche.get("choses", []):   # à trouver pour une quête : lui seul les voit
			e.append([x[0], "drop", x[1], x[2], x[3], 1.0, 1.0, 1, 8, 1.0, "", x[4], "#ffffff", "normal", 0])
		if corps.size() > 300:
			var vus := {}
			for l: Array in e:
				if l.size() > CORPS and corps.has(l[CORPS]):
					vus[l[CORPS]] = corps[l[CORPS]]
			corps = vus
		effets = effets.filter(func(f: Dictionary) -> bool: return t - f["t"] < GARDER) + _neufs.map(_effet.bind(t))
		_neufs = []
		var c := fiche
		var fins := ["retour", "repaire", "protege"].filter(func(k: String) -> bool: return fiche[k] > 0.0)
		if not c["recharges"].is_empty() or not c["buffs"].is_empty() or not fins.is_empty():
			c = fiche.duplicate()
			for k: String in fins:
				c[k] = maxf(0.05, fiche[k] - t)
			c["recharges"] = {}
			for k: String in fiche["recharges"]:
				if fiche["recharges"][k] > t:
					c["recharges"][k] = snappedf(fiche["recharges"][k] - t, 0.1)
			c["buffs"] = {}
			for k: String in fiche["buffs"]:
				c["buffs"][k] = [fiche["buffs"][k][0], snappedf(maxf(fiche["buffs"][k][1] - t, 0.0), 0.1)]
		return {"t": t, "me": m[2], "e": e, "fx": effets, "log": m[4], "corps": corps, "c": c}

	## Les heures du monde deviennent des durées.
	func _ligne(id: int, l: Array, t: float) -> Array:
		var r := l.duplicate()
		if r[1] == "drop":
			r[DRAPEAUX] = 8 if r[RESERVE] == "" or r[RESERVE] == moi or t >= r[RESERVE + 1] else 0
			_jusqua[id] = r[RESERVE + 1] + 0.1
			r.resize(RESERVE)
		if r.size() > CHUTE:
			_jusqua[id] = maxf(float(r[ACTION]) + 0.45, maxf(float(r[COUP]) + 0.30, float(r[CHUTE]) + 0.45)) + 0.1
			r[ACTION] = minf(t - float(r[ACTION]), 0.45)
			r[COUP] = minf(t - float(r[COUP]), 0.30)
			r[CHUTE] = minf(t - float(r[CHUTE]), 0.45)
			var f := 25 if r.size() > BONUS else 20   # la fin des états : pas à la même place pour un joueur et un monstre
			if not (r[f] as Dictionary).is_empty():
				var fins := {}
				for k: String in r[f]:
					fins[k] = maxf(snappedf(float(r[f][k]) - t, 0.1), 0.0)
					_jusqua[id] = maxf(_jusqua[id], float(r[f][k]) + 0.1)
				r[f] = fins
			if r.size() > BONUS and not (r[BONUS] as Array).is_empty():
				r[BONUS] = r[BONUS].map(func(b: Array) -> Array: return [b[0], maxi(ceili(b[1] - t), 0), b[2]])
				for b: Array in l[BONUS]:
					_jusqua[id] = maxf(_jusqua[id], float(b[1]) + 0.1)
		return r


## Ces phrases n'ont pas de code dans langues/ : un code de plus, et le serveur en ligne refuserait le jeu.
static func phrase(fr: String, en: String) -> String:
	return fr if Langue.langue == "fr" else en


## « ouvert », « 3 joueurs en jeu » ou « fermé pour le moment »
static func etat(s: Dictionary) -> String:
	if not s["ouvert"]:
		return phrase("fermé pour le moment", "closed for now")
	var j := int(s["joueurs"])
	if j < 0:
		return phrase("ouvert", "open")
	return phrase("%d joueur en jeu" if j < 2 else "%d joueurs en jeu", "%d player in game" if j == 1 else "%d players in game") % j


## Est-ce que je passe par le serveur général ?
func actif() -> bool:
	return _general != null


## Il ne répond plus ? Il peut redémarrer pendant que je joue.
func general_perdu() -> bool:
	return _general == null or _general.ferme()


## Mon compte est ouvert, et mon serveur choisi si l'on passe par le serveur général : place aux personnages.
func pret() -> bool:
	return not Net.account.is_empty() and (not actif() or dedans)


## Est-ce que je suis (ou j'entre) dans le serveur des groupes ?
func aux_groupes() -> bool:
	return actif() and str(choisi.get("id", "")) == GROUPES


func plusieurs() -> bool:
	return choix or serveurs.size() > 1


func ouvrir(adresse: String) -> void:
	fermer()
	_attente = REPONSE
	_general = Tuyau.new(adresse)


func fermer() -> void:
	sortir()
	if _general != null:
		_general.ws.close()
	_general = null
	serveurs = []
	voulu = ""


## Quitte le serveur de jeu, sans se déconnecter de son compte.
func sortir() -> void:
	if _jeu != null:
		_jeu.ws.close()
	_jeu = null
	_monde = null
	if str(choisi.get("genre", "")) == "godot" and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	choisi = {}
	groupes = {}
	sans_groupes = false
	_eleve = []
	dedans = false


func choisir(id: String) -> void:
	sortir()
	choisi = {"id": id}
	_attente = PATIENCE
	_general.dire("a_entrer", [id])
	serveurs_changes.emit()


func rafraichir() -> void:
	if _general != null:
		_general.dire("a_serveurs")


## Envoie un ordre là où il faut. Faux : il est pour l'ancien serveur, par Godot.
func dire(ordre: String, args: Array) -> bool:
	if ordre in ORDRES_GROUPES:
		return false
	if ordre in ["a_create_student", "a_member_password"]:   # le groupe est là-bas, le compte ici : il faut l'accord des deux
		if aux_groupes() and dedans:
			_eleve = [ordre] + args
			Net.rpc_id(1, "a_member_password", args[0], "" if ordre == "a_create_student" else str(args[1]), "")
		return true
	if ordre.begins_with("a_"):
		_general.dire(ordre, args)
		if ordre == "a_langue" and not serveurs.is_empty():
			rafraichir()   # leurs noms aussi
		if ordre != "a_langue" or not dedans:
			return true
	if _jeu != null:
		if ordre in ["c_rpg_join", "c_rpg_leave"]:
			_monde = null   # ce qui arrive encore est pour le personnage d'avant
		_jeu.dire(ordre, args)
		return true
	return not dedans


func _process(delta: float) -> void:
	if _general == null:
		return
	if not _general.ouvert:
		_attente -= delta
		if _attente <= 0.0:
			_general.ws.close(-1)   # il ne répond pas du tout
	_ecouter_general()
	if _jeu != null:
		_ecouter_jeu()
	if not choisi.is_empty() and not dedans:
		_attente -= delta
		if _attente <= 0.0:
			rater("")


func _ecouter_general() -> void:
	var g := _general
	g.ws.poll()
	if not g.ouvert and g.ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		g.ouvert = true
		Net._dire_langue()
		Net.link_ready.emit()
	while g == _general:
		var m := g.lire()
		if m.is_empty():
			break
		match str(m[0]):
			"s_serveurs":
				serveurs = m[1]
				if voulu != "":
					var id := voulu
					voulu = ""
					choisir(id)
				else:
					serveurs_changes.emit()
			"s_entree":
				if str(m[1]["id"]) == str(choisi.get("id", "")):
					_entrer(m[1])
			"s_eleve":   # le compte de l'élève est créé : son ticket le met dans le groupe
				if aux_groupes() and dedans and not _eleve.is_empty():
					Net.rpc_id(1, "a_create_student", _eleve[1], str(m[1]), "", "")
			"s_auth", "s_account":
				if str(m[0]) == "s_auth" and str(m[1]) == "error" and not choisi.is_empty() and not dedans and not aux_groupes():
					sortir()   # ce serveur est fermé
					serveurs_changes.emit()
					absent.emit.call_deferred()
				Net.callv(m[0], m.slice(1))
	if g == _general and g.ferme() and not dedans:
		# En jeu, on n'a plus besoin de lui : il peut redémarrer sans déranger personne.
		if g.ouvert:
			Net.server_silent()
		else:
			Net._on_connection_failed()
		absent.emit()


func _entrer(e: Dictionary) -> void:
	choisi = e
	if str(e["adresse"]) == "":   # il ne le connaît pas
		rater("")
		return
	if str(e["genre"]) == "rust":
		_jeu = Tuyau.new(e["adresse"])
		return
	var peer := Net._new_peer()
	if peer.create_client(e["adresse"]) != OK:
		rater("")
		return
	multiplayer.multiplayer_peer = peer


## Connecté à l'ancien serveur : le ticket sert de jeton.
func ancien_ouvert() -> void:
	Net.rpc_id(1, "a_langue", Langue.langue, Net.jeu)
	Net.rpc_id(1, "a_token", str(choisi.get("ticket", "")))


## L'ancien serveur a répondu au ticket.
func ancien_repond(oui: bool) -> void:
	if oui:
		_dedans()
	else:
		rater("")


## L'ancien serveur confirme que ce groupe, ou cet élève, est bien au professeur : le serveur général peut faire le reste.
func permis(billet: String) -> void:
	if _eleve.is_empty():
		return
	if _eleve[0] == "a_create_student":
		_general.dire("a_eleve", [billet, _eleve[2], _eleve[3], _eleve[4]])
	else:
		_general.dire("a_eleve_mdp", [billet, _eleve[3]])


func _dedans() -> void:
	dedans = true
	choisi.erase("ticket")
	entre.emit()


## Impossible d'entrer : on revient au choix du serveur.
func rater(pourquoi: String) -> void:
	if aux_groupes():
		sortir()
		sans_groupes = true
		serveurs_changes.emit()
		return
	sortir()
	var muet := pourquoi == ""
	if muet:
		pourquoi = phrase("Impossible d'entrer dans ce serveur. Réessaie dans un moment.", "Can't enter this server. Try again in a moment.")
	serveurs_changes.emit()
	Net.auth_step.emit("error", pourquoi)
	if muet:
		absent.emit()


func _ecouter_jeu() -> void:
	var j := _jeu
	j.ws.poll()
	if not j.ouvert and j.ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		j.ouvert = true
		j.dire("entrer", [str(choisi.get("ticket", ""))])
	while j == _jeu:
		var m := j.lire()
		if m.is_empty():
			break
		_recevoir(m)
	if j == _jeu and j.ferme():
		if dedans:
			Net.server_silent()
			absent.emit()
		else:
			rater("")


func _recevoir(m: Array) -> void:
	match str(m[0]):
		"s":
			if _monde != null:
				_monde.secteur(m)
		"p":
			if _monde != null:
				Net.s_rpg_view(_monde.vue(m))
				if _monde.perdu:
					_monde.perdu = false
					_jeu.dire("c_rpg_tout")
		"bienvenue":
			var v := Net.LinkNode.version().split("-")   # numéro, règles, fonctions réseau (l'ancien serveur seulement), textes
			if str(m[1]) == v[1] + "-" + v[3]:
				_dedans()
			else:
				print("Version du jeu : %s-%s, serveur : %s" % [v[1], v[3], m[1]])
				Net.link.outdated.emit()
		"refuse":
			rater("")
		"s_replaced":
			Net.link.replaced.emit()
		"s_rpg_joined":
			_monde = Monde.new()
			_monde.moi = str(m[1]["cid"])
			Net.s_rpg_joined(m[1])
		"s_rpg_chars", "s_rpg_sector", "s_rpg_error":
			Net.callv(m[0], m.slice(1))
