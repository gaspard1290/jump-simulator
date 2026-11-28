# ✨ Royaume Céleste — Monde 2 (dans les nuages)

Un deuxième monde complet qui flotte à **1 600 studs** au-dessus du hub,
hors de portée des sauts du monde 1. Tout est construit en Luau au
lancement du serveur (Parts, SpecialMesh, Terrain procédural) : **aucun
FBX ni asset à importer**.

## Comment y aller

- Dans le hub, **portail violet sur la diagonale sud-est** (à côté des
  portails des îles célestes). Niveau **10** requis (vérifié par le serveur).
- Retour : portail blanc « 🏠 Retour au hub » sur la place du Royaume.

## Ce qu'il y a dedans

| Élément | Détail |
|---|---|
| Mer de nuages | Sol solide de 460 studs de large, ~230 boules de nuage, bordure de nuages géants, murs invisibles, nuages qui dérivent, poussière d'étoiles |
| Place centrale | Marbre lavande, colonnes à orbes, grand cristal flottant qui tourne avec des cristaux en orbite, arc-en-ciel néon |
| **Pièces x2** | Sauts, pièces, éclats et Vortex rapportent **x2** tant que tu es dans le monde (badge en haut de l'écran) |
| Classement local | Panneau sur la place : pièces gagnées dans le Royaume pendant la session, joueurs du serveur (☁️ = encore dans le monde) |
| 4 îles flottantes | Brume (niv. 10, pads ≈230 studs), Améthyste (niv. 15, ≈370), Jardin d'Aurore (niv. 20, ≈540), Trône du Zénith (niv. 25, ≈800). Dessous rocheux en **Terrain procédural**, cristaux, mât gradué, 3 jump pads chacune, portail retour |
| Escalier de nuages | 26 marches en spirale jusqu'au **Sanctuaire des Étoiles** (éclats x8) |
| Jump pads de la mer | 4 pads (≈147 studs) + 10 nuages rebondissants |
| Éclats d'étoile | ~55 à ramasser (pièces bonus, sans XP), réapparaissent après 15 s ; pâles si ton niveau est trop bas |
| Ambiance | Teinte violette + bloom dans la caméra (ne touche pas au cycle jour/nuit) |
| Filet de sécurité | Si tu passes sous les nuages, tu es ramené sur la place |

## Fichiers

Nouveaux :

- `src/ReplicatedStorage/Shared/SkyWorldConfig.lua` — **tous les réglages** (hauteur, niveau requis, x2, îles, pads, éclats, classement)
- `src/ServerScriptService/Modules/Map/SkyWorld.lua` — construction du monde
- `src/ServerScriptService/SkyWorld.server.lua` — présence (x2), éclats, classement local, filet de sécurité
- `src/StarterPlayerScripts/SkyWorld.client.lua` — ambiance, badge x2, animations

Modifiés (petits changements) :

- `src/ServerScriptService/Modules/PlayerData.lua` — `GetCoinMultiplier` multiplie par l'attribut joueur `WorldCoinMultiplier` (posé par le serveur) ; le HUD affiche ce multiplicateur
- `src/ServerScriptService/Modules/SkyPortals.lua` — fonction publique `SkyPortals.Teleport`, chargement de la zone d'arrivée si `StreamingEnabled`, attribut `Notice` pour le message d'arrivée

Rien à changer dans `default.project.json`, `GameServer` ou `MapBuilder` : le
monde se construit tout seul dès que la map est prête (`Map.Built`).

## Si un autre changement a aussi modifié PlayerData.lua

La seule ligne indispensable, dans `PlayerData.GetCoinMultiplier`, juste avant le `return` :

```lua
local worldMultiplier = player:GetAttribute("WorldCoinMultiplier")
if typeof(worldMultiplier) ~= "number" or worldMultiplier <= 0 then
	worldMultiplier = 1
end
-- puis multiplier le résultat par worldMultiplier
```

## Vérifié / pas vérifié

- Syntaxe Luau des 6 fichiers vérifiée (parseur StyLua en mode Luau).
- **Pas testé dans Roblox Studio** : à lancer en Play pour valider les positions et le rendu.
