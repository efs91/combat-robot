extends Node
## Noeud « Link » de Net : le serveur y donne sa version des la connexion. Il est a part de net.gd car Godot numerote
## les fonctions reseau d'un script dans l'ordre : une de plus dans net.gd et une ancienne version du jeu ne comprend
## plus rien, meme pas « mets-toi a jour ». Ne jamais changer la liste des fonctions reseau d'ici.

signal outdated
signal replaced

const VERSION := 2   # a augmenter si un changement du reste du code rend les anciennes versions du jeu inutilisables

## Des serveurs en ligne plus anciens, où l'on peut jouer quand même : leurs règles ne diffèrent que par des récompenses de quêtes.
const REGLES_PROCHES := ["d24e26c573"]

const DEMANDE_LANGUES := "langues"   # ce que demande un client qu'on déploie (addons/langues de Rare Earth Road Online)

static var _version := ""
static var _langues := PackedByteArray()   # la réponse, préparée une seule fois
var _servis := {}                          # une réponse par connexion


func _ready() -> void:
	(multiplayer as SceneMultiplayer).peer_packet.connect(_on_packet)
	multiplayer.peer_disconnected.connect(func(pid: int) -> void: _servis.erase(pid))


## Le serveur donne ses fichiers de langue. C'est un message simple, pas une fonction réseau : la liste ne change pas.
func _on_packet(pid: int, data: PackedByteArray) -> void:
	if not multiplayer.is_server() or _servis.has(pid) or data != DEMANDE_LANGUES.to_utf8_buffer():
		return
	_servis[pid] = true
	if _langues.is_empty():
		var fichiers := {}
		for lg: String in Langue.LANGUES:
			fichiers[lg] = FileAccess.get_file_as_string(Langue.DOSSIER + lg + ".json").replace("\r", "")
		_langues = var_to_bytes({"version": version(), "fichiers": fichiers}).compress(FileAccess.COMPRESSION_GZIP)
	(multiplayer as SceneMultiplayer).send_bytes(_langues, pid)


## Le numero ci-dessus + les regles du jeu de role + les fonctions reseau de net.gd + les codes de textes (langues/fr.json,
## pas les phrases : corriger une traduction ne change pas la version) : change tout seul avec eux.
static func version() -> String:
	if _version == "":
		var rules := FileAccess.get_file_as_string(RpgData.PATH).replace("\r", "")   # git peut changer les fins de ligne
		var names: Array = (Net.get_script() as Script).get_rpc_config().keys().map(func(k: Variant) -> String: return str(k))
		names.sort()
		_version = "%d-%s-%s-%s" % [VERSION, rules.md5_text().left(10), ",".join(names).md5_text().left(10),
			",".join(Langue.codes()).md5_text().left(10)]
	return _version


## Est-ce que mon jeu va avec un serveur de cette version ?
static func va_avec(v: String) -> bool:
	var lui := v.split("-")
	var moi := version().split("-")
	if lui.size() == moi.size() and lui[1] in REGLES_PROCHES:
		lui[1] = moi[1]
	return lui == moi


@rpc("authority", "call_remote", "reliable")
func s_version(v: String) -> void:
	if not va_avec(v):
		print("Version du jeu : %s, serveur : %s" % [version(), v])
		outdated.emit.call_deferred()   # apres la lecture du reseau : on ferme la connexion


@rpc("authority", "call_remote", "reliable")
func s_replaced() -> void:
	replaced.emit.call_deferred()
