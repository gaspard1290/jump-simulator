# Pack Auras (spirales de vent) — déblocage gratuit par niveau

Le "Pack Auras Roblox" ajoute 6 auras : des rubans multicolores qui
tournent en spirale autour du personnage (plus vite quand il court),
avec des paillettes. Elles sont **gratuites** : chacune se débloque en
atteignant un niveau, et reste acquise après une renaissance.

| Niveau | Aura | Clé |
|---|---|---|
| 4 | 🫧 Brume nacrée | pearl |
| 7 | 🍀 Zéphyr de jade | zephyr |
| 12 | 🌊 Valse des marées | tide |
| 16 | ☀️ Éruption solaire | solar |
| 19 | 🌠 Voile boréal | aurora |
| 27 | 🔮 Éclipse prismatique | eclipse |

## Installation (Rojo)

Extraire le zip à la racine du jeu en écrasant les fichiers, puis
`rojo serve`. Fichiers :

- `src/ReplicatedStorage/WindAuras/WindSpirals.lua` : l'effet (adapté du pack)
- `src/ReplicatedStorage/WindAuras/WindAuraCatalog.lua` : couleurs et forme des 6 auras
- `src/StarterPlayerScripts/WindAuras.client.lua` : dessine les auras de tous les joueurs
- `src/ReplicatedStorage/Shared/Config.lua` : 6 entrées "Pack Vent" dans `Config.Auras`
- `src/ServerScriptService/Modules/Auras.lua` : pose l'attribut `EquippedWindAura`
- `default.project.json` : ajoute `ReplicatedStorage.WindAuras`

Rien à faire dans le menu : l'onglet 🌟 Auras de la boutique liste déjà
`Config.Auras`, avec le cadenas "Niveau X", puis ÉQUIPER / retirer.
Une nouvelle aura de niveau s'équipe toute seule quand on la débloque.

## Réglages

- Niveau de déblocage : `RequiredLevel` de l'entrée dans `Config.Auras`.
- Couleurs, nombre de spirales, vitesse : `WindAuraCatalog.lua`.
- Effets allégés pour tout le monde : `workspace:SetAttribute("ReducedEffects", true)`.

## Ce qui change par rapport au pack d'origine

- Les bonus de vitesse et de saut et les prix du pack sont retirés :
  dans Jump Simulator les auras sont purement visuelles (équilibrage).
- Plus d'aura "eclipse" par défaut sur tout le monde : seul le joueur qui
  l'a équipée la porte.
- L'effet grandit avec le personnage jusqu'à x6 (le pack s'arrêtait à x1,65,
  trop petit pour un géant de niveau 30), et la distance d'affichage aussi.

## WindAuras.rbxmx

Version convertie du pack (mêmes scripts, déjà adaptés), à utiliser
**seulement sans Rojo** : clic droit sur ReplicatedStorage > Insert from
File. Avec Rojo, ne l'importe pas, sinon les auras s'affichent en double.
Il faut quand même les modifications de `Config.lua` et `Auras.lua`.
