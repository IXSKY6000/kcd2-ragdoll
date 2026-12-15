# Fedhoria KCD · Ragdolls pour Kingdom Come: Deliverance II sur PC

**0.8.0 · CITRON** conserve le passage en ragdoll dès la détection de zéro PV. Le PNJ tombe librement. Au sol, le corps bascule d’un côté puis de l’autre pendant **1,1 seconde**. Les bras accompagnent le mouvement. Les pas, les cordes et le guidage des mains ont été retirés.

## Télécharger et installer

- [Télécharger CITRON 0.8.0 TEST](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.8.0/test/fedhoria_kcd.zip) pour conserver les réglages de CERISE TEST. Ces réglages demandent au jeu de désactiver les réactions aux impacts **globalement**. Cela peut aussi modifier les réactions du joueur, des animaux et des PNJ aux coups non mortels. Utilise une sauvegarde séparée.
- [Télécharger CITRON 0.8.0 Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.8.0/standard/fedhoria_kcd.zip) pour garder les réactions aux impacts du jeu. Certaines animations de mort peuvent alors prendre le dessus. Les deux éditions ont le même contrôleur physique et les mêmes diagnostics.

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

## Vérifier le mouvement en jeu

Au chargement, cherche **Fedhoria CITRON 0.8.0 TEST** ou **Fedhoria CITRON 0.8.0 Standard**. La commande `fed_status` rappelle le mot de version et le nombre de PNJ suivis.

Pour le premier essai, observe un PNJ humain à pied, sur terrain plat et déjà présent dans un rayon de 30 m. Les messages indiquent les étapes suivantes.

- **0 PV** ou **IsDead** indique que le mod a détecté la mort. Il demande l’arrêt de l’animation et le passage au profil physique. Le message suivant montre le profil observé et la vitesse verticale.
- **Sol | roulis 1.1 s** indique le début du mouvement. Le mod demande deux poussées latérales opposées avec une petite composante verticale, d’abord vers le haut, puis vers le bas. Il applique aussi des impulsions opposées sur le torse et le bassin pour faire tourner le corps. Les avant-bras restent libres.
- **Repos | amplitude … deg** donne l’écart entre les inclinaisons extrêmes mesurées pendant le mouvement. Une valeur proche de zéro signifie que le mod a observé peu de rotation. **inconnue** indique que les épaules ou les hanches étaient illisibles. Les impulsions cessent et le moteur physique reprend seul la suite.
- **Sol non detecte** indique que le délai de suivi de 12 secondes a expiré avant de repérer une position au sol compatible avec le roulis.

Dans `kcd.log`, cherche `[FedhoriaKCD]` et les lignes `Roulis #` et `Bilan #`. Elles donnent la méthode demandée, le nombre de poussées, les demandes de réveil et l’amplitude mesurée. `fed_os` affiche les articulations des bras reconnues sur le dernier PNJ.

## Réglages en jeu

Tape `fed_params` dans la console pour afficher les réglages. Par exemple, `fed_set sol 2` prolonge le mouvement à deux secondes et `fed_set bras 0` coupe les impulsions des bras. La durée est fixée au début de chaque roulis. Les changements restent actifs pendant la session.

| Paramètre | Défaut | Plage et effet |
| --- | --- | --- |
| `actif` | 1 | 0 suspend le contrôleur, 1 le réactive |
| `force` | 1 | 0.5 à 1.25 pour l’intensité générale |
| `reveil` | 1 | 1 réveille le corps environ toutes les 0,1 s au sol, 0 coupe les demandes |
| `roulis` | 1 | 0 à 1.5 pour le roulis, 0 permet de tester les bras seuls |
| `bras` | 1 | 0 à 1.5 pour les impulsions des bras |
| `sol` | 1.1 | 0.5 à 4 secondes. Les durées longues ajoutent des allers-retours |

Pour partager tes réglages, tape `fed_export` et copie la ligne `FED_CONFIG` dans la console ou dans `kcd.log`. `fed_reset` restaure les valeurs par défaut. `fed_power` change l’intensité et `fed_toggle` suspend ou réactive le contrôleur. La suspension laisse les réglages globaux de `mod.cfg` en place.

## Fonctionnement et limites

Le mod suit les PV entre les relevés de proximité et contrôle aussi l’état du PNJ juste après un impact. Deux tentatives de secours sont prévues si le moteur reprend la main. Le joueur, les cavaliers et les corps déjà morts lors du premier relevé sont exclus du contrôleur.

Le mod estime le contact par des rayons sous le torse, le bassin et la tête. Si le jeu ne fournit pas ces mesures, il utilise la posture et la vitesse verticale. Il attend que le corps soit suffisamment couché et ralenti pour lancer le roulis. Un rebond ne relance pas le compteur.

Le mod utilise `SetVelocityEx` pour la vitesse latérale et la rotation. En cas d’indisponibilité, il essaie `SetVelocity` puis s’appuie sur les impulsions physiques seules. Le moteur peut ignorer certaines demandes. Les obstacles, la pente et les articulations accessibles influencent le résultat. Le rendu dans le jeu reste à confirmer.

## Construire et tester

```sh
python3 build.py
python3 tests/run.py lua5.1
```

Les archives pour « Extraire tout » sont dans `dist/0.8.0/`. Les archives avec le dossier du mod inclus se trouvent directement dans `dist/`. Les tests rouvrent les ZIP et les PAK et exécutent leur Lua avec des fonctions du jeu simulées. Pour une nouvelle version, ajoute un mot inédit dans `RELEASE_WORDS` de `build.py`, mets à jour `mod.manifest` et les vérifications de version.

### Simulation physique facultative

Avec NumPy, MuJoCo 3.3.7 et Lupa 2.8 installés, lance `python3 tests/dynamics.py`. Le test exécute le Lua du PAK TEST sur un mannequin articulé avec gravité et frottements. Il vérifie le changement de côté, la durée, la hauteur du bassin et le mouvement des bras sur le dos, sur le ventre et après une chute depuis la position debout. Il teste aussi les méthodes de secours. Le mannequin simplifie les articulations et ignore les collisions entre ses propres membres. Les angles mesurés concernent cette simulation.

## Crédits et références

Le projet s’inspire de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
