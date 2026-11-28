--[[
	SkyWorldConfig.lua  (ModuleScript partagé serveur + client)

	Réglages du 2e monde : le ROYAUME CÉLESTE, une mer de nuages qui
	flotte très haut au-dessus de la map (hors de portée des sauts du
	monde 1). On y entre par le portail violet du hub (diagonale
	sud-est).

	Ici (et pas dans Config.lua) pour ne pas entrer en conflit avec les
	autres modifs de Config : tout le monde 2 se règle dans ce fichier.
]]

local SkyWorldConfig = {}

-- Centre de la mer de nuages (dessus du sol de nuages).
-- Le saut le plus haut du monde 1 (Olympe + Ressorts 4) monte vers
-- y ≈ 1 200 : à 1 600 on ne peut pas y arriver en sautant.
SkyWorldConfig.Center = Vector3.new(0, 1600, 0)
SkyWorldConfig.SeaRadius = 230 -- rayon de la mer de nuages (sol)
SkyWorldConfig.PlazaRadius = 30 -- place centrale (arrivée)

-- Niveau pour passer le portail du hub.
SkyWorldConfig.RequiredLevel = 10

-- Multiplicateur de pièces tant qu'on est dans le monde (sauts,
-- pièces ramassées, éclats). Appliqué par PlayerData.GetCoinMultiplier
-- via l'attribut joueur "WorldCoinMultiplier" posé par le serveur.
SkyWorldConfig.CoinMultiplier = 2

-- Portail du hub : diagonale sud-est, à la même distance que les
-- portails des îles célestes (Config.SkyPortals.HubDistance).
SkyWorldConfig.HubPortalDirection = Vector3.new(1, 0, 1).Unit
-- Arrivée dans le hub au retour (sur la place, à côté du portail).
SkyWorldConfig.HubReturnPoint = Vector3.new(22, 1.2, 0) -- côté est (nord, ouest, sud = retours des îles)

-- Couleurs d'ambiance (violet / bleu)
SkyWorldConfig.Colors = {
	Violet = Color3.fromRGB(170, 110, 255),
	Blue = Color3.fromRGB(110, 170, 255),
	Pink = Color3.fromRGB(255, 150, 230),
	Cyan = Color3.fromRGB(110, 240, 255),
	Cloud = Color3.fromRGB(240, 236, 255),
	CloudShade = Color3.fromRGB(205, 195, 245),
}

-- Îles flottantes au-dessus de la mer de nuages. On y va par les
-- petits portails de la place (vérification du niveau côté serveur).
--   Angle    : direction depuis la place (degrés, 0 = est)
--   Distance : distance depuis le centre
--   Height   : hauteur du plateau au-dessus de la mer
--   PadBoost : vitesse des 3 jump pads de l'île (h ≈ v² / 392)
--   ShardMultiplier : valeur des éclats d'étoile de l'île
SkyWorldConfig.Islands = {
	{
		Name = "Brume",
		Label = "Île de Brume",
		RequiredLevel = 10,
		PadBoost = 300, -- ≈ 230 studs
		Color = Color3.fromRGB(150, 200, 255),
		Floor = Enum.Material.Glacier,
		Angle = 0,
		Distance = 125,
		Height = 45,
		Radius = 26,
		ShardMultiplier = 2,
	},
	{
		Name = "Amethyste",
		Label = "Île Améthyste",
		RequiredLevel = 15,
		PadBoost = 380, -- ≈ 370 studs
		Color = Color3.fromRGB(190, 110, 255),
		Floor = Enum.Material.Marble,
		Angle = 90,
		Distance = 130,
		Height = 90,
		Radius = 26,
		ShardMultiplier = 3,
	},
	{
		Name = "Aurore",
		Label = "Jardin d'Aurore",
		RequiredLevel = 20,
		PadBoost = 460, -- ≈ 540 studs
		Color = Color3.fromRGB(255, 150, 230),
		Floor = Enum.Material.Pebble,
		Angle = 180,
		Distance = 130,
		Height = 140,
		Radius = 26,
		ShardMultiplier = 4,
	},
	{
		Name = "Zenith",
		Label = "Trône du Zénith",
		RequiredLevel = 25,
		PadBoost = 560, -- ≈ 800 studs
		Color = Color3.fromRGB(110, 240, 255),
		Floor = Enum.Material.Ice,
		Angle = 270,
		Distance = 135,
		Height = 200,
		Radius = 28,
		ShardMultiplier = 6,
	},
}

-- Jump pads posés sur la mer de nuages (accessibles dès l'entrée).
SkyWorldConfig.SeaPad = {
	PadBoost = 240, -- ≈ 147 studs (plus fort que le Cosmos du monde 1)
	RequiredLevel = 10,
	Color = Color3.fromRGB(200, 170, 255),
	Count = 4, -- sur les diagonales, entre les îles
	Distance = 100,
}

-- Nuages rebondissants (petits trampolines, pour le fun et le parcours).
SkyWorldConfig.BounceCloud = {
	PadBoost = 110,
	RequiredLevel = 1,
	Color = Color3.fromRGB(255, 255, 255),
}

-- Parcours de nuages en spirale autour de la place, jusqu'au
-- Sanctuaire des Étoiles (plein d'éclats qui valent cher).
SkyWorldConfig.Parkour = {
	Steps = 26,
	StartRadius = 48,
	RadiusGrowth = 1.2, -- la spirale s'élargit à chaque marche
	StepHeight = 4.2, -- un saut normal monte de ~6,4 studs
	StepSpacing = 14, -- distance entre les centres de deux marches (12 de large)
	SanctuaryRadius = 16,
}

-- Éclats d'étoile à ramasser (pièces bonus, sans XP, comme les défis).
-- Valeur = BaseValue × ShardMultiplier de la zone × multiplicateur du
-- joueur (qui inclut déjà le x2 du monde).
SkyWorldConfig.Shards = {
	BaseValue = 20,
	SeaCount = 18, -- sur la mer de nuages
	PerIsland = 6,
	SanctuaryCount = 8,
	SanctuaryMultiplier = 8,
	RespawnTime = 15,
	PickupRadius = 6, -- × taille du personnage
	HoverHeight = 3.5,
}

-- Classement local (joueurs du serveur, pièces gagnées dans le monde
-- pendant la session).
SkyWorldConfig.Leaderboard = {
	Rows = 8,
	RefreshInterval = 3,
}

-- Le joueur est "dans le monde" s'il est au-dessus de cette hauteur
-- et à moins de PresenceRadius du centre (vérifié par le serveur).
SkyWorldConfig.PresenceMinY = SkyWorldConfig.Center.Y - 120
SkyWorldConfig.PresenceRadius = 450
-- Sous cette hauteur (mais au-dessus de PresenceMinY - 600), un joueur
-- qui est tombé est ramené sur la place.
SkyWorldConfig.FallRescueY = SkyWorldConfig.Center.Y - 60

function SkyWorldConfig.GetIslandTop(island): Vector3
	local a = math.rad(island.Angle)
	return SkyWorldConfig.Center + Vector3.new(math.cos(a) * island.Distance, island.Height, math.sin(a) * island.Distance)
end

function SkyWorldConfig.GetPlazaArrival(): Vector3
	-- Un peu décalé du centre (où flotte le grand cristal)
	return SkyWorldConfig.Center + Vector3.new(0, 1.2, 14)
end

return SkyWorldConfig
