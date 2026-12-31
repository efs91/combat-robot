"""Batiments des villes pour la vue 2D, photographies dans Rare Earth Road Online (la scene 3D est seulement lue).

    python tools/batiments_2d.py [ville_1 ville_2 ...]     (sans rien : toutes)
    python tools/batiments_2d.py stands                    (seulement les stands du marche des joueurs)

Ecrit assets/rpg/batiments/<ville>/*.webp et rpg/batiments.json (place de chaque image, en cases de la carte).
Le dossier du projet 3D : a cote de celui-ci, ou la variable RERO. A relancer si une ville change en 3D, puis : Godot --headless --path . --import
"""
import json, os, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageFilter

ICI = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
RERO = os.environ.get("RERO", os.path.join(ICI, "..", "Rare-Earth-Road-Online"))
VILLES = sys.argv[1:] or ["ville_%d" % i for i in range(1, 8)]
GODOT = os.environ.get("GODOT", "C:/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe")
CASE = 64      # pixels par case dans les images (le plus gros zoom du jeu)
MARGE = 24     # place pour l'ombre
PETIT = 48     # les maisons des grandes villes (72 chacune) : un peu moins fines, sinon trop lourdes sur le web
TAILLES = [1.1, 1.15, 1.2, 1.25, 1.3]   # et un peu plus grandes que nature : leurs obstacles depassent les murs
SORTIE = os.path.join(ICI, "assets", "rpg", "batiments")
IMPORT = '''[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=1
compress/lossy_quality=0.85
mipmaps/generate=true
process/fix_alpha_border=true
detect_3d/compress_to=0
'''


def agrandir(p, k):
    """Agrandit une photo autour de son pied (milieu en largeur, ligne du sol en hauteur)."""
    cx, sol = p["corps"][0] + p["corps"][2] / 2, p["sol"]
    p["x"], p["y"] = cx + (p["x"] - cx) * k, sol + (p["y"] - sol) * k
    p["l"], p["h"] = p["l"] * k, p["h"] * k
    b = p["corps"]
    p["corps"] = [cx + (b[0] - cx) * k, sol + (b[1] - sol) * k, b[2] * k, b[3] * k]
    for c in ("x", "y", "l", "h"):
        p[c] = round(p[c], 3)
    p["corps"] = [round(v, 3) for v in p["corps"]]


def image(tmp, ville, photo, centre):
    src = Image.open(os.path.join(tmp, ville, photo["nom"] + ".png")).convert("RGBA")
    if src.getbbox() is None:
        sys.exit("photo vide : %s %s" % (ville, photo["nom"]))
    plat = photo["genre"] == "mare"   # au sol : pas d'ombre portee
    w, h = src.width + 2 * MARGE, src.height + 2 * MARGE
    corps = Image.new("RGBA", (w, h))
    corps.paste(src, (MARGE, MARGE))
    alpha = Image.new("L", (w, h))
    alpha.paste(src.getchannel("A").point(lambda a: int(a * (0 if plat else 0.42))), (MARGE + 14, MARGE + 16))
    ombre = Image.new("RGBA", (w, h), (25, 18, 12, 0))
    ombre.putalpha(alpha.filter(ImageFilter.GaussianBlur(6)))
    im = Image.alpha_composite(ombre, corps)
    bb = im.getbbox()
    plein = corps.getbbox()
    im = im.crop(bb)
    nom = photo["nom"] + ".webp"
    fichier = os.path.join(SORTIE, ville, nom)
    taille = im.size
    if photo["genre"] == "maison":
        im = im.resize((round(im.width * PETIT / CASE), round(im.height * PETIT / CASE)), Image.LANCZOS)
    im.save(fichier, quality=95, method=5)
    if not os.path.exists(fichier + ".import"):
        with open(fichier + ".import", "w", newline="\n") as f:
            f.write(IMPORT)
    # metres -> cases (2 m), le centre de la ville est au milieu de sa case
    x0 = centre[0] + 0.5 + photo["x"] / 2 - MARGE / CASE
    y0 = centre[1] + 0.5 + photo["y"] / 2 - MARGE / CASE
    r = lambda v: round(v, 3)
    out = {"image": "%s/%s" % (ville, nom), "x": r(x0 + bb[0] / CASE), "y": r(y0 + bb[1] / CASE),
           "l": r(taille[0] / CASE), "h": r(taille[1] / CASE), "sol": r(centre[1] + 0.5 + photo["z"] / 2),
           # le batiment sans son ombre : derriere, on le rend transparent
           "corps": [r(x0 + plein[0] / CASE), r(y0 + plein[1] / CASE), r((plein[2] - plein[0]) / CASE), r((plein[3] - plein[1]) / CASE)]}
    if "boutique" in photo:
        out["boutique"] = photo["boutique"]
    if plat:
        out["plat"] = 1
    return out


def silhouette(p):
    P = 16
    a = Image.open(os.path.join(SORTIE, p["image"])).convert("RGBA").getchannel("A")
    return a.resize((max(1, round(p["l"] * P)), max(1, round(p["h"] * P)))).point(lambda v: 255 if v > 150 else 0)


def couverte(a, p, c):
    """Part de la case c cachee par la photo p, de silhouette a."""
    P = 16
    x, y = round((c[0] - p["x"]) * P), round((c[1] - p["y"]) * P)
    return a.crop((x, y, x + P, y + P)).histogram()[255] / P / P


def ajuster(photos, cases):
    """Taille de chaque maison pour cacher son obstacle ; une case encore vide recoit une jardiniere (4e valeur)."""
    maisons = [p for p in photos if "/maison_" in p["image"]]
    pied = lambda p: (p["corps"][0] + p["corps"][2] / 2, p["sol"])
    a_elle = {id(p): [] for p in maisons}
    for c in cases:
        if c[2] != 2 and maisons:
            d, p = min((((pied(q)[0] - c[0] - 0.5) ** 2 + (pied(q)[1] - c[1] - 0.5) ** 2, i) for i, q in enumerate(maisons)))
            if d < 20:
                a_elle[id(maisons[p])].append(c)

    def une(p):
        base = {k: (list(v) if isinstance(v, list) else v) for k, v in p.items()}
        for k in TAILLES:
            p.update({n: (list(v) if isinstance(v, list) else v) for n, v in base.items()})
            agrandir(p, k)
            a = silhouette(p)
            if all(couverte(a, p, c) >= 0.12 for c in a_elle[id(p)]):
                break
    with ThreadPoolExecutor(8) as pool:
        list(pool.map(une, maisons))
        formes = list(pool.map(silhouette, photos))
    vides = 0
    for c in cases:
        del c[3:]
        if c[2] == 2:
            continue
        if sum(couverte(a, p, c) for a, p in zip(formes, photos) if p["x"] < c[0] + 1 and p["x"] + p["l"] > c[0]
               and p["y"] < c[1] + 1 and p["y"] + p["h"] > c[1] and "plat" not in p) < 0.12:
            c.append(1)
            vides += 1
    return vides


def photographier(tmp, villes):
    subprocess.run([GODOT, "--path", RERO, "--screen", "1", "--resolution", "200x120", "--audio-driver", "Dummy",
                    "-s", os.path.join(ICI, "tools", "batiments_2d.gd").replace("\\", "/"), "--", tmp.replace("\\", "/")] + villes, check=True)


def les_stands(tmp, tout):
    """Le stand du marche, le meme partout : une photo par ville, ajoutee (ou refaite) sans toucher aux autres."""
    os.makedirs(os.path.join(SORTIE, "stands"), exist_ok=True)
    for ville, info in json.load(open(os.path.join(tmp, "stands", "info.json"), encoding="utf8")).items():
        photo = image(tmp, "stands", info["photo"], info["centre"])
        photos = [p for p in tout[ville]["photos"] if not p["image"].startswith("stands/")] + [photo]
        tout[ville]["photos"] = sorted(photos, key=lambda p: p["sol"])
    print("stands du marche : fait")


def les_villes(tmp, tout):
    with ThreadPoolExecutor(2) as pool:   # deux moteurs a la fois, pas plus : la carte graphique sert aussi a autre chose
        list(pool.map(lambda v: photographier(tmp, v), [v for v in (VILLES[::2], VILLES[1::2], ["stands"]) if v]))
    for ville in VILLES:
        info = json.load(open(os.path.join(tmp, ville, "info.json"), encoding="utf8"))
        os.makedirs(os.path.join(SORTIE, ville), exist_ok=True)
        with ThreadPoolExecutor(8) as pool:
            photos = list(pool.map(lambda p: image(tmp, ville, p, info["centre"]), info["photos"]))
        photos.sort(key=lambda p: p["sol"])
        jardinieres = ajuster(photos, info["cases"])
        tout[ville] = {"photos": photos, "cases": info["cases"]}
        d = os.path.join(SORTIE, ville)
        print(ville, len(photos), "images,", round(sum(os.path.getsize(os.path.join(d, n)) for n in os.listdir(d)) / 1e6, 2), "Mo,", jardinieres, "jardinieres")


if __name__ == "__main__":
    plan = os.path.join(ICI, "rpg", "batiments.json")
    tout = json.load(open(plan, encoding="utf8")) if os.path.exists(plan) else {}
    tmp = tempfile.mkdtemp()
    try:
        if VILLES == ["stands"]:
            photographier(tmp, VILLES)
        else:
            les_villes(tmp, tout)
        if os.path.exists(os.path.join(tmp, "stands", "info.json")):   # absent : le modele n'est pas encore la
            les_stands(tmp, tout)
        with open(plan, "w", encoding="utf8", newline="\n") as f:
            json.dump(dict(sorted(tout.items())), f, ensure_ascii=False, separators=(",", ":"))
    finally:
        shutil.rmtree(tmp)
