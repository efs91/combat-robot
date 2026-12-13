# Genere rpg/regles.json : toutes les valeurs d'equilibrage du mode Jeu de role.
#   python tools/gen_rpg.py
# Modifier ce fichier (pas le JSON) puis relancer.
import json, os

R = {}

# ---------------------------------------------------------------- progression
R["progression"] = {
    "niveau_max": 100,
    "xp_base": 80, "xp_exp": 1.9,            # xp pour passer de n a n+1 = base * n^exp
    "xp_mob_base": 12, "xp_mob_exp": 1.5,    # xp d'un monstre de niveau m
    "sp_div": 6,                             # sp = xp / sp_div
    "points_par_niveau": 3,
    "ecart_malus": 0.1, "ecart_libre": 3,    # -10 % par niveau au-dela de 3 niveaux d'ecart
    "mort_perte_xp": 0.02,
    "maitrise_totale": 300,
    "sp_maitrise_base": 40,                  # sp pour monter une maitrise du niveau n a n+1 = base * (n+1)
}
R["stats"] = {
    "vie_base": 60, "vie_niveau": 12, "vie_str": 10,
    "mana_base": 40, "mana_niveau": 8, "mana_int": 10,
    "str_depart": 10, "int_depart": 10,
    "critique": 0.05, "esquive": 0.03, "blocage_bouclier": 0.15,
    "regen_hors_combat": 0.03,               # part de la vie / du mana rendue chaque seconde hors combat
    "delai_hors_combat": 5.0,
    "vitesse": 110.0,                        # pixels / seconde a pied
}
R["variantes"] = {
    "normal":   {"label": "",          "vie": 1.0, "degats": 1.0, "xp": 1.0, "butin": 1.0, "taille": 1.0},
    "champion": {"label": "Champion",  "vie": 2.5, "degats": 1.4, "xp": 3.0, "butin": 2.0, "taille": 1.2},
    "geant":    {"label": "Géant",     "vie": 8.0, "degats": 1.8, "xp": 8.0, "butin": 4.0, "taille": 1.6},
    "unique":   {"label": "Unique",    "vie": 30.0, "degats": 2.5, "xp": 40.0, "butin": 10.0, "taille": 1.9},
    "groupe":   {"label": "de groupe", "vie": 5.0, "degats": 2.0, "xp": 5.0, "butin": 3.0, "taille": 1.4},
}
R["variante_chance"] = {"champion": 0.06, "geant": 0.015}
R["raretes"] = [
    {"id": "commun",    "label": "Commun",    "couleur": "#e0e0e0", "bonus": 0.0},
    {"id": "petillant", "label": "Pétillant", "couleur": "#64b5f6", "bonus": 0.15},
    {"id": "etoile",    "label": "Étoilé",    "couleur": "#ffd54f", "bonus": 0.3},
    {"id": "lunaire",   "label": "Lunaire",   "couleur": "#ce93d8", "bonus": 0.5},
    {"id": "solaire",   "label": "Solaire",   "couleur": "#ff8a65", "bonus": 0.8},
]
R["alchimie"] = {"reussite": [1.0, 0.9, 0.8, 0.65, 0.5, 0.4, 0.3, 0.2, 0.15, 0.1],
                 "recul_a_partir_de": 4, "bonus_par_niveau": 0.08}
R["butin"] = {"duree_sol": 90.0, "priorite": 15.0, "or_par_niveau": 3}
R["inventaire"] = {"places": 30, "stockage": 60}

# ---------------------------------------------------------------- armes et armures
ARMES = {
    "epee":      {"label": "Épée",          "portee": 48,  "cadence": 1.1, "degats": 1.0,  "magie": 0.0, "arbre": "epee"},
    "lame":      {"label": "Lame",          "portee": 52,  "cadence": 1.0, "degats": 1.1,  "magie": 0.0, "arbre": "epee", "deux_mains": True},
    "lance":     {"label": "Lance",         "portee": 70,  "cadence": 1.3, "degats": 1.25, "magie": 0.0, "arbre": "lance", "deux_mains": True},
    "hallebarde":{"label": "Hallebarde",    "portee": 75,  "cadence": 1.5, "degats": 1.45, "magie": 0.0, "arbre": "lance", "deux_mains": True},
    "arc":       {"label": "Arc",           "portee": 260, "cadence": 1.2, "degats": 0.9,  "magie": 0.0, "arbre": "archerie", "deux_mains": True},
    "dagues":    {"label": "Dagues",        "portee": 40,  "cadence": 0.6, "degats": 0.55, "magie": 0.0, "arbre": "dagues", "deux_mains": True},
    "baton":     {"label": "Bâton magique", "portee": 200, "cadence": 1.4, "degats": 0.3,  "magie": 1.2, "arbre": "feu", "deux_mains": True},
    "sceptre":   {"label": "Sceptre",       "portee": 180, "cadence": 1.1, "degats": 0.3,  "magie": 0.9, "arbre": "soins"},
}
R["armes"] = ARMES
R["armures"] = {
    "lourde":        {"label": "Lourde",        "phys": 1.4, "mag": 0.6, "vitesse": 0.92},
    "intermediaire": {"label": "Intermédiaire", "phys": 1.0, "mag": 1.0, "vitesse": 0.97},
    "legere":        {"label": "Légère",        "phys": 0.6, "mag": 1.4, "vitesse": 1.0},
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
OBJ = {}
for d in range(1, 11):
    nv = (d - 1) * 10 + 1
    prix = int(40 * d ** 2.2)
    for a, w in ARMES.items():
        OBJ["%s_%d" % (a, d)] = {"label": "%s %s" % (w["label"], DEGRE_NOMS[d - 1]), "type": "arme", "arme": a,
            "degre": d, "niveau": nv, "degats": round(8 * d ** 1.35 * w["degats"], 1),
            "magie": round(8 * d ** 1.35 * w["magie"], 1), "prix": prix, "durabilite": 60 + 10 * d}
    for k, ak in R["armures"].items():
        for slot, (nom, part) in ARMURE_PIECES.items():
            OBJ["%s_%s_%d" % (slot, k, d)] = {"label": "%s %s %s" % (nom, ak["label"].lower(), DEGRE_NOMS[d - 1]),
                "type": "armure", "slot": slot, "armure": k, "degre": d, "niveau": nv,
                "def_phys": round(30 * d ** 1.3 * part * ak["phys"], 1),
                "def_mag": round(30 * d ** 1.3 * part * ak["mag"], 1), "prix": int(prix * part * 1.5),
                "durabilite": 60 + 10 * d}
    OBJ["bouclier_%d" % d] = {"label": "Bouclier %s" % DEGRE_NOMS[d - 1], "type": "armure", "slot": "secondaire",
        "degre": d, "niveau": nv, "def_phys": round(9 * d ** 1.3, 1), "def_mag": round(4 * d ** 1.3, 1),
        "blocage": True, "prix": prix, "durabilite": 60 + 10 * d}
    for slot, nom in [("collier", "Collier"), ("boucles", "Boucles d'oreilles"), ("anneau", "Anneau")]:
        OBJ["%s_%d" % (slot, d)] = {"label": "%s %s" % (nom, DEGRE_NOMS[d - 1]), "type": "bijou",
            "slot": slot, "degre": d, "niveau": nv, "def_mag": round(5 * d ** 1.3, 1), "prix": int(prix * 0.6)}
    OBJ["elixir_arme_%d" % d] = {"label": "Élixir d'arme (degré %d)" % d, "type": "elixir", "pour": "arme", "degre": d, "prix": 60 * d, "pile": 50}
    OBJ["elixir_armure_%d" % d] = {"label": "Élixir d'armure (degré %d)" % d, "type": "elixir", "pour": "armure", "degre": d, "prix": 50 * d, "pile": 50}
    OBJ["elixir_bijou_%d" % d] = {"label": "Élixir de bijou (degré %d)" % d, "type": "elixir", "pour": "bijou", "degre": d, "prix": 50 * d, "pile": 50}

POTIONS = [("potion_vie", "Potion de vie", "vie"), ("potion_mana", "Potion de mana", "mana")]
for i, (soin, prix) in enumerate([(60, 6), (180, 25), (450, 80), (1100, 220), (2600, 600)], 1):
    for pid, lab, eff in POTIONS:
        OBJ["%s_%d" % (pid, i)] = {"label": "%s %s" % (lab, "I II III IV V".split()[i - 1]), "type": "potion",
            "effet": eff, "valeur": soin, "niveau": (i - 1) * 20, "prix": prix, "pile": 100, "recharge": 1.0}
OBJ["parchemin_retour"] = {"label": "Parchemin de retour", "type": "parchemin", "effet": "retour", "prix": 30, "pile": 20}
OBJ["parchemin_resurrection"] = {"label": "Parchemin de résurrection", "type": "parchemin", "effet": "resurrection", "prix": 150, "pile": 10}
# objets de butin a revendre
for oid, lab, prix in [("gelee", "Gelée de gloubi", 2), ("piquant", "Piquant de piquerat", 3), ("chapeau_champi", "Chapeau de champi", 4),
                       ("aile_bourdon", "Aile de bourdon", 5), ("croc_loupiot", "Croc de loupiot", 7), ("bave_crapouille", "Bave de crapouille", 8),
                       ("ecorce", "Écorce vivante", 10), ("couronne_gloubi", "Couronne du Roi Gloubi", 400)]:
    OBJ[oid] = {"label": lab, "type": "butin", "prix": prix, "pile": 200}
R["objets"] = OBJ

# ---------------------------------------------------------------- monstres (region 1 pour commencer)
def mob(label, niveau, comp, couleur, forme, vie_mult=1.0, deg_mult=1.0, portee=40, vitesse=70, detection=0,
        butin=None, magie=False, desc=""):
    return {"label": label, "niveau": niveau, "comportement": comp, "couleur": couleur, "forme": forme,
            "vie": round((40 + 28 * niveau ** 1.25) * vie_mult), "degats": round((4 + 3.2 * niveau ** 1.15) * deg_mult, 1),
            "magie": magie, "defense": round(1 + niveau * 1.4, 1), "portee": portee, "vitesse": vitesse,
            "detection": detection, "cadence": 1.6, "butin": butin or [], "reapparition": 20.0, "desc": desc}

R["monstres"] = {
    "gloubi": mob("Gloubi", 1, "passif", "#81c784", "goutte", 0.8, 0.7, vitesse=55,
                  butin=[["gelee", 0.6], ["potion_vie_1", 0.12]], desc="Une petite goutte de gelée qui sautille."),
    "piquerat": mob("Piquerat", 2, "agressif", "#a1887f", "boule_piquante", detection=140,
                    butin=[["piquant", 0.5], ["potion_vie_1", 0.1], ["epee_1", 0.02]], desc="Un rat roulé en boule plein de piquants."),
    "champignard": mob("Champignard", 3, "passif", "#e57373", "champignon", 1.2, 0.9, vitesse=50,
                       butin=[["chapeau_champi", 0.5], ["potion_mana_1", 0.12], ["baton_1", 0.02]], desc="Un champignon grincheux."),
    "bourdonnet": mob("Bourdonnet", 4, "agressif", "#ffd54f", "insecte", 0.9, 1.1, vitesse=95, detection=170,
                      butin=[["aile_bourdon", 0.45], ["potion_vie_1", 0.12], ["arc_1", 0.02]], desc="Un bourdon très pressé."),
    "loupiot": mob("Loupiot", 6, "collectif", "#90a4ae", "loup", 1.1, 1.1, vitesse=100, detection=180,
                   butin=[["croc_loupiot", 0.45], ["potion_vie_2", 0.05], ["torse_intermediaire_1", 0.03]], desc="Il chasse toujours en meute."),
    "crapouille": mob("Crapouille", 8, "defensif", "#4db6ac", "crapaud", 1.4, 1.0, portee=150, vitesse=60, magie=True,
                      butin=[["bave_crapouille", 0.45], ["potion_mana_2", 0.05], ["sceptre_1", 0.03]], desc="Il crache des bulles magiques."),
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
        "vend": ["potion_vie_1", "potion_mana_1", "potion_vie_2", "potion_mana_2", "parchemin_retour", "parchemin_resurrection"]},
    "marchand_armes": {"label": "Bob l'Enclume", "role": "Marchand d'armes", "ville": "ville_1", "dx": 5, "dy": -3,
        "vend": ["epee_1", "lame_1", "lance_1", "hallebarde_1", "arc_1", "dagues_1", "baton_1", "sceptre_1", "bouclier_1", "epee_2", "arc_2", "baton_2"]},
    "marchand_armures": {"label": "Couturine", "role": "Marchande d'armures", "ville": "ville_1", "dx": 5, "dy": 3,
        "vend": [k for k in OBJ if k.endswith("_1") and OBJ[k]["type"] == "armure" and k != "bouclier_1"]},
    "marchand_bijoux": {"label": "Perlette", "role": "Marchande de bijoux", "ville": "ville_1", "dx": -5, "dy": 3,
        "vend": ["collier_1", "boucles_1", "anneau_1", "elixir_arme_1", "elixir_armure_1", "elixir_bijou_1"]},
    "forgeron": {"label": "Marteau", "role": "Forgeron (réparations)", "ville": "ville_1", "dx": 0, "dy": -6, "repare": True},
    "stockage": {"label": "Coffrin", "role": "Gardien du coffre", "ville": "ville_1", "dx": 0, "dy": 6, "stockage": True},
    "maitre_quetes": {"label": "Sage Plouf", "role": "Maître des quêtes", "ville": "ville_1", "dx": -2, "dy": 0, "quetes": True},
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
        "texte": "Rapporte 5 piquants de piquerat.", "objectif": {"k": "objet", "objet": "piquant", "n": 5},
        "recompense": {"xp": 350, "sp": 80, "or": 120, "objets": [["epee_1", 1]]}},
    "q_potion_auto": {"label": "La potion magique", "type": "programmation", "pnj": "maitre_quetes", "niveau": 3,
        "apres": "q_premier_programme", "texte": "Programme ton Gloupon pour boire une potion tout seul quand sa vie descend sous 40 %.",
        "objectif": {"k": "potion_programme", "n": 1}, "recompense": {"xp": 400, "sp": 120, "or": 150}},
}

out = os.path.join(os.path.dirname(__file__), "..", "rpg", "regles.json")
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "w", encoding="utf8") as f:
    json.dump(R, f, ensure_ascii=False, indent=1)
print("ecrit", out, len(OBJ), "objets", len(R["monstres"]), "monstres")
