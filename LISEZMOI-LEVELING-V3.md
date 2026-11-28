# Leveling v3 : level up, barre XP, 20 rebirths

## Installation
Extraire `leveling-v3.zip` **à la racine du dossier du jeu** (là où il y a
`default.project.json`) en acceptant de remplacer les fichiers. Rien à
changer dans `default.project.json` : le RemoteEvent `LevelUpFx` est créé
par le serveur au lancement. Puis `rojo serve` comme d'habitude.

## Ce qui change
**Level up plus fun** (à chaque niveau)
- flash doré à l'écran + petit zoom de caméra
- colonne de lumière, onde au sol et explosion d'étincelles autour du
  joueur (tout le serveur la voit), la fanfare existante joue toujours
- message stylé dans le chat : « ⭐ Ambroise est passé NIVEAU 12 ! 🚀 saut +50 % »
- **boost de saut +50 % pendant 5 s** (saut normal ET jump pads), avec une
  pastille « 🚀 SAUT +50 % • 3.2 s » en haut de l'écran. Un nouveau level
  up relance le chrono.

**Rebirths jusqu'à 20**
- chaque rebirth = **+25 % de pièces pour toujours** (additif : x2 à 4,
  x3,5 à 10, x6 à 20). Bouton Renaître caché une fois au rang 20.
- 20 rangs : Novice, Apprenti, Bronze, Argent, Or, Platine, Émeraude,
  Saphir, Rubis, Diamant, Améthyste, Obsidienne, Maître, Grand Maître,
  Champion, Héros, Légende, Mythique, Céleste, Divin (arc-en-ciel).
- **aura de renaissance** dans la couleur du rang (étincelles + anneau au
  sol + lueur), en plus de l'aura choisie ; plus le rang est haut, plus
  elle est dense.
- message dans le chat à chaque rebirth, flash dans la couleur du rang.

**Barre XP** en bas au centre : badge du niveau, barre qui se remplit avec
reflet, « +128 XP » qui monte à chaque gain, flash + « pop » au level up,
couleur du rang de renaissance, rang affiché au-dessus. L'ancienne petite
barre en haut à gauche est masquée (`SHOW_LEVEL_CARD` dans StatsHud.lua).

## Réglages (tout dans `src/ReplicatedStorage/Shared/Config.lua`)
- `Config.LevelUpFx` : BoostMultiplier (1.5), BoostDuration (5), messages chat…
- `Config.Rebirth` : MaxRebirths (20), CoinBonusPerRebirth (0.25)
- `Config.RebirthTiers` : noms, icônes et couleurs des 20 rangs

## Fichiers
Nouveaux : `Modules/LevelUpFx.lua`, `Modules/RebirthAura.lua`,
`HUD/Components/XPBar.lua`, `StarterPlayerScripts/LevelUpFx.client.lua`.
Modifiés : Config.lua, GameServer, PlayerData, CharacterScaler, StatsHud,
EconomyBar, HUDController, ECONOMY_DESIGN.md.

Syntaxe Luau vérifiée (parseur StyLua, 69 fichiers OK). Pas testé dans Studio.
