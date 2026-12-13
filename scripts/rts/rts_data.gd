class_name RtsData
extends RefCounted
## Donnees du mode RTS (unites, batiments, technologies, ressources...) lues dans res://rts/regles.json.
## Rien n'est code en dur : pour equilibrer le jeu, on modifie le fichier JSON.

const PATH := "res://rts/regles.json"
const RES := ["nourriture", "bois", "pierre", "metal"]

static var _rules: Dictionary = {}


static func rules() -> Dictionary:
	if _rules.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_rules = parsed
		if _rules.is_empty():
			push_error("RTS : regles introuvables (%s)" % PATH)
			_rules = {"units": {}, "buildings": {}, "techs": {}, "nodes": {}, "families": {}, "biomes": {},
				"resources": {}, "projectiles": {}, "defaults": {}, "tile": 32}
	return _rules


static func units() -> Dictionary:
	return rules()["units"]


static func buildings() -> Dictionary:
	return rules()["buildings"]


static func techs() -> Dictionary:
	return rules()["techs"]


static func nodes() -> Dictionary:
	return rules()["nodes"]


static func families() -> Dictionary:
	return rules()["families"]


static func biomes() -> Dictionary:
	return rules()["biomes"]


static func tile() -> float:
	return float(rules().get("tile", 32))


static func unit(t: String) -> Dictionary:
	return units().get(t, {})


static func building(t: String) -> Dictionary:
	return buildings().get(t, {})


static func tech(t: String) -> Dictionary:
	return techs().get(t, {})


static func node(t: String) -> Dictionary:
	return nodes().get(t, {})


## Definition de n'importe quel genre d'entite.
static func def_of(t: String) -> Dictionary:
	if units().has(t):
		return units()[t]
	if buildings().has(t):
		return buildings()[t]
	return nodes().get(t, {})


static func kind_of(t: String) -> String:
	if units().has(t):
		return "unit"
	if buildings().has(t):
		return "building"
	if nodes().has(t):
		return "node"
	return ""


static func family_of(t: String) -> String:
	if units().has(t):
		return str(units()[t]["family"])
	if buildings().has(t):
		return "batiments"
	return ""


static func label(t: String) -> String:
	var d := def_of(t)
	if d.is_empty():
		d = tech(t)
	if d.is_empty():
		return res_label(t) if RES.has(t) else t
	return str(d.get("label", t))


static func res_label(r: String) -> String:
	return "métal" if r == "metal" else r


static func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for r in RES:
		if int(cost.get(r, 0)) > 0:
			parts.append("%d %s" % [int(cost[r]), res_label(r)])
	return ", ".join(parts) if not parts.is_empty() else "gratuit"


## Choix pour les menus des blocs : [[id, texte], ...]
static func choices(kind: String) -> Array:
	var out: Array = []
	match kind:
		"ut":
			for k in units():
				out.append([k, str(units()[k]["label"])])
		"bt":
			for k in buildings():
				out.append([k, str(buildings()[k]["label"])])
		"tc":
			for k in techs():
				out.append([k, str(techs()[k]["label"])])
		"fm":
			for k in families():
				out.append([k, str(families()[k]).to_lower()])
		"rs":
			for r in RES:
				out.append([r, res_label(r)])
	return out
