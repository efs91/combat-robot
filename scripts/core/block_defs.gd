class_name BlockDefs
extends RefCounted
## Catalogue des blocs de programmation (facon Scratch).
##
## Un programme est un Array de piles posees librement (comme Scratch) :
##   { "t": "stack", "id": int, "x": float, "y": float, "c": [blocs] }
## Seules les piles qui commencent par l'evenement "quand le programme est lance" s'executent.
## (Ancien format : un simple Array de blocs ; sanitize() le convertit.)
## Un bloc est un Dictionary :
##   { "id": int, "t": "move", "p": {"n": "50"}, "c": [...], "e": [...] }
##   - "p" : parametres (texte saisi par l'eleve, ou "cond" pour une condition)
##   - "c" : blocs a l'interieur (repeter, si...)
##   - "e" : blocs du "sinon"
## Comme Scratch, les conditions sont des blocs hexagonaux (booleens) poses dans la case
## d'un "si", "repeter jusqu'a"... et les valeurs peuvent etre des blocs ronds (variables, calculs).
## Un bloc-valeur ou booleen ("reporter") est un Dictionary sans id :
##   { "t": "sense", "w": "mur", "z": 0 }            capteur  (booleen)
##   { "t": "lt"|"gt"|"eq", "a": V, "b": V }          comparaison (booleen)
##   { "t": "and"|"or", "a": B, "b": B } ; { "t": "not", "a": B }
##   { "t": "add"|"sub"|"mul"|"div", "a": V, "b": V } calcul (valeur)
##   { "t": "var", "v": "compteur" }                  variable (valeur)
## V = texte saisi ("10", "x"...) ou bloc-valeur ; B = bloc booleen ou null (case vide).

const CATEGORIES := [
	{"id": "evenements", "name": "Événements", "color": "ffbf00"},
	{"id": "auto", "name": "Pilote auto", "color": "9b5de5"},
	{"id": "recolte", "name": "Récolte", "color": "a0682d"},
	{"id": "mouvement", "name": "Mouvement", "color": "4c97ff"},
	{"id": "capteurs", "name": "Capteurs", "color": "2bb673"},
	{"id": "operateurs", "name": "Opérateurs", "color": "59c059"},
	{"id": "controle", "name": "Contrôle", "color": "ffab19"},
	{"id": "actions", "name": "Actions", "color": "e6505f"},
	{"id": "variables", "name": "Variables", "color": "ff7a1a"},
	{"id": "console", "name": "Console", "color": "7e57c2"},
]

## shape : "stack" (bloc simple), "c" (contient des blocs), "c2" (si/sinon), "hat" (evenement)
const DEFS := {
	"start": {"cat": "evenements", "text": "quand le programme est lancé", "p": {}, "shape": "hat"},
	"on_habitant": {"cat": "evenements", "text": "quand un habitant est créé", "p": {}, "shape": "hat"},
	"on_soldat": {"cat": "evenements", "text": "quand un soldat est créé", "p": {}, "shape": "hat"},
	"goto": {"cat": "auto", "text": "aller {d}", "p": {"d": "hopital"}},
	"repair": {"cat": "auto", "text": "aller à l'hôpital et se réparer", "p": {}},
	"aim": {"cat": "auto", "text": "tirer sur l'ennemi le plus proche", "p": {}},
	"harvest": {"cat": "recolte", "text": "récolter", "p": {}},
	"build": {"cat": "recolte", "text": "construire {b}", "p": {"b": "maison"}},
	"make_habitant": {"cat": "recolte", "text": "créer un habitant", "p": {}},
	"train_soldat": {"cat": "recolte", "text": "entraîner un soldat", "p": {}},
	"deposit": {"cat": "recolte", "text": "déposer à la base", "p": {}},
	"move": {"cat": "mouvement", "text": "avancer de {n} pas", "p": {"n": "50"}},
	"back": {"cat": "mouvement", "text": "reculer de {n} pas", "p": {"n": "50"}},
	"turn_r": {"cat": "mouvement", "text": "pivoter à droite de {n} degrés", "p": {"n": "90"}},
	"turn_l": {"cat": "mouvement", "text": "pivoter à gauche de {n} degrés", "p": {"n": "90"}},
	"add_x": {"cat": "mouvement", "text": "ajouter {n} à x", "p": {"n": "10"}},
	"add_y": {"cat": "mouvement", "text": "ajouter {n} à y", "p": {"n": "10"}},
	"jump": {"cat": "mouvement", "text": "sauter", "p": {}},
	"shoot": {"cat": "actions", "text": "tirer", "p": {}},
	"shield_on": {"cat": "actions", "text": "sortir le bouclier", "p": {}},
	"shield_off": {"cat": "actions", "text": "ranger le bouclier", "p": {}},
	"wait": {"cat": "controle", "text": "attendre {n} secondes", "p": {"n": "1"}},
	"repeat": {"cat": "controle", "text": "répéter {n} fois", "p": {"n": "10"}, "shape": "c"},
	"forever": {"cat": "controle", "text": "répéter indéfiniment", "p": {}, "shape": "c"},
	"until": {"cat": "controle", "text": "répéter jusqu'à {cond}", "p": {"cond": null}, "shape": "c"},
	"if": {"cat": "controle", "text": "si {cond} alors", "p": {"cond": null}, "shape": "c"},
	"if_else": {"cat": "controle", "text": "si {cond} alors", "p": {"cond": null}, "shape": "c2"},
	"wait_until": {"cat": "controle", "text": "attendre jusqu'à {cond}", "p": {"cond": null}},
	"print": {"cat": "console", "text": "écrire {s} dans la console", "p": {"s": "Bonjour"}},
	"say": {"cat": "console", "text": "dire {s}", "p": {"s": "Bonjour !"}},
	"say_for": {"cat": "console", "text": "dire {s} pendant {n} secondes", "p": {"s": "Bonjour !", "n": "2"}},
	"set_var": {"cat": "variables", "text": "mettre {v} à {n}", "p": {"v": "compteur", "n": "0"}},
	"change_var": {"cat": "variables", "text": "ajouter {n} à {v}", "p": {"n": "1", "v": "compteur"}},
	"list_add": {"cat": "variables", "text": "ajouter {s} à {l}", "p": {"s": "truc", "l": "liste"}},
	"list_del": {"cat": "variables", "text": "supprimer l'élément {n} de {l}", "p": {"n": "1", "l": "liste"}},
	"list_clear": {"cat": "variables", "text": "supprimer tous les éléments de {l}", "p": {"l": "liste"}},
	"list_set": {"cat": "variables", "text": "remplacer l'élément {n} de {l} par {s}", "p": {"n": "1", "l": "liste", "s": "truc"}},
}

## Blocs ronds (valeur) et hexagonaux (booleen). k : genre de chaque case
##   "num" (valeur), "bool" (condition), "w" (quoi), "z" (zone), "v" (nom de variable)
const REPORTERS := {
	"sense": {"cat": "capteurs", "shape": "bool", "text": "{w} {z} ?", "k": {"w": "w", "z": "z"}},
	"sense_d": {"cat": "capteurs", "shape": "bool", "text": "{w} {z} à moins de {d} pas ?", "k": {"w": "w", "z": "zd", "d": "num"}},
	"lt": {"cat": "operateurs", "shape": "bool", "text": "{a} < {b}", "k": {"a": "num", "b": "num"}},
	"gt": {"cat": "operateurs", "shape": "bool", "text": "{a} > {b}", "k": {"a": "num", "b": "num"}},
	"eq": {"cat": "operateurs", "shape": "bool", "text": "{a} = {b}", "k": {"a": "num", "b": "num"}},
	"and": {"cat": "operateurs", "shape": "bool", "text": "{a} et {b}", "k": {"a": "bool", "b": "bool"}},
	"or": {"cat": "operateurs", "shape": "bool", "text": "{a} ou {b}", "k": {"a": "bool", "b": "bool"}},
	"not": {"cat": "operateurs", "shape": "bool", "text": "non {a}", "k": {"a": "bool"}},
	"add": {"cat": "operateurs", "shape": "value", "text": "{a} + {b}", "k": {"a": "num", "b": "num"}},
	"sub": {"cat": "operateurs", "shape": "value", "text": "{a} - {b}", "k": {"a": "num", "b": "num"}},
	"mul": {"cat": "operateurs", "shape": "value", "text": "{a} × {b}", "k": {"a": "num", "b": "num"}},
	"div": {"cat": "operateurs", "shape": "value", "text": "{a} ÷ {b}", "k": {"a": "num", "b": "num"}},
	"var": {"cat": "variables", "shape": "value", "text": "{v}", "k": {"v": "v"}},
	"join": {"cat": "operateurs", "shape": "value", "text": "regrouper {a} et {b}", "k": {"a": "num", "b": "num"}},
	"enemy_fires": {"cat": "capteurs", "shape": "bool", "text": "un ennemi tire ?", "k": {}},
	"ally_fires": {"cat": "capteurs", "shape": "bool", "text": "un allié tire ?", "k": {}},
	"enemy_shot": {"cat": "capteurs", "shape": "value", "text": "n° de l'ennemi qui tire", "k": {}},
	"ally_shot": {"cat": "capteurs", "shape": "value", "text": "n° de l'allié qui tire", "k": {}},
	"list": {"cat": "variables", "shape": "value", "text": "{l}", "k": {"l": "l"}},
	"item": {"cat": "variables", "shape": "value", "text": "élément {a} de {l}", "k": {"a": "num", "l": "l"}},
	"len": {"cat": "variables", "shape": "value", "text": "longueur de {l}", "k": {"l": "l"}},
	"has": {"cat": "variables", "shape": "bool", "text": "{l} contient {a} ?", "k": {"l": "l", "a": "num"}},
}
const REP_DEFAULTS := {"num": "", "bool": null, "w": "mur", "z": 0, "zd": 1, "v": "compteur", "l": "liste"}

## Listes de choix pour certains parametres : [valeur, texte affiche]
const CHOICES := {
	"d": [["hopital", "à l'hôpital"], ["ennemi", "à l'ennemi le plus proche"], ["centre", "au centre"],
		["arbre", "à l'arbre le plus proche"], ["rocher", "au rocher le plus proche"],
		["buisson", "au buisson le plus proche"], ["mine", "à la mine la plus proche"], ["lac", "au lac"],
		["base", "à la base"]],
	"b": [["maison", "une maison"], ["ferme", "une ferme"], ["caserne", "une caserne"], ["universite", "une université"]],
}

## Niveaux : categories visibles dans la palette.
## Auto : le robot trouve son chemin tout seul. Dev : on programme chaque pas.
const LEVELS := [["dev", "Niveau Dev"], ["auto", "Niveau Auto"]]
## Les deux niveaux ont toute la logique ; Auto ajoute les cibles (Pilote auto, "aller a l'arbre",
## capteur "visible"...).
const LEVEL_CATS := {
	"auto": ["evenements", "mouvement", "auto", "recolte", "controle", "capteurs", "operateurs", "actions", "variables", "console"],
	"dev": ["evenements", "mouvement", "recolte", "controle", "capteurs", "operateurs", "actions", "variables", "console"],
}
## Blocs propres a un mode de jeu (race, combat, harvest) : absents de la palette ailleurs.
const CAT_MODES := {"actions": ["combat"], "recolte": ["harvest"]}
const BLOCK_MODES := {"aim": ["combat"], "repair": ["combat"], "shoot": ["combat"],
	"shield_on": ["combat"], "shield_off": ["combat"], "harvest": ["harvest"], "deposit": ["harvest"],
	"build": ["harvest"], "make_habitant": ["harvest"], "train_soldat": ["harvest"], "on_habitant": ["harvest"], "on_soldat": ["harvest"]}
## Variables du robot par mode : course = x, y ; combat = + vie, energie ; recolte = tout.
const VAR_MODES := {"vie": ["combat", "harvest"], "énergie": ["combat", "harvest"],
	"sac": ["harvest"], "bois": ["harvest"], "pierre": ["harvest"], "nourriture": ["harvest"], "métal": ["harvest"], "eau": ["harvest"], "direction": ["harvest"], "mon numéro": ["harvest"]}
const CHOICE_MODES := {"hopital": ["combat"], "ennemi": ["combat"], "arbre": ["harvest"], "rocher": ["harvest"], "buisson": ["harvest"],
	"mine": ["harvest"], "lac": ["harvest"], "base": ["harvest"]}
const WHAT_MODES := {"hopital": ["combat"], "allie": ["combat"], "ennemi": ["combat"], "arbre": ["harvest"], "rocher": ["harvest"], "buisson": ["harvest"],
	"mine": ["harvest"], "lac": ["harvest"], "obstacle": ["race"], "trou": ["race"]}

## Zone speciale (pilote auto) : visible dans n'importe quelle direction.
const ZONE_VISIBLE := 12
## Zone "sur la case" : le robot est dessus (hopital, trou...) ou au contact.
const ZONE_ON := 13

## Ce que les capteurs peuvent detecter.
const WHAT_OPTIONS := [
	["mur", "mur"],
	["obstacle", "obstacle"],
	["trou", "trou"],
	["ennemi", "ennemi"],
	["arbre", "arbre"],
	["hopital", "hôpital"],
	["allie", "allié"],
	["rocher", "rocher"],
	["buisson", "buisson"],
	["mine", "mine"],
	["lac", "lac"],
]
## Zones : index pair = "juste" (contact), impair = a distance (sans limite).
## devant / derriere / a gauche / a droite : par rapport au robot (la ou il regarde).
## au-dessus / en dessous : le haut et le bas de l'ecran, quelle que soit sa direction.
const ZONE_OPTIONS := [
	"juste devant", "devant",
	"juste derrière", "derrière",
	"juste à gauche", "à gauche",
	"juste à droite", "à droite",
	"juste au-dessus", "au-dessus",
	"juste en dessous", "en dessous",
	"visible",
	"sur la case",
]
## Variables du robot (lecture seule), toujours proposees dans les comparaisons.
const BUILTIN_VARS := ["vie", "énergie", "sac", "bois", "pierre", "nourriture", "métal", "eau", "x", "y", "direction", "mon numéro"]
const MAX_VARS := 30
## Listes du robot (lecture seule). Combat : meme numero = meme robot dans les 3 listes.
const BUILTIN_LISTS := ["ennemis", "vie des ennemis", "énergie des ennemis",
	"alliés", "vie des alliés", "énergie des alliés", "habitants", "soldats"]
const LIST_MODES := {"ennemis": ["combat"], "vie des ennemis": ["combat"], "énergie des ennemis": ["combat"],
	"alliés": ["combat"], "vie des alliés": ["combat"], "énergie des alliés": ["combat"],
	"habitants": ["harvest"], "soldats": ["harvest"]}
const MAX_LIST := 200
const REP_MODES := {"enemy_shot": ["combat"], "ally_shot": ["combat"], "enemy_fires": ["combat"], "ally_fires": ["combat"]}


## Contenu de la palette, par categorie. Chaque entree : [type, preset de parametres]
const PALETTE := {
	"evenements": [
		["start", {}], ["on_habitant", {}], ["on_soldat", {}],
	],
	"auto": [
		["goto", {"d": "hopital"}], ["goto", {"d": "ennemi"}], ["repair", {}], ["aim", {}],
	],
	## 3e element (facultatif) : seulement dans ce niveau
	"recolte": [
		["goto", {"d": "arbre"}, "auto"], ["goto", {"d": "rocher"}, "auto"], ["goto", {"d": "buisson"}, "auto"],
		["goto", {"d": "mine"}, "auto"], ["goto", {"d": "lac"}, "auto"], ["goto", {"d": "base"}, "auto"],
		["harvest", {}], ["deposit", {}],
		["build", {"b": "maison"}], ["build", {"b": "ferme"}], ["build", {"b": "caserne"}], ["build", {"b": "universite"}],
		["make_habitant", {}], ["train_soldat", {}],
	],
	"mouvement": [
		["move", {}], ["back", {}], ["turn_r", {}], ["turn_l", {}],
		["add_x", {}], ["add_y", {}], ["jump", {}],
	],
	"capteurs": [
		["sense", {"w": "mur", "z": 0}],
		["sense", {"w": "obstacle", "z": 0}],
		["sense", {"w": "trou", "z": 0}],
		["sense_d", {"w": "mur", "z": 1, "d": "100"}],
		["sense_d", {"w": "obstacle", "z": 1, "d": "100"}],
		["sense_d", {"w": "trou", "z": 1, "d": "100"}],
		["sense", {"w": "ennemi", "z": 1}],
		["sense_d", {"w": "ennemi", "z": 1, "d": "200"}],
		["sense", {"w": "ennemi", "z": 12}, "auto"],
		["sense", {"w": "allie", "z": 1}],
		["sense", {"w": "hopital", "z": 13}],
		["enemy_fires", {}], ["enemy_shot", {}], ["ally_fires", {}], ["ally_shot", {}],
		["sense", {"w": "arbre", "z": 0}],
		["sense_d", {"w": "arbre", "z": 1, "d": "100"}],
		["sense", {"w": "arbre", "z": 12}, "auto"],
	],
	"operateurs": [
		["lt", {"b": "50"}], ["gt", {"b": "50"}], ["eq", {"b": "50"}],
		["and", {}], ["or", {}], ["not", {}],
		["add", {}], ["sub", {}], ["mul", {}], ["div", {}],
		["join", {"a": "Bonjour ", "b": "le monde"}],
	],
	"controle": [
		["repeat", {}], ["forever", {}], ["until", {}], ["if", {}], ["if_else", {}],
		["wait", {}], ["wait_until", {}],
	],
	"actions": [
		["shoot", {}], ["shield_on", {}], ["shield_off", {}],
	],
	"variables": [
		["set_var", {}], ["change_var", {}],
		["list_add", {}], ["list_del", {}], ["list_clear", {}], ["list_set", {}],
		["item", {"a": "1"}], ["len", {}], ["has", {"a": "truc"}],
	],
	"console": [
		["print", {}], ["say", {}], ["say_for", {}],
	],
}

const MAX_BLOCKS := 400
const MAX_DEPTH := 12


static func color_of_cat(cat: String) -> Color:
	for c in CATEGORIES:
		if c["id"] == cat:
			return Color.html(c["color"])
	return Color.GRAY


static func color_of(type: String) -> Color:
	if REPORTERS.has(type):
		return color_of_cat(REPORTERS[type]["cat"])
	if not DEFS.has(type):
		return Color.GRAY
	return color_of_cat(DEFS[type]["cat"])


static func is_hat(type: String) -> bool:
	return shape_of(type) == "hat"


static func shape_of(type: String) -> String:
	if not DEFS.has(type):
		return "stack"
	return DEFS[type].get("shape", "stack")


static func new_id() -> int:
	return (randi() & 0x3FFFFFFF) + 1


## Nouveau bloc rond / hexagonal.
static func make_rep(type: String, preset: Dictionary = {}) -> Dictionary:
	var n := {"t": type}
	var ks: Dictionary = REPORTERS[type]["k"]
	for k in ks:
		n[k] = preset.get(k, REP_DEFAULTS[ks[k]])
	return n


static func is_rep(n, shape: String = "") -> bool:
	if not (n is Dictionary) or not REPORTERS.has(str(n.get("t", ""))):
		return false
	return shape == "" or REPORTERS[n["t"]]["shape"] == shape


## Ancienne condition {w, z, n, a, o, b} -> blocs hexagonaux. Deja au nouveau format : inchangee.
static func conv_cond(c):
	if not (c is Dictionary) or c.is_empty():
		return null
	if c.has("t"):
		return c
	var out
	var w := str(c.get("w", "mur"))
	if w == "cmp":
		var t: String = {"<": "lt", ">": "gt", "=": "eq"}.get(str(c.get("o", "<")), "lt")
		out = {"t": t, "a": str(c.get("a", "compteur")), "b": str(c.get("b", "10"))}
	else:
		out = {"t": "sense", "w": w, "z": int(c.get("z", 0))}
	if c.get("n", false):
		out = {"t": "not", "a": out}
	return out


## Cree un nouveau bloc du type donne, avec des parametres eventuels.
static func make(type: String, preset: Dictionary = {}) -> Dictionary:
	var def: Dictionary = DEFS[type]
	var p := {}
	for k in def["p"]:
		if k == "cond":
			p["cond"] = conv_cond(preset.get("cond", null))
		else:
			var pv = preset.get(k, def["p"][k])
			p[k] = pv if pv is Dictionary else str(pv)
	var b := {"id": new_id(), "t": type, "p": p}
	var shape := shape_of(type)
	if shape == "c" or shape == "c2":
		b["c"] = []
	if shape == "c2":
		b["e"] = []
	return b


## Texte lisible d'un bloc rond / hexagonal (pour les apercus).
static func rep_text(n) -> String:
	if not is_rep(n):
		return "< >" if n == null else str(n)
	var txt: String = REPORTERS[n["t"]]["text"]
	var ks: Dictionary = REPORTERS[n["t"]]["k"]
	for k in ks:
		var v = n.get(k)
		var s := ""
		match ks[k]:
			"z", "zd": s = ZONE_OPTIONS[clampi(int(v), 0, ZONE_OPTIONS.size() - 1)]
			"w": s = what_label(str(v))
			"v": s = str(v)
			"bool": s = ("<" + rep_text(v) + ">") if v != null else "< >"
			_: s = "(" + (rep_text(v) if is_rep(v) else str(v)) + ")"
		txt = txt.replace("{" + k + "}", s)
	return txt


static func what_label(w: String) -> String:
	for wo in WHAT_OPTIONS:
		if wo[0] == w:
			return wo[1]
	return w


static func cond_text(c) -> String:
	return rep_text(c)


## Texte lisible d'un bloc (une ligne).
static func block_text(b: Dictionary) -> String:
	var type := str(b.get("t", ""))
	if not DEFS.has(type):
		return "?"
	var txt: String = DEFS[type]["text"]
	var p: Dictionary = b.get("p", {})
	for k in p:
		var v = p[k]
		if k == "cond":
			txt = txt.replace("{cond}", "<" + rep_text(v) + ">")
		elif v is Dictionary:
			txt = txt.replace("{" + k + "}", "(" + rep_text(v) + ")")
		elif CHOICES.has(k) and choice_index(k, str(v)) >= 0:
			txt = txt.replace("{" + k + "}", CHOICES[k][choice_index(k, str(v))][1])
		else:
			txt = txt.replace("{" + k + "}", "(" + str(v) + ")")
	return txt


## Ce bloc (type + preset de la palette) a-t-il sa place dans ce mode ? ("" = tous)
## cat : categorie de la palette ou le bloc est range.
static func mode_ok(type: String, preset: Dictionary, mode: String, cat: String = "") -> bool:
	if mode == "":
		return true
	if REPORTERS.has(type):
		if type == "sense" or type == "sense_d":
			return value_ok(WHAT_MODES, str(preset.get("w", "")), mode)
		if REP_MODES.has(type):
			return REP_MODES[type].has(mode)
		if type == "var":
			return value_ok(VAR_MODES, str(preset.get("v", "")), mode)
		if preset.has("l"):
			return value_ok(LIST_MODES, str(preset.get("l", "")), mode)
		return true
	if not DEFS.has(type):
		return true
	for cc in [cat, str(DEFS[type]["cat"])]:
		if CAT_MODES.has(cc) and not CAT_MODES[cc].has(mode):
			return false
	if BLOCK_MODES.has(type) and not BLOCK_MODES[type].has(mode):
		return false
	var d := str(preset.get("d", ""))
	if CHOICE_MODES.has(d) and not CHOICE_MODES[d].has(mode):
		return false
	return true


static func value_ok(table: Dictionary, value: String, mode: String) -> bool:
	return mode == "" or not table.has(value) or table[value].has(mode)


static func choice_index(key: String, value: String) -> int:
	var l: Array = CHOICES.get(key, [])
	for i in l.size():
		if l[i][0] == value:
			return i
	return -1


static func count_blocks(prog: Array) -> int:
	var n := 0
	for b in prog:
		if not (b is Dictionary):
			continue
		n += 1
		n += count_blocks(b.get("c", []))
		n += count_blocks(b.get("e", []))
	return n


## Bonus de vitesse en course : plus le programme est court (boucles, conditions...),
## plus le robot est rapide. 3 blocs -> x1.9 ; 12 blocs -> x1.0 ; 20 blocs et plus -> x0.4
static func speed_factor(block_count: int) -> float:
	if block_count <= 0:
		return 1.0
	return clampf(1.0 + (12.0 - block_count) * 0.1, 0.4, 2.0)


## Le programme est-il au format "piles" ?
static func is_stacks(prog) -> bool:
	if not (prog is Array):
		return false
	for b in prog:
		if b is Dictionary and ["stack", "vars", "lvl", "rep"].has(str(b.get("t", ""))):
			return true
	return false


## Nouvelle pile.
static func make_stack(blocks: Array, x: float, y: float) -> Dictionary:
	return {"t": "stack", "id": new_id(), "x": x, "y": y, "c": blocks}


## Blocs a executer : ceux des piles qui commencent par "quand le programme est lance"
## (de haut en bas). Ancien format : tout le programme.
static func runnable(prog: Array) -> Array:
	if not is_stacks(prog):
		return prog
	var stacks: Array = []
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "stack":
			var c: Array = st.get("c", [])
			if not c.is_empty() and c[0] is Dictionary and str(c[0].get("t", "")) == "start":
				stacks.append(st)
	stacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("y", 0)) < float(b.get("y", 0)))
	var out: Array = []
	for st in stacks:
		out.append_array((st["c"] as Array).slice(1))
	return out


## Comme Scratch : chaque pile "quand le programme est lance" tourne en meme temps que les autres.
## Renvoie une liste de blocs par pile (ancien format : une seule).
static func runnable_threads(prog: Array, event: String = "start") -> Array:
	if not is_stacks(prog):
		return [prog] if event == "start" else []
	var stacks: Array = []
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "stack":
			var c: Array = st.get("c", [])
			if not c.is_empty() and c[0] is Dictionary and str(c[0].get("t", "")) == event:
				stacks.append(st)
	stacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("y", 0)) < float(b.get("y", 0)))
	var out: Array = []
	for st in stacks:
		out.append((st["c"] as Array).slice(1))
	return out


## Nettoie un programme recu (reseau, fichier) : types connus, ids entiers, taille limitee.
## Renvoie toujours le format "piles" (un programme vide = juste l'evenement de depart).
static func sanitize(prog) -> Array:
	var counter := [0]
	if not is_stacks(prog):
		var blocks := _sanitize(prog, 0, counter)
		if blocks.is_empty() or blocks[0]["t"] != "start":
			blocks.push_front(make("start"))
		return [make_stack(blocks, 20.0, 20.0)]
	var out: Array = []
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			var ls: Array = []
			var src_ls = st.get("ls", [])
			if src_ls is Array:
				for n in src_ls:
					var t := clean_list_name(n)
					if t != "" and not ls.has(t) and ls.size() < MAX_VARS:
						ls.append(t)
			out.push_front({"t": "vars", "l": clean_var_list(st.get("l", [])), "w": clean_watch_list(st.get("w", [])), "ls": ls})
			break
	# niveau en cours + programme de l'autre niveau, mis de cote
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "lvl":
			var cur := str(st.get("cur", "dev"))
			if not LEVEL_CATS.has(cur):
				cur = "dev"
			var saved := {}
			var src_saved = st.get("saved", {})
			if src_saved is Dictionary:
				for l in LEVEL_CATS:
					if l != cur and src_saved.get(l) is Array:
						saved[l] = _san_entries(src_saved[l], counter)
			out.append({"t": "lvl", "cur": cur, "saved": saved})
			break
	out.append_array(_san_entries(prog, counter))
	return out


## Piles et blocs poses seuls (sans la liste des variables ni le niveau).
static func _san_entries(prog: Array, counter: Array) -> Array:
	var out: Array = []
	for st in prog:
		# bloc rond / hexagonal pose seul sur le plan de travail (ne s'execute pas)
		if st is Dictionary and str(st.get("t", "")) == "rep" and is_rep(st.get("n")) and out.size() < 60:
			out.append({"t": "rep", "id": int(st.get("id", new_id())),
				"x": clampf(float(st.get("x", 20)), 0.0, 4000.0), "y": clampf(float(st.get("y", 20)), 0.0, 4000.0),
				"n": _san_rep(st["n"], 0)})
	for st in prog:
		if not (st is Dictionary) or str(st.get("t", "")) != "stack":
			continue
		var c := _sanitize(st.get("c", []), 0, counter)
		if c.is_empty():
			continue
		out.append({"t": "stack", "id": int(st.get("id", new_id())),
			"x": clampf(float(st.get("x", 20)), 0.0, 4000.0),
			"y": clampf(float(st.get("y", 20)), 0.0, 4000.0), "c": c})
		if out.size() >= 60:
			break
	return out


static func _sanitize(prog, depth: int, counter: Array) -> Array:
	var out: Array = []
	if not (prog is Array) or depth > MAX_DEPTH:
		return out
	for b in prog:
		if not (b is Dictionary):
			continue
		var type := str(b.get("t", ""))
		if not DEFS.has(type):
			continue
		if is_hat(type) and (depth > 0 or not out.is_empty()):
			continue   # un evenement ne peut etre qu'en haut d'une pile
		counter[0] += 1
		if counter[0] > MAX_BLOCKS:
			break
		var def: Dictionary = DEFS[type]
		var src_p = b.get("p", {})
		if not (src_p is Dictionary):
			src_p = {}
		var p := {}
		for k in def["p"]:
			if k == "cond":
				p["cond"] = _san_bool(conv_cond(src_p.get("cond", null)), 0)
			elif k == "n":
				p[k] = _san_val(src_p.get(k, def["p"][k]), 0)
			elif k == "s":   # texte (ou bloc rond) : 60 caracteres
				var sv = src_p.get(k, def["p"][k])
				p[k] = _san_val(sv, 0) if sv is Dictionary else str(sv).substr(0, 60)
			else:
				p[k] = str(src_p.get(k, def["p"][k])).substr(0, 20)
				if CHOICES.has(k) and choice_index(k, p[k]) < 0:
					p[k] = str(def["p"][k])
		var nb := {"id": int(b.get("id", new_id())), "t": type, "p": p}
		var shape := shape_of(type)
		if shape == "c" or shape == "c2":
			nb["c"] = _sanitize(b.get("c", []), depth + 1, counter)
		if shape == "c2":
			nb["e"] = _sanitize(b.get("e", []), depth + 1, counter)
		out.append(nb)
	return out


const MAX_REP_DEPTH := 8


## Valeur : texte (20 car.) ou bloc rond valide.
static func _san_val(v, depth: int):
	if v is Dictionary:
		if depth < MAX_REP_DEPTH and is_rep(v, "value"):
			return _san_rep(v, depth)
		return ""
	return str(v).substr(0, 20)


## Condition : bloc hexagonal valide ou null.
static func _san_bool(n, depth: int):
	if depth < MAX_REP_DEPTH and is_rep(n, "bool"):
		return _san_rep(n, depth)
	return null


static func _san_rep(n: Dictionary, depth: int) -> Dictionary:
	var t: String = n["t"]
	var out := {"t": t}
	var ks: Dictionary = REPORTERS[t]["k"]
	for k in ks:
		var v = n.get(k, REP_DEFAULTS[ks[k]])
		match ks[k]:
			"num": out[k] = _san_val(v, depth + 1)
			"bool": out[k] = _san_bool(v, depth + 1)
			"z": out[k] = clampi(int(v), 0, ZONE_OPTIONS.size() - 1)
			"zd": out[k] = clampi(int(v) | 1, 1, ZONE_VISIBLE - 1)   # directions "a distance"
			_: out[k] = str(v).substr(0, 20)
	return out


static func clean_var_name(n) -> String:
	var t := str(n).strip_edges().substr(0, 20)
	if t == "" or t.is_valid_float() or BUILTIN_VARS.has(t.to_lower()) or ["energie", "metal"].has(t.to_lower()):
		return ""
	return t


static func clean_var_list(l) -> Array:
	var out: Array = []
	if l is Array:
		for n in l:
			var t := clean_var_name(n)
			if t != "" and not out.has(t) and out.size() < MAX_VARS:
				out.append(t)
	return out


## Variables cochees (affichees dans la console).
static func clean_watch_list(l) -> Array:
	var out: Array = []
	if l is Array:
		for n in l:
			var t := str(n).strip_edges().substr(0, 20)
			if t != "" and not out.has(t) and out.size() < 80:
				out.append(t)
	return out


static func watched(prog: Array) -> Array:
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			return st.get("w", [])
	return []


static func set_watch(prog: Array, name: String, on: bool) -> void:
	var entry: Dictionary = {}
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			entry = st
	if entry.is_empty():
		entry = {"t": "vars", "l": [], "w": []}
		prog.push_front(entry)
	if not entry.has("w"):
		entry["w"] = []
	if on and not entry["w"].has(name):
		entry["w"].append(name)
	elif not on:
		entry["w"].erase(name)


## Variables creees par l'eleve : celles de la liste "vars" + celles utilisees dans les blocs.
static func user_vars(prog: Array) -> Array:
	var out: Array = ["compteur"]
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			for n in st.get("l", []):
				if not out.has(n):
					out.append(n)
	_collect_vars(prog, out)
	return out


static func _collect_vars(arr: Array, out: Array) -> void:
	for b in arr:
		if not (b is Dictionary):
			continue
		var p = b.get("p", {})
		if p is Dictionary and p.has("v"):
			var t := clean_var_name(p["v"])
			if t != "" and not out.has(t):
				out.append(t)
		for k in ["c", "e"]:
			if b.get(k) is Array:
				_collect_vars(b[k], out)


## Ajoute une variable a la liste du programme. Renvoie le nom retenu ("" si invalide).
## Listes creees par l'eleve ("liste" toujours la).
static func user_lists(prog: Array) -> Array:
	var out: Array = ["liste"]
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			for n in st.get("ls", []):
				if not out.has(n):
					out.append(n)
	return out


static func clean_list_name(n) -> String:
	var t := str(n).strip_edges().substr(0, 20)
	if t == "" or t.is_valid_float() or BUILTIN_LISTS.has(t.to_lower()):
		return ""
	return t


static func add_list(prog: Array, name: String) -> String:
	var t := clean_list_name(name)
	if t == "":
		return ""
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			if not st.has("ls"):
				st["ls"] = []
			if not st["ls"].has(t) and st["ls"].size() < MAX_VARS:
				st["ls"].append(t)
			return t
	prog.push_front({"t": "vars", "l": [], "w": [], "ls": [t]})
	return t


static func add_var(prog: Array, name: String) -> String:
	var t := clean_var_name(name)
	if t == "":
		return ""
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			if not st["l"].has(t) and st["l"].size() < MAX_VARS:
				st["l"].append(t)
			return t
	prog.push_front({"t": "vars", "l": [t], "w": []})
	return t


## Retrouve [liste_parente, index] d'un bloc par son id.
static func find_parent(prog: Array, id: int) -> Array:
	for i in prog.size():
		var b: Dictionary = prog[i]
		if int(b.get("id", 0)) == id:
			return [prog, i]
		for key in ["c", "e"]:
			if b.has(key):
				var r := find_parent(b[key], id)
				if not r.is_empty():
					return r
	return []


# ---------------------------------------------------------------- niveaux

## Niveau du programme ("dev" ou "auto").
static func level_of(prog: Array) -> String:
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "lvl":
			return str(st.get("cur", "dev"))
	return "dev"


## Change de niveau : le code du niveau quitte est mis de cote, celui du nouveau niveau revient
## (ou un programme neuf). Les variables et listes restent communes. Modifie prog.
static func switch_level(prog: Array, new_level: String) -> void:
	var entry: Dictionary = {}
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "lvl":
			entry = st
	if entry.is_empty():
		entry = {"t": "lvl", "cur": "dev", "saved": {}}
		prog.append(entry)
	var old := str(entry.get("cur", "dev"))
	if old == new_level:
		return
	if not (entry.get("saved") is Dictionary):
		entry["saved"] = {}
	var keep: Array = []
	var code: Array = []
	for st in prog:
		var t := str(st.get("t", "")) if st is Dictionary else ""
		if t == "stack" or t == "rep":
			code.append(st)
		else:
			keep.append(st)
	entry["saved"][old] = code
	var back = entry["saved"].get(new_level, null)
	entry["saved"].erase(new_level)
	entry["cur"] = new_level
	prog.clear()
	prog.append_array(keep)
	if back is Array and not back.is_empty():
		prog.append_array(back)
	else:
		prog.append(make_stack([make("start")], 20.0, 20.0))
