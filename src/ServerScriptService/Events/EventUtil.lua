--[[
	EventUtil.lua  (ModuleScript serveur, partagé par les 3 évènements)

	Boîte à outils commune à BossEvent, CoinRain et JumpTournament :
	  - le RemoteEvent "GameEvent" (créé ici s'il n'existe pas) qui
	    transporte les annonces, les chronos et le tableau du tournoi
	    vers EventsUI.client.lua
	  - les récompenses d'évènement (pièces bonus, SANS XP, comme les défis)
	  - les pièces physiques qui tombent du ciel (ramassées au toucher)

	Messages envoyés au client : GameEvent:FireClient(player, action, data)
	  "Announce"          { Text, Color, Duration, Chat }
	  "Timer"             { Id, Label, Seconds, Color }
	  "TimerEnd"          { Id }
	  "Tournament"        { TimeLeft, Top = { {Name, Height} }, Mine }
	  "TournamentResult"  { Results = { {Name, Height, Multiplier, Bonus} } }
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.Parent.Modules.PlayerData)

local EventUtil = {}

local rng = Random.new()

---------------------------------------------------------------------
-- Réglages des pièces physiques
---------------------------------------------------------------------

EventUtil.Coins = {
	MaxActive = 250, -- plafond de pièces en même temps (performances)
	Lifetime = 15, -- secondes avant qu'une pièce non ramassée disparaisse
	FallGravity = 0.2, -- part de la gravité subie (0.2 = chute lente et lisible)
	PickupDistance = 14, -- distance max joueur <-> pièce acceptée par le serveur
	Color = Color3.fromRGB(255, 215, 60),
}

---------------------------------------------------------------------
-- Remotes
---------------------------------------------------------------------

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

-- "GameEvent" n'est pas dans default.project.json : on le crée au
-- lancement, donc aucun autre fichier du projet n'a besoin de changer.
local GameEvent = Remotes:FindFirstChild("GameEvent")
if not GameEvent then
	GameEvent = Instance.new("RemoteEvent")
	GameEvent.Name = "GameEvent"
	GameEvent.Parent = Remotes
end
EventUtil.Remote = GameEvent :: RemoteEvent

-- Remotes existantes du jeu, réutilisées pour le popup "+X" et le HUD.
local CoinCollected = Remotes:FindFirstChild("CoinCollected")
local StatsUpdated = Remotes:FindFirstChild("StatsUpdated")

---------------------------------------------------------------------
-- Annonces et chronos
---------------------------------------------------------------------

-- Bandeau à l'écran + message dans le chat pour tout le monde.
-- options : { Duration = secondes à l'écran, Chat = false pour ne pas écrire dans le chat }
function EventUtil.Announce(text: string, color: Color3?, options: { [string]: any }?)
	GameEvent:FireAllClients("Announce", {
		Text = text,
		Color = color or EventUtil.Coins.Color,
		Duration = options and options.Duration or 5,
		Chat = not (options and options.Chat == false),
	})
end

-- Chronos en cours : [id] = { Label, EndTime, Color }
local activeTimers: { [string]: { Label: string, EndTime: number, Color: Color3 } } = {}

function EventUtil.StartTimer(id: string, label: string, seconds: number, color: Color3?)
	local timer = { Label = label, EndTime = os.clock() + seconds, Color = color or EventUtil.Coins.Color }
	activeTimers[id] = timer
	GameEvent:FireAllClients("Timer", { Id = id, Label = label, Seconds = seconds, Color = timer.Color })
end

function EventUtil.StopTimer(id: string)
	if activeTimers[id] then
		activeTimers[id] = nil
		GameEvent:FireAllClients("TimerEnd", { Id = id })
	end
end

-- Un joueur qui arrive en plein évènement reçoit les chronos en cours.
Players.PlayerAdded:Connect(function(player)
	task.wait(3) -- le temps que son interface soit branchée
	if not player.Parent then
		return
	end
	local now = os.clock()
	for id, timer in activeTimers do
		if timer.EndTime > now then
			GameEvent:FireClient(player, "Timer", {
				Id = id,
				Label = timer.Label,
				Seconds = timer.EndTime - now,
				Color = timer.Color,
			})
		end
	end
end)

---------------------------------------------------------------------
-- Récompenses
---------------------------------------------------------------------

-- Nombre de pièces que ce joueur gagne en `seconds` secondes de jeu
-- normal (d'après le modèle de Config). Les récompenses d'évènement
-- restent ainsi intéressantes au niveau 1 comme au niveau 20.
function EventUtil.IncomeFor(player: Player, seconds: number): number
	local data = PlayerData.Get(player)
	if not data then
		return 0
	end
	local perMinute = Config.EstimateCoinsPerMinute(PlayerData.GetLevel(player), data.Rebirths)
	return math.max(1, math.floor(perMinute * seconds / 60))
end

-- Donne des pièces bonus (dépensables, sans XP) et met le HUD à jour.
function EventUtil.GiveBonus(player: Player, amount: number)
	amount = math.floor(amount)
	if amount <= 0 or not PlayerData.Get(player) then
		return
	end
	PlayerData.AddBonusCoins(player, amount)
	if CoinCollected then
		CoinCollected:FireClient(player, amount) -- popup "+X" + son de pièce
	end
	local snapshot = PlayerData.GetSnapshot(player)
	if StatsUpdated and snapshot then
		StatsUpdated:FireClient(player, snapshot)
	end
end

---------------------------------------------------------------------
-- Carte
---------------------------------------------------------------------

-- Attend que MapBuilder ait fini (attribut "Built"), 60 s au maximum.
function EventUtil.WaitForMap()
	local map = workspace:WaitForChild("Map", 60)
	local deadline = os.clock() + 60
	while map and not map:GetAttribute("Built") and os.clock() < deadline do
		task.wait(0.5)
	end
end

-- Centre au sol d'une zone de Config.Zones (nil si le nom n'existe pas).
function EventUtil.GetZoneCenter(zoneName: string): Vector3?
	for _, zone in Config.Zones do
		if zone.Name == zoneName then
			return zone.Direction * Config.Map.ZoneDistance + Vector3.new(0, Config.Map.GroundY, 0)
		end
	end
	return nil
end

-- Joueurs vivants avec leur HumanoidRootPart.
function EventUtil.GetAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

---------------------------------------------------------------------
-- Pièces physiques
---------------------------------------------------------------------

local coinFolder: Folder? = nil
local activeCoins = 0

local function getCoinFolder(): Folder
	if not coinFolder then
		local folder = Instance.new("Folder")
		folder.Name = "EventCoins" -- séparé de workspace.Coins (CoinSpawner)
		folder.Parent = workspace
		coinFolder = folder
	end
	return coinFolder :: Folder
end

-- Fait tomber une pièce depuis `position`. Elle vaut `incomeSeconds`
-- secondes de revenu du joueur qui la ramasse.
function EventUtil.DropCoin(position: Vector3, incomeSeconds: number)
	local cfg = EventUtil.Coins
	if activeCoins >= cfg.MaxActive then
		return
	end
	activeCoins += 1

	local coin = Instance.new("Part")
	coin.Name = "EventCoin"
	coin.Shape = Enum.PartType.Cylinder
	coin.Size = Vector3.new(0.5, 2.8, 2.8)
	coin.Material = Enum.Material.Neon
	coin.Color = cfg.Color
	coin.CastShadow = false
	coin.CanCollide = true -- elle se pose sur le sol et roule un peu
	coin.CanQuery = false
	-- Très légère : elle ne bouscule pas les joueurs.
	coin.CustomPhysicalProperties = PhysicalProperties.new(0.1, 0.6, 0.2)
	coin.CFrame = CFrame.new(position) * CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), 0)

	-- Petite traînée dorée pour la voir tomber de loin.
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 1.2, 0)
	top.Parent = coin
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -1.2, 0)
	bottom.Parent = coin
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Lifetime = 0.35
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(cfg.Color)
	trail.Transparency = NumberSequence.new(0.4, 1)
	trail.Parent = coin

	coin.Parent = getCoinFolder()

	-- Chute ralentie : une force compense une partie de la gravité.
	local center = Instance.new("Attachment")
	center.Parent = coin
	local lift = Instance.new("VectorForce")
	lift.Attachment0 = center
	lift.RelativeTo = Enum.ActuatorRelativeTo.World
	lift.ApplyAtCenterOfMass = true
	lift.Force = Vector3.new(0, coin.AssemblyMass * workspace.Gravity * (1 - cfg.FallGravity), 0)
	lift.Parent = coin

	coin.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-6, 6), rng:NextNumber(-6, 6), rng:NextNumber(-6, 6))
	-- Le serveur garde la physique : un client ne peut pas déplacer la pièce.
	pcall(function()
		coin:SetNetworkOwner(nil)
	end)

	local collected = false
	coin.Touched:Connect(function(hit: BasePart)
		if collected then
			return
		end
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		local root = player and EventUtil.GetAliveRoot(player)
		if not player or not root then
			return
		end
		-- Anti-triche : le joueur doit vraiment être à côté de la pièce
		-- (un personnage géant a le bras plus long).
		local reach = cfg.PickupDistance * math.max(1, (character :: Model):GetScale())
		if (root.Position - coin.Position).Magnitude > reach then
			return
		end
		collected = true
		coin:Destroy()
		EventUtil.GiveBonus(player, EventUtil.IncomeFor(player, incomeSeconds))
	end)

	coin.Destroying:Once(function()
		activeCoins -= 1
	end)
	Debris:AddItem(coin, cfg.Lifetime)
end

-- Point au hasard dans un disque horizontal.
local function randomInDisc(center: Vector3, radius: number): Vector3
	local angle = rng:NextNumber(0, math.pi * 2)
	local distance = math.sqrt(rng:NextNumber()) * radius
	return center + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
end

--[[
	Pluie de pièces. Cette fonction ATTEND la fin de la pluie.
	options :
	  Duration       durée en secondes
	  MapRate        pièces par seconde réparties sur toute la map
	  PlayerRate     pièces par seconde autour de CHAQUE joueur
	  PlayerRadius   rayon autour du joueur
	  IncomeSeconds  valeur d'une pièce (en secondes de revenu)
]]
function EventUtil.RainCoins(options: { [string]: number })
	local groundY = Config.Map.GroundY
	local mapCenter = Vector3.new(0, groundY, 0)
	-- Le hub et les 4 zones tiennent dans ce rayon.
	local mapRadius = Config.Map.ZoneDistance + Config.Map.ZoneRadius
	local endTime = os.clock() + options.Duration
	local mapBudget, playerBudget = 0, 0

	while os.clock() < endTime do
		local dt = task.wait(0.25)

		mapBudget += options.MapRate * dt
		while mapBudget >= 1 do
			mapBudget -= 1
			local spot = randomInDisc(mapCenter, mapRadius)
			EventUtil.DropCoin(spot + Vector3.new(0, rng:NextNumber(55, 85), 0), options.IncomeSeconds)
		end

		playerBudget += options.PlayerRate * dt
		local perPlayer = math.floor(playerBudget)
		playerBudget -= perPlayer
		if perPlayer > 0 then
			for _, player in Players:GetPlayers() do
				local root = EventUtil.GetAliveRoot(player)
				if root then
					for _ = 1, perPlayer do
						local spot = randomInDisc(root.Position, options.PlayerRadius)
						-- Au-dessus du joueur, même s'il est en haut d'une spirale.
						local height = math.max(groundY + 55, root.Position.Y + 40) + rng:NextNumber(0, 20)
						EventUtil.DropCoin(Vector3.new(spot.X, height, spot.Z), options.IncomeSeconds)
					end
				end
			end
		end
	end
end

return EventUtil
