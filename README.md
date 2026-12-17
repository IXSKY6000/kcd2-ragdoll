# Fedhoria KCD · CLEMENTINE 0.28.0 pour Kingdom Come: Deliverance II sur PC

**[Télécharger CLEMENTINE Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/clementine-0.28.0/downloads/0.28.0/standard/fedhoria_kcd.zip)**

### Régler chaque type de coup

Les commandes ci-dessous rétablissent les valeurs par défaut. Change le dernier nombre pour ajuster un seul réglage.

| Type de coup | Poussée de base | Levée au coup fatal (m/s) |
| --- | --- | --- |
| Épées et autres armes de mêlée | `fed_set force 5` | `fed_set levee 3` |
| Poings | `fed_set force_poing 5` | `fed_set levee_poing 3` |
| Arc, arbalète et canon à main | `fed_set projectile 4` | `fed_set levee_projectile 0` |

**La levée des tirs est désactivée par défaut.** Un tir fatal garde sa trajectoire 3D, y compris si tu vises vers le haut. Pour une légère aide verticale, essaie `fed_set levee_projectile 0.5`. Pour retrouver les deux réglages de MIRABELLE sur les tirs, tape `fed_set projectile 2` puis `fed_set levee_projectile 3`.

`fed_status` affiche la puissance et la levée de chaque groupe. `fed_params` liste les plages acceptées, `fed_export` donne les valeurs à partager et `fed_reset` rétablit tous les réglages par défaut.

### Régler le délai après un coup fatal

Tape `fed_set delai 0` pour essayer la réaction la plus rapide. La valeur est un nombre entier de millisecondes entre 0 et 500. Elle est enregistrée pour chaque nouvelle chute. `fed_status` affiche le réglage en cours.

| Commande | Effet |
| --- | --- |
| `fed_set delai 0` | Supprime l’attente volontaire |
| `fed_set delai 35` | Demande la projection après 35 ms |
| `fed_set delai 150` | Rétablit le délai par défaut |

Ce délai concerne la poussée du corps entier après la détection de la mort. Le passage en ragdoll reste immédiat. La poussée locale au point de contact et le traitement des dégâts par le jeu restent indépendants. À zéro, le script réagit dès qu’il a les mesures nécessaires et que le moteur peut prendre le relais. Les intervalles entre deux mises à jour du jeu et les éventuelles nouvelles tentatives restent perceptibles. Si les coups deviennent irréguliers, remonte le délai par petites étapes.

### Frapper un corps déjà au sol

**La levée automatique est réservée au coup fatal.** Le message `au sol` indique une poussée sans levée. Le corps peut glisser ou rouler sous un vrai coup. Le mod coupe la composante ascendante de la poussée globale et limite l’impulsion locale vers le haut à 1,5 N·s. Le moteur peut encore faire bouger un membre au contact du sol.

Pour un cadavre, une intersection de la sphère, un rayon sur sa trajectoire ou un impact signalé par le jeu est nécessaire. Passer près d’une articulation ou viser un corps avec l’arc ne suffit plus. Si le jeu ne fournit aucun de ces contacts, le mod laisse le corps tranquille.

### Direction du coup et levée

**CLEMENTINE suit le mouvement de la sphère qui touche pendant les 100 ms précédant le contact.** Sur une arme d’hast qui pivote, la pointe et le talon peuvent partir dans des sens opposés. Chaque extrémité conserve sa propre direction. Les deux poings sont également indépendants. La zone qui frappe est estimée à partir du contact physique et du point d’impact fourni par le jeu. Le mod ne connaît pas la limite exacte du tranchant de chaque modèle.

La moyenne donne plus de poids au mouvement récent. Un recul final de moins de 5,5 cm et de moins de 45 ms est écarté si le geste qui le précède a parcouru au moins le double de cette distance. Un changement de sens plus marqué est pris en compte. Le point de contact reste celui de la sphère.

Le délai initial est de 150 ms. La correction verticale ci-dessous s’applique uniquement si la levée du groupe concerné est activée.

| Angle du coup ou du tir sous l’horizontale | Part de la correction verticale |
| --- | --- |
| Jusqu’à environ 12°, y compris les coups horizontaux ou montants | 100 % |
| 30° | 50 % |
| À partir d’environ 53° | 0 %, le mouvement reste descendant |

Entre les seuils, le mod réduit progressivement la levée. Le pourcentage indique la part de la correction appliquée au mouvement vertical initial. À 30°, la vitesse finale est à mi-chemin entre la vitesse verticale du coup et la levée du groupe concerné. Un coup assez puissant peut donc rester descendant. La composante horizontale ne change pas. `fed_os` et `fed_tir` indiquent la réduction pour le dernier coup ou tir suivi.

### Vérifier les coups à la tête, les coups de taille et les tirs

Sur un coup fatal à ×5, le mod conserve le mouvement de la sphère au point de contact et attend le délai choisi après la chute avant de pousser le corps entier. Lors d’une projection différée, un profil encore animé peut repousser la tentative jusqu’à environ 300 ms après la mise en attente. Le mod garde jusqu’à 180 ms de mouvement de l’arme pour retrouver le passage près du point touché quand la lame s’arrête ou repart en arrière. Un coup sur un corps déjà au sol reste immédiat à ×5.

Après la demande, le mod vérifie séparément le mouvement dans la direction du coup et la montée du corps. Une chute ou une glissade sur le côté ne suffit plus à valider la poussée horizontale. Si le moteur ignore la vitesse, le mod tente de rétablir les composantes manquantes, au maximum deux fois, dans les 320 ms suivant la demande.

| Commande | Effet |
| --- | --- |
| `fed_set levee 3` | Rétablit la levée des armes de mêlée |
| `fed_set levee 1` | Règle la levée des armes de mêlée sur 1 m/s pour un coup horizontal |
| `fed_set levee 0` | Désactive la levée des armes de mêlée |
| `fed_os` | Écrit la dernière demande et les mesures dans la console et le journal |
| `fed_tir` | Affiche le diagnostic du dernier tir |

La levée accepte les décimales de 0 à 3 m/s. Un coup déjà plus rapide vers le haut garde sa vitesse. Le réglage change au contact suivant. Les objets mobiles du mode TOUT restent exclus de la levée.

Sur un mannequin simulé, les réglages de mêlée par défaut ont donné environ 45 cm de montée au coup fatal horizontal et environ 1 cm de mouvement vertical sur un mannequin déjà couché. Ce sont des mesures de simulation. Le résultat dans KCD II dépend du moteur, du terrain et de la pose du corps.

### Tester les tirs

1. Vérifie le message **Fedhoria CLEMENTINE 0.28.0 Standard** et garde une sauvegarde d’avant le test. La commande `fed_kit` ajoute **1 arc et 20 flèches, 1 canon à main et 10 balles, 1 arbalète et 20 carreaux**. Aucun équipement ne change automatiquement. Répéter la commande pendant le test ne donne aucun doublon.
2. Le message `Tir x4` avec la mention `corps entier` indique une demande de poussée globale. Après 1,25 s, `Tir | Deplacement horizontal` affiche la distance horizontale mesurée quand le moteur fournit la position du corps. Tape `fed_tir` pour retrouver le dernier diagnostic dans la console.
3. **Avant de recharger une sauvegarde ou de quitter**, déséquipe le matériel et tape `fed_retire`. Le mod suit les identifiants des objets dans l’inventaire du joueur pendant la partie en cours. Un chargement efface le suivi pour éviter tout retrait dans une autre sauvegarde. Les objets déplacés hors de l’inventaire ou dont l’identifiant change peuvent rester en jeu.

Le kit demande les munitions à 97 % d’état pour favoriser des piles séparées. Si le jeu les fusionne, le retrait préserve le stock initial et tient compte des consommations observées. Évite de transférer ou de réapprovisionner les piles pendant le test. Le jeu ne distingue plus les unités individuelles d’une même pile. Si le retrait échoue sur un objet équipé, déséquipe-le puis retape `fed_retire`.

### Régler uniquement les projectiles

**Les tirs du joueur démarrent à ×4 sans levée automatique.** L’arc, l’arbalète et le canon à main demandent une vitesse de 4,8 m/s dans la direction du tir à ×4. Le mod transmet une vitesse commune au corps entier sans ajouter de rotation au point touché. Le jeu peut conserver sa propre réaction locale.

Si le squelette est lisible, le mod compare le déplacement du haut du corps et des jambes dans la direction de la poussée. Si une seule des deux zones suit, il tente une correction limitée sur les parties restées en arrière. La commande `fed_tir` indique alors `repartition` et le nombre de zones concernées.

Sur un mannequin simulé et un sol plat, un tir horizontal à ×4 sans levée a produit environ 1,49 m de déplacement sur le corps déjà au sol et 3,24 m en début de chute. Dans KCD II, la pente, les obstacles, la direction et les frottements modifient la distance.

| Commande | Effet |
| --- | --- |
| `fed_set projectile 4` | Rétablit la puissance de CLEMENTINE |
| `fed_set projectile 2` | Divise par deux la vitesse de base du tir, avec la même levée |
| `fed_set projectile 10` | Rétablit la puissance de test de BANANE |
| `fed_set projectile 0` | Coupe la projection des tirs |
| `fed_tir` | Affiche le dernier diagnostic de tir et écrit le réglage et le type reconnu dans la console |
| `fed_export` | Liste les réglages actuels, y compris `projectile` |

Le réglage accepte les décimales de 0 à 20. Un changement annule les projections en attente du type concerné. Les dégâts et la trajectoire des projectiles restent gérés par le jeu.

| Diagnostic | Signification |
| --- | --- |
| `direction jeu` | Il conserve la direction 3D transmise par le jeu et lui donne une longueur de 1 avant de la multiplier par la vitesse demandée. |
| `vitesse projectile` | En cas de direction absente ou incohérente, il tente de lire la vitesse du projectile encore présent au moment du choc. |
| `2 points` | Il soustrait la position du joueur au départ du tir à celle de l’impact puis normalise le résultat. Si le départ manque, il utilise la position du joueur au moment du choc. Si le point manque aussi, `corps estime` indique qu’il utilise la position du corps. |
| `OnShoot estime` ou `munition estimee` | En l’absence d’impact transmis, le mod recoupe le départ du tir et la ligne de visée avec une chute récente. Il vérifie aussi la position de la tête quand le centre du corps est hors de la ligne de visée. Une estimation de tir exige une nouvelle mort. |
| `Depart ... aucun impact confirme` | Le mod a repéré le départ sans parvenir à le relier à un corps. |
| `aucune ragdoll` | Le mod a détecté l’impact, puis a attendu 0,45 s sans trouver de corps éligible. |
| `avance faible` | Après une demande de poussée, le mod a mesuré moins de 3 cm d’avance horizontale dans le sens du tir. Un obstacle ou le frottement peuvent aussi freiner le corps. |
| `Aucun tir detecte` | Aucun signal de tir exploitable n’a été reçu depuis la dernière initialisation. |

Quand le jeu signale un impact du joueur sans position ni type précis, le mod peut utiliser la position de la cible à plus de 2,5 m si l’arme à distance est reconnue en main. Si la première direction est incohérente, il vérifie aussi les autres directions et vitesses disponibles. Si la cible disparaît brièvement pendant la chute, le mod conserve la demande jusqu’à 100 ms après l’heure prévue et vérifie à nouveau la cible avant la poussée.

Le mod mémorise jusqu’à trois départs de tir pendant cinq secondes chacun. Il vérifie la ligne de visée jusqu’à 200 m. Si le rayon manque la cible, il peut suivre jusqu’à huit PNJ vivants proches de cette ligne au-delà du rayon habituel de 30 m. Pour les flèches et les carreaux, la marge vers le bas augmente avec la distance. Ces limites de suivi ne garantissent pas la détection si un PNJ distant est absent des données transmises par le jeu.

Le mod écoute les événements `OnHit` et `DeadBody.Server.OnDamage` et attend jusqu’à 0,45 s que la cible soit morte, à zéro PV, inconsciente ou en ragdoll. Il applique le délai réglé avec `fed_set delai` aux projections en attente, y compris les tirs et le mode ×10. Lorsque le centre de masse et le bassin sont tous deux lisibles, le mod vérifie leur déplacement dans la direction demandée. Une vitesse affichée sans mouvement peut déclencher une nouvelle tentative. Les corps portés ou attachés restent exclus.

Si plusieurs morts correspondent au même tir estimé, le mod abandonne cette estimation. Une diminution du stock d’une munition peut aussi correspondre à un rechargement. À elle seule, elle ne suffit jamais à déplacer un corps déjà au sol. Les positions et les événements disponibles restent à confirmer en jeu.

### Réglages conservés

**Armes de mêlée et poings démarrent chacun à ×5.** Les messages de diagnostic et les boules restent visibles. Tape `fed_set force 10` pour retrouver la projection maximale de RAISIN et `fed_set force 5` pour revenir au réglage de CLEMENTINE.

**À mains nues**, lève les poings. Chaque main porte une boule passive de 6,5 cm de rayon, centrée sur les articulations des doigts ou sur la main si la position des doigts est indisponible. Le mod reconnaît la garde grâce à la hauteur des mains par rapport aux hanches ou à l’état de combat. Il garde brièvement le suivi pendant un geste descendant. La direction de chaque poussée vient du déplacement 3D de la boule en contact.

**Pour vérifier la première prise**, attends une nouvelle chute, ramasse le corps, marche, repose-le puis reprends-le. Le mod suspend les capteurs et annule les poussées en attente dès la demande de ramassage. Si le mod a provoqué le passage en ragdoll, il tente de libérer la pose au sol avant que le jeu commence la première prise. Si la prise est refusée ou annulée, il rétablit la physique. Une fois la première prise confirmée, les suivantes sont laissées au jeu. Le portage reste identique à la version 0.23.0. Après plusieurs prises et déposes, le corps peut rester debout.

**Le passage direct en ragdoll est activé par défaut.** Dès que le jeu signale la mort ou que le mod mesure le passage de PV positifs à zéro, le mod tente de couper la réaction et de donner la main à la physique du personnage. Standard conserve les réactions aux coups non mortels.

### Vérifier la chute

1. Vérifie le message **Fedhoria CLEMENTINE 0.28.0 Standard**. Pour isoler la chute, tape `fed_set force 0`, `fed_set force_poing 0` et `fed_set projectile 0` avant un nouvel essai. Les sphères restent visibles.
2. Surveille le message de chute. `0 PV` signale le passage à zéro. `IsDead` indique que le jeu a déclaré le PNJ mort. Le message `ragdoll confirme` signifie que le jeu a renvoyé ce profil après la demande. `ragdoll natif` indique que le profil était déjà actif. Avec `ragdoll demande`, vérifie le second message `profil ...` environ 0,2 seconde après la chute.
3. Rétablis la projection avec `fed_set force 5`, `fed_set force_poing 5` et `fed_set projectile 4`. Une rotation peut aussi venir de la physique du jeu ou de l'impulsion d'une sphère. Le profil seul ne prouve pas qu'aucune image d'animation n'est passée avant la détection.

| Commande | Effet pour les prochaines chutes |
| --- | --- |
| `fed_set mort 2` | Ragdoll direct de LITCHI, actif par défaut |
| `fed_set mort 1` | Interruption de la réaction comme dans COCO, à essayer si le portage pose problème |
| `fed_set mort 0` | Réactions de mort du jeu |

Les sphères suivent les poings ou l’objet tenu et traversent les corps sans bloquer le mouvement. À ×10, la projection agit uniquement sur le corps entier.

### Régler la poussée au corps à corps

Les exemples utilisent `force` pour les armes de mêlée. Remplace `force` par `force_poing` pour régler les poings séparément.

| Commande | Effet |
| --- | --- |
| `fed_set force 1` | Poussée locale simple |
| `fed_set force 0.5` | Divise la poussée par deux |
| `fed_set force 2` | Double la poussée locale dans la limite du plafond |
| `fed_set force 5` | Poussée locale et projection intermédiaire, réglage par défaut |
| `fed_set force 10` | Projection maximale du corps entier |
| `fed_set force 0` | Coupe les poussées des armes de mêlée et conserve le suivi |
| `fed_set visible 0` / `fed_set visible 1` | Masque ou affiche les sphères |
| `fed_os` | Affiche le suivi des deux mains et écrit les détails de la dernière poussée dans la console et le journal |
| `fed_status` | Affiche la puissance, le nombre de contacts et les impulsions demandées |
| `fed_tout` | Ajoute les objets mobiles au test. Retaper la commande revient au mode CORPS |

Le multiplicateur de corps à corps accepte les valeurs de 0 à 10, décimales comprises. La modification prend effet au contact suivant. Écarte les sphères du corps avant de refaire un essai. Les changements restent en mémoire pendant la session. Le mode TOUT se réinitialise au chargement d’une partie.

## Installation

1. Ferme complètement le jeu. Déplace l’ancien dossier `fedhoria_kcd` hors de `Mods`. La sonde FRAISE est facultative. Installe une seule édition. Les anciens PAK 0.2.0 et 0.3.0 peuvent provoquer une erreur de chargement des tables sur KCD II 1.5.6. Le nouveau PAK contient uniquement du Lua.
2. Utilise **Extraire tout** sur `fedhoria_kcd.zip` vers un dossier vide nommé `fedhoria_kcd`. Place ce dossier dans `Mods`, à côté des dossiers des autres mods. Garde le PAK intact.
3. Vérifie le chemin ci-dessous. Si `Mods/mod_order.txt` existe déjà, vérifie qu’il contient une ligne `fedhoria_kcd`.

```text
KingdomComeDeliverance2/
└── Mods/
    └── fedhoria_kcd/
        ├── mod.manifest
        ├── mod.cfg
        └── Data/
            └── fedhoria_kcd.pak
```

Pour désinstaller, ferme le jeu, retire le dossier et enlève son identifiant de la liste de chargement si tu l’avais ajouté.

## Vérifier une poussée

1. Vérifie le message **Fedhoria CLEMENTINE 0.28.0 Standard** et tape `fed_status` pour voir la force active.
2. À mains nues, tape `fed_os` en garde. La console indique `poing droit` et `poing gauche`. Un contact peut afficher `Poussee joueur | poing droit | x5`. Les messages indiquent les demandes envoyées au moteur.
3. Sur un coup fatal à ×5 ou un contact à ×10, `Vecteur 3D` donne les composantes X, Y et Z de la vitesse demandée, en m/s. À ×10, le mod demande 6 m/s dans la direction de la boule avant application de la levée.
4. Environ 1,25 s plus tard, `Deplacement horizontal` indique la distance horizontale entre le départ et l’arrivée et `dz` la variation finale de hauteur. `avance` donne la plus grande distance mesurée dans le sens horizontal du coup. `pic` indique la hauteur maximale observée au-dessus du départ. Le journal signale les nouvelles tentatives par `Relais projection XY`, `Z` ou `XYZ`.

### Comment la poussée est calculée

- Le mod suit la position et l’orientation du modèle tenu (`PickableItem`) du joueur et des PNJ à pied dans un rayon de 30 m. L’objet temporaire `GeomEntity` porte une série de sphères, ou de cubes de secours, avec les réponses physiques désactivées. Les réglages de collision du joueur et des PNJ restent intacts.
- La vitesse de chaque centre est la différence de ses positions dans le monde divisée par le temps écoulé. La rotation compte, même quand le milieu de l’objet ne bouge pas.
- `CheckCollisions` fournit les identifiants des deux parties et le centre du contact. Le mod vérifie que le point correspond à la sphère. Si seul son numéro est disponible, il utilise son centre. Pour les mouvements rapides ou les données incomplètes, un rayon sur le trajet du centre peut repérer une intersection entre deux mesures. Un contact sans position exploitable ne produit aucune poussée.
- Au-dessus de 2, le mod vérifie aussi les coups du porteur signalés par le jeu près du trajet d’une sphère. Pendant une nouvelle chute ou sur un PNJ inconscient, il peut aussi comparer ce trajet à des zones approximatives autour des articulations. Ces zones peuvent déclencher une poussée légèrement avant le contact visuel.
- Entre 0 et 2, la poussée locale est plafonnée à 35 N·s. Entre 2 et 10 exclus, la projection progressive et la poussée locale plafonnée à 12 N·s partent du même vecteur 3D. La réduction de la composante descendante de l’impulsion locale suit la même courbe que la levée. Les objets mobiles du mode TOUT conservent uniquement la poussée locale de LITCHI.
- À 10, seule la projection du corps entier est demandée sur les ragdolls. Au corps à corps, le mod utilise la trajectoire de la sphère, même lorsque le jeu indique une autre direction pour le coup. Les collisions avec le sol ou le décor peuvent ensuite modifier le mouvement.

### Chute, portage et autres réglages

Le mode CORPS accepte les acteurs morts, inconscients, à zéro PV ou en ragdoll, ainsi que les entités `DeadBody`. Le mode TOUT ajoute les objets mobiles. Le joueur, les PNJ debout en état normal, les objets en main du porteur et les corps attachés restent exclus. Le script identifie le corps par l’action de ramassage ou par un lien avec le joueur. Les lignes `Prise`, `Premiere prise`, `Portage` et `Depose` dans le journal permettent de suivre l’intervention. Le script ne modifie pas le profil des personnages inconscients pendant le portage.

En mode direct, le script vérifie les PV avant et après le traitement du coup par le jeu (`OnHit`). Il effectue aussi un contrôle différé pour les mises à jour tardives et surveille les PNJ proches indépendamment des coups. La ligne `Chute` dans `kcd.log` donne le moment de la détection, les PV et le profil initial.

Sur une nouvelle mort, le script tente de terminer la réaction en cours. Si le profil reste animé, il coupe les couches d’animation du PNJ et demande à son acteur le profil `ragdoll`. Si cette fonction manque ou refuse la demande, le script essaie directement `actor:RagDollize()`. Si le profil reste ou redevient `alive` après une demande acceptée, un seul essai de secours est possible dans les 80 premières millisecondes. Le script ne reconstruit pas le squelette. Il exclut de cette transition le joueur, les KO, les corps portés ou attachés et ceux déjà morts au premier relevé.

`fed_params` liste tous les paramètres. Utilise `fed_set <nom> <valeur>` pour les modifier et `fed_export` pour obtenir la ligne `FED_CONFIG`. `fed_reset` restaure les valeurs par défaut.

| Paramètre | Défaut | Effet |
| --- | --- | --- |
| `actif` | 1 | 0 suspend le script |
| `contact` | 1 | 0 retire les capteurs en conservant la gestion de la mort |
| `pnj` | 1 | 0 limite le suivi au joueur |
| `mort` | 2 | 2 pour le passage direct, 1 pour COCO, 0 pour les réactions du jeu |
| `force` | 5 | Armes de mêlée de 0 à 10, projection au-dessus de 2 |
| `force_poing` | 5 | Poings de 0 à 10, projection au-dessus de 2 |
| `delai` | 150 | Délai de projection en millisecondes, de 0 à 500 |
| `levee` | 3 | Levée des armes de mêlée de 0 à 3 m/s |
| `levee_poing` | 3 | Levée des poings de 0 à 3 m/s |
| `levee_projectile` | 0 | Levée des tirs de 0 à 3 m/s |
| `projectile` | 4 | Tirs du joueur de 0 à 20 |
| `visible` | 1 | 0 masque les capteurs sans interrompre les mesures |
| `tout` | 0 | 1 étend le test aux objets mobiles |
| `longueur` | 0.85 | Longueur estimée en mètres, de 0.2 à 1.6 |
| `axe` | 3 | Axe estimé, 1 pour X, 2 pour Y ou 3 pour Z |
| `inverse` | 0 | 1 inverse le sens de l’axe estimé |

Les trois derniers réglages servent uniquement lorsque les dimensions du modèle sont indisponibles. `fed_toggle` active ou désactive le mod. Le raccourci `fed_power` règle seulement les armes de mêlée.

## Construire et tester

```sh
python3 build.py
python3 tests/run.py lua5.1
python3 tests/dynamics.py
```

Les ZIP pour « Extraire tout » se trouvent dans `dist/0.28.0/`. Les archives qui incluent déjà le dossier du mod se trouvent dans `dist/`. Les 149 tests de chaque édition exécutent le Lua des archives avec des fonctions du jeu simulées. L’édition TEST historique désactive globalement certaines réactions, y compris aux coups non mortels. Utilise Standard pour vérifier le passage à zéro PV et les poussées.

Avec NumPy, MuJoCo 3.3.7 et Lupa 2.8, le test facultatif `tests/dynamics.py` exécute 188 simulations sur mannequin articulé et caisse mobile. Les capteurs ont des masques physiques nuls. Le simulateur applique les impulsions locales et les vitesses d’ensemble demandées par le Lua du ZIP Standard. Il mesure le déplacement horizontal du centre de masse du mannequin, au sol ou en début de chute. Les essais couvrent les deux côtés, deux tailles, plusieurs vitesses, deux fréquences, le multiplicateur, les passages sans contact et le mode TOUT. Vingt-quatre cas de corps à corps vérifient la montée et la retombée du mannequin lors d’une nouvelle chute. Huit autres vérifient le glissement du corps au sol sans levée automatique. Soixante cas comparent les trois types de tirs à ×2, ×3, ×4 et ×10, en début de chute et au sol, avec la direction native ou celle calculée à partir de deux points. Ces essais vérifient que le bassin, le torse, les deux jambes et les bras du mannequin démarrent dans la même direction. Ils ne valident pas les fonctions de KCD II en jeu.

## Crédits et références

Le projet s’inspire de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
- [Identifiants des objets de KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/Libs/Tables/item/item.xml)
- [Retrait par identifiant d’instance et quantité](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/C_ScriptBindInventory__DeleteItem@IFunctionHandler__@framework__T_WUIDScriptType@int.html)
- [Points d’attache de KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/Libs/Tables/item/attachment_slot.xml)
- [Documentation des intersections physiques en Lua](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindEntity__CheckCollisions@IFunctionHandler__.html)
- [Action de ramassage des PNJ](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/Scripts/Scripts/Entities/AI/Shared/BasicAIActions.lua)
- [État de portage dans KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/C_ScriptBindActor__IsCarryingCorpse@IFunctionHandler__.html)
- [Fin de la réaction en cours](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindHitDeathReactions__EndCurrentReaction@IFunctionHandler__.html)
- [Documentation de la fonction AddImpulse](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindEntity__AddImpulse@IFunctionHandler__.html)
