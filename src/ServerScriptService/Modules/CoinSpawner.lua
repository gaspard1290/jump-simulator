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
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)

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
-- getLevel(player) et getRadius(player) viennent de GameServer.
function CoinSpawner.Start(callbacks: {
	getLevel: (Player) -> number,
	getRadius: (Player) -> number,
	onCollect: (Player, number) -> (),
})
	local folder = Instance.new("Folder")
	folder.Name = "Coins"
	folder.Parent = workspace

	-- coin -> zone d'origine (pour la faire réapparaître au même endroit)
	local coinArea: { [BasePart]: Area } = {}
	local available: { [BasePart]: boolean } = {}

	for _, area in buildAreas() do
		for _ = 1, Config.CoinPickups.PerArea do
			local coin = makeCoin(area, folder)
			coinArea[coin] = area
			available[coin] = true
		end
	end

	local function collect(player: Player, coin: BasePart, root: BasePart)
		available[coin] = false
		local value = math.max(1, math.floor(Config.CoinPickups.BaseValue * (coin:GetAttribute("PickupValue") or 1)))
		callbacks.onCollect(player, value)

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
