# Sonde FRAISE 1.0.0 pour Kingdom Come Deliverance II

[Télécharger la sonde](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/sonde-fraise/downloads/sonde/1.0.0/fedhoria_sonde.zip)

Ce diagnostic facultatif est indépendant de PRUNE. Il permet de comparer le mouvement de l’objet tenu à celui des mains et des attaches de ceinture. La sonde lit les données disponibles et écrit dans la console et le journal du jeu. Elle laisse les collisions, les dégâts et les commandes de PRUNE inchangés.

1. Jeu fermé, extrais le ZIP dans son propre dossier pour obtenir `Mods/fedhoria_sonde/mod.manifest` et `Mods/fedhoria_sonde/Data/fedhoria_sonde.pak`. Si tu utilises déjà `Mods/mod_order.txt`, ajoute une ligne `fedhoria_sonde`.
2. Charge une partie. Choisis un endroit dégagé et sors l’épée. Aucun PNJ ou corps à proximité n’est nécessaire.
3. Entre `fed_sonde` puis ferme la console. Pendant les dix secondes de **FRAISE**, bouge, range l’objet puis ressors-le. La commande peut être relancée.
4. Après le message de fin, récupère les lignes contenant `[FRAISE]` dans `kcd.log` avant de redémarrer le jeu. La sonde ne transmet rien. Pour la retirer, ferme le jeu, enlève son dossier et retire sa ligne éventuelle dans `mod_order.txt`.

| Message | Interprétation |
| --- | --- |
| `volume candidat` | Le jeu a renvoyé un volume positif pour une entité localisée et associée à un objet tenu. Son usage pour les dégâts ou les parades reste à établir. |
| `position seule` | Une position a été trouvée, sans volume positif sur les deux premières parties interrogées. |
| `objet non localise` | Le lien avec une entité positionnée n’a pas pu être établi. Les attaches et mains peuvent malgré tout figurer dans le journal. |

Les positions sont en mètres par rapport au bassin ou, à défaut, à l’origine du joueur, suivant les axes du monde. `dD` et `dG` indiquent la distance à chaque main. `?` indique une valeur absente. La lecture de `vol` ne donne ni la géométrie ni les règles de collision. Un repère de modèle inconnu peut renvoyer l’origine du modèle. La commande relève également les valeurs de `p_draw_helpers` et `wh_cs_DebugPhys` sans les modifier.

Pour construire et vérifier l’archive depuis la racine du dépôt, lance `python3 sonde/test_probe.py lua5.1`. Cette commande teste le Lua du PAK avec des appels simulés. Le ZIP est produit dans `dist/sonde/1.0.0/`.
