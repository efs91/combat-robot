class_name RpgWorld
extends RefCounted
## Un monde du mode Jeu de role : carte, personnages connectes, monstres, PNJ, butin.
## Simulation autoritaire a pas fixe, sans rendu ni reseau : le serveur (ou le navigateur, en solo)
## l'execute ; les clients n'envoient que des commandes (command) et recoivent une vue filtree (view).
## Toutes les actions (souris, programmes, bots) passent par command() : memes regles pour tous.

const DT := 0.1
## Sacoche d'alchimie : 5 cases reservees a la fin du sac (apres les places normales), une par objet.
const POCHE := ["elem_feu", "elem_eau", "elem_pierre", "elem_vent", "poudre_chance"]
const ACTION_TIME := 0.45
const IMPACT_TIME := 0.30
enum Action { ATTACK, SPELL, GATHER, HEAL }
const RpgGuildes := preload("res://scripts/rpg/rpg_guildes.gd")
const T_GRASS := 0
const T_FOREST := 1
const T_WATER := 2
const T_ROAD := 3
const T_TOWN := 4
const T_WALL := 5
const T_FLOWERS := 6
const T_SAND := 7
const T_SNOW := 8
const T_MUD := 9
const T_ROCK := 10
const NEAR_NPC := 110.0          # distance pour parler a un PNJ (pixels)
const PICK_DIST := 40.0
const LEASH := 520.0             # un monstre abandonne au-dela de cette distance de sa zone
const ACTIVE_RANGE := 2          # secteurs autour d'un joueur ou les monstres bougent
const AUTOSAVE := 20.0
const BUFF_LABELS := {"phys": "⟦jeu.effet_force⟧", "mag": "⟦jeu.effet_sagesse⟧", "def_phys": "⟦jeu.effet_protection⟧",
	"def_mag": "⟦jeu.effet_protection_magique⟧", "vitesse": "⟦jeu.effet_vitesse⟧", "regen": "⟦jeu.effet_regeneration⟧",
	"poison": "⟦jeu.effet_poison⟧", "critique": "⟦jeu.effet_coups_critiques⟧", "impregnation": "⟦jeu.effet_impregnation⟧",
	"gel": "⟦jeu.effet_gel⟧", "brulure": "⟦jeu.effet_brulure⟧", "choc": "⟦jeu.effet_choc⟧", "etourdi": "⟦jeu.effet_etourdissement⟧"}
const ELEMENTS := ["feu", "glace", "foudre", "terre"]

var layout: Dictionary = {}
var tile := 32
var sector := 32
var w := 192
var h := 192
var terr := PackedByteArray()
var town_of := PackedByteArray()   # 1 = zone securisee (ville)
var time := 0.0
var ents := {}                     # id -> Ent
var next_id := 1
var grid := {}                     # index de secteur -> {id: true}
var vue_3d := {}                   # personnages joues en 3D : leurs coups portent quand le geste touche (_geste)
var langues := {}                  # serveur : id de personnage -> langue de son joueur (ses programmes lisent les noms)
var chars := {}                    # personnages connectes : id -> dictionnaire persistant
var pc_of := {}                    # id de personnage -> id d'entite
var npc_ids := {}                  # id de PNJ (donnees) -> id d'entite
var zones: Array = []
var rng := RandomNumberGenerator.new()
var fx: Array = []                 # effets visibles : {id, t, x, y, txt, k}
var _fx_id := 0
var logs := {}                     # id de personnage -> [[seq, texte, niveau]]
var _log_seq := 0
var store: RpgStore = null         # persistance (null : rien n'est ecrit)
var vm: RpgVM = null               # programmes des personnages
var _save_t := AUTOSAVE
var _active := {}                  # secteurs actifs ce tour
var _paths_left := 0
var _tick_n := 0
var _cast_src := ""
var _dirty := {}                   # personnages a sauvegarder tout de suite (niveau, quete, competence...)
var parties := {}                  # id de groupe -> {"chef": cid, "membres": [cid]}
var party_of := {}                 # cid -> id de groupe
var invites := {}                  # cid invite -> cid qui invite
var duels := {}                    # cid -> cid de l'adversaire (duel en cours, des deux cotes)
var duel_asks := {}                # cid demande -> cid qui demande
var _party_n := 0
const FOLLOW_LOST := 1500.0
var unreachable := {}              # cid -> {id d'entite: heure de fin} : cibles impossibles a atteindre (eau...)
var trade_asks := {}               # cid sollicite -> cid qui propose un echange
var guildes := {}                  # id -> guilde (RpgGuildes)
var guilde_de := {}                # cid -> id de sa guilde
var guilde_asks := {}              # cid invite -> cid qui l'invite dans sa guilde
var guildes_lues := false
var guildes_sales := {}            # guildes a sauvegarder : id -> tout de suite ?
var trades := {}                   # cid -> {with, init, items: [uid], or, ok} (une entree par joueur)
const TRADE_MAX := 5
const TRADE_RANGE := 300.0
var _told := {}                    # id -> [dernier message, heure] (anti-repetition de tell)
const PARTY_MAX := 6
const PARTY_RANGE := 700.0         # distance pour partager l'XP
const FULL_RANGE := 1500.0         # groupe "Full Share" : partage (XP, or, objets) plus loin
var rules_mult := {"xp": 1.0, "sp": 1.0, "or": 1.0, "butin": 1.0}
var _demand := {}                  # "ville|marchandise" -> saturation du comptoir (le prix baisse quand on vend beaucoup)
var lieux := {}                    # endroits des quêtes : id -> position
var quete_run := {}                # cid -> quête -> ce qui est dans le monde pour elle (RpgQuetes)
var quete_points := {}             # emplacements des choses à trouver, calculés une fois
var _prot := {}                    # cid -> fin de la protection apres un K.O. de metier
var control := "libre"             # libre (souris + programmes) ou programmes (programmation exclusive)
var paused := false                # monde mis en pause par le professeur


class Ent:
	var id := 0
	var kind := ""                 # pc, mob, npc, drop
	var type := ""
	var pos := Vector2.ZERO
	var facing := 1.0
	var direction := Vector2.RIGHT
	var moved_at := -100.0
	var hp := 1.0
	var hp_max := 1.0
	var mp := 0.0
	var mp_max := 0.0
	var level := 1
	var cid := ""                  # personnage (pc)
	var name := ""
	var color := "#ffffff"
	var variant := "normal"
	var task: Dictionary = {}
	var path: Array = []
	var target := 0
	var cool := 0.0
	var action := Action.ATTACK
	var action_at := -100.0
	var action_skill := ""
	var geste: Array = []          # version 3D : [ligne de la table des gestes, cible, vol] de l'action en cours
	var alterne := 2               # version 3D : un coup simple sur deux
	var coups: Array = []          # version 3D : coups lances, pas encore portes : [depart, arrivee, ce qu'ils font]
	var occupe := 0.0              # version 3D : jusqu'a quand le geste le retient
	var attend: Array = []         # version 3D : competences demandees pendant un geste : [competence, cible, src]
	var hit_at := -100.0
	var fallen_at := -100.0
	var home := Vector2.ZERO
	var zone := -1
	var dead := false
	var dead_t := 0.0
	var dmg_by: Dictionary = {}
	var buff_de := {}               # stat -> [competence, qui me l'a donnee] (icones de l'ecran)
	var hit_by := {}                # joueur ou transport : qui l'a frappe -> quand (meme esquive)
	var fight_t := -99.0
	var say := ""
	var say_t := 0.0
	var item: Dictionary = {}      # objet au sol (drop)
	var ne := -100.0               # objet au sol : tombe a cette heure
	var prio := ""                 # personnage prioritaire pour ramasser
	var prio_t := 0.0
	var expire := 0.0
	var speed := 100.0
	var st: Dictionary = {}        # caracteristiques calculees
	var potion_cd := 0.0
	var depart := 0.0              # parchemin de repaire : heure du départ (0 : aucun)
	var depart_alerte := 0         # déjà annoncé : 1 = bandits, 2 = dernière minute, 3 = dix secondes
	var retour := 0.0              # parchemin de retour : heure du départ (0 : aucun)
	var coffre := 0                # page du coffre affichée
	var gcoffre := 0               # page du coffre de guilde affichée
	var wander_t := 0.0
	var repath_t := 0.0
	var sector := -1
	var buffs := {}                # stat -> [bonus, fin] (bonus positifs ou negatifs, poison, regen)
	var skill_cd := {}             # competence -> instant ou elle est de nouveau prete
	var owner := 0                 # familier : entite du maitre
	var pet := 0                   # personnage : entite de son familier
	var cart := 0                  # personnage : entite de son transport (commerce)
	var riding := false            # personnage : assis sur son transport
	var horse := 0                 # personnage : niveau du cheval sur lequel il est monté (0 : à pied)
	var corps_h := 0               # personnage : empreinte de sa morphologie 3D (Rare Earth Road Online), 0 : aucune
	var bandit_of := 0             # bandit : transport qu'il attaque
	var quete := ""                # monstre de quête : personnage pour qui il est venu
	var caisses := 0               # garde d'un convoi à l'étoile : caisses qu'il laisse tomber
	var rang := 0                  # compagnon : sa place dans la file
	var ambush := 0.0              # transport charge : distance a parcourir avant la prochaine attaque


# ============================================================ creation du monde

func map_section(key: String) -> Dictionary:
	return layout.get(key, RpgData.section(key))


func map_town(id: String) -> Dictionary:
	return map_section("villes").get(id, {})


func setup(world_seed: int = -1) -> void:
	var m := map_section("monde")
	tile = int(m.get("tuile", 32))
	sector = int(m.get("secteur", 32))
	w = int(m.get("largeur", 192))
	h = int(m.get("hauteur", 192))
	var s := int(m.get("graine", 7)) if world_seed < 0 else world_seed
	rng.seed = s
	_generate(s)
	for id in RpgData.section("pnj"):
		var d: Dictionary = map_section("pnj")[id]
		var tw := map_town(str(d["ville"]))
		var at := Vector2i(int(tw["x"]) + int(d["dx"]), int(tw["y"]) + int(d["dy"]))
		if d.has("carte"):
			at = _place_libre(at)   # PNJ hors des villes : jamais dans l'eau ni dans un arbre
		var e := _new_ent("npc", id, _center(at))
		e.name = str(d["label"])
		e.hp = 1.0
		npc_ids[id] = e.id
	for id in RpgData.section("lieux"):
		var d: Dictionary = map_section("lieux")[id]
		var tw := map_town(str(d["ville"]))
		lieux[id] = _center(_place_libre(Vector2i(int(tw["x"]) + int(d["dx"]), int(tw["y"]) + int(d["dy"]))))
	zones = []
	for z in layout.get("zones", RpgData.rules().get("zones", [])):
		var zz: Dictionary = (z as Dictionary).duplicate()
		zz["vivants"] = 0
		zones.append(zz)
		for i in int(z["nombre"]):
			_spawn_mob(zones.size() - 1)


func _generate(s: int) -> void:
	terr.resize(w * h)
	terr.fill(T_GRASS)
	town_of.resize(w * h)
	town_of.fill(0)
	var forest := FastNoiseLite.new()
	forest.seed = s
	forest.frequency = 0.06
	var lake := FastNoiseLite.new()
	lake.seed = s + 11
	lake.frequency = 0.035
	var deco := FastNoiseLite.new()
	deco.seed = s + 23
	deco.frequency = 0.2
	for y in h:
		for x in w:
			var i := y * w + x
			var lv := lake.get_noise_2d(x, y)
			var fv := forest.get_noise_2d(x, y)
			var bio := biome_at(x, y)
			var ground := T_GRASS
			var lake_t := 0.42
			var block := T_FOREST
			var block_t := 0.32
			match bio:
				"marais":
					ground = T_MUD
					lake_t = 0.3
					block_t = 0.26
				"desert":
					ground = T_SAND
					lake_t = 0.6
					block = T_ROCK
					block_t = 0.4
				"forges":
					ground = T_SAND
					block = T_ROCK
					block_t = 0.39
				"citadelle":
					ground = T_SNOW
					lake_t = 0.37
					block_t = 0.43
				"neige":
					ground = T_SNOW
					lake_t = 0.5
					block_t = 0.3
			terr[i] = ground
			if x < 2 or y < 2 or x >= w - 2 or y >= h - 2:
				terr[i] = block
			elif lv > lake_t:
				terr[i] = T_WATER
			elif lv > lake_t - 0.06 and bio != "neige":
				terr[i] = T_SAND
			elif fv > block_t:
				terr[i] = block
			elif deco.get_noise_2d(x, y) > 0.45 and bio == "plaine":
				terr[i] = T_FLOWERS
			elif bio == "neige" and deco.get_noise_2d(x, y) > 0.55:
				terr[i] = T_ROCK
	# les zones de monstres sont des clairieres
	for z in layout.get("zones", RpgData.rules().get("zones", [])):
		var gt := {"marais": T_MUD, "desert": T_SAND, "neige": T_SNOW, "forges": T_SAND, "citadelle": T_SNOW}.get(biome_at(int(z["x"]), int(z["y"])), T_GRASS) as int
		_clear_disc(Vector2i(int(z["x"]), int(z["y"])), mini(int(z["rayon"]), 9) + 1, gt)   # clairiere au centre, foret autour
	# villes : pavees, entourees d'un mur avec 4 portes, chemins vers les bords et vers chaque zone
	var hub := Vector2i(-1, -1)
	var towns := map_section("villes")
	for tid in towns:
		var t := map_town(tid)
		if Langue.lire(str(t.get("niveaux", "")), "fr") == "tous":
			hub = Vector2i(int(t["x"]), int(t["y"]))
	for tid in towns:
		var t := map_town(tid)
		var c := Vector2i(int(t["x"]), int(t["y"]))
		for z in layout.get("zones", RpgData.rules().get("zones", [])):
			var zc := Vector2i(int(z["x"]), int(z["y"]))
			if biome_at(zc.x, zc.y) == biome_at(c.x, c.y) and Vector2(zc - c).length() < 150.0:
				_road(c, zc)
		if t.has("route"):
			var dest := map_town(str(t["route"]))
			_road(c, Vector2i(int(dest["x"]), int(dest["y"])))
		elif hub.x >= 0 and hub != c:
			_road(c, hub)
		if towns.size() == 1:
			_road(c, Vector2i(c.x, 3))
			_road(c, Vector2i(c.x, h - 4))
			_road(c, Vector2i(3, c.y))
			_road(c, Vector2i(w - 4, c.y))
	for tid in towns:
		var t := map_town(tid)
		var c := Vector2i(int(t["x"]), int(t["y"]))
		var r := int(t["rayon"])
		for y in range(c.y - r - 1, c.y + r + 2):
			for x in range(c.x - r - 1, c.x + r + 2):
				var p := Vector2i(x, y)
				if not _in(p):
					continue
				var d := Vector2(p - c).length()
				if d <= r - 0.5:
					terr[_ti(p)] = T_TOWN
					town_of[_ti(p)] = 1
				elif d <= r + 0.5:
					var gate := absi(x - c.x) <= 1 or absi(y - c.y) <= 1
					terr[_ti(p)] = T_ROAD if gate else T_WALL
					if gate:
						town_of[_ti(p)] = 1


	for z in layout.get("zones", RpgData.rules().get("zones", [])):
		if z.has("donjon"):
			_dungeon(Vector2i(int(z["x"]), int(z["y"])))
	# repaire des voleurs : une clairiere hors de la ville, reliee a la ville par un chemin
	for nid in RpgData.section("pnj"):
		var nd := RpgData.npc(nid)
		if nd.get("repaire", false):
			var tw := map_town(str(nd.get("ville", "")))
			if tw.is_empty():
				continue
			var tc := Vector2i(int(tw["x"]), int(tw["y"]))
			var rc := tc + Vector2i(int(nd["dx"]), int(nd["dy"]))
			_road(tc, rc)
			for y in range(rc.y - 4, rc.y + 5):
				for x in range(rc.x - 4, rc.x + 5):
					var p := Vector2i(x, y)
					if _in(p) and Vector2(p - rc).length() <= 4.0:
						terr[_ti(p)] = T_GRASS


## Enceinte publique, sans zone sûre. La route arrive par le sud.
func _dungeon(center: Vector2i) -> void:
	for y in range(-10, 21):
		for x in range(-13, 14):
			var cell := center + Vector2i(x, y)
			if not _in(cell):
				continue
			var wall := absi(x) == 13 or y == -10 or (y == 20 and absi(x) > 2)
			# Deux salles reliées par une arche, gardes devant et boss au fond.
			if y == 7 and absi(x) > 2:
				wall = true
			terr[_ti(cell)] = T_WALL if wall else T_ROAD


## Biome d'une case (regions du fichier de regles ; plaine par defaut).
func biome_at(x: int, y: int) -> String:
	for rg in layout.get("regions", RpgData.rules().get("regions", [])):
		if x >= int(rg["x0"]) and x < int(rg["x1"]) and y >= int(rg["y0"]) and y < int(rg["y1"]):
			return str(rg["biome"])
	return "plaine"


func region_at(p: Vector2) -> Dictionary:
	var c := tile_of(p)
	for rg in layout.get("regions", RpgData.rules().get("regions", [])):
		if c.x >= int(rg["x0"]) and c.x < int(rg["x1"]) and c.y >= int(rg["y0"]) and c.y < int(rg["y1"]):
			return rg
	return {}


## Ordonnee des blocs (vers le haut) <-> ordonnee du monde (vers le bas).
func block_y(world_y: float) -> float:
	return float(map_section("monde").get("repere_y", float(h))) * tile - world_y


func world_y(by: float) -> float:
	return float(map_section("monde").get("repere_y", float(h))) * tile - by


func _clear_disc(c: Vector2i, r: int, t: int) -> void:
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			var p := Vector2i(x, y)
			if _in(p) and Vector2(p - c).length() <= r and terr[_ti(p)] != T_WATER:
				terr[_ti(p)] = t


## Chemin en L de 2 cases de large (traverse l'eau par un pont de sable).
func _road(a: Vector2i, b: Vector2i) -> void:
	var p := a
	while p != b:
		for dx in 2:
			for dy in 2:
				var q := p + Vector2i(dx, dy)
				if _in(q) and q.x >= 2 and q.y >= 2 and q.x < w - 2 and q.y < h - 2:
					terr[_ti(q)] = T_ROAD
		if p.x != b.x:
			p.x += signi(b.x - p.x)
		else:
			p.y += signi(b.y - p.y)


# ============================================================ grille

func _in(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h


func _ti(c: Vector2i) -> int:
	return c.y * w + c.x


func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / tile), 0, w - 1), clampi(int(p.y / tile), 0, h - 1))


func _center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * tile


func passable(c: Vector2i, mob := false) -> bool:
	if not _in(c):
		return false
	var t := terr[_ti(c)]
	if t == T_FOREST or t == T_WATER or t == T_WALL or t == T_ROCK:
		return false
	return not (mob and town_of[_ti(c)] == 1)


func in_town(p: Vector2) -> bool:
	return town_of[_ti(tile_of(p))] == 1


func town_at(p: Vector2) -> String:
	for tid in map_section("villes"):
		var t := map_town(tid)
		if p.distance_to(_center(Vector2i(int(t["x"]), int(t["y"])))) <= (float(t["rayon"]) + 1.0) * tile:
			return str(tid)
	return ""


func _sector_of(p: Vector2) -> int:
	var c := tile_of(p)
	return (c.y / sector) * ((w + sector - 1) / sector) + c.x / sector


func _sector_xy(si: int) -> Vector2i:
	var sw := (w + sector - 1) / sector
	return Vector2i(si % sw, si / sw)


func _regrid(e: Ent) -> void:
	var s := _sector_of(e.pos)
	if s == e.sector:
		return
	if grid.has(e.sector):
		(grid[e.sector] as Dictionary).erase(e.id)
	if not grid.has(s):
		grid[s] = {}
	grid[s][e.id] = true
	e.sector = s


## Entites des secteurs autour de p (rayon en secteurs).
func near_ents(p: Vector2, sectors := 1) -> Array:
	var out: Array = []
	var c := _sector_xy(_sector_of(p))
	var sw := (w + sector - 1) / sector
	var sh := (h + sector - 1) / sector
	for dy in range(-sectors, sectors + 1):
		for dx in range(-sectors, sectors + 1):
			var q := c + Vector2i(dx, dy)
			if q.x < 0 or q.y < 0 or q.x >= sw or q.y >= sh:
				continue
			for id in grid.get(q.y * sw + q.x, {}):
				var e: Ent = ents.get(id)
				if e != null:
					out.append(e)
	return out


func _nearest_free(c: Vector2i, mob := false) -> Vector2i:
	for r in 6:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := c + Vector2i(dx, dy)
				if passable(q, mob):
					return q
	return Vector2i(-1, -1)


## La case libre la plus proche, d'où l'on peut marcher (pas un trou dans la forêt).
func _place_libre(c: Vector2i) -> Vector2i:
	for r in 60:
		for dy in range(-r, r + 1):
			for dx in ([-r, r] if absi(dy) != r else range(-r, r + 1)):
				var q := c + Vector2i(dx, dy)
				if passable(q) and _assez_grand(q):
					return q
	return c


func _assez_grand(c: Vector2i) -> bool:
	var vus := {c: true}
	var file: Array[Vector2i] = [c]
	while not file.is_empty():
		var p: Vector2i = file.pop_back()
		for v: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if not vus.has(p + v) and passable(p + v):
				vus[p + v] = true
				file.append(p + v)
				if vus.size() >= 500:
					return true
	return false


# ============================================================ entites

func _new_ent(kind: String, type: String, pos: Vector2) -> Ent:
	var e := Ent.new()
	e.id = next_id
	next_id += 1
	e.kind = kind
	e.type = type
	e.pos = pos
	e.home = pos
	ents[e.id] = e
	_regrid(e)
	return e


func _remove(e: Ent) -> void:
	if grid.has(e.sector):
		(grid[e.sector] as Dictionary).erase(e.id)
	ents.erase(e.id)


func _spawn_mob(zi: int) -> void:
	var z: Dictionary = zones[zi]
	var d := RpgData.monster(str(z["monstre"]))
	if d.is_empty():
		return
	var c := Vector2i(int(z["x"]), int(z["y"]))
	var p := c
	for tries in 20:
		var a := rng.randf() * TAU
		var r := rng.randf() * float(z["rayon"])
		var q := c + Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
		if passable(q, true):
			p = q
			break
	var e := _new_ent("mob", str(z["monstre"]), _center(p) + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8)))
	e.zone = zi
	e.home = _center(p)   # chaque monstre garde son coin : ils sont repartis sur toute la zone
	e.level = int(d["niveau"])
	e.variant = "normal"
	if not d.get("unique", false):
		var roll := rng.randf()
		var ch: Dictionary = RpgData.rules().get("variante_chance", {})
		var vx := float(d.get("variantes_x", 1.0))   # certaines especes en ont beaucoup plus
		if roll < float(ch.get("geant", 0.0)) * vx:
			e.variant = "geant"
		elif roll < (float(ch.get("geant", 0.0)) + float(ch.get("champion", 0.0))) * vx:
			e.variant = "champion"
	else:
		e.variant = "unique"
	var v: Dictionary = RpgData.section("variantes").get(e.variant, {})
	e.hp_max = float(d["vie"]) * float(v.get("vie", 1.0))
	e.hp = e.hp_max
	e.speed = float(d.get("vitesse", 70))
	e.name = str(d["label"])
	if str(v.get("label", "")) != "" and e.variant != "unique":
		e.name = Langue.m("jeu.variante", [d["label"], v["label"]])
	e.color = str(d.get("couleur", "#ffffff"))
	e.wander_t = rng.randf_range(1.0, 5.0)
	z["vivants"] = int(z["vivants"]) + 1


# ============================================================ personnages

## Nouveau personnage (dictionnaire persistant). Ne le fait pas entrer dans le monde.
static func new_character(cid: String, account: String, cname: String, color: String, look: Dictionary) -> Dictionary:
	var st := RpgData.section("stats")
	var inv: Array = []
	inv.resize(bag_places() + POCHE.size())
	var c := {"id": cid, "compte": account, "nom": Langue.brut(cname).strip_edges().left(16), "couleur": color, "apparence": look,
		"niveau": 1, "xp": 0, "sp": 0, "str": int(st.get("str_depart", 10)), "int": int(st.get("int_depart", 10)), "points": 0,
		"maitrises": {}, "competences": {}, "eq": {}, "inv": inv, "stock": [], "or": 50,
		"quetes": {}, "programmes": {}, "pos": [], "ville_retour": str(RpgData.section("monde").get("ville_depart", "ville_1")),
		"stats": {"monstres": 0, "morts": 0}, "briques": false, "barre_v": 2, "version": 0, "uid": 1, "vie": -1.0, "mana": -1.0}
	_give_new(c, "epee_1", 1)
	_give_new(c, "potion_vie_1", 5)
	return c


## Objet neuf dans un personnage hors du monde (creation uniquement).
static func _give_new(c: Dictionary, id: String, q: int) -> void:
	var inv: Array = c["inv"]
	for i in bag_places():
		if inv[i] == null:
			var d := RpgData.item(id)
			inv[i] = {"id": id, "q": q, "uid": int(c["uid"]), "plus": 0, "rar": 0, "dur": float(d.get("durabilite", 0))}
			c["uid"] = int(c["uid"]) + 1
			return


## Fait entrer un personnage dans le monde. Renvoie l'id d'entite.
func join(c: Dictionary) -> int:
	var cid := str(c["id"])
	if pc_of.has(cid):
		return int(pc_of[cid])
	chars[cid] = c
	fix_bag(c)
	fix_items(c)
	fix_tirage(c)
	rendre_rangs(c)
	if not c.has("briques"):   # personnage d'avant les briques a debloquer : des le niveau 5, il garde toutes les siennes
		c["briques"] = int(c["niveau"]) >= 5
	var pos := Vector2.ZERO
	var pa: Array = c.get("pos", [])
	if pa.size() >= 2:
		pos = Vector2(float(pa[0]), float(pa[1]))
	var tc := tile_of(pos)
	if pa.size() < 2 or not passable(tc):
		pos = _town_spawn(str(c.get("ville_retour", "ville_1")))
	var e := _new_ent("pc", "gloupon", pos)
	e.cid = cid
	e.name = str(c["nom"])
	e.color = str(c.get("couleur", "#4fc3f7"))
	e.corps_h = corps_hash(c.get("corps", {}))
	pc_of[cid] = e.id
	e.horse = int(c.get("a_cheval", {}).get("n", 0))   # parti en selle, il revient en selle
	_derive(e)
	e.hp = e.hp_max if float(c.get("vie", -1.0)) <= 0.0 else minf(e.hp_max, float(c["vie"]))
	e.mp = e.mp_max if float(c.get("mana", -1.0)) < 0.0 else minf(e.mp_max, float(c["mana"]))
	e.task = {"k": "idle"}
	if not logs.has(cid):
		logs[cid] = []
	log_to(cid, Langue.m("jeu.bienvenue", [e.name]), "ok")
	_pet_free(cid)
	if str(c.get("familier", "")) != "":
		_spawn_pet(e, str(c["familier"]))
	if c.get("transport", null) is Dictionary:
		_spawn_cart(e)
	if vm != null:
		vm.on_join(e)
	return e.id


## Le personnage quitte le monde (deconnexion) : sauvegarde, programmes arretes.
func leave(cid: String) -> void:
	var e := pc(cid)
	if e != null:
		_sync_char(e)
		if vm != null:
			vm.on_leave(e)
		_drop_aggro(e.id)
		RpgQuetes.ranger(self, cid)
		if ents.has(e.pet):
			_remove(ents[e.pet])
		if ents.has(e.cart):
			_sync_cart(ents[e.cart])
			_drop_aggro(e.cart)
			_remove(ents[e.cart])
		_remove(e)
	_party_leave(cid)
	_duel_end(cid, "")
	_prot.erase(cid)
	invites.erase(cid)
	duel_asks.erase(cid)
	trade_asks.erase(cid)
	guilde_asks.erase(cid)
	unreachable.erase(cid)
	pet_plein.erase(cid)
	_trade_end(cid, Langue.m("jeu.l_autre_joueur_est_parti"))
	if store != null and chars.has(cid):
		store.save_char(chars[cid])
	chars.erase(cid)
	pc_of.erase(cid)
	logs.erase(cid)


func pc(cid: String) -> Ent:
	return ents.get(int(pc_of.get(cid, 0)))


func _town_spawn(tid: String) -> Vector2:
	var t := map_town(tid)
	if t.is_empty():
		t = map_town(str(map_section("villes").keys()[0]))
	return _center(Vector2i(int(t["x"]), int(t["y"]) + 2)) + Vector2(rng.randf_range(-20, 20), rng.randf_range(-10, 10))


## Recopie l'etat de l'entite dans le dictionnaire persistant.
func _sync_char(e: Ent) -> void:
	var c: Dictionary = chars.get(e.cid, {})
	if c.is_empty():
		return
	c["pos"] = [snappedf(e.pos.x, 0.1), snappedf(e.pos.y, 0.1)]
	c["vie"] = e.hp if not e.dead else e.hp_max * 0.5
	c["mana"] = e.mp


func save_all() -> void:
	for cid in chars:
		var e := pc(cid)
		if e != null:
			_sync_char(e)
		if store != null:
			store.save_char(chars[cid])
	RpgGuildes.garder(self, true)


# ============================================================ caracteristiques

const ABS_MAX := 50.0   # absorption maximale des bijoux (%)


const RESISTANCES := {"feu": "res_feu", "glace": "res_glace", "foudre": "res_foudre", "poison": "res_poison", "terre": "res_terre"}
const ITEM_STATS := ["degats", "magie", "renf_phys", "renf_mag", "taux_attaque", "critique", "def_phys", "def_mag", "parade",
	"taux_blocage", "abs_phys", "abs_mag"]


## Ce que le +N, le sceau et l'usure font aux valeurs d'un objet.
static func item_bonus(it: Dictionary) -> float:
	var bonus := 1.0 + float(RpgData.section("alchimie").get("bonus_par_niveau", 0.08)) * int(it.get("plus", 0)) \
		+ float(RpgData.rarity(int(it.get("rar", 0))).get("bonus", 0.0))
	return bonus * wear_mult(it)


## Equipement casse : presque inutile.
static func wear_mult(it: Dictionary) -> float:
	return 0.3 if float(it.get("dur", 1.0)) <= 0.0 and RpgData.item(str(it["id"])).has("durabilite") else 1.0


## Arme cassee : plus de coups ni de competences d'arme jusqu'a la reparation, seule la magie marche encore. "" : elle va bien.
func arme_cassee(e: Ent) -> String:
	var o: Dictionary = chars.get(e.cid, {}).get("eq", {}).get("arme", {})
	return "" if o.is_empty() or wear_mult(o) == 1.0 else Langue.m("jeu.mon_equipement_est_casse_il", [RpgData.item_name(o)])


## Multiplicateur d'une stat de cet exemplaire par rapport a l'objet d'origine
## (le critique et le blocage, deja des %, ne montent pas avec le +N ni le sceau).
static func stat_mult(it: Dictionary, k: String) -> float:
	return bs_mult(it, k) * (wear_mult(it) if k in ["critique", "taux_blocage"] else item_bonus(it))


## Toutes les stats de combat de cet exemplaire (sans ses options en bleu). Sert au combat et a l'infobulle.
static func item_stats(it: Dictionary) -> Dictionary:
	var d := RpgData.item(str(it["id"]))
	var out := {}
	for k: String in ITEM_STATS:
		if d.has(k):
			out[k] = float(d[k]) * stat_mult(it, k)
	return out


## Taux d'attaque d'un monstre : comme un joueur de son niveau avec une arme de son niveau.
static func mob_rate(lvl: int) -> float:
	var m: Array = RpgData.section("stats").get("mob_taux", [14, 0.95])
	return RpgData.num("stats", "taux_base", 10.0) + lvl + float(m[0]) + float(m[1]) * (lvl - 1)


## Part de l'esquive selon la parade du defenseur et le taux d'attaque de l'attaquant (1 : egaux).
static func parry_ratio(parry: float, rate: float) -> float:
	return pow(parry / maxf(1.0, rate), 2.0)


## Chance d'esquiver un coup.
static func dodge_chance(esquive: float, parry: float, rate: float) -> float:
	return clampf(esquive * parry_ratio(parry, rate), 0.0, RpgData.num("stats", "esquive_max", 0.5))


## Part (0 a 1) d'un etat de l'element el que la cible annule.
func resist_of(t: Ent, el: String) -> float:
	return float(stats_of(t).get(RESISTANCES.get(el, ""), 0.0)) / 100.0


func _derive(e: Ent) -> void:
	var c: Dictionary = chars.get(e.cid, {})
	var st := map_section("stats")
	var lvl := int(c.get("niveau", 1))
	var s := float(c.get("str", 10))
	var it := float(c.get("int", 10))
	var eq: Dictionary = c.get("eq", {})
	var w_id := ""
	var wd := {}
	var spd := float(st.get("vitesse", 110.0))
	var tot := {"degats": 3.0, "renf_phys": 6.0}   # a mains nues ; une arme les remplace
	var opt := {}   # options magiques (en bleu) de tout l'equipement
	for slot in eq:
		var oo: Dictionary = eq[slot].get("opt", {})
		for k in oo:
			opt[k] = float(opt.get(k, 0.0)) + float(oo[k])
	s += float(opt.get("str", 0.0))
	it += float(opt.get("int", 0.0))
	var arm := {"renf_phys": 0.0, "renf_mag": 0.0}   # renfort des armures (a part de celui de l'arme)
	for slot in eq:
		var o: Dictionary = eq[slot]
		var d := RpgData.item(str(o["id"]))
		var v := item_stats(o)
		var own: Dictionary = o.get("opt", {})
		for k in ["taux_attaque", "parade", "renf_phys", "renf_mag"]:   # ces options (en %) renforcent la piece qui les porte
			if v.has(k):
				v[k] = float(v[k]) * (1.0 + float(own.get(k, 0.0)) / 100.0)
		if str(d.get("type", "")) == "arme":
			w_id = str(d["arme"])
			wd = RpgData.weapon_kind(w_id).duplicate()
			wd["portee"] = float(wd.get("portee", 40)) * bs_mult(o, "portee")
			for k in ["degats", "magie", "renf_phys", "renf_mag", "taux_attaque", "critique"]:
				tot[k] = float(v.get(k, 0.0))
			continue
		for k in v:
			if arm.has(k):
				arm[k] = float(arm[k]) + float(v[k])
			else:
				tot[k] = float(tot.get(k, 0.0)) + float(v[k])
		if d.has("armure"):
			spd = minf(spd, float(st.get("vitesse", 110.0)) * float(RpgData.section("armures")[str(d["armure"])]["vitesse"]))
	e.level = lvl
	e.hp_max = float(st["vie_base"]) + float(st["vie_niveau"]) * lvl + float(st["vie_str"]) * s + float(opt.get("vie", 0.0))
	e.mp_max = float(st["mana_base"]) + float(st["mana_niveau"]) * lvl + float(st["mana_int"]) * it + float(opt.get("mana", 0.0))
	e.speed = spd
	var mast: Dictionary = c.get("maitrises", {})
	var wtree := str(wd.get("arbre", ""))
	var rate := float(st.get("taux_base", 10)) + lvl
	# comme Silkroad : la valeur de l'objet + ma force (ou mon intelligence) x son renfort
	e.st = {"arme": w_id, "str": s, "int": it,
		"phys": (float(tot["degats"]) + s * float(tot["renf_phys"]) / 100.0) * (1.0 + RpgData.num("progression", "maitrise_arme", 0.01) * int(mast.get(wtree, 0))),
		"mag": float(tot.get("magie", 0.0)) + it * float(tot.get("renf_mag", 0.0)) / 100.0,
		"coup_magique": bool(wd.get("coup_magique", false)),
		"def_phys": float(tot.get("def_phys", 0.0)) + s * float(arm["renf_phys"]) / 100.0,
		"def_mag": float(tot.get("def_mag", 0.0)) + it * float(arm["renf_mag"]) / 100.0,
		"abs_phys": minf(float(tot.get("abs_phys", 0.0)), ABS_MAX), "abs_mag": minf(float(tot.get("abs_mag", 0.0)), ABS_MAX),
		"portee": float(wd.get("portee", 40)), "cadence": float(wd.get("cadence", 1.2)),
		"taux_attaque": rate + float(tot.get("taux_attaque", 0.0)), "parade": rate + float(tot.get("parade", 0.0)),
		"critique": float(st.get("critique", 0.01)) + (float(tot.get("critique", 4.0)) + float(opt.get("critique", 0.0))) / 100.0,   # arme + options bleues
		"esquive": float(st.get("esquive", 0.06)), "blocage": float(tot.get("taux_blocage", 0.0)) / 100.0,
		"crit_parade": minf(float(opt.get("crit_parade", 0.0)), float(st.get("crit_parade_max", 80)))}
	for k in RESISTANCES.values():
		e.st[k] = minf(float(opt.get(k, 0.0)), float(st.get("resistance_max", 75)))
	for sid in c.get("competences", {}):
		var sd := RpgData.skill(str(sid))
		if str(sd.get("type", "")) == "passif" and e.st.has(str(sd.get("stat", ""))):
			e.st[str(sd["stat"])] = float(e.st[str(sd["stat"])]) + float(sd.get("bonus", 0.0)) * rank_effect(rank_of(c, str(sid)))
	e.hp = minf(e.hp, e.hp_max)
	e.mp = minf(e.mp, e.mp_max)


func _mob_stats(e: Ent) -> Dictionary:
	var d := RpgData.monster(e.type)
	var v: Dictionary = RpgData.section("variantes").get(e.variant, {})
	var dmg := float(d["degats"]) * float(v.get("degats", 1.0))
	var magic: bool = d.get("magie", false)
	return {"phys": 0.0 if magic else dmg, "mag": dmg if magic else 0.0, "def_phys": float(d["defense"]),
		"def_mag": float(d["defense"]) * 0.8, "portee": float(d.get("portee", 40)), "cadence": float(d.get("cadence", 1.6)),
		"taux_attaque": mob_rate(e.level), "parade": RpgData.num("stats", "taux_base", 10.0) + e.level,
		"critique": 0.03, "esquive": RpgData.num("stats", "esquive", 0.06), "blocage": 0.0}


func stats_of(e: Ent) -> Dictionary:
	if e.kind == "pet":
		return _cart_stats(e)
	var st: Dictionary = e.st if e.kind == "pc" else _mob_stats(e)
	if e.buffs.is_empty():
		return st
	st = st.duplicate()
	for k in e.buffs:
		if st.has(k) and k != "portee" and k != "cadence":
			st[k] = float(st[k]) * (1.0 + float(e.buffs[k][0]))
	if e.buffs.has("choc"):
		var ch: Dictionary = RpgData.section("etats").get("foudre", {})
		st["esquive"] = float(st["esquive"]) * (1.0 + float(ch.get("esquive", -0.5)))
		st["def_phys"] = float(st["def_phys"]) * (1.0 + float(ch.get("defense", -0.2)))
		st["def_mag"] = float(st["def_mag"]) * (1.0 + float(ch.get("defense", -0.2)))
	return st


## Chance qu'un monstre donne un etat (x la chance de l'element) : magique, champion, geant, unique.
func _mob_status_mult(m: Ent) -> float:
	var d := RpgData.monster(m.type)
	if str(d.get("element", "")) == "":
		return 0.0
	var em: Dictionary = RpgData.section("etats").get("monstres", {})
	if d.get("unique", false):
		return float(em.get("unique", 1.0))
	if m.variant != "normal" and em.has(m.variant):
		return float(em[m.variant])
	return float(em.get("magique", 0.5)) if d.get("magie", false) else 0.0


## Pilule universelle : soigne les etats jusqu'a sa force, raccourcit de moitie les plus forts.
const BAD_STATES := ["gel", "etourdi", "brulure", "choc", "vitesse", "poison"]


## Ai-je le mauvais statut k (« tous » : n'importe lequel) ? Un bonus de vitesse n'en est pas un.
static func bad_state(e: Ent, k: String) -> bool:
	if k == "tous":
		return BAD_STATES.any(func(s: String) -> bool: return bad_state(e, s))
	return e.buffs.has(k) and (k != "vitesse" or float((e.buffs[k] as Array)[0]) < 0.0)


func _pill(e: Ent, i: int, d: Dictionary) -> String:
	var force := float(d.get("force", 20))
	var cured: Array = []
	var shorter: Array = []
	for k: String in BAD_STATES:
		if not bad_state(e, k):
			continue
		var b: Array = e.buffs[k]
		var lvl := float(b[4]) if b.size() > 4 else 0.0
		var nm := Langue.m("jeu.ralenti") if k == "vitesse" else str(BUFF_LABELS.get(k, k))
		if lvl <= force:
			e.buffs.erase(k)
			cured.append(nm)
		else:
			b[1] = time + (float(b[1]) - time) * 0.5
			shorter.append(nm)
	if cured.is_empty() and shorter.is_empty():
		return _err(e, Langue.m("jeu.je_n_ai_aucun_mauvais_effet_a"))
	_take(e.cid, i, 1)
	_fx(e.pos + Vector2(0, -20), Langue.m("jeu.soigne") if shorter.is_empty() else Langue.m("jeu.pilule"), "heal")
	if not cured.is_empty():
		tell(e, Langue.m("jeu.la_pilule_soigne", [", ".join(cured)]), "ok")
	if not shorter.is_empty():
		tell(e, Langue.m("jeu.trop_fort_pour_cette_pilule_l", [", ".join(shorter)]), "warn")
	return ""


## Gele ou etourdi : ne bouge plus, n'attaque plus, ne lance plus de sort.
static func stunned(e: Ent) -> bool:
	return e.buffs.has("gel") or e.buffs.has("etourdi")


## Etat anormal donne par un coup de l'element el (sort, ou arme impregnee : mult < 1).
func _apply_status(a: Ent, t: Ent, el: String, dmg: float, mult: float) -> void:
	var et: Dictionary = RpgData.section("etats").get(el, {})
	if et.is_empty() or t.dead or not (t.kind == "mob" or t.kind == "pc"):
		return
	var keep := 1.0 - resist_of(t, el)
	if el == "glace" and (mult < 1.0 or a.kind == "mob"):
		# arme impregnee de glace : toujours ralenti (les sorts de glace ralentissent deja)
		var ral := float(et.get("ralenti_joueur" if t.kind == "pc" else "ralenti", 0.3)) * keep
		if not t.buffs.has("vitesse") or float(t.buffs["vitesse"][0]) > -ral:
			t.buffs["vitesse"] = [-ral, time + float(et.get("ralenti_duree", 3.0)), a.id, el, a.level]
	var odds := float(et.get("chance", 0.0)) * mult
	var roll := rng.randf()
	if roll >= odds * keep:
		if roll < odds:
			_fx(t.pos + Vector2(0, -34), Langue.m("jeu.resiste"), "miss")
		return
	var k := str(et["etat"])
	var dur := float(et.get("duree", 2.0))
	# [valeur, fin, qui, element, niveau] : le niveau (celui qui l'a donne) dit quelle pilule le soigne
	match k:
		"gel", "etourdi":
			if t.kind == "mob" and RpgData.section("etats").get("immunises", []).has(t.variant):
				return
			if t.buffs.has("resiste") or stunned(t):
				return
			t.buffs[k] = [1.0, time + dur, a.id, el, a.level]
			t.buffs["resiste"] = [0.0, time + dur + float(RpgData.section("etats").get("resistance", 3.0))]
			t.path = []
		"brulure":
			t.buffs[k] = [maxf(1.0, round(dmg * float(et.get("part", 0.15)))), time + dur, a.id, el, a.level]
		_:
			t.buffs[k] = [1.0, time + dur, a.id, el, a.level]
	_fx(t.pos + Vector2(0, -34), str(et.get("label", k)), "skill")
	if t.kind == "pc":
		tell(t, Langue.m("jeu.etat_subi", [et.get("label", k), BUFF_LABELS.get(k, k)]), "warn")


## Vitesse effective (bonus et ralentissements).
func speed_of(e: Ent) -> float:
	if is_riding(e):
		return (ents[e.cart] as Ent).speed
	var base := e.speed
	if e.horse > 0 and not e.dead:
		base *= float(RpgData.section("chevaux").get("cheval_%d" % e.horse, {}).get("vitesse", 1.0))
	if e.buffs.has("vitesse"):
		return base * maxf(0.2, 1.0 + float(e.buffs["vitesse"][0]))
	return base


## Rythme des coups d'un monstre ralenti (1 : normal). Un joueur ralenti marche moins vite, mais frappe comme avant.
static func attack_pace(e: Ent) -> float:
	if e.kind != "mob" or not e.buffs.has("vitesse"):
		return 1.0
	return clampf(1.0 + float(e.buffs["vitesse"][0]), 0.4, 1.0)


## Le poison retire une part de la vie : moins sur un monstre unique ou bien plus fort que celui qui l'a donne (regles).
func _poison_x(e: Ent, b: Array) -> float:
	if e.kind != "mob":
		return 1.0
	var src: Ent = ents.get(int(b[2])) if b.size() > 2 else null
	return RpgData.num("stats", "poison_unique" if e.variant == "unique" else "poison_x", 1.0) \
		* (ecart_degats(src.level, e.level) if src != null and src.kind == "pc" else 1.0)


## Effets temporaires : fin, poison, regeneration.
func _tick_buffs(e: Ent) -> void:
	for k in e.buffs.keys():
		if time >= float(e.buffs[k][1]) or e.dead:
			e.buffs.erase(k)
			if e.kind == "pc" and not e.dead and k != "resiste":
				tell(e, Langue.m("jeu.effet_termine", [BUFF_LABELS.get(k, k)]), "info")
			continue
		if (k == "poison" or k == "brulure") and _tick_n % 10 == 0:
			var dmg := maxf(1.0, round(e.hp_max * float(e.buffs[k][0]) * _poison_x(e, e.buffs[k]) if k == "poison" else float(e.buffs[k][0])))
			if e.kind == "pc":
				dmg = minf(dmg, maxf(0.0, e.hp - 1.0))   # le poison d'un duel ne met pas K.O.
			e.hp -= dmg
			_fx(e.pos, str(int(dmg)), "burn" if k == "brulure" else "hit")
			if e.kind == "mob":
				e.hit_at = time   # il sursaute, comme sous un coup
			if e.hp <= 0.0:
				var src: Ent = ents.get(int(e.buffs[k][2])) if (e.buffs[k] as Array).size() > 2 else null
				if src != null:
					e.dmg_by[src.id] = float(e.dmg_by.get(src.id, 0.0)) + dmg
				_die(e, src)
				return
		if k == "regen" and _tick_n % 10 == 0:
			e.hp = minf(e.hp_max, e.hp + e.hp_max * float(e.buffs[k][0]))


# ============================================================ simulation

func step() -> void:
	if paused:
		return
	time += DT
	_tick_n += 1
	_paths_left = 60
	_active = {}
	if _tick_n % 5 == 0 and not trades.is_empty():
		_check_trades()
	if _tick_n % 100 == 0 and not _demand.is_empty():
		for k in _demand.keys():
			_demand[k] = float(_demand[k]) * 0.97   # les comptoirs oublient peu a peu les grosses ventes
			if float(_demand[k]) < 0.01:
				_demand.erase(k)
	for cid in pc_of:
		var p := pc(cid)
		if p == null:
			continue
		var c := _sector_xy(p.sector)
		for dy in range(-ACTIVE_RANGE, ACTIVE_RANGE + 1):
			for dx in range(-ACTIVE_RANGE, ACTIVE_RANGE + 1):
				_active[Vector2i(c.x + dx, c.y + dy)] = true
	if vm != null:
		vm.tick()
	for e: Ent in ents.values():
		if not e.buffs.is_empty():
			_tick_buffs(e)
		if not e.coups.is_empty():
			_tick_coups(e)
		match e.kind:
			"pc":
				if (_tick_n + e.id) % RpgQuetes.PAS == 0:
					RpgQuetes.passage(self, e)
				_tick_pc(e)
			"npc":
				if e.owner != 0:
					RpgQuetes.suivre(self, e)
			"pet":
				if e.type.begins_with("transport_"):
					_tick_cart(e)
				else:
					_tick_pet(e)
			"mob":
				if e.dead or e.bandit_of != 0 or _active.has(_sector_xy(e.sector)) or not e.task.is_empty():
					_tick_mob(e)
			"drop":
				if time >= e.expire:
					_remove(e)
		if e.say_t > 0.0:
			e.say_t -= DT
			if e.say_t <= 0.0:
				e.say = ""
	while not fx.is_empty() and time - float(fx[0]["t"]) > 1.5:
		fx.pop_front()
	if not _dirty.is_empty():
		for cid in _dirty:
			if chars.has(cid) and store != null:
				var pe := pc(cid)
				if pe != null:
					_sync_char(pe)
				store.save_char(chars[cid])
		_dirty = {}
	if not guildes_sales.is_empty():
		RpgGuildes.garder(self)
	_save_t -= DT
	if _save_t <= 0.0:
		_save_t = AUTOSAVE
		save_all()


func _tick_pc(e: Ent) -> void:
	if e.dead:
		return
	e.cool = maxf(0.0, e.cool - DT)
	e.potion_cd = maxf(0.0, e.potion_cd - DT)
	if e.depart > 0.0:
		_tick_den(e)
	if e.retour > 0.0 and time >= e.retour:
		_home_go(e)
	if stunned(e):
		return   # gele ou etourdi
	if _tick_n % 20 == 0:
		var tw := town_at(e.pos)
		if tw != "" and str(chars[e.cid].get("ville_retour", "")) != tw:
			chars[e.cid]["ville_retour"] = tw
			tell(e, Langue.m("jeu.j_arrive_a", [str(map_town(tw).get("label", tw))]), "ok")
	# regeneration hors combat
	var st := map_section("stats")
	if time - e.fight_t > float(st.get("delai_hors_combat", 5.0)):
		# la vie ne remonte qu'avec les potions, les soins ou la mort ; le mana remonte doucement hors combat
		var town := 3.0 if in_town(e.pos) else 1.0
		e.hp = minf(e.hp_max, e.hp + e.hp_max * float(st.get("regen_vie", 0.0)) * DT * town)
		e.mp = minf(e.mp_max, e.mp + e.mp_max * float(st.get("regen_mana", 0.03)) * DT * town)
		if _tick_n % 10 == 0:
			_horse_regen(e, float(st.get("regen_mana", 0.03)) * DT * 10.0 * town)
	if time < e.occupe:
		return   # version 3D : le geste va a son bout avant la suite (marcher, se tourner, frapper)
	while not e.attend.is_empty():
		var q: Array = e.attend.pop_front()
		var qt: Ent = ents.get(int(q[1]))
		_cast_src = str(q[2])
		_cast(e, str(q[0]), qt if qt != null and not qt.dead else e)
		_cast_src = ""
		if time < e.occupe:
			return
	match str(e.task.get("k", "idle")):
		"move":
			if _walk(e, e.task["p"], 4.0):
				_end_task(e, true)
		"attack":
			var t: Ent = ents.get(int(e.task["t"]))
			if t == null or t.dead or not can_hit(e, t):
				_end_task(e, t != null and t.dead)
				return
			var casse := arme_cassee(e)
			if casse != "":
				_end_task(e, false, casse)
				return
			e.target = t.id
			_fight(e, t)
		"follow":
			var t: Ent = ents.get(int(e.task["t"]))
			if t == null or t.kind != "pc" or t.dead or t.pos.distance_to(e.pos) > FOLLOW_LOST:
				_end_task(e, false, Langue.m("jeu.j_ai_perdu_de_vue", [(t.name if t != null else Langue.m("jeu.ce_joueur"))]))
				return
			if e.pos.distance_to(t.pos) > 70.0:
				_walk(e, t.pos, 48.0)
			else:
				e.path = []
		"pickup":
			var t: Ent = ents.get(int(e.task["t"]))
			if t == null or t.kind != "drop":
				_end_task(e, false, Langue.m("jeu.l_objet_n_est_plus_la"))
				return
			if _walk(e, t.pos, PICK_DIST - 8.0):
				var err := _pickup(e, t)
				_end_task(e, err == "", err)
		"skill":
			if e.task.has("lance"):   # version 3D : le geste est fini
				_end_task(e, true)
				return
			var sid := str(e.task["s"])
			var t: Ent = ents.get(int(e.task.get("t", 0)))
			if t == null or t.dead:
				_end_task(e, false, Langue.m("jeu.ma_cible_a_disparu"))
				return
			var reach := skill_range(e, sid)
			if e.pos.distance_to(t.pos) > reach + 10.0:
				_walk(e, t.pos, reach - 4.0)
				return
			e.path = []
			if e.cool > 0.0:
				return
			var err := _cast(e, sid, t)
			if err == "" and time < e.occupe:
				e.task["lance"] = true
				return
			_end_task(e, err == "", err)
		"ride":
			var cart: Ent = ents.get(e.cart)
			if cart == null:
				_end_task(e, false, Langue.m("jeu.je_n_ai_plus_de_transport"))
				return
			if _walk(e, cart.pos, 45.0):
				e.riding = true
				_end_task(e, true)
		"talk":
			var t: Ent = ents.get(int(e.task["t"]))
			if t == null:
				_end_task(e, false)
				return
			var distance := NEAR_NPC - 20.0 if _npc_reachable(e, t) else 4.0
			if _walk(e, t.pos, distance) and _npc_reachable(e, t):
				_talk(e, t)
				_end_task(e, true)


## Cible impossible a atteindre : la tache s'arrete et les programmes l'evitent 30 s.
func _give_up(e: Ent) -> void:
	var tid := int(e.task.get("t", 0))
	if tid != 0:
		if not unreachable.has(e.cid):
			unreachable[e.cid] = {}
		unreachable[e.cid][tid] = time + 30.0
	_end_task(e, false, Langue.m("jeu.je_ne_peux_pas_aller_la_bas"))


func is_unreachable(cid: String, id: int) -> bool:
	return time < float(unreachable.get(cid, {}).get(id, -1.0))


func _end_task(e: Ent, ok: bool, why := "") -> void:
	var was := str(e.task.get("k", "idle"))
	e.task = {"k": "idle"}
	e.path = []
	if not ok and why != "" and e.kind == "pc":
		tell(e, why, "warn")
	if e.kind == "pc" and vm != null and was != "idle":
		vm.on_task_end(e, was, ok)


## Avance vers p. Renvoie vrai une fois arrive (a moins de arrive pixels).
func _walk(e: Ent, p: Vector2, arrive: float) -> bool:
	if e.pos.distance_to(p) <= arrive:
		e.path = []
		return true
	# joueur bloque (eau, obstacle) : s'il ne se rapproche plus pendant 4 s, il abandonne
	if e.kind == "pc" and str(e.task.get("k", "")) in ["move", "pickup", "attack", "skill", "talk"]:
		var dist := e.pos.distance_to(p)
		if time - float(e.task.get("_walk_t", -99.0)) > 0.5:
			e.task.erase("_best")   # nouvelle marche (ex. le monstre s'est eloigne en plein combat) : on repart de zero
		e.task["_walk_t"] = time
		if dist < float(e.task.get("_best", INF)) - tile * 0.5 or not e.task.has("_best"):
			e.task["_best"] = dist
			e.task["_best_t"] = time
		elif time - float(e.task.get("_best_t", time)) > 4.0:
			_give_up(e)
			return false
	var mob := e.kind == "mob"
	var need: bool = e.path.is_empty() or e.task.get("_dest", Vector2.INF) != p
	# Au clavier ou souris enfoncée, on change de direction sans arrêt : tout près, il repart aussitôt. Seul un long calcul attend son tour.
	if need and time < e.repath_t and not mob and not e.task.has("_dest") and e.pos.distance_to(p) < 24 * tile:
		var court := find_path(e.pos, p, false, 600)
		if not court.is_empty():
			e.task["_dest"] = p
			e.path = court
			need = false
	if need and time < e.repath_t and e.path.is_empty():
		return false
	if need and time >= e.repath_t:
		e.task["_dest"] = p
		e.repath_t = time + 0.5
		if _paths_left <= 0:
			return false
		_paths_left -= 1
		e.path = find_path(e.pos, p, mob)
		if e.path.is_empty():
			if e.pos.distance_to(p) < tile * 1.5:
				return true
			e.task["_fail"] = int(e.task.get("_fail", 0)) + 1
			if int(e.task["_fail"]) > 4 and e.kind == "pc":
				_end_task(e, false, Langue.m("jeu.je_ne_peux_pas_aller_la_bas_2"))
			return false
	var nxt: Vector2 = e.path[0]
	var delta := nxt - e.pos
	var d := delta.length()
	var stepd := speed_of(e) * DT
	if d <= stepd:
		e.pos = nxt
		e.path.pop_front()
	else:
		e.pos += delta / d * stepd
	if d > 0.001:
		_face(e, delta)
		e.moved_at = time
	_regrid(e)
	return e.pos.distance_to(p) <= arrive


func _face(e: Ent, offset: Vector2) -> void:
	if offset.length_squared() < 0.001:
		return
	e.direction = offset.normalized()
	if absf(e.direction.x) > 0.2:
		e.facing = signf(e.direction.x)


func _start_action(e: Ent, action: Action, target: Vector2, skill := "") -> void:
	e.action = action
	e.action_at = time
	e.action_skill = skill
	e.geste = []
	_face(e, target - e.pos)


func _fight(e: Ent, t: Ent) -> void:
	var st := stats_of(e)
	var reach := float(st["portee"]) + 14.0
	if e.pos.distance_to(t.pos) > reach:
		_walk(e, t.pos, reach - 6.0)
		return
	e.path = []
	if e.cool > 0.0:
		_face(e, t.pos - e.pos)
		return
	e.cool = float(st["cadence"]) / attack_pace(e)
	_start_action(e, Action.ATTACK, t.pos)
	# coup simple : l'attaque magique ne compte que pour un baton ou un sceptre (et les monstres)
	var mag := float(st["mag"]) if st.get("coup_magique", true) else 0.0
	var g := _geste(e, t)
	if g.is_empty():
		_hit(e, t, float(st["phys"]), mag)
		return
	var vol := _vol(e, t)
	e.geste.append_array([t.id, snappedf(vol, 0.01)])
	_planifier(e, float(g[0]), vol, _coup.bind(e.id, t.id, float(st["phys"]), mag, 0.0, "", str(e.task.get("src", ""))))


# ------------------------------------------------------------ les gestes de la version 3D
# Dans Rare Earth Road Online, un coup part quand le geste touche, pas quand il commence : la vie, la mort, l'XP, le butin,
# le familier et la cible suivante attendent donc ce moment. Le jeu 2D n'a pas de geste : chez lui, tout est immediat.

const VOL_FLECHE := 45.0           # metres par seconde (une case : 2 m)
const VOL_BOULE := 22.0
const VOL_SORT := 0.22             # secondes
const VOL_PLUIE := 0.65

## Quand porte chaque coup de l'action (s, depuis son debut). [] : tout de suite (jeu 2D). sid "" : un coup simple.
func _geste(e: Ent, t: Ent, sid := "") -> Array:
	var tables := RpgData.section("gestes")
	if tables.is_empty():
		return []
	if e.kind == "mob":
		var vu: Ent = ents.get(t.owner) if t.kind == "pet" else t
		if vu == null or not vue_3d.has(vu.cid):
			return []
		return [float(tables["monstres"].get("bandit" if e.type.begins_with("bandit_") else e.type, 0.3))]
	if not vue_3d.has(e.cid):
		return []
	var arme := str(e.st.get("arme", ""))
	if arme == "":
		arme = "mains"
	var nom := sid
	if sid == "":
		e.alterne = 2 if e.alterne == 1 else 1
		nom = "coup_arc" if arme == "arc" else "coup_%s_%d" % [arme, e.alterne]
	elif tables["heros"].has(sid + "@" + arme):
		nom = sid + "@" + arme
	e.geste = [nom]
	if e.horse > 0 or is_riding(e):   # assis : les mouvements simples
		var d := RpgData.skill(sid) if sid != "" else {}
		if sid != "" and e.action != Action.ATTACK:
			arme = "sort_zone" if str(d.get("type", "")) == "zone" else ("sort_baton" if arme == "baton" else "sort")
		return [float(tables["selle"].get(arme, 0.4))]
	return tables["heros"].get(nom, [0.4])


## Le temps que met la fleche, la boule du baton ou le sort pour arriver.
func _vol(e: Ent, t: Ent, sid := "") -> float:
	var m := e.pos.distance_to(t.pos) / (tile * 0.5)
	if sid == "":
		match str(e.st.get("arme", "")) if e.kind == "pc" else "":
			"arc": return m / VOL_FLECHE
			"baton", "sceptre": return m / VOL_BOULE
		return 0.0
	var d := RpgData.skill(sid)
	var ty := str(d.get("type", ""))
	if str(d.get("arbre", "")) == "archerie":
		return VOL_PLUIE if ty == "zone" else m / VOL_FLECHE
	if not bool(d.get("magique", false)) or not ty in ["attaque", "multi"] or sid == "pic_pierre":
		return 0.0
	return VOL_SORT if str(d.get("arbre", "")) != "foudre" or sid == "foudre_boule" else 0.0


## Un coup qui part dans `depart` secondes et arrive `vol` secondes plus tard ; le geste retient jusqu'au depart.
func _planifier(e: Ent, depart: float, vol: float, quoi: Callable) -> void:
	e.coups.append([time + depart, time + depart + vol, quoi])
	e.occupe = maxf(e.occupe, time + depart + 0.15)
	e.cool = maxf(e.cool, depart + vol + 0.1)


func _tick_coups(e: Ent) -> void:
	if e.dead:
		e.coups = []
		e.occupe = 0.0
		return
	if stunned(e):   # fige : son geste s'arrete avec lui, et reprend apres ; ce qui vole deja arrive
		for c in e.coups:
			if float(c[0]) > time:
				c[0] = float(c[0]) + DT
				c[1] = float(c[1]) + DT
		if e.occupe > time:
			e.occupe += DT
	var i := 0
	while i < e.coups.size():
		var c: Array = e.coups[i]
		if time < float(c[1]) - DT * 0.5:
			i += 1
			continue
		e.coups.remove_at(i)
		_cale = true
		(c[2] as Callable).call()
		_cale = false

var _cale := false                 # le coup en cours est donne au moment du geste (l'ecran n'a rien a attendre)


## Le coup est-il encore possible quand il arrive ?
func _porte(e: Ent, t: Ent) -> bool:
	if e == null or t == null or t.dead or e.pos.distance_to(t.pos) > 900.0:
		return false
	return not in_town(t.pos) if e.kind == "mob" else can_hit(e, t)


func _coup(eid: int, tid: int, phys: float, mag: float, slow: float, el: String, src: String) -> void:
	var e: Ent = ents.get(eid)
	var t: Ent = ents.get(tid)
	if not _porte(e, t):
		return
	_cast_src = src
	_skill_hit(e, t, phys, mag, slow, el)
	_cast_src = ""


## Une attaque de competence, coup par coup, au rythme de son geste.
func _cast_geste(e: Ent, t: Ent, sid: String, d: Dictionary, rank: int, phys: float, mag: float, slow: float, el: String, g: Array) -> void:
	var ty := str(d["type"])
	var src := "prog" if str(e.task.get("src", "")) == "prog" or _cast_src == "prog" else ""
	var origin := e.pos
	var vol := _vol(e, t, sid)
	var vises: Array = [t]
	var links := PackedVector2Array()
	e.geste.append_array([t.id if t != e else 0, snappedf(vol, 0.01)])
	if ty == "elan":
		_bondir(e, t)
	elif ty == "multi":
		vises = _vises(t, d)
		for v: Ent in vises:
			if bool(d.get("magique", false)) and (links.is_empty() or links[-1] != v.pos):
				links.append(v.pos)
	var ou := [t.pos]   # ou tombe la competence, connu quand elle part
	var eid := e.id
	var tid := t.id
	var nom := str(d["label"]) + (" %d" % rank if rank > 1 else "")
	_planifier(e, float(g[0]), 0.0, func() -> void:
		var moi: Ent = ents.get(eid)
		var lui: Ent = ents.get(tid)
		if moi == null:
			return
		ou[0] = moi.pos if ty == "elan" or lui == null and tid == eid else (lui.pos if lui != null else ou[0])
		_skill_fx(str(d.get("fx", sid)), nom, origin, ou[0], tid if ty == "debuff" else 0, links)
		fx.back()["skill"]["sid"] = sid
		fx.back()["cale"] = true)
	if ty == "zone":
		_planifier(e, float(g[0]), vol, func() -> void:
			var moi: Ent = ents.get(eid)
			if moi != null:
				_cast_src = src
				_zone(moi, ou[0], d, phys, mag, slow, el)
				_cast_src = "")
	elif ty == "debuff":
		_planifier(e, float(g[0]), vol, func() -> void:
			_coup(eid, tid, phys, mag, 0.0, el, src)
			var lui: Ent = ents.get(tid)
			if _porte(ents.get(eid), lui):
				_affaiblir(ents[eid], lui, d, rank))
	else:
		for i in vises.size():
			var quand := float(g[mini(i, g.size() - 1)]) + 0.1 * maxi(0, i - g.size() + 1)
			_planifier(e, quand, vol, _coup.bind(eid, (vises[i] as Ent).id, phys, mag, slow, el, src))
	e.occupe = maxf(e.occupe, time + float(g.back()) + 0.15)
	e.cool = maxf(e.cool, float(g.back()) + 0.3)


func _bondir(e: Ent, t: Ent) -> void:
	var dest := t.pos - (t.pos - e.pos).normalized() * 28.0
	if passable(tile_of(dest)):
		e.pos = dest
		_regrid(e)


## Qui recoit chaque coup d'une competence a plusieurs coups : la magie passe d'un monstre a l'autre.
func _vises(t: Ent, d: Dictionary) -> Array:
	var n := int(d.get("coups", 2))
	var victims: Array = [t]
	if bool(d.get("magique", false)):
		for o: Ent in near_ents(t.pos, 1):
			if victims.size() >= n:
				break
			if o.kind == "mob" and not o.dead and o != t and o.pos.distance_to(t.pos) < 160.0:
				victims.append(o)
	var out: Array = []
	for i in n:
		out.append(victims[i % victims.size()])
	return out


func _zone(e: Ent, center: Vector2, d: Dictionary, phys: float, mag: float, slow: float, el: String) -> void:
	var r := float(d.get("rayon", 90))
	for o: Ent in near_ents(center, 1):
		if (o.kind == "mob" or is_duel(e, o)) and not o.dead and o.pos.distance_to(center) <= r and not (in_town(o.pos) and o.kind == "mob"):
			_skill_hit(e, o, phys, mag, slow, el)


func _affaiblir(e: Ent, t: Ent, d: Dictionary, rank: int) -> void:
	var keep := 1.0 - (resist_of(t, "poison") if str(d["stat"]) == "poison" else 0.0)
	t.buffs[str(d["stat"])] = [float(d["bonus"]) * rank_effect(rank) * keep, time + float(d["duree"]), e.id]


## Un coup de a sur t. Renvoie les degats infliges.
## Ce qui reste des degats d'un joueur sur un monstre de bien plus haut niveau que lui (1 : tout).
static func ecart_degats(lvl: int, mob: int) -> float:
	var trop := mob - lvl - int(RpgData.num("stats", "ecart_degats_libre", 5))
	return 1.0 if trop <= 0 else clampf(1.0 - RpgData.num("stats", "ecart_degats", 0.0) * trop, RpgData.num("stats", "ecart_degats_min", 0.1), 1.0)


func _hit(a: Ent, t: Ent, phys: float, mag: float) -> float:
	var n := fx.size()
	var dmg := _hit_do(a, t, phys, mag)
	if a.kind == "pc" and str(a.st.get("arme", "")) == "arc":   # une fleche : l'ecran joue son bruit, pas celui d'une epee
		for i in range(n, fx.size()):
			if str(fx[i]["k"]) in ["hit", "crit", "hurt", "miss"]:
				fx[i]["arc"] = true
	if _cale:   # donne au moment du geste : l'ecran sait qui frappe qui, et n'attend rien
		for i in range(n, fx.size()):
			if str(fx[i]["k"]) in ["hit", "crit", "hurt", "miss"]:
				fx[i].merge({"cale": true, "a": a.id, "v": t.id})
	return dmg


func _hit_do(a: Ent, t: Ent, phys: float, mag: float) -> float:
	if t.dead:
		return 0.0
	var sa := stats_of(a)
	var sd := stats_of(t)
	a.fight_t = time
	t.fight_t = time
	if t.kind == "pc":
		attacked_at[t.cid] = time   # même esquivé ou bloqué : pas de parchemin de retour tout de suite
	if t.kind != "mob" and not is_duel(a, t):
		if t.hit_by.size() > 20:
			t.hit_by.clear()
		t.hit_by[a.id] = time
	var dodge_rate := dodge_chance(float(sd["esquive"]), float(sd.get("parade", 0.0)), float(sa.get("taux_attaque", 1.0)))
	var dodge_roll := rng.randf()
	if dodge_roll < dodge_rate:
		_fx(t.pos, Langue.m("jeu.esquive"), "miss")
		_passive_combat_fx(t, "pas_chasseur", "esquive", dodge_roll, dodge_rate,
			parry_ratio(float(sd.get("parade", 0.0)), float(sa.get("taux_attaque", 1.0))))
		return 0.0
	if rng.randf() < float(sd["blocage"]):
		_fx(t.pos, Langue.m("jeu.bloque"), "miss")
		return 0.0
	var lvl_a := float(a.level)
	var tenue := RpgData.num("stats", "defense_a", 40.0) + lvl_a * RpgData.num("stats", "defense_b", 8.0)
	var red_p := float(sd["def_phys"]) / (float(sd["def_phys"]) + tenue)
	var red_m := float(sd["def_mag"]) / (float(sd["def_mag"]) + tenue)
	# absorption des bijoux (en %), puis protection des armures
	var abs_p := float(sd.get("abs_phys", 0.0)) / 100.0
	var abs_m := float(sd.get("abs_mag", 0.0)) / 100.0
	if a.kind == "pc" and phys > 0.0 and a.buffs.has("impregnation") and chars.has(a.cid):
		# impregnation : chaque coup d'arme ajoute des degats magiques de l'element
		mag += float(a.buffs["impregnation"][0]) * (float(sa["mag"]) + float(sa.get("int", 0.0)) * 0.8 + a.level * 3.0)
	var dmg := (phys * (1.0 - red_p) * (1.0 - abs_p) + mag * (1.0 - red_m) * (1.0 - abs_m)) * rng.randf_range(0.9, 1.1)
	if a.kind == "pc" and t.kind == "mob":
		dmg *= ecart_degats(a.level, t.level)
	if a.kind == "pc" and job_of(a.cid) == "chasseur" and suited(a) and (t.bandit_of != 0 or (t.kind == "pc" and job_of(t.cid) == "voleur")):
		dmg *= 1.0 + job_bonus(a.cid)   # le chasseur frappe plus fort les voleurs et les bandits
	var crit_keep := 1.0 - float(sd.get("crit_parade", 0.0)) / 100.0   # bouclier : resistance aux coups critiques
	var critical_rate := float(sa["critique"]) * crit_keep
	var roll := rng.randf()
	var crit := roll < critical_rate
	if crit:
		dmg *= RpgData.num("stats", "critique_x", 2.0)
		_passive_combat_fx(a, "oeil_aigle", "critique", roll, critical_rate, crit_keep)
	dmg = maxf(1.0, round(dmg))
	t.hit_at = time
	if a.kind == "pc" and t.kind == "pc" and is_duel(a, t):
		t.hp -= dmg
		_fx(t.pos, str(int(dmg)), "hurt")
		if t.hp <= 1.0:
			t.hp = 1.0
			_duel_end(t.cid, a.cid)
		return dmg
	if a.kind == "pc" and t.kind != "mob":
		_prot.erase(a.cid)   # celui qui attaque un joueur ou un transport perd sa protection
	if t.kind == "pet":
		_cart_hit(t, a)
	if t.kind == "pc" and t.horse > 0 and not is_riding(t):
		# à cheval : le cheval prend le coup (le cavalier ne perd pas de vie)
		_horse_hurt(t, dmg)
		_fx(t.pos, ("%d !" % int(dmg)) if crit else str(int(dmg)), "hit")
		if vm != null:
			vm.on_attacked(t, a)
		return dmg
	t.hp -= dmg
	t.dmg_by[a.id] = float(t.dmg_by.get(a.id, 0.0)) + dmg
	if a.kind == "pc" and phys > 0.0 and a.buffs.has("impregnation") and (a.buffs["impregnation"] as Array).size() > 3:
		_apply_status(a, t, str(a.buffs["impregnation"][3]), dmg, float(RpgData.section("etats").get("impregnation", 0.5)))
	if a.kind == "mob" and t.kind == "pc":
		var mm := _mob_status_mult(a)
		if mm > 0.0:
			_apply_status(a, t, str(RpgData.monster(a.type).get("element", "")), dmg, mm)
	_fx(t.pos, ("%d !" % int(dmg)) if crit else str(int(dmg)), "crit" if crit else ("hurt" if t.kind == "pc" else "hit"))
	if a.kind == "pc":
		_wear(a, "arme", 0.05)
	if t.kind == "pc":
		_wear(t, "", 0.03)
	if t.kind == "mob" and t.target == 0:
		t.target = a.id
		_call_pack(t, a)
	if t.kind == "pc" and vm != null:
		vm.on_attacked(t, a)
	if t.hp <= 0.0:
		_die(t, a)
	return dmg


func _call_pack(m: Ent, attacker: Ent) -> void:
	if str(RpgData.monster(m.type).get("comportement", "")) != "collectif":
		return
	for o: Ent in near_ents(m.pos, 1):
		if o.kind == "mob" and o.type == m.type and not o.dead and o.target == 0 and o.pos.distance_to(m.pos) < 260.0:
			o.target = attacker.id


## Usure des equipements.
func _wear(e: Ent, slot: String, amount: float) -> void:
	var c: Dictionary = chars.get(e.cid, {})
	var eq: Dictionary = c.get("eq", {})
	var slots: Array = [slot] if slot != "" else eq.keys()
	if slot == "" and not slots.is_empty():
		slots = [slots[rng.randi() % slots.size()]]
	for s in slots:
		if not eq.has(s):
			continue
		var o: Dictionary = eq[s]
		if not RpgData.item(str(o["id"])).has("durabilite"):
			continue
		var before := float(o.get("dur", 0.0))
		o["dur"] = maxf(0.0, before - amount)
		if before > 0.0 and float(o["dur"]) <= 0.0:
			_derive(e)
			tell(e, Langue.m("jeu.mon_equipement_est_casse_il", [RpgData.item_name(o)]), "warn")
		elif before >= 10.0 and float(o["dur"]) < 10.0:
			tell(e, Langue.m("jeu.mon_equipement_doit_etre_repare"), "warn")
			if vm != null:
				vm.fire(e, "ev_worn", {})


func _die(t: Ent, killer: Ent) -> void:
	t.dead = true
	t.fallen_at = time
	t.coups = []
	t.attend = []
	t.occupe = 0.0
	t.hp = 0.0
	t.path = []
	t.task = {}
	if t.depart > 0.0:
		_den_cancel(t, Langue.m("jeu.je_suis_k_o_le_parchemin_de"))
	if t.retour > 0.0:
		_home_cancel(t, Langue.m("jeu.je_suis_k_o_parchemin_de_retour"))
	if t.kind == "pet":
		_cart_destroyed(t, killer)
		return
	if t.kind == "pc" and t.horse > 0:
		_horse_lose(t, true)   # K.O. à cheval (poison, brûlure) : le cheval est perdu aussi
	if t.kind == "mob":
		t.dead_t = float(RpgData.monster(t.type).get("reapparition", 20.0))
		_reward(t, killer)
		if t.bandit_of != 0 and killer != null and killer.kind == "pc" and suited(killer) and job_of(killer.cid) == "chasseur":
			_job_points(killer, t.level * 10)
		_loot(t)
		if t.caisses > 0:
			RpgQuetes.caisses(self, t, killer)
		_drop_aggro(t.id)
	elif t.kind == "pc":
		var c: Dictionary = chars[t.cid]
		c["stats"]["morts"] = int(c["stats"].get("morts", 0)) + 1
		noter(t.cid, "ko")
		if killer != null and killer.kind == "pc":
			# K.O. de metier : pas de perte d'XP, et quelques minutes de protection
			_prot[t.cid] = time + RpgData.num("commerce", "protection", 120.0)
			tell(t, Langue.m("jeu.m_a_mis_k_o_pas_de", [killer.name, int(RpgData.num("commerce", "protection", 120.0))]), "bad")
			tell(killer, Langue.m("jeu.j_ai_mis_k_o", [t.name]), "ok")
			if job_of(killer.cid) == "chasseur" and job_of(t.cid) == "voleur":
				_job_points(killer, 50 * int(c["niveau"]))
		else:
			var lost := int(RpgData.xp_need(RpgData.niveau_vu(c)) * RpgData.num("progression", "mort_perte_xp", 0.02))
			c["xp"] = maxi(0, int(c["xp"]) - lost)
			tell(t, Langue.m("jeu.je_suis_k_o_xp_clique_sur", [lost]), "bad")
		_drop_aggro(t.id)
		if vm != null:
			vm.fire(t, "ev_dead", {})


func _drop_aggro(id: int) -> void:
	for e: Ent in ents.values():
		if e.kind == "mob" and e.target == id:
			e.target = 0
		if e.kind == "pc" and e.task.get("t", 0) == id and str(e.task.get("k", "")) == "attack":
			_end_task(e, true)


## Ce que vaut l'XP d'un monstre pour un personnage de ce niveau : moins s'il est trop faible pour lui, plus s'il est plus fort.
static func xp_ecart(lvl: int, mob: int) -> float:
	var p := RpgData.section("progression")
	var libre := int(p.get("ecart_libre", 3))
	var mult := 1.0
	if lvl - mob > libre:
		mult = clampf(1.0 - float(p.get("ecart_malus", 0.1)) * (lvl - mob - libre), 0.1, 1.0)
	elif lvl - mob < -libre:
		mult = float(p.get("fort_x", 1.5))   # monstre bien plus fort : bonus plafonne
	return mult * trop_fort(lvl, mob)


## Part de l'XP qu'on touche sur un monstre beaucoup trop fort pour soi (1 : tout) : personne ne monte en suivant plus grand que lui.
static func trop_fort(lvl: int, mob: int) -> float:
	var trop := mob - lvl - int(RpgData.num("progression", "fort_seuil", 10))
	return 1.0 if trop <= 0 else clampf(1.0 - RpgData.num("progression", "fort_malus", 0.0) * trop, 0.05, 1.0)


## XP et SP : partages entre les personnages qui ont frappe, selon les degats. En groupe, chacun touche sa part de ce qu'il aurait
## gagne seul : le niveau des autres ne compte pas.
func _reward(m: Ent, killer: Ent) -> void:
	var d := RpgData.monster(m.type)
	var v: Dictionary = RpgData.section("variantes").get(m.variant, {})
	var base := float(RpgData.xp_mob(m.level)) * float(v.get("xp", 1.0))
	var total := 0.0
	for id in m.dmg_by:
		total += float(m.dmg_by[id])
	for id in m.dmg_by:
		var e: Ent = ents.get(id)
		if e == null or e.kind != "pc":
			continue
		var c: Dictionary = chars[e.cid]
		var share := float(m.dmg_by[id]) / maxf(1.0, total)
		var brut := base * share * float(rules_mult["xp"])
		c["stats"]["monstres"] = int(c["stats"].get("monstres", 0)) + 1
		noter(e.cid, "monstres")
		noter(e.cid, "mo:" + m.type)
		var mates := party_near(e, FULL_RANGE if is_full_share(e.cid) else PARTY_RANGE)
		if mates.size() > 1:
			# groupe : l'XP est partagee, avec un bonus de 10 % par membre en plus
			var each := brut * (1.0 + 0.1 * (mates.size() - 1)) / mates.size()
			for o: Ent in mates:
				var vaut := each * xp_ecart(o.level, m.level)   # chacun selon son niveau et son ecart de maitrise
				var ec := RpgData.effet_ecart(chars[o.cid])
				var part := int(round(vaut * float(ec[0])))
				_fx(o.pos + Vector2(0, -64), Langue.m("jeu.xp", [part]), "xp")
				log_to(o.cid, Langue.m("jeu.xp_en_groupe", [part, RpgData.label(m.type)]), "ok")
				gain_xp(o, part, RpgData.sp_pour(chars[o.cid], vaut) * float(ec[1]) * float(rules_mult["sp"]))
				if o != e:
					_quest_kill(o, m, false)
		else:
			var vaut := brut * xp_ecart(e.level, m.level)
			var ec := RpgData.effet_ecart(c)
			var xp := int(round(vaut * float(ec[0])))
			var sp := RpgData.sp_pour(c, vaut) * float(ec[1]) * float(rules_mult["sp"])
			_fx(e.pos + Vector2(0, -64), Langue.m("jeu.xp", [xp]), "xp")
			log_to(e.cid, Langue.m("jeu.xp_2", [xp, RpgData.label(m.type)]), "ok")
			gain_xp(e, xp, sp)
		_quest_kill(e, m, e == killer)
		if vm != null:
			vm.fire(e, "ev_kill", {"id": m.id, "type": m.type})
	if d.get("unique", false) and killer != null:
		_announce(Langue.m("jeu.a_vaincu", [killer.name, m.name]))


## Un monstre donne 1,3 SP par exemple : ce qui depasse est garde (« sp_part ») pour les suivants.
func gain_xp(e: Ent, xp: int, sp: float) -> void:
	var c: Dictionary = chars[e.cid]
	var en_tout := float(c.get("sp_part", 0.0)) + sp
	var entiers := floori(en_tout + 0.000001)
	c["sp_part"] = maxf(0.0, en_tout - entiers)
	c["sp"] = int(c["sp"]) + entiers
	c["xp"] = int(c["xp"]) + xp
	noter(e.cid, "xp", xp)
	noter(e.cid, "sp", entiers)
	RpgGuildes.xp_gagnee(self, e, xp)
	var maxl := int(RpgData.num("progression", "niveau_max", 100))
	while true:
		var need := maxi(1, RpgData.xp_need(RpgData.niveau_vu(c)))
		if int(c["xp"]) < need:
			break
		c["xp"] = int(c["xp"]) - need
		var plus := int(c["niveau"]) >= maxl   # au-dela du maximum : le niveau est compte et affiche, sans rien donner de plus
		if plus:
			c["niveaux_plus"] = int(c.get("niveaux_plus", 0)) + 1
		else:
			c["niveau"] = int(c["niveau"]) + 1
			c["points"] = int(c["points"]) + int(RpgData.num("progression", "points_par_niveau", 3))
		noter(e.cid, "niveaux")
		_dirty[e.cid] = true
		_derive(e)
		e.hp = e.hp_max
		e.mp = e.mp_max
		var bravo := Langue.m("jeu.niveau", [RpgData.niveau_txt(RpgData.niveau_vu(c))])
		_fx(e.pos + Vector2(0, -46), bravo, "level")
		tell(e, bravo if plus else Langue.m("jeu.niveau_j_ai_points_a_repartir", [int(c["niveau"]), int(c["points"])]), "ok")
		if vm != null:
			vm.fire(e, "ev_level", {})


func _loot(m: Ent) -> void:
	var d := RpgData.monster(m.type)
	var v: Dictionary = RpgData.section("variantes").get(m.variant, {})
	var bm := float(v.get("butin", 1.0)) * float(rules_mult["butin"])
	var tx := RpgData.num("butin", "essai_x", 1.0)   # essais : chances de butin et de sceaux multipliees (pas l'or)
	var best := ""
	var best_d := -1.0
	for id in m.dmg_by:
		var e: Ent = ents.get(id)
		if e != null and e.kind == "pc" and float(m.dmg_by[id]) > best_d:
			best_d = float(m.dmg_by[id])
			best = e.cid
	var gold := int(round(float(RpgData.num("butin", "or_par_niveau", 3)) * m.level * rng.randf_range(0.5, 1.5) * bm * float(rules_mult["or"])))
	if gold > 0:
		_drop(m.pos, {"id": "or", "q": gold}, best)
	for row in d.get("butin", []):
		if rng.randf() < minf(1.0, float(row[1]) * bm * tx):
			var it := {"id": str(row[0]), "q": 1, "plus": 0, "rar": 0}
			var idf := RpgData.item(str(row[0]))
			if str(idf.get("type", "")) in ["arme", "armure", "bijou"]:
				# equipement : n'importe quelle arme, armure ou bijou du meme degre (pas toujours la meme piece)
				var pool := equip_pool(int(idf.get("degre", 1)))
				if not pool.is_empty():
					it["id"] = str(pool[rng.randi_range(0, pool.size() - 1)])
					idf = RpgData.item(str(it["id"]))
				# objet de monstre : sceau (regles "butin"), deja ameliore parfois, et des options
				# (Normal 1 ou 2, Etoile 2 ou 3, Lune 3 ou 4, Soleil 4 ou 5)
				var bt := RpgData.section("butin")
				var sc: Dictionary = bt.get("sceau_chance", {})
				var r := rng.randf() / float((bt.get("sceau_x", {}) as Dictionary).get(m.variant, 1.0)) / tx
				var sun := float(sc.get("soleil", 0.0002))
				var moon := sun + float(sc.get("lune", 0.0007))
				it["rar"] = 3 if r < sun else (2 if r < moon else (1 if r < moon + float(sc.get("etoile", 0.004)) else 0))
				var pc: Array = bt.get("plus_chance", [])
				var pr := rng.randf()
				var acc := 0.0
				for i in range(pc.size() - 1, -1, -1):
					acc += float(pc[i])
					if pr < acc:
						it["plus"] = i + 1
						break
				if m.variant in ["geant", "unique"] and int(it["plus"]) > 0:
					it["plus"] = int(it["plus"]) + 1
				var nopt := int(it["rar"]) + 1 + (1 if rng.randf() < float(bt.get("option_en_plus", 0.0)) else 0)
				roll_options(it, nopt, rng)
				it["bs"] = roll_base(idf, int(it["rar"]), rng)
			if idf.has("durabilite"):
				it["dur"] = max_dur(it)
			_drop(m.pos, it, best)
	# tablette d'attribut (rare ; presque sure sur un monstre unique)
	var alc := RpgData.section("alchimie")
	if rng.randf() < float(alc.get("tablette_chance_boss" if d.get("unique", false) else "tablette_chance", 0.0)) * bm * tx:
		var keys: Array = RpgData.section("options").keys()
		_drop(m.pos, {"id": "tablette_" + str(keys[rng.randi_range(0, keys.size() - 1)]), "q": 1, "plus": 0, "rar": 0}, best)


static var _equip_pools := {}

## Tous les equipements (armes, armures, bijoux) d'un degre.
static func equip_pool(deg: int) -> Array:
	if not _equip_pools.has(deg):
		var out: Array = []
		var objs: Dictionary = RpgData.section("objets")
		for k in objs:
			var o: Dictionary = objs[k]
			if str(o.get("type", "")) in ["arme", "armure", "bijou"] and int(o.get("degre", 0)) == deg:
				out.append(str(k))
		_equip_pools[deg] = out
	return _equip_pools[deg]


func _drop(p: Vector2, it: Dictionary, prio: String) -> void:
	var a := rng.randf() * TAU
	var at := p + Vector2(cos(a), sin(a)) * rng.randf_range(6, 26)
	if not passable(tile_of(at), false):
		# pas d'objet dans l'eau ou dans un mur : sur la case libre la plus proche
		var q := _nearest_free(tile_of(at), false)
		if q.x >= 0:
			at = _center(q)
	var e := _new_ent("drop", str(it["id"]), at)
	e.item = it
	e.ne = time
	e.prio = prio
	e.prio_t = time + RpgData.num("butin", "priorite", 15.0)
	e.expire = time + (RpgData.num("commerce", "duree_caisses", 1200.0) if is_goods(str(it["id"])) else RpgData.num("butin", "duree_sol", 90.0))
	if vm != null and prio != "":
		var o := pc(prio)
		if o != null:
			vm.fire(o, "ev_drop", {"id": e.id})


func _tick_mob(m: Ent) -> void:
	if m.dead:
		m.dead_t -= DT
		if m.dead_t <= 0.0:
			var zi := m.zone
			_remove(m)
			if zi >= 0:
				zones[zi]["vivants"] = int(zones[zi]["vivants"]) - 1
				_spawn_mob(zi)
		return
	m.cool = maxf(0.0, m.cool - DT)
	if stunned(m):
		return   # gele ou etourdi : ne bouge plus, n'attaque plus
	if time < m.occupe:
		return   # version 3D : son coup va a son bout
	if m.bandit_of != 0:
		# bandit : il ne lache pas le transport ; il repart quand le transport n'est plus la
		var cart: Ent = ents.get(m.bandit_of)
		if cart == null or in_town(cart.pos) or (m.target == 0 and time > m.expire):
			# transport arrive en ville (ou detruit) : les bandits s'enfuient
			_drop_aggro(m.id)
			_fx(m.pos + Vector2(0, -30), Langue.m("jeu.pouf"), "skill")
			_remove(m)
			return
		m.home = m.pos
		# d'abord le maitre du transport ; le transport seulement s'il est K.O., en ville ou trop loin
		if m.target == 0 or m.target == cart.id or m.target == cart.owner:
			var boss: Ent = ents.get(cart.owner)
			var reach := 700.0 if m.target == cart.owner else 500.0
			if boss != null and not boss.dead and not in_town(boss.pos) and boss.pos.distance_to(m.pos) < reach:
				m.target = boss.id
			else:
				m.target = 0 if in_town(cart.pos) else cart.id
		if m.target != 0:
			m.expire = time + 60.0
	var d := RpgData.monster(m.type)
	var t: Ent = ents.get(m.target)
	if t != null and (t.dead or in_town(t.pos)):
		t = null
		m.target = 0
	# trop loin de sa zone : il rentre et se soigne
	if m.pos.distance_to(m.home) > LEASH:
		m.target = 0
		m.task = {"k": "home"}
	if str(m.task.get("k", "")) == "home":
		m.hp = minf(m.hp_max, m.hp + m.hp_max * 0.012)   # ~12 %/s en rentrant chez lui
		if _walk(m, m.home, 40.0):
			m.task = {}
			m.dmg_by = {}
		return
	# champions et geants : toujours agressifs, quelle que soit l'espece
	if t == null and (str(d.get("comportement", "")) in ["agressif", "collectif"] or m.variant in ["champion", "geant"]):
		var det := float(d.get("detection", 0))
		var best: Ent = null
		var bd := det
		for o: Ent in near_ents(m.pos, 1):
			if o.kind == "pc" and not o.dead and not in_town(o.pos):
				var dd := o.pos.distance_to(m.pos)
				if dd < bd:
					bd = dd
					best = o
		if best != null:
			m.target = best.id
			t = best
			if vm != null:
				vm.fire(best, "ev_spotted", {"id": m.id})
	if t != null:
		_fight(m, t)
		return
	if not m.task.has("k"):
		m.task = {}
		m.path = []
	# promenade
	# hors combat depuis 10 s : la vie remonte lentement (~2 %/s, pleine en ~50 s)
	if time - m.fight_t > 10.0 and m.hp < m.hp_max:
		m.hp = minf(m.hp_max, m.hp + m.hp_max * 0.002)
		if m.hp >= m.hp_max:
			m.dmg_by = {}
	m.wander_t -= DT
	if m.wander_t <= 0.0:
		m.wander_t = rng.randf_range(3.0, 8.0)
		var a := rng.randf() * TAU
		var r := rng.randf() * 6.0 * tile   # balade autour de son point d'apparition
		var q := tile_of(m.home + Vector2(cos(a), sin(a)) * r)
		if passable(q, true):
			m.task = {"k": "wander", "p": _center(q)}
	if str(m.task.get("k", "")) == "wander":
		var sp := m.speed
		m.speed = sp * 0.5
		if _walk(m, m.task["p"], 6.0):
			m.task = {}
		m.speed = sp


# ============================================================ chemins (A*)

func find_path(from: Vector2, to: Vector2, mob := false, limite := 4000) -> Array:
	var s := tile_of(from)
	var g := tile_of(to)
	if not passable(g, mob):
		g = _nearest_free(g, mob)
		if g.x < 0:
			return []
	if s == g:
		return [to] if passable(tile_of(to), mob) else [_center(g)]
	if _straight(from, to, mob):
		return [to]
	var open: Array = [[0.0, _ti(s)]]
	var came := {_ti(s): -1}
	var cost := {_ti(s): 0.0}
	var gi := _ti(g)
	var found := false
	var expanded := 0
	var best_i := _ti(s)
	var best_h := Vector2(s).distance_to(Vector2(g))
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	while not open.is_empty() and expanded < limite:
		var cur: int = _heap_pop(open)[1]
		expanded += 1
		if cur == gi:
			found = true
			break
		var cc := Vector2i(cur % w, cur / w)
		var hh := Vector2(cc).distance_to(Vector2(g))
		if hh < best_h:
			best_h = hh
			best_i = cur
		for dv: Vector2i in dirs:
			var nc: Vector2i = cc + dv
			if not passable(nc, mob):
				continue
			if dv.x != 0 and dv.y != 0 and (not passable(Vector2i(cc.x + dv.x, cc.y), mob) or not passable(Vector2i(cc.x, cc.y + dv.y), mob)):
				continue
			var ni := _ti(nc)
			var nc_cost: float = float(cost[cur]) + (1.4142 if dv.x != 0 and dv.y != 0 else 1.0)
			if not cost.has(ni) or nc_cost < float(cost[ni]):
				cost[ni] = nc_cost
				came[ni] = cur
				_heap_push(open, [nc_cost + Vector2(nc).distance_to(Vector2(g)), ni])
	if not found:
		if best_i == _ti(s) or Vector2(s).distance_to(Vector2(g)) < 30.0:
			return []
		gi = best_i   # trop loin : on avance vers le point le plus proche atteint, puis on recalculera
	var out: Array = []
	var c: int = gi
	while c != -1 and c != _ti(s):
		out.push_front(_center(Vector2i(c % w, c / w)))
		c = came[c]
	if found and not out.is_empty() and passable(tile_of(to), mob):
		out[out.size() - 1] = to
	return _smooth(from, out, mob)


## Ligne droite praticable ?
func _straight(a: Vector2, b: Vector2, mob: bool) -> bool:
	var d := a.distance_to(b)
	var n := int(d / (tile * 0.4)) + 1
	for i in n + 1:
		if not passable(tile_of(a.lerp(b, float(i) / n)), mob):
			return false
	return true


## Retire les points intermediaires inutiles.
func _smooth(from: Vector2, pts: Array, mob: bool) -> Array:
	var out: Array = []
	var cur := from
	var i := 0
	while i < pts.size():
		var j := pts.size() - 1
		while j > i and not _straight(cur, pts[j], mob):
			j -= 1
		out.append(pts[j])
		cur = pts[j]
		i = j + 1
	return out


static func _heap_push(hp: Array, item: Array) -> void:
	hp.append(item)
	var i := hp.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if float(hp[p][0]) <= float(hp[i][0]):
			break
		var tmp: Array = hp[p]
		hp[p] = hp[i]
		hp[i] = tmp
		i = p


static func _heap_pop(hp: Array) -> Array:
	var top: Array = hp[0]
	var last: Array = hp.pop_back()
	if not hp.is_empty():
		hp[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < hp.size() and float(hp[l][0]) < float(hp[m][0]):
				m = l
			if r < hp.size() and float(hp[r][0]) < float(hp[m][0]):
				m = r
			if m == i:
				break
			var tmp: Array = hp[m]
			hp[m] = hp[i]
			hp[i] = tmp
			i = m
	return top


# ============================================================ inventaire (toute modification passe ici)

func _inv(cid: String) -> Array:
	return chars[cid]["inv"]


## Places normales du sac (sans la sacoche d'alchimie).
static func bag_places() -> int:
	return int(RpgData.section("inventaire").get("places", 30))


## La case i peut-elle recevoir l'objet id ? (les cases de la sacoche n'acceptent que leur objet)
static func slot_accepts(i: int, id: String) -> bool:
	var k := i - bag_places()
	return k < 0 or (k < POCHE.size() and POCHE[k] == id)


## Ancien sac : ajoute la sacoche, et y range les elements / la poudre deja dans le sac.
static func fix_bag(c: Dictionary) -> void:
	var inv: Array = c["inv"]
	var n := bag_places()
	var extra: Array = []
	for i in range(n, inv.size()):
		if inv[i] != null and not slot_accepts(i, str(inv[i]["id"])):
			extra.append(inv[i])
			inv[i] = null
	if inv.size() < n + POCHE.size():
		inv.resize(n + POCHE.size())
	for k in POCHE.size():
		for i in n:
			var s = inv[i]
			if s == null or str(s["id"]) != POCHE[k]:
				continue
			var p = inv[n + k]
			if p == null:
				inv[n + k] = s
				inv[i] = null
			elif int(p["q"]) + int(s["q"]) <= RpgData.stack_max(POCHE[k]):
				p["q"] = int(p["q"]) + int(s["q"])
				inv[i] = null
	for it in extra:
		for i in n:
			if inv[i] == null:
				inv[i] = it
				break


## Objets d'avant les stats facon Silkroad : meme puissance, options retirees remplacees. Une seule fois.
const OLD_OPTIONS := {
	"arme": {"degats": "taux_attaque"},
	"armure": {"esquive": "parade", "protection": "durabilite"},
	"bouclier": {"vie": "crit_parade", "mana": "chance", "esquive": "stable", "protection": "durabilite"},
	"bijou": {"vie": "res_feu", "mana": "res_glace", "esquive": "res_poison"}}
const OLD_TABLETS := {"tablette_degats": "tablette_taux_attaque",
	"tablette_esquive": "tablette_parade", "tablette_protection": "tablette_durabilite"}
const OLD_BASE := {"degats": "renf_phys", "magie": "renf_mag", "def_phys": "renf_phys", "def_mag": "renf_mag"}


static func fix_items(c: Dictionary) -> void:
	if int(c.get("objets_v", 1)) >= 2:
		return
	c["objets_v"] = 2
	for it in (c.get("inv", []) as Array) + (c.get("stock", []) as Array) + (c.get("eq", {}) as Dictionary).values():
		if it is Dictionary:
			_fix_item(it)


## « sceau_anciens » dans les regles : les objets deja trouves reviennent dans les limites actuelles de leur sceau.
static func fix_tirage(c: Dictionary) -> void:
	var bt := RpgData.section("butin")
	if not bt.get("sceau_anciens", false) or not bt.has("sceau_tirage"):
		return
	var tout: Array = (c.get("inv", []) as Array) + (c.get("stock", []) as Array) + (c.get("eq", {}) as Dictionary).values()
	if c.get("fam_sac") is Array:
		tout += c["fam_sac"]
	for p in c.get("stock_pages", []) if c.get("stock_pages") is Array else []:
		tout += p
	for it in tout:
		if not (it is Dictionary and it.has("bs")):
			continue
		var rar := clampi(int(it.get("rar", 0)), 0, 4)
		var lim: Array = bt["sceau_tirage"][rar]
		var bs: Dictionary = it["bs"]
		if rar > 0 and bt.get("sceau_tout", false):
			for k: String in base_keys(RpgData.item(str(it["id"]))):
				if not bs.has(k):
					bs[k] = int(lim[0])
		for k in bs:
			bs[k] = clampi(int(bs[k]), int(lim[0]), int(lim[1]))


static func _fix_item(it: Dictionary) -> void:
	it["id"] = OLD_TABLETS.get(str(it["id"]), it["id"])
	var d := RpgData.item(str(it["id"]))
	if it.has("bs"):
		var bs: Dictionary = it["bs"]
		for k in OLD_BASE:   # le renfort suit la stat dont il est sorti
			if bs.has(k):
				bs[OLD_BASE[k]] = bs[k]
		for k in ["cadence", "blocage"]:
			if bs.has(k):
				bs["taux_attaque" if k == "cadence" else "taux_blocage"] = bs[k]
				bs.erase(k)
	if not it.has("opt"):
		return
	var good := options_for(d)
	var opt: Dictionary = it["opt"]
	it.erase("optn")
	for k: String in opt.keys():
		if good.has(k):
			continue
		var to := str(OLD_OPTIONS.get(opt_kind(d), {}).get(k, ""))
		opt.erase(k)
		if to != "" and not opt.has(to):
			set_option(it, to, 22)


## Case libre pour l'objet id (sa case de sacoche d'abord), ou -1.
func _free_slot_for(cid: String, id: String) -> int:
	var inv := _inv(cid)
	var k := POCHE.find(id)
	if k >= 0 and bag_places() + k < inv.size() and inv[bag_places() + k] == null:
		return bag_places() + k
	for i in mini(bag_places(), inv.size()):
		if inv[i] == null:
			return i
	return -1


func free_slots(cid: String) -> int:
	var n := 0
	var inv := _inv(cid)
	for i in mini(bag_places(), inv.size()):
		if inv[i] == null:
			n += 1
	return n


func count_item(cid: String, id: String) -> int:
	var n := 0
	for s in _inv(cid):
		if s != null and str(s["id"]) == id:
			n += int(s["q"])
	return n


## Nombre d'objets id dans une liste de cases (sac vu par le client).
static func count_in(inv: Array, id: String) -> int:
	var n := 0
	for s in inv:
		if s is Dictionary and str(s.get("id", "")) == id:
			n += int(s.get("q", 1))
	return n


func find_item(cid: String, id: String) -> int:
	var inv := _inv(cid)
	for i in inv.size():
		if inv[i] != null and str(inv[i]["id"]) == id:
			return i
	return -1


## Ajoute un objet (empile si possible). Renvoie la quantite qui n'a pas pu entrer.
func _add_item(cid: String, it: Dictionary) -> int:
	var c: Dictionary = chars[cid]
	var inv := _inv(cid)
	var id := str(it["id"])
	var left := int(it.get("q", 1))
	var mx := RpgData.stack_max(id)
	if mx > 1:
		for s in inv:
			if left > 0 and s != null and str(s["id"]) == id and int(s["q"]) < mx:
				var put := mini(left, mx - int(s["q"]))
				s["q"] = int(s["q"]) + put
				left -= put
	var order: Array = range(mini(bag_places(), inv.size()))
	if POCHE.has(id) and bag_places() + POCHE.find(id) < inv.size():
		order.push_front(bag_places() + POCHE.find(id))
	for i in order:
		if left <= 0:
			break
		if inv[i] == null:
			var o := it.duplicate(true)
			o["q"] = mini(left, mx)
			o["uid"] = int(c["uid"])
			c["uid"] = int(c["uid"]) + 1
			left -= int(o["q"])
			inv[i] = o
	if left < int(it.get("q", 1)) and store != null:
		store.journal(cid, "+objet", {"id": id, "q": int(it.get("q", 1)) - left})
	if left > 0 and vm != null:
		var e := pc(cid)
		if e != null:
			vm.fire(e, "ev_full", {})
	return left


## Ranger le sac : deplacer la case a vers b (echange, ou regroupe une pile).
func _inv_move(e: Ent, a: int, b: int) -> String:
	var inv := _inv(e.cid)
	if a < 0 or b < 0 or a >= inv.size() or b >= inv.size() or a == b or inv[a] == null:
		return ""
	var x: Dictionary = inv[a]
	var y = inv[b]
	if not slot_accepts(b, str(x["id"])) or (y != null and str(y["id"]) != str(x["id"]) and not slot_accepts(a, str(y["id"]))):
		return _err(e, Langue.m("jeu.cette_case_de_la_sacoche_est", [RpgData.label(POCHE[(b if not slot_accepts(b, str(x["id"])) else a) - bag_places()])]))
	var mx := RpgData.stack_max(str(x["id"]))
	if y != null and str(y["id"]) == str(x["id"]) and mx > 1 and int(y["q"]) < mx \
			and int(y.get("plus", 0)) == int(x.get("plus", 0)):
		var put := mini(int(x["q"]), mx - int(y["q"]))
		y["q"] = int(y["q"]) + put
		x["q"] = int(x["q"]) - put
		if int(x["q"]) <= 0:
			inv[a] = null
		return ""
	inv[a] = y
	inv[b] = x
	return ""


## Retire n objets de la case i.
func _take(cid: String, i: int, n: int) -> void:
	var inv := _inv(cid)
	var s: Dictionary = inv[i]
	s["q"] = int(s["q"]) - n
	if int(s["q"]) <= 0:
		inv[i] = null
	if store != null:
		store.journal(cid, "-objet", {"id": str(s["id"]), "q": n})


func _gold(cid: String, delta: int, why: String) -> void:
	var c: Dictionary = chars[cid]
	c["or"] = int(c["or"]) + delta
	if delta > 0 and why in ["ramasse", "partage", "vente", "quete", "commerce", "escorte"]:
		noter(cid, "or", delta)
	elif delta < 0 and not why.ends_with(" or"):   # l'or mis dans le coffre de la guilde n'est pas une depense
		noter(cid, "depense", -delta)
	if store != null:
		store.journal(cid, why, {"or": delta})


## pet : c'est mon familier qui ramasse ; il garde l'objet dans son sac si la case est cochee.
func _pickup(e: Ent, d: Ent, pet := false) -> String:
	if d.prio != "" and d.prio != e.cid and time < d.prio_t:
		return Langue.m("jeu.cet_objet_est_reserve_a_un")
	if is_goods(str(d.item["id"])):
		return _pickup_goods(e, d)
	if d.item.has("quete"):
		return RpgQuetes.ramasser(self, e, d)
	if is_full_share(e.cid) and _share_pickup(e, d):
		return ""
	if str(d.item["id"]) == "or":
		_gold(e.cid, int(d.item["q"]), "ramasse")
		_fx(e.pos + Vector2(0, -24), Langue.m("jeu.or", [int(d.item["q"])]), "gold")
		_remove(d)
		return ""
	var garde := pet and bool(chars[e.cid].get("fam_garde", false)) and not is_pet_item(str(d.item["id"]))
	var left := int(d.item.get("q", 1))
	var avant := left
	if garde:
		left = _pet_add(e.cid, d.item)
		if left > 0:
			d.item["q"] = left
	if left > 0:   # le sac du familier est plein (ou il ne garde pas le butin) : dans le mien
		left = _add_item(e.cid, d.item)
	_noter_objet(e.cid, d.item, avant - left)
	if left > 0:
		d.item["q"] = left
		return Langue.m("jeu.mon_inventaire_est_plein")
	_fx(e.pos + Vector2(0, -24), RpgData.item_name(d.item), "item")
	_remove(d)
	return ""


# ============================================================ PNJ, quetes

func _talk(e: Ent, n: Ent) -> void:
	e.task = {"k": "idle"}
	if n.owner != 0:
		n.say = Langue.m("jeu.quete_on_y_va")   # un compagnon de route : pas de boutique en marchant
		n.say_t = 3.0
		return
	var mots := _quest_talk(e, n.type)
	var mine := func(q: Variant) -> bool: return str(RpgData.quest(str(q)).get("pnj", "")) == n.type   # il ne parle que des siennes
	var avail := quests_available(e.cid).filter(mine)
	var ready := quests_ready(e.cid).filter(func(q: Variant) -> bool: return RpgQuetes.receveur(str(q)) == n.type)
	if not ready.is_empty():
		n.say = Langue.m("jeu.bravo_tu_as_termine", [RpgData.label(str(ready[0]))])
	elif not avail.is_empty():
		n.say = Langue.m("jeu.j_ai_une_quete_pour_toi", [RpgData.label(str(avail[0]))])
	elif RpgData.npc(n.type).get("quetes", false):
		n.say = Langue.m("jeu.reviens_me_voir_plus_tard")
	else:
		n.say = Langue.m("jeu.bonjour", [e.name])
	n.say_t = 3.0
	push_event(e.cid, {"k": "npc", "npc": n.type, "id": n.id, "mots": mots})


## Ce PNJ est-il a cote de moi ?
func near_pnj(e: Ent, id: String) -> bool:
	var n: Ent = ents.get(int(npc_ids.get(id, 0)))
	return n != null and n.pos.distance_to(e.pos) <= NEAR_NPC and _npc_reachable(e, n)


func near_npc(e: Ent, flag: String) -> Ent:
	for o: Ent in near_ents(e.pos, 1):
		if o.kind == "npc" and o.owner == 0 and o.pos.distance_to(e.pos) <= NEAR_NPC and _npc_reachable(e, o):
			var d := RpgData.npc(o.type)
			if flag == "" or d.get(flag, false) or (flag == "vend" and d.has("vend")):
				return o
	return null


func _npc_reachable(player: Ent, npc: Ent) -> bool:
	var plans: Dictionary = layout.get("buildings", {})
	if not plans.has(npc.type):
		return true
	var room: Rect2i = plans[npc.type].rect
	return room.grow(-1).has_point(tile_of(player.pos)) and _straight(player.pos, npc.pos, false)


func quests_available(cid: String) -> Array:
	var c: Dictionary = chars[cid]
	var out: Array = []
	for q in RpgData.section("quetes"):
		var d := RpgData.quest(q)
		if (c["quetes"] as Dictionary).has(q):
			continue
		if int(c["niveau"]) < int(d.get("niveau", 1)):
			continue
		var prev := str(d.get("apres", ""))
		if prev != "" and str(c["quetes"].get(prev, {}).get("etat", "")) != "finie":
			continue
		out.append(q)
	return out


func quests_ready(cid: String) -> Array:
	var out: Array = []
	for q in chars[cid]["quetes"]:
		if quest_done(cid, str(q)):
			out.append(q)
	return out


func quest_done(cid: String, q: String) -> bool:
	var c: Dictionary = chars[cid]
	var st: Dictionary = c["quetes"].get(q, {})
	if str(st.get("etat", "")) != "en_cours":
		return false
	var o := RpgQuetes.objectif(q, st)
	if o.is_empty():
		return true    # toutes les etapes sont faites
	if RpgData.quest(q).has("etapes"):
		return false
	if str(o.get("k", "")) == "objet":
		return count_item(cid, str(o["objet"])) >= int(o["n"])
	return int(st.get("n", 0)) >= int(o.get("n", 1))


func _quest_progress(e: Ent, kind: String, _arg := "") -> void:
	RpgQuetes.progresser(self, e, kind)


func _quest_kill(e: Ent, m: Ent, by_me: bool) -> void:
	RpgQuetes.battu(self, e, m)
	if by_me and (str(e.task.get("src", "")) == "prog" or _cast_src == "prog"):
		RpgQuetes.progresser(self, e, "tuer_programme")


## Renvoie les repliques des etapes finies : [[quete, texte]].
func _quest_talk(e: Ent, npc_type: String) -> Array:
	return RpgQuetes.parler(self, e, npc_type)


# ============================================================ commandes

## Point d'entree unique des ordres (souris, programmes, bots). Renvoie "" ou un message d'erreur.
## cmd["src"] = "prog" quand l'ordre vient d'un programme.
func command(cid: String, cmd: Dictionary) -> String:
	var e := pc(cid)
	if e == null:
		return Langue.m("jeu.personnage_absent")
	var c: Dictionary = chars[cid]
	var k := str(cmd.get("k", ""))
	# programmes : toujours possibles (meme K.O.)
	match k:
		"vue_3d":   # la version 3D le dit en entrant
			vue_3d[cid] = true
			_offrir_la_refonte(e)
			return ""
		"prog_set":
			var prog: Array = BlockDefs.sanitize(cmd.get("prog", []))
			if not c.has("programmes"):
				c["programmes"] = {}
			c["programmes"][str(c.get("prog_actif", "principal"))] = prog
			if vm != null and vm.is_running(cid):
				vm.load_program(cid)
			return ""
		"prog_save", "prog_load", "prog_del":
			return _prog_saves(e, c, k, str(cmd.get("nom", "")).strip_edges().left(30))
		"prog_run":
			if vm != null:
				vm.set_running(cid, bool(cmd.get("on", true)))
			return ""
		"debug":
			if vm != null:
				if not vm.debug.has(cid):
					vm.debug[cid] = {"paused": false, "step": 0}
				match str(cmd.get("op", "")):
					"pause": vm.debug[cid]["paused"] = true
					"resume": vm.debug[cid] = {"paused": false, "step": 0}
					"step": vm.debug[cid]["step"] = int(vm.debug[cid].get("step", 0)) + 1
			return ""
	if paused and k != "say":
		return _err(e, Langue.m("jeu.le_professeur_a_mis_le_monde_en"))
	if e.dead and not k in ["respawn", "corps"]:
		return Langue.m("jeu.je_suis_k_o_il_faut_revenir")
	var src := str(cmd.get("src", "mouse"))
	if src != "prog" and k in ["move", "attack", "pickup", "talk", "skill", "cart_ride"] and vm != null and vm.is_running(cid):
		if control == "programmes":
			return _err(e, Langue.m("jeu.dans_ce_monde_mon_gloupon_n"))
		vm.pause_for_manual(cid)   # le programme attend la fin de l'action manuelle
	match k:
		"move":
			var p := Vector2(float(cmd.get("x", 0)), float(cmd.get("y", 0)))
			e.task = {"k": "move", "p": p, "src": src}
			e.path = []
		"attack":
			var t: Ent = ents.get(int(cmd.get("t", 0)))
			if t != null and t.kind == "pc" and not t.dead:
				if not can_hit(e, t):
					return _err(e, _pvp_why(e, t))
			elif t != null and t.kind == "pet" and not t.dead:
				if not can_hit(e, t):
					return _err(e, _cart_why(e, t))
			elif t == null or t.kind != "mob" or t.dead:
				return _err(e, Langue.m("jeu.il_n_y_a_pas_de_monstre"))
			if arme_cassee(e) != "":
				return _err(e, arme_cassee(e))
			if in_town(e.pos) and in_town(t.pos) and t.kind == "mob":
				return _err(e, Langue.m("jeu.on_ne_se_bat_pas_en_ville"))
			e.riding = false   # on descend du transport pour attaquer, et seulement pour ça (à cheval, on se bat en selle)
			e.task = {"k": "attack", "t": t.id, "src": src}
			e.path = []
		"follow":
			var t: Ent = ents.get(int(cmd.get("t", 0)))
			if t == null or t.kind != "pc" or t == e or t.dead:
				return _err(e, Langue.m("jeu.il_faut_choisir_un_autre"))
			e.task = {"k": "follow", "t": t.id, "src": src}
			e.path = []
			tell(e, Langue.m("jeu.je_suis", [t.name]), "info")
		"pickup":
			var t: Ent = ents.get(int(cmd.get("t", 0)))
			if t == null or t.kind != "drop":
				return _err(e, Langue.m("jeu.il_n_y_a_rien_a_ramasser"))
			e.task = {"k": "pickup", "t": t.id, "src": src}
			e.path = []
		"talk":
			var t: Ent = ents.get(int(cmd.get("t", 0)))
			if t == null or t.kind != "npc":
				var nid := str(cmd.get("npc", ""))
				t = ents.get(int(npc_ids.get(nid, 0)))
			if t == null:
				return _err(e, Langue.m("jeu.je_ne_trouve_pas_ce_personnage"))
			e.task = {"k": "talk", "t": t.id, "src": src}
			e.path = []
		"stop":
			e.task = {"k": "idle"}
			e.path = []
		"use":
			return _use(e, int(cmd.get("i", -1)), src, str(cmd.get("s", "")))
		"equip":
			return _equip(e, int(cmd.get("i", -1)), str(cmd.get("slot", "")))
		"unequip":
			return _unequip(e, str(cmd.get("slot", "")), int(cmd.get("to", -1)))
		"inv_move":
			return _inv_move(e, int(cmd.get("a", -1)), int(cmd.get("b", -1)))
		"trade_ask":
			return _trade_ask(e, ents.get(int(cmd.get("t", 0))))
		"trade_accept":
			return _trade_accept(e)
		"trade_refuse":
			var from := str(trade_asks.get(cid, ""))
			trade_asks.erase(cid)
			if pc(from) != null:
				tell(pc(from), Langue.m("jeu.ne_veut_pas_echanger", [e.name]), "warn")
		"guild_create":
			return RpgGuildes.creer(self, e, str(cmd.get("nom", "")))
		"guild_ask":
			return RpgGuildes.inviter(self, e, ents.get(int(cmd.get("t", 0))))
		"guild_accept":
			return RpgGuildes.accepter(self, e)
		"guild_refuse":
			return RpgGuildes.refuser(self, e)
		"guild_leave":
			return RpgGuildes.quitter(self, e)
		"guild_sp":
			return RpgGuildes.donner_sp(self, e, int(cmd.get("n", 0)))
		"guild_or_put", "guild_or_take":
			return RpgGuildes.bouger_or(self, e, int(cmd.get("n", 0)), str(cmd["k"]) == "guild_or_take")
		"trade_put", "trade_take", "trade_gold":
			return _trade_change(e, str(cmd["k"]), cmd)
		"trade_ok":
			return _trade_ok(e)
		"trade_cancel":
			_trade_end(cid, Langue.m("jeu.a_annule_l_echange", [e.name]))
		"stat":
			var s := str(cmd.get("s", ""))
			var n := clampi(int(cmd.get("n", 1)), 1, 100)
			if s != "str" and s != "int":
				return _err(e, Langue.m("jeu.je_ne_connais_que_str_et_int"))
			if int(c["points"]) < n:
				return _err(e, Langue.m("jeu.je_n_ai_pas_assez_de_points"))
			c["points"] = int(c["points"]) - n
			c[s] = int(c[s]) + n
			_derive(e)
		"mastery_up":
			return _mastery_up(e, str(cmd.get("a", "")))
		"learn":
			return _learn(e, str(cmd.get("s", "")))
		"skill":
			return _skill(e, str(cmd.get("s", "")), int(cmd.get("t", 0)), src)
		"enhance":
			return _enhance(e, int(cmd.get("i", -1)), int(cmd.get("x", -1)))
		"imbue":
			return _imbue(e, int(cmd.get("i", -1)), int(cmd.get("x", -1)))
		"break":
			return _break(e, int(cmd.get("i", -1)))
		"travel":
			return _travel(e, str(cmd.get("ville", "")))
		"hotbar":
			var b = cmd.get("b", [])
			if not b is Array or (b as Array).size() > HOTBAR_SIZE:
				return Langue.m("jeu.barre_invalide")
			var clean: Array = []
			for s in b:
				if s is Dictionary and str(s.get("t", "")) in ["item", "skill"] and str(s.get("id", "")).length() <= 40:
					clean.append({"t": str(s["t"]), "id": str(s["id"])})
				else:
					clean.append({})
			while clean.size() < HOTBAR_SIZE:
				clean.append({})
			c["barre"] = clean
			_dirty[cid] = true
		"button":
			if vm == null or not vm.is_running(cid):
				return _err(e, Langue.m("jeu.mon_programme_est_arrete_le"))
			vm.fire(e, "ev_button", {"b": str(cmd.get("b", "")).left(16)})
		"party_invite":
			return _party_invite(e, ents.get(int(cmd.get("t", 0))))
		"party_accept":
			return _party_accept(e)
		"party_refuse":
			var from := str(invites.get(cid, ""))
			invites.erase(cid)
			if pc(from) != null:
				tell(pc(from), Langue.m("jeu.ne_veut_pas_rejoindre_le_groupe", [e.name]), "info")
		"cart_ride":
			return _cart_ride(e, bool(cmd.get("on", true)), src)
		"job_set":
			return _job_set(e, str(cmd.get("m", "")))
		"job_suit":
			return _job_suit(e, bool(cmd.get("on", true)))
		"cart_buy":
			return _cart_buy(e, str(cmd.get("t", "")))
		"horse_buy":
			return _horse_buy(e, str(cmd.get("h", "")), clampi(int(cmd.get("n", 1)), 1, 100))
		"horse_ride":
			return _horse_ride(e, bool(cmd.get("on", true)))
		"corps":
			return _set_body(e, cmd.get("corps", {}))
		"cart_dismiss":
			return _cart_dismiss(e)
		"goods_buy":
			return _goods_buy(e, str(cmd.get("g", "")), clampi(int(cmd.get("n", 1)), 1, 100))
		"goods_sell":
			return _goods_sell(e, str(cmd.get("g", "")))
		"ping":
			# point sur la carte du monde : vu par moi et par mon groupe
			var ev := {"k": "ping", "x": clampf(float(cmd.get("x", 0)), 0.0, float(w * tile)),
				"y": clampf(float(cmd.get("y", 0)), 0.0, float(h * tile)), "nom": e.name}
			for m in party_members(cid):
				push_event(str(m), ev)
			return ""
		"party_leave":
			_party_leave(cid)
		"party_mode":
			return _party_mode(e, str(cmd.get("mode", "normal")))
		"duel_ask":
			return _duel_ask(e, ents.get(int(cmd.get("t", 0))))
		"duel_accept":
			return _duel_accept(e)
		"duel_refuse":
			var from := str(duel_asks.get(cid, ""))
			duel_asks.erase(cid)
			if pc(from) != null:
				tell(pc(from), Langue.m("jeu.ne_veut_pas_de_duel", [e.name]), "info")
		"revive":
			return _revive_other(e, ents.get(int(cmd.get("t", 0))))
		"buy":
			return _buy(e, str(cmd.get("it", "")), clampi(int(cmd.get("n", 1)), 1, 999))
		"sell":
			return _sell(e, int(cmd.get("i", -1)), int(cmd.get("n", 0)))
		"repair":
			return _repair(e)
		"stock_put":
			return _stock_put(e, int(cmd.get("i", -1)), int(cmd.get("p", e.gcoffre if cmd.get("g", false) else e.coffre)), bool(cmd.get("g", false)))
		"throw":
			return _throw(e, int(cmd.get("i", -1)))
		"stock_take":
			return _stock_take(e, int(cmd.get("i", -1)), int(cmd.get("p", e.gcoffre if cmd.get("g", false) else e.coffre)), bool(cmd.get("g", false)), str(cmd.get("cle", "")))
		"stock_move":
			return _stock_move(e, int(cmd.get("a", -1)), int(cmd.get("b", -1)), int(cmd.get("p", e.gcoffre if cmd.get("g", false) else e.coffre)), bool(cmd.get("g", false)), str(cmd.get("cle", "")))
		"stock_vers":
			return _stock_vers(e, int(cmd.get("a", -1)), int(cmd.get("p", e.gcoffre if cmd.get("g", false) else e.coffre)), int(cmd.get("vers", -1)), bool(cmd.get("g", false)), str(cmd.get("cle", "")))
		"stock_page":
			if bool(cmd.get("g", false)):
				e.gcoffre = clampi(int(cmd.get("p", 0)), 0, maxi(0, RpgGuildes.nb_pages(self, cid) - 1))
			else:
				e.coffre = clampi(int(cmd.get("p", 0)), 0, stock_pages() - 1)
		"retour_stop":
			if e.retour > 0.0:
				_home_cancel(e, Langue.m("jeu.j_arrete_le_parchemin_de_retour"))
		"inv_split":
			return _inv_split(e, int(cmd.get("i", -1)), int(cmd.get("n", 0)))
		"pet_put", "pet_take":
			return _pet_exchange(e, k == "pet_put", int(cmd.get("i", -1)), int(cmd.get("to", -1)), int(cmd.get("n", 0)))
		"pet_move":
			return _pet_move(e, int(cmd.get("a", -1)), int(cmd.get("b", -1)))
		"pet_split":
			return _pet_split(e, int(cmd.get("i", -1)), int(cmd.get("n", 0)))
		"pet_garde":
			c["fam_garde"] = bool(cmd.get("on", false))
			_dirty[cid] = true
		"quest_accept":
			return _quest_accept(e, str(cmd.get("q", "")))
		"quest_done":
			return _quest_finish(e, str(cmd.get("q", "")))
		"quest_drop":
			RpgQuetes.abandonner(self, cid, str(cmd.get("q", "")))
		"quest_choix":
			return RpgQuetes.choisir(self, e, str(cmd.get("q", "")), cmd.get("c", -1))
		"respawn":
			if not e.dead:
				return _err(e, Langue.m("jeu.je_ne_suis_pas_k_o"))
			e.dead = false
			_derive(e)
			e.hp = e.hp_max * 0.5
			e.mp = e.mp_max * 0.5
			e.pos = _town_spawn(str(c.get("ville_retour", "ville_1")))
			e.task = {"k": "idle"}
			_regrid(e)
			if vm != null:
				vm.fire(e, "ev_revive", {})
		"say":
			say(e, Langue.brut(str(cmd.get("s", ""))).left(80))
		_:
			return _err(e, Langue.m("jeu.ordre_inconnu", [k]))
	return ""


## Equipement visible : [arme, casque, torse, main gauche, bottes, pantalon, epaules, gants] (ids, "" si vide).
func _look(e: Ent) -> Array:
	return look_of(chars.get(e.cid, {}))


## Même ordre pour les personnages de la carte et ceux de la sélection.
static func look_of(c: Dictionary) -> Array:
	var eq: Dictionary = c.get("eq", {})
	var out: Array = []
	var rar := ""   # rarete (Seal of...) de chaque piece, dans le meme ordre : les reflets du client 3D
	for s in ["arme", "casque", "torse", "secondaire", "bottes", "pantalon", "epaules", "gants"]:   # 6, 7 : lus par le client 3D
		out.append(str(eq[s]["id"]) if eq.has(s) else "")
		rar += str(clampi(int(eq[s].get("rar", 0)), 0, 9)) if eq.has(s) else "0"
	out.append(rar)
	return out


## Barre de raccourcis : 9 touches + bouton du milieu de la souris. Par defaut : potions, competences. Les personnages d'avant le
## 31/12/2026 (sans « barre_v ») gardent la case du parchemin de retour, qu'on leur donnait au depart.
const HOTBAR_SIZE := 10


static func hotbar_of(c: Dictionary) -> Array:
	if c.get("barre", null) is Array and (c["barre"] as Array).size() == HOTBAR_SIZE:
		return c["barre"]
	var out: Array = [{"t": "item", "id": "potion_vie_1"}, {"t": "item", "id": "potion_mana_1"}]
	if int(c.get("barre_v", 1)) < 2:
		out.append({"t": "item", "id": "parchemin_retour"})
	for sid in RpgData.section("competences"):
		if c.get("competences", {}).has(sid) and str(RpgData.skill(sid).get("type", "")) != "passif" and out.size() < 9:
			out.append({"t": "skill", "id": sid})
	while out.size() < HOTBAR_SIZE:
		out.append({})
	return out


# ============================================================ voyages

static func travel_price(from_tid: String, to_tid: String, lvl: int) -> int:
	var a := RpgData.town(from_tid)
	var b := RpgData.town(to_tid)
	if a.is_empty() or b.is_empty():
		return 0
	var d := Vector2(int(a["x"]), int(a["y"])).distance_to(Vector2(int(b["x"]), int(b["y"]))) / 100.0
	return int(round((RpgData.num("voyage", "prix_base", 30) + RpgData.num("voyage", "prix_niveau", 4) * lvl) * maxf(0.5, d)))


func _travel(e: Ent, tid: String) -> String:
	var n := near_npc(e, "teleport")
	if n == null:
		return _err(e, Langue.m("jeu.il_faut_etre_a_cote_d_un"))
	if cargo_count(e.cid) > 0:
		return _err(e, Langue.m("jeu.avec_des_marchandises_pas_de"))
	if e.horse > 0:
		return _err(e, Langue.m("jeu.pas_de_cheval_dans_le"))
	var here := town_at(e.pos)
	if map_town(tid).is_empty() or tid == here:
		return _err(e, Langue.m("jeu.je_ne_connais_pas_cette_ville"))
	var c: Dictionary = chars[e.cid]
	var price := travel_price(here, tid, int(c["niveau"]))
	if int(c["or"]) < price:
		return _err(e, Langue.m("jeu.le_voyage_coute_or", [price]))
	_gold(e.cid, -price, "voyage")
	e.pos = _beside_teleporter(e, tid)
	e.task = {"k": "idle"}
	e.path = []
	_regrid(e)
	for pid in [e.pet, e.cart]:
		if ents.has(pid):
			ents[pid].pos = e.pos + Vector2(-30, 10)
			ents[pid].path = []
			_regrid(ents[pid])
	c["ville_retour"] = tid
	e.retour = 0.0   # j'y suis déjà : le parchemin de retour s'arrête, je le garde
	_fx(e.pos + Vector2(0, -30), Langue.m("jeu.pouf"), "skill")
	tell(e, Langue.m("jeu.me_voila_a_or", [str(map_town(tid)["label"]), price]), "ok")
	var t := ents.get(int(npc_ids.get(_teleporter_of(tid), 0))) as Ent
	if t != null:
		_quest_talk(e, t.type)
	return ""


## Où l'on arrive en se téléportant : à deux pas du téléporteur de la ville, là où l'on peut lui parler.
func _beside_teleporter(e: Ent, tid: String) -> Vector2:
	var t := ents.get(int(npc_ids.get(_teleporter_of(tid), 0))) as Ent
	if t == null:
		return _town_spawn(tid)
	var from := e.pos
	var spot := Vector2.INF
	for d: float in [36.0, 48.0, 24.0]:
		for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.4, -2.4, PI]:   # devant lui d'abord
			e.pos = t.pos + Vector2(0, d).rotated(turn)
			if passable(tile_of(e.pos)) and _npc_reachable(e, t):
				spot = e.pos
				break
		if spot.is_finite():
			break
	e.pos = from
	return spot if spot.is_finite() else _town_spawn(tid)


func _teleporter_of(tid: String) -> String:
	for id in RpgData.section("pnj"):
		var d := RpgData.npc(id)
		if str(d.get("ville", "")) == tid and d.get("teleport", false):
			return id
	return ""


# ============================================================ outils du professeur

func settings() -> Dictionary:
	return {"mult": rules_mult.duplicate(), "control": control, "paused": paused}


func apply_settings(d: Dictionary) -> void:
	var m: Dictionary = d.get("mult", {})
	for k in rules_mult:
		if m.has(k):
			rules_mult[k] = clampf(float(m[k]), 0.1, 20.0)
	if str(d.get("control", "")) in ["libre", "programmes"]:
		control = str(d["control"])
	if d.has("paused"):
		paused = bool(d["paused"])
	if store != null:
		store.index["reglages"] = settings()
		store._save_index()


## Ramene un personnage en ville (bloque, perdu, ou pour un rassemblement).
func send_home(cid: String) -> void:
	var e := pc(cid)
	if e == null:
		return
	if e.dead:
		e.dead = false
		_derive(e)
		e.hp = e.hp_max * 0.5
	e.pos = _town_spawn(str(chars[cid].get("ville_retour", "ville_1")))
	e.task = {"k": "idle"}
	e.path = []
	_regrid(e)
	if ents.has(e.pet):
		ents[e.pet].pos = e.pos
		_regrid(ents[e.pet])
	tell(e, Langue.m("jeu.le_professeur_m_a_ramene_en"), "info")


## Cadeau du professeur : objet (id, n), or, XP, SP. Seulement a un Gloupon connecte.
func teacher_give(cid: String, a: Dictionary) -> void:
	var e := pc(cid)
	if e == null or not chars.has(cid):
		return
	var parts: Array = []
	var id := str(a.get("item", ""))
	var d := RpgData.item(id)
	if id != "" and not d.is_empty():
		var n := clampi(int(a.get("n", 1)), 1, 100000 if RpgData.stack_max(id) > 1 else 100)
		var it := {"id": id, "q": n, "plus": 0, "rar": 0}
		if d.has("durabilite"):
			it["dur"] = float(d["durabilite"])
		var left := _add_item(cid, it)
		if n - left > 0:
			parts.append("%d × %s" % [n - left, RpgData.label(id)])
		if left > 0:
			log_to(cid, Langue.m("jeu.sac_plein_n_ont_pas_pu_etre", [left, RpgData.label(id)]), "warn")
	var g := clampi(int(a.get("or", 0)), 0, 100000000)
	if g > 0:
		_gold(cid, g, "+or professeur")
		parts.append(Langue.m("jeu.or_2", [g]))
	var sp := clampi(int(a.get("sp", 0)), 0, 10000000)
	var xp := clampi(int(a.get("xp", 0)), 0, 1000000000)
	if xp > 0 or sp > 0:
		gain_xp(e, xp, sp)
		if xp > 0:
			parts.append(Langue.m("jeu.xp_3", [xp]))
		if sp > 0:
			parts.append(Langue.m("jeu.sp", [sp]))
	if parts.is_empty():
		return
	_dirty[cid] = true
	var msg := Langue.m("jeu.cadeau_du_professeur") + ", ".join(parts)
	log_to(cid, msg, "ok")
	_fx(e.pos + Vector2(0, -64), Langue.m("jeu.cadeau"), "xp")
	push_event(cid, {"k": "prof", "txt": msg})


func teacher_say(txt: String) -> void:
	for cid in logs:
		log_to(cid, Langue.m("jeu.professeur") + txt.left(200), "warn")
	for cid in pc_of:
		push_event(cid, {"k": "prof", "txt": txt.left(200)})


## Liste des personnages connectes pour le tableau de bord du professeur.
func admin_rows() -> Array:
	var out: Array = []
	for cid in pc_of:
		var e := pc(cid)
		var c: Dictionary = chars[cid]
		if e == null:
			continue
		var zone := town_at(e.pos)
		if zone != "":
			zone = str(map_town(zone).get("label", zone))
		else:
			var best := 1e9
			for z in zones:
				var zc := _center(Vector2i(int(z["x"]), int(z["y"])))
				if zc.distance_to(e.pos) < best:
					best = zc.distance_to(e.pos)
					zone = Langue.m("jeu.pres_des_s", [Langue.petit(str(RpgData.monster(str(z["monstre"])).get("label", "")))])
		out.append({"cid": cid, "nom": c["nom"], "compte": c["compte"], "niveau": RpgData.niveau_vu(c), "vie": roundf(e.hp / e.hp_max * 100.0),
			"mort": e.dead, "lieu": zone, "tache": str(e.task.get("k", "idle")), "prog": vm != null and vm.is_running(cid),
			"or": c["or"], "monstres": int(c["stats"].get("monstres", 0)), "x": roundf(e.pos.x), "y": roundf(e.pos.y),
			"blocs": BlockDefs.count_blocks((c.get("programmes", {}) as Dictionary).get(str(c.get("prog_actif", "principal")), [])),
			"memoire": _mem_count(c)})
	return out


## Nombre de variables + listes sauvegardees par le programme.
static func _mem_count(c: Dictionary) -> int:
	var m = c.get("memoire", {})
	if not (m is Dictionary):
		return 0
	return (m.get("v", {}) as Dictionary).size() + (m.get("l", {}) as Dictionary).size()


# ============================================================ familiers

func _spawn_pet(e: Ent, kind: String) -> void:
	var d: Dictionary = RpgData.section("familiers").get(kind, {})
	if d.is_empty():
		return
	var p := _new_ent("pet", kind, e.pos + Vector2(-30, 10))
	p.owner = e.id
	p.name = str(d["label"])
	p.color = str(d.get("couleur", "#ffb74d"))
	p.speed = float(d.get("vitesse", 150))
	p.hp = 1.0
	p.hp_max = 1.0
	e.pet = p.id


# ============================================================ bilan du programme

var bilans := {}                   # cid -> {t0, xp, or... (BlockDefs.BILAN), « mo:<monstre> », « ob:<objet> »} depuis le lancement du programme


func noter(cid: String, k: String, n := 1) -> void:
	if bilans.has(cid) and n > 0:
		bilans[cid][k] = int(bilans[cid].get(k, 0)) + n


func _noter_objet(cid: String, it: Dictionary, n: int) -> void:
	noter(cid, "objets", n)
	noter(cid, "ob:" + str(it["id"]), n)
	if int(it.get("rar", 0)) >= 1:
		noter(cid, "sceaux", n)


func bilan_temps(cid: String) -> float:
	return maxf(0.0, time - float(bilans[cid]["t0"])) if bilans.has(cid) else 0.0


func bilan(cid: String, k: String) -> float:
	return floorf(bilan_temps(cid) / 60.0) if k == "minutes" else float((bilans.get(cid, {}) as Dictionary).get(k, 0))


## Le bilan dans le journal du joueur.
func ecrire_bilan(cid: String) -> void:
	var h := maxf(1.0 / 60.0, bilan_temps(cid) / 3600.0)
	var v := func(k: String) -> int: return int(bilan(cid, k))
	log_to(cid, Langue.m("prog.bilan_1", [v.call("minutes"), v.call("monstres"), v.call("ko")]), "ok")
	log_to(cid, Langue.m("prog.bilan_2", [v.call("xp"), roundi(v.call("xp") / h), v.call("niveaux"), v.call("sp")]), "ok")
	log_to(cid, Langue.m("prog.bilan_3", [v.call("or"), roundi(v.call("or") / h), v.call("depense")]), "ok")
	log_to(cid, Langue.m("prog.bilan_4", [v.call("objets"), v.call("sceaux")]), "ok")


var pet_plein := {}                # cid -> prochaine fois que le familier peut dire que tout est plein
var pet_tri := {}                  # cid -> [[sorte, sceau, niveau]...] : ce que le programme laisse ramasser au familier (vide : tout)


## L'objet est-il de cette sorte, de ce sceau et de ce niveau ? (menus « fs », « fi », « qs » et « nv » des blocs)
static func tri_ok(it: Dictionary, sorte: String, sceau := "tout", niv := "tout", mon_niveau := 0) -> bool:
	return _tri_sorte(it, sorte) and _tri_sceau(it, sceau) and _tri_niveau(it, niv, mon_niveau)


## Le niveau d'un objet : celui qu'il faut pour le porter ; un elixir, celui des equipements de son degre ; 0 : il n'en a pas.
static func niveau_de(it: Dictionary) -> int:
	var d := RpgData.item(str(it["id"]))
	return 10 * int(d["degre"]) - 9 if str(d.get("type", "")) == "elixir" else int(d.get("niveau", 0))


static func _tri_niveau(it: Dictionary, niv: String, mon_niveau: int) -> bool:
	if niv == "tout":
		return true
	var n := niveau_de(it)
	if niv == "porte":
		return n <= mon_niveau and str(RpgData.item(str(it["id"])).get("type", "")) in ["arme", "armure", "bijou"]
	if niv.begins_with("max"):
		return n > 0 and n <= int(niv.trim_prefix("max"))
	if niv.begins_with("min"):
		return n >= int(niv.trim_prefix("min"))
	return n == int(niv.trim_prefix("n"))


## Lequel est le meilleur (degats ou defense, sans les bonus en bleu) ? Au-dessus de 0 : a ; 0 : pareils ; en dessous : b.
static func comparer(a: Dictionary, b: Dictionary) -> float:
	var sa := item_stats(a)
	var sb := item_stats(b)
	var t := 0.0
	for k in sa:
		if float(sa[k]) > 0.0 and float(sb.get(k, 0.0)) > 0.0:
			t += log(float(sa[k]) / float(sb[k]))
	return t


## La ou irait cet objet. Un anneau : la place libre, sinon a la place du moins bon des deux.
func place_de(e: Ent, it: Dictionary) -> String:
	var eq: Dictionary = chars[e.cid]["eq"]
	var s := _slot_for(e, RpgData.item(str(it["id"])))
	return "anneau2" if s == "anneau1" and eq.has("anneau1") and eq.has("anneau2") and comparer(eq["anneau2"], eq["anneau1"]) < 0.0 else s


## Cet objet est-il mieux que celui que je porte ? Je dois pouvoir le porter, et on ne compare que la meme sorte
## (un arc avec un arc, du lourd avec du lourd).
func mieux(e: Ent, it: Dictionary) -> bool:
	var d := RpgData.item(str(it["id"]))
	if not str(d.get("type", "")) in ["arme", "armure", "bijou"] or int(d.get("niveau", 1)) > int(chars[e.cid]["niveau"]):
		return false
	var eq: Dictionary = chars[e.cid]["eq"]
	var s := place_de(e, it)
	if s == "secondaire" and eq.has("arme") and RpgData.weapon_kind(str(RpgData.item(str(eq["arme"]["id"])).get("arme", ""))).get("deux_mains", false):
		return false
	if not eq.has(s):
		return true
	var p := RpgData.item(str(eq[s]["id"]))
	return str(p.get("arme", "")) == str(d.get("arme", "")) and str(p.get("armure", "")) == str(d.get("armure", "")) and comparer(it, eq[s]) > 0.001


static func _tri_sorte(it: Dictionary, sorte: String) -> bool:
	var id := str(it["id"])
	var d := RpgData.item(id)
	var t := str(d.get("type", ""))
	var bouclier := str(d.get("slot", "")) == "secondaire"
	match sorte:
		"tout": return true
		"or": return id == "or"
		"marchandises": return is_goods(id)
		"potions": return t == "potion"
		"soins": return t in ["potion", "pilule"]
		"alchimie": return t in ["element", "poudre", "elixir", "tablette"]
		"tablettes", "elements", "elixirs", "pilules": return t == sorte.trim_suffix("s")
		"poudre": return t == sorte
		"pot_vie", "pot_mana": return t == "potion" and str(d.get("effet", "")) == sorte.trim_prefix("pot_")
		"rare": return int(it.get("rar", 0)) >= 1
		"equipement": return t in ["arme", "armure", "bijou"]
		"armure": return t == "armure" and not bouclier
		"bouclier": return t == "armure" and bouclier
		"arme", "bijou", "butin": return t == sorte
	if sorte.begins_with("s_"):   # « s_casque » : par emplacement
		return str(d.get("slot", "")) == sorte.trim_prefix("s_")
	var non := sorte.begins_with("pas_")   # « pas_arc » : une arme, mais pas un arc
	var k := sorte.trim_prefix("pas_")
	if RpgData.section("armes").has(k):
		return t == "arme" and (str(d.get("arme", "")) == k) != non
	if RpgData.section("armures").has(k):
		return t == "armure" and not bouclier and (str(d.get("armure", "")) == k) != non
	return false


static func _tri_sceau(it: Dictionary, sceau: String) -> bool:
	var r := int(it.get("rar", 0))   # 0 : aucun, 1 Star, 2 Moon, 3 et plus Sun
	match sceau:
		"avec": return r >= 1
		"sans": return r == 0
		"simple": return r == 0 and int(it.get("plus", 0)) == 0
		"star": return r == 1
		"moon": return r == 2
		"sun": return r >= 3
		"des_moon": return r >= 2
		"sous_moon": return r < 2
		"sous_sun": return r < 3
	return true


## Cet objet se casse-t-il en elements ? (voir _break)
static func se_casse(id: String) -> bool:
	var d := RpgData.item(id)
	var t := str(d.get("type", ""))
	return t in ["arme", "armure", "bijou"] or t == "butin" and not d.get("tresor", false)


## Mon programme laisse-t-il le familier ramasser cet objet ? L'or, toujours.
func _pet_veut(cid: String, it: Dictionary) -> bool:
	var tri: Array = pet_tri.get(cid, [])
	return tri.is_empty() or str(it["id"]) == "or" or tri.any(func(r: Array) -> bool: return tri_ok(it, str(r[0]), str(r[1]), str(r[2]), int(chars[cid]["niveau"])))


## Le familier peut-il ramasser cet objet ? L'or, toujours ; le reste, s'il y a de la place dans son sac (quand il garde le
## butin) ou dans le mien. Dans un groupe qui partage tout, la place d'un compagnon compte aussi.
func _pet_can_take(o: Ent, it: Dictionary) -> bool:
	var id := str(it["id"])
	if id == "or" or _has_room(o.cid, id):
		return true
	if is_full_share(o.cid) and party_near(o, FULL_RANGE).any(func(m: Ent) -> bool: return _has_room(m.cid, id)):
		return true
	return bool(chars[o.cid].get("fam_garde", false)) and not is_pet_item(id) and pet_bag(o.cid).any(func(s: Variant) -> bool:
		return s == null or str(s["id"]) == id and int(s.get("plus", 0)) == int(it.get("plus", 0)) and int(s["q"]) < RpgData.stack_max(id))


## Reste-t-il de la place dans mon sac pour au moins un de ces objets ?
func _has_room(cid: String, id: String) -> bool:
	return _free_slot_for(cid, id) >= 0 or _inv(cid).any(func(s: Variant) -> bool:
		return s != null and str(s["id"]) == id and int(s["q"]) < RpgData.stack_max(id))


func _tick_pet(p: Ent) -> void:
	var o: Ent = ents.get(p.owner)
	if o == null:
		_remove(p)
		return
	var d: Dictionary = RpgData.section("familiers").get(p.type, {})
	if o.pos.distance_to(p.pos) > 600.0:
		p.pos = o.pos + Vector2(-30, 10)   # trop loin (teleportation) : il rejoint son maitre
		p.path = []
		_regrid(p)
	# ramasser le butin autour du maitre
	var reach := float(d.get("portee", 0))
	if reach > 0.0 and not o.dead and time >= float(p.task.get("pause", 0.0)):
		var t: Ent = ents.get(int(p.task.get("t", 0)))
		if t == null or t.kind != "drop":
			t = null
			var best := reach
			var plein := false
			var pose := 0.6 if vue_3d.has(o.cid) else 0.0   # version 3D : le monstre tombe d'abord
			for x: Ent in near_ents(o.pos, 1):
				if time < x.ne + pose:
					continue
				if x.kind == "drop" and x.cid == "" and not is_goods(str(x.item["id"])) and (x.prio == "" or x.prio == o.cid or time >= x.prio_t) and x.pos.distance_to(o.pos) < best:
					if not _pet_veut(o.cid, x.item):
						continue
					if not _pet_can_take(o, x.item):
						plein = true
						continue
					best = x.pos.distance_to(o.pos)
					t = x
			if plein and time >= float(pet_plein.get(o.cid, -1.0)):   # une fois par minute, pas à chaque butin
				pet_plein[o.cid] = time + 60.0
				tell(o, Langue.m("jeu.mon", [p.name, Langue.m("jeu.familier_tout_plein" if bool(chars[o.cid].get("fam_garde", false)) else "jeu.familier_mon_sac_plein")]), "warn")
			p.task = {"t": t.id} if t != null else {}
		if t != null:
			if _walk(p, t.pos, PICK_DIST - 10.0):
				var pos := t.pos
				var err := _pickup(o, t, true)
				p.task = {}
				if err != "":
					if _pet_can_take(o, t.item):   # refusé pour une autre raison qu'un sac plein
						tell(o, Langue.m("jeu.mon", [p.name, err]), "warn")
						p.task = {"pause": time + 10.0}
				else:
					_start_action(p, Action.GATHER, pos)
			return
	# soigner en combat
	if float(d.get("soin", 0.0)) > 0.0 and not o.dead and _tick_n % 10 == 0 and time - o.fight_t < 3.0:
		var before := o.hp
		o.hp = minf(o.hp_max, o.hp + o.hp_max * float(d["soin"]))
		if o.hp > before:
			_start_action(p, Action.HEAL, o.pos)
	# suivre le maitre
	if p.pos.distance_to(o.pos) > 70.0:
		_walk(p, o.pos + Vector2(-34.0 * o.facing, 8), 20.0)
	else:
		p.path = []


# --- sac du familier : range avec le personnage (chars[cid]["fam_sac"]), le meme pour tous mes familiers.
# On y touche quand un familier est la ; quand il se repose, rien ne se perd.

static func pet_places() -> int:
	return int(RpgData.section("inventaire").get("familier", 30))


## Le sifflet d'un familier : il ne va jamais dans le sac d'un familier (le familier parti, on ne pourrait plus le reprendre).
static func is_pet_item(id: String) -> bool:
	return str(RpgData.item(id).get("type", "")) == "familier"


## Les sifflets rangés là avant cette règle reviennent dans mon sac.
func _pet_free(cid: String) -> void:
	var bag := pet_bag(cid)
	var inv := _inv(cid)
	for i in bag.size():
		if bag[i] != null and is_pet_item(str(bag[i]["id"])):
			_transfer(chars[cid], bag, i, inv, range(mini(bag_places(), inv.size())), int(bag[i]["q"]))


func pet_bag(cid: String) -> Array:
	var c: Dictionary = chars[cid]
	if not (c.get("fam_sac") is Array):
		c["fam_sac"] = []
	var b: Array = c["fam_sac"]
	if b.size() < pet_places():
		b.resize(pet_places())
	return b


func _pet_view(e: Ent) -> Dictionary:
	if not ents.has(e.pet):
		return {}
	return {"id": e.pet, "type": (ents[e.pet] as Ent).type, "garde": bool(chars[e.cid].get("fam_garde", false)), "sac": pet_bag(e.cid)}


## Pose n objets de la case i de `de` dans les cases `ou` de `vers` : d'abord sur les piles du meme objet, puis dans
## les cases libres. Renvoie ce qui n'a pas pu entrer (et reste dans sa case).
func _transfer(c: Dictionary, de: Array, i: int, vers: Array, ou: Array, n: int) -> int:
	var it: Dictionary = de[i]
	var id := str(it["id"])
	var mx := RpgData.stack_max(id)
	var left := n
	if mx > 1:
		for k: int in ou:
			var s = vers[k]
			if left > 0 and s != null and str(s["id"]) == id and int(s.get("plus", 0)) == int(it.get("plus", 0)) and int(s["q"]) < mx:
				var put := mini(left, mx - int(s["q"]))
				s["q"] = int(s["q"]) + put
				it["q"] = int(it["q"]) - put
				left -= put
	for k: int in ou:
		if left <= 0:
			break
		if vers[k] != null:
			continue
		if left == int(it["q"]):   # l'objet lui-meme change de sac
			vers[k] = it
			de[i] = null
			return 0
		var o := it.duplicate(true)
		o["q"] = left
		o["uid"] = int(c["uid"])
		c["uid"] = int(c["uid"]) + 1
		vers[k] = o
		it["q"] = int(it["q"]) - left
		left = 0
	if int(it["q"]) <= 0:
		de[i] = null
	return left


## Le familier garde un objet ramasse. Renvoie la quantite qui n'a pas pu entrer.
func _pet_add(cid: String, it: Dictionary) -> int:
	var c: Dictionary = chars[cid]
	var o := it.duplicate(true)
	var q := int(it.get("q", 1))
	o["q"] = q
	o["uid"] = int(c["uid"])
	c["uid"] = int(c["uid"]) + 1
	var bag := pet_bag(cid)
	var left := _transfer(c, [o], 0, bag, range(bag.size()), q)
	if left < q and store != null:
		store.journal(cid, "+objet", {"id": str(it["id"]), "q": q - left, "familier": true})
	return left


## Donner (put) un objet de mon sac au familier, ou le lui reprendre. to : case d'arrivee (-1 : ou il y a de la place),
## n : combien (0 : tout). Sur une case occupee par autre chose, les deux objets s'echangent.
func _pet_exchange(e: Ent, put: bool, i: int, to: int, n: int) -> String:
	if not ents.has(e.pet):
		return _err(e, Langue.m("jeu.mon_familier_n_est_pas_la"))
	if trades.has(e.cid):
		return _err(e, Langue.m("jeu.pas_pendant_un_echange"))
	var inv := _inv(e.cid)
	var bag := pet_bag(e.cid)
	var de := inv if put else bag
	var vers := bag if put else inv
	if i < 0 or i >= de.size() or de[i] == null:
		return _err(e, Langue.m("jeu.il_n_y_a_rien_a_cet"))
	var it: Dictionary = de[i]
	var id := str(it["id"])
	if RpgQuetes.est_objet_de_quete(id):
		return _err(e, Langue.m("jeu.objet_de_quete"))
	if put and is_pet_item(id):
		return _err(e, Langue.m("jeu.pas_de_familier_dans_son_sac"))
	var q := int(it["q"]) if n <= 0 else mini(n, int(it["q"]))
	var ou: Array = range(bag.size()) if put else range(mini(bag_places(), inv.size()))
	if not put and POCHE.has(id) and bag_places() + POCHE.find(id) < inv.size():
		ou.push_front(bag_places() + POCHE.find(id))
	if to >= 0 and to < vers.size():
		var y = vers[to]
		if not put and not slot_accepts(to, id):
			return _err(e, Langue.m("jeu.cette_case_de_la_sacoche_est", [RpgData.label(POCHE[to - bag_places()])]))
		if y != null and not (str(y["id"]) == id and int(y.get("plus", 0)) == int(it.get("plus", 0)) and int(y["q"]) < RpgData.stack_max(id)):
			if q < int(it["q"]) or RpgQuetes.est_objet_de_quete(str(y["id"])) or (put and not slot_accepts(i, str(y["id"]))):
				return _err(e, Langue.m("jeu.cette_case_est_prise"))
			if not put and is_pet_item(str(y["id"])):   # l'échange mettrait mon sifflet dans son sac
				return _err(e, Langue.m("jeu.pas_de_familier_dans_son_sac"))
			vers[to] = it
			de[i] = y
			return ""
		_transfer(chars[e.cid], de, i, vers, [to], q)
		return ""
	if _transfer(chars[e.cid], de, i, vers, ou, q) > 0:
		return _err(e, Langue.m("jeu.le_sac_de_mon_familier_est_plein") if put else Langue.m("jeu.mon_inventaire_est_plein"))
	return ""


## Ranger le sac du familier : la case a va sur la case b (echange, ou regroupe une pile du meme objet).
func _pet_move(e: Ent, a: int, b: int) -> String:
	if not ents.has(e.pet):
		return _err(e, Langue.m("jeu.mon_familier_n_est_pas_la"))
	var bag := pet_bag(e.cid)
	if a < 0 or b < 0 or a >= bag.size() or b >= bag.size() or a == b or bag[a] == null:
		return ""
	var x: Dictionary = bag[a]
	var y = bag[b]
	if y != null and str(y["id"]) == str(x["id"]) and int(y.get("plus", 0)) == int(x.get("plus", 0)) and int(y["q"]) < RpgData.stack_max(str(x["id"])):
		_transfer(chars[e.cid], bag, a, bag, [b], int(x["q"]))
		return ""
	bag[a] = y
	bag[b] = x
	return ""


func _pet_split(e: Ent, i: int, n: int) -> String:
	if not ents.has(e.pet):
		return _err(e, Langue.m("jeu.mon_familier_n_est_pas_la"))
	return _split(e, pet_bag(e.cid), pet_places(), i, n)


# ============================================================ groupes, duels, entraide

## Membres du groupe de e vivants et proches (e compris).
func party_near(e: Ent, rng := PARTY_RANGE) -> Array:
	var pid := str(party_of.get(e.cid, ""))
	if pid == "":
		return [e]
	var out: Array = []
	for m in parties[pid]["membres"]:
		var o := pc(str(m))
		if o != null and not o.dead and o.pos.distance_to(e.pos) <= rng:
			out.append(o)
	if not out.has(e):
		out.append(e)
	return out


## Membres du groupe (ids d'entite), e compris.
func party_members(cid: String) -> Array:
	var pid := str(party_of.get(cid, ""))
	if pid == "":
		return [cid]
	return (parties[pid]["membres"] as Array).duplicate()


func _party_invite(e: Ent, t: Ent) -> String:
	if t == null or t.kind != "pc" or t == e:
		return _err(e, Langue.m("jeu.il_faut_choisir_un_autre_2"))
	if party_of.has(t.cid):
		return _err(e, Langue.m("jeu.est_deja_dans_un_groupe", [t.name]))
	var pid := str(party_of.get(e.cid, ""))
	if pid != "" and (parties[pid]["membres"] as Array).size() >= PARTY_MAX:
		return _err(e, Langue.m("jeu.mon_groupe_est_complet", [PARTY_MAX]))
	invites[t.cid] = e.cid
	tell(e, Langue.m("jeu.invitation_envoyee_a", [t.name]), "info")
	tell(t, Langue.m("jeu.t_invite_dans_son_groupe", [e.name]), "ok")
	push_event(t.cid, {"k": "invite", "from": e.name})
	return ""


func _party_accept(e: Ent) -> String:
	var from := str(invites.get(e.cid, ""))
	invites.erase(e.cid)
	var o := pc(from)
	if o == null:
		return _err(e, Langue.m("jeu.cette_invitation_n_est_plus"))
	if party_of.has(e.cid):
		_party_leave(e.cid)
	var pid := str(party_of.get(from, ""))
	if pid == "":
		_party_n += 1
		pid = "g%d" % _party_n
		parties[pid] = {"chef": from, "membres": [from]}
		party_of[from] = pid
	if (parties[pid]["membres"] as Array).size() >= PARTY_MAX:
		return _err(e, Langue.m("jeu.ce_groupe_est_complet"))
	parties[pid]["membres"].append(e.cid)
	party_of[e.cid] = pid
	for m in parties[pid]["membres"]:
		if pc(str(m)) != null:
			tell(pc(str(m)), Langue.m("jeu.rejoint_le_groupe", [e.name]), "ok")
	return ""


## Groupe en "Full Share" : XP partagee plus loin, or et objets ramasses repartis entre tous.
func is_full_share(cid: String) -> bool:
	var pid := str(party_of.get(cid, ""))
	return pid != "" and str(parties[pid].get("partage", "normal")) == "full"


func _party_mode(e: Ent, mode: String) -> String:
	var pid := str(party_of.get(e.cid, ""))
	if pid == "" or str(parties[pid]["chef"]) != e.cid:
		return _err(e, Langue.m("jeu.seul_le_chef_du_groupe_choisit"))
	parties[pid]["partage"] = "full" if mode == "full" else "normal"
	var txt := Langue.m("jeu.partage_du_groupe_full_share_xp") if mode == "full" \
		else Langue.m("jeu.partage_du_groupe_normal_xp")
	for m in parties[pid]["membres"]:
		if pc(str(m)) != null:
			tell(pc(str(m)), txt, "ok")
	return ""


## Full Share : l'or est divise, l'objet va au membre suivant (a tour de role). Vrai si c'est fait.
func _share_pickup(e: Ent, d: Ent) -> bool:
	var mates := party_near(e, FULL_RANGE)
	if mates.size() < 2:
		return false
	var it: Dictionary = d.item
	if str(it["id"]) == "or":
		var q := int(it["q"])
		var each := q / mates.size()
		for o: Ent in mates:
			var g := each + (q - each * mates.size() if o == e else 0)
			if g > 0:
				_gold(o.cid, g, "partage")
				_fx(o.pos + Vector2(0, -24), Langue.m("jeu.or", [g]), "gold")
		_remove(d)
		return true
	var pid := str(party_of[e.cid])
	var n := mates.size()
	var start := int(parties[pid].get("tour", 0))
	for k in n:
		var o: Ent = mates[(start + k) % n]
		var before := int(it.get("q", 1))
		var left := _add_item(o.cid, it)
		if left >= before:
			continue   # sac plein : au suivant
		_noter_objet(o.cid, it, before - left)
		var what := RpgData.item_name(it) + (" ×%d" % (before - left) if before > 1 else "")
		for m: Ent in mates:
			log_to(m.cid, (Langue.m("jeu.je_recois_partage", [what])) if m == o else (Langue.m("jeu.recoit_partage", [o.name, what])), "info")
		_fx(o.pos + Vector2(0, -24), RpgData.item_name(it), "item")
		if left == 0:
			parties[pid]["tour"] = start + k + 1
			_remove(d)
			return true
		it["q"] = left   # une partie seulement : le reste va au suivant
	return false   # tous les sacs sont pleins : ramassage normal


func _party_leave(cid: String) -> void:
	var pid := str(party_of.get(cid, ""))
	if pid == "":
		return
	party_of.erase(cid)
	var mem: Array = parties[pid]["membres"]
	mem.erase(cid)
	var who: String = str(chars[cid]["nom"]) if chars.has(cid) else Langue.m("jeu.un_gloupon")
	for m in mem:
		if pc(str(m)) != null:
			tell(pc(str(m)), Langue.m("jeu.a_quitte_le_groupe", [who]), "info")
	if mem.size() <= 1:
		for m in mem:
			party_of.erase(m)
		parties.erase(pid)
	elif str(parties[pid]["chef"]) == cid:
		parties[pid]["chef"] = mem[0]


# ============================================================ echange entre joueurs (comme Silkroad)
# Chacun depose jusqu'a 5 objets et de l'or. Celui qui a propose confirme d'abord, puis l'autre : l'echange se fait.

func _trade_ask(e: Ent, t: Ent) -> String:
	if t == null or t.kind != "pc" or t == e or t.dead:
		return _err(e, Langue.m("jeu.il_faut_choisir_un_autre_2"))
	if trades.has(e.cid) or trades.has(t.cid):
		return _err(e, Langue.m("jeu.un_echange_est_deja_en_cours"))
	if e.pos.distance_to(t.pos) > TRADE_RANGE:
		return _err(e, Langue.m("jeu.approche_toi_de_pour_echanger", [t.name]))
	trade_asks[t.cid] = e.cid
	tell(e, Langue.m("jeu.proposition_d_echange_envoyee_a", [t.name]), "info")
	tell(t, Langue.m("jeu.te_propose_un_echange", [e.name]), "ok")
	push_event(t.cid, {"k": "trade", "from": e.name})
	return ""


func _trade_accept(e: Ent) -> String:
	var from := str(trade_asks.get(e.cid, ""))
	trade_asks.erase(e.cid)
	var o := pc(from)
	if o == null or o.dead or e.dead or trades.has(from) or trades.has(e.cid):
		return _err(e, Langue.m("jeu.cette_proposition_n_est_plus"))
	if o.pos.distance_to(e.pos) > TRADE_RANGE:
		return _err(e, Langue.m("jeu.est_trop_loin_pour_echanger", [o.name]))
	trades[from] = {"with": e.cid, "init": true, "items": [], "or": 0, "ok": false}
	trades[e.cid] = {"with": from, "init": false, "items": [], "or": 0, "ok": false}
	tell(o, Langue.m("jeu.accepte_l_echange", [e.name]), "ok")
	return ""


func _trade_change(e: Ent, k: String, cmd: Dictionary) -> String:
	if not trades.has(e.cid):
		return _err(e, Langue.m("jeu.aucun_echange_en_cours"))
	var me: Dictionary = trades[e.cid]
	var items: Array = me["items"]
	match k:
		"trade_put":
			var inv := _inv(e.cid)
			var i := int(cmd.get("i", -1))
			if i < 0 or i >= inv.size() or inv[i] == null:
				return ""
			if RpgQuetes.est_objet_de_quete(str(inv[i]["id"])):
				return _err(e, Langue.m("jeu.objet_de_quete"))
			if not inv[i].has("uid"):   # ancien objet sans numero : on lui en donne un
				inv[i]["uid"] = int(chars[e.cid]["uid"])
				chars[e.cid]["uid"] = int(chars[e.cid]["uid"]) + 1
			var uid := int(inv[i]["uid"])
			if items.has(uid):
				return ""
			if items.size() >= TRADE_MAX:
				return _err(e, Langue.m("jeu.objets_au_maximum_dans_un", [TRADE_MAX]))
			items.append(uid)
		"trade_take":
			items.erase(int(cmd.get("u", 0)))
		"trade_gold":
			var want := int(cmd.get("n", 0))
			if want > int(chars[e.cid]["or"]):
				return _err(e, Langue.m("jeu.je_n_ai_que_pieces_d_or", [int(chars[e.cid]["or"])]))
			me["or"] = maxi(0, want)
	# l'offre a change : les deux doivent confirmer a nouveau
	me["ok"] = false
	trades[str(me["with"])]["ok"] = false
	return ""


func _trade_ok(e: Ent) -> String:
	if not trades.has(e.cid):
		return _err(e, Langue.m("jeu.aucun_echange_en_cours"))
	var me: Dictionary = trades[e.cid]
	var oc := str(me["with"])
	var other: Dictionary = trades[oc]
	var o := pc(oc)
	if bool(me["init"]):
		me["ok"] = true
		if o != null:
			tell(o, Langue.m("jeu.a_confirme_l_echange_a_toi_de", [e.name]), "ok")
		return ""
	if not bool(other["ok"]):
		return _err(e, Langue.m("jeu.attends_que_confirme_d_abord", [(o.name if o != null else Langue.m("jeu.l_autre_joueur"))]))
	me["ok"] = true
	return _trade_do(oc, e.cid)


## Case du sac qui contient l'objet uid, ou -1.
func _uid_slot(cid: String, uid: int) -> int:
	var inv := _inv(cid)
	for i in inv.size():
		if inv[i] != null and int(inv[i].get("uid", -1)) == uid:
			return i
	return -1


func _trade_do(a: String, b: String) -> String:
	var ta: Dictionary = trades[a]
	var tb: Dictionary = trades[b]
	var slots := {a: [], b: []}
	for side in [[a, ta], [b, tb]]:
		for uid in side[1]["items"]:
			var i := _uid_slot(side[0], int(uid))
			if i < 0:
				_trade_end(a, Langue.m("jeu.un_objet_a_bouge_echange_annule"))
				return Langue.m("jeu.un_objet_a_bouge_echange_annule")
			slots[side[0]].append(i)
		if int(chars[side[0]]["or"]) < int(side[1]["or"]):
			_trade_end(a, Langue.m("jeu.pas_assez_d_or_echange_annule"))
			return Langue.m("jeu.pas_assez_d_or_echange_annule")
	# place dans les sacs (les cases donnees se liberent)
	var freed := {a: 0, b: 0}
	for cid in [a, b]:
		for i in slots[cid]:
			if int(i) < bag_places():
				freed[cid] = int(freed[cid]) + 1
	if free_slots(a) + int(freed[a]) < (slots[b] as Array).size() \
			or free_slots(b) + int(freed[b]) < (slots[a] as Array).size():
		_trade_end(a, Langue.m("jeu.un_des_sacs_est_trop_plein"))
		return Langue.m("jeu.sac_trop_plein")
	var give := {a: [], b: []}
	for cid in [a, b]:
		var inv := _inv(cid)
		for i in slots[cid]:
			give[cid].append(inv[i])
			inv[i] = null
	for it in give[a]:
		_add_item(b, it)
	for it in give[b]:
		_add_item(a, it)
	var ga := int(ta["or"])
	var gb := int(tb["or"])
	chars[a]["or"] = int(chars[a]["or"]) - ga + gb
	chars[b]["or"] = int(chars[b]["or"]) - gb + ga
	if store != null:
		store.journal(a, "echange", {"avec": b, "donne": give[a].size(), "recoit": give[b].size(), "or": gb - ga})
		store.journal(b, "echange", {"avec": a, "donne": give[b].size(), "recoit": give[a].size(), "or": ga - gb})
	trades.erase(a)
	trades.erase(b)
	for cid in [a, b]:
		var e := pc(cid)
		if e != null:
			tell(e, Langue.m("jeu.echange_reussi"), "ok")
			_derive(e)
	return ""


func _trade_end(cid: String, why: String) -> void:
	if not trades.has(cid):
		return
	var oc := str(trades[cid]["with"])
	trades.erase(cid)
	trades.erase(oc)
	for c in [cid, oc]:
		var e := pc(c)
		if e != null:
			tell(e, why, "warn")


## Echange annule si l'un s'eloigne, meurt ou quitte le monde.
func _check_trades() -> void:
	for cid in trades.keys():
		if not trades.has(cid):
			continue
		var e := pc(str(cid))
		var o := pc(str(trades[cid]["with"]))
		if e == null or o == null or e.dead or o.dead or e.pos.distance_to(o.pos) > TRADE_RANGE * 2.0:
			_trade_end(str(cid), Langue.m("jeu.trop_loin_echange_annule"))


func _trade_view(cid: String) -> Dictionary:
	if not trades.has(cid):
		return {}
	var me: Dictionary = trades[cid]
	var oc := str(me["with"])
	var out := {"avec": str(chars.get(oc, {}).get("nom", "?")), "init": me["init"]}
	for side in [["moi", cid], ["lui", oc]]:
		var t: Dictionary = trades[side[1]]
		var its: Array = []
		for uid in t["items"]:
			var i := _uid_slot(side[1], int(uid))
			if i >= 0:
				its.append(_inv(side[1])[i])
		out[side[0]] = {"items": its, "or": t["or"], "ok": t["ok"]}
	return out


## Un adversaire de duel, ou un ennemi de métier en tenue : on ne lui donne ni buff ni soin.
func is_enemy(a: Ent, b: Ent) -> bool:
	return is_duel(a, b) or (a != b and suited(a) and suited(b) and jobs_enemies(job_of(a.cid), job_of(b.cid)))


## Ceux qui frappent t, ou son transport, depuis moins de 3 secondes (les duels ne comptent pas).
func attackers_of(t: Ent) -> Array[Ent]:
	var out: Array[Ent] = []
	for v: Ent in [t, ents.get(t.cart)] if t.kind == "pc" else [t]:
		if v == null:
			continue
		for id in v.hit_by:
			var a: Ent = ents.get(id)
			if a != null and not a.dead and time - float(v.hit_by[id]) < 3.0 and not out.has(a):
				out.append(a)
	return out


func is_duel(a: Ent, b: Ent) -> bool:
	return a != null and b != null and a.kind == "pc" and b.kind == "pc" and str(duels.get(a.cid, "")) == b.cid


func _duel_ask(e: Ent, t: Ent) -> String:
	if t == null or t.kind != "pc" or t == e:
		return _err(e, Langue.m("jeu.il_faut_choisir_un_autre_2"))
	if duels.has(e.cid) or duels.has(t.cid):
		return _err(e, Langue.m("jeu.un_duel_est_deja_en_cours"))
	if in_town(e.pos) or in_town(t.pos):
		return _err(e, Langue.m("jeu.pas_de_duel_en_ville_sortez_des"))
	duel_asks[t.cid] = e.cid
	tell(e, Langue.m("jeu.defi_envoye_a", [t.name]), "info")
	tell(t, Langue.m("jeu.te_propose_un_duel_amical", [e.name]), "ok")
	push_event(t.cid, {"k": "duel", "from": e.name})
	return ""


func _duel_accept(e: Ent) -> String:
	var from := str(duel_asks.get(e.cid, ""))
	duel_asks.erase(e.cid)
	var o := pc(from)
	if o == null or o.dead or e.dead:
		return _err(e, Langue.m("jeu.ce_defi_n_est_plus_valable"))
	if o.pos.distance_to(e.pos) > 600.0:
		return _err(e, Langue.m("jeu.est_trop_loin_pour_un_duel", [o.name]))
	duels[e.cid] = from
	duels[from] = e.cid
	for x: Ent in [e, o]:
		tell(x, Langue.m("jeu.duel_contre_le_premier_a_1", [e.name, o.name]), "ok")
		x.target = (o if x == e else e).id
	return ""


## Fin d'un duel (loser = cid du perdant, winner = cid du gagnant ou "").
func _duel_end(loser: String, winner: String) -> void:
	var other := str(duels.get(loser, ""))
	if other == "":
		return
	duels.erase(loser)
	duels.erase(other)
	for x in [loser, other]:
		var o := pc(x)
		if o != null:
			if str(o.task.get("k", "")) in ["attack", "skill"]:
				_end_task(o, true)
			o.target = 0
			if winner != "":
				tell(o, Langue.m("jeu.duel_termine_a_gagne", [str(chars[winner]["nom"])]), "ok")
				if x == winner:
					_fx(o.pos + Vector2(0, -46), Langue.m("jeu.victoire"), "level")
			else:
				tell(o, Langue.m("jeu.duel_interrompu"), "info")


func _revive_other(e: Ent, t: Ent) -> String:
	if t == null or t.kind != "pc" or not t.dead:
		return _err(e, Langue.m("jeu.il_faut_choisir_un_gloupon_k_o"))
	if t.pos.distance_to(e.pos) > 120.0:
		return _err(e, Langue.m("jeu.je_dois_etre_tout_pres_de_lui"))
	var i := find_item(e.cid, "parchemin_resurrection")
	if i < 0:
		return _err(e, Langue.m("jeu.il_me_faut_un_parchemin_de"))
	_take(e.cid, i, 1)
	t.dead = false
	_derive(t)
	t.hp = t.hp_max * 0.3
	t.mp = t.mp_max * 0.3
	t.task = {"k": "idle"}
	tell(e, Langue.m("jeu.j_ai_releve", [t.name]), "ok")
	tell(t, Langue.m("jeu.m_a_releve", [e.name]), "ok")
	_fx(t.pos + Vector2(0, -30), Langue.m("jeu.debout"), "heal")
	if vm != null:
		vm.fire(t, "ev_revive", {})
	return ""


func _party_view(cid: String) -> Array:
	var out: Array = []
	for m in party_members(cid):
		if str(m) == cid:
			continue
		var o := pc(str(m))
		if o != null:
			out.append([o.id, o.name, snappedf(o.hp, 1.0), o.hp_max, RpgData.niveau_vu(chars[str(m)]), o.dead, snappedf(o.pos.x, 1.0), snappedf(o.pos.y, 1.0)])
	return out


# ============================================================ maitrises, competences, alchimie

func mastery_total(c: Dictionary) -> int:
	var n := 0
	for a in c.get("maitrises", {}):
		n += int(c["maitrises"][a])
	return n


func _mastery_up(e: Ent, a: String) -> String:
	var c: Dictionary = chars[e.cid]
	if not RpgData.section("arbres").has(a):
		return _err(e, Langue.m("jeu.je_ne_connais_pas_cette"))
	if not c.has("maitrises"):
		c["maitrises"] = {}
	var n := int(c["maitrises"].get(a, 0))
	if n >= int(c["niveau"]):
		return _err(e, Langue.m("jeu.une_maitrise_ne_peut_pas", [int(c["niveau"])]))
	if mastery_total(c) >= int(RpgData.num("progression", "maitrise_totale", 300)):
		return _err(e, Langue.m("jeu.j_ai_atteint_le_total_maximum"))
	var cost := RpgData.sp_mastery(n)
	if int(c["sp"]) < cost:
		return _err(e, Langue.m("jeu.il_me_faut_sp_pour_monter_cette", [cost]))
	c["sp"] = int(c["sp"]) - cost
	c["maitrises"][a] = n + 1
	_dirty[e.cid] = true
	_derive(e)
	tell(e, Langue.m("jeu.maitrise_niveau", [str(RpgData.section("arbres")[a]["label"]), n + 1]), "ok")
	return ""


## Rang d'une competence connue (0 = pas apprise).
static func rank_of(c: Dictionary, sid: String) -> int:
	return int(c.get("competences", {}).get(sid, 0))


## Maitrise demandee pour le rang r (un rang de plus tous les « palier_rang » niveaux).
static func rank_mastery(d: Dictionary, r: int) -> int:
	return int(d["maitrise"]) + int(RpgData.num("progression", "palier_rang", 10)) * (r - 1)


## Prix en SP du rang r.
static func rank_sp(d: Dictionary, r: int) -> int:
	return int(round(float(d["sp"]) * (1.0 + 0.5 * (r - 1))))


## Puissance du rang r (degats, soins) : +20 % par rang. Effets (bonus, poison) : +10 % par rang. (Reglable : regles.json.)
static func rank_power(r: int) -> float:
	return 1.0 + RpgData.num("progression", "rang_puissance", 0.2) * maxf(0.0, r - 1)


static func rank_effect(r: int) -> float:
	return 1.0 + RpgData.num("progression", "rang_effet", 0.1) * maxf(0.0, r - 1)


## Bonus d'une competence au rang r : sa propre liste (vitesse), sinon +10 % par rang.
static func skill_bonus(d: Dictionary, r: int) -> float:
	var l: Array = d.get("bonus_rangs", [])
	if not l.is_empty():
		return float(l[clampi(r, 1, l.size()) - 1])
	return float(d.get("bonus", 0.0)) * rank_effect(r)


## Une competence qui a maintenant moins de rangs : les SP des rangs en trop sont rendus.
static func rendre_rangs(c: Dictionary) -> void:
	var k: Dictionary = c.get("competences", {})
	for sid: String in k:
		var d := RpgData.skill(sid)
		while not d.is_empty() and int(k[sid]) > int(d.get("rangs", 1)):
			c["sp"] = int(c.get("sp", 0)) + rank_sp(d, int(k[sid]))
			k[sid] = int(k[sid]) - 1


## Mana d'une competence a son rang (+12 % par rang).
static func skill_mana(c: Dictionary, sid: String) -> float:
	var d := RpgData.skill(sid)
	return float(d.get("mana", 0)) * (1.0 + 0.12 * maxf(0.0, rank_of(c, sid) - 1))


## Apprendre une competence, ou monter son rang si elle est deja connue. "" si possible.
static func can_learn(c: Dictionary, sid: String) -> String:
	var d := RpgData.skill(sid)
	if d.is_empty():
		return Langue.m("jeu.je_ne_connais_pas_cette_2")
	var r := rank_of(c, sid) + 1
	if r > int(d.get("rangs", 1)):
		return Langue.m("jeu.est_deja_au_rang_maximum", [str(d["label"])])
	var need := rank_mastery(d, r)
	if int(c.get("maitrises", {}).get(str(d["arbre"]), 0)) < need:
		return Langue.m("jeu.il_faut_la_maitrise_au_niveau", [str(RpgData.section("arbres")[str(d["arbre"])]["label"]), need])
	if int(c["sp"]) < rank_sp(d, r):
		return Langue.m("jeu.il_me_faut_sp", [rank_sp(d, r)])
	return ""


func _learn(e: Ent, sid: String) -> String:
	var c: Dictionary = chars[e.cid]
	var why := can_learn(c, sid)
	if why != "":
		return _err(e, why)
	var d := RpgData.skill(sid)
	var r := rank_of(c, sid) + 1
	c["sp"] = int(c["sp"]) - rank_sp(d, r)
	if not c.has("competences"):
		c["competences"] = {}
	c["competences"][sid] = r
	_dirty[e.cid] = true
	_derive(e)
	if r == 1:
		_quest_progress(e, "apprendre", sid)
		tell(e, Langue.m("jeu.nouvelle_competence", [str(d["label"])]), "ok")
	else:
		tell(e, Langue.m("jeu.passe_au_rang", [str(d["label"]), r]), "ok")
	if str(d["type"]) == "passif":
		_skill_fx(str(d.get("fx", sid)), "", e.pos, e.pos, e.id)
	return ""


## Portee d'une competence (pixels) : sa portee propre, sinon celle de l'arme.
func skill_range(e: Ent, sid: String) -> float:
	var d := RpgData.skill(sid)
	var r := float(d.get("portee", 0))
	if str(d.get("type", "")) == "elan":
		return r
	return r if r > 0.0 else float(e.st.get("portee", 40)) + 14.0


## Une competence peut-elle etre lancee maintenant ? "" si oui, sinon la raison.
func skill_ready(e: Ent, sid: String) -> String:
	var c: Dictionary = chars[e.cid]
	var d := RpgData.skill(sid)
	if d.is_empty():
		return Langue.m("jeu.je_ne_connais_pas_cette_2")
	if not c.get("competences", {}).has(sid):
		return Langue.m("jeu.je_n_ai_pas_appris", [str(d["label"])])
	if stunned(e):
		return Langue.m("jeu.je_suis_gele") if e.buffs.has("gel") else Langue.m("jeu.je_suis_etourdi")
	if str(d["type"]) == "passif":
		return Langue.m("jeu.est_toujours_active", [str(d["label"])])
	var tree: Dictionary = RpgData.section("arbres").get(str(d["arbre"]), {})
	var armes: Array = tree.get("armes", [])
	if not armes.is_empty() and not armes.has(str(e.st.get("arme", ""))):
		return Langue.m("jeu.il_faut_une_arme_du_type", [Langue.petit(str(tree["label"]))])
	if not armes.is_empty() and arme_cassee(e) != "":
		return arme_cassee(e)
	if time < float(e.skill_cd.get(sid, 0.0)):
		return Langue.m("jeu.se_recharge", [str(d["label"])])
	if e.mp < skill_mana(c, sid):
		return Langue.m("jeu.pas_assez_de_mana")
	return ""


func _needs_target(d: Dictionary) -> bool:
	match str(d["type"]):
		"buff", "passif":
			return false
		"soin":
			return false
		"zone":
			return float(d.get("portee", 0)) > 0.0
	return true


func _skill(e: Ent, sid: String, tid: int, src: String) -> String:
	var why := skill_ready(e, sid)
	if why != "" and time < float(e.skill_cd.get(sid, 0.0)):
		# en recharge : pas de bulle au-dessus du personnage (ca encombre le combat)
		if vm != null:
			vm.fire(e, "ev_failed", {})
		return why
	if why != "":
		return _err(e, why)
	var d := RpgData.skill(sid)
	var t: Ent = ents.get(tid)
	if _needs_target(d):
		if t == null or t.dead or not can_hit(e, t):
			t = ents.get(e.target)
		if t == null or t.dead or not can_hit(e, t):
			return _err(e, Langue.m("jeu.il_me_faut_une_cible_pour", [str(d["label"])]))
		if in_town(e.pos) and in_town(t.pos):
			return _err(e, Langue.m("jeu.on_ne_se_bat_pas_en_ville"))
		e.target = t.id
		e.riding = false
		e.task = {"k": "skill", "s": sid, "t": t.id, "src": src}
		e.path = []
		return ""
	if not str(d["type"]) in ["buff", "soin"]:
		e.riding = false   # une attaque autour de soi ; les buffs et les soins se lancent depuis le transport
	# sans portée (buff d'arme ou d'élément, soin de zone) : pour moi, même si un allié est choisi ; jamais sur un ennemi
	if t != null and (t.kind != "pc" or t.dead or float(d.get("portee", 0)) <= 0.0 or is_enemy(e, t)):
		t = null
	if t != null and t.pos.distance_to(e.pos) > maxf(float(d.get("portee", 0)), 60.0) + 20.0:
		return _err(e, Langue.m("jeu.mon_allie_est_trop_loin"))
	if t != null and t != e and str(d["type"]) == "buff" and t.buffs.has(str(d["stat"])) \
			and float(t.buffs[str(d["stat"])][0]) > skill_bonus(d, maxi(1, rank_of(chars[e.cid], sid))) + 0.001:
		return _err(e, Langue.m("jeu.buff_plus_fort", [t.name]))   # on n'efface pas un meilleur buff que le sien
	if time < e.occupe:   # version 3D : apres le geste en cours
		if e.attend.size() < 3 and not e.attend.any(func(q: Array) -> bool: return q[0] == sid):
			e.attend.append([sid, t.id if t != null else e.id, src])
		return ""
	_cast_src = src
	var r := _cast(e, sid, t if t != null else e)
	_cast_src = ""
	return r


## Lance la competence (a portee). Renvoie "" ou la raison d'un echec.
func _cast(e: Ent, sid: String, t: Ent) -> String:
	var why := skill_ready(e, sid)
	if why != "":
		return why
	var d := RpgData.skill(sid)
	var c: Dictionary = chars[e.cid]
	e.mp -= skill_mana(c, sid)
	var rank := maxi(1, rank_of(c, sid))
	var fx_id := str(d.get("fx", sid))
	e.skill_cd[sid] = time + float(d["recharge"])
	e.cool = maxf(e.cool, 0.6)
	var origin := e.pos
	var center := t.pos
	var follow := 0
	var links := PackedVector2Array()
	var action := Action.SPELL
	if str(d["type"]) == "soin":
		action = Action.HEAL
	elif not bool(d.get("magique", false)) and str(d["type"]) in ["attaque", "elan", "multi", "zone", "debuff"]:
		action = Action.ATTACK
	_start_action(e, action, e.pos if is_riding(e) else t.pos, fx_id)   # sur le transport, il ne se tourne pas : la bête tournerait avec lui
	var mast := 1.0 + RpgData.num("progression", "maitrise_competence", 0.02) * int(c.get("maitrises", {}).get(str(d["arbre"]), 0))
	var mult := float(d.get("mult", 1.0)) * mast * rank_power(rank)
	var magic: bool = d.get("magique", false)
	var phys := 0.0 if magic else float(e.st["phys"]) * mult
	var mag := 0.0
	if magic:
		mag = (float(e.st["mag"]) + float(e.st["int"]) * 0.8 + e.level * 3.0) * mult
	var slow := float(d.get("ralenti", 0.0))
	var el := str(d["arbre"]) if magic and ELEMENTS.has(str(d["arbre"])) else ""   # etat anormal possible
	if str(e.task.get("src", "")) == "prog" or _cast_src == "prog":
		_quest_progress(e, "competence_programme", sid)
	var g := _geste(e, t, sid)
	if not g.is_empty():
		if not str(d["type"]) in ["buff", "soin"]:
			_cast_geste(e, t, sid, d, rank, phys, mag, slow, el, g)
			return ""
		e.cool = maxf(e.cool, float(g.back()) + 0.3)   # un soin ou un buff agit tout de suite ; le coup suivant laisse finir le geste
	match str(d["type"]):
		"attaque":
			_skill_hit(e, t, phys, mag, slow, el)
		"elan":
			_bondir(e, t)
			center = e.pos
			_skill_hit(e, t, phys, mag, slow, el)
		"multi":
			for v: Ent in _vises(t, d):
				if not v.dead:
					if magic and (links.is_empty() or links[-1] != v.pos):
						links.append(v.pos)
					_skill_hit(e, v, phys, mag, slow, el)
		"zone":
			center = t.pos if _needs_target(d) else e.pos
			_zone(e, center, d, phys, mag, slow, el)
		"debuff":
			follow = t.id
			_skill_hit(e, t, phys, mag, 0.0, el)
			if not t.dead:
				_affaiblir(e, t, d, rank)
		"soin":
			var heal := float(d.get("valeur", 50)) * (1.0 + float(e.st["int"]) / 50.0) * mast * rank_power(rank)
			var targets: Array[Ent] = []
			if d.has("rayon"):
				center = e.pos
				for o: Ent in near_ents(e.pos, 1):
					if o.kind == "pc" and not o.dead and o.pos.distance_to(e.pos) <= float(d["rayon"]):
						targets.append(o)
			else:
				targets.append(t if t.kind == "pc" and not t.dead and not is_duel(e, t) else e)
				center = targets[0].pos
				follow = targets[0].id
			for o: Ent in targets:
				o.hp = minf(o.hp_max, o.hp + heal)
				_fx(o.pos + Vector2(0, -20), "+%d" % int(heal), "heal")
		"buff":
			center = t.pos
			follow = t.id
			if str(d["stat"]) == "impregnation":
				# une seule a la fois ; puissance : maitrise de la magie et rang, comme les sorts
				e.buffs["impregnation"] = [float(d["bonus"]) * mast * rank_power(rank), time + float(d["duree"]), e.id, str(d["arbre"])]
				e.buff_de["impregnation"] = [sid, ""]
			else:
				t.buffs[str(d["stat"])] = [skill_bonus(d, rank), time + float(d["duree"])]
				t.buff_de[str(d["stat"])] = [sid, e.name if t != e else ""]
			if t == e:
				tell(e, Langue.m("jeu.pendant_s", [str(d["label"]), str(d.get("desc", "")), int(d["duree"])]), "ok")
			else:
				tell(e, Langue.m("jeu.buff_donne", [str(d["label"]), t.name, str(d.get("desc", "")), int(d["duree"])]), "ok")
				tell(t, Langue.m("jeu.buff_recu", [e.name, str(d["label"]), str(d.get("desc", "")), int(d["duree"])]), "ok")
	_skill_fx(fx_id, str(d["label"]) + (" %d" % rank if rank > 1 else ""), origin, center, follow, links)
	fx.back()["skill"]["sid"] = sid   # pour le son de la competence
	return ""


func _skill_hit(e: Ent, t: Ent, phys: float, mag: float, slow: float, el: String = "") -> void:
	if t.dead:
		return
	var dmg := _hit(e, t, phys, mag)
	if el != "" and dmg > 0.0:
		_apply_status(e, t, el, dmg, 1.0)
	if slow > 0.0 and not t.dead:
		slow *= 1.0 - (resist_of(t, "glace") if el == "glace" else 0.0)
		if t.buffs.has("vitesse"):
			slow = maxf(slow, -float(t.buffs["vitesse"][0]))   # un petit ralentissement n'en efface pas un plus fort
		t.buffs["vitesse"] = [-slow, time + 4.0]


func _cooldowns(e: Ent) -> Dictionary:
	var out := {}
	for sid in e.skill_cd:
		var left := float(e.skill_cd[sid]) - time
		if left > 0.0:
			out[sid] = snappedf(left, 0.1)
	if e.potion_cd > 0.0:
		out["potion"] = snappedf(e.potion_cd, 0.1)   # toutes les potions attendent ensemble
	return out


## Les bons effets d'un joueur, pour les icones de l'ecran : [competence, secondes restantes, qui l'a donnee ("" : lui)].
func _buff_list(o: Ent) -> Array:
	var out: Array = []
	for k in o.buffs:
		if o.buff_de.has(k) and float(o.buffs[k][0]) > 0.0:   # negatif : un ralentissement a pris la place
			out.append([o.buff_de[k][0], ceili(float(o.buffs[k][1]) - time), o.buff_de[k][1]])
	return out


func _buff_view(e: Ent) -> Dictionary:
	var out := {}
	for k in e.buffs:
		out[k] = [snappedf(float(e.buffs[k][0]), 0.01), snappedf(float(e.buffs[k][1]) - time, 0.1)]
	return out


## Chance de reussite pour passer un objet de +n a +n+1.
static func enhance_chance(plus: int) -> float:
	var r: Array = RpgData.section("alchimie").get("reussite", [1.0])
	return float(r[clampi(plus, 0, r.size() - 1)])


## Alchimie : ameliore l'objet du sac i avec l'elixir du sac x.
func _enhance(e: Ent, i: int, x: int) -> String:
	var inv := _inv(e.cid)
	if i < 0 or i >= inv.size() or inv[i] == null or x < 0 or x >= inv.size() or inv[x] == null:
		return _err(e, Langue.m("jeu.il_faut_un_equipement_et_un"))
	var it: Dictionary = inv[i]
	var el: Dictionary = inv[x]
	var d := RpgData.item(str(it["id"]))
	var de := RpgData.item(str(el["id"]))
	if str(de.get("type", "")) != "elixir":
		return _err(e, Langue.m("jeu.ce_n_est_pas_un_elixir"))
	if str(de["pour"]) != str(d.get("type", "")):
		return _err(e, Langue.m("jeu.cet_elixir_sert_pour", [Langue.m("jeu.pour_" + str(de["pour"]))]))
	if int(de["degre"]) < int(d.get("degre", 1)):
		return _err(e, Langue.m("jeu.il_faut_un_elixir_de_degre_ou", [int(d.get("degre", 1))]))
	var plus := int(it.get("plus", 0))
	if plus >= 10:
		return _err(e, Langue.m("jeu.cet_objet_est_deja_au_maximum"))
	_take(e.cid, x, 1)
	var base := enhance_chance(plus)
	var ch := with_luck(it, base)
	if ch > base:
		use_charge(it, "chance")
	if rng.randf() < ch + _use_powder(e, ch):
		it["plus"] = plus + 1
		_quest_progress(e, "alchimie", "")
		_fx(e.pos + Vector2(0, -30), "+%d !" % (plus + 1), "level")
		tell(e, Langue.m("jeu.reussi", [RpgData.item_name(it)]), "ok")
		if store != null:
			store.journal(e.cid, "alchimie", {"id": str(it["id"]), "plus": plus + 1, "ok": true})
		return ""
	var back := int(RpgData.section("alchimie").get("recul_a_partir_de", 4))
	if plus >= back:
		it["plus"] = plus - 1
		tell(e, Langue.m("jeu.rate_l_objet_redescend_a", [(plus - 1)]), "bad")
	else:
		tell(e, Langue.m("jeu.rate_l_elixir_est_perdu_l_objet"), "warn")
	_damage_item(e, it, plus)
	if store != null:
		store.journal(e.cid, "alchimie", {"id": str(it["id"]), "plus": plus + 1, "ok": false})
	if vm != null:
		vm.fire(e, "ev_failed", {})
	return "rate"


## Elixir rate sur un objet deja bien monte : sa solidite maximum peut baisser pour de bon (sauf charge de Stabilite).
func _damage_item(e: Ent, it: Dictionary, plus: int) -> void:
	var alc := RpgData.section("alchimie")
	if plus < int(alc.get("abime_a_partir_de", 5)) or not RpgData.item(str(it["id"])).has("durabilite") \
			or rng.randf() >= float(alc.get("abime_chance", 0.5)):
		return
	if use_charge(it, "stable"):
		tell(e, Langue.m("jeu.stabilite_la_solidite_de_l"), "info")
		return
	it["abime"] = mini(int(it.get("abime", 0)) + int(alc.get("abime_perte", 10)), int(alc.get("abime_max", 70)))
	it["dur"] = minf(float(it.get("dur", 0.0)), max_dur(it))
	tell(e, Langue.m("jeu.l_objet_est_abime_solidite", [int(max_dur(it))]), "bad")


## Poudre de chance : utilisee toute seule si j'en ai. Renvoie le bonus de reussite (0 sans poudre).
func _use_powder(e: Ent, base: float) -> float:
	if base >= 1.0 or not _take_powder(e):
		return 0.0
	tell(e, Langue.m("jeu.poudre_de_chance_utilisee", [int(float(RpgData.section("alchimie").get("poudre_bonus", 0.15)) * 100)]), "info")
	return float(RpgData.section("alchimie").get("poudre_bonus", 0.15))


func _take_powder(e: Ent) -> bool:
	var i := find_item(e.cid, "poudre_chance")
	if i < 0:
		return false
	_take(e.cid, i, 1)
	return true


## Retire n objets id du sac (sur plusieurs piles s'il le faut).
func _take_id(cid: String, id: String, n: int) -> void:
	var inv := _inv(cid)
	for i in inv.size():
		if n <= 0:
			return
		if inv[i] != null and str(inv[i]["id"]) == id:
			var k := mini(n, int(inv[i]["q"]))
			_take(cid, i, k)
			n -= k


## Option a charges (Chance, Stabilite) : un compteur, pas une valeur tiree.
static func is_charge(k: String) -> bool:
	return bool(RpgData.section("options").get(k, {}).get("charges", false))


## Valeur de l'option k sur l'equipement d, selon la qualite tiree (0 : la plus faible, 100 : la plus forte).
static func option_value(k: String, d: Dictionary, quality: float) -> int:
	var od: Dictionary = RpgData.section("options")[k]
	var deg := maxi(1, int(d.get("degre", 1))) if od.get("par_degre", false) else 1
	var lo := float(od.get("min_fixe", float(od["min"]) * deg))
	return roundi(lo + (float(od["max"]) * deg - lo) * quality / 100.0)


## Qualite (0 a 100 %) de l'option k de cet objet : 100 % = la meilleure valeur possible.
static func option_quality(it: Dictionary, k: String) -> int:
	var q: Dictionary = it.get("optq", {})
	if q.has(k):
		return int(q[k])
	if not RpgData.section("options").has(k):
		return 0
	var d := RpgData.item(str(it["id"]))   # sans qualite notee : retrouvee d'apres la valeur
	var lo := float(option_value(k, d, 0.0))
	return clampi(roundi((float((it.get("opt", {}) as Dictionary).get(k, 0)) - lo) / maxf(1.0, option_value(k, d, 100.0) - lo) * 100.0), 0, 100)


static func set_option(it: Dictionary, k: String, quality: int) -> void:
	if not it.has("opt"):
		it["opt"] = {}
	if is_charge(k):
		it["opt"][k] = mini(int(it["opt"].get(k, 0)) + 1, int(RpgData.section("alchimie").get("charges_max", 6)))
		return
	it["opt"][k] = option_value(k, RpgData.item(str(it["id"])), quality)
	if not it.has("optq"):
		it["optq"] = {}
	it["optq"][k] = quality


## Tire une qualite (regles "qualites" : beaucoup de petites, de rares grosses). tries tirages : le meilleur.
static func roll_quality(r: RandomNumberGenerator, tries := 1) -> int:
	var rows: Array = RpgData.section("alchimie").get("qualites", [[0, 1.0]])
	var best := 0
	for n in tries:
		var x := r.randf()
		for row in rows:
			x -= float(row[1])
			if x < 0.0:
				best = maxi(best, int(row[0]))
				break
	return best


## Depense une charge (Chance, Stabilite). false s'il n'y en a pas.
static func use_charge(it: Dictionary, k: String) -> bool:
	var opt: Dictionary = it.get("opt", {})
	if int(opt.get(k, 0)) <= 0:
		return false
	opt[k] = int(opt[k]) - 1
	if int(opt[k]) <= 0:
		opt.erase(k)
	return true


## Chance qu'une tablette de l'option k prenne (les charges prennent toujours).
static func imbue_chance(k: String) -> float:
	return 1.0 if is_charge(k) else float(RpgData.section("alchimie").get("tablette_reussite", 0.5))


## Elements necessaires pour une tablette.
static func imbue_cost() -> int:
	return int(RpgData.section("alchimie").get("elements_par_tablette", 5))


## Une charge de Chance sur l'objet : un peu plus de reussite pour un elixir.
static func with_luck(it: Dictionary, base: float) -> float:
	var lucky := int((it.get("opt", {}) as Dictionary).get("chance", 0)) > 0
	return minf(1.0, base + (float(RpgData.section("alchimie").get("chance_bonus", 0.05)) if lucky else 0.0))


## Categorie d'un equipement pour les options magiques : arme, armure, bouclier ou bijou.
static func opt_kind(d: Dictionary) -> String:
	return "bouclier" if d.get("blocage", false) else str(d.get("type", ""))


## Toutes les options qui vont sur cet equipement (il peut les porter toutes).
static func options_for(d: Dictionary) -> Array:
	var defs := RpgData.section("options")
	return defs.keys().filter(func(k: String) -> bool: return (defs[k].get("pour", []) as Array).has(opt_kind(d)))


## Alchimie : tablette (case x) + elements sur l'equipement (case i) : ajoute une option, ou refait son tirage.
func _imbue(e: Ent, i: int, x: int) -> String:
	var inv := _inv(e.cid)
	if i < 0 or i >= inv.size() or inv[i] == null or x < 0 or x >= inv.size() or inv[x] == null:
		return _err(e, Langue.m("jeu.il_faut_un_equipement_et_une"))
	var it: Dictionary = inv[i]
	var d := RpgData.item(str(it["id"]))
	var dt := RpgData.item(str(inv[x]["id"]))
	if str(dt.get("type", "")) != "tablette":
		return _err(e, Langue.m("jeu.ce_n_est_pas_une_tablette"))
	var k := str(dt["option"])
	var od: Dictionary = RpgData.section("options").get(k, {})
	if not (od.get("pour", []) as Array).has(opt_kind(d)):
		return _err(e, Langue.m("jeu.ne_va_pas_sur_cet_objet", [str(od.get("label", k))]))
	var had := int((it.get("opt", {}) as Dictionary).get(k, 0))
	var charge := is_charge(k)
	if charge and had >= int(RpgData.section("alchimie").get("charges_max", 6)):
		return _err(e, Langue.m("jeu.a_deja_toutes_ses_charges_sur", [str(od["label"])]))
	var el := "elem_" + str(od.get("element", "feu"))
	var cost := imbue_cost()
	if count_item(e.cid, el) < cost:
		return _err(e, Langue.m("jeu.il_me_faut_j_en_ai", [cost, Langue.petit(RpgData.label(el)), count_item(e.cid, el)]))
	_take(e.cid, x, 1)
	_take_id(e.cid, el, cost)
	var powder := not charge and _take_powder(e)
	if powder:
		tell(e, Langue.m("jeu.poudre_de_chance_utilisee_deux"), "info")
	if rng.randf() < imbue_chance(k):
		var q := 0 if charge else roll_quality(rng, 2 if powder else 1)
		set_option(it, k, q)
		_derive(e)
		var unit := " %" if od.get("pct", false) else ""
		var txt := Langue.m("jeu.charge_s", [od["label"], int(it["opt"][k])]) if charge else "%s +%d%s (+%d %%)" % [od["label"], int(it["opt"][k]), unit, q]
		_fx(e.pos + Vector2(0, -30), txt, "level")
		tell(e, Langue.m("jeu.reussi_2", [RpgData.item_name(it), txt, Langue.m("jeu.avant", [had, unit]) if had > 0 and not charge else ""]), "ok")
		if store != null:
			store.journal(e.cid, "option", {"id": str(it["id"]), "k": k, "v": int(it["opt"][k]), "q": q, "avant": had, "ok": true})
		return ""
	tell(e, Langue.m("jeu.rate_la_tablette_et_les"), "warn")
	if vm != null:
		vm.fire(e, "ev_failed", {})
	return "rate"


## Casser un objet du sac : butin de monstre -> un peu de chaque element ;
## equipement -> elements au hasard, parfois les tablettes de ses attributs et de la poudre de chance.
func _break(e: Ent, i: int) -> String:
	var inv := _inv(e.cid)
	if i < 0 or i >= inv.size() or inv[i] == null:
		return _err(e, Langue.m("jeu.il_n_y_a_rien_a_cet"))
	var it: Dictionary = inv[i]
	var d := RpgData.item(str(it["id"]))
	var t := str(d.get("type", ""))
	var gain := {}
	var els: Array = RpgData.section("elements").keys()
	var q := int(it.get("q", 1))
	if t == "butin" and not d.get("tresor", false):
		# chaque objet donne quelques elements, repartis au hasard : un peu de chaque
		var per := 1 + int(d.get("prix", 0)) / 6
		for n in q * per:
			var id := "elem_" + str(els[rng.randi_range(0, els.size() - 1)])
			gain[id] = int(gain.get(id, 0)) + 1
	elif t in ["arme", "armure", "bijou"]:
		var deg := maxi(1, int(d.get("degre", 1)))
		var total := rng.randi_range(3 * deg, 6 * deg) + 2 * int(it.get("plus", 0))
		for n in total:
			var id := "elem_" + str(els[rng.randi_range(0, els.size() - 1)])
			gain[id] = int(gain.get(id, 0)) + 1
		for k in (it.get("opt", {}) as Dictionary):
			if rng.randf() < 0.5 + 0.005 * option_quality(it, str(k)):
				gain["tablette_" + str(k)] = int(gain.get("tablette_" + str(k), 0)) + 1
		var pw := rng.randi_range(0, 1 + int(it.get("rar", 0)))
		if pw > 0:
			gain["poudre_chance"] = pw
	elif d.get("tresor", false):
		return _err(e, Langue.m("jeu.un_tresor_ca_ne_se_casse_pas"))
	else:
		return _err(e, Langue.m("jeu.ca_ne_se_casse_pas"))
	# place : les piles existantes suffisent, sinon une case libre par nouvel objet (la case cassee se libere)
	var need := 0
	for id in gain:
		if find_item(e.cid, str(id)) < 0 and not POCHE.has(str(id)):
			need += 1
	if free_slots(e.cid) + 1 < need:
		return _err(e, Langue.m("jeu.fais_un_peu_de_place_dans_ton"))
	var what := RpgData.item_name(it) + (" ×%d" % q if q > 1 else "")
	inv[i] = null
	var parts: Array = []
	for id in gain:
		_add_item(e.cid, {"id": str(id), "q": int(gain[id]), "plus": 0, "rar": 0})
		parts.append("%d %s" % [int(gain[id]), Langue.petit(RpgData.label(str(id)))])
	tell(e, Langue.m("jeu.casse", [what, ", ".join(parts)]), "ok")
	_fx(e.pos + Vector2(0, -30), Langue.m("jeu.casse_2"), "item")
	if store != null:
		store.journal(e.cid, "casse", {"id": str(it["id"]), "q": q, "gain": gain})
	return ""


## Morphologie 3D (Rare Earth Road Online) : choisie à la page de création, gardée dans le personnage (« corps ») et montrée
## aux autres joueurs : chaque ligne de personnage porte son empreinte, et la vue joint les corps toutes les 2 s.
## {macros: {nom: 0..1}, reglages: {id: -1..1}, visage: 0..1, peau, coupe, couleur_cheveux}
const CORPS_TEXTES := {"peau": 32, "coupe": 32, "couleur_cheveux": 9}


static func corps_hash(b: Variant) -> int:
	if not (b is Dictionary) or (b as Dictionary).is_empty():
		return 0
	return (hash(b) & 0x3fffffff) | 1


## A la page de creation, c'est gratuit ; ensuite, il faut un parchemin de refonte : celui qu'on m'a offert d'abord.
func _set_body(e: Ent, b: Variant) -> String:
	if not (b is Dictionary):
		return _err(e, Langue.m("jeu.apparence_invalide"))
	var creation := _sans_corps(chars[e.cid]) and _jamais_joue(chars[e.cid])
	if not creation:
		var i := find_item(e.cid, REFONTE[0])
		if i < 0:
			i = find_item(e.cid, REFONTE[1])
		if i < 0:
			return _err(e, Langue.m("jeu.refonte_il_faut"))
		_take(e.cid, i, 1)
	var src: Dictionary = b
	var out := {"macros": {}, "reglages": {}, "visage": 0.0}
	var v: Variant = src.get("visage", 0.0)
	if v is float or v is int:
		out["visage"] = clampf(float(v), 0.0, 1.0)
	for part: Array in [["macros", 0.0, 1.0, 32, 32], ["reglages", -1.0, 1.0, 400, 64]]:
		var d: Variant = src.get(part[0], {})
		if not (d is Dictionary):
			continue
		for k in d:
			var x: Variant = d[k]
			if (x is float or x is int) and (out[part[0]] as Dictionary).size() < int(part[3]) and str(k).length() <= int(part[4]):
				out[part[0]][str(k)] = clampf(float(x), float(part[1]), float(part[2]))
	for k in CORPS_TEXTES:
		if src.get(k) is String:
			out[k] = str(src[k]).left(int(CORPS_TEXTES[k]))
	chars[e.cid]["corps"] = out
	e.corps_h = corps_hash(out)
	_dirty[e.cid] = true
	if not creation:
		tell(e, Langue.m("jeu.refonte_faite"), "ok")
	return ""


# ------------------------------------------------------------ parchemins qui refont le personnage (serveur : parchemins.rs)

const REFONTE := ["parchemin_apparence_offert", "parchemin_apparence"]


static func _sans_corps(c: Dictionary) -> bool:
	return not (c.get("corps") is Dictionary) or (c["corps"] as Dictionary).is_empty()


static func _jamais_joue(c: Dictionary) -> bool:
	return int(c["niveau"]) <= 1 and int(c["xp"]) == 0


## Il entre dans la version 3D. Un personnage qui a deja joue sans jamais choisir son corps (ne dans la version 2D) recoit
## un parchemin de refonte, une seule fois. Sac plein : a sa prochaine entree.
func _offrir_la_refonte(e: Ent) -> void:
	var c: Dictionary = chars[e.cid]
	if not _sans_corps(c) or _jamais_joue(c) or c.has("cadeau_3d"):
		return
	if _add_item(e.cid, {"id": REFONTE[0], "q": 1, "plus": 0, "rar": 0}) > 0:
		tell(e, Langue.m("jeu.refonte_sac_plein"), "warn")
		return
	c["cadeau_3d"] = true
	_dirty[e.cid] = true
	tell(e, Langue.m("jeu.refonte_offerte"), "ok")


## Ce que rendrait une remise a zero : les SP d'une competence (tous ses rangs), ou les points mis en STR ou en INT.
static func sp_rendus(c: Dictionary, sid: String) -> int:
	var d := RpgData.skill(sid)
	var out := 0
	for r in range(1, rank_of(c, sid) + 1):
		out += rank_sp(d, r)
	return out


static func points_rendus(c: Dictionary, s: String) -> int:
	return int(c[s]) - int(RpgData.num("stats", s + "_depart", 10))


## Un parchemin « a la main » : jamais par un programme. sid : la competence choisie.
func _lire_a_la_main(e: Ent, i: int, effet: String, sid: String, src: String) -> String:
	var c: Dictionary = chars[e.cid]
	if src == "prog":
		return _err(e, Langue.m("jeu.parchemin_a_la_main"))
	match effet:
		"competence":
			if RpgData.skill(sid).is_empty() or rank_of(c, sid) <= 0:
				return _err(e, Langue.m("jeu.parchemin_choisir"))
			var sp := sp_rendus(c, sid)
			_take(e.cid, i, 1)
			(c["competences"] as Dictionary).erase(sid)
			c["sp"] = int(c["sp"]) + sp
			if c.get("barre") is Array:
				c["barre"] = (c["barre"] as Array).map(func(b: Variant) -> Dictionary:
					return {} if b is Dictionary and str(b.get("t", "")) == "skill" and str(b.get("id", "")) == sid else b)
			e.attend = e.attend.filter(func(q: Array) -> bool: return q[0] != sid)
			if str(e.task.get("k", "")) == "skill" and str(e.task.get("s", "")) == sid:
				e.task = {"k": "idle"}
			tell(e, Langue.m("jeu.parchemin_competence_fait", [str(RpgData.skill(sid)["label"]), sp]), "ok")
		"str", "int":
			var points := points_rendus(c, effet)
			if points <= 0:
				return _err(e, Langue.m("jeu.parchemin_aucun_point", [effet.to_upper()]))
			_take(e.cid, i, 1)
			c[effet] = int(c[effet]) - points
			c["points"] = int(c["points"]) + points
			tell(e, Langue.m("jeu.parchemin_points_fait" + ("" if effet == "str" else "_int"), [effet.to_upper(), int(c[effet]), points]), "ok")
		_:
			return _err(e, Langue.m("jeu.parchemin_en_3d"))   # la version 3D ouvre sa page, puis envoie « corps »
	_dirty[e.cid] = true
	_derive(e)
	return ""


func _err(e: Ent, msg: String) -> String:
	tell(e, msg, "warn")
	if vm != null:
		vm.fire(e, "ev_failed", {})
	return msg


func _use(e: Ent, i: int, src: String, choix := "") -> String:
	var inv := _inv(e.cid)
	if i < 0 or i >= inv.size() or inv[i] == null:
		return _err(e, Langue.m("jeu.il_n_y_a_rien_a_cet"))
	var it: Dictionary = inv[i]
	var d := RpgData.item(str(it["id"]))
	match str(d.get("type", "")):
		"potion":
			if e.potion_cd > 0.0:
				return _err(e, Langue.m("jeu.j_ai_deja_bu_une_potion_il"))
			var before := e.hp / e.hp_max
			if str(d["effet"]) == "vie":
				e.hp = minf(e.hp_max, e.hp + float(d["valeur"]))
				_fx(e.pos + Vector2(0, -20), "+%d" % int(d["valeur"]), "heal")
			else:
				e.mp = minf(e.mp_max, e.mp + float(d["valeur"]))
				_fx(e.pos + Vector2(0, -20), Langue.m("jeu.mana", [int(d["valeur"])]), "mana")
			e.potion_cd = float(d.get("recharge", 1.0))
			_take(e.cid, i, 1)
			if src == "prog" and str(d["effet"]) == "vie" and before < 0.4:
				_quest_progress(e, "potion_programme", "")
			if find_item(e.cid, str(it["id"])) < 0 and vm != null:
				vm.fire(e, "ev_no_potion", {})
		"parchemin":
			if d.get("a_la_main", false):
				return _lire_a_la_main(e, i, str(d["effet"]), choix, src)
			if str(d["effet"]) == "repaire":
				return _den_start(e, d, src)
			if str(d["effet"]) == "retour":
				return _home_start(e, d, src)
			else:
				return _err(e, Langue.m("jeu.ce_parchemin_sert_a_ressusciter"))
		"monture":
			return _horse_mount(e, str(d.get("monture", it["id"])))
		"transport":
			return _cart_out(e, i)
		"pilule":
			return _pill(e, i, d)
		"arme", "armure", "bijou":
			return _equip(e, i)
		"familier":
			var c: Dictionary = chars[e.cid]
			var kind := str(d["familier"])
			if ents.has(e.pet):
				var was := ents[e.pet].type as String
				_remove(ents[e.pet])
				e.pet = 0
				c["familier"] = ""
				if was == kind:
					tell(e, Langue.m("jeu.mon_rentre_se_reposer", [str(RpgData.section("familiers")[kind]["label"])]), "info")
					return ""
			c["familier"] = kind
			_spawn_pet(e, kind)
			tell(e, Langue.m("jeu.mon_arrive", [str(RpgData.section("familiers")[kind]["label"]), str(RpgData.section("familiers")[kind]["desc"])]), "ok")
		_:
			return _err(e, Langue.m("jeu.je_ne_peux_pas_utiliser_ca"))
	return ""


func _slot_for(e: Ent, d: Dictionary) -> String:
	var t := str(d.get("type", ""))
	if t == "arme":
		return "arme"
	var s := str(d.get("slot", ""))
	if s == "anneau":
		var eq: Dictionary = chars[e.cid]["eq"]
		return "anneau2" if eq.has("anneau1") and not eq.has("anneau2") else "anneau1"
	return s


func _equip(e: Ent, i: int, want := "") -> String:
	var c: Dictionary = chars[e.cid]
	var inv := _inv(e.cid)
	if i < 0 or i >= inv.size() or inv[i] == null:
		return _err(e, Langue.m("jeu.il_n_y_a_rien_a_cet"))
	var it: Dictionary = inv[i]
	var d := RpgData.item(str(it["id"]))
	var slot := _slot_for(e, d)
	if want != "" and want != slot:
		# glisser sur un emplacement precis : seulement s'il convient (les deux anneaux sont interchangeables)
		if str(d.get("slot", "")) == "anneau" and want in ["anneau1", "anneau2"]:
			slot = want
		else:
			return _err(e, Langue.m("jeu.ca_ne_va_pas_a_cet_endroit"))
	if slot == "" or not (RpgData.rules()["emplacements"] as Array).has(slot):
		return _err(e, Langue.m("jeu.ca_ne_s_equipe_pas"))
	if int(c["niveau"]) < int(d.get("niveau", 1)):
		return _err(e, Langue.m("jeu.il_faut_etre_niveau_pour", [int(d["niveau"])]))
	var eq: Dictionary = c["eq"]
	# une arme a deux mains libere la main gauche
	if slot == "arme" and RpgData.weapon_kind(str(d["arme"])).get("deux_mains", false) and eq.has("secondaire"):
		if free_slots(e.cid) < 1:
			return _err(e, Langue.m("jeu.mon_inventaire_est_plein"))
		_unequip(e, "secondaire")
	if slot == "secondaire" and eq.has("arme") and RpgData.weapon_kind(str(RpgData.item(str(eq["arme"]["id"])).get("arme", ""))).get("deux_mains", false):
		return _err(e, Langue.m("jeu.mon_arme_se_tient_a_deux_mains"))
	inv[i] = eq.get(slot, null)
	eq[slot] = it
	_derive(e)
	return ""


func _unequip(e: Ent, slot: String, to := -1) -> String:
	var eq: Dictionary = chars[e.cid]["eq"]
	if not eq.has(slot):
		return _err(e, Langue.m("jeu.rien_n_est_equipe_ici"))
	var inv := _inv(e.cid)
	if to >= 0 and to < inv.size():
		if not slot_accepts(to, str(eq[slot]["id"])):
			return _err(e, Langue.m("jeu.cette_case_est_reservee_a_la"))
		if inv[to] == null:
			inv[to] = eq[slot]
			eq.erase(slot)
			_derive(e)
			return ""
		return _equip(e, to, slot)   # case occupee : on echange si l'objet convient a cet emplacement
	var fi := _free_slot_for(e.cid, str(eq[slot]["id"]))
	if fi >= 0:
		inv[fi] = eq[slot]
		eq.erase(slot)
		_derive(e)
		return ""
	return _err(e, Langue.m("jeu.mon_inventaire_est_plein"))


func _buy(e: Ent, id: String, n: int) -> String:
	var npc := near_npc(e, "vend")
	if npc == null:
		return _err(e, Langue.m("jeu.il_faut_etre_a_cote_d_un_2"))
	if not (RpgData.npc(npc.type)["vend"] as Array).has(id):
		return _err(e, Langue.m("jeu.ne_vend_pas_ca", [npc.name]))
	var d := RpgData.item(id)
	var price := int(d.get("prix", 1)) * n
	if int(chars[e.cid]["or"]) < price:
		return _err(e, Langue.m("jeu.il_me_manque_pieces_d_or", [(price - int(chars[e.cid]["or"]))]))
	var need := ceili(float(n) / RpgData.stack_max(id)) if RpgData.stack_max(id) > 1 else n
	if free_slots(e.cid) < need and find_item(e.cid, id) < 0:
		return _err(e, Langue.m("jeu.mon_inventaire_est_plein"))
	var it := {"id": id, "q": n, "plus": 0, "rar": 0}
	if d.has("durabilite"):
		it["dur"] = float(d["durabilite"])
	var left := _add_item(e.cid, it)
	var bought := n - left
	_gold(e.cid, -int(d.get("prix", 1)) * bought, "achat")
	if left > 0:
		tell(e, Langue.m("jeu.mon_inventaire_est_plein_j_en", [bought]), "warn")
	return ""


## Stats de base d'un equipement (celles qu'un drop de monstre peut modifier).
static func base_keys(d: Dictionary) -> Array:
	var out: Array = ITEM_STATS.filter(func(k: String) -> bool: return d.has(k))
	if str(d.get("type", "")) == "arme":
		out.append("portee")
	if d.has("durabilite"):
		out.append("dur")
	return out


## Drop de monstre : la moitie de ses stats de base au moins, changees au hasard (les deux absorptions d'un bijou).
## Normal : -5 a +40 % · Etoile : +30 a +100 % · Lune : +50 a +100 % · Soleil : +75 a +100 %.
## La premiere stat changee est toujours une stat de combat (jamais la seule solidite).
## Reglable dans regles.json, « butin » : "sceau_tirage" [[min, max] par sceau] et "sceau_tout" (un objet Seal of a toutes ses stats changees).
static func roll_base(d: Dictionary, rar: int, r: RandomNumberGenerator) -> Dictionary:
	var pool := base_keys(d)
	var out := {}
	var bt := RpgData.section("butin")
	var bornes: Array = bt.get("sceau_tirage", [[-5, 40], [30, 100], [50, 100], [75, 100], [90, 100]])[clampi(rar, 0, 4)]
	for i in r.randi_range(ceili(pool.size() / 2.0), pool.size() - 1) if pool.size() > 2 and not (rar > 0 and bt.get("sceau_tout", false)) else pool.size():
		var choices: Array = pool if i > 0 else pool.filter(func(x: String) -> bool: return x != "dur")
		if choices.is_empty():
			choices = pool
		var k: String = choices[r.randi_range(0, choices.size() - 1)]
		pool.erase(k)
		var v := r.randi_range(int(bornes[0]), int(bornes[1]))
		out[k] = v if v != 0 else 5
	return out


## Une arme, une armure ou un bijou donné par une quête : déjà amélioré, avec des options et toutes ses stats de base montées
## (regles.json, « butin » : "quete").
static func roll_reward(it: Dictionary, r: RandomNumberGenerator) -> void:
	var d := RpgData.item(str(it["id"]))
	var regle: Dictionary = RpgData.section("butin").get("quete", {})
	if regle.is_empty() or not str(d.get("type", "")) in ["arme", "armure", "bijou"]:
		return
	it["plus"] = int(regle["plus"])
	roll_options(it, r.randi_range(int(regle["options"][0]), int(regle["options"][1])), r)
	var bs := {}
	for k: String in base_keys(d):
		bs[k] = r.randi_range(int(regle["stats"][0]), int(regle["stats"][1]))
	it["bs"] = bs


## Multiplicateur d'une stat de base de cet exemplaire (1.0 = comme l'objet d'origine).
static func bs_mult(it: Dictionary, k: String) -> float:
	return 1.0 + float((it.get("bs", {}) as Dictionary).get(k, 0)) / 100.0


## Solidite maximale de cet exemplaire.
static func max_dur(it: Dictionary) -> float:
	return round(float(RpgData.item(str(it["id"])).get("durabilite", 0)) * bs_mult(it, "dur")
		* (1.0 + float((it.get("opt", {}) as Dictionary).get("durabilite", 0)) / 100.0) * (1.0 - float(it.get("abime", 0)) / 100.0))


## Options magiques au hasard sur un objet de monstre : n options differentes, meme tirage que les tablettes.
static func roll_options(it: Dictionary, n: int, r: RandomNumberGenerator) -> void:
	var pool := options_for(RpgData.item(str(it["id"])))
	for i in mini(n, pool.size()):
		set_option(it, pool.pop_at(r.randi_range(0, pool.size() - 1)), roll_quality(r))


## Prix de revente d'un objet : une part de son prix (un quart), ou son montant à lui, puis plus avec un sceau, un +N et des options.
## Les réglages de l'appli d'équilibrage ne sont dans les règles que s'ils ont changé. Pareil dans le serveur : objets.rs, prix_de_vente.
static func sell_price(it: Dictionary) -> int:
	var d := RpgData.item(str(it["id"]))
	if float(d.get("prix", 0)) <= 0:
		return 0
	var r := RpgData.section("reprise")
	var sceau := RpgData.rarity(int(it.get("rar", 0)))
	var p := float(d["reprise"]) if d.has("reprise") else float(d["prix"]) * float(r.get("part", 0.25))
	p *= 1.0 + (float(sceau["reprise"]) if sceau.has("reprise") else float(sceau.get("bonus", 0.0)) * 2.0)
	p *= 1.0 + float(r.get("plus", 0.2)) * int(it.get("plus", 0)) + float(r.get("option", 0.25)) * (it.get("opt", {}) as Dictionary).size()
	return maxi(1, int(p))


func _sell(e: Ent, i: int, n: int) -> String:
	if near_npc(e, "vend") == null:
		return _err(e, Langue.m("jeu.il_faut_etre_a_cote_d_un_2"))
	var inv := _inv(e.cid)
	if i < 0 or i >= inv.size() or inv[i] == null:
		return _err(e, Langue.m("jeu.il_n_y_a_rien_a_cet"))
	if RpgQuetes.est_objet_de_quete(str(inv[i]["id"])):
		return _err(e, Langue.m("jeu.objet_de_quete"))
	var it: Dictionary = inv[i]
	var q := int(it["q"]) if n <= 0 else mini(n, int(it["q"]))
	var gold := sell_price(it) * q
	_take(e.cid, i, q)
	_gold(e.cid, gold, "vente")
	_fx(e.pos + Vector2(0, -24), Langue.m("jeu.or", [gold]), "gold")
	return ""


func repair_cost(cid: String) -> int:
	var cost := 0.0
	for s in chars[cid]["eq"]:
		var o: Dictionary = chars[cid]["eq"][s]
		var d := RpgData.item(str(o["id"]))
		if d.has("durabilite"):
			cost += maxf(0.0, max_dur(o) - float(o.get("dur", 0))) / maxf(1.0, max_dur(o)) * float(d.get("prix", 0)) * 0.1
	return int(ceil(cost))


func _repair(e: Ent) -> String:
	if near_npc(e, "repare") == null:
		return _err(e, Langue.m("jeu.il_faut_etre_a_cote_du_forgeron"))
	var cost := repair_cost(e.cid)
	if cost <= 0:
		return _err(e, Langue.m("jeu.mon_equipement_n_a_pas_besoin"))
	if int(chars[e.cid]["or"]) < cost:
		return _err(e, Langue.m("jeu.la_reparation_coute_pieces_d_or", [cost]))
	_gold(e.cid, -cost, "reparation")
	for s in chars[e.cid]["eq"]:
		var o: Dictionary = chars[e.cid]["eq"][s]
		var d := RpgData.item(str(o["id"]))
		if d.has("durabilite"):
			o["dur"] = max_dur(o)
	_derive(e)
	tell(e, Langue.m("jeu.equipement_repare_or", [cost]), "ok")
	return ""


# --- coffre : plusieurs pages de la meme taille. La premiere est chars[cid]["stock"], les suivantes sont dans "stock_pages".

static func stock_pages() -> int:
	return int(RpgData.section("inventaire").get("pages", 1))


func stock_page(cid: String, p: int) -> Array:
	var c: Dictionary = chars[cid]
	if clampi(p, 0, stock_pages() - 1) == 0:
		return c["stock"]
	if not (c.get("stock_pages") is Array):
		c["stock_pages"] = []
	var l: Array = c["stock_pages"]
	while l.size() < stock_pages() - 1:
		l.append([])
	return l[clampi(p, 1, stock_pages() - 1) - 1]


## Range un objet dans une page : sur les piles du meme objet, puis a la suite. false : page pleine (le reste est dans it).
func _stock_add(st: Array, it: Dictionary) -> bool:
	var mx := RpgData.stack_max(str(it["id"]))
	if mx > 1:
		for s in st:
			if s != null and str(s["id"]) == str(it["id"]) and int(s.get("plus", 0)) == int(it.get("plus", 0)) and int(s["q"]) < mx:
				var put := mini(int(it["q"]), mx - int(s["q"]))
				s["q"] = int(s["q"]) + put
				it["q"] = int(it["q"]) - put
				if int(it["q"]) <= 0:
					return true
	if st.size() >= int(RpgData.section("inventaire").get("stockage", 60)):
		return false
	st.append(it)
	return true


## Le coffre de ma guilde (gu) marche comme le mien, mais près du maître de guilde. Pourquoi c'est non ("" : c'est bon).
func _coffre_non(e: Ent, gu: bool) -> String:
	if gu:
		return RpgGuildes.coffre_non(self, e)
	return Langue.m("jeu.il_faut_etre_a_cote_du_gardien") if near_npc(e, "stockage") == null else ""


func _coffre_page(e: Ent, p: int, gu: bool) -> Array:
	return RpgGuildes.page(self, e.cid, p) if gu else stock_page(e.cid, p)


## Coffre partagé : un autre membre a pu bouger les objets depuis mon image ; cle = l'objet que j'ai cru prendre.
func _coffre_bouge(it: Variant, gu: bool, cle: String) -> bool:
	return gu and it != null and cle != "" and cle != "%s/%d" % [it["id"], int(it.get("uid", 0))]


## Un objet a bougé dans le coffre de la guilde : elle et le personnage sont sauvegardés ensemble, et c'est noté dans le journal.
func _coffre_note(e: Ent, gu: bool, quoi: String, id: String, q: int) -> void:
	if not gu:
		return
	_dirty[e.cid] = true
	RpgGuildes.noter(self, RpgGuildes.de(self, e.cid))
	if store != null and quoi != "":
		store.journal(e.cid, quoi, {"id": id, "q": q, "guilde": guilde_de[e.cid]})


func _stock_put(e: Ent, i: int, p: int, gu := false) -> String:
	var non := _coffre_non(e, gu)
	if non != "":
		return _err(e, non)
	var inv := _inv(e.cid)
	if i < 0 or i >= inv.size() or inv[i] == null:
		return _err(e, Langue.m("jeu.il_n_y_a_rien_a_cet"))
	if RpgQuetes.est_objet_de_quete(str(inv[i]["id"])):
		return _err(e, Langue.m("jeu.objet_de_quete"))
	var id := str(inv[i]["id"])
	var q := int(inv[i].get("q", 1))
	var plein := not _stock_add(_coffre_page(e, p, gu), inv[i])
	_coffre_note(e, gu, "guilde +objet", id, q - (int(inv[i].get("q", 1)) if plein else 0))
	if not plein:
		if gu:   # numéro propre à ce coffre : ceux des personnages se ressemblent
			var g := RpgGuildes.de(self, e.cid)
			inv[i]["uid"] = int(g["uid"])
			g["uid"] = int(g["uid"]) + 1
		inv[i] = null
	return _err(e, Langue.m("jeu.le_coffre_est_plein")) if plein else ""


## Jeter un objet du sac par terre : il tombe a mes pieds (tout le monde peut le ramasser) et disparait comme un butin.
func _throw(e: Ent, i: int) -> String:
	var inv := _inv(e.cid)
	if i < 0 or i >= inv.size() or inv[i] == null:
		return _err(e, Langue.m("jeu.il_n_y_a_rien_a_cet"))
	if e.dead:
		return _err(e, Langue.m("jeu.je_suis_k_o"))
	if RpgQuetes.est_objet_de_quete(str(inv[i]["id"])):
		return _err(e, Langue.m("jeu.objet_de_quete"))
	var it: Dictionary = inv[i]
	inv[i] = null
	if store != null:
		store.journal(e.cid, "-objet", {"id": str(it["id"]), "q": int(it.get("q", 1)), "jete": true})
	_drop(e.pos, it, "")
	return ""


## Ranger le coffre : la case a va sur la case b (echange, ou regroupe une pile du meme objet).
func _stock_move(e: Ent, a: int, b: int, p: int, gu := false, cle := "") -> String:
	var non := _coffre_non(e, gu)
	if non != "":
		return _err(e, non)
	var st := _coffre_page(e, p, gu)
	if a < 0 or b < 0 or a >= st.size() or b >= st.size() or a == b or st[a] == null or st[b] == null:
		return ""
	if _coffre_bouge(st[a], gu, cle):
		return _err(e, Langue.m("jeu.guilde_coffre_bouge"))
	_coffre_note(e, gu, "", "", 0)
	var x: Dictionary = st[a]
	var y: Dictionary = st[b]
	var mx := RpgData.stack_max(str(x["id"]))
	if str(y["id"]) == str(x["id"]) and mx > 1 and int(y["q"]) < mx and int(y.get("plus", 0)) == int(x.get("plus", 0)):
		var put := mini(int(x["q"]), mx - int(y["q"]))
		y["q"] = int(y["q"]) + put
		x["q"] = int(x["q"]) - put
		if int(x["q"]) <= 0:
			st.remove_at(a)
		return ""
	st[a] = y
	st[b] = x
	return ""


## Changer un objet de page : la case a de la page p va dans la page vers.
func _stock_vers(e: Ent, a: int, p: int, vers: int, gu := false, cle := "") -> String:
	var non := _coffre_non(e, gu)
	if non != "":
		return _err(e, non)
	if mini(p, vers) < 0 or maxi(p, vers) >= (RpgGuildes.nb_pages(self, e.cid) if gu else stock_pages()) or p == vers:
		return ""
	var st := _coffre_page(e, p, gu)
	if a < 0 or a >= st.size() or st[a] == null:
		return ""
	if _coffre_bouge(st[a], gu, cle):
		return _err(e, Langue.m("jeu.guilde_coffre_bouge"))
	_coffre_note(e, gu, "", "", 0)
	if not _stock_add(_coffre_page(e, vers, gu), st[a]):
		return _err(e, Langue.m("jeu.le_coffre_est_plein"))
	st.remove_at(a)
	return ""


## Separer une pile du sac : n objets vont dans une case libre.
func _inv_split(e: Ent, i: int, n: int) -> String:
	return _split(e, _inv(e.cid), bag_places(), i, n)


func _split(e: Ent, inv: Array, places: int, i: int, n: int) -> String:
	if trades.has(e.cid):   # une pile proposee a un autre joueur ne maigrit pas en cachette
		return _err(e, Langue.m("jeu.pas_pendant_un_echange"))
	if i < 0 or i >= inv.size() or inv[i] == null:
		return ""
	var it: Dictionary = inv[i]
	if n < 1 or n >= int(it["q"]):
		return _err(e, Langue.m("jeu.choisis_un_nombre_entre_1_et", [(int(it["q"]) - 1)]))
	var k := -1
	for j in mini(places, inv.size()):
		if inv[j] == null:
			k = j
			break
	if k < 0:
		return _err(e, Langue.m("jeu.il_faut_une_case_libre_dans_mon"))
	var o := it.duplicate(true)
	o["q"] = n
	o["uid"] = int(chars[e.cid]["uid"])
	chars[e.cid]["uid"] = int(chars[e.cid]["uid"]) + 1
	it["q"] = int(it["q"]) - n
	inv[k] = o
	return ""


func _stock_take(e: Ent, i: int, p: int, gu := false, cle := "") -> String:
	var non := _coffre_non(e, gu)
	if non != "":
		return _err(e, non)
	var st := _coffre_page(e, p, gu)
	if i < 0 or i >= st.size() or st[i] == null:
		return _err(e, Langue.m("jeu.il_n_y_a_rien_a_cet_2"))
	if _coffre_bouge(st[i], gu, cle):
		return _err(e, Langue.m("jeu.guilde_coffre_bouge"))
	var inv := _inv(e.cid)
	var sid := str(st[i]["id"])
	var combien := int(st[i].get("q", 1))
	var mx := RpgData.stack_max(sid)
	if mx > 1:   # complete d'abord une pile du sac (la sacoche par exemple)
		for s in inv:
			if s != null and str(s["id"]) == sid and int(s.get("plus", 0)) == int(st[i].get("plus", 0)) and int(s["q"]) + int(st[i]["q"]) <= mx:
				s["q"] = int(s["q"]) + int(st[i]["q"])
				st.remove_at(i)
				_coffre_note(e, gu, "guilde -objet", sid, combien)
				return ""
	var k := _free_slot_for(e.cid, sid)
	if k >= 0:
		inv[k] = st[i]
		st.remove_at(i)
		if gu:
			inv[k]["uid"] = int(chars[e.cid]["uid"])
			chars[e.cid]["uid"] = int(chars[e.cid]["uid"]) + 1
		_coffre_note(e, gu, "guilde -objet", sid, combien)
		return ""
	return _err(e, Langue.m("jeu.mon_inventaire_est_plein"))


func _quest_accept(e: Ent, q: String) -> String:
	_dirty[e.cid] = true
	if not quests_available(e.cid).has(q):
		return _err(e, Langue.m("jeu.cette_quete_n_est_pas"))
	if not near_pnj(e, str(RpgData.quest(q)["pnj"])):
		return _err(e, Langue.m("jeu.quete_a_cote_de", [RpgData.label(str(RpgData.quest(q)["pnj"]))]))
	chars[e.cid]["quetes"][q] = {"etat": "en_cours", "n": 0}
	RpgQuetes.commencer(self, e, q)
	tell(e, Langue.m("jeu.nouvelle_quete", [RpgData.label(q), str(RpgData.quest(q).get("texte", ""))]), "ok")
	return ""


func _quest_finish(e: Ent, q: String) -> String:
	_dirty[e.cid] = true
	if not quest_done(e.cid, q):
		return _err(e, Langue.m("jeu.cette_quete_n_est_pas_encore"))
	if not near_pnj(e, RpgQuetes.receveur(q)):
		return _err(e, Langue.m("jeu.quete_a_cote_de", [RpgData.label(RpgQuetes.receveur(q))]))
	var d := RpgData.quest(q)
	var o: Dictionary = d.get("objectif", {})
	if str(o.get("k", "")) == "objet":
		RpgQuetes.prendre(self, e.cid, str(o["objet"]), int(o["n"]))
	var r: Dictionary = d.get("recompense", {})
	RpgQuetes.ranger(self, e.cid, q)
	chars[e.cid]["quetes"][q] = {"etat": "finie"}
	_gold(e.cid, int(r.get("or", 0)), "quete")
	for row in r.get("objets", []):
		var it := {"id": str(row[0]), "q": int(row[1]), "plus": 0, "rar": 0}
		roll_reward(it, rng)
		if RpgData.item(str(row[0])).has("durabilite"):
			it["dur"] = max_dur(it)
		if _add_item(e.cid, it) > 0:
			_drop(e.pos, it, e.cid)
	var sp := RpgData.sp_pour(chars[e.cid], float(r.get("xp", 0))) * RpgData.num("progression", "sp_quete", 2.0)
	tell(e, Langue.m("jeu.recompense_xp_sp_or", [int(r.get("xp", 0)), roundi(sp), int(r.get("or", 0))]), "ok")
	gain_xp(e, int(r.get("xp", 0)), sp)
	push_event(e.cid, {"k": "etape", "q": q, "gain": [int(r.get("xp", 0)), int(r.get("or", 0))]})
	RpgQuetes.raconter(self, e, q, str(d.get("fin", "")))
	return ""


# ============================================================ messages et effets

## Message du jeu pour le joueur : dans la console seulement (pas de bulle), sans repeter le meme en boucle.
func tell(e: Ent, txt: String, lvl := "info") -> void:
	var last: Array = _told.get(e.id, ["", -99.0])
	if str(last[0]) != txt or time - float(last[1]) >= 3.0:
		_told[e.id] = [txt, time]
		log_to(e.cid, txt, lvl)


func say(e: Ent, txt: String) -> void:
	e.say = txt
	e.say_t = 3.0


func log_to(cid: String, txt: String, lvl := "info") -> void:
	if cid == "" or not logs.has(cid):
		return
	var l: Array = logs[cid]
	if not l.is_empty() and str(l[l.size() - 1][1]) == txt and time - float(l[l.size() - 1][3]) < 3.0:
		return   # pas de repetition
	_log_seq += 1
	l.append([_log_seq, txt, lvl, time])
	if l.size() > 60:
		l.pop_front()


func _announce(txt: String) -> void:
	for cid in logs:
		log_to(cid, txt, "ok")


## Programmes sauvegardes du compte : sauvegarder le programme actuel, en charger un, en supprimer un.
const PROG_SAVES_MAX := 20


func _prog_saves(e: Ent, c: Dictionary, k: String, nom: String) -> String:
	if store == null:
		return _err(e, Langue.m("jeu.sauvegarde_impossible_ici"))
	if nom == "":
		return _err(e, Langue.m("jeu.il_faut_donner_un_nom_au"))
	var acc := str(c.get("compte", ""))
	var saves := store.progs(acc)
	var cur := str(c.get("prog_actif", "principal"))
	if not c.has("programmes"):
		c["programmes"] = {}
	match k:
		"prog_save":
			if not saves.has(nom) and saves.size() >= PROG_SAVES_MAX:
				return _err(e, Langue.m("jeu.pas_plus_de_programmes", [PROG_SAVES_MAX]))
			saves[nom] = (c["programmes"].get(cur, []) as Array).duplicate(true)
			store.save_progs(acc)
			tell(e, Langue.m("jeu.programme_sauvegarde", [nom]), "ok")
		"prog_load":
			if not saves.has(nom):
				return _err(e, Langue.m("jeu.je_n_ai_pas_de_programme", [nom]))
			var prog: Array = BlockDefs.sanitize(saves[nom])
			c["programmes"][cur] = prog
			if vm != null and vm.is_running(e.cid):
				vm.load_program(e.cid)
			push_event(e.cid, {"k": "prog_loaded", "prog": prog})
			tell(e, Langue.m("jeu.programme_charge", [nom]), "ok")
		"prog_del":
			saves.erase(nom)
			store.save_progs(acc)
			tell(e, Langue.m("jeu.programme_supprime", [nom]), "info")
	return ""


func push_event(cid: String, ev: Dictionary) -> void:
	if logs.has(cid):
		_log_seq += 1
		(logs[cid] as Array).append([_log_seq, "", "event", time, ev])


func _fx(p: Vector2, txt: String, k: String) -> void:
	_fx_id += 1
	fx.append({"id": _fx_id, "t": time, "x": snappedf(p.x, 1), "y": snappedf(p.y, 1), "txt": txt, "k": k})


func _skill_fx(sid: String, label: String, origin: Vector2, center: Vector2,
		follow: int, links := PackedVector2Array()) -> void:
	_fx(origin + Vector2(0, -40), label, "skill")
	fx.back()["skill"] = {"id": sid, "from": origin, "at": center, "follow": follow, "links": links}


func _passive_combat_fx(e: Ent, sid: String, stat: String, roll: float, rate: float, share := 1.0) -> void:
	if e.kind != "pc":
		return
	var rank := rank_of(chars[e.cid], sid)
	if rank == 0:
		return
	var skill := RpgData.skill(sid)
	var bonus := float(skill["bonus"]) * rank_effect(rank)
	if e.buffs.has(stat):
		bonus *= 1.0 + float(e.buffs[stat][0])
	if roll >= rate - bonus * share:
		_skill_fx(str(skill.get("fx", sid)), "", e.pos, e.pos, e.id)


# ============================================================ vue (ce que voit un joueur)

## Vue compacte pour le client. since : dernier numero de message deja recu.
func view(cid: String, since := 0) -> Dictionary:
	var e := pc(cid)
	if e == null:
		return {}
	var c: Dictionary = chars[cid]
	var rows: Array = []
	var bodies := {}                           # empreinte -> morphologie 3D, jointe toutes les 2 s
	var with_bodies := fmod(time, 2.0) < 0.25
	var guildes_ici := false                   # le maitre de guilde est a cote : les membres et le coffre de la guilde
	var gardien := false                       # le coffre ne part que pres de son gardien, et seulement la page affichee
	for o: Ent in near_ents(e.pos, 1):
		if o.kind == "npc" and not gardien and o.pos.distance_to(e.pos) < NEAR_NPC * 2.0:
			gardien = RpgData.npc(o.type).get("stockage", false)
		if o.kind == "npc" and not guildes_ici and o.pos.distance_to(e.pos) < NEAR_NPC * 2.0:
			guildes_ici = RpgData.npc(o.type).get("guilde", false)
		if o.kind == "drop" and o.cid != "" and o.cid != cid:
			continue   # chose de la quete d'un autre
		var fl := RpgQuetes.COMPAGNON if o.kind == "npc" and o.owner != 0 else 0
		if o.dead:
			fl |= 1
		if time - o.moved_at < DT * 1.5:
			fl |= 2
		if time - o.action_at < ACTION_TIME:
			fl |= 4
		if o.kind == "drop" and (o.prio == "" or o.prio == cid or time >= o.prio_t):
			fl |= 8
		if time - o.fight_t < 3.0:
			fl |= 16
		if not o.buffs.is_empty():
			# etats anormaux (dessines par le client)
			if o.buffs.has("gel"):
				fl |= 32
			if o.buffs.has("brulure"):
				fl |= 64
			if o.buffs.has("choc"):
				fl |= 128
			if o.buffs.has("etourdi"):
				fl |= 256
			if o.buffs.has("vitesse") and float(o.buffs["vitesse"][0]) < 0.0:
				fl |= 512
		var label := o.name
		if o.kind == "drop":
			label = (Langue.m("jeu.or_2", [int(o.item["q"])])) if str(o.item["id"]) == "or" else RpgData.item_name(o.item)
			if is_goods(str(o.item["id"])):
				label = "%d × %s" % [int(o.item.get("q", 1)), label]
		rows.append([o.id, o.kind, o.type, snappedf(o.pos.x, 0.1), snappedf(o.pos.y, 0.1), snappedf(o.hp, 0.1),
			snappedf(o.hp_max, 0.1), RpgData.niveau_vu(chars.get(o.cid, {})) if o.kind == "pc" else o.level, fl, o.facing, o.say, label, o.color, o.variant,
			int(o.item.get("rar", 0)) if o.kind == "drop" else 0])
		if o.kind in ["pc", "mob", "pet"]:
			rows.back().append_array([minf(time - o.action_at, ACTION_TIME), o.action, o.direction,
				minf(time - o.hit_at, IMPACT_TIME), minf(time - o.fallen_at, ACTION_TIME)])
		if o.kind == "pc":
			rows.back().append_array([_look(o), o.action_skill if time - o.action_at < ACTION_TIME else "",
				job_of(o.cid) if suited(o) else "", o.cart if is_riding(o) else 0, o.horse if not o.dead and not is_riding(o) else 0])
		if o.kind in ["pc", "mob", "pet"]:
			var fins := {}
			for k in ["gel", "brulure", "choc", "etourdi", "poison", "vitesse"]:
				if o.buffs.has(k) and not (k == "vitesse" and float(o.buffs[k][0]) >= 0.0):
					fins[k] = snappedf(float(o.buffs[k][1]) - time, 0.1)
			rows.back().append(fins)
		if o.kind == "pc":
			rows.back().append_array([o.corps_h, RpgGuildes.nom(self, o.cid), _buff_list(o),
				o.geste if time - o.action_at < ACTION_TIME else []])
			if with_bodies and o.corps_h != 0 and not bodies.has(o.corps_h):
				bodies[o.corps_h] = chars.get(o.cid, {}).get("corps", {})
	var fxs: Array = []
	for f in fx:
		if Vector2(float(f["x"]), float(f["y"])).distance_to(e.pos) < sector * tile * 1.5:
			fxs.append(f)
	var msgs: Array = []
	for m in logs.get(cid, []):
		if int(m[0]) > since:
			msgs.append(m)
	return {"t": snappedf(time, 0.1), "me": e.id, "e": rows, "fx": fxs, "log": msgs, "corps": bodies,
		"c": {"nom": c["nom"], "couleur": c["couleur"], "niveau": c["niveau"], "niveau_vu": RpgData.niveau_vu(c), "xp": c["xp"], "xp_need": RpgData.xp_need(RpgData.niveau_vu(c)),
			"sp": c["sp"], "str": c["str"], "int": c["int"], "points": c["points"], "or": c["or"],
			"vitesse": 0.0 if e.dead or stunned(e) or time < e.occupe else snappedf(speed_of(e), 0.1),   # pour avancer à l'écran sans attendre
			"vie": snappedf(e.hp, 0.1), "vie_max": e.hp_max, "mana": snappedf(e.mp, 0.1), "mana_max": e.mp_max,
			"maitrises": c.get("maitrises", {}), "competences": c.get("competences", {}), "recharges": _cooldowns(e),
			"buffs": _buff_view(e), "pause": paused, "barre": hotbar_of(c), "boutons": vm.buttons.get(cid, []) if vm != null else [], "groupe": _party_view(cid), "chef": str(parties.get(str(party_of.get(cid, "")), {}).get("chef", "")) == cid,
			"partage": str(parties.get(str(party_of.get(cid, "")), {}).get("partage", "normal")),
			"invite": str(chars.get(str(invites.get(cid, "")), {}).get("nom", "")), "duel_demande": str(chars.get(str(duel_asks.get(cid, "")), {}).get("nom", "")),
			"duel": int(pc_of.get(str(duels.get(cid, "")), 0)),
			"echange": _trade_view(cid), "echange_demande": str(chars.get(str(trade_asks.get(cid, "")), {}).get("nom", "")),
			"guilde": RpgGuildes.vue(self, e, guildes_ici), "guilde_attente": ceili(RpgGuildes.attente(self, cid) / 60.0),
			"guilde_demande": [str(chars.get(str(guilde_asks.get(cid, "")), {}).get("nom", "")), str(RpgGuildes.de(self, str(guilde_asks.get(cid, ""))).get("nom", ""))],
			"inv": c["inv"], "eq": c["eq"], "stock": stock_page(cid, e.coffre) if gardien else [],
			"coffre": [e.coffre, range(stock_pages()).map(func(p: int) -> int: return stock_page(cid, p).size())] if gardien else [], "fam": _pet_view(e), "quetes": RpgQuetes.vues(c["quetes"]), "briques": BlockDefs.BRIQUES.size() if c.get("briques", false) else BlockDefs.palier(c["quetes"]), "st": e.st, "dead": e.dead,
			"ville": town_at(e.pos), "task": str(e.task.get("k", "idle")), "target": int(e.task.get("t", 0)),
			"reparation": repair_cost(cid), "dispo": quests_available(cid), "pretes": quests_ready(cid), "suivi": RpgQuetes.suivi(self, e),
			"progs_saves": store.progs(str(c.get("compte", ""))).keys() if store != null else [],
			"prog": vm != null and vm.is_running(cid), "prog_pause": vm != null and vm.ctxs.has(cid) and vm.ctxs[cid].paused,
			"debug": vm.debug.get(cid, {}) if vm != null else {}, "control": control,
			"metier": job_of(cid), "tenue": suited(e), "metier_niv": job_level(cid), "metier_pts": job_points(cid),
			"metier_suivant": job_next(cid), "transport": _cart_view(e), "cours": _prices_view(e), "cheval": _horse_view(e),
			"retour": maxf(0.05, e.retour - time) if e.retour > 0.0 else 0.0,
			"repaire": maxf(0.0, e.depart - time) if e.depart > 0.0 else 0.0,
			"protege": maxf(0.0, float(_prot.get(cid, 0.0)) - time),
			"dbg": vm.info(vm.ctxs[cid]) if vm != null and vm.ctxs.has(cid) else {}}}


## Terrain d'un secteur (chargement progressif chez le client).
func sector_data(sx: int, sy: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(sector * sector)
	for y in sector:
		for x in sector:
			var gx := sx * sector + x
			var gy := sy * sector + y
			out[y * sector + x] = terr[gy * w + gx] if gx < w and gy < h else T_FOREST
	return out


# ============================================================ commerce : metiers, transports, marchandises, bandits

const CART_FAR := 450.0   # au-dela, le transport s'arrete et attend son maitre (environ 14 cases)


func job_of(cid: String) -> String:
	return str(chars.get(cid, {}).get("metier", ""))


## En tenue de metier : combat entre joueurs possible (voleur contre marchand ou chasseur).
func suited(e: Ent) -> bool:
	return e != null and e.kind == "pc" and job_of(e.cid) != "" and bool(chars.get(e.cid, {}).get("tenue", false))


func job_points(cid: String) -> int:
	return int((chars.get(cid, {}).get("metiers", {}) as Dictionary).get(job_of(cid), 0))


static func job_level_of(pts: int) -> int:
	var lv := 0
	for need in RpgData.section("commerce").get("niveaux", [0]):
		if pts >= int(need):
			lv += 1
	return maxi(1, lv)


func job_level(cid: String) -> int:
	return job_level_of(job_points(cid)) if job_of(cid) != "" else 0


## Points du prochain niveau de metier (0 au niveau maximum).
func job_next(cid: String) -> int:
	var lv: Array = RpgData.section("commerce").get("niveaux", [0])
	var n := job_level(cid)
	return int(lv[n]) if n > 0 and n < lv.size() else 0


func job_bonus(cid: String) -> float:
	return float(RpgData.num("commerce", "bonus_niveau", 0.05)) * job_level(cid)


func _job_points(e: Ent, pts: int) -> void:
	var job := job_of(e.cid)
	if job == "" or pts <= 0:
		return
	var c: Dictionary = chars[e.cid]
	if not c.get("metiers", null) is Dictionary:
		c["metiers"] = {}
	var before := job_level(e.cid)
	c["metiers"][job] = int(c["metiers"].get(job, 0)) + pts
	var after := job_level(e.cid)
	if after > before:
		tell(e, Langue.m("jeu.niveau_de", [Langue.petit(str(RpgData.section("commerce")["metiers"][job]["label"])), after]), "ok")
		_fx(e.pos + Vector2(0, -70), Langue.m("jeu.metier_niv", [after]), "level")
	_dirty[e.cid] = true


static func jobs_enemies(a: String, b: String) -> bool:
	return a != "" and b != "" and (a == "voleur") != (b == "voleur")


func is_protected(cid: String) -> bool:
	return time < float(_prot.get(cid, -1.0))


## a peut-il frapper t ? (monstre, duel, ennemi de metier, transport d'un ennemi de metier)
func can_hit(a: Ent, t: Ent) -> bool:
	if t == null or a == null:
		return false
	if t.kind == "mob":
		return true
	if t.kind == "pc":
		return is_duel(a, t) or _pvp_why(a, t) == ""
	if t.kind == "pet" and t.type.begins_with("transport_"):
		return _cart_why(a, t) == ""
	return false


## Raison pour laquelle a ne peut pas attaquer le joueur t ("" : il peut).
func _pvp_why(a: Ent, t: Ent, nom := "") -> String:
	if a.kind != "pc" or t.kind != "pc" or a == t:
		return Langue.m("jeu.je_ne_peux_pas_attaquer_ca")
	if not suited(a) or not suited(t) or not jobs_enemies(job_of(a.cid), job_of(t.cid)):
		return Langue.m("jeu.on_n_attaque_pas_un_autre")
	if in_town(a.pos) or in_town(t.pos):
		return Langue.m("jeu.on_ne_se_bat_pas_en_ville")
	if is_protected(t.cid):
		return Langue.m("jeu.est_protege_quelques_instants", [(nom if nom != "" else t.name)])
	if int(chars[a.cid]["niveau"]) - int(chars[t.cid]["niveau"]) > int(RpgData.num("commerce", "ecart_niveau", 10)):
		return Langue.m("jeu.est_beaucoup_plus_faible_que", [(nom if nom != "" else t.name)])
	return ""


func _cart_why(a: Ent, t: Ent) -> String:
	var o: Ent = ents.get(t.owner)
	if o == null or a.kind != "pc":
		return Langue.m("jeu.je_ne_peux_pas_attaquer_ce")
	if o == a:
		return Langue.m("jeu.c_est_mon_propre_transport")
	if in_town(t.pos):
		return Langue.m("jeu.on_ne_se_bat_pas_en_ville")
	return _pvp_why(a, o, Langue.m("jeu.le_transport_de", [o.name]))


## Marchandise de commerce (dans un transport, pas dans le sac).
static func is_goods(id: String) -> bool:
	return str(RpgData.item(id).get("type", "")) == "marchandise"


func _cargo(cid: String) -> Dictionary:
	var tr = chars.get(cid, {}).get("transport", null)
	if not tr is Dictionary:
		return {}
	if not (tr as Dictionary).get("cargo", null) is Dictionary:
		tr["cargo"] = {}
	return tr["cargo"]


func cargo_count(cid: String) -> int:
	var n := 0
	for g in _cargo(cid):
		n += int(_cargo(cid)[g])
	return n


func cargo_cap(cid: String) -> int:
	var tr = chars.get(cid, {}).get("transport", null)
	if not tr is Dictionary:
		return 0
	return int(RpgData.section("transports").get(str(tr.get("type", "")), {}).get("caisses", 0))


## Transport present et assez proche de son maitre ("" : tout va bien).
func _cart_near(e: Ent) -> String:
	var p: Ent = ents.get(e.cart)
	if p == null:
		return Langue.m("jeu.il_me_faut_un_transport_dehors")
	if p.pos.distance_to(e.pos) > CART_FAR:
		return Langue.m("jeu.mon_transport_est_trop_loin")
	return ""


# ============================================================ chevaux (montures pour tout le monde)

## Acheter des chevaux chez le vendeur de transports : autant que je veux, ils vont dans le sac. Chacun sert une fois.
func _horse_buy(e: Ent, h: String, n := 1) -> String:
	if near_npc(e, "transports") == null:
		return _err(e, Langue.m("jeu.il_faut_etre_a_cote_du_vendeur"))
	var d: Dictionary = RpgData.section("chevaux").get(h, {})
	if d.is_empty():
		return _err(e, Langue.m("jeu.ce_cheval_n_existe_pas"))
	var c: Dictionary = chars[e.cid]
	if int(c["niveau"]) < int(d["niveau"]):
		return _err(e, Langue.m("jeu.il_faut_etre_niveau_pour_monter", [int(d["niveau"])]))
	if int(c["or"]) < int(d["prix"]) * n:
		return _err(e, Langue.m("jeu.il_me_manque_pieces_d_or", [(int(d["prix"]) * n - int(c["or"]))]))
	n -= _add_item(e.cid, {"id": h, "q": n, "plus": 0, "rar": 0})   # sac presque plein : je ne paie que ceux qui y entrent
	if n <= 0:
		return _err(e, Langue.m("jeu.mon_inventaire_est_plein"))
	_gold(e.cid, -int(d["prix"]) * n, "cheval")
	_dirty[e.cid] = true
	tell(e, Langue.m("jeu.j_ai_un_nouveau_cheval_je", [str(d["label"]), n]), "ok")
	return ""


## Monter sur ce cheval : il quitte le sac, comme une carte. À cheval, un autre cheval du sac ne sert à rien (il y reste).
func _horse_mount(e: Ent, h: String) -> String:
	var d: Dictionary = RpgData.section("chevaux").get(h, {})
	if d.is_empty():
		return _err(e, Langue.m("jeu.ce_cheval_n_existe_pas"))
	var c: Dictionary = chars[e.cid]
	var n := int(h.trim_prefix("cheval_"))
	if e.horse > 0:
		return _err(e, Langue.m("jeu.je_suis_deja_a_cheval"))
	if int(c["niveau"]) < int(d["niveau"]):
		return _err(e, Langue.m("jeu.il_faut_etre_niveau_pour_monter", [int(d["niveau"])]))
	if is_riding(e):
		return _err(e, Langue.m("jeu.je_suis_deja_sur_mon_transport"))
	var i := find_item(e.cid, h)
	if i < 0:
		return _err(e, Langue.m("jeu.je_n_ai_pas_de_cheval_dans"))
	_take(e.cid, i, 1)
	c["cheval"] = h
	c["a_cheval"] = {"n": n, "vie": -1.0}   # gardé avec le personnage : on le retrouve en selle s'il se reconnecte
	e.horse = n
	_dirty[e.cid] = true
	tell(e, Langue.m("jeu.je_monte_sur_mon", [Langue.petit(str(d["label"]))]), "ok")
	return ""


## Pour le panneau vie / mana : celui que je monte et sa vie, sinon celui du sac que le bouton prendrait ; {} : aucun.
func _horse_view(e: Ent) -> Dictionary:
	if e.horse > 0:
		return {"id": "cheval_%d" % e.horse, "monte": true, "vie": horse_hp(e), "vie_max": horse_hp_max(e, e.horse)}
	var h := _horse_next(e)
	return {"id": h, "monte": false} if h != "" else {}


## Le cheval du sac que je monterais : le même que la dernière fois, sinon le meilleur pour mon niveau ("" : aucun).
func _horse_next(e: Ent) -> String:
	var c: Dictionary = chars[e.cid]
	var h := str(c.get("cheval", ""))
	if h != "" and find_item(e.cid, h) >= 0:
		return h
	for k in range(5, 0, -1):
		var hk := "cheval_%d" % k
		if find_item(e.cid, hk) >= 0 and int(c["niveau"]) >= int(RpgData.section("chevaux").get(hk, {}).get("niveau", 999)):
			return hk
	return ""


## Le bouton sous la vie et le mana : descendre, ou monter sur un cheval du sac.
func _horse_ride(e: Ent, on: bool) -> String:
	if not on:
		if e.horse > 0:
			_horse_lose(e, false)
		return ""
	if e.horse > 0:
		return ""
	var h := _horse_next(e)
	if h == "":
		return _err(e, Langue.m("jeu.je_n_ai_pas_de_cheval_dans"))
	return _horse_mount(e, h)


## Le cheval sur lequel je suis ({n, vie}, gardé avec le personnage), ou {}.
func _horse_item(e: Ent) -> Dictionary:
	return chars[e.cid].get("a_cheval", {}) if e.horse > 0 else {}


## Vie maximale d'un cheval : celle de son cavalier fois le multiplicateur du cheval (regles.json, chevaux.*.vie).
func horse_hp_max(e: Ent, n: int) -> float:
	return maxf(50.0, e.hp_max * float(RpgData.section("chevaux").get("cheval_%d" % n, {}).get("vie", 1.0)))


## Vie actuelle de mon cheval (-1 : pleine).
func horse_hp(e: Ent) -> float:
	var it := _horse_item(e)
	if it.is_empty():
		return 0.0
	var mx := horse_hp_max(e, e.horse)
	var v := float(it.get("vie", -1.0))
	return mx if v < 0.0 else minf(v, mx)


## À cheval, c'est le cheval qui prend les coups ; à 0, il meurt et je finis à pied.
func _horse_hurt(e: Ent, dmg: float) -> void:
	var it := _horse_item(e)
	if it.is_empty():
		e.horse = 0
		return
	var v := horse_hp(e) - dmg
	if v > 0.0:
		it["vie"] = snappedf(v, 0.1)
		_dirty[e.cid] = true
		return
	_horse_lose(e, true)


## Le cheval est perdu : mort sous les coups (killed) ou parce que je suis descendu. Les autres restent dans le sac.
func _horse_lose(e: Ent, killed: bool) -> void:
	if e.horse <= 0:
		return
	var h := "cheval_%d" % e.horse
	var lab := Langue.petit(str(RpgData.section("chevaux").get(h, {}).get("label", "cheval")))
	e.horse = 0
	chars[e.cid].erase("a_cheval")
	_dirty[e.cid] = true
	if killed:
		_fx(e.pos + Vector2(0, -30), Langue.m("jeu.cheval_perdu"), "hurt")
		tell(e, Langue.m("jeu.mon_est_tombe_je_continue_a", [lab]), "bad")
	else:
		tell(e, Langue.m("jeu.je_descends_de_cheval_mon_s_en", [lab]), "info")


## Hors combat, le cheval reprend des forces (plus vite en ville), comme le mana.
func _horse_regen(e: Ent, rate: float) -> void:
	var it := _horse_item(e)
	if it.is_empty() or float(it.get("vie", -1.0)) < 0.0:
		return
	var mx := horse_hp_max(e, e.horse)
	var v := minf(mx, float(it["vie"]) + mx * rate)
	it["vie"] = -1.0 if v >= mx else snappedf(v, 0.1)


## Assis sur son transport ?
func is_riding(e: Ent) -> bool:
	return e.riding and ents.has(e.cart)


## Monter sur mon transport (en allant jusqu'a lui si besoin) ou en descendre.
func _cart_ride(e: Ent, on: bool, src: String) -> String:
	if not on:
		e.riding = false
		return ""
	if is_riding(e):
		return ""
	if not ents.has(e.cart):
		return _err(e, Langue.m("jeu.je_n_ai_pas_de_transport"))
	e.task = {"k": "ride", "src": src}
	e.path = []
	return ""


func _spawn_cart(e: Ent) -> void:
	e.riding = false
	var c: Dictionary = chars[e.cid]
	var tr: Dictionary = c["transport"]
	var d: Dictionary = RpgData.section("transports").get(str(tr.get("type", "")), {})
	if d.is_empty():
		c.erase("transport")
		return
	var p := _new_ent("pet", str(tr["type"]), e.pos + Vector2(-34, 12))
	p.owner = e.id
	p.name = Langue.m("jeu.de", [str(d["label"]), e.name])
	p.color = str(d.get("couleur", "#a1887f"))
	p.speed = float(d.get("vitesse", 85))
	p.level = e.level
	p.hp_max = maxf(50.0, e.hp_max * float(d.get("vie", 1.0)))
	p.hp = p.hp_max if float(tr.get("vie", -1.0)) <= 0.0 else minf(p.hp_max, float(tr["vie"]))
	e.cart = p.id


func _sync_cart(p: Ent) -> void:
	var o: Ent = ents.get(p.owner)
	if o != null and chars.get(o.cid, {}).get("transport", null) is Dictionary:
		chars[o.cid]["transport"]["vie"] = snappedf(p.hp, 0.1)


func _cart_stats(p: Ent) -> Dictionary:
	var o: Ent = ents.get(p.owner)
	var dp := float(o.st.get("def_phys", 10.0)) if o != null and not o.st.is_empty() else 10.0
	var dm := float(o.st.get("def_mag", 10.0)) if o != null and not o.st.is_empty() else 10.0
	return {"phys": 0.0, "mag": 0.0, "def_phys": dp * 0.7, "def_mag": dm * 0.7, "portee": 0.0, "cadence": 2.0,
		"critique": 0.0, "esquive": 0.0, "blocage": 0.0, "abs_phys": 0.0, "abs_mag": 0.0}


func _tick_cart(p: Ent) -> void:
	var o: Ent = ents.get(p.owner)
	if o == null or not chars.get(o.cid, {}).get("transport", null) is Dictionary:
		_drop_aggro(p.id)
		_remove(p)
		return
	if p.dead:
		return
	if _tick_n % 10 == 0:
		_sync_cart(p)
	if time - p.fight_t > 10.0 and p.hp < p.hp_max:
		p.hp = minf(p.hp_max, p.hp + p.hp_max * 0.001)   # ~1 %/s hors combat
	var loaded := cargo_count(o.cid) > 0
	var dist := p.pos.distance_to(o.pos)
	var from := p.pos
	if o.dead:
		o.riding = false
	if is_riding(o):
		# chevauche : il avance avec son maitre (a la vitesse du transport, voir speed_of)
		p.pos = o.pos + Vector2(0, -1)   # juste derriere, pour etre dessine sous le cavalier
		p.path = []
		p.moved_at = o.moved_at
		p.direction = o.direction
		p.facing = o.facing
		_regrid(p)
		dist = 0.0
	if dist > 900.0 and not loaded and in_town(o.pos):
		p.pos = o.pos + Vector2(-34, 12)   # vide : il rejoint son maitre en ville (teleporteur, retour en ville)
		p.path = []
		_regrid(p)
	elif dist > CART_FAR or o.dead:
		p.path = []   # maitre trop loin (ou K.O.) : il s'arrete et attend qu'il revienne
		if not p.task.get("arret", false):
			p.task["arret"] = true
			if not o.dead:
				tell(o, Langue.m("jeu.mon_transport_s_est_arrete_je"), "warn")
	elif dist > 80.0:
		_walk(p, o.pos, 70.0)
	else:
		p.path = []
	if dist <= CART_FAR and not o.dead:
		p.task.erase("arret")
	# il regarde vers son maitre (donc vers la ou ils vont)
	if absf(o.pos.x - p.pos.x) > 12.0:
		p.facing = signf(o.pos.x - p.pos.x)
	# les marchandises attirent les bandits sur la route (hors des villes)
	if not loaded:
		p.ambush = 0.0
	elif not in_town(p.pos):
		if p.ambush <= 0.0:
			p.ambush = _ambush_dist(o.cid)
		p.ambush -= from.distance_to(p.pos)
		if p.ambush <= 0.0:
			_spawn_bandits(p, o)


## Danger du chargement, de 0 (presque rien) a 1 (80 caisses tres cheres).
func cargo_danger(cid: String) -> float:
	var value := 0.0
	var cargo := _cargo(cid)
	for g in cargo:
		value += float(RpgData.item(str(g)).get("prix", 0)) * int(cargo[g])
	var com := RpgData.section("commerce")
	var lim: Array = com.get("danger_valeur", [500, 180000])
	var by_value := clampf(log(maxf(1.0, value) / float(lim[0])) / log(float(lim[1]) / float(lim[0])), 0.0, 1.0)
	var by_count := clampf(cargo_count(cid) / float(com.get("danger_caisses", 80)), 0.0, 1.0)
	return (by_value + by_count) * 0.5


func _ambush_dist(cid: String) -> float:
	var r: Array = RpgData.section("commerce").get("bandits_route", [4000, 2200])
	return lerpf(float(r[0]), float(r[1]), cargo_danger(cid)) * rng.randf_range(0.6, 1.0)


func _spawn_bandits(p: Ent, o: Ent) -> void:
	var alive := 0
	for x: Ent in near_ents(p.pos, 1):
		if x.kind == "mob" and x.bandit_of == p.id and not x.dead:
			alive += 1
	var danger := cargo_danger(o.cid)
	var most := int(RpgData.num("commerce", "bandits_max", 6))
	var count := mini(clampi(int(danger * most), 1, most), most - alive)
	if count <= 0:
		return
	# niveau : celui du membre du convoi (en tenue) le plus fort
	var lvl := int(chars[o.cid]["niveau"])
	for m: Ent in party_near(o):
		if suited(m):
			lvl = maxi(lvl, int(chars[m.cid]["niveau"]))
	var tier := clampi(roundi(lvl * lerpf(RpgData.num("commerce", "bandits_niveau_min", 0.8), 1.0, danger) / 5.0), 1, 20)
	var id := "bandit_%d" % tier
	var d := RpgData.monster(id)
	if d.is_empty():
		return
	for i in count:
		var a := rng.randf() * TAU
		var at := p.pos + Vector2(cos(a), sin(a)) * rng.randf_range(220.0, 300.0)
		var q := tile_of(at)
		if not passable(q, true):
			q = _nearest_free(q, true)
			if q.x < 0:
				continue
			at = _center(q)
		var m := _new_ent("mob", id, at)
		m.level = int(d["niveau"])
		m.variant = "normal"
		m.hp_max = float(d["vie"])
		m.hp = m.hp_max
		m.speed = float(d.get("vitesse", 95))
		m.name = str(d["label"])
		m.color = str(d.get("couleur", "#6d4c41"))
		m.bandit_of = p.id
		m.expire = time + 60.0   # sa cible est choisie dans _tick_mob : le maitre d'abord
	for m: Ent in party_near(o):
		tell(m, (Langue.m("jeu.bandits_attaquent_le_convoi_de", [count, o.name])) if count > 1 else Langue.m("jeu.un_bandit_attaque_le_convoi_de", [o.name]), "bad")
	if vm != null:
		vm.fire(o, "ev_cart_hit", {})
		vm.fire(o, "ev_bandits", {})   # anciens programmes


func _cart_hit(p: Ent, a: Ent) -> void:
	var o: Ent = ents.get(p.owner)
	if o == null:
		return
	if time - float(p.task.get("alerte", -99.0)) > 10.0:
		p.task["alerte"] = time
		tell(o, Langue.m("jeu.mon_transport_est_attaque_par", [a.name]), "bad")
		if vm != null:
			vm.fire(o, "ev_cart_hit", {"id": a.id})


func _cart_destroyed(p: Ent, killer: Ent) -> void:
	var o: Ent = ents.get(p.owner)
	_drop_aggro(p.id)
	if o != null:
		var cargo := _cargo(o.cid)
		var prio := killer.cid if killer != null and killer.kind == "pc" else ""
		var loss := float(RpgData.num("commerce", "perte_caisses", 0.5))
		for g in cargo:
			var n := ceili(int(cargo[g]) * loss)
			if n > 0:
				# prix paye par caisse : pour que le benefice reste juste si le proprietaire les recupere
				var paid: Dictionary = chars[o.cid].get("achats", {})
				_drop(p.pos, {"id": str(g), "q": n, "plus": 0, "rar": 0, "de": o.cid,
					"paye": int(paid.get(g, 0)) / maxi(1, int(cargo[g]))}, prio)
		chars[o.cid].erase("transport")
		chars[o.cid].erase("achats")
		o.cart = 0
		_dirty[o.cid] = true
		tell(o, Langue.m("jeu.mon_transport_est_detruit_la", [int(RpgData.num("commerce", "duree_caisses", 1200.0) / 60.0)]), "bad")
		if killer != null and killer.kind == "pc":
			tell(killer, Langue.m("jeu.j_ai_detruit_le_transport_de", [o.name]), "ok")
		if vm != null:
			vm.fire(o, "ev_cart_lost", {})
	_fx(p.pos, Langue.m("jeu.crac"), "hurt")
	_remove(p)


## Charge les caisses cliquees, et toutes celles qui sont juste a cote, dans mon transport.
func _pickup_goods(e: Ent, d: Ent) -> String:
	if e.depart > 0.0:
		return Langue.m("jeu.le_parchemin_de_repaire_est")
	var why := _load_crate(e, d)
	if why != "":
		return why
	for x: Ent in near_ents(d.pos, 1):
		if x != d and x.kind == "drop" and is_goods(str(x.item["id"])) and x.pos.distance_to(d.pos) < 120.0 \
				and (x.prio == "" or x.prio == e.cid or time >= x.prio_t):
			why = _load_crate(e, x)
			if why != "":
				return why
	return ""


# --- parchemin de retour : il faut ne pas avoir été attaqué depuis un moment (« calme »), puis il part au bout de
# « duree » secondes. En attendant je peux bouger, me battre et prendre des coups ; il n'est dépensé qu'au départ.

var attacked_at := {}   # personnage -> heure du dernier coup reçu (gardée s'il se reconnecte)


## Raison pour laquelle le parchemin de retour ne peut pas m'emmener ("" : il peut).
func _home_why(e: Ent) -> String:
	if cargo_count(e.cid) > 0:
		return Langue.m("jeu.avec_des_marchandises_pas_de_2")
	if e.horse > 0:
		return Langue.m("jeu.pas_de_parchemin_de_retour_a")
	return ""


## Lancer le parchemin ; l'utiliser encore l'annule (un programme, lui, attend le départ).
func _home_start(e: Ent, d: Dictionary, src: String) -> String:
	if e.retour > 0.0:
		if src != "prog":
			_home_cancel(e, Langue.m("jeu.j_arrete_le_parchemin_de_retour"))
		return ""
	var why := _home_why(e)
	if why != "":
		return _err(e, why)
	var wait := float(attacked_at.get(e.cid, -1000.0)) + float(d.get("calme", 30)) - time
	if wait > 0.0:
		return _err(e, Langue.m("jeu.on_m_a_attaque_il_y_a_peu", [int(d.get("calme", 30)), ceili(wait)]))
	e.retour = time + float(d.get("duree", 10))
	tell(e, Langue.m("jeu.parchemin_de_retour_lance", [int(d.get("duree", 10))]), "ok")
	return ""


func _home_cancel(e: Ent, msg: String) -> void:
	e.retour = 0.0
	tell(e, msg, "warn")


func _home_go(e: Ent) -> void:
	var i := find_item(e.cid, "parchemin_retour")
	var why := _home_why(e) if i >= 0 else Langue.m("jeu.je_n_ai_plus_de_parchemin_de_retour")
	if why != "":
		_home_cancel(e, why)
		return
	e.retour = 0.0
	_take(e.cid, i, 1)
	e.pos = _town_spawn(str(chars[e.cid].get("ville_retour", "ville_1")))
	e.task = {"k": "idle"}
	e.path = []
	_drop_aggro(e.id)
	_regrid(e)
	_dirty[e.cid] = true
	tell(e, Langue.m("jeu.hop_me_voila_en_ville"), "ok")


# --- parchemin de repaire (comme le « Bandit Den Return Scroll » de Silkroad) : il part au bout de plusieurs minutes.
# En attendant je peux marcher et me battre, pas charger de caisses ; chargé, j'attire des bandits.

## Raison pour laquelle je ne peux pas partir au repaire ("" : je peux).
func _den_why(e: Ent) -> String:
	if job_of(e.cid) != "voleur" and not RpgQuetes.invite_au_repaire(self, e.cid):
		return Langue.m("jeu.seuls_les_voleurs_peuvent_se")
	if duels.has(e.cid):
		return Langue.m("jeu.pas_pendant_un_duel")
	if cargo_count(e.cid) > 0 and in_town(e.pos):
		return Langue.m("jeu.avec_des_marchandises_pas_de_3")
	if ents.has(e.cart) and _cart_near(e) != "":
		return Langue.m("jeu.mon_transport_est_trop_loin_il")
	return ""


## Lancer le parchemin ; l'utiliser encore l'annule. Il n'est dépensé qu'au départ.
func _den_start(e: Ent, d: Dictionary, src: String) -> String:
	if e.depart > 0.0:
		if src != "prog":
			_den_cancel(e, Langue.m("jeu.j_arrete_le_parchemin_de"))
		return ""
	if near_npc(e, "receleur") != null:
		return _err(e, Langue.m("jeu.j_y_suis_deja"))
	var why := _den_why(e)
	if why != "":
		return _err(e, why)
	var wait := float(d.get("duree", 300))
	e.depart = time + wait
	e.depart_alerte = 0
	tell(e, Langue.m("jeu.parchemin_de_repaire_lance", [ceili(wait / 60.0)]), "ok")
	return ""


func _den_cancel(e: Ent, msg: String) -> void:
	e.depart = 0.0
	tell(e, msg, "warn")


func _tick_den(e: Ent) -> void:
	var left := e.depart - time
	if e.depart_alerte < 1 and left <= float(RpgData.item("parchemin_repaire").get("duree", 300)) * 0.5:
		e.depart_alerte = 1
		if cargo_count(e.cid) > 0 and ents.has(e.cart) and not in_town(e.pos):
			_spawn_bandits(ents[e.cart], e)
	if e.depart_alerte < 2 and left <= 60.0:
		e.depart_alerte = 2
		tell(e, Langue.m("jeu.depart_pour_le_repaire_dans_1"), "info")
	if e.depart_alerte < 3 and left <= 10.0:
		e.depart_alerte = 3
		tell(e, Langue.m("jeu.depart_pour_le_repaire_dans_10"), "info")
	if cargo_count(e.cid) > 0 and in_town(e.pos):
		_den_cancel(e, Langue.m("jeu.je_suis_entre_en_ville_avec_des"))
		return
	if left > 0.0:
		return
	var i := find_item(e.cid, "parchemin_repaire")
	var why := _den_why(e) if i >= 0 else Langue.m("jeu.je_n_ai_plus_de_parchemin_de")
	if why != "":
		_den_cancel(e, why)
		return
	e.depart = 0.0
	_take(e.cid, i, 1)
	var n: Dictionary = map_section("pnj")["receleur"]
	var t := map_town(str(n["ville"]))
	e.pos = _center(Vector2i(int(t["x"]) + int(n["dx"]), int(t["y"]) + int(n["dy"]) + 2))
	e.task = {"k": "idle"}
	e.path = []
	_drop_aggro(e.id)
	_regrid(e)
	if ents.has(e.cart):
		var p: Ent = ents[e.cart]
		p.pos = e.pos + Vector2(-34, 12)
		p.path = []
		_drop_aggro(p.id)
		_regrid(p)
	_dirty[e.cid] = true
	tell(e, Langue.m("jeu.me_voila_au_repaire_des_voleurs"), "ok")


## Puis-je charger des caisses maintenant ? (les programmes ignorent celles que je ne peux pas prendre)
func can_load(e: Ent) -> bool:
	return e.depart <= 0.0 and job_of(e.cid) in ["marchand", "voleur"] and _cart_near(e) == "" and cargo_count(e.cid) < cargo_cap(e.cid)


func _load_crate(e: Ent, d: Ent) -> String:
	var job := job_of(e.cid)
	if job != "marchand" and job != "voleur":
		return Langue.m("jeu.seuls_les_marchands_et_les")
	var why := _cart_near(e)
	if why != "":
		return why
	var room := cargo_cap(e.cid) - cargo_count(e.cid)
	if room <= 0:
		return Langue.m("jeu.mon_transport_est_plein")
	var g := str(d.item["id"])
	var n := mini(room, int(d.item.get("q", 1)))
	var cargo := _cargo(e.cid)
	cargo[g] = int(cargo.get(g, 0)) + n
	if str(d.item.get("de", "")) == e.cid:
		var c: Dictionary = chars[e.cid]
		if not c.get("achats", null) is Dictionary:
			c["achats"] = {}
		c["achats"][g] = int(c["achats"].get(g, 0)) + n * int(d.item.get("paye", 0))
	_dirty[e.cid] = true
	_suit_on(e)
	_fx(e.pos + Vector2(0, -24), "+%d %s" % [n, RpgData.label(g)], "item")
	d.item["q"] = int(d.item.get("q", 1)) - n
	if int(d.item["q"]) <= 0:
		_remove(d)
		return ""
	return Langue.m("jeu.mon_transport_est_plein")


func _suit_on(e: Ent) -> void:
	var c: Dictionary = chars[e.cid]
	if not bool(c.get("tenue", false)):
		c["tenue"] = true
		tell(e, Langue.m("jeu.j_enfile_ma_tenue_de", [Langue.petit(str(RpgData.section("commerce")["metiers"][job_of(e.cid)]["label"]))]), "info")


func _job_set(e: Ent, m: String) -> String:
	if near_npc(e, "metiers") == null:
		return _err(e, Langue.m("jeu.il_faut_etre_a_cote_du_maitre_2"))
	if m != "" and not (RpgData.section("commerce").get("metiers", {}) as Dictionary).has(m):
		return _err(e, Langue.m("jeu.je_ne_connais_pas_ce_metier"))
	if cargo_count(e.cid) > 0:
		return _err(e, Langue.m("jeu.je_dois_d_abord_vendre_ou"))
	var c: Dictionary = chars[e.cid]
	c["metier"] = m
	c["tenue"] = false
	if not c.get("metiers", null) is Dictionary:
		c["metiers"] = {}
	_dirty[e.cid] = true
	if m == "":
		tell(e, Langue.m("jeu.je_n_ai_plus_de_metier"), "info")
	else:
		tell(e, Langue.m("jeu.me_voila_niveau", [Langue.petit(str(RpgData.section("commerce")["metiers"][m]["label"])), job_level(e.cid),
			str(RpgData.section("commerce")["metiers"][m]["desc"])]), "ok")
	return ""


func _job_suit(e: Ent, on: bool) -> String:
	var c: Dictionary = chars[e.cid]
	if job_of(e.cid) == "":
		return _err(e, Langue.m("jeu.je_n_ai_pas_de_metier_il"))
	if on == bool(c.get("tenue", false)):
		return ""
	if time - e.fight_t < 5.0:
		return _err(e, Langue.m("jeu.pas_pendant_un_combat"))
	if not on and cargo_count(e.cid) > 0:
		return _err(e, Langue.m("jeu.avec_des_marchandises_je_garde"))
	c["tenue"] = on
	var lab := Langue.petit(str(RpgData.section("commerce")["metiers"][job_of(e.cid)]["label"]))
	tell(e, Langue.m("jeu.j_enfile_ma_tenue_de", [lab]) if on else Langue.m("jeu.j_enleve_ma_tenue_de", [lab]), "info")
	return ""


## Acheter un transport : on recoit sa carte dans le sac.
func _cart_buy(e: Ent, t: String) -> String:
	if near_npc(e, "transports") == null:
		return _err(e, Langue.m("jeu.il_faut_etre_a_cote_du_vendeur"))
	var why := _cart_allowed(e, t)
	if why != "":
		return _err(e, why)
	var d: Dictionary = RpgData.section("transports")[t]
	var c: Dictionary = chars[e.cid]
	if int(c["or"]) < int(d["prix"]):
		return _err(e, Langue.m("jeu.il_me_manque_pieces_d_or", [(int(d["prix"]) - int(c["or"]))]))
	if _add_item(e.cid, {"id": "carte_" + t, "q": 1, "plus": 0, "rar": 0}) > 0:
		return _err(e, Langue.m("jeu.mon_inventaire_est_plein"))
	_gold(e.cid, -int(d["prix"]), "transport")
	_dirty[e.cid] = true
	tell(e, Langue.m("jeu.j_ai_la_carte_dans_mon_sac", [str(d["label"])]), "ok")
	return ""


## Ai-je le metier et le niveau pour ce transport ? ("" : oui)
func _cart_allowed(e: Ent, t: String) -> String:
	var d: Dictionary = RpgData.section("transports").get(t, {})
	if d.is_empty():
		return Langue.m("jeu.ce_transport_n_existe_pas")
	var job := job_of(e.cid)
	if job != "marchand" and job != "voleur":
		return Langue.m("jeu.il_faut_etre_marchand_ou_voleur")
	if job_level(e.cid) < int(d.get("niveau_metier", 1)):
		return Langue.m("jeu.il_faut_etre_de_niveau", [Langue.petit(str(RpgData.section("commerce")["metiers"][job]["label"])), int(d["niveau_metier"])])
	return ""


## Sortir le transport de sa carte (case i du sac) : la carte quitte le sac tant qu'il est dehors.
func _cart_out(e: Ent, i: int) -> String:
	var it: Dictionary = _inv(e.cid)[i]
	var t := str(RpgData.item(str(it["id"])).get("transport", ""))
	var c: Dictionary = chars[e.cid]
	if c.get("transport", null) is Dictionary:
		return _err(e, Langue.m("jeu.j_ai_deja_un_transport_dehors"))
	var why := _cart_allowed(e, t)
	if why != "":
		return _err(e, why)
	var hp := float(it.get("vie", -1.0))   # il garde ses blessures
	_take(e.cid, i, 1)
	c["transport"] = {"type": t, "vie": hp, "cargo": {}}
	_spawn_cart(e)
	_dirty[e.cid] = true
	tell(e, Langue.m("jeu.voici_mon_transport", [str(RpgData.section("transports")[t]["label"])]), "ok")
	return ""


## Ranger le transport (vide) : il redevient une carte dans le sac.
func _cart_dismiss(e: Ent) -> String:
	var c: Dictionary = chars[e.cid]
	if not c.get("transport", null) is Dictionary:
		return _err(e, Langue.m("jeu.je_n_ai_pas_de_transport_dehors"))
	if cargo_count(e.cid) > 0:
		return _err(e, Langue.m("jeu.mon_transport_est_charge_je"))
	var why := _cart_near(e)
	if why != "":
		return _err(e, why)
	var p: Ent = ents[e.cart]
	if time - p.fight_t < 5.0:
		return _err(e, Langue.m("jeu.pas_pendant_un_combat"))
	if _add_item(e.cid, {"id": "carte_" + str(c["transport"]["type"]), "q": 1, "plus": 0, "rar": 0, "vie": snappedf(p.hp, 0.1)}) > 0:
		return _err(e, Langue.m("jeu.mon_inventaire_est_plein"))
	_drop_aggro(p.id)
	_remove(p)
	e.cart = 0
	e.riding = false
	c.erase("transport")
	_dirty[e.cid] = true
	tell(e, Langue.m("jeu.mon_transport_est_range_dans"), "info")
	return ""


func _goods_buy(e: Ent, g: String, n: int) -> String:
	var npc := near_npc(e, "comptoir")
	if npc == null:
		return _err(e, Langue.m("jeu.il_faut_etre_a_cote_du_comptoir"))
	var d := RpgData.item(g)
	if not is_goods(g) or str(d.get("ville", "")) != str(RpgData.npc(npc.type).get("ville", "")):
		return _err(e, Langue.m("jeu.ce_comptoir_ne_vend_pas_ca"))
	if job_of(e.cid) != "marchand":
		return _err(e, Langue.m("jeu.il_faut_etre_marchand_pour"))
	var why := _cart_near(e)
	if why != "":
		return _err(e, why)
	n = mini(n, cargo_cap(e.cid) - cargo_count(e.cid))
	if n <= 0:
		return _err(e, Langue.m("jeu.mon_transport_est_plein"))
	var c: Dictionary = chars[e.cid]
	n = mini(n, int(c["or"]) / maxi(1, int(d["prix"])))
	if n <= 0:
		return _err(e, Langue.m("jeu.je_n_ai_pas_assez_d_or", [int(d["prix"])]))
	_gold(e.cid, -n * int(d["prix"]), "marchandises")
	var cargo := _cargo(e.cid)
	cargo[g] = int(cargo.get(g, 0)) + n
	if not c.get("achats", null) is Dictionary:
		c["achats"] = {}
	c["achats"][g] = int(c["achats"].get(g, 0)) + n * int(d["prix"])   # pour calculer le benefice
	_suit_on(e)
	_dirty[e.cid] = true
	tell(e, Langue.m("jeu.j_ai_charge", [n, RpgData.label(g)]), "ok")
	return ""


## Prix de vente d'une caisse de g, ici (ville ou repaire), pour ce personnage (0 : invendable ici).
func goods_price(cid: String, g: String, at: String) -> int:
	var d := RpgData.item(g)
	if not is_goods(g):
		return 0
	if at == "receleur":
		if job_of(cid) != "voleur":
			return 0
		return int(float(d["prix"]) * float(RpgData.num("commerce", "prix_receleur", 2.2)) * (1.0 + job_bonus(cid)))
	var from := RpgData.town(str(d.get("ville", "")))
	var here := RpgData.town(at)
	if from.is_empty() or here.is_empty() or str(d.get("ville", "")) == at or job_of(cid) != "marchand":
		return 0
	var dist := Vector2(float(from["x"]), float(from["y"])).distance_to(Vector2(float(here["x"]), float(here["y"])))
	var mult := 1.0 + dist / float(RpgData.num("commerce", "distance_prix", 120.0))
	var sat := float(_demand.get(at + "|" + g, 0.0))
	return int(float(d["prix"]) * mult / (1.0 + sat) * (1.0 + job_bonus(cid)))


func _goods_sell(e: Ent, only: String) -> String:
	var at := ""
	var npc := near_npc(e, "comptoir")
	if npc != null:
		at = str(RpgData.npc(npc.type).get("ville", ""))
	elif near_npc(e, "receleur") != null:
		at = "receleur"
	else:
		return _err(e, Langue.m("jeu.il_faut_etre_a_cote_d_un_3"))
	var why := _cart_near(e)
	if why != "":
		return _err(e, why)
	var cargo := _cargo(e.cid)
	var c: Dictionary = chars[e.cid]
	var total := 0
	var profit := 0
	var sold := 0
	for g in cargo.keys():
		if only != "" and str(g) != only:
			continue
		var n := int(cargo[g])
		var got := 0
		for i in n:
			var p := goods_price(e.cid, str(g), at)
			if p <= 0:
				break
			got += p
			if at != "receleur":
				_demand[at + "|" + str(g)] = float(_demand.get(at + "|" + str(g), 0.0)) + 0.01
		if got <= 0:
			continue
		var paid := 0
		var ach: Dictionary = c.get("achats", {}) if c.get("achats", null) is Dictionary else {}
		if ach.has(g):
			paid = int(ach[g])
			ach.erase(g)
		total += got
		profit += got - paid
		sold += n
		cargo.erase(g)
		RpgQuetes.vendu(self, e, str(g), n, at)
	if sold == 0:
		if at == "receleur":
			return _err(e, Langue.m("jeu.le_receleur_n_achete_qu_aux"))
		return _err(e, Langue.m("jeu.ce_comptoir_n_achete_rien_de_ma"))
	_gold(e.cid, total, "commerce")
	_fx(e.pos + Vector2(0, -30), Langue.m("jeu.or", [total]), "gold")
	if at == "receleur":
		_job_points(e, total)
		tell(e, Langue.m("jeu.le_receleur_m_achete_caisses_or", [sold, total]), "ok")
	else:
		_job_points(e, maxi(0, profit))
		tell(e, Langue.m("jeu.vendu_caisses_or_benefice", [sold, total, profit]), "ok")
		# les chasseurs du convoi touchent leur part
		if profit > 0:
			for m: Ent in party_near(e):
				if m != e and suited(m) and job_of(m.cid) == "chasseur":
					var part := int(profit * float(RpgData.num("commerce", "part_chasseur", 0.1)))
					_gold(m.cid, part, "escorte")
					_job_points(m, part)
					tell(m, Langue.m("jeu.ma_part_pour_l_escorte_de_or", [e.name, part]), "ok")
	_dirty[e.cid] = true
	return ""


func _cart_view(e: Ent) -> Dictionary:
	var tr = chars[e.cid].get("transport", null)
	if not tr is Dictionary:
		return {}
	var p: Ent = ents.get(e.cart)
	return {"type": str(tr.get("type", "")), "vie": snappedf(p.hp, 1.0) if p != null else 0.0, "vie_max": p.hp_max if p != null else 1.0,
		"cargo": _cargo(e.cid), "caisses": cargo_cap(e.cid), "monte": is_riding(e), "loin": p == null or p.pos.distance_to(e.pos) > CART_FAR, "id": e.cart}


## Prix de vente de ma cargaison ici (ville ou repaire du receleur).
func _prices_view(e: Ent) -> Dictionary:
	var cargo := _cargo(e.cid)
	if cargo.is_empty():
		return {}
	var at := town_at(e.pos)
	if near_npc(e, "receleur") != null:
		at = "receleur"
	if at == "":
		return {}
	var out := {}
	for g in cargo:
		out[g] = goods_price(e.cid, str(g), at)
	return out
