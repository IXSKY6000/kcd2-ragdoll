# Fedhoria KCD · Ragdolls actifs pour Kingdom Come: Deliverance II

**Version expérimentale 0.3.0 pour PC.** Ce portage non officiel reprend le contrôleur physique de l’archive *Older Fedhoria* (Garry’s Mod, 2021). Les deux archives sont testées sous Lua 5.1 avec une simulation des fonctions du jeu. Le rendu et les performances dans KCD II restent à vérifier.

## Choisir une seule version

| Téléchargement | Comportement attendu |
| --- | --- |
| [TEST 0.3.0](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.3.0/test/fedhoria_kcd.zip) | Messages à l’écran et une projection volontairement exagérée vers le haut et le côté au début de la chute. |
| [Standard 0.3.0](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.3.0/standard/fedhoria_kcd.zip) | Même surveillance des PV et même contrôleur, sans projection de test ni messages automatiques. |

**Réserve TEST à une sauvegarde séparée.** Son fichier `mod.cfg` demande au jeu de désactiver les systèmes de réaction aux impacts. Ces réglages globaux peuvent aussi affecter les réactions du joueur, les animaux et les coups non mortels. La projection peut déplacer les corps. Pour revenir au comportement standard, ferme complètement le jeu et remplace le dossier entier.

## Installation ou mise à jour

1. Ferme KCD II et déplace toute installation précédente de Fedhoria hors du dossier `Mods`. Les deux liens ci-dessus donnent un fichier nommé `fedhoria_kcd.zip`. Choisis une seule version.
2. Dans tes téléchargements, utilise **Extraire tout** vers un dossier vide nommé `fedhoria_kcd`. Ouvre ce dossier pour vérifier qu’il contient directement `mod.manifest`, `mod.cfg` et `Data`.
3. Déplace ce dossier `fedhoria_kcd` dans le dossier `Mods` de KCD II, à côté de `Bin` et `Data`. Laisse le fichier `.pak` intact. Si `Mods/mod_order.txt` existe déjà, vérifie qu’il contient une ligne `fedhoria_kcd`.
4. Redémarre le jeu et charge une sauvegarde.

**Si tu as déjà le ZIP nommé `Fedhoria-KCD-0.3.0-TEST.zip`**, il contient déjà un dossier `fedhoria_kcd`. Si le journal dit `mods/Fedhoria-KCD-0.3.0-TEST/mod.manifest not found`, remonte le sous-dossier `fedhoria_kcd` directement dans `Mods` et sors le dossier d’emballage de `Mods`. Les fichiers du mod sont identiques dans les deux formats.

```text
KingdomComeDeliverance2/
└── Mods/
    └── fedhoria_kcd/
        ├── mod.manifest
        ├── mod.cfg
        └── Data/
            └── fedhoria_kcd.pak
```

Pour désinstaller, ferme le jeu, retire ce dossier et enlève son identifiant de la liste de chargement si tu l’avais ajouté. La [version 0.2.0](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/Fedhoria-KCD-0.2.0.zip) reste disponible pour comparaison.

## Vérification rapide avec TEST

1. Après le chargement, cherche **Fedhoria TEST 0.3.0** à l’écran. Le nombre de PNJ correspond au dernier relevé dans un rayon de 30 m. La commande `fed_status` permet de refaire le point près de PNJ vivants.
2. Observe une mort ordinaire d’un PNJ humain à pied déjà présent à proximité. Le message **0 PV** signale une baisse mesurée de PV positifs à zéro. **IsDead** indique que le jeu a signalé la mort directement. Les corps déjà morts lors du premier relevé sont ignorés.
3. Un seul mouvement de test est demandé environ 0,15 s après la détection. Le message suivant indique le profil physique renvoyé par le jeu et la vitesse verticale mesurée au relevé suivant. Aucun de ces messages ne garantit à lui seul que le moteur a interrompu l’animation.
4. Si le test échoue, cherche `[FedhoriaKCD]` dans `kcd.log` à la racine du jeu. Les lignes `Chute`, `Relais`, `TEST mouvement` et `TEST vitesse verticale` permettent de distinguer la détection des PV du mouvement réellement mesuré. Si le journal ne mentionne pas le script, cherche `[Mod]` et vérifie le chemin du manifeste ainsi que l’ordre de chargement.

## Comment fonctionne la bascule

La version 0.3.0 lit la santé du PNJ avec `soul:GetState("health")`, puis utilise `actor:GetHealth()` si nécessaire. Pour les PNJ repérés, elle demande un relevé toutes les 16 ms, dans les limites du moteur. Elle compare deux mesures de la même source. Un passage de PV positifs à zéro déclenche la bascule même si le jeu signale encore le PNJ comme inconscient. Une perte de connaissance avec des PV positifs ne suffit pas. Le script ne modifie ni les PV ni les dégâts.

Le script demande de couper le déplacement piloté par l’animation et d’arrêter toutes les couches du personnage, puis demande le profil `ragdoll`. Si le profil reste bloqué, il tente une autre méthode de l’acteur puis, en dernier recours, la bascule physique du modèle. Les demandes sont limitées dans le temps. Certaines scènes synchronisées, cinématiques ou modifications concurrentes peuvent encore imposer une pose.

Deux correctifs XML ciblent aussi 76 réactions de mort de PNJ humains à pied au chargement du jeu. Les tables et les réglages de `mod.cfg` restent chargés quand la partie Lua est suspendue. La version TEST consigne la valeur lue des réglages dans le journal lorsque le jeu les expose. Le moteur peut ignorer certaines options.

| Commande de console | Effet pour la session |
| --- | --- |
| `fed_status` | Affiche les compteurs de PNJ et de chutes et écrit les détails dans le journal. |
| `fed_power` | Passe de la force normale à 125 %, puis à 65 %, puis revient à 100 %. |
| `fed_toggle` | Suspend ou réactive la partie Lua. |

## Fidélité au contrôleur de 2021

Le script recalcule la pose pendant la chute à partir des positions et vitesses mesurées. KCD II continue de gérer le squelette physique et les collisions. Le script ne modifie ni les statistiques ni les dégâts.

| Mécanisme de Fedhoria | Traduction pour KCD II |
| --- | --- |
| Trébuchement | Seuil de 30 unités Source/s (0,762 m/s). En dessous, des ressorts relient le bassin au torse et les cuisses aux mollets pendant deux secondes au maximum. Au-dessus, les jambes alternent. |
| Soutien du torse | Freinage vertical proportionnel à la vitesse, facteur 0,99 et réduction sur une seconde ou 80 unités de déplacement horizontal. |
| Contrôle angulaire | Erreur d’orientation des segments, gain 15, soustraction de la vitesse angulaire et limite de 400°/s. Deux impulsions opposées produisent un couple. |
| Vide et contact | Rayon de 60 unités sous le torse (1,524 m). En chute libre, cadence entre 0,5 et 1,5 selon la vitesse verticale. Pause de 0,2 s au contact puis reprise graduelle. |
| Mains | Quand le moteur transmet un impact récent, les mains visent le point associé à l’os le plus proche. Dans l’eau, elles visent la tête après une demi-seconde si le jeu signale l’immersion. |
| Arrêt | Test de vitesse après une seconde. En chute libre, la correction s’atténue sur cinq secondes. Une limite de 12 secondes évite de suivre indéfiniment un corps en mouvement. |

### Limites du portage

- Les séquences `cower`, `run_all`, `idleonfire` et `Choked_Barnacle` dépendent du modèle Source `models/police.mdl`, absent de l’archive. Les poses sont reconstruites par calcul. La direction de référence suit le PNJ.
- Le contrôleur corrige l’orientation des segments dans le plan transversal. La torsion autour de leur propre axe, les inerties exactes et les soudures de Garry’s Mod ne sont pas reproduites. Les mains utilisent des ressorts limités.
- Les contacts sont estimés par des rayons. La boucle vise un pas de 33 ms quand un corps est actif. Les noms d’os, les identifiants de pièces physiques et les événements disponibles dépendent du moteur. Une animation imposée par le jeu peut prendre le dessus.
- Le portage vise les PNJ humains. Il n’inclut pas la caméra de mort du joueur, les fonctions spécifiques à d’autres extensions de Garry’s Mod ou les modèles de l’archive.

## Construire et tester

Depuis la racine du dépôt, avec Python 3 et Lua 5.1 disponibles, exécute les commandes suivantes.

```sh
python3 build.py
python3 tests/run.py lua5.1
```

Les deux éditions sont créées dans `dist/`, chacune au format pour extraction directe dans `Mods` et au format pour « Extraire tout » dans `dist/0.3.0/`. Les tests rouvrent les deux archives, vérifient le manifeste et exécutent le script extrait du PAK. Ils couvrent notamment l’asservissement du torse, les seuils physiques, les contacts, l’immersion, la détection des PNJ et les rechargements.

Les identifiants de `src/death_fragments.csv` correspondent aux tables [hit_reaction et actor_anim_action de référence](https://github.com/muyuanjin/kcd2-mod-docs/tree/9cb067543245ec5cf4e27b3d21e32485a35db518/Libs/Tables/action). Pour actualiser cet index après une mise à jour, utilise `python3 death_tables.py /chemin/vers/Libs/Tables/action` sur les deux XML extraits du jeu, puis vérifie la sélection avant de reconstruire le paquet. Le générateur conserve la catégorie de mort et les critères de sélection du jeu. Il remplace les paramètres de lecture des deux tables en gardant leurs identifiants communs.

## Crédits et références

La mécanique originale et les constantes proviennent de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
