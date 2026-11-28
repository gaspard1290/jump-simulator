# Assets fantasy (Blender → Roblox)

Tout ce dossier a été généré avec Blender 5.3 (scripts Python). Tu n'as pas
besoin de Blender pour jouer : les `.fbx` sont déjà exportés et le jeu sait
déjà tout afficher. Blender ne sert que si tu veux modifier une forme ou une
animation.

| Asset | Fichier à importer | Détail |
|---|---|---|
| 🔥 Flammes infernales | `export/fantasy/AuraInferno.fbx` | 3 couches, 8 012 triangles, butin du dragon |
| 🧊 Givre éternel | `export/fantasy/AuraGlacier.fbx` | 3 couches, 3 760 triangles, boutique 250 000 |
| 🌩️ Tempête de foudre | `export/fantasy/AuraTempest.fbx` | 3 couches, 2 156 triangles, boutique 600 000 |
| 🕳️ Ombres de l'abîme | `export/fantasy/AuraAbyss.fbx` | 3 couches, 7 202 triangles, butin du démon |
| 🔮 Cercle arcanique | `export/fantasy/AuraArcane.fbx` | 3 couches, 5 950 triangles, butin du golem |
| 🪽 Ailes de séraphin | `export/fantasy/AuraSeraph.fbx` | 2 ailes qui battent + halo, boutique 1 500 000 |
| 🐉 Ignarok, dragon de braise | `export/fantasy/Dragon.fbx` | 30 os, 34 pièces, 7 animations |
| 😈 Malgrath, seigneur démon | `export/fantasy/Demon.fbx` | 28 os, 31 pièces, 7 animations |
| 🗿 Runark, golem des arcanes | `export/fantasy/Golem.fbx` | 16 os, 29 pièces, 7 animations |
| 🕺 Animations du personnage | rien à importer | Idle, Jump, Flip, Land, SuperLand, LevelUp |

Aperçus : dossier `blender/previews/`. Fichiers Blender : `blender/blend/`.

## 1. Tester tout de suite (sans rien importer)

Lance `rojo serve` comme d'habitude. Tout marche déjà :

- **Boss** : toutes les 5 minutes, dans l'ordre Roi des Nuages, Dragon, Démon,
  Golem. Tant que les `.fbx` ne sont pas importés, le boss est construit en
  Parts (boules, cylindres, blocs) à partir de formes de secours générées par
  Blender, avec les mêmes animations.
- **Auras** : même principe, chaque couche a sa forme de secours.
- **Animations du personnage** : rien à faire, elles sont jouées par
  `CharacterAnimator.client.lua`.

Pour voir un boss sans attendre, mets `Interval = 30` dans `SETTINGS` en haut
de `src/ServerScriptService/Events/BossEvent.server.lua` (remets 300 ensuite).

## 2. Importer les vrais modèles dans Roblox Studio

### Les boss

1. Dans l'Explorer, crée un **Folder** nommé `BossMeshes` directement dans
   **ReplicatedStorage**.
2. **Accueil → Importer 3D**, choisis `blender/export/fantasy/Dragon.fbx`.
   Dans la fenêtre d'import, laisse les réglages par défaut et clique
   **Importer**. Studio crée un Model nommé `Dragon` qui contient une
   MeshPart par pièce (`Dragon_Body`, `Dragon_Head`...).
3. Glisse ce Model dans `ReplicatedStorage.BossMeshes`. Son nom doit rester
   `Dragon`, et il ne faut pas renommer les MeshParts.
4. Pareil pour `Demon.fbx` et `Golem.fbx`.

Tu peux poser le modèle n'importe où et à n'importe quelle taille : le jeu
retrouve tout seul l'échelle et l'orientation en comparant la position des
pièces avec celle prévue par Blender.

Les couleurs sont peintes sur les sommets. Si un boss apparaît tout blanc,
mets `VertexColors = false` dans `Shared/Fantasy/FantasyBosses.lua` : chaque
pièce prendra alors sa couleur unie.

N'importe pas les fichiers `*_Animated.fbx` dans le jeu : ils contiennent le
squelette et les animations pour d'autres logiciels. Le jeu n'en a pas besoin.

### Les auras

1. Crée le Folder `AuraMeshes` dans **ReplicatedStorage** s'il n'existe pas.
2. Importe `AuraInferno.fbx` de la même façon, puis glisse le Model `AuraInferno`
   dans `ReplicatedStorage.AuraMeshes`. Les couches (`AuraInferno_Flames`,
   `AuraInferno_Core`, `AuraInferno_Embers`) sont retrouvées par leur nom.
3. Pareil pour les 5 autres.

Si une couche arrive tournée dans le mauvais sens, corrige avec `Tilt` dans
`Config.Auras` (par exemple `Tilt = Vector3.new(90, 0, 0)`).

## 3. Régler en jeu

| Quoi | Où |
|---|---|
| Vie, dégâts, taille, attaques, position, butin des boss | `src/ReplicatedStorage/Shared/Fantasy/FantasyBosses.lua` |
| Ordre et fréquence des boss | `ROTATION` et `SETTINGS.Interval` dans `Events/BossEvent.server.lua` |
| Couleur, vitesse, prix des auras | `Config.Auras`, bloc « AURAS FANTASY » de `Shared/Config.lua` |
| Activer / couper une animation du perso, seuils | `ENABLED` et `SETTINGS` dans `StarterPlayerScripts/CharacterAnimator.client.lua` |

Si un boss tombe sur un arbre ou un décor, change son `Offset` dans
`FantasyBosses.lua` (position par rapport au centre de sa zone).

Fichiers à ne pas modifier à la main, parce que Blender les réécrit :
`AuraShapes.lua`, `CharacterAnims.lua`, `Bosses/*Rig.lua`, `Bosses/*Anims.lua`.

## 4. Modifier un asset dans Blender

Installe Blender 4.2 ou plus récent (blender.org), puis :

```
blender --background --python blender/fantasy/build_all.py
```

Ça régénère les `.fbx`, les `.blend`, les aperçus et les modules Luau. Ajoute
`-- --no-render` à la fin pour sauter les aperçus (bien plus rapide). Tu peux
aussi lancer un seul script : `auras_fantasy.py`, `boss_dragon.py`,
`boss_demon.py`, `boss_golem.py`, `character_anims.py`.

Depuis l'interface de Blender : onglet **Scripting → Ouvrir** le script →
**Run Script** (le bouton ▶).

| Script | Ce qu'on y règle |
|---|---|
| `auras_fantasy.py` | une fonction `build_...` par aura : nombre de flammes, rayons, hauteurs |
| `boss_dragon.py` / `boss_demon.py` / `boss_golem.py` | palette en haut, forme dans `build()`, animations dans `animations()` |
| `character_anims.py` | les poses du personnage, en degrés par articulation |
| `fx_common.py`, `creature.py` | outils partagés : formes, écailles, ailes, export |

Une animation est une fonction `pose(t)` qui donne la rotation de chaque os
en degrés à l'instant `t`. Les axes sont ceux du monde : X = pencher en avant
ou en arrière, Y = rouler, Z = tourner à gauche ou à droite. `keys(t, [...])`
interpole entre des poses clés. Exemple, pour que le dragon ouvre plus la
gueule quand il crache : dans `attack2`, change le `-40` de la ligne `"Jaw"`.

Pour voir une animation : ouvre `blender/blend/Dragon.blend`, sélectionne
`Dragon_Rig`, puis dans l'éditeur **Dope Sheet → Action Editor** choisis
`Dragon_Attack1` et appuie sur Espace.

## 5. Faire un asset à la main dans Blender

Les réglages d'export sont toujours les mêmes : **Fichier → Exporter → FBX**,
`Selected Objects` coché, **Scale 0.01**, **Apply Scalings : FBX All**,
**Forward : -Z**, **Up : Y**, **Apply Transform** coché, `Bake Animation`
décoché. On modélise en studs : 1 unité Blender = 1 stud.

### Une couche d'aura

1. Nouveau fichier, supprime le cube. Le centre de la scène est le centre du
   corps du personnage : ses pieds sont à Z = -3, sa tête à Z = +2,5.
2. Modélise la forme (Maj+A → Mesh). Reste sous 10 000 triangles par couche.
3. Nomme l'objet, par exemple `AuraMonAura_Anneau`, puis Ctrl+A →
   **All Transforms**.
4. Exporte en `.fbx`, importe dans Studio, range dans `AuraMeshes`.
5. Ajoute l'aura dans `Config.Auras` avec un champ `Mesh` (une seule forme :
   regarde `AuraHalo` comme modèle, il faut donner `Size` et `Offset`).

### Une pièce de boss

1. Ouvre `blender/blend/Golem.blend` (le plus simple des trois).
2. Chaque objet est une pièce rigide liée à un seul os par un groupe de
   sommets du nom de l'os. Pour ajouter une pièce : modélise-la, donne-lui un
   groupe de sommets au nom de l'os, poids 1 sur tous les sommets, et un
   modificateur Armature qui pointe vers `Golem_Rig`.
3. Peins les couleurs en mode **Vertex Paint** dans l'attribut `Col`.
4. Les pièces lumineuses sont des objets séparés (matériau Neon dans Roblox).

Attention : si tu ajoutes une pièce à la main, elle n'est pas dans
`GolemRig.lua`, donc le jeu ne la connaît pas. Le plus sûr est de l'ajouter
dans le script (`boss_golem.py`) et de relancer l'export.

### Une animation

Dans le `.blend`, passe en **Pose Mode**, tourne les os (R), pose des clés
(I), comme d'habitude. Pour l'envoyer dans le jeu, il faut ensuite la recopier
en fonction `pose(t)` dans le script, parce que le jeu lit les modules Luau
générés et pas le `.fbx`.

## 6. Comment ça marche

- Blender écrit, pour chaque créature, les os (pivot et parent), les pièces,
  et pour chaque animation la rotation de chaque os 10 fois par seconde.
- `Shared/Fantasy/RigPlayer.lua` rejoue ça dans Roblox en déplaçant des pièces
  ancrées. Aucune animation n'est publiée : pas d'AnimationId, pas d'éditeur
  d'animation, et ça marche aussi dans un jeu de groupe.
- Le serveur ne gère que le combat (vie, attaques, récompenses). Le modèle et
  l'animation sont faits par chaque client.
- Pour le personnage, `CharacterAnimator.client.lua` écrit `Motor6D.Transform`
  juste après l'Animator de Roblox.

Le calcul des poses a été comparé à celui de Blender sur le démon (écart
maximal de 0,000005 stud). La syntaxe de tous les scripts Luau a été vérifiée.
En revanche rien n'a encore été lancé dans Roblox Studio : c'est le premier
test à faire.
