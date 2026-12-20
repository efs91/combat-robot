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
	{"id": "mouvement", "name": "Mouvement", "color": "4c97ff"},
	{"id": "capteurs", "name": "Capteurs", "color": "2bb673"},
	{"id": "operateurs", "name": "Opérateurs", "color": "59c059"},
	{"id": "controle", "name": "Contrôle", "color": "ffab19"},
	{"id": "actions", "name": "Actions", "color": "e6505f"},
	{"id": "variables", "name": "Variables", "color": "ff7a1a"},
	{"id": "console", "name": "Console", "color": "7e57c2"},
	{"id": "r_depl", "name": "Déplacement", "color": "4c97ff"},
	{"id": "r_eco", "name": "Économie", "color": "a0682d"},
	{"id": "r_constr", "name": "Construction", "color": "8d6e63"},
	{"id": "r_prod", "name": "Production", "color": "26a69a"},
	{"id": "r_tech", "name": "Technologies", "color": "5c6bc0"},
	{"id": "r_combat", "name": "Combat", "color": "e6505f"},
	{"id": "r_info", "name": "Infos", "color": "2bb673"},
	{"id": "r_groupes", "name": "Groupes et ordres", "color": "f06292"},
	{"id": "r_transport", "name": "Transport", "color": "00acc1"},
	{"id": "r_msg", "name": "Messages", "color": "e0a800"},
	{"id": "r_zones", "name": "Zones", "color": "7cb342"},
	{"id": "fonctions", "name": "Fonctions", "color": "ff6680"},
	{"id": "g_depl", "name": "Déplacement", "color": "4c97ff"},
	{"id": "g_combat", "name": "Combat", "color": "e6505f"},
	{"id": "g_moi", "name": "Mon Gloupon", "color": "2bb673"},
	{"id": "g_sac", "name": "Sac et marchands", "color": "a0682d"},
	{"id": "g_quetes", "name": "Quêtes", "color": "5c6bc0"},
	{"id": "g_comp", "name": "Compétences", "color": "9c4dcc"},
	{"id": "g_groupe", "name": "Groupe", "color": "26a69a"},
	{"id": "g_metier", "name": "Métier et commerce", "color": "c49000"},
]
const RPG_CATS := ["g_depl", "g_combat", "g_comp", "g_groupe", "g_moi", "g_sac", "g_quetes", "g_metier"]
## Mode strategie : pour quels programmes chaque bloc a un sens (absent = partout).
## Contextes : global (toute la civilisation), unit (une unite), gatherer (sait recolter),
## worker (sait construire), building (un batiment).
const SCOPE_CTX := {
	"ev_created": ["unit", "building"], "ev_attacked": ["unit", "building"], "ev_full": ["gatherer"],
	"ev_depleted": ["gatherer"], "ev_failed": ["unit"], "ev_manual": ["unit"],
	"ev_built": ["global"], "ev_destroyed": ["global"], "ev_low": ["global"], "ev_zone_in": ["global"],
	"ev_zone_out": ["global"], "ev_damaged": ["global", "building"], "ev_produced": ["global", "building"],
	"ev_research": ["global", "building"],
	"go_xy": ["unit"], "go_ent": ["unit"], "follow": ["unit"], "patrol": ["unit"], "explore": ["unit"],
	"go_zone": ["unit"], "stop": ["unit"], "me_task_is": ["unit"], "dist_xy": ["unit"], "reach": ["unit"],
	"gather": ["gatherer"], "gather_id": ["gatherer"], "deposit": ["gatherer"], "carried": ["gatherer"],
	"carry_left": ["gatherer"], "near_res": ["gatherer", "worker"], "near_drop": ["gatherer"],
	"build": ["worker"], "build_near": ["worker"], "wall": ["worker"], "fix": ["worker"],
	"produce": ["global", "building"], "produce_n": ["global", "building"], "cancel_prod": ["building"],
	"rally": ["building"], "queue_len": ["building"], "research": ["global", "building"],
	"attack": ["unit"], "attack_xy": ["unit"], "defend_zone": ["unit"], "guard": ["unit"], "retreat": ["unit"],
	"stance": ["unit"], "in_range": ["unit", "building"], "my_id": ["unit", "building"],
	"embark": ["unit"], "unload": ["unit"],
	"spot_x": ["global", "worker"], "spot_y": ["global", "worker"], "can_build": ["global", "worker"],
	"upgrade": ["global", "building"], "formation": ["global", "unit"],
}


## Le bloc a-t-il un sens pour un programme de ces contextes ? (ctx vide = pas de filtre)
static func scope_ok(type: String, ctx: Array) -> bool:
	if ctx.is_empty() or not SCOPE_CTX.has(type):
		return true
	for c in SCOPE_CTX[type]:
		if ctx.has(c):
			return true
	return false


const RTS_CATS := ["r_depl", "r_eco", "r_constr", "r_prod", "r_tech", "r_combat", "r_info", "r_groupes",
	"r_transport", "r_msg", "r_zones", "fonctions"]

## shape : "stack" (bloc simple), "c" (contient des blocs), "c2" (si/sinon), "hat" (evenement)
const DEFS := {
	"start": {"cat": "evenements", "text": "quand le programme est lancé", "p": {}, "shape": "hat"},
	"goto": {"cat": "auto", "text": "aller {d}", "p": {"d": "hopital"}},
	"repair": {"cat": "auto", "text": "aller à l'hôpital et se réparer", "p": {}},
	"aim": {"cat": "auto", "text": "tirer sur l'ennemi le plus proche", "p": {}},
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
	"save_var": {"cat": "variables", "text": "sauvegarder {v}", "p": {"v": "compteur"}},
	"load_var": {"cat": "variables", "text": "charger {v}", "p": {"v": "compteur"}},
	"save_list": {"cat": "variables", "text": "sauvegarder la liste {l}", "p": {"l": "liste"}},
	"load_list": {"cat": "variables", "text": "charger la liste {l}", "p": {"l": "liste"}},
	"forget_all": {"cat": "variables", "text": "tout oublier (effacer la sauvegarde)", "p": {}},
	"list_clear": {"cat": "variables", "text": "supprimer tous les éléments de {l}", "p": {"l": "liste"}},
	# ---- mode RTS (civilisation) : evenements
	"ev_created": {"cat": "evenements", "text": "quand je suis créé", "p": {}, "shape": "hat"},
	"ev_msg": {"cat": "evenements", "text": "quand je reçois le message {m}", "p": {"m": "attaque"}, "shape": "hat"},
	"ev_enemy": {"cat": "evenements", "text": "quand un ennemi est repéré", "p": {}, "shape": "hat"},
	"ev_attacked": {"cat": "evenements", "text": "quand je suis attaqué", "p": {}, "shape": "hat"},
	"ev_full": {"cat": "evenements", "text": "quand mon sac est plein", "p": {}, "shape": "hat"},
	"ev_depleted": {"cat": "evenements", "text": "quand ma ressource est épuisée", "p": {}, "shape": "hat"},
	"ev_built": {"cat": "evenements", "text": "quand une construction est terminée", "p": {}, "shape": "hat"},
	"ev_produced": {"cat": "evenements", "text": "quand une unité est produite", "p": {}, "shape": "hat"},
	"ev_research": {"cat": "evenements", "text": "quand une recherche est terminée", "p": {}, "shape": "hat"},
	"ev_failed": {"cat": "evenements", "text": "quand une tâche échoue", "p": {}, "shape": "hat"},
	"ev_damaged": {"cat": "evenements", "text": "quand un bâtiment est endommagé", "p": {}, "shape": "hat"},
	"ev_destroyed": {"cat": "evenements", "text": "quand une de mes unités est détruite", "p": {}, "shape": "hat"},
	"ev_low": {"cat": "evenements", "text": "quand le stock de {rs} passe sous {n}", "p": {"rs": "nourriture", "n": "50"}, "shape": "hat"},
	"ev_zone_in": {"cat": "evenements", "text": "quand une unité entre dans la zone {zn}", "p": {"zn": "base"}, "shape": "hat"},
	"ev_zone_out": {"cat": "evenements", "text": "quand une unité sort de la zone {zn}", "p": {"zn": "base"}, "shape": "hat"},
	"ev_manual": {"cat": "evenements", "text": "quand ma tâche manuelle est finie", "p": {}, "shape": "hat"},
	# deplacement
	"go_xy": {"cat": "r_depl", "text": "aller à x {x} y {y}", "p": {"x": "500", "y": "500"}},
	"go_ent": {"cat": "r_depl", "text": "aller vers n° {id}", "p": {"id": "1"}},
	"follow": {"cat": "r_depl", "text": "suivre n° {id}", "p": {"id": "1"}},
	"patrol": {"cat": "r_depl", "text": "patrouiller jusqu'à x {x} y {y}", "p": {"x": "500", "y": "500"}},
	"explore": {"cat": "r_depl", "text": "explorer la carte", "p": {}},
	"go_zone": {"cat": "r_depl", "text": "aller dans la zone {zn}", "p": {"zn": "base"}},
	"formation": {"cat": "r_depl", "text": "déplacer le groupe {g} en formation à x {x} y {y}", "p": {"g": "armée", "x": "500", "y": "500"}},
	"stop": {"cat": "r_depl", "text": "arrêter", "p": {}},
	# economie
	"gather": {"cat": "r_eco", "text": "récolter {rs}", "p": {"rs": "bois"}},
	"gather_id": {"cat": "r_eco", "text": "récolter la ressource n° {id}", "p": {"id": "1"}},
	"deposit": {"cat": "r_eco", "text": "déposer mes ressources", "p": {}},
	# construction
	"build": {"cat": "r_constr", "text": "construire {bt} à x {x} y {y}", "p": {"bt": "maison", "x": "500", "y": "500"}},
	"build_near": {"cat": "r_constr", "text": "construire {bt} près de moi", "p": {"bt": "maison"}},
	"wall": {"cat": "r_constr", "text": "construire un mur de x {x} y {y} à x {x2} y {y2}", "p": {"x": "400", "y": "400", "x2": "600", "y2": "400"}},
	"fix": {"cat": "r_constr", "text": "réparer n° {id}", "p": {"id": "1"}},
	"upgrade": {"cat": "r_constr", "text": "améliorer le bâtiment n° {id}", "p": {"id": "1"}},
	"gate_open": {"cat": "r_constr", "text": "ouvrir la porte n° {id}", "p": {"id": "1"}},
	"gate_close": {"cat": "r_constr", "text": "fermer la porte n° {id}", "p": {"id": "1"}},
	# production
	"produce": {"cat": "r_prod", "text": "produire {ut}", "p": {"ut": "villageois"}},
	"produce_n": {"cat": "r_prod", "text": "produire {n} {ut}", "p": {"n": "3", "ut": "villageois"}},
	"cancel_prod": {"cat": "r_prod", "text": "annuler la dernière production", "p": {}},
	"rally": {"cat": "r_prod", "text": "point de rassemblement à x {x} y {y}", "p": {"x": "500", "y": "500"}},
	# technologies
	"research": {"cat": "r_tech", "text": "rechercher {tc}", "p": {"tc": "archerie"}},
	# combat
	"attack": {"cat": "r_combat", "text": "attaquer n° {id}", "p": {"id": "1"}},
	"attack_xy": {"cat": "r_combat", "text": "attaquer la position x {x} y {y}", "p": {"x": "500", "y": "500"}},
	"defend_zone": {"cat": "r_combat", "text": "défendre la zone {zn}", "p": {"zn": "base"}},
	"guard": {"cat": "r_combat", "text": "protéger n° {id}", "p": {"id": "1"}},
	"retreat": {"cat": "r_combat", "text": "battre en retraite", "p": {}},
	"stance": {"cat": "r_combat", "text": "posture {st}", "p": {"st": "defensive"}},
	# groupes et ordres
	"fill_q": {"cat": "r_groupes", "text": "mettre dans {l} : {q}", "p": {"l": "liste", "q": "villageois_inactifs"}},
	"fill_task": {"cat": "r_groupes", "text": "mettre dans {l} mes unités qui font : {tk}", "p": {"l": "liste", "tk": "recolte_bois"}},
	"fill_u": {"cat": "r_groupes", "text": "mettre dans {l} mes {ut}", "p": {"l": "liste", "ut": "villageois"}},
	"fill_b": {"cat": "r_groupes", "text": "mettre dans {l} mes {bt}", "p": {"l": "liste", "bt": "maison"}},
	"fill_g": {"cat": "r_groupes", "text": "mettre dans {l} le groupe {g}", "p": {"l": "liste", "g": "armée"}},
	"for_each": {"cat": "r_groupes", "text": "pour chaque {v} de {l}", "p": {"v": "compteur", "l": "liste"}, "shape": "c"},
	"group_add": {"cat": "r_groupes", "text": "ajouter n° {id} au groupe {g}", "p": {"id": "1", "g": "armée"}},
	"group_del": {"cat": "r_groupes", "text": "retirer n° {id} du groupe {g}", "p": {"id": "1", "g": "armée"}},
	"group_clear": {"cat": "r_groupes", "text": "vider le groupe {g}", "p": {"g": "armée"}},
	"order": {"cat": "r_groupes", "text": "ordonner à n° {id} : {ac} {x} {y}", "p": {"id": "1", "ac": "aller", "x": "500", "y": "500"}},
	"order_g": {"cat": "r_groupes", "text": "ordonner au groupe {g} : {ac} {x} {y}", "p": {"g": "armée", "ac": "aller", "x": "500", "y": "500"}},
	"order_l": {"cat": "r_groupes", "text": "ordonner à la liste {l} : {ac} {x} {y}", "p": {"l": "liste", "ac": "aller", "x": "500", "y": "500"}},
	"order_prod": {"cat": "r_groupes", "text": "demander à n° {id} de produire {ut}", "p": {"id": "1", "ut": "villageois"}},
	"order_research": {"cat": "r_groupes", "text": "demander à n° {id} de rechercher {tc}", "p": {"id": "1", "tc": "archerie"}},
	"order_build": {"cat": "r_groupes", "text": "demander à n° {id} de construire {bt} à x {x} y {y}", "p": {"id": "1", "bt": "maison", "x": "500", "y": "500"}},
	# transport
	"embark": {"cat": "r_transport", "text": "monter dans n° {id}", "p": {"id": "1"}},
	"unload": {"cat": "r_transport", "text": "débarquer à x {x} y {y}", "p": {"x": "500", "y": "500"}},
	# messages
	"send_all": {"cat": "r_msg", "text": "envoyer {m} à tout le monde avec {n}", "p": {"m": "attaque", "n": "0"}},
	"send_id": {"cat": "r_msg", "text": "envoyer {m} à n° {id} avec {n}", "p": {"m": "attaque", "id": "1", "n": "0"}},
	"send_g": {"cat": "r_msg", "text": "envoyer {m} au groupe {g} avec {n}", "p": {"m": "attaque", "g": "armée", "n": "0"}},
	"send_f": {"cat": "r_msg", "text": "envoyer {m} à la famille {fm} avec {n}", "p": {"m": "attaque", "fm": "soldats", "n": "0"}},
	# zones
	"zone_new": {"cat": "r_zones", "text": "créer la zone {zn} en x {x} y {y} rayon {r}", "p": {"zn": "base", "x": "500", "y": "500", "r": "200"}},
	"zone_on": {"cat": "r_zones", "text": "créer la zone {zn} autour de n° {id} rayon {r}", "p": {"zn": "escorte", "id": "1", "r": "150"}},
	"zone_del": {"cat": "r_zones", "text": "supprimer la zone {zn}", "p": {"zn": "base"}},
	"fill_zone": {"cat": "r_zones", "text": "mettre dans {l} : {q2} de la zone {zn}", "p": {"l": "liste", "q2": "ennemis", "zn": "base"}},
	# fonctions
	"fn_def": {"cat": "fonctions", "text": "définir la fonction {fn}", "p": {"fn": "ma fonction"}, "shape": "hat"},
	"call": {"cat": "fonctions", "text": "appeler {fn} avec {a1} , {a2} , {a3} et {a4}", "p": {"fn": "ma fonction", "a1": "0", "a2": "0", "a3": "0", "a4": "0"}},
	"ret": {"cat": "fonctions", "text": "retourner {n}", "p": {"n": "0"}},
	"list_set": {"cat": "variables", "text": "remplacer l'élément {n} de {l} par {s}", "p": {"n": "1", "l": "liste", "s": "truc"}},
	# ---- mode Jeu de role (g_ = Gloupon)
	"ev_hp_low": {"cat": "evenements", "text": "quand ma vie passe sous {n} %", "p": {"n": "40"}, "shape": "hat"},
	"ev_mp_low": {"cat": "evenements", "text": "quand mon mana passe sous {n} %", "p": {"n": "20"}, "shape": "hat"},
	"ev_kill": {"cat": "evenements", "text": "quand je bats un monstre", "p": {}, "shape": "hat"},
	"ev_level": {"cat": "evenements", "text": "quand je gagne un niveau", "p": {}, "shape": "hat"},
	"ev_dead": {"cat": "evenements", "text": "quand je suis K.O.", "p": {}, "shape": "hat"},
	"ev_revive": {"cat": "evenements", "text": "quand je reviens en jeu", "p": {}, "shape": "hat"},
	"ev_drop": {"cat": "evenements", "text": "quand un objet tombe pour moi", "p": {}, "shape": "hat"},
	"ev_no_potion": {"cat": "evenements", "text": "quand je n'ai plus de potion", "p": {}, "shape": "hat"},
	"ev_worn": {"cat": "evenements", "text": "quand mon équipement s'abîme", "p": {}, "shape": "hat"},
	"ev_quest": {"cat": "evenements", "text": "quand une quête est terminée", "p": {}, "shape": "hat"},
	"ev_spotted": {"cat": "evenements", "text": "quand un monstre me repère", "p": {}, "shape": "hat"},
	"ev_button": {"cat": "evenements", "text": "quand je clique sur le bouton {b}", "p": {"b": "chasse"}, "shape": "hat"},
	"ev_bandits": {"cat": "evenements", "text": "quand des bandits attaquent mon transport", "p": {}, "shape": "hat"},
	"ev_cart_hit": {"cat": "evenements", "text": "quand mon transport est attaqué", "p": {}, "shape": "hat"},
	"ev_cart_lost": {"cat": "evenements", "text": "quand mon transport est détruit", "p": {}, "shape": "hat"},
	"g_suit_on": {"cat": "g_metier", "text": "mettre ma tenue de métier", "p": {}},
	"g_suit_off": {"cat": "g_metier", "text": "enlever ma tenue de métier", "p": {}},
	"g_cart_out": {"cat": "g_metier", "text": "sortir mon transport", "p": {}},
	"g_cart_in": {"cat": "g_metier", "text": "ranger mon transport dans mon sac", "p": {}},
	"g_ride": {"cat": "g_metier", "text": "monter sur mon transport", "p": {}},
	"g_unride": {"cat": "g_metier", "text": "descendre de mon transport", "p": {}},
	"g_goods_buy": {"cat": "g_metier", "text": "charger {n} caisses de {ma}", "p": {"n": "10", "ma": "m_gelee_sucree"}},
	"g_goods_sell": {"cat": "g_metier", "text": "vendre toute ma cargaison", "p": {}},
	"g_attack_cart": {"cat": "g_metier", "text": "attaquer le transport ennemi le plus proche", "p": {}},
	"g_attack_job": {"cat": "g_metier", "text": "attaquer l'ennemi de métier le plus proche", "p": {}},
	"g_button_add": {"cat": "g_moi", "text": "ajouter le bouton {b} à ma barre", "p": {"b": "chasse"}},
	"g_button_del": {"cat": "g_moi", "text": "retirer le bouton {b} de ma barre", "p": {"b": "chasse"}},
	"g_go_xy": {"cat": "g_depl", "text": "aller à x {x} y {y}", "p": {"x": "3000", "y": "3000"}},
	"g_go_ent": {"cat": "g_depl", "text": "aller vers le n° {id}", "p": {"id": "1"}},
	"g_go_npc": {"cat": "g_depl", "text": "aller voir {pn}", "p": {"pn": "marchand_potions"}},
	"g_go_town": {"cat": "g_depl", "text": "retourner en ville", "p": {}},
	"g_travel": {"cat": "g_depl", "text": "voyager jusqu'à {vi}", "p": {"vi": "ville_2"}},
	"g_stop": {"cat": "g_depl", "text": "s'arrêter", "p": {}},
	"g_target_near": {"cat": "g_combat", "text": "cibler {cq} le plus proche", "p": {"cq": "monstre"}},
	"g_target_type": {"cat": "g_combat", "text": "cibler le {mo} le plus proche", "p": {"mo": "gloubi"}},
	"g_target_lvl": {"cat": "g_combat", "text": "cibler un monstre de niveau {a} à {b}", "p": {"a": "1", "b": "5"}},
	"g_attack": {"cat": "g_combat", "text": "attaquer ma cible", "p": {}},
	"g_attack_go": {"cat": "g_combat", "text": "commencer à attaquer ma cible", "p": {}},
	"g_attack_id": {"cat": "g_combat", "text": "attaquer le n° {id}", "p": {"id": "1"}},
	"g_revive": {"cat": "g_combat", "text": "revenir en ville après un K.O.", "p": {}},
	"g_use": {"cat": "g_sac", "text": "utiliser {ob}", "p": {"ob": "potion_vie_1"}},
	"g_throw": {"cat": "g_sac", "text": "jeter {ob} par terre", "p": {"ob": "potion_vie_1"}},
	"g_break_loot": {"cat": "g_sac", "text": "casser tout le butin de monstres de mon sac", "p": {}},
	"g_skill": {"cat": "g_comp", "text": "utiliser la compétence {sk}", "p": {"sk": "coup_puissant"}},
	"g_follow": {"cat": "g_groupe", "text": "suivre ma cible", "p": {}},
	"g_follow_leader": {"cat": "g_groupe", "text": "suivre le chef du groupe", "p": {}},
	"g_group_list": {"cat": "g_groupe", "text": "mettre les noms de mon groupe dans {l}", "p": {"l": "groupe"}},
	"g_untarget": {"cat": "g_combat", "text": "ne plus cibler", "p": {}},
	"g_stop_attack": {"cat": "g_combat", "text": "arrêter d'attaquer", "p": {}},
	"g_target_name": {"cat": "g_combat", "text": "cibler celui dont le nom contient {s}", "p": {"s": "gloubi"}},
	"g_learn": {"cat": "g_comp", "text": "apprendre la compétence {sk}", "p": {"sk": "coup_puissant"}},
	"g_mastery_up": {"cat": "g_comp", "text": "monter la maîtrise {ar}", "p": {"ar": "epee"}},
	"g_skill_ally": {"cat": "g_comp", "text": "utiliser {sk} sur l'allié le plus blessé", "p": {"sk": "soin"}},
	"g_revive_ally": {"cat": "g_comp", "text": "relever un allié K.O. près de moi", "p": {}},
	"g_pickup": {"cat": "g_sac", "text": "ramasser : {fi}", "p": {"fi": "tout"}},
	"g_buy": {"cat": "g_sac", "text": "acheter {n} {ob}", "p": {"n": "5", "ob": "potion_vie_1"}},
	"g_sell_loot": {"cat": "g_sac", "text": "vendre tout mon butin", "p": {}},
	"g_repair": {"cat": "g_sac", "text": "réparer mon équipement", "p": {}},
	"g_stat": {"cat": "g_moi", "text": "ajouter {n} point(s) en {ca}", "p": {"n": "1", "ca": "str"}},
	"g_quest_accept": {"cat": "g_quetes", "text": "accepter les quêtes proposées", "p": {}},
	"g_quest_done": {"cat": "g_quetes", "text": "rendre les quêtes terminées", "p": {}},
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
	# ---- mode RTS : blocs ronds et hexagonaux (n° = numero d'une entite)
	"dist_xy": {"cat": "r_depl", "shape": "value", "text": "distance jusqu'à x {a} y {b}", "k": {"a": "num", "b": "num"}},
	"reach": {"cat": "r_depl", "shape": "bool", "text": "x {a} y {b} est accessible ?", "k": {"a": "num", "b": "num"}},
	"stock": {"cat": "r_eco", "shape": "value", "text": "{rs} en stock", "k": {"rs": "ch"}},
	"carried": {"cat": "r_eco", "shape": "value", "text": "quantité transportée", "k": {}},
	"carry_left": {"cat": "r_eco", "shape": "value", "text": "place libre dans mon sac", "k": {}},
	"near_res": {"cat": "r_eco", "shape": "value", "text": "n° de la ressource {rs} la plus proche", "k": {"rs": "ch"}},
	"near_drop": {"cat": "r_eco", "shape": "value", "text": "n° du dépôt le plus proche", "k": {}},
	"spot_x": {"cat": "r_constr", "shape": "value", "text": "x d'un emplacement pour {bt}", "k": {"bt": "ch"}},
	"spot_y": {"cat": "r_constr", "shape": "value", "text": "y d'un emplacement pour {bt}", "k": {"bt": "ch"}},
	"can_build": {"cat": "r_constr", "shape": "bool", "text": "je peux construire {bt} ?", "k": {"bt": "ch"}},
	"queue_len": {"cat": "r_prod", "shape": "value", "text": "taille de ma file de production", "k": {}},
	"queue_bt": {"cat": "r_prod", "shape": "value", "text": "taille des files de {bt}", "k": {"bt": "ch"}},
	"tech_done": {"cat": "r_tech", "shape": "bool", "text": "{tc} est découverte ?", "k": {"tc": "ch"}},
	"tech_ok": {"cat": "r_tech", "shape": "bool", "text": "{tc} peut être recherchée ?", "k": {"tc": "ch"}},
	"tech_cost": {"cat": "r_tech", "shape": "value", "text": "coût de {tc} en {rs}", "k": {"tc": "ch", "rs": "ch"}},
	"tech_req": {"cat": "r_tech", "shape": "value", "text": "ce qu'il manque pour {tc}", "k": {"tc": "ch"}},
	"near_enemy": {"cat": "r_combat", "shape": "value", "text": "n° de l'ennemi visible le plus proche", "k": {}},
	"enemy_seen": {"cat": "r_combat", "shape": "bool", "text": "un ennemi est visible ?", "k": {}},
	"in_range": {"cat": "r_combat", "shape": "bool", "text": "n° {a} est à portée ?", "k": {"a": "num"}},
	"my_id": {"cat": "r_info", "shape": "value", "text": "mon n°", "k": {}},
	"hp_of": {"cat": "r_info", "shape": "value", "text": "vie de n° {a}", "k": {"a": "num"}},
	"maxhp_of": {"cat": "r_info", "shape": "value", "text": "vie max de n° {a}", "k": {"a": "num"}},
	"x_of": {"cat": "r_info", "shape": "value", "text": "x de n° {a}", "k": {"a": "num"}},
	"y_of": {"cat": "r_info", "shape": "value", "text": "y de n° {a}", "k": {"a": "num"}},
	"dist_ab": {"cat": "r_info", "shape": "value", "text": "distance entre n° {a} et n° {b}", "k": {"a": "num", "b": "num"}},
	"type_of": {"cat": "r_info", "shape": "value", "text": "type de n° {a}", "k": {"a": "num"}},
	"owner_of": {"cat": "r_info", "shape": "value", "text": "joueur de n° {a}", "k": {"a": "num"}},
	"task_of": {"cat": "r_info", "shape": "value", "text": "tâche de n° {a}", "k": {"a": "num"}},
	"me_task_is": {"cat": "r_info", "shape": "bool", "text": "je fais : {tk} ?", "p": {"tk": "inactif"}, "k": {"tk": "ch"}},
	"task_is": {"cat": "r_info", "shape": "bool", "text": "n° {a} fait : {tk} ?", "k": {"a": "num", "tk": "ch"}},
	"count_u": {"cat": "r_info", "shape": "value", "text": "nombre de {ut}", "k": {"ut": "ch"}},
	"count_b": {"cat": "r_info", "shape": "value", "text": "nombre de {bt}", "k": {"bt": "ch"}},
	"pop_used": {"cat": "r_info", "shape": "value", "text": "population utilisée", "k": {}},
	"pop_left": {"cat": "r_info", "shape": "value", "text": "places de population libres", "k": {}},
	"game_time": {"cat": "r_info", "shape": "value", "text": "temps de jeu", "k": {}},
	"my_player": {"cat": "r_info", "shape": "value", "text": "mon numéro de joueur", "k": {}},
	"cap_left": {"cat": "r_transport", "shape": "value", "text": "places libres dans n° {a}", "k": {"a": "num"}},
	"msg_val": {"cat": "r_msg", "shape": "value", "text": "valeur du message", "k": {}},
	"msg_from": {"cat": "r_msg", "shape": "value", "text": "n° de l'expéditeur", "k": {}},
	"in_zone": {"cat": "r_zones", "shape": "bool", "text": "n° {a} est dans la zone {b} ?", "k": {"a": "num", "b": "num"}},
	"count_zone": {"cat": "r_zones", "shape": "value", "text": "nombre de {q2} dans la zone {b}", "k": {"q2": "ch", "b": "num"}},
	"arg1": {"cat": "fonctions", "shape": "value", "text": "paramètre 1", "k": {}},
	"arg2": {"cat": "fonctions", "shape": "value", "text": "paramètre 2", "k": {}},
	"arg3": {"cat": "fonctions", "shape": "value", "text": "paramètre 3", "k": {}},
	"arg4": {"cat": "fonctions", "shape": "value", "text": "paramètre 4", "k": {}},
	"fn_result": {"cat": "fonctions", "shape": "value", "text": "résultat", "k": {}},
	# ---- mode Jeu de role
	"g_level": {"cat": "g_moi", "shape": "value", "text": "mon niveau", "k": {}},
	"g_hp": {"cat": "g_moi", "shape": "value", "text": "ma vie", "k": {}},
	"g_hp_pct": {"cat": "g_moi", "shape": "value", "text": "% de ma vie", "k": {}},
	"g_mp": {"cat": "g_moi", "shape": "value", "text": "mon mana", "k": {}},
	"g_mp_pct": {"cat": "g_moi", "shape": "value", "text": "% de mon mana", "k": {}},
	"g_xp_pct": {"cat": "g_moi", "shape": "value", "text": "% d'XP du niveau", "k": {}},
	"g_sp": {"cat": "g_moi", "shape": "value", "text": "mes SP", "k": {}},
	"g_points": {"cat": "g_moi", "shape": "value", "text": "points à répartir", "k": {}},
	"g_gold": {"cat": "g_moi", "shape": "value", "text": "mon or", "k": {}},
	"g_x": {"cat": "g_moi", "shape": "value", "text": "ma position x", "k": {}},
	"g_y": {"cat": "g_moi", "shape": "value", "text": "ma position y", "k": {}},
	"g_in_town": {"cat": "g_moi", "shape": "bool", "text": "je suis en ville ?", "k": {}},
	"g_fighting": {"cat": "g_moi", "shape": "bool", "text": "je me bats ?", "k": {}},
	"g_dead": {"cat": "g_moi", "shape": "bool", "text": "je suis K.O. ?", "k": {}},
	"g_target": {"cat": "g_combat", "shape": "value", "text": "n° de ma cible", "k": {}},
	"g_has_target": {"cat": "g_combat", "shape": "bool", "text": "j'ai une cible ?", "k": {}},
	"g_target_is": {"cat": "g_combat", "shape": "bool", "text": "ma cible est {cq} ?", "k": {"cq": "ch"}},
	"g_cargo": {"cat": "g_metier", "shape": "value", "text": "caisses dans mon transport", "k": {}},
	"g_cargo_free": {"cat": "g_metier", "shape": "value", "text": "places libres dans mon transport", "k": {}},
	"g_cart_hp": {"cat": "g_metier", "shape": "value", "text": "vie de mon transport (%)", "k": {}},
	"g_job_lvl": {"cat": "g_metier", "shape": "value", "text": "mon niveau de métier", "k": {}},
	"g_has_cart": {"cat": "g_metier", "shape": "bool", "text": "mon transport est dehors ?", "k": {}},
	"g_riding": {"cat": "g_metier", "shape": "bool", "text": "je suis sur mon transport ?", "k": {}},
	"g_suited": {"cat": "g_metier", "shape": "bool", "text": "je porte ma tenue de métier ?", "k": {}},
	"g_target_dead": {"cat": "g_combat", "shape": "bool", "text": "ma cible est K.O. ?", "k": {}},
	"g_near_mob": {"cat": "g_combat", "shape": "value", "text": "n° du monstre le plus proche", "k": {}},
	"g_dist": {"cat": "g_combat", "shape": "value", "text": "distance jusqu'au n° {a}", "k": {"a": "num"}},
	"g_hp_of": {"cat": "g_combat", "shape": "value", "text": "vie du n° {a}", "k": {"a": "num"}},
	"g_lvl_of": {"cat": "g_combat", "shape": "value", "text": "niveau du n° {a}", "k": {"a": "num"}},
	"g_count": {"cat": "g_sac", "shape": "value", "text": "nombre de {ob} dans mon sac", "k": {"ob": "ch"}},
	"g_free": {"cat": "g_sac", "shape": "value", "text": "places libres dans mon sac", "k": {}},
	"g_drops": {"cat": "g_sac", "shape": "value", "text": "objets au sol près de moi", "k": {}},
	"g_worn": {"cat": "g_sac", "shape": "bool", "text": "mon équipement est abîmé ?", "k": {}},
	"g_quest_ready": {"cat": "g_quetes", "shape": "bool", "text": "une quête est terminée ?", "k": {}},
	"g_skill_ready": {"cat": "g_comp", "shape": "bool", "text": "{sk} est prête ?", "k": {"sk": "ch"}},
	"g_group_count": {"cat": "g_groupe", "shape": "value", "text": "nombre de membres de mon groupe", "k": {}},
	"g_group_name": {"cat": "g_groupe", "shape": "value", "text": "nom du membre {a} de mon groupe", "k": {"a": "num"}},
	"g_leader_name": {"cat": "g_groupe", "shape": "value", "text": "nom du chef du groupe", "k": {}},
	"g_my_name": {"cat": "g_groupe", "shape": "value", "text": "mon nom", "k": {}},
	"g_target_label": {"cat": "g_combat", "shape": "value", "text": "nom de ma cible", "k": {}},
	"str_has": {"cat": "operateurs", "shape": "bool", "text": "{a} contient {b} ?", "k": {"a": "num", "b": "num"}},
	"str_len": {"cat": "operateurs", "shape": "value", "text": "longueur du texte {a}", "k": {"a": "num"}},
	"str_letter": {"cat": "operateurs", "shape": "value", "text": "lettre {b} de {a}", "k": {"a": "num", "b": "num"}},
	"g_knows": {"cat": "g_comp", "shape": "bool", "text": "je connais {sk} ?", "k": {"sk": "ch"}},
	"g_mastery": {"cat": "g_comp", "shape": "value", "text": "niveau de maîtrise {ar}", "k": {"ar": "ch"}},
	"g_has_buff": {"cat": "g_comp", "shape": "bool", "text": "j'ai l'effet {bf} ?", "k": {"bf": "ch"}},
	"g_ally_low": {"cat": "g_comp", "shape": "value", "text": "% de vie de l'allié le plus blessé", "k": {}},
	"g_allies": {"cat": "g_comp", "shape": "value", "text": "nombre d'alliés près de moi", "k": {}},
}
const REP_DEFAULTS := {"ch": "", "num": "", "bool": null, "w": "mur", "z": 0, "zd": 1, "v": "compteur", "l": "liste"}

## Listes de choix pour certains parametres : [valeur, texte affiche]
const BASE_CHOICES := {
	"d": [["hopital", "à l'hôpital"], ["ennemi", "à l'ennemi le plus proche"], ["centre", "au centre"]],
}

## Toutes les listes de choix (celles du mode RTS viennent de res://rts/regles.json).
static var CHOICES: Dictionary = _make_choices()


static func _make_choices() -> Dictionary:
	var c := BASE_CHOICES.duplicate(true)
	for k in ["ut", "bt", "tc", "fm", "rs"]:
		c[k] = RtsData.choices(k)
	c["q"] = [["villageois_inactifs", "mes villageois inactifs"], ["villageois", "mes villageois"],
		["militaires", "mes unités militaires"], ["militaires_libres", "mes unités militaires disponibles"],
		["unites", "toutes mes unités"], ["batiments", "tous mes bâtiments"], ["chantiers", "mes bâtiments en construction"],
		["ennemis", "les ennemis visibles"],
		["batiments_ennemis", "les bâtiments ennemis connus"], ["ressources", "les ressources connues"]]
	c["tk"] = [["inactif", "rien (inactif)"], ["deplace", "se déplacer"], ["recolte_bois", "récolter du bois"],
		["recolte_nourriture", "récolter de la nourriture"], ["recolte_pierre", "récolter de la pierre"],
		["recolte_metal", "récolter du métal"], ["depose", "déposer"], ["construit", "construire"], ["repare", "réparer"],
		["attaque", "attaquer"], ["patrouille", "patrouiller"], ["suit", "suivre"], ["protege", "protéger"],
		["defend", "défendre une zone"], ["explore", "explorer"], ["retraite", "battre en retraite"],
		["abri", "aller se mettre à l'abri"], ["debarque", "débarquer"]]
	c["q2"] = [["ennemis", "ennemis visibles"], ["unites", "mes unités"], ["ressources", "ressources"],
		["batiments", "mes bâtiments"]]
	c["st"] = [["agressive", "agressive"], ["defensive", "défensive"], ["tenir", "tenir la position"],
		["passive", "passive"]]
	c["ac"] = [["aller", "aller à x, y"], ["attaquer", "attaquer le n° x"], ["attaquer_pos", "attaquer la position x, y"],
		["patrouiller", "patrouiller vers x, y"], ["suivre", "suivre le n° x"], ["proteger", "protéger le n° x"],
		["recolter_bois", "récolter du bois"], ["recolter_nourriture", "récolter de la nourriture"],
		["recolter_pierre", "récolter de la pierre"], ["recolter_metal", "récolter du métal"],
		["construire", "aider à construire le n° x"], ["reparer", "réparer le n° x"], ["explorer", "explorer"],
		["retraite", "battre en retraite"], ["arreter", "s'arrêter"], ["monter", "monter dans le n° x"],
		["debarquer", "débarquer à x, y"]]
	# mode Jeu de role
	var mo: Array = []
	for id in RpgData.section("monstres"):
		mo.append([id, str(RpgData.monster(id)["label"])])
	c["mo"] = mo
	var pn: Array = []
	for id in RpgData.section("pnj"):
		pn.append([id, "%s (%s)" % [RpgData.npc(id)["label"], RpgData.npc(id).get("role", "")]])
	c["pn"] = pn
	var ob: Array = []
	var seen := {}
	for id in RpgData.section("objets"):
		var t := str(RpgData.item(id).get("type", ""))
		if t in ["potion", "pilule", "parchemin", "butin", "element", "poudre", "tablette", "transport"]:
			ob.append([id, RpgData.label(id)])
			seen[id] = true
	for n in RpgData.section("pnj"):
		for id in RpgData.npc(n).get("vend", []):
			if not seen.has(id):
				seen[id] = true
				ob.append([id, RpgData.label(id)])
	c["ob"] = ob
	var ma: Array = []
	for id in RpgData.section("objets"):
		if str(RpgData.item(id).get("type", "")) == "marchandise":
			ma.append([id, "%s (%s)" % [RpgData.label(id), str(RpgData.town(str(RpgData.item(id).get("ville", ""))).get("label", ""))]])
	c["ma"] = ma
	c["ca"] = [["str", "STR (force)"], ["int", "INT (intelligence)"]]
	var vi: Array = []
	for id in RpgData.section("villes"):
		vi.append([id, "%s (niveaux %s)" % [RpgData.town(id)["label"], RpgData.town(id).get("niveaux", "")]])
	c["vi"] = vi
	# competences rangees par maitrise (toutes les Feu ensemble...), puis par niveau de maitrise
	var sk: Array = []
	var trees: Array = RpgData.section("arbres").keys()
	var ids: Array = []
	for id in RpgData.section("competences"):
		if str(RpgData.skill(id).get("type", "")) != "passif":
			ids.append(id)
	ids.sort_custom(func(a, b) -> bool:
		var ta := trees.find(str(RpgData.skill(a)["arbre"]))
		var tb := trees.find(str(RpgData.skill(b)["arbre"]))
		if ta != tb:
			return ta < tb
		return int(RpgData.skill(a).get("maitrise", 0)) < int(RpgData.skill(b).get("maitrise", 0)))
	for id in ids:
		var d := RpgData.skill(id)
		sk.append([id, "%s (%s)" % [d["label"], RpgData.section("arbres")[str(d["arbre"])]["label"]]])
	c["sk"] = sk
	var ar: Array = []
	for id in RpgData.section("arbres"):
		ar.append([id, str(RpgData.section("arbres")[id]["label"])])
	c["ar"] = ar
	c["bf"] = [["phys", "force"], ["mag", "sagesse"], ["def_phys", "protection"], ["def_mag", "protection magique"],
		["vitesse", "vitesse"], ["regen", "régénération"], ["impregnation", "imprégnation"],
		["gel", "gelé"], ["brulure", "brûlure"], ["choc", "choc"], ["etourdi", "étourdi"]]
	# qui cibler : « bandit » = celui que le commerce fait apparaitre, « voleur » = un vrai joueur
	c["cq"] = [["monstre", "le monstre"], ["bandit", "le bandit (convoi)"], ["voleur", "le voleur (joueur)"],
		["marchand", "le marchand (joueur)"], ["chasseur", "le chasseur (joueur)"], ["pvp", "le joueur ennemi (PvP)"],
		["transport", "le transport ennemi"], ["ennemi", "l'ennemi (tous)"]]
	c["fi"] = [["tout", "tout"], ["or", "l'or"], ["potions", "les potions"], ["equipement", "les équipements"],
		["rare", "les objets rares"], ["butin", "le butin à revendre"],
		["marchandises", "les caisses de marchandises"]]
	return c


## Niveaux : categories visibles dans la palette.
## Auto : le robot trouve son chemin tout seul. Dev : on programme chaque pas.
const LEVELS := [["dev", "Niveau Dev"], ["auto", "Niveau Auto"]]
## Les deux niveaux ont toute la logique ; Auto ajoute les cibles (Pilote auto, "aller a l'arbre",
## capteur "visible"...).
const LEVEL_CATS := {
	"auto": ["evenements", "mouvement", "auto", "controle", "capteurs", "operateurs", "actions", "variables", "console"]
		+ RTS_CATS + RPG_CATS,
	"dev": ["evenements", "mouvement", "controle", "capteurs", "operateurs", "actions", "variables", "console"]
		+ RTS_CATS + RPG_CATS,
}
## Blocs propres a un mode de jeu (race, combat, harvest) : absents de la palette ailleurs.
const ROBOT := ["race", "combat"]
const CAT_MODES := {"actions": ["combat"], "mouvement": ROBOT, "capteurs": ROBOT, "auto": ROBOT,
	"r_depl": ["rts"], "r_eco": ["rts"], "r_constr": ["rts"], "r_prod": ["rts"], "r_tech": ["rts"],
	"r_combat": ["rts"], "r_info": ["rts"], "r_groupes": ["rts"], "r_transport": ["rts"], "r_msg": ["rts"],
	"r_zones": ["rts"], "g_depl": ["rpg"], "g_combat": ["rpg"], "g_moi": ["rpg"], "g_sac": ["rpg"], "g_quetes": ["rpg"], "g_comp": ["rpg"], "g_groupe": ["rpg"], "g_metier": ["rpg"]}
const BLOCK_MODES := {"save_var": ["rpg"], "load_var": ["rpg"], "save_list": ["rpg"], "load_list": ["rpg"], "forget_all": ["rpg"],
	"aim": ["combat"], "repair": ["combat"], "shoot": ["combat"],
	"shield_on": ["combat"], "shield_off": ["combat"],
	"ev_msg": ["rts"], "ev_created": ["rts"], "ev_enemy": ["rts"], "ev_attacked": ["rts", "rpg"], "ev_depleted": ["rts"],
	"ev_full": ["rts", "rpg"], "ev_built": ["rts"], "ev_produced": ["rts"], "ev_research": ["rts"], "ev_failed": ["rts", "rpg"],
	"ev_zone_in": ["rts"], "ev_zone_out": ["rts"], "ev_damaged": ["rts"], "ev_low": ["rts"], "ev_manual": ["rts", "rpg"],
	"ev_destroyed": ["rts"],
	"ev_hp_low": ["rpg"], "ev_mp_low": ["rpg"], "ev_kill": ["rpg"], "ev_level": ["rpg"], "ev_dead": ["rpg"],
	"ev_revive": ["rpg"], "ev_drop": ["rpg"], "ev_no_potion": ["rpg"], "ev_worn": ["rpg"], "ev_quest": ["rpg"],
	"ev_spotted": ["rpg"], "ev_button": ["rpg"], "ev_bandits": ["rpg"], "ev_cart_hit": ["rpg"], "ev_cart_lost": ["rpg"]}
## Variables du robot par mode : course = x, y ; combat = + vie, energie ; recolte = tout.
const VAR_MODES := {"vie": ["combat"], "énergie": ["combat"], "x": ROBOT, "y": ROBOT, "direction": ["none"]}
const CHOICE_MODES := {"hopital": ["combat"], "ennemi": ["combat"]}
const WHAT_MODES := {"hopital": ["combat"], "allie": ["combat"], "ennemi": ["combat"], "obstacle": ["race"], "trou": ["race"]}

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
	["hopital", "hôpital"],
	["allie", "allié"],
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
const BUILTIN_VARS := ["vie", "énergie", "x", "y", "direction"]
const MAX_VARS := 30
## Listes du robot (lecture seule). Combat : meme numero = meme robot dans les 3 listes.
const BUILTIN_LISTS := ["ennemis", "vie des ennemis", "énergie des ennemis",
	"alliés", "vie des alliés", "énergie des alliés"]
const LIST_MODES := {"ennemis": ["combat"], "vie des ennemis": ["combat"], "énergie des ennemis": ["combat"],
	"alliés": ["combat"], "vie des alliés": ["combat"], "énergie des alliés": ["combat"]}
const MAX_LIST := 200
const REP_MODES := {"enemy_shot": ["combat"], "ally_shot": ["combat"], "enemy_fires": ["combat"], "ally_fires": ["combat"]}


## Contenu de la palette, par categorie. Chaque entree : [type, preset de parametres]
const PALETTE := {
	"evenements": [
		["start", {}],
		["ev_created", {}], ["ev_msg", {}], ["ev_enemy", {}], ["ev_attacked", {}], ["ev_full", {}], ["ev_depleted", {}],
		["ev_built", {}], ["ev_produced", {}], ["ev_research", {}], ["ev_failed", {}], ["ev_damaged", {}],
		["ev_destroyed", {}], ["ev_low", {}], ["ev_zone_in", {}], ["ev_zone_out", {}], ["ev_manual", {}],
		["ev_hp_low", {}], ["ev_mp_low", {}], ["ev_spotted", {}], ["ev_kill", {}], ["ev_level", {}], ["ev_drop", {}],
		["ev_no_potion", {}], ["ev_worn", {}], ["ev_quest", {}], ["ev_dead", {}], ["ev_revive", {}], ["ev_button", {}],
		["ev_bandits", {}], ["ev_cart_hit", {}], ["ev_cart_lost", {}],
	],
	"auto": [
		["goto", {"d": "hopital"}], ["goto", {"d": "ennemi"}], ["repair", {}], ["aim", {}],
	],
	## 3e element (facultatif) : seulement dans ce niveau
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
	],
	"operateurs": [
		["lt", {"b": "50"}], ["gt", {"b": "50"}], ["eq", {"b": "50"}],
		["and", {}], ["or", {}], ["not", {}],
		["add", {}], ["sub", {}], ["mul", {}], ["div", {}],
		["join", {"a": "Bonjour ", "b": "le monde"}],
		["str_has", {"a": "Roi Gloubi", "b": "gloubi"}], ["str_len", {"a": "Gloupon"}], ["str_letter", {"a": "Gloupon", "b": "1"}],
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
		["save_var", {}], ["load_var", {}], ["save_list", {}], ["load_list", {}], ["forget_all", {}],
	],
	"console": [
		["print", {}], ["say", {}], ["say_for", {}],
	],
	"r_depl": [["go_xy", {}], ["go_ent", {}], ["follow", {}], ["patrol", {}], ["explore", {}], ["go_zone", {}],
		["formation", {}], ["stop", {}], ["dist_xy", {"a": "500", "b": "500"}], ["reach", {"a": "500", "b": "500"}]],
	"r_eco": [["gather", {"rs": "bois"}], ["gather", {"rs": "nourriture"}], ["gather", {"rs": "pierre"}],
		["gather", {"rs": "metal"}], ["gather_id", {}], ["deposit", {}],
		["stock", {"rs": "bois"}], ["stock", {"rs": "nourriture"}], ["stock", {"rs": "pierre"}], ["stock", {"rs": "metal"}],
		["carried", {}], ["carry_left", {}], ["near_res", {"rs": "bois"}], ["near_drop", {}]],
	"r_constr": [["build_near", {"bt": "maison"}], ["build", {}], ["wall", {}], ["fix", {}], ["upgrade", {}],
		["gate_open", {}], ["gate_close", {}], ["spot_x", {"bt": "maison"}], ["spot_y", {"bt": "maison"}],
		["can_build", {"bt": "maison"}]],
	"r_prod": [["produce", {"ut": "villageois"}], ["produce_n", {}], ["cancel_prod", {}], ["rally", {}],
		["queue_len", {}], ["queue_bt", {"bt": "caserne"}]],
	"r_tech": [["research", {}], ["tech_done", {"tc": "archerie"}], ["tech_ok", {"tc": "archerie"}],
		["tech_cost", {"tc": "archerie", "rs": "bois"}], ["tech_req", {"tc": "aviation"}]],
	"r_combat": [["attack", {}], ["attack_xy", {}], ["defend_zone", {}], ["guard", {}], ["retreat", {}],
		["stance", {}], ["near_enemy", {}], ["enemy_seen", {}], ["in_range", {}]],
	"r_info": [["my_id", {}], ["hp_of", {}], ["maxhp_of", {}], ["x_of", {}], ["y_of", {}], ["dist_ab", {}],
		["type_of", {}], ["owner_of", {}], ["task_of", {}], ["me_task_is", {"tk": "inactif"}], ["task_is", {"tk": "recolte_bois"}], ["count_u", {"ut": "villageois"}],
		["count_b", {"bt": "maison"}], ["pop_used", {}], ["pop_left", {}], ["game_time", {}], ["my_player", {}]],
	"r_groupes": [["fill_q", {}], ["fill_task", {}], ["fill_u", {}], ["fill_b", {}], ["fill_g", {}], ["for_each", {}],
		["group_add", {}], ["group_del", {}], ["group_clear", {}], ["order", {}], ["order_g", {}], ["order_l", {}],
		["order_prod", {}], ["order_research", {}], ["order_build", {}]],
	"r_transport": [["embark", {}], ["unload", {}], ["cap_left", {}]],
	"r_msg": [["send_all", {}], ["send_id", {}], ["send_g", {}], ["send_f", {}], ["msg_val", {}], ["msg_from", {}]],
	"r_zones": [["zone_new", {}], ["zone_on", {}], ["zone_del", {}], ["fill_zone", {}],
		["in_zone", {"a": "1", "b": "base"}], ["count_zone", {"q2": "ennemis", "b": "base"}]],
	"fonctions": [["fn_def", {}], ["call", {}], ["ret", {}], ["arg1", {}], ["arg2", {}], ["arg3", {}], ["arg4", {}], ["fn_result", {}]],
	"g_depl": [["g_go_xy", {}], ["g_go_npc", {}], ["g_go_town", {}], ["g_travel", {}], ["g_go_ent", {}], ["g_stop", {}]],
	"g_combat": [["g_target_near", {}], ["g_target_near", {"cq": "ennemi"}], ["g_target_type", {}], ["g_target_lvl", {}], ["g_attack", {}], ["g_attack_go", {}], ["g_attack_id", {}],
		["g_target_name", {}], ["g_target_label", {}], ["g_untarget", {}], ["g_stop_attack", {}], ["g_revive", {}], ["g_has_target", {}], ["g_target_is", {"cq": "bandit"}], ["g_target_dead", {}], ["g_target", {}], ["g_near_mob", {}], ["g_dist", {}], ["g_hp_of", {}], ["g_lvl_of", {}]],
	"g_moi": [["g_button_add", {}], ["g_button_del", {}], ["g_stat", {"ca": "str"}], ["g_stat", {"ca": "int"}], ["g_hp_pct", {}], ["g_hp", {}], ["g_mp_pct", {}], ["g_mp", {}],
		["g_level", {}], ["g_xp_pct", {}], ["g_sp", {}], ["g_points", {}], ["g_gold", {}], ["g_x", {}], ["g_y", {}],
		["g_in_town", {}], ["g_fighting", {}], ["g_dead", {}]],
	"g_sac": [["g_use", {}], ["g_use", {"ob": "potion_mana_1"}], ["g_pickup", {}], ["g_buy", {}], ["g_sell_loot", {}], ["g_break_loot", {}], ["g_throw", {}], ["g_repair", {}],
		["g_count", {"ob": "potion_vie_1"}], ["g_free", {}], ["g_drops", {}], ["g_worn", {}]],
	"g_quetes": [["g_quest_accept", {}], ["g_quest_done", {}], ["g_quest_ready", {}]],
	"g_comp": [["g_skill", {}], ["g_skill", {"sk": "boule_feu"}], ["g_skill_ready", {"sk": "coup_puissant"}], ["g_knows", {"sk": "coup_puissant"}],
		["g_learn", {}], ["g_mastery_up", {}], ["g_mastery", {"ar": "epee"}], ["g_has_buff", {"bf": "phys"}],
		["g_skill_ally", {}], ["g_ally_low", {}], ["g_allies", {}], ["g_revive_ally", {}]],
	"g_groupe": [["g_follow", {}], ["g_follow_leader", {}], ["g_group_list", {}], ["g_group_count", {}],
		["g_group_name", {"a": "1"}], ["g_leader_name", {}], ["g_my_name", {}]],
	"g_metier": [["g_suit_on", {}], ["g_suit_off", {}], ["g_cart_out", {}], ["g_cart_in", {}], ["g_ride", {}], ["g_unride", {}], ["g_goods_buy", {}], ["g_goods_sell", {}], ["g_attack_cart", {}], ["g_attack_job", {}],
		["g_cargo", {}], ["g_cargo_free", {}], ["g_cart_hp", {}], ["g_job_lvl", {}], ["g_has_cart", {}], ["g_riding", {}], ["g_suited", {}]],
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


## Bloc « fin » : rien ne peut s'accrocher dessous (dessous lisse), ex. répéter indéfiniment.
static func is_cap(type: String) -> bool:
	return type == "forever"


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
		if ks[k] == "ch":
			n[k] = preset.get(k, CHOICES[k][0][0])
		else:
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
			"ch": s = CHOICES[k][maxi(0, choice_index(k, str(v)))][1]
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
	var own_cat := str(REPORTERS[type]["cat"]) if REPORTERS.has(type) else str(DEFS.get(type, {}).get("cat", ""))
	for cc in [cat, own_cat]:
		if CAT_MODES.has(cc) and not CAT_MODES[cc].has(mode):
			return false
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


## Fonctions du programme : nom -> blocs (piles qui commencent par « définir la fonction »).
static func function_defs(prog: Array) -> Dictionary:
	var out := {}
	if not is_stacks(prog):
		return out
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "stack":
			var c: Array = st.get("c", [])
			if not c.is_empty() and c[0] is Dictionary and str(c[0].get("t", "")) == "fn_def":
				var nm := str(c[0].get("p", {}).get("fn", "")).strip_edges().substr(0, 30)
				if nm != "" and not out.has(nm):
					out[nm] = c.slice(1)
	return out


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
			var sh: Array = []
			var src_sh = st.get("sh", [])
			if src_sh is Array:
				for n in src_sh:
					var t := str(n).strip_edges().substr(0, 20)
					if t != "" and not sh.has(t) and sh.size() < MAX_VARS * 2:
						sh.append(t)
			var entry := {"t": "vars", "l": clean_var_list(st.get("l", [])), "w": clean_watch_list(st.get("w", [])), "ls": ls}
			if not sh.is_empty():
				entry["sh"] = sh
			out.push_front(entry)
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
			elif CHOICES.has(k) or k == "v" or k == "l":
				p[k] = str(src_p.get(k, def["p"][k])).substr(0, 20)
				if CHOICES.has(k) and choice_index(k, p[k]) < 0:
					p[k] = str(def["p"][k])
			else:   # case de valeur (nombre, nom, ou bloc rond)
				p[k] = _san_val(src_p.get(k, def["p"][k]), 0)
		var nb := {"id": int(b.get("id", new_id())), "t": type, "p": p}
		if b.get("bp", false):
			nb["bp"] = true   # point d'arret (debogage)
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
			"ch": out[k] = str(v) if choice_index(k, str(v)) >= 0 else CHOICES[k][0][0]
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
## Valeurs d'un parametre dans tout le programme (ex : noms des fonctions definies, groupes utilises).
## only_type : ne regarder que ce type de bloc ("" = tous).
static func param_values(prog: Array, key: String, only_type: String = "") -> Array:
	var out: Array = []
	_param_walk(prog, key, only_type, out)
	return out


static func _param_walk(arr: Array, key: String, only_type: String, out: Array) -> void:
	for b in arr:
		if not (b is Dictionary):
			continue
		var p = b.get("p", {})
		if p is Dictionary:
			if p.has(key) and p[key] is String and (only_type == "" or str(b.get("t", "")) == only_type):
				var v := str(p[key]).strip_edges()
				if v != "" and not out.has(v):
					out.append(v)
			for pv in p.values():
				if pv is Dictionary:
					_param_walk([pv], key, only_type, out)
		for k in ["c", "e"]:
			if b.get(k) is Array:
				_param_walk(b[k], key, only_type, out)


## Renomme une valeur de parametre (ex : appels d'une fonction renommee).
static func rename_param(arr: Array, key: String, only_type: String, old: String, new_name: String) -> void:
	for b in arr:
		if not (b is Dictionary):
			continue
		var p = b.get("p", {})
		if p is Dictionary:
			if (only_type == "" or str(b.get("t", "")) == only_type) and p.get(key) is String and str(p[key]) == old:
				p[key] = new_name
			for pv in p.values():
				if pv is Dictionary:
					rename_param([pv], key, only_type, old, new_name)
		for k in ["c", "e"]:
			if b.get(k) is Array:
				rename_param(b[k], key, only_type, old, new_name)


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


## Mode strategie : variable / liste commune a tous les programmes du joueur (sinon une par unite).
static func set_shared(prog: Array, name: String, on: bool) -> void:
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			if not st.has("sh"):
				st["sh"] = []
			if on and not st["sh"].has(name):
				st["sh"].append(name)
			elif not on:
				st["sh"].erase(name)
			return


## Renomme une variable (is_list = false) ou une liste partout dans le programme.
## Renvoie le nouveau nom ("" si refuse).
static func rename_name(prog: Array, old: String, new_name: String, is_list: bool) -> String:
	var t := clean_list_name(new_name) if is_list else clean_var_name(new_name)
	if t == "" or t == old:
		return ""
	var taken: Array = user_lists(prog) if is_list else user_vars(prog)
	if taken.has(t):
		return ""
	_rename_in(prog, old, t, "l" if is_list else "v")
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			for k in ["l", "ls", "w", "sh"]:
				if st.get(k) is Array:
					var arr: Array = st[k]
					var i := arr.find(old)
					if i >= 0 and (k != "l" or not is_list) and (k != "ls" or is_list):
						arr[i] = t
	return t


static func _rename_in(node: Variant, old: String, nn: String, key: String) -> void:
	if node is Array:
		for x in node:
			_rename_in(x, old, nn, key)
	elif node is Dictionary:
		var d: Dictionary = node
		if str(d.get("t", "")) == "vars":
			return
		if d.get(key) is String and d[key] == old:
			d[key] = nn
		for k in d:
			if d[k] is Array or d[k] is Dictionary:
				_rename_in(d[k], old, nn, key)


## Supprime une variable ou une liste : ses blocs « mettre / ajouter... » disparaissent,
## les blocs ronds qui la lisent sont retires de leur case.
static func delete_name(prog: Array, name: String, is_list: bool) -> void:
	var key := "l" if is_list else "v"
	var setters: Array = ["list_add", "list_del", "list_clear", "list_set", "save_list", "load_list"] if is_list else ["set_var", "change_var", "save_var", "load_var"]
	var reps: Array = ["list", "item", "len", "has"] if is_list else ["var"]
	for st in prog:
		if not (st is Dictionary):
			continue
		if str(st.get("t", "")) == "vars":
			for k in ["l", "ls", "w", "sh"]:
				if st.get(k) is Array and ((k == "l" and not is_list) or (k == "ls" and is_list) or k == "w" or k == "sh"):
					(st[k] as Array).erase(name)
		elif st.has("c"):
			_delete_in(st["c"], name, key, setters, reps)


static func _delete_in(arr: Array, name: String, key: String, setters: Array, reps: Array) -> void:
	var i := 0
	while i < arr.size():
		var b = arr[i]
		if b is Dictionary and setters.has(str(b.get("t", ""))) and str(b.get("p", {}).get(key, "")) == name:
			arr.remove_at(i)
			continue
		if b is Dictionary:
			_clean_reps(b, name, key, reps)
			var p: Dictionary = b.get("p", {})
			if p.get(key) is String and p[key] == name:
				p[key] = "compteur" if key == "v" else "liste"
			for k in ["c", "e"]:
				if b.get(k) is Array:
					_delete_in(b[k], name, key, setters, reps)
		i += 1


static func _clean_reps(d: Dictionary, name: String, key: String, reps: Array) -> void:
	for k in d.keys():
		var x = d[k]
		if x is Dictionary:
			if x.has("t") and reps.has(str(x["t"])) and str(x.get(key, "")) == name:
				d[k] = "" if str(x["t"]) != "has" else null
			else:
				_clean_reps(x, name, key, reps)


static func shared_names(prog: Array) -> Array:
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			return st.get("sh", [])
	return []


## Noms communs d'un programme, separes : [variables, listes].
static func shared_split(prog: Array) -> Array:
	var vs: Array = []
	var ls: Array = []
	for st in prog:
		if st is Dictionary and str(st.get("t", "")) == "vars":
			var lists: Array = st.get("ls", [])
			for n in st.get("sh", []):
				if lists.has(n):
					ls.append(n)
				else:
					vs.append(n)
	return [vs, ls]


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
