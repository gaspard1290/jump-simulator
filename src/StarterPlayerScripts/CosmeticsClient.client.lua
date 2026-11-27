--[[
	CosmeticsClient.client.lua  (LocalScript)

	Partie "animation" des cosmétiques (voir Modules/Cosmetics.lua côté
	serveur, qui crée les objets). Ce script tourne chez chaque joueur
	et s'occupe de TOUS les personnages, pas seulement du sien : c'est
	comme ça que tout le monde voit les effets des autres.

	  ✨ Traînées : le serveur pose un Trail "CosmeticTrail" sur le
	     HumanoidRootPart. Ici on l'allume au décollage et on l'éteint à
	     l'atterrissage (Config.TrailSettings.OnlyWhileJumping).
	  💥 Effets de saut : au moment du décollage, on lit l'attribut
	     "JumpBurst" du personnage (écrit par le serveur) et on fait
	     jaillir les particules correspondantes (Config.JumpBursts) aux
	     pieds du joueur.

	Un "décollage" = le personnage quitte le sol en montant : saut
	normal ou jump pad. Tomber d'un rebord allume la traînée mais ne
	déclenche pas l'effet de saut.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local TRAIL_NAME = "CosmeticTrail"
local BURST_ATTRIBUTE = "JumpBurst"

-- Vitesse verticale minimale (studs/s) pour compter comme un décollage
-- quand le personnage passe directement en chute libre (jump pads).
local MIN_LAUNCH_SPEED = 8
-- Délai minimal entre deux effets pour un même personnage.
local BURST_COOLDOWN = 0.25

-- Textures fournies avec Roblox (aucun asset à importer).
local TEXTURES = {
	Fire = "rbxasset://textures/particles/fire_main.dds",
	Sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
}

local AIR_STATES = {
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.Freefall] = true,
	[Enum.HumanoidStateType.Flying] = true,
}

local function colorSequence(colors: { Color3 }): ColorSequence
	if #colors == 1 then
		return ColorSequence.new(colors[1])
	end
	local keypoints = {}
	for i, color in colors do
		table.insert(keypoints, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keypoints)
end

---------------------------------------------------------------------
-- Effet de saut
---------------------------------------------------------------------

-- Position des pieds du personnage (dans le monde).
local function feetPosition(humanoid: Humanoid, root: BasePart, scale: number): Vector3
	local legs
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		legs = humanoid.HipHeight
	else
		legs = 2 * scale -- R6 : jambes de 2 studs, HipHeight = 0
	end
	return root.Position - Vector3.new(0, root.Size.Y / 2 + legs, 0)
end

local function playBurst(character: Model, humanoid: Humanoid, root: BasePart)
	local burst = Config.GetJumpBurst(character:GetAttribute(BURST_ATTRIBUTE) or Config.DefaultJumpBurst)
	if not burst then
		return
	end
	local s = character:GetScale()
	local lifetime = burst.Lifetime or 0.6

	-- Attachment posé dans le monde (pas sur le joueur) : les particules
	-- restent au point de décollage pendant que le joueur s'envole.
	local anchor = Instance.new("Attachment")
	anchor.Name = "JumpBurst"
	anchor.Parent = workspace.Terrain
	anchor.WorldPosition = feetPosition(humanoid, root, s)

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = TEXTURES[burst.Texture] or TEXTURES.Sparkle
	emitter.Color = colorSequence(burst.Colors)
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(lifetime * 0.6, lifetime)
	emitter.Speed = NumberRange.new(burst.Speed * 0.5 * s, burst.Speed * s)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.SpreadAngle = Vector2.new(burst.Spread or 90, burst.Spread or 90)
	emitter.Acceleration = Vector3.new(0, (burst.Rise or 0) * s, 0)
	emitter.Drag = 3
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, burst.Size * 0.4 * s),
		NumberSequenceKeypoint.new(0.3, burst.Size * s),
		NumberSequenceKeypoint.new(1, burst.Size * 0.2 * s),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.6, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.LightEmission = burst.LightEmission or 0.5
	emitter.LightInfluence = 0
	emitter.Parent = anchor
	emitter:Emit(burst.Count or 20)

	-- Flash de lumière (effet Flamme)
	if burst.Light then
		local light = Instance.new("PointLight")
		light.Color = burst.Light
		light.Range = 14 * s
		light.Brightness = 3
		light.Shadows = false
		light.Parent = anchor
		TweenService:Create(light, TweenInfo.new(lifetime), { Brightness = 0 }):Play()
	end

	Debris:AddItem(anchor, lifetime + 0.5)
end

---------------------------------------------------------------------
-- Suivi d'un personnage
---------------------------------------------------------------------

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root then
		return
	end

	local airborne = AIR_STATES[humanoid:GetState()] == true
	local lastBurst = 0

	local function refreshTrail()
		if not Config.TrailSettings.OnlyWhileJumping then
			return
		end
		local trail = root:FindFirstChild(TRAIL_NAME)
		if trail and trail:IsA("Trail") then
			trail.Enabled = airborne
		end
	end

	-- Les connexions sont détruites avec le personnage (mort, départ).
	humanoid.StateChanged:Connect(function(_old, new)
		if new == Enum.HumanoidStateType.Dead then
			airborne = false
			refreshTrail()
			return
		end
		local nowAirborne = AIR_STATES[new] == true
		if nowAirborne == airborne then
			return
		end
		airborne = nowAirborne
		refreshTrail()

		if airborne then
			local launched = new == Enum.HumanoidStateType.Jumping
				or root.AssemblyLinearVelocity.Y > MIN_LAUNCH_SPEED
			local now = os.clock()
			if launched and now - lastBurst > BURST_COOLDOWN then
				lastBurst = now
				playBurst(character, humanoid, root)
			end
		end
	end)

	-- Le serveur recrée la traînée à chaque changement (achat, équipement,
	-- montée de niveau) : on règle la nouvelle dès qu'elle arrive.
	root.ChildAdded:Connect(function(child)
		if child.Name == TRAIL_NAME then
			refreshTrail()
		end
	end)
	refreshTrail()
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
end

Players.PlayerAdded:Connect(watchPlayer)
for _, player in Players:GetPlayers() do
	watchPlayer(player)
end
