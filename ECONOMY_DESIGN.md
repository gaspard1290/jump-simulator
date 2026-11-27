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
          └──── boutique (Ressorts, Vitesse, Aimant)
                                     │
            niveau 20 ──► REBIRTH : tout repart à zéro, gains x1,25 pour toujours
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
| Pièces au sol ramassées par minute | 2 sans aimant, puis 5 / 9 / 14 |
| Il achète l'amélioration suivante dès qu'il peut | ordre du tableau section 5 |

Revenu de base (sans amélioration) :

| Niveau | Zone | Hauteur d'un pad | Revenu estimé |
|---:|---|---:|---:|
| 1 | Prairie | 18 studs | ~150 pièces/min |
| 4 | Nuages | 50 studs | ~630 pièces/min |
| 9 | Volcan | 102 studs | ~2 000 pièces/min |
| 14 | Cosmos | 186 studs | ~4 500 pièces/min |
| 20 | Cosmos | 186 studs | ~6 100 pièces/min |

La même formule existe en jeu (`Config.EstimateCoinsPerMinute`) et sert
à calculer le cadeau journalier.

> Ce sont des estimations. Les vrais joueurs seront plus lents ou plus
> rapides : après les premiers tests, il suffit d'ajuster
> `PadOverheadSeconds` ou les seuils dans Config.

## 3. Courbe de progression (20 niveaux)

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

Les zones étaient débloquées aux niveaux 1/3/5/8 avec 10 niveaux. Elles
sont maintenant réparties sur les 20 niveaux pour garder un objectif
devant le joueur jusqu'à la moitié de la partie.

### Taille

**+15 % de la taille de base par niveau, plafonné à x5.** On a choisi
une croissance linéaire (x3,85 au niveau 20) et pas composée : en
composé (1,15^niveau), x5 serait atteint dès le niveau 13 et le joueur ne
grandirait plus du tout pendant 7 niveaux, alors que grandir est le cœur
du jeu. Le plafond x5 reste comme sécurité si on ajoute des niveaux.

## 4. Mouvement

| Stat | Formule | Niveau 20 |
|---|---|---|
| JumpPower | 50 × (1 + 4 % × (niv−1)) × Ressorts | 88 (×1,35 avec Ressorts 3) |
| WalkSpeed | 16 × (1 + 5 % × (niv−1)) × Vitesse | 31 (×1,5 avec Vitesse 2) |

Les bonus par niveau ont été baissés (6 % → 4 % et 8 % → 5 %) car il y a
maintenant 20 niveaux : sans ça, un joueur niveau 20 courait à 60+ studs/s.

## 5. Boutique

8 achats répartis en 3 améliorations. Chaque achat coûte environ
**25 minutes de jeu** au moment où le joueur peut l'acheter (le premier
coûte 10 minutes, pour faire découvrir la boutique vite).

| Ordre | Amélioration | Effet | Prix | Acheté vers (simulation) |
|---:|---|---|---:|---:|
| 1 | 🦘 Ressorts 1 | saut et pads x1,10 (hauteur x1,21) | 7 000 | 10 min, niv. 9 |
| 2 | ⚡ Vitesse 1 | marche x1,25 | 75 000 | 36 min, niv. 14 |
| 3 | 🧲 Aimant 1 | rayon 5 → 15 studs | 150 000 | 1 h, niv. 16 |
| 4 | 🦘 Ressorts 2 | x1,20 (hauteur x1,44) | 180 000 | 1 h 25, niv. 17 |
| 5 | 🧲 Aimant 2 | rayon 25 studs | 220 000 | 1 h 51, niv. 18 |
| 6 | ⚡ Vitesse 2 | marche x1,50 | 250 000 | 2 h 16, niv. 19 |
| 7 | 🧲 Aimant 3 | rayon 40 studs | 280 000 | 2 h 42, niv. 19 |
| 8 | 🦘 Ressorts 3 | x1,35 (hauteur x1,82) | 320 000 | après le niveau 20 |

Points de design :

- **Ressorts agit aussi sur les jump pads.** Avant, il ne changeait que
  le saut normal, donc il ne servait plus à rien une fois dans les zones.
  La hauteur suit le carré de la vitesse, d'où un effet fort.
- **Ressorts 3 est le dernier achat** : le joueur qui arrive au niveau 20
  doit choisir entre l'acheter (environ 25 min de plus) ou renaître tout
  de suite. C'est un choix voulu.
- Les prix ne montent plus beaucoup à la fin (180K → 320K), parce que le
  revenu du joueur plafonne une fois dans la zone Cosmos.
- Le joueur peut acheter dans n'importe quel ordre, l'ordre ci-dessus est
  seulement celui du calibrage.

### Pièces au sol (Aimant)

12 pièces en même temps dans le hub et dans chaque zone, réapparition
après 8 s. Valeur = 5 × valeur de la zone × multiplicateurs du joueur.
La collecte est vérifiée par le serveur (distance personnage ↔ pièce),
donc un exploit ne peut pas aspirer la map. Les pièces d'une zone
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

Au jour 7, le cadeau vaut 21 minutes de jeu, presque un achat de boutique.

> La demande disait « double chaque jour jusqu'à x7 ». Doubler donne
> x1, x2, x4, x8 et dépasse x7 dès le 4e jour. On a donc choisi une
> montée d'un cran par jour sur une semaine (x2 au 2e jour, x7 au 7e).
> Pour un vrai doublement, il suffit de mettre
> `StreakMultipliers = { 1, 2, 4, 7 }` dans Config.

## 7. Rebirth

- Disponible au **niveau 20** (bouton ♻️, il faut cliquer deux fois pour confirmer).
- **Remis à zéro** : niveau, XP, taille, pièces, améliorations de la boutique.
- **Gardé** : nombre de rebirths, record de saut, nombre de sauts, série journalière.
- **Gain** : multiplicateur permanent **x1,25 par rebirth, cumulatif**
  (sur les sauts, les pièces au sol et le cadeau journalier).

| Rebirths | Multiplicateur | Temps jusqu'au niveau 20 (simulation) |
|---:|---:|---:|
| 0 | x1,00 | 2 h 53 |
| 1 | x1,25 | 2 h 19 |
| 2 | x1,56 | 1 h 51 |
| 3 | x1,95 | 1 h 29 |
| 4 | x2,44 | 1 h 11 |
| 5 | x3,05 | 57 min |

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
| `EstimateCoinsPerMinute(level, rebirths)` | revenu estimé |
| `GetDailyReward(level, rebirths, streak)` | montant du cadeau |
| `FormatNumber(n)` | 1234567 → "1.23M" |

Nouvelles Remotes : `ClaimDaily` (RemoteFunction), `Rebirth`
(RemoteFunction), `CoinCollected` (RemoteEvent). `BuyUpgrade` prend
maintenant `"Spring"`, `"Speed"` ou `"Magnet"`.

Les anciennes sauvegardes sont migrées : `SpringLevel` (0 à 15) devient
`Upgrades.Spring`, plafonné à 3.
