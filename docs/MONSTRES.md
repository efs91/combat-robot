# Monstres du jeu de rôle et leurs attaques

Fichier généré par `tools/gen_rpg.py` (ne pas modifier à la main : changer les règles puis relancer le script).

## À lire avant

- **Dégâts** : dégâts d'un coup du monstre normal, avant la protection du joueur. **Cadence** : un coup toutes les 1.6 s.
- **Attaque** : corps à corps (physique, contre la protection physique) ou magie à distance (magique, contre la protection magique).
- **Variantes** : Champion ×2.5 vie, ×1.4 dégâts, Géant ×8.0 vie, ×1.8 dégâts, Unique ×30.0 vie, ×2.5 dégâts, de groupe ×5.0 vie, ×2.0 dégâts.
- **États** : chance par coup reçu. Un monstre normal qui ne fait pas de magie n'en donne jamais ; magique ×0.5, champion et de groupe ×0.6, géant et unique ×1.0.
- Effets : **gelé** (glace) 1.5 s ; **brûlure** (feu) 4.0 s ; **choc** (foudre) 5.0 s ; **étourdi** (terre) 1.0 s. La glace ralentit aussi à chaque coup (30 % pendant 3.0 s). Une pilule universelle de force ≥ niveau du monstre soigne l'état.

## Plaine des Gloupons (niveaux 1 à 12)

| Monstre | Niv. | Comportement | Vie | Dégâts | Attaque | Vitesse | Élément | État (normal) | Champion | Géant |
|---|---|---|---|---|---|---|---|---|---|---|
| Gloubi (`gloubi`) | 1 | passif (n'attaque que si on le frappe) | 39 | 5.0 | corps à corps | 55 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Piquerat (`piquerat`) | 2 | agressif (attaque dès qu'il voit) | 61 | 11.1 | corps à corps | 70 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Champignard (`champignard`) | 3 | passif (n'attaque que si on le frappe) | 99 | 13.8 | corps à corps | 50 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bourdonnet (`bourdonnet`) | 4 | agressif (attaque dès qu'il voit) | 103 | 21.7 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Loupiot (`loupiot`) | 6 | collectif (toute la bande attaque) | 231 | 32.0 | corps à corps | 100 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Crapouille (`crapouille`) | 8 | défensif (se défend) | 491 | 39.0 | magie à distance (150) | 60 | glace | gelé 7.5 % | gelé 9 % | gelé 15 % |
| Souchebou (`souchebou`) | 10 | défensif (se défend) | 1079 | 59.0 | corps à corps | 40 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Roi Gloubi **(unique)** (`roi_gloubi`) | 12 | agressif (attaque dès qu'il voit) | 777 | 59.7 | corps à corps | 60 | terre | étourdi 12 % | — | — |

## Marais Moussu (niveaux 12 à 25)

| Monstre | Niv. | Comportement | Vie | Dégâts | Attaque | Vitesse | Élément | État (normal) | Champion | Géant |
|---|---|---|---|---|---|---|---|---|---|---|
| Grenouillard (`grenouillard`) | 12 | passif (n'attaque que si on le frappe) | 777 | 53.8 | corps à corps | 70 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Moustiquet (`moustiquet`) | 13 | agressif (attaque dès qu'il voit) | 640 | 78.1 | corps à corps | 110 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Vasard (`vasard`) | 15 | défensif (se défend) | 1963 | 76.1 | corps à corps | 70 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Serpenteau (`serpenteau`) | 17 | agressif (attaque dès qu'il voit) | 1592 | 104.6 | corps à corps | 90 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Champimoisi (`champimoisi`) | 19 | collectif (toute la bande attaque) | 2211 | 98.6 | magie à distance (140) | 70 | terre | étourdi 6 % | étourdi 7.2 % | étourdi 12 % |
| Loup des brumes (`loup_brume`) | 21 | collectif (toute la bande attaque) | 2978 | 132.1 | corps à corps | 105 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Feu follet (`feu_follet`) | 23 | agressif (attaque dès qu'il voit) | 2407 | 170.5 | magie à distance (160) | 90 | foudre | choc 15 % | choc 18 % | choc 30 % |
| Vieille souche (`vieille_souche`) | 25 | défensif (se défend) | 8616 | 160.4 | corps à corps | 35 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Reine Grenouille **(unique)** (`reine_grenouille`) | 26 | agressif (attaque dès qu'il voit) | 3902 | 139.6 | corps à corps | 60 | terre | étourdi 12 % | — | — |

## Désert Sablonnet (niveaux 25 à 40)

| Monstre | Niv. | Comportement | Vie | Dégâts | Attaque | Vitesse | Élément | État (normal) | Champion | Géant |
|---|---|---|---|---|---|---|---|---|---|---|
| Scorpinou (`scorpinou`) | 26 | agressif (attaque dès qu'il voit) | 3902 | 153.6 | corps à corps | 70 | feu | — | brûlure 18 % | brûlure 30 % |
| Cactouille (`cactouille`) | 28 | défensif (se défend) | 7309 | 151.7 | corps à corps | 30 | feu | — | brûlure 18 % | brûlure 30 % |
| Vautouri (`vautouri`) | 30 | agressif (attaque dès qu'il voit) | 4762 | 196.7 | corps à corps | 120 | feu | — | brûlure 18 % | brûlure 30 % |
| Serpent des sables (`serpent_sable`) | 32 | agressif (attaque dès qu'il voit) | 6680 | 229.1 | corps à corps | 95 | feu | — | brûlure 18 % | brûlure 30 % |
| Momiot (`momiot`) | 34 | collectif (toute la bande attaque) | 8985 | 207.5 | corps à corps | 60 | feu | — | brûlure 18 % | brûlure 30 % |
| Golem de sable (`golem_sable`) | 36 | défensif (se défend) | 17181 | 261.6 | corps à corps | 45 | feu | — | brûlure 18 % | brûlure 30 % |
| Djinnou (`djinnou`) | 38 | agressif (attaque dès qu'il voit) | 8767 | 320.8 | magie à distance (180) | 85 | foudre | choc 15 % | choc 18 % | choc 30 % |
| Scarabouille (`scarabouille`) | 40 | collectif (toute la bande attaque) | 11740 | 271.9 | corps à corps | 80 | feu | — | brûlure 18 % | brûlure 30 % |
| Pharaon Scarabée **(unique)** (`pharaon_scarabee`) | 42 | agressif (attaque dès qu'il voit) | 10861 | 239.4 | corps à corps | 60 | feu | brûlure 30 % | — | — |

## Monts Givrés (niveaux 40 à 60)

| Monstre | Niv. | Comportement | Vie | Dégâts | Attaque | Vitesse | Élément | État (normal) | Champion | Géant |
|---|---|---|---|---|---|---|---|---|---|---|
| Pingouinet (`pingouinet`) | 41 | passif (n'attaque que si on le frappe) | 10315 | 233.0 | corps à corps | 60 | glace | — | gelé 9 % | gelé 15 % |
| Bonhomme de neige (`bonhomme_neige`) | 43 | défensif (se défend) | 20559 | 270.5 | corps à corps | 40 | glace | — | gelé 9 % | gelé 15 % |
| Loup de givre (`loup_givre`) | 45 | collectif (toute la bande attaque) | 15108 | 336.6 | corps à corps | 110 | glace | — | gelé 9 % | gelé 15 % |
| Cristallin (`cristallin`) | 48 | agressif (attaque dès qu'il voit) | 14457 | 389.9 | magie à distance (170) | 70 | glace | gelé 7.5 % | gelé 9 % | gelé 15 % |
| Yétiot (`yetiot`) | 51 | défensif (se défend) | 39513 | 447.5 | corps à corps | 55 | glace | — | gelé 9 % | gelé 15 % |
| Chouette des neiges (`chouette_neige`) | 54 | agressif (attaque dès qu'il voit) | 18611 | 445.7 | corps à corps | 125 | glace | — | gelé 9 % | gelé 15 % |
| Spectre de givre (`spectre_givre`) | 57 | agressif (attaque dès qu'il voit) | 22989 | 541.6 | magie à distance (180) | 90 | glace | gelé 7.5 % | gelé 9 % | gelé 15 % |
| Golem de glace (`golem_glace`) | 60 | défensif (se défend) | 65327 | 538.2 | corps à corps | 40 | glace | — | gelé 9 % | gelé 15 % |
| Roi Yéti **(unique)** (`roi_yeti`) | 62 | agressif (attaque dès qu'il voit) | 25032 | 372.5 | corps à corps | 60 | glace | gelé 15 % | — | — |

## Forges de Cendre (niveaux 64 à 90)

| Monstre | Niv. | Comportement | Vie | Dégâts | Attaque | Vitesse | Élément | État (normal) | Champion | Géant |
|---|---|---|---|---|---|---|---|---|---|---|
| Pandamine (`pandamine`) | 64 | collectif (toute la bande attaque) | 29477 | 386.2 | corps à corps | 90 | feu | — | brûlure 18 % | brûlure 30 % |
| Scara-Foret (`scaraforet`) | 70 | agressif (attaque dès qu'il voit) | 38977 | 470.4 | corps à corps | 105 | feu | — | brûlure 18 % | brûlure 30 % |
| Axobraise (`axobraise`) | 75 | agressif (attaque dès qu'il voit) | 33901 | 601.4 | magie à distance (160) | 70 | feu | brûlure 15 % | brûlure 18 % | brûlure 30 % |
| Basalto (`basalto`) | 80 | défensif (se défend) | 103842 | 647.4 | corps à corps | 42 | feu | — | brûlure 18 % | brûlure 30 % |
| Dracobraise (`dracobraise`) | 84 | agressif (attaque dès qu'il voit) | 57658 | 737.1 | magie à distance (170) | 70 | feu | brûlure 15 % | brûlure 18 % | brûlure 30 % |
| Tatou de forge (`sentinelle_forge`) | 88 | collectif (toute la bande attaque) | 84956 | 610.7 | corps à corps | 85 | feu | — | brûlure 18 % | brûlure 30 % |
| Maître des Forges **(unique)** (`maitre_forges`) | 90 | agressif (attaque dès qu'il voit) | 55724 | 569.6 | corps à corps | 60 | feu | brûlure 30 % | — | — |

## Citadelle des Étoiles (niveaux 90 à 100)

| Monstre | Niv. | Comportement | Vie | Dégâts | Attaque | Vitesse | Élément | État (normal) | Champion | Géant |
|---|---|---|---|---|---|---|---|---|---|---|
| Mantastre (`mantastre`) | 90 | passif (n'attaque que si on le frappe) | 55724 | 626.6 | corps à corps | 100 | foudre | — | choc 18 % | choc 30 % |
| Lunapin (`lunapin`) | 92 | agressif (attaque dès qu'il voit) | 64260 | 700.9 | corps à corps | 115 | foudre | — | choc 18 % | choc 30 % |
| Archivou (`archivou`) | 95 | collectif (toute la bande attaque) | 62587 | 787.7 | magie à distance (175) | 70 | foudre | choc 15 % | choc 18 % | choc 30 % |
| Sentinelle astrale (`sentinelle_astrale`) | 98 | défensif (se défend) | 120439 | 816.2 | corps à corps | 80 | foudre | — | choc 18 % | choc 30 % |
| Cœur céleste **(unique)** (`coeur_celeste`) | 100 | agressif (attaque dès qu'il voit) | 69879 | 642.5 | corps à corps | 60 | foudre | choc 30 % | — | — |

## Archives scellées (donjon) (niveaux 90 à 100)

| Monstre | Niv. | Comportement | Vie | Dégâts | Attaque | Vitesse | Élément | État (normal) | Champion | Géant |
|---|---|---|---|---|---|---|---|---|---|---|
| Sphinx des Archives **(unique)** (`sphinx_archives`) | 94 | agressif (attaque dès qu'il voit) | 61180 | 598.6 | corps à corps | 60 | foudre | choc 30 % | — | — |

## Bandits du commerce (attaquent les transports, partout) (niveaux 5 à 100)

| Monstre | Niv. | Comportement | Vie | Dégâts | Attaque | Vitesse | Élément | État (normal) | Champion | Géant |
|---|---|---|---|---|---|---|---|---|---|---|
| Bandit (`bandit_1`) | 5 | agressif (attaque dès qu'il voit) | 203 | 26.8 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_2`) | 10 | agressif (attaque dès qu'il voit) | 701 | 54.1 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_3`) | 15 | agressif (attaque dès qu'il voit) | 1595 | 83.7 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_4`) | 20 | agressif (attaque dès qu'il voit) | 2911 | 114.7 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_5`) | 25 | agressif (attaque dès qu'il voit) | 4667 | 147.0 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_6`) | 30 | agressif (attaque dès qu'il voit) | 6879 | 180.3 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_7`) | 35 | agressif (attaque dès qu'il voit) | 9559 | 214.4 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_8`) | 40 | agressif (attaque dès qu'il voit) | 12719 | 249.3 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_9`) | 45 | agressif (attaque dès qu'il voit) | 16367 | 284.8 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_10`) | 50 | agressif (attaque dès qu'il voit) | 20513 | 320.9 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_11`) | 55 | agressif (attaque dès qu'il voit) | 25165 | 357.6 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_12`) | 60 | agressif (attaque dès qu'il voit) | 30330 | 394.7 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_13`) | 65 | agressif (attaque dès qu'il voit) | 36015 | 432.3 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_14`) | 70 | agressif (attaque dès qu'il voit) | 42225 | 470.4 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_15`) | 75 | agressif (attaque dès qu'il voit) | 48968 | 508.9 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_16`) | 80 | agressif (attaque dès qu'il voit) | 56248 | 547.8 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_17`) | 85 | agressif (attaque dès qu'il voit) | 64071 | 587.0 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_18`) | 90 | agressif (attaque dès qu'il voit) | 72441 | 626.6 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_19`) | 95 | agressif (attaque dès qu'il voit) | 81363 | 666.5 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
| Bandit (`bandit_20`) | 100 | agressif (attaque dès qu'il voit) | 90843 | 706.7 | corps à corps | 95 | terre | — | étourdi 7.2 % | étourdi 12 % |
