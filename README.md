# Fedhoria KCD · Ragdolls actifs pour Kingdom Come: Deliverance II

**0.7.0 · CERISE · PC** — Le PNJ passe en ragdoll dès la détection de la perte de ses derniers PV. Les appuis et les bras entrent progressivement en mouvement. Une corde virtuelle relie chaque avant-bras à la zone touchée ou au ventre. Les deux extrémités suivent le corps, y compris pendant le roulis. Le rendu dans le jeu reste à confirmer.

## Télécharger et installer

- [Télécharger CERISE 0.7.0 TEST](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.7.0/test/fedhoria_kcd.zip) pour conserver les réglages d’ANANAS TEST. Ces réglages demandent au jeu de désactiver les réactions aux impacts **globalement**. Cela peut aussi modifier les réactions du joueur, des animaux et des PNJ aux coups non mortels. Utilise une sauvegarde séparée.
- [Télécharger CERISE 0.7.0 Standard](https://raw.githubusercontent.com/IXSKY6000/kcd2-ragdoll/main/downloads/0.7.0/standard/fedhoria_kcd.zip) pour garder les réactions aux impacts du jeu. Certaines animations de mort peuvent alors prendre le dessus. Les deux éditions ont le même contrôleur physique et les mêmes diagnostics.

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

## Réglages en jeu

Dans la console de KCD II, tape `fed_params` pour voir les valeurs, les limites et les commandes. Modifie un réglage avec `fed_set prise 1.3` par exemple. Les réglages restent actifs pendant la session. Teste les changements sur le prochain PNJ.

| Paramètre | Défaut | Plage et effet |
| --- | --- | --- |
| `actif` | 1 | 0 suspend le contrôleur, 1 le réactive |
| `force` | 1 | 0.5 à 1.25 pour toutes les impulsions |
| `mains` | 2 | 0, 1 ou 2 mains au sol, selon les articulations disponibles |
| `guide` | 1 | 1 active la corde, 0 garde seulement la flexion des bras |
| `prise` | 1 | 0.2 à 1.6 pour la force des bras |
| `ventre` | 0 | 0 vise l’impact ou le ventre par défaut, 1 force le ventre |
| `reveil` | 1 | 1 demande un réveil environ toutes les 0,1 s au sol, 0 le coupe |
| `roulis` | 1 | 0 à 1.5, 0 permet de tester les mains seules |
| `sol` | 3.2 | 1 à 4 secondes au sol |
| `appuis` | 1 | 0 à 1.3 pour la durée relative des pas, 0 les désactive |

Tape `fed_export` et copie la dernière ligne contenant `FED_CONFIG` dans la console ou dans `kcd.log`. Elle contient tous les réglages de la session et la version. `fed_reset` restaure les valeurs par défaut. Le profil TEST ou Standard dépend du ZIP installé.

## Tester les mains

Après la mise à jour, observe un nouveau PNJ pour tester CERISE. Sur terrain plat, tape `fed_set ventre 1` puis `fed_set roulis 0` pour isoler les bras. Le message **Mains | cordes 2** indique que le mod a pu calculer les deux liaisons. Une seule peut suffire si un bras est touché. Si la position du torse ne peut pas être établie, le mod suspend la traction pour éviter une cible en l’air.

La corde est invisible. Elle agit comme un élastique qui se détend près du corps. Le mod applique deux impulsions opposées sur la même ligne entre l’avant-bras et la cible. Il ne crée aucune attache au décor. Quand le corps touche le sol, le second bras intervient avec un léger décalage. À la fin du mouvement, les bras restent soumis à la gravité et aux contacts du jeu.

Le pourcentage **Main au sol** indique la part des mesures où le poignet principal se trouve à 12 cm ou moins du point visé. Ce seuil mesure une proximité et ne garantit pas un contact de la paume avec les vêtements. Compare avec `fed_set guide 0` sur une autre chute. `fed_reset` réactive les réglages par défaut.

## Vérifier la version et le mouvement

Après le chargement, cherche **Fedhoria CERISE 0.7.0 TEST** ou **Fedhoria CERISE 0.7.0 Standard** à l’écran. La commande `fed_status` rappelle le mot de version et le nombre de PNJ suivis. Chaque version reçoit un nouveau mot. Le suffixe identifie l’édition.

Pour le premier essai, observe un PNJ humain à pied, debout sur terrain plat et déjà présent dans un rayon de 30 m. Les messages indiquent **0 PV** ou **IsDead**, puis le profil physique et la vitesse verticale. Le journal `kcd.log` donne les détails sous `[FedhoriaKCD]`, avec le nombre d’os reconnus, les étapes et leur temps depuis la détection.

| Étape | Comportement visé |
| --- | --- |
| `titube` | Le mod projette le centre de masse selon la vitesse du PNJ et sonde le terrain sous chaque pied et à l’emplacement visé. Il calcule la flexion du genou pour déplacer un pied tandis que l’autre prend appui. Cette tentative dure au maximum 1,18 à 1,47 s selon la vitesse de départ. |
| `chute` | Dès que le PNJ s’affaisse, les jambes cessent de chercher un appui. La main continue de viser le point touché pendant la chute. |
| `sol` | Une fois le corps couché, le torse et le bassin pivotent en sens alterné avec un repli du genou. Le mod mesure l’inclinaison des épaules ou des hanches pour corriger le mouvement. Une relance angulaire limitée est possible si le corps reste bloqué. |
| `repos` | Les corrections diminuent puis cessent 3,2 s après le premier contact du corps. Un rebond ne relance pas le compteur. Le corps reste soumis à la physique du jeu. |

Le message **Sol** affiche le nombre de pas visés et la cible de la main. Le compteur indique des tentatives. Si le jeu ne donne aucun appui praticable ou que les os des jambes manquent, il peut afficher zéro.

- **main impact** indique que le mod a pu rattacher le point reçu à un segment du corps. La cible tourne avec le segment. Si un bras est touché, le mod privilégie la main opposée.
- **main os** indique que seule la position d’un os permet d’estimer la zone touchée.
- **main ventre** indique la cible par défaut ou le choix de viser le ventre. Le mod utilise aussi le ventre si le point d’impact dépasse la portée du bras.
- **main repere doigt** indique que le mod se sert de la base d’un doigt pour situer la main.
- **main relais avant-bras** indique que le mod replie l’avant-bras faute de position du poignet. Ces deux solutions de secours ne comptent pas comme un contact mesuré.
- **main indisponible** indique que le jeu n’a fourni ni position de main utilisable ni position d’avant-bras à cet instant.

Tape `fed_os` après la chute pour afficher les os de bras reconnus et un échantillon des noms du squelette. La ligne `Bras #` apparaît aussi dans `kcd.log`. Si le jeu fournit des positions sans identifiant physique, le mod garde les impulsions localisées et ne fixe aucune contrainte sur une articulation inconnue.

La ligne `Sol #` du journal donne le nombre de demandes de réveil et la plus petite distance entre la main principale et sa cible au sol. Le jeu peut ignorer ces demandes. La ligne `Bilan` dans `kcd.log` donne l’amplitude mesurée du roulis en degrés et la plus petite distance entre la main et sa cible. Une zone hors de portée, une armure ou un obstacle peuvent empêcher la main de l’atteindre. Les commandes `fed_power` et `fed_toggle` changent l’intensité des corrections et suspendent le contrôleur. La suspension laisse les réglages globaux de `mod.cfg` en place.

## Fonctionnement et limites

Le mod suit les PV entre les relevés de proximité et contrôle aussi l’état du PNJ juste après un impact. Une transition de PV positifs à zéro peut déclencher le ragdoll avant le signal de mort du jeu. Le mod interrompt les animations et demande le profil physique. Deux tentatives de secours sont prévues si le moteur reprend la main. Le joueur, les cavaliers et les corps déjà morts lors du premier relevé sont exclus du contrôleur.

Les corrections utilisent les positions et les vitesses des os disponibles, avec des impulsions opposées pour faire pivoter le torse. Les contacts sont estimés par des rayons sous le torse, le bassin et la tête. Si ces mesures manquent, le contrôleur utilise la posture, la vitesse verticale et le temps écoulé. La visibilité des mouvements dépend des os accessibles et des impulsions acceptées par le moteur. Le suivi est limité à 12 s au total, y compris en chute libre.

## Construire et tester

```sh
python3 build.py
python3 tests/run.py lua5.1
```

Les archives pour « Extraire tout » sont dans `dist/0.7.0/`. Les archives avec le dossier du mod inclus se trouvent directement dans `dist/`. Les tests rouvrent les ZIP et les PAK et exécutent leur Lua avec des fonctions du jeu simulées. Pour une nouvelle version, ajoute un mot inédit dans `RELEASE_WORDS` de `build.py`, mets à jour `mod.manifest` et les vérifications de version.

### Simulation physique facultative

Avec NumPy, MuJoCo 3.3.7 et Lupa 2.8 installés, lance `python3 tests/dynamics.py`. Ce test exécute le Lua du PAK TEST sur un mannequin articulé avec gravité, sol plat et frottements. Il vérifie les appuis, la chute, le roulis et la distance de la main pour deux côtés et trois vitesses initiales. Il mesure aussi les variations de vitesse angulaire au cours de la première seconde et vérifie que le mod ne fixe aucun point au décor. Deux essais sur le dos, bras écartés, comparent les distances des poignets au ventre avec et sans cordes. Le mannequin simplifie les articulations et ignore les collisions entre ses propres membres. Les résultats ne prédisent pas les angles exacts dans KCD II. Ces outils servent uniquement aux tests.

## Crédits et références

Le projet s’inspire de *Fedhoria* pour Garry’s Mod, version de 2021 fournie pour ce portage. Le dépôt contient une adaptation Lua pour CryEngine. Les modèles et fichiers Source ne sont pas redistribués.

- [Documentation de modding de Warhorse](https://warhorse.youtrack.cloud/articles/KM)
- [Références Lua de KCD II et scripts d’exemple](https://github.com/muyuanjin/kcd2-mod-docs)
- [Référence CryEngine pour les appels de physique](https://github.com/ValtoGameEngines/CryEngine)
