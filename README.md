# Fedhoria KCD · Prototype de collision physique pour Kingdom Come: Deliverance II

**MELON 0.11.0 pour PC** conserve le passage au ragdoll natif à zéro PV. Près d’un corps, le script demande au jeu de créer une forme rigide indépendante qui suit l’objet en main. Le moteur physique calcule la réaction au contact. Le script ne donne aucune impulsion au corps et ne modifie ni sa vitesse ni ses articulations.

**Prototype à vérifier en jeu.** La forme reproduit approximativement le volume de l’objet tenu. Le mod ne copie pas la géométrie interne des blocages. La disponibilité des primitives, les filtres de collision et le mouvement réel des corps dans KCD II restent à confirmer.

### Ce que corrige MELON

Les deux relevés de FRAISE montrent que les points `RightWeaponSlot` et `LeftWeaponSlot` coïncident avec les attaches de rangement. MELON suit désormais l’entité `PickableItem` visible dont l’identifiant correspond à celui de la main et dont le jeu confirme le porteur. Une main vide ou un objet tenu à deux mains ne génère plus de rangée supplémentaire. Si le jeu ne confirme plus le lien, la forme est retirée.

Le script lit la position, les axes et les dimensions du modèle tenu. Il ajuste la largeur des sphères entre 5 et 9 cm. La sonde a renvoyé un volume nul pour les deux parties interrogées de l’objet tenu. On ne peut donc pas confirmer la géométrie utilisée par le système de dégâts.

## Télécharger et installer

- **[Télécharger MELON Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/melon-0.11.0/downloads/0.11.0/standard/fedhoria_kcd.zip)** pour conserver les réactions de combat du jeu. Le script interrompt les animations à la mort du PNJ et demande le profil ragdoll.
- [Télécharger MELON TEST](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/melon-0.11.0/downloads/0.11.0/test/fedhoria_kcd.zip) si des animations de mort persistent. Cette édition reprend les réglages globaux de POIRE TEST. **Ils peuvent aussi supprimer les réactions aux coups non mortels** du joueur, des PNJ et des animaux. Les deux éditions utilisent le même Lua de contact.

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

## Essai recommandé

1. Vérifie le message **Fedhoria MELON 0.11.0 Standard**. À la mort d’un PNJ à pied, **0 PV** ou **IsDead** indique le déclenchement. Le profil observé apparaît ensuite. Les corps déjà présents dans une sauvegarde peuvent aussi servir au test.
2. Près d’un corps isolé, garde l’objet en main à distance du corps et tape `fed_set contact 1` puis `fed_set visible 1`. Une rangée de petites sphères doit suivre l’objet. **Forme physique prete** indique que le mod a pu lire les volumes physiques et interroger les intersections. Tape `fed_os` pour voir le détail de chaque main du joueur.
3. Déplace doucement la forme au contact du corps. **Contact physique joueur** ou **Contact physique PNJ** signifie qu’une intersection admissible a été trouvée et que le script a demandé au moteur de traiter la collision. Vérifie visuellement si le corps bouge. Le message seul ne confirme pas le déplacement.
4. Éloigne la forme puis range l’objet. La forme doit disparaître. Pour revenir au rendu invisible, tape `fed_set visible 0`. La commande `fed_set contact 0` enlève les formes tout en gardant la transition à zéro PV.

### Diagnostic

| Message ou commande | Interprétation |
| --- | --- |
| `pret` | Le mod a pu lire les volumes de la forme |
| `ecarter` | La forme a été créée dans un corps. Éloigne-la avant le premier contact |
| `PickableItem modele` | L’objet tenu est identifié. Le script utilise sa position, son orientation et ses dimensions |
| `PickableItem estimation` | L’objet est identifié, mais ses dimensions sont indisponibles. Le script utilise les réglages manuels |
| `main vide` | Aucun identifiant utilisable pour cette main, ou le même objet est déjà suivi de l’autre côté |
| `objet non localise` | Aucun objet visible avec un identifiant et un porteur confirmés |
| `modele incompatible` | Les dimensions du modèle ne permettent pas de définir une forme allongée |
| `aucun corps` | Le script n’a trouvé aucun PNJ mort admissible dans la zone suivie |
| `volume physique absent` | Le moteur n’a pas confirmé le chargement de toutes les parties physiques |
| `CheckCollisions sans resultat` | La version du jeu n’a pas fourni le résultat attendu pour les intersections |
| `fed_status` | Version, compteurs de formes, tests d’intersection et contacts |
| `fed_os` | État du suivi pour la main droite R et la main gauche L |
| `fed_export` | Ligne `FED_CONFIG` à partager avec les entrées `[FedhoriaKCD]` de `kcd.log` |

## Réglages en jeu

`fed_params` affiche les réglages. `fed_reset` restaure les valeurs par défaut. Les changements restent actifs pendant la session. Une modification avec `fed_set` recrée les formes à proximité.

| Paramètre | Défaut | Effet |
| --- | --- | --- |
| `actif` | 1 | 0 suspend le script. Les réglages de mod.cfg restent en place |
| `contact` | 1 | 0 supprime les formes physiques |
| `pnj` | 1 | 0 limite le suivi au joueur |
| `visible` | 0 | 1 affiche les primitives en jeu pour le diagnostic |
| `force` | 1 | Réactivité du suivi entre 0.5 et 1.25 |
| `longueur` | 0.85 | Longueur estimée en mètres, de 0.2 à 1.6 |
| `axe` | 3 | Axe estimé, 1 pour X, 2 pour Y ou 3 pour Z |
| `inverse` | 0 | 1 inverse le sens de l’axe estimé |

Les trois derniers réglages concernent uniquement le mode **estimation**. Par exemple, `fed_set axe 2` permet de vérifier un alignement différent. Les raccourcis `fed_toggle` et `fed_power` restent disponibles.

## Fonctionnement et limites

Le mod suit les humains à pied dans un rayon de 30 m. Il surveille les PV et le signal de mort du moteur. Il transmet les événements d’impact au gestionnaire du jeu avec leurs paramètres d’origine. Un corps déjà mort au chargement peut recevoir un contact sans rejouer la transition.

À moins de 4,8 m d’un corps admissible, le mod essaie de créer une entité `GeomEntity` indépendante pour chaque objet suivi. Il charge une série de sphères du jeu, ou des cubes de secours, puis les regroupe en un seul corps rigide. Il oriente et déplace cette forme en réglant sa vitesse avec des limites de suivi. Elle peut donc prendre du retard lors d’un mouvement rapide. Elle est exclue des sauvegardes et retirée lorsque le suivi s’arrête.

Le script utilise `CheckCollisions` pour interroger la géométrie de la forme. Il demande une réponse physique uniquement lors d’un chevauchement avec un seul corps admissible. Il vérifie de nouveau le décès et exclut notamment les inconscients. Un obstacle ou un autre personnage détecté en même temps peut bloquer le contact. Le moteur peut également ignorer la demande. Les mouvements très brefs peuvent passer entre deux relevés. En cas d’échec de la création ou des vérifications physiques, la forme est retirée. Le script ne revient pas aux impulsions de POIRE.

## Construire et tester

```sh
python3 build.py
python3 tests/run.py lua5.1
```

Les ZIP pour « Extraire tout » se trouvent dans `dist/0.11.0/`. Les archives qui incluent déjà le dossier du mod se trouvent dans `dist/`. Les tests rouvrent les deux éditions et exécutent leur Lua avec des fonctions du jeu simulées.

Avec NumPy, MuJoCo 3.3.7 et Lupa 2.8, `python3 tests/dynamics.py` exécute le Lua du PAK Standard. MuJoCo crée une forme rigide à partir des sphères demandées par le script et résout les contacts avec un mannequin articulé. Les 40 essais couvrent deux tailles de modèle, les deux bras, deux fréquences, des mouvements lents et rapides, des passages à distance, un objet immobile et un contact refusé en présence d’un tiers simulé. Le banc d’essai reproduit les appels Lua et ne permet pas de confirmer leur comportement sous CryEngine.

## Crédits et références

Le projet s’inspire de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
- [Points d’attache de KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/Libs/Tables/item/attachment_slot.xml)
- [Documentation des intersections physiques en Lua](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindEntity__CheckCollisions@IFunctionHandler__.html)
