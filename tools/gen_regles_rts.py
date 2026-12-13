# Genere data/rts/regles.json (donnees du mode RTS : unites, batiments, technologies).
# On peut aussi modifier directement le JSON : ce script sert seulement de point de depart.
import json, os

RES = {"nourriture": "nourriture", "bois": "bois", "pierre": "pierre", "metal": "métal"}

FAMILIES = {
    "villageois": "Villageois", "batiments": "Bâtiments", "soldats": "Soldats", "cavaliers": "Cavaliers",
    "vehicules": "Véhicules", "navals": "Unités navales", "aeriens": "Unités aériennes",
}


def W(dmg, rng, rate, proj, targets, splash=0):
    return {"dmg": dmg, "range": rng, "rate": rate, "proj": proj, "targets": targets, "splash": splash}


LAND = ["terre"]
LN = ["terre", "mer"]
ALL = ["terre", "mer", "air"]

UNITS = {
    "villageois": dict(label="villageois", family="villageois", domain="terre", hp=40, armor=0, resist=0, speed=60,
                       vision=170, cost={"nourriture": 2}, time=8, pop=1, building="hotel_de_ville",
                       weapons=[W(3, 0, 1.5, "", LAND)], carry=10, gather=1.0, build=1.0, tags=["villageois"]),
    "soldat_epee": dict(label="soldat à l'épée", family="soldats", domain="terre", hp=60, armor=1, resist=0, speed=55,
                        vision=180, cost={"nourriture": 30, "metal": 10}, time=12, pop=1, building="caserne",
                        weapons=[W(7, 0, 1.5, "", LAND)], tags=["epee", "soldat"]),
    "soldat_arc": dict(label="soldat à l'arc", family="soldats", domain="terre", hp=40, armor=0, resist=0, speed=55,
                       vision=200, cost={"nourriture": 20, "bois": 25}, time=12, pop=1, building="caserne",
                       req=["archerie"], weapons=[W(5, 150, 2.0, "fleche", LN)], tags=["arc", "soldat"]),
    "soldat_fusil": dict(label="soldat au fusil", family="soldats", domain="terre", hp=45, armor=0, resist=1, speed=55,
                         vision=200, cost={"nourriture": 40, "metal": 25}, time=14, pop=1, building="caserne",
                         req=["chimie"], weapons=[W(9, 170, 2.0, "balle", ALL)], tags=["fusil", "soldat"]),
    "cavalier_epee": dict(label="cavalier à l'épée", family="cavaliers", domain="terre", hp=110, armor=1, resist=0,
                          speed=95, vision=200, cost={"nourriture": 50, "metal": 30}, time=18, pop=2, building="ecurie",
                          req=["chevalerie"], weapons=[W(9, 0, 1.6, "", LAND)], tags=["epee", "cheval"]),
    "cavalier_arc": dict(label="cavalier à l'arc", family="cavaliers", domain="terre", hp=80, armor=0, resist=1,
                         speed=95, vision=220, cost={"nourriture": 40, "bois": 40}, time=18, pop=2, building="ecurie",
                         req=["chevalerie", "archerie"], weapons=[W(6, 140, 2.0, "fleche", LN)], tags=["arc", "cheval"]),
    "cavalier_fusil": dict(label="cavalier au fusil", family="cavaliers", domain="terre", hp=90, armor=1, resist=1,
                           speed=95, vision=220, cost={"nourriture": 60, "metal": 40}, time=20, pop=2,
                           building="ecurie", req=["chevalerie", "chimie"], weapons=[W(10, 160, 2.0, "balle", ALL)],
                           tags=["fusil", "cheval"]),
    "voiture_fusil": dict(label="voiture au fusil", family="vehicules", domain="terre", hp=150, armor=2, resist=2,
                          speed=110, vision=230, cost={"metal": 80, "bois": 30}, time=22, pop=3, building="garage",
                          req=["mecanique", "chimie"], weapons=[W(10, 170, 1.2, "balle", ALL)],
                          tags=["voiture", "fusil"]),
    "tank_missile": dict(label="tank lance-missiles", family="vehicules", domain="terre", hp=300, armor=4, resist=4,
                         speed=45, vision=240, cost={"metal": 150, "pierre": 50}, time=35, pop=4, building="garage",
                         req=["mecanique", "chimie", "motorisation"], weapons=[W(30, 230, 3.5, "missile", ALL, 30)],
                         tags=["tank", "missile"]),
    "tank_mixte": dict(label="tank missiles et fusil", family="vehicules", domain="terre", hp=350, armor=5, resist=4,
                       speed=40, vision=240, cost={"metal": 200, "pierre": 60}, time=40, pop=4, building="garage",
                       req=["mecanique", "chimie", "motorisation"],
                       weapons=[W(30, 230, 3.5, "missile", ALL, 30), W(8, 170, 1.2, "balle", ALL)],
                       tags=["tank", "missile", "fusil"]),
    "bateau_peche": dict(label="bateau de pêche", family="navals", domain="mer", hp=60, armor=0, resist=0, speed=70,
                         vision=200, cost={"bois": 50}, time=15, pop=2, building="port", req=["navigation"],
                         weapons=[], carry=15, gather=1.0, tags=["bateau"]),
    "bateau_transport": dict(label="bateau de transport", family="navals", domain="mer", hp=120, armor=1, resist=1,
                             speed=80, vision=200, cost={"bois": 100}, time=20, pop=3, building="port",
                             req=["navigation"], weapons=[], capacity=8, tags=["bateau"]),
    "bateau_arc": dict(label="bateau d'archers", family="navals", domain="mer", hp=130, armor=1, resist=1, speed=75,
                       vision=230, cost={"bois": 90, "nourriture": 30}, time=22, pop=4, building="port",
                       req=["navigation", "archerie"], weapons=[W(6, 170, 2.0, "fleche", LN)], tags=["bateau", "arc"]),
    "bateau_fusil": dict(label="bateau au fusil", family="navals", domain="mer", hp=150, armor=1, resist=2, speed=75,
                         vision=230, cost={"bois": 90, "metal": 40}, time=24, pop=4, building="port",
                         req=["navigation", "chimie"], weapons=[W(10, 180, 1.8, "balle", ALL)],
                         tags=["bateau", "fusil"]),
    "navire_missile": dict(label="navire lance-missiles", family="navals", domain="mer", hp=280, armor=3, resist=3,
                           speed=60, vision=260, cost={"bois": 120, "metal": 120}, time=35, pop=4, building="port",
                           req=["navigation", "chimie", "motorisation"],
                           weapons=[W(30, 250, 3.5, "missile", ALL, 30)], tags=["bateau", "missile"]),
    "navire_mixte": dict(label="navire missiles et fusil", family="navals", domain="mer", hp=320, armor=3, resist=3,
                         speed=55, vision=260, cost={"bois": 150, "metal": 160}, time=40, pop=4, building="port",
                         req=["navigation", "chimie", "motorisation"],
                         weapons=[W(30, 250, 3.5, "missile", ALL, 30), W(8, 180, 1.2, "balle", ALL)],
                         tags=["bateau", "missile", "fusil"]),
    "avion_reco": dict(label="avion de reconnaissance", family="aeriens", domain="air", hp=60, armor=0, resist=1,
                       speed=180, vision=380, cost={"metal": 60, "bois": 40}, time=18, pop=3, building="aeroport",
                       req=["aviation"], weapons=[], tags=["avion"]),
    "helicoptere": dict(label="hélicoptère", family="aeriens", domain="air", hp=150, armor=1, resist=2, speed=120,
                        vision=260, cost={"metal": 120, "bois": 30}, time=28, pop=4, building="aeroport",
                        req=["aviation"], weapons=[W(9, 160, 1.0, "balle", ALL)], tags=["avion", "fusil"]),
    "avion_chasse": dict(label="avion de chasse", family="aeriens", domain="air", hp=120, armor=1, resist=2, speed=200,
                         vision=280, cost={"metal": 160}, time=30, pop=5, building="aeroport", req=["aviation"],
                         weapons=[W(20, 200, 2.0, "missile", ["air", "terre"])], tags=["avion", "missile"]),
    "bombardier": dict(label="bombardier", family="aeriens", domain="air", hp=220, armor=2, resist=1, speed=110,
                       vision=240, cost={"metal": 200, "bois": 50}, time=40, pop=6, building="aeroport",
                       req=["aviation"], weapons=[W(60, 40, 3.0, "bombe", LN, 50)], tags=["avion"]),
}

ALL_RES = ["nourriture", "bois", "pierre", "metal"]

BUILDINGS = {
    "hotel_de_ville": dict(label="hôtel de ville", size=3, hp=1500, armor=3, cost={"bois": 250, "pierre": 100}, time=60,
                           pop=5, drop=ALL_RES, produces=["villageois"], vision=260, garrison=10,
                           weapons=[W(4, 190, 2.0, "fleche", LN)],
                           research=["eco_vitesse_1", "eco_vitesse_2", "eco_recolte_1", "eco_recolte_2",
                                     "eco_transport_1", "eco_transport_2", "eco_construction_1", "eco_construction_2"]),
    "maison": dict(label="maison", size=2, hp=400, armor=1, cost={"bois": 30}, time=15, pop=5, vision=120),
    "ferme": dict(label="ferme", size=2, hp=300, armor=0, cost={"bois": 60}, time=15, vision=100, farm=1),
    "caserne": dict(label="caserne", size=3, hp=900, armor=2, cost={"bois": 120}, time=30, vision=160,
                    produces=["soldat_epee", "soldat_arc", "soldat_fusil"]),
    "ecurie": dict(label="écurie", size=3, hp=900, armor=2, cost={"bois": 150}, time=30, vision=160, req=["chevalerie"],
                   produces=["cavalier_epee", "cavalier_arc", "cavalier_fusil"],
                   research=["cheval_vitesse_1", "cheval_vitesse_2", "cheval_armure_1", "cheval_armure_2"]),
    "garage": dict(label="garage", size=3, hp=1000, armor=3, cost={"bois": 100, "pierre": 100, "metal": 100}, time=40,
                   vision=160, req=["mecanique"], produces=["voiture_fusil", "tank_missile", "tank_mixte"]),
    "universite": dict(label="université", size=3, hp=800, armor=2, cost={"bois": 150, "pierre": 50}, time=35,
                       vision=160, research=["archerie", "chevalerie", "mecanique", "chimie", "navigation",
                                             "motorisation", "aerodynamique", "aviation"]),
    "forge": dict(label="forge", size=2, hp=700, armor=2, cost={"bois": 120}, time=25, vision=140, research=[]),
    "armurerie": dict(label="armurerie", size=2, hp=700, armor=2, cost={"bois": 100, "pierre": 50}, time=25,
                      vision=140, research=[]),
    "tour": dict(label="tour de défense", size=1, hp=350, armor=2, cost={"bois": 60}, time=20, vision=230,
                 weapons=[W(5, 190, 2.0, "fleche", LN)], levels=[
                     dict(label="tour en bois", hp=350, armor=2, cost={"bois": 60}, weapons=[W(5, 190, 2.0, "fleche", LN)]),
                     dict(label="tour en pierre", hp=700, armor=4, cost={"pierre": 80},
                          weapons=[W(7, 200, 2.0, "fleche", LN)]),
                     dict(label="tour en pierre au fusil", hp=750, armor=4, cost={"pierre": 40, "metal": 60},
                          req=["chimie"], weapons=[W(11, 210, 1.6, "balle", ALL)]),
                     dict(label="tour en métal au fusil", hp=1200, armor=6, cost={"metal": 120},
                          req=["chimie", "mecanique"], weapons=[W(12, 220, 1.4, "balle", ALL)]),
                     dict(label="tour en métal lance-missiles", hp=1400, armor=7, cost={"metal": 200},
                          req=["chimie", "motorisation"],
                          weapons=[W(30, 260, 3.0, "missile", ALL, 30), W(10, 220, 1.4, "balle", ALL)]),
                 ]),
    "mur": dict(label="mur", size=1, hp=300, armor=4, cost={"bois": 4}, time=4, vision=40, wall=1, levels=[
        dict(label="mur en bois", hp=300, armor=4, cost={"bois": 4}),
        dict(label="mur en bois renforcé", hp=450, armor=5, cost={"bois": 6}),
        dict(label="mur en bois épais", hp=600, armor=6, cost={"bois": 8}),
        dict(label="mur en pierre", hp=900, armor=8, cost={"pierre": 6}),
        dict(label="mur en pierre renforcé", hp=1200, armor=9, cost={"pierre": 8}),
        dict(label="mur en pierre épais", hp=1500, armor=10, cost={"pierre": 10}),
        dict(label="mur en métal", hp=2000, armor=12, cost={"metal": 8}, req=["mecanique"]),
        dict(label="mur en métal renforcé", hp=2600, armor=13, cost={"metal": 10}, req=["mecanique"]),
        dict(label="mur en métal épais", hp=3200, armor=14, cost={"metal": 12}, req=["mecanique"]),
    ]),
    "porte": dict(label="porte", size=1, hp=400, armor=4, cost={"bois": 20}, time=8, vision=60, wall=1, gate=1, levels=[
        dict(label="porte en bois", hp=400, armor=4, cost={"bois": 20}),
        dict(label="porte en bois renforcée", hp=550, armor=5, cost={"bois": 15}),
        dict(label="porte en bois épaisse", hp=700, armor=6, cost={"bois": 15}),
        dict(label="porte en pierre", hp=1000, armor=8, cost={"pierre": 20}),
        dict(label="porte en pierre renforcée", hp=1300, armor=9, cost={"pierre": 15}),
        dict(label="porte en pierre épaisse", hp=1600, armor=10, cost={"pierre": 15}),
        dict(label="porte en métal", hp=2100, armor=12, cost={"metal": 20}, req=["mecanique"]),
        dict(label="porte en métal renforcée", hp=2700, armor=13, cost={"metal": 15}, req=["mecanique"]),
        dict(label="porte en métal épaisse", hp=3300, armor=14, cost={"metal": 15}, req=["mecanique"]),
    ]),
    "scierie": dict(label="scierie", size=2, hp=500, armor=1, cost={"bois": 50}, time=15, vision=120, drop=["bois"]),
    "grenier": dict(label="grenier", size=2, hp=500, armor=1, cost={"bois": 50}, time=15, vision=120,
                    drop=["nourriture"]),
    "camp_minier": dict(label="camp minier", size=2, hp=500, armor=1, cost={"bois": 50}, time=15, vision=120,
                        drop=["pierre", "metal"]),
    "entrepot": dict(label="entrepôt", size=2, hp=700, armor=2, cost={"bois": 120, "pierre": 30}, time=25,
                     vision=120, drop=ALL_RES),
    "port": dict(label="port", size=3, hp=900, armor=2, cost={"bois": 150}, time=30, vision=200, req=["navigation"],
                 shore=1, drop=ALL_RES,
                 produces=["bateau_peche", "bateau_transport", "bateau_arc", "bateau_fusil", "navire_missile",
                           "navire_mixte"]),
    "aeroport": dict(label="aéroport", size=4, hp=1500, armor=3, cost={"bois": 200, "pierre": 150, "metal": 250},
                     time=60, vision=220, req=["mecanique", "chimie", "motorisation", "aerodynamique", "aviation"],
                     produces=["avion_reco", "helicoptere", "avion_chasse", "bombardier"]),
}

TECHS = {
    "archerie": dict(label="archerie", cost={"bois": 100, "nourriture": 50}, time=25,
                     desc="Fabriquer des arcs : débloque les soldats, cavaliers et bateaux à l'arc."),
    "chevalerie": dict(label="chevalerie", cost={"nourriture": 150, "metal": 50}, time=30,
                       desc="Dresser des chevaux : débloque l'écurie et les cavaliers."),
    "mecanique": dict(label="mécanique", cost={"bois": 150, "metal": 100}, time=35,
                      desc="Les engrenages et les moteurs simples : débloque le garage."),
    "chimie": dict(label="chimie", cost={"pierre": 100, "metal": 100}, time=35,
                   desc="La poudre : débloque les armes à feu (fusils)."),
    "navigation": dict(label="navigation", cost={"bois": 150}, time=30,
                       desc="Construire des bateaux : débloque le port."),
    "motorisation": dict(label="motorisation avancée", cost={"metal": 200}, time=40, req=["mecanique"],
                         desc="Des moteurs puissants : débloque les tanks et les missiles."),
    "aerodynamique": dict(label="aérodynamique", cost={"bois": 150, "metal": 150}, time=40, req=["motorisation"],
                          desc="Comprendre l'air qui porte les ailes."),
    "aviation": dict(label="aviation", cost={"metal": 300}, time=50, req=["aerodynamique", "chimie"],
                     desc="Faire voler des machines : débloque l'aéroport."),
}


def levels(prefix, label, n, building, cost_of, effects_of, desc, req=None, extra_req=None):
    for i in range(1, n + 1):
        r = list(req or [])
        if i > 1:
            r.append("%s_%d" % (prefix, i - 1))
        if extra_req and i in extra_req:
            r += extra_req[i]
        TECHS["%s_%d" % (prefix, i)] = dict(label="%s %d" % (label, i), cost=cost_of(i), time=15 + 8 * i, req=r,
                                           effects=effects_of(i), desc=desc, building=building)
        BUILDINGS[building].setdefault("research", []).append("%s_%d" % (prefix, i))


levels("eco_vitesse", "villageois plus rapides", 2, "hotel_de_ville", lambda i: {"nourriture": 60 * i},
       lambda i: [{"tag": "villageois", "stat": "speed", "mul": 1.15}], "Les villageois marchent plus vite.")
levels("eco_recolte", "récolte plus rapide", 2, "hotel_de_ville", lambda i: {"bois": 60 * i, "nourriture": 40 * i},
       lambda i: [{"tag": "villageois", "stat": "gather", "mul": 1.25}], "Les villageois récoltent plus vite.")
levels("eco_transport", "sacs plus grands", 2, "hotel_de_ville", lambda i: {"bois": 80 * i},
       lambda i: [{"tag": "villageois", "stat": "carry", "add": 5}], "Les villageois portent plus de ressources.")
levels("eco_construction", "construction plus rapide", 2, "hotel_de_ville", lambda i: {"bois": 50 * i, "pierre": 30 * i},
       lambda i: [{"tag": "villageois", "stat": "build", "mul": 1.3}], "Les villageois construisent plus vite.")
levels("cheval_vitesse", "chevaux plus rapides", 2, "ecurie", lambda i: {"nourriture": 100 * i},
       lambda i: [{"tag": "cheval", "stat": "speed", "mul": 1.1}], "Les chevaux galopent plus vite.")
levels("cheval_armure", "chevaux protégés", 2, "ecurie", lambda i: {"nourriture": 80 * i, "metal": 40 * i},
       lambda i: [{"tag": "cheval", "stat": "armor", "add": 1}, {"tag": "cheval", "stat": "resist", "add": 1}],
       "Une protection pour les chevaux.")
levels("epee", "épées", 3, "forge", lambda i: {"metal": 60 * i, "bois": 30 * i},
       lambda i: [{"tag": "epee", "stat": "dmg", "add": 2}], "Des épées plus solides font plus de dégâts.")
levels("armure", "armures", 3, "forge", lambda i: {"metal": 70 * i},
       lambda i: [{"tag": "soldat", "stat": "armor", "add": 1}, {"tag": "soldat", "stat": "resist", "add": 1}],
       "Les soldats sont mieux protégés.")
levels("voiture_armure", "voitures blindées", 5, "forge", lambda i: {"metal": 50 * i},
       lambda i: [{"tag": "voiture", "stat": "armor", "add": 1}, {"tag": "voiture", "stat": "resist", "add": 1}],
       "Les voitures résistent mieux.", req=["mecanique"])
levels("voiture_vitesse", "voitures rapides", 5, "forge", lambda i: {"metal": 40 * i, "bois": 20 * i},
       lambda i: [{"tag": "voiture", "stat": "speed", "mul": 1.06}], "Les voitures roulent plus vite.", req=["mecanique"])
levels("tank_armure", "tanks blindés", 5, "forge", lambda i: {"metal": 70 * i},
       lambda i: [{"tag": "tank", "stat": "armor", "add": 1}, {"tag": "tank", "stat": "resist", "add": 1}],
       "Les tanks résistent mieux.", req=["motorisation"])
levels("tank_vitesse", "tanks rapides", 5, "forge", lambda i: {"metal": 60 * i},
       lambda i: [{"tag": "tank", "stat": "speed", "mul": 1.06}], "Les tanks avancent plus vite.", req=["motorisation"])
levels("fleches", "flèches", 3, "armurerie", lambda i: {"bois": 60 * i, "metal": 20 * i},
       lambda i: [{"proj": "fleche", "stat": "dmg", "add": 1}], "Des flèches plus pointues.", req=["archerie"])
levels("balles", "balles", 3, "armurerie", lambda i: {"metal": 70 * i},
       lambda i: [{"proj": "balle", "stat": "dmg", "add": 2}], "Des balles plus efficaces.", req=["chimie"])
TECHS["missiles_1"] = dict(label="missiles puissants", cost={"metal": 150}, time=30, req=["chimie", "motorisation"],
                           effects=[{"proj": "missile", "stat": "dmg", "add": 5}], building="armurerie",
                           desc="Les missiles font plus de dégâts.")
TECHS["missiles_2"] = dict(label="missiles à tête chercheuse", cost={"metal": 200}, time=40, req=["missiles_1"],
                           effects=[{"proj": "missile", "flag": "homing"}], building="armurerie",
                           desc="Les missiles suivent leur cible.")
TECHS["missiles_3"] = dict(label="triple missiles", cost={"metal": 250, "pierre": 100}, time=50, req=["missiles_2"],
                           effects=[{"proj": "missile", "flag": "triple"}], building="armurerie",
                           desc="Chaque tir envoie trois missiles à tête chercheuse.")
BUILDINGS["armurerie"]["research"] += ["missiles_1", "missiles_2", "missiles_3"]
for t in TECHS.values():
    t.setdefault("req", [])
    t.setdefault("effects", [])
    t.setdefault("building", "universite")

RESOURCES_NODES = {
    "arbre": dict(label="arbre", res="bois", amount=100, radius=14, domain="terre"),
    "buisson": dict(label="buisson à baies", res="nourriture", amount=80, radius=12, domain="terre"),
    "poisson": dict(label="banc de poissons", res="nourriture", amount=200, radius=14, domain="mer"),
    "carriere": dict(label="carrière de pierre", res="pierre", amount=300, radius=18, domain="terre"),
    "mine": dict(label="mine de métal", res="metal", amount=300, radius=18, domain="terre"),
}

rules = {
    "version": 1,
    "tile": 32,
    "resources": RES,
    "families": FAMILIES,
    "units": UNITS,
    "buildings": BUILDINGS,
    "techs": TECHS,
    "nodes": RESOURCES_NODES,
    "farm_rate": 0.6,
    "gather_rate": 0.8,
    "projectiles": {"fleche": {"speed": 420}, "balle": {"speed": 700}, "missile": {"speed": 320}, "bombe": {"speed": 200}},
    "biomes": {
        "plaine": {"label": "plaine", "ground": "7cb342", "ground2": "8bc34a", "mountain": "8d6e63", "water": "4fc3f7",
                   "trees": 1.0, "bushes": 1.0},
        "foret": {"label": "forêt", "ground": "558b2f", "ground2": "689f38", "mountain": "6d4c41", "water": "4fc3f7",
                  "trees": 2.0, "bushes": 1.2},
        "desert": {"label": "désert", "ground": "e6c27a", "ground2": "edd28f", "mountain": "a1887f", "water": "4dd0e1",
                   "trees": 0.3, "bushes": 0.5},
        "neige": {"label": "neige", "ground": "eceff1", "ground2": "f5f7f8", "mountain": "90a4ae", "water": "81d4fa",
                  "trees": 0.8, "bushes": 0.4},
        "volcan": {"label": "volcanique", "ground": "5d4037", "ground2": "6d4c41", "mountain": "3e2723", "water": "ff7043",
                   "trees": 0.4, "bushes": 0.4},
    },
    "defaults": {"start": {"bois": 100, "nourriture": 0, "pierre": 0, "metal": 0}, "pop_max": 200,
                 "victory": "batiments", "time_limit": 0, "speed": 1.0},
}

out = os.path.join(os.path.dirname(__file__), "..", "rts", "regles.json")
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "w", encoding="utf-8") as f:
    json.dump(rules, f, ensure_ascii=False, indent=1)
print("ok", len(UNITS), "unites", len(BUILDINGS), "batiments", len(TECHS), "technologies")
