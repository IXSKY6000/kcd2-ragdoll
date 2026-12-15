# Fedhoria KCD · Ragdolls actifs pour Kingdom Come: Deliverance II

**0.4.0 · TOMATE · PC** — Le PNJ passe en ragdoll dès que le mod détecte la perte de ses derniers PV. Des impulsions physiques font ensuite varier ses appuis et sa posture. La projection verticale de TEST 0.3.1 a été retirée. Cette version reste expérimentale et son rendu dans le jeu doit être confirmé.

## Télécharger et installer

- [Télécharger TOMATE 0.4.0 TEST](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.4.0/test/fedhoria_kcd.zip) pour conserver les réglages du test 0.3.1. Ces réglages demandent au jeu de désactiver les réactions aux impacts **globalement**. Cela peut aussi modifier les réactions du joueur, des animaux et des PNJ aux coups non mortels. Utilise une sauvegarde séparée.
- [Télécharger TOMATE 0.4.0 Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.4.0/standard/fedhoria_kcd.zip) pour garder les réactions aux impacts du jeu. Certaines animations de mort peuvent alors prendre le dessus. Les deux éditions ont le même contrôleur physique et les mêmes diagnostics.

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

## Vérifier la version et le mouvement

Après le chargement, cherche **Fedhoria TOMATE 0.4.0 TEST** ou **Fedhoria TOMATE 0.4.0 Standard** à l’écran. La commande `fed_status` rappelle le mot de version et le nombre de PNJ suivis. Chaque version reçoit un nouveau mot. Le suffixe identifie l’édition.

Pour le premier essai, observe un PNJ humain à pied, debout sur terrain plat et déjà présent dans un rayon de 30 m. Les messages indiquent **0 PV** ou **IsDead**, puis le profil physique et la vitesse verticale. Le journal `kcd.log` donne les détails sous `[FedhoriaKCD]`, avec le nombre d’os reconnus, les étapes et leur temps depuis la détection.

| Étape | Comportement visé |
| --- | --- |
| `titube` | L’appui alterne et les genoux fléchissent durant 1,28 à 1,55 s selon la vitesse initiale. Un premier pas horizontal est demandé une seule fois si le corps reste presque immobile. |
| `chute` | Le soutien s’efface et la gravité prend le relais. Une perte d’appui ou un contact précoce peut raccourcir la première phase. |
| `sol` | Après une courte pause, le torse pivote légèrement, puis revient en partie. Une main et un genou se replient par petites contractions de moins en moins fortes. |
| `repos` | Le mod cesse les impulsions 3 s après le premier contact du corps. Un rebond ne relance pas le compteur. Le corps reste soumis à la physique du jeu, notamment sur une pente. |

Les commandes `fed_power` et `fed_toggle` changent l’intensité des corrections et suspendent le contrôleur. Le soutien vertical reste indépendant du réglage de puissance. La suspension laisse les réglages globaux de `mod.cfg` en place.

## Fonctionnement et limites

Le mod suit les PV entre les relevés de proximité et contrôle aussi l’état du PNJ juste après un impact. Une transition de PV positifs à zéro peut déclencher le ragdoll avant le signal de mort du jeu. Le mod interrompt les animations et demande le profil physique. Deux tentatives de secours sont prévues si le moteur reprend la main. Le joueur, les cavaliers et les corps déjà morts lors du premier relevé sont exclus du contrôleur.

Les corrections utilisent les positions et les vitesses des os disponibles, avec des impulsions opposées pour faire pivoter le torse. Les contacts sont estimés par des rayons sous le torse, le bassin et la tête. Si ces mesures manquent, le contrôleur utilise la posture, la vitesse verticale et le temps écoulé. La visibilité des mouvements dépend des os accessibles et des impulsions acceptées par le moteur. Le suivi est limité à 12 s au total, y compris en chute libre.

## Construire et tester

```sh
python3 build.py
python3 tests/run.py lua5.1
```

Les archives pour « Extraire tout » sont dans `dist/0.4.0/`. Les archives avec le dossier du mod inclus se trouvent directement dans `dist/`. Les tests rouvrent les ZIP et les PAK et exécutent leur Lua avec des fonctions du jeu simulées. Ils incluent un modèle simplifié sous gravité et une vérification du roulis. Pour une nouvelle version, ajoute un mot inédit dans `RELEASE_WORDS` de `build.py`, mets à jour `mod.manifest` et les vérifications de version.

## Crédits et références

La mécanique originale et les constantes proviennent de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
