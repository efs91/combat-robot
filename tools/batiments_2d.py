"""Batiments des villes pour la vue 2D, photographies dans Rare Earth Road Online (la scene 3D est seulement lue).

    python tools/batiments_2d.py [dossier de Rare-Earth-Road-Online]

Ecrit assets/rpg/batiments/ville_1/*.webp et rpg/batiments.json (place de chaque image, en cases de la carte).
A relancer si Gloupville change en 3D, puis : Godot --headless --path . --import
"""
import json, os, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageFilter

ICI = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
RERO = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ICI, "..", "Rare-Earth-Road-Online")
GODOT = os.environ.get("GODOT", "C:/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe")
CASE = 64      # pixels par case dans les images (le plus gros zoom du jeu)
MARGE = 24     # place pour l'ombre
VILLE = "ville_1"
SORTIE = os.path.join(ICI, "assets", "rpg", "batiments", VILLE)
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


def image(tmp, photo, centre):
    src = Image.open(os.path.join(tmp, photo["nom"] + ".png")).convert("RGBA")
    w, h = src.width + 2 * MARGE, src.height + 2 * MARGE
    corps = Image.new("RGBA", (w, h))
    corps.paste(src, (MARGE, MARGE))
    alpha = Image.new("L", (w, h))
    alpha.paste(src.getchannel("A").point(lambda a: int(a * 0.42)), (MARGE + 14, MARGE + 16))
    ombre = Image.new("RGBA", (w, h), (25, 18, 12, 0))
    ombre.putalpha(alpha.filter(ImageFilter.GaussianBlur(6)))
    im = Image.alpha_composite(ombre, corps)
    bb = im.getbbox()
    plein = corps.getbbox()
    im = im.crop(bb)
    nom = photo["nom"] + ".webp"
    im.save(os.path.join(SORTIE, nom), quality=95, method=5)
    if not os.path.exists(os.path.join(SORTIE, nom + ".import")):
        with open(os.path.join(SORTIE, nom + ".import"), "w", newline="\n") as f:
            f.write(IMPORT)
    # metres -> cases (2 m), le centre de la ville est au milieu de sa case
    x0 = centre[0] + 0.5 + photo["x"] / 2 - MARGE / CASE
    y0 = centre[1] + 0.5 + photo["y"] / 2 - MARGE / CASE
    r = lambda v: round(v, 3)
    out = {"image": "%s/%s" % (VILLE, nom), "x": r(x0 + bb[0] / CASE), "y": r(y0 + bb[1] / CASE),
           "l": r(im.width / CASE), "h": r(im.height / CASE), "sol": r(centre[1] + 0.5 + photo["z"] / 2),
           # le batiment sans son ombre : derriere, on le rend transparent
           "corps": [r(x0 + plein[0] / CASE), r(y0 + plein[1] / CASE), r((plein[2] - plein[0]) / CASE), r((plein[3] - plein[1]) / CASE)]}
    if "boutique" in photo:
        out["boutique"] = photo["boutique"]
    return out


tmp = tempfile.mkdtemp()
try:
    subprocess.run([GODOT, "--path", RERO, "--screen", "1", "--resolution", "200x120", "--audio-driver", "Dummy",
                    "-s", os.path.join(ICI, "tools", "batiments_2d.gd").replace("\\", "/"), "--", tmp.replace("\\", "/")], check=True)
    info = json.load(open(os.path.join(tmp, "info.json"), encoding="utf8"))
    os.makedirs(SORTIE, exist_ok=True)
    with ThreadPoolExecutor(8) as pool:
        photos = list(pool.map(lambda p: image(tmp, p, info["centre"]), info["photos"]))
    photos.sort(key=lambda p: p["sol"])
    with open(os.path.join(ICI, "rpg", "batiments.json"), "w", encoding="utf8", newline="\n") as f:
        json.dump({VILLE: {"photos": photos, "cases": info["cases"]}}, f, ensure_ascii=False, separators=(",", ":"))
    print(len(photos), "images,", round(sum(os.path.getsize(os.path.join(SORTIE, n)) for n in os.listdir(SORTIE)) / 1e6, 2), "Mo")
finally:
    shutil.rmtree(tmp)
