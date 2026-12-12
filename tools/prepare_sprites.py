"""Prepare les planches de sprites pour le jeu (a relancer si les images changent).

    python tools/prepare_sprites.py

- gloupon_spritesheet.png : deja propre (grille 8 x 4 de 192 px) -> copiee telle quelle.
- Planche de sprites du mecha herisson anime.png : le fond contient du "bruit" semi-transparent.
  On garde les pixels bien opaques, on detecte chaque personnage, et on range les images
  dans une grille reguliere de 192 x 192 (une ligne par animation).
"""
import os
import shutil
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sprites")
CELL = 192

# Lignes de la planche du mecha, de haut en bas
MECHA_ROWS = ["marche", "course", "marche2", "saut", "tir_bouclier"]


def prepare_gloupon():
    src = os.path.join(ROOT, "gloupon_spritesheet.png")
    shutil.copyfile(src, os.path.join(OUT, "gloupon.png"))
    print("gloupon.png : 8 x 4 images de 192 px (marche, course, saut, repos)")


def prepare_mecha():
    src = os.path.join(ROOT, "Planche de sprites du mécha hérisson animé.png")
    im = np.array(Image.open(src).convert("RGBA"))
    alpha = im[:, :, 3].astype(int)
    mask = alpha >= 200
    # on regroupe les morceaux proches (antenne, poussiere) avec le personnage
    grown = ndimage.binary_dilation(mask, iterations=5)
    labels, n = ndimage.label(grown)
    objs = ndimage.find_objects(labels)
    sprites = []
    for i, sl in enumerate(objs):
        area = int((labels[sl] == i + 1).sum())
        h = sl[0].stop - sl[0].start
        w = sl[1].stop - sl[1].start
        if area < 4000 or h < 60 or w < 60:
            continue
        cy = (sl[0].start + sl[0].stop) / 2
        cx = (sl[1].start + sl[1].stop) / 2
        sprites.append((cy, cx, sl, i + 1))
    # regroupement par ligne
    sprites.sort(key=lambda s: s[0])
    rows = []
    for s in sprites:
        if rows and abs(s[0] - rows[-1][-1][0]) < 60:
            rows[-1].append(s)
        else:
            rows.append([s])
    for r in rows:
        r.sort(key=lambda s: s[1])
    print("mecha : %d lignes : %s" % (len(rows), [len(r) for r in rows]))
    ncols = max(len(r) for r in rows)
    sheet = Image.new("RGBA", (ncols * CELL, len(rows) * CELL), (0, 0, 0, 0))
    clean = im.copy()
    clean[:, :, 3] = np.where(mask, 255, 0).astype(np.uint8)
    # bords adoucis : on garde un peu d'alpha intermediaire
    soft = np.clip((alpha - 150) * 255 // 100, 0, 255).astype(np.uint8)
    clean[:, :, 3] = soft
    clean_img = Image.fromarray(clean)
    # meme echelle pour tout le monde : la plus grande image tient dans la case
    maxdim = max(max(s[2][0].stop - s[2][0].start, s[2][1].stop - s[2][1].start) for s in sprites)
    scale = (CELL - 8) / maxdim
    for ri, r in enumerate(rows):
        for ci, s in enumerate(r):
            sl, lab = s[2], s[3]
            box = (sl[1].start, sl[0].start, sl[1].stop, sl[0].stop)
            crop = np.array(clean_img.crop(box))
            keep = labels[sl] == lab
            crop[:, :, 3] = np.where(keep, crop[:, :, 3], 0)
            c = Image.fromarray(crop)
            c = c.resize((max(1, int(c.width * scale)), max(1, int(c.height * scale))), Image.LANCZOS)
            # aligne les pieds en bas de la case, centre horizontalement
            x = ci * CELL + (CELL - c.width) // 2
            y = ri * CELL + CELL - 4 - c.height
            sheet.alpha_composite(c, (x, y))
    sheet.save(os.path.join(OUT, "mecha.png"))
    with open(os.path.join(OUT, "mecha_frames.txt"), "w", encoding="utf-8") as f:
        for ri, r in enumerate(rows):
            name = MECHA_ROWS[ri] if ri < len(MECHA_ROWS) else "ligne%d" % ri
            f.write("%s %d\n" % (name, len(r)))
    print("mecha.png : %d x %d cases de %d px" % (ncols, len(rows), CELL))


def prepare_portrait():
    src = os.path.join(ROOT, "Fiche de personnage du gloupon.png")
    im = np.array(Image.open(src).convert("RGBA")).astype(int)
    # fond creme uni -> transparent (remplissage depuis les bords)
    bg = im[0, 0, :3]
    diff = np.abs(im[:, :, :3] - bg).sum(axis=2)
    near = diff < 30
    labels, _ = ndimage.label(near)
    border = set(np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))) - {0}
    bgmask = np.isin(labels, list(border))
    im[:, :, 3] = np.where(bgmask, 0, 255)
    Image.fromarray(im.astype(np.uint8)).save(os.path.join(OUT, "gloupon_portrait.png"))
    print("gloupon_portrait.png : fond retire")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    prepare_gloupon()
    prepare_mecha()
    prepare_portrait()
    sys.exit(0)
