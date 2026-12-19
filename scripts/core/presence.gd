extends Node
## Presence : signale a Cosludia Telemetry que le jeu est ouvert, et ou en est le joueur
## (jeu : Course, Combat, Strategie, Jeu de role, Menus, Professeur ; serveur du Jeu de role).
## Anonyme : un numero d'appareil tire au hasard (garde sur l'appareil) et un numero de session
## tire au hasard a chaque lancement. Ni nom, ni compte, ni email.
## Toutes les minutes, et des que le joueur change de jeu (au plus toutes les 10 s).

const URL := "https://telemetry.cosludia.fr/v1/events"
const KEY := "ct_QYXDy8jFEU3efWrvHO8CM7wb"                  # cle du jeu « Robot Combat » dans Cosludia Telemetry (vide = rien n'est envoye)
const EVERY := 60.0              # signe de vie
const MIN_GAP := 10.0            # changement de jeu : pas plus d'un envoi toutes les 10 s
const CHECK := 2.0
const CFG := "user://presence.cfg"

var _device := ""
var _session := ""
var _http: HTTPRequest = null
var _last := {}
var _since := 1e9                # secondes depuis le dernier envoi
var _check := 0.0


func _ready() -> void:
	if KEY == "" or DisplayServer.get_name() == "headless" or OS.has_feature("dedicated_server"):
		set_process(false)
		return
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	_device = str(cfg.get_value("presence", "appareil", ""))
	if _device.length() != 36:
		_device = _uuid()
		cfg.set_value("presence", "appareil", _device)
		cfg.save(CFG)
	_session = _uuid()
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	add_child(_http)


func _process(delta: float) -> void:
	_since += delta
	_check -= delta
	if _check > 0.0:
		return
	_check = CHECK
	if Net.role == "server":
		return   # serveur de jeu : ce n'est pas un joueur
	var st := _state()
	if _since >= EVERY or (st != _last and _since >= MIN_GAP):
		_send(st)


func _send(st: Dictionary) -> void:
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return   # envoi precedent pas fini : on reessaiera
	var body := {
		"gameKey": KEY,
		"deviceId": _device,
		"sessionId": _session,
		"edition": "dev" if OS.has_feature("editor") else "full",
		"platform": "webgl" if OS.has_feature("web") else OS.get_name().to_lower(),
		"events": [{"name": "presence", "props": st}],
	}
	var err := _http.request(URL, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body))
	if err == OK:
		_last = st
		_since = 0.0


## Ou en est le joueur, d'apres les ecrans ouverts.
func _state() -> Dictionary:
	var top := get_tree().root
	if _find(top, "MasterScreen", 3) != null:
		return {"jeu": "Professeur"}
	var rpg := _find(top, "RpgScreen", 3) as RpgScreen
	if rpg != null:
		return {"jeu": "Jeu de rôle", "serveur": _rpg_server(rpg)}
	if _find(top, "RtsScreen", 3) != null:
		return {"jeu": "Stratégie"}
	var ss := _find(top, "StudentScreen", 2) as StudentScreen
	if ss != null:
		if _find(ss, "ModeMenu", 1) != null:
			return {"jeu": "Menus"}
		return {"jeu": "Course" if _student_mode(ss) == "race" else "Combat"}
	return {"jeu": "Menus"}


func _rpg_server(rpg: RpgScreen) -> String:
	if not rpg.remote:
		return "Solo (sur l'appareil)"
	if rpg.kind == "main":
		return "Monde principal"
	for c in Net.account.get("classes", []):
		if c is Dictionary and str(c.get("code", "")) == Net.class_code:
			return "Classe : " + str(c.get("name", Net.class_code))
	return "Classe"


## Course ou combat : le mode choisi, sinon celui de la carte affichee.
func _student_mode(ss: StudentScreen) -> String:
	if ss._mode_f != "":
		return ss._mode_f
	if Net.offline_mode != "":
		return Net.offline_mode
	var i := ss.map_select.selected if ss.map_select != null else -1
	if i >= 0 and i < ss._map_ids.size():
		return Maps.mode_of(ss._map_ids[i])
	return "race"


## Premier ecran de ce type sous n (sans entrer dans les vues en miroir), jusqu'a depth niveaux.
func _find(n: Node, cls: String, depth: int) -> Node:
	if depth <= 0:
		return null
	for c in n.get_children():
		if c is SubViewport or c.is_queued_for_deletion():
			continue
		var s: Script = c.get_script()
		if s != null and s.get_global_name() == cls:
			return c
		var f := _find(c, cls, depth - 1)
		if f != null:
			return f
	return null


static func _uuid() -> String:
	var b := Crypto.new().generate_random_bytes(16)
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	var h := b.hex_encode()
	return "%s-%s-%s-%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20, 12)]
