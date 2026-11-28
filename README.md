# 🦘 Jump Simulator (Roblox + Rojo)

Saute le plus haut possible pour gagner des pièces. Les pièces font monter
ton niveau, et **à chaque niveau ton personnage grandit** (+15 %, jusqu'à
x5.35 au niveau 30). Les zones de saut plus puissantes se débloquent avec
le niveau, et dès le niveau 20 tu peux **renaître** pour gagner x1.25 à vie.

## Boucle de jeu

1. Tu apparais dans le **hub** (place centrale avec fontaine).
2. Tu sautes : tout saut de plus de **4 studs** rapporte des pièces
   (0,5 pièce par stud × bonus de niveau × bonus de rebirth).
3. Des **pièces au sol** apparaissent dans le hub et les zones.
4. Les pièces gagnées comptent aussi comme **XP** → montée de niveau →
   **le personnage grandit**, saute plus haut et marche plus vite.
5. Les **jump pads** des zones (Prairie niv. 1, Nuages niv. 4, Volcan
   niv. 9, Cosmos niv. 14) te propulsent beaucoup plus haut, puis les
   **îles célestes** (Aurore niv. 22, Tempête niv. 25, Olympe niv. 28).
6. **Boutique** (🛒) : Ressorts 1-4, Vitesse 1-2, Aimant à pièces 1-4,
   et l'onglet 🌀 Pouvoirs : **Double Saut** (niv. 15+) et **Vortex à
   pièces** (aspire les pièces de toute la map toutes les 2 min).
   Dépenser des pièces ne fait jamais perdre de niveau.
7. **Cadeau journalier** (🎁) : x1 à x7 selon les jours consécutifs.
8. **Rebirth** (♻️) dès le niveau 20 : retour au niveau 1, gains x1.25 cumulés.

Les 30 niveaux, les prix et toutes les courbes sont expliqués dans
[`ECONOMY_DESIGN.md`](ECONOMY_DESIGN.md). Tous les chiffres se règlent
dans `src/ReplicatedStorage/Shared/Config.lua`.

## Boss, auras et animations fantasy (Blender)

- **3 boss animés** en plus du Roi des Nuages : Ignarok le dragon (Volcan),
  Malgrath le démon (Cosmos), Runark le golem (Prairie). Ils attaquent
  (onde de choc à sauter, projectiles à esquiver), entrent en rage sous
  50 % de vie et offrent une aura exclusive à ceux qui les frappent.
- **6 auras fantasy** en plusieurs couches : Flammes infernales, Givre
  éternel, Tempête de foudre, Ombres de l'abîme, Cercle arcanique, Ailes
  de séraphin.
- **6 animations du personnage** : respiration, détente, salto, réception,
  atterrissage de super-héros, vrille de level up.

Tout est modélisé et animé par les scripts de `blender/fantasy/`, et marche
sans rien importer (formes de secours en Parts). Pour mettre les vrais
modèles, suis [`blender/fantasy/README.md`](blender/fantasy/README.md).

## La map

Générée par code au lancement (`MapBuilder.server.lua`), donc identique à
chaque partie :

```
                      [ PRAIRIE ]  niveau 1, pads 85
                           |
 [ COSMOS ] ----------- [ HUB ] ----------- [ NUAGES ]
 niveau 8, pads 270        |           niveau 3, pads 140
     .                [ VOLCAN ]   niveau 5, pads 200
   [ ??? ]  zone secrète au sud-ouest (niveau 5, pads 230)
```

- **Hub** : place pavée ronde, fontaine avec jet de particules, titre
  flottant « JUMP SIMULATOR », 4 spawns, haies, 8 lampadaires (lumière
  réelle), 8 bancs, parterres de fleurs, dalles colorées vers chaque zone.
- **Nature** : ~150 arbres (chênes, sapins, bouleaux), buissons avec baies,
  rochers, ~250 fleurs, collines, herbe haute, montagnes enneigées tout
  autour, étang avec plage, ponton et nénuphars, nuages dans le ciel.
- **Chemins pavés** avec bordures de terre et une **arche lumineuse** à
  l'entrée de chaque zone (nom + niveau requis).
- **Chaque zone** a son thème (clôtures et foin / nuages / pics de lave
  enflammés / planètes néon), 3 jump pads au sol, un **parcours en
  spirale** qui monte jusqu'à un super pad, et un **mât gradué** pour voir
  la hauteur atteinte.
- **Ambiance** : Atmosphere, Bloom, SunRays, couleurs saturées.

### Monde vivant

- **Cycle jour / nuit** : une journée dure 10 minutes. Au crépuscule
  (18h36) les lampadaires, les guirlandes, les lanternes des chemins, les
  projecteurs de la fontaine et les champignons de la zone secrète
  s'allument un par un. Tous les joueurs voient la même heure.
- **Météo** : de temps en temps il pleut (environ 1 à 2,5 min). Le ciel
  se couvre, la lumière baisse et les oiseaux se taisent. Pas de pluie
  dans le Cosmos.
- **Ambiance par zone** : l'air change en approchant d'une zone :
  brouillard blanc épais dans les **Nuages**, air orangé avec braises et
  cendres au **Volcan**, teinte violette au **Cosmos**.
- **Décor animé** : guirlandes de fanions entre les lampadaires,
  drapeaux sur les arches et 4 grands mâts autour du hub, qui flottent
  au vent (TweenService). La fontaine a de vrais jets d'eau : un grand
  jet central, 8 jets en arc qui retombent au centre, l'eau qui déborde
  de la vasque et de la brume.
- **Sons d'ambiance** positionnels : oiseaux le jour et grillons la nuit
  dans la forêt, grenouilles à l'étang, fontaine, vent fort dans les
  Nuages, grondement et lave au Volcan, nappe spatiale au Cosmos,
  cascade, pluie.

### 🔒 Zone secrète : la Grotte de Cristal (niveau 5+)

Au **sud-ouest**, entre le Volcan et le Cosmos, une **cascade** tombe
d'une falaise. Derrière l'eau, un tunnel fermé par un champ de force qui
ne s'ouvre qu'au **niveau 5**. Il mène à une vallée cachée : cristaux
lumineux, champignons, lucioles, petit lac et **4 jump pads de 230**
(plus puissants que ceux du Volcan). Quelques champignons devant la
cascade servent d'indice. Si un joueur de niveau trop bas saute
par-dessus les falaises, le serveur le renvoie devant la cascade.

### Ajouter les sons

Les sons sont déjà placés dans la map mais **sans ID**, donc muets. Pour
les activer :

1. Dans Studio : **Toolbox → onglet Audio** (ou Creator Store), cherche
   par exemple `birds`, `crickets`, `wind`, `water fountain`,
   `waterfall`, `frogs`, `lava`, `rumble`, `space ambience`, `rain`.
   Préfère les sons publiés par **Roblox** : ils marchent dans tous les
   jeux.
2. Clic droit sur le son → **Copy Asset ID**.
3. Colle-le dans `Config.Sounds` (fichier `Config.lua`), par exemple
   `Birds = "rbxassetid://123456789",`. Rojo met le jeu à jour tout seul.

**Effets sonores du jeu** (saut, double saut, pièces, Vortex, level up,
boutique, portails, arrivée des parcours) :
ils marchent tout de suite, sans rien coller. Ils utilisent des sons
`rbxasset://` livrés avec Roblox (`Config.SFX`, joués par
`GameSounds.client.lua`). Tu peux les remplacer par des sons de la Toolbox.
La **musique de fond** a besoin d'un ID : colle-le dans `Config.Music.Id`
(Toolbox → Audio → Musique, créateur Roblox). Touche **M** pour la couper.

### 🦶 Parcours de géants (sud-est du hub)

Trois parcours de blocs en hauteur, séparés par de grands vides :

| Parcours | Taille minimale | Vide entre les blocs |
| --- | --- | --- |
| Petit Gap | x1.45 (niveau 4) | ~11 studs |
| Grand Gap | x2.50 (niveau 11) | ~18 studs |
| Gouffre des Titans | x3.40 (niveau 17) | ~25 studs |

Le vide est calculé à partir de la physique du saut au niveau requis
(`Config.GetJumpReach` : vitesse de marche × temps en l'air + largeur du
corps), donc un joueur plus petit tombe. Une barrière à l'entrée ne
laisse passer que les joueurs assez grands, et un panneau indique la
taille minimale. Au bout : une arche **« FÉLICITATIONS ! »** avec des feux
d'artifice, et 6 pièces de grande valeur à ramasser (elles réapparaissent,
seuls les joueurs assez grands peuvent les prendre). Il n'y a plus de
coffre. Réglages : `Config.SizeCourses`.

### ☁️ Îles célestes (niveaux 22, 25, 28)

Trois îles flottantes au-dessus des diagonales de la map, avec des pads
beaucoup plus puissants : **Île Aurore** (nord-ouest, niv. 22, ~295
studs), **Île Tempête** (nord-est, niv. 25, ~470 studs), **Mont Olympe**
(sud-ouest, niv. 28, ~690 studs). On y monte par les **portails du hub**
(un par île, derrière les spawns) ; le serveur vérifie le niveau. Pour
redescendre : portail « Retour au hub », ou saute dans le vide (pas de
dégâts de chute). Réglages : `Config.SkyZones`, `Config.SkyPortals`.

### 🌟 Auras

Effet de particules + lumière autour du personnage, créé par le serveur,
donc **visible par tous les joueurs**. Six auras se débloquent avec le
niveau (Brise 3, Feu 5, Givre 8, Cosmique 10, Tempête 14, Divine 20) et
sont équipées automatiquement ; deux s'achètent (Ombre, Prisme). Onglet
🌟 Auras de la boutique pour changer ou retirer. Réglages : `Config.Auras`.

Les 4 auras des niveaux 22 à 30 ajoutent une **forme 3D faite dans
Blender** qui tourne autour du perso : Halo céleste (22), Tore d'énergie
(25), Spirale (28), Anneau cosmique (30). Les scripts sont dans
[`blender/`](blender/README.md) et les `.fbx` déjà exportés dans
`blender/export/`. Tant qu'ils ne sont pas importés dans Studio, le jeu
utilise une forme de secours en Parts néon, donc tout marche dès maintenant.

Tous les réglages (durée du jour, fréquence de la pluie, niveau de la
zone secrète...) sont dans `Config.lua` : `Config.DayNight`,
`Config.Weather`, `Config.SecretZone`, `Config.Sounds`.

## Structure du projet

```
jump-simulator/
├── default.project.json        Config Rojo (dossiers → services Roblox)
├── rokit.toml                  Version de Rojo à installer
├── blender/                    Scripts Python Blender des auras 3D (+ .fbx exportés)
└── src/
    ├── ReplicatedStorage/
    │   ├── Config.lua          Alias vers Shared/Config
    │   └── Shared/
    │       ├── Config.lua      Équilibrage (prix boutique, niveaux, cosmétiques...)
    │       └── UIKit.lua       Outils d'interface (style commun)
    ├── ServerScriptService/
    │   ├── GameServer.server.lua     Sauts, récompenses, niveaux, boutique
    │   ├── MapBuilder.server.lua     Génère toute la map
    │   ├── WorldCycle.server.lua     Horloge jour/nuit + météo (tirage)
    │   └── Modules/
    │       ├── PlayerData.lua        DataStore + leaderstats + statistiques
    │       ├── CharacterScaler.lua   Taille (Model:ScaleTo) + vitesse/saut
    │       ├── Shop.lua              Achats boutique (améliorations + traînées)
    │       ├── CoinSpawner.lua       Pièces au sol (cible de l'Aimant)
    │       ├── Streaks.lua           Séries de sauts et multiplicateur
    │       ├── DailyChallenges.lua   3 défis par jour
    │       ├── Leaderboard.lua       Top 10 mondial (OrderedDataStore)
    │       ├── JumpEffects.lua       Particules sur les sauts hauts
    │       ├── Auras.lua             Auras (particules + formes 3D Blender)
    │       ├── SkyPortals.lua        Téléportation vers les îles célestes
    │       └── Map/
    │           ├── MapUtil.lua       Outils de construction partagés
    │           ├── Decorations.lua   Fanions, drapeaux, jets, lanternes
    │           ├── SecretZone.lua    Grotte de Cristal + cascade + garde
    │           ├── Ambience.lua      Sons et particules d'ambiance
    │           ├── SizeCourses.lua   Parcours de géants + arche FÉLICITATIONS
    │           └── SkyIslands.lua    Îles célestes + portails
    ├── StarterPlayerScripts/
    │   ├── JumpTracker.client.lua    Mesure la hauteur de chaque saut
    │   ├── JumpPads.client.lua       Propulsion + pads verrouillés
    │   ├── CoinVisuals.client.lua    Rotation / grisé des pièces au sol
    │   ├── StreakDisplay.client.lua  Affichage de la série en cours
    │   ├── ChallengesUI.client.lua   Panneau des défis du jour
    │   ├── MenuUI.client.lua         Fenêtres Stats et Classement
    │   ├── Environment.client.lua    Jour/nuit, lumières, pluie, brouillard
    │   ├── Decorations.client.lua    Animation des fanions (TweenService)
    │   ├── SecretPortal.client.lua   Barrière niveau 5 + messages
    │   ├── GameSounds.client.lua     Effets sonores + notifications
    │   ├── SizeGates.client.lua      Barrières des parcours de géants
    │   ├── DoubleJump.client.lua     Double saut (pouvoir de la boutique)
    │   └── AuraSpin.client.lua       Rotation des formes 3D des auras
    └── StarterGui/HUD/              (ScreenGui, voir init.meta.json)
        ├── HUDController.client.lua  Branche les RemoteEvents sur l'interface
        └── Components/
            ├── UIKit.lua             Thème + helpers (label, bouton, tween)
            ├── StatsHud.lua          Pièces animées, niveau + barre, taille %
            ├── JumpPopup.lua         « +X 💰 » au centre + pièces volantes
            ├── LevelUpScreen.lua     « NIVEAU X ATTEINT ! » + confettis
            ├── ShopMenu.lua          LA boutique à onglets (touche B)
            ├── EconomyBar.lua        Cadeau journalier + bouton Rebirth
            └── Minimap.lua           Radar : hub, 4 zones, joueurs
```

Les **RemoteEvents** sont déclarés dans `default.project.json`
(`ReplicatedStorage.Remotes`) :

| Remote | Sens | Rôle |
|---|---|---|
| `JumpCompleted` | client → serveur | « j'ai sauté de X studs en Y s de vol » |
| `JumpRewarded` | serveur → client | pièces gagnées, série, multiplicateur |
| `StatsUpdated` | serveur → client | toutes les stats pour le HUD |
| `LevelUp` | serveur → client | bannière de niveau |
| `ShopPurchase` | client → serveur | achat / équipement d'un objet (Id) |
| `ShopResult` | serveur → client | résultat de l'achat (succès, message) |
| `BuyUpgrade` (RemoteFunction) | client → serveur | même achat que `ShopPurchase` (compatibilité) |
| `ChallengesUpdated` | les deux | état des défis du jour (le client peut le redemander) |
| `ChallengeCompleted` | serveur → client | bannière « Défi réussi » |
| `LeaderboardUpdated` | serveur → client | top 10 hauteur + pièces, toutes les 3 s |
| `CoinCollected` | serveur → client | pièce au sol ramassée (popup) |
| `ClaimDaily` (RemoteFunction) | client → serveur | cadeau journalier |
| `Rebirth` (RemoteFunction) | client → serveur | renaissance (dès le niveau 20) |
| `AuraUnlocked` | serveur → client | nouvelle aura débloquée |
| `Notify` | serveur → client | message + son (portails, Vortex) |

## Interface

- **Haut gauche** : compteur de pièces qui défile (tween), carte niveau avec
  barre de progression et %, taille du perso en %, record, rebirths et
  multiplicateur de gains.
- **Centre** : après chaque saut, « +X 💰 » apparaît en grand (« SUPER SAUT ! »
  au-delà de 15 studs, « MÉGA SAUT ! » au-delà de 60), monte et s'efface ;
  des pièces s'envolent vers le compteur. Les pièces ramassées au sol
  affichent un petit « +X 🪙 ».
- **Plein écran** : « NIVEAU X ATTEINT ! » avec rayons, confettis, nouvelle
  taille et zone débloquée.
- **Bas gauche** : bouton 🛒 BOUTIQUE (ou touche **B**), la seule boutique
  du jeu. Un onglet par amélioration de `Config.Upgrades` : Ressorts 1-3,
  Vitesse 1-2, Aimant 1-3 (8 niveaux, chacun une carte), plus un onglet
  Cosmétiques (`Config.Cosmetics`, 4 traînées). Tous les prix sont lus dans
  `Config` et revérifiés par le serveur. À côté : 🎁 cadeau journalier et
  ♻️ Renaître (au niveau 20, double clic pour confirmer).
- **Bas droite** (haut droite sur mobile) : minimap avec hub, chemins,
  4 zones colorées (cadenas si verrouillée), ta flèche et les autres joueurs.

**Anti-triche** : le serveur enregistre lui-même la hauteur du personnage
sur les 8 dernières secondes et ne crédite jamais plus que ce qu'il a vu
(+3 studs de marge). Un exploit qui envoie « 1 000 000 studs » ne gagne rien.

## Fonctionnalités avancées

### 🔥 Séries de sauts
Redécolle moins de **3 s** après avoir atterri et ta série continue. Le
temps en l'air ne compte pas, donc les gros sauts de pad ne la cassent pas.

| Série | 3 | 6 | 10 | 20 | 35 |
|---|---|---|---|---|---|
| Multiplicateur | x1.5 | x2 | x3 | x4 | x5 |

Il se cumule avec le bonus de niveau. Affichage sous la hauteur en direct,
avec une barre qui se vide au sol. Mourir casse la série. Côté serveur, le
temps de vol envoyé par le client est plafonné par la physique
(`2·√(2h/g)` + marge), donc impossible de tricher pour garder sa série.

### 📅 Défis quotidiens
3 défis différents par jour, tirés parmi 6 types (sauts, hauteur, pièces,
série, gros sauts, temps de jeu). Les objectifs et les récompenses
s'adaptent au niveau du joueur au moment du tirage. Nouveaux défis à
minuit UTC (1 h du matin à Paris en hiver). Récompense versée tout de
suite en pièces (pas en XP : le niveau se gagne seulement en sautant).

### 📊 Statistiques (DataStore)
Sauvegardées avec le reste du profil : pièces gagnées à vie, record de
hauteur, temps de jeu, niveau max, nombre de sauts, meilleure série.
Les anciennes sauvegardes sont complétées automatiquement.
Bouton **📊 Stats** en bas à gauche.

### 🏆 Classement mondial
Top 10 par **record de hauteur** et par **pièces gagnées**, bouton
**🏆 Classement**. Lecture du top mondial toutes les 60 s, écriture des
scores toutes les 60 s et à la déconnexion (quotas DataStore), et entre
les deux, fusion avec les scores en direct des joueurs du serveur toutes
les 3 s : le classement bouge en temps réel.

### ✨ Effets de saut
Particules sur le `HumanoidRootPart` (créées par le serveur, visibles par
tous) dès 12 studs de hauteur, avec 5 paliers de couleur : Brise (12),
Nuage (40), Or (100), Feu (200), Cosmos (300). Explosion au sol à
l'atterrissage des sauts de plus de 40 studs. Les particules grandissent
avec le personnage.

Tout se règle dans `Config.lua` (sections `Streak`, `DailyChallenges`,
`Leaderboard`, `JumpEffects`).

> ⚠️ Pour tester la sauvegarde et le classement dans Studio : publier la
> place, puis *Game Settings → Security → Enable Studio Access to API
> Services*. Sans ça, le jeu marche mais rien n'est sauvegardé et le
> classement ne montre que les joueurs du serveur.

## Lancer le jeu avec Rojo

1. Installe **Rokit** (gestionnaire d'outils) : https://github.com/rojo-rbx/rokit
   puis, dans le dossier `jump-simulator` :
   ```bash
   rokit install
   ```
   (ou installe Rojo directement : https://rojo.space/docs/v7/getting-started/installation/)
2. Dans Roblox Studio, installe le **plugin Rojo** (Toolbox → Plugins →
   « Rojo », ou `rojo plugin install`).
3. Lance le serveur Rojo :
   ```bash
   cd jump-simulator
   rojo serve
   ```
4. Dans Studio, ouvre une **Baseplate** vide → onglet Plugins → Rojo →
   **Connect**. Les scripts apparaissent dans l'Explorer.
5. Appuie sur **Play** : la map se génère (quelques secondes) et tu
   apparais dans le hub.

Pour la sauvegarde en test dans Studio : publie la place, puis
*Game Settings → Security → Enable Studio Access to API Services*. Sans ça,
le jeu marche mais la progression repart de zéro à chaque test.

Pour générer un fichier `.rbxl` sans Studio : `rojo build -o JumpSimulator.rbxl`.

## Idées pour la suite

- Pets qui multiplient les pièces, œufs à acheter
- Rebirth (reset du niveau contre un multiplicateur permanent)
- Panneaux de classement physiques dans le hub (SurfaceGui)
- Musique de fond par zone
