"""Remet les textes des règles (rpg/regles.json, en français) dans langues/fr.json : codes « r.objets.epee_1.label ».
À lancer après tools/gen_rpg.py. Les autres phrases s'écrivent directement dans langues/*.json.
Même parcours que RpgData._codes (scripts/rpg/rpg_data.gd)."""
import json, os
ICI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
TEXTES = ["label", "desc", "texte", "niveaux", "donjon", "reponse", "aide", "fin", "nom"]
LISTES = ["elements", "emplacements_labels"]


def codes(d, chemin, out):
    for k, v in (enumerate(d) if isinstance(d, list) else d.items()):
        ici = "%s.%s" % (chemin, k)
        if isinstance(v, (dict, list)):
            codes(v, ici, out)
        elif isinstance(v, str) and v and isinstance(d, dict):
            if (k == "role" and chemin.startswith("r.pnj.")) or k in TEXTES or chemin[2:] in LISTES:
                out[ici] = v
    return out


if __name__ == "__main__":
    p = os.path.join(ICI, "langues", "fr.json")
    fr = {k: v for k, v in json.load(open(p, encoding="utf-8")).items() if not k.startswith("r.")}
    regles = codes(json.load(open(os.path.join(ICI, "rpg", "regles.json"), encoding="utf-8")), "r", {})
    fr.update(regles)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        json.dump(dict(sorted(fr.items())), f, ensure_ascii=False, indent=1)
        f.write("\n")
    print("langues/fr.json :", len(fr), "textes, dont", len(regles), "des règles")
    # les autres langues sont traduites à la main : dire ce qu'il reste à faire (un texte absent s'affiche en français)
    for f in sorted(os.listdir(os.path.dirname(p))):
        if f.endswith(".json") and f != "fr.json":
            autre = json.load(open(os.path.join(os.path.dirname(p), f), encoding="utf-8"))
            for titre, codes_ in (("à traduire", fr.keys() - autre.keys()), ("à enlever", autre.keys() - fr.keys())):
                print("langues/%s, %s : %d %s" % (f, titre, len(codes_), " ".join(sorted(codes_)[:40])))
