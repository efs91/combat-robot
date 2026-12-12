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

signal connected_ok
signal connection_failed(msg: String)
signal disconnected(msg: String)
signal error_msg(msg: String)
signal lobby_changed
signal program_changed(key: String)
signal ui_changed(key: String)
signal my_program_received(program: Array)
signal sim_started(mid: int)
signal sim_snapshot(mid: int)
signal sim_ended(mid: int)

const WS_PORT := 9080
const HTTP_PORT := 8080
const SNAP_EVERY := 2          # 1 instantane tous les 2 pas de simulation (15 / s)
const BUF := 8 * 1024 * 1024

# ------------------------------------------------------------ cote client
var role := ""                 # "", "student", "master", "server"
var is_host := false           # ce programme fait aussi serveur
var offline := false
var my_key := ""
var my_name := ""
var lobby := {"students": {}, "groups": {}, "matches": {}, "locked": false}
var lobby_time := 0            # Time.get_ticks_msec() a la reception du lobby
var programs := {}             # (maitre) programme de chaque eleve
var ui_states := {}            # (maitre) etat d'ecran de chaque eleve
var sims := {}                 # mid -> {"info": {...}, "snap": {}, "res": null}
var _pending_hello: Array = []

# ------------------------------------------------------------ cote serveur
var master_code := "prof"
var _students := {}            # key -> {name, peer, online, group, program, ui}
var _peers := {}               # peer_id -> {role, key}
var _groups := {}              # gid -> {name, color}
var _matches := {}             # mid -> match record
var _next_mid := 1
var _next_gid := 1
var _locked := false
var _acc := 0.0
var _ticks := 0
var _lobby_dirty := false
var _lobby_cool := 0.0
var _server_running := false
var web: WebServer = null


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# ================================================================ connexion

func _new_peer() -> WebSocketMultiplayerPeer:
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = BUF
	peer.outbound_buffer_size = BUF
	peer.max_queued_packets = 8192
	return peer


## Le PC du maitre heberge la classe (et sert le jeu web aux eleves).
func host(code: String, with_master: bool = true, with_web: bool = true) -> Error:
	reset()
	var peer := _new_peer()
	var err := peer.create_server(WS_PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	master_code = code if code != "" else "prof"
	is_host = true
	_server_running = true
	if with_master:
		role = "master"
		_peers[1] = {"role": "master", "key": ""}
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
	lobby = {"students": {}, "groups": {}, "matches": {}, "locked": false}
	programs = {}
	ui_states = {}
	sims = {}
	_students = {}
	_peers = {}
	_groups = {}
	_matches = {}
	_locked = false
	_server_running = false
	_pending_hello = []


func local_addresses() -> Array:
	var out: Array = []
	for prefix in ["192.168.", "10.", "172."]:
		for a in IP.get_local_addresses():
			if a.begins_with(prefix) and not out.has(a):
				out.append(a)
	return out


func _on_connected_to_server() -> void:
	if _pending_hello.size() == 4:
		_to_server("c_hello", _pending_hello)


func _on_connection_failed() -> void:
	connection_failed.emit("Impossible de joindre le serveur.")
	reset()


func _on_server_disconnected() -> void:
	reset()
	disconnected.emit("Connexion au serveur perdue.")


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
	if multiplayer.multiplayer_peer == null:
		return
	if multiplayer.is_server():
		callv(method, args)
	else:
		callv("rpc_id", [1, method] + args)


func _master_peers() -> Array:
	var out: Array = []
	for pid in _peers:
		if _peers[pid]["role"] == "master":
			out.append(pid)
	return out


func _to_masters(method: String, args: Array) -> void:
	for pid in _master_peers():
		_send(pid, method, args)


func _is_master(pid: int) -> bool:
	return _peers.has(pid) and _peers[pid]["role"] == "master"


func _student_of(pid: int) -> Dictionary:
	if _peers.has(pid) and _peers[pid]["role"] == "student":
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

func _on_peer_connected(_pid: int) -> void:
	pass   # on attend c_hello


func _on_peer_disconnected(pid: int) -> void:
	if not multiplayer.is_server():
		return
	if _peers.has(pid):
		var p: Dictionary = _peers[pid]
		if p["role"] == "student" and _students.has(p["key"]):
			var st: Dictionary = _students[p["key"]]
			if st["peer"] == pid:
				st["online"] = false
				_remove_tests_of(p["key"])
		_peers.erase(pid)
		_lobby_dirty = true


@rpc("any_peer", "call_remote", "reliable")
func c_hello(p_name: String, as_master: bool, code: String, program: Array) -> void:
	var pid := _sender()
	if as_master:
		if code != master_code:
			_send(pid, "s_error", ["Code maître incorrect."])
			return
		_peers[pid] = {"role": "master", "key": ""}
		_send(pid, "s_welcome", ["", "master"])
		_send_full_state(pid)
		_lobby_dirty = true
		return
	var nm := p_name.strip_edges().substr(0, 24)
	if nm == "":
		_send(pid, "s_error", ["Écris ton prénom."])
		return
	var key := nm.to_lower()
	var prog := BlockDefs.sanitize(program)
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
		if not prog.is_empty():
			st["program"] = prog
	else:
		_students[key] = {"name": nm, "peer": pid, "online": true, "group": "", "program": prog, "ui": {}}
	_peers[pid] = {"role": "student", "key": key}
	_send(pid, "s_welcome", [key, "student"])
	_send(pid, "s_your_program", [_students[key]["program"].duplicate(true)])
	_to_masters("s_program", [key, _students[key]["program"]])
	# si un match est deja en cours pour cet eleve, il le recoit
	for mid in _matches:
		var m: Dictionary = _matches[mid]
		if m["phase"] != "prep" and m["sim"] != null and m["parts"].has(key):
			_send(pid, "s_sim_started", [mid, _sim_info(m)])
			if m["res"] != null:
				_send(pid, "s_sim_ended", [mid, m["res"]])
	_lobby_dirty = true


func _send_full_state(pid: int) -> void:
	for key in _students:
		_send(pid, "s_program", [key, _students[key]["program"]])
		if not _students[key]["ui"].is_empty():
			_send(pid, "s_ui", [key, _students[key]["ui"]])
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
	if st.is_empty() or _locked:
		return
	st["program"] = BlockDefs.sanitize(program)
	_to_masters("s_program", [_key_of(st), st["program"]])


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
	if st.is_empty() or not Maps.IDS.has(map_id):
		return
	var key := _key_of(st)
	var cur := _active_match_of(key)
	if cur >= 0 and _matches[cur]["phase"] == "run":
		_send(_sender(), "s_error", ["Un match est en cours : impossible de tester maintenant."])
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
		if m["phase"] == "run" and m["sim"] != null and m["parts"].has(key) and (m["live"] or m["kind"] == "test"):
			m["sim"].set_program(key, st["program"].duplicate(true))


func _key_of(st: Dictionary) -> String:
	return str(st["name"]).to_lower()


func _remove_tests_of(key: String) -> void:
	for mid in _matches.keys():
		var m: Dictionary = _matches[mid]
		if m["kind"] == "test" and m["owner"] == key:
			_matches.erase(mid)
			_lobby_dirty = true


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
		gname = "Groupe %d" % _next_gid
	var gid := "g%d" % _next_gid
	_groups[gid] = {"name": gname, "color": (_next_gid - 1) % Simulation.TEAM_COLORS.size()}
	_next_gid += 1
	_lobby_dirty = true


@rpc("any_peer", "call_remote", "reliable")
func m_group_delete(gid: String) -> void:
	if not _is_master(_sender()):
		return
	_groups.erase(gid)
	for k in _students:
		if _students[k]["group"] == gid:
			_students[k]["group"] = ""
	_lobby_dirty = true


@rpc("any_peer", "call_remote", "reliable")
func m_group_set(key: String, gid: String) -> void:
	if not _is_master(_sender()) or not _students.has(key):
		return
	_students[key]["group"] = gid if _groups.has(gid) else ""
	_lobby_dirty = true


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
	_lobby_dirty = true


func _team_label(i: int) -> String:
	var names := ["Rouges", "Bleus", "Verts", "Oranges", "Violets", "Cyans", "Roses", "Citrons",
		"Mandarines", "Prunes", "Océans", "Cerises"]
	return "Les " + names[i % names.size()] + ("" if i < names.size() else " %d" % (i / names.size() + 1))


@rpc("any_peer", "call_remote", "reliable")
func m_lock(locked: bool) -> void:
	if not _is_master(_sender()):
		return
	_locked = locked
	_lobby_dirty = true


@rpc("any_peer", "call_remote", "reliable")
func m_kick_offline() -> void:
	if not _is_master(_sender()):
		return
	for k in _students.keys():
		if not _students[k]["online"]:
			_students.erase(k)
	_lobby_dirty = true


## Cree un ou plusieurs matchs. cfg :
##  map, format ("solo"|"ffa"|"groups"|"random"), students [keys], groups [gids],
##  pair_groups bool, team_size int, duration s, prep s (0 = depart manuel par le maitre)
@rpc("any_peer", "call_remote", "reliable")
func m_create_matches(cfg: Dictionary) -> void:
	var pid := _sender()
	if not _is_master(pid):
		return
	var map_id := str(cfg.get("map", "course_1"))
	if not Maps.IDS.has(map_id):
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
		_send(pid, "s_error", ["Aucun participant : vérifie la sélection (élèves connectés, groupes...)."])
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
		title += (str(mm[1][0]) + " (seul)") if teams.size() == 1 else " vs ".join(PackedStringArray(mm[1]))
		m["title"] = title
		m["fmt"] = fmt
	_lobby_dirty = true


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
	_lobby_dirty = true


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
	_lobby_dirty = true


@rpc("any_peer", "call_remote", "reliable")
func m_clear_ended() -> void:
	if not _is_master(_sender()):
		return
	for id in _matches.keys():
		if _matches[id]["phase"] == "end":
			_matches.erase(id)
	_lobby_dirty = true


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
	_lobby_dirty = true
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
	_lobby_dirty = true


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
	_lobby_dirty = true


func _process(delta: float) -> void:
	if not _server_running or not multiplayer.is_server():
		return
	# preparations qui se terminent
	for id in _matches.keys():
		var m: Dictionary = _matches[id]
		if m["phase"] == "prep" and m["prep"] > 0.0:
			m["prep"] -= delta
			if m["prep"] <= 0.0:
				_launch(m, false)
	# simulation a pas fixe
	_acc += delta
	var steps := 0
	while _acc >= Simulation.DT and steps < 6:
		_acc -= Simulation.DT
		steps += 1
		_ticks += 1
		for id in _matches.keys():
			var m: Dictionary = _matches[id]
			if m["phase"] == "run":
				m["sim"].step()
				if m["sim"].phase == "ended":
					_finish(m)
				elif _ticks % SNAP_EVERY == 0:
					var snap: Dictionary = m["sim"].snapshot()
					for pid in _audience(m):
						_send(pid, "s_snap", [id, snap])
	if _acc > 1.0:
		_acc = 0.0
	# lobby
	_lobby_cool -= delta
	if _lobby_dirty and _lobby_cool <= 0.0:
		_lobby_dirty = false
		_lobby_cool = 0.15
		_broadcast_lobby()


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
	var data := {"students": st, "groups": _groups.duplicate(true), "matches": ms, "locked": _locked}
	for pid in _peers:
		_send(pid, "s_lobby", [data.duplicate(true)])
