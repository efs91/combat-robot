extends Node
## « Jeu en maintenance », avec l'heure où la mise à jour sera finie. Pendant une mise en ligne, l'appli d'équilibrage écrit
## maintenance.json sur le serveur web : {"jeux": {"rero": heure de fin prévue (Unix), "2d": ..., "rc": ...}}. Un jeu qui n'y est pas
## est prêt. On ne lit ce fichier que si l'on ne peut plus entrer : serveur arrêté, ou version du jeu dépassée.
## Fichier commun à Robot Combat, RERO et RERO 2D.

signal finie                 # la mise à jour est terminée
signal regarde               # redemandé : ce n'est pas encore fini
signal _su

const Serveurs := preload("res://scripts/net/serveurs.gd")
const LienRust := preload("res://scripts/net/lien_rust.gd")
const ENCORE := 15.0         # secondes entre deux demandes, tant que ce n'est pas fini
const ESSAIS := 4            # le serveur web redémarre aussi, une seconde
const OUBLI := 7200.0        # une annonce dépassée depuis si longtemps n'a pas été retirée : on n'en tient pas compte

var jeu := ""                # rero | 2d | rc
var montrer: Callable        # (titre, texte) : le dit au joueur ; rappelée quand l'heure change
var en_cours := false        # le joueur a été prévenu, on attend la fin
var adresse := str(Serveurs.LISTE[0]["adresse"]).replace("wss://", "https://").trim_suffix(LienRust.FIN) + "/maintenance.json"
var _fin := 0.0
var _cherche := false
var _attente := 0.0
var _oublie := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # une fenêtre met le jeu en pause


## Le jeu ne peut plus entrer. Est-ce une mise à jour ? Si oui, le joueur est prévenu et on surveille la fin.
func voir() -> bool:
	if _cherche:
		await _su
	elif en_cours:
		_ouvrir(_fin)
	else:
		_cherche = true
		_oublie = false
		var fin := -1.0
		for i in ESSAIS:
			fin = await _lire()
			if fin >= 0.0:
				break
			await get_tree().create_timer(2.0).timeout
		_cherche = false
		if fin > 0.0 and not _oublie:
			_ouvrir(fin)
		_su.emit()
	return en_cours


## Plus rien à attendre : le joueur est entré, ou il joue sans le serveur.
func oublier() -> void:
	en_cours = false
	_oublie = true


func _process(delta: float) -> void:
	if not en_cours or _cherche:
		return
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = ENCORE
	_cherche = true
	var fin := await _lire()
	_cherche = false
	if en_cours and fin > 0.0:
		_ouvrir(fin)
		regarde.emit()
	elif en_cours and fin == 0.0:
		en_cours = false
		finie.emit()
	_su.emit()


func _ouvrir(fin: float) -> void:
	_fin = fin
	_attente = ENCORE
	en_cours = true
	montrer.call(LienRust.phrase("Jeu en maintenance", "Game under maintenance"), texte(fin, Time.get_unix_time_from_system()))


## L'heure de fin prévue pour ce jeu ; 0 : pas de mise à jour ; -1 : pas de réponse.
func _lire() -> float:
	var h := HTTPRequest.new()
	h.timeout = 5.0
	add_child(h)
	var fin := -1.0
	if h.request(adresse + "?t=%d" % int(Time.get_unix_time_from_system())) == OK:
		var r: Array = await h.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] < 500:
			fin = prevue((r[3] as PackedByteArray).get_string_from_utf8(), jeu, Time.get_unix_time_from_system()) if r[1] == 200 else 0.0
	h.queue_free()
	return fin


static func prevue(contenu: String, quel_jeu: String, maintenant: float) -> float:
	var json := JSON.new()
	if json.parse(contenu) != OK or not json.data is Dictionary or not json.data.get("jeux") is Dictionary:
		return 0.0
	var fin: Variant = json.data["jeux"].get(quel_jeu)
	return float(fin) if (fin is float or fin is int) and fin > maintenant - OUBLI else 0.0


## L'heure est celle de l'appareil du joueur.
static func texte(fin: float, maintenant: float) -> String:
	var quand := LienRust.phrase("La mise à jour prend un peu plus de temps que prévu : encore quelques minutes.",
		"The update is taking a little longer than planned: a few more minutes.")
	if fin > maintenant:
		var l := Time.get_datetime_dict_from_unix_time(int(fin) + int(Time.get_time_zone_from_system()["bias"]) * 60)
		var mois: String = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][l["month"] - 1]
		quand = LienRust.phrase("Mise à jour terminée : %02d/%02d/%d vers %02dh%02d" % [l["day"], l["month"], l["year"], l["hour"], l["minute"]],
			"Update finished: %s %d, %d, around %02d:%02d" % [mois, l["day"], l["year"], l["hour"], l["minute"]])
	return quand + "\n" + LienRust.phrase("Laisse le jeu ouvert : il te préviendra dès que c'est prêt.", "Leave the game open: it will tell you as soon as it's ready.")
