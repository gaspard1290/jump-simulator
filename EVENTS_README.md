# Évènements dynamiques — Jump Simulator

À copier dans le dossier `jump-simulator/` du projet (les chemins sont déjà les bons).
Aucun fichier existant n'est modifié et `default.project.json` ne change pas :
la remote `GameEvent` est créée par le serveur au lancement.

## Fichiers

| Fichier | Rôle |
|---|---|
| `src/ServerScriptService/Events/EventUtil.lua` | Module commun : annonces, chronos, récompenses, pièces physiques |
| `src/ServerScriptService/Events/BossEvent.server.lua` | Roi des Nuages, toutes les 5 min |
| `src/ServerScriptService/Events/CoinRain.server.lua` | Pluie de pièces, toutes les 3 min pendant 30 s |
| `src/ServerScriptService/Events/JumpTournament.server.lua` | Tournoi de saut, une fois par serveur |
| `src/StarterPlayerScripts/EventsUI.client.lua` | Bandeau, chat, chronos, tableau du tournoi |

## Calendrier d'un serveur

- 1:00 tournoi de saut annoncé, départ 5 s plus tard, 30 s de jeu
- 3:00, 6:00, 9:00… pluie de pièces (30 s)
- 5:00, 10:00, 15:00… Roi des Nuages (150 s pour le battre)

## Règles

**Boss** : il apparaît à côté de la zone Nuages (au nord de la plateforme), avec
4 pads dorés utilisables dès le niveau 1. On le frappe en retombant sur sa
couronne, qui fait rebondir. Dégâts : 10 de base, +5 % par stud de chute, x3 max.
PV : 600 + 400 par joueur. À sa mort : prime de 60 s de revenu pour chaque
attaquant (x2 pour le meilleur), puis 15 s de pluie de pièces pour tout le monde.

**Pluie de pièces** : pièces physiques ramassées au toucher, sur toute la map et
autour de chaque joueur. Une pièce vaut 2 s du revenu normal du joueur.

**Tournoi** : le plus grand saut des 30 s gagne. 1er x5, 2e x3, 3e x2 sur les
pièces gagnées pendant le tournoi (minimum garanti : multiplicateur × la valeur
du meilleur saut).

Toutes les récompenses d'évènement sont des pièces bonus : dépensables en
boutique, sans XP (comme les défis du jour).

## Réglages

Chaque script a une table `SETTINGS` en haut du fichier (intervalles, PV, dégâts,
position du boss, valeur des pièces). Les réglages des pièces physiques sont dans
`EventUtil.Coins`.

Astuce pour tester vite dans Studio : mettre `Interval = 20` dans BossEvent et
CoinRain, et `StartDelay = 10` dans JumpTournament.

## À vérifier dans Studio

La syntaxe Luau des 5 fichiers a été validée, mais rien n'a été joué dans
Roblox Studio. Points à regarder au premier test :

- la position du boss (`SETTINGS.Offset`) si un arbre traverse son arène
- la vitesse de chute des pièces (`EventUtil.Coins.FallGravity`)
- le message dans le chat (il utilise le nouveau chat TextChatService)
