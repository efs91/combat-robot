extends Node
## Noeud « Link » de Net : le serveur y donne sa version des la connexion. Il est a part de net.gd car Godot numerote
## les fonctions reseau d'un script dans l'ordre : une de plus dans net.gd et une ancienne version du jeu ne comprend
## plus rien, meme pas « mets-toi a jour ». Ne jamais changer la liste des fonctions reseau d'ici.

signal outdated
signal replaced

const VERSION := 1   # a augmenter si un changement du reste du code rend les anciennes versions du jeu inutilisables

static var _version := ""


## Le numero ci-dessus + les regles du jeu de role + les fonctions reseau de net.gd : change tout seul avec eux.
static func version() -> String:
	if _version == "":
		var rules := FileAccess.get_file_as_string(RpgData.PATH).replace("\r", "")   # git peut changer les fins de ligne
		var names: Array = (Net.get_script() as Script).get_rpc_config().keys().map(func(k: Variant) -> String: return str(k))
		names.sort()
		_version = "%d-%s-%s" % [VERSION, rules.md5_text().left(10), ",".join(names).md5_text().left(10)]
	return _version


@rpc("authority", "call_remote", "reliable")
func s_version(v: String) -> void:
	if v != version():
		print("Version du jeu : %s, serveur : %s" % [version(), v])
		outdated.emit.call_deferred()   # apres la lecture du reseau : on ferme la connexion


@rpc("authority", "call_remote", "reliable")
func s_replaced() -> void:
	replaced.emit.call_deferred()
