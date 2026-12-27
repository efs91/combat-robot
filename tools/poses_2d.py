"""Attaque du Gloupon vers le bas et vers le haut, et Fouineur de face et de dos (jeu de rôle vu de dessus) :

    python tools/poses_2d.py [dossier d'aperçu]

Dessins de départ, 4 poses côte à côte : tools/poses_2d/{heros_attaque,fouineur}_{face,dos}.png. Le héros y est nu : chaque arme
et chaque vêtement est pris dans sa pose debout (assets/rpg/porte/<pièce>_directions.png) et suit le poing, le torse, la tête ou
les pieds, aux places notées dans POSES. Écrit (4 poses en colonnes ; lignes : face, dos) :
assets/sprites/gloupon_attaque.png, assets/rpg/porte/<pièce>_attaque.png, assets/rpg/animations/familiers/fouineur_directions.png
"""
import glob, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DESSINS = os.path.join(RACINE, "tools/poses_2d")
PORTE = os.path.join(RACINE, "assets/rpg/porte")
N = 192
ECHELLE = 0.366            # du dessin (case de 512) à la case du jeu
SOL = 177
VUES = ("face", "dos")
ARMES = ("arc", "baton", "dagues", "epee", "hallebarde", "lame", "lance", "sceptre")
JAMBE = {"marchand": (214, 138, 40), "chasseur": (62, 84, 122), "voleur": (58, 54, 58)}      # comme tools/tenues_2d.py
CUIR = {"marchand": (128, 74, 40), "chasseur": (104, 72, 52), "voleur": (52, 48, 52)}

# Points du corps, en pixels de la case. « arme » : côté de l'arme ; « libre » : l'autre bras.
# Pieds : (x, y, angle, taille). angle : de combien l'arme tourne (sens horaire). semelle : le dessous du pied qu'on voit (x, y, rx, ry).
DEBOUT = {
    "face": dict(tete=(95.5, 96), cou=(95.5, 133), bassin=(95.5, 153), ep_arme=(107, 137), bras_arme=(114, 143), ep_libre=(84, 137), bras_libre=(77, 143),
                 poing=(114.5, 142.5), main=(75, 147), dague=(81, 143), genou_arme=(102, 158), genou_libre=(89, 158), pied_arme=(105, 170), pied_libre=(86.5, 170)),
    "dos": dict(tete=(95.5, 98), cou=(95.5, 133), bassin=(95.5, 153), ep_arme=(84, 137), bras_arme=(77, 143), ep_libre=(107, 137), bras_libre=(114, 143),
                poing=(77.5, 143), main=(117, 146), dague=(110, 143), genou_arme=(89, 158), genou_libre=(102, 158), pied_arme=(86, 170), pied_libre=(104.5, 170)),
}
POSES = {
    "face": [
        dict(tete=(95, 94), cou=(96, 130), bassin=(96.5, 155), ep_arme=(107, 133), bras_arme=(115, 134), ep_libre=(85, 133), bras_libre=(77, 139),
             poing=(122, 120), main=(76, 143), genou_arme=(112, 158), genou_libre=(81, 158), pied_arme=(110, 170.5, 0, 1), pied_libre=(80.5, 170.5, 0, 1), angle=12),
        dict(tete=(95.5, 94.5), cou=(97, 131), bassin=(96, 153), ep_arme=(107, 134), bras_arme=(114, 139), ep_libre=(86, 134), bras_libre=(78, 139),
             poing=(123.5, 132), main=(76, 143), genou_arme=(106, 157), genou_libre=(83, 157), pied_arme=(106, 170.5, 0, 1.05), pied_libre=(82, 167, 0, 0.92), angle=42),
        dict(tete=(96, 94), cou=(97, 131), bassin=(93, 152), ep_arme=(106, 134), bras_arme=(114, 140), ep_libre=(86, 134), bras_libre=(80, 137),
             poing=(121.5, 147), main=(79, 138), genou_arme=(104, 157), genou_libre=(83, 156), pied_arme=(104.5, 170.5, 0, 1.12), pied_libre=(81.5, 166, 0, 0.92), angle=112),
        dict(tete=(93.5, 93), cou=(95, 129), bassin=(92.5, 153), ep_arme=(105, 134), bras_arme=(111, 142), ep_libre=(83, 134), bras_libre=(77, 142),
             poing=(114, 149.5), main=(74, 147), genou_arme=(100, 159), genou_libre=(85, 159), pied_arme=(103.5, 170.5, 0, 1), pied_libre=(82, 170.5, 0, 1), angle=28),
    ],
    "dos": [
        dict(tete=(95, 100), cou=(93, 134), bassin=(92, 157), ep_arme=(81, 139), bras_arme=(71, 141), ep_libre=(103, 138), bras_libre=(113, 141),
             poing=(64.5, 129.5), main=(113, 147), genou_arme=(80, 160), genou_libre=(103, 160), pied_arme=(80, 170.5, 0, 1), pied_libre=(103.5, 170.5, 0, 1), angle=-8),
        dict(tete=(96, 98.5), cou=(93, 133), bassin=(92, 153), ep_arme=(81, 137), bras_arme=(70, 136), ep_libre=(103, 137), bras_libre=(112, 141),
             poing=(59.5, 129), main=(114, 146), genou_arme=(82, 158), genou_libre=(100, 157), pied_arme=(80, 169, 0, 0.98), pied_libre=(102, 165, 0, 0.95),
             semelle=(102.3, 168, 7.6, 8.8), angle=-24),
        dict(tete=(96, 97.5), cou=(90, 132), bassin=(88, 153), ep_arme=(79, 134), bras_arme=(66, 125), ep_libre=(99, 135), bras_libre=(107, 140),
             poing=(52, 108), main=(107, 143), genou_arme=(80, 158), genou_libre=(98, 158), pied_arme=(79, 168, 0, 0.98), pied_libre=(104.5, 169, -12, 1),
             semelle=(105, 173.4, 7.4, 3.2), angle=6),
        dict(tete=(94.5, 99.5), cou=(93, 133), bassin=(93, 155), ep_arme=(82, 138), bras_arme=(76, 145), ep_libre=(104, 138), bras_libre=(110, 145),
             poing=(73, 151), main=(110, 149), genou_arme=(85, 160), genou_libre=(101, 160), pied_arme=(81.5, 170.5, 0, 1), pied_libre=(103.5, 170.5, 0, 1), angle=-10),
    ],
}
Y, X = np.mgrid[0:N, 0:N].astype(np.float32)


def premul(a):
    a = np.asarray(a, np.float32).copy(); a[..., :3] *= a[..., 3:] / 255
    return a


def demul(a):
    a = np.minimum(a.clip(0, 255), a[..., 3:].clip(0, 255)); a[..., :3] = (a[..., :3] * 255 / np.maximum(a[..., 3:], 1)).clip(0, 255); a[a[..., 3] < 8] = 0
    return a


def dessus(bas, haut):
    """Deux calques prémultipliés, l'un sur l'autre."""
    return haut + bas * (1 - haut[..., 3:] / 255)


def lire(a, sx, sy):
    """L'image (prémultipliée) lue aux places (sx, sy)."""
    o = np.dstack([ndimage.map_coordinates(a[..., k], (sy, sx), order=3, mode="constant", prefilter=True) for k in range(4)]).clip(0, 255)
    return np.minimum(o, o[..., 3:])      # une couleur prémultipliée ne dépasse jamais son opacité


def solide(a, de, vers, angle=0.0, taille=1.0):
    """Déplace, tourne et agrandit sans déformer."""
    t = np.radians(angle); c, s = np.cos(t) / taille, np.sin(t) / taille
    x, y = X - vers[0], Y - vers[1]
    return lire(a, de[0] + x * c + y * s, de[1] - x * s + y * c)


def souple(a, de, vers):
    """Le vêtement suit plusieurs points à la fois (moindres carrés mobiles, similitude)."""
    p, q = np.array(vers, np.float32), np.array(de, np.float32)     # on cherche, pour chaque pixel d'arrivée, d'où il vient
    v = np.dstack([X, Y])[:, :, None]
    w = 1 / (((v - p) ** 2).sum(-1) + 6.0) ** 1.4
    S = w.sum(-1, keepdims=True)
    pm, qm = (w[..., None] * p).sum(2) / S, (w[..., None] * q).sum(2) / S
    ph, qh = p - pm[:, :, None], q - qm[:, :, None]
    mu = (w * (ph ** 2).sum(-1)).sum(-1)
    c = (w * (ph * qh).sum(-1)).sum(-1) / mu
    s = (w * (ph[..., 0] * qh[..., 1] - ph[..., 1] * qh[..., 0])).sum(-1) / mu
    d = np.dstack([X, Y]) - pm
    return lire(a, qm[..., 0] + c * d[..., 0] - s * d[..., 1], qm[..., 1] + s * d[..., 0] + c * d[..., 1])


def disque(c, rx, ry=None):
    """Masque doux d'une ellipse."""
    r = np.hypot((X - c[0]) / rx, (Y - c[1]) / (ry or rx))
    return ((1 - r) * min(rx, ry or rx) + 0.5).clip(0, 1)[..., None]


def capsule(a, b, r):
    a, b = np.array(a[:2], np.float32), np.array(b[:2], np.float32); d = b - a
    t = (((X - a[0]) * d[0] + (Y - a[1]) * d[1]) / (d @ d)).clip(0, 1)
    return np.hypot(X - a[0] - t * d[0], Y - a[1] - t * d[1]) < r


def case_corps(vue, i, teinte):
    im = Image.open(os.path.join(DESSINS, "heros_attaque_%s.png" % vue)).convert("RGBA").crop((i * 512, 0, i * 512 + 512, 512))
    k = 4; t = round(512 * ECHELLE * k)
    v = Image.fromarray(premul(im).round().astype(np.uint8)).resize((t, t), Image.LANCZOS)
    o = Image.new("RGBA", (N * k, N * k)); o.paste(v, (round((95.5 - 256 * ECHELLE) * k), round((SOL - 464 * ECHELLE) * k)))
    a = np.array(o.resize((N, N), Image.BOX)).astype(np.float32)
    a[..., :3] = np.minimum(a[..., :3] * teinte, a[..., 3:])
    return a


def peau(a):
    c = a[(a[..., 3] > 250) & (a[..., :3].sum(2) > 600)][:, :3]
    return np.median(c, 0)


def moitie(a, x, gauche):
    m = a.copy()
    m[:, round(x):] = 0 if gauche else m[:, round(x):]
    if not gauche:
        m[:, :round(x)] = 0
    return m


def habiller(piece, src, vue, i, corps):
    """La pièce debout src, posée sur la pose i."""
    o, p = DEBOUT[vue], POSES[vue][i]
    if piece in ARMES or piece == "bouclier":
        if piece == "bouclier":
            return solide(src, o["main"], p["main"])
        angle = p["angle"] * (0.25 if piece == "arc" else 1.0)      # l'arc reste droit
        if piece == "dagues":      # une dans chaque main
            g = vue == "dos"
            x = 88 if g else 104       # entre les deux lames
            a = solide(moitie(src, x, g), o["poing"], p["poing"], angle)
            b = solide(moitie(src, x, not g), o["dague"], p["main"], 0)
            if vue == "face":
                b = b * (1 - disque(p["main"], 6.5))
            a = a * (1 - disque(p["poing"], 7.5)) if vue == "face" else a
            return dessus(b, a)
        a = solide(src, o["poing"], p["poing"], angle)
        return a * (1 - disque(p["poing"], 7.5)) if vue == "face" else a      # le poing passe devant le manche
    if "casque" in piece:
        a = solide(src, o["tete"], p["tete"], 0, 0.955 if vue == "face" else 0.945)
        return a * (1 - disque(p["poing"], 9)) if vue == "face" else a        # de face, le poing levé passe devant la capuche
    if "torse" in piece:
        k = ("cou", "bassin", "ep_arme", "bras_arme", "ep_libre", "bras_libre")
        de, vers = [o[n] for n in k], [p[n] for n in k]
        for n in ("arme", "libre"):      # le bas d'un manteau suit les jambes, sans s'ouvrir autant qu'elles
            g = o["genou_" + n]; droit = (p["bassin"][0] + g[0] - o["bassin"][0], p["genou_" + n][1])
            de.append(g); vers.append((droit[0] * 0.6 + p["genou_" + n][0] * 0.4, droit[1]))
        a = souple(src, de, vers)
        a[SOL + 1:] = 0
        return a * (1 - disque(p["poing"], 9))
    metier = piece.split("_")[1] if piece.startswith("tenue_") else ""
    chair = ndimage.binary_dilation(corps[..., 3] > 60, iterations=2)[..., None]
    jambes = np.zeros((N, N), bool)
    for n in ("arme", "libre"):
        jambes |= capsule(p["bassin"], p["genou_" + n], 9) | capsule(p["genou_" + n], p["pied_" + n], 9)
    jambes &= (corps[..., 3] > 60) & (Y > p["bassin"][1] - 5) & (disque(p["poing"], 11)[..., 0] == 0) & (disque(p["main"], 10)[..., 0] == 0)
    lum = corps[..., :3].mean(2, keepdims=True) / 225
    def teint(c):
        return np.dstack([np.minimum(np.array(c, np.float32) * lum ** 1.3, corps[..., 3:]), corps[..., 3:]]) * jambes[..., None]
    if "pantalon" in piece:
        if metier:
            return teint(JAMBE[metier]) * (Y < min(p["pied_arme"][1], p["pied_libre"][1]) - 4)[..., None]
        k = ("bassin", "genou_arme", "genou_libre")
        de = [o[n] for n in k] + [(o["bassin"][0] + d, o["bassin"][1] - 5) for d in (-12, 12)]
        vers = [p[n] for n in k] + [(p["bassin"][0] + d, p["bassin"][1] - 5) for d in (-12, 12)]
        return souple(src, de, vers) * chair
    # bottes : chaque pied a la sienne ; le pied le plus loin de nous d'abord
    out = np.zeros((N, N, 4), np.float32)
    if metier:
        out = teint(CUIR[metier]) * (Y > min(p["pied_arme"][1], p["pied_libre"][1]) - 4)[..., None]
    milieu = (o["pied_arme"][0] + o["pied_libre"][0]) / 2
    for n in sorted(("arme", "libre"), key=lambda n: p["pied_" + n][1]):
        f = p["pied_" + n]; g = o["pied_" + n]
        out = dessus(out, solide(moitie(src, milieu, g[0] < milieu), g, f[:2], f[2], f[3]))
    if "semelle" in p:
        x, y, rx, ry = p["semelle"]
        m = src[..., 3] > 200
        cuir = np.median(src[m][:, :3], 0) * 0.62
        d = disque((x, y), rx, ry); l = 0.8 + 0.2 * disque((x, y), rx - 1.6, max(1.0, ry - 1.6))
        out = dessus(out, np.dstack([np.broadcast_to(cuir, (N, N, 3)) * l, np.full((N, N, 1), 255.0)]) * d)
    return out * chair if metier else out


def planche(cases):
    return np.vstack([np.hstack(cases[v]) for v in VUES])


def ecrire(a, chemin):
    Image.fromarray(demul(a).round().astype(np.uint8)).save(os.path.join(RACINE, chemin), optimize=True)


def fouineur():
    """Cases de 64 comme ses poses de côté ; les 4 pattes au même sol, même taille à l'œil."""
    lignes = []
    for vue in VUES:
        im = Image.open(os.path.join(DESSINS, "fouineur_%s.png" % vue)).convert("RGBA")
        e = 0.118 if vue == "face" else 0.122
        l = []
        for i in range(4):
            v = Image.fromarray(premul(im.crop((i * 512, 0, i * 512 + 512, 512))).round().astype(np.uint8))
            k = 8; t = round(512 * e * k)
            o = Image.new("RGBA", (64 * k, 64 * k)); o.paste(v.resize((t, t), Image.LANCZOS), (round((32 - 256 * e) * k), round((57 - 464 * e) * k)))
            l.append(np.array(o.resize((64, 64), Image.BOX)).astype(np.float32))
        lignes.append(np.hstack(l))
    return np.vstack(lignes)


def main():
    debout = premul(Image.open(os.path.join(RACINE, "assets/sprites/gloupon_directions.png")).convert("RGBA"))
    corps = {}
    for c, vue in enumerate(VUES):
        ref = peau(debout[2 * N:3 * N, c * N:c * N + N])
        teinte = ref / peau(case_corps(vue, 3, np.ones(3, np.float32)))
        corps[vue] = [case_corps(vue, i, teinte) for i in range(4)]
    ecrire(planche(corps), "assets/sprites/gloupon_attaque.png")
    pieces = {}
    for f in sorted(glob.glob(os.path.join(PORTE, "*_directions.png"))):
        nom = os.path.basename(f)[:-len("_directions.png")]
        src = premul(Image.open(f).convert("RGBA"))
        pieces[nom] = planche({v: [habiller(nom, src[2 * N:3 * N, c * N:c * N + N], v, i, corps[v][i]) for i in range(4)] for c, v in enumerate(VUES)})
        ecrire(pieces[nom], "assets/rpg/porte/%s_attaque.png" % nom)
    fo = fouineur()
    ecrire(fo, "assets/rpg/animations/familiers/fouineur_directions.png")
    print(len(pieces), "pièces posées")
    if len(sys.argv) > 1:
        apercu(corps, pieces, debout, fo, sys.argv[1])


def apercu(corps, pieces, debout, fo, dossier):
    porte = {n: premul(Image.open(os.path.join(PORTE, n + "_directions.png")).convert("RGBA")) for n in pieces}
    looks = [[a, "", "", "", "", ""] for a in ARMES] + [["epee", "casque_" + c, "torse_" + c, "bouclier", "bottes_" + c, "pantalon_" + c] for c in ("legere", "intermediaire", "lourde")] \
        + [[a] + ["tenue_%s_%s" % (m, p) for p in ("casque", "torse")] + [""] + ["tenue_%s_%s" % (m, p) for p in ("bottes", "pantalon")] for m, a in (("marchand", "lance"), ("chasseur", "arc"), ("voleur", "dagues"))]
    ordre = {"face": (-1, 4, 5, 2, 1, 3, 0), "dos": (0, -1, 4, 5, 2, 1, 3)}      # LAYERS_FRONT et LAYERS_BACK de rpg_view.gd
    for q in range(0, len(looks), 5):
        lignes = []
        for look in looks[q:q + 5]:
            l = []
            for r, v in enumerate(VUES):
                for i in range(-1, 4):
                    t = np.zeros((N, N, 4), np.float32); t[...] = (90, 130, 90, 255)
                    for s in ordre[v]:
                        if s >= 0 and not look[s]:
                            continue
                        if i < 0:
                            t = dessus(t, (debout if s < 0 else porte[look[s]])[2 * N:3 * N, r * N:r * N + N])
                        else:
                            t = dessus(t, corps[v][i] if s < 0 else pieces[look[s]][r * N:r * N + N, i * N:i * N + N])
                    l.append(t[36:188, 18:174])
            lignes.append(np.hstack(l))
        Image.fromarray(np.vstack(lignes).round().astype(np.uint8)).convert("RGB").save(os.path.join(dossier, "poses_%d.png" % (q // 5)))
    b = np.zeros(fo.shape, np.float32); b[...] = (90, 130, 90, 255)
    cote = premul(Image.open(os.path.join(RACINE, "assets/rpg/animations/familiers/fouineur.png")).convert("RGBA"))
    c = np.zeros((64, fo.shape[1], 4), np.float32); c[...] = (90, 130, 90, 255); c[:, :cote.shape[1]] = dessus(c[:, :cote.shape[1]], cote)
    im = Image.fromarray(np.vstack([c, dessus(b, fo)]).round().astype(np.uint8)).convert("RGB")
    im.resize((im.width * 4, im.height * 4), Image.NEAREST).save(os.path.join(dossier, "poses_fouineur.png"))


if __name__ == "__main__":
    main()
