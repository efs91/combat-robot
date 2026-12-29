class_name RpgData
extends RefCounted
## Donnees du mode Jeu de role, lues dans res://rpg/regles.json (genere par tools/gen_rpg.py).
## Aucune valeur d'equilibrage n'est codee en dur : tout vient de ce fichier.

const PATH := "res://rpg/regles.json"

static var _r: Dictionary = {}


static func rules() -> Dictionary:
	if _r.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_r = parsed
				_codes(_r, "r")
		if _r.is_empty():
			push_error("RPG : regles introuvables (%s)" % PATH)
	return _r


## Dans regles.json, les textes à afficher sont en français : ils deviennent des codes, « ⟦r.objets.epee_1.label⟧ », dont la
## phrase est dans langues/*.json (tools/langues/generer.py). Le « role » d'un PNJ sert à le reconnaître : son code est à part.
const TEXTES := ["label", "desc", "texte", "niveaux", "donjon", "reponse", "aide", "fin", "nom"]
const LISTES := ["elements", "emplacements_labels"]

static func _codes(d: Variant, chemin: String) -> void:
	for k in (d.size() if d is Array else d.keys()):
		var v: Variant = d[k]
		var ici := "%s.%s" % [chemin, k]
		if v is Dictionary or v is Array:
			_codes(v, ici)
		elif v is String and v != "" and d is Dictionary:
			if k == "role" and chemin.begins_with("r.pnj."):
				d["role_nom"] = Langue.m(ici)
			elif TEXTES.has(k) or LISTES.has(chemin.trim_prefix("r.")):
				d[k] = Langue.m(ici)


static func section(k: String) -> Dictionary:
	return rules().get(k, {})


static func item(id: String) -> Dictionary:
	return section("objets").get(id, {})


static func monster(id: String) -> Dictionary:
	return section("monstres").get(id, {})


static func skill(id: String) -> Dictionary:
	return section("competences").get(id, {})


static func npc(id: String) -> Dictionary:
	return section("pnj").get(id, {})


static func quest(id: String) -> Dictionary:
	return section("quetes").get(id, {})


static func town(id: String) -> Dictionary:
	return section("villes").get(id, {})


static func weapon_kind(id: String) -> Dictionary:
	return section("armes").get(id, {})


static func num(sec: String, key: String, def := 0.0) -> float:
	return float(section(sec).get(key, def))


static func label(id: String) -> String:
	for sec in ["objets", "monstres", "pnj", "villes", "quetes", "lieux"]:
		var d: Dictionary = section(sec).get(id, {})
		if not d.is_empty():
			return str(d.get("label", id))
	return id


## XP pour passer du niveau n au niveau n + 1.
static func xp_need(n: int) -> int:
	var p := section("progression")
	return int(round(float(p["xp_base"]) * pow(float(n), float(p["xp_exp"])) * _debut(p, n)))


## Les tout premiers niveaux demandent moins d'XP : « xp_debut » au niveau 1, « xp_debut_fin » juste avant « xp_debut_niv ».
static func _debut(p: Dictionary, n: int) -> float:
	var fin := int(p.get("xp_debut_niv", 0))
	if n >= fin or fin < 3:
		return 1.0
	return lerpf(float(p.get("xp_debut", 1.0)), float(p.get("xp_debut_fin", 1.0)), pow((n - 1) / float(fin - 2), 2.0))


## Niveau atteint avec l'XP : apres le niveau maximum, les niveaux gagnes sont comptes a part (« niveaux_plus »). Ils ne donnent
## ni points ni force : on decidera quoi en faire a l'ouverture des niveaux superieurs.
static func niveau_vu(c: Dictionary) -> int:
	return int(c.get("niveau", 1)) + int(c.get("niveaux_plus", 0))


## Ce niveau tel qu'on l'affiche : « 57 », et « 100 (102) » au-dela du niveau maximum.
static func niveau_txt(n: int) -> String:
	var maxl := int(num("progression", "niveau_max", 100))
	return str(n) if n <= maxl else "%d (%d)" % [maxl, n]


## XP d'un monstre de niveau m (avant variante et ecart de niveau).
static func xp_mob(m: int) -> int:
	var p := section("progression")
	return int(round(float(p["xp_mob_base"]) * pow(float(maxi(1, m)), float(p["xp_mob_exp"]))))


## SP que vaut cette XP pour ce personnage : ils suivent sa barre d'XP. Un niveau gagne en chassant donne « sp_chasse » de ce que
## coutent les competences de ce niveau (« sp_niveau »), quel que soit le monstre ; plusieurs niveaux d'un coup comptent chacun leur part.
static func sp_pour(c: Dictionary, xp: float) -> float:
	var p := section("progression")
	var prix: Array = p.get("sp_niveau", [])
	if prix.is_empty():
		return 0.0
	var n := clampi(int(c["niveau"]), 1, prix.size())
	var avance := float(c["xp"])
	var sp := 0.0
	while n < prix.size() and xp > 0.0:
		var besoin := maxf(1.0, xp_need(n))
		var pris := minf(xp, maxf(0.0, besoin - avance))
		sp += float(prix[n - 1]) * pris / besoin
		xp -= pris
		avance = 0.0
		n += 1
	return (sp + float(prix[-1]) * maxf(0.0, xp) / maxf(1.0, xp_need(prix.size()))) * float(p.get("sp_chasse", 0.7))


## Niveaux de retard de la plus haute maitrise sur le personnage (au niveau 1, il n'y en a pas).
static func ecart_maitrise(c: Dictionary) -> int:
	var m := 1
	for a in c.get("maitrises", {}):
		m = maxi(m, int(c["maitrises"][a]))
	return maxi(0, int(c.get("niveau", 1)) - m)


## Farm de SP, comme sur Silkroad : par niveau de retard, les monstres donnent moins d'XP et plus de SP. [XP x, SP x]
static func effet_ecart(c: Dictionary) -> Array:
	var g := mini(ecart_maitrise(c), int(num("progression", "sp_ecart_max", 9)))
	return [maxf(0.0, 1.0 - num("progression", "sp_ecart_xp", 0.1) * g), 1.0 + num("progression", "sp_ecart_sp", 0.1) * g]


## Cout en SP pour monter une maitrise du niveau n au niveau n + 1.
static func sp_mastery(n: int) -> int:
	return int(num("progression", "sp_maitrise_base", 40) * (n + 1))


static func stack_max(id: String) -> int:
	return int(item(id).get("pile", 1))


static func rarity(i: int) -> Dictionary:
	var r: Array = rules().get("raretes", [])
	return r[clampi(i, 0, r.size() - 1)] if not r.is_empty() else {}


static func item_name(it: Dictionary) -> String:
	if it.is_empty():
		return ""
	var t := str(it.get("id", ""))
	var s := label(t)
	if int(it.get("plus", 0)) > 0:
		s += " +%d" % int(it["plus"])
	return s
