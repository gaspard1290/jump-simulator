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
-- Pad Cosmos + Ressorts 3 + sommet de la spirale ≈ 400 studs.
Config.MaxCreditedHeight = 500

---------------------------------------------------------------------
-- NIVEAUX (20)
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
Config.MaxLevel = #Config.LevelThresholds

-- Bonus de pièces par niveau : niveau 1 = x1, niveau 2 = x1.25 ... niveau 20 = x5.75
Config.CoinMultiplierPerLevel = 0.25

---------------------------------------------------------------------
-- TAILLE DU PERSONNAGE
---------------------------------------------------------------------

-- +15 % de la taille de base par niveau (linéaire), plafonné à x5.
-- Niveau 1 = x1.00, niveau 10 = x2.35, niveau 20 = x3.85.
-- (Linéaire et pas composé : en composé, x5 serait atteint dès le
-- niveau 13 et le joueur ne grandirait plus pendant 7 niveaux.)
Config.BaseScale = 1
Config.ScalePerLevel = 0.15
Config.MaxScale = 5

---------------------------------------------------------------------
-- MOUVEMENT
---------------------------------------------------------------------

Config.BaseJumpPower = 50
Config.BaseWalkSpeed = 16
-- Un personnage plus grand saute un peu plus haut et marche plus vite.
Config.JumpPowerBonusPerLevel = 0.04 -- +4 % par niveau (x1.76 au niveau 20)
Config.WalkSpeedBonusPerLevel = 0.05 -- +5 % par niveau (x1.95 au niveau 20)

---------------------------------------------------------------------
-- BOUTIQUE (achetée avec les pièces)
---------------------------------------------------------------------

-- Chaque amélioration a plusieurs niveaux, achetés dans l'ordre.
-- Value = effet du niveau (multiplicateur ou rayon en studs).
-- Prix calibrés pour ~25 min de jeu chacun (le 1er à ~10 min pour
-- faire découvrir la boutique). Voir ECONOMY_DESIGN.md, section Boutique.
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
		},
	},
}

-- Ordre d'affichage dans la boutique.
Config.ShopOrder = { "Spring", "Speed", "Magnet" }

-- Valeur "sans amélioration" de chaque effet.
Config.UpgradeDefaults = {
	Spring = 1,
	Speed = 1,
	Magnet = 5, -- rayon de base : il faut presque toucher la pièce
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

-- Au niveau 20, le joueur peut renaître : niveau, XP, taille, pièces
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

-- Meilleure zone débloquée à ce niveau.
function Config.GetBestZone(level: number)
	local best = Config.Zones[1]
	for _, zone in Config.Zones do
		if level >= zone.RequiredLevel then
			best = zone
		end
	end
	return best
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
