extends RefCounted
## Filtre des noms de joueurs et de guildes (serveur). La liste est dans serveur/noms_interdits.txt, qui ne part jamais chez
## les joueurs. Chaque mot a sa règle : « seul » (con, mais pas Constance) ou « partout » (connard, même collé à autre chose).

const LISTE := "res://serveur/noms_interdits.txt"
## Le serveur écrit lui-même la phrase, dans la langue du joueur : un nouveau code obligerait à mettre à jour tous les jeux.
const REFUS := {"fr": "Ce nom n'est pas autorisé. Choisis-en un autre.", "en": "This name is not allowed. Please choose another one."}

const ACCENTS := {"a": "àáâãäåāăąǎ", "c": "çćčĉċ", "d": "ďđð", "e": "èéêëēĕėęě", "g": "ĝğġģ", "h": "ĥħ", "i": "ìíîïĩīĭįıǐ", "j": "ĵ",
	"k": "ķĸ", "l": "ĺļľŀł", "n": "ñńņňŋ", "o": "òóôõöøōŏőǒ", "r": "ŕŗř", "s": "śŝşšș", "t": "ţťŧț", "u": "ùúûüũūŭůűųǔ", "w": "ŵ",
	"y": "ýÿŷ", "z": "źżž", "ae": "æ", "oe": "œ", "ss": "ß"}
## Lettres d'autres alphabets qui ont le même dessin.
const SOSIES := {"а": "a", "в": "b", "с": "c", "е": "e", "н": "h", "і": "i", "к": "k", "м": "m", "о": "o", "р": "p", "т": "t", "у": "y",
	"х": "x", "ѕ": "s", "α": "a", "ε": "e", "ι": "i", "κ": "k", "ν": "v", "ο": "o", "ρ": "p", "τ": "t", "υ": "u"}
## Chiffres et signes écrits à la place d'une lettre.
const DEGUISE := {"a": "a4@*", "b": "b8", "e": "e3€*", "g": "g9", "i": "i1!|*", "l": "l1|", "o": "o0*", "s": "s5$", "t": "t7", "u": "u*", "y": "y*"}
const SIGNES := "0123456789@$€!|*"

static var _lu := false
static var _seul: RegEx       # le morceau entier
static var _partout: RegEx    # n'importe où dans le morceau
static var _entier: RegEx     # le morceau entier est un mot de « partout » (lettres séparées par des espaces)
static var _sauf: Array = []  # les mots normaux qui contiennent un mot de « partout »
static var _plat := {}        # caractère -> lettre simple


## La phrase de refus dans la langue du joueur ; "" si le nom va bien.
static func refus(nom: String, lg := "fr") -> String:
	return str(REFUS.get(lg, REFUS["fr"])) if interdit(nom) else ""


static func interdit(nom: String) -> bool:
	if not _lu:
		_lire(FileAccess.get_file_as_string(LISTE) if FileAccess.file_exists(LISTE) else "")
	if _seul == null and _partout == null:
		return false   # pas de liste : c'est un jeu, pas le serveur
	var mots := _mots(nom)
	for mot in mots:
		var bas := mot.to_lower()
		if _partout != null:
			var reste := bas
			for s in _sauf:
				reste = reste.replace(s, " ")
			if _partout.search(reste) != null:
				return true
		for bout in [bas] + _bouts(mot):
			if _mot_seul(bout):
				return true
	# « c o n », « con nard » : des mots qui, recollés, donnent exactement un mot interdit
	for i in mots.size():
		var colle := mots[i].to_lower()
		for j in range(i + 1, mots.size()):
			colle += mots[j].to_lower()
			if _mot_seul(colle) or (_entier != null and _entier.search(colle) != null):
				return true
	return false


## Le mot tel quel, sans les chiffres du bord (« con42 »), sans les « xX » de décoration, et coupé aux chiffres (« con4life »).
static func _mot_seul(mot: String) -> bool:
	if _seul == null:
		return false
	var essais := [mot, mot.lstrip(SIGNES).rstrip(SIGNES)]
	var nu: String = essais[1]
	if nu.begins_with("xx") or nu.ends_with("xx"):
		essais.append(nu.lstrip("x").rstrip("x"))
	var bout := ""
	for ch in nu + "0":
		if SIGNES.contains(ch):
			essais.append(bout)
			bout = ""
		else:
			bout += ch
	for e in essais:
		if e != "" and _seul.search(e) != null:
			return true
	return false


## « GrosCon » -> gros, con. Une majuscule après une minuscule, ou la dernière d'une série, commence un nouveau mot.
static func _bouts(mot: String) -> Array:
	var out: Array = []
	var bout := ""
	for i in mot.length():
		var c := mot[i]
		var maj := c != c.to_lower()
		var avant_maj := i > 0 and mot[i - 1] != mot[i - 1].to_lower()
		var apres_min := i + 1 < mot.length() and mot[i + 1] != mot[i + 1].to_upper()
		if maj and bout != "" and (not avant_maj or apres_min):
			out.append(bout.to_lower())
			bout = ""
		bout += c
	if not out.is_empty():
		out.append(bout.to_lower())
	return out


## Les mots du nom : lettres simples, chiffres et signes ; tout le reste sépare.
static func _mots(nom: String) -> PackedStringArray:
	var out := ""
	for ch in nom:
		var n := ch.unicode_at(0)
		if n == 0xAD or (n >= 0x300 and n <= 0x36F) or (n >= 0x200B and n <= 0x200F) or n == 0x2060 or n == 0xFEFF:
			continue   # accents posés à part et caractères invisibles
		if n >= 0xFF01 and n <= 0xFF5E:
			ch = char(n - 0xFEE0)   # lettres larges
		var bas := ch.to_lower()
		if _plat.has(bas):
			var simple: String = _plat[bas]
			out += simple if ch == bas else simple.to_upper()
		elif (bas >= "a" and bas <= "z") or SIGNES.contains(ch):
			out += ch
		else:
			out += " "
	return out.split(" ", false)


static func _lire(texte: String) -> void:
	_lu = true
	_seul = null
	_partout = null
	_entier = null
	_sauf = []
	_plat = SOSIES.duplicate()
	for simple in ACCENTS:
		for ch in ACCENTS[simple]:
			_plat[ch] = simple
	var regles := {"seul": PackedStringArray(), "partout": PackedStringArray(), "entier": PackedStringArray()}
	var partie := ""
	for ligne in texte.split("\n"):
		ligne = ligne.get_slice("#", 0).strip_edges().to_lower()
		if ligne.begins_with("["):
			partie = ligne.trim_prefix("[").trim_suffix("]")
		elif ligne != "" and regles.has(partie):
			var mot := "".join(_mots(ligne.get_slice(":", 0)))
			if mot == "":
				continue
			regles[partie].append(_motif(mot, partie == "partout"))
			if partie == "partout":
				regles["entier"].append(_motif(mot, true))
				if ligne.contains(":"):
					for s in _mots(ligne.get_slice(":", 1)):
						_sauf.append(s.to_lower())
	if not regles["seul"].is_empty():
		_seul = RegEx.create_from_string("^(?:%s)s?$" % "|".join(regles["seul"]))
	if not regles["partout"].is_empty():
		_partout = RegEx.create_from_string("|".join(regles["partout"]))
		_entier = RegEx.create_from_string("^(?:%s)[es]*$" % "|".join(regles["entier"]))


## Le mot en motif : chaque lettre avec ses déguisements. Une lettre répétée passe pour une seule : toujours pour « partout »,
## à partir de trois pour « seul » (sinon Conn, un vrai nom, serait pris pour « con »).
static func _motif(mot: String, large: bool) -> String:
	var out := ""
	var i := 0
	while i < mot.length():
		var c := mot[i]
		var n := 1
		while i + n < mot.length() and mot[i + n] == c:
			n += 1
		i += n
		var signes := ""
		for d in str(DEGUISE.get(c, c)):
			signes += d if (d >= "a" and d <= "z") or (d >= "0" and d <= "9") else "\\" + d
		out += "[%s]{%d,}" % [signes, n] if large else "(?:[%s]{%d}|[%s]{%d,})" % [signes, n, signes, maxi(3, n)]
	return out
