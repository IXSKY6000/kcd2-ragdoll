# Fedhoria KCD · RAISIN 0.19.0 pour Kingdom Come: Deliverance II sur PC

**[Télécharger RAISIN Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/raisin-0.19.0/downloads/0.19.0/standard/fedhoria_kcd.zip)**

**À ×10, la projection suit le mouvement 3D de la boule au contact.** Le mod mémorise le vecteur de déplacement de cette boule avant le délai de 150 ms. Il conserve les proportions de X, Y et Z, y compris pour un geste descendant. Un geste horizontal donne une composante verticale nulle.

Le réglage par défaut conserve une vitesse de projection de 6 m/s. Le mod demande au moteur de l’appliquer au corps entier avec `SetVelocity`. En cas de refus explicite ou de fonction absente, l’impulsion centrale de secours de 240 N·s suit la même direction. Sans mouvement mesuré, le mod ne déclenche aucune poussée.

**Le passage direct en ragdoll est activé par défaut.** Dès que le jeu signale la mort ou que le mod mesure le passage de PV positifs à zéro, le mod tente de couper la réaction et de donner la main à la physique du personnage. Standard conserve les réactions aux coups non mortels.

### Vérifier la chute

1. Vérifie le message **Fedhoria RAISIN 0.19.0 Standard**. Pour isoler la chute, tape `fed_set force 0` avant un nouvel essai. Les sphères restent visibles.
2. Surveille le message de chute. `0 PV` signale le passage à zéro. `IsDead` indique que le jeu a déclaré le PNJ mort. Le message `ragdoll confirme` signifie que le jeu a renvoyé ce profil après la demande. `ragdoll natif` indique que le profil était déjà actif. Avec `ragdoll demande`, vérifie le second message `profil ...` environ 0,2 seconde après la chute.
3. Rétablis la projection avec `fed_set force 10`. Une rotation peut aussi venir de la physique du jeu ou de l'impulsion d'une sphère. Le profil seul ne prouve pas qu'aucune image d'animation n'est passée avant la détection.

| Commande | Effet pour les prochaines chutes |
| --- | --- |
| `fed_set mort 2` | Ragdoll direct de LITCHI, actif par défaut |
| `fed_set mort 1` | Interruption de la réaction comme dans COCO, à essayer si le portage pose problème |
| `fed_set mort 0` | Réactions de mort du jeu |

Les sphères suivent l’objet tenu et traversent les corps sans bloquer le mouvement. À ×10, chaque contact validé déclenche une seule projection du corps entier.

### Régler la poussée en jeu

| Commande | Effet |
| --- | --- |
| `fed_set force 1` | Poussée locale simple |
| `fed_set force 0.5` | Divise la poussée par deux |
| `fed_set force 2` | Double la poussée locale dans la limite du plafond |
| `fed_set force 5` | Ajoute une projection intermédiaire du corps entier |
| `fed_set force 10` | Projection 3D activée par défaut |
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

1. Vérifie le message **Fedhoria RAISIN 0.19.0 Standard** et déplace les boules contre le corps.
2. Le message `Vecteur 3D | boule 6 | surface | SetVelocity | (3.60,0.00,-4.80)` indique la boule, le mode de détection, la fonction appelée et le vecteur demandé en m/s. Une troisième valeur négative correspond à un mouvement vers le bas. À la mort, la mention `passage` indique une trajectoire récente près du PNJ, utilisée quand la collision disparaît pendant la chute. Cette estimation peut aussi accepter un geste passé tout près du corps.
3. Vérifie ensuite `Deplacement horizontal ... m | dz ... m | x10`. Le champ `dz` indique la variation de hauteur. Le jeu peut ignorer la demande. Les 16 simulations de gestes horizontaux à ×10 ont donné 2,35 à 4,18 m de déplacement horizontal. La distance dans KCD II reste à vérifier.
4. Si nécessaire, `fed_status` donne le nombre de contacts et de poussées. `fed_os` affiche le détail dans la console et le journal.

### Comment la poussée est calculée

- Le mod suit la position et l’orientation du modèle tenu (`PickableItem`) du joueur et des PNJ à pied dans un rayon de 30 m. L’objet temporaire `GeomEntity` porte une série de sphères, ou de cubes de secours, avec les réponses physiques désactivées. Les réglages de collision du joueur et des PNJ restent intacts.
- La vitesse de chaque centre est la différence de ses positions dans le monde divisée par le temps écoulé. La rotation compte, même quand le milieu de l’objet ne bouge pas.
- `CheckCollisions` fournit les identifiants des deux parties et le centre du contact. Le mod vérifie que le point correspond à la sphère. Si seul son numéro est disponible, il utilise son centre. Pour les mouvements rapides ou les données incomplètes, un rayon sur le trajet du centre peut repérer une intersection entre deux mesures. Un contact sans position exploitable ne produit aucune poussée.
- Au-dessus de 2, le mod vérifie aussi les coups du porteur signalés par le jeu près du trajet d’une sphère. En dernier recours, il compare ce trajet à des zones approximatives autour des articulations. Ces zones peuvent déclencher une poussée légèrement avant le contact visuel.
- Entre 0 et 2, la poussée locale est plafonnée à 35 N·s. Entre 2 et 10 exclus, la projection progressive et la poussée locale plafonnée à 12 N·s suivent le même vecteur 3D. Les objets mobiles du mode TOUT conservent uniquement la poussée locale de LITCHI.
- À 10, seule la projection du corps entier est demandée sur les ragdolls. Le mod utilise la trajectoire de la sphère, même lorsque le jeu indique une autre direction pour le coup. Les collisions avec le sol ou le décor peuvent ensuite modifier le mouvement.

### Chute, portage et autres réglages

Le mode CORPS accepte les acteurs morts, inconscients, à zéro PV ou en ragdoll, ainsi que les entités `DeadBody`. Le mode TOUT ajoute les objets mobiles. Le joueur, les PNJ debout en état normal, les objets en main du porteur et les corps attachés restent exclus. Quand le joueur porte un corps, le script retire les capteurs. Il reprend le suivi après la dépose.

En mode direct, le script vérifie les PV avant et après le traitement du coup par le jeu (`OnHit`). Il effectue aussi un contrôle différé pour les mises à jour tardives et surveille les PNJ proches indépendamment des coups. La ligne `Chute` dans `kcd.log` donne le moment de la détection, les PV et le profil initial.

Sur une nouvelle mort, le script tente de terminer la réaction en cours. Si le profil reste animé, il coupe les couches d’animation du PNJ et demande à son acteur le profil `ragdoll`. Si cette fonction manque ou refuse la demande, le script essaie directement `actor:RagDollize()`. Si le profil reste ou redevient `alive` après une demande acceptée, un seul essai de secours est possible dans les 80 premières millisecondes. Le script ne reconstruit pas le squelette. Il exclut de cette transition le joueur, les KO, les corps portés ou attachés et ceux déjà morts au premier relevé.

`fed_params` liste tous les paramètres. Utilise `fed_set <nom> <valeur>` pour les modifier et `fed_export` pour obtenir la ligne `FED_CONFIG`. `fed_reset` restaure les valeurs par défaut.

| Paramètre | Défaut | Effet |
| --- | --- | --- |
| `actif` | 1 | 0 suspend le script |
| `contact` | 1 | 0 retire les capteurs en conservant la gestion de la mort |
| `pnj` | 1 | 0 limite le suivi au joueur |
| `mort` | 2 | 2 pour le passage direct, 1 pour COCO, 0 pour les réactions du jeu |
| `force` | 10 | Intensité de 0 à 10, projection au-dessus de 2 |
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

Les ZIP pour « Extraire tout » se trouvent dans `dist/0.19.0/`. Les archives qui incluent déjà le dossier du mod se trouvent dans `dist/`. Les 75 tests de chaque édition exécutent le Lua des archives avec des fonctions du jeu simulées. L’édition TEST historique désactive globalement certaines réactions, y compris aux coups non mortels. Utilise Standard pour vérifier le passage à zéro PV et les poussées.

Avec NumPy, MuJoCo 3.3.7 et Lupa 2.8, le test facultatif `tests/dynamics.py` exécute 80 simulations sur mannequin articulé et caisse mobile. Les capteurs ont des masques physiques nuls. Le simulateur applique les impulsions locales et les vitesses d’ensemble demandées par le Lua du ZIP Standard. Il mesure le déplacement horizontal du centre de masse du mannequin, au sol ou en début de chute. Les essais couvrent les deux côtés, deux tailles, plusieurs vitesses, deux fréquences, le multiplicateur, les passages sans contact et le mode TOUT. Ils ne valident pas les fonctions de KCD II en jeu.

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
