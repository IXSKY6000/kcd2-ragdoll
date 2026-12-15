# Fedhoria KCD · Ragdolls actifs pour Kingdom Come: Deliverance II

**Version 0.2.0 expérimentale pour PC.** Ce portage non officiel reprend le contrôleur physique de l’archive *Older Fedhoria* (Garry’s Mod, 2021). Les tests Lua utilisent un moteur simulé. Le chargement, le comportement des corps et les performances dans KCD II restent à vérifier.

## Passage immédiat au ragdoll

La version 0.2.0 vise à supprimer la petite animation qui précède la chute. Elle redirige 76 réactions de mort de PNJ humains à pied vers la variante native `ragdoll` de durée nulle, sans fondu ni déplacement animé. Deux correctifs XML sont chargés au démarrage. Le jeu peut encore imposer une cinématique, une exécution synchronisée ou une réaction ajoutée par un autre mod.

Quand le jeu signale un impact sur un PNJ déjà observé vivant, le script vérifie sa mort au prochain déclenchement du minuteur. Si une animation reste active, il demande l’arrêt de la couche de base et le passage au profil physique `ragdoll`. Il vérifie ensuite le profil et ne réessaie qu’une fois si nécessaire. Sans événement d’impact, la détection périodique reste active.

## Installer

1. Ferme le jeu et garde une sauvegarde de test. [Télécharge le ZIP du mod](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/Fedhoria-KCD-0.2.0.zip).
2. Si tu as déjà la version 0.1.0, remplace son dossier `fedhoria_kcd` par celui du nouveau ZIP. Pour une première installation, ouvre le dossier de KCD II qui contient `Bin` et `Data`. Crée `Mods` s’il manque. Extrais le ZIP **dans `Mods`**. Laisse le fichier `.pak` intact.
3. Si tu as déjà un fichier `Mods/mod_order.txt`, ajoute une ligne `fedhoria_kcd`. Sans ce fichier, le chargement est automatique.
4. Lance le jeu puis charge ta sauvegarde. Aucun modèle de Garry’s Mod, chargeur de DLL ou autre mod n’est requis.

```text
KingdomComeDeliverance2/
└── Mods/
    └── fedhoria_kcd/
        ├── mod.manifest
        └── Data/
            └── fedhoria_kcd.pak
```

Pour retrouver les animations précédentes avec le contrôleur, réinstalle la [version 0.1.0](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/Fedhoria-KCD-0.1.0.zip) à la place de la 0.2.0 et redémarre le jeu. Ne charge pas les deux versions ensemble.

Pour désinstaller, ferme le jeu, retire ce dossier et enlève son identifiant de la liste de chargement si tu l’avais ajouté.

## Vérifier en jeu

Dans le fichier `kcd.log` à la racine du jeu, cherche `[FedhoriaKCD]` puis `Surveillance active`. Si le premier message manque, cherche `[Mod]` et vérifie l’arborescence et l’ordre de chargement.

Le script observe les PNJ humains à pied dans un rayon de 30 m. Les tables XML s’appliquent à toutes les distances. Pour isoler la physique de Fedhoria, charge une sauvegarde avant une chute ordinaire, observe la chute, puis recommence avec `fed_toggle`. Les corrections Lua seront suspendues et les tables de ragdoll immédiat resteront chargées. Un corps déjà au sol au chargement est ignoré. Le personnage joueur et les animaux sont exclus.

| Commande de console | Effet pour la session |
| --- | --- |
| `fed_status` | Affiche l’activité et les compteurs dans le journal. |
| `fed_power` | Passe de la force normale à 125 %, puis à 65 %, puis revient à 100 %. |
| `fed_toggle` | Suspend ou réactive la partie Lua. Les deux tables restent en place. |

Dans `kcd.log`, `transition=natif` indique que le moteur signalait déjà le profil ragdoll. `transition=SetPhysicalizationProfile` ou `transition=RagDollize` signale une demande du script. `transition=XML seul` signifie que les fonctions de bascule Lua manquent. Ces messages ne permettent pas de mesurer la durée d’une animation à l’écran.

Une ligne `Chute` indique le nombre d’os reconnus, le mode de mouvement et la présence éventuelle d’un point d’impact. `os=0` après une chute indique que le script tente seulement une correction globale du torse. Le compteur `impulsions` indique le nombre de demandes envoyées au moteur. Le moteur peut les ignorer. Si un corps tremble, essaie 65 % ou suspends le mod. Pour signaler un problème, précise la version du jeu et copie les lignes `[FedhoriaKCD]` pertinentes.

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

Le ZIP final est créé dans `dist/`. Les tests rouvrent les deux archives, vérifient le manifeste et exécutent le script extrait du PAK. Ils couvrent notamment l’asservissement du torse, les seuils physiques, les contacts, l’immersion, la détection des PNJ et les rechargements.

Les identifiants de `src/death_fragments.csv` correspondent aux tables [hit_reaction et actor_anim_action de référence](https://github.com/muyuanjin/kcd2-mod-docs/tree/9cb067543245ec5cf4e27b3d21e32485a35db518/Libs/Tables/action). Pour actualiser cet index après une mise à jour, utilise `python3 death_tables.py /chemin/vers/Libs/Tables/action` sur les deux XML extraits du jeu, puis vérifie la sélection avant de reconstruire le paquet. Le générateur conserve la catégorie de mort et les critères de sélection du jeu. Il remplace les paramètres de lecture des deux tables en gardant leurs identifiants communs.

## Crédits et références

La mécanique originale et les constantes proviennent de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
