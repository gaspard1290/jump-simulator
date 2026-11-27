--[[
	CoinSpawner.lua  (ModuleScript serveur)

	Fait apparaître des pièces à ramasser dans le hub et dans chaque
	zone. Elles sont la cible de l'amélioration "Aimant à pièces" :
	plus le rayon est grand, plus on en ramasse en passant.

	Tout est vérifié côté serveur : c'est lui qui mesure la distance
	entre le joueur et la pièce, donc un exploit ne peut pas "aspirer"
	toutes les pièces de la map.

	Les pièces d'une zone verrouillée ne peuvent pas être ramassées
	(elles apparaissent en gris pour le joueur, via le client).

	Où apparaissent les pièces : le hub, les 4 zones au sol, les 3 îles
	célestes, et l'arrivée de chaque parcours de géant (récompense du
	parcours, à la place de l'ancien coffre).

	Vortex à pièces (amélioration de la boutique) : toutes les
	Config.Upgrades.Vortex secondes, le serveur aspire d'un coup toutes
	les pièces disponibles que le joueur a le niveau de ramasser, où
	qu'elles soient sur la map. Là encore c'est le serveur qui décide.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local SizeCourses = require(script.Parent.Map.SizeCourses)

local CoinSpawner = {}

local CHECK_INTERVAL = 0.15
local rng = Random.new()

type Area = {
	Name: string,
	Center: Vector3,
	MinRadius: number,
	MaxRadius: number,
	RequiredLevel: number,
	PickupValue: number,
	Color: Color3,
	Count: number,
}

-- Zones où les pièces apparaissent.
local function buildAreas(): { Area }
	local map = Config.Map
	local areas: { Area } = {
		{
			Name = "Hub",
			Center = Vector3.new(0, map.GroundY, 0),
			MinRadius = 12, -- on évite la fontaine
			MaxRadius = map.HubRadius - 4,
			RequiredLevel = 1,
			PickupValue = Config.CoinPickups.HubPickupValue,
			Color = Color3.fromRGB(255, 215, 60),
			Count = Config.CoinPickups.PerArea,
		},
	}
	for _, zone in Config.Zones do
		table.insert(areas, {
			Name = zone.Name,
			Center = zone.Direction * map.ZoneDistance + Vector3.new(0, map.GroundY, 0),
			MinRadius = 6, -- on évite le mât central
			MaxRadius = map.ZoneRadius - 4,
			RequiredLevel = zone.RequiredLevel,
			PickupValue = zone.PickupValue,
			Color = Color3.fromRGB(255, 215, 60):Lerp(zone.Color, 0.35),
			Count = Config.CoinPickups.PerArea,
		})
	end
	-- Îles célestes (le centre est le dessus de l'île, en hauteur)
	for _, zone in Config.SkyZones do
		table.insert(areas, {
			Name = zone.Name,
			Center = Config.GetSkyZoneCenter(zone),
			MinRadius = 6, -- on évite le mât central
			MaxRadius = zone.Radius - 5,
			RequiredLevel = zone.RequiredLevel,
			PickupValue = zone.PickupValue,
			Color = Color3.fromRGB(255, 215, 60):Lerp(zone.Color, 0.35),
			Count = Config.CoinPickups.PerArea,
		})
	end
	-- Arrivée des parcours de géants : la récompense du parcours
	for index, course in Config.SizeCourses.Courses do
		table.insert(areas, {
			Name = course.Name,
			Center = SizeCourses.GetFinishCenter(index),
			MinRadius = 0,
			MaxRadius = 5,
			RequiredLevel = course.RequiredLevel,
			PickupValue = course.FinishPickupValue,
			Color = Color3.fromRGB(255, 215, 60):Lerp(course.Color, 0.35),
			Count = course.FinishCoins,
		})
	end
	return areas
end

local function randomPosition(area: Area): Vector3
	local angle = rng:NextNumber(0, math.pi * 2)
	local radius = math.sqrt(rng:NextNumber(area.MinRadius ^ 2 / area.MaxRadius ^ 2, 1)) * area.MaxRadius
	return area.Center + Vector3.new(math.cos(angle) * radius, Config.CoinPickups.HoverHeight, math.sin(angle) * radius)
end

local function makeCoin(area: Area, parent: Instance): BasePart
	local coin = Instance.new("Part")
	coin.Name = "Coin"
	coin.Shape = Enum.PartType.Cylinder
	coin.Size = Vector3.new(0.4, 2.4, 2.4)
	coin.Material = Enum.Material.Neon
	coin.Color = area.Color
	coin.Anchored = true
	coin.CanCollide = false
	coin.CanQuery = false
	coin.CastShadow = false
	coin:SetAttribute("RequiredLevel", area.RequiredLevel)
	coin:SetAttribute("PickupValue", area.PickupValue)
	coin.CFrame = CFrame.new(randomPosition(area)) * CFrame.Angles(0, 0, math.rad(90))
	coin.Parent = parent
	return coin
end

-- onCollect(player, coins) est appelé à chaque pièce ramassée.
-- onVortex(player, coins, count) : une aspiration du Vortex (total d'un coup).
-- getLevel, getRadius et getVortexInterval (0 = pas de Vortex) viennent de GameServer.
function CoinSpawner.Start(callbacks: {
	getLevel: (Player) -> number,
	getRadius: (Player) -> number,
	getVortexInterval: (Player) -> number,
	onCollect: (Player, number) -> (),
	onVortex: (Player, number, number) -> (),
})
	local folder = Instance.new("Folder")
	folder.Name = "Coins"
	folder.Parent = workspace

	-- coin -> zone d'origine (pour la faire réapparaître au même endroit)
	local coinArea: { [BasePart]: Area } = {}
	local available: { [BasePart]: boolean } = {}

	-- Dernière aspiration du Vortex de chaque joueur
	local lastVortex: { [Player]: number } = {}
	Players.PlayerRemoving:Connect(function(player)
		lastVortex[player] = nil
	end)

	for _, area in buildAreas() do
		for _ = 1, area.Count do
			local coin = makeCoin(area, folder)
			coinArea[coin] = area
			available[coin] = true
		end
	end

	-- Retire la pièce (animation + réapparition) et renvoie sa valeur de base.
	local function take(coin: BasePart, root: BasePart): number
		available[coin] = false
		local value = math.max(1, math.floor(Config.CoinPickups.BaseValue * (coin:GetAttribute("PickupValue") or 1)))

		-- Petite animation : la pièce file vers le joueur puis disparaît.
		local tween = TweenService:Create(coin, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			CFrame = CFrame.new(root.Position) * CFrame.Angles(0, 0, math.rad(90)),
			Transparency = 1,
		})
		tween:Play()
		task.delay(Config.CoinPickups.RespawnTime, function()
			local area = coinArea[coin]
			coin.CFrame = CFrame.new(randomPosition(area)) * CFrame.Angles(0, 0, math.rad(90))
			coin.Transparency = 0
			available[coin] = true
		end)
		return value
	end

	local function collect(player: Player, coin: BasePart, root: BasePart)
		callbacks.onCollect(player, take(coin, root))
	end

	-- Vortex : aspire toutes les pièces disponibles que le joueur peut ramasser.
	local function vortex(player: Player, root: BasePart, level: number)
		local total, count = 0, 0
		for coin, isAvailable in available do
			if isAvailable and level >= (coin:GetAttribute("RequiredLevel") or 1) then
				total += take(coin, root)
				count += 1
			end
		end
		if count > 0 then
			callbacks.onVortex(player, total, count)
		end
	end

	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if root and humanoid and humanoid.Health > 0 then
					local level = callbacks.getLevel(player)
					local interval = callbacks.getVortexInterval(player)
					local now = os.clock()
					if interval > 0 and now - (lastVortex[player] or -math.huge) >= interval then
						lastVortex[player] = now
						vortex(player, root, level)
					end
					-- Un personnage géant attrape aussi un peu plus loin.
					local radius = callbacks.getRadius(player) + (character:GetScale() - 1) * 2
					for coin, isAvailable in available do
						if isAvailable
							and level >= (coin:GetAttribute("RequiredLevel") or 1)
							and (coin.Position - root.Position).Magnitude <= radius
						then
							collect(player, coin, root)
						end
					end
				end
			end
		end
	end)
end

return CoinSpawner
