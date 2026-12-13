# Développement du mode RPG multijoueur des Gloupons

## 1. Contexte du projet

Le projet est un jeu vidéo éducatif développé avec Godot, destiné à apprendre la programmation aux enfants à travers différents modes de jeu.

Le jeu fonctionne dans un navigateur grâce à l'export Web de Godot et utilise une représentation graphique 2D en vue du dessus, dans un univers cartoon, coloré et enfantin : celui des Gloupons.

Le projet dispose déjà, totalement ou partiellement, des systèmes suivants :

- Langage de programmation visuel par blocs, similaire à Scratch.
- Variables, listes et fonctions personnalisées.
- Événements et messages.
- Outils de débogage.
- Sauvegarde et chargement des programmes.
- Système multijoueur.
- Gestion des comptes utilisateurs.
- Système Classroom.
- Mode RTS programmable en cours de conception ou de développement.

L'objectif est de créer un nouveau mode de jeu inspiré des MMORPG traditionnels, et plus particulièrement de Silkroad Online.

Il ne s'agit pas de créer un MMORPG accueillant des milliers de joueurs, mais un RPG multijoueur persistant destiné à des groupes de 5 à 10 joueurs simultanément, tout en restant entièrement jouable en solo.

Analyser le projet existant avant toute implémentation afin de réutiliser les fonctionnalités communes aux différents modes de jeu.

## 2. Principes fondamentaux

- Monde multijoueur persistant.
- Jeu accessible depuis un navigateur.
- Graphismes 2D en vue du dessus.
- Univers original des Gloupons.
- 100 niveaux de personnage.
- 5 villes.
- 50 espèces de monstres.
- 50 quêtes initiales.
- 10 degrés d'équipement.
- Développement libre du personnage sans classe imposée.
- Métiers de marchand, chasseur et voleur.
- Donjons et boss.
- Montures et familiers.
- Guildes et groupes.
- Programmation intégrale des personnages et de leurs compagnons.

Reprendre les principes de gameplay de Silkroad Online sans reproduire ses personnages, ses graphismes, ses cartes ou ses autres éléments artistiques.

La programmation doit constituer une mécanique centrale du jeu et non une fonctionnalité secondaire.

## 3. Environnements de jeu

### Monde persistant

Le monde principal est accessible en permanence.

- Les joueurs peuvent se connecter indépendamment les uns des autres.
- Tous les joueurs sont soumis aux mêmes règles.
- L'économie évolue dans le temps.
- Les monstres réapparaissent.
- Les bots exercent leurs activités.
- Les caravanes commerciales circulent.
- Les personnages et leur progression sont sauvegardés.
- Un joueur peut jouer seul ou rejoindre d'autres joueurs.

Lorsqu'un personnage se déconnecte, il disparaît du monde et ses programmes sont suspendus. Il ne peut pas continuer à combattre ou à gagner de l'expérience hors connexion.

### Monde Classroom

Le professeur peut disposer d'un monde indépendant du monde principal.

Il utilise les mêmes mécaniques et le même contenu, mais possède ses propres règles et données persistantes.

Le professeur peut notamment :

- Créer et gérer son monde.
- Inviter ses élèves.
- Configurer les multiplicateurs d'XP, de SP, d'or et de butin.
- Créer des objectifs pédagogiques.
- Faire apparaître des monstres et des boss.
- Organiser des activités commerciales.
- Organiser des compétitions.
- Observer les personnages.
- Consulter les programmes des élèves.
- Consulter leurs erreurs de programmation.
- Téléporter les personnages.
- Distribuer des équipements.
- Modifier les règles du PvP.
- Mettre la simulation en pause.

Les modifications effectuées par un professeur ne doivent jamais affecter l'économie ou la progression du monde principal.

## 4. Architecture serveur et Docker

Prévoir une architecture permettant d'héberger plusieurs mondes indépendants à partir d'une même version du serveur de jeu.

Chaque monde peut être lancé dans un conteneur Docker.

Prévoir :

- Une image Docker commune.
- Une configuration indépendante par monde.
- Des données persistantes.
- Une identification unique de chaque monde.
- Une gestion centralisée des comptes, si compatible avec l'architecture existante.
- Une séparation des données de progression entre le monde principal et les mondes Classroom.
- Des mécanismes de sauvegarde et de restauration.
- Des journaux serveur.
- Des contrôles de disponibilité du serveur.
- Un arrêt propre des instances.

Le redémarrage ou la mise à jour d'un conteneur ne doit pas entraîner la perte de la progression des joueurs.

Le serveur fait autorité sur l'état du monde, les déplacements, les combats, les récompenses, les inventaires, les transactions et l'exécution des programmes.

Le client Web ne doit jamais pouvoir modifier directement les valeurs persistantes d'un personnage.

## 5. Création et sauvegarde des personnages

Chaque joueur peut créer plusieurs Gloupons.

La création permet notamment de personnaliser :

- Le nom.
- La couleur.
- L'apparence.
- Les éléments cosmétiques.

Aucune classe n'est choisie lors de la création.

Les personnages évoluent librement en fonction des armes, caractéristiques et compétences développées.

Chaque personnage conserve :

- Son niveau.
- Son expérience.
- Ses SP.
- Ses caractéristiques.
- Ses compétences.
- Ses maîtrises.
- Son équipement.
- Son inventaire.
- Son argent.
- Ses montures.
- Ses familiers.
- Ses compagnons.
- Ses métiers.
- Ses quêtes.
- Sa guilde.
- Ses programmes.
- Sa dernière position valide.

Prévoir une sauvegarde automatique régulière et une sauvegarde lors de la déconnexion.

## 6. Progression du personnage

Le niveau maximal est fixé à 100.

Deux systèmes de progression indépendants sont utilisés.

### XP — Points d'expérience

L'XP permet de monter en niveau.

Elle est obtenue notamment en combattant des monstres et en accomplissant des quêtes.

La quantité nécessaire augmente progressivement avec le niveau.

### SP — Points de compétence

Les SP permettent de développer les compétences et les niveaux de maîtrise.

Ils sont obtenus notamment en combattant des monstres et en accomplissant certaines quêtes.

Les courbes d'expérience, de SP et les récompenses doivent être configurables.

### Caractéristiques

Le personnage possède deux caractéristiques principales :

- STR : Force.
- INT : Intelligence.

La STR influence notamment les points de vie et les dégâts physiques.

L'INT influence notamment les points de mana et les dégâts magiques.

À chaque montée de niveau, le joueur reçoit des points qu'il peut répartir librement entre STR et INT.

Les caractéristiques secondaires sont calculées à partir des caractéristiques principales, des équipements, des compétences et des effets temporaires.

L'attribution des points doit également pouvoir être programmée.

## 7. Armes et spécialisations

Aucune classe de personnage n'est imposée.

Les armes et les compétences déterminent le style de jeu.

Prévoir les catégories d'armes suivantes :

- Épée et bouclier.
- Lame.
- Lance.
- Hallebarde.
- Arc.
- Dagues.
- Bâton magique.
- Sceptre.

Chaque catégorie possède ses propres caractéristiques, animations et compétences compatibles.

Prévoir des arbres de compétences indépendants :

- Épée et lame.
- Lance et hallebarde.
- Archerie.
- Dagues.
- Feu.
- Glace.
- Foudre.
- Terre.
- Soins.
- Soutien.

Les joueurs peuvent combiner plusieurs arbres librement.

Exemples :

- Archer utilisant des compétences de feu.
- Combattant à la lance utilisant la glace.
- Combattant à l'épée spécialisé dans la défense.
- Personnage utilisant un bâton magique et des compétences de soins.

Chaque arbre possède un niveau de maîtrise.

Une limite globale de maîtrise empêche les joueurs de développer toutes les spécialisations au niveau maximal.

La limite globale et les coûts de progression sont configurables.

Un PNJ permet de réinitialiser des compétences et de récupérer les SP correspondants en échange d'or.

## 8. Système de compétences

Chaque compétence possède notamment :

- Un identifiant.
- Un nom.
- Une description.
- Un niveau requis.
- Un niveau de maîtrise requis.
- Un coût en SP.
- Un coût en mana.
- Une portée.
- Une durée d'incantation.
- Un temps de recharge.
- Une durée d'effet.
- Des prérequis.
- Des armes compatibles.
- Des animations.
- Des effets.

Prévoir différents types de compétences :

- Attaques physiques.
- Attaques magiques.
- Attaques de zone.
- Attaques multiples.
- Compétences de déplacement.
- Soins.
- Résurrection.
- Protection.
- Buffs.
- Debuffs.
- Compétences passives.

Les compétences doivent être accessibles depuis l'interface classique et depuis le langage de programmation.

## 9. Équipement

Prévoir les emplacements suivants :

- Casque.
- Épaulières.
- Armure de torse.
- Gants.
- Pantalon.
- Bottes.
- Arme principale.
- Équipement secondaire.
- Collier.
- Boucles d'oreilles.
- Deux anneaux.

Trois catégories d'armures sont disponibles :

| Catégorie | Protection physique | Protection magique | Mobilité |
|---|---|---|---|
| Lourde | Forte | Faible | Faible |
| Intermédiaire | Moyenne | Moyenne | Moyenne |
| Légère | Faible | Forte | Forte |

Prévoir des bonus et compromis propres à chaque catégorie.

### Degrés d'équipement

Les équipements sont répartis en 10 degrés correspondant approximativement à des paliers de 10 niveaux.

Chaque degré possède ses propres armes, armures et accessoires.

Les équipements évoluent visuellement avec leur degré.

### Raretés

Prévoir cinq catégories initiales :

- Commun.
- Magique.
- Seal of Star.
- Seal of Moon.
- Seal of Sun.

Ces appellations constituent des références de conception et pourront être remplacées par une terminologie originale adaptée aux Gloupons.

Chaque équipement peut posséder :

- Des dégâts physiques.
- Des dégâts magiques.
- Une protection physique.
- Une protection magique.
- Une durabilité.
- Des bonus STR et INT.
- Des résistances.
- Des caractéristiques supplémentaires.
- Un niveau d'amélioration.

## 10. Alchimie

Reprendre une version simplifiée du système d'alchimie de Silkroad Online.

Prévoir des améliorations de +1 à +10.

Trois types d'élixirs :

- Élixir d'arme.
- Élixir d'armure.
- Élixir d'accessoire.

La probabilité de réussite diminue avec le niveau d'amélioration.

En cas d'échec :

- L'élixir est consommé.
- Le niveau d'amélioration peut diminuer.
- L'équipement n'est pas détruit.

Prévoir également des pierres d'alchimie permettant d'ajouter ou d'améliorer certaines caractéristiques.

Les probabilités, coûts et conséquences doivent être configurables.

Afficher clairement les probabilités et les risques avant une amélioration manuelle.

Le système d'alchimie est entièrement programmable.

Ne pas intégrer de système de crafting complexe.

## 11. Inventaire et économie personnelle

Chaque personnage possède :

- Un inventaire limité.
- Un équipement actif.
- Une quantité d'or.
- Un espace de stockage accessible en ville.

Les objets peuvent être empilables ou non.

Prévoir :

- Potions de vie.
- Potions de mana.
- Potions de soin des montures.
- Parchemins de téléportation.
- Parchemins de résurrection.
- Équipements.
- Élixirs.
- Pierres d'alchimie.
- Objets de quête.
- Objets professionnels.

Les équipements perdent progressivement de leur durabilité et peuvent être réparés auprès des PNJ.

Le joueur peut acheter et vendre des objets auprès des marchands.

Ne pas implémenter :

- D'échanges directs d'objets entre joueurs.
- De stands personnels.
- D'hôtel des ventes.

Ces restrictions ne concernent pas les activités commerciales entre les villes liées au métier de marchand.

## 12. Monde et villes

Le monde comprend cinq villes principales.

Organisation initiale proposée :

| Ville | Niveaux associés | Environnement |
|---|---|---|
| Ville 1 | 1 à 20 | Plaines et forêts |
| Ville 2 | 21 à 40 | Désert |
| Ville 3 | 41 à 60 | Montagnes et canyons |
| Ville 4 | 61 à 80 | Terres enneigées |
| Ville 5 | 81 à 100 | Terres volcaniques |

Chaque ville comprend notamment :

- Marchand d'armes.
- Marchand d'armures.
- Marchand d'accessoires.
- Marchand de potions.
- Forgeron.
- Gestionnaire de stockage.
- Responsable des quêtes.
- Responsable des métiers.
- Marchand de marchandises commerciales.
- Gestionnaire de montures.
- Gestionnaire de familiers.
- Téléporteur.
- Responsable des guildes.

Les villes constituent des zones sécurisées.

Le monde doit être relativement compact, mais suffisamment vaste pour offrir de véritables itinéraires d'exploration et de commerce.

Les joueurs peuvent voyager entre les cinq villes :

- À pied.
- À cheval.
- Avec une monture commerciale.
- Par téléportation payante.

La téléportation est interdite pendant un transport de marchandises commerciales.

Les routes commerciales doivent traverser différentes zones de monstres et comporter plusieurs itinéraires présentant des niveaux de danger différents.

## 13. Optimisation du monde pour le Web

Le monde doit sembler continu pour le joueur, sans interrompre les déplacements ordinaires par des écrans de chargement.

Techniquement, le monde est découpé en secteurs.

Prévoir :

- Chargement progressif des secteurs.
- Déchargement des secteurs éloignés.
- TileMap ou système équivalent adapté à la version de Godot utilisée.
- Atlas de textures.
- Mutualisation des ressources graphiques.
- Activation des animations uniquement lorsque nécessaire.
- Gestion optimisée des collisions.
- Navigation adaptée aux grandes cartes.
- Préchargement des secteurs voisins.

Le serveur conserve l'état du monde indépendamment du chargement graphique chez les clients.

Le serveur transmet prioritairement les informations concernant les entités pertinentes pour chaque joueur.

Ne pas transmettre systématiquement l'état de tous les monstres et PNJ à tous les clients.

Les secteurs sans joueur peuvent utiliser une simulation moins fréquente, tout en conservant une évolution cohérente de l'économie et des activités des bots.

Les transitions vers les donjons instanciés peuvent utiliser un chargement séparé.

## 14. Monstres et bestiaire

Prévoir 50 espèces originales de monstres réparties sur les 100 niveaux.

En moyenne, dix espèces sont associées à chaque région.

Chaque espèce possède :

- Un niveau.
- Des points de vie.
- Des dégâts physiques et/ou magiques.
- Une vitesse de déplacement.
- Une portée d'attaque.
- Une distance de détection.
- Des résistances.
- Des compétences éventuelles.
- Une table de butin.
- Une récompense XP.
- Une récompense SP.
- Un temps de réapparition.
- Un comportement.
- Une zone d'apparition.

Reprendre les catégories suivantes :

### Normal

Monstre classique destiné au farming.

### Champion

Version plus résistante et plus puissante d'un monstre classique, avec de meilleures récompenses.

### Géant

Version disposant de nombreux points de vie et de récompenses supérieures.

### Unique

Boss rare possédant des compétences et un comportement spécifiques.

### Monstre de groupe

Monstre plus puissant destiné aux groupes de joueurs ou de compagnons.

Les variantes permettent d'enrichir le contenu sans nécessiter un ensemble complet de sprites supplémentaires pour chaque variante.

Prévoir des comportements passifs, agressifs, défensifs et collectifs.

## 15. Combat

Le système de combat s'inspire des MMORPG classiques et de Silkroad Online.

Prévoir :

- Sélection d'une cible.
- Déplacement jusqu'à portée d'attaque.
- Attaque automatique.
- Utilisation de compétences.
- Gestion de la vie et du mana.
- Gestion des temps de recharge.
- Attaques physiques et magiques.
- Coups critiques.
- Blocage.
- Esquive.
- Résistances.
- Attaques de zone.
- Buffs et debuffs.
- Gestion de l'aggro des monstres.

Les personnages peuvent jouer manuellement ou programmer leur comportement.

Les monstres doivent posséder des comportements suffisamment variés pour permettre la création de stratégies différentes.

### Mort et résurrection

Reprendre le principe de Silkroad Online :

- Perte configurable d'expérience lors de la mort.
- Retour dans une ville de référence.
- Résurrection par un autre personnage.
- Résurrection à l'aide d'un objet compatible.

La mort doit déclencher un événement exploitable par les programmes.

Après une résurrection, le programme peut reprendre ou adapter son comportement.

## 16. Butin

Lorsqu'un monstre meurt, l'or et les objets apparaissent physiquement sur le sol.

Prévoir :

- Une priorité temporaire de ramassage.
- Des règles de distribution pour les groupes.
- Des objets de différentes raretés.
- Une durée de présence au sol.
- Le ramassage manuel.
- Le ramassage programmé.
- Le ramassage par un familier de collecte.

Les joueurs peuvent créer leurs propres filtres de collecte.

Exemples :

- Ramasser uniquement l'or.
- Ramasser uniquement les équipements rares.
- Ignorer les objets d'un degré inférieur.
- Conserver les élixirs.
- Ne pas ramasser lorsque l'inventaire est presque plein.

## 17. Groupes de joueurs

Les joueurs peuvent former des groupes.

Le système prend en charge :

- Invitation.
- Acceptation ou refus.
- Chef de groupe.
- Départ volontaire.
- Exclusion.
- Affichage des points de vie des membres.
- Partage de l'XP.
- Partage des SP.
- Distribution du butin.
- Communication.
- Entrée collective dans les donjons.

La distribution de l'expérience doit tenir compte :

- Du niveau du monstre.
- Du niveau du personnage.
- De l'écart de niveau entre les membres.
- De leur participation ou de leur proximité.
- De la composition du groupe.

Empêcher le power-leveling excessif.

Un personnage de niveau 10 accompagnant un personnage de niveau 100 ne doit pas recevoir intégralement l'expérience des monstres de niveau 100.

Les formules et paliers sont configurables.

Ne pas interdire initialement à des personnages de niveaux très différents de former un groupe.

## 18. Compagnons bots

Pour permettre le jeu en solo et compléter les groupes, les joueurs peuvent recruter des Gloupons contrôlés par des bots.

Chaque compagnon possède :

- Un niveau.
- Des caractéristiques.
- Un équipement.
- Des compétences.
- Un comportement par défaut.
- Un programme personnalisable.

Les compagnons peuvent remplir différentes fonctions :

- Combattant.
- Tank.
- Archer.
- Mage.
- Soigneur.
- Soutien.

Ces fonctions correspondent à des orientations de comportement et non à des classes imposées.

Le joueur peut programmer individuellement chaque compagnon.

Les compagnons peuvent communiquer entre eux et avec le personnage principal.

Prévoir un système de coordination de groupe.

Exemple :

- Le combattant attire les monstres.
- L'archer attaque les cibles désignées.
- Le soigneur surveille la vie des membres.
- Le personnage principal décide de poursuivre ou de battre en retraite.

Les limites de recrutement, les coûts et les récompenses doivent être configurables afin de préserver l'équilibrage du jeu.

## 19. Donjons

Prévoir des donjons instanciés.

Chaque groupe peut accéder à sa propre instance.

Les donjons comprennent :

- Des groupes de monstres.
- Des monstres champions et géants.
- Des obstacles.
- Des salles.
- Des objectifs intermédiaires.
- Un ou plusieurs boss.
- Des récompenses spécifiques.

Ils doivent favoriser la coopération, la coordination et la programmation.

Prévoir différents niveaux de difficulté.

Les instances doivent également être accessibles aux joueurs accompagnés de compagnons bots.

## 20. Montures et familiers

### Montures de déplacement

Permettent de voyager plus rapidement.

### Montures commerciales

Chevaux, chameaux et autres animaux adaptés à l'univers des Gloupons.

Elles possèdent :

- Des points de vie.
- Une vitesse de déplacement.
- Une capacité de transport.
- Un niveau requis.
- Une capacité maximale de marchandises.

Elles peuvent recevoir des soins.

### Familiers de combat

Accompagnent le joueur et participent aux combats.

Ils possèdent leurs propres caractéristiques et un programme indépendant.

### Familiers de collecte

Ramassent automatiquement les objets selon des règles programmables.

Ils peuvent disposer d'un inventaire propre.

Tous les familiers et toutes les montures commerciales doivent pouvoir être contrôlés par le système de programmation.

## 21. Métiers

Le système professionnel constitue une mécanique centrale du jeu.

Trois métiers sont disponibles :

- Marchand — Trader.
- Chasseur — Hunter.
- Voleur — Thief.

Chaque métier possède sa propre progression :

- Niveau professionnel.
- Expérience professionnelle.
- Récompenses.
- Équipements.
- Statistiques.
- Historique.

La progression professionnelle est indépendante du niveau général du personnage.

Le joueur peut changer librement de métier entre deux expéditions, sans perdre sa progression précédente.

Un changement de métier ne doit pas permettre d'échapper artificiellement à un combat professionnel ou d'exploiter les règles commerciales.

### Marchand

Le marchand achète des marchandises dans une ville et les transporte vers une autre pour les revendre.

Il peut choisir :

- Le type de marchandise.
- La quantité.
- La ville de destination.
- L'itinéraire.
- La monture commerciale.
- Le niveau de difficulté du commerce.

Les marchandises sont physiquement transportées.

### Difficulté commerciale

Reprendre le système de caravanes de 1 à 5 étoiles.

| Difficulté | Risque | Bénéfice potentiel |
|---|---|---|
| 1 étoile | Faible | Faible |
| 2 étoiles | Modéré | Modéré |
| 3 étoiles | Important | Important |
| 4 étoiles | Très important | Élevé |
| 5 étoiles | Maximal | Très élevé |

Le niveau dépend notamment de la quantité et de la valeur des marchandises transportées.

La difficulté influence les risques liés aux attaques de voleurs et aux rencontres hostiles.

### Chasseur

Le chasseur protège les marchands.

Il peut :

- Accepter une mission d'escorte.
- Suivre une caravane.
- Combattre les monstres.
- Détecter les voleurs.
- Protéger les montures.
- Recevoir une rémunération et de l'expérience professionnelle.

### Voleur

Le voleur intercepte les caravanes.

Il peut :

- Rechercher des caravanes.
- Attaquer les caravanes autorisées par les règles professionnelles.
- Combattre les chasseurs.
- Récupérer les marchandises abandonnées.
- Transporter les marchandises volées.
- Les revendre auprès d'un PNJ du marché noir.

Les règles d'affrontement professionnel doivent être clairement indiquées au joueur.

Les joueurs doivent comprendre les risques avant de commencer une expédition.

## 22. Économie commerciale dynamique

Chaque ville possède sa propre économie.

Le prix des marchandises dépend notamment :

- Du stock disponible.
- De la demande.
- Des ventes récentes.
- Des achats récents.
- Des flux commerciaux.
- De la rareté des marchandises.

Prévoir des mécanismes de régulation empêchant les prix de devenir excessifs ou nuls.

Les marchandises et l'économie sont persistantes.

Les joueurs doivent pouvoir programmer des stratégies commerciales.

Exemples :

- Comparer les prix dans les cinq villes.
- Calculer le bénéfice potentiel.
- Estimer la distance du trajet.
- Choisir une route moins dangereuse.
- Adapter la quantité transportée.
- Calculer la rentabilité d'une escorte.
- Changer de destination lorsque cela est autorisé.

Les tarifs et informations commerciales accessibles aux programmes doivent respecter les mêmes règles que les informations accessibles manuellement.

## 23. Bots professionnels

Le faible nombre de joueurs simultanés ne doit jamais empêcher le fonctionnement du système commercial.

Prévoir des bots :

- Marchands.
- Chasseurs.
- Voleurs.

Ils utilisent le même moteur de programmation que les joueurs.

Ils possèdent des comportements variés.

Exemples :

- Marchand prudent.
- Marchand recherchant un bénéfice maximal.
- Chasseur spécialisé dans les escortes.
- Voleur opportuniste.
- Voleur recherchant des caravanes importantes.

Le nombre de bots actifs peut s'adapter à la population du monde.

Leurs activités doivent respecter les mêmes règles professionnelles et économiques que celles des joueurs.

Éviter que leurs transactions ne provoquent une inflation incontrôlée.

## 24. PvP

Le PvP classique repose sur le consentement mutuel.

Prévoir :

- Demande de duel.
- Acceptation ou refus.
- Duel individuel.
- Combat entre groupes.
- Arène PvP.
- Compétitions organisées.

Un joueur ne doit pas pouvoir attaquer arbitrairement un autre joueur qui n'a pas accepté le PvP.

Les affrontements professionnels constituent une exception encadrée, liée au choix volontaire d'exercer une activité commerciale ou hostile.

Les zones sécurisées doivent empêcher les affrontements non autorisés.

Toutes les règles doivent être vérifiées côté serveur.

## 25. Guildes

Les joueurs peuvent créer et rejoindre des guildes persistantes.

Chaque guilde possède :

- Un nom.
- Un emblème.
- Un niveau.
- Un responsable.
- Des membres.
- Des permissions.
- Un canal de communication.

Prévoir des objectifs collectifs et une progression de guilde.

Le faible nombre de joueurs doit être pris en compte : les objectifs de guilde doivent rester accessibles à de petits groupes.

Intégrer les outils de communication aux règles de modération et de sécurité du projet éducatif existant.

## 26. Quêtes

Prévoir un contenu initial de 50 quêtes réparties en cinq catégories.

### 10 quêtes principales

Découverte du monde, des cinq villes et de l'histoire des Gloupons.

### 10 quêtes secondaires

Combat, collecte, exploration et interaction avec les PNJ.

### 10 quêtes professionnelles

Activités de marchand, chasseur et voleur.

### 10 quêtes coopératives

Donjons, boss et objectifs collectifs.

### 10 quêtes de programmation

Exercices évaluant la capacité des joueurs à automatiser des comportements.

Exemples de progression pédagogique :

1. Programmer un déplacement vers une destination.
2. Programmer une boucle de combat.
3. Utiliser une condition pour boire une potion.
4. Filtrer les objets à ramasser.
5. Retourner automatiquement en ville.
6. Vendre les objets inutiles et acheter des potions.
7. Programmer un familier.
8. Communiquer avec les programmes d'un groupe.
9. Programmer une escorte commerciale.
10. Créer un programme commercial autonome capable de choisir un itinéraire rentable.

Les quêtes de programmation doivent évaluer les actions et résultats du programme, sans imposer systématiquement une solution unique.

Le professeur peut créer des quêtes pédagogiques supplémentaires dans son monde Classroom.

Les quêtes sont entièrement définies par des données afin de faciliter leur ajout et leur modification.

## 27. Modes de contrôle

Deux modes sont disponibles.

### Programmation exclusive

Toutes les actions de jeu passent par le langage de programmation.

La souris reste disponible pour la navigation dans les interfaces, la consultation des informations, la sélection des cibles et l'édition des programmes, sans déclencher directement les actions interdites par ce mode.

### Contrôle libre

Le joueur peut utiliser la souris, les raccourcis et les programmes simultanément.

Lorsqu'une commande manuelle interrompt une tâche programmée, demander confirmation.

Après confirmation :

- Suspendre la tâche programmée.
- Conserver le contexte d'exécution.
- Exécuter l'action manuelle.
- Reprendre automatiquement le programme lorsque l'action manuelle est terminée.

Réutiliser le système d'arbitrage et de suspension défini pour le mode RTS.

Prévoir une gestion explicite des actions manuelles impossibles à terminer, annulées ou devenues invalides.

## 28. Architecture de programmation

Réutiliser le moteur de programmation commun aux autres modes de jeu.

Chaque joueur peut disposer de plusieurs programmes :

- Programme principal du personnage.
- Programme de farming.
- Programme de commerce.
- Programme de donjon.
- Programme de soutien.
- Programme du familier de combat.
- Programme du familier de collecte.
- Programme de la monture commerciale.
- Programme de chaque compagnon bot.
- Programmes spécialisés personnalisés.

Il doit être possible de :

- Sauvegarder un programme.
- Charger un programme.
- Modifier un programme.
- Dupliquer un programme.
- Importer un programme.
- Exporter un programme.
- Partager un programme.
- Suspendre un programme.
- Reprendre un programme.
- Arrêter un programme.
- Basculer automatiquement vers un autre programme.

Les programmes sont modifiables pendant que le jeu fonctionne.

Tous les blocs de programmation sont disponibles dès le départ.

Les actions nécessitant un niveau, une compétence, un métier ou un équipement particulier doivent retourner une information claire lorsque leurs prérequis ne sont pas remplis.

## 29. Programmation intégrale

Toutes les fonctionnalités accessibles au joueur doivent être accessibles par programmation, sous réserve des mêmes permissions et règles.

Cela comprend :

- Déplacements.
- Combats.
- Utilisation des compétences.
- Utilisation des potions.
- Collecte du butin.
- Gestion de l'inventaire.
- Achat et vente.
- Réparation.
- Alchimie.
- Équipement.
- Attribution des points STR et INT.
- Développement des maîtrises.
- Apprentissage des compétences.
- Réinitialisation des compétences.
- Acceptation des quêtes.
- Validation des quêtes.
- Choix et changement de métier.
- Achat de marchandises.
- Vente de marchandises.
- Gestion des montures.
- Gestion des familiers.
- Gestion des compagnons.
- Création et gestion des groupes.
- Interactions avec les PNJ.
- Téléportation.
- Navigation entre les villes.
- Participation aux donjons.
- Communication.
- Gestion des activités professionnelles.

Les actions sensibles impliquant d'autres joueurs doivent respecter leur consentement, les règles de modération et les autorisations du serveur.

Un joueur doit théoriquement pouvoir créer un ensemble de programmes capable de développer un personnage du niveau 1 au niveau 100 sans intervention manuelle.

## 30. Blocs de programmation spécifiques au RPG

### Déplacement et exploration

- Aller à une position X/Y.
- Aller vers un personnage.
- Aller vers un PNJ.
- Aller vers une ville.
- Suivre une entité.
- Patrouiller.
- Explorer une zone.
- Calculer une distance.
- Rechercher un itinéraire.
- Utiliser une monture.
- Descendre d'une monture.
- Se téléporter.

### Combat

- Sélectionner une cible.
- Rechercher le monstre le plus proche.
- Rechercher un monstre par niveau.
- Rechercher un monstre par espèce.
- Rechercher un champion, géant ou unique.
- Attaquer.
- Utiliser une compétence.
- Vérifier le temps de recharge.
- Vérifier si une cible est à portée.
- Vérifier si une cible est hostile.
- Arrêter le combat.
- Battre en retraite.
- Protéger un personnage.
- Soigner un personnage.
- Ressusciter un personnage.

### Informations du personnage

- Obtenir le niveau.
- Obtenir l'XP.
- Obtenir les SP.
- Obtenir les points de vie.
- Obtenir le pourcentage de vie.
- Obtenir le mana.
- Obtenir le pourcentage de mana.
- Obtenir la STR.
- Obtenir l'INT.
- Obtenir les points disponibles.
- Obtenir les maîtrises.
- Obtenir les effets actifs.
- Obtenir la durabilité des équipements.

### Inventaire

- Obtenir les emplacements libres.
- Compter les objets d'un type.
- Rechercher un objet.
- Ramasser un objet.
- Utiliser un objet.
- Équiper un objet.
- Déséquiper un objet.
- Comparer deux équipements.
- Déposer un objet dans le stockage.
- Retirer un objet du stockage.
- Acheter un objet.
- Vendre un objet.
- Réparer un équipement.

### Progression

- Ajouter un point STR.
- Ajouter un point INT.
- Augmenter une maîtrise.
- Apprendre une compétence.
- Améliorer une compétence.
- Vérifier les prérequis.
- Réinitialiser une compétence.

### Alchimie

- Vérifier si un équipement peut être amélioré.
- Consulter le niveau d'amélioration.
- Consulter la probabilité de réussite.
- Utiliser un élixir.
- Utiliser une pierre d'alchimie.
- Consulter le résultat d'une amélioration.

### Quêtes

- Rechercher une quête disponible.
- Accepter une quête.
- Consulter les objectifs.
- Consulter la progression.
- Valider une quête terminée.
- Obtenir la récompense.
- Abandonner une quête.

### Commerce

- Obtenir la liste des villes.
- Obtenir le prix d'une marchandise.
- Obtenir le stock disponible.
- Calculer un bénéfice prévisionnel.
- Acheter une marchandise.
- Charger une monture.
- Consulter la capacité de transport.
- Consulter le nombre d'étoiles du commerce.
- Rechercher un chasseur.
- Rechercher une caravane.
- Rechercher un voleur.
- Accepter une escorte.
- Transporter une marchandise.
- Revendre une marchandise.

### Groupes et compagnons

- Créer un groupe.
- Inviter un joueur.
- Accepter une invitation.
- Quitter un groupe.
- Obtenir la liste des membres.
- Obtenir les points de vie d'un membre.
- Rechercher un membre en difficulté.
- Recruter un compagnon.
- Donner un ordre à un compagnon.
- Lancer un programme de compagnon.
- Arrêter un programme de compagnon.
- Entrer dans un donjon.

### Communication

- Envoyer un message à un personnage.
- Envoyer un message au groupe.
- Envoyer un message à un familier.
- Envoyer un message à un compagnon.
- Recevoir un message.
- Transmettre des paramètres.
- Déclencher un événement personnalisé.

## 31. Zones programmables

Réutiliser les zones définies pour le RTS.

Une zone peut être définie par :

- Une position X.
- Une position Y.
- Un rayon.

Elle peut également être centrée sur une entité et suivre ses déplacements.

Exemples :

- Zone de farming.
- Zone de recherche de monstres.
- Zone de collecte.
- Périmètre de protection d'une caravane.
- Zone de rassemblement.
- Zone de détection des ennemis.
- Zone de soins.

Les programmes peuvent rechercher, compter et sélectionner des entités dans une zone.

Respecter les restrictions de visibilité et les informations réellement disponibles pour le personnage.

## 32. Événements et interruptions

Prévoir notamment :

- Au démarrage du programme.
- À la montée de niveau.
- À la réception d'un message.
- Lorsqu'un monstre est détecté.
- Lorsque le personnage est attaqué.
- Lorsque la vie descend sous un seuil.
- Lorsque le mana descend sous un seuil.
- Lorsqu'un monstre est éliminé.
- Lorsqu'un objet apparaît au sol.
- Lorsque l'inventaire est plein.
- Lorsqu'une potion devient indisponible.
- Lorsqu'un équipement est endommagé.
- Lorsqu'une compétence est disponible.
- Lorsqu'une quête est terminée.
- Lorsqu'un compagnon est en difficulté.
- Lorsqu'un voleur est détecté.
- Lorsqu'une caravane est attaquée.
- Lorsque la monture est blessée.
- Lorsque le personnage arrive dans une ville.
- Lorsque le personnage meurt.
- Lorsque le personnage est ressuscité.
- Lorsqu'une action échoue.

Les événements peuvent interrompre temporairement un programme.

Exemple :

Le personnage combat un monstre. Sa vie descend sous 20 %. Son programme interrompt le combat, utilise une potion, puis reprend l'attaque.

Les programmes doivent pouvoir gérer des événements personnalisés.

Prévoir des priorités, des limites d'exécution et une protection contre les interruptions infinies.

## 33. Farming automatique

Le farming automatique est une fonctionnalité officielle du jeu.

Il ne doit pas être considéré comme une forme de triche.

Les joueurs peuvent laisser fonctionner leurs programmes pendant plusieurs heures tant qu'ils restent connectés.

Exemple de cycle entièrement automatisé :

1. Rechercher un monstre adapté au niveau.
2. Se déplacer vers le monstre.
3. Utiliser les compétences disponibles.
4. Surveiller la vie et le mana.
5. Utiliser des potions.
6. Ramasser les objets intéressants.
7. Recommencer.
8. Lorsque l'inventaire est plein, retourner en ville.
9. Vendre les objets inutiles.
10. Réparer les équipements.
11. Acheter des potions.
12. Retourner dans la zone de farming.

Le moteur de programmation doit idéalement être exécuté côté serveur afin de ne pas dépendre de la fréquence d'affichage du navigateur.

Lorsqu'un navigateur est temporairement ralenti en arrière-plan, le programme doit pouvoir continuer tant que la session reste valide.

Une véritable déconnexion suspend le programme.

Ne pas intégrer de farming hors connexion.

## 34. Interface utilisateur

Créer une interface de MMORPG accessible aux enfants.

Prévoir :

- Portrait du personnage.
- Niveau.
- Barre de vie.
- Barre de mana.
- Barre d'XP.
- Indicateur de SP.
- Mini-carte.
- Carte du monde.
- Barre de compétences.
- Raccourcis.
- Inventaire.
- Équipement.
- Caractéristiques.
- Arbres de compétences.
- Maîtrises.
- Quêtes.
- Métiers.
- Groupe.
- Guilde.
- Familiers.
- Montures.
- Compagnons.
- Fenêtre d'alchimie.
- Fenêtre de commerce.
- Éditeur de programmation.
- Console de débogage.

Afficher les informations de combat :

- Dégâts.
- Coups critiques.
- Soins.
- XP obtenue.
- SP obtenus.
- Effets positifs et négatifs.

L'interface doit rester légère et lisible dans un navigateur.

## 35. Débogage pédagogique

Réutiliser les outils communs :

- Mise en surbrillance du bloc exécuté.
- Exécution pas à pas.
- Points d'arrêt.
- Inspection des variables.
- Inspection des listes.
- Inspection des fonctions.
- Console de messages.
- Console d'erreurs.
- Visualisation des événements.
- Visualisation de l'état des programmes.

Afficher des bulles au-dessus des personnages et compagnons.

Exemples :

- « Je n'ai plus de potions. »
- « Cette compétence n'est pas encore disponible. »
- « Mon inventaire est plein. »
- « Je ne trouve pas de monstre de ce niveau. »
- « Je n'ai pas assez de mana. »
- « Mon équipement doit être réparé. »
- « Un voleur approche ! »
- « Je ne peux pas me téléporter avec des marchandises. »
- « Je suis arrivé à destination. »

Limiter la répétition des messages.

Les erreurs doivent être compréhensibles par les enfants et, lorsque possible, indiquer une piste de correction.

En multijoueur, les outils de débogage ne doivent pas permettre à un joueur de suspendre la simulation des autres joueurs.

## 36. Contenu de fin de jeu

Atteindre le niveau 100 ne doit pas constituer la fin du jeu.

Les joueurs peuvent continuer à :

- Optimiser leur équipement.
- Développer leurs maîtrises.
- Améliorer leur alchimie.
- Développer leurs trois métiers.
- Rechercher des monstres uniques.
- Terminer les donjons difficiles.
- Développer leur guilde.
- Participer aux activités commerciales.
- Participer aux duels.
- Programmer de nouvelles stratégies.
- Optimiser leurs programmes existants.
- Recruter et programmer leurs compagnons.

La maîtrise de la programmation constitue elle-même un objectif de progression.

## 37. Événements collectifs futurs

Anticiper dans l'architecture la possibilité d'ajouter ultérieurement :

- Apparitions exceptionnelles de boss.
- Invasions de villes.
- Caravanes spéciales.
- Événements commerciaux.
- Variations temporaires de prix.
- Donjons temporaires.
- Compétitions de groupe.
- Événements organisés par les professeurs.

Ces fonctionnalités ne sont pas prioritaires pour les premières versions.

Ne pas retarder la mise en place du gameplay principal pour les développer.

## 38. Architecture technique

Adopter une architecture orientée données.

Définir les éléments suivants au moyen de ressources Godot personnalisées ou du système de données existant :

- Personnages.
- Armes.
- Armures.
- Accessoires.
- Compétences.
- Maîtrises.
- Monstres.
- Variantes de monstres.
- Tables de butin.
- Montures.
- Familiers.
- Compagnons.
- PNJ.
- Marchandises.
- Métiers.
- Quêtes.
- Donjons.
- Villes.
- Biomes.
- Règles économiques.

Ne pas coder en dur les valeurs d'équilibrage.

Séparer clairement :

- Simulation du monde.
- Client graphique.
- Interface utilisateur.
- Réseau.
- Persistance.
- Combat.
- Navigation.
- Inventaire.
- Progression.
- Économie.
- Intelligence artificielle.
- Programmation.
- Classroom.

Les actions manuelles, les actions programmées et les actions des bots doivent utiliser la même interface de commandes et les mêmes règles de validation.

Prévoir des identifiants persistants pour les entités, personnages, objets et programmes.

Utiliser une persistance transactionnelle adaptée afin d'éviter les duplications d'objets, d'or et de récompenses.

## 39. Performances et sécurité

Le client doit rester utilisable sur des ordinateurs relativement modestes.

Prévoir :

- Un ordonnanceur central des programmes.
- Un budget d'instructions par cycle de simulation.
- Une limitation des boucles infinies.
- Une limitation des récursions.
- Une limitation des messages et événements.
- Une gestion optimisée des recherches spatiales.
- Une simulation adaptée à la proximité des joueurs.
- Une limitation des mises à jour réseau inutiles.
- Une fréquence de simulation indépendante de l'affichage.
- Un système de pooling lorsque pertinent.
- Une optimisation des textures et animations.

La programmation ne doit jamais permettre :

- L'exécution de code système arbitraire.
- L'accès aux fichiers du serveur.
- L'accès aux données privées des autres joueurs.
- La modification directe de l'XP.
- La création arbitraire d'objets.
- La modification directe de l'or.
- Le contournement des règles de combat.
- Le contournement du consentement PvP.
- Le contournement des restrictions professionnelles.

Un programme erroné ne doit jamais bloquer le serveur ou les autres programmes.

## 40. Direction artistique

Conserver l'identité visuelle des Gloupons :

- Cartoon enfantin.
- Formes arrondies.
- Couleurs vives.
- Personnages expressifs.
- Monstres originaux.
- Armes et armures facilement identifiables.
- Évolution visuelle des équipements.
- Effets magiques colorés.
- Animations lisibles.
- Absence de violence graphique réaliste.

Chaque biome possède sa propre identité visuelle.

Les cinq villes doivent être reconnaissables et les équipements doivent permettre de visualiser la progression des personnages.

## 41. Plan de développement

Ne pas implémenter immédiatement l'intégralité des 100 niveaux et des cinq villes.

Commencer par une tranche verticale jouable utilisant l'architecture définitive.

### Phase 1 — Fondations

- Analyse du projet existant.
- Création du serveur RPG.
- Architecture Docker.
- Persistance des personnages.
- Connexion et déconnexion.
- Déplacements.
- Navigation.
- Chargement des secteurs.

### Phase 2 — Premier environnement jouable

- Première ville.
- Première région.
- Premiers PNJ.
- Premiers monstres.
- Combat.
- XP et SP.
- STR et INT.
- Inventaire.
- Équipement.
- Butin.
- Potions.

### Phase 3 — Programmation

- Intégration du moteur de programmation.
- Blocs spécifiques au RPG.
- Farming automatique.
- Événements et interruptions.
- Sauvegarde des programmes.
- Débogage.
- Arbitrage entre actions manuelles et programmées.

### Phase 4 — Progression

- Arbres de compétences.
- Maîtrises.
- Amélioration des équipements.
- Alchimie.
- Marchands.
- Quêtes.
- Réparation.

### Phase 5 — Multijoueur coopératif

- Groupes.
- Partage de l'expérience.
- Distribution du butin.
- Compagnons bots.
- Familiers.
- Donjons.
- PvP consensuel.

### Phase 6 — Commerce

- Deuxième ville.
- Routes commerciales.
- Montures commerciales.
- Marchand.
- Chasseur.
- Voleur.
- Bots professionnels.
- Économie dynamique.

### Phase 7 — Extension du contenu

- Cinq villes.
- Cent niveaux.
- Cinquante espèces de monstres.
- Dix degrés d'équipement.
- Cinquante quêtes.
- Donjons supplémentaires.
- Guildes.
- Contenu de fin de jeu.

### Phase 8 — Classroom

- Mondes indépendants.
- Configuration des règles.
- Outils du professeur.
- Objectifs personnalisés.
- Observation des programmes.
- Gestion des groupes d'élèves.

### Phase 9 — Stabilisation

- Tests de persistance.
- Tests réseau.
- Tests de charge.
- Tests de sécurité.
- Optimisation Web.
- Équilibrage.
- Amélioration de l'accessibilité.

L'architecture réseau, la persistance et la programmation doivent être prises en compte dès les premières phases.

## 42. Critères de validation

Prévoir notamment les scénarios suivants :

- Créer un personnage et retrouver sa progression après déconnexion.
- Retrouver les données après redémarrage d'un conteneur Docker.
- Combattre et progresser manuellement.
- Combattre et progresser uniquement par programmation.
- Répartir automatiquement les points STR et INT.
- Apprendre automatiquement une compétence.
- Programmer l'utilisation des potions.
- Programmer le ramassage sélectif du butin.
- Retourner automatiquement en ville.
- Vendre, acheter et réparer automatiquement.
- Créer un groupe de compagnons programmés.
- Terminer un donjon en coopération.
- Vérifier le partage de l'XP entre joueurs de niveaux différents.
- Transporter une caravane entre deux villes.
- Programmer une escorte.
- Programmer un voleur.
- Vérifier la persistance de l'économie.
- Vérifier l'interdiction de téléportation pendant un commerce.
- Vérifier le consentement PvP.
- Suspendre un programme par une action manuelle puis le reprendre.
- Gérer correctement les boucles infinies.
- Vérifier l'isolation des mondes Classroom.
- Vérifier l'absence de progression hors connexion.
- Faire fonctionner simultanément plusieurs joueurs et leurs compagnons sans dégradation importante des performances.

## 43. Consignes avant le développement

Commencer par analyser l'ensemble du projet existant.

Produire ensuite un document de conception technique comprenant :

- L'état actuel du projet.
- Les systèmes réutilisables.
- Les systèmes à compléter.
- Les nouveaux systèmes.
- L'architecture serveur.
- L'architecture Docker.
- Le modèle de données persistantes.
- L'architecture du monde.
- Le système de chargement des secteurs.
- Le catalogue des blocs de programmation.
- Les règles de progression.
- Les règles commerciales.
- Les valeurs initiales d'équilibrage.
- Les risques techniques.
- Le plan d'implémentation détaillé.
- Les critères de validation.

Ne pas réécrire les systèmes communs existants sans justification.

Ne pas commencer une implémentation massive avant d'avoir défini les fondations techniques.

L'objectif final est de créer un véritable RPG multijoueur persistant, entièrement programmable, permettant aux enfants d'apprendre progressivement à concevoir des algorithmes complexes à travers un univers de jeu vivant.