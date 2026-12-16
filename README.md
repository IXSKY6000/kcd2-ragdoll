# Fedhoria KCD · Prototype de collision physique pour Kingdom Come: Deliverance II

**PAPAYE 0.12.0 pour PC** garde la forme physique sur l’objet en main, même sans cadavre à proximité et pendant un combat. Elle est visible par défaut dans cette version d’essai. Tape `fed_set visible 0` pour masquer les sphères tout en conservant le suivi et les contacts.

**Filtrage des contacts.** Le mod demande au moteur une réponse physique uniquement si un seul PNJ humain mort avec le profil `ragdoll` est confirmé. Un PNJ vivant, inconscient ou dont le profil est inconnu ne déclenche aucun contact. Le jeu gère toujours les dégâts et les blocages. La transition vers le ragdoll natif à zéro PV est conservée.

### Ce que corrige PAPAYE

MELON retirait la forme à plus de 4,8 m du dernier corps admissible ou lors de certains mouvements brusques. PAPAYE conserve la même forme et la recale avec les contacts coupés si elle prend trop de retard. Un changement de visibilité ne la recrée plus.

Le suivi repose sur l’objet en main identifié par le jeu (`PickableItem`) et son porteur. Si le jeu masque brièvement cet objet, le script peut conserver le suivi visuel pendant 0,2 seconde en utilisant le déplacement de la main. Les contacts restent alors désactivés. Le rangement, le changement de porteur ou la perte prolongée de l’objet retirent la forme.

**Limite à vérifier en jeu.** La forme reproduit approximativement le modèle tenu avec des sphères de 5 à 9 cm de diamètre. La géométrie interne des dégâts et des parades reste inaccessible aux mesures de FRAISE. Le script ne donne aucune impulsion aux corps.

## Télécharger et installer

- **[Télécharger PAPAYE Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/papaye-0.12.0/downloads/0.12.0/standard/fedhoria_kcd.zip)** pour conserver les réactions de combat du jeu. Le script interrompt les animations à la mort du PNJ et demande le profil ragdoll.
- [Télécharger PAPAYE TEST](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/papaye-0.12.0/downloads/0.12.0/test/fedhoria_kcd.zip) si des animations de mort persistent. Cette édition reprend les réglages globaux de POIRE TEST. **Ils peuvent aussi supprimer les réactions aux coups non mortels** du joueur, des PNJ et des animaux. Les deux éditions utilisent le même Lua de contact.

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

1. Vérifie le message **Fedhoria PAPAYE 0.12.0 Standard**. À pied, sors l’épée loin de tout corps. Les sphères doivent apparaître sans commande. `fed_os` affiche le suivi de chaque main.
2. En combat, vérifie que la forme suit toujours l’objet devant un PNJ vivant. Le compteur de contacts de `fed_status` doit rester stable s’il n’y a aucun ragdoll.
3. Près d’un corps isolé, écarte d’abord la forme puis rapproche-la doucement. **Contact physique joueur** ou **Contact physique PNJ** indique que le script a demandé au moteur de traiter le contact. Vérifie visuellement le déplacement du corps.
4. Tape `fed_set visible 0` puis `fed_set visible 1` pour masquer et réafficher la même forme. Elle doit disparaître quand tu ranges l’épée. `fed_set contact 0` désactive le suivi et les contacts en conservant la transition à zéro PV.

### Diagnostic

| Message ou commande | Interprétation |
| --- | --- |
| `suivi` | La forme suit l’objet en l’absence de ragdoll confirmé |
| `pret` | Le jeu signale une forme dégagée et au moins un ragdoll admissible dans la zone |
| `contact` | Le mod a demandé une réponse physique sur un ragdoll |
| `filtre` | Un obstacle, un PNJ vivant ou une intersection ambiguë bloque la réponse |
| `ecarter` | La forme chevauche déjà le corps. Éloigne-la avant de reprendre contact |
| `recalage` | Le script réajuste la forme après un mouvement rapide |
| `suivi temporaire` | Les informations sur l’objet sont momentanément incomplètes. Le contact est suspendu |
| `test indisponible` | Le moteur n’a pas fourni les intersections. Le suivi continue sans contact |
| `PickableItem modele` | L’objet tenu est identifié. Le script utilise sa position, son orientation et ses dimensions |
| `PickableItem estimation` | L’objet est identifié, mais ses dimensions sont indisponibles. Le script utilise les réglages manuels |
| `main vide` | Aucun identifiant utilisable pour cette main, ou le même objet est déjà suivi de l’autre côté |
| `objet non localise` | Aucun objet visible avec un identifiant et un porteur confirmés |
| `modele incompatible` | Les dimensions du modèle ne permettent pas de définir une forme allongée |
| `volume physique absent` | Le moteur n’a pas confirmé le chargement de toutes les parties physiques |
| `CheckCollisions sans resultat` | La version du jeu n’a pas fourni le résultat attendu pour les intersections |
| `fed_status` | Version, compteurs de formes, tests d’intersection et contacts |
| `fed_os` | État du suivi pour la main droite R et la main gauche L |
| `fed_export` | Ligne `FED_CONFIG` à partager avec les entrées `[FedhoriaKCD]` de `kcd.log` |

## Réglages en jeu

`fed_params` affiche les réglages. `fed_reset` restaure les valeurs par défaut. Les changements restent actifs pendant la session. Le changement de visibilité conserve les formes existantes.

| Paramètre | Défaut | Effet |
| --- | --- | --- |
| `actif` | 1 | 0 suspend le script. Les réglages de mod.cfg restent en place |
| `contact` | 1 | 0 supprime les formes physiques |
| `pnj` | 1 | 0 limite le suivi au joueur |
| `visible` | 1 | 0 masque les formes indépendamment des contacts |
| `force` | 1 | Réactivité du suivi entre 0.5 et 1.25 |
| `longueur` | 0.85 | Longueur estimée en mètres, de 0.2 à 1.6 |
| `axe` | 3 | Axe estimé, 1 pour X, 2 pour Y ou 3 pour Z |
| `inverse` | 0 | 1 inverse le sens de l’axe estimé |

Les trois derniers réglages concernent uniquement le mode **estimation**. Par exemple, `fed_set axe 2` permet de vérifier un alignement différent. Les raccourcis `fed_toggle` et `fed_power` restent disponibles.

## Fonctionnement et limites

Le mod suit les humains à pied dans un rayon de 30 m. Il surveille les PV et le signal de mort du moteur. Il transmet les événements d’impact au gestionnaire du jeu avec leurs paramètres d’origine. Un corps déjà mort au chargement peut recevoir un contact sans rejouer la transition.

Dès que le jeu confirme un objet tenu compatible, le mod essaie de créer une entité `GeomEntity` indépendante pour chaque objet suivi. Il charge une série de sphères du jeu, ou des cubes de secours, puis les regroupe en un seul corps rigide. Il oriente et déplace cette forme en réglant sa vitesse avec des limites de suivi. Elle peut donc prendre du retard lors d’un mouvement rapide. Elle est exclue des sauvegardes et retirée lorsque le suivi s’arrête.

En présence de ragdolls confirmés, le script utilise `CheckCollisions` pour interroger la géométrie de la forme. Il demande une réponse physique uniquement lors d’un chevauchement avec un seul corps admissible. Il vérifie de nouveau le décès et exclut notamment les inconscients. Un obstacle ou un autre personnage détecté en même temps peut bloquer le contact. Le moteur peut également ignorer la demande. Les mouvements très brefs peuvent passer entre deux relevés. Si la forme ne peut pas être créée ou sécurisée, le script la retire. Si seule la lecture des intersections échoue, elle reste en place avec le contact désactivé.

## Construire et tester

```sh
python3 build.py
python3 tests/run.py lua5.1
```

Les ZIP pour « Extraire tout » se trouvent dans `dist/0.12.0/`. Les archives qui incluent déjà le dossier du mod se trouvent dans `dist/`. Les tests rouvrent les deux éditions et exécutent leur Lua avec des fonctions du jeu simulées.

Avec NumPy, MuJoCo 3.3.7 et Lupa 2.8, `python3 tests/dynamics.py` exécute le Lua du PAK Standard. MuJoCo crée une forme rigide à partir des sphères demandées par le script et résout les contacts avec un mannequin articulé. Les 40 essais couvrent deux tailles de modèle, les deux bras, deux fréquences, des mouvements lents et rapides, des passages à distance, un objet immobile et un contact refusé en présence d’un tiers simulé. Le banc d’essai reproduit les appels Lua et ne permet pas de confirmer leur comportement sous CryEngine.

## Crédits et références

Le projet s’inspire de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
- [Points d’attache de KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/Libs/Tables/item/attachment_slot.xml)
- [Documentation des intersections physiques en Lua](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindEntity__CheckCollisions@IFunctionHandler__.html)
