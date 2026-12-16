# Fedhoria KCD · Contacts avec les ragdolls de Kingdom Come: Deliverance II

**POIRE 0.9.0 pour PC** demande le passage au ragdoll natif dès la perte des derniers PV. Le jeu gère ensuite la chute et le repos. Le mod a retiré le roulis automatique, les gestes programmés et les changements de vitesse de CITRON.

Un objet tenu par le joueur ou un PNJ peut déplacer un corps au contact. La détection utilise une approximation de la forme de l’objet et les intersections signalées par le moteur. Cette fonction est expérimentale. Le rendu dans KCD II reste à confirmer.

## Télécharger et installer

- **[Télécharger POIRE Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.9.0/standard/fedhoria_kcd.zip)** pour conserver les réactions de combat du jeu. Le script interrompt les animations à la mort du PNJ et demande le profil ragdoll.
- [Télécharger POIRE TEST](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.9.0/test/fedhoria_kcd.zip) si des animations de mort persistent. Cette édition reprend les réglages globaux de CITRON TEST. **Ils peuvent aussi supprimer les réactions aux coups non mortels** du joueur, des PNJ et des animaux. Les deux éditions utilisent le même Lua de contact.

1. Ferme complètement le jeu. Déplace toute ancienne version hors du dossier `Mods`. Installe une seule édition. Les anciens PAK 0.2.0 et 0.3.0 peuvent provoquer une erreur de chargement des tables sur KCD II 1.5.6. Le nouveau PAK contient uniquement du Lua.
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

## Vérifier le résultat

1. Au lancement, vérifie que **Fedhoria POIRE 0.9.0 Standard** ou **Fedhoria POIRE 0.9.0 TEST** apparaît. La commande `fed_status` rappelle la version et les compteurs.
2. Sur un PNJ humain à pied, les messages **0 PV** ou **IsDead** puis **profil ragdoll** indiquent la détection et le profil observé. Sans contact, le corps doit retomber et rester soumis à la seule physique du jeu.
3. À proximité d’un corps, fais passer l’objet en main au-dessus du corps puis au contact. **Contact joueur** ou **Contact PNJ** signifie qu’une poussée locale a été demandée. Le moteur peut l’ignorer. Le message est limité en fréquence.
4. Tape `fed_os` près du corps pour afficher le suivi des deux mains du joueur. **modele** utilise les dimensions de l’objet accessible. **estimation** indique le point d’attache ou l’os suivi et l’axe utilisé. **main vide** indique que le jeu ne signale aucun objet dans cette main. **aucun corps** indique qu’aucun PNJ mort admissible n’a été trouvé.
5. Pour comparer avec le comportement sans contacts supplémentaires, tape `fed_set contact 0`. La transition à zéro PV reste active. `fed_set contact 1` réactive les contacts.

Si le mouvement manque, copie les lignes `[FedhoriaKCD]` de `kcd.log` après `fed_status`, `fed_os` et `fed_export`. Le nombre de sondes indique les recherches d’intersection effectuées. Le compteur de contacts indique les demandes de poussée acceptées par l’interface Lua.

## Réglages en jeu

La commande `fed_params` affiche les réglages. `fed_export` écrit une ligne `FED_CONFIG` à partager. Les changements durent jusqu’au redémarrage du jeu. `fed_reset` restaure les valeurs par défaut.

| Paramètre | Défaut | Effet |
| --- | --- | --- |
| `actif` | 1 | 0 suspend tout le script. Les réglages de mod.cfg restent en place |
| `contact` | 1 | 0 désactive les poussées de contact |
| `pnj` | 1 | 0 conserve seulement les contacts du joueur |
| `force` | 1 | Intensité des poussées de 0.5 à 1.25, dans les limites du contrôleur |
| `longueur` | 0.85 | Longueur estimée en mètres, de 0.2 à 1.6 |
| `axe` | 3 | Axe estimé, 1 pour X, 2 pour Y ou 3 pour Z. Si le jeu expose seulement la direction avant, Y est utilisé |
| `inverse` | 0 | 1 inverse le sens de l’axe estimé |

Les trois derniers réglages concernent uniquement le mode **estimation**. Par exemple, `fed_set axe 2` permet de vérifier un alignement différent. Les raccourcis `fed_toggle` et `fed_power` restent disponibles.

## Comment ça marche

Le mod suit les humains à pied dans un rayon de 30 m. Il surveille les PV et le signal de mort du moteur. Il transmet les événements d’impact au gestionnaire du jeu avec leurs paramètres d’origine. Un corps déjà mort au chargement peut recevoir un contact sans rejouer la transition.

Près d’un corps, le script suit les objets en main avec un segment virtuel. Il lit les dimensions du modèle si celui-ci est accessible comme entité. Sinon, il estime la position et l’orientation à partir du squelette. Les scripts Lua consultés ne fournissent aucune méthode documentée pour copier la forme exacte utilisée pour les blocages et les dégâts. La précision dépend du modèle et des données disponibles, en particulier en vue subjective.

Le script teste le déplacement de plusieurs points du segment entre deux relevés, puis le segment lui-même. Il vérifie la première intersection physique et les obstacles. Pour demander une impulsion au point de contact, il exige un PNJ mort, exclut les inconscients et vérifie que l’objet se rapproche. Il ignore les changements d’équipement, les déplacements brusques entre relevés et le début de la transition. Il limite les poussées à une par corps toutes les 0,14 seconde.

Aucune entité supplémentaire n’est créée. Le script de contact ne change ni les filtres de collision, ni les dégâts, ni les blocages. Il ne force aucune vitesse et ne fixe aucune articulation. Si le jeu ne renvoie pas la position, la direction ou une intersection exploitable, la poussée peut manquer.

## Construire et tester

```sh
python3 build.py
python3 tests/run.py lua5.1
```

Les ZIP pour « Extraire tout » se trouvent dans `dist/0.9.0/`. Les archives qui incluent déjà le dossier du mod se trouvent dans `dist/`. Les tests rouvrent les deux éditions et exécutent leur Lua avec des fonctions du jeu simulées. Les contrôles portent sur le chargement, la transition, les sondes, les exclusions, les obstacles et les réglages.

Avec NumPy, MuJoCo 3.3.7 et Lupa 2.8, `python3 tests/dynamics.py` exécute le PAK Standard sur un mannequin articulé. Le test compare les contacts à des passages à distance, à un objet immobile et au suivi désactivé, sur les deux bras et à deux fréquences. Ce banc d’essai utilise son propre moteur physique.

## Crédits et références

Le projet s’inspire de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)

- [Points d’attache de KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/Libs/Tables/item/attachment_slot.xml)
- [Documentation des intersections physiques en Lua](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindPhysics__RayWorldIntersection@IFunctionHandler__.html)
