# Robot Combat

Jeu pour apprendre à programmer : chaque élève programme son robot avec des blocs inspirés de Scratch, puis l'envoie sur une course ou dans une arène de combat. Le maître voit en direct l'écran de chaque élève.

Fait avec Godot 4.7.2 (rendu « Compatibility », donc WebGL 2 dans le navigateur).

## Sur le VPS (ISPConfig + Docker) : https://combat-robot.efs91.fr

Les élèves jouent depuis n'importe où (école ou maison).

**1. Le site, dans ISPConfig**
- *Sites > Ajouter un site* : `combat-robot.efs91.fr`. Cocher **SSL** et **Let's Encrypt SSL** (https gratuit, renouvelé automatiquement).
- Le sous-domaine doit pointer vers l'IP du VPS (enregistrement DNS A).
- Onglet **Options > Apache Directives** : coller le contenu de [docker/apache-directives.conf](docker/apache-directives.conf).
- Une seule fois, en root sur le VPS : `a2enmod proxy proxy_http proxy_wstunnel headers && systemctl reload apache2`.

**2. Les fichiers du jeu, en FTP**
- Envoyer **le contenu** du dossier `build/web/` (index.html, index.wasm, index.pck...) dans le dossier `web/` du site.
- Pour regénérer ce dossier après une modification du jeu :
  `docker build --target web-files --output build/web .`
  Godot n'est pas nécessaire sur le PC : il est téléchargé dans Docker.

**3. Le serveur de jeu, avec Docker, sur le VPS**
```bash
cd "Robot Combat"      # le dossier du projet, copié sur le VPS
cp .env.example .env   # choisir MASTER_CODE
docker compose up -d --build
```
Le serveur écoute seulement en local (`127.0.0.1:9080`) : seul Apache peut le joindre, via `/ws`.
Pour voir les journaux : `docker compose logs -f game`.

**4. Comptes et groupes**
- **Un seul compte pour tout** : les comptes sont sur le serveur de Rare Earth Road Online (`jeu.rare-earth-road.fr`), avec le Jeu de rôle. Ce serveur-ci garde les groupes et les parties en classe ; il laisse entrer le même compte sans rien redemander. Pour relier les deux, une seule fois : `relier-robot-combat.bat`, dans le dossier du serveur, prépare la commande à coller ici. Elle met `TICKET_CLE` dans `.env`.
- Si ce serveur-ci ne répond pas, seuls les groupes manquent : les quatre modes marchent quand même.
- Sans `TICKET_CLE`, plus personne n'entre dans les groupes par le site.
- **Professeur** : il crée son compte sur `https://combat-robot.efs91.fr` (prénom, identifiant, email, mot de passe) en tapant aussi le **code professeur** (`MASTER_CODE` du fichier `.env`), ou il le tape plus tard dans **Mon compte**. Un code à 6 chiffres arrive par mail pour confirmer.
- Il crée ses **groupes**. Chaque groupe a un code (ex : `K7M2QX`).
- Dans un groupe (bouton **Élèves**), il peut :
  - **créer un compte élève** avec juste un prénom, un identifiant et un mot de passe (sans email) ;
  - donner un **nouveau mot de passe** à un élève qui l'a oublié ;
  - envoyer le code du groupe à un élève qui a déjà un compte, **par mail** ou **par message dans le jeu**.
- **Élève** : il se connecte avec son **identifiant** (ou son email). Dans **Mon compte**, il peut ajouter son email s'il le veut (utile en cas d'oubli du mot de passe) et changer son mot de passe. Il peut aussi créer son compte lui-même et rejoindre un groupe avec le code.
- Pour jouer : **Entrer** à côté du groupe. Le professeur entre en professeur, crée les équipes et les matchs.
- Les mails partent par le relais SMTP du VPS (conteneur `smtp-graph`, réseau Docker `mail-relay`) : mettre `SMTP_USER` et `SMTP_PASSWORD` dans `.env`.
- Groupes, messages et programmes des groupes sont gardés dans `data/comptes.json` (à sauvegarder de temps en temps).

(Sur une machine sans Apache, `docker compose --profile caddy up -d --build` fait tout, https compris, avec Caddy.)

## Sans serveur, en classe (PC du maître)

1. **Sur le PC du maître** : lancer `RobotCombat.exe`, puis cliquer sur **Héberger la classe** (code maître par défaut : `prof`).
   La barre du haut affiche l'adresse à donner aux élèves, par exemple `http://192.168.0.179:8080`.
   La première fois, Windows demande d'autoriser le programme sur le réseau : accepter (réseau privé).
2. **Sur les PC des élèves** : ouvrir cette adresse dans le navigateur, écrire son prénom, puis cliquer sur **Rejoindre la classe**.
   L'adresse du serveur est déjà remplie.
3. Le maître peut aussi se connecter depuis un autre poste, avec **Rejoindre en maître** et le code.

Si l'élève recharge la page ou se reconnecte avec le même prénom, il retrouve son programme. Ce programme est aussi enregistré dans le navigateur.

### Écran du maître

- **Écrans des élèves** : une miniature en direct par élève, jusqu'à 30, avec son programme, sa souris, le bloc qu'il fait glisser et sa partie. Cliquer sur une miniature l'agrandit ; « Précédent » et « Suivant » passent d'un élève à l'autre.
- **Groupes** : créer des groupes à la main, ou les tirer au hasard (par 1, 2, 3...).
- **Matchs** :
  - *Individuel* : chacun seul sur sa carte.
  - *Tous contre tous*.
  - *Groupe contre groupe* : chaque groupe forme une équipe. Les rencontres sont tirées au sort, ou tous les groupes jouent ensemble.
  - *Équipes au hasard* : 1 contre 1, 2 contre 2, 3 contre 3... parmi les élèves cochés. « Parmi le groupe » coche d'un coup les élèves d'un groupe.
  - **Préparation** : un temps fixé, ou un départ manuel avec le bouton **GO**. Pendant ce temps, les élèves testent leur programme. Au GO, le programme de chacun est envoyé à son robot.
- **Arène** : regarder n'importe quelle partie, avec les scores.
- **Verrouiller les programmes** : bloque l'édition chez tous les élèves.

## Campagne solo et courses de classe

**Jouer seul (hors ligne)** ouvre dix courses progressives et une arène de combat.
Atteins l'arrivée pour ouvrir le niveau suivant. Tu peux reprendre chaque carte
avec son programme Dev / Auto et son meilleur temps sauvegardés sur l'appareil.
Le combat est accessible dès le début, avec un mannequin pour les essais.

Dans **Matchs**, le professeur choisit la carte et le format **Course de classe**.
Le compte à rebours est commun. Chaque élève voit son robot sur la même piste,
avec un classement commun par temps d'arrivée.

### Créer une carte dans Godot

1. Ouvre une scène de `levels/` dans la vue 2D et duplique-la sous un nouveau nom.
2. Déplace les objets existants ou utilise **Ajouter à la carte** dans la barre
   de la vue 2D. La propriété **Extent** règle la taille des zones et la rotation
   du **Départ** règle l'orientation initiale.
3. Fais se chevaucher les **sections de piste** pour relier les couloirs. Elles
   s'alignent sur une grille de 25 pas. Le contour devient un mur automatique.
   Pour imposer des passages, dispose les **balises** dans l'ordre souhaité dans
   l'arbre de la scène.
4. Ajoute la scène à **Courses** ou **Arenas** dans `levels/catalogue.tres`.
   L'ordre de **Courses** détermine la progression solo. Garde des noms de
   fichiers distincts et stables pour retrouver les programmes et les records.

## Les modes de jeu

| Mode | But | Règles |
|---|---|---|
| Course | Atteindre la ligne à damier après les éventuelles balises | **Moins le programme a de blocs, plus le robot va vite** : x1.9 avec 3 blocs, x1.0 avec 12, x0.4 à partir de 20. Le programme est figé au départ en compétition. |
| Course avec obstacles | Franchir les rochers et les trous | Le robot peut **sauter** au-dessus des rochers et des trous. Après une chute, il repart du départ. Les parois des couloirs restent infranchissables. |
| Combat | Détruire les robots adverses | Tir : 25 dégâts. Le bouclier bloque les tirs mais consomme de l'énergie. Les hôpitaux soignent. Un robot détruit réapparaît 3 s plus tard, et son programme recommence. **Pendant le match, l'élève peut modifier son programme puis cliquer sur « Envoyer au robot ».** |

En test individuel de combat, un mannequin sert de cible.

## Mode stratégie (RTS)

Bouton **« Stratégie : bâtis ta civilisation »** dans le menu (hors ligne), ou bouton **« Stratégie »** dans l'écran de l'élève. Le professeur peut aussi lancer une partie pour toute la classe (onglet **Stratégie**) : le serveur la fait tourner et chaque élève ne voit que ce que ses unités voient.

- **Départ** : un hôtel de ville, un villageois, du bois. 4 ressources : nourriture (buissons, poissons, fermes), bois (arbres), pierre (carrières), métal (mines).
- **Bâtiments** : maison (+5 habitants), ferme, caserne, écurie, garage, université, forge, armurerie, tour (5 niveaux), murs et portes (bois, pierre, métal), scierie, grenier, camp minier, entrepôt, port, aéroport.
- **Technologies** avec prérequis ; les améliorations s'appliquent aussi aux unités déjà créées.
- **Combat** sur terre, sur mer et dans les airs ; brouillard de guerre (jamais vu / déjà vu / visible).
- **Souris** : clic ou rectangle pour choisir, clic droit pour donner un ordre (récolter, attaquer, construire, réparer…), Maj + clic droit : attaquer en route, Ctrl + 1…9 : groupes, H : hôtel de ville, P : programmes, molette : zoom, flèches ou ZQSD : caméra.
- **Programmes** (bouton « Programmes ») : global (toute la civilisation), par famille (villageois, soldats…), par groupe, ou pour une seule unité. Priorité : ordre à la main > individuel > groupe > famille. Un ordre à la main sur une unité programmée demande confirmation ; le programme reprend ensuite.
- **Déboguer** : pause des programmes, pas à pas, points d'arrêt (clic droit sur un bloc), blocs en cours éclairés, variables et listes, console avec filtres, bulles au-dessus des unités.
- **Bibliothèque** de programmes (enregistrer, charger, dupliquer, copier / coller pour partager). Les ordinateurs utilisent exactement les mêmes blocs.
- **Préparation** : contre l'ordinateur (facile, moyen, difficile), bac à sable, 5 missions, taille et paysage de la carte, ressources de départ, population maximum, victoire, « programmes seulement ». Sauvegarde et chargement des parties. **Éditeur de cartes** : terrain, ressources, départs.
- Les règles (unités, bâtiments, technologies) sont dans `rts/regles.json`, produit par `python tools/gen_regles_rts.py`.

## Les blocs

Comme dans Scratch : les blocs s'emboîtent comme des pièces de puzzle et se posent librement sur le plan de travail. **Seules les piles collées sous l'événement « quand le programme est lancé »** (catégorie Événements) s'exécutent, et elles tournent **en même temps** (comme Scratch). Attraper un bloc emporte ceux du dessous ; on peut ainsi séparer et recoller des morceaux de programme.

Deux niveaux (liste en haut de la palette), chacun avec **son propre programme** (changer de niveau range le code de l'autre ; variables et listes communes) :
- **Niveau Dev** : on programme chaque pas (Mouvement, Capteurs...).
- **Niveau Auto** : le robot trouve son chemin tout seul (catégorie **Pilote auto**) : aller à l'hôpital / à l'ennemi le plus proche / au centre (en contournant murs et obstacles), aller à l'hôpital et se réparer (attend d'avoir 100 % de vie puis le programme reprend), tirer sur l'ennemi le plus proche (vise tout seul), et le capteur « ennemi visible » (dans n'importe quelle direction).

À l'hôpital, quel que soit le niveau, le robot regagne 10 % de sa vie par seconde (plein en 10 s).

Mode **invité** : bouton « Jouer en invité » sur l'écran de connexion. Pas de compte, pas de groupe, on joue seul ; le programme reste sur l'appareil.

- **Mouvement** : avancer / reculer de X pas, pivoter à droite / à gauche de X degrés, ajouter X à x, ajouter X à y (comme dans Scratch, y vers le haut), sauter.
- **Actions** : tirer, sortir le bouclier, ranger le bouclier.
- **Contrôle** : répéter X fois, répéter indéfiniment, répéter jusqu'à, si... alors, si... alors... sinon, attendre X secondes, attendre jusqu'à.
- **Conditions, comme Scratch** : les blocs `si … alors`, `si … alors … sinon`, `répéter jusqu'à …`, `attendre jusqu'à …` ont une case hexagonale. On y glisse :
  - un **capteur** (hexagonal) : `[mur ▾] [juste devant ▾] ?` (obstacle, trou en course ; ennemi en combat). « juste devant » = au contact (30 pas), « devant » = sans limite ; aussi derrière, à gauche, à droite (par rapport au robot), au-dessus, en dessous (haut / bas de l'écran). Niveau Auto : en plus « visible » (n'importe quelle direction). Les murs cachent les ennemis.
  - un **capteur avec distance** : `[mur ▾] [devant ▾] à moins de (100) pas ?` : on choisit jusqu'où le robot regarde (nombre ou variable).
  - un **opérateur** : `… < …`, `… > …`, `… = …`, `… et …`, `… ou …`, `non …`.
  - Les cases de nombre acceptent des blocs ronds : variables, calculs `+ - × ÷`, et `regrouper … et …` (texte bout à bout).
- Les niveaux Dev et Auto ont toute la logique ; Auto ajoute les cibles (aller à…, se réparer, tirer sur l'ennemi le plus proche, « visible »).
- **Variables** : mettre [variable] à X, ajouter X à [variable], et la comparaison `a < = > b`. Dans une case de nombre, on peut écrire le nom d'une variable, ou `x`, `y`, `direction`, `vie`, `energie`.
- **Listes** (catégorie Variables) : « Créer une liste », `ajouter … à [liste]`, `supprimer l'élément (n) de [liste]`, `supprimer tous les éléments de [liste]`, `remplacer l'élément (n) de [liste] par …`, et les blocs `élément (n) de [liste]`, `longueur de [liste]`, `[liste] contient … ?`. Le premier élément est le n° 1. En combat, listes du robot (non modifiables) : `ennemis`, `vie des ennemis`, `énergie des ennemis`, `alliés`, `vie des alliés`, `énergie des alliés` — le même numéro désigne le même robot dans les trois listes.
- **Qui tire ?** (Capteurs, combat) : `un ennemi tire ?` / `un allié tire ?` (hexagonaux), `n° de l'ennemi qui tire` / `n° de l'allié qui tire` = numéro dans la liste `ennemis` / `alliés` de celui dont le tir est en vol (le plus récent), 0 sinon.
- **Console** : `écrire … dans la console`, `dire …`, `dire … pendant (n) secondes` (bulle au-dessus du robot). Une case cochée devant une variable ou une liste l'affiche dans la console.

Le bloc en cours d'exécution est surligné en jaune. Plan de travail : molette = zoom, clic dans le vide + glisser = déplacer ; clic droit sur un bloc = dupliquer ; Annuler / Rétablir (boutons, Ctrl+Z, Ctrl+Y). Les séparations palette | code | arène se règlent à la souris.

Sur la carte, il y a une ligne tous les 50 pas et une ligne plus foncée tous les 100 pas, avec des graduations sur les bords. Quand on passe la souris sur la carte, on voit la position et la distance en pas depuis son robot.

## Exporter le jeu (à faire une fois)

1. Dans Godot 4.7.2 : **Éditeur > Gérer les modèles d'export > Télécharger**.
   Il faut les modèles **standard**, pas « mono / .NET ».
2. **Projet > Exporter** :
   - *Web*, qui crée `build/windows/web/index.html` ;
   - *Windows*, qui crée `build/windows/RobotCombat.exe`.
3. Copier le dossier `build/windows/` sur le PC du maître. Le programme y sert lui-même les fichiers du dossier `web/` aux élèves, sur le port 8080. Aucun autre serveur n'est nécessaire.

Le PC du maître peut aussi faire tourner un serveur sans fenêtre :
`RobotCombat.exe --headless -- --server --code=monCode`.
Le maître se connecte alors depuis n'importe quel navigateur, avec « Rejoindre en maître ».

Ports utilisés : **8080** (pages web) et **9080** (jeu, WebSocket).

## Pour les développeurs

```
scripts/core/block_defs.gd   catalogue des blocs (ajouter un bloc ici)
scripts/core/maps.gd         cartes (dessinées en code, monde de 1000 x 1000 pas)
scripts/core/simulation.gd   règles, interpréteur de blocs, capteurs (sans Node, pas de temps fixe)
scripts/net/net.gd           réseau : serveur, élèves, maître, groupes, matchs
scripts/net/web_server.gd    petit serveur HTTP intégré
scripts/ui/                  menu, éditeur de blocs, arène, écrans élève / maître / miroir
scripts/rts/                 mode stratégie : données, simulation, machine à blocs, IA, cartes, écran, éditeur de cartes
assets/sprites/              planches préparées par tools/prepare_sprites.py
```

Le serveur fait tourner toutes les parties (30 pas de simulation par seconde) et envoie 15 images d'état par seconde. Chez le maître, l'écran de chaque élève est reconstruit à partir de son programme et de l'état de son interface : aucune vidéo n'est envoyée, ce qui reste léger même avec 30 élèves.

Tests :

```
godot --headless --path . --script res://tests/test_sim.gd      # règles
godot --headless --path . res://tests/test_ui.tscn             # interface, hors ligne + maître
godot --headless --path . --script res://tests/test_rts.gd      # stratégie : règles, programmes, IA
godot --headless --path . res://tests/test_rts_ui.tscn         # stratégie : écran, éditeur de cartes
godot --headless --path . res://tests/test_rts_net.tscn        # stratégie : partie de la classe
godot --headless --path . -- --server   puis   godot --headless --path . res://tests/test_net.tscn
```

Si les images d'origine changent : `python tools/prepare_sprites.py`. Ce script nettoie le fond du mécha et range ses images dans une grille.
