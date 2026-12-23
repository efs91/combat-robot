class_name Langue
extends RefCounted
## Les textes du jeu, dans la langue du joueur (langues/fr.json, langues/en.json : code -> phrase).
## Le serveur et l'interface ne fabriquent pas de phrases : ils donnent un code et ses valeurs, Langue.m("jeu.niveau_atteint", [12]),
## écrits « ⟦jeu.niveau_atteint⟊12⟧ ». Une valeur peut elle-même être un code (le nom d'un objet, d'un monstre...).
## Godot demande la traduction de chaque Label, Button, infobulle ou Label3D : la phrase est donc composée à l'affichage, et
## suit tout de suite un changement de langue. Pour un texte dessiné (draw_string) ou ajouté (append_text) : Langue.lire().
## Ce que les joueurs écrivent (noms, programmes) n'a pas de code et reste tel quel.
## Fichier commun à Robot Combat et Rare Earth Road Online : le garder identique.

const DOSSIER := "res://langues/"
const LANGUES := {"fr": "Français", "en": "English"}
const DEFAUT := "fr"
const FICHIER := "user://langue.cfg"   # la langue choisie par le joueur
const O := "⟦"
const S := "⟊"
const F := "⟧"

static var langue := DEFAUT
static var _textes := {}        # langue -> {code: phrase}
static var _valeur: RegEx
static var _espace: RegEx
static var _branche := false
static var _traducteurs: Array = []
static var _lus := {}           # langue -> {texte à codes: phrase} : les mêmes noms sont redemandés à chaque image


## Le code et ses valeurs, prêts à être envoyés ou affichés.
static func m(code: String, valeurs: Array = []) -> String:
	var out := O + code
	for v in valeurs:
		out += S + str(v)
	return out + F


## Le même texte en minuscules (un nom au milieu d'une phrase).
static func petit(t: String) -> String:
	return O + "-" + S + t + F if t.contains(O) else t.to_lower()


## Un code dont la phrase a des cases nommées (les blocs de programme : « avancer de {n} pas »).
static func avec(code: String, valeurs: Dictionary) -> String:
	var out := code.trim_suffix(F)
	for k in valeurs:
		out += "%s%s=%s" % [S, k, valeurs[k]]
	return out + F


## Ce texte est-il fait avec ce code (ou un code qui commence ainsi) ?
static func est(t: String, code: String) -> bool:
	return t.begins_with(O + code)


## Un texte écrit par un joueur ne peut pas contenir de code.
static func brut(t: String) -> String:
	return t.replace(O, "").replace(S, "").replace(F, "")


## La phrase à montrer : chaque code du texte est remplacé, le reste ne change pas.
static func lire(t: String, lg := "") -> String:
	if not t.contains(O):
		return t
	if lg == "":
		lg = langue
	if not _lus.has(lg) or _lus[lg].size() > 3000:
		_lus[lg] = {}
	var lus: Dictionary = _lus[lg]
	if not lus.has(t):
		var phrase := _suite(t, [0], lg, false)
		if lg != DEFAUT:   # pas d'espace devant « : » et « % » ailleurs qu'en français
			if _espace == null:
				_espace = RegEx.create_from_string("(?<=\\d) (?=%)|(?<=\\S) (?=: )")
			phrase = _espace.sub(phrase, "", true)
		lus[t] = phrase
	return lus[t]


## Un programme de joueur cherche ou compare un nom : il l'a tapé dans sa langue, le serveur n'a que le code.
static func contient(t: String, bout: String) -> bool:
	if not t.contains(O) and not bout.contains(O):
		return t.to_lower().contains(bout.to_lower())
	return LANGUES.keys().any(func(lg: String) -> bool: return lire(t, lg).to_lower().contains(lire(bout, lg).to_lower()))


static func pareil(a: String, b: String) -> bool:
	if not a.contains(O) and not b.contains(O):
		return a.to_lower() == b.to_lower()
	return LANGUES.keys().any(func(lg: String) -> bool: return lire(a, lg).to_lower() == lire(b, lg).to_lower())


static func _suite(t: String, pos: Array, lg: String, dans: bool) -> String:
	var out := ""
	var debut: int = pos[0]
	var i := debut
	while i < t.length():
		var c := t[i]
		if c == O:
			out += t.substr(debut, i - debut)
			pos[0] = i + 1
			out += _code(t, pos, lg)
			i = pos[0]
			debut = i
		elif dans and (c == S or c == F):
			break
		else:
			i += 1
	pos[0] = i
	return out + t.substr(debut, i - debut)


static func _code(t: String, pos: Array, lg: String) -> String:
	var parts: PackedStringArray = [_suite(t, pos, lg, true)]
	while int(pos[0]) < t.length() and t[pos[0]] == S:
		pos[0] += 1
		parts.append(_suite(t, pos, lg, true))
	pos[0] += 1   # la fin du code
	if parts[0] == "-":
		return parts[1].to_lower() if parts.size() > 1 else ""
	var phrase := texte(parts[0], lg)
	return phrase if parts.size() == 1 else _remplir(phrase, parts)


## {0} : la valeur telle quelle ; {0:d}, {0:.1f}, {0:02d} : un nombre mis en forme ; {0:v} : un nombre écrit avec une virgule ;
## {0:p} : en minuscules ; {n} : la valeur donnée « n=... ».
static func _remplir(phrase: String, parts: PackedStringArray) -> String:
	if _valeur == null:
		_valeur = RegEx.create_from_string("\\{(\\w+)(?::([^}]*))?\\}")
	var out := ""
	var debut := 0
	for r in _valeur.search_all(phrase):
		out += phrase.substr(debut, r.get_start() - debut)
		debut = r.get_end()
		var nom := r.get_string(1)
		var v := ""
		if nom.is_valid_int():
			v = parts[int(nom) + 1] if int(nom) + 1 < parts.size() else ""
		else:
			v = r.get_string()
			for i in range(1, parts.size()):
				if parts[i].begins_with(nom + "="):
					v = parts[i].substr(nom.length() + 1)
		var f := r.get_string(2)
		if f == "v":
			out += v.replace(".", ",")
		elif f == "p":
			out += v.to_lower()
		elif f == "" or not v.is_valid_float():
			out += v
		else:
			out += ("%" + f) % (int(float(v)) if f.ends_with("d") else float(v))
	return out + phrase.substr(debut)


## La phrase d'un code : dans la langue demandée, sinon en français, sinon le code lui-même (jeu plus ancien que le serveur).
static func texte(code: String, lg := "") -> String:
	var d := _dico(lg if lg != "" else langue)
	if d.has(code):
		return d[code]
	return str(_dico(DEFAUT).get(code, code))


## Tous les codes connus, dans l'ordre alphabétique.
static func codes() -> Array:
	var out := _dico(DEFAUT).keys()
	out.sort()
	return out


static func _dico(lg: String) -> Dictionary:
	if not _textes.has(lg):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DOSSIER + lg + ".json"))
		if not parsed is Dictionary:
			push_error("Langue : %s%s.json illisible" % [DOSSIER, lg])
		_textes[lg] = parsed if parsed is Dictionary else {}
	return _textes[lg]


## Rare Earth Road Online dit « personnage » là où Robot Combat dit « Gloupon ». sauf : les codes à ne pas toucher.
static func remplacer(mots: Array, lg := DEFAUT, sauf: Array = []) -> void:
	_lus = {}
	var d := _dico(lg)
	for code: String in d:
		if sauf.has(code):
			continue
		for x: Array in mots:
			d[code] = str(d[code]).replace(x[0], x[1])


## À appeler au démarrage du jeu, et pour changer de langue.
static func choisir(lg: String) -> void:
	langue = lg if LANGUES.has(lg) else DEFAUT
	if not _branche:
		_branche = true
		for k: String in LANGUES:
			var tr := Traducteur.new()
			tr.locale = k
			tr.lg = k
			TranslationServer.add_translation(tr)
			_traducteurs.append(tr)
	TranslationServer.set_locale(langue)


## La langue gardée sur cet ordinateur. La première fois : le français si l'ordinateur est en français, sinon l'anglais.
static func charger() -> void:
	var c := ConfigFile.new()
	c.load(FICHIER)
	choisir(str(c.get_value("langue", "choix", "fr" if OS.get_locale_language() == "fr" else "en")))


static func garder(lg: String) -> void:
	choisir(lg)
	var c := ConfigFile.new()
	c.set_value("langue", "choix", langue)
	c.save(FICHIER)


## À la fermeture du jeu : Godot libère les scripts avant ses traductions, il ne doit plus en rester une écrite en script.
static func finir() -> void:
	for tr: Translation in _traducteurs:
		TranslationServer.remove_translation(tr)
	_traducteurs = []
	_branche = false


class Traducteur extends Translation:
	var lg := ""

	func _get_message(src: StringName, _contexte: StringName) -> StringName:
		var t := String(src)
		return StringName(Langue.lire(t, lg)) if t.contains(O) else &""
