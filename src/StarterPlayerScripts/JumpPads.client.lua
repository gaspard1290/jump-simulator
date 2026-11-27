--[[
	JumpPads.client.lua  (LocalScript)

	Gère les jump pads créés par MapBuilder (tag "JumpPad").

	Pourquoi côté client ? Le joueur "possède" la physique de son
	personnage : une vitesse appliquée par le client est instantanée et
	fluide, alors qu'une vitesse appliquée par le serveur serait écrasée.

	Chaque pad a des attributs :
	  Boost          vitesse verticale donnée (studs/s)
	  RequiredLevel  niveau minimum pour l'utiliser
	Si le niveau est trop bas, le pad devient gris avec un cadenas.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local LOCKED_COLOR = Color3.fromRGB(90, 90, 95)
local PAD_COOLDOWN = 0.6

local lastLaunch = 0

-- Niveau actuel, lu dans les leaderstats (répliquées par le serveur).
local function getLevel(): number
	local stats = player:FindFirstChild("leaderstats")
	local level = stats and stats:FindFirstChild("Niveau")
	return level and (level :: IntValue).Value or 1
end

-- Met à jour l'apparence d'un pad selon le niveau du joueur.
local function refreshPad(pad: BasePart)
	local unlocked = getLevel() >= (pad:GetAttribute("RequiredLevel") or 1)
	pad.Color = unlocked and (pad:GetAttribute("ZoneColor") or pad.Color) or LOCKED_COLOR
	pad.Material = unlocked and Enum.Material.Neon or Enum.Material.Metal

	local lock = pad:FindFirstChild("LockLabel")
	if lock then
		(lock :: BillboardGui).Enabled = not unlocked
	end
	local particles = pad:FindFirstChildOfClass("ParticleEmitter")
	if particles then
		particles.Enabled = unlocked
	end
end

-- Petit effet "écrasement" quand on saute dessus.
local function bounceEffect(pad: BasePart)
	local original = pad.Size
	local squash = TweenService:Create(pad, TweenInfo.new(0.08), { Size = original * Vector3.new(0.4, 1.1, 1.1) })
	squash:Play()
	squash.Completed:Once(function()
		TweenService:Create(pad, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = original }):Play()
	end)
end

local function setupPad(pad: Instance)
	if not pad:IsA("BasePart") then
		return
	end
	refreshPad(pad)

	pad.Touched:Connect(function(hit)
		local character = player.Character
		if not character or not hit:IsDescendantOf(character) then
			return
		end
		if getLevel() < (pad:GetAttribute("RequiredLevel") or 1) then
			return
		end
		local now = os.clock()
		if now - lastLaunch < PAD_COOLDOWN then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or humanoid.Health <= 0 then
			return
		end
		lastLaunch = now

		-- On garde la vitesse horizontale et on remplace la verticale.
		local v = root.AssemblyLinearVelocity
		-- L'amélioration "Ressorts" (attribut réglé par le serveur) renforce les pads.
		local boost = (pad:GetAttribute("Boost") or 80) * (player:GetAttribute("PadBoostMultiplier") or 1)
		root.AssemblyLinearVelocity = Vector3.new(v.X, boost, v.Z)
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		bounceEffect(pad)
	end)
end

for _, pad in CollectionService:GetTagged("JumpPad") do
	setupPad(pad)
end
CollectionService:GetInstanceAddedSignal("JumpPad"):Connect(setupPad)

-- Quand le niveau change, on rafraîchit tous les pads.
local function watchLevel()
	local stats = player:WaitForChild("leaderstats")
	local level = stats:WaitForChild("Niveau") :: IntValue
	level.Changed:Connect(function()
		for _, pad in CollectionService:GetTagged("JumpPad") do
			if pad:IsA("BasePart") then
				refreshPad(pad)
			end
		end
	end)
	for _, pad in CollectionService:GetTagged("JumpPad") do
		if pad:IsA("BasePart") then
			refreshPad(pad)
		end
	end
end
task.spawn(watchLevel)
