# Système de cosmétiques (Jump Simulator)

Copie le dossier `src/` et `README.md` par-dessus ceux du repo (dossier
`jump-simulator/`). Ces fichiers partent de la version qui contient déjà
les auras, les sons et les parcours de géants (`features-update.zip`).

## Fichiers

| Fichier | État |
|---|---|
| `src/ServerScriptService/Modules/Cosmetics.lua` | nouveau |
| `src/StarterPlayerScripts/CosmeticsClient.client.lua` | nouveau |
| `src/ReplicatedStorage/Shared/Config.lua` | modifié (`Config.Trails`, `Config.Hats`, `Config.JumpBursts`) |
| `src/ServerScriptService/Modules/Shop.lua` | modifié (délègue à Cosmetics) |
| `src/ServerScriptService/Modules/PlayerData.lua` | modifié (4 champs de sauvegarde) |
| `src/ServerScriptService/GameServer.server.lua` | modifié (appelle `Cosmetics.Apply`) |
| `src/StarterGui/HUD/Components/ShopMenu.lua` | modifié (3 onglets, onglets sur 2 lignes) |

Aucun nouveau RemoteEvent : `default.project.json` ne change pas.

## Contenu

- **✨ Trails** (8) : Rose 3K, Arc-en-ciel 5K, Étoiles 20K, Feu 40K, Glace 150K,
  Foudre 250K, Doré 400K, Cosmique 500K. Visibles seulement en l'air
  (`Config.TrailSettings.OnlyWhileJumping`, mettre `false` pour les voir tout le temps).
- **🎩 Chapeaux** (5) : Étoile 25K, Haut de forme 60K, Casque de Chevalier 120K,
  Auréole 200K, Couronne 350K. Construits en parts simples, soudés à la tête.
- **💥 Effets de saut** (4) : Normal (gratuit), Nuage 10K, Explosion d'étoiles 50K,
  Flamme 100K.

Les anciennes sauvegardes gardent leurs traînées (les Id `TrailRainbow`,
`TrailFire`, `TrailIce`, `TrailGalaxy` n'ont pas changé).

## À tester dans Studio

Le code n'a pas pu être exécuté hors de Studio. À vérifier en priorité :
1. la boutique s'ouvre et affiche 7 onglets sur 2 lignes ;
2. l'aspect et la position des 5 chapeaux (R6 et R15), surtout l'étoile ;
3. la traînée s'allume au saut et s'éteint à l'atterrissage ;
4. avec 2 joueurs (Test → 2 Players) : chacun voit les cosmétiques de l'autre.
