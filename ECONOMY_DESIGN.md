# Économie de Jump Simulator

Ce document explique comment l'économie du jeu est réglée et pourquoi.
Tous les chiffres viennent de `src/ReplicatedStorage/Shared/Config.lua`
(alias : `ReplicatedStorage.Config`). Pour rééquilibrer le jeu, on ne
modifie que ce fichier.

## 1. La boucle de jeu

```
 sauter / ramasser des pièces ──► pièces (+ XP) ──► niveau ──► taille, zone suivante
          ▲                          │
          │                          ▼
          └──── boutique (Ressorts, Vitesse, Aimant, Double Saut, Vortex)
                                     │
   niveau 20 à 30 ──► REBIRTH : tout repart à zéro, +25 % de gains pour toujours (20 max)
```

- **Pièces** : la monnaie qu'on dépense en boutique.
- **XP** : toutes les pièces *gagnées en jouant* (sauts + pièces au sol).
  Dépenser ne fait jamais perdre de niveau. Le cadeau journalier donne
  des pièces mais pas d'XP, pour que les niveaux restent liés au jeu.
- **Gain d'un saut** = hauteur (studs) × 0,5 × multiplicateur de niveau × multiplicateur de rebirth.

## 2. Le modèle utilisé pour calibrer

On ne peut pas tester des heures de jeu à la main, donc les seuils et les
prix ont été calculés avec une simulation seconde par seconde d'un
« joueur moyen ». Ses hypothèses :

| Hypothèse | Valeur |
|---|---|
| Il joue sur les pads de la meilleure zone débloquée | hauteur = boost² / (2 × 196,2) |
| Temps pour revenir sur un pad après l'atterrissage | 3 s (÷ bonus de Vitesse) |
| Pièces au sol ramassées par minute | 2 sans aimant, puis 5 / 9 / 14 / 20 |
| Double Saut | +25 studs par saut une fois acheté |
| Vortex | toutes les pièces des zones débloquées, toutes les 120 s |
| Il achète l'amélioration suivante dès qu'il peut | ordre du tableau section 5 |

Revenu de base (sans amélioration) :

| Niveau | Zone | Hauteur d'un pad | Revenu estimé |
|---:|---|---:|---:|
| 1 | Prairie | 18 studs | ~150 pièces/min |
| 4 | Nuages | 50 studs | ~630 pièces/min |
| 9 | Volcan | 102 studs | ~2 000 pièces/min |
| 14 | Cosmos | 186 studs | ~4 500 pièces/min |
| 20 | Cosmos | 186 studs | ~6 100 pièces/min |
| 22 | ☁️ Aurore | 295 studs | ~9 500 pièces/min |
| 25 | ☁️ Tempête | 471 studs | ~15 000 pièces/min |
| 28 | ☁️ Olympe | 689 studs | ~22 000 pièces/min |
| 30 | ☁️ Olympe | 689 studs | ~23 000 pièces/min |

La même formule existe en jeu (`Config.EstimateCoinsPerMinute`) et sert
à calculer le cadeau journalier.

> Ce sont des estimations. Les vrais joueurs seront plus lents ou plus
> rapides : après les premiers tests, il suffit d'ajuster
> `PadOverheadSeconds` ou les seuils dans Config.

## 3. Courbe de progression (30 niveaux)

Le coût d'un niveau suit une **exponentielle douce** :

```
coût(L → L+1) = 100 × 1,6^(L−1)        (total arrondi à 2 chiffres significatifs)
```

Pourquoi 1,6 : le revenu du joueur grandit lui aussi (multiplicateur de
niveau, nouvelles zones, boutique). Avec 1,6, le temps passé par niveau
augmente doucement, de 40 secondes au début à ~45 minutes pour le
dernier. Avec 1,5, le niveau 20 tombait en 45 minutes (trop court pour
étaler la boutique) ; avec 1,7, il fallait 3 h 30 et le dernier niveau
durait plus d'une heure.

| Niveau | XP totale | Taille | Bonus pièces | Atteint après (simulation) | Durée du niveau précédent |
|---:|---:|---:|---:|---:|---:|
| 1 | 0 | x1,00 | x1,00 | 0 min | |
| 2 | 100 | x1,15 | x1,25 | 0,7 min | 0,7 min |
| 3 | 260 | x1,30 | x1,50 | 1,6 min | 0,9 min |
| 4 | 520 | x1,45 | x1,75 | 2,8 min | 1,2 min |
| 5 | 930 | x1,60 | x2,00 | 3,4 min | 0,6 min |
| 6 | 1 600 | x1,75 | x2,25 | 4,3 min | 0,9 min |
| 7 | 2 600 | x1,90 | x2,50 | 5,5 min | 1,2 min |
| 8 | 4 300 | x2,05 | x2,75 | 7,4 min | 1,9 min |
| 9 | 7 000 | x2,20 | x3,00 | 10 min | 2,7 min |
| 10 | 11 000 | x2,35 | x3,25 | 12 min | 1,8 min |
| 11 | 18 000 | x2,50 | x3,50 | 15 min | 2,8 min |
| 12 | 29 000 | x2,65 | x3,75 | 19 min | 4,1 min |
| 13 | 47 000 | x2,80 | x4,00 | 25 min | 6,3 min |
| 14 | 75 000 | x2,95 | x4,25 | 34 min | 9,2 min |
| 15 | 120 000 | x3,10 | x4,50 | 42 min | 8,0 min |
| 16 | 190 000 | x3,25 | x4,75 | 54 min | 11,6 min |
| 17 | 310 000 | x3,40 | x5,00 | 1 h 12 | 17,6 min |
| 18 | 490 000 | x3,55 | x5,25 | 1 h 35 | 23,1 min |
| 19 | 790 000 | x3,70 | x5,50 | 2 h 07 | 32,5 min |
| 20 | 1 300 000 | x3,85 | x5,75 | **2 h 53** | 46,3 min |
| 21 | 1 800 000 | x4,00 | x6,00 | 3 h 29 | 36 min |
| 22 | 2 600 000 | x4,15 | x6,25 | 4 h 17 | 48 min |
| 23 | 3 500 000 | x4,30 | x6,50 | 4 h 49 | 32 min |
| 24 | 4 700 000 | x4,45 | x6,75 | 5 h 25 | 36 min |
| 25 | 6 100 000 | x4,60 | x7,00 | 6 h 03 | 38 min |
| 26 | 7 900 000 | x4,75 | x7,25 | 6 h 38 | 35 min |
| 27 | 10 000 000 | x4,90 | x7,50 | 7 h 17 | 39 min |
| 28 | 13 000 000 | x5,05 | x7,75 | 8 h 10 | 54 min |
| 29 | 16 000 000 | x5,20 | x8,00 | 8 h 56 | 46 min |
| 30 | 21 000 000 | x5,35 | x8,25 | **10 h 10** | 74 min |

### Niveaux 21 à 30 (v2)

Les seuils 21 à 30 ne sont pas écrits à la main : `Config.lua` les
calcule à partir du coût du niveau 20 :

```
coût(L → L+1) = coût(19 → 20) × LateLevelGrowth^(L−19)      LateLevelGrowth = 1,25
```

On avait d'abord prévu **x1,5 par niveau**. La simulation montre que
c'est beaucoup trop : après le niveau 20, le revenu ne monte presque
plus (le bonus de niveau est linéaire, +0,25 par niveau), donc chaque
niveau coûtait 1,5 fois plus pour à peine plus de revenu. Résultat :
niveau 30 à ~80 millions d'XP, plus de 20 h de jeu, avec des niveaux de
2 h à la fin. Avec 1,25, les niveaux 21 à 30 durent entre 30 et 75 min
chacun (dans la continuité du niveau 20 à 46 min) et le niveau 30 est
un vrai objectif long (~10 h la 1re fois, ~5 h après 3 rebirths).

Pour changer, il suffit de modifier `Config.LateLevelGrowth` (1,2 =
niveau 30 vers 8 h 50 ; 1,3 = plus de 12 h).

Les petites baisses (niveaux 5, 10, 15) arrivent juste après le
déblocage d'une zone : le joueur sent tout de suite que la nouvelle zone
rapporte plus.

### Zones

| Zone | Niveau requis | Boost du pad | Valeur des pièces au sol |
|---|---:|---:|---:|
| Prairie | 1 | 85 | x1 |
| Nuages | 4 | 140 | x3 |
| Volcan | 9 | 200 | x6 |
| Cosmos | 14 | 270 | x10 |
| ☁️ Île Aurore | 22 | 340 | x15 |
| ☁️ Île Tempête | 25 | 430 | x22 |
| ☁️ Mont Olympe | 28 | 520 | x30 |

Les 3 nouvelles zones sont des **îles célestes** (`Config.SkyZones`) : il
n'y a plus de place au sol (étang au nord-est, parcours de géants au
sud-est, grotte au sud-ouest), donc elles flottent au-dessus des
diagonales, à 90, 130 et 170 studs de haut. On y monte par un portail
posé dans le hub ; le serveur vérifie le niveau avant de téléporter.
Leurs pads relancent le revenu, ce qui permet la courbe ci-dessus.

Les zones étaient débloquées aux niveaux 1/3/5/8 avec 10 niveaux. Elles
sont maintenant réparties sur les 20 niveaux pour garder un objectif
devant le joueur jusqu'à la moitié de la partie.

### Taille

**+15 % de la taille de base par niveau, plafonné à x5,5.** On a choisi
une croissance linéaire (x3,85 au niveau 20, x5,35 au niveau 30) et pas
composée : en composé (1,15^niveau), x5 serait atteint dès le niveau 13
et le joueur ne grandirait plus du tout, alors que grandir est le cœur
du jeu. Le plafond est passé de x5 à x5,5 avec les 30 niveaux (avec x5,
le joueur aurait arrêté de grandir au niveau 28).

## 4. Mouvement

| Stat | Formule | Niveau 20 |
|---|---|---|
| JumpPower | 50 × (1 + 4 % × (niv−1)) × Ressorts | 88 au niv. 20, 108 au niv. 30 (×1,5 avec Ressorts 4) |
| WalkSpeed | 16 × (1 + 5 % × (niv−1)) × Vitesse | 31 au niv. 20, 39 au niv. 30 (×1,5 avec Vitesse 2) |

Les bonus par niveau ont été baissés (6 % → 4 % et 8 % → 5 %) car il y a
maintenant 20 niveaux : sans ça, un joueur niveau 20 courait à 60+ studs/s.

## 5. Boutique

12 achats répartis en 5 améliorations. Chaque achat coûte environ
**25 minutes de jeu** au moment où le joueur peut l'acheter (le premier
coûte 10 minutes, pour faire découvrir la boutique vite), puis 30 à 45
minutes après le niveau 20.

| Ordre | Amélioration | Effet | Prix | Acheté vers (simulation) |
|---:|---|---|---:|---:|
| 1 | 🦘 Ressorts 1 | saut et pads x1,10 (hauteur x1,21) | 7 000 | 10 min, niv. 9 |
| 2 | ⚡ Vitesse 1 | marche x1,25 | 75 000 | 36 min, niv. 14 |
| 3 | 🧲 Aimant 1 | rayon 5 → 15 studs | 150 000 | 1 h, niv. 16 |
| 4 | 🪽 Double Saut (niv. 15+) | 2e saut en l'air | 165 000 | 1 h 23, niv. 17 |
| 5 | 🦘 Ressorts 2 | x1,20 (hauteur x1,44) | 180 000 | 1 h 45, niv. 18 |
| 6 | 🧲 Aimant 2 | rayon 25 studs | 220 000 | 2 h 08, niv. 19 |
| 7 | ⚡ Vitesse 2 | marche x1,50 | 250 000 | 2 h 31, niv. 19 |
| 8 | 🧲 Aimant 3 | rayon 40 studs | 280 000 | 2 h 55, niv. 20 |
| 9 | 🦘 Ressorts 3 | x1,35 (hauteur x1,82) | 320 000 | 3 h 19, niv. 20 |
| 10 | 🧲 Aimant 4 | rayon 60 studs (max) | 500 000 | 3 h 51, niv. 21 |
| 11 | 🌀 Vortex à pièces | aspire toute la map toutes les 120 s | 900 000 | 4 h 35, niv. 22 |
| 12 | 🦘 Ressorts 4 (« bottes de saut ») | x1,50 (hauteur x2,25) | 1 500 000 | 5 h 21, niv. 23 |

Les deux « pouvoirs » (Double Saut, Vortex) sont rangés ensemble dans
l'onglet 🌀 Pouvoirs de la boutique (`Tab = "Powers"` dans Config).

Points de design :

- **Ressorts agit aussi sur les jump pads.** Avant, il ne changeait que
  le saut normal, donc il ne servait plus à rien une fois dans les zones.
  La hauteur suit le carré de la vitesse, d'où un effet fort.
- **Au niveau 20, le joueur choisit** : renaître tout de suite, ou
  continuer vers le niveau 30 et les achats 9 à 12. C'est un choix voulu.
- Les prix ne montent plus beaucoup entre 180K et 320K, parce que le
  revenu du joueur plafonne dans la zone Cosmos ; ils remontent ensuite
  (500K → 1,5M) avec les îles célestes.
- **Double Saut** : demande le niveau 15 (vérifié par le serveur au
  moment de l'achat). Le saut se fait côté client (comme les pads),
  mais le serveur ne crédite toujours que la hauteur qu'il a observée.
  Il ajoute environ 25 studs à chaque saut, pads compris (on le garde
  pour le sommet : pendant la montée d'un pad, il ne se déclenche pas).
- **Vortex** : c'est la seule chose qui ramasse des pièces loin du
  joueur. C'est le serveur qui aspire, à intervalle fixe, uniquement les
  pièces des zones que le joueur a le niveau d'utiliser. Il double
  presque le revenu des pièces au sol, d'où son prix et l'intervalle de
  120 s (`Config.Upgrades.Vortex.Levels[1].Value`).
- Le joueur peut acheter dans n'importe quel ordre, l'ordre ci-dessus est
  seulement celui du calibrage.

### Pièces au sol (Aimant)

12 pièces en même temps dans le hub et dans chaque zone, réapparition
après 8 s. Valeur = 5 × valeur de la zone × multiplicateurs du joueur.
La collecte est vérifiée par le serveur (distance personnage ↔ pièce),
donc un exploit ne peut pas aspirer la map (seul le Vortex acheté le
fait, et c'est le serveur qui le déclenche). Les îles célestes ont aussi
leurs 12 pièces, et l'arrivée de chaque parcours de géant en a 6 (valeur
x4, x8 et x14) : c'est la récompense du parcours depuis que les coffres
ont été retirés. Les pièces d'une zone
verrouillée sont grises et ne se ramassent pas. Un personnage géant
attrape un peu plus loin (+2 studs par point de taille).

## 6. Cadeau journalier

- Un cadeau par jour (jour calendaire UTC), bouton 🎁 en bas à droite.
- Jours consécutifs : multiplicateur **x1, x2, x3, x4, x5, x6, x7**, puis
  reste à x7. Rater un jour remet la série à 1.
- Montant = **3 minutes de revenu estimé à ton niveau × multiplicateur**,
  arrondi, minimum 100. Le cadeau suit la progression au lieu de devenir
  inutile au bout d'une heure.
- Stocké dans le DataStore du joueur (`LastDailyDay`, `DailyStreak`) et
  sauvegardé tout de suite après la réclamation.

| Niveau | Jour 1 | Jour 2 | Jour 3 | Jour 7 |
|---:|---:|---:|---:|---:|
| 1 | 450 | 900 | 1 300 | 3 100 |
| 4 | 1 900 | 3 800 | 5 700 | 13 000 |
| 9 | 6 000 | 12 000 | 18 000 | 42 000 |
| 14 | 14 000 | 27 000 | 41 000 | 95 000 |
| 20 | 18 000 | 37 000 | 55 000 | 130 000 |
| 22 | 28 000 | 57 000 | 85 000 | 200 000 |
| 25 | 45 000 | 90 000 | 130 000 | 310 000 |
| 28 | 65 000 | 130 000 | 190 000 | 450 000 |
| 30 | 69 000 | 140 000 | 210 000 | 480 000 |

Au jour 7, le cadeau vaut 21 minutes de jeu, presque un achat de boutique.

> La demande disait « double chaque jour jusqu'à x7 ». Doubler donne
> x1, x2, x4, x8 et dépasse x7 dès le 4e jour. On a donc choisi une
> montée d'un cran par jour sur une semaine (x2 au 2e jour, x7 au 7e).
> Pour un vrai doublement, il suffit de mettre
> `StreakMultipliers = { 1, 2, 4, 7 }` dans Config.

## 7. Rebirth

- Disponible **dès le niveau 20** (bouton ♻️, il faut cliquer deux fois
  pour confirmer). On peut aussi continuer jusqu'au niveau 30 avant.
- **Remis à zéro** : niveau, XP, taille, pièces, améliorations de la boutique.
- **Gardé** : nombre de rebirths, record de saut, nombre de sauts, série journalière.
- **Gain (v3)** : **+25 % de pièces par rebirth, additif**, 20 rebirths maximum
  (sur les sauts, les pièces au sol et le cadeau journalier).
  Avant la v3 c'était x1,25 cumulatif : 20 rebirths auraient fait x87 et
  cassé l'économie ; en additif on finit à x6.
- Chaque rebirth donne un **rang** (`Config.RebirthTiers`) et une **aura de
  renaissance** dans sa couleur (`Modules/RebirthAura.lua`), qui s'ajoute à
  l'aura normale. Le rang 20 (Divin) est arc-en-ciel.

| Rebirths | Rang | Multiplicateur | Temps jusqu'au niveau 20 (estimé) |
|---:|:--|---:|---:|
| 0 | ⚪ Débutant | x1,00 | 2 h 53 |
| 1 | 🌱 Novice | x1,25 | 2 h 18 |
| 2 | 🍃 Apprenti | x1,50 | 1 h 55 |
| 3 | 🥉 Bronze | x1,75 | 1 h 39 |
| 4 | 🥈 Argent | x2,00 | 1 h 26 |
| 5 | 🥇 Or | x2,25 | 1 h 17 |
| 10 | 💎 Diamant | x3,50 | 49 min |
| 15 | 🏆 Champion | x4,75 | 36 min |
| 19 | ☁️ Céleste | x5,75 | 30 min |
| 20 | 👑 Divin | x6,00 | — (max) |

Les 20 rebirths demandent environ **22 h** de jeu au total (simulation
v2 divisée par le multiplicateur, sans compter le boost de level up).

On remet aussi la boutique à zéro pour que les pièces gardent une
utilité à chaque partie (sinon, après le 1er rebirth, il n'y aurait plus
rien à acheter). Si les tests montrent que c'est trop punitif, mettre
`Rebirth.KeepUpgrades = true` dans Config.

## 8. Pour les autres scripts

Fonctions utiles de `Config` :

| Fonction | Rôle |
|---|---|
| `GetLevelFromXP(xp)` | niveau pour une XP |
| `GetScaleForLevel(level)` | taille du personnage |
| `GetCoinMultiplier(level, rebirths)` | multiplicateur de gains total |
| `GetUpgradeValue(id, level)` / `GetUpgradeCost(id, level)` | effet / prix d'une amélioration |
| `GetJumpPower(level, springLevel)` / `GetWalkSpeed(level, speedLevel)` | stats de mouvement |
| `GetBestZone(level)` | meilleure zone débloquée (îles célestes comprises) |
| `GetSkyZoneCenter(zone)` / `GetZoneUnlockedAt(level)` | centre d'une île / zone débloquée à ce niveau |
| `EstimateCoinsPerMinute(level, rebirths)` | revenu estimé |
| `GetDailyReward(level, rebirths, streak)` | montant du cadeau |
| `FormatNumber(n)` | 1234567 → "1.23M" |

Nouvelles Remotes : `ClaimDaily` (RemoteFunction), `Rebirth`
(RemoteFunction), `CoinCollected` (RemoteEvent), `Notify` (RemoteEvent,
messages du serveur : portails, Vortex). `BuyUpgrade` prend
`"Spring"`, `"Speed"`, `"Magnet"`, `"DoubleJump"` ou `"Vortex"`.
`SizeCourseReward` a été supprimée avec les coffres.

Les anciennes sauvegardes sont migrées : `SpringLevel` (0 à 15) devient
`Upgrades.Spring`, plafonné au niveau max ; `DoubleJump` et `Vortex`
sont ajoutés à 0 ; l'ancien champ `SizeCourseClaims` (coffres) est
effacé.
