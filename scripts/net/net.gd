extends Node
## Autoload "Net" : reseau + logique du serveur.
##
## Roles :
##  - serveur  : fait tourner les parties (programme du maitre sur PC, ou serveur dedie --server)
##  - maitre   : voit les ecrans de tous les eleves, cree les groupes et les matchs
##  - eleve    : programme son robot, teste, joue
##  - hors ligne : un eleve seul, le serveur tourne dans son navigateur
##
## Tout passe par WebSocket (compatible navigateur / WebGL).

const Noms := preload("res://scripts/net/noms.gd")   # filtre des noms (serveur)
const LinkNode := preload("res://scripts/net/net_link.gd")
const Ticket := preload("res://scripts/net/ticket.gd")
const LienRust := preload("res://scripts/net/lien_rust.gd")   # nouveau serveur et choix du serveur

signal connected_ok
signal connection_failed(msg: String)
signal disconnected(msg: String)
signal outdated                            # ma version du jeu n'est pas celle du serveur
signal replaced                            # mon personnage vient d'entrer en jeu sur une autre connexion
signal error_msg(msg: String)
signal lobby_changed
signal program_changed(key: String)
signal ui_changed(key: String)
signal my_program_received(program: Array)
signal sim_started(mid: int)
signal sim_snapshot(mid: int)
signal sim_ended(mid: int)
signal link_ready                          # connecte au serveur (mode comptes), pas encore identifie
signal auth_step(step: String, msg: String) # confirm | reset | error | info | logged_out
signal account_changed
signal left_class(msg: String)
signal rts_started                         # partie de strategie de la classe (RTS)
signal rts_updated
signal rts_ended
signal rpg_chars(list: Array)             # mode Jeu de role : mes Gloupons dans ce monde
signal rpg_joined                         # entre dans le monde
signal rpg_status_changed                 # professeur : etat du monde de la classe
signal rpg_prog_received(cid: String, nom: String, prog: Array)

const WS_PORT := 9080
const HTTP_PORT := 8080
const SNAP_EVERY := 2          # 1 instantane tous les 2 pas de simulation (15 / s)
const BUF := 8 * 1024 * 1024
const SESSION := "user://session.cfg"

# ------------------------------------------------------------ cote client
var role := ""                 # "", "student", "master", "server"
var is_host := false           # ce programme fait aussi serveur
var offline := false
var offline_mode := ""   # jeu seul : "race" (Simple) ou "combat" ("" = toutes les cartes)
var my_key := ""
var my_name := ""
var lobby := {"students": {}, "groups": {}, "matches": {}, "locked": false}
var lobby_time := 0            # Time.get_ticks_msec() a la reception du lobby
var programs := {}             # (maitre) programme de chaque eleve
var ui_states := {}            # (maitre) etat d'ecran de chaque eleve
var sims := {}                 # mid -> {"info": {...}, "snap": {}, "res": null}
var rts := {}                  # partie RTS de la classe (cote client) : info, view, nodes, fog, log, detail, ctx, progs
var rpg := {}                  # mode Jeu de role (cote client) : info, view, sectors, chars
var rpg_status := {}           # professeur : {"rows": [...], "settings": {...}, "open": bool}
var _rpg := {}                 # (serveur) mondes persistants : id -> {w, peers, acc, push}
var _rpg_peers := {}           # (serveur) connexion -> {wid, cid, since}
var _rpg_watchers := {}        # (serveur) professeur -> {key, wid, cid, since} : il regarde l'ecran RPG d'un eleve
var rpg_watch := {}            # (client professeur) ecran RPG d'un eleve regarde : info, view, sectors
var _rts_solo_watchers := {}   # (serveur) professeur -> cle de l'eleve dont il regarde la partie de strategie seule
var rts_solo := {}             # (client professeur) cle eleve -> partie seule regardee (comme rts)
var rts_solo_watched := false  # (client eleve) le professeur regarde ma partie de strategie seule
var rts_solo_gen := 0          # (client eleve) +1 a chaque fois qu'il commence a regarder : renvoyer la carte
var _data_dir := "user://"
var _pending_hello: Array = []
var _link_mode := false
var account := {}              # (mode comptes) mon compte : name, email, admin, classes, messages
var class_code := ""           # classe dans laquelle je suis entre

# ------------------------------------------------------------ cote serveur
var master_code := "prof"
# Chaque classe a sa salle : ses eleves, ses groupes, ses matchs.
# _students / _groups / _matches pointent sur ceux de la salle en cours (_use_room).
var _rooms := {}               # code -> {students, groups, matches, locked, dirty, cool}
var _room := {}
var _room_code := ""
var _students := {}            # key -> {key, name, peer, online, group, program, ui, acc}
var _peers := {}               # peer_id -> {role, key, room, acc}
var _groups := {}              # gid -> {name, color}
var _matches := {}             # mid -> match record
var _next_mid := 1
var _next_gid := 1
var _acc := 0.0
var _ticks := 0
var _save_cool := 0.0
var _server_running := false
var web: WebServer = null
var accounts: Accounts = null  # mode comptes (serveur dedie) ; null sinon
var mailer: Mailer = null
var site_url := "https://combat-robot.efs91.fr"
const JEUX := {"rc": "Robot Combat", "rero": "Rare Earth Road Online"}   # le nom écrit dans les mails
var jeu := "rc"                            # client : le jeu que je suis
var _langues := {}                         # serveur : connexion -> [langue, jeu]
var link: LinkNode                         # version du jeu et personnage remplace (voir net_link.gd)
var rust: LienRust
var _cle_jeton := "token"                  # sous quel nom la connexion est gardee


func _ready() -> void:
	Langue.choisir(Langue.DEFAUT)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	link = LinkNode.new()
	link.name = "Link"
	add_child(link)
	rust = LienRust.new()
	add_child(rust)
	link.outdated.connect(func() -> void:
		if rust.aux_groupes():   # les groupes sont fermés, le reste marche
			rust.rater("")
			return
		reset()
		outdated.emit())
	link.replaced.connect(func() -> void:
		reset()
		replaced.emit())


# ================================================================ connexion

func _new_peer() -> WebSocketMultiplayerPeer:
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = BUF
	peer.outbound_buffer_size = BUF
	peer.max_queued_packets = 8192
	return peer


## Le PC du maitre heberge la classe (et sert le jeu web aux eleves).
func host(code: String, with_master: bool = true, with_web: bool = true, bind: String = "*") -> Error:
	reset()
	var peer := _new_peer()
	var err := peer.create_server(WS_PORT, bind)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	master_code = code if code != "" else "prof"
	is_host = true
	_server_running = true
	if with_master:
		role = "master"
		_peers[1] = {"role": "master", "key": "", "room": ""}
	else:
		role = "server"
	if with_web:
		_start_web()
	connected_ok.emit.call_deferred()
	return OK


func _start_web() -> void:
	if OS.has_feature("web"):
		return
	var dirs := [
		OS.get_executable_path().get_base_dir().path_join("web"),
		ProjectSettings.globalize_path("res://").path_join("build/windows/web"),
		ProjectSettings.globalize_path("res://").path_join("build/web"),
	]
	var root: String = dirs[0]
	for d in dirs:
		if FileAccess.file_exists(d.path_join("index.html")):
			root = d
			break
	web = WebServer.new()
	web.name = "WebServer"
	add_child(web)
	if web.start(HTTP_PORT, root) != OK:
		push_warning("Serveur web : impossible d'ecouter le port %d" % HTTP_PORT)


func join(address: String, p_name: String, as_master: bool, code: String, program: Array) -> Error:
	reset()
	var url := address.strip_edges()
	if not url.begins_with("ws://") and not url.begins_with("wss://"):
		if not url.contains(":"):
			url += ":%d" % WS_PORT
		url = "ws://" + url
	var peer := _new_peer()
	var err := peer.create_client(url)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	my_name = p_name
	_pending_hello = [p_name, as_master, code, program]
	return OK


## Mode comptes : on se connecte au serveur, puis on s'identifie (signal link_ready).
func connect_link(address: String) -> Error:
	reset()
	_ranger_jeton(address)
	if address.ends_with(LienRust.FIN):
		_link_mode = true
		rust.ouvrir(address)
		return OK
	var peer := _new_peer()
	var err := peer.create_client(address.strip_edges())
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	_link_mode = true
	return OK


## Serveur dedie : active les comptes, les classes et l'envoi de mails.
func enable_accounts(data_dir: String) -> void:
	_data_dir = data_dir
	accounts = Accounts.new()
	DirAccess.make_dir_recursive_absolute(data_dir)
	accounts.load_file(data_dir.path_join("comptes.json"))
	mailer = Mailer.new()
	mailer.name = "Mailer"
	add_child(mailer)
	if OS.get_environment("SITE_URL") != "":
		site_url = OS.get_environment("SITE_URL")
	print("Comptes : %d, classes : %d (%s)" % [accounts.users.size(), accounts.classes.size(), accounts.path])


## Un eleve seul, sans serveur : tout tourne en local.
func start_offline(p_name: String, program: Array) -> void:
	reset()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	is_host = true
	offline = true
	_server_running = true
	my_name = p_name
	c_hello(p_name, false, "", program)
	connected_ok.emit.call_deferred()


func reset() -> void:
	rust.fermer()
	if web != null:
		web.queue_free()
		web = null
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	role = ""
	is_host = false
	offline = false
	my_key = ""
	_clear_class_view()
	account = {}
	_link_mode = false
	if mailer != null:
		mailer.queue_free()
		mailer = null
	accounts = null
	_rooms = {}
	_use_room("")
	_peers = {}
	_langues = {}
	_server_running = false
	_pending_hello = []


func _clear_class_view() -> void:
	class_code = ""
	lobby = {"students": {}, "groups": {}, "matches": {}, "locked": false}
	programs = {}
	ui_states = {}
	sims = {}
	rts = {}
	rts_solo = {}
	rts_solo_watched = false


## Salle (classe) sur laquelle travaillent les fonctions du serveur.
func _use_room(code: String) -> void:
	if not _rooms.has(code):
		var r := {"students": {}, "groups": {}, "matches": {}, "locked": false, "dirty": false, "cool": 0.0}
		if accounts != null and code != "":
			for u in accounts.members(code):
				r["students"][u["id"]] = {"key": u["id"], "name": u["name"], "peer": -1, "online": false,
					"group": "", "program": BlockDefs.sanitize(u["program"]), "ui": {}, "acc": u["id"]}
		_rooms[code] = r
	_room_code = code
	_room = _rooms[code]
	_students = _room["students"]
	_groups = _room["groups"]
	_matches = _room["matches"]


func local_addresses() -> Array:
	var out: Array = []
	for prefix in ["192.168.", "10.", "172."]:
		for a in IP.get_local_addresses():
			if a.begins_with(prefix) and not out.has(a):
				out.append(a)
	return out


func _on_connected_to_server() -> void:
	if rust.actif():
		rust.ancien_ouvert()
	elif _link_mode:
		_dire_langue()
		link_ready.emit()
	elif _pending_hello.size() == 4:
		_to_server("c_hello", _pending_hello)


func _on_connection_failed() -> void:
	if rust.actif() and not rust.choisi.is_empty():
		rust.rater("")
		return
	connection_failed.emit(Langue.m("net.impossible_de_joindre_le"))
	reset()


## Connexion ouverte mais plus aucune nouvelle du serveur (en panne, reseau coupe) : comme une deconnexion.
func server_silent() -> void:
	_on_server_disconnected()


func _on_server_disconnected() -> void:
	if rust.actif() and not rust.choisi.is_empty() and (not rust.dedans or rust.aux_groupes() and role == "account"):
		rust.rater("")
		return
	reset()
	disconnected.emit(Langue.m("net.connexion_au_serveur_perdue"))


# ================================================================ outils RPC

func _sender() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()


func _from_server() -> bool:
	var id := multiplayer.get_remote_sender_id()
	return id == 0 or id == 1


func _send(pid: int, method: String, args: Array = []) -> void:
	if pid == multiplayer.get_unique_id():
		callv(method, args)
	else:
		callv("rpc_id", [pid, method] + args)


func _to_server(method: String, args: Array = []) -> void:
	if rust.actif() and rust.dire(method, args):
		return
	if multiplayer.multiplayer_peer == null:
		return
	if multiplayer.is_server():
		callv(method, args)
	else:
		callv("rpc_id", [1, method] + args)


func _master_peers() -> Array:
	var out: Array = []
	for pid in _peers:
		if _peers[pid]["role"] == "master" and _peers[pid].get("room", "") == _room_code:
			out.append(pid)
	return out


func _to_masters(method: String, args: Array) -> void:
	for pid in _master_peers():
		_send(pid, method, args)


## (place aussi le serveur dans la salle de ce maitre)
func _is_master(pid: int) -> bool:
	if _peers.has(pid) and _peers[pid]["role"] == "master":
		_use_room(_peers[pid].get("room", ""))
		return true
	return false


## (place aussi le serveur dans la salle de cet eleve)
func _student_of(pid: int) -> Dictionary:
	if _peers.has(pid) and _peers[pid]["role"] == "student":
		_use_room(_peers[pid].get("room", ""))
		return _students.get(_peers[pid]["key"], {})
	return {}


# ================================================================ API client
# (appelee par l'interface)

func send_program(program: Array) -> void:
	if role == "student":
		_to_server("c_program", [program])


func send_ui(state: Dictionary) -> void:
	if role == "student" and not offline:
		_to_server("c_ui", [state])


func request_test(map_id: String) -> void:
	_to_server("c_test", [map_id])


func stop_test() -> void:
	_to_server("c_stop_test", [])


func send_live() -> void:
	_to_server("c_live", [])


func master_cmd(method: String, args: Array = []) -> void:
	if role == "master":
		_to_server(method, args)


## Partie a afficher pour un eleve : son match en cours, sinon sa partie la plus recente.
func active_sim_for(key: String) -> int:
	var best := -1
	for mid in lobby["matches"]:
		var m: Dictionary = lobby["matches"][mid]
		var mine: bool = (m["kind"] == "test" and m["owner"] == key) or (m["kind"] == "match" and m["parts"].has(key))
		if not mine:
			continue
		if m["kind"] == "match" and m["phase"] == "run":
			return mid
		if m["phase"] != "prep" and int(mid) > best and sims.has(mid):
			best = mid
	return best


## Match (en preparation ou en cours) d'un eleve, -1 si aucun.
func match_for(key: String) -> int:
	for mid in lobby["matches"]:
		var m: Dictionary = lobby["matches"][mid]
		if m["kind"] == "match" and m["parts"].has(key) and m["phase"] != "end":
			return mid
	return -1


## Temps de preparation restant (s), -1 si depart manuel.
func prep_left(mid: int) -> float:
	var m: Dictionary = lobby["matches"].get(mid, {})
	if m.is_empty() or m["prep"] < 0.0:
		return -1.0
	return maxf(0.0, m["prep"] - (Time.get_ticks_msec() - lobby_time) / 1000.0)


# ================================================================ recu par les clients

@rpc("authority", "call_remote", "reliable")
func s_welcome(key: String, p_role: String) -> void:
	if not _from_server():
		return
	my_key = key
	role = p_role
	if not is_host:
		connected_ok.emit()


@rpc("authority", "call_remote", "reliable")
func s_error(msg: String) -> void:
	if not _from_server():
		return
	if role == "":
		connection_failed.emit(msg)
		reset()
	else:
		error_msg.emit(msg)


@rpc("authority", "call_remote", "reliable")
func s_lobby(data: Dictionary) -> void:
	if not _from_server():
		return
	lobby = data
	lobby_time = Time.get_ticks_msec()
	for mid in sims.keys():
		if not lobby["matches"].has(mid):
			sims.erase(mid)
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func s_your_program(program: Array) -> void:
	if _from_server():
		my_program_received.emit(program)


@rpc("authority", "call_remote", "reliable")
func s_program(key: String, program: Array) -> void:
	if _from_server():
		programs[key] = program
		program_changed.emit(key)


@rpc("authority", "call_remote", "unreliable_ordered")
func s_ui(key: String, state: Dictionary) -> void:
	if _from_server():
		ui_states[key] = state
		ui_changed.emit(key)


@rpc("authority", "call_remote", "reliable")
func s_sim_started(mid: int, info: Dictionary) -> void:
	if _from_server():
		sims[mid] = {"info": info, "snap": {}, "res": null}
		sim_started.emit(mid)


@rpc("authority", "call_remote", "unreliable_ordered")
func s_snap(mid: int, snap: Dictionary) -> void:
	if _from_server() and sims.has(mid):
		sims[mid]["snap"] = snap
		sim_snapshot.emit(mid)


@rpc("authority", "call_remote", "reliable")
func s_sim_ended(mid: int, res: Dictionary) -> void:
	if _from_server() and sims.has(mid):
		sims[mid]["res"] = res
		sim_ended.emit(mid)


# ================================================================ serveur : connexions

func _on_peer_connected(pid: int) -> void:
	if multiplayer.is_server():
		link.s_version.rpc_id(pid, LinkNode.version())   # la suite avec c_hello ou a_...


func _on_peer_disconnected(pid: int) -> void:
	if not multiplayer.is_server():
		return
	_rpg_drop(pid)
	_langues.erase(pid)
	_rpg_watchers.erase(pid)
	if _rts_solo_watchers.has(pid):
		var wk := str(_rts_solo_watchers[pid])
		_rts_solo_watchers.erase(pid)
		if _peers.has(pid):
			_use_room(_peers[pid].get("room", ""))
			_rts_solo_notify(wk)
	if _peers.has(pid):
		var p: Dictionary = _peers[pid]
		_use_room(p.get("room", ""))
		if p["role"] == "student" and _students.has(p["key"]):
			var st: Dictionary = _students[p["key"]]
			if st["peer"] == pid:
				st["online"] = false
				_remove_tests_of(p["key"])
		_peers.erase(pid)
		_room["dirty"] = true


@rpc("any_peer", "call_remote", "reliable")
func c_hello(p_name: String, as_master: bool, code: String, program: Array) -> void:
	var pid := _sender()
	if accounts != null:
		_send(pid, "s_error", [Langue.m("net.ce_serveur_demande_un_compte")])
		return
	_use_room("")
	if as_master:
		if code != master_code:
			_send(pid, "s_error", [Langue.m("net.code_professeur_incorrect")])
			return
		_peers[pid] = {"role": "master", "key": "", "room": ""}
		_send(pid, "s_welcome", ["", "master"])
		_send_full_state(pid)
		_room["dirty"] = true
		return
	var nm := p_name.strip_edges().substr(0, 24)
	if nm == "":
		_send(pid, "s_error", [Langue.m("net.ecris_ton_prenom")])
		return
	var refus := Noms.refus(nm, _langue_de(pid)[0])
	if refus != "":
		_send(pid, "s_error", [refus])
		return
	_student_enter(pid, nm.to_lower(), nm, BlockDefs.sanitize(program), "")


## Un eleve entre dans la salle en cours (nouvelle connexion ou retour).
func _student_enter(pid: int, key: String, nm: String, prog: Array, acc: String) -> void:
	if _students.has(key):
		var st: Dictionary = _students[key]
		if st["online"] and st["peer"] != pid and _peers.has(st["peer"]):
			# meme nom deja connecte (page rechargee) : l'ancienne connexion est remplacee
			var old: int = st["peer"]
			_peers.erase(old)
			if multiplayer.multiplayer_peer is WebSocketMultiplayerPeer:
				multiplayer.multiplayer_peer.disconnect_peer(old)
		st["peer"] = pid
		st["online"] = true
		st["name"] = nm
		if not prog.is_empty() and (acc == "" or st["program"].is_empty()):
			st["program"] = prog
	else:
		_students[key] = {"key": key, "name": nm, "peer": pid, "online": true, "group": "",
			"program": prog, "ui": {}, "acc": acc}
	_peers[pid] = {"role": "student", "key": key, "room": _room_code, "acc": acc}
	_send(pid, "s_welcome", [key, "student"])
	_send(pid, "s_your_program", [_students[key]["program"].duplicate(true)])
	_to_masters("s_program", [key, _students[key]["program"]])
	var rg: Dictionary = _room.get("rts", {})
	if not rg.is_empty() and (rg["keys"] as Dictionary).has(key):
		_rts_send_start(pid, int(rg["keys"][key]))
	# si un match est deja en cours pour cet eleve, il le recoit
	for mid in _matches:
		var m: Dictionary = _matches[mid]
		if m["phase"] != "prep" and m["sim"] != null and m["parts"].has(key):
			_send(pid, "s_sim_started", [mid, _sim_info(m)])
			if m["res"] != null:
				_send(pid, "s_sim_ended", [mid, m["res"]])
	_room["dirty"] = true


func _send_full_state(pid: int) -> void:
	for key in _students:
		_send(pid, "s_program", [key, _students[key]["program"]])
		if not _students[key]["ui"].is_empty():
			_send(pid, "s_ui", [key, _students[key]["ui"]])
	if not _room.get("rts", {}).is_empty():
		_rts_send_start(pid, -1)
	for mid in _matches:
		var m: Dictionary = _matches[mid]
		if m["sim"] != null:
			_send(pid, "s_sim_started", [mid, _sim_info(m)])
			if m["res"] != null:
				_send(pid, "s_sim_ended", [mid, m["res"]])


# ================================================================ serveur : eleves

@rpc("any_peer", "call_remote", "reliable")
func c_program(program: Array) -> void:
	var st := _student_of(_sender())
	if st.is_empty() or _room["locked"]:
		return
	st["program"] = BlockDefs.sanitize(program)
	_to_masters("s_program", [_key_of(st), st["program"]])
	if accounts != null and accounts.users.has(st.get("acc", "")):
		accounts.users[st["acc"]]["program"] = st["program"].duplicate(true)
		accounts.dirty = true


@rpc("any_peer", "call_remote", "unreliable_ordered")
func c_ui(state: Dictionary) -> void:
	var st := _student_of(_sender())
	if st.is_empty():
		return
	st["ui"] = state
	_to_masters("s_ui", [_key_of(st), state])


@rpc("any_peer", "call_remote", "reliable")
func c_test(map_id: String) -> void:
	var st := _student_of(_sender())
	if st.is_empty() or not Maps.has_level(map_id):
		return
	var key := _key_of(st)
	var cur := _active_match_of(key)
	if cur >= 0 and _matches[cur]["phase"] == "run":
		_send(_sender(), "s_error", [Langue.m("net.un_match_est_en_cours")])
		return
	_remove_tests_of(key)
	var m := _new_match_record("test", map_id, [[key]], [st["name"]], 120.0, 0.0)
	m["owner"] = key
	m["title"] = "Test : " + Maps.display_name(map_id)
	_launch(m, true)


@rpc("any_peer", "call_remote", "reliable")
func c_stop_test() -> void:
	var st := _student_of(_sender())
	if not st.is_empty():
		_remove_tests_of(_key_of(st))


## Combat : l'eleve envoie son nouveau programme a son robot, en pleine partie.
@rpc("any_peer", "call_remote", "reliable")
func c_live() -> void:
	var st := _student_of(_sender())
	if st.is_empty():
		return
	var key := _key_of(st)
	for mid in _matches:
		var m: Dictionary = _matches[mid]
		if offline and Maps.mode_of(m["map"]) == "race":
			continue
		if m["phase"] == "run" and m["sim"] != null and m["parts"].has(key) and (m["live"] or m["kind"] == "test"):
			m["sim"].set_program(key, st["program"].duplicate(true))


func _key_of(st: Dictionary) -> String:
	return str(st["key"])


func _remove_tests_of(key: String) -> void:
	for mid in _matches.keys():
		var m: Dictionary = _matches[mid]
		if m["kind"] == "test" and m["owner"] == key:
			_matches.erase(mid)
			_room["dirty"] = true


func _active_match_of(key: String) -> int:
	for mid in _matches:
		var m: Dictionary = _matches[mid]
		if m["kind"] == "match" and m["parts"].has(key) and m["phase"] != "end":
			return mid
	return -1


# ================================================================ serveur : maitre

@rpc("any_peer", "call_remote", "reliable")
func m_group_create(gname: String) -> void:
	if not _is_master(_sender()):
		return
	gname = gname.strip_edges().substr(0, 24)
	if gname == "":
		gname = "Équipe %d" % _next_gid
	var gid := "g%d" % _next_gid
	_groups[gid] = {"name": gname, "color": (_next_gid - 1) % Simulation.TEAM_COLORS.size()}
	_next_gid += 1
	_room["dirty"] = true


@rpc("any_peer", "call_remote", "reliable")
func m_group_delete(gid: String) -> void:
	if not _is_master(_sender()):
		return
	_groups.erase(gid)
	for k in _students:
		if _students[k]["group"] == gid:
			_students[k]["group"] = ""
	_room["dirty"] = true


@rpc("any_peer", "call_remote", "reliable")
func m_group_set(key: String, gid: String) -> void:
	if not _is_master(_sender()) or not _students.has(key):
		return
	_students[key]["group"] = gid if _groups.has(gid) else ""
	_room["dirty"] = true


## Repartit au hasard les eleves connectes dans des groupes de "size".
@rpc("any_peer", "call_remote", "reliable")
func m_groups_auto(size: int) -> void:
	if not _is_master(_sender()):
		return
	size = clampi(size, 1, 15)
	var keys := _online_keys()
	keys.shuffle()
	_groups.clear()
	_next_gid = 1
	for k in _students:
		_students[k]["group"] = ""
	var gi := 0
	var i := 0
	while i < keys.size():
		var gid := "g%d" % _next_gid
		_groups[gid] = {"name": _team_label(gi), "color": gi % Simulation.TEAM_COLORS.size()}
		_next_gid += 1
		for j in size:
			if i < keys.size():
				_students[keys[i]]["group"] = gid
				i += 1
		gi += 1
	_room["dirty"] = true


func _team_label(i: int) -> String:
	var names := ["Rouges", "Bleus", "Verts", "Oranges", "Violets", "Cyans", "Roses", "Citrons",
		"Mandarines", "Prunes", "Océans", "Cerises"]
	return "Les " + names[i % names.size()] + ("" if i < names.size() else " %d" % (i / names.size() + 1))


@rpc("any_peer", "call_remote", "reliable")
func m_lock(locked: bool) -> void:
	if not _is_master(_sender()):
		return
	_room["locked"] = locked
	_room["dirty"] = true


@rpc("any_peer", "call_remote", "reliable")
func m_kick_offline() -> void:
	if not _is_master(_sender()):
		return
	for k in _students.keys():
		if not _students[k]["online"]:
			_students.erase(k)
	_room["dirty"] = true


## Cree un ou plusieurs matchs. cfg :
##  map, format ("solo"|"ffa"|"groups"|"random"), students [keys], groups [gids],
##  pair_groups bool, team_size int, duration s, prep s (0 = depart manuel par le maitre)
@rpc("any_peer", "call_remote", "reliable")
func m_create_matches(cfg: Dictionary) -> void:
	var pid := _sender()
	if not _is_master(pid):
		return
	var map_id := str(cfg.get("map", "course_1"))
	if not Maps.has_level(map_id):
		return
	var fmt := str(cfg.get("format", "solo"))
	var duration := clampf(float(cfg.get("duration", 120)), 20.0, 900.0)
	var prep := float(cfg.get("prep", 0))
	var keys: Array = []
	for k in cfg.get("students", []):
		if _students.has(k) and _students[k]["online"]:
			keys.append(k)
	var matches: Array = []   # chaque element : [teams, team_names]
	match fmt:
		"solo":
			for k in keys:
				matches.append([[[k]], [_students[k]["name"]]])
		"ffa":
			if keys.size() > 0:
				var teams: Array = []
				var tn: Array = []
				for k in keys:
					teams.append([k])
					tn.append(_students[k]["name"])
				matches.append([teams, tn])
		"groups":
			var gl: Array = []
			for gid in cfg.get("groups", []):
				if _groups.has(gid):
					var mem: Array = []
					for k in _students:
						if _students[k]["group"] == gid and _students[k]["online"]:
							mem.append(k)
					if not mem.is_empty():
						gl.append([mem, _groups[gid]["name"]])
			if bool(cfg.get("pair_groups", false)):
				gl.shuffle()
				matches = _pair_teams(gl)
			elif gl.size() > 0:
				var teams: Array = []
				var tn: Array = []
				for g in gl:
					teams.append(g[0])
					tn.append(g[1])
				matches.append([teams, tn])
		"random":
			var size := clampi(int(cfg.get("team_size", 1)), 1, 15)
			keys.shuffle()
			var tl: Array = []
			var i := 0
			while i < keys.size():
				var mem: Array = keys.slice(i, i + size)
				var names: Array = []
				for k in mem:
					names.append(_students[k]["name"])
				tl.append([mem, " & ".join(PackedStringArray(names))])
				i += size
			matches = _pair_teams(tl)
	if matches.is_empty():
		_send(pid, "s_error", [Langue.m("net.aucun_participant_verifie_la")])
		return
	for mm in matches:
		var teams: Array = mm[0]
		var parts: Array = []
		for t in teams:
			parts.append_array(t)
		# un eleve ne peut etre que dans un seul match a la fois
		for k in parts:
			var old := _active_match_of(k)
			if old >= 0:
				_matches.erase(old)
		var m := _new_match_record("match", map_id, teams, mm[1], duration, prep)
		var title := Maps.display_name(map_id) + " : "
		if fmt == "ffa" and Maps.mode_of(map_id) == "race":
			title += "course de classe"
		else:
			title += (str(mm[1][0]) + " (seul)") if teams.size() == 1 else " vs ".join(PackedStringArray(mm[1]))
		m["title"] = title
		m["fmt"] = fmt
	_room["dirty"] = true


## [[membres, nom], ...] -> matchs de 2 equipes ; une equipe restante rejoint le dernier match.
func _pair_teams(tl: Array) -> Array:
	var out: Array = []
	var i := 0
	while i + 1 < tl.size():
		out.append([[tl[i][0], tl[i + 1][0]], [tl[i][1], tl[i + 1][1]]])
		i += 2
	if i < tl.size():
		if out.is_empty():
			out.append([[tl[i][0]], [tl[i][1]]])
		else:
			out.back()[0].append(tl[i][0])
			out.back()[1].append(tl[i][1])
	return out


## GO ! mid = -1 : tous les matchs en preparation.
@rpc("any_peer", "call_remote", "reliable")
func m_go(mid: int) -> void:
	if not _is_master(_sender()):
		return
	for id in _matches.keys():
		if (mid < 0 or id == mid) and _matches[id]["phase"] == "prep":
			_launch(_matches[id], false)
	_room["dirty"] = true


@rpc("any_peer", "call_remote", "reliable")
func m_stop(mid: int) -> void:
	if not _is_master(_sender()):
		return
	for id in _matches.keys():
		if mid >= 0 and id != mid:
			continue
		var m: Dictionary = _matches[id]
		if m["phase"] == "run":
			_finish(m)
		elif m["phase"] == "prep":
			_matches.erase(id)
	_room["dirty"] = true


@rpc("any_peer", "call_remote", "reliable")
func m_clear_ended() -> void:
	if not _is_master(_sender()):
		return
	for id in _matches.keys():
		if _matches[id]["phase"] == "end":
			_matches.erase(id)
	_room["dirty"] = true


func _online_keys() -> Array:
	var out: Array = []
	for k in _students:
		if _students[k]["online"]:
			out.append(k)
	return out


# ================================================================ serveur : parties

func _new_match_record(kind: String, map_id: String, teams: Array, team_names: Array, duration: float, prep: float) -> Dictionary:
	var parts: Array = []
	for t in teams:
		parts.append_array(t)
	var m := {
		"id": _next_mid, "kind": kind, "phase": "prep", "map": map_id,
		"prep": prep if prep > 0.0 else -1.0,
		"teams": teams, "team_names": team_names, "parts": parts,
		"duration": duration, "title": "", "owner": "", "fmt": "",
		"live": Maps.mode_of(map_id) == "combat",
		"sim": null, "res": null, "tick": 0,
	}
	_matches[_next_mid] = m
	_next_mid += 1
	_room["dirty"] = true
	return m


func _launch(m: Dictionary, skip_countdown: bool) -> void:
	var sim := Simulation.new()
	sim.setup(m["map"], m["duration"])
	sim.team_names = m["team_names"]
	for ti in m["teams"].size():
		for key in m["teams"][ti]:
			if _students.has(key):
				var st: Dictionary = _students[key]
				sim.add_robot(key, st["name"], ti, st["program"].duplicate(true))
	if sim.mode == "combat" and m["teams"].size() == 1:
		sim.add_robot("_mannequin", "Mannequin", -1, [], true)
	sim.start(skip_countdown)
	m["sim"] = sim
	m["phase"] = "run"
	if m["kind"] == "match":
		for key in m["parts"]:
			_remove_tests_of(key)
	var info := _sim_info(m)
	for pid in _audience(m):
		_send(pid, "s_sim_started", [m["id"], info])
	_room["dirty"] = true


func _sim_info(m: Dictionary) -> Dictionary:
	return {"mid": m["id"], "kind": m["kind"], "title": m["title"], "map": m["map"],
		"meta": m["sim"].meta(), "parts": m["parts"], "owner": m["owner"],
		"team_names": m["team_names"], "live": m["live"]}


func _audience(m: Dictionary) -> Array:
	var out := _master_peers()
	for key in m["parts"]:
		if _students.has(key) and _students[key]["online"]:
			var pid: int = _students[key]["peer"]
			if not out.has(pid):
				out.append(pid)
	return out


func _finish(m: Dictionary) -> void:
	m["phase"] = "end"
	m["sim"].phase = "ended"
	m["res"] = m["sim"].results()
	var snap: Dictionary = m["sim"].snapshot()
	for pid in _audience(m):
		_send(pid, "s_snap", [m["id"], snap])
		_send(pid, "s_sim_ended", [m["id"], m["res"]])
	_room["dirty"] = true


func _process(delta: float) -> void:
	if not _server_running or not multiplayer.is_server():
		return
	_acc += delta
	var steps := 0
	while _acc >= Simulation.DT and steps < 6:
		_acc -= Simulation.DT
		steps += 1
	if _acc > 1.0:
		_acc = 0.0
	for code in _rooms.keys():
		_use_room(code)
		_process_room(delta, steps)
	_ticks += steps
	_rpg_process(delta)
	if accounts != null:
		_save_cool -= delta
		if accounts.dirty and _save_cool <= 0.0:
			_save_cool = 5.0
			accounts.save()


func _process_room(delta: float, steps: int) -> void:
	# preparations qui se terminent
	for id in _matches.keys():
		var m: Dictionary = _matches[id]
		if m["phase"] == "prep" and m["prep"] > 0.0:
			m["prep"] -= delta
			if m["prep"] <= 0.0:
				_launch(m, false)
	# simulation a pas fixe
	for n in steps:
		var tick := _ticks + n + 1
		for id in _matches.keys():
			var m: Dictionary = _matches[id]
			if m["phase"] == "run":
				m["sim"].step()
				if m["sim"].phase == "ended":
					_finish(m)
				elif tick % SNAP_EVERY == 0:
					var snap: Dictionary = m["sim"].snapshot()
					for pid in _audience(m):
						_send(pid, "s_snap", [id, snap])
	_rts_process(steps)
	# lobby
	_room["cool"] -= delta
	if _room["dirty"] and _room["cool"] <= 0.0:
		_room["dirty"] = false
		_room["cool"] = 0.15
		_broadcast_lobby()


# ================================================================ RTS en classe
# Le serveur fait tourner la partie (RtsSim). Chaque eleve est un joueur : il envoie ses ordres
# et ses programmes ; il recoit seulement ce que son joueur voit (brouillard de guerre).

const RTS_CMDS := ["move", "formation", "attack", "attack_pos", "patrol", "follow", "guard", "defend", "explore",
	"retreat", "stop", "stance", "gather", "deposit", "help_build", "repair", "garrison", "unload", "build", "wall",
	"produce", "cancel", "research", "upgrade", "gate", "rally", "unload_here", "prog_pause", "release", "group", "resign", "demolish"]


## (maitre) Cree la partie RTS de la classe. cfg : students, teams (solo | groups), size, biome, seed,
## ais, ai_level, start (0..2), pop_max, time_limit, control.
@rpc("any_peer", "call_remote", "reliable")
func m_rts_create(cfg: Dictionary) -> void:
	var pid := _sender()
	if not _is_master(pid):
		return
	var keys: Array = []
	for k in cfg.get("students", []):
		if _students.has(k) and _students[k]["online"]:
			keys.append(k)
	if keys.is_empty():
		_send(pid, "s_error", [Langue.m("net.choisis_au_moins_un_eleve")])
		return
	var players: Array = []
	var kmap := {}
	var team_of_group := {}
	var ctrl := "libre" if str(cfg.get("control", "programmes")) == "libre" else "programmes"
	for k in keys:
		var team := players.size()
		if str(cfg.get("teams", "solo")) == "groups" and _students[k]["group"] != "":
			var g: String = _students[k]["group"]
			if not team_of_group.has(g):
				team_of_group[g] = 100 + team_of_group.size()
			team = team_of_group[g]
		kmap[k] = players.size()
		players.append({"name": _students[k]["name"], "team": team, "control": ctrl})
	var lvl := str(cfg.get("ai_level", "moyen"))
	for i in clampi(int(cfg.get("ais", 0)), 0, 4):
		players.append({"name": "Ordinateur %d" % (i + 1), "team": 200 + i, "ai": lvl})
	if players.size() > 8:
		_send(pid, "s_error", [Langue.m("net.8_joueurs_au_maximum_dans_une")])
		return
	var seed_v := int(cfg.get("seed", 0))
	if seed_v <= 0:
		seed_v = randi_range(1, 99999)
	var size_name := str(cfg.get("size", "moyenne"))
	if players.size() > 4 and size_name == "petite":
		size_name = "moyenne"
	var m := RtsMapGen.generate(seed_v, size_name, str(cfg.get("biome", "plaine")), players.size())
	var start: Dictionary = [{"bois": 100, "nourriture": 0, "pierre": 0, "metal": 0},
		{"bois": 200, "nourriture": 100, "pierre": 50, "metal": 0},
		{"bois": 500, "nourriture": 500, "pierre": 300, "metal": 300}][clampi(int(cfg.get("start", 1)), 0, 2)]
	var sim := RtsSim.new()
	sim.setup({"map": m, "players": players, "start": start, "pop_max": clampi(int(cfg.get("pop_max", 200)), 10, 300),
		"res_mult": clampf(float(cfg.get("res_mult", 2)), 1.0, 10.0),
		"victory": "batiments", "time_limit": clampf(float(cfg.get("time_limit", 0)), 0.0, 7200.0)})
	_room["rts"] = {"sim": sim, "keys": kmap, "acc": 0.0, "tick": 0, "watch": {}, "log_sent": {}, "prog_ver": {},
		"prog_sent": {}, "fog_t": {}, "follow": {}, "ended_sent": false}
	for p in _rts_audience():
		_rts_send_start(p, _rts_pid_of_peer(p))
	_room["dirty"] = true


## (maitre) pause | resume | speed (arg) | stop | follow (arg = joueur, -1 = tout voir)
@rpc("any_peer", "call_remote", "reliable")
func m_rts_ctl(op: String, arg: float) -> void:
	var pid := _sender()
	if not _is_master(pid):
		return
	var rg: Dictionary = _room.get("rts", {})
	if rg.is_empty():
		return
	var sim: RtsSim = rg["sim"]
	match op:
		"pause": sim.paused = true
		"resume": sim.paused = false
		"speed": sim.speed = clampf(arg, 0.25, 4.0)
		"follow":
			rg["follow"][pid] = int(arg)
			rg["prog_sent"].erase(pid)
			rg["log_sent"].erase(pid)
			rg["fog_t"][pid] = 0
		"stop":
			for p in _rts_audience():
				_send(p, "s_rts_end", [])
			_room["rts"] = {}
			_room["dirty"] = true


func _rts_audience() -> Array:
	var out := _master_peers()
	var rg: Dictionary = _room.get("rts", {})
	for k in rg.get("keys", {}):
		if _students.has(k) and _students[k]["online"] and not out.has(_students[k]["peer"]):
			out.append(_students[k]["peer"])
	return out


## Joueur de la partie RTS pour cette connexion (-1 = professeur / spectateur).
func _rts_pid_of_peer(peer: int) -> int:
	var rg: Dictionary = _room.get("rts", {})
	if rg.is_empty() or not _peers.has(peer):
		return -1
	if _peers[peer]["role"] == "master":
		return int(rg["follow"].get(peer, -1))
	return int(rg["keys"].get(_peers[peer]["key"], -1))


func _rts_send_start(peer: int, gpid: int) -> void:
	var rg: Dictionary = _room.get("rts", {})
	var sim: RtsSim = rg["sim"]
	var md := sim.map_data()
	var st: Dictionary = sim.settings.duplicate()
	st.erase("map")
	rg["prog_sent"].erase(peer)
	rg["log_sent"].erase(peer)
	rg["fog_t"][peer] = 0
	_send(peer, "s_rts_start", [{"n": md["n"], "terr": (md["terr"] as PackedByteArray).compress(FileAccess.COMPRESSION_DEFLATE),
		"biome": md["biome"], "tile": md["tile"], "pid": gpid, "settings": st,
		"observer": _peers.has(peer) and _peers[peer]["role"] == "master"}])


func _rts_process(steps: int) -> void:
	var rg: Dictionary = _room.get("rts", {})
	if rg.is_empty():
		return
	var sim: RtsSim = rg["sim"]
	if not sim.paused and not sim.ended:
		rg["acc"] = float(rg["acc"]) + steps * sim.speed
		var n := 0
		while float(rg["acc"]) >= 1.0 and n < 12:
			sim.step()
			rg["acc"] = float(rg["acc"]) - 1.0
			n += 1
	rg["tick"] = int(rg["tick"]) + steps
	if steps > 0 and int(rg["tick"]) % 4 < steps:
		for peer in _rts_audience():
			_rts_push(peer)


## Ce que voit un eleve (ou le professeur) : unites et batiments a chaque fois,
## ressources, brouillard, console et programmes seulement quand il faut.
func _rts_push(peer: int) -> void:
	var rg: Dictionary = _room["rts"]
	var sim: RtsSim = rg["sim"]
	var gpid := _rts_pid_of_peer(peer)
	var v := sim.view(gpid)
	var es: Array = []
	var nodes: Array = []
	for e in v["e"]:
		if RtsData.kind_of(str(e[1])) == "node":
			nodes.append(e)
		else:
			es.append(e)
	v["e"] = es
	var tick := int(rg["tick"])
	var ft := int(rg["fog_t"].get(peer, 0))
	if tick >= ft:
		rg["fog_t"][peer] = tick + 40
		v["fog"] = sim.fog_of(gpid).compress(FileAccess.COMPRESSION_DEFLATE)
		v["nodes"] = nodes
	if gpid >= 0:
		var p: Dictionary = sim.pl(gpid)
		if int(rg["log_sent"].get(peer, -1)) != int(p["log_seq"]):
			rg["log_sent"][peer] = int(p["log_seq"])
			v["log"] = (p["log"] as Array).slice(-60)
		var ver := int(rg["prog_ver"].get(gpid, 0))
		if int(rg["prog_sent"].get(peer, -1)) != ver:
			rg["prog_sent"][peer] = ver
			v["progs"] = p["programs"]
	var w: Dictionary = rg["watch"].get(peer, {})
	var wsel: Array = w.get("sel", [])
	if wsel.size() == 1:
		v["detail"] = sim.detail(gpid, int(wsel[0]))
	var ctx := str(w.get("ctx", ""))
	if gpid >= 0 and ctx == "g":
		v["ctx"] = sim.vm.global_info(gpid)
	elif gpid >= 0 and ctx.begins_with("e"):
		var e: RtsSim.Ent = sim.ents.get(int(ctx.substr(1)))
		if e != null and e.owner == gpid:
			v["ctx"] = sim.vm.ctx_info(e)
	_send(peer, "s_rts_view", [v])


@rpc("any_peer", "call_remote", "reliable")
func c_rts_cmd(cmd: Dictionary) -> void:
	var peer := _sender()
	var st := _student_of(peer)
	var rg: Dictionary = _room.get("rts", {})
	if st.is_empty() or rg.is_empty() or not RTS_CMDS.has(str(cmd.get("k", ""))):
		return
	var gpid := _rts_pid_of_peer(peer)
	if gpid < 0:
		return
	var err: String = rg["sim"].command(gpid, cmd)
	if err != "":
		_send(peer, "s_rts_msg", [err])


@rpc("any_peer", "call_remote", "reliable")
func c_rts_prog(scope: String, key: String, prog: Array) -> void:
	var peer := _sender()
	var st := _student_of(peer)
	var rg: Dictionary = _room.get("rts", {})
	if st.is_empty() or rg.is_empty() or _room["locked"] or not scope in ["global", "family", "group", "ent"]:
		return
	var gpid := _rts_pid_of_peer(peer)
	if gpid < 0 or BlockDefs.count_blocks(prog) > 5000:
		return
	rg["sim"].vm.set_program(gpid, scope, key.substr(0, 24), prog)
	rg["prog_ver"][gpid] = int(rg["prog_ver"].get(gpid, 0)) + 1


## Debogage de ses programmes : pause | resume | step (key : contexte, "" = tous).
@rpc("any_peer", "call_remote", "reliable")
func c_rts_debug(op: String, key: String) -> void:
	var peer := _sender()
	var st := _student_of(peer)
	var rg: Dictionary = _room.get("rts", {})
	if st.is_empty() or rg.is_empty():
		return
	var gpid := _rts_pid_of_peer(peer)
	if gpid < 0:
		return
	var dbg: Dictionary = rg["sim"].pl(gpid)["debug"]
	match op:
		"pause":
			dbg["paused"] = true
			dbg["key"] = ""
			dbg["step"] = 0
		"resume":
			dbg["paused"] = false
			dbg["key"] = ""
			dbg["step"] = 0
		"step":
			dbg["paused"] = true
			dbg["key"] = key.substr(0, 16)
			dbg["step"] = mini(int(dbg.get("step", 0)) + 1, 20)


## Ce que l'eleve regarde (selection, contexte des variables) : le serveur lui envoie les details.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func c_rts_watch(sel: Array, ctx: String) -> void:
	var peer := _sender()
	var rg: Dictionary = _room.get("rts", {})
	if rg.is_empty() or not _peers.has(peer):
		return
	_use_room(_peers[peer].get("room", ""))
	rg = _room.get("rts", {})
	if rg.is_empty():
		return
	rg["watch"][peer] = {"sel": sel.slice(0, 1), "ctx": ctx.substr(0, 16)}


# ---------------------------------------------------------------- RTS : cote client

@rpc("authority", "call_remote", "reliable")
func s_rts_start(info: Dictionary) -> void:
	if not _from_server():
		return
	info["terr"] = (info["terr"] as PackedByteArray).decompress(int(info["n"]) * int(info["n"]), FileAccess.COMPRESSION_DEFLATE)
	rts = {"info": info, "view": {}, "nodes": [], "fog": PackedByteArray(), "fog_new": false, "log": [], "detail": {},
		"ctx": {}, "progs": {}, "msgs": []}
	rts_started.emit()


@rpc("authority", "call_remote", "unreliable_ordered")
func s_rts_view(v: Dictionary) -> void:
	if not _from_server() or rts.is_empty():
		return
	_rts_apply(rts, v)
	rts_updated.emit()


static func _rts_new(info: Dictionary) -> Dictionary:
	info["terr"] = (info["terr"] as PackedByteArray).decompress(int(info["n"]) * int(info["n"]), FileAccess.COMPRESSION_DEFLATE)
	return {"info": info, "view": {}, "nodes": [], "fog": PackedByteArray(), "fog_new": false, "log": [], "detail": {},
		"ctx": {}, "progs": {}, "msgs": []}


static func _rts_apply(r: Dictionary, v: Dictionary) -> void:
	var n := int(r["info"]["n"])
	if v.has("fog"):
		r["fog"] = (v["fog"] as PackedByteArray).decompress(n * n, FileAccess.COMPRESSION_DEFLATE)
		r["fog_new"] = true
		v.erase("fog")
	if v.has("nodes"):
		r["nodes"] = v["nodes"]
	if v.has("log"):
		r["log"] = v["log"]
	if v.has("progs"):
		r["progs"] = v["progs"]
	r["detail"] = v.get("detail", {})
	r["ctx"] = v.get("ctx", {})
	v["e"] = (v["e"] as Array) + (r["nodes"] as Array)
	r["view"] = v


# ---------------------------------------------------------------- RTS : partie seule d'un eleve, regardee par le professeur
# La partie tourne chez l'eleve : tant que le professeur regarde, l'eleve envoie ce qu'il voit
# et le serveur le transmet au professeur.

## (professeur) regarder la partie seule de cet eleve (key vide = arreter).
func rts_solo_watch(key: String) -> void:
	if key != "" and not rts_solo.has(key):
		rts_solo[key] = {}
	_to_server("c_rts_solo_watch", [key])


func rts_solo_unwatch(key: String) -> void:
	rts_solo.erase(key)
	_to_server("c_rts_solo_watch", [""])


## (eleve) la carte de sa partie, puis ce qu'il voit.
func rts_solo_start(info: Dictionary) -> void:
	if role == "student" and not offline:
		_to_server("c_rts_solo_start", [info])


func rts_solo_view(v: Dictionary) -> void:
	if role == "student" and not offline:
		_to_server("c_rts_solo_view", [v])


@rpc("any_peer", "call_remote", "reliable")
func c_rts_solo_watch(key: String) -> void:
	var pid := _sender()
	if not _is_master(pid):
		return
	var old := str(_rts_solo_watchers.get(pid, ""))
	if key == "":
		_rts_solo_watchers.erase(pid)
	else:
		_rts_solo_watchers[pid] = key.substr(0, 64)
	for k in [old, key]:
		if k != "":
			_rts_solo_notify(k)


## (serveur, salle choisie) dit a l'eleve si un professeur regarde sa partie seule.
func _rts_solo_notify(key: String) -> void:
	if not _students.has(key) or not _students[key]["online"]:
		return
	_send(int(_students[key]["peer"]), "s_rts_solo_watch", [not _rts_solo_masters(key).is_empty()])


func _rts_solo_masters(key: String) -> Array:
	var out: Array = []
	for mp in _rts_solo_watchers:
		if _rts_solo_watchers[mp] == key and _peers.has(mp) and _peers[mp].get("room", "") == _room_code:
			out.append(mp)
	return out


@rpc("any_peer", "call_remote", "reliable")
func c_rts_solo_start(info: Dictionary) -> void:
	var st := _student_of(_sender())
	if st.is_empty():
		return
	for mp in _rts_solo_masters(_key_of(st)):
		_send(mp, "s_rts_solo_start", [_key_of(st), info])


@rpc("any_peer", "call_remote", "unreliable_ordered")
func c_rts_solo_view(v: Dictionary) -> void:
	var st := _student_of(_sender())
	if st.is_empty():
		return
	for mp in _rts_solo_masters(_key_of(st)):
		_send(mp, "s_rts_solo_view", [_key_of(st), v])


@rpc("authority", "call_remote", "reliable")
func s_rts_solo_watch(on: bool) -> void:
	if not _from_server():
		return
	if on and not rts_solo_watched:
		rts_solo_gen += 1
	rts_solo_watched = on


@rpc("authority", "call_remote", "reliable")
func s_rts_solo_start(key: String, info: Dictionary) -> void:
	if _from_server() and rts_solo.has(key):
		info["observer"] = true
		rts_solo[key] = _rts_new(info)


@rpc("authority", "call_remote", "unreliable_ordered")
func s_rts_solo_view(key: String, v: Dictionary) -> void:
	if _from_server() and not (rts_solo.get(key, {}) as Dictionary).is_empty():
		_rts_apply(rts_solo[key], v)


@rpc("authority", "call_remote", "reliable")
func s_rts_msg(msg: String) -> void:
	if _from_server() and not rts.is_empty():
		(rts["msgs"] as Array).append(msg)


@rpc("authority", "call_remote", "reliable")
func s_rts_end() -> void:
	if _from_server():
		rts = {}
		rts_ended.emit()


func rts_cmd(cmd: Dictionary) -> void:
	_to_server("c_rts_cmd", [cmd])


func rts_prog(scope: String, key: String, prog: Array) -> void:
	_to_server("c_rts_prog", [scope, key, prog])


func rts_debug(op: String, key: String) -> void:
	_to_server("c_rts_debug", [op, key])


func rts_watch(sel: Array, ctx: String) -> void:
	_to_server("c_rts_watch", [sel, ctx])


func _broadcast_lobby() -> void:
	var st := {}
	for k in _students:
		var s: Dictionary = _students[k]
		st[k] = {"name": s["name"], "online": s["online"], "group": s["group"]}
	var ms := {}
	for id in _matches:
		var m: Dictionary = _matches[id]
		ms[id] = {"kind": m["kind"], "phase": m["phase"], "prep": m["prep"], "map": m["map"],
			"title": m["title"], "parts": m["parts"], "teams": m["teams"], "team_names": m["team_names"],
			"owner": m["owner"], "live": m["live"], "fmt": m["fmt"]}
	var data := {"students": st, "groups": _groups.duplicate(true), "matches": ms, "locked": _room["locked"],
		"rts": not _room.get("rts", {}).is_empty()}
	for pid in _peers:
		var p: Dictionary = _peers[pid]
		if p.get("room", "") == _room_code and (p["role"] == "student" or p["role"] == "master"):
			_send(pid, "s_lobby", [data.duplicate(true)])


# ================================================================ comptes : API client

## Chaque serveur garde sa connexion : en essayer un autre ne la fait pas oublier.
func _ranger_jeton(address: String) -> void:
	_cle_jeton = "token" if address.begins_with("wss://") and not address.ends_with(LienRust.FIN) else "token_" + address.md5_text()


## La connexion gardée pour ce serveur (sans adresse : le dernier).
func saved_token(address := "") -> String:
	if address != "":
		_ranger_jeton(address)
	var c := ConfigFile.new()
	c.load(SESSION)
	return str(c.get_value("session", _cle_jeton, ""))


func _save_token(t: String) -> void:
	var c := ConfigFile.new()
	c.load(SESSION)
	c.set_value("session", _cle_jeton, t)
	c.save(SESSION)


## La connexion que Robot Combat gardait quand il avait ses propres comptes : le serveur général la connaît aussi.
func ancien_jeton() -> String:
	var c := ConfigFile.new()
	c.load(SESSION)
	return str(c.get_value("session", "token", ""))


func logout() -> void:
	var garde := saved_token()
	_to_server("a_logout", [garde if garde != "" or not rust.actif() else ancien_jeton()])
	_save_token("")
	if rust.actif() and ancien_jeton() != "":
		var c := ConfigFile.new()
		c.load(SESSION)
		c.set_value("session", "token", "")
		c.save(SESSION)
	account = {}
	role = ""
	rust.sortir()


## Retour a la liste des classes (on reste connecte au compte).
func exit_class() -> void:
	_to_server("a_exit_class", [])
	_clear_class_view()
	role = "account"
	my_key = ""


# ================================================================ comptes : recu par les clients

@rpc("authority", "call_remote", "reliable")
func s_auth(step: String, msg: String) -> void:
	if rust.actif() and multiplayer.get_remote_sender_id() == 1:
		if not rust.dedans:   # l'ancien serveur refuse mon ticket
			rust.ancien_repond(false)
			return
		if step == "permis":
			rust.permis(msg)
			return
	if _from_server():
		auth_step.emit(step, msg)


@rpc("authority", "call_remote", "reliable")
func s_account(data: Dictionary, token: String) -> void:
	if not _from_server():
		return
	if rust.actif() and multiplayer.get_remote_sender_id() == 1:   # l'ancien serveur accepte mon ticket ; mon compte est ailleurs
		for k: String in ["classes", "messages", "admin"]:   # mais mes groupes sont chez lui
			rust.groupes[k] = data[k]
		account.merge(rust.groupes, true)
		if rust.dedans:
			account_changed.emit()
		else:
			rust.ancien_repond(true)
		return
	account = data
	account.merge(rust.groupes, true)
	my_name = str(data.get("name", ""))
	if role == "":
		role = "account"
	if token != "":
		_save_token(token)
	account_changed.emit()


@rpc("authority", "call_remote", "reliable")
func s_left_class(msg: String) -> void:
	if not _from_server():
		return
	_clear_class_view()
	role = "account"
	my_key = ""
	left_class.emit(msg)


# ================================================================ comptes : serveur

func _user_of(pid: int) -> Dictionary:
	if accounts == null or not _peers.has(pid):
		return {}
	return accounts.users.get(_peers[pid].get("acc", ""), {})


func _auth(pid: int, step: String, msg: String) -> void:
	_send(pid, "s_auth", [step, msg])


## Le joueur choisit sa langue : gardée sur son ordinateur, et dite au serveur (mails, programmes).
func changer_langue(lg: String) -> void:
	Langue.garder(lg)
	_dire_langue()


func _dire_langue() -> void:
	if rust.actif() or (_link_mode and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED):
		_to_server("a_langue", [Langue.langue, jeu])


## Ma langue et le jeu que j'utilise (envoyé dès la connexion, puis à chaque changement).
@rpc("any_peer", "call_remote", "reliable")
func a_langue(lg: String, j: String) -> void:
	var pid := _sender()
	if accounts == null or not Langue.LANGUES.has(lg) or not JEUX.has(j):
		return
	_langues[pid] = [lg, j]
	_garder_langue(pid)
	if _rpg_peers.has(pid) and _rpg.has(_rpg_peers[pid]["wid"]):
		(_rpg[_rpg_peers[pid]["wid"]]["w"] as RpgWorld).langues[str(_rpg_peers[pid]["cid"])] = lg


func _langue_de(pid: int) -> Array:
	return _langues.get(pid, [Langue.DEFAUT, "rc"])


## Le compte retient la dernière langue de son joueur : une invitation lui est écrite dans cette langue.
func _garder_langue(pid: int) -> void:
	var u := _user_of(pid)
	if not u.is_empty() and _langues.has(pid) and str(u.get("langue", "")) != _langues[pid][0]:
		u["langue"] = _langues[pid][0]
		accounts.dirty = true


func _login_ok(pid: int, u: Dictionary, token: String = "") -> void:
	if token == "":
		token = accounts.new_token(u)
	_connecter(pid, u, token)


func _connecter(pid: int, u: Dictionary, token: String) -> void:
	_peers[pid] = {"role": "account", "key": "", "room": "", "acc": u["id"]}
	_garder_langue(pid)
	_send(pid, "s_account", [accounts.public_view(u), token])


## Renvoie la vue du compte a toutes ses connexions.
func _push_account(u: Dictionary) -> void:
	var view := accounts.public_view(u)
	for pid in _peers:
		if _peers[pid].get("acc", "") == u["id"]:
			_send(pid, "s_account", [view.duplicate(true), ""])


## Un mail aux couleurs du jeu, dans une langue. titre et lignes : des textes à codes (les valeurs déjà protégées par _html).
func _mail(to: String, lg: String, j: String, sujet: String, titre: String, lignes: Array) -> void:
	var html := "<div style=\"font-family:Arial,sans-serif;font-size:16px;max-width:520px\">"
	html += "<h2 style=\"color:#e76f51\">%s</h2><h3>%s</h3>" % [JEUX[j], Langue.lire(titre, lg)]
	for l: String in lignes:
		if l.begins_with("#"):   # un code à recopier
			html += "<p style=\"font-size:32px;letter-spacing:6px;font-weight:bold\">%s</p>" % l.substr(1)
		else:
			html += "<p>%s</p>" % Langue.lire(l, lg)
	if j == "rc":   # le site est celui de Robot Combat
		html += "<p style=\"color:#888;font-size:13px\">%s</p>" % _lien()
	mailer.send(to, Langue.lire(sujet, lg), html + "</div>", JEUX[j])


func _lien() -> String:
	return "<a href=\"%s\">%s</a>" % [site_url, site_url]


## Ce qu'un joueur a écrit, dans un mail : ni balise, ni code de texte.
static func _html(t: String) -> String:
	return Langue.brut(t).xml_escape()


## Code envoye a u["email"] (ou a u["pending_email"] pour "email"). Le client recoit l'adresse.
func _send_code(pid: int, u: Dictionary, purpose: String) -> void:
	var to: String = u["pending_email"] if purpose == "email" else u["email"]
	var code := accounts.new_mail_code(u, purpose)
	if code != "":
		var lg: String = _langue_de(pid)[0]
		var j: String = _langue_de(pid)[1]
		var bonjour := Langue.m("mail.bonjour", [_html(str(u["name"]))])
		if purpose == "reset":
			_mail(to, lg, j, Langue.m("mail.sujet_mot_de_passe", [JEUX[j], code]), bonjour, [
				Langue.m("mail.code_mot_de_passe"), "#" + code,
				Langue.m("mail.identifiant", ["<b>%s</b>" % _html(str(u["login"]))]), Langue.m("mail.rien_demande")])
		else:
			_mail(to, lg, j, Langue.m("mail.sujet_confirmer", [JEUX[j], code]), bonjour, [
				Langue.m("mail.code_confirmer"), "#" + code, Langue.m("mail.tape_le")])
	_auth(pid, purpose, to)


@rpc("any_peer", "call_remote", "reliable")
func a_register(p_name: String, login: String, email: String, password: String, admin_code: String) -> void:
	var pid := _sender()
	if accounts == null:
		return
	if Ticket.ailleurs():   # les comptes se créent sur le serveur général ; ici, un joueur connecté donne le code professeur
		var moi := _user_of(pid)
		if not moi.is_empty() and admin_code != master_code:
			_auth(pid, "error", Langue.m("net.code_professeur_incorrect"))
		elif not moi.is_empty():
			moi["admin"] = true
			accounts.dirty = true
			_push_account(moi)
		return
	var nm := p_name.strip_edges().substr(0, 24)
	login = Accounts.clean_login(login)
	email = Accounts.clean_email(email)
	if nm == "":
		_auth(pid, "error", Langue.m("net.ecris_ton_prenom"))
		return
	var refus := Noms.refus(nm, _langue_de(pid)[0])
	if refus != "":
		_auth(pid, "error", refus)
		return
	if not Accounts.valid_login(login):
		_auth(pid, "error", Langue.m("net.identifiant_3_a_24_lettres_sans"))
		return
	if not Accounts.valid_email(email):
		_auth(pid, "error", Langue.m("net.cet_email_n_est_pas_valide"))
		return
	if password.length() < 6:
		_auth(pid, "error", Langue.m("net.le_mot_de_passe_doit_faire_au"))
		return
	if admin_code != "" and admin_code != master_code:
		_auth(pid, "error", Langue.m("net.code_professeur_incorrect"))
		return
	var u := accounts.user_by_email(email)
	if not u.is_empty() and u["confirmed"]:
		_auth(pid, "error", Langue.m("net.un_compte_existe_deja_avec_cet"))
		return
	var other := accounts.user_by_login(login)
	if not other.is_empty() and (u.is_empty() or other["id"] != u["id"]):
		_auth(pid, "error", Langue.m("net.cet_identifiant_est_deja_pris"))
		return
	if u.is_empty():
		u = accounts.create_user(nm, login, email, password, admin_code != "")
	else:
		# compte jamais confirme : on le remet a jour
		u["name"] = nm
		u["admin"] = admin_code != ""
		accounts._by_login.erase(u["login"])
		u["login"] = login
		accounts._index(u)
		accounts.set_password(u, password)
	_send_code(pid, u, "confirm")


@rpc("any_peer", "call_remote", "reliable")
func a_confirm(ident: String, code: String) -> void:
	var pid := _sender()
	if accounts == null or Ticket.ailleurs():
		return
	var u := accounts.user_by_ident(ident)
	if u.is_empty() or not accounts.check_mail_code(u, "confirm", code):
		_auth(pid, "error", Langue.m("net.code_incorrect_ou_trop_vieux"))
		return
	u["confirmed"] = true
	accounts.dirty = true
	_login_ok(pid, u)


@rpc("any_peer", "call_remote", "reliable")
func a_resend(ident: String, purpose: String) -> void:
	var pid := _sender()
	if accounts == null or Ticket.ailleurs():
		return
	var u := accounts.user_by_ident(ident)
	if purpose == "email":
		u = _user_of(pid)
	if u.is_empty() or (purpose == "confirm" and u["confirmed"]):
		return
	if Accounts.now() - int(u["code_sent"]) < Accounts.RESEND_DELAY:
		_auth(pid, "error", Langue.m("net.attends_une_minute_avant_de"))
		return
	u["code_sent"] = 0
	_send_code(pid, u, purpose if purpose in ["confirm", "reset", "email"] else "confirm")


@rpc("any_peer", "call_remote", "reliable")
func a_login(ident: String, password: String) -> void:
	var pid := _sender()
	if accounts == null or Ticket.ailleurs():
		return
	var u := accounts.user_by_ident(ident)
	if not u.is_empty() and Accounts.now() < int(u["lock_until"]):
		_auth(pid, "error", Langue.m("net.trop_d_essais_attends_une"))
		return
	if u.is_empty() or not accounts.check_password(u, password):
		if not u.is_empty():
			u["fails"] = int(u["fails"]) + 1
			if u["fails"] >= 5:
				u["fails"] = 0
				u["lock_until"] = Accounts.now() + 60
		_auth(pid, "error", Langue.m("net.identifiant_ou_mot_de_passe"))
		return
	u["fails"] = 0
	if not u["confirmed"]:
		_send_code(pid, u, "confirm")
		return
	_login_ok(pid, u)


@rpc("any_peer", "call_remote", "reliable")
func a_token(token: String) -> void:
	var pid := _sender()
	if accounts == null:
		return
	if token.begins_with(Ticket.DEBUT):   # il vient du serveur général, qui garde son compte
		var t := Ticket.lire(token)
		var joueur := accounts.user_of_ticket(t) if not t.is_empty() else {}
		if joueur.is_empty():
			_auth(pid, "logged_out", "")
		else:
			_connecter(pid, joueur, "")
		return
	var u := accounts.user_by_token(token)
	if u.is_empty() or not u["confirmed"] or Ticket.ailleurs():
		_auth(pid, "logged_out", "")
		return
	_login_ok(pid, u, token)


@rpc("any_peer", "call_remote", "reliable")
func a_forgot(ident: String) -> void:
	var pid := _sender()
	if accounts == null or Ticket.ailleurs():
		return
	var u := accounts.user_by_ident(ident)
	if u.is_empty():
		_auth(pid, "error", Langue.m("net.aucun_compte_avec_cet"))
		return
	if str(u["email"]) == "":
		_auth(pid, "error", Langue.m("net.pas_d_email_sur_ce_compte"))
		return
	_send_code(pid, u, "reset")


@rpc("any_peer", "call_remote", "reliable")
func a_reset(ident: String, code: String, password: String) -> void:
	var pid := _sender()
	if accounts == null or Ticket.ailleurs():
		return
	if password.length() < 6:
		_auth(pid, "error", Langue.m("net.le_mot_de_passe_doit_faire_au"))
		return
	var u := accounts.user_by_ident(ident)
	if u.is_empty() or not accounts.check_mail_code(u, "reset", code):
		_auth(pid, "error", Langue.m("net.code_incorrect_ou_trop_vieux"))
		return
	accounts.set_password(u, password)
	u["confirmed"] = true
	_login_ok(pid, u)


## L'eleve ajoute (ou change) son email : un code est envoye a la nouvelle adresse.
@rpc("any_peer", "call_remote", "reliable")
func a_set_email(email: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty():
		return
	email = Accounts.clean_email(email)
	if not Accounts.valid_email(email):
		_auth(pid, "error", Langue.m("net.cet_email_n_est_pas_valide"))
		return
	var other := accounts.user_by_email(email)
	if not other.is_empty() and other["id"] != u["id"]:
		_auth(pid, "error", Langue.m("net.cet_email_est_deja_utilise_par"))
		return
	u["pending_email"] = email
	u["code_sent"] = 0
	_send_code(pid, u, "email")


@rpc("any_peer", "call_remote", "reliable")
func a_confirm_email(code: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty() or str(u["pending_email"]) == "":
		return
	if not accounts.check_mail_code(u, "email", code):
		_auth(pid, "error", Langue.m("net.code_incorrect_ou_trop_vieux"))
		return
	accounts.set_email(u, u["pending_email"])
	_push_account(u)
	_auth(pid, "info", Langue.m("net.email_enregistre"))


@rpc("any_peer", "call_remote", "reliable")
func a_set_password(old: String, password: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty():
		return
	if not accounts.check_password(u, old):
		_auth(pid, "error", Langue.m("net.ancien_mot_de_passe_incorrect"))
		return
	if password.length() < 6:
		_auth(pid, "error", Langue.m("net.le_mot_de_passe_doit_faire_au"))
		return
	accounts.set_password(u, password)
	var t := accounts.new_token(u)
	_send(pid, "s_account", [accounts.public_view(u), t])
	_auth(pid, "info", Langue.m("net.mot_de_passe_change"))


## Le professeur cree un compte eleve (prenom, identifiant, mot de passe), deja dans son groupe.
@rpc("any_peer", "call_remote", "reliable")
func a_create_student(code: String, p_name: String, login: String, password: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty() or accounts.classes.get(code, {}).get("owner", "") != u["id"]:
		return
	if Ticket.ailleurs():   # le serveur général vient de créer ce compte : au lieu du prénom, son ticket
		var t := Ticket.lire(p_name)
		var eleve := accounts.user_of_ticket(t) if not t.is_empty() else {}
		if eleve.is_empty():
			_auth(pid, "error", Langue.m("net.code_incorrect_ou_trop_vieux"))
			return
		if not eleve["classes"].has(code):
			eleve["classes"].append(code)
			accounts.dirty = true
			_add_to_room(code, eleve)
		_push_account(u)
		_auth(pid, "info", Langue.m("net.compte_cree_pour_identifiant", [eleve["name"], t["identifiant"]]))
		return
	var nm := p_name.strip_edges().substr(0, 24)
	login = Accounts.clean_login(login)
	if nm == "":
		_auth(pid, "error", Langue.m("net.ecris_le_prenom_de_l_eleve"))
		return
	if not Accounts.valid_login(login):
		_auth(pid, "error", Langue.m("net.identifiant_3_a_24_lettres_sans"))
		return
	if not accounts.user_by_login(login).is_empty():
		_auth(pid, "error", Langue.m("net.l_identifiant_est_deja_pris", [login, accounts.free_login(login)]))
		return
	if password.length() < 4:
		_auth(pid, "error", Langue.m("net.le_mot_de_passe_doit_faire_au_2"))
		return
	var st := accounts.create_user(nm, login, "", password, false, true)
	st["classes"].append(code)
	_add_to_room(code, st)
	_push_account(u)
	_auth(pid, "info", Langue.m("net.compte_cree_pour_identifiant", [nm, login]))


## Le professeur donne un nouveau mot de passe a un eleve de son groupe.
@rpc("any_peer", "call_remote", "reliable")
func a_member_password(code: String, uid: String, password: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty() or accounts.classes.get(code, {}).get("owner", "") != u["id"]:
		return
	var st: Dictionary = accounts.users.get(uid, {})
	if Ticket.ailleurs() and uid == "":   # il va créer un élève sur le serveur général
		_auth(pid, "permis", Ticket.permis(u["id"], ""))
		return
	if st.is_empty() or not st["classes"].has(code):
		return
	if Ticket.ailleurs():
		_auth(pid, "permis", Ticket.permis(u["id"], uid))
		return
	if password.length() < 4:
		_auth(pid, "error", Langue.m("net.le_mot_de_passe_doit_faire_au_2"))
		return
	accounts.set_password(st, password)
	_auth(pid, "info", Langue.m("net.nouveau_mot_de_passe_pour", [st["name"], st["login"]]))


func _add_to_room(code: String, st: Dictionary) -> void:
	if not _rooms.has(code):
		return
	_use_room(code)
	if not _students.has(st["id"]):
		_students[st["id"]] = {"key": st["id"], "name": st["name"], "peer": -1, "online": false,
			"group": "", "program": BlockDefs.sanitize(st["program"]), "ui": {}, "acc": st["id"]}
	_room["dirty"] = true


@rpc("any_peer", "call_remote", "reliable")
func a_logout(token: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty():
		return
	u["tokens"].erase(token)
	accounts.dirty = true
	_leave_room(pid)
	_peers.erase(pid)


@rpc("any_peer", "call_remote", "reliable")
func a_join_class(code: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty():
		return
	code = code.strip_edges().to_upper()
	if not accounts.classes.has(code):
		_auth(pid, "error", Langue.m("net.ce_code_de_groupe_n_existe_pas"))
		return
	if accounts.classes[code]["owner"] == u["id"]:
		_auth(pid, "error", Langue.m("net.c_est_ton_propre_groupe"))
		return
	if not u["classes"].has(code):
		u["classes"].append(code)
		accounts.dirty = true
		_add_to_room(code, u)
	_push_account(u)
	var owner: Dictionary = accounts.users.get(accounts.classes[code]["owner"], {})
	if not owner.is_empty():
		_push_account(owner)
	_auth(pid, "info", Langue.m("net.tu_as_rejoint_le_groupe", [accounts.classes[code]["name"]]))


@rpc("any_peer", "call_remote", "reliable")
func a_leave_class(code: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty() or not u["classes"].has(code):
		return
	u["classes"].erase(code)
	accounts.dirty = true
	if _rooms.has(code):
		_use_room(code)
		if _students.has(u["id"]) and not _students[u["id"]]["online"]:
			_students.erase(u["id"])
			_room["dirty"] = true
	_push_account(u)
	var owner: Dictionary = accounts.users.get(accounts.classes.get(code, {}).get("owner", ""), {})
	if not owner.is_empty():
		_push_account(owner)


@rpc("any_peer", "call_remote", "reliable")
func a_class_create(cname: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty() or not u["admin"]:
		return
	cname = cname.strip_edges().substr(0, 40)
	if cname == "":
		_auth(pid, "error", Langue.m("net.donne_un_nom_au_groupe"))
		return
	var c := accounts.create_class(u, cname)
	_push_account(u)
	_auth(pid, "info", Langue.m("net.groupe_cree_code", [cname, c["code"]]))


@rpc("any_peer", "call_remote", "reliable")
func a_class_delete(code: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty() or accounts.classes.get(code, {}).get("owner", "") != u["id"]:
		return
	var mem := accounts.members(code)
	for p in _peers.keys():
		if _peers[p].get("room", "") == code:
			_peers[p]["role"] = "account"
			_peers[p]["room"] = ""
			_send(p, "s_left_class", [Langue.m("net.le_groupe_a_ete_supprime")])
	_rooms.erase(code)
	_use_room("")
	accounts.delete_class(code)
	_push_account(u)
	for m in mem:
		_push_account(m)


## Envoie le code d'une classe : via "mail", "message" (dans le jeu) ou "both".
@rpc("any_peer", "call_remote", "reliable")
func a_invite(code: String, ident: String, via: String) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty() or accounts.classes.get(code, {}).get("owner", "") != u["id"]:
		return
	ident = ident.strip_edges().to_lower()
	var c: Dictionary = accounts.classes[code]
	var target := accounts.user_by_ident(ident)
	var email := ident if ident.contains("@") else str(target.get("email", ""))
	var done: Array = []
	if via == "message":
		if target.is_empty():
			_auth(pid, "error", Langue.m("net.aucun_compte_avec_cet"))
			return
		accounts.add_message(target, u["name"], Langue.m("net.rejoins_mon_groupe", [Langue.brut(str(c["name"])), code]), code)
		_push_account(target)
		done.append("message")
	else:
		if not Accounts.valid_email(email):
			_auth(pid, "error", Langue.m("net.pas_d_email_valide_pour", [ident]))
			return
		if target.is_empty():
			target = accounts.user_by_email(email)
		_mail(email, str(target.get("langue", _langue_de(pid)[0])), "rc",   # les groupes sont dans Robot Combat
			Langue.m("mail.sujet_invitation", [Langue.brut(str(c["name"])), JEUX["rc"]]),
			Langue.m("mail.t_invite", [_html(str(u["name"]))]), [
			Langue.m("mail.groupe", ["<b>%s</b>" % _html(str(c["name"]))]), Langue.m("mail.code_du_groupe"), "#" + code,
			Langue.m("mail.va_sur", [_lien()])])
		done.append("mail")
	_auth(pid, "info", Langue.m("net.code_envoye_a", [ident, " + ".join(PackedStringArray(done))]))


@rpc("any_peer", "call_remote", "reliable")
func a_msg_delete(index: int) -> void:
	var u := _user_of(_sender())
	if u.is_empty() or index < 0 or index >= u["messages"].size():
		return
	u["messages"].remove_at(index)
	accounts.dirty = true
	_push_account(u)


## Entre dans une classe : maitre si c'est la sienne, eleve si on en fait partie.
@rpc("any_peer", "call_remote", "reliable")
func a_enter_class(code: String, program: Array) -> void:
	var pid := _sender()
	var u := _user_of(pid)
	if u.is_empty() or not accounts.classes.has(code):
		return
	_leave_room(pid)
	var mine: bool = accounts.classes[code]["owner"] == u["id"]
	if not mine and not u["classes"].has(code):
		_auth(pid, "error", Langue.m("net.tu_ne_fais_pas_partie_de_ce"))
		return
	_use_room(code)
	if mine:
		_peers[pid] = {"role": "master", "key": "", "room": code, "acc": u["id"]}
		_send(pid, "s_welcome", ["", "master"])
		_send_full_state(pid)
		_room["dirty"] = true
		return
	var prog: Array = BlockDefs.sanitize(u["program"])
	if prog.is_empty():
		prog = BlockDefs.sanitize(program)
	_student_enter(pid, u["id"], u["name"], prog, u["id"])


@rpc("any_peer", "call_remote", "reliable")
func a_exit_class() -> void:
	var pid := _sender()
	if _user_of(pid).is_empty():
		return
	_leave_room(pid)


func _leave_room(pid: int) -> void:
	if not _peers.has(pid):
		return
	var p: Dictionary = _peers[pid]
	if p["role"] == "student" or p["role"] == "master":
		_use_room(p.get("room", ""))
		if p["role"] == "student" and _students.has(p["key"]) and _students[p["key"]]["peer"] == pid:
			_students[p["key"]]["online"] = false
			_remove_tests_of(p["key"])
		_room["dirty"] = true
	p["role"] = "account"
	p["room"] = ""
	p["key"] = ""



# ================================================================ Jeu de role (mondes persistants)
# Le serveur fait tourner les mondes (RpgWorld) et sauvegarde les Gloupons dans <donnees>/rpg/<monde>/.
# Monde "main" : le monde principal (serveur avec comptes). Monde "classe_<code>" : celui d'une classe.
# Un Gloupon appartient a un compte (ou, sans comptes, au prenom de l'eleve dans la classe).

const RPG_CMDS := ["move", "attack", "pickup", "follow", "talk", "stop", "use", "equip", "unequip", "stat", "buy", "sell", "repair",
	"stock_put", "stock_take", "throw", "prog_save", "prog_load", "prog_del", "stock_move", "stock_vers", "stock_page", "inv_split", "pet_put", "pet_take", "pet_move", "pet_split", "pet_garde", "retour_stop", "quest_accept", "quest_done", "quest_drop", "quest_choix", "respawn", "say", "prog_set", "prog_run", "debug",
	"mastery_up", "learn", "skill", "enhance", "imbue", "break", "party_invite", "party_accept", "party_refuse", "party_leave", "ping",
	"job_set", "job_suit", "cart_buy", "cart_dismiss", "cart_ride", "horse_buy", "horse_ride", "corps", "goods_buy", "goods_sell",
	"duel_ask", "duel_accept", "duel_refuse", "revive", "travel", "button", "hotbar",
	"inv_move", "party_mode", "trade_ask", "trade_accept", "trade_refuse", "trade_put", "trade_take", "trade_gold", "trade_ok", "trade_cancel",
	"vue_3d", "guild_create", "guild_ask", "guild_accept", "guild_refuse", "guild_leave", "guild_sp", "guild_or_put", "guild_or_take"]
const RPG_MAX_CHARS := 5


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_rpg_save_all()
	if what == NOTIFICATION_PREDELETE:
		Langue.finir()


func _rpg_save_all() -> void:
	for wid in _rpg:
		(_rpg[wid]["w"] as RpgWorld).save_all()


func _rpg_owner(peer: int) -> String:
	var p: Dictionary = _peers.get(peer, {})
	if str(p.get("acc", "")) != "":
		return "compte_" + str(p["acc"])
	return "eleve_" + str(p.get("key", "")).validate_filename()


func _rpg_wid(peer: int, kind: String) -> String:
	if accounts != null and (kind == "main" or str(_peers.get(peer, {}).get("role", "")) == "account"):
		return "main"   # compte sans classe : toujours le monde principal
	var room := str(_peers.get(peer, {}).get("room", ""))
	return "classe_" + (room if room != "" else "locale").validate_filename()


func _rpg_world(wid: String) -> RpgWorld:
	if not _rpg.has(wid):
		var w: RpgWorld = preload("res://scripts/rpg/monde_routes.gd").new() if wid == "main" else RpgWorld.new()
		w.vm = RpgVM.new(w)
		w.store = RpgStore.new(_data_dir.path_join("rpg").path_join(wid))
		w.setup()
		var st = w.store.index.get("reglages", {})
		if st is Dictionary:
			w.apply_settings(st)
		_rpg[wid] = {"w": w, "acc": 0.0, "push": 0.0, "status": 0.0}
		print("Jeu de rôle : monde %s ouvert" % wid)
	return _rpg[wid]["w"]


func _rpg_map_info(w: RpgWorld) -> Dictionary:
	var info := {"w": w.w, "h": w.h, "tile": w.tile, "sector": w.sector,
		"horloge": Time.get_unix_time_from_system()}   # Rare Earth Road Online en tire l'heure du jour ; le jeu 2D l'ignore
	if w.layout.has("zones"):
		info["grandes_routes"] = w.atlas_png
		info["villes_interieurs"] = w.layout.has("buildings")
		info["villes_quartiers"] = true
	return info


## Qui peut jouer au Jeu de role : eleve ou professeur d'une classe, ou compte connecte sans classe (monde principal).
func _rpg_ok(peer: int) -> bool:
	return _peers.has(peer) and str(_peers[peer].get("role", "")) in ["student", "master", "account"]


func _rpg_send_list(peer: int, kind: String) -> void:
	var w := _rpg_world(_rpg_wid(peer, kind))
	var out: Array = []
	for saved in w.store.chars_of(_rpg_owner(peer)):
		var c: Dictionary = w.chars.get(saved["id"], saved)
		out.append({"id": c["id"], "nom": c["nom"], "niveau": RpgData.niveau_vu(c), "or": c["or"], "couleur": c.get("couleur", "#ffffff"),
			"xp": c.get("xp", 0), "corps": c.get("corps", {}),
			"look": RpgWorld.look_of(c), "metier": c.get("metier", ""), "tenue": c.get("tenue", false)})
	# choix du monde (classe / principal) seulement pour qui est dans une classe
	_send(peer, "s_rpg_chars", [kind, out, accounts != null and str(_peers.get(peer, {}).get("role", "")) != "account"])


@rpc("any_peer", "call_remote", "reliable")
func c_rpg_list(kind: String) -> void:
	var peer := _sender()
	if _rpg_ok(peer):
		_rpg_send_list(peer, kind)


@rpc("any_peer", "call_remote", "reliable")
func c_rpg_create(kind: String, nm: String, col: String) -> void:
	var peer := _sender()
	if not _rpg_ok(peer):
		return
	var w := _rpg_world(_rpg_wid(peer, kind))
	var owner := _rpg_owner(peer)
	nm = nm.strip_edges().substr(0, 16)
	if nm.length() < 2 or w.store.chars_of(owner).size() >= RPG_MAX_CHARS:
		_send(peer, "s_rpg_error", [Langue.m("net.impossible_de_creer_ce_gloupon", [RPG_MAX_CHARS])])
		return
	var refus := Noms.refus(nm, _langue_de(peer)[0])
	if refus != "":
		_send(peer, "s_rpg_error", [refus])
		return
	if not RpgScreen.COLORS.has(col):
		col = RpgScreen.COLORS[0]
	w.store.add_char(RpgWorld.new_character(w.store.new_id(), owner, nm, col, {}))
	_rpg_send_list(peer, kind)


@rpc("any_peer", "call_remote", "reliable")
func c_rpg_delete(kind: String, cid: String) -> void:
	var peer := _sender()
	if not _rpg_ok(peer):
		return
	var w := _rpg_world(_rpg_wid(peer, kind))
	var owner := _rpg_owner(peer)
	if (w.store.index["comptes"].get(owner, []) as Array).has(cid) and not w.pc_of.has(cid):
		w.store.delete_char(owner, cid)
		RpgWorld.RpgGuildes.oublier(w, cid)
		RpgWorld.RpgGuildes.garder(w)
	_rpg_send_list(peer, kind)


@rpc("any_peer", "call_remote", "reliable")
func c_rpg_join(kind: String, cid: String) -> void:
	var peer := _sender()
	if not _rpg_ok(peer):
		return
	_rpg_drop(peer)
	var wid := _rpg_wid(peer, kind)
	var w := _rpg_world(wid)
	var owner := _rpg_owner(peer)
	if not (w.store.index["comptes"].get(owner, []) as Array).has(cid):
		_send(peer, "s_rpg_error", [Langue.m("net.ce_gloupon_n_est_pas_a_toi")])
		return
	# deja en jeu sur une autre connexion (page rechargee) : l'ancienne est remplacee
	for other in _rpg_peers.keys():
		if str(_rpg_peers[other]["wid"]) == wid and str(_rpg_peers[other]["cid"]) == cid:
			_rpg_peers.erase(other)
			if multiplayer.get_peers().has(other):
				link.s_replaced.rpc_id(other)
	var c: Dictionary = w.chars.get(cid, {})
	if c.is_empty():
		c = w.store.load_char(cid)
		if c.is_empty():
			_send(peer, "s_rpg_error", [Langue.m("net.gloupon_introuvable")])
			return
	w.langues[cid] = _langue_de(peer)[0]
	w.vue_3d.erase(cid)   # la version 3D le redit en entrant
	w.join(c)
	_rpg_peers[peer] = {"wid": wid, "cid": cid, "since": 0}
	var progs: Dictionary = c.get("programmes", {})
	var info := _rpg_map_info(w)
	info.merge({"wid": wid, "cid": cid, "prog": progs.get(str(c.get("prog_actif", "principal")), [])})
	_send(peer, "s_rpg_joined", [info])


## Professeur : commandes sur le monde de sa classe.
@rpc("any_peer", "call_remote", "reliable")
## Gloupons des eleves de la classe du professeur qui jouent dans le monde principal.
func _rpg_class_in_main(master: int) -> Array:
	var out: Array = []
	if not _rpg.has("main"):
		return out
	var room := str(_peers.get(master, {}).get("room", ""))
	for peer in _rpg_peers:
		var rp: Dictionary = _rpg_peers[peer]
		if str(rp["wid"]) == "main" and _peers.has(peer) and str(_peers[peer].get("room", "")) == room and room != "":
			out.append(str(rp["cid"]))
	return out


## Tableau de bord du professeur : le monde de la classe + ses eleves partis dans le monde principal.
func _rpg_master_rows(master: int) -> Array:
	var rows: Array = []
	for r in _rpg_world(_rpg_wid(master, "classe")).admin_rows():
		r["monde"] = "classe"
		rows.append(r)
	var mine := _rpg_class_in_main(master)
	if not mine.is_empty():
		for r in (_rpg["main"]["w"] as RpgWorld).admin_rows():
			if mine.has(str(r["cid"])):
				r["monde"] = "main"
				rows.append(r)
	return rows


@rpc("any_peer", "call_remote", "reliable")
func m_rpg_ctl(op: String, arg: Dictionary) -> void:
	var pid := _sender()
	if not _is_master(pid):
		return
	var w := _rpg_world(_rpg_wid(pid, "classe"))
	var mine := _rpg_class_in_main(pid)
	var main_w: RpgWorld = _rpg["main"]["w"] if not mine.is_empty() else null
	# action sur un seul Gloupon : dans le monde principal seulement s'il est a un eleve de la classe
	var cid := str(arg.get("cid", ""))
	var cw := w
	if str(arg.get("monde", "classe")) == "main":
		cw = main_w if mine.has(cid) else null
	match op:
		"open": pass
		"settings": w.apply_settings(arg)
		"home":
			if cw != null:
				cw.send_home(cid)
		"home_all":
			for c in w.pc_of.keys():
				w.send_home(str(c))
			for c in mine:
				main_w.send_home(str(c))
		"say":
			w.teacher_say(str(arg.get("txt", "")))
			for c in mine:
				main_w.log_to(str(c), Langue.m("net.professeur") + str(arg.get("txt", "")).left(200), "warn")
				main_w.push_event(str(c), {"k": "prof", "txt": str(arg.get("txt", "")).left(200)})
		"give":
			if cw != null:
				cw.teacher_give(cid, arg)
		"give_all":
			for c in w.pc_of.keys():
				w.teacher_give(str(c), arg)
			for c in mine:
				main_w.teacher_give(str(c), arg)
		"forget":
			if cw != null and cw.chars.has(cid):
				cw.chars[cid]["memoire"] = {"v": {}, "l": {}}
		"stop_prog":
			if cw != null and cw.vm != null:
				cw.vm.set_running(cid, false)
		"stop_all":
			if w.vm != null:
				for c in w.pc_of.keys():
					w.vm.set_running(str(c), false)
			for c in mine:
				main_w.vm.set_running(str(c), false)
		"prog":
			if cw != null and cw.chars.has(cid):
				var c: Dictionary = cw.chars[cid]
				_send(pid, "s_rpg_prog", [cid, str(c["nom"]), (c.get("programmes", {}) as Dictionary).get(str(c.get("prog_actif", "principal")), [])])
	_send(pid, "s_rpg_status", [_rpg_master_rows(pid), w.settings()])


@rpc("authority", "call_remote", "reliable")
func s_rpg_status(rows: Array, settings: Dictionary) -> void:
	if not _from_server():
		return
	rpg_status = {"rows": rows, "settings": settings, "open": true}
	rpg_status_changed.emit()


@rpc("authority", "call_remote", "reliable")
func s_rpg_prog(cid: String, nom: String, prog: Array) -> void:
	if not _from_server():
		return
	rpg_prog_received.emit(cid, nom, prog)


@rpc("any_peer", "call_remote", "reliable")
func c_rpg_leave() -> void:
	_rpg_drop(_sender())


func _rpg_drop(peer: int) -> void:
	if not _rpg_peers.has(peer):
		return
	var rp: Dictionary = _rpg_peers[peer]
	_rpg_peers.erase(peer)
	if _rpg.has(rp["wid"]):
		var w: RpgWorld = _rpg[rp["wid"]]["w"]
		w.leave(str(rp["cid"]))
		w.langues.erase(str(rp["cid"]))


@rpc("any_peer", "call_remote", "reliable")
func c_rpg_sector(sx: int, sy: int) -> void:
	var peer := _sender()
	if not _rpg_peers.has(peer):
		return
	var w: RpgWorld = _rpg[_rpg_peers[peer]["wid"]]["w"]
	var sw := (w.w + w.sector - 1) / w.sector
	var sh := (w.h + w.sector - 1) / w.sector
	if sx < 0 or sy < 0 or sx >= sw or sy >= sh:
		return
	_send(peer, "s_rpg_sector", [sx, sy, w.sector_data(sx, sy).compress(FileAccess.COMPRESSION_DEFLATE)])


## Professeur : regarder l'ecran de Jeu de role d'un eleve de sa classe (key vide = arreter).
@rpc("any_peer", "call_remote", "reliable")
func c_rpg_watch(key: String) -> void:
	var pid := _sender()
	if not _is_master(pid):
		return
	if key == "":
		_rpg_watchers.erase(pid)
	else:
		_rpg_watchers[pid] = {"key": key.substr(0, 64), "wid": "", "cid": "", "since": 0}


## Connexion RPG ({wid, cid}) de l'eleve regarde par ce professeur (meme classe), ou {}.
func _rpg_watch_target(master: int) -> Dictionary:
	var wt: Dictionary = _rpg_watchers.get(master, {})
	var room := str(_peers.get(master, {}).get("room", ""))
	if wt.is_empty():
		return {}
	for peer in _rpg_peers:
		var p: Dictionary = _peers.get(peer, {})
		# monde de la classe ou monde principal : on cherche l'eleve dans tous les mondes
		if room != "" and str(p.get("key", "")) == str(wt["key"]) and str(p.get("room", "")) == room:
			return _rpg_peers[peer]
	return {}


@rpc("any_peer", "call_remote", "reliable")
func c_rpg_wsector(sx: int, sy: int) -> void:
	var pid := _sender()
	var rp := _rpg_watch_target(pid)
	if rp.is_empty() or not _rpg.has(rp["wid"]):
		return
	var w: RpgWorld = _rpg[rp["wid"]]["w"]
	var sw := (w.w + w.sector - 1) / w.sector
	var sh := (w.h + w.sector - 1) / w.sector
	if sx < 0 or sy < 0 or sx >= sw or sy >= sh:
		return
	_send(pid, "s_rpg_wsector", [sx, sy, w.sector_data(sx, sy).compress(FileAccess.COMPRESSION_DEFLATE)])


func _rpg_push_watchers(wid: String, w: RpgWorld) -> void:
	for mp in _rpg_watchers:
		var wt: Dictionary = _rpg_watchers[mp]
		var rp := _rpg_watch_target(mp)
		if rp.is_empty() or str(rp["wid"]) != wid:
			continue
		if str(wt["cid"]) != str(rp["cid"]) or str(wt["wid"]) != wid:
			wt["cid"] = str(rp["cid"])
			wt["wid"] = wid
			wt["since"] = 0
			var c: Dictionary = w.chars.get(wt["cid"], {})
			var progs: Dictionary = c.get("programmes", {})
			var info := _rpg_map_info(w)
			info.merge({"key": wt["key"], "cid": wt["cid"],
				"prog": progs.get(str(c.get("prog_actif", "principal")), [])})
			_send(mp, "s_rpg_wjoined", [info])
		var v := w.view(str(wt["cid"]), int(wt["since"]))
		for m in v.get("log", []):
			wt["since"] = maxi(int(wt["since"]), int(m[0]))
		_send(mp, "s_rpg_wview", [v])


@rpc("any_peer", "call_remote", "reliable")
func c_rpg_cmd(cmd: Dictionary) -> void:
	var peer := _sender()
	if not _rpg_peers.has(peer) or not RPG_CMDS.has(str(cmd.get("k", ""))):
		return
	cmd.erase("src")   # un client ne peut pas se faire passer pour un programme
	if str(cmd["k"]) == "prog_set" and BlockDefs.count_blocks(cmd.get("prog", [])) > 5000:
		return
	var rp: Dictionary = _rpg_peers[peer]
	(_rpg[rp["wid"]]["w"] as RpgWorld).command(str(rp["cid"]), cmd)


func _rpg_process(delta: float) -> void:
	for wid in _rpg:
		var r: Dictionary = _rpg[wid]
		var w: RpgWorld = r["w"]
		r["status"] = float(r.get("status", 0.0)) - delta
		if float(r["status"]) <= 0.0:
			r["status"] = 1.0
			for pid in _peers:
				if _peers[pid]["role"] == "master" and _rpg_wid(pid, "classe") == wid:
					_send(pid, "s_rpg_status", [_rpg_master_rows(pid), w.settings()])
		if w.pc_of.is_empty():
			continue   # personne : le monde attend (pas de progression hors connexion)
		r["acc"] = float(r["acc"]) + delta
		var n := 0
		while float(r["acc"]) >= RpgWorld.DT and n < 5:
			w.step()
			r["acc"] = float(r["acc"]) - RpgWorld.DT
			n += 1
		if float(r["acc"]) > 1.0:
			r["acc"] = 0.0
		r["push"] = float(r["push"]) - delta
		if float(r["push"]) <= 0.0:
			r["push"] = 0.1
			for peer in _rpg_peers:
				var rp: Dictionary = _rpg_peers[peer]
				if str(rp["wid"]) != wid:
					continue
				var v := w.view(str(rp["cid"]), int(rp["since"]))
				for m in v.get("log", []):
					rp["since"] = maxi(int(rp["since"]), int(m[0]))
				_send(peer, "s_rpg_view", [v])
			_rpg_push_watchers(wid, w)


# ---------------------------------------------------------------- Jeu de role : cote client

func rpg_list(kind: String) -> void:
	_to_server("c_rpg_list", [kind])


func rpg_create(kind: String, nm: String, col: String) -> void:
	_to_server("c_rpg_create", [kind, nm, col])


func rpg_delete(kind: String, cid: String) -> void:
	_to_server("c_rpg_delete", [kind, cid])


func rpg_join(kind: String, cid: String) -> void:
	rpg = {"info": {}, "view": {}, "new": false, "sectors": [], "asked": {}}
	_to_server("c_rpg_join", [kind, cid])


func rpg_leave() -> void:
	rpg = {}
	_to_server("c_rpg_leave", [])


func rpg_sector(sx: int, sy: int) -> void:
	var k := "%d,%d" % [sx, sy]
	if rpg.is_empty() or rpg["asked"].has(k):
		return
	rpg["asked"][k] = true
	_to_server("c_rpg_sector", [sx, sy])


func rpg_cmd(cmd: Dictionary) -> void:
	_to_server("c_rpg_cmd", [cmd])


func rpg_watch_start(key: String) -> void:
	rpg_watch = {"info": {}, "fresh": false, "view": {}, "new": false, "sectors": [], "asked": {}}
	_to_server("c_rpg_watch", [key])


func rpg_watch_stop() -> void:
	rpg_watch = {}
	_to_server("c_rpg_watch", [""])


func rpg_wsector(sx: int, sy: int) -> void:
	var k := "%d,%d" % [sx, sy]
	if rpg_watch.is_empty() or rpg_watch["asked"].has(k):
		return
	rpg_watch["asked"][k] = true
	_to_server("c_rpg_wsector", [sx, sy])


@rpc("authority", "call_remote", "reliable")
func s_rpg_wjoined(info: Dictionary) -> void:
	if not _from_server() or rpg_watch.is_empty():
		return
	rpg_watch["info"] = info
	rpg_watch["fresh"] = true
	rpg_watch["asked"] = {}
	rpg_watch["sectors"] = []
	rpg_watch["view"] = {}
	rpg_watch["new"] = false


@rpc("authority", "call_remote", "reliable")
func s_rpg_wsector(sx: int, sy: int, data: PackedByteArray) -> void:
	if not _from_server() or rpg_watch.is_empty() or rpg_watch["info"].is_empty():
		return
	var sz := int(rpg_watch["info"].get("sector", 32))
	rpg_watch["sectors"].append([sx, sy, data.decompress(sz * sz, FileAccess.COMPRESSION_DEFLATE)])


@rpc("authority", "call_remote", "unreliable_ordered")
func s_rpg_wview(v: Dictionary) -> void:
	if not _from_server() or rpg_watch.is_empty():
		return
	var logs: Array = []
	if rpg_watch.get("new", false):
		logs = rpg_watch["view"].get("log", [])
	logs.append_array(v.get("log", []))
	v["log"] = logs
	rpg_watch["view"] = v
	rpg_watch["new"] = true


@rpc("authority", "call_remote", "reliable")
func s_rpg_chars(kind: String, list: Array, has_main: bool) -> void:
	if not _from_server():
		return
	rpg["kind"] = kind
	rpg["has_main"] = has_main   # avant le signal : l'ecran de choix en a besoin pour afficher le choix du monde
	rpg_chars.emit(list)


@rpc("authority", "call_remote", "reliable")
func s_rpg_joined(info: Dictionary) -> void:
	if not _from_server() or rpg.is_empty():
		return
	rpg["info"] = info
	rpg_joined.emit()


@rpc("authority", "call_remote", "reliable")
func s_rpg_sector(sx: int, sy: int, data: PackedByteArray) -> void:
	if not _from_server() or rpg.is_empty():
		return
	var sz := int(rpg["info"].get("sector", 32))
	rpg["sectors"].append([sx, sy, data.decompress(sz * sz, FileAccess.COMPRESSION_DEFLATE)])


@rpc("authority", "call_remote", "unreliable_ordered")
func s_rpg_view(v: Dictionary) -> void:
	if not _from_server() or rpg.is_empty():
		return
	var logs: Array = []
	if rpg.get("new", false):   # vue precedente pas encore lue : on garde ses messages
		logs = rpg["view"].get("log", [])
	logs.append_array(v.get("log", []))
	v["log"] = logs
	rpg["view"] = v
	rpg["new"] = true


@rpc("authority", "call_remote", "reliable")
func s_rpg_error(msg: String) -> void:
	if not _from_server():
		return
	error_msg.emit(msg)
