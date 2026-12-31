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
	{"id": "evenements", "name": "⟦bloc.evenements⟧", "color": "ffbf00"},
	{"id": "auto", "name": "⟦bloc.pilote_auto⟧", "color": "9b5de5"},
	{"id": "mouvement", "name": "⟦bloc.mouvement⟧", "color": "4c97ff"},
	{"id": "capteurs", "name": "⟦bloc.capteurs⟧", "color": "2bb673"},
	{"id": "operateurs", "name": "⟦bloc.operateurs⟧", "color": "59c059"},
	{"id": "controle", "name": "⟦bloc.controle⟧", "color": "ffab19"},
	{"id": "actions", "name": "⟦bloc.actions⟧", "color": "e6505f"},
	{"id": "variables", "name": "⟦bloc.variables⟧", "color": "ff7a1a"},
	{"id": "console", "name": "⟦bloc.console⟧", "color": "7e57c2"},
	{"id": "r_depl", "name": "⟦bloc.deplacement⟧", "color": "4c97ff"},
	{"id": "r_eco", "name": "⟦bloc.economie⟧", "color": "a0682d"},
	{"id": "r_constr", "name": "⟦bloc.construction⟧", "color": "8d6e63"},
	{"id": "r_prod", "name": "⟦bloc.production⟧", "color": "26a69a"},
	{"id": "r_tech", "name": "⟦bloc.technologies⟧", "color": "5c6bc0"},
	{"id": "r_combat", "name": "⟦bloc.combat⟧", "color": "e6505f"},
	{"id": "r_info", "name": "⟦bloc.infos⟧", "color": "2bb673"},
	{"id": "r_groupes", "name": "⟦bloc.groupes_et_ordres⟧", "color": "f06292"},
	{"id": "r_transport", "name": "⟦bloc.transport⟧", "color": "00acc1"},
	{"id": "r_msg", "name": "⟦bloc.messages⟧", "color": "e0a800"},
	{"id": "r_zones", "name": "⟦bloc.zones⟧", "color": "7cb342"},
	{"id": "fonctions", "name": "⟦bloc.fonctions⟧", "color": "ff6680"},
	{"id": "g_depl", "name": "⟦bloc.deplacement⟧", "color": "4c97ff"},
	{"id": "g_combat", "name": "⟦bloc.combat⟧", "color": "e6505f"},
	{"id": "g_moi", "name": "⟦bloc.mon_gloupon⟧", "color": "2bb673"},
	{"id": "g_sac", "name": "⟦bloc.sac_et_marchands⟧", "color": "a0682d"},
	{"id": "g_tri", "name": "⟦bloc.trier_mes_objets⟧", "color": "d81b60"},
	{"id": "g_familier", "name": "⟦bloc.familier⟧", "color": "7cb342"},
	{"id": "g_quetes", "name": "⟦bloc.quetes⟧", "color": "5c6bc0"},
	{"id": "g_comp", "name": "⟦bloc.competences⟧", "color": "9c4dcc"},
	{"id": "g_groupe", "name": "⟦bloc.groupe⟧", "color": "26a69a"},
	{"id": "g_metier", "name": "⟦bloc.metier_et_commerce⟧", "color": "c49000"},
	{"id": "g_bilan", "name": "⟦bloc.bilan⟧", "color": "546e7a"},
]
const RPG_CATS := ["g_depl", "g_combat", "g_comp", "g_groupe", "g_moi", "g_sac", "g_tri", "g_familier", "g_quetes", "g_metier", "g_bilan"]
## Jeu de role : les briques arrivent petit a petit, avec les 3 premieres quetes de programmation du maitre des quetes.
## Chaque quete a deja les briques qu'il lui faut : elles arrivent quand la quete d'avant est finie. Apres la derniere, toutes les autres.
const BRIQUES := [
	["q_premier_programme", ["start", "repeat", "forever", "wait", "g_target_near", "g_attack", "g_pickup"]],
	["q_potion_auto", ["ev_hp_low", "if", "lt", "g_hp_pct", "g_use"]],
	["q_combo", ["g_attack_go", "g_skill", "g_skill_ready", "g_mp_pct", "gt", "if_else", "until", "g_target_dead"]],
]
## Jeu de role : ces evenements ne sont plus proposes (un « si » dans la boucle fait mieux, ou un autre evenement s'en charge).
## Les programmes qui les ont deja les gardent, et ils marchent toujours.
const EV_CACHES := ["ev_mp_low", "ev_bandits", "ev_no_potion", "ev_full", "ev_worn", "ev_quest", "ev_level", "ev_drop", "ev_cart_lost",
	"ev_kill", "ev_spotted", "ev_revive", "ev_manual", "ev_failed"]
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
	"start": {"cat": "evenements", "text": "⟦bloc.quand_le_programme_est_lance⟧", "p": {}, "shape": "hat"},
	"goto": {"cat": "auto", "text": "⟦bloc.aller⟧", "p": {"d": "hopital"}},
	"repair": {"cat": "auto", "text": "⟦bloc.aller_a_l_hopital_et_se_reparer⟧", "p": {}},
	"aim": {"cat": "auto", "text": "⟦bloc.tirer_sur_l_ennemi_le_plus⟧", "p": {}},
	"move": {"cat": "mouvement", "text": "⟦bloc.avancer_de_pas⟧", "p": {"n": "50"}},
	"back": {"cat": "mouvement", "text": "⟦bloc.reculer_de_pas⟧", "p": {"n": "50"}},
	"turn_r": {"cat": "mouvement", "text": "⟦bloc.pivoter_a_droite_de_degres⟧", "p": {"n": "90"}},
	"turn_l": {"cat": "mouvement", "text": "⟦bloc.pivoter_a_gauche_de_degres⟧", "p": {"n": "90"}},
	"add_x": {"cat": "mouvement", "text": "⟦bloc.ajouter_a_x⟧", "p": {"n": "10"}},
	"add_y": {"cat": "mouvement", "text": "⟦bloc.ajouter_a_y⟧", "p": {"n": "10"}},
	"jump": {"cat": "mouvement", "text": "⟦bloc.sauter⟧", "p": {}},
	"shoot": {"cat": "actions", "text": "⟦bloc.tirer⟧", "p": {}},
	"shield_on": {"cat": "actions", "text": "⟦bloc.sortir_le_bouclier⟧", "p": {}},
	"shield_off": {"cat": "actions", "text": "⟦bloc.ranger_le_bouclier⟧", "p": {}},
	"wait": {"cat": "controle", "text": "⟦bloc.attendre_secondes⟧", "p": {"n": "1"}},
	"repeat": {"cat": "controle", "text": "⟦bloc.repeter_fois⟧", "p": {"n": "10"}, "shape": "c"},
	"forever": {"cat": "controle", "text": "⟦bloc.repeter_indefiniment⟧", "p": {}, "shape": "c"},
	"until": {"cat": "controle", "text": "⟦bloc.repeter_jusqu_a⟧", "p": {"cond": null}, "shape": "c"},
	"if": {"cat": "controle", "text": "⟦bloc.si_alors⟧", "p": {"cond": null}, "shape": "c"},
	"if_else": {"cat": "controle", "text": "⟦bloc.si_alors⟧", "p": {"cond": null}, "shape": "c2"},
	"wait_until": {"cat": "controle", "text": "⟦bloc.attendre_jusqu_a⟧", "p": {"cond": null}},
	"print": {"cat": "console", "text": "⟦bloc.ecrire_dans_la_console⟧", "p": {"s": "⟦bloc.ex_bonjour⟧"}},
	"say": {"cat": "console", "text": "⟦bloc.dire⟧", "p": {"s": "⟦bloc.ex_bonjour_2⟧"}},
	"say_for": {"cat": "console", "text": "⟦bloc.dire_pendant_secondes⟧", "p": {"s": "⟦bloc.ex_bonjour_2⟧", "n": "2"}},
	"set_var": {"cat": "variables", "text": "⟦bloc.mettre_a⟧", "p": {"v": "compteur", "n": "0"}},
	"change_var": {"cat": "variables", "text": "⟦bloc.ajouter_a⟧", "p": {"n": "1", "v": "compteur"}},
	"list_add": {"cat": "variables", "text": "⟦bloc.ajouter_a_2⟧", "p": {"s": "⟦bloc.ex_truc⟧", "l": "liste"}},
	"list_del": {"cat": "variables", "text": "⟦bloc.supprimer_l_element_de⟧", "p": {"n": "1", "l": "liste"}},
	"save_var": {"cat": "variables", "text": "⟦bloc.sauvegarder⟧", "p": {"v": "compteur"}},
	"load_var": {"cat": "variables", "text": "⟦bloc.charger⟧", "p": {"v": "compteur"}},
	"save_list": {"cat": "variables", "text": "⟦bloc.sauvegarder_la_liste⟧", "p": {"l": "liste"}},
	"load_list": {"cat": "variables", "text": "⟦bloc.charger_la_liste⟧", "p": {"l": "liste"}},
	"forget_all": {"cat": "variables", "text": "⟦bloc.tout_oublier_effacer_la⟧", "p": {}},
	"list_clear": {"cat": "variables", "text": "⟦bloc.supprimer_tous_les_elements_de⟧", "p": {"l": "liste"}},
	# ---- mode RTS (civilisation) : evenements
	"ev_created": {"cat": "evenements", "text": "⟦bloc.quand_je_suis_cree⟧", "p": {}, "shape": "hat"},
	"ev_msg": {"cat": "evenements", "text": "⟦bloc.quand_je_recois_le_message⟧", "p": {"m": "⟦bloc.ex_attaque⟧"}, "shape": "hat"},
	"ev_enemy": {"cat": "evenements", "text": "⟦bloc.quand_un_ennemi_est_repere⟧", "p": {}, "shape": "hat"},
	"ev_attacked": {"cat": "evenements", "text": "⟦bloc.quand_je_suis_attaque⟧", "p": {}, "shape": "hat"},
	"ev_full": {"cat": "evenements", "text": "⟦bloc.quand_mon_sac_est_plein⟧", "p": {}, "shape": "hat"},
	"ev_depleted": {"cat": "evenements", "text": "⟦bloc.quand_ma_ressource_est_epuisee⟧", "p": {}, "shape": "hat"},
	"ev_built": {"cat": "evenements", "text": "⟦bloc.quand_une_construction_est⟧", "p": {}, "shape": "hat"},
	"ev_produced": {"cat": "evenements", "text": "⟦bloc.quand_une_unite_est_produite⟧", "p": {}, "shape": "hat"},
	"ev_research": {"cat": "evenements", "text": "⟦bloc.quand_une_recherche_est⟧", "p": {}, "shape": "hat"},
	"ev_failed": {"cat": "evenements", "text": "⟦bloc.quand_une_tache_echoue⟧", "p": {}, "shape": "hat"},
	"ev_damaged": {"cat": "evenements", "text": "⟦bloc.quand_un_batiment_est_endommage⟧", "p": {}, "shape": "hat"},
	"ev_destroyed": {"cat": "evenements", "text": "⟦bloc.quand_une_de_mes_unites_est⟧", "p": {}, "shape": "hat"},
	"ev_low": {"cat": "evenements", "text": "⟦bloc.quand_le_stock_de_passe_sous⟧", "p": {"rs": "nourriture", "n": "50"}, "shape": "hat"},
	"ev_zone_in": {"cat": "evenements", "text": "⟦bloc.quand_une_unite_entre_dans_la⟧", "p": {"zn": "base"}, "shape": "hat"},
	"ev_zone_out": {"cat": "evenements", "text": "⟦bloc.quand_une_unite_sort_de_la_zone⟧", "p": {"zn": "base"}, "shape": "hat"},
	"ev_manual": {"cat": "evenements", "text": "⟦bloc.quand_ma_tache_manuelle_est⟧", "p": {}, "shape": "hat"},
	# deplacement
	"go_xy": {"cat": "r_depl", "text": "⟦bloc.aller_a_x_y⟧", "p": {"x": "500", "y": "500"}},
	"go_ent": {"cat": "r_depl", "text": "⟦bloc.aller_vers_n⟧", "p": {"id": "1"}},
	"follow": {"cat": "r_depl", "text": "⟦bloc.suivre_n⟧", "p": {"id": "1"}},
	"patrol": {"cat": "r_depl", "text": "⟦bloc.patrouiller_jusqu_a_x_y⟧", "p": {"x": "500", "y": "500"}},
	"explore": {"cat": "r_depl", "text": "⟦bloc.explorer_la_carte⟧", "p": {}},
	"go_zone": {"cat": "r_depl", "text": "⟦bloc.aller_dans_la_zone⟧", "p": {"zn": "base"}},
	"formation": {"cat": "r_depl", "text": "⟦bloc.deplacer_le_groupe_en_formation⟧", "p": {"g": "armée", "x": "500", "y": "500"}},
	"stop": {"cat": "r_depl", "text": "⟦bloc.arreter⟧", "p": {}},
	# economie
	"gather": {"cat": "r_eco", "text": "⟦bloc.recolter⟧", "p": {"rs": "bois"}},
	"gather_id": {"cat": "r_eco", "text": "⟦bloc.recolter_la_ressource_n⟧", "p": {"id": "1"}},
	"deposit": {"cat": "r_eco", "text": "⟦bloc.deposer_mes_ressources⟧", "p": {}},
	# construction
	"build": {"cat": "r_constr", "text": "⟦bloc.construire_a_x_y⟧", "p": {"bt": "maison", "x": "500", "y": "500"}},
	"build_near": {"cat": "r_constr", "text": "⟦bloc.construire_pres_de_moi⟧", "p": {"bt": "maison"}},
	"wall": {"cat": "r_constr", "text": "⟦bloc.construire_un_mur_de_x_y_a⟧", "p": {"x": "400", "y": "400", "x2": "600", "y2": "400"}},
	"fix": {"cat": "r_constr", "text": "⟦bloc.reparer_n⟧", "p": {"id": "1"}},
	"upgrade": {"cat": "r_constr", "text": "⟦bloc.ameliorer_le_batiment_n⟧", "p": {"id": "1"}},
	"gate_open": {"cat": "r_constr", "text": "⟦bloc.ouvrir_la_porte_n⟧", "p": {"id": "1"}},
	"gate_close": {"cat": "r_constr", "text": "⟦bloc.fermer_la_porte_n⟧", "p": {"id": "1"}},
	# production
	"produce": {"cat": "r_prod", "text": "⟦bloc.produire⟧", "p": {"ut": "villageois"}},
	"produce_n": {"cat": "r_prod", "text": "⟦bloc.produire_2⟧", "p": {"n": "3", "ut": "villageois"}},
	"cancel_prod": {"cat": "r_prod", "text": "⟦bloc.annuler_la_derniere_production⟧", "p": {}},
	"rally": {"cat": "r_prod", "text": "⟦bloc.point_de_rassemblement_a_x_y⟧", "p": {"x": "500", "y": "500"}},
	# technologies
	"research": {"cat": "r_tech", "text": "⟦bloc.rechercher⟧", "p": {"tc": "archerie"}},
	# combat
	"attack": {"cat": "r_combat", "text": "⟦bloc.attaquer_n⟧", "p": {"id": "1"}},
	"attack_xy": {"cat": "r_combat", "text": "⟦bloc.attaquer_la_position_x_y⟧", "p": {"x": "500", "y": "500"}},
	"defend_zone": {"cat": "r_combat", "text": "⟦bloc.defendre_la_zone⟧", "p": {"zn": "base"}},
	"guard": {"cat": "r_combat", "text": "⟦bloc.proteger_n⟧", "p": {"id": "1"}},
	"retreat": {"cat": "r_combat", "text": "⟦bloc.battre_en_retraite⟧", "p": {}},
	"stance": {"cat": "r_combat", "text": "⟦bloc.posture⟧", "p": {"st": "defensive"}},
	# groupes et ordres
	"fill_q": {"cat": "r_groupes", "text": "⟦bloc.mettre_dans⟧", "p": {"l": "liste", "q": "villageois_inactifs"}},
	"fill_task": {"cat": "r_groupes", "text": "⟦bloc.mettre_dans_mes_unites_qui_font⟧", "p": {"l": "liste", "tk": "recolte_bois"}},
	"fill_u": {"cat": "r_groupes", "text": "⟦bloc.mettre_dans_mes⟧", "p": {"l": "liste", "ut": "villageois"}},
	"fill_b": {"cat": "r_groupes", "text": "⟦bloc.mettre_dans_mes_2⟧", "p": {"l": "liste", "bt": "maison"}},
	"fill_g": {"cat": "r_groupes", "text": "⟦bloc.mettre_dans_le_groupe⟧", "p": {"l": "liste", "g": "armée"}},
	"for_each": {"cat": "r_groupes", "text": "⟦bloc.pour_chaque_de⟧", "p": {"v": "compteur", "l": "liste"}, "shape": "c"},
	"group_add": {"cat": "r_groupes", "text": "⟦bloc.ajouter_n_au_groupe⟧", "p": {"id": "1", "g": "armée"}},
	"group_del": {"cat": "r_groupes", "text": "⟦bloc.retirer_n_du_groupe⟧", "p": {"id": "1", "g": "armée"}},
	"group_clear": {"cat": "r_groupes", "text": "⟦bloc.vider_le_groupe⟧", "p": {"g": "armée"}},
	"order": {"cat": "r_groupes", "text": "⟦bloc.ordonner_a_n⟧", "p": {"id": "1", "ac": "aller", "x": "500", "y": "500"}},
	"order_g": {"cat": "r_groupes", "text": "⟦bloc.ordonner_au_groupe⟧", "p": {"g": "armée", "ac": "aller", "x": "500", "y": "500"}},
	"order_l": {"cat": "r_groupes", "text": "⟦bloc.ordonner_a_la_liste⟧", "p": {"l": "liste", "ac": "aller", "x": "500", "y": "500"}},
	"order_prod": {"cat": "r_groupes", "text": "⟦bloc.demander_a_n_de_produire⟧", "p": {"id": "1", "ut": "villageois"}},
	"order_research": {"cat": "r_groupes", "text": "⟦bloc.demander_a_n_de_rechercher⟧", "p": {"id": "1", "tc": "archerie"}},
	"order_build": {"cat": "r_groupes", "text": "⟦bloc.demander_a_n_de_construire_a_x⟧", "p": {"id": "1", "bt": "maison", "x": "500", "y": "500"}},
	# transport
	"embark": {"cat": "r_transport", "text": "⟦bloc.monter_dans_n⟧", "p": {"id": "1"}},
	"unload": {"cat": "r_transport", "text": "⟦bloc.debarquer_a_x_y⟧", "p": {"x": "500", "y": "500"}},
	# messages
	"send_all": {"cat": "r_msg", "text": "⟦bloc.envoyer_a_tout_le_monde_avec⟧", "p": {"m": "⟦bloc.ex_attaque⟧", "n": "0"}},
	"send_id": {"cat": "r_msg", "text": "⟦bloc.envoyer_a_n_avec⟧", "p": {"m": "⟦bloc.ex_attaque⟧", "id": "1", "n": "0"}},
	"send_g": {"cat": "r_msg", "text": "⟦bloc.envoyer_au_groupe_avec⟧", "p": {"m": "⟦bloc.ex_attaque⟧", "g": "armée", "n": "0"}},
	"send_f": {"cat": "r_msg", "text": "⟦bloc.envoyer_a_la_famille_avec⟧", "p": {"m": "⟦bloc.ex_attaque⟧", "fm": "soldats", "n": "0"}},
	# zones
	"zone_new": {"cat": "r_zones", "text": "⟦bloc.creer_la_zone_en_x_y_rayon⟧", "p": {"zn": "base", "x": "500", "y": "500", "r": "200"}},
	"zone_on": {"cat": "r_zones", "text": "⟦bloc.creer_la_zone_autour_de_n_rayon⟧", "p": {"zn": "escorte", "id": "1", "r": "150"}},
	"zone_del": {"cat": "r_zones", "text": "⟦bloc.supprimer_la_zone⟧", "p": {"zn": "base"}},
	"fill_zone": {"cat": "r_zones", "text": "⟦bloc.mettre_dans_de_la_zone⟧", "p": {"l": "liste", "q2": "ennemis", "zn": "base"}},
	# fonctions
	"fn_def": {"cat": "fonctions", "text": "⟦bloc.definir_la_fonction⟧", "p": {"fn": "⟦bloc.ex_ma_fonction⟧"}, "shape": "hat"},
	"call": {"cat": "fonctions", "text": "⟦bloc.appeler_avec_et⟧", "p": {"fn": "⟦bloc.ex_ma_fonction⟧", "a1": "0", "a2": "0", "a3": "0", "a4": "0"}},
	"ret": {"cat": "fonctions", "text": "⟦bloc.retourner⟧", "p": {"n": "0"}},
	"list_set": {"cat": "variables", "text": "⟦bloc.remplacer_l_element_de_par⟧", "p": {"n": "1", "l": "liste", "s": "⟦bloc.ex_truc⟧"}},
	# ---- mode Jeu de role (g_ = Gloupon)
	"ev_hp_low": {"cat": "evenements", "text": "⟦bloc.quand_ma_jauge_passe_sous⟧", "p": {"jg": "vie", "n": "40"}, "shape": "hat"},
	"ev_mp_low": {"cat": "evenements", "text": "⟦bloc.quand_mon_mana_passe_sous⟧", "p": {"n": "20"}, "shape": "hat"},
	"ev_kill": {"cat": "evenements", "text": "⟦bloc.quand_je_bats_un_monstre⟧", "p": {}, "shape": "hat"},
	"ev_level": {"cat": "evenements", "text": "⟦bloc.quand_je_gagne_un_niveau⟧", "p": {}, "shape": "hat"},
	"ev_dead": {"cat": "evenements", "text": "⟦bloc.quand_je_suis_k_o⟧", "p": {}, "shape": "hat"},
	"ev_revive": {"cat": "evenements", "text": "⟦bloc.quand_je_reviens_en_jeu⟧", "p": {}, "shape": "hat"},
	"ev_drop": {"cat": "evenements", "text": "⟦bloc.quand_un_objet_tombe_pour_moi⟧", "p": {}, "shape": "hat"},
	"ev_no_potion": {"cat": "evenements", "text": "⟦bloc.quand_je_n_ai_plus_de_potion⟧", "p": {}, "shape": "hat"},
	"ev_worn": {"cat": "evenements", "text": "⟦bloc.quand_mon_equipement_s_abime⟧", "p": {}, "shape": "hat"},
	"ev_quest": {"cat": "evenements", "text": "⟦bloc.quand_une_quete_est_terminee⟧", "p": {}, "shape": "hat"},
	"ev_spotted": {"cat": "evenements", "text": "⟦bloc.quand_un_monstre_me_repere⟧", "p": {}, "shape": "hat"},
	"ev_button": {"cat": "evenements", "text": "⟦bloc.quand_je_clique_sur_le_bouton⟧", "p": {"b": "⟦bloc.ex_chasse⟧"}, "shape": "hat"},
	"ev_bandits": {"cat": "evenements", "text": "⟦bloc.quand_des_bandits_attaquent_mon⟧", "p": {}, "shape": "hat"},
	"ev_cart_hit": {"cat": "evenements", "text": "⟦bloc.quand_mon_transport_est_attaque⟧", "p": {}, "shape": "hat"},
	"ev_cart_lost": {"cat": "evenements", "text": "⟦bloc.quand_mon_transport_est_detruit⟧", "p": {}, "shape": "hat"},
	"g_suit_on": {"cat": "g_metier", "text": "⟦bloc.mettre_ma_tenue_de_metier⟧", "p": {}},
	"g_suit_off": {"cat": "g_metier", "text": "⟦bloc.enlever_ma_tenue_de_metier⟧", "p": {}},
	"g_cart_out": {"cat": "g_metier", "text": "⟦bloc.sortir_mon_transport⟧", "p": {}},
	"g_cart_in": {"cat": "g_metier", "text": "⟦bloc.ranger_mon_transport_dans_mon⟧", "p": {}},
	"g_ride": {"cat": "g_metier", "text": "⟦bloc.monter_sur_mon_transport⟧", "p": {}},
	"g_unride": {"cat": "g_metier", "text": "⟦bloc.descendre_de_mon_transport⟧", "p": {}},
	"g_goods_buy": {"cat": "g_metier", "text": "⟦bloc.charger_caisses_de⟧", "p": {"n": "10", "ma": "m_gelee_sucree"}},
	"g_goods_sell": {"cat": "g_metier", "text": "⟦bloc.vendre_toute_ma_cargaison⟧", "p": {}},
	"g_attack_cart": {"cat": "g_metier", "text": "⟦bloc.attaquer_le_transport_ennemi_le⟧", "p": {}},
	"g_attack_job": {"cat": "g_metier", "text": "⟦bloc.attaquer_l_ennemi_de_metier_le⟧", "p": {}},
	"g_button_add": {"cat": "g_moi", "text": "⟦bloc.ajouter_le_bouton_a_ma_barre⟧", "p": {"b": "⟦bloc.ex_chasse⟧"}},
	"g_button_del": {"cat": "g_moi", "text": "⟦bloc.retirer_le_bouton_de_ma_barre⟧", "p": {"b": "⟦bloc.ex_chasse⟧"}},
	"g_go_xy": {"cat": "g_depl", "text": "⟦bloc.aller_a_x_y⟧", "p": {"x": "3000", "y": "3000"}},
	"g_go_ent": {"cat": "g_depl", "text": "⟦bloc.aller_vers_le_n⟧", "p": {"id": "1"}},
	"g_go_npc": {"cat": "g_depl", "text": "⟦bloc.aller_voir⟧", "p": {"pn": "marchand_potions"}},
	"g_go_town": {"cat": "g_depl", "text": "⟦bloc.retourner_en_ville⟧", "p": {}},
	"g_travel": {"cat": "g_depl", "text": "⟦bloc.voyager_jusqu_a⟧", "p": {"vi": "ville_2"}},
	"g_stop": {"cat": "g_depl", "text": "⟦bloc.s_arreter⟧", "p": {}},
	"g_target_near": {"cat": "g_combat", "text": "⟦bloc.cibler_le_plus_proche⟧", "p": {"cq": "monstre"}},
	"g_target_type": {"cat": "g_combat", "text": "⟦bloc.cibler_le_le_plus_proche⟧", "p": {"mo": "gloubi"}},
	"g_target_lvl": {"cat": "g_combat", "text": "⟦bloc.cibler_un_monstre_de_niveau_a⟧", "p": {"a": "1", "b": "5"}},
	"g_attack": {"cat": "g_combat", "text": "⟦bloc.attaquer_ma_cible⟧", "p": {}},
	"g_attack_go": {"cat": "g_combat", "text": "⟦bloc.commencer_a_attaquer_ma_cible⟧", "p": {}},
	"g_attack_id": {"cat": "g_combat", "text": "⟦bloc.attaquer_le_n⟧", "p": {"id": "1"}},
	"g_revive": {"cat": "g_combat", "text": "⟦bloc.revenir_en_ville_apres_un_k_o⟧", "p": {}},
	"g_use": {"cat": "g_sac", "text": "⟦bloc.utiliser⟧", "p": {"ob": "potion_vie_1"}},
	"g_throw": {"cat": "g_sac", "text": "⟦bloc.jeter_par_terre⟧", "p": {"ob": "potion_vie_1"}},
	"g_break_loot": {"cat": "g_sac", "text": "⟦bloc.casser_tout_le_butin_de⟧", "p": {}},
	"g_break_tri": {"cat": "g_tri", "text": "⟦bloc.casser_de_mon_sac⟧", "p": {"fs": "arme", "qs": "sans", "nv": "tout"}},
	"g_skill": {"cat": "g_comp", "text": "⟦bloc.utiliser_la_competence⟧", "p": {"sk": "coup_puissant"}},
	"g_follow": {"cat": "g_groupe", "text": "⟦bloc.suivre_ma_cible⟧", "p": {}},
	"g_follow_leader": {"cat": "g_groupe", "text": "⟦bloc.suivre_le_chef_du_groupe⟧", "p": {}},
	"g_follow_id": {"cat": "g_groupe", "text": "⟦bloc.suivre_le_n⟧", "p": {"id": "1"}},
	"g_group_list": {"cat": "g_groupe", "text": "⟦bloc.mettre_les_noms_de_mon_groupe⟧", "p": {"l": "groupe"}},
	"g_untarget": {"cat": "g_combat", "text": "⟦bloc.ne_plus_cibler⟧", "p": {}},
	"g_stop_attack": {"cat": "g_combat", "text": "⟦bloc.arreter_d_attaquer⟧", "p": {}},
	"g_target_name": {"cat": "g_combat", "text": "⟦bloc.cibler_celui_dont_le_nom⟧", "p": {"s": "⟦bloc.ex_gloubi⟧"}},
	"g_learn": {"cat": "g_comp", "text": "⟦bloc.apprendre_la_competence⟧", "p": {"sk": "coup_puissant"}},
	"g_mastery_up": {"cat": "g_comp", "text": "⟦bloc.monter_la_maitrise⟧", "p": {"ar": "epee"}},
	"g_skill_ally": {"cat": "g_comp", "text": "⟦bloc.utiliser_sur_l_allie_le_plus⟧", "p": {"sk": "soin"}},
	"g_buff_ally": {"cat": "g_comp", "text": "⟦bloc.donner_a_un_allie_qui_ne_l_a_pas⟧", "p": {"sk": "force"}},
	"g_skill_id": {"cat": "g_comp", "text": "⟦bloc.lancer_sur_le_n⟧", "p": {"sk": "force", "id": "1"}},
	"g_revive_ally": {"cat": "g_comp", "text": "⟦bloc.relever_un_allie_k_o_pres_de⟧", "p": {}},
	"g_pickup": {"cat": "g_sac", "text": "⟦bloc.ramasser⟧", "p": {"fi": "tout", "qs": "tout", "nv": "tout"}},
	"g_buy": {"cat": "g_sac", "text": "⟦bloc.acheter⟧", "p": {"n": "5", "ob": "potion_vie_1"}},
	"g_sell_loot": {"cat": "g_sac", "text": "⟦bloc.vendre_tout_mon_butin⟧", "p": {}},
	"g_sell_tri": {"cat": "g_tri", "text": "⟦bloc.vendre_de_mon_sac⟧", "p": {"fs": "arme", "qs": "sans", "nv": "tout"}},
	# « cet objet » : celui trouve par « j'ai dans mon sac » ou « pour chaque objet »
	"g_each": {"cat": "g_tri", "text": "⟦bloc.pour_chaque_objet_de_mon_sac⟧", "p": {"fs": "tout", "qs": "tout", "nv": "tout"}, "shape": "c"},
	"g_it_equip": {"cat": "g_tri", "text": "⟦bloc.equiper_cet_objet⟧", "p": {}},
	"g_it_break": {"cat": "g_tri", "text": "⟦bloc.casser_cet_objet⟧", "p": {}},
	"g_it_sell": {"cat": "g_tri", "text": "⟦bloc.vendre_cet_objet⟧", "p": {}},
	"g_it_pet": {"cat": "g_tri", "text": "⟦bloc.donner_cet_objet_au_familier⟧", "p": {}},
	"g_run_log": {"cat": "g_bilan", "text": "⟦bloc.ecrire_mon_bilan⟧", "p": {}},
	"g_run_zero": {"cat": "g_bilan", "text": "⟦bloc.remettre_mon_bilan_a_zero⟧", "p": {}},
	"g_repair": {"cat": "g_sac", "text": "⟦bloc.reparer_mon_equipement⟧", "p": {}},
	"g_stat": {"cat": "g_moi", "text": "⟦bloc.ajouter_point_s_en⟧", "p": {"n": "1", "ca": "str"}},
	"g_pet_call": {"cat": "g_familier", "text": "⟦bloc.appeler_mon_familier⟧", "p": {"fa": "fouineur"}},
	"g_pet_home": {"cat": "g_familier", "text": "⟦bloc.renvoyer_mon_familier⟧", "p": {}},
	"g_pet_garde": {"cat": "g_familier", "text": "⟦bloc.mon_familier_met_le_butin⟧", "p": {"ds": "sien"}},
	"g_pet_put": {"cat": "g_familier", "text": "⟦bloc.donner_a_mon_familier⟧", "p": {"n": "10", "ob": "potion_vie_1"}},
	"g_pet_take": {"cat": "g_familier", "text": "⟦bloc.reprendre_a_mon_familier⟧", "p": {"n": "10", "ob": "potion_vie_1"}},
	"g_pet_put_all": {"cat": "g_familier", "text": "⟦bloc.tout_donner_a_mon_familier⟧", "p": {"fs": "butin", "qs": "tout", "nv": "tout"}},
	"g_pet_take_all": {"cat": "g_familier", "text": "⟦bloc.tout_reprendre_a_mon_familier⟧", "p": {"fs": "tout", "qs": "tout", "nv": "tout"}},
	"g_pet_tri": {"cat": "g_familier", "text": "⟦bloc.mon_familier_ne_ramasse_que⟧", "p": {"fi": "arc", "qs": "tout", "nv": "tout"}},
	"g_pet_tri_add": {"cat": "g_familier", "text": "⟦bloc.mon_familier_ramasse_aussi⟧", "p": {"fi": "equipement", "qs": "avec", "nv": "tout"}},
	"g_quest_accept": {"cat": "g_quetes", "text": "⟦bloc.accepter_les_quetes_proposees⟧", "p": {}},
	"g_quest_done": {"cat": "g_quetes", "text": "⟦bloc.rendre_les_quetes_terminees⟧", "p": {}},
}

## Blocs ronds (valeur) et hexagonaux (booleen). k : genre de chaque case
##   "num" (valeur), "bool" (condition), "w" (quoi), "z" (zone), "v" (nom de variable)
const REPORTERS := {
	"sense": {"cat": "capteurs", "shape": "bool", "text": "⟦bloc.texte⟧", "k": {"w": "w", "z": "z"}},
	"sense_d": {"cat": "capteurs", "shape": "bool", "text": "⟦bloc.a_moins_de_pas⟧", "k": {"w": "w", "z": "zd", "d": "num"}},
	"lt": {"cat": "operateurs", "shape": "bool", "text": "⟦bloc.texte_2⟧", "k": {"a": "num", "b": "num"}},
	"gt": {"cat": "operateurs", "shape": "bool", "text": "⟦bloc.texte_3⟧", "k": {"a": "num", "b": "num"}},
	"eq": {"cat": "operateurs", "shape": "bool", "text": "⟦bloc.texte_4⟧", "k": {"a": "num", "b": "num"}},
	"and": {"cat": "operateurs", "shape": "bool", "text": "⟦bloc.et⟧", "k": {"a": "bool", "b": "bool"}},
	"or": {"cat": "operateurs", "shape": "bool", "text": "⟦bloc.ou⟧", "k": {"a": "bool", "b": "bool"}},
	"not": {"cat": "operateurs", "shape": "bool", "text": "⟦bloc.non⟧", "k": {"a": "bool"}},
	"add": {"cat": "operateurs", "shape": "value", "text": "⟦bloc.texte_5⟧", "k": {"a": "num", "b": "num"}},
	"sub": {"cat": "operateurs", "shape": "value", "text": "⟦bloc.texte_6⟧", "k": {"a": "num", "b": "num"}},
	"mul": {"cat": "operateurs", "shape": "value", "text": "⟦bloc.texte_7⟧", "k": {"a": "num", "b": "num"}},
	"div": {"cat": "operateurs", "shape": "value", "text": "⟦bloc.texte_8⟧", "k": {"a": "num", "b": "num"}},
	"var": {"cat": "variables", "shape": "value", "text": "⟦bloc.texte_9⟧", "k": {"v": "v"}},
	"join": {"cat": "operateurs", "shape": "value", "text": "⟦bloc.regrouper_et⟧", "k": {"a": "num", "b": "num"}},
	"enemy_fires": {"cat": "capteurs", "shape": "bool", "text": "⟦bloc.un_ennemi_tire⟧", "k": {}},
	"ally_fires": {"cat": "capteurs", "shape": "bool", "text": "⟦bloc.un_allie_tire⟧", "k": {}},
	"enemy_shot": {"cat": "capteurs", "shape": "value", "text": "⟦bloc.n_de_l_ennemi_qui_tire⟧", "k": {}},
	"ally_shot": {"cat": "capteurs", "shape": "value", "text": "⟦bloc.n_de_l_allie_qui_tire⟧", "k": {}},
	"list": {"cat": "variables", "shape": "value", "text": "⟦bloc.texte_10⟧", "k": {"l": "l"}},
	"item": {"cat": "variables", "shape": "value", "text": "⟦bloc.element_de⟧", "k": {"a": "num", "l": "l"}},
	"len": {"cat": "variables", "shape": "value", "text": "⟦bloc.longueur_de⟧", "k": {"l": "l"}},
	"has": {"cat": "variables", "shape": "bool", "text": "⟦bloc.contient⟧", "k": {"l": "l", "a": "num"}},
	# ---- mode RTS : blocs ronds et hexagonaux (n° = numero d'une entite)
	"dist_xy": {"cat": "r_depl", "shape": "value", "text": "⟦bloc.distance_jusqu_a_x_y⟧", "k": {"a": "num", "b": "num"}},
	"reach": {"cat": "r_depl", "shape": "bool", "text": "⟦bloc.x_y_est_accessible⟧", "k": {"a": "num", "b": "num"}},
	"stock": {"cat": "r_eco", "shape": "value", "text": "⟦bloc.en_stock⟧", "k": {"rs": "ch"}},
	"carried": {"cat": "r_eco", "shape": "value", "text": "⟦bloc.quantite_transportee⟧", "k": {}},
	"carry_left": {"cat": "r_eco", "shape": "value", "text": "⟦bloc.place_libre_dans_mon_sac⟧", "k": {}},
	"near_res": {"cat": "r_eco", "shape": "value", "text": "⟦bloc.n_de_la_ressource_la_plus⟧", "k": {"rs": "ch"}},
	"near_drop": {"cat": "r_eco", "shape": "value", "text": "⟦bloc.n_du_depot_le_plus_proche⟧", "k": {}},
	"spot_x": {"cat": "r_constr", "shape": "value", "text": "⟦bloc.x_d_un_emplacement_pour⟧", "k": {"bt": "ch"}},
	"spot_y": {"cat": "r_constr", "shape": "value", "text": "⟦bloc.y_d_un_emplacement_pour⟧", "k": {"bt": "ch"}},
	"can_build": {"cat": "r_constr", "shape": "bool", "text": "⟦bloc.je_peux_construire⟧", "k": {"bt": "ch"}},
	"queue_len": {"cat": "r_prod", "shape": "value", "text": "⟦bloc.taille_de_ma_file_de_production⟧", "k": {}},
	"queue_bt": {"cat": "r_prod", "shape": "value", "text": "⟦bloc.taille_des_files_de⟧", "k": {"bt": "ch"}},
	"tech_done": {"cat": "r_tech", "shape": "bool", "text": "⟦bloc.est_decouverte⟧", "k": {"tc": "ch"}},
	"tech_ok": {"cat": "r_tech", "shape": "bool", "text": "⟦bloc.peut_etre_recherchee⟧", "k": {"tc": "ch"}},
	"tech_cost": {"cat": "r_tech", "shape": "value", "text": "⟦bloc.cout_de_en⟧", "k": {"tc": "ch", "rs": "ch"}},
	"tech_req": {"cat": "r_tech", "shape": "value", "text": "⟦bloc.ce_qu_il_manque_pour⟧", "k": {"tc": "ch"}},
	"near_enemy": {"cat": "r_combat", "shape": "value", "text": "⟦bloc.n_de_l_ennemi_visible_le_plus⟧", "k": {}},
	"enemy_seen": {"cat": "r_combat", "shape": "bool", "text": "⟦bloc.un_ennemi_est_visible⟧", "k": {}},
	"in_range": {"cat": "r_combat", "shape": "bool", "text": "⟦bloc.n_est_a_portee⟧", "k": {"a": "num"}},
	"my_id": {"cat": "r_info", "shape": "value", "text": "⟦bloc.mon_n⟧", "k": {}},
	"hp_of": {"cat": "r_info", "shape": "value", "text": "⟦bloc.vie_de_n⟧", "k": {"a": "num"}},
	"maxhp_of": {"cat": "r_info", "shape": "value", "text": "⟦bloc.vie_max_de_n⟧", "k": {"a": "num"}},
	"x_of": {"cat": "r_info", "shape": "value", "text": "⟦bloc.x_de_n⟧", "k": {"a": "num"}},
	"y_of": {"cat": "r_info", "shape": "value", "text": "⟦bloc.y_de_n⟧", "k": {"a": "num"}},
	"dist_ab": {"cat": "r_info", "shape": "value", "text": "⟦bloc.distance_entre_n_et_n⟧", "k": {"a": "num", "b": "num"}},
	"type_of": {"cat": "r_info", "shape": "value", "text": "⟦bloc.type_de_n⟧", "k": {"a": "num"}},
	"owner_of": {"cat": "r_info", "shape": "value", "text": "⟦bloc.joueur_de_n⟧", "k": {"a": "num"}},
	"task_of": {"cat": "r_info", "shape": "value", "text": "⟦bloc.tache_de_n⟧", "k": {"a": "num"}},
	"me_task_is": {"cat": "r_info", "shape": "bool", "text": "⟦bloc.je_fais⟧", "p": {"tk": "inactif"}, "k": {"tk": "ch"}},
	"task_is": {"cat": "r_info", "shape": "bool", "text": "⟦bloc.n_fait⟧", "k": {"a": "num", "tk": "ch"}},
	"count_u": {"cat": "r_info", "shape": "value", "text": "⟦bloc.nombre_de⟧", "k": {"ut": "ch"}},
	"count_b": {"cat": "r_info", "shape": "value", "text": "⟦bloc.nombre_de_2⟧", "k": {"bt": "ch"}},
	"pop_used": {"cat": "r_info", "shape": "value", "text": "⟦bloc.population_utilisee⟧", "k": {}},
	"pop_left": {"cat": "r_info", "shape": "value", "text": "⟦bloc.places_de_population_libres⟧", "k": {}},
	"game_time": {"cat": "r_info", "shape": "value", "text": "⟦bloc.temps_de_jeu⟧", "k": {}},
	"my_player": {"cat": "r_info", "shape": "value", "text": "⟦bloc.mon_numero_de_joueur⟧", "k": {}},
	"cap_left": {"cat": "r_transport", "shape": "value", "text": "⟦bloc.places_libres_dans_n⟧", "k": {"a": "num"}},
	"msg_val": {"cat": "r_msg", "shape": "value", "text": "⟦bloc.valeur_du_message⟧", "k": {}},
	"msg_from": {"cat": "r_msg", "shape": "value", "text": "⟦bloc.n_de_l_expediteur⟧", "k": {}},
	"in_zone": {"cat": "r_zones", "shape": "bool", "text": "⟦bloc.n_est_dans_la_zone⟧", "k": {"a": "num", "b": "num"}},
	"count_zone": {"cat": "r_zones", "shape": "value", "text": "⟦bloc.nombre_de_dans_la_zone⟧", "k": {"q2": "ch", "b": "num"}},
	"arg1": {"cat": "fonctions", "shape": "value", "text": "⟦bloc.parametre_1⟧", "k": {}},
	"arg2": {"cat": "fonctions", "shape": "value", "text": "⟦bloc.parametre_2⟧", "k": {}},
	"arg3": {"cat": "fonctions", "shape": "value", "text": "⟦bloc.parametre_3⟧", "k": {}},
	"arg4": {"cat": "fonctions", "shape": "value", "text": "⟦bloc.parametre_4⟧", "k": {}},
	"fn_result": {"cat": "fonctions", "shape": "value", "text": "⟦bloc.resultat⟧", "k": {}},
	# ---- mode Jeu de role
	"g_level": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.mon_niveau⟧", "k": {}},
	"g_hp": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.ma_vie⟧", "k": {}},
	"g_hp_pct": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.de_ma_vie⟧", "k": {}},
	"g_mp": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.mon_mana⟧", "k": {}},
	"g_mp_pct": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.de_mon_mana⟧", "k": {}},
	"g_xp_pct": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.d_xp_du_niveau⟧", "k": {}},
	"g_sp": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.mes_sp⟧", "k": {}},
	"g_points": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.points_a_repartir⟧", "k": {}},
	"g_gold": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.mon_or⟧", "k": {}},
	"g_x": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.ma_position_x⟧", "k": {}},
	"g_y": {"cat": "g_moi", "shape": "value", "text": "⟦bloc.ma_position_y⟧", "k": {}},
	"g_in_town": {"cat": "g_moi", "shape": "bool", "text": "⟦bloc.je_suis_en_ville⟧", "k": {}},
	"g_fighting": {"cat": "g_moi", "shape": "bool", "text": "⟦bloc.je_me_bats⟧", "k": {}},
	"g_dead": {"cat": "g_moi", "shape": "bool", "text": "⟦bloc.je_suis_k_o⟧", "k": {}},
	"g_target": {"cat": "g_combat", "shape": "value", "text": "⟦bloc.n_de_ma_cible⟧", "k": {}},
	"g_following": {"cat": "g_groupe", "shape": "bool", "text": "⟦bloc.je_suis_en_train_de_suivre⟧", "k": {}},
	"g_attacking": {"cat": "g_combat", "shape": "bool", "text": "⟦bloc.je_suis_en_train_d_attaquer⟧", "k": {}},
	"g_attacked": {"cat": "g_combat", "shape": "bool", "text": "⟦bloc.je_suis_attaque⟧", "k": {}},
	"g_has_target": {"cat": "g_combat", "shape": "bool", "text": "⟦bloc.j_ai_une_cible⟧", "k": {}},
	"g_target_is": {"cat": "g_combat", "shape": "bool", "text": "⟦bloc.ma_cible_est⟧", "k": {"cq": "ch"}},
	"g_cargo": {"cat": "g_metier", "shape": "value", "text": "⟦bloc.caisses_dans_mon_transport⟧", "k": {}},
	"g_cargo_free": {"cat": "g_metier", "shape": "value", "text": "⟦bloc.places_libres_dans_mon⟧", "k": {}},
	"g_cart_hp": {"cat": "g_metier", "shape": "value", "text": "⟦bloc.vie_de_mon_transport⟧", "k": {}},
	"g_cart_dist": {"cat": "g_metier", "shape": "value", "text": "⟦bloc.distance_de_mon_transport⟧", "k": {}},
	"g_job_lvl": {"cat": "g_metier", "shape": "value", "text": "⟦bloc.mon_niveau_de_metier⟧", "k": {}},
	"g_has_cart": {"cat": "g_metier", "shape": "bool", "text": "⟦bloc.mon_transport_est_dehors⟧", "k": {}},
	"g_riding": {"cat": "g_metier", "shape": "bool", "text": "⟦bloc.je_suis_sur_mon_transport⟧", "k": {}},
	"g_suited": {"cat": "g_metier", "shape": "bool", "text": "⟦bloc.je_porte_ma_tenue_de_metier⟧", "k": {}},
	"g_target_dead": {"cat": "g_combat", "shape": "bool", "text": "⟦bloc.ma_cible_est_k_o⟧", "k": {}},
	"g_near_mob": {"cat": "g_combat", "shape": "value", "text": "⟦bloc.n_du_monstre_le_plus_proche⟧", "k": {}},
	"g_dist": {"cat": "g_combat", "shape": "value", "text": "⟦bloc.distance_jusqu_au_n⟧", "k": {"a": "num"}},
	"g_hp_of": {"cat": "g_combat", "shape": "value", "text": "⟦bloc.vie_du_n⟧", "k": {"a": "num"}},
	"g_lvl_of": {"cat": "g_combat", "shape": "value", "text": "⟦bloc.niveau_du_n⟧", "k": {"a": "num"}},
	"g_hp_pct_of": {"cat": "g_combat", "shape": "value", "text": "⟦bloc.de_vie_du_n⟧", "k": {"a": "num"}},
	"g_count": {"cat": "g_sac", "shape": "value", "text": "⟦bloc.nombre_de_dans_mon_sac⟧", "k": {"ob": "ch"}},
	"g_count_tri": {"cat": "g_tri", "shape": "value", "text": "⟦bloc.nombre_dans_mon_sac_tri⟧", "k": {"fs": "ch", "qs": "ch", "nv": "ch"}},
	"g_has_tri": {"cat": "g_tri", "shape": "bool", "text": "⟦bloc.j_ai_dans_mon_sac_parmi⟧", "k": {"fs": "ch", "qs": "ch", "nv": "ch"}},
	"g_wear_tri": {"cat": "g_tri", "shape": "bool", "text": "⟦bloc.je_porte_un_objet_parmi⟧", "k": {"fs": "ch", "qs": "ch", "nv": "ch"}},
	"g_it_is": {"cat": "g_tri", "shape": "bool", "text": "⟦bloc.cet_objet_est_parmi⟧", "k": {"fs": "ch", "qs": "ch", "nv": "ch"}},
	"g_it_ob": {"cat": "g_tri", "shape": "bool", "text": "⟦bloc.cet_objet_est⟧", "k": {"ob": "ch"}},
	"g_it_better": {"cat": "g_tri", "shape": "bool", "text": "⟦bloc.cet_objet_est_mieux_que_le_mien⟧", "k": {}},
	"g_it_lvl": {"cat": "g_tri", "shape": "value", "text": "⟦bloc.niveau_de_cet_objet⟧", "k": {}},
	"g_it_plus": {"cat": "g_tri", "shape": "value", "text": "⟦bloc.plus_de_cet_objet⟧", "k": {}},
	"g_it_opt": {"cat": "g_tri", "shape": "value", "text": "⟦bloc.bonus_de_cet_objet⟧", "k": {"oi": "ch"}},
	"g_it_price": {"cat": "g_tri", "shape": "value", "text": "⟦bloc.prix_de_vente_de_cet_objet⟧", "k": {}},
	"g_it_name": {"cat": "g_tri", "shape": "value", "text": "⟦bloc.nom_de_cet_objet⟧", "k": {}},
	"g_run": {"cat": "g_bilan", "shape": "value", "text": "⟦bloc.bilan_de⟧", "k": {"bi": "ch"}},
	"g_run_h": {"cat": "g_bilan", "shape": "value", "text": "⟦bloc.bilan_par_heure⟧", "k": {"bi": "ch"}},
	"g_run_mob": {"cat": "g_bilan", "shape": "value", "text": "⟦bloc.bilan_monstres_battus⟧", "k": {"mo": "ch"}},
	"g_run_ob": {"cat": "g_bilan", "shape": "value", "text": "⟦bloc.bilan_objets_ramasses⟧", "k": {"ob": "ch"}},
	"g_free": {"cat": "g_sac", "shape": "value", "text": "⟦bloc.places_libres_dans_mon_sac⟧", "k": {}},
	"g_drops": {"cat": "g_sac", "shape": "value", "text": "⟦bloc.objets_au_sol_pres_de_moi⟧", "k": {}},
	"g_worn": {"cat": "g_sac", "shape": "bool", "text": "⟦bloc.mon_equipement_est_abime⟧", "k": {}},
	"g_pet_count": {"cat": "g_familier", "shape": "value", "text": "⟦bloc.nombre_de_dans_le_sac_du_familier⟧", "k": {"ob": "ch"}},
	"g_pet_free": {"cat": "g_familier", "shape": "value", "text": "⟦bloc.places_libres_du_familier⟧", "k": {}},
	"g_has_pet": {"cat": "g_familier", "shape": "bool", "text": "⟦bloc.mon_familier_est_la⟧", "k": {}},
	"g_pet_keeps": {"cat": "g_familier", "shape": "bool", "text": "⟦bloc.mon_familier_garde_le_butin⟧", "k": {}},
	"g_quest_ready": {"cat": "g_quetes", "shape": "bool", "text": "⟦bloc.une_quete_est_terminee⟧", "k": {}},
	"g_skill_ready": {"cat": "g_comp", "shape": "bool", "text": "⟦bloc.est_prete⟧", "k": {"sk": "ch"}},
	"g_group_count": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.nombre_de_membres_de_mon_groupe⟧", "k": {}},
	"g_group_name": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.nom_du_membre_de_mon_groupe⟧", "k": {"a": "num"}},
	"g_leader_name": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.nom_du_chef_du_groupe⟧", "k": {}},
	"g_my_name": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.mon_nom⟧", "k": {}},
	# reperer un coequipier : son n° va ensuite dans tous les blocs « le n° … »
	"g_member_id": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.n_du_membre_de_mon_groupe⟧", "k": {"a": "num"}},
	"g_leader_id": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.n_du_chef_du_groupe⟧", "k": {}},
	"g_player_id": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.n_du_joueur⟧", "k": {"a": "num"}},
	"g_job_id": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.n_du_metier_de_mon_groupe⟧", "k": {"jb": "ch"}},
	"g_cart_of": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.n_du_transport_du_n⟧", "k": {"a": "num"}},
	"g_attacker_of": {"cat": "g_groupe", "shape": "value", "text": "⟦bloc.n_de_celui_qui_attaque_le_n⟧", "k": {"a": "num"}},
	"g_attacked_id": {"cat": "g_groupe", "shape": "bool", "text": "⟦bloc.le_n_est_attaque⟧", "k": {"a": "num"}},
	"g_is_job": {"cat": "g_groupe", "shape": "bool", "text": "⟦bloc.le_n_est_metier⟧", "k": {"a": "num", "jb": "ch"}},
	"g_target_label": {"cat": "g_combat", "shape": "value", "text": "⟦bloc.nom_de_ma_cible⟧", "k": {}},
	"str_has": {"cat": "operateurs", "shape": "bool", "text": "⟦bloc.contient_2⟧", "k": {"a": "num", "b": "num"}},
	"str_len": {"cat": "operateurs", "shape": "value", "text": "⟦bloc.longueur_du_texte⟧", "k": {"a": "num"}},
	"str_letter": {"cat": "operateurs", "shape": "value", "text": "⟦bloc.lettre_de⟧", "k": {"a": "num", "b": "num"}},
	"g_knows": {"cat": "g_comp", "shape": "bool", "text": "⟦bloc.je_connais⟧", "k": {"sk": "ch"}},
	"g_mastery": {"cat": "g_comp", "shape": "value", "text": "⟦bloc.niveau_de_maitrise⟧", "k": {"ar": "ch"}},
	"g_bad_state": {"cat": "g_moi", "shape": "bool", "text": "⟦bloc.j_ai_un_mauvais_statut⟧", "k": {"ms": "ch"}},
	"g_has_buff": {"cat": "g_comp", "shape": "bool", "text": "⟦bloc.j_ai_l_effet⟧", "k": {"bf": "ch"}},
	"g_has_buff_id": {"cat": "g_comp", "shape": "bool", "text": "⟦bloc.le_n_a_l_effet⟧", "k": {"a": "num", "bf": "ch"}},
	"g_ally_low": {"cat": "g_comp", "shape": "value", "text": "⟦bloc.de_vie_de_l_allie_le_plus⟧", "k": {}},
	"g_allies": {"cat": "g_comp", "shape": "value", "text": "⟦bloc.nombre_d_allies_pres_de_moi⟧", "k": {}},
}
const REP_DEFAULTS := {"ch": "", "num": "", "bool": null, "w": "mur", "z": 0, "zd": 1, "v": "compteur", "l": "liste"}

## Listes de choix pour certains parametres : [valeur, texte affiche]
const BASE_CHOICES := {
	"d": [["hopital", "⟦bloc.a_l_hopital⟧"], ["ennemi", "⟦bloc.a_l_ennemi_le_plus_proche⟧"], ["centre", "⟦bloc.au_centre⟧"]],
}

## Toutes les listes de choix (celles du mode RTS viennent de res://rts/regles.json).
static var CHOICES: Dictionary = _make_choices()


## Ce que compte le bilan du programme (voir RpgWorld.noter).
const BILAN := ["xp", "or", "monstres", "objets", "sceaux", "niveaux", "sp", "depense", "ko", "minutes"]


static func _make_choices() -> Dictionary:
	var c := BASE_CHOICES.duplicate(true)
	for k in ["ut", "bt", "tc", "fm", "rs"]:
		c[k] = RtsData.choices(k)
	c["q"] = [["villageois_inactifs", Langue.m("bloc.mes_villageois_inactifs")], ["villageois", Langue.m("bloc.mes_villageois")],
		["militaires", Langue.m("bloc.mes_unites_militaires")], ["militaires_libres", Langue.m("bloc.mes_unites_militaires_2")],
		["unites", Langue.m("bloc.toutes_mes_unites")], ["batiments", Langue.m("bloc.tous_mes_batiments")], ["chantiers", Langue.m("bloc.mes_batiments_en_construction")],
		["ennemis", Langue.m("bloc.les_ennemis_visibles")],
		["batiments_ennemis", Langue.m("bloc.les_batiments_ennemis_connus")], ["ressources", Langue.m("bloc.les_ressources_connues")]]
	c["tk"] = [["inactif", Langue.m("bloc.rien_inactif")], ["deplace", Langue.m("bloc.se_deplacer")], ["recolte_bois", Langue.m("bloc.recolter_du_bois")],
		["recolte_nourriture", Langue.m("bloc.recolter_de_la_nourriture")], ["recolte_pierre", Langue.m("bloc.recolter_de_la_pierre")],
		["recolte_metal", Langue.m("bloc.recolter_du_metal")], ["depose", Langue.m("bloc.deposer")], ["construit", Langue.m("bloc.construire")], ["repare", Langue.m("bloc.reparer")],
		["attaque", Langue.m("bloc.attaquer")], ["patrouille", Langue.m("bloc.patrouiller")], ["suit", Langue.m("bloc.suivre")], ["protege", Langue.m("bloc.proteger")],
		["defend", Langue.m("bloc.defendre_une_zone")], ["explore", Langue.m("bloc.explorer")], ["retraite", Langue.m("bloc.battre_en_retraite")],
		["abri", Langue.m("bloc.aller_se_mettre_a_l_abri")], ["debarque", Langue.m("bloc.debarquer")]]
	c["q2"] = [["ennemis", Langue.m("bloc.ennemis_visibles")], ["unites", Langue.m("bloc.mes_unites")], ["ressources", Langue.m("bloc.ressources")],
		["batiments", Langue.m("bloc.mes_batiments")]]
	c["st"] = [["agressive", Langue.m("bloc.agressive")], ["defensive", Langue.m("bloc.defensive")], ["tenir", Langue.m("bloc.tenir_la_position")],
		["passive", Langue.m("bloc.passive")]]
	c["ac"] = [["aller", Langue.m("bloc.aller_a_x_y_2")], ["attaquer", Langue.m("bloc.attaquer_le_n_x")], ["attaquer_pos", Langue.m("bloc.attaquer_la_position_x_y_2")],
		["patrouiller", Langue.m("bloc.patrouiller_vers_x_y")], ["suivre", Langue.m("bloc.suivre_le_n_x")], ["proteger", Langue.m("bloc.proteger_le_n_x")],
		["recolter_bois", Langue.m("bloc.recolter_du_bois")], ["recolter_nourriture", Langue.m("bloc.recolter_de_la_nourriture")],
		["recolter_pierre", Langue.m("bloc.recolter_de_la_pierre")], ["recolter_metal", Langue.m("bloc.recolter_du_metal")],
		["construire", Langue.m("bloc.aider_a_construire_le_n_x")], ["reparer", Langue.m("bloc.reparer_le_n_x")], ["explorer", Langue.m("bloc.explorer")],
		["retraite", Langue.m("bloc.battre_en_retraite")], ["arreter", Langue.m("bloc.s_arreter")], ["monter", Langue.m("bloc.monter_dans_le_n_x")],
		["debarquer", Langue.m("bloc.debarquer_a_x_y_2")]]
	# mode Jeu de role
	var mo: Array = []
	for id in RpgData.section("monstres"):
		mo.append([id, str(RpgData.monster(id)["label"])])
	c["mo"] = mo
	var pn: Array = []
	for id in RpgData.section("pnj"):
		if RpgData.npc(id).get("cache", false):   # au repaire des voleurs : on ne le dit pas
			continue
		pn.append([id, "%s (%s)" % [RpgData.npc(id)["label"], RpgData.npc(id).get("role_nom", "")]])
	c["pn"] = pn
	var ob: Array = []
	var seen := {}
	for id in RpgData.section("objets"):
		var t := str(RpgData.item(id).get("type", ""))
		if RpgData.item(id).get("a_la_main", false):   # jamais lu par un programme
			seen[id] = true
			continue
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
	c["ca"] = [["str", Langue.m("bloc.str_force")], ["int", Langue.m("bloc.int_intelligence")]]
	var vi: Array = []
	for id in RpgData.section("villes"):
		vi.append([id, Langue.m("bloc.niveaux", [RpgData.town(id)["label"], RpgData.town(id).get("niveaux", "")])])
	c["vi"] = vi
	# competences rangees par maitrise (toutes les Feu ensemble...), puis par niveau de maitrise
	var sk: Array = []
	var trees: Array = RpgData.section("arbres").keys()
	var ids: Array = []
	for id in RpgData.section("competences"):   # les passives aussi : elles s'apprennent (voir choice_ok)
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
	c["bf"] = [["phys", Langue.m("bloc.force")], ["mag", Langue.m("bloc.sagesse")], ["def_phys", Langue.m("bloc.protection")], ["def_mag", Langue.m("bloc.protection_magique")],
		["vitesse", Langue.m("bloc.vitesse")], ["regen", Langue.m("bloc.regeneration")], ["impregnation", Langue.m("bloc.impregnation")],
		["gel", Langue.m("bloc.gele")], ["brulure", Langue.m("bloc.brulure")], ["choc", Langue.m("bloc.choc")], ["etourdi", Langue.m("bloc.etourdi")]]
	c["ms"] = [["tous", Langue.m("bloc.n_importe_quel_mauvais_statut")], ["brulure", Langue.m("bloc.brulure")], ["gel", Langue.m("bloc.gele")],
		["poison", Langue.m("bloc.empoisonne")], ["choc", Langue.m("bloc.choc")], ["etourdi", Langue.m("bloc.etourdi")], ["vitesse", Langue.m("bloc.ralenti")]]
	c["jg"] = [["vie", Langue.m("bloc.ma_vie")], ["mana", Langue.m("bloc.mon_mana")]]
	c["jb"] = [["marchand", Langue.m("bloc.metier_marchand")], ["chasseur", Langue.m("bloc.metier_chasseur")], ["voleur", Langue.m("bloc.metier_voleur")]]
	# familiers : lequel, ou il met le butin, quels objets passent d'un sac a l'autre
	var fa: Array = []
	for id in RpgData.section("familiers"):
		fa.append([id, str(RpgData.section("familiers")[id]["label"])])
	c["fa"] = fa
	c["ds"] = [["sien", Langue.m("bloc.dans_son_sac")], ["mien", Langue.m("bloc.dans_mon_sac")]]
	# trier les objets : quelle sorte (« arc », « pas_arc » : les armes sauf les arcs), puis quel sceau (voir RpgWorld.tri_ok)
	var tri: Array = [["equipement", Langue.m("bloc.les_equipements")], ["arme", Langue.m("bloc.les_armes")]]
	var sauf: Array = []
	for id in RpgData.section("armes"):
		var les := Langue.m("bloc.les_" + str(id))
		tri.append([id, les])
		sauf.append(["pas_" + str(id), Langue.m("bloc.les_armes_sauf", [les])])
	tri += sauf + [["armure", Langue.m("bloc.les_armures")]]
	sauf = []
	for id in RpgData.section("armures"):
		tri.append([id, Langue.m("bloc.les_armures_" + str(id))])
		sauf.append(["pas_" + str(id), Langue.m("bloc.les_armures_sauf_" + str(id))])
	tri += sauf
	for id in ["casque", "epaules", "torse", "gants", "pantalon", "bottes"]:
		tri.append(["s_" + id, Langue.m("bloc.les_" + id)])
	tri += [["bouclier", Langue.m("bloc.les_boucliers")], ["bijou", Langue.m("bloc.les_bijoux")]]
	for id in ["collier", "boucles", "anneau"]:
		tri.append(["s_" + id, Langue.m("bloc.les_" + id)])
	tri.append(["rare", Langue.m("bloc.les_objets_rares")])
	var alc: Array = [["tablettes", Langue.m("bloc.les_tablettes")], ["elements", Langue.m("bloc.les_elements")], ["elixirs", Langue.m("bloc.les_elixirs")],
		["poudre", Langue.m("bloc.la_poudre_de_chance")], ["alchimie", Langue.m("bloc.les_objets_d_alchimie")]]
	var pot: Array = [["pot_vie", Langue.m("bloc.les_potions_de_vie")], ["pot_mana", Langue.m("bloc.les_potions_de_mana")], ["pilules", Langue.m("bloc.les_pilules")]]
	c["fs"] = [["tout", Langue.m("bloc.tout")], ["butin", Langue.m("bloc.le_butin_a_revendre")]] + tri + alc + pot + [
		["soins", Langue.m("bloc.les_potions_et_les_pilules")]]
	# le niveau : les equipements vont de 10 en 10 (1, 11, 21...)
	var nivs: Array = []
	for id in RpgData.section("objets"):
		var o := RpgData.item(id)
		if str(o.get("type", "")) == "arme" and not nivs.has(int(o["niveau"])):
			nivs.append(int(o["niveau"]))
	nivs.sort()
	c["nv"] = [["tout", Langue.m("bloc.tout_niveau")], ["porte", Langue.m("bloc.que_je_peux_porter")]] \
		+ nivs.map(func(n: int) -> Array: return ["n%d" % n, Langue.m("bloc.niveau_n", [n])]) \
		+ nivs.slice(1, -1).map(func(n: int) -> Array: return ["max%d" % n, Langue.m("bloc.niveau_n_ou_moins", [n])]) \
		+ nivs.slice(1, -1).map(func(n: int) -> Array: return ["min%d" % n, Langue.m("bloc.niveau_n_ou_plus", [n])])
	var oi: Array = []
	for id in RpgData.section("options"):
		oi.append([id, str(RpgData.section("options")[id]["label"])])
	c["oi"] = oi
	c["bi"] = BILAN.map(func(k: String) -> Array: return [k, Langue.m("bloc.bilan_" + k)])
	c["qs"] = [["tout", Langue.m("bloc.seal_of_ou_pas")], ["avec", Langue.m("bloc.avec_seal_of")], ["sans", Langue.m("bloc.sans_seal_of")],
		["simple", Langue.m("bloc.ni_seal_of_ni_plus")], ["star", str(RpgData.rarity(1)["label"])],
		["moon", str(RpgData.rarity(2)["label"])], ["sun", str(RpgData.rarity(3)["label"])],
		["des_moon", Langue.m("bloc.seal_of_moon_ou_mieux")], ["sous_moon", Langue.m("bloc.en_dessous_de_seal_of_moon")],
		["sous_sun", Langue.m("bloc.en_dessous_de_seal_of_sun")]]
	# qui cibler : « bandit » = celui que le commerce fait apparaitre, « voleur » = un vrai joueur
	c["cq"] = [["monstre", Langue.m("bloc.le_monstre")], ["bandit", Langue.m("bloc.le_bandit_convoi")], ["voleur", Langue.m("bloc.le_voleur_joueur")],
		["marchand", Langue.m("bloc.le_marchand_joueur")], ["chasseur", Langue.m("bloc.le_chasseur_joueur")], ["pvp", Langue.m("bloc.le_joueur_ennemi_pvp")],
		["transport", Langue.m("bloc.le_transport_ennemi")], ["ennemi", Langue.m("bloc.l_ennemi_tous")]]
	c["fi"] = [["tout", Langue.m("bloc.tout_type")], ["or", Langue.m("bloc.l_or")], ["butin", Langue.m("bloc.le_butin_a_revendre")]] + tri + [
		["potions", Langue.m("bloc.les_potions")]] + pot + alc + [["marchandises", Langue.m("bloc.les_caisses_de_marchandises")]]
	return c


## Niveaux : categories visibles dans la palette.
## Auto : le robot trouve son chemin tout seul. Dev : on programme chaque pas.
const LEVELS := [["dev", "⟦bloc.niveau_dev⟧"], ["auto", "⟦bloc.niveau_auto⟧"]]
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
	"r_zones": ["rts"], "g_depl": ["rpg"], "g_combat": ["rpg"], "g_moi": ["rpg"], "g_sac": ["rpg"], "g_tri": ["rpg"], "g_bilan": ["rpg"], "g_familier": ["rpg"], "g_quetes": ["rpg"], "g_comp": ["rpg"], "g_groupe": ["rpg"], "g_metier": ["rpg"]}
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
	["mur", "⟦bloc.mur⟧"],
	["obstacle", "⟦bloc.obstacle⟧"],
	["trou", "⟦bloc.trou⟧"],
	["ennemi", "⟦bloc.ennemi⟧"],
	["hopital", "⟦bloc.hopital⟧"],
	["allie", "⟦bloc.allie⟧"],
]
## Zones : index pair = "juste" (contact), impair = a distance (sans limite).
## devant / derriere / a gauche / a droite : par rapport au robot (la ou il regarde).
## au-dessus / en dessous : le haut et le bas de l'ecran, quelle que soit sa direction.
const ZONE_OPTIONS := [
	"⟦bloc.juste_devant⟧", "⟦bloc.devant⟧",
	"⟦bloc.juste_derriere⟧", "⟦bloc.derriere⟧",
	"⟦bloc.juste_a_gauche⟧", "⟦bloc.a_gauche⟧",
	"⟦bloc.juste_a_droite⟧", "⟦bloc.a_droite⟧",
	"⟦bloc.juste_au_dessus⟧", "⟦bloc.au_dessus⟧",
	"⟦bloc.juste_en_dessous⟧", "⟦bloc.en_dessous⟧",
	"⟦bloc.visible⟧",
	"⟦bloc.sur_la_case⟧",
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
		["ev_hp_low", {}], ["ev_cart_hit", {}], ["ev_dead", {}], ["ev_button", {}],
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
		["join", {"a": "⟦bloc.ex_bonjour⟧ ", "b": "⟦bloc.ex_le_monde⟧"}],
		["str_has", {"a": "⟦bloc.ex_roi_gloubi⟧", "b": "⟦bloc.ex_gloubi⟧"}], ["str_len", {"a": "⟦bloc.ex_bonjour⟧"}], ["str_letter", {"a": "⟦bloc.ex_bonjour⟧", "b": "1"}],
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
		["item", {"a": "1"}], ["len", {}], ["has", {"a": "⟦bloc.ex_truc⟧"}],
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
		["g_target_name", {}], ["g_target_label", {}], ["g_untarget", {}], ["g_stop_attack", {}], ["g_revive", {}], ["g_attacking", {}], ["g_attacked", {}], ["g_has_target", {}], ["g_target_is", {"cq": "bandit"}], ["g_target_dead", {}], ["g_target", {}], ["g_near_mob", {}], ["g_dist", {}], ["g_hp_of", {}], ["g_hp_pct_of", {}], ["g_lvl_of", {}]],
	"g_moi": [["g_button_add", {}], ["g_button_del", {}], ["g_stat", {"ca": "str"}], ["g_stat", {"ca": "int"}], ["g_hp_pct", {}], ["g_hp", {}], ["g_mp_pct", {}], ["g_mp", {}],
		["g_level", {}], ["g_xp_pct", {}], ["g_sp", {}], ["g_points", {}], ["g_gold", {}], ["g_x", {}], ["g_y", {}],
		["g_in_town", {}], ["g_fighting", {}], ["g_dead", {}], ["g_bad_state", {}]],
	"g_sac": [["g_use", {}], ["g_use", {"ob": "potion_mana_1"}], ["g_pickup", {}], ["g_buy", {}], ["g_sell_loot", {}], ["g_break_loot", {}], ["g_throw", {}], ["g_repair", {}],
		["g_count", {"ob": "potion_vie_1"}], ["g_free", {}], ["g_drops", {}], ["g_worn", {}]],
	"g_tri": [["g_has_tri", {"fs": "arc", "qs": "sun", "nv": "n31"}], ["g_wear_tri", {"fs": "arc"}], ["g_count_tri", {"fs": "arme", "qs": "sans"}],
		["g_break_tri", {}], ["g_sell_tri", {}], ["g_each", {}], ["g_it_equip", {}], ["g_it_break", {}], ["g_it_sell", {}], ["g_it_pet", {}],
		["g_it_is", {"fs": "arme"}], ["g_it_ob", {"ob": "tablette_str"}], ["g_it_better", {}],
		["g_it_lvl", {}], ["g_it_plus", {}], ["g_it_opt", {}], ["g_it_price", {}], ["g_it_name", {}]],
	"g_bilan": [["g_run", {"bi": "xp"}], ["g_run", {"bi": "or"}], ["g_run", {"bi": "monstres"}], ["g_run_h", {"bi": "xp"}],
		["g_run_mob", {}], ["g_run_ob", {}], ["g_run_log", {}], ["g_run_zero", {}]],
	"g_familier": [["g_pet_garde", {}], ["g_pet_tri", {}], ["g_pet_tri_add", {}], ["g_pet_put_all", {}], ["g_pet_take_all", {}], ["g_pet_put", {}], ["g_pet_take", {}], ["g_pet_call", {}], ["g_pet_home", {}],
		["g_pet_free", {}], ["g_pet_count", {"ob": "potion_vie_1"}], ["g_has_pet", {}], ["g_pet_keeps", {}]],
	"g_quetes": [["g_quest_accept", {}], ["g_quest_done", {}], ["g_quest_ready", {}]],
	"g_comp": [["g_skill", {}], ["g_skill", {"sk": "boule_feu"}], ["g_skill_ready", {"sk": "coup_puissant"}], ["g_knows", {"sk": "coup_puissant"}],
		["g_learn", {}], ["g_mastery_up", {}], ["g_mastery", {"ar": "epee"}], ["g_bad_state", {}], ["g_has_buff", {"bf": "phys"}],
		["g_skill_ally", {}], ["g_buff_ally", {}], ["g_skill_id", {}], ["g_has_buff_id", {}], ["g_ally_low", {}], ["g_allies", {}], ["g_revive_ally", {}]],
	"g_groupe": [["g_follow", {}], ["g_follow_leader", {}], ["g_follow_id", {}], ["g_following", {}],
		["g_member_id", {"a": "1"}], ["g_leader_id", {}], ["g_player_id", {"a": "⟦bloc.ex_son_nom⟧"}], ["g_job_id", {}], ["g_is_job", {}],
		["g_dist", {}], ["g_attacked_id", {}], ["g_attacker_of", {}], ["g_cart_of", {}],
		["g_group_list", {}], ["g_group_count", {}], ["g_group_name", {"a": "1"}], ["g_leader_name", {}], ["g_my_name", {}]],
	"g_metier": [["g_suit_on", {}], ["g_suit_off", {}], ["g_cart_out", {}], ["g_cart_in", {}], ["g_ride", {}], ["g_unride", {}], ["g_goods_buy", {}], ["g_goods_sell", {}], ["g_attack_cart", {}], ["g_attack_job", {}],
		["g_cargo", {}], ["g_cargo_free", {}], ["g_cart_hp", {}], ["g_cart_dist", {}], ["g_job_lvl", {}], ["g_has_cart", {}], ["g_riding", {}], ["g_suited", {}]],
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
		if n[k] is String:   # les mots d'exemple, dans la langue du joueur ; ensuite c'est son texte
			n[k] = Langue.lire(n[k])
	return n


## Le nom affiché d'une variable ou d'une liste : celles qui existent toujours se traduisent (leur vrai nom ne change pas).
static func nom(n: String) -> String:
	return str({"compteur": "⟦bloc.nom_compteur⟧", "liste": "⟦bloc.nom_liste⟧"}.get(n, n))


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
			p[k] = pv if pv is Dictionary else Langue.lire(str(pv))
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
	var vals := {}
	var ks: Dictionary = REPORTERS[n["t"]]["k"]
	for k in ks:
		var v = n.get(k)
		var s := ""
		match ks[k]:
			"z", "zd": s = ZONE_OPTIONS[clampi(int(v), 0, ZONE_OPTIONS.size() - 1)]
			"ch": s = CHOICES[k][maxi(0, choice_index(k, str(v)))][1]
			"w": s = what_label(str(v))
			"v", "l": s = nom(str(v))
			"bool": s = ("<" + rep_text(v) + ">") if v != null else "< >"
			_: s = "(" + (rep_text(v) if is_rep(v) else str(v)) + ")"
		vals[k] = s
	return Langue.avec(REPORTERS[n["t"]]["text"], vals)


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
	var vals := {}
	var p: Dictionary = b.get("p", {})
	for k in p:
		var v = p[k]
		if k == "cond":
			vals[k] = "<" + rep_text(v) + ">"
		elif v is Dictionary:
			vals[k] = "(" + rep_text(v) + ")"
		elif CHOICES.has(k) and choice_index(k, str(v)) >= 0:
			vals[k] = CHOICES[k][choice_index(k, str(v))][1]
		else:
			vals[k] = "(" + (nom(str(v)) if k in ["v", "l"] else str(v)) + ")"
	return Langue.avec(DEFS[type]["text"], vals)


## Combien de ces 3 quetes sont passees : 0 au debut, 3 quand toutes les briques sont la.
static func palier(quetes: Dictionary) -> int:
	for i in range(BRIQUES.size() - 1, -1, -1):
		match str((quetes.get(BRIQUES[i][0], {}) as Dictionary).get("etat", "")):
			"finie": return i + 1
			"en_cours": return i
	return 0


static func brique_ok(type: String, n: int) -> bool:
	return n >= BRIQUES.size() or range(n + 1).any(func(i: int) -> bool: return (BRIQUES[i][1] as Array).has(type))


## Ce bloc (type + preset de la palette) a-t-il sa place dans ce mode ? ("" = tous)
## cat : categorie de la palette ou le bloc est range.
static func mode_ok(type: String, preset: Dictionary, mode: String, cat: String = "") -> bool:
	if mode == "":
		return true
	if mode == "rpg" and EV_CACHES.has(type):
		return false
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


const PAS_EQUIPEMENT := ["tablettes", "elements", "elixirs", "poudre", "alchimie", "pot_vie", "pot_mana", "pilules", "soins"]


## Ce choix a-t-il sa place dans le menu de ce bloc ? Une competence passive s'apprend, mais ne se lance pas.
static func choice_ok(type: String, key: String, value: String) -> bool:
	if type == "g_buff_ally" and key == "sk":   # les buffs qui se donnent
		return str(RpgData.skill(value).get("type", "")) == "buff" and float(RpgData.skill(value).get("portee", 0)) > 0.0
	if type == "g_skill_id" and key == "sk":   # les buffs et les soins qui vont sur un autre joueur
		return str(RpgData.skill(value).get("type", "")) in ["buff", "soin"] and float(RpgData.skill(value).get("portee", 0)) > 0.0
	if type == "g_break_tri" and key == "fs":   # ce qui se casse
		return not value in PAS_EQUIPEMENT
	if type == "g_wear_tri" and key == "fs":   # ce qui se porte
		return value != "butin" and not value in PAS_EQUIPEMENT
	if type == "g_run_h" and key == "bi":
		return value != "minutes"
	if type == "g_sell_tri" and key == "fs":   # « tout » vendrait aussi mes potions et mes sifflets
		return value != "tout"
	if type in ["g_pet_tri", "g_pet_tri_add"] and key == "fi":   # il ne touche pas aux caisses
		return value != "marchandises"
	return key != "sk" or type in ["g_learn", "g_knows"] or str(RpgData.skill(value).get("type", "")) != "passif"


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
				p[k] = _san_val(sv, 0) if sv is Dictionary else Langue.lire(str(sv)).substr(0, 60)
			elif CHOICES.has(k) or k == "v" or k == "l":
				p[k] = str(src_p.get(k, def["p"][k])).substr(0, 20)
				if CHOICES.has(k) and choice_index(k, p[k]) < 0:
					p[k] = str(def["p"][k])
			else:   # case de valeur (nombre, nom, ou bloc rond)
				var v = src_p.get(k, def["p"][k])
				p[k] = _san_val(Langue.lire(v) if v is String else v, 0)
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
