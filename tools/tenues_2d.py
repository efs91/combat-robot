"""Tenues de metier portees (marchand, chasseur, voleur), placees sur toutes les poses du Gloupon :

    python tools/tenues_2d.py [dossier d'apercu]

Un seul dessin par vetement et par vue suffit : tools/tenues/<metier>_<piece>_<vue>.png.
Les armures simples (assets/rpg/porte/<piece>_legere.png) sont deja calees sur chaque pose : on retrouve
de combien leur dessin a bouge et tourne dans chaque case, et le vetement de metier suit le meme mouvement.
Ecrit assets/rpg/porte/tenue_<metier>_<piece>[_directions].png.
"""
import math, os, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image
from scipy import fft, ndimage

ICI = os.path.dirname(os.path.abspath(__file__))
RACINE = os.path.dirname(ICI)
PORTE = os.path.join(RACINE, "assets/rpg/porte")
N = 192
METIERS = ("marchand", "chasseur", "voleur")
VUES = ("face", "dos", "face34", "dos34")
# (largeur en pixels, decalage x, decalage y) du vetement, par rapport au centre de l'armure simple
TORSE = {
    "marchand": {"profil": (40, 0, 1), "face": (44, 0, 8), "dos": (47, 0, 3), "face34": (46, 0, 3), "dos34": (44, 0, 3)},
    "chasseur": {"profil": (40, 0, 7), "face": (54, 0, 7), "dos": (54, 0, 7), "face34": (50, 0, 7), "dos34": (40, 0, 7)},
    "voleur": {"profil": (39, 0, 2), "face": (47, 0, 3), "dos": (47, 0, 3), "face34": (44, 0, 3), "dos34": (42, 0, 3)},
}
# coiffe : (largeur / largeur du bonnet simple, decalage x, decalage y depuis le haut du bonnet)
CASQUE = {
    "marchand": {"profil": (1.08, -4, -22), "face": (1.12, 0, -16), "dos": (1.15, 3, -14), "face34": (1.15, 2, -16), "dos34": (1.05, 0, -6)},
    "chasseur": {"profil": (1.1, -9, -5), "face": (1.2, 0, -7), "dos": (1.16, 0, -5), "face34": (1.16, -1, -7), "dos34": (1.16, 0, -5)},
    "voleur": {"profil": (1.16, -4, -6), "face": (1.16, 0, -13), "dos": (1.14, 0, -6), "face34": (1.16, -1, -9), "dos34": (1.14, 0, -6)},
}
BOTTE = {"marchand": 21, "chasseur": 21, "voleur": 20}   # largeur d'une botte
CUIR = {"marchand": (128, 74, 40), "chasseur": (104, 72, 52), "voleur": (52, 48, 52)}
TASSE = {"marchand": 0.74, "chasseur": 0.8, "voleur": 0.8}      # le Gloupon a les jambes courtes
TISSU = {"marchand": (206, 132, 44), "chasseur": (62, 78, 108), "voleur": (52, 48, 52)}
JAMBE = {"marchand": (214, 138, 40), "chasseur": (62, 84, 122), "voleur": (58, 54, 58)}


def ouvre(p):
    return np.array(Image.open(p).convert("RGBA")).astype(np.float32)


def case(a, c, l):
    return a[l * N:l * N + N, c * N:c * N + N]


def masque(a):
    return a[..., 3] > 60


def tourne(a, deg):
    """Rotation autour du centre de la case (sens horaire a l'ecran)."""
    return np.array(Image.fromarray(a.clip(0, 255).astype(np.uint8)).rotate(-deg, resample=Image.BICUBIC)).astype(np.float32)


def centre(a):
    y, x = np.nonzero(masque(a))
    return (x.min() + x.max()) / 2, (y.min() + y.max()) / 2


def au_milieu(a):
    cx, cy = centre(a)
    dx, dy = round(N / 2 - cx), round(N / 2 - cy)
    return np.roll(a, (dy, dx), (0, 1))


def cherche(modele, cible, angles):
    """Rotation et place du modele (centre dans sa case) dans la cible : (erreur, angle, x, y)."""
    F = fft.rfft2
    c = np.dstack([cible[..., :3] * (cible[..., 3:] / 255), cible[..., 3:] * 1.5])
    Fc = [F(c[..., k]) for k in range(4)]
    Fc2 = F((c ** 2).sum(2))
    best = (1e30, 0, 0, 0)
    for ang in angles:
        t = tourne(modele, ang)
        m = (t[..., 3] > 128).astype(np.float32)
        t = np.dstack([t[..., :3], t[..., 3:] * 1.5]) * m[..., None]
        e = fft.irfft2(Fc2 * np.conj(F(m)) - 2 * sum(Fc[k] * np.conj(F(t[..., k])) for k in range(4)), (N, N)) + (t ** 2).sum()
        i = int(e.argmin())
        if e.flat[i] / m.sum() < best[0]:
            dy, dx = divmod(i, N)
            best = (float(e.flat[i] / m.sum()), ang, (dx + N // 2) % N - N // 2, (dy + N // 2) % N - N // 2)
    return best


def recale(modele, cible, large=66):
    b = cherche(modele, cible, range(-large, large + 1, 6))
    return cherche(modele, cible, np.arange(b[1] - 5, b[1] + 5.1, 1.0))


def pose(vet, larg, cx, cy, ang=0.0, pivot=None, miroir=False, tasse=1.0):
    """Calque N x N avec le vetement (image PIL) centre en (cx, cy), tourne autour du pivot. Suréchantillonne x4."""
    k, marge = 4, 48       # la marge evite de couper ce qui deborde avant de tourner
    larg_t = N + 2 * marge; cx += marge; cy += marge
    pivot = (pivot[0] + marge, pivot[1] + marge) if pivot else (cx, cy)
    w = max(1, round(larg * k)); h = max(1, round(vet.height * w * tasse / vet.width))
    v = vet.transpose(Image.FLIP_LEFT_RIGHT) if miroir else vet
    pm = np.array(v.convert("RGBA")).astype(np.float32); pm[..., :3] *= pm[..., 3:] / 255   # bords propres
    v = Image.fromarray(pm.round().astype(np.uint8)).resize((w, h), Image.LANCZOS)
    out = Image.new("RGBA", (larg_t * k, larg_t * k))
    out.paste(v, (round(cx * k - w / 2), round(cy * k - h / 2)))
    if ang:
        px, py = pivot
        out = out.rotate(-ang, resample=Image.BICUBIC, center=(px * k, py * k))
    return out.resize((larg_t, larg_t), Image.BOX).crop((marge, marge, marge + N, marge + N))


def demult(im):
    a = np.array(im).astype(np.float32)
    al = np.maximum(a[..., 3:], 1)
    a[..., :3] = (a[..., :3] * 255 / al).clip(0, 255)
    a[a[..., 3] < 8] = 0
    return a


def dessus(bas, haut):
    a = haut[..., 3:] / 255; b = bas[..., 3:] / 255
    o = a + b * (1 - a)
    rgb = (haut[..., :3] * a + bas[..., :3] * b * (1 - a)) / np.maximum(o, 1e-6)
    return np.dstack([rgb, o * 255])


def vet(metier, piece, vue):
    return Image.open(os.path.join(ICI, "tenues", "%s_%s_%s.png" % (metier, piece, vue))).convert("RGBA")


def une_botte(metier, vue):
    im = vet(metier, "bottes", vue)
    if vue == "profil" and metier != "marchand":
        return im
    a = np.array(im); h, w = a.shape[:2]
    a[:, round(w * (0.64 if vue == "profil" else 0.5)):] = 0
    im = Image.fromarray(a)
    return im.crop(im.getbbox())


def morceaux(a):
    """Les deux bottes d'une case ou elles sont separees, de gauche a droite."""
    lab, n = ndimage.label(masque(a), np.ones((3, 3)))
    t = sorted(range(1, n + 1), key=lambda i: -(lab == i).sum())[:2]
    r = [np.where(ndimage.binary_dilation(lab == i)[..., None], a, 0) for i in t]
    return sorted(r, key=lambda m: centre(m)[0])


def deux_pieds(bm, cible):
    """Place et angle de chaque botte : un pied ne peut pas prendre la place de l'autre."""
    mod = [au_milieu(b) for b in bm]
    r = morceaux(cible)
    choix = []
    if len(r) == 2:
        for o in ((0, 1), (1, 0)):
            choix.append([recale(mod[i], r[o[i]], 78) for i in (0, 1)])
    else:           # bottes collees : la premiere trouvee est effacee avant de chercher l'autre
        for un in (0, 1):
            a = recale(mod[un], cible, 78)
            m = np.roll(masque(tourne(mod[un], a[1])), (a[3], a[2]), (0, 1))
            b = recale(mod[1 - un], np.where(m[..., None], 0, cible), 78)
            choix.append([a, b] if un == 0 else [b, a])
    return min(choix, key=lambda q: q[0][0] + q[1][0])


def reperes(x):
    """Mouvement de l'armure simple dans une case : (haut, pantalon, bottes)."""
    suf, c, l = x
    ref = {p: ouvre(os.path.join(PORTE, p + "_legere" + suf + ".png")) for p in ("torse", "pantalon", "bottes")}
    mc, ml = (c, 2) if suf else (0, 3)       # pose de repos, droite
    if (c, l) == (0, 2) and not suf:   # corps etire : l'armure simple y est posee trop bas
        cx, cy = centre(case(ref["torse"], c, l)); rt = (0, 0, cx - N / 2, cy - N / 2 - 9)
    else:
        rt = recale(au_milieu(case(ref["torse"], mc, ml)), case(ref["torse"], c, l))
    rp = recale(au_milieu(case(ref["pantalon"], mc, ml)), case(ref["pantalon"], c, l))
    bm = morceaux(case(ref["bottes"], c, 3) if suf and c < 2 else case(ref["bottes"], c, 0) if suf else case(ref["bottes"], 0, 3))
    return rt, rp, bm, deux_pieds(bm, case(ref["bottes"], c, l))


def planche(suf, mvt):
    nc = 4 if suf else 8
    cases = [(c, l) for l in range(4) for c in range(nc) if suf or l < 3 or c < 4]
    ref = {p: ouvre(os.path.join(PORTE, p + "_legere" + suf + ".png")) for p in ("casque", "torse", "pantalon", "bottes")}
    corps = ouvre(os.path.join(RACINE, "assets/sprites/gloupon%s.png" % suf))
    out = {(m, p): np.zeros((4 * N, nc * N, 4), np.float32) for m in METIERS for p in ref}
    pire = 0
    for c, l in cases:
        vue = VUES[c] if suf else "profil"
        co = case(corps, c, l)
        rt, rp, bm, pieds = mvt[(suf, c, l)]
        pire = max(pire, rt[0], rp[0], *(q[0] for q in pieds))
        ca = case(ref["casque"], c, l); y, x = np.nonzero(masque(ca)); cg, cd, ch = x.min(), x.max() + 1, y.min()
        for m in METIERS:
            # --- coiffe : la tete reste droite, on suit sa place et sa taille
            r, dx, dy = CASQUE[m][vue]
            v = vet(m, "casque", vue); w = (cd - cg) * r; h = v.height * w / v.width
            k = {"casque": demult(pose(v, w, (cg + cd) / 2 + dx, ch + dy + h / 2))}
            # --- haut
            w, dx, dy = TORSE[m][vue]
            piv = (N / 2 + rt[2], N / 2 + rt[3])
            k["torse"] = demult(pose(vet(m, "torse", vue), w, piv[0] + dx, piv[1] + dy, rt[1], piv))
            if m != "marchand":      # le col ne doit pas se voir dans l'ouverture de la capuche
                h = masque(k["casque"])
                trou = np.logical_or.accumulate(h, 0) & np.logical_or.accumulate(h[::-1], 0)[::-1] & ~h
                if vue == "profil":
                    trou |= ~h & (np.mgrid[0:N, 0:N][0] < h.any(1).nonzero()[0].max())
                k["torse"][trou] = 0
            k["torse"][masque(co).any(1).nonzero()[0].max() + 2:] = 0      # rien sous le sol
            # --- pantalon : les jambes du corps, teintes, et la ceinture dessinee par-dessus
            px, py, a = N / 2 + rp[2], N / 2 + rp[3], math.radians(rp[1])
            Y, X = np.mgrid[0:N, 0:N]
            bas = -(X - px) * math.sin(a) + (Y - py) * math.cos(a)     # distance sous la ceinture
            cote = (X - px) * math.cos(a) + (Y - py) * math.sin(a)     # ecart a l'axe du corps
            jam = (bas > 1) & (np.abs(cote) < 13 + np.maximum(0, bas - 6) * 1.5)      # pas les mains
            if l == 1 and not suf:       # course : jambe lancee en arriere
                jam |= (cote < -13) & (bas > -16) & (X < px - 8) & (Y > py - 10)
            jam &= masque(co)
            lum = co[..., :3].mean(2, keepdims=True) / 225
            pied = ndimage.binary_dilation(masque(case(ref["bottes"], c, l)), iterations=6) & masque(co)
            jam &= ~pied
            fond = np.dstack([(np.array(CUIR[m], np.float32) * lum ** 1.3).clip(0, 255), co[..., 3:]])
            fond = np.where(pied[..., None], fond, 0)
            teint = np.dstack([(np.array(JAMBE[m], np.float32) * lum ** 1.3).clip(0, 255), co[..., 3:]])
            teint = np.where(jam[..., None], teint, 0)
            rm = masque(case(ref["pantalon"], c, l)); lx = 32 if vue == "profil" else 36
            v = vet(m, "pantalon", vue); hv = v.height * lx / v.width
            v = v.crop((0, 0, v.width, round(v.height * 0.62)))
            haut = demult(pose(v, lx, px, py - 7 + hv * 0.31, rp[1], (px, py)))
            chair = ndimage.binary_dilation(masque(co), iterations=2)
            haut[~chair] = 0
            k["pantalon"] = dessus(teint, haut)
            if vue == "profil" and (l == 3 or (c, l) == (0, 2)):     # debout : le ventre ne reste pas nu
                ventre = masque(co) & (bas > (-23 if l == 3 else -42)) & (bas <= 1) & (cote > 0)
                f = np.dstack([(np.array(TISSU[m], np.float32) * lum ** 1.3).clip(0, 255), co[..., 3:]])
                k["torse"] = dessus(np.where(ventre[..., None], f, 0), k["torse"])
            # --- bottes
            b = np.zeros((N, N, 4), np.float32); im = une_botte(m, vue)
            ordre = sorted(range(len(pieds)), key=lambda i: pieds[i][3])
            for i in ordre:
                q = pieds[i]; fx, fy = N / 2 + q[2], N / 2 + q[3]
                w = BOTTE[m] * (1 if vue == "profil" else 0.86); t = TASSE[m] if vue == "profil" else 1.0; h = im.height * w * t / im.width
                sol = masque(bm[i]).any(1).nonzero()[0]; demi = (sol.max() - sol.min()) / 2
                b = dessus(b, demult(pose(im, w, fx, fy + demi + 1 - h / 2, q[1], (fx, fy), vue != "profil" and i == 1, t)))
            b[~chair] = 0
            k["bottes"] = b = dessus(fond, b)
            k["pantalon"][..., 3:] *= 1 - b[..., 3:] / 255    # le jeu dessine le pantalon apres les bottes
            for p, e in k.items():
                case(out[(m, p)], c, l)[:] = e
    print("planche" + suf, "ecart le plus fort", round(pire))
    return out, corps


def main():
    vus = []
    tout = [("", c, l) for l in range(4) for c in range(8) if l < 3 or c < 4] + [("_directions", c, l) for l in range(4) for c in range(4)]
    with ProcessPoolExecutor(min(8, os.cpu_count() or 1)) as ex:
        mvt = dict(zip(tout, ex.map(reperes, tout)))
    for suf in ("", "_directions"):
        out, corps = planche(suf, mvt)
        for (m, p), a in out.items():
            Image.fromarray(a.round().clip(0, 255).astype(np.uint8)).save(os.path.join(PORTE, "tenue_%s_%s%s.png" % (m, p, suf)), optimize=True)
        for m in METIERS:
            t = corps.copy()
            for p in ("bottes", "pantalon", "torse", "casque"):   # l'ordre du jeu (LAYERS_* de rpg_view.gd)
                t = dessus(t, out[(m, p)])
            vus.append((m + suf, t))
    if len(sys.argv) > 1:
        for nom, t in vus:
            f = Image.new("RGBA", (t.shape[1], t.shape[0]), (70, 150, 95, 255))
            f.alpha_composite(Image.fromarray(t.round().clip(0, 255).astype(np.uint8)))
            f.convert("RGB").save(os.path.join(sys.argv[1], "vu_%s.png" % nom))


if __name__ == "__main__":
    main()
