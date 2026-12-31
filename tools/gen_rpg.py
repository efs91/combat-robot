# Genere rpg/regles.json : toutes les valeurs d'equilibrage du mode Jeu de role.
#   python tools/gen_rpg.py
# Modifier ce fichier (pas le JSON) puis relancer.
# Les chiffres passes par eq("cle", valeur) se reglent aussi dans l'appli Rare-Earth-Road-Online-Balancing : elle garde ce qui a
# ete change dans tools/equilibrage.json {cle: valeur}. Une cle absente de ce fichier garde la valeur ecrite ici.
import json, os

APERCU = "EQUILIBRAGE" in globals()   # l'appli demande les regles d'un essai, sans rien ecrire
if APERCU:
    E = EQUILIBRAGE
else:
    _f = os.path.join(os.path.dirname(os.path.abspath(__file__)), "equilibrage.json")
    E = {}
    if os.path.exists(_f):
        with open(_f, encoding="utf8") as f:
            E = json.load(f)
DEFAUTS = {}


def eq(cle, valeur):
    DEFAUTS[cle] = valeur
    v = E.get(cle, valeur)
    return valeur if v == valeur else v


def regle(section, nom, cle, valeur):
    """Un chiffre que le jeu connait deja (valeur par defaut dans son code) : ecrit dans les regles seulement s'il a change."""
    v = eq(cle, valeur)
    if v != valeur:
        R[section][nom] = v


def tresor_prix(lvl):
    """Tresor d'un monstre unique : revendu (1/4 du prix) 10 000 or au niveau 12 (Roi Gloubi), puis de plus en plus."""
    return 4 * int(round(10000 * (lvl / 12) ** 1.3, -2))

R = {}

# ---------------------------------------------------------------- progression
R["progression"] = {
    "niveau_max": 100,
    "xp_base": eq("xp_base", 80), "xp_exp": eq("xp_exp", 2.55),           # xp pour passer de n a n+1 = base * n^exp
    # les tout premiers niveaux vont plus vite : cette part de l'xp ci-dessus au niveau 1, puis de plus en plus, et tout au niveau « xp_debut_niv »
    "xp_debut": eq("xp_debut", 0.2), "xp_debut_fin": eq("xp_debut_fin", 0.6), "xp_debut_niv": eq("xp_debut_niv", 10),
    "xp_mob_base": eq("xp_mob_base", 24), "xp_mob_exp": eq("xp_mob_exp", 1.5),    # xp d'un monstre de niveau m
    # les sp suivent les niveaux ("sp_niveau", calcule plus bas) : avec toutes les quetes et les combats, de quoi payer "sp_maitrises"
    # maitrises entieres ; a xp egale, une quete en donne "sp_quete" fois plus que la chasse
    "sp_maitrises": eq("sp_maitrises", 1.85), "sp_quete": eq("sp_quete", 2),
    # farm de sp, comme sur Silkroad : par niveau d'ecart entre le personnage et sa plus haute maitrise (au plus "sp_ecart_max"),
    # les monstres donnent moins d'xp et plus de sp
    "sp_ecart_max": eq("sp_ecart_max", 9), "sp_ecart_xp": eq("sp_ecart_xp", 0.1), "sp_ecart_sp": eq("sp_ecart_sp", 0.1),
    "points_par_niveau": eq("points_par_niveau", 3),
    "ecart_malus": eq("ecart_malus", 0.1), "ecart_libre": eq("ecart_libre", 3),    # -10 % par niveau au-dela de 3 niveaux d'ecart
    "mort_perte_xp": eq("mort_perte_xp", 0.02),
    "maitrise_totale": eq("maitrise_totale", 300),
    "sp_maitrise_base": eq("sp_maitrise_base", 40),                  # sp pour monter une maitrise du niveau n a n+1 = base * (n+1)
}
R["stats"] = {
    "vie_base": eq("vie_base", 60), "vie_niveau": eq("vie_niveau", 12), "vie_str": eq("vie_str", 10),
    "mana_base": 40, "mana_niveau": 8, "mana_int": 10,
    "str_depart": 10, "int_depart": 10,
    "critique": 0.01,                        # + le critique de l'arme
    # esquive = "esquive" x (parade du defenseur / taux d'attaque de l'attaquant) au carre, au plus "esquive_max"
    "esquive": 0.06, "esquive_max": 0.5,
    "taux_base": 10,                         # taux d'attaque et parade sans equipement : taux_base + niveau
    "mob_taux": [14, 0.95],                  # monstres : + l'arme qu'aurait un joueur de leur niveau (degre 1, par niveau)
    "resistance_max": 75, "crit_parade_max": 80,
    "regen_vie": 0.0,                        # la vie ne remonte pas toute seule (potions, soins)
    "regen_mana": 0.0,                       # le mana ne remonte qu'avec des potions (comme la vie)
    "delai_hors_combat": 5.0,
    "vitesse": 110.0,                        # pixels / seconde a pied
}
# un monstre plus fort que le joueur : xp x "fort_x" au-dela de "ecart_libre" niveaux, puis -"fort_malus" par niveau au-dela de
# "fort_seuil" (chaque membre d'un groupe a son propre ecart)
regle("progression", "fort_x", "fort_x", 1.5)
regle("progression", "fort_seuil", "fort_seuil", 10)
regle("progression", "fort_malus", "fort_malus", 0)
# degats : + par niveau de maitrise (arme, puis competence), + par rang de competence
regle("progression", "maitrise_arme", "maitrise_arme", 0.01)
regle("progression", "maitrise_competence", "maitrise_competence", 0.02)
regle("progression", "rang_puissance", "rang_puissance", 0.2)
regle("progression", "rang_effet", "rang_effet", 0.1)
regle("stats", "critique_x", "critique_x", 2)
# part arretee par la protection = protection / (protection + a + b x niveau de l'attaquant)
regle("stats", "defense_a", "defense_a", 40)
regle("stats", "defense_b", "defense_b", 8)
# degats d'un joueur sur un monstre plus fort : -"ecart_degats" par niveau au-dela de "ecart_degats_libre", au moins "ecart_degats_min"
regle("stats", "ecart_degats", "ecart_degats", 0)
regle("stats", "ecart_degats_libre", "ecart_degats_libre", 5)
regle("stats", "ecart_degats_min", "ecart_degats_min", 0.1)
# poison (une part de la vie par seconde) : x sur un monstre, x sur un unique
regle("stats", "poison_x", "poison_x", 1)
regle("stats", "poison_unique", "poison_unique", 1)
R["variantes"] = {
    "normal":   {"label": "",          "vie": 1.0, "degats": 1.0, "xp": 1.0, "butin": 1.0, "taille": 1.0},
    "champion": {"label": "Champion",  "vie": 2.5, "degats": 1.4, "xp": 3.0, "butin": 2.0, "taille": 1.5},
    "geant":    {"label": "Géant",     "vie": 8.0, "degats": 1.8, "xp": 8.0, "butin": 4.0, "taille": 2.0},
    "unique":   {"label": "Unique",    "vie": 30.0, "degats": 2.5, "xp": 40.0, "butin": 10.0, "taille": 1.9},
    "groupe":   {"label": "de groupe", "vie": 5.0, "degats": 2.0, "xp": 5.0, "butin": 3.0, "taille": 1.4},
}
for _v in ("champion", "geant", "unique"):
    for _k in ("vie", "degats", "xp", "butin"):
        R["variantes"][_v][_k] = eq("variante.%s.%s" % (_v, _k), R["variantes"][_v][_k])
R["variante_chance"] = {"champion": eq("champion_chance", 0.006), "geant": eq("geant_chance", 0.0015)}   # x "variantes_x" pour certaines especes
R["raretes"] = [
    # comme Silkroad : objet normal, puis les sceaux de l'Etoile, de la Lune et du Soleil (le plus rare)
    {"id": "commun",    "label": "Normal",              "couleur": "#e0e0e0", "bonus": 0.0},
    {"id": "petillant", "label": "Seal of Star",   "couleur": "#2196f3", "bonus": eq("sceau.star.bonus", 0.15)},
    {"id": "etoile",    "label": "Seal of Moon",    "couleur": "#ffeb3b", "bonus": eq("sceau.moon.bonus", 0.3)},
    {"id": "lunaire",   "label": "Seal of Sun",     "couleur": "#ff9800", "bonus": eq("sceau.sun.bonus", 0.5)},
    {"id": "solaire",   "label": "Seal of Sun ✦",   "couleur": "#ff6d00", "bonus": 0.8},
]
# options magiques (en bleu, comme Silkroad) : un objet peut porter toutes celles de sa categorie.
# valeur = min + (max - min) x qualite tiree (alchimie "qualites"), x le degre de l'objet pour STR, INT, vie et mana.
# "charges" : pas de valeur, un compteur (comme Lucky et Steady).
# "bouclier" est une categorie a part (les autres armures : "armure").
def opt(label, mini, maxi, pour, element, par_degre=False, desc="", **kw):
    d = {"label": label, "min": mini, "max": maxi, "par_degre": par_degre, "pour": pour, "element": element}
    if not par_degre and not kw.get("charges"):
        d["pct"] = True
    if desc:
        d["desc"] = desc
    d.update(kw)
    return d
R["options"] = {
    "str":          opt("Force", 0, 2, ["arme", "armure", "bouclier", "bijou"], "feu", True, min_fixe=1),
    "int":          opt("Intelligence", 0, 2, ["arme", "armure", "bouclier", "bijou"], "eau", True, min_fixe=1),
    "vie":          opt("Vie maximum", 5, 20, ["armure"], "pierre", True),
    "mana":         opt("Mana maximum", 5, 20, ["armure"], "eau", True),
    "taux_attaque": opt("Taux d'attaque", 5, 100, ["arme"], "vent", desc="Touche plus souvent."),
    # renforts et critique : un bonus en % en plus du tirage de l'objet, qui ne change jamais
    "renf_phys":    opt("Renfort physique", 3, eq("bleu.renfort", 15), ["arme", "armure", "bouclier"], "feu", desc="Ma Force compte plus sur cet objet."),
    "renf_mag":     opt("Renfort magique", 3, eq("bleu.renfort", 15), ["arme", "armure", "bouclier"], "eau", desc="Mon Intelligence compte plus sur cet objet."),
    "critique":     opt("Coup critique", 1, eq("bleu.critique", 4), ["arme", "bijou"], "vent", desc="Plus de coups critiques."),
    "parade":       opt("Parade", 5, 100, ["armure"], "vent", desc="Esquive plus souvent."),
    "crit_parade":  opt("Résistance aux coups critiques", 5, 60, ["bouclier"], "pierre", desc="Moins de coups critiques reçus."),
    "durabilite":   opt("Solidité", 10, 200, ["arme", "armure", "bouclier"], "pierre", desc="Solidité maximum en plus."),
    "chance":       opt("Chance", 1, 1, ["arme", "armure", "bouclier", "bijou"], "vent", charges=True,
                        desc="Une charge : +5 % de réussite sur un élixir."),
    "stable":       opt("Stabilité", 1, 1, ["arme", "armure", "bouclier"], "pierre", charges=True,
                        desc="Une charge : un élixir raté n'abîme pas la solidité maximum."),
    "res_feu":      opt("Résistance au feu", 5, 45, ["bijou"], "feu", desc="Moins de brûlures."),
    "res_glace":    opt("Résistance à la glace", 5, 45, ["bijou"], "eau", desc="Moins de gels, ralentissements plus faibles."),
    "res_foudre":   opt("Résistance à la foudre", 5, 45, ["bijou"], "vent", desc="Moins de chocs."),
    "res_poison":   opt("Résistance au poison", 5, 45, ["bijou"], "eau", desc="Poison plus faible."),
    "res_terre":    opt("Résistance à la terre", 5, 45, ["bijou"], "pierre", desc="Moins d'étourdissements."),
}
R["alchimie"] = {"reussite": [eq("reussite.%d" % (i + 1), v) for i, v in enumerate([1.0, 0.9, 0.8, 0.65, 0.5, 0.4, 0.3, 0.2, 0.15, 0.1])],
                 "recul_a_partir_de": eq("recul_a_partir_de", 4), "bonus_par_niveau": eq("bonus_par_niveau", 0.08),
                 "tablette_chance": eq("butin.tablette", 0.02), "tablette_chance_boss": eq("butin.tablette_unique", 0.6), "poudre_bonus": 0.15,
                 # tablettes (magic stones de Silkroad) : une chance sur deux, puis la qualite de l'option au hasard.
                 # [qualite en %, chance]. L'ancienne valeur est remplacee, meme si elle etait meilleure.
                 "tablette_reussite": eq("tablette_reussite", 0.5), "elements_par_tablette": eq("elements_par_tablette", 5), "qualite_belle": 61,
                 "qualites": [[0, 0.2], [22, 0.5], [42, 0.19], [61, 0.08], [81, 0.025], [100, 0.005]],
                 # charges (Lucky, Steady)
                 "charges_max": 6, "chance_bonus": 0.05,
                 # elixir rate a partir de +5 : une fois sur deux, la solidite maximum baisse (points de %)
                 "abime_a_partir_de": 5, "abime_chance": 0.5, "abime_perte": 10, "abime_max": 70}
R["elements"] = {"feu": "Élément de feu", "pierre": "Élément de pierre", "eau": "Élément d'eau", "vent": "Élément de vent"}
R["butin"] = {"duree_sol": 90.0, "priorite": 15.0, "or_par_niveau": eq("or_par_niveau", 3),
    # ESSAI (22/12/2026) : chances de butin ET de sceaux multipliees par ce nombre (pas l'or). 10 au debut, 3 depuis le 24/12/2026.
    "essai_x": eq("butin.x", 3),
    # equipement tombe : chance d'un sceau (Etoile, Lune, Soleil), x selon le monstre
    "sceau_chance": {"etoile": 1.0 / eq("sceau.star.sur", 60), "lune": 1.0 / eq("sceau.moon.sur", 300), "soleil": 1.0 / eq("sceau.sun.sur", 1200)},
    "sceau_x": {"normal": 1.0, "champion": 2.0, "groupe": 3.0, "geant": 4.0, "unique": 5.0},
    # equipement tombe deja ameliore : chance de +1, +2, +3, +4 (+1 de plus pour un geant ou un unique)
    "plus_chance": [eq("plus.%d" % (i + 1), v) for i, v in enumerate([0.2, 0.06, 0.02, 0.005])],
    # chance d'une option en plus (Normal : 1 ou 2, Etoile : 2 ou 3, Lune : 3 ou 4, Soleil : 4 ou 5)
    "option_en_plus": 0.5,
    # equipement donne par une quete : deja ameliore, 2 ou 3 options, et toutes ses stats de base entre +10 et +20 %
    "quete": {"plus": 2, "options": [2, 3], "stats": [10, 20]}}
# stats de base d'un equipement tombe : + entre "min" et "max" (%), selon le sceau. "sceau_tout" : toutes ses stats, pas la moitie.
_tirage = [[eq("sceau.%s.min" % s, a), eq("sceau.%s.max" % s, b)] for s, a, b in
           (("normal", -5, 40), ("star", 30, 100), ("moon", 50, 100), ("sun", 75, 100))]
if _tirage != [[-5, 40], [30, 100], [50, 100], [75, 100]]:
    R["butin"]["sceau_tirage"] = _tirage + [[max(90, _tirage[3][0]), max(100, _tirage[3][1])]]
regle("butin", "sceau_tout", "sceau.tout", False)
# les objets deja trouves reviennent dans ces limites quand leur joueur se connecte
regle("butin", "sceau_anciens", "sceau.anciens", False)
R["inventaire"] = {"places": 30, "stockage": 200, "pages": 3, "familier": 30}   # coffre : 3 pages de 200

# ---------------------------------------------------------------- armes et armures
# "taux" : precision de l'arme ; "critique" : en % ; "coup_magique" : le coup simple fait aussi les degats magiques
# (pour les autres armes, l'attaque magique ne sert qu'aux sorts et a l'impregnation)
ARMES = {
    "epee":      {"label": "Épée",          "portee": 48,  "cadence": 1.1, "degats": 1.0,  "magie": 0.4, "taux": 1.0, "critique": 5, "arbre": "epee"},
    "lame":      {"label": "Épée à deux mains", "portee": 52,  "cadence": 1.0, "degats": 1.1,  "magie": 0.4, "taux": 1.0, "critique": 6, "arbre": "epee", "deux_mains": True},
    "lance":     {"label": "Lance",         "portee": 70,  "cadence": 1.3, "degats": 1.25, "magie": 0.55, "taux": 1.0, "critique": 4, "arbre": "lance", "deux_mains": True},
    "hallebarde":{"label": "Hallebarde",    "portee": 75,  "cadence": 1.5, "degats": 1.45, "magie": 0.55, "taux": 0.9, "critique": 3, "arbre": "lance", "deux_mains": True},
    "arc":       {"label": "Arc",           "portee": 260, "cadence": 1.2, "degats": 0.9,  "magie": 0.3, "taux": 1.1, "critique": 7, "arbre": "archerie", "deux_mains": True},
    "dagues":    {"label": "Dagues",        "portee": 40,  "cadence": 0.6, "degats": 0.55, "magie": 0.25, "taux": 1.15, "critique": 10, "arbre": "dagues", "deux_mains": True},
    "baton":     {"label": "Bâton magique", "portee": 200, "cadence": 1.4, "degats": 0.3,  "magie": 1.2, "taux": 1.0, "critique": 4, "coup_magique": True, "arbre": "feu", "deux_mains": True},
    "sceptre":   {"label": "Sceptre",       "portee": 180, "cadence": 1.1, "degats": 0.3,  "magie": 0.9, "taux": 1.0, "critique": 4, "coup_magique": True, "arbre": "soins"},
}
for _a, _w in ARMES.items():
    for _k in ("degats", "magie", "cadence", "critique"):
        _w[_k] = eq("arme.%s.%s" % (_a, _k), _w[_k])
R["armes"] = ARMES
R["armures"] = {
    "lourde":        {"label": "Lourde",        "phys": 1.4, "mag": 0.6, "parade": 0.8, "vitesse": 0.92},
    "intermediaire": {"label": "Intermédiaire", "phys": 1.0, "mag": 1.0, "parade": 1.0, "vitesse": 0.97},
    "legere":        {"label": "Légère",        "phys": 0.6, "mag": 1.4, "parade": 1.2, "vitesse": 1.0},
}
R["emplacements"] = ["casque", "epaules", "torse", "gants", "pantalon", "bottes",
                     "arme", "secondaire", "collier", "boucles", "anneau1", "anneau2"]
R["emplacements_labels"] = {"casque": "Casque", "epaules": "Épaulières", "torse": "Torse", "gants": "Gants",
    "pantalon": "Pantalon", "bottes": "Bottes", "arme": "Arme", "secondaire": "Bouclier / main gauche",
    "collier": "Collier", "boucles": "Boucles d'oreilles", "anneau1": "Anneau", "anneau2": "Anneau"}

DEGRE_NOMS = ["en bois", "en cuivre", "en bronze", "en fer", "en acier", "en argent", "en cristal",
              "en mithril", "en dragonite", "en étoile"]
ARMURE_PIECES = {"casque": ("Bonnet", 0.12), "epaules": ("Épaulières", 0.1), "torse": ("Plastron", 0.3),
                 "gants": ("Gants", 0.1), "pantalon": ("Jambières", 0.22), "bottes": ("Bottes", 0.16)}
# « Bonnet lourd », « Gants légers », « Bottes lourdes » : l'adjectif s'accorde avec la pièce
ARMURE_ACCORDS = {"lourde": ("lourd", "lourds", "lourdes"), "intermediaire": ("intermédiaire", "intermédiaires", "intermédiaires"),
                  "legere": ("léger", "légers", "légères")}
def accord(slot, k):
    return ARMURE_ACCORDS[k][0 if slot in ("casque", "torse") else 1 if slot == "gants" else 2]
OBJ = {}
# attaque d'une arme de degre d = base x d^exp ; renfort = base x d^exp ; protection d'une armure complete = base x d^exp
AB, AE, AR = eq("arme_base", 8), eq("arme_exp", 1.35), eq("renfort_base", 16)
DB, DE = eq("armure_base", 30), eq("armure_exp", 1.3)
for d in range(1, 11):
    nv = (d - 1) * 10 + 1
    prix = int(40 * d ** 2.2)
    # comme Silkroad : attaque = arme + STR (ou INT) x renfort %, defense = armure + STR (ou INT) x renfort %
    taux = 14 + 9.5 * (d - 1)                # taux d'attaque d'une arme, parade d'une armure complete
    renf = 10 + 3 * d                        # renfort (%) d'une armure complete
    for a, w in ARMES.items():
        OBJ["%s_%d" % (a, d)] = {"label": "%s %s" % (w["label"], DEGRE_NOMS[d - 1]), "type": "arme", "arme": a,
            "degre": d, "niveau": nv, "degats": round(AB * d ** AE * w["degats"], 1),
            "magie": round(AB * d ** AE * w["magie"], 1),
            "renf_phys": round(AR * d ** AE * w["degats"], 1), "renf_mag": round(AR * d ** AE * w["magie"], 1),
            "taux_attaque": round(taux * w["taux"], 1), "critique": w["critique"], "prix": prix, "durabilite": 60 + 10 * d}
    for k, ak in R["armures"].items():
        for slot, (nom, part) in ARMURE_PIECES.items():
            OBJ["%s_%s_%d" % (slot, k, d)] = {"label": "%s %s %s" % (nom, accord(slot, k), DEGRE_NOMS[d - 1]),
                "type": "armure", "slot": slot, "armure": k, "degre": d, "niveau": nv,
                "def_phys": round(DB * d ** DE * part * ak["phys"], 1),
                "def_mag": round(DB * d ** DE * part * ak["mag"], 1),
                "renf_phys": round(renf * part * ak["phys"], 1), "renf_mag": round(renf * part * ak["mag"], 1),
                "parade": round(taux * part * ak["parade"], 1), "prix": int(prix * part * 1.5),
                "durabilite": 60 + 10 * d}
    OBJ["bouclier_%d" % d] = {"label": "Bouclier %s" % DEGRE_NOMS[d - 1], "type": "armure", "slot": "secondaire",
        "degre": d, "niveau": nv, "def_phys": round(9 * d ** 1.3, 1), "def_mag": round(4 * d ** 1.3, 1),
        "renf_phys": round(renf * 0.25, 1), "renf_mag": round(renf * 0.15, 1),
        "blocage": True, "taux_blocage": round(12 + 0.5 * d, 1), "prix": prix, "durabilite": 60 + 10 * d}
    # bijoux (comme Silkroad) : absorption = % des degats recus retires (collier > boucles > anneau)
    for slot, nom, f in [("collier", "Collier", 1.0), ("boucles", "Boucles d'oreilles", 0.75), ("anneau", "Anneau", 0.6)]:
        ab = (1.5 + 0.9 * (d - 1)) * f
        OBJ["%s_%d" % (slot, d)] = {"label": "%s %s" % (nom, DEGRE_NOMS[d - 1]), "type": "bijou",
            "slot": slot, "degre": d, "niveau": nv, "abs_phys": round(ab * 0.9, 1), "abs_mag": round(ab * 1.1, 1),
            "prix": int(prix * 0.6)}
    OBJ["elixir_arme_%d" % d] = {"label": "Élixir d'arme (degré %d)" % d, "type": "elixir", "pour": "arme", "degre": d, "prix": 60 * d, "pile": 50}
    OBJ["elixir_armure_%d" % d] = {"label": "Élixir d'armure (degré %d)" % d, "type": "elixir", "pour": "armure", "degre": d, "prix": 50 * d, "pile": 50}
    OBJ["elixir_bijou_%d" % d] = {"label": "Élixir de bijou (degré %d)" % d, "type": "elixir", "pour": "bijou", "degre": d, "prix": 50 * d, "pile": 50}

POTIONS = [("potion_vie", "Potion de vie", "vie"), ("potion_mana", "Potion de mana", "mana")]
for i, (soin, prix) in enumerate([(60, 6), (180, 25), (450, 80), (1100, 220), (2600, 600)], 1):
    for pid, lab, eff in POTIONS:
        OBJ["%s_%d" % (pid, i)] = {"label": "%s %s" % (lab, "I II III IV V".split()[i - 1]), "type": "potion",
            "effet": eff, "valeur": soin, "niveau": (i - 1) * 20, "prix": prix, "pile": 100, "recharge": 1.0}
# pilules universelles (comme Silkroad) : soignent les états anormaux jusqu'au niveau « force » ;
# un état plus fort (donné par un monstre ou un joueur de plus haut niveau) est seulement raccourci de moitié.
for i, prix in enumerate([8, 30, 90, 240, 650], 1):
    OBJ["pilule_%d" % i] = {"label": "Pilule universelle %s" % "I II III IV V".split()[i - 1], "type": "pilule", "force": i * 20,
        "niveau": (i - 1) * 20, "prix": prix, "pile": 100,
        "desc": "Retire d'un coup tous mes mauvais statuts : gel, ralenti, brûlure, choc, étourdissement et poison.\n"
                "Marche sur ceux donnés par un monstre de niveau %d ou moins. S'il est plus fort, ils durent deux fois moins longtemps." % (i * 20)}
OBJ["parchemin_retour"] = {"label": "Parchemin de retour", "type": "parchemin", "effet": "retour", "prix": 30, "pile": 20,
                           # secondes : sans avoir été attaqué pour pouvoir le lancer, puis avant le départ
                           "calme": 30, "duree": 10,
                           "desc": "Me ramène en ville 10 secondes après l'avoir lancé. Il faut ne pas avoir été attaqué depuis 30 secondes. L'utiliser encore l'annule, et je le garde."}
OBJ["sifflet_fouineur"] = {"label": "Sifflet du Fouineur", "type": "familier", "familier": "fouineur", "prix": 250, "pile": 1}
OBJ["sifflet_luciole"] = {"label": "Sifflet de la Luciole", "type": "familier", "familier": "luciole", "prix": 600, "pile": 1}
R["familiers"] = {
    "fouineur": {"label": "Fouineur", "couleur": "#ffb74d", "vitesse": 160, "portee": 280, "role": "ramasse le butin",
                 "desc": "Un petit animal qui ramasse le butin autour de moi."},
    "luciole": {"label": "Luciole", "couleur": "#fff176", "vitesse": 170, "portee": 0, "role": "soigne",
                "desc": "Une luciole qui me rend un peu de vie en combat.", "soin": 0.01},
}
# parchemin de repaire (voleurs) : part au bout de "duree" secondes, comme dans Silkroad
OBJ["parchemin_repaire"] = {"label": "Parchemin de repaire", "type": "parchemin", "effet": "repaire", "duree": 300, "prix": 40, "pile": 20,
                            "desc": "Pour les voleurs : m'emmène au repaire avec mon transport, 5 minutes après l'avoir lancé."}
OBJ["parchemin_resurrection"] = {"label": "Parchemin de résurrection", "type": "parchemin", "effet": "resurrection", "prix": 150, "pile": 10}
# parchemins qui refont le personnage (rpg_world.gd, _lire_a_la_main ; serveur : parchemins.rs) : jamais lus par un programme (« a_la_main »).
# Le parchemin offert à un personnage né dans la version 2D ne se vend pas, ne se donne pas et ne se jette pas (« lie »).
for _id, _lab, _eff, _prix, _img, _teinte, _desc in [
        ("apparence", "Parchemin de refonte", "apparence", 10000, "resurrection", "#ffd0f0",
         "Change le corps, le visage et la coiffure de mon personnage. Seulement dans la version 3D du jeu."),
        ("competence", "Parchemin de remise à zéro (compétence)", "competence", 100000, "retour", "#a9d6ff",
         "Remet au niveau 0 une compétence que je choisis, et me rend tous les SP que j'y avais mis."),
        ("force", "Parchemin de remise à zéro (STR)", "str", 100000, "retour", "#ffb3a6",
         "Remet ma STR à son niveau de départ, et me rend tous les points que j'y avais mis."),
        ("intelligence", "Parchemin de remise à zéro (INT)", "int", 100000, "retour", "#cdb8ff",
         "Remet mon INT à son niveau de départ, et me rend tous les points que j'y avais mis.")]:
    OBJ["parchemin_" + _id] = {"label": _lab, "type": "parchemin", "effet": _eff, "a_la_main": True, "prix": _prix, "pile": 10,
                               "image": "parchemin_" + _img, "teinte": _teinte, "desc": _desc}
OBJ["parchemin_apparence_offert"] = {"label": "Parchemin de refonte offert", "type": "parchemin", "effet": "apparence", "a_la_main": True, "lie": True,
                                     "pile": 1, "image": "parchemin_resurrection", "teinte": "#ffd0f0",
                                     "desc": "Change le corps, le visage et la coiffure de mon personnage, dans la version 3D du jeu. Offert : il ne se vend pas et ne se donne pas."}
PARCHEMINS = ["parchemin_retour", "parchemin_resurrection", "parchemin_apparence", "parchemin_competence", "parchemin_force", "parchemin_intelligence"]
# objets de butin a revendre
for oid, lab, prix in [("gelee", "Gelée de gloubi", 2), ("piquant", "Piquant de piquerat", 3), ("chapeau_champi", "Chapeau de champi", 4),
                       ("aile_bourdon", "Aile de bourdon", 5), ("croc_loupiot", "Croc de loupiot", 7), ("bave_crapouille", "Bave de crapouille", 8),
                       ("ecorce", "Écorce vivante", 10), ("couronne_gloubi", "Couronne du Roi Gloubi", 400)]:
    OBJ[oid] = {"label": lab, "type": "butin", "prix": prix, "pile": 200}
OBJ["couronne_gloubi"].update({"prix": tresor_prix(12), "pile": 20, "tresor": True})   # tresor du Roi Gloubi
# alchimie : elements (en cassant le butin et les equipements), poudre de chance, tablettes d'attribut
for el, lab in R["elements"].items():
    OBJ["elem_" + el] = {"label": lab, "type": "element", "element": el, "prix": 2, "pile": 5000}
OBJ["poudre_chance"] = {"label": "Poudre de chance", "type": "poudre", "prix": 80, "pile": 1000,
                        "desc": "Utilisée toute seule à l'alchimie . Élixir : +15 % de chances. Tablette : deux tirages, le meilleur est gardé."}
_SUR = {"arme": "une arme", "armure": "une armure", "bouclier": "un bouclier", "bijou": "un bijou"}
def _sur(pour):
    noms = [_SUR[p] for p in pour]
    return noms[0] if len(noms) == 1 else ", ".join(noms[:-1]) + " ou " + noms[-1]
for k, od in R["options"].items():
    OBJ["tablette_" + k] = {"label": "Tablette : " + od["label"].lower(), "type": "tablette", "option": k, "prix": 200, "pile": 50,
                           "desc": "Avec des éléments %s, ajoute « %s » sur %s.%s" % ("d'eau" if od["element"] == "eau" else "de " + od["element"],
                               od["label"].lower(), _sur(od["pour"]), " " + od["desc"] if "desc" in od else "")}
R["objets"] = OBJ

# ---------------------------------------------------------------- arbres de competences et competences
# type : attaque (degats x mult), zone (degats x mult autour de la cible), multi (n coups), soin, buff (moi),
#        debuff (cible), elan (bond vers la cible + coup), passif (bonus permanent)
R["arbres"] = {
    "epee":     {"label": "Épées",                "armes": ["epee", "lame"], "magie": False, "couleur": "#ef5350"},
    "lance":    {"label": "Lance et hallebarde",  "armes": ["lance", "hallebarde"], "magie": False, "couleur": "#ff7043"},
    "archerie": {"label": "Archerie",             "armes": ["arc"], "magie": False, "couleur": "#8d6e63"},
    "dagues":   {"label": "Dagues",               "armes": ["dagues"], "magie": False, "couleur": "#78909c"},
    "feu":      {"label": "Feu",                  "armes": [], "magie": True, "couleur": "#ff5722"},
    "glace":    {"label": "Glace",                "armes": [], "magie": True, "couleur": "#4fc3f7"},
    "foudre":   {"label": "Foudre",               "armes": [], "magie": True, "couleur": "#ffee58"},
    "terre":    {"label": "Terre",                "armes": [], "magie": True, "couleur": "#a1887f"},
    "soins":    {"label": "Soins",                "armes": [], "magie": True, "couleur": "#66bb6a"},
    "soutien":  {"label": "Soutien",              "armes": [], "magie": True, "couleur": "#ab47bc"},
}
def sk(label, arbre, typ, maitrise, sp, mana, recharge, portee=0, mult=1.0, desc="", **kw):
    d = {"label": label, "arbre": arbre, "type": typ, "maitrise": maitrise, "niveau": max(1, maitrise), "sp": sp,
         "mana": mana, "recharge": recharge, "portee": portee, "mult": mult, "desc": desc}
    d.update(kw)
    return d
R["competences"] = {
    "coup_puissant": sk("Coup puissant", "epee", "attaque", 1, 50, 8, 4, mult=1.8, desc="Un grand coup d'épée."),
    "tourbillon": sk("Tourbillon", "epee", "zone", 5, 200, 20, 10, mult=1.2, rayon=90, desc="Frappe tous les monstres autour."),
    "garde": sk("Garde de fer", "epee", "buff", 8, 300, 15, 30, duree=15, stat="def_phys", bonus=0.4, desc="+40 % de protection physique."),
    "perce": sk("Coup perçant", "lance", "attaque", 1, 50, 8, 4, mult=1.9, desc="La lance traverse la défense."),
    "balayage": sk("Balayage", "lance", "zone", 5, 200, 20, 10, mult=1.3, rayon=100, desc="Un grand cercle avec la lance."),
    "charge": sk("Charge", "lance", "elan", 8, 300, 15, 12, portee=260, mult=1.5, desc="Bondit sur la cible."),
    "fleche_double": sk("Flèche double", "archerie", "multi", 1, 50, 8, 5, mult=0.9, coups=2, desc="Deux flèches d'un coup."),
    "pluie_fleches": sk("Pluie de flèches", "archerie", "zone", 5, 200, 22, 12, portee=260, mult=1.0, rayon=110, desc="Des flèches tombent autour de la cible."),
    "oeil_aigle": sk("Œil d'aigle", "archerie", "passif", 8, 300, 0, 0, stat="critique", bonus=0.05, desc="+5 % de coups critiques (toujours actif)."),
    "pique": sk("Piqûre rapide", "dagues", "multi", 1, 50, 6, 4, mult=0.7, coups=3, desc="Trois coups très rapides."),
    "poison": sk("Lame empoisonnée", "dagues", "debuff", 5, 200, 12, 12, duree=8, stat="poison", bonus=0.06, desc="La cible perd 6 % de sa vie chaque seconde."),
    "ombre": sk("Pas de l'ombre", "dagues", "elan", 8, 300, 15, 10, portee=240, mult=1.4, desc="Apparaît derrière la cible."),
    "boule_feu": sk("Boule de feu", "feu", "attaque", 1, 50, 10, 3, portee=220, mult=1.9, magique=True, desc="Une boule de feu brûlante."),
    "brasier": sk("Brasier", "feu", "zone", 5, 200, 25, 10, portee=200, mult=1.4, rayon=90, magique=True, desc="Le sol prend feu autour de la cible."),
    "meteore": sk("Météore", "feu", "attaque", 10, 400, 40, 20, portee=240, mult=4.0, magique=True, desc="Un énorme rocher en feu."),
    "eclat_glace": sk("Éclat de glace", "glace", "attaque", 1, 50, 10, 3, portee=220, mult=1.6, magique=True, ralenti=0.5, desc="Ralentit la cible."),
    "blizzard": sk("Blizzard", "glace", "zone", 5, 200, 25, 12, portee=200, mult=1.2, rayon=100, magique=True, ralenti=0.6, desc="Gèle tout autour de la cible."),
    "armure_givre": sk("Armure de givre", "glace", "buff", 8, 300, 20, 30, duree=20, stat="def_mag", bonus=0.5, desc="+50 % de protection magique."),
    "eclair": sk("Éclair", "foudre", "attaque", 1, 50, 10, 2.5, portee=230, mult=1.7, magique=True, desc="Rapide comme l'éclair."),
    "chaine": sk("Chaîne d'éclairs", "foudre", "multi", 5, 200, 22, 8, portee=230, mult=1.0, coups=3, magique=True, desc="L'éclair rebondit 3 fois."),
    "orage": sk("Orage", "foudre", "zone", 10, 400, 40, 18, portee=230, mult=2.2, rayon=120, magique=True, desc="Un orage sur toute la zone."),
    "rocher": sk("Lancer de rocher", "terre", "attaque", 1, 50, 10, 3.5, portee=200, mult=2.0, magique=True, desc="Un rocher bien lourd."),
    "seisme": sk("Séisme", "terre", "zone", 5, 200, 28, 12, portee=0, mult=1.3, rayon=130, magique=True, desc="La terre tremble autour de moi."),
    "peau_pierre": sk("Peau de pierre", "terre", "buff", 8, 300, 20, 40, duree=20, stat="def_phys", bonus=0.6, desc="+60 % de protection physique."),
    "soin": sk("Soin", "soins", "soin", 1, 50, 12, 4, portee=220, valeur=60, desc="Rend de la vie (à moi ou à un allié)."),
    "soin_zone": sk("Pluie de soin", "soins", "soin", 5, 200, 30, 12, portee=0, valeur=80, rayon=200, desc="Soigne tous les Gloupons autour."),
    "regeneration": sk("Régénération", "soins", "buff", 8, 300, 20, 30, portee=220, duree=20, stat="regen", bonus=0.02, desc="Rend 2 % de vie chaque seconde."),
    "force": sk("Force du Gloupon", "soutien", "buff", 1, 50, 12, 30, portee=220, duree=30, stat="phys", bonus=0.25, desc="+25 % de dégâts physiques."),
    "sagesse": sk("Sagesse", "soutien", "buff", 5, 200, 15, 30, portee=220, duree=30, stat="mag", bonus=0.25, desc="+25 % de dégâts magiques."),
    "vitesse": sk("Vent rapide", "soutien", "buff", 8, 300, 15, 30, portee=220, duree=30, stat="vitesse", bonus=0.2, bonus_rangs=[0.2, 0.26, 0.35, 0.44, 0.53], desc="+20 % de vitesse au rang 1, +53 % au rang 5."),
}

# états anormaux (comme Silkroad) : un sort élémentaire, ou un coup d'arme sous imprégnation, peut les donner.
#   glace  : toujours ralenti (un monstre marche et attaque moins vite ; "ralenti_joueur" : la marche d'un joueur) ;
#            parfois gelé (ne bouge plus, n'attaque plus)
#   feu    : brûlure, des dégâts chaque seconde (une part du coup qui l'a donnée)
#   foudre : choc, l'esquive et la défense baissent
#   terre  : étourdi, court (comme gelé)
# "impregnation" : les chances sont multipliées par ce nombre pour un coup d'arme imprégné.
# "immunises" : variantes de monstres qui ne peuvent pas être gelées ni étourdies.
# "resistance" : après un gel ou un étourdissement, on ne peut plus l'être pendant ce temps (pas de blocage sans fin).
R["etats"] = {
    "glace":  {"etat": "gel", "label": "Gelé", "chance": 0.15, "duree": 1.5, "ralenti": 0.5, "ralenti_joueur": 0.3, "ralenti_duree": 3.0},
    "feu":    {"etat": "brulure", "label": "Brûlure", "chance": 0.3, "duree": 4.0, "part": 0.15},
    "foudre": {"etat": "choc", "label": "Choc", "chance": 0.3, "duree": 5.0, "esquive": -0.5, "defense": -0.2},
    "terre":  {"etat": "etourdi", "label": "Étourdi", "chance": 0.12, "duree": 1.0},
    "impregnation": 0.5,
    "immunises": ["unique"],
    "resistance": 3.0,
    # monstres qui donnent des états (élément de leur région) : multiplicateur de chance selon le monstre ;
    # un monstre normal qui ne fait pas de magie n'en donne pas.
    "monstres": {"magique": 0.5, "champion": 0.6, "groupe": 0.6, "geant": 1.0, "unique": 1.0},
}

# imprégnations (comme Silkroad) : le premier sort de chaque magie élémentaire. Pendant « duree » s,
# chaque coup d'arme (attaque normale ou compétence d'arme) ajoute des dégâts magiques de l'élément :
# bonus x (magie + intelligence x 0,8 + niveau x 3), x maîtrise de la magie (+2 %/niveau) x rang (+20 %/rang).
_IMP = {}
for _el, _lab, _fx, _txt in [("feu", "Imprégnation de feu", "brasier", "de feu"),
                             ("glace", "Imprégnation de glace", "armure_givre", "de glace"),
                             ("foudre", "Imprégnation de foudre", "eclair", "de foudre"),
                             ("terre", "Imprégnation de terre", "peau_pierre", "de terre")]:
    _IMP["impregnation_" + _el] = sk(_lab, _el, "buff", 1, 50, 8, 20, duree=20, stat="impregnation", bonus=0.3, fx=_fx,
        desc="Pendant 20 s, chaque coup de mon arme fait en plus des dégâts magiques %s (même sans sort). "
             "Plus forte avec ma magie, la maîtrise %s et le rang. Une seule imprégnation à la fois." % (_txt, _txt))
R["competences"] = {**_IMP, **R["competences"]}

# competences avancees (maitrises 20, 40, 60, 80). "fx" : animation reutilisee tant que
# assets/rpg/effets/<id>.png n'existe pas (voir docs/RPG_CONCEPTION.md).
R["competences"].update({
    # epee
    "double_taille": sk("Double taille", "epee", "multi", 20, 500, 22, 5, mult=1.4, coups=2, fx="coup_puissant", desc="Deux grands coups d'épée."),
    "lame_tournoyante": sk("Lame tournoyante", "epee", "zone", 40, 900, 40, 12, mult=1.9, rayon=110, fx="tourbillon", desc="Un tourbillon encore plus large."),
    "cri_guerre": sk("Cri de guerre", "epee", "buff", 60, 1400, 35, 40, duree=20, stat="phys", bonus=0.35, fx="garde", desc="+35 % de dégâts physiques."),
    "coup_titan": sk("Coup du titan", "epee", "attaque", 80, 2200, 70, 15, mult=5.0, fx="coup_puissant", desc="Le coup d'épée le plus puissant."),
    # lance
    "triple_estoc": sk("Triple estoc", "lance", "multi", 20, 500, 22, 5, mult=0.95, coups=3, fx="perce", desc="Trois coups de lance très rapides."),
    "ouragan_lance": sk("Ouragan de lance", "lance", "zone", 40, 900, 40, 12, mult=2.0, rayon=120, fx="balayage", desc="La lance balaie tout autour."),
    "bond_dragon": sk("Bond du dragon", "lance", "elan", 60, 1400, 45, 12, portee=300, mult=2.8, fx="charge", desc="Un bond énorme sur la cible."),
    "lance_celeste": sk("Lance céleste", "lance", "attaque", 80, 2200, 70, 15, mult=5.2, fx="perce", desc="La lance transperce comme la foudre."),
    # archerie
    "fleche_percante": sk("Flèche perçante", "archerie", "attaque", 20, 500, 20, 4, portee=280, mult=2.5, fx="fleche_double", desc="Une flèche qui traverse l'armure."),
    "rafale": sk("Tir en rafale", "archerie", "multi", 40, 900, 35, 8, portee=260, mult=0.85, coups=4, fx="fleche_double", desc="Quatre flèches d'affilée."),
    "pas_chasseur": sk("Pas du chasseur", "archerie", "passif", 60, 1400, 0, 0, stat="esquive", bonus=0.05, fx="oeil_aigle", desc="+5 % d'esquive (toujours actif)."),
    "deluge_fleches": sk("Déluge de flèches", "archerie", "zone", 80, 2200, 70, 16, portee=280, mult=2.5, rayon=140, fx="pluie_fleches", desc="Le ciel se couvre de flèches."),
    # dagues
    "coup_sournois": sk("Coup sournois", "dagues", "attaque", 20, 500, 18, 4, mult=2.6, fx="pique", desc="Un coup rapide dans le dos."),
    "venin": sk("Venin", "dagues", "debuff", 40, 900, 30, 14, duree=10, stat="poison", bonus=0.09, fx="poison", desc="La cible perd 9 % de sa vie chaque seconde."),
    "danse_lames": sk("Danse des lames", "dagues", "multi", 60, 1400, 40, 10, mult=0.85, coups=5, fx="pique", desc="Cinq coups de dagues tourbillonnants."),
    "assassin_ombre": sk("Assassin de l'ombre", "dagues", "elan", 80, 2200, 60, 14, portee=280, mult=4.2, fx="ombre", desc="Surgit de l'ombre pour un coup terrible."),
    # feu
    "flammeches": sk("Flammèches", "feu", "multi", 20, 500, 24, 5, portee=220, mult=1.1, coups=3, magique=True, fx="boule_feu", desc="Trois petites flammes sur les monstres proches."),
    "mur_feu": sk("Mur de feu", "feu", "zone", 40, 900, 45, 12, portee=220, mult=2.3, rayon=110, magique=True, fx="brasier", desc="Un mur de flammes autour de la cible."),
    "coeur_ardent": sk("Cœur ardent", "feu", "buff", 60, 1400, 35, 40, duree=20, stat="mag", bonus=0.35, fx="brasier", desc="+35 % de dégâts magiques."),
    "pluie_meteores": sk("Pluie de météores", "feu", "zone", 80, 2200, 80, 20, portee=240, mult=3.3, rayon=140, magique=True, fx="meteore", desc="Des météores tombent sur toute la zone."),
    # glace
    "lance_glace": sk("Lance de glace", "glace", "attaque", 20, 500, 22, 4, portee=230, mult=2.5, magique=True, ralenti=0.6, fx="eclat_glace", desc="Transperce et ralentit beaucoup."),
    "froid_mordant": sk("Froid mordant", "glace", "debuff", 40, 900, 30, 15, portee=220, duree=10, stat="phys", bonus=-0.3, magique=True, fx="eclat_glace", desc="La cible fait 30 % de dégâts en moins."),
    "tempete_neige": sk("Tempête de neige", "glace", "zone", 60, 1400, 50, 14, portee=220, mult=2.5, rayon=130, magique=True, ralenti=0.7, fx="blizzard", desc="Une tempête qui gèle tout."),
    "zero_absolu": sk("Zéro absolu", "glace", "attaque", 80, 2200, 70, 15, portee=240, mult=5.0, magique=True, ralenti=0.8, fx="eclat_glace", desc="Le froid le plus terrible."),
    # foudre
    "etincelles": sk("Étincelles", "foudre", "multi", 20, 500, 20, 4, portee=230, mult=1.2, coups=2, magique=True, fx="eclair", desc="Deux petits éclairs."),
    "foudre_boule": sk("Foudre en boule", "foudre", "attaque", 40, 900, 35, 6, portee=240, mult=3.1, magique=True, fx="eclair", desc="Une boule d'électricité."),
    "super_chaine": sk("Super chaîne", "foudre", "multi", 60, 1400, 50, 10, portee=240, mult=1.2, coups=5, magique=True, fx="chaine", desc="L'éclair rebondit 5 fois."),
    "colere_ciel": sk("Colère du ciel", "foudre", "zone", 80, 2200, 80, 20, portee=240, mult=3.5, rayon=150, magique=True, fx="orage", desc="Le ciel entier s'abat sur les monstres."),
    # terre
    "pluie_cailloux": sk("Pluie de cailloux", "terre", "zone", 20, 500, 28, 8, portee=200, mult=1.7, rayon=100, magique=True, fx="seisme", desc="Des cailloux tombent autour de la cible."),
    "pic_pierre": sk("Pic de pierre", "terre", "attaque", 40, 900, 35, 6, portee=210, mult=3.1, magique=True, fx="rocher", desc="Un pic jaillit du sol."),
    "sables_mouvants": sk("Sables mouvants", "terre", "debuff", 60, 1400, 35, 15, portee=210, duree=10, stat="vitesse", bonus=-0.5, magique=True, fx="seisme", desc="La cible avance deux fois moins vite."),
    "tremblement_geant": sk("Tremblement géant", "terre", "zone", 80, 2200, 80, 20, portee=0, mult=3.1, rayon=170, magique=True, fx="seisme", desc="Toute la terre tremble autour de moi."),
    # soins
    "grand_soin": sk("Grand soin", "soins", "soin", 20, 500, 25, 5, portee=230, valeur=150, fx="soin", desc="Rend beaucoup de vie."),
    "bouclier_lumiere": sk("Bouclier de lumière", "soins", "buff", 40, 900, 30, 40, portee=220, duree=20, stat="def_mag", bonus=0.4, fx="regeneration", desc="+40 % de protection magique."),
    "vague_soin": sk("Vague de soin", "soins", "soin", 60, 1400, 50, 14, portee=0, valeur=170, rayon=250, fx="soin_zone", desc="Soigne tous les Gloupons autour."),
    "miracle": sk("Miracle", "soins", "soin", 80, 2200, 80, 30, portee=240, valeur=450, fx="soin", desc="Un soin énorme."),
    # soutien
    "peau_dure": sk("Peau dure", "soutien", "buff", 20, 500, 18, 40, portee=220, duree=30, stat="def_phys", bonus=0.3, fx="force", desc="+30 % de protection physique."),
    "esprit_vif": sk("Esprit vif", "soutien", "buff", 40, 900, 25, 40, portee=220, duree=30, stat="critique", bonus=1.0, fx="sagesse", desc="Deux fois plus de coups critiques."),
    "ailes_vent": sk("Ailes du vent", "soutien", "buff", 60, 1400, 30, 40, portee=220, duree=30, stat="vitesse", bonus=0.59, bonus_rangs=[0.59, 0.67, 0.73, 0.77], fx="vitesse", desc="+59 % de vitesse au rang 1, +77 % au rang 4."),
    "benediction": sk("Bénédiction", "soutien", "buff", 80, 2200, 40, 60, portee=220, duree=30, stat="esquive", bonus=2.0, fx="force", desc="Trois fois plus d'esquive."),
})
# rangs (comme Silkroad) : un rang de plus tous les 10 niveaux de maitrise, 10 rangs au plus
R["progression"]["palier_rang"] = 10
for _sid, _d in R["competences"].items():
    for _k in ("mult", "recharge", "mana"):
        _d[_k] = eq("comp.%s.%s" % (_sid, _k), _d[_k])
    _d["rangs"] = max(1, min(10, (100 - _d["maitrise"]) // 10 + 1))
    if "bonus_rangs" in _d:   # vitesse : les chiffres de Grass Walk (Flow puis Speed) dans Silkroad, au meme niveau de maitrise
        _d["rangs"] = len(_d["bonus_rangs"])
    # animation propre dès que sa planche existe (sinon celle de "fx")
    if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "rpg", "effets", _sid + ".png")):
        _d.pop("fx", None)

# ---------------------------------------------------------------- monstres (region 1 pour commencer)
MV0, MV, MVE = eq("mob_vie_base", 40), eq("mob_vie", 28), eq("mob_vie_exp", 1.25)
MD0, MD, MDE = eq("mob_degats_base", 4), eq("mob_degats", 3.2), eq("mob_degats_exp", 1.15)
MDEF, MCAD, MREAP = eq("mob_defense", 1.4), eq("mob_cadence", 1.6), eq("mob_reapparition", 20.0)
def mob(label, niveau, comp, couleur, forme, vie_mult=1.0, deg_mult=1.0, portee=40, vitesse=70, detection=0,
        butin=None, magie=False, desc=""):
    return {"label": label, "niveau": niveau, "comportement": comp, "couleur": couleur, "forme": forme,
            "vie": round((MV0 + MV * niveau ** MVE) * vie_mult), "degats": round((MD0 + MD * niveau ** MDE) * deg_mult, 1),
            "magie": magie, "defense": round(1 + niveau * MDEF, 1), "portee": portee, "vitesse": vitesse,
            "detection": detection, "cadence": MCAD, "butin": butin or [], "reapparition": MREAP, "desc": desc}

R["monstres"] = {
    "gloubi": mob("Gloubi", 1, "passif", "#81c784", "goutte", 0.8, 0.7, vitesse=55,
                  butin=[["gelee", 0.6], ["potion_vie_1", 0.05]], desc="Une petite goutte de gelée qui sautille."),
    "piquerat": mob("Piquerat", 2, "agressif", "#a1887f", "boule_piquante", detection=140,
                    butin=[["piquant", 0.5], ["potion_vie_1", 0.04], ["epee_1", 0.04]], desc="Un rat roulé en boule plein de piquants."),
    "champignard": mob("Champignard", 3, "passif", "#e57373", "champignon", 1.2, 0.9, vitesse=50,
                       butin=[["chapeau_champi", 0.5], ["potion_mana_1", 0.05], ["baton_1", 0.04]], desc="Un champignon grincheux."),
    "bourdonnet": mob("Bourdonnet", 4, "agressif", "#ffd54f", "insecte", 0.9, 1.1, vitesse=95, detection=170,
                      butin=[["aile_bourdon", 0.45], ["potion_vie_1", 0.05], ["arc_1", 0.04]], desc="Un bourdon très pressé."),
    "loupiot": mob("Loupiot", 6, "collectif", "#90a4ae", "loup", 1.1, 1.1, vitesse=100, detection=180,
                   butin=[["croc_loupiot", 0.45], ["potion_vie_2", 0.025], ["torse_intermediaire_1", 0.03]], desc="Il chasse toujours en meute."),
    "crapouille": mob("Crapouille", 8, "defensif", "#4db6ac", "crapaud", 1.4, 1.0, portee=150, vitesse=60, magie=True,
                      butin=[["bave_crapouille", 0.45], ["potion_mana_2", 0.025], ["sceptre_1", 0.03]], desc="Il crache des bulles magiques."),
    "souchebou": mob("Souchebou", 10, "defensif", "#8d6e63", "souche", 2.0, 1.2, vitesse=40,
                     butin=[["ecorce", 0.5], ["bouclier_1", 0.04], ["lance_1", 0.03]], desc="Une vieille souche qui n'aime pas qu'on la dérange."),
    "roi_gloubi": dict(mob("Roi Gloubi", 12, "agressif", "#66bb6a", "goutte", 1.0, 1.0, vitesse=60, detection=200,
                           butin=[["couronne_gloubi", 1.0], ["potion_vie_2", 0.8], ["lame_2", 0.3], ["torse_lourde_2", 0.3]],
                           desc="Le plus gros des gloubis. Il apparaît rarement."), unique=True, reapparition=600.0),
}

# ---------------------------------------------------------------- monde : region 1 (ville 1)
R["monde"] = {
    "tuile": 32, "secteur": 32, "largeur": 192, "hauteur": 192, "graine": 7,
    "ville_depart": "ville_1",
}
R["villes"] = {
    "ville_1": {"label": "Gloupville", "x": 96, "y": 96, "rayon": 11, "niveaux": "1 à 20", "biome": "plaine"},
}
R["pnj"] = {
    "marchand_potions": {"label": "Mamie Fiole", "role": "Marchande de potions", "ville": "ville_1", "dx": -5, "dy": -3,
        "vend": ["potion_vie_1", "potion_mana_1", "potion_vie_2", "potion_mana_2", "pilule_1"] + PARCHEMINS
                + ["sifflet_fouineur", "sifflet_luciole"]},
    "marchand_armes": {"label": "Bob l'Enclume", "role": "Marchand d'armes", "ville": "ville_1", "dx": 5, "dy": -3,
        "vend": ["%s_%d" % (a, d) for d in (1, 2) for a in ARMES] + ["bouclier_1", "bouclier_2"]},
    "marchand_armures": {"label": "Couturine", "role": "Marchande d'armures", "ville": "ville_1", "dx": 5, "dy": 3,
        "vend": [k for k in OBJ if OBJ[k]["type"] == "armure" and OBJ[k].get("degre", 0) in (1, 2) and not k.startswith("bouclier")]},
    "marchand_bijoux": {"label": "Perlette", "role": "Marchande de bijoux", "ville": "ville_1", "dx": -5, "dy": 3,
        "vend": ["%s_%d" % (b, d) for d in (1, 2) for b in ["collier", "boucles", "anneau"]]
                + ["elixir_arme_1", "elixir_armure_1", "elixir_bijou_1"]},
    "forgeron": {"label": "Marteau", "role": "Forgeron (réparations)", "ville": "ville_1", "dx": 0, "dy": -6, "repare": True},
    "stockage": {"label": "Coffrin", "role": "Gardien du coffre", "ville": "ville_1", "dx": 0, "dy": 6, "stockage": True},
    "entraineur": {"label": "Maître Hop", "role": "Maître d'armes (compétences)", "ville": "ville_1", "dx": 2, "dy": 0,
        "entraineur": True, "quetes": True, "prix_reset": 100},
    "maitre_quetes": {"label": "Sage Plouf", "role": "Maître des quêtes", "ville": "ville_1", "dx": -2, "dy": 0, "quetes": True},
    "alchimiste": {"label": "Chaudronnet", "role": "Alchimiste", "ville": "ville_1", "dx": -3, "dy": -6, "alchimie": True},
}
# zones d'apparition : centre en tuiles, rayon en tuiles, nombre de monstres
R["zones"] = [
    {"monstre": "gloubi", "x": 96, "y": 120, "rayon": 9, "nombre": 10},
    {"monstre": "gloubi", "x": 120, "y": 96, "rayon": 8, "nombre": 8},
    {"monstre": "piquerat", "x": 70, "y": 100, "rayon": 9, "nombre": 9},
    {"monstre": "champignard", "x": 96, "y": 66, "rayon": 10, "nombre": 9},
    {"monstre": "bourdonnet", "x": 135, "y": 125, "rayon": 10, "nombre": 9},
    {"monstre": "loupiot", "x": 55, "y": 140, "rayon": 11, "nombre": 10},
    {"monstre": "crapouille", "x": 145, "y": 60, "rayon": 11, "nombre": 9},
    {"monstre": "souchebou", "x": 45, "y": 50, "rayon": 12, "nombre": 9},
    {"monstre": "roi_gloubi", "x": 150, "y": 160, "rayon": 3, "nombre": 1},
]

# nombre a eliminer / a rapporter selon le niveau de la quete (niveau 1 : petit ; ensuite de plus en plus)
def kill_n(lv):
    for lim, n in [(1, 10), (4, 20), (8, 30), (14, 40), (20, 50), (28, 70), (36, 100), (45, 120), (55, 200), (63, 300), (80, 500), (90, 700)]:
        if lv <= lim:
            return n
    return 1000


def item_n(lv):
    for lim, n in [(1, 6), (4, 10), (8, 15), (14, 20), (20, 25), (28, 35), (36, 50), (45, 60), (55, 90), (63, 120), (80, 200), (90, 250)]:
        if lv <= lim:
            return n
    return 300


def more(r, n, base):
    """Recompense un peu plus grosse quand on en demande plus (racine du rapport)."""
    k = (n / base) ** 0.5
    return {key: (int(v * k) if key in ("xp", "sp", "or") else v) for key, v in r.items()}


# ---------------------------------------------------------------- quetes (debut)
R["quetes"] = {
    "q_bienvenue": {"label": "Bienvenue à Gloupville", "type": "principale", "pnj": "maitre_quetes", "niveau": 1,
        "texte": "Va parler à Mamie Fiole, la marchande de potions.", "objectif": {"k": "parler", "pnj": "marchand_potions"},
        "recompense": {"xp": 60, "or": 50, "objets": [["potion_vie_1", 5]]}},
    "q_gloubis": {"label": "Trop de gloubis !", "type": "secondaire", "pnj": "maitre_quetes", "niveau": 1, "apres": "q_bienvenue",
        "texte": "Élimine 8 gloubis au sud de la ville.", "objectif": {"k": "tuer", "monstre": "gloubi", "n": 8},
        "recompense": {"xp": 200, "sp": 60, "or": 80}},
    "q_premier_programme": {"label": "Mon premier programme", "type": "programmation", "pnj": "maitre_quetes", "niveau": 2,
        "apres": "q_bienvenue", "texte": "Écris un programme qui attaque tout seul 5 monstres (sans cliquer).",
        "objectif": {"k": "tuer_programme", "n": 5}, "recompense": {"xp": 300, "sp": 100, "or": 100}},
    "q_piquants": {"label": "Des piquants pour Bob", "type": "secondaire", "pnj": "maitre_quetes", "niveau": 2, "apres": "q_gloubis",
        "texte": "Rapporte %d piquants de piquerat." % item_n(2), "objectif": {"k": "objet", "objet": "piquant", "n": item_n(2)},
        "recompense": more({"xp": 350, "sp": 80, "or": 120, "objets": [["bottes_intermediaire_1", 1]]}, item_n(2), 5)},   # pas l'épée : on l'a déjà en arrivant
    "q_potion_auto": {"label": "La potion magique", "type": "programmation", "pnj": "maitre_quetes", "niveau": 3,
        "apres": "q_premier_programme", "texte": "Programme ton Gloupon pour boire une potion tout seul quand sa vie descend sous 40 %.",
        "objectif": {"k": "potion_programme", "n": 1}, "recompense": {"xp": 400, "sp": 120, "or": 150}},
    "q_competence": {"label": "Ma première compétence", "type": "principale", "pnj": "entraineur", "niveau": 2,
        "apres": "q_gloubis", "texte": "Monte une maîtrise (fenêtre Compétences, touche K) et apprends une compétence.",
        "objectif": {"k": "apprendre", "n": 1}, "recompense": {"xp": 250, "sp": 60, "or": 60, "objets": [["potion_mana_1", 10]]}},
    "q_combo": {"label": "Le combo programmé", "type": "programmation", "pnj": "maitre_quetes", "niveau": 4,
        "apres": "q_potion_auto", "texte": "Programme ton Gloupon pour utiliser une compétence tout seul 10 fois.",
        "objectif": {"k": "competence_programme", "n": 10}, "recompense": {"xp": 500, "sp": 150, "or": 150}},
    "q_alchimie": {"label": "L'apprenti alchimiste", "type": "secondaire", "pnj": "maitre_quetes", "niveau": 3,
        "apres": "q_gloubis", "texte": "Améliore un équipement avec un élixir (clic droit sur l'élixir, puis sur l'objet).",
        "objectif": {"k": "alchimie", "n": 1}, "recompense": {"xp": 300, "or": 100, "objets": [["elixir_arme_1", 3]]}},
}

# ================================================================ regions 2 a 4, villes 2 a 5 (phase 7)
R["monde"].update({"largeur": 576, "hauteur": 384, "repere_y": 192})   # les coordonnees des blocs restent celles de la region 1
R["regions"] = [
    {"id": "plaine", "label": "Plaine des Gloupons", "x0": 0, "y0": 0, "x1": 192, "y1": 192, "biome": "plaine", "niveaux": "1 à 12"},
    {"id": "marais", "label": "Marais Moussu", "x0": 192, "y0": 0, "x1": 384, "y1": 192, "biome": "marais", "niveaux": "12 à 25"},
    {"id": "desert", "label": "Désert Sablonnet", "x0": 0, "y0": 192, "x1": 192, "y1": 384, "biome": "desert", "niveaux": "25 à 40"},
    {"id": "neige", "label": "Monts Givrés", "x0": 192, "y0": 192, "x1": 384, "y1": 384, "biome": "neige", "niveaux": "40 à 60"},
    {"id": "forges", "label": "Forges de Cendre", "x0": 384, "y0": 192, "x1": 576, "y1": 384, "biome": "forges", "niveaux": "64 à 90"},
    {"id": "citadelle", "label": "Citadelle des Étoiles", "x0": 384, "y0": 0, "x1": 576, "y1": 192, "biome": "citadelle", "niveaux": "90 à 100"},
]
R["villes"].update({
    "ville_2": {"label": "Bourg-Moussu", "x": 288, "y": 96, "rayon": 10, "niveaux": "12 à 25", "biome": "marais"},
    "ville_3": {"label": "Sablonnet", "x": 96, "y": 288, "rayon": 10, "niveaux": "25 à 40", "biome": "desert"},
    "ville_4": {"label": "Givreport", "x": 288, "y": 288, "rayon": 10, "niveaux": "40 à 60", "biome": "neige"},
    "ville_5": {"label": "Crossbourg", "x": 192, "y": 192, "rayon": 8, "niveaux": "tous", "biome": "plaine"},
    "ville_6": {"label": "Braisefort", "x": 480, "y": 288, "rayon": 10, "niveaux": "64 à 90", "biome": "forges", "route": "ville_4"},
    "ville_7": {"label": "Astréa", "x": 480, "y": 100, "rayon": 10, "niveaux": "90 à 100", "biome": "citadelle", "route": "ville_6"},
})
R["villes"]["ville_1"]["niveaux"] = "1 à 12"
# teleporteurs (un par ville) : prix du voyage = 20 x ecart de numero de ville
for i, (tid, lab) in enumerate([("ville_1", "Hop-Hop"), ("ville_2", "Zip"), ("ville_3", "Zap"), ("ville_4", "Pouf"), ("ville_5", "Tournicoti"), ("ville_6", "Étincelle"), ("ville_7", "Comète")], 1):
    R["pnj"]["teleporteur_%d" % i] = {"label": lab, "role": "Téléporteur", "ville": tid, "dx": 3 if i != 5 else 4, "dy": -7 if i == 1 else -5,
                                      "teleport": True}
R["voyage"] = {"prix_base": 30, "prix_niveau": 4}

def town_npcs(n, tid, deg, names):
    pre = "v%d_" % n
    lo, hi = deg
    R["pnj"][pre + "potions"] = {"label": names[0], "role": "Marchande de potions", "ville": tid, "dx": -5, "dy": -3,
        "vend": ["potion_vie_%d" % p for p in range(1, 6) if p <= n] + ["potion_mana_%d" % p for p in range(1, 6) if p <= n]
                + ["pilule_%d" % p for p in range(1, 6) if p <= n] + PARCHEMINS}
    R["pnj"][pre + "armes"] = {"label": names[1], "role": "Marchand d'armes", "ville": tid, "dx": 5, "dy": -3,
        "vend": ["%s_%d" % (a, d) for d in range(lo, hi + 1) for a in ARMES] + ["bouclier_%d" % d for d in range(lo, hi + 1)]}
    R["pnj"][pre + "armures"] = {"label": names[2], "role": "Marchande d'armures", "ville": tid, "dx": 5, "dy": 3,
        "vend": [k for k in OBJ if OBJ[k]["type"] == "armure" and OBJ[k].get("degre", 0) in range(lo, hi + 1) and not k.startswith("bouclier")]}
    R["pnj"][pre + "bijoux"] = {"label": names[3], "role": "Marchande de bijoux", "ville": tid, "dx": -5, "dy": 3,
        "vend": ["%s_%d" % (b, d) for d in range(lo, hi + 1) for b in ["collier", "boucles", "anneau"]]
                + ["elixir_%s_%d" % (t, d) for d in range(lo, hi + 1) for t in ["arme", "armure", "bijou"]]}
    R["pnj"][pre + "forgeron"] = {"label": names[4], "role": "Forgeron (réparations)", "ville": tid, "dx": 0, "dy": -5, "repare": True}
    R["pnj"][pre + "coffre"] = {"label": names[5], "role": "Gardien du coffre", "ville": tid, "dx": 0, "dy": 5, "stockage": True}
    R["pnj"][pre + "quetes"] = {"label": names[6], "role": "Maître des quêtes", "ville": tid, "dx": -2, "dy": 0, "quetes": True}
    R["pnj"][pre + "alchimiste"] = {"label": names[7], "role": "Alchimiste", "ville": tid, "dx": -3, "dy": -5, "alchimie": True}

town_npcs(2, "ville_2", (2, 4), ["Tante Grenouille", "Roseau", "Mousseline", "Nénuphar", "Clapotis", "Vasière", "Vieux Héron", "Bulle-Verte"])
town_npcs(3, "ville_3", (4, 6), ["Oasis", "Sabre-Doux", "Dune", "Mirage", "Brasero", "Caravelle", "Sage Scarabée", "Alambic"])
town_npcs(4, "ville_4", (6, 9), ["Flocon", "Glaçon", "Fourrure", "Givrine", "Enclume-Froide", "Igloo", "Grand Yéti", "Cristalline"])
town_npcs(5, "ville_5", (1, 10), ["Pétillette", "Lame-Vive", "Tisseuse", "Breloque", "Martelot", "Malle", "Maître Borne", "Mixtou"])
town_npcs(6, "ville_6", (7, 9), ["Sève", "Cuivrin", "Braise", "Opaline", "Rivet", "Lingot", "Maître Roux", "Pépite"])
town_npcs(7, "ville_7", (9, 10), ["Aurore", "Orion", "Lune", "Véga", "Sol", "Éclipse", "Polaris", "Nova"])

# Réutiliser les portraits existants tant que les nouveaux PNJ n'ont pas leur propre sprite.
for npc_id, npc in R["pnj"].items():
    if npc["ville"] in ("ville_6", "ville_7"):
        npc["sprite"] = "teleporteur_4" if npc.get("teleport") else "v4_" + npc_id.split("_", 1)[1]

# monstres des nouvelles regions : (id, nom, niveau, comportement, couleur, forme, vie, degats, extra, trophee)
NOUVEAUX = {
    "marais": [
        ("grenouillard", "Grenouillard", 12, "passif", "#7cb342", "crapaud", 1.0, 0.9, {}, "Patte de grenouillard"),
        ("moustiquet", "Moustiquet", 13, "agressif", "#bcaaa4", "insecte", 0.7, 1.2, {"vitesse": 110, "detection": 180}, "Dard de moustiquet"),
        ("vasard", "Vasard", 15, "defensif", "#6d4c41", "goutte", 1.6, 1.0, {}, "Boue magique"),
        ("serpenteau", "Serpenteau", 17, "agressif", "#9ccc65", "serpent", 1.0, 1.2, {"vitesse": 90, "detection": 160}, "Écaille verte"),
        ("champimoisi", "Champimoisi", 19, "collectif", "#8e7cc3", "champignon", 1.1, 1.0, {"magie": True, "portee": 140}, "Spore violette"),
        ("loup_brume", "Loup des brumes", 21, "collectif", "#b0bec5", "loup", 1.2, 1.2, {"vitesse": 105, "detection": 190}, "Fourrure brumeuse"),
        ("feu_follet", "Feu follet", 23, "agressif", "#80deea", "fantome", 0.8, 1.4, {"magie": True, "portee": 160, "vitesse": 90}, "Lueur bleue"),
        ("vieille_souche", "Vieille souche", 25, "defensif", "#5d4037", "souche", 2.4, 1.2, {"vitesse": 35}, "Racine ancienne"),
    ],
    "desert": [
        ("scorpinou", "Scorpinou", 26, "agressif", "#ffb74d", "scorpion", 1.0, 1.1, {"detection": 170}, "Pince de scorpinou"),
        ("cactouille", "Cactouille", 28, "defensif", "#66bb6a", "cactus", 1.6, 1.0, {"vitesse": 30}, "Épine de cactus"),
        ("vautouri", "Vautouri", 30, "agressif", "#a1887f", "oiseau", 0.9, 1.2, {"vitesse": 120, "detection": 200}, "Plume du désert"),
        ("serpent_sable", "Serpent des sables", 32, "agressif", "#e6c15a", "serpent", 1.1, 1.3, {"vitesse": 95}, "Écaille dorée"),
        ("momiot", "Momiot", 34, "collectif", "#efebe9", "fantome", 1.3, 1.1, {"vitesse": 60}, "Bandelette"),
        ("golem_sable", "Golem de sable", 36, "defensif", "#d7b56d", "golem", 2.2, 1.3, {"vitesse": 45}, "Cœur de sable"),
        ("djinnou", "Djinnou", 38, "agressif", "#7e57c2", "fantome", 1.0, 1.5, {"magie": True, "portee": 180, "vitesse": 85}, "Fumée magique"),
        ("scarabouille", "Scarabouille", 40, "collectif", "#26a69a", "scorpion", 1.2, 1.2, {"vitesse": 80}, "Carapace brillante"),
    ],
    "neige": [
        ("pingouinet", "Pingouinet", 41, "passif", "#455a64", "oiseau", 1.0, 1.0, {"vitesse": 60}, "Plume de pingouin"),
        ("bonhomme_neige", "Bonhomme de neige", 43, "defensif", "#fafafa", "golem", 1.8, 1.1, {"vitesse": 40}, "Carotte gelée"),
        ("loup_givre", "Loup de givre", 45, "collectif", "#e1f5fe", "loup", 1.2, 1.3, {"vitesse": 110, "detection": 200}, "Croc de glace"),
        ("cristallin", "Cristallin", 48, "agressif", "#4fc3f7", "cristal", 1.0, 1.4, {"magie": True, "portee": 170}, "Éclat de cristal"),
        ("yetiot", "Yétiot", 51, "defensif", "#eceff1", "golem", 2.4, 1.5, {"vitesse": 55}, "Poil de yéti"),
        ("chouette_neige", "Chouette des neiges", 54, "agressif", "#f5f5f5", "oiseau", 1.0, 1.4, {"vitesse": 125, "detection": 220}, "Plume givrée"),
        ("spectre_givre", "Spectre de givre", 57, "agressif", "#b3e5fc", "fantome", 1.1, 1.6, {"magie": True, "portee": 180, "vitesse": 90}, "Souffle glacé"),
        ("golem_glace", "Golem de glace", 60, "defensif", "#81d4fa", "golem", 2.8, 1.5, {"vitesse": 40}, "Cœur de glace"),
    ],
    "forges": [
        ("pandamine", "Pandamine", 64, "collectif", "#ef965b", "loup", 1.1, 1.0, {"vitesse": 90}, "Lampe de mineur"),
        ("scaraforet", "Scara-Foret", 70, "agressif", "#25c6c0", "scorpion", 1.2, 1.1, {"vitesse": 105, "detection": 165}, "Éclat de mithril"),
        ("axobraise", "Axobraise", 75, "agressif", "#ff9348", "crapaud", 0.9, 1.3, {"portee": 160, "magie": True, "detection": 190}, "Étincelle vive"),
        ("basalto", "Basalto", 80, "defensif", "#ec9944", "golem", 2.4, 1.3, {"vitesse": 42}, "Bloc de basalte"),
        ("dracobraise", "Dracobraise", 84, "agressif", "#f25c38", "loup", 1.2, 1.4, {"portee": 170, "magie": True, "detection": 200}, "Écaille de dragonite"),
        ("sentinelle_forge", "Tatou de forge", 88, "collectif", "#bc7754", "boule_piquante", 1.6, 1.1, {"vitesse": 85, "detection": 145}, "Plaque de cuivre"),
    ],
    "citadelle": [
        ("mantastre", "Mantastre", 90, "passif", "#55ceff", "fantome", 1.0, 1.1, {"vitesse": 100}, "Poussière de comète"),
        ("lunapin", "Lunapin", 92, "agressif", "#bc9bff", "crapaud", 1.1, 1.2, {"vitesse": 115, "detection": 170}, "Pompon lunaire"),
        ("archivou", "Archivou", 95, "collectif", "#9875ec", "oiseau", 1.0, 1.3, {"portee": 175, "magie": True, "detection": 180}, "Page étoilée"),
        ("sentinelle_astrale", "Sentinelle astrale", 98, "defensif", "#59cdff", "fantome", 1.8, 1.3, {"vitesse": 80}, "Prisme céleste"),
    ],
}
UNIQUES = {
    "marais": ("reine_grenouille", "Reine Grenouille", 26, "#558b2f", "crapaud", (330, 150)),
    "desert": ("pharaon_scarabee", "Pharaon Scarabée", 42, "#ffca28", "scorpion", (40, 340)),
    "neige": ("roi_yeti", "Roi Yéti", 62, "#ffffff", "golem", (350, 350)),
    "forges": ("maitre_forges", "Maître des Forges", 90, "#ffa33d", "golem", (535, 216)),
    "citadelle": ("coeur_celeste", "Cœur céleste", 100, "#dac4ff", "loup", (528, 32)),
    "archives": ("sphinx_archives", "Sphinx des Archives", 94, "#ffd367", "loup", (432, 32)),
}
DUNGEONS = [
    {"label": "Archives scellées", "boss": UNIQUES["archives"][0], "garde": "lunapin"},
    {"label": "Cœur de la Citadelle", "boss": UNIQUES["citadelle"][0], "garde": "sentinelle_astrale"},
]
ZONES_POS = {
    "marais": [(250, 60), (320, 50), (230, 130), (350, 110), (260, 165), (330, 170), (220, 30), (365, 30)],
    "desert": [(60, 240), (140, 240), (30, 300), (150, 320), (60, 350), (120, 360), (165, 270), (20, 220)],
    "neige": [(240, 240), (330, 230), (230, 320), (350, 280), (260, 360), (320, 330), (370, 240), (220, 370)],
    "forges": [(414, 315), (420, 254), (459, 218), (536, 264), (531, 329), (465, 355)],
    "citadelle": [(440, 158), (528, 145), (415, 96), (544, 82)],
}
def add_unique(spec):
    uid, lab, lvl, col, forme, (x, y) = spec
    deg = min(10, lvl // 10 + 1)
    OBJ[uid + "_tresor"] = {"label": "Trésor %s " % ("de la" if lab.startswith("Reine") else "du") + lab, "type": "butin", "prix": tresor_prix(lvl), "pile": 20, "tresor": True}
    R["monstres"][uid] = dict(mob(lab, lvl, "agressif", col, forme, 1.0, 1.0, vitesse=60, detection=220,
        butin=[[uid + "_tresor", 1.0], ["potion_vie_%d" % min(5, lvl // 12 + 1), 0.8], ["lame_%d" % deg, 0.3], ["torse_lourde_%d" % deg, 0.3],
               ["elixir_arme_%d" % deg, 0.5]], desc="Un monstre unique : il faut être nombreux !"), unique=True, reapparition=900.0)
    R["zones"].append({"monstre": uid, "x": x, "y": y, "rayon": 3, "nombre": 1})

for reg, mobs in NOUVEAUX.items():
    for i, (mid, lab, lvl, comp, col, forme, vm, dm, extra, trophee) in enumerate(mobs):
        deg = min(10, lvl // 10 + 1)
        tid = mid + "_trophee"
        OBJ[tid] = {"label": trophee, "type": "butin", "prix": int(4 + lvl * 1.5), "pile": 200}
        pv = min(5, lvl // 12 + 1)
        arme = ["epee", "lame", "lance", "hallebarde", "arc", "dagues", "baton", "sceptre"][i % 8]
        butin = [[tid, 0.5], ["potion_vie_%d" % pv, 0.05], ["potion_mana_%d" % pv, 0.035], ["%s_%d" % (arme, deg), 0.04],
                 [["torse", "casque", "gants", "bottes", "pantalon", "epaules"][i % 6] + "_" + ["lourde", "intermediaire", "legere"][i % 3] + "_%d" % deg, 0.04],
                 ["elixir_arme_%d" % deg, 0.02]]
        R["monstres"][mid] = mob(lab, lvl, comp, col, forme, vm, dm, butin=butin, desc="", **extra)
        x, y = ZONES_POS[reg][i]
        R["zones"].append({"monstre": mid, "x": x, "y": y, "rayon": 10, "nombre": 9})
    add_unique(UNIQUES[reg])
add_unique(UNIQUES["archives"])

# quetes des nouvelles villes
for n, tid, reg in [(2, "ville_2", "marais"), (3, "ville_3", "desert"), (4, "ville_4", "neige"), (6, "ville_6", "forges"), (7, "ville_7", "citadelle")]:
    mobs = NOUVEAUX[reg]
    lab = R["villes"][tid]["label"]
    first = mobs[0]
    R["quetes"]["q%d_arrivee" % n] = {"label": "Bienvenue à %s" % lab, "type": "principale", "pnj": "v%d_quetes" % n, "niveau": first[2] - 2,
        "texte": "Parle au téléporteur de %s pour pouvoir revenir ici quand tu veux." % lab,
        "objectif": {"k": "parler", "pnj": "teleporteur_%d" % n}, "recompense": {"xp": 300 * n * n, "or": 100 * n}}
    prev = "q%d_arrivee" % n
    for j, m in enumerate(mobs[:6]):
        qid = "q%d_%s" % (n, m[0])
        R["quetes"][qid] = {"label": "Chasse : %s" % m[1].lower(), "type": "secondaire", "pnj": "v%d_quetes" % n, "niveau": m[2],
            "apres": prev, "texte": "Bats %d %s." % (kill_n(m[2]), m[1].lower()), "objectif": {"k": "tuer", "monstre": m[0], "n": kill_n(m[2])},
            "recompense": more({"xp": int(12 * m[2] ** 1.5 * 25), "sp": int(12 * m[2] ** 1.5 * 4), "or": 15 * m[2]}, kill_n(m[2]), 10)}
        if j % 2 == 1:
            tq = "q%d_%s_trophee" % (n, m[0])
            R["quetes"][tq] = {"label": "Collection : %s" % m[9].lower(), "type": "secondaire", "pnj": "v%d_quetes" % n, "niveau": m[2],
                "apres": qid, "texte": "Rapporte %d × %s." % (item_n(m[2]), m[9].lower()), "objectif": {"k": "objet", "objet": m[0] + "_trophee", "n": item_n(m[2])},
                "recompense": more({"xp": int(12 * m[2] ** 1.5 * 20), "or": 25 * m[2], "objets": [["elixir_arme_%d" % min(10, m[2] // 10 + 1), 2]]}, item_n(m[2]), 8)}
        prev = qid
    for boss in (["archives", reg] if reg == "citadelle" else [reg]):
        u = UNIQUES[boss]
        R["quetes"]["q7_archives" if boss == "archives" else "q%d_unique" % n] = {"label": "Le défi : %s" % u[1], "type": "principale", "pnj": "v%d_quetes" % n, "niveau": u[2] - 2,
            "apres": "q7_lunapin" if boss == "archives" else prev, "texte": "Bats %s avec ton groupe !" % u[1], "objectif": {"k": "tuer", "monstre": u[0], "n": 1},
            "recompense": {"xp": int(12 * u[2] ** 1.5 * 80), "sp": int(12 * u[2] ** 1.5 * 15), "or": 60 * u[2]}}
# quetes de Gloupville : une chasse par monstre de la region, des collections, puis le Roi Gloubi
prev = "q_piquants"
for j, (mid, objet) in enumerate([("champignard", "chapeau_champi"), ("bourdonnet", "aile_bourdon"), ("loupiot", "croc_loupiot"),
                                  ("crapouille", "bave_crapouille"), ("souchebou", "ecorce")]):
    m = R["monstres"][mid]
    lv = m["niveau"]
    qid = "q1_" + mid
    R["quetes"][qid] = {"label": "Chasse : %s" % m["label"].lower(), "type": "secondaire", "pnj": "maitre_quetes", "niveau": max(1, lv - 1),
        "apres": prev, "texte": "Bats %d %s." % (kill_n(lv), m["label"].lower()), "objectif": {"k": "tuer", "monstre": mid, "n": kill_n(lv)},
        "recompense": more({"xp": int(12 * lv ** 1.5 * 25), "sp": int(12 * lv ** 1.5 * 4), "or": 15 * lv}, kill_n(lv), 10)}
    tq = qid + "_collection"
    R["quetes"][tq] = {"label": "Collection : %s" % OBJ[objet]["label"].lower(), "type": "secondaire", "pnj": "maitre_quetes", "niveau": lv,
        "apres": qid, "texte": "Rapporte %d × %s." % (item_n(lv), OBJ[objet]["label"].lower()), "objectif": {"k": "objet", "objet": objet, "n": item_n(lv)},
        "recompense": more({"xp": int(12 * lv ** 1.5 * 20), "or": 25 * lv, "objets": [["elixir_arme_1", 2]]}, item_n(lv), 6)}
    prev = qid
R["quetes"]["q1_unique"] = {"label": "Le défi : Roi Gloubi", "type": "principale", "pnj": "maitre_quetes", "niveau": 10,
    "apres": prev, "texte": "Bats le Roi Gloubi avec ton groupe !", "objectif": {"k": "tuer", "monstre": "roi_gloubi", "n": 1},
    "recompense": {"xp": int(12 * 12 ** 1.5 * 80), "sp": int(12 * 12 ** 1.5 * 15), "or": 60 * 12}}
R["quetes"]["q_voyage"] = {"label": "Le grand voyage", "type": "principale", "pnj": "maitre_quetes", "niveau": 10, "apres": "q_gloubis",
    "texte": "Va voir le téléporteur Hop-Hop et voyage jusqu'à Bourg-Moussu (marais, niveaux 12 à 25).",
    "objectif": {"k": "parler", "pnj": "teleporteur_2"}, "recompense": {"xp": 2500, "sp": 400, "or": 400}}

# zones plus etendues et plus peuplees (les uniques restent a leur place)
for z in R["zones"]:
    if not R["monstres"][z["monstre"]].get("unique"):
        z["rayon"] = int(round(z["rayon"] * 2.2))
        z["nombre"] = z["nombre"] * 2

# especes ou l'on croise beaucoup plus de champions et de geants
for mid in ["loup_brume", "vieille_souche", "golem_sable", "golem_glace", "basalto", "archivou"]:
    R["monstres"][mid]["variantes_x"] = 10

for dungeon in DUNGEONS:
    boss = next(z for z in R["zones"] if z["monstre"] == dungeon["boss"])
    boss["donjon"] = dungeon["label"]
    R["zones"].append({"monstre": dungeon["garde"], "x": boss["x"], "y": boss["y"] + 12, "rayon": 4, "nombre": 4})
    R["monstres"][dungeon["boss"]]["butin"].append(["poudre_chance", 0.08])


# ---------------------------------------------------------------- commerce (comme le "trade" de Silkroad)
# 3 metiers : marchand (transporte des marchandises d'une ville a l'autre), voleur (attaque les transports),
# chasseur (protege les marchands, chasse les voleurs). Combat entre joueurs seulement en tenue de metier.
R["commerce"] = {
    "metiers": {
        "marchand": {"label": "Marchand", "couleur": "#ffd54f", "desc": "J'achète des marchandises dans une ville et je les revends plus cher dans une autre."},
        "chasseur": {"label": "Chasseur", "couleur": "#4fc3f7", "desc": "Je protège les marchands et je chasse les voleurs et les bandits."},
        "voleur": {"label": "Voleur", "couleur": "#e57373", "desc": "J'attaque les transports et je revends les marchandises volées au repaire."},
    },
    # points de metier pour chaque niveau (1 a 7)
    "niveaux": [0, 5000, 25000, 100000, 300000, 800000, 2000000],
    "bonus_niveau": 0.05,          # +5 % de prix (marchand, voleur) ou de degats (chasseur) par niveau
    "distance_prix": 120.0,        # prix de vente = prix d'achat x (1 + distance en cases / distance_prix)
    "prix_receleur": 2.2,          # le receleur paie les marchandises volees prix x 2.2
    "part_chasseur": 0.10,         # chaque chasseur du groupe touche 10 % du benefice du marchand
    "ecart_niveau": 10,            # pas d'attaque sur un joueur qui a plus de 10 niveaux de moins
    "protection": 120.0,           # secondes de protection apres un K.O. de metier
    # bandits : le danger (0 a 1) depend de la valeur de la cargaison et du nombre de caisses
    "bandits_max": 6,              # nombre de bandits avec la cargaison la plus dangereuse (1 au minimum)
    "danger_valeur": [500, 180000],   # valeur (or) : danger nul / danger maximum
    "danger_caisses": 80,          # nombre de caisses : danger maximum
    "bandits_niveau_min": 0.8,     # petite cargaison : bandits a 80 % du niveau du convoi ; grosse : 100 %
    "bandits_route": [4000, 2200], # pixels parcourus hors des villes entre deux attaques (danger nul / maximum)
    "duree_caisses": 1200.0,       # les caisses restent 20 minutes par terre
    "perte_caisses": 0.5,          # part de la cargaison qui tombe quand le transport est detruit
}
R["transports"] = {
    "transport_1": {"label": "Chariot-limace", "caisses": 20, "vie": 0.8, "vitesse": 85, "prix": 300, "niveau_metier": 1,
                    "desc": "Un petit chariot tiré par une limace courageuse."},
    "transport_2": {"label": "Scarabée porteur", "caisses": 35, "vie": 1.2, "vitesse": 90, "prix": 3000, "niveau_metier": 2,
                    "desc": "Un gros scarabée qui porte des caisses sur son dos."},
    "transport_3": {"label": "Tortue des sables", "caisses": 55, "vie": 2.0, "vitesse": 85, "prix": 20000, "niveau_metier": 4,
                    "desc": "Lente mais très solide."},
    "transport_4": {"label": "Grand bousier", "caisses": 80, "vie": 3.0, "vitesse": 95, "prix": 80000, "niveau_metier": 6,
                    "desc": "Le transport des grands marchands."},
}
MARCHANDISES = {
    "ville_1": (100, [("gelee_sucree", "Gelée sucrée"), ("pain_mousse", "Pain de mousse"), ("laine_gloubi", "Laine de gloubi")]),
    "ville_2": (250, [("nenuphars", "Nénuphars séchés"), ("boue_beaute", "Boue de beauté"), ("champi_marais", "Champignons des marais")]),
    "ville_3": (450, [("epices", "Épices des sables"), ("dattes", "Dattes dorées"), ("tapis", "Tapis tissés")]),
    "ville_4": (700, [("cristaux_glace", "Cristaux de glace"), ("fourrures", "Fourrures douces"), ("poisson_gele", "Poisson gelé")]),
    "ville_5": (550, [("cartes", "Cartes anciennes"), ("parfums", "Parfums rares"), ("horloges", "Horloges à ressort")]),
    "ville_6": (1200, [("lingots_cuivre", "Lingots de cuivre"), ("braises", "Braises éternelles"), ("outils", "Outils forgés")]),
    "ville_7": (1800, [("poussiere_etoile", "Poussière d'étoile"), ("lentilles", "Lentilles célestes"), ("parchemins_astraux", "Parchemins astraux")]),
}
# carte de transport : se range dans le sac ; l'utiliser fait sortir le transport
for tid, td in R["transports"].items():
    OBJ["carte_" + tid] = {"label": "Carte : " + td["label"], "type": "transport", "transport": tid, "prix": td["prix"], "pile": 1,
                           "desc": "%s %d caisses. Clic : sortir le transport (marchand ou voleur de niveau %d)." % (td["desc"], td["caisses"], td["niveau_metier"])}
for tid, (base, goods) in MARCHANDISES.items():
    for j, (gid, lab) in enumerate(goods):
        OBJ["m_" + gid] = {"label": lab, "type": "marchandise", "ville": tid, "prix": int(base * [0.8, 1.0, 1.25][j]), "pile": 1,
                           "desc": "Marchandise de %s : à transporter et revendre dans une autre ville." % R["villes"][tid]["label"]}
# chevaux (montures, Ben-TPS) : achetes au vendeur de transports, autant qu'on veut ; chacun sert une fois,
# comme une carte : il quitte le sac quand on monte. On se bat en selle,
# le cheval prend les coups (vie = vie max du cavalier x "vie") ; descendre ou etre mis K.-O. le fait perdre
CHEVAUX = {
    "cheval_1": ("Cheval de selle", 10, 1.3, 1000, "Un cheval blanc au harnais doré. Je vais 1,3 fois plus vite qu'à pied.", 1.0),
    "cheval_2": ("Alezan de bataille", 30, 1.5, 8000, "Un cheval alezan au harnais de bronze et au plumet rouge. Je vais 1,5 fois plus vite qu'à pied.", 1.4),
    "cheval_3": ("Destrier d'acier", 45, 1.65, 25000, "Un destrier noir en armure d'acier bleuté. Je vais 1,65 fois plus vite qu'à pied.", 1.8),
    "cheval_4": ("Coursier royal", 60, 1.8, 60000, "Un coursier doré en armure royale, avec un rubis sur le poitrail. Je vais 1,8 fois plus vite qu'à pied.", 2.3),
    "cheval_5": ("Destrier céleste", 75, 2.0, 120000, "Un destrier blanc à la corne de cristal, à l'armure d'étoiles qui brille. Je vais 2 fois plus vite qu'à pied.", 3.0),
}
for hid, (lab, niv, vit, prix, desc, vie) in CHEVAUX.items():
    OBJ[hid] = {"label": lab, "type": "monture", "monture": hid, "niveau": niv, "prix": prix, "pile": 10,
                "desc": desc + " Clic : monter ; il quitte alors mon sac. Je me bats en selle et il prend les coups à ma place ; si je descends, il s'en va."}
# bandits : apparaissent autour des transports charges, au niveau du marchand ou du chasseur le plus fort du convoi
for i in range(1, 21):
    lv = i * 5
    R["monstres"]["bandit_%d" % i] = dict(mob("Bandit", lv, "agressif", "#6d4c41", "golem", 1.3, 1.1, vitesse=95, detection=320,
        butin=[["potion_vie_%d" % min(5, lv // 12 + 1), 0.06]], desc="Un bandit attiré par les marchandises."), bandit=True, reapparition=5.0)
NOMS_METIERS = {
    "ville_1": ("Maître Tablier", "Troc-Troc", "Attelage"), "ville_2": ("Grenouille-Sage", "Panier-Vert", "Limaçon"),
    "ville_3": ("Vieux Nomade", "Bazar", "Caravanier"), "ville_4": ("Ours-Doyen", "Comptoir-Givre", "Traîneau"),
    "ville_5": ("Grand Maître", "Balance", "Roue-Libre"), "ville_6": ("Forgemaître", "Lingotier", "Charrette"),
    "ville_7": ("Astrolabe", "Constellation", "Navette"),
}
for n, tid in enumerate(MARCHANDISES, 1):
    a, b, c = NOMS_METIERS[tid]
    R["pnj"]["metiers_%d" % n] = {"label": a, "role": "Maître des métiers", "ville": tid, "dx": -7, "dy": 0, "metiers": True, "sprite": "entraineur"}
    R["pnj"]["comptoir_%d" % n] = {"label": b, "role": "Comptoir des marchandises", "ville": tid, "dx": 7, "dy": 0, "comptoir": True, "sprite": "marchand_potions"}
    R["pnj"]["transports_%d" % n] = {"label": c, "role": "Vendeur de transports", "ville": tid, "dx": 3, "dy": 5, "transports": True, "sprite": "stockage"}
    # le même PNJ des voleurs dans chaque ville (grande carte : place exacte dans monde_routes.gd, PASSEURS)
    R["pnj"]["passeur_%d" % n] = {"label": "Le Murmure", "role": "Passeur des voleurs", "ville": tid, "dx": -2, "dy": 6, "passeur": True,
                                  "sprite": "receleur", "vend": ["parchemin_repaire"]}
    # le même maître de guilde dans chaque ville (grande carte : place exacte dans monde_routes.gd, GUILDES)
    R["pnj"]["guilde_%d" % n] = {"label": "Maître Blason", "role": "Maître de guilde", "ville": tid, "dx": -5, "dy": 6, "guilde": True,
                                 "sprite": "maitre_de_guilde"}
    # le marché des joueurs : la même marchande et le même stand partout (grande carte : places exactes dans rpg_town_buildings.gd, MARCHES)
    R["pnj"]["marche_%d" % n] = {"label": "Dame Criée", "role": "Marché des joueurs", "ville": tid, "dx": 6, "dy": 6, "marche": True,
                                 "sprite": "marche"}
# repaire des voleurs : hors des villes (pas de zone sure). Grande carte : place exacte dans monde_routes.gd (REPAIRE)
R["pnj"]["receleur"] = {"label": "Œil-de-Pie", "role": "Receleur (repaire des voleurs)", "ville": "ville_5", "dx": -22, "dy": -27,
                        "receleur": True, "repaire": True, "sprite": "forgeron",
                        "vend": ["parchemin_repaire", "parchemin_retour"]}

# guildes (scripts/rpg/rpg_guildes.gd). 10 joueurs qui passent du niveau 1 au niveau 10 font monter leur guilde au niveau 3 ;
# niveau 100 = 134 millions de points, soit une dizaine de joueurs de niveau 100 qui donnent un quart de leurs SP.
R["guilde"] = {
    "prix": 10000,             # créer sa guilde
    "nom_min": 3, "nom_max": 20,
    "membres_max": 50,
    "niveau_max": 100,
    "part_xp": eq("guilde.part_xp", 0.02),           # 2 % de l'expérience gagnée va aussi à la guilde (le joueur garde tout)
    "points_par_sp": eq("guilde.points_par_sp", 1),        # SP donné : x les points qu'il vaut (rpg_guildes.gd, par_sp), bien plus que l'expérience du même combat
    "points_base": eq("guilde.points_base", 3400), "points_exp": eq("guilde.points_exp", 1.5),   # points pour passer du niveau n au suivant : base x n^exp
    "niveaux_par_page": 20, "pages_max": 5,   # coffre : 1 page, puis une de plus aux niveaux 20, 40, 60 et 80
    "attente": 86400,          # une journée avant de rejoindre une autre guilde
}

# marché des joueurs (scripts/rpg/rpg_marche_ui.gd ; serveur : etals.rs). La taxe, une part du prix demandé, est payée en déposant l'objet
# et va dans la caisse de la ville. Une guilde qui tiendra la ville pourra la choisir entre taxe_min et taxe_max.
R["marche"] = {
    "taxe": eq("marche.taxe", 0.1),            # tant qu'aucune guilde ne tient la ville
    "remboursement": eq("marche.remboursement", 0.5),   # part de la taxe rendue quand on baisse son prix ou qu'on reprend l'objet
    "taxe_min": eq("marche.taxe_min", 0), "taxe_max": eq("marche.taxe_max", 0.2),
    "lots_max": int(eq("marche.lots_max", 20)),   # objets en vente à la fois, par personnage
    "prix_max": 1000000000,
    "par_page": 20,
}

R["chevaux"] = {hid: {"label": lab, "niveau": niv, "vitesse": vit, "prix": prix, "desc": desc, "vie": vie}
                for hid, (lab, niv, vit, prix, desc, vie) in CHEVAUX.items()}

# ---------------------------------------------------------------- prix de chaque objet et des services (page « Prix » de l'appli)
for _id, _o in OBJ.items():
    if _o.get("prix", 0) > 0:
        _o["prix"] = int(eq("prix." + _id, _o["prix"]))
for _id, _t in R["transports"].items():
    _t["prix"] = OBJ["carte_" + _id]["prix"]
for _id, _c in R["chevaux"].items():
    _c["prix"] = OBJ[_id]["prix"]
R["guilde"]["prix"] = int(eq("service.guilde", R["guilde"]["prix"]))
for _k in ("prix_base", "prix_niveau"):
    R["voyage"][_k] = eq("service.voyage." + _k, R["voyage"][_k])
for _k in ("distance_prix", "prix_receleur"):
    R["commerce"][_k] = eq("service.commerce." + _k, R["commerce"][_k])
# ce que les marchands en redonnent (rpg_world.gd, sell_price) : écrit dans les règles seulement si ça a changé
for _k, _v in (("part", 0.25), ("plus", 0.2), ("option", 0.25)):
    if eq("service.reprise." + _k, _v) != _v:
        R.setdefault("reprise", {})[_k] = eq("service.reprise." + _k, _v)
for _i, (_k, _v) in enumerate((("star", 0.3), ("moon", 0.6), ("sun", 1.0)), 1):
    _r = R["raretes"][_i]
    if eq("service.reprise." + _k, _v) != _r["bonus"] * 2:
        _r["reprise"] = eq("service.reprise." + _k, _v)
for _id, _o in OBJ.items():   # un montant exact ; 0 : la part ci-dessus
    if _o.get("prix", 0) > 0 and _o["type"] != "marchandise" and eq("reprise." + _id, 0) > 0:
        _o["reprise"] = int(eq("reprise." + _id, 0))

# élément des monstres : celui de leur région (états anormaux), quelques exceptions
ELEMENT_REGION = {"plaine": "terre", "marais": "terre", "desert": "feu", "neige": "glace", "forges": "feu", "citadelle": "foudre", "archives": "foudre"}
ELEMENT_MOB = {"crapouille": "glace", "feu_follet": "foudre", "djinnou": "foudre", "spectre_givre": "glace"}
_reg_of = {}
for _reg, _mobs in NOUVEAUX.items():
    for _m in _mobs:
        _reg_of[_m[0]] = _reg
for _reg, _u in UNIQUES.items():
    _reg_of[_u[0]] = _reg
for _mid, _m in R["monstres"].items():
    _m["element"] = ELEMENT_MOB.get(_mid, ELEMENT_REGION.get(_reg_of.get(_mid, "plaine"), "terre"))
# pilules en butin (rarement), de la taille des potions du monstre
for _mid, _m in R["monstres"].items():
    _pv = min(5, _m["niveau"] // 12 + 1)
    _m["butin"] = _m["butin"] + [["pilule_%d" % _pv, 0.04 if not _m.get("unique") else 0.5]]

# ---------------------------------------------------------------- les 130 quêtes de l'histoire (étapes, PNJ hors des villes, lieux, objets)
with open(os.path.join(os.path.dirname(__file__), "quetes.json"), encoding="utf8") as f:
    HISTOIRE = json.load(f)
for section in ("objets", "pnj", "lieux", "quetes"):
    for k, d in HISTOIRE[section].items():
        R.setdefault(section, {}).setdefault(k, {}).update(d)
for q, t in HISTOIRE["textes"].items():   # les 73 quêtes d'avant, racontées comme les autres
    R["quetes"][q].update(label=t["label"], texte=t["texte"])
    R["quetes"][q]["objectif"]["texte"] = t["objectif"]
    if t.get("fin"):
        R["quetes"][q]["fin"] = t["fin"]
OK_K = {"tuer", "objet", "parler", "porter", "sol", "lieu", "choix", "escorte", "vagues", "vendre", "voler", "bandits",
        "tuer_programme", "competence_programme", "potion_programme", "apprendre", "alchimie"}
for q, d in HISTOIRE["quetes"].items():
    assert d["pnj"] in R["pnj"] and (not d.get("apres") or d["apres"] in R["quetes"]), q
    for o in d.get("etapes") or [d["objectif"]]:
        assert o["k"] in OK_K, (q, o)
        for champ, sections in (("pnj", ["pnj"]), ("de", ["pnj"]), ("objet", ["objets"]), ("monstre", ["monstres"]), ("marchandise", ["objets"]),
                                ("ville", ["villes"]), ("lieu", ["pnj", "villes", "lieux"]), ("depart", ["pnj"]), ("vers", ["pnj", "villes", "lieux"])):
            assert champ not in o or any(o[champ] in R[s] for s in sections), (q, champ, o[champ])

# ---------------------------------------------------------------- derniers reglages de l'appli : butin par sorte, monstres un par un, quetes
_BX = {t: eq("butin." + t, 1) for t in ("equipement", "potion", "pilule", "trophee")}
_EL = {"arme": eq("elixir.arme", 0.02), "armure": eq("elixir.armure", 0), "bijou": eq("elixir.bijou", 0)}
_EL_PLAINE = eq("elixir.plaine", False)   # les monstres de la plaine en donnent aussi
for _mid, _m in R["monstres"].items():
    if _m.get("bandit"):
        continue
    _m["vie"] = round(_m["vie"] * eq("mob.%s.vie" % _mid, 1))
    _m["degats"] = round(_m["degats"] * eq("mob.%s.degats" % _mid, 1), 1)
    _deg = min(10, _m["niveau"] // 10 + 1)
    _rows = []
    for _id, _c in _m["butin"]:
        _t = OBJ[_id]["type"]
        if _t == "elixir":
            _c = _c if _m.get("unique") else _EL["arme"]
        elif not _m.get("unique"):
            _x = _BX.get("equipement" if _t in ("arme", "armure", "bijou") else "trophee" if _t == "butin" else _t, 1)
            _c = _c if _x == 1 else round(_c * _x, 5)
        if _c > 0:
            _rows.append([_id, _c])
    _plaine = _reg_of.get(_mid, "plaine") == "plaine"
    for _k in ("arme", "armure", "bijou"):
        _c = 0 if _EL[_k] <= 0 or _plaine and not _EL_PLAINE else 0.5 if _m.get("unique") else _EL[_k]
        if _c > 0 and not any(_id.startswith("elixir_%s_" % _k) for _id, _ in _rows):
            _rows.append(["elixir_%s_%d" % (_k, _deg), _c])
    _m["butin"] = _rows
# les quetes gardent la meme importance quand la courbe d'xp change : leur xp suit l'xp demandee a leur niveau
_QX, _QO = eq("quetes.xp", 1), eq("quetes.or", 1)
_PG = R["progression"]
def _joli(v):
    """3 chiffres qui comptent : 48 273 -> 48 300."""
    return int(round(v, 2 - len(str(int(v))))) if v >= 1000 else int(round(v))
for _q in R["quetes"].values():
    _n, _r = max(1, int(_q["niveau"])), _q["recompense"]
    _suit = _PG["xp_base"] * _n ** _PG["xp_exp"] / (80 * _n ** 2.55)
    _r.pop("sp", None)   # le jeu calcule leurs sp avec leur xp, au moment de valider (rpg_data.gd, sp_pour)
    for _k, _x in (("xp", _suit * _QX), ("or", _QO)):
        if _k in _r and _x != 1:
            _r[_k] = _joli(_r[_k] * _x)
def _cout_maitrise():
    """[n] : ce qu'on peut acheter de plus en arrivant au niveau n, pour une maitrise et tout ce qu'elle ouvre (moyenne des maitrises)."""
    brut, arbres = [0.0] * 101, {c["arbre"] for c in R["competences"].values()}
    for n in range(1, 101):
        brut[n] = _PG["sp_maitrise_base"] * n
    for c in R["competences"].values():
        for r in range(c["rangs"]):   # rang r + 1 : meme prix et meme maitrise que rpg_world.gd (rank_sp, rank_mastery)
            n = max(1, c["maitrise"] + _PG["palier_rang"] * r)
            if n <= 100:
                brut[n] += c["sp"] * (1 + 0.5 * r) / len(arbres)
    return brut
# les sp d'un niveau n gagne en chassant ([n - 1]). Regle pour qu'avec TOUTES les quetes, et les combats qu'il reste a faire, on ait paye a
# chaque niveau "sp_maitrises" maitrises entieres. Une quete en donne "sp_quete" fois plus : la ou il y a beaucoup de quetes, la chasse
# en donne donc moins.
def _sp_niveaux():
    cout = _cout_maitrise()
    def besoin(n):   # comme xp_need (rpg_data.gd)
        fin = _PG["xp_debut_niv"]
        debut = 1 if n >= fin or fin < 3 else _PG["xp_debut"] + (_PG["xp_debut_fin"] - _PG["xp_debut"]) * ((n - 1) / (fin - 2)) ** 2
        return max(1, round(_PG["xp_base"] * n ** _PG["xp_exp"] * debut))
    quetes, reste, part = [0] * 101, 0, [0.0] * 101   # part[n] : ce que les quetes remplissent du niveau n
    for q in R["quetes"].values():
        quetes[max(1, min(99, int(q["niveau"])))] += q["recompense"].get("xp", 0)
    for n in range(1, 100):
        reste += quetes[n]
        part[n] = min(1, reste / besoin(n))
        reste = max(0, reste - besoin(n))
    def doux(v, n, large):   # la moyenne des niveaux voisins, pour que ca monte doucement
        w = min(large, n // 3)
        l = v[max(1, n - w):min(100, n + w) + 1]
        return sum(l) / len(l)
    # pendant le niveau n, on gagne de quoi payer ce qui s'ouvre au niveau n + 1
    return [round(_PG["sp_maitrises"] * doux(cout, min(100, n + 1), 5) / (1 + doux(part, n, 8) * (_PG["sp_quete"] - 1))) for n in range(1, 101)]
_PG["sp_niveau"] = _sp_niveaux()
if APERCU:
    raise SystemExit

out = os.path.join(os.path.dirname(__file__), "..", "rpg", "regles.json")

# ---------------------------------------------------------------- les gestes de la version 3D : quand chaque coup porte (s)
# Lus dans Rare-Earth-Road-Online, a cote ; sans lui, ceux des regles deja ecrites restent.
RERO = os.path.join(os.path.dirname(__file__), "..", "..", "Rare-Earth-Road-Online")
def _json(chemin):
    with open(chemin, encoding="utf8") as f:
        return json.load(f)
def _gestes():
    import struct
    g = _json(os.path.join(RERO, "character", "gestes_attaques.json"))
    heros = {k: [round(t / v, 2) for t in g["gestes"][n]["coups"]] for k, (n, v) in g["attaques"].items()}
    # en selle, les anciens mouvements (rpg_view.gd, _clip) : impact ramene a la duree demandee
    a = _json(os.path.join(RERO, "character", "animations_armes.json"))
    def coup(anim, duree):
        return round(a[anim]["impact"] / max(1.0, a[anim]["length"] / duree), 2)
    selle = {"mains": coup("poing", 0.6), "sort": coup("sort_1m", 1.0), "sort_baton": coup("sort_2m", 1.1), "sort_zone": coup("sort_zone", 1.2)}
    for arme, d in R["armes"].items():
        anim = {"epee": "epee_coup", "dagues": "dagues_coup", "arc": "arc_tir", "baton": "sort_2m", "sceptre": "sort_1m"}.get(arme, "lourd_coup2")
        selle[arme] = coup(anim, d["cadence"] * 0.9)
    # les monstres : un peu avant le milieu de leur attaque (0.3 s : ceux qui n'en ont pas d'animee)
    monstres = {}
    for m in list(R["monstres"]) + ["bandit"]:
        f = os.path.join(RERO, "models", "monstres", m + ".glb")
        if os.path.exists(f):
            with open(f, "rb") as h:
                j = json.loads(h.read(struct.unpack("<I", h.read(20)[12:16])[0]))
            for x in j.get("animations", []):
                if x.get("name") == "attack":
                    monstres[m] = round(min(0.9, 0.42 * max(j["accessors"][s["input"]]["max"][0] for s in x["samplers"])), 2)
    return {"heros": heros, "selle": selle, "monstres": monstres}
R["gestes"] = _gestes() if os.path.exists(os.path.join(RERO, "character", "gestes_attaques.json")) else _json(out).get("gestes", {})

os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "w", encoding="utf8") as f:
    json.dump(R, f, ensure_ascii=False, indent=1)

# ---------------------------------------------------------------- docs/MONSTRES.md : liste des monstres et de leurs attaques
COMPORTEMENTS = {"passif": "passif (n'attaque que si on le frappe)", "agressif": "agressif (attaque dès qu'il voit)",
                 "defensif": "défensif (se défend)", "collectif": "collectif (toute la bande attaque)"}
REGION_LABEL = {r["id"]: (r["label"], r["niveaux"]) for r in R["regions"]}
REGION_LABEL["archives"] = ("Archives scellées (donjon)", "90 à 100")
REGION_LABEL["bandits"] = ("Bandits du commerce (attaquent les transports, partout)", "5 à 100")
ET = R["etats"]
EM = ET["monstres"]
VAR = R["variantes"]
def _pct(x):
    return ("%.1f" % (x * 100)).rstrip("0").rstrip(".") + " %"
def _etat(m, mult):
    el = m.get("element", "")
    if not el or mult <= 0:
        return "—"
    e = ET[el]
    return "%s %s" % (e["label"].lower(), _pct(e["chance"] * mult))
lines = ["# Monstres du jeu de rôle et leurs attaques", "",
         "Fichier généré par `tools/gen_rpg.py` (ne pas modifier à la main : changer les règles puis relancer le script).", "",
         "## À lire avant", "",
         "- **Dégâts** : dégâts d'un coup du monstre normal, avant la protection du joueur. **Cadence** : un coup toutes les %s s." % R["monstres"]["gloubi"]["cadence"],
         "- **Attaque** : corps à corps (physique, contre la protection physique) ou magie à distance (magique, contre la protection magique).",
         "- **Variantes** : " + ", ".join("%s ×%s vie, ×%s dégâts" % (v["label"] or "normal", v["vie"], v["degats"]) for k, v in VAR.items() if k != "normal") + ".",
         "- **États** : chance par coup reçu. Un monstre normal qui ne fait pas de magie n'en donne jamais ; "
         "magique ×%s, champion et de groupe ×%s, géant et unique ×%s." % (EM["magique"], EM["champion"], EM["geant"]),
         "- Effets : " + " ; ".join("**%s** (%s) %s s" % (ET[el]["label"].lower(), el, ET[el]["duree"]) for el in ["glace", "feu", "foudre", "terre"])
         + ". La glace ralentit aussi à chaque coup (%s %% pendant %s s). Une pilule universelle de force ≥ niveau du monstre soigne l'état." % (int(ET["glace"]["ralenti_joueur"] * 100), ET["glace"]["ralenti_duree"]),
         ""]
order = ["plaine", "marais", "desert", "neige", "forges", "citadelle", "archives", "bandits"]
for reg in order:
    mids = [mid for mid in R["monstres"] if ("bandits" if mid.startswith("bandit_") else _reg_of.get(mid, "plaine")) == reg]
    if not mids:
        continue
    lab, nv = REGION_LABEL[reg]
    lines += ["## %s (niveaux %s)" % (lab, nv), "",
              "| Monstre | Niv. | Comportement | Vie | Dégâts | Attaque | Vitesse | Élément | État (normal) | Champion | Géant |",
              "|---|---|---|---|---|---|---|---|---|---|---|"]
    mids.sort(key=lambda k: (R["monstres"][k].get("unique", False), R["monstres"][k]["niveau"]))
    for mid in mids:
        m = R["monstres"][mid]
        att = ("magie à distance (%d)" % m["portee"]) if m.get("magie") else ("corps à corps" if m["portee"] <= 60 else "à distance (%d)" % m["portee"])
        nom = m["label"] + (" **(unique)**" if m.get("unique") else "")
        if m.get("unique"):
            normal, champ, geant = _etat(m, EM["unique"]), "—", "—"
        else:
            normal = _etat(m, EM["magique"] if m.get("magie") else 0)
            champ, geant = _etat(m, EM["champion"]), _etat(m, EM["geant"])
        lines.append("| %s (`%s`) | %d | %s | %d | %s | %s | %d | %s | %s | %s | %s |" % (
            nom, mid, m["niveau"], COMPORTEMENTS.get(m["comportement"], m["comportement"]), m["vie"], m["degats"], att,
            m["vitesse"], m.get("element", "—"), normal, champ, geant))
    lines.append("")
doc = os.path.join(os.path.dirname(__file__), "..", "docs", "MONSTRES.md")
with open(doc, "w", encoding="utf8", newline="\n") as f:
    f.write("\n".join(lines))
print("ecrit", os.path.abspath(doc))
print("ecrit", out, len(OBJ), "objets", len(R["monstres"]), "monstres")
