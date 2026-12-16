# Fedhoria KCD · COCO 0.15.0 pour Kingdom Come: Deliverance II sur PC

**[Télécharger COCO Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/coco-0.15.0/downloads/0.15.0/standard/fedhoria_kcd.zip)**

Les sphères visibles suivent l’objet tenu et servent de capteurs. Elles traversent les objets sans les bloquer. Quand l’une d’elles touche un corps, le mod demande une petite impulsion à cet endroit, dans le sens du mouvement de cette sphère. Les réglages de recul d’ABRICOT et la commande `fed_passage` ont été retirés. L’épée elle-même garde les réactions de combat du jeu.

### Régler la poussée en jeu

| Commande | Effet |
| --- | --- |
| `fed_set force 1` | Intensité par défaut |
| `fed_set force 0.5` | Divise la poussée par deux |
| `fed_set force 2` | Double la poussée |
| `fed_set force 0` | Coupe les poussées et conserve le suivi |
| `fed_set visible 0` / `fed_set visible 1` | Masque ou affiche les sphères |
| `fed_os` | Affiche le suivi des deux mains et écrit les détails de la dernière poussée dans la console et le journal |
| `fed_status` | Affiche la puissance, le nombre de contacts et les impulsions demandées |
| `fed_tout` | Ajoute les objets mobiles au test. Retaper la commande revient au mode CORPS |

Le multiplicateur accepte les valeurs de 0 à 10, décimales comprises. La modification prend effet au contact suivant. Écarte les sphères du corps avant de refaire un essai. Les changements restent en mémoire pendant la session. Le mode TOUT se réinitialise au chargement d’une partie.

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

1. Vérifie le message **Fedhoria COCO 0.15.0 Standard**. À pied, sors l’épée. Les sphères s’affichent par défaut.
2. En mode CORPS, déplace les sphères contre le bras d’un personnage au sol. Un message comme `Poussee joueur | boule 6/12 | x1 | 5.00 Ns` indique le numéro de la sphère, le multiplicateur et l’impulsion demandée. La première sphère est celle qui se trouve près de la main.
3. Tape `fed_os` pour retrouver le point de contact et le vecteur de vitesse dans la console ou dans `kcd.log`. Le mot `surface` indique un chevauchement mesuré. Le mot `trajet` indique une intersection sur le trajet d’une sphère entre deux images. La partie `-1` laisse le moteur identifier le membre par sa position.
4. Si le déplacement est trop discret, essaie `fed_set force 2`. Pour comparer avec le jeu normal, utilise `fed_set force 0`. La commande `fed_tout` permet aussi de vérifier la poussée sur un objet mobile. Les sphères restent passives dans les deux modes.

Le message confirme l’appel à la fonction du jeu. Le moteur peut ignorer une impulsion trop faible, un corps figé ou une partie dont la physique est désactivée. Le mod n’a pas été exécuté dans KCD II ici.

### Comment la poussée est calculée

- Le mod suit la position et l’orientation du modèle tenu (`PickableItem`) du joueur et des PNJ à pied dans un rayon de 30 m. L’objet temporaire `GeomEntity` porte une série de sphères, ou de cubes de secours, avec les réponses physiques désactivées. Les réglages de collision du joueur et des PNJ restent intacts.
- La vitesse de chaque centre est la différence de ses positions dans le monde divisée par le temps écoulé. La rotation compte, même quand le milieu de l’objet ne bouge pas.
- `CheckCollisions` fournit les identifiants des deux parties et le centre du contact. Le mod vérifie que le point correspond à la sphère. Si seul son numéro est disponible, il utilise son centre. Pour les mouvements rapides ou les données incomplètes, un rayon sur le trajet du centre peut repérer une intersection entre deux mesures. Un contact sans position exploitable ne produit aucune poussée.
- Si plusieurs sphères rencontrent le même corps, le mod privilégie le contact de surface le plus rapide. Il demande au moteur de réveiller le corps et appelle `AddImpulse` sur la partie touchée, au point mesuré. Il conserve la direction du vecteur et ne remplace jamais la vitesse du corps entier.
- Pour un corps, l’intensité vaut **2,5 × vitesse de la sphère en m/s × force**, plafonnée à **35 N·s**. Le mode TOUT réduit le coefficient pour les objets de moins de 2,5 kg. Le seuil de mouvement est de 0,2 m/s.
- Un contact continu donne une seule poussée. Une séparation et un délai d’au moins 120 ms entre deux poussées sur un même corps évitent les répétitions. L’apparition d’une forme dans un corps, une téléportation ou une pose temporaire pendant le changement de modèle ne doivent pas déclencher d’impulsion.

### Chute, portage et autres réglages

Le mode CORPS accepte les acteurs morts, inconscients, à zéro PV ou en ragdoll, ainsi que les entités `DeadBody`. Le mode TOUT ajoute les objets mobiles. Le joueur, les PNJ debout en état normal, les objets en main du porteur et les corps attachés restent exclus. Quand le joueur porte un corps, le script retire les capteurs. Il reprend le suivi après la dépose.

À la mort, le script demande une seule fois la fin de la réaction en cours. Si la fonction est absente ou refuse, il tente une seule interruption de l’animation. Le squelette, la chute et le portage restent gérés par le jeu. Certaines animations de mort peuvent persister.

`fed_params` liste tous les paramètres. Utilise `fed_set <nom> <valeur>` pour les modifier et `fed_export` pour obtenir la ligne `FED_CONFIG`. `fed_reset` restaure les valeurs par défaut.

| Paramètre | Défaut | Effet |
| --- | --- | --- |
| `actif` | 1 | 0 suspend le script |
| `contact` | 1 | 0 retire les capteurs en conservant la gestion de la mort |
| `pnj` | 1 | 0 limite le suivi au joueur |
| `mort` | 1 | 0 laisse les réactions de mort entièrement au jeu |
| `force` | 1 | Multiplicateur de la poussée de 0 à 10 |
| `visible` | 1 | 0 masque les capteurs sans interrompre les mesures |
| `tout` | 0 | 1 étend le test aux objets mobiles |
| `longueur` | 0.85 | Longueur estimée en mètres, de 0.2 à 1.6 |
| `axe` | 3 | Axe estimé, 1 pour X, 2 pour Y ou 3 pour Z |
| `inverse` | 0 | 1 inverse le sens de l’axe estimé |

Les trois derniers réglages servent uniquement lorsque les dimensions du modèle sont indisponibles. Les raccourcis `fed_toggle` et `fed_power` restent disponibles.

## Construire et tester

```sh
python3 build.py
python3 tests/run.py lua5.1
python3 tests/dynamics.py
```

Les ZIP pour « Extraire tout » se trouvent dans `dist/0.15.0/`. Les archives qui incluent déjà le dossier du mod se trouvent dans `dist/`. Les 53 tests de chaque édition exécutent le Lua des archives avec des fonctions du jeu simulées. L’édition TEST historique désactive globalement certaines réactions, y compris aux coups non mortels. Utilise Standard pour vérifier les poussées.

Avec NumPy, MuJoCo 3.3.7 et Lupa 2.8, le test facultatif `tests/dynamics.py` exécute 64 simulations sur mannequin articulé et caisse mobile. Les capteurs ont des masques physiques nuls. Le simulateur applique au point indiqué uniquement les impulsions enregistrées par le Lua. Les essais couvrent les deux côtés, deux tailles, plusieurs vitesses, deux fréquences, le multiplicateur, les passages sans contact et le mode TOUT. Ils ne valident pas les fonctions de KCD II en jeu.

## Crédits et références

Le projet s’inspire de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
- [Points d’attache de KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/Libs/Tables/item/attachment_slot.xml)
- [Documentation des intersections physiques en Lua](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindEntity__CheckCollisions@IFunctionHandler__.html)
- [État de portage dans KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/C_ScriptBindActor__IsCarryingCorpse@IFunctionHandler__.html)
- [Fin de la réaction en cours](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindHitDeathReactions__EndCurrentReaction@IFunctionHandler__.html)
- [Documentation de la fonction AddImpulse](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindEntity__AddImpulse@IFunctionHandler__.html)
