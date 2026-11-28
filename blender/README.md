# Auras 3D (Blender → Roblox)

> Les auras fantasy, les boss et les animations sont dans [`fantasy/`](fantasy/README.md).

Ces scripts Python génèrent les formes 3D des 4 auras de fin de partie.
Elles s'ajoutent aux particules de l'aura et tournent autour du perso.

| Script | Aura | Niveau | Fichier | Triangles |
|---|---|---:|---|---:|
| `aura_halo.py` | 😇 Halo céleste (anneau + 16 rayons au-dessus de la tête) | 22 | `AuraHalo.fbx` | 2 176 |
| `aura_torus.py` | 💫 Tore d'énergie (anneau ondulé à la taille) | 25 | `AuraTorus.fbx` | 3 840 |
| `aura_spiral.py` | 🌪️ Spirale (double hélice qui se resserre) | 28 | `AuraSpiral.fbx` | 5 152 |
| `aura_cosmic_ring.py` | 🪐 Anneau cosmique (anneau de planète + étoiles) | 30 | `AuraCosmicRing.fbx` | 3 608 |

Les 4 `.fbx` sont **déjà exportés** dans `blender/export/`. Tu n'as besoin
de Blender que pour modifier une forme.

## 1. (Re)générer les .fbx

En ligne de commande (Blender 3.6 ou plus récent) :

```
blender --background --python blender/export_all.py
```

Ou dans Blender : onglet **Scripting** → **Ouvrir** `aura_halo.py` (par
exemple) → **Run Script**. Les réglages (rayon, épaisseur, nombre de
tours...) sont en haut de chaque script, en MAJUSCULES.

Réglages d'export (dans `aura_common.py`) : **Scale 0.01**, **Apply
Transform** (`bake_space_transform`), Y vers le haut, mesh seul. Tout est
modélisé en studs (1 unité Blender = 1 stud, pour un perso de taille x1).

## 2. Importer dans Roblox Studio

1. Dans l'Explorer, crée un **Folder** nommé `AuraMeshes` directement dans
   **ReplicatedStorage** (pas dans `Shared`, que Rojo gère).
2. **Accueil → Importer 3D** (ou Fichier → Import 3D), choisis
   `blender/export/AuraHalo.fbx`, puis **Importer**.
3. Mets la MeshPart (ou le Model importé qui la contient) dans
   `ReplicatedStorage.AuraMeshes` et renomme-la **`AuraHalo`**.
4. Pareil pour `AuraTorus`, `AuraSpiral`, `AuraCosmicRing`.

C'est tout : `Modules/Auras.lua` trouve la mesh par son nom, lui donne la
taille, la couleur et le matériau Neon de `Config.Auras[...].Mesh`.

**Autre méthode** : après l'import, clic droit sur la MeshPart → copie
son `MeshId` (`rbxassetid://...`) et colle-le dans `Config.lua`, à la
ligne `-- MeshId = ...` de l'aura (enlève les `--`). Le serveur la charge
au démarrage avec `AssetService:CreateMeshPartAsync`.

**Sans import** : l'aura marche quand même avec une forme de secours en
Parts néon (même taille, même rotation). Tu peux donc tester tout de suite.

## 3. Régler une aura en jeu

Dans `Config.Auras`, champ `Mesh` :

| Champ | Rôle |
|---|---|
| `Size` | taille pour un perso x1 (multipliée par sa taille). Ce sont les dimensions des .fbx : garde-les si tu ne changes pas les scripts |
| `Offset` | position par rapport au centre du corps (Y = 3.4 : au-dessus de la tête) |
| `Tilt` | inclinaison en degrés (l'anneau cosmique est penché) |
| `Spin` | rotation en degrés par seconde |
| `Bob` | petite oscillation haut/bas (studs) |
| `Color`, `Transparency` | apparence (matériau Neon) |

Si une mesh arrive tournée dans le mauvais sens après l'import, corrige
avec `Tilt` (par exemple `Vector3.new(90, 0, 0)`).
