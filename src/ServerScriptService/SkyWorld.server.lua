--[[
	SkyWorld.server.lua  (Script serveur)

	Monde 2 : le ROYAUME CÉLESTE (réglages : Shared/SkyWorldConfig.lua).

	  1) Construit le monde quand la map du monde 1 est prête
	     (Map.Built = true), via Modules/Map/SkyWorld.lua.
	  2) Présence : toutes les 0,25 s, le serveur regarde où est chaque
	     joueur. Dans le monde, il pose l'attribut joueur
	     "WorldCoinMultiplier" = 2 (lu par PlayerData.GetCoinMultiplier :
	     sauts, pièces, éclats x2) et "InSkyWorld" = true (lu par le
	     client pour l'ambiance). Le client ne peut pas tricher : un
	     attribut posé par le client n'est jamais répliqué au serveur.
	  3) Filet de sécurité : un joueur qui passe sous la mer de nuages
	     est ramené sur la place.
	  4) Éclats d'étoile : pièces bonus à ramasser (distance vérifiée
	     par le serveur), qui réapparaissent après quelques secondes.
	  5) Classement local : pièces gagnées dans le monde pendant la
	     session (joueurs du serveur), affiché sur le panneau de la place.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local SW = require(ReplicatedStorage.Shared.SkyWorldConfig)
local PlayerData = require(script.Parent.Modules.PlayerData)
local SkyPortals = require(script.Parent.Modules.SkyPortals)
local SkyWorldBuilder = require(script.Parent.Modules.Map.SkyWorld)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StatsUpdated: RemoteEvent = Remotes:WaitForChild("StatsUpdated")
local CoinCollected: RemoteEvent = Remotes:WaitForChild("CoinCollected")
local Notify: RemoteEvent = Remotes:WaitForChild("Notify")

---------------------------------------------------------------------
-- 1) Construction
---------------------------------------------------------------------

local map = workspace:WaitForChild("Map", 60)
if not map then
	warn("[SkyWorld] Pas de dossier Workspace.Map : Royaume Céleste non construit")
	return
end
if not map:GetAttribute("Built") then
	map:GetAttributeChangedSignal("Built"):Wait()
end

local built = SkyWorldBuilder.Build(map)
local board: Frame = built.Board
local shardFolder = Instance.new("Folder")
shardFolder.Name = "StarShards"
shardFolder.Parent = built.Folder

---------------------------------------------------------------------
-- 2) Présence + 3) filet de sécurité
---------------------------------------------------------------------

local CENTER = SW.Center
local inWorld: { [Player]: boolean } = {}
local earned: { [Player]: number } = {} -- pièces gagnées dans le monde (session)
local lastCoins: { [Player]: number } = {}
local lastRescue: { [Player]: number } = {}
local lastSeenInWorld: { [Player]: number } = {}

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root:IsA("BasePart") and root or nil
end

local function horizontalDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function pushStats(player: Player)
	local snapshot = PlayerData.GetSnapshot(player)
	if snapshot then
		StatsUpdated:FireClient(player, snapshot)
	end
end

local function setInWorld(player: Player, value: boolean)
	if inWorld[player] == value then
		return
	end
	inWorld[player] = value
	player:SetAttribute("InSkyWorld", value)
	player:SetAttribute("WorldCoinMultiplier", value and SW.CoinMultiplier or 1)
	pushStats(player) -- le HUD affiche le nouveau multiplicateur
end

-- Compte les pièces gagnées dans le monde à partir des leaderstats
-- (seules les hausses comptent : un achat ne fait pas baisser le score).
local function trackCoins(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	local coins = stats and stats:FindFirstChild("Pièces")
	if not coins then
		return
	end
	local value = (coins :: IntValue).Value
	local previous = lastCoins[player]
	lastCoins[player] = value
	if previous and value > previous and inWorld[player] then
		earned[player] = (earned[player] or 0) + (value - previous)
	end
end

task.spawn(function()
	while true do
		task.wait(0.25)
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local root = getRoot(player)
			if root then
				local pos = root.Position
				local near = horizontalDistance(pos, CENTER) < SW.PresenceRadius
				local inside = near and pos.Y > SW.PresenceMinY
				setInWorld(player, inside)
				if inside and pos.Y >= SW.FallRescueY then
					lastSeenInWorld[player] = now
				end
				-- Tombé sous la mer de nuages juste après y avoir été : retour
				-- sur la place. (Un joueur qui saute depuis le monde 1 n'a
				-- jamais été dans le monde : il n'est pas "rattrapé".)
				local falling = pos.Y < SW.FallRescueY and pos.Y > SW.PresenceMinY - 600 -- (pas le retour au hub)
				if falling and now - (lastSeenInWorld[player] or -math.huge) < 6 then
					if now - (lastRescue[player] or 0) > 2 then
						lastRescue[player] = now
						task.spawn(SkyPortals.Teleport, player, SW.GetPlazaArrival())
						Notify:FireClient(player, "☁️ Ouf !", "Les nuages t'ont rattrapé.", "Portal")
					end
				end
			else
				setInWorld(player, false)
			end
			trackCoins(player)
		end
	end
end)

---------------------------------------------------------------------
-- 4) Éclats d'étoile
---------------------------------------------------------------------

type Shard = {
	Spot: any,
	Part: BasePart,
	Available: boolean,
}
local shards: { Shard } = {}

local function makeShardPart(spot): BasePart
	local p = Instance.new("Part")
	p.Name = "StarShard"
	p.Size = Vector3.new(1.6, 2.6, 1.6)
	p.CFrame = CFrame.new(spot.Position) * CFrame.Angles(0, math.random() * math.pi, 0)
	p.Material = Enum.Material.Neon
	p.Color = spot.Color
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(0.7, 1.2, 0.7)
	mesh.Parent = p
	local light = Instance.new("PointLight")
	light.Color = spot.Color
	light.Range = 8
	light.Brightness = 1
	light.Parent = p
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(spot.Color)
	sparkles.Size = NumberSequence.new(0.35, 0)
	sparkles.Lifetime = NumberRange.new(0.6, 1)
	sparkles.Rate = 6
	sparkles.Speed = NumberRange.new(1, 2)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.LightEmission = 1
	sparkles.Parent = p
	-- Lu par SkyWorld.client.lua (rotation + flottement)
	p:SetAttribute("SpinSpeed", 90)
	p:SetAttribute("BobHeight", 0.6)
	p:SetAttribute("BaseCFrame", p.CFrame)
	p:SetAttribute("RequiredLevel", spot.RequiredLevel)
	game:GetService("CollectionService"):AddTag(p, "SkyWorldSpin")
	p.Parent = shardFolder
	return p
end

for _, spot in built.ShardSpots do
	table.insert(shards, { Spot = spot, Part = makeShardPart(spot), Available = true })
end

local function collect(player: Player, shard: Shard)
	shard.Available = false
	local amount = math.max(1, math.floor(SW.Shards.BaseValue * shard.Spot.Multiplier * PlayerData.GetCoinMultiplier(player)))
	PlayerData.AddBonusCoins(player, amount)
	CoinCollected:FireClient(player, amount)
	pushStats(player)

	-- Petit effet : l'éclat grossit et disparaît, puis réapparaît plus tard.
	local p = shard.Part
	local tween = TweenService:Create(p, TweenInfo.new(0.25), { Size = p.Size * 1.8, Transparency = 1 })
	tween:Play()
	tween.Completed:Once(function()
		p.Parent = nil
	end)
	task.delay(SW.Shards.RespawnTime, function()
		p.Size = Vector3.new(1.6, 2.6, 1.6)
		p.Transparency = 0
		p.Parent = shardFolder
		shard.Available = true
	end)
end

task.spawn(function()
	while true do
		task.wait(0.15)
		for _, player in Players:GetPlayers() do
			if inWorld[player] then
				local root = getRoot(player)
				if root then
					local character = root.Parent :: Model
					local radius = SW.Shards.PickupRadius * character:GetScale()
					local level = PlayerData.GetLevel(player)
					for _, shard in shards do
						if shard.Available and level >= shard.Spot.RequiredLevel then
							if (shard.Spot.Position - root.Position).Magnitude <= radius then
								collect(player, shard)
							end
						end
					end
				end
			end
		end
	end
end)

---------------------------------------------------------------------
-- 5) Classement local
---------------------------------------------------------------------

local function refreshBoard()
	local entries = {}
	for _, player in Players:GetPlayers() do
		local score = earned[player] or 0
		if score > 0 then
			table.insert(entries, { Name = player.DisplayName, Score = score, Here = inWorld[player] == true })
		end
	end
	table.sort(entries, function(a, b)
		return a.Score > b.Score
	end)
	for i = 1, SW.Leaderboard.Rows do
		local row = board:FindFirstChild("Row" .. i)
		if row then
			local entry = entries[i]
			local nameLabel = row:FindFirstChild("PlayerName") :: TextLabel
			local scoreLabel = row:FindFirstChild("Score") :: TextLabel
			if entry then
				nameLabel.Text = (entry.Here and "☁️ " or "") .. entry.Name
				scoreLabel.Text = Config.FormatNumber(entry.Score)
			else
				nameLabel.Text = "—"
				scoreLabel.Text = ""
			end
		end
	end
end

task.spawn(function()
	while true do
		refreshBoard()
		task.wait(SW.Leaderboard.RefreshInterval)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	inWorld[player] = nil
	earned[player] = nil
	lastCoins[player] = nil
	lastRescue[player] = nil
	lastSeenInWorld[player] = nil
end)
