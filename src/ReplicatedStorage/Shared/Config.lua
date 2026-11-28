--[[
	Config.lua  (ModuleScript partagé client + serveur)

	TOUTES les constantes d'équilibrage du jeu sont ici : seuils de
	niveaux, prix de la boutique, récompenses journalières, rebirth,
	zones, pièces à ramasser. La logique (serveur / client) ne contient
	aucun chiffre "magique" : pour rééquilibrer, on ne touche qu'à ce fichier.

	Chemin : ReplicatedStorage.Shared.Config
	(un alias existe aussi en ReplicatedStorage.Config)

	Les choix et les courbes sont expliqués dans ECONOMY_DESIGN.md.
]]

local Config = {}

---------------------------------------------------------------------
-- SAUTS
---------------------------------------------------------------------

-- Hauteur minimale (en studs) pour qu'un saut rapporte quelque chose.
-- Un saut normal (JumpPower 50) monte d'environ 6,4 studs.
Config.MinJumpHeight = 4

-- Pièces gagnées par stud de hauteur (avant multiplicateurs).
Config.CoinsPerStud = 0.5

-- Délai minimum entre deux sauts récompensés (anti-spam).
Config.JumpCooldown = 0.35

-- Hauteur maximale créditée pour un seul saut (garde-fou anti-triche).
-- Pad de l'île Olympe (520) + Ressorts 4 (x1.5) ≈ 1 550 studs.
Config.MaxCreditedHeight = 1_800

---------------------------------------------------------------------
-- NIVEAUX (30)
---------------------------------------------------------------------

-- XP totale requise pour atteindre chaque niveau.
-- L'XP = toutes les pièces GAGNÉES en jouant (sauts + pièces ramassées).
-- Dépenser des pièces ne fait donc jamais perdre de niveau.
--
-- Courbe exponentielle douce : le coût d'un niveau est
--     coût(L -> L+1) = 100 × 1,6^(L-1)
-- puis le total est arrondi à 2 chiffres significatifs.
-- Simulation : niveau 20 atteint en ~2 h 50 de jeu pour une 1re partie.
Config.LevelThresholds = {
	[1] = 0,
	[2] = 100,
	[3] = 260,
	[4] = 520,
	[5] = 930,
	[6] = 1_600,
	[7] = 2_600,
	[8] = 4_300,
	[9] = 7_000,
	[10] = 11_000,
	[11] = 18_000,
	[12] = 29_000,
	[13] = 47_000,
	[14] = 75_000,
	[15] = 120_000,
	[16] = 190_000,
	[17] = 310_000,
	[18] = 490_000,
	[19] = 790_000,
	[20] = 1_300_000,
}

-- Niveaux 21 à 30 : calculés à partir du coût du niveau 20.
--     coût(L -> L+1) = coût(19 -> 20) × LateLevelGrowth^(L-19)
-- 1.25 = chaque niveau coûte 25 % de plus que le précédent. Le revenu
-- ne grandit presque plus après le niveau 20 (seules les 3 îles
-- célestes le relancent), donc une courbe plus raide exploserait :
-- avec 1.5, le niveau 30 demandait ~80 M d'XP et ~20 h de jeu.
-- Avec 1.25 : niveau 30 à 21 M d'XP, ~10 h (voir ECONOMY_DESIGN.md).
Config.LateMaxLevel = 30
Config.LateLevelGrowth = 1.25
do
	local function roundNice(n: number): number
		local magnitude = 10 ^ (math.floor(math.log10(n)) - 1)
		return math.floor(n / magnitude + 0.5) * magnitude
	end
	local lastCost = 100 * 1.6 ^ 18 -- coût exact du niveau 19 -> 20
	local total = 0
	for level = 1, 19 do
		total += 100 * 1.6 ^ (level - 1)
	end
	for level = 21, Config.LateMaxLevel do
		lastCost *= Config.LateLevelGrowth
		total += lastCost
		Config.LevelThresholds[level] = roundNice(total)
	end
end
Config.MaxLevel = #Config.LevelThresholds

-- Bonus de pièces par niveau : niveau 1 = x1, niveau 2 = x1.25 ... niveau 20 = x5.75, niveau 30 = x8.25
Config.CoinMultiplierPerLevel = 0.25

---------------------------------------------------------------------
-- TAILLE DU PERSONNAGE
---------------------------------------------------------------------

-- +15 % de la taille de base par niveau (linéaire), plafonné à x5.5.
-- Niveau 1 = x1.00, niveau 10 = x2.35, niveau 20 = x3.85, niveau 30 = x5.35.
-- (Linéaire et pas composé : en composé, x5 serait atteint dès le
-- niveau 13 et le joueur ne grandirait plus pendant 7 niveaux.)
Config.BaseScale = 1
Config.ScalePerLevel = 0.15
Config.MaxScale = 5.5

---------------------------------------------------------------------
-- MOUVEMENT
---------------------------------------------------------------------

Config.BaseJumpPower = 50
Config.BaseWalkSpeed = 16
-- Un personnage plus grand saute un peu plus haut et marche plus vite.
Config.JumpPowerBonusPerLevel = 0.04 -- +4 % par niveau (x1.76 au niveau 20, x2.16 au 30)
Config.WalkSpeedBonusPerLevel = 0.05 -- +5 % par niveau (x1.95 au niveau 20, x2.45 au 30)

---------------------------------------------------------------------
-- BOUTIQUE (achetée avec les pièces)
---------------------------------------------------------------------

-- Chaque amélioration a plusieurs niveaux, achetés dans l'ordre.
-- Value = effet du niveau (multiplicateur, rayon en studs, secondes...).
-- Prix calibrés pour ~25 min de jeu chacun (le 1er à ~10 min pour
-- faire découvrir la boutique), ~35-45 min après le niveau 20.
-- Voir ECONOMY_DESIGN.md, section Boutique.
--   RequiredLevel (facultatif) : niveau actuel minimum pour l'acheter
--   Tab = "Powers"  : rangé dans l'onglet 🌀 Pouvoirs de la boutique
--                     (sinon chaque amélioration a son propre onglet)
Config.Upgrades = {
	Spring = {
		DisplayName = "Ressorts",
		Icon = "🦘",
		Description = "Sauts et jump pads plus puissants",
		-- Multiplicateur de vitesse verticale (sauts normaux ET pads).
		-- La hauteur suit le carré : x1.35 de vitesse = x1.82 de hauteur.
		Levels = {
			{ Cost = 7_000, Value = 1.10 },
			{ Cost = 180_000, Value = 1.20 },
			{ Cost = 320_000, Value = 1.35 },
			-- Niveau 4 : les "bottes de saut", pour les îles célestes
			{ Cost = 1_500_000, Value = 1.50 },
		},
	},
	Speed = {
		DisplayName = "Vitesse",
		Icon = "⚡",
		Description = "Cours plus vite entre les pads",
		-- Multiplicateur de WalkSpeed.
		Levels = {
			{ Cost = 75_000, Value = 1.25 },
			{ Cost = 250_000, Value = 1.50 },
		},
	},
	Magnet = {
		DisplayName = "Aimant à pièces",
		Icon = "🧲",
		Description = "Ramasse les pièces de plus loin",
		-- Rayon de collecte des pièces au sol (studs).
		Levels = {
			{ Cost = 150_000, Value = 15 },
			{ Cost = 220_000, Value = 25 },
			{ Cost = 280_000, Value = 40 },
			{ Cost = 500_000, Value = 60 }, -- rayon max
		},
	},
	DoubleJump = {
		DisplayName = "Double Saut",
		Icon = "🪽",
		Description = "Appuie encore sur Saut en l'air",
		Tab = "Powers",
		RequiredLevel = 15,
		-- Value = 1 : possédé. La puissance du 2e saut est dans Config.DoubleJump.
		Levels = {
			{ Cost = 165_000, Value = 1 },
		},
	},
	Vortex = {
		DisplayName = "Vortex à pièces",
		Icon = "🌀",
		Description = "Aspire les pièces de toute la map",
		Tab = "Powers",
		-- Value = secondes entre deux aspirations automatiques.
		-- Il aspire toutes les pièces disponibles des zones débloquées.
		Levels = {
			{ Cost = 900_000, Value = 120 },
		},
	},
}

-- Ordre d'affichage dans la boutique.
Config.ShopOrder = { "Spring", "Speed", "Magnet", "DoubleJump", "Vortex" }

-- Onglet qui regroupe les pouvoirs (améliorations avec Tab = "Powers").
Config.PowersTab = {
	Title = "🌀 Pouvoirs",
	Subtitle = "Capacités spéciales : achat unique",
}

-- Double saut : vitesse verticale du 2e saut = JumpPower × PowerFactor.
Config.DoubleJump = {
	PowerFactor = 0.9,
	MinDelay = 0.15, -- secondes en l'air avant de pouvoir redécoller
}

-- Valeur "sans amélioration" de chaque effet.
Config.UpgradeDefaults = {
	Spring = 1,
	Speed = 1,
	Magnet = 5, -- rayon de base : il faut presque toucher la pièce
	DoubleJump = 0, -- 0 = pas de double saut
	Vortex = 0, -- 0 = pas de vortex
}

-- Cosmétiques de la boutique (onglet ✨) : traînées derrière le perso.
-- Achat unique, puis équiper / retirer gratuitement. Aucun effet de jeu.
Config.Cosmetics = {
	{
		Id = "TrailRainbow",
		Name = "Arc-en-ciel",
		Icon = "🌈",
		Description = "Une traînée multicolore",
		Cost = 5_000,
		Colors = {
			Color3.fromRGB(255, 70, 70),
			Color3.fromRGB(255, 200, 60),
			Color3.fromRGB(90, 230, 110),
			Color3.fromRGB(70, 170, 255),
			Color3.fromRGB(190, 90, 255),
		},
	},
	{
		Id = "TrailFire",
		Name = "Flammes",
		Icon = "🔥",
		Description = "Laisse une traînée de feu",
		Cost = 40_000,
		Colors = { Color3.fromRGB(255, 240, 120), Color3.fromRGB(255, 120, 30), Color3.fromRGB(200, 30, 20) },
	},
	{
		Id = "TrailIce",
		Name = "Givre",
		Icon = "❄️",
		Description = "Une traînée glacée",
		Cost = 150_000,
		Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 230, 255), Color3.fromRGB(60, 140, 255) },
	},
	{
		Id = "TrailGalaxy",
		Name = "Galaxie",
		Icon = "🌌",
		Description = "Les étoiles te suivent",
		Cost = 500_000,
		Colors = { Color3.fromRGB(255, 120, 230), Color3.fromRGB(140, 70, 255), Color3.fromRGB(20, 20, 80) },
	},
}

-- AURAS : effet lumineux autour du personnage, vu par TOUS les joueurs
-- (créé par le serveur, voir Modules/Auras.lua). Aucun effet de jeu.
--   RequiredLevel : débloquée gratuitement en atteignant ce niveau
--                   (on garde le plus haut niveau atteint : une
--                   renaissance ne fait pas perdre ses auras)
--   Cost          : aura de boutique, achetée une fois avec les pièces
-- Quand une nouvelle aura de niveau se débloque, elle est équipée
-- automatiquement (sauf si le joueur porte une aura achetée).
-- Texture : "Fire", "Sparkle" ou "Smoke" (textures fournies par Roblox).
--
-- Mesh (facultatif) : une forme 3D (faite dans Blender, dossier blender/)
-- qui entoure le personnage EN PLUS des particules. Auras.lua cherche,
-- dans cet ordre :
--   1) une MeshPart nommée Mesh.Name dans ReplicatedStorage.AuraMeshes
--      (le .fbx importé dans Studio, voir blender/README.md)
--   2) Mesh.MeshId ("rbxassetid://...") si tu l'as rempli
--   3) sinon une forme de secours construite avec des Parts (Mesh.Fallback),
--      pour que l'aura marche avant même l'import des .fbx.
--   Size     : taille de la mesh pour un personnage x1 (× sa taille réelle).
--              Ce sont les dimensions exactes des .fbx de blender/export
--              (X, hauteur, Z) : garde-les si tu ne changes pas les scripts.
--   Offset   : décalage depuis le centre du corps (× taille), Y = vers le haut
--   Tilt     : inclinaison en degrés (X, Y, Z)
--   Spin     : rotation en degrés / seconde autour de l'axe vertical
--   Bob      : petite oscillation verticale (studs, × taille), 0 = aucune
Config.Auras = {
	{
		Id = "AuraBreeze",
		Name = "Brise",
		Icon = "🍃",
		Description = "Débloquée au niveau 3",
		RequiredLevel = 3,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(220, 255, 230), Color3.fromRGB(120, 230, 150) },
		Rate = 14,
		Size = 0.45,
		Rise = 2,
		Light = 0,
	},
	{
		Id = "AuraFire",
		Name = "Feu",
		Icon = "🔥",
		Description = "Débloquée au niveau 5",
		RequiredLevel = 5,
		Texture = "Fire",
		Colors = { Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 110, 20), Color3.fromRGB(180, 20, 10) },
		Rate = 35,
		Size = 1.1,
		Rise = 6,
		Light = 8,
	},
	{
		Id = "AuraFrost",
		Name = "Givre",
		Icon = "❄️",
		Description = "Débloquée au niveau 8",
		RequiredLevel = 8,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(140, 220, 255), Color3.fromRGB(60, 130, 255) },
		Rate = 30,
		Size = 0.7,
		Rise = -1.5,
		Light = 7,
	},
	{
		Id = "AuraCosmic",
		Name = "Cosmique",
		Icon = "🌌",
		Description = "Débloquée au niveau 10",
		RequiredLevel = 10,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 130, 240), Color3.fromRGB(150, 80, 255), Color3.fromRGB(50, 60, 200) },
		Rate = 40,
		Size = 0.9,
		Rise = 1,
		Spin = 180,
		Light = 10,
	},
	{
		Id = "AuraStorm",
		Name = "Tempête",
		Icon = "⚡",
		Description = "Débloquée au niveau 14",
		RequiredLevel = 14,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 255, 160), Color3.fromRGB(120, 200, 255) },
		Rate = 60,
		Size = 0.6,
		Rise = 8,
		Light = 12,
		Smoke = Color3.fromRGB(70, 80, 110),
	},
	{
		Id = "AuraDivine",
		Name = "Divine",
		Icon = "👑",
		Description = "Débloquée au niveau 20",
		RequiredLevel = 20,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 220, 90), Color3.fromRGB(255, 170, 40) },
		Rate = 55,
		Size = 1,
		Rise = 4,
		Spin = 90,
		Light = 14,
	},
	{
		Id = "AuraHalo",
		Name = "Halo céleste",
		Icon = "😇",
		Description = "Débloquée au niveau 22",
		RequiredLevel = 22,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 230, 140) },
		Rate = 18,
		Size = 0.5,
		Rise = 1,
		Light = 10,
		Mesh = {
			Name = "AuraHalo",
			-- MeshId = "rbxassetid://0000000000", -- colle ici l'ID après l'import de AuraHalo.fbx
			Fallback = "Halo",
			Size = Vector3.new(3.06, 0.12, 3.06),
			Offset = Vector3.new(0, 3.4, 0),
			Tilt = Vector3.new(8, 0, 0),
			Spin = 45,
			Bob = 0.15,
			Color = Color3.fromRGB(255, 225, 120),
			Transparency = 0.1,
		},
	},
	{
		Id = "AuraTorus",
		Name = "Tore d'énergie",
		Icon = "💫",
		Description = "Débloquée au niveau 25",
		RequiredLevel = 25,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(200, 250, 255), Color3.fromRGB(80, 220, 255) },
		Rate = 30,
		Size = 0.6,
		Rise = 2,
		Light = 12,
		Mesh = {
			Name = "AuraTorus",
			-- MeshId = "rbxassetid://0000000000", -- ID de AuraTorus.fbx
			Fallback = "Torus",
			Size = Vector3.new(5.7, 0.46, 5.7),
			Offset = Vector3.new(0, -0.6, 0),
			Tilt = Vector3.new(0, 0, 0),
			Spin = 120,
			Bob = 0.4,
			Color = Color3.fromRGB(90, 230, 255),
			Transparency = 0.15,
		},
	},
	{
		Id = "AuraSpiral",
		Name = "Spirale",
		Icon = "🌪️",
		Description = "Débloquée au niveau 28",
		RequiredLevel = 28,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 200, 250), Color3.fromRGB(255, 90, 200), Color3.fromRGB(140, 60, 255) },
		Rate = 40,
		Size = 0.6,
		Rise = 5,
		Spin = 200,
		Light = 12,
		Mesh = {
			Name = "AuraSpiral",
			-- MeshId = "rbxassetid://0000000000", -- ID de AuraSpiral.fbx
			Fallback = "Spiral",
			Size = Vector3.new(5, 6.94, 4.8),
			Offset = Vector3.new(0, 0.2, 0),
			Tilt = Vector3.new(0, 0, 0),
			Spin = 160,
			Bob = 0,
			Color = Color3.fromRGB(255, 120, 220),
			Transparency = 0.2,
		},
	},
	{
		Id = "AuraCosmicRing",
		Name = "Anneau cosmique",
		Icon = "🪐",
		Description = "Débloquée au niveau 30 (max)",
		RequiredLevel = 30,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 110, 255), Color3.fromRGB(60, 80, 255) },
		Rate = 50,
		Size = 0.7,
		Rise = 1,
		Spin = 120,
		Light = 16,
		Mesh = {
			Name = "AuraCosmicRing",
			-- MeshId = "rbxassetid://0000000000", -- ID de AuraCosmicRing.fbx
			Fallback = "CosmicRing",
			Size = Vector3.new(7.5, 0.6, 7.3),
			Offset = Vector3.new(0, 0.3, 0),
			Tilt = Vector3.new(22, 0, 10),
			Spin = 60,
			Bob = 0.25,
			Color = Color3.fromRGB(170, 110, 255),
			Transparency = 0.1,
		},
	},
	-----------------------------------------------------------------
	-- PACK VENT ("Pack Auras Roblox") : spirales de rubans multicolores
	-----------------------------------------------------------------
	-- Gratuites : débloquées au niveau RequiredLevel, comme les autres
	-- auras de niveau. Wind = clé de ReplicatedStorage.WindAuras.WindAuraCatalog.
	-- Les spirales sont dessinées en local par WindAuras.client.lua (le
	-- serveur pose juste l'attribut EquippedWindAura sur le joueur).
	-- Rate / Light : quelques particules + lumière en plus des spirales.
	{
		Id = "WindPearl",
		Name = "Brume nacrée",
		Icon = "🫧",
		Description = "Pack Vent · débloquée au niveau 4",
		RequiredLevel = 4,
		Wind = "pearl",
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(114, 229, 255), Color3.fromRGB(167, 145, 255), Color3.fromRGB(255, 175, 228) },
		Rate = 5,
		Size = 0.35,
		Rise = 1.5,
		Light = 6,
	},
	{
		Id = "WindZephyr",
		Name = "Zéphyr de jade",
		Icon = "🍀",
		Description = "Pack Vent · débloquée au niveau 7",
		RequiredLevel = 7,
		Wind = "zephyr",
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(28, 186, 166), Color3.fromRGB(88, 255, 180), Color3.fromRGB(230, 255, 130) },
		Rate = 6,
		Size = 0.35,
		Rise = 1.5,
		Light = 6,
	},
	{
		Id = "WindTide",
		Name = "Valse des marées",
		Icon = "🌊",
		Description = "Pack Vent · débloquée au niveau 12",
		RequiredLevel = 12,
		Wind = "tide",
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(58, 88, 245), Color3.fromRGB(23, 199, 255), Color3.fromRGB(170, 255, 252) },
		Rate = 8,
		Size = 0.35,
		Rise = 1.5,
		Light = 8,
	},
	{
		Id = "WindSolar",
		Name = "Éruption solaire",
		Icon = "☀️",
		Description = "Pack Vent · débloquée au niveau 16",
		RequiredLevel = 16,
		Wind = "solar",
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 56, 104), Color3.fromRGB(255, 129, 41), Color3.fromRGB(255, 239, 105) },
		Rate = 9,
		Size = 0.35,
		Rise = 1.5,
		Light = 9,
	},
	{
		Id = "WindAurora",
		Name = "Voile boréal",
		Icon = "🌠",
		Description = "Pack Vent · débloquée au niveau 19",
		RequiredLevel = 19,
		Wind = "aurora",
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(120, 72, 255), Color3.fromRGB(255, 94, 222), Color3.fromRGB(84, 255, 212) },
		Rate = 10,
		Size = 0.35,
		Rise = 1.5,
		Light = 9,
	},
	{
		Id = "WindEclipse",
		Name = "Éclipse prismatique",
		Icon = "🔮",
		Description = "Pack Vent · débloquée au niveau 27",
		RequiredLevel = 27,
		Wind = "eclipse",
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(155, 81, 255), Color3.fromRGB(255, 67, 168), Color3.fromRGB(255, 208, 88), Color3.fromRGB(71, 255, 226) },
		Rate = 13,
		Size = 0.35,
		Rise = 1.5,
		Light = 11,
	},
	{
		Id = "AuraShadow",
		Name = "Ombre",
		Icon = "🌑",
		Description = "Aura de boutique",
		Cost = 120_000,
		Texture = "Smoke",
		Colors = { Color3.fromRGB(90, 40, 140), Color3.fromRGB(20, 10, 30) },
		Rate = 20,
		Size = 1.6,
		Rise = 2,
		Light = 0,
	},
	{
		Id = "AuraRainbow",
		Name = "Prisme",
		Icon = "🌈",
		Description = "Aura de boutique",
		Cost = 400_000,
		Texture = "Sparkle",
		Colors = {
			Color3.fromRGB(255, 70, 70),
			Color3.fromRGB(255, 200, 60),
			Color3.fromRGB(90, 230, 110),
			Color3.fromRGB(70, 170, 255),
			Color3.fromRGB(190, 90, 255),
		},
		Rate = 50,
		Size = 0.8,
		Rise = 3,
		Spin = 120,
		Light = 9,
	},

	-----------------------------------------------------------------
	-- AURAS FANTASY (modélisées dans Blender : blender/fantasy/auras_fantasy.py)
	-----------------------------------------------------------------
	-- Chaque aura a plusieurs couches (Layers), une MeshPart par couche.
	-- La taille et la position de chaque couche sont générées par Blender
	-- (Shared/Fantasy/AuraShapes) : ici on ne règle que le style.
	--   Name         : nom de la couche = nom de la MeshPart du .fbx
	--   Color        : couleur ; Material : "Neon" par défaut
	--   Transparency : 0 = opaque
	--   Spin         : rotation en degrés / seconde (négatif = sens inverse)
	--   Bob          : oscillation verticale (studs)
	--   Tilt         : inclinaison en degrés
	--   Flicker      : scintillement d'éclair (0 à 1)
	--   Pulse        : la transparence respire (0 à 1)
	--   Flap         : battement d'aile en degrés
	-- BossDrop : l'aura est offerte à ceux qui frappent ce boss quand il
	-- est vaincu (voir Shared/Fantasy/FantasyBosses). Cost : en boutique.
	-- Tant que les .fbx ne sont pas importés dans Studio, chaque couche
	-- est remplacée par une forme de secours en Parts.
	{
		Id = "AuraInferno",
		Name = "Flammes infernales",
		Icon = "🔥",
		Description = "Butin du dragon Ignarok",
		BossDrop = "Ignarok",
		Texture = "Fire",
		Colors = { Color3.fromRGB(255, 235, 140), Color3.fromRGB(255, 120, 25), Color3.fromRGB(170, 20, 10) },
		Rate = 45,
		Size = 1.2,
		Rise = 7,
		Light = 16,
		Smoke = Color3.fromRGB(60, 30, 25),
		Layers = {
			{ Name = "AuraInferno_Flames", Color = Color3.fromRGB(255, 120, 25), Transparency = 0.15, Spin = 70, Pulse = 0.25 },
			{ Name = "AuraInferno_Core", Color = Color3.fromRGB(255, 225, 110), Transparency = 0.1, Spin = -110 },
			{ Name = "AuraInferno_Embers", Color = Color3.fromRGB(255, 70, 20), Spin = 35, Bob = 0.3 },
		},
	},
	{
		Id = "AuraAbyss",
		Name = "Ombres de l'abîme",
		Icon = "🕳️",
		Description = "Butin du démon Malgrath",
		BossDrop = "Malgrath",
		Texture = "Smoke",
		Colors = { Color3.fromRGB(120, 50, 190), Color3.fromRGB(20, 8, 34) },
		Rate = 26,
		Size = 1.7,
		Rise = 2,
		Light = 8,
		Layers = {
			{ Name = "AuraAbyss_Tendrils", Material = "SmoothPlastic", Color = Color3.fromRGB(38, 22, 58), Spin = 22 },
			{ Name = "AuraAbyss_Thorns", Material = "SmoothPlastic", Color = Color3.fromRGB(20, 12, 30), Spin = -65, Bob = 0.25, Tilt = Vector3.new(8, 0, 0) },
			{ Name = "AuraAbyss_Eyes", Color = Color3.fromRGB(190, 70, 255), Spin = 48, Bob = 0.35, Pulse = 0.5 },
		},
	},
	{
		Id = "AuraArcane",
		Name = "Cercle arcanique",
		Icon = "🔮",
		Description = "Butin du golem Runark",
		BossDrop = "Runark",
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 120, 255), Color3.fromRGB(90, 200, 255) },
		Rate = 34,
		Size = 0.6,
		Rise = 3,
		Spin = 140,
		Light = 14,
		Layers = {
			{ Name = "AuraArcane_Circle", Color = Color3.fromRGB(190, 120, 255), Transparency = 0.1, Spin = 28 },
			{ Name = "AuraArcane_Orbit", Color = Color3.fromRGB(120, 200, 255), Spin = -80, Bob = 0.3, Tilt = Vector3.new(14, 0, 8) },
			{ Name = "AuraArcane_Sigil", Color = Color3.fromRGB(255, 215, 130), Spin = 120, Bob = 0.2 },
		},
	},
	{
		Id = "AuraGlacier",
		Name = "Givre éternel",
		Icon = "🧊",
		Description = "Aura fantasy de boutique",
		Cost = 250_000,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 225, 255), Color3.fromRGB(70, 140, 255) },
		Rate = 34,
		Size = 0.7,
		Rise = -1.5,
		Light = 12,
		Layers = {
			{ Name = "AuraGlacier_Shards", Material = "Glass", Color = Color3.fromRGB(150, 225, 255), Transparency = 0.25, Spin = 55, Bob = 0.4 },
			{ Name = "AuraGlacier_Snowflake", Color = Color3.fromRGB(215, 245, 255), Transparency = 0.1, Spin = -24 },
			{ Name = "AuraGlacier_Crown", Material = "Glass", Color = Color3.fromRGB(190, 240, 255), Transparency = 0.15, Spin = 40, Bob = 0.15 },
		},
	},
	{
		Id = "AuraTempest",
		Name = "Tempête de foudre",
		Icon = "🌩️",
		Description = "Aura fantasy de boutique",
		Cost = 600_000,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 255, 190), Color3.fromRGB(150, 215, 255) },
		Rate = 70,
		Size = 0.6,
		Rise = 9,
		Light = 16,
		Smoke = Color3.fromRGB(60, 70, 100),
		Layers = {
			{ Name = "AuraTempest_Cage", Color = Color3.fromRGB(150, 215, 255), Spin = 200, Flicker = 0.85 },
			{ Name = "AuraTempest_Ring", Color = Color3.fromRGB(255, 250, 170), Spin = -260, Flicker = 0.6, Tilt = Vector3.new(10, 0, 6) },
			{ Name = "AuraTempest_Orbs", Color = Color3.fromRGB(235, 245, 255), Spin = 150, Bob = 0.5 },
		},
	},
	{
		Id = "AuraSeraph",
		Name = "Ailes de séraphin",
		Icon = "🪽",
		Description = "Aura fantasy de boutique",
		Cost = 1_500_000,
		Texture = "Sparkle",
		Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 235, 160) },
		Rate = 24,
		Size = 0.55,
		Rise = 1.5,
		Light = 16,
		Layers = {
			{ Name = "AuraSeraph_WingL", Color = Color3.fromRGB(255, 240, 190), Transparency = 0.1, Flap = 14, Bob = 0.12 },
			{ Name = "AuraSeraph_WingR", Color = Color3.fromRGB(255, 240, 190), Transparency = 0.1, Flap = 14, Bob = 0.12 },
			{ Name = "AuraSeraph_Halo", Color = Color3.fromRGB(255, 225, 120), Spin = 50, Bob = 0.15, Tilt = Vector3.new(8, 0, 0) },
		},
	},
}

---------------------------------------------------------------------
-- PARCOURS DE GÉANTS (zones où il faut une taille minimale)
---------------------------------------------------------------------

-- Au sud-est de la map : des blocs en hauteur séparés par de grands
-- vides. Le vide est calculé à partir de la physique du saut (vitesse
-- de marche × temps en l'air, + la largeur du corps) au niveau requis :
-- un joueur plus petit ne peut physiquement pas le franchir.
-- En plus, une barrière à l'entrée ne laisse passer que les joueurs
-- assez grands (le client la rend traversable, voir SizeGates.client.lua).
-- Au bout : un panneau "FÉLICITATIONS" et des pièces à ramasser
-- (FinishCoins pièces de valeur FinishPickupValue, comme les pièces au
-- sol des zones : elles réapparaissent et l'Aimant / le Vortex marchent).
-- Seuls les joueurs assez grands peuvent les ramasser.
Config.SizeCourses = {
	Direction = Vector3.new(1, 0, 1).Unit, -- sud-est
	Distance = 85, -- distance hub -> barrière d'entrée (l'escalier est avant)
	Spacing = 30, -- écart entre deux parcours côte à côte
	Height = 24, -- hauteur des blocs (au-dessus du sol)
	-- Fraction du saut maximum au niveau requis (1 = il faut un saut
	-- parfait, 0.9 = 10 % de marge pour que ce soit faisable).
	GapFactor = 0.9,
	Courses = {
		{
			Name = "Petit Gap",
			RequiredLevel = 4, -- taille x1.45
			Blocks = 4,
			BlockSize = 10,
			FinishCoins = 6,
			FinishPickupValue = 4,
			Color = Color3.fromRGB(110, 220, 90),
		},
		{
			Name = "Grand Gap",
			RequiredLevel = 11, -- taille x2.50
			Blocks = 3,
			BlockSize = 13,
			FinishCoins = 6,
			FinishPickupValue = 8,
			Color = Color3.fromRGB(255, 150, 40),
		},
		{
			Name = "Gouffre des Titans",
			RequiredLevel = 17, -- taille x3.40
			Blocks = 2,
			BlockSize = 16,
			FinishCoins = 6,
			FinishPickupValue = 14,
			Color = Color3.fromRGB(190, 90, 255),
		},
	},
}

---------------------------------------------------------------------
-- PIÈCES À RAMASSER (cible de l'Aimant)
---------------------------------------------------------------------

Config.CoinPickups = {
	BaseValue = 5, -- × PickupValue de la zone × multiplicateurs du joueur
	PerArea = 12, -- pièces présentes en même temps dans le hub et dans chaque zone
	RespawnTime = 8, -- secondes avant qu'une pièce ramassée réapparaisse
	HoverHeight = 3, -- hauteur au-dessus du sol
	HubPickupValue = 1,
}

---------------------------------------------------------------------
-- RÉCOMPENSES JOURNALIÈRES
---------------------------------------------------------------------

-- Une récompense par jour (jour UTC). Se connecter des jours consécutifs
-- fait monter le multiplicateur, jusqu'à x7 au 7e jour (puis reste à x7).
-- Rater un jour remet la série à 1.
-- Montant = BaseMinutes × revenu estimé par minute à ton niveau × multiplicateur,
-- donc la récompense reste intéressante quel que soit le niveau.
Config.DailyReward = {
	BaseMinutes = 3,
	StreakMultipliers = { 1, 2, 3, 4, 5, 6, 7 },
	MinReward = 100,
	SecondsPerDay = 86_400,
}

---------------------------------------------------------------------
-- REBIRTH (renaissance)
---------------------------------------------------------------------

-- Dès le niveau 20, le joueur peut renaître (il peut aussi continuer
-- jusqu'au niveau 30 avant) : niveau, XP, taille, pièces
-- et améliorations repartent à zéro, mais chaque rebirth donne un
-- multiplicateur permanent x1.25 sur tous les gains (cumulatif :
-- 1 rebirth = x1.25, 2 = x1.56, 3 = x1.95, ...).
Config.Rebirth = {
	RequiredLevel = 20,
	MultiplierPerRebirth = 1.25,
	KeepUpgrades = false, -- true = garde les améliorations de la boutique
}

---------------------------------------------------------------------
-- ZONES DE LA MAP (utilisées par MapBuilder, le client et les pièces)
---------------------------------------------------------------------

-- Chaque zone possède des jump pads de plus en plus puissants,
-- débloqués à partir d'un certain niveau.
Config.Zones = {
	{
		Name = "Prairie",
		Label = "Zone Prairie",
		RequiredLevel = 1,
		PadBoost = 85, -- vitesse verticale donnée par le pad (≈18 studs)
		PickupValue = 1,
		Color = Color3.fromRGB(110, 220, 90),
		Direction = Vector3.new(0, 0, -1), -- nord
	},
	{
		Name = "Nuages",
		Label = "Zone Nuages",
		RequiredLevel = 4,
		PadBoost = 140, -- ≈50 studs
		PickupValue = 3,
		Color = Color3.fromRGB(120, 200, 255),
		Direction = Vector3.new(1, 0, 0), -- est
	},
	{
		Name = "Volcan",
		Label = "Zone Volcan",
		RequiredLevel = 9,
		PadBoost = 200, -- ≈102 studs
		PickupValue = 6,
		Color = Color3.fromRGB(255, 120, 40),
		Direction = Vector3.new(0, 0, 1), -- sud
	},
	{
		Name = "Cosmos",
		Label = "Zone Cosmos",
		RequiredLevel = 14,
		PadBoost = 270, -- ≈186 studs
		PickupValue = 10,
		Color = Color3.fromRGB(190, 90, 255),
		Direction = Vector3.new(-1, 0, 0), -- ouest
	},
}

-- ÎLES CÉLESTES : 3 zones de saut flottantes pour les niveaux 22, 25, 28.
-- Elles sont dans le ciel, au-dessus des diagonales libres de la map
-- (pas de place au sol : étang au nord-est, parcours de géants au
-- sud-est, grotte au sud-ouest). On y monte par un PORTAIL posé dans
-- le hub (Modules/Map/SkyIslands.lua) ; pour redescendre, portail
-- retour sur l'île, ou on saute dans le vide (pas de dégâts de chute).
--   Direction / Distance : position au-dessus de la map (depuis le hub)
--   Height               : hauteur du dessus de l'île
--   Radius               : rayon de la plateforme
--   PadBoost, PickupValue: comme les zones au sol
Config.SkyZones = {
	{
		Name = "Aurore",
		Label = "Île Aurore",
		RequiredLevel = 22,
		PadBoost = 340, -- ≈295 studs
		PickupValue = 15,
		Color = Color3.fromRGB(80, 255, 190),
		Direction = Vector3.new(-1, 0, -1).Unit, -- nord-ouest
		Distance = 120,
		Height = 90,
		Radius = 30,
	},
	{
		Name = "Tempete",
		Label = "Île Tempête",
		RequiredLevel = 25,
		PadBoost = 430, -- ≈470 studs
		PickupValue = 22,
		Color = Color3.fromRGB(255, 225, 70),
		Direction = Vector3.new(1, 0, -1).Unit, -- nord-est (au-dessus de l'étang)
		Distance = 130,
		Height = 130,
		Radius = 30,
	},
	{
		Name = "Olympe",
		Label = "Mont Olympe",
		RequiredLevel = 28,
		PadBoost = 520, -- ≈690 studs
		PickupValue = 30,
		Color = Color3.fromRGB(255, 255, 255),
		Direction = Vector3.new(-1, 0, 1).Unit, -- sud-ouest (devant la grotte)
		Distance = 140,
		Height = 170,
		Radius = 30,
	},
}

-- Portails du hub vers les îles (un par île, sur la diagonale de l'île).
Config.SkyPortals = {
	HubDistance = 33, -- distance hub -> portail (juste derrière les spawns)
	Cooldown = 2, -- secondes entre deux téléportations
}

-- Dimensions générales de la map (en studs), partagées par MapBuilder,
-- les modules de décor et les scripts client.
Config.Map = {
	HubRadius = 45, -- rayon de la place centrale
	ZoneDistance = 160, -- distance hub -> centre d'une zone
	ZoneRadius = 42, -- rayon de la plateforme d'une zone
	WorldHalf = 380, -- demi-largeur du sol
	GroundY = 0, -- hauteur du sol
	PondCenter = Vector3.new(95, 0, -95), -- étang, entre la Prairie et les Nuages
}

---------------------------------------------------------------------
-- ZONE SECRÈTE : la Grotte de Cristal
---------------------------------------------------------------------

-- Vallée cachée au sud-ouest, entourée de falaises. On y entre par un
-- tunnel derrière une cascade. La barrière ne s'ouvre qu'au niveau 5.
Config.SecretZone = {
	Name = "Cristal",
	Label = "Grotte de Cristal",
	RequiredLevel = 5,
	PadBoost = 230, -- entre le Volcan (200) et le Cosmos (270)
	Color = Color3.fromRGB(80, 255, 220),
	Direction = Vector3.new(-1, 0, 1).Unit, -- sud-ouest
	Distance = 255, -- distance hub -> centre de la vallée
	Radius = 34, -- rayon de la vallée (intérieur des falaises)
	CliffThickness = 14,
	CliffHeight = 60,
}

---------------------------------------------------------------------
-- CYCLE JOUR / NUIT ET MÉTÉO
---------------------------------------------------------------------

Config.DayNight = {
	DayLengthSeconds = 600, -- une journée complète (24 h) dure 10 minutes
	StartClockTime = 9, -- heure au lancement du serveur
	NightStart = 18.6, -- les lumières s'allument
	NightEnd = 5.6, -- les lumières s'éteignent
}

Config.Weather = {
	MinClearTime = 150, -- secondes de beau temps minimum entre deux pluies
	MaxClearTime = 320,
	RainChance = 0.45, -- chance qu'il pleuve à chaque tirage
	MinRainTime = 60,
	MaxRainTime = 150,
}

---------------------------------------------------------------------
-- SONS D'AMBIANCE
---------------------------------------------------------------------

-- Colle ici les IDs de sons trouvés dans la Toolbox de Studio
-- (onglet Audio, cherche "birds", "wind", "lava", "space ambience"...).
-- Format : "rbxassetid://123456789". Un ID vide = son muet, le jeu
-- marche quand même. Les sons publiés par le compte "Roblox" sont
-- utilisables dans tous les jeux.
Config.Sounds = {
	Birds = "", -- oiseaux (hub, le jour)
	Crickets = "", -- grillons (hub, la nuit)
	Wind = "", -- vent léger (partout)
	StrongWind = "", -- vent fort (zone Nuages)
	Fountain = "", -- eau qui coule (fontaine du hub)
	Waterfall = "", -- cascade (entrée de la zone secrète)
	Frogs = "", -- grenouilles (étang, la nuit)
	VolcanoRumble = "", -- grondement (zone Volcan)
	LavaBubbles = "", -- lave qui bouillonne (zone Volcan)
	Space = "", -- nappe spatiale (zone Cosmos)
	Crystal = "", -- carillon mystique (zone secrète)
	Rain = "", -- pluie (joué côté client quand il pleut)
}

---------------------------------------------------------------------
-- EFFETS SONORES DU JEU (joués par GameSounds.client.lua)
---------------------------------------------------------------------

-- Par défaut on utilise des sons "rbxasset://" : ils sont livrés avec
-- le client Roblox lui-même, donc ils marchent dans tous les jeux sans
-- rien importer ni risquer un son privé/supprimé.
-- Pour un son plus joli, colle un ID de la Toolbox ("rbxassetid://...").
--   Speed  = vitesse de lecture (1 = normal, 2 = une octave plus aigu)
--   Volume = 0 à 1 (environ)
Config.SFX = {
	Jump = { Id = "rbxasset://sounds/swoosh.wav", Volume = 0.35, Speed = 1.15 },
	PadLaunch = { Id = "rbxasset://sounds/swoosh.wav", Volume = 0.7, Speed = 0.7 },
	Coin = { Id = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.3, Speed = 1.7 },
	Pickup = { Id = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.25, Speed = 2.1 },
	Purchase = { Id = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.45, Speed = 1.2 },
	Error = { Id = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.35, Speed = 0.55 },
	-- Level up : si Id est vide, on joue une petite fanfare de 4 notes
	-- (le ping ci-dessus à 4 hauteurs : do-mi-sol-do).
	LevelUp = { Id = "", Volume = 0.55, Speed = 1 },
	FanfareNote = { Id = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.5, Speed = 1 },
	FanfareSpeeds = { 1, 1.26, 1.5, 2 },
	-- Arrivée d'un parcours de géant (panneau FÉLICITATIONS)
	CourseFinish = { Id = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.6, Speed = 0.9 },
	-- Double saut, aspiration du Vortex, portail des îles célestes
	DoubleJump = { Id = "rbxasset://sounds/swoosh.wav", Volume = 0.4, Speed = 1.5 },
	Vortex = { Id = "rbxasset://sounds/swoosh.wav", Volume = 0.6, Speed = 0.45 },
	Portal = { Id = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.5, Speed = 0.7 },
}

-- Musique de fond (boucle, non positionnelle). Roblox ne livre AUCUNE
-- musique avec le client : colle ici un ID de musique de la Toolbox
-- (Toolbox > Audio > Musique, filtre créateur "Roblox" = libre de droits
-- pour tous les jeux). Vide = pas de musique. Touche M pour couper.
Config.Music = {
	Id = "",
	Volume = 0.25,
}

---------------------------------------------------------------------
-- MODÈLE ÉCONOMIQUE (estimations utilisées pour la récompense journalière)
---------------------------------------------------------------------

-- Hypothèses du joueur "moyen" (voir ECONOMY_DESIGN.md) :
-- il enchaîne les pads de la meilleure zone débloquée et ramasse
-- quelques pièces au passage.
Config.EconomyModel = {
	PadOverheadSeconds = 3, -- temps pour revenir sur un pad après l'atterrissage
	PickupsPerMinute = 2, -- sans aimant
}

---------------------------------------------------------------------
-- SAUVEGARDE
---------------------------------------------------------------------

-- (on garde v1 : les nouveaux champs sont ajoutés automatiquement aux
-- anciennes sauvegardes par reconcile() dans PlayerData.lua)
Config.DataStoreName = "JumpSimulator_PlayerData_v1"
Config.AutoSaveInterval = 120 -- secondes

---------------------------------------------------------------------
-- STREAKS (séries de sauts)
---------------------------------------------------------------------

-- Une série continue si le joueur redécolle moins de WindowSeconds
-- après avoir atterri. Le temps passé en l'air ne compte pas, donc
-- un gros saut de pad de 3 s ne casse pas la série.
Config.Streak = {
	WindowSeconds = 3,
	-- Paliers : à partir de Count sauts enchaînés, multiplicateur Mult.
	-- (doivent être triés par Count croissant)
	Tiers = {
		{ Count = 3, Mult = 1.5, Color = Color3.fromRGB(120, 230, 255) },
		{ Count = 6, Mult = 2, Color = Color3.fromRGB(120, 255, 140) },
		{ Count = 10, Mult = 3, Color = Color3.fromRGB(255, 215, 60) },
		{ Count = 20, Mult = 4, Color = Color3.fromRGB(255, 120, 40) },
		{ Count = 35, Mult = 5, Color = Color3.fromRGB(220, 100, 255) },
	},
}

---------------------------------------------------------------------
-- DÉFIS QUOTIDIENS
---------------------------------------------------------------------

-- 3 défis tirés au hasard chaque jour (minuit UTC = 1 h du matin à
-- Paris l'hiver). Les objectifs sont adaptés au niveau du joueur au
-- moment du tirage, pour rester faisables mais pas trop faciles.
Config.DailyChallenges = {
	Count = 3,
	-- Kind : type de défi (voir DailyChallenges.lua)
	-- Base : objectif au niveau 1 ; PerLevel : ajout par niveau
	-- Reward : fraction de l'XP du niveau suivant donnée en pièces
	Pool = {
		{ Kind = "Jumps", Text = "Saute %d fois", Base = 40, PerLevel = 10, Reward = 0.25 },
		{ Kind = "Height", Text = "Atteins %d studs en un saut", Base = 25, PerLevel = 18, Reward = 0.35 },
		{ Kind = "Coins", Text = "Gagne %s pièces en sautant", Base = 150, PerLevel = 0, Reward = 0.3 },
		{ Kind = "Streak", Text = "Fais une série de %d sauts", Base = 6, PerLevel = 1.5, Reward = 0.3 },
		{ Kind = "BigJumps", Text = "Fais %d sauts de plus de 20 studs", Base = 10, PerLevel = 3, Reward = 0.3 },
		{ Kind = "PlayTime", Text = "Joue %d minutes", Base = 10, PerLevel = 1, Reward = 0.2 },
	},
	BigJumpHeight = 20, -- seuil du défi "BigJumps"
	MinReward = 50,
}

---------------------------------------------------------------------
-- CLASSEMENT GLOBAL (OrderedDataStore)
---------------------------------------------------------------------

Config.Leaderboard = {
	HeightStoreName = "JumpSimulator_BestHeight_v1",
	CoinsStoreName = "JumpSimulator_TotalCoins_v1",
	Size = 10,
	-- Lecture du top mondial (coûteux en quota : pas trop souvent)
	FetchInterval = 60,
	-- Écriture des scores des joueurs présents
	WriteInterval = 60,
	-- Envoi aux clients du top fusionné avec les scores en direct du serveur
	BroadcastInterval = 3,
}

---------------------------------------------------------------------
-- EFFETS VISUELS DE SAUT
---------------------------------------------------------------------

-- Les particules s'allument quand le joueur dépasse MinHeight studs
-- au-dessus de son point de décollage. Plus il monte, plus elles changent.
Config.JumpEffects = {
	MinHeight = 12,
	Tiers = {
		{ Height = 12, Rate = 15, Color = Color3.fromRGB(255, 255, 255), Name = "Brise" },
		{ Height = 40, Rate = 30, Color = Color3.fromRGB(120, 220, 255), Name = "Nuage" },
		{ Height = 100, Rate = 50, Color = Color3.fromRGB(255, 215, 60), Name = "Or" },
		{ Height = 200, Rate = 70, Color = Color3.fromRGB(255, 110, 40), Name = "Feu" },
		{ Height = 300, Rate = 90, Color = Color3.fromRGB(200, 90, 255), Name = "Cosmos" },
	},
	-- Explosion de particules à l'atterrissage d'un saut d'au moins :
	LandingBurstHeight = 40,
}

---------------------------------------------------------------------
-- FONCTIONS UTILITAIRES (pures, utilisables partout)
---------------------------------------------------------------------

-- Multiplicateur de série pour un nombre de sauts enchaînés.
-- Renvoie (multiplicateur, palier ou nil).
function Config.GetStreakMultiplier(streak: number): (number, any)
	local mult, tier = 1, nil
	for _, t in Config.Streak.Tiers do
		if streak >= t.Count then
			mult, tier = t.Mult, t
		end
	end
	return mult, tier
end

-- Palier d'effet visuel pour une hauteur (nil sous le minimum).
function Config.GetEffectTier(height: number): any
	local found = nil
	for _, t in Config.JumpEffects.Tiers do
		if height >= t.Height then
			found = t
		end
	end
	return found
end

-- Formate une durée en secondes : 3725 -> "1 h 02 min"
function Config.FormatDuration(seconds: number): string
	seconds = math.floor(seconds)
	local h = seconds // 3600
	local m = (seconds % 3600) // 60
	if h > 0 then
		return string.format("%d h %02d min", h, m)
	elseif m > 0 then
		return string.format("%d min %02d s", m, seconds % 60)
	end
	return seconds .. " s"
end

-- Niveau correspondant à une quantité d'XP.
function Config.GetLevelFromXP(xp: number): number
	local level = 1
	for lvl = 1, Config.MaxLevel do
		if xp >= Config.LevelThresholds[lvl] then
			level = lvl
		else
			break
		end
	end
	return level
end

-- Échelle du personnage pour un niveau donné.
function Config.GetScaleForLevel(level: number): number
	return math.min(Config.BaseScale + (level - 1) * Config.ScalePerLevel, Config.MaxScale)
end

-- Multiplicateur permanent donné par les rebirths.
function Config.GetRebirthMultiplier(rebirths: number): number
	return Config.Rebirth.MultiplierPerRebirth ^ (rebirths or 0)
end

-- Multiplicateur de pièces total (niveau × rebirths).
function Config.GetCoinMultiplier(level: number, rebirths: number?): number
	return (1 + (level - 1) * Config.CoinMultiplierPerLevel) * Config.GetRebirthMultiplier(rebirths or 0)
end

-- Effet actuel d'une amélioration (ex : GetUpgradeValue("Spring", 2) -> 1.20).
function Config.GetUpgradeValue(upgradeId: string, upgradeLevel: number): number
	local upgrade = Config.Upgrades[upgradeId]
	local tier = upgrade and upgrade.Levels[upgradeLevel]
	return tier and tier.Value or Config.UpgradeDefaults[upgradeId]
end

-- Prix du prochain niveau d'une amélioration (nil si déjà au max).
function Config.GetUpgradeCost(upgradeId: string, currentLevel: number): number?
	local upgrade = Config.Upgrades[upgradeId]
	local tier = upgrade and upgrade.Levels[currentLevel + 1]
	return tier and tier.Cost or nil
end

function Config.GetUpgradeMaxLevel(upgradeId: string): number
	local upgrade = Config.Upgrades[upgradeId]
	return upgrade and #upgrade.Levels or 0
end

-- JumpPower final selon le niveau et le niveau de Ressorts.
function Config.GetJumpPower(level: number, springLevel: number): number
	return Config.BaseJumpPower
		* (1 + (level - 1) * Config.JumpPowerBonusPerLevel)
		* Config.GetUpgradeValue("Spring", springLevel)
end

-- WalkSpeed final selon le niveau et le niveau de Vitesse.
function Config.GetWalkSpeed(level: number, speedLevel: number?): number
	return Config.BaseWalkSpeed
		* (1 + (level - 1) * Config.WalkSpeedBonusPerLevel)
		* Config.GetUpgradeValue("Speed", speedLevel or 0)
end

-- Meilleure zone débloquée à ce niveau (îles célestes comprises).
function Config.GetBestZone(level: number)
	local best = Config.Zones[1]
	for _, list in { Config.Zones, Config.SkyZones } do
		for _, zone in list do
			if level >= zone.RequiredLevel and zone.RequiredLevel >= best.RequiredLevel then
				best = zone
			end
		end
	end
	return best
end

-- Centre du dessus d'une île céleste.
function Config.GetSkyZoneCenter(zone): Vector3
	return zone.Direction * zone.Distance + Vector3.new(0, Config.Map.GroundY + zone.Height, 0)
end

-- Zone (au sol ou île céleste) qui se débloque pile à ce niveau, ou nil.
function Config.GetZoneUnlockedAt(level: number)
	for _, list in { Config.Zones, Config.SkyZones } do
		for _, zone in list do
			if zone.RequiredLevel == level then
				return zone
			end
		end
	end
	return nil
end

-- Revenu estimé (pièces / minute) d'un joueur moyen sans amélioration.
-- Sert à calibrer la récompense journalière.
function Config.EstimateCoinsPerMinute(level: number, rebirths: number?): number
	local zone = Config.GetBestZone(level)
	local mult = Config.GetCoinMultiplier(level, rebirths)
	local gravity = 196.2
	local height = zone.PadBoost ^ 2 / (2 * gravity)
	local airTime = 2 * zone.PadBoost / gravity
	local jumpsPerMinute = 60 / (airTime + Config.EconomyModel.PadOverheadSeconds)
	local padCoins = jumpsPerMinute * math.max(1, math.floor(height * Config.CoinsPerStud * mult))
	local pickupCoins = Config.EconomyModel.PickupsPerMinute * Config.CoinPickups.BaseValue * zone.PickupValue * mult
	return padCoins + pickupCoins
end

-- Arrondi "joli" à 2 chiffres significatifs (12 345 -> 12 000).
function Config.RoundNice(n: number): number
	if n < 100 then
		return math.floor(n / 5 + 0.5) * 5
	end
	local magnitude = 10 ^ (math.floor(math.log10(n)) - 1)
	return math.floor(n / magnitude + 0.5) * magnitude
end

-- Multiplicateur journalier pour une série de N jours (1 = premier jour).
function Config.GetDailyMultiplier(streak: number): number
	local list = Config.DailyReward.StreakMultipliers
	return list[math.clamp(streak, 1, #list)]
end

-- Montant de la récompense journalière.
function Config.GetDailyReward(level: number, rebirths: number, streak: number): number
	local base = Config.DailyReward.BaseMinutes * Config.EstimateCoinsPerMinute(level, rebirths)
	local amount = base * Config.GetDailyMultiplier(streak)
	return math.max(Config.DailyReward.MinReward, Config.RoundNice(amount))
end

-- Numéro du jour (UTC) pour un timestamp os.time().
-- (timestamp facultatif : os.time() par défaut ; change à minuit UTC)
function Config.GetDayNumber(timestamp: number?): number
	return math.floor((timestamp or os.time()) / Config.DailyReward.SecondsPerDay)
end

-- Cosmétique par Id (nil si inconnu).
function Config.GetCosmetic(id: string)
	for _, item in Config.Cosmetics do
		if item.Id == id then
			return item
		end
	end
	return nil
end

-- Aura par Id (nil si inconnue).
function Config.GetAura(id: string)
	for _, aura in Config.Auras do
		if aura.Id == id then
			return aura
		end
	end
	return nil
end

-- Distance horizontale max d'un saut sur le plat, sans amélioration :
-- vitesse de marche × temps en l'air (2 × JumpPower / gravité),
-- + la largeur du corps (on décolle du bord et on atterrit du bout du pied).
function Config.GetJumpReach(level: number): number
	local gravity = 196.2
	local airTime = 2 * Config.GetJumpPower(level, 0) / gravity
	return Config.GetWalkSpeed(level, 0) * airTime + Config.GetScaleForLevel(level)
end

-- Vide entre deux blocs d'un parcours de géant (bord à bord, en studs).
function Config.GetCourseGap(course): number
	return Config.GetJumpReach(course.RequiredLevel) * Config.SizeCourses.GapFactor
end

-- Formate un grand nombre : 1234567 -> "1.23M"
function Config.FormatNumber(n: number): string
	if n >= 1e12 then
		return string.format("%.2fT", n / 1e12)
	elseif n >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.2fM", n / 1e6)
	elseif n >= 1e4 then
		return string.format("%.1fK", n / 1e3)
	end
	return tostring(math.floor(n))
end

return Config
