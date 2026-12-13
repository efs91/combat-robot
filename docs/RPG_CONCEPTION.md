# Mode Jeu de rôle (RPG) des Gloupons : conception technique

Ce document répond au §43 du cahier des charges [RPG.md](../RPG.md). Il décrit ce qui existe, ce qu'on réutilise, ce qu'on crée, et l'ordre de travail. Aucune ligne du mode RPG n'est écrite avant validation de ce document.

---

## 1. État actuel du projet

| Domaine | Fichiers | État |
|---|---|---|
| Langage par blocs (définitions, palette, filtres par mode) | `scripts/core/block_defs.gd` | Complet. Les catégories sont filtrées par mode (`CAT_MODES`, `BLOCK_MODES`) et les blocs par contexte (`SCOPE_CTX`). |
| Éditeur de blocs | `scripts/ui/block_editor.gd`, `puzzle_style.gd` | Complet : variables, listes, variables communes, fonctions à 4 paramètres, groupes. |
| Moteur de programmes, mode Simple/Combat | `scripts/core/simulation.gd` | Un robot par élève, pas de budget par contexte. |
| Moteur de programmes, mode RTS | `scripts/rts/rts_vm.gd` | Le plus abouti : contextes multiples, budget d'instructions (`OPS_ENT`, `OPS_PLAYER`), limite de récursion, événements avec délai anti-répétition, interruption puis reprise d'une tâche (`saved_task`), messages. |
| Simulation autoritaire, pas fixe | `scripts/rts/rts_sim.gd` | Pas de 1/20 s, commandes uniques pour souris, programmes et IA (`command()`), brouillard par joueur, vue filtrée par joueur (`view(pid)`), sauvegarde/chargement (`save_state` / `load_state`). |
| Réseau | `scripts/net/net.gd` | WebSocket via l'API multiplayer de Godot, un serveur dédié (`--server`), des « salles » par classe, une partie RTS par classe. Pas de monde persistant. |
| Comptes et classes | `scripts/net/accounts.gd` | Fichier JSON unique `data/comptes.json` : jetons de session, classes, messages. |
| Débogage | `rts_screen.gd` + `rts_vm.gd` | Surbrillance du bloc, pause, pas à pas, variables, bulles, console avec limitation des répétitions. |
| Sons | `scripts/core/sfx.gd` | Autoload `Sfx`. |
| Docker | `Dockerfile`, `docker-compose.yml` | Une image, cibles `server` et `web-files`. Le serveur écoute sur 127.0.0.1:9080 et Apache relaie `/ws`. Données dans le volume `./data`. |
| Graphismes des Gloupons | `gloupon_spritesheet.png`, `Fiche de personnage du gloupon.png` | Planche du personnage déjà disponible. |

## 2. Systèmes réutilisables tels quels

- **Définitions de blocs et éditeur** : on ajoute des catégories `rpg_*` réservées au mode `"rpg"` via `CAT_MODES`, comme `r_*` pour le RTS.
- **Contrat « une seule entrée pour les ordres »** : la fonction `command(pid, cmd)` du RTS devient le modèle de `RpgSim.command()`. La souris, les programmes, les compagnons et les bots passent par la même validation (§38).
- **Arbitrage action manuelle / programme** : la mécanique `saved_task` et `manual` du RTS (§27).
- **Budget d'instructions, limite de récursion, délai entre événements** (§39).
- **Zones** : `zone_new` et `zone_center` du RTS, plus le suivi d'une entité (§31).
- **Comptes, jetons de session, classes** : `Accounts`.
- **Outils de débogage** : même panneau que le RTS.
- **Thème d'interface, sons, menu des modes** : `UiTheme`, `Sfx`, `ModeMenu` (on y ajoute une 4ᵉ carte).

## 3. Systèmes à compléter

| Système | Modification | Justification |
|---|---|---|
| Moteur de programmes | Extraire le cœur commun de `rts_vm.gd` dans une classe `BlockVM` : contrôle, opérateurs, variables, listes, fonctions, messages, budget. `RtsVM` et `RpgVM` en héritent et n'ajoutent que leurs actions et capteurs. | Éviter une 3ᵉ copie de l'interpréteur (§28 : « réutiliser le moteur commun »). Les tests RTS existants garantissent qu'on ne casse rien. |
| Réseau | Ajouter un rôle « joueur RPG » et des messages dédiés (`rpg_*`). | Le monde persistant a d'autres besoins qu'une partie de classe : connexion et déconnexion libres, intérêt par zone. |
| Comptes | Ajouter `characters: [ids]` par utilisateur et une vérification de jeton pour le serveur RPG (§4). | Les personnages appartiennent à un compte. |
| Menu des modes | 4ᵉ carte « Jeu de rôle ». | |

## 4. Nouveaux systèmes

```
scripts/rpg/
  rpg_data.gd        lecture des données rpg/*.json (monstres, objets, compétences, villes, quêtes, règles)
  rpg_world.gd       un monde : secteurs, entités, horloge, sauvegardes (pas de rendu)
  rpg_sim.gd         règles : déplacement, combat, butin, progression, économie (appelé par rpg_world)
  rpg_nav.gd         A* par tuile + graphe des passages entre secteurs
  rpg_vm.gd          extends BlockVM : actions et capteurs RPG
  rpg_store.gd       persistance (personnages, monde, journal des transactions)
  rpg_server.gd      point d'entrée du serveur RPG (connexions, intérêt par zone, envoi des vues)
  rpg_screen.gd      client : interface MMORPG
  rpg_view.gd        client : dessin du monde par secteurs
rpg/*.json           toutes les valeurs d'équilibrage (rien en dur, §38)
tools/gen_rpg.py     génère les tables (courbes, 50 monstres, objets par degré) comme gen_regles_rts.py
```

Séparation demandée au §38 : la simulation (`rpg_world`, `rpg_sim`) ne connaît ni l'interface ni le réseau. La même simulation tourne sur le serveur et, en solo hors ligne, dans le navigateur, comme le RTS aujourd'hui.

## 5. Architecture serveur

- **Le serveur fait autorité** sur tout (§4) : le client n'envoie que des commandes (`{"k": "move", "x":…, "y":…}`), des programmes et des choix d'interface. Il ne reçoit qu'une vue filtrée.
- **Horloge** : pas de 1/10 s pour la simulation, programmes exécutés au même pas avec un budget par contexte. On réduit à 1/2 s pour les secteurs sans joueur (§13 et §39).
- **Intérêt par zone** : chaque joueur reçoit les entités de son secteur et des 8 voisins (un carré 3 × 3), 5 fois par seconde, en différentiel (seulement ce qui a changé). Les monstres lointains ne sont jamais envoyés (§13).
- **Recherches spatiales** : grille de secteurs de 32 × 32 tuiles. Chaque secteur garde la liste de ses entités (« le monstre le plus proche » ne parcourt que 9 secteurs).
- **Programmes côté serveur** (§33) : ils continuent si l'onglet du navigateur ralentit. Ils s'arrêtent à la déconnexion, et le personnage quitte le monde.

## 6. Architecture Docker

> **Ce qui est en place aujourd'hui** : les mondes RPG tournent dans le serveur de jeu existant (conteneur `game`). Ils utilisent la même connexion WebSocket et les mêmes comptes, et leurs données sont dans `data/rpg/<monde>/`. Le monde `main` est réservé aux serveurs avec comptes. Chaque classe a son monde `classe_<code>`. Un monde sans joueur connecté ne tourne pas : pas de progression hors connexion. Les sauvegardes se font toutes les 60 s, à la déconnexion et à l'arrêt du serveur.
>
> Comme `RpgWorld` ne dépend ni du réseau ni de l'interface, le déplacer plus tard dans son propre conteneur (ci-dessous) se limite à une affaire de configuration, quand le nombre de joueurs le justifiera.

### Cible (plus tard)

Même image, une nouvelle cible de lancement :

```yaml
  rpg:
    build: {context: ., target: server}
    command: ["godot", "--headless", "--path", "/game", "--", "--rpg", "--world=main"]
    environment:
      DATA_DIR: /data
      AUTH_URL: http://game:9081/internal/auth   # vérification des jetons par le serveur des comptes
    volumes: ["./data:/data"]
    ports: ["127.0.0.1:9082:9082"]               # Apache relaie /rpg-ws
    stop_grace_period: 30s                       # arrêt propre : sauvegarde complète sur SIGTERM
    healthcheck: {test: ["CMD", "test", "-f", "/data/rpg/main/alive"], interval: 30s}
    restart: unless-stopped
```

**Choix recommandé pour les mondes Classroom** : un seul conteneur `rpg-classes` héberge tous les petits mondes de classe. Chacun a son dossier `/data/rpg/<code_classe>/` et ses règles. Le monde principal reste seul dans son conteneur.

L'autre option, un conteneur lancé à la demande par classe, oblige à donner au serveur de jeu l'accès au socket Docker. C'est un risque de sécurité important, que j'écarte.

- **Comptes centralisés** : le serveur actuel garde `comptes.json` et répond à une route interne `/internal/auth`. Elle n'est accessible que sur le réseau Docker et n'est jamais publiée. Le serveur RPG n'écrit jamais dans le fichier des comptes.
- **Journaux** : sortie standard, lue par `docker logs`.
- **Disponibilité** : un fichier `alive` réécrit toutes les 10 s.
- **Sauvegardes** : copie datée du dossier du monde chaque nuit, 7 copies gardées. La restauration consiste à recopier le dossier puis relancer le conteneur.

## 7. Modèle de données persistantes

```
/data/rpg/<monde>/
  monde.json            règles du monde (multiplicateurs), économie des villes, horloge, compteur d'identifiants
  persos/<id>.json      un fichier par personnage
  journal.log           une ligne par transaction (or, objet créé, détruit, vendu…) : audit et anti-duplication
  sauvegardes/AAAA-MM-JJ/
```

Personnage (§5) :

```json
{"id": "p17", "compte": "u4", "nom": "Bidule", "couleur": "#4fc3f7", "apparence": {"corps": 2, "yeux": 1, "chapeau": 0},
 "niveau": 7, "xp": 1820, "sp": 340, "str": 18, "int": 12, "points_libres": 3,
 "maitrises": {"epee": 7, "feu": 3}, "competences": {"coup_bouclier": 2, "boule_feu": 1},
 "equipement": {"arme": "o881", "torse": "o902"}, "inventaire": ["o881", "o902", "o950"], "stockage": [], "or": 1530,
 "objets": {"o950": {"type": "potion_vie_1", "qte": 12}},
 "montures": [], "familiers": [], "compagnons": [], "metiers": {"marchand": {"niv": 1, "xp": 0}},
 "metier_actif": "", "quetes": {"q_principale_1": {"etat": "en_cours", "compteurs": {"gloubis": 3}}},
 "guilde": "", "programmes": {"principal": [], "farming": [], "familier": []},
 "position": {"monde": "main", "x": 1520, "y": 880, "ville_retour": "ville_1"}, "version": 41}
```

- **Identifiants persistants** pour personnages, objets et programmes : un compteur par monde, jamais réutilisé (§38).
- **Écriture sûre** : on écrit dans un fichier temporaire puis on le renomme (atomique). Sauvegarde toutes les 60 s, à la déconnexion et à l'arrêt du conteneur (§5).
- **Anti-duplication** : un objet n'existe que dans un seul conteneur (sol, inventaire, stockage, équipement). Chaque déplacement d'objet ou d'or passe par une seule fonction `transfert()`, qui vérifie, écrit dans le journal et marque le personnage « à sauvegarder ». Le numéro `version` refuse un fichier plus ancien que celui déjà chargé.

## 8. Monde et secteurs

- Tuiles de 32 px. Secteurs de 32 × 32 tuiles. Première région : 6 × 6 secteurs, soit environ 6 000 px de côté (une ville plus une région de niveaux 1 à 20).
- Carte décrite dans les données (`rpg/regions/*.json` : biome, routes, zones de monstres, positions des PNJ). Les tuiles sont générées par le code de façon déterministe à partir d'une graine, comme le RTS. Seules les modifications sont stockées.
- **Client** : charge le secteur courant et ses 8 voisins, précharge l'anneau suivant quand le joueur approche d'un bord, décharge au-delà de 2 secteurs (§13). Dessin par `TileMapLayer` avec un atlas par biome. Les animations ne tournent que pour les entités visibles.
- **Navigation** : A* par tuile limité à une fenêtre de 3 × 3 secteurs. Pour un long trajet (« aller à la ville 2 »), un graphe des passages entre secteurs donne une suite d'étapes, puis A* local à chaque étape.
- Donjons : des cartes séparées (instances), chargées par un écran de transition (§19).

## 9. Catalogue des blocs de programmation

Tous les blocs sont disponibles dès le départ (§28). Un bloc dont le prérequis manque renvoie une phrase claire dans la bulle et la console.

| Catégorie | Blocs (premiers à réaliser en gras) |
|---|---|
| Déplacement | **aller à x y**, **aller vers [entité]**, **aller à la ville [v]**, aller vers le PNJ [p], suivre, patrouiller, explorer la zone, distance jusqu'à, monter / descendre de monture, se téléporter vers [v] |
| Combat | **cibler le monstre le plus proche**, cibler le monstre [espèce] / de niveau entre a et b / [champion·géant·unique], **attaquer la cible**, **utiliser la compétence [c]**, compétence [c] prête ?, cible à portée ?, cible hostile ?, arrêter le combat, battre en retraite, protéger / soigner / ressusciter [perso] |
| Moi | **niveau**, xp, sp, **vie**, **% vie**, mana, **% mana**, STR, INT, points libres, maîtrise de [arbre], effet [e] actif ?, usure de [emplacement] |
| Inventaire | **places libres**, **nombre de [objet]**, chercher [objet], **ramasser les objets proches [filtre]**, **utiliser [objet]**, équiper / déséquiper, comparer, déposer / retirer du stockage, acheter / vendre [objet] [n], réparer |
| Progression | **ajouter un point STR / INT**, monter la maîtrise [arbre], apprendre / améliorer [compétence], prérequis de [c] remplis ?, réinitialiser [c] |
| Alchimie | peut être amélioré ?, niveau +n de [emplacement], chance de réussite, utiliser élixir, utiliser pierre, résultat de la dernière amélioration |
| Quêtes | quêtes disponibles, accepter, objectif de, progression de, rendre la quête, abandonner |
| Commerce | villes, prix de [marchandise] à [ville], stock, bénéfice prévu, acheter / vendre marchandise, charger la monture, capacité, étoiles du convoi, chercher chasseur / caravane / voleur, accepter l'escorte |
| Groupe et compagnons | créer / inviter / accepter / quitter, membres, vie du membre n, membre en difficulté, recruter, ordre au compagnon, lancer / arrêter le programme du compagnon, entrer dans le donjon |
| Communication | envoyer à [perso / groupe / familier / compagnon], message reçu, valeur du message, événement personnalisé |
| Événements | démarrage, **niveau gagné**, message reçu, monstre détecté, **attaqué**, **vie sous n %**, mana sous n %, monstre vaincu, objet au sol, **inventaire plein**, plus de potion, équipement abîmé, compétence prête, quête terminée, compagnon en difficulté, voleur détecté, caravane attaquée, monture blessée, arrivée en ville, **mort**, résurrection, action échouée |

Les blocs génériques (contrôle, opérateurs, variables, listes, fonctions, zones, console) viennent du moteur commun.

## 10. Règles de progression (valeurs initiales, toutes dans `rpg/regles.json`)

| Élément | Formule de départ |
|---|---|
| XP pour passer du niveau n à n+1 | `round(80 × n^1.9)` : 80 au niveau 1, ≈ 6 300 au niveau 10, ≈ 500 000 au niveau 99 |
| XP d'un monstre de niveau m | `round(12 × m^1.5)` × variante (normal 1, champion 3, géant 8, unique 40, groupe 5) |
| Écart de niveau (joueur de niveau p) | XP × `clamp(1 − 0,1 × max(0, p − m − 3), 0,1, 1)` ; monstre beaucoup plus fort : plafonné à ×1,5 |
| SP d'un monstre | XP ÷ 6 |
| Points par niveau | 3 à répartir (STR / INT) |
| Vie | 60 + 12 × niveau + 10 × STR |
| Mana | 40 + 8 × niveau + 10 × INT |
| Dégâts physiques / magiques | arme × (1 + STR / 50) ; arme × (1 + INT / 50) |
| Coup critique / esquive / blocage | 5 % / 3 % / 15 % avec un bouclier (modifiés par l'équipement) |
| Limite globale de maîtrise | 300 points au total (un arbre plafonne au niveau du personnage) |
| Mort | perte de 2 % de l'XP du niveau (jamais de perte de niveau), retour en ville |
| Partage en groupe (§17) | XP répartie selon le niveau² des membres proches (< 600 px) ; un membre de plus de 15 niveaux sous le monstre ne reçoit que 10 % de sa part (anti power-leveling) ; bonus de groupe +10 % par membre |
| Alchimie (§10) | réussite +1 à +10 : 100, 90, 80, 65, 50, 40, 30, 20, 15, 10 % ; échec à partir de +4 : retour au niveau −1 ; jamais de destruction |

Noms de rareté originaux (§9, à valider) : **Commun, Pétillant, Étoilé, Lunaire, Solaire**.

## 11. Règles commerciales (phase 6)

- Chaque ville a pour chaque marchandise un stock S et une demande D. Prix d'achat = `base × clamp((D / S)^0,5, 0,4, 2,5)`. Les prix sont bornés : jamais nuls, jamais excessifs (§22).
- Toutes les 5 minutes, S et D reviennent de 5 % vers leurs valeurs d'équilibre (régulation).
- Étoiles du convoi : `1 + floor(valeur transportée / palier)`, plafonnées à 5. La probabilité d'embuscade et les points d'apparition des voleurs suivent les étoiles.
- Téléportation refusée avec des marchandises (§12). Les blocs de commerce voient les mêmes prix que la fenêtre de commerce (§22).
- Bots marchands, chasseurs et voleurs : leurs programmes sont écrits en blocs et tournent dans `RpgVM`, avec les mêmes règles que les joueurs. Leur nombre se règle sur le nombre de joueurs connectés (§23).

## 12. Risques techniques

| Risque | Parade |
|---|---|
| Performance du GDScript côté serveur (10 joueurs, 10 compagnons, ~400 monstres, programmes) | Pas de 1/10 s, secteurs vides ralentis, budget d'instructions, grille spatiale. Mesure de la charge dès la phase 2 avec 30 personnages programmés. |
| Bande passante en WebGL | Intérêt par zone, différentiel, tableaux compacts comme le RTS (`[id, type, x, y, …]`). |
| Duplication d'objets ou d'or | Fonction unique `transfert()`, journal, écritures atomiques, version des fichiers. |
| Perte de données lors d'une mise à jour | Sauvegarde complète sur SIGTERM, `stop_grace_period`, sauvegardes datées. |
| Volume d'images (50 monstres, 10 degrés d'équipement) | Variantes par teinte, taille et accessoire (§14). Images faites par l'IA d'images (voir §15) ; en attendant, dessins provisoires dans le code. Sons générés avec ComfyUI en local. |
| Ampleur du projet | Tranche verticale d'abord (phases 1 à 3) avant d'étendre le contenu. |
| Régression du RTS lors de l'extraction de `BlockVM` | `test_rts` et `test_sim` passent avant et après. |

## 13. Plan d'implémentation détaillé

Chaque étape se termine par une version jouable, des tests logiques sans affichage et une publication.

**Phase 1, fondations (en cours de validation)**
1. Carte « Jeu de rôle » dans le menu, écran vide du mode.
2. `rpg_data.gd` et `rpg/regles.json` minimal.
3. `rpg_world.gd` : secteurs, entités, pas fixe, commande `move`, A*.
4. `rpg_store.gd` : création, chargement et sauvegarde d'un personnage (fichier temporaire puis renommage).
5. Écran client : création du Gloupon (nom, couleur, apparence), carte par secteurs, déplacement au clic.
6. Mode solo hors ligne (le monde tourne dans le navigateur, sauvegarde dans `user://`).
7. `rpg_server.gd` + service Docker `rpg` + vérification des jetons : connexion, déconnexion, retour à la même position.

**Phase 2, premier environnement** : ville 1 (PNJ marchand de potions et téléporteur), région 1 (6 espèces de monstres, variantes champion et géant), combat automatique, XP/SP, STR/INT, inventaire, équipement de degré 1, butin au sol, potions.

**Phase 3, programmation** : extraction de `BlockVM`, `RpgVM`, blocs en gras du §9, événements prioritaires (vie basse → potion → reprise), farming automatique, arbitrage manuel/programme, débogage.

**Phase 4, compétences et alchimie (faite)** : 10 arbres (épée, lance, archerie, dagues, feu, glace, foudre, terre, soins, soutien), maîtrises payées en SP (≤ niveau du personnage, total ≤ 300, +1 % de dégâts d'arme ou +2 % de compétence par niveau), 30 compétences (attaque, zone, coups multiples, élan, poison, ralentissement, soins, effets temporaires, passifs), PNJ Maître Hop, fenêtre Compétences (K), barre rapide (touches 1 à 9 + clic du milieu, glisser-déposer des compétences, potions et parchemins ; vente par glisser-déposer chez le marchand), alchimie par élixirs (+1 à +10, chances décroissantes, recul à partir de +4), catégorie de blocs « Compétences », 3 quêtes (apprendre, combo programmé, alchimie).

**Phase 5, jeu ensemble (faite en partie)** : groupes de 6 (invitation, XP partagée à moins de 700 px avec +10 % par membre, quêtes de chasse partagées, cadres du groupe), duel amical consenti hors des villes (personne n'est K.O.), soin d'un allié, résurrection par parchemin, familiers (Fouineur qui ramasse le butin, Luciole qui soigne), blocs d'entraide. Restent : donjons instanciés, compagnons PNJ.

**Phase 8, outils du professeur (faite)** : onglet « Jeu de rôle » de l'écran professeur : multiplicateurs XP / SP / or / butin, commandes libres ou programmes seulement, pause du monde, tout le monde en ville, arrêt des programmes, message à la classe, liste des Gloupons connectés (lieu, vie, tâche, programme) avec lecture du programme de chaque élève. Réglages sauvegardés avec le monde.

**Phase 7, contenu (faite en partie)** : carte 384 × 384 en 4 régions (plaine 1-12, marais 12-25, désert 25-40, neige 40-60), 5 villes (Gloupville, Bourg-Moussu, Sablonnet, Givreport et Carrefour au centre) avec marchands, forgeron, coffre et téléporteur (voyage payant, bloc « voyager jusqu'à »), 35 monstres dont 4 uniques, trophées à revendre, ~30 quêtes. Les coordonnées des blocs gardent le repère de la région 1 (y négatif au sud).

**Phases 6 et 9** : commerce (caravanes, métiers), finitions. Chacune se termine par ses scénarios du §42.

## 14. Critères de validation

On reprend les scénarios du §42. Chacun devient un test automatique sans affichage, comme `tests/test_rts.gd` : un monde simulé, des commandes, des vérifications. Premiers tests prévus :

- Créer un personnage, le sauvegarder, recharger le monde : position, niveau et inventaire identiques.
- Arrêter le serveur (SIGTERM) puis le relancer : aucune perte.
- Un programme seul fait passer un personnage du niveau 1 au niveau 5 (cibler, attaquer, potion sous 30 %, ramasser).
- Boucle infinie dans un programme : le monde continue.
- Une déconnexion arrête les programmes : aucune XP gagnée hors connexion.
- Tenter de vendre deux fois le même objet : refusé.

## 15. Fiche des images et des sons à produire

Le jeu charge automatiquement les PNG par identifiant. Les dessins de secours servent si un fichier manque.

Les sprites sont des PNG à fond transparent, en vue de dessus légèrement de face (comme les bâtiments du RTS), dans le style cartoon des Gloupons.

| Dossier | Nom du fichier | Taille | Contenu |
|---|---|---|---|
| `assets/rpg/monstres/` | `<id du monstre>.png` (`gloubi`, `piquerat`, `champignard`, `bourdonnet`, `loupiot`, `crapouille`, `souchebou`, `roi_gloubi`, `grenouillard`, `moustiquet`, `vasard`, `serpenteau`, `champimoisi`, `loup_brume`, `feu_follet`, `vieille_souche`, `reine_grenouille`, `scorpinou`, `cactouille`, `vautouri`, `serpent_sable`, `momiot`, `golem_sable`, `djinnou`, `scarabouille`, `pharaon_scarabee`, `pingouinet`, `bonhomme_neige`, `loup_givre`, `cristallin`, `yetiot`, `chouette_neige`, `spectre_givre`, `golem_glace`, `roi_yeti`) | 128 × 128 | Le monstre seul, les pieds en bas au centre, tourné vers la droite |
| `assets/rpg/pnj/` | `<id du PNJ>.png` (`marchand_potions`, `marchand_armes`, `marchand_armures`, `marchand_bijoux`, `forgeron`, `stockage`, `entraineur`, `maitre_quetes`, `teleporteur_1`, `teleporteur_2`, `teleporteur_3`, `teleporteur_4`, `teleporteur_5`, `v2_potions`, `v2_armes`, `v2_armures`, `v2_bijoux`, `v2_forgeron`, `v2_coffre`, `v2_quetes`, `v3_potions`, `v3_armes`, `v3_armures`, `v3_bijoux`, `v3_forgeron`, `v3_coffre`, `v3_quetes`, `v4_potions`, `v4_armes`, `v4_armures`, `v4_bijoux`, `v4_forgeron`, `v4_coffre`, `v4_quetes`, `v5_potions`, `v5_armes`, `v5_armures`, `v5_bijoux`, `v5_forgeron`, `v5_coffre`) | 128 × 128 | Un Gloupon habillé selon son métier |
| `assets/rpg/familiers/` | `fouineur.png`, `luciole.png` | 64 × 64 | Le petit animal seul, tourné vers la droite |
| `assets/rpg/animations/monstres/` | `<id du monstre>.png` | 384 × 128 | Trois cases horizontales : repos, déplacement, attaque |
| `assets/rpg/animations/familiers/` | `<id du familier>.png` | 192 × 64 | Trois cases horizontales : repos, déplacement 1, déplacement 2 |
| `assets/rpg/effets/` | `<id de la compétence>.png` | 512 × 128 | Quatre cases de 128 × 128. Pour les projectiles, les deux premières représentent le vol et les deux dernières l’impact |
| `assets/rpg/objets/` | `<id de l'objet>.png` (ex. `potion_vie_1`, `epee_1`, `torse_lourde_1`, `gelee`, `or`) | 64 × 64 | L'objet seul, centré |
| `assets/rpg/tuiles/` | `herbe.png`, `foret.png`, `eau.png`, `chemin.png`, `pave.png`, `sable.png`, `neige.png`, `boue.png` | 256 × 256, raccordables | Textures continues pour les sols, les chemins et l’eau animée |
| `assets/rpg/tuiles/` | Arbres, rochers, remparts, fleurs et petits décors | PNG transparents, taille variable | Les arbres, rochers et remparts se superposent aux personnages selon leur profondeur |

La liste complète des identifiants est dans `rpg/regles.json` (sections `monstres`, `pnj`, `objets`).

Dans les planches d'animation, les pieds sont alignés à environ 90 % de la hauteur de chaque case. Le jeu retourne le profil vers la gauche selon la direction. Le serveur transmet le moment du coup, du sort, du soin et du ramassage. Les PNJ restent en place, avec une respiration au repos et un geste d'accueil quand on leur parle.

Sons (ComfyUI) à ajouter dans `assets/sfx/` : `rpg_coup.ogg`, `rpg_magie.ogg`, `rpg_niveau.ogg`, `rpg_potion.ogg`, `rpg_ramasse.ogg`, `rpg_achat.ogg`, `rpg_ko.ogg`, `music_rpg.ogg`. En attendant, le jeu réutilise les sons du RTS.

### Liste complète des images d'objets (`assets/rpg/objets/`, 64 × 64)

Une **planche par famille** : toutes les variantes côte à côte, en cases carrées de 64 × 64, de gauche à droite. Armes, armures, boucliers, bijoux et élixirs : 10 cases (degré 1 à 10), soit une image de 640 × 64 (ex. `epee.png` : case 1 = `epee_1`… case 10 = `epee_10`). Potions : 5 cases (I à V), 320 × 64. Parchemins, sifflets et butin : une seule case, 64 × 64. Une image au nom exact (`epee_7.png`) reste prioritaire. Plus : `or.png` (tas de pièces au sol, 64 × 64).

**Armes (tous les degrés)** (8)

- `epee.png` : Épée
- `lame.png` : Lame
- `lance.png` : Lance
- `hallebarde.png` : Hallebarde
- `arc.png` : Arc
- `dagues.png` : Dagues
- `baton.png` : Bâton magique
- `sceptre.png` : Sceptre

**Armures (tous les degrés)** (18)

- `casque_lourde.png` : Bonnet lourde
- `epaules_lourde.png` : Épaulières lourde
- `torse_lourde.png` : Plastron lourde
- `gants_lourde.png` : Gants lourde
- `pantalon_lourde.png` : Jambières lourde
- `bottes_lourde.png` : Bottes lourde
- `casque_intermediaire.png` : Bonnet intermédiaire
- `epaules_intermediaire.png` : Épaulières intermédiaire
- `torse_intermediaire.png` : Plastron intermédiaire
- `gants_intermediaire.png` : Gants intermédiaire
- `pantalon_intermediaire.png` : Jambières intermédiaire
- `bottes_intermediaire.png` : Bottes intermédiaire
- `casque_legere.png` : Bonnet légère
- `epaules_legere.png` : Épaulières légère
- `torse_legere.png` : Plastron légère
- `gants_legere.png` : Gants légère
- `pantalon_legere.png` : Jambières légère
- `bottes_legere.png` : Bottes légère

**Boucliers et bijoux** (4)

- `bouclier.png` : Bouclier
- `collier.png` : Collier
- `boucles.png` : Boucles d'oreilles
- `anneau.png` : Anneau

**Potions, élixirs, parchemins, sifflets** (9)

- `elixir_arme.png` : Élixir d'arme
- `elixir_armure.png` : Élixir d'armure
- `elixir_bijou.png` : Élixir de bijou
- `potion_vie.png` : Potion de vie
- `potion_mana.png` : Potion de mana
- `parchemin_retour.png` : Parchemin de retour
- `sifflet_fouineur.png` : Sifflet du Fouineur
- `sifflet_luciole.png` : Sifflet de la Luciole
- `parchemin_resurrection.png` : Parchemin de résurrection

**Butin à revendre** (35)

- `gelee.png` : Gelée de gloubi
- `piquant.png` : Piquant de piquerat
- `chapeau_champi.png` : Chapeau de champi
- `aile_bourdon.png` : Aile de bourdon
- `croc_loupiot.png` : Croc de loupiot
- `bave_crapouille.png` : Bave de crapouille
- `ecorce.png` : Écorce vivante
- `couronne_gloubi.png` : Couronne du Roi Gloubi
- `grenouillard_trophee.png` : Patte de grenouillard
- `moustiquet_trophee.png` : Dard de moustiquet
- `vasard_trophee.png` : Boue magique
- `serpenteau_trophee.png` : Écaille verte
- `champimoisi_trophee.png` : Spore violette
- `loup_brume_trophee.png` : Fourrure brumeuse
- `feu_follet_trophee.png` : Lueur bleue
- `vieille_souche_trophee.png` : Racine ancienne
- `reine_grenouille_tresor.png` : Trésor de Reine Grenouille
- `scorpinou_trophee.png` : Pince de scorpinou
- `cactouille_trophee.png` : Épine de cactus
- `vautouri_trophee.png` : Plume du désert
- `serpent_sable_trophee.png` : Écaille dorée
- `momiot_trophee.png` : Bandelette
- `golem_sable_trophee.png` : Cœur de sable
- `djinnou_trophee.png` : Fumée magique
- `scarabouille_trophee.png` : Carapace brillante
- `pharaon_scarabee_tresor.png` : Trésor de Pharaon Scarabée
- `pingouinet_trophee.png` : Plume de pingouin
- `bonhomme_neige_trophee.png` : Carotte gelée
- `loup_givre_trophee.png` : Croc de glace
- `cristallin_trophee.png` : Éclat de cristal
- `yetiot_trophee.png` : Poil de yéti
- `chouette_neige_trophee.png` : Plume givrée
- `spectre_givre_trophee.png` : Souffle glacé
- `golem_glace_trophee.png` : Cœur de glace
- `roi_yeti_tresor.png` : Trésor de Roi Yéti

Total : 75 images.

### Icônes des compétences (facultatif)

- `assets/rpg/competences/<id>.png`, 64 × 64 : `coup_puissant`, `tourbillon`, `garde`, `perce`, `balayage`, `charge`, `fleche_double`, `pluie_fleches`, `oeil_aigle`, `pique`, `poison`, `ombre`, `boule_feu`, `brasier`, `meteore`, `eclat_glace`, `blizzard`, `armure_givre`, `eclair`, `chaine`, `orage`, `rocher`, `seisme`, `peau_pierre`, `soin`, `soin_zone`, `regeneration`, `force`, `sagesse`, `vitesse`.
- `assets/rpg/arbres/<id>.png`, 64 × 64 (icône de la maîtrise) : `epee`, `lance`, `archerie`, `dagues`, `feu`, `glace`, `foudre`, `terre`, `soins`, `soutien`.

Sans image, le jeu affiche un carré de la couleur de la maîtrise avec les initiales.
