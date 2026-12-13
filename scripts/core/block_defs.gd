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
## Une condition est un Dictionary :
##   { "w": "mur"|"obstacle"|"trou"|"ennemi"|"cmp", "z": 0..7, "n": bool,
##     "a": "compteur", "o": "<"|"="|">", "b": "10" }

const CATEGORIES := [
	{"id": "evenements", "name": "Événements", "color": "ffbf00"},
	{"id": "auto", "name": "Pilote auto", "color": "9b5de5"},
	{"id": "recolte", "name": "Récolte", "color": "a0682d"},
	{"id": "mouvement", "name": "Mouvement", "color": "4c97ff"},
	{"id": "capteurs", "name": "Capteurs", "color": "2bb673"},
	{"id": "controle", "name": "Contrôle", "color": "ffab19"},
	{"id": "actions", "name": "Actions", "color": "e6505f"},
	{"id": "variables", "name": "Variables", "color": "ff7a1a"},
]

## shape : "stack" (bloc simple), "c" (contient des blocs), "c2" (si/sinon), "hat" (evenement)
const DEFS := {
	"start": {"cat": "evenements", "text": "quand le programme est lancé", "p": {}, "shape": "hat"},
	"goto": {"cat": "auto", "text": "aller à {d}", "p": {"d": "hopital"}},
	"repair": {"cat": "auto", "text": "aller à l'hôpital et se réparer", "p": {}},
	"aim": {"cat": "auto", "text": "tirer sur l'ennemi", "p": {}},
	"harvest": {"cat": "recolte", "text": "récolter", "p": {}},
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
	"set_var": {"cat": "variables", "text": "mettre {v} à {n}", "p": {"v": "compteur", "n": "0"}},
	"change_var": {"cat": "variables", "text": "ajouter {n} à {v}", "p": {"n": "1", "v": "compteur"}},
}

## Listes de choix pour certains parametres : [valeur, texte affiche]
const CHOICES := {
	"d": [["hopital", "l'hôpital"], ["ennemi", "l'ennemi le plus proche"], ["centre", "le centre"],
		["arbre", "l'arbre le plus proche"], ["base", "la base"]],
}

## Niveaux : categories visibles dans la palette.
## Auto : le robot trouve son chemin tout seul. Dev : on programme chaque pas.
const LEVELS := [["dev", "Niveau Dev"], ["auto", "Niveau Auto"]]
const LEVEL_CATS := {
	"auto": ["evenements", "mouvement", "auto", "recolte", "controle", "actions", "variables"],
	"dev": ["evenements", "mouvement", "capteurs", "recolte", "controle", "actions", "variables"],
}
## Blocs propres a un mode de jeu (race, combat, harvest) : absents de la palette ailleurs.
const CAT_MODES := {"actions": ["combat"], "recolte": ["harvest"]}
const BLOCK_MODES := {"aim": ["combat"], "repair": ["combat"], "shoot": ["combat"],
	"shield_on": ["combat"], "shield_off": ["combat"], "harvest": ["harvest"], "deposit": ["harvest"]}
## Variables du robot par mode : course = x, y ; combat = + vie, energie ; recolte = tout.
const VAR_MODES := {"vie": ["combat", "harvest"], "énergie": ["combat", "harvest"],
	"sac": ["harvest"], "bois": ["harvest"], "direction": ["harvest"]}
const CHOICE_MODES := {"hopital": ["combat"], "ennemi": ["combat"], "arbre": ["harvest"], "base": ["harvest"]}
const WHAT_MODES := {"ennemi": ["combat"], "arbre": ["harvest"], "obstacle": ["race"], "trou": ["race"]}

## Zone speciale (pilote auto) : visible dans n'importe quelle direction.
const ZONE_VISIBLE := 12

## Ce que les capteurs peuvent detecter.
const WHAT_OPTIONS := [
	["mur", "mur"],
	["obstacle", "obstacle"],
	["trou", "trou"],
	["ennemi", "ennemi"],
	["arbre", "arbre"],
	["cmp", "comparer"],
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
]
## Variables du robot (lecture seule), toujours proposees dans les comparaisons.
const BUILTIN_VARS := ["vie", "énergie", "sac", "bois", "x", "y", "direction"]
const MAX_VARS := 30

const NEG_OPTIONS := ["", "pas de"]
const OP_OPTIONS := ["<", "=", ">"]

## Contenu de la palette, par categorie. Chaque entree : [type, preset de parametres]
const PALETTE := {
	"evenements": [
		["start", {}],
	],
	"auto": [
		["goto", {"d": "hopital"}], ["goto", {"d": "ennemi"}], ["repair", {}], ["aim", {}],
		["if", {"cond": {"w": "ennemi", "z": 12}}],
		["if_else", {"cond": {"w": "ennemi", "z": 12}}],
		["if", {"cond": {"w": "cmp", "a": "vie", "o": "<", "b": "10"}}],
	],
	## 3e element (facultatif) : seulement dans ce niveau
	"recolte": [
		["goto", {"d": "arbre"}, "auto"], ["goto", {"d": "base"}, "auto"],
		["harvest", {}], ["deposit", {}],
		["until", {"cond": {"w": "cmp", "a": "sac", "o": "=", "b": "5"}}],
		["if", {"cond": {"w": "arbre", "z": 0}}, "dev"],
		["if", {"cond": {"w": "cmp", "a": "bois", "o": "<", "b": "10"}}],
	],
	"mouvement": [
		["move", {}], ["back", {}], ["turn_r", {}], ["turn_l", {}],
		["add_x", {}], ["add_y", {}], ["jump", {}],
	],
	"capteurs": [
		["if", {"cond": {"w": "mur", "z": 0}}],
		["if", {"cond": {"w": "obstacle", "z": 0}}],
		["if", {"cond": {"w": "trou", "z": 0}}],
		["if_else", {"cond": {"w": "ennemi", "z": 1}}],
		["until", {"cond": {"w": "mur", "z": 0}}],
		["wait_until", {"cond": {"w": "ennemi", "z": 1}}],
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
		["if", {"cond": {"w": "cmp", "a": "compteur", "o": "<", "b": "10"}}],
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
	if not DEFS.has(type):
		return Color.GRAY
	return color_of_cat(DEFS[type]["cat"])


static func shape_of(type: String) -> String:
	if not DEFS.has(type):
		return "stack"
	return DEFS[type].get("shape", "stack")


static func new_id() -> int:
	return (randi() & 0x3FFFFFFF) + 1


static func default_cond() -> Dictionary:
	return {"w": "mur", "z": 0, "n": false, "a": "compteur", "o": "<", "b": "10"}


## Cree un nouveau bloc du type donne, avec des parametres eventuels.
static func make(type: String, preset: Dictionary = {}) -> Dictionary:
	var def: Dictionary = DEFS[type]
	var p := {}
	for k in def["p"]:
		if k == "cond":
			var c := default_cond()
			var pc = preset.get("cond", {})
			if pc is Dictionary:
				for ck in pc:
					c[ck] = pc[ck]
			p["cond"] = c
		else:
			p[k] = str(preset.get(k, def["p"][k]))
	var b := {"id": new_id(), "t": type, "p": p}
	var shape := shape_of(type)
	if shape == "c" or shape == "c2":
		b["c"] = []
	if shape == "c2":
		b["e"] = []
	return b


## Texte lisible d'une condition (pour les apercus).
static func cond_text(c: Dictionary) -> String:
	var w := str(c.get("w", "mur"))
	if w == "cmp":
		return "%s %s %s" % [c.get("a", ""), c.get("o", "<"), c.get("b", "")]
	var z := clampi(int(c.get("z", 0)), 0, ZONE_OPTIONS.size() - 1)
	var neg := "pas de " if c.get("n", false) else ""
	return "%s%s %s" % [neg, w, ZONE_OPTIONS[z]]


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
			txt = txt.replace("{cond}", "<" + cond_text(v) + ">")
		elif CHOICES.has(k) and choice_index(k, str(v)) >= 0:
			txt = txt.replace("{" + k + "}", CHOICES[k][choice_index(k, str(v))][1])
		else:
			txt = txt.replace("{" + k + "}", "(" + str(v) + ")")
	return txt


## Ce bloc (type + preset de la palette) a-t-il sa place dans ce mode ? ("" = tous)
## cat : categorie de la palette ou le bloc est range.
static func mode_ok(type: String, preset: Dictionary, mode: String, cat: String = "") -> bool:
	if mode == "" or not DEFS.has(type):
		return true
	for cc in [cat, str(DEFS[type]["cat"])]:
		if CAT_MODES.has(cc) and not CAT_MODES[cc].has(mode):
			return false
	if BLOCK_MODES.has(type) and not BLOCK_MODES[type].has(mode):
		return false
	var d := str(preset.get("d", ""))
	if CHOICE_MODES.has(d) and not CHOICE_MODES[d].has(mode):
		return false
	var c = preset.get("cond", {})
	if c is Dictionary:
		var w := str(c.get("w", ""))
		if WHAT_MODES.has(w) and not WHAT_MODES[w].has(mode):
			return false
		var a := str(c.get("a", ""))
		if w == "cmp" and VAR_MODES.has(a) and not VAR_MODES[a].has(mode):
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
		if b is Dictionary and str(b.get("t", "")) == "stack":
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
			out.push_front({"t": "vars", "l": clean_var_list(st.get("l", []))})
			break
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
		if type == "start" and (depth > 0 or not out.is_empty()):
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
				var c := default_cond()
				var sc = src_p.get("cond", {})
				if sc is Dictionary:
					c["w"] = str(sc.get("w", "mur"))
					c["z"] = clampi(int(sc.get("z", 0)), 0, ZONE_OPTIONS.size() - 1)
					c["n"] = bool(sc.get("n", false))
					c["a"] = str(sc.get("a", "compteur")).substr(0, 20)
					c["o"] = str(sc.get("o", "<"))
					c["b"] = str(sc.get("b", "10")).substr(0, 20)
				p["cond"] = c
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


static func clean_var_name(n) -> String:
	var t := str(n).strip_edges().substr(0, 20)
	if t == "" or t.is_valid_float() or BUILTIN_VARS.has(t.to_lower()) or t.to_lower() == "energie":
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
static func add_var(prog: Array, name: String) -> String:
	var t := clean_var_name(name)
	if t == "":
		return ""
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			if not st["l"].has(t) and st["l"].size() < MAX_VARS:
				st["l"].append(t)
			return t
	prog.push_front({"t": "vars", "l": [t]})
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
