# Fedhoria KCD · ABRICOT 0.14.0 pour Kingdom Come: Deliverance II sur PC

**[Télécharger ABRICOT Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/abricot-0.14.0/downloads/0.14.0/standard/fedhoria_kcd.zip)**

Les sphères visibles suivent l’objet tenu. Par défaut, le mod demande une réponse physique au contact des corps. Pour essayer les contacts avec tous les solides, tape **`fed_tout`** dans la console. Retape la même commande pour revenir au mode **CORPS**.

### Passage sur un corps ou au coup fatal

**Le test est activé par défaut pour le joueur à pied.** Quand le jeu signale que le coup du joueur est fatal, le script essaie de réduire le recul visuel de l’objet tenu pendant environ 0,18 seconde. Si le jeu signale seulement une chute des PV à zéro ou une mort, le script vérifie aussi le mouvement et le contact avec ce même corps. Il ne prédit jamais le résultat d’un coup sur une cible vivante.

Pour les corps déjà tombés, le script compare le mouvement de l’objet aux limites du modèle. Il anticipe au maximum 40 ms et 20 cm. Il peut aussi réagir au premier contact détecté. Cette anticipation ne déplace ni le corps ni les sphères. La réponse physique reste confiée au moteur.

- `fed_passage` affiche le dernier essai et le nombre de valeurs confirmées. La console et `kcd.log` donnent les valeurs lues pour chaque réglage.
- `fed_set passage 0` coupe cette fonction et rétablit les valeurs précédentes. Les sphères continuent à fonctionner. `fed_set passage 1` réactive le test.
- `fed_tout` reste indépendant. Laisse-le désactivé pour comparer le recul sur un corps avec et sans passage.

**Limites.** Ces réglages sont globaux. Une autre animation simultanée peut être affectée. Une intersection détectée avec un obstacle, une entité inconnue ou un PNJ vivant interrompt le test. La détection peut arriver après le début du recul. Le script ne peut pas annuler une animation déjà imposée ni garantir que l’épée traverse le corps. Même un résultat de 4/4 confirme seulement la lecture des valeurs demandées. Un résultat de 0/4 signifie qu’aucune valeur n’a été confirmée.

### Portage et chute

Le jeu conserve le contrôle des mouvements, du profil physique et du squelette. À la mort, le mod demande une seule fois la fin de la réaction en cours. Si cette fonction est indisponible ou refuse, il tente une seule interruption de l’animation. Le jeu reste responsable de la chute et du portage. Certaines animations de mort peuvent donc persister. Le fichier `mod.cfg` de l’édition Standard reste vide.

Dès que le jeu signale que le joueur porte un corps, le script retire ses formes temporaires. Il reprend le suivi après la dépose. Le mod ne répare pas les états déjà enregistrés dans une sauvegarde. Vérifie le portage sur un nouveau corps. Pour comparer avec les animations d’origine, tape `fed_set mort 0` avant la chute suivante. `fed_set mort 1` réactive l’interruption.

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

## Vérifier les collisions

1. Vérifie le message **Fedhoria ABRICOT 0.14.0 Standard**. À pied, sors l’épée. Les sphères apparaissent sans commande. `fed_set visible 0` les masque et `fed_set visible 1` les réaffiche.
2. En mode **CORPS**, fais passer lentement les sphères contre un corps au sol. `fed_os` affiche l’état de chaque main. Vérifie si le corps se déplace.
3. Tape **`fed_tout`** une fois. Le message **TOUT** confirme que le filtre est levé. Ce test inclut le décor, les objets, le joueur et les PNJ vivants. Il peut gêner les déplacements ou le combat. Essaie-le à l’écart, sur un objet léger que tu as déjà vu bouger en jeu, puis sur le même corps.
4. Retape **`fed_tout`** pour rétablir **CORPS**. Le rechargement de la partie via `OnGameplayStarted` ou `fed_reset` désactive aussi le mode TOUT.

Si seul le mode TOUT déplace le corps, le filtre du mod est probablement en cause. Si seul l’objet bouge, le jeu peut avoir figé le corps ou limité ses interactions. Si rien ne bouge, vérifie `fed_status` et `fed_os`. La présence des sphères et le message **Intersection** ne suffisent pas à confirmer une réponse physique.

### Diagnostic

| Message ou commande | Interprétation |
| --- | --- |
| `Passage fatal` / `fatal au contact` | Coup fatal du joueur signalé ou chute observée au contact de l’objet en mouvement |
| `Passage approche` / `corps` | Mouvement vers un corps déjà tombé ou intersection détectée |
| `Passage indisponible` | Les quatre réglages sont absents, refusés ou illisibles |
| `pret` | La forme suit l’objet, prête à toucher un corps |
| `contact mort`, `contact KO`, `contact ragdoll`, `contact sleep`, `contact 0 PV`, `contact DeadBody` | Le script a identifié un corps et demandé une réponse physique |
| `filtre` | Une autre entité, un corps attaché ou une intersection inconnue bloque la réponse |
| `TOUT libre` / `TOUT intersection` | Les contacts sont ouverts avec tous les solides. La sonde indique si des formes se chevauchent |
| `TOUT sans sonde` | Le test physique reste actif même si les intersections ne sont pas lisibles |
| `portage` | Les formes sont retirées pendant le transport du corps |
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
| `fed_status` | Mode, nombre de formes autorisées à interagir sur le total prêt et compteur d’intersections |
| `fed_os` | État du suivi pour la main droite R et la main gauche L |
| `fed_export` | Ligne `FED_CONFIG` à partager avec les entrées `[FedhoriaKCD]` de `kcd.log` |

## Réglages en jeu

`fed_params` affiche les réglages. `fed_reset` restaure les valeurs par défaut. Les changements restent actifs pendant la session. Le changement de visibilité conserve les formes existantes.

| Paramètre | Défaut | Effet |
| --- | --- | --- |
| `actif` | 1 | 0 suspend le script |
| `passage` | 1 | 0 désactive le test du recul visuel |
| `mort` | 1 | 0 laisse les réactions de mort entièrement au jeu |
| `tout` | 0 | 1 ouvre les contacts avec tous les solides. Le raccourci `fed_tout` active aussi le suivi si nécessaire |
| `contact` | 1 | 0 supprime les formes physiques |
| `pnj` | 1 | 0 limite le suivi au joueur |
| `visible` | 1 | 0 masque les formes indépendamment des contacts |
| `force` | 1 | Réactivité du suivi entre 0.5 et 1.25 |
| `longueur` | 0.85 | Longueur estimée en mètres, de 0.2 à 1.6 |
| `axe` | 3 | Axe estimé, 1 pour X, 2 pour Y ou 3 pour Z |
| `inverse` | 0 | 1 inverse le sens de l’axe estimé |

Les trois derniers réglages concernent uniquement le mode **estimation**. Par exemple, `fed_set axe 2` permet de vérifier un alignement différent. Les raccourcis `fed_toggle` et `fed_power` restent disponibles.

## Fonctionnement et limites

Le mod suit les objets compatibles des humains à pied dans un rayon de 30 m. Le modèle en main est identifié par le jeu (`PickableItem`). Une entité temporaire `GeomEntity` porte une série de sphères de 5 à 9 cm de diamètre, ou des cubes de secours, réunies en un seul corps rigide. Cette forme reproduit approximativement le modèle tenu. Les volumes internes des dégâts et des parades restent indépendants. Le mod pilote uniquement la vitesse de sa propre forme et laisse le moteur résoudre les contacts. Il ne pousse pas les personnages par script.

En mode CORPS, le script examine les entités dynamiques touchées, y compris les corps au repos. Il accepte plusieurs corps, les acteurs morts, inconscients, à zéro PV, les profils physiques `ragdoll` ou `sleep` et les entités `DeadBody`. Un profil absent ne bloque plus un décès confirmé. La détection fonctionne aussi pour les corps déjà présents au chargement sans rejouer leur mort. Le filtrage se fait par forme entière à chaque relevé. Une autre entité dynamique touchée en même temps peut bloquer le contact, et un mouvement très rapide peut passer entre les relevés. Une forme créée ou recalée dans un corps doit d’abord en sortir.

Le mode TOUT retire le filtre des classes et demande des contacts physiques dans les deux sens sans dépendre de `CheckCollisions`. Il conserve les exclusions des tests de rayons et d’explosion. Les formes sont brièvement désactivées pendant un recalage ou si le jeu masque temporairement le modèle. Elles disparaissent quand l’objet est rangé. Le mod ne peut pas rendre mobile un objet statique ou restaurer un corps dont le jeu a retiré la physique.

### Réglages temporaires de l’animation

Le script essaie les deux noms de filtre visuel présents dans les références du jeu, `wh_cs_WeaponProcSolverNearColDistVisualFilter` et `wh_cs_WeaponSolverNearColDistVisualFilter`. Il demande une distance de 3 si la valeur actuelle est inférieure. Il essaie aussi de mettre à zéro les intensités visuelles de recul `wh_cs_WeaponSolverForceRecoilIntensityPos` et `wh_cs_WeaponSolverForceRecoilIntensityRot`. La disponibilité dépend de la version de KCD II. Aucun changement des filtres logiques de combat, des dégâts, de la vitesse du jeu ou des tables de données.

Les valeurs sont relues après chaque écriture. Le mod tente de rétablir les valeurs initiales dès la fin du délai, au rangement, pendant le portage, à la désactivation ou au rechargement. Une valeur modifiée entre-temps par un autre mod est conservée. Si une restauration échoue trois fois, le jeu affiche le nom du réglage à vérifier et sa valeur d’origine.

## Construire et tester

```sh
python3 build.py
python3 tests/run.py lua5.1
```

Les ZIP pour « Extraire tout » se trouvent dans `dist/0.14.0/`. Les archives qui incluent déjà le dossier du mod se trouvent dans `dist/`. Les 58 tests par édition rouvrent les archives et exécutent leur Lua avec des fonctions du jeu simulées. Ils couvrent les signaux de mort, les obstacles, les refus d’écriture et le rétablissement des réglages. L’édition TEST historique désactive globalement certaines réactions, y compris aux coups non mortels. Utilise Standard pour vérifier le portage et les contacts.

Avec NumPy, MuJoCo 3.3.7 et Lupa 2.8, `python3 tests/dynamics.py` exécute le Lua du PAK Standard. Les 40 essais avec mannequin articulé et les 16 essais avec caisse libre couvrent deux tailles de modèle, deux sens et deux fréquences. La caisse sert à comparer les modes CORPS et TOUT sans PNJ et sans sonde fonctionnelle. Ces essais ne permettent pas de valider le portage, les animations ni les collisions dans le moteur de KCD II.

## Crédits et références

Le projet s’inspire de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
- [Points d’attache de KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/Libs/Tables/item/attachment_slot.xml)
- [Documentation des intersections physiques en Lua](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindEntity__CheckCollisions@IFunctionHandler__.html)
- [État de portage dans KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/C_ScriptBindActor__IsCarryingCorpse@IFunctionHandler__.html)
- [Fin de la réaction en cours](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindHitDeathReactions__EndCurrentReaction@IFunctionHandler__.html)
- [Lecture des réglages dans KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindSystem__GetCVar@IFunctionHandler__.html)
- [Écriture des réglages dans KCD II](https://github.com/muyuanjin/kcd2-mod-docs/blob/9cb067543245ec5cf4e27b3d21e32485a35db518/script_bind_2025_01_14/CScriptBindSystem__SetCVar@IFunctionHandler__.html)
