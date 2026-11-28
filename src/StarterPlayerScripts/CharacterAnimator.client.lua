--[[
	CharacterAnimator.client.lua  (LocalScript)

	Joue sur TOUS les personnages R15 les animations faites dans Blender
	(blender/fantasy/character_anims.py -> Shared/Fantasy/CharacterAnims) :

	  Idle       respiration héroïque quand on ne bouge pas (s'ajoute à
	             l'animation Roblox par défaut)
	  Jump       détente au décollage
	  Flip       salto avant quand on est lancé très fort (jump pad)
	  Land       réception d'un petit saut
	  SuperLand  atterrissage de super-héros après une grande chute
	  LevelUp    vrille de victoire quand le niveau augmente

	Rien à publier : pas d'AnimationId. Les animations sont écrites dans
	Motor6D.Transform juste après l'Animator de Roblox (PreSimulation).
	Transform n'est pas répliqué : chaque client anime tous les
	personnages qu'il voit, donc tout le monde voit la même chose.

	Pour désactiver une animation : mets son nom à false dans ENABLED.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Fantasy = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Fantasy")
local Anims = require(Fantasy:WaitForChild("CharacterAnims"))
local RigPlayer = require(Fantasy:WaitForChild("RigPlayer"))

local ENABLED = { Idle = true, Jump = true, Flip = true, Land = true, SuperLand = true, LevelUp = true }

local SETTINGS = {
	MaxDistance = 220, -- au-delà, on n'anime pas (performances)
	FlipSpeed = 95, -- vitesse verticale au décollage pour déclencher le salto (un pad)
	LandMinDrop = 4, -- chute minimale (studs × taille) pour la réception
	SuperLandDrop = 45, -- chute (studs × taille) pour l'atterrissage de super-héros
	IdleDelay = 0.6, -- secondes immobile avant la respiration
	IdleFade = 0.4,
	FadeIn = 0.07, -- fondu d'entrée / de sortie des animations d'action
	FadeOut = 0.16,
	-- Part de l'animation Roblox remplacée pendant une action (1 = la nôtre seule).
	Override = { Jump = 0.8, Flip = 1, Land = 0.85, SuperLand = 1, LevelUp = 1 },
	RingColor = Color3.fromRGB(255, 225, 120),
}

local IDENTITY = CFrame.identity
local AIR = { [Enum.HumanoidStateType.Freefall] = true, [Enum.HumanoidStateType.Jumping] = true }

type Rig = {
	Character: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Motors: { [string]: Motor6D },
	Base: { [Motor6D]: CFrame }, -- pose de l'Animator Roblox (avant nous)
	Written: { [Motor6D]: CFrame }, -- ce qu'on a écrit à l'image précédente
	Action: string?,
	ActionStart: number,
	InAir: boolean,
	PeakY: number,
	StillSince: number,
	IdleWeight: number,
	Connections: { RBXScriptConnection },
}

local rigs: { [Model]: Rig } = {}

---------------------------------------------------------------------
-- Effet : anneau au sol (super atterrissage, level up)
---------------------------------------------------------------------

local function groundRing(position: Vector3, scale: number, color: Color3)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.3
	ring.Size = Vector3.new(0.3, 2 * scale, 2 * scale)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, 16 * scale, 16 * scale),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.55)
end

---------------------------------------------------------------------
-- Personnages
---------------------------------------------------------------------

local function play(rig: Rig, name: string)
	if not ENABLED[name] or not Anims[name] then
		return
	end
	-- Le level up et le super atterrissage ne sont pas coupés par un simple saut.
	if rig.Action and (rig.Action == "LevelUp" or rig.Action == "SuperLand") and (name == "Jump" or name == "Land") then
		local anim = Anims[rig.Action]
		if os.clock() - rig.ActionStart < anim.Length then
			return
		end
	end
	rig.Action = name
	rig.ActionStart = os.clock()
	local events = Anims[name].Events
	if events and (events.Impact or events.Burst) then
		local scale = rig.Character:GetScale()
		task.delay(events.Impact or events.Burst, function()
			if rig.Root.Parent then
				groundRing(rig.Root.Position - Vector3.new(0, 2.9 * scale, 0), scale, SETTINGS.RingColor)
			end
		end)
	end
end

local function removeCharacter(character: Model)
	local rig = rigs[character]
	if rig then
		rigs[character] = nil
		for _, connection in rig.Connections do
			connection:Disconnect()
		end
	end
end

local function addCharacter(owner: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not root or not humanoid:IsA("Humanoid") or not root:IsA("BasePart") then
		return
	end
	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return -- les animations sont faites pour un squelette R15
	end
	local rig: Rig = {
		Character = character,
		Humanoid = humanoid,
		Root = root,
		Motors = {},
		Base = {},
		Written = {},
		Action = nil,
		ActionStart = 0,
		InAir = false,
		PeakY = root.Position.Y,
		StillSince = os.clock(),
		IdleWeight = 0,
		Connections = {},
	}
	local function register(instance: Instance)
		if instance:IsA("Motor6D") then
			rig.Motors[instance.Name] = instance
		end
	end
	for _, descendant in character:GetDescendants() do
		register(descendant)
	end
	-- Un changement de taille ou de tenue recrée des articulations.
	table.insert(rig.Connections, character.DescendantAdded:Connect(register))
	rigs[character] = rig

	-- Level up : le niveau (leaderstats) vient d'augmenter.
	task.spawn(function()
		local stats = owner:WaitForChild("leaderstats", 30)
		local level = stats and stats:WaitForChild("Niveau", 30)
		if not level or not level:IsA("IntValue") or rigs[character] ~= rig then
			return
		end
		local last = level.Value
		table.insert(rig.Connections, level.Changed:Connect(function(value)
			if value > last then
				play(rig, "LevelUp")
			end
			last = value
		end))
	end)
end

local function watchPlayer(owner: Player)
	owner.CharacterAdded:Connect(function(character)
		addCharacter(owner, character)
	end)
	owner.CharacterRemoving:Connect(removeCharacter)
	if owner.Character then
		task.spawn(addCharacter, owner, owner.Character)
	end
end

Players.PlayerAdded:Connect(watchPlayer)
for _, owner in Players:GetPlayers() do
	watchPlayer(owner)
end

---------------------------------------------------------------------
-- Détection : décollage, atterrissage, immobilité
---------------------------------------------------------------------

local function track(rig: Rig, t: number)
	local root = rig.Root
	local velocity = root.AssemblyLinearVelocity
	local air = AIR[rig.Humanoid:GetState()] == true
	local scale = rig.Character:GetScale()

	if air and not rig.InAir then
		rig.PeakY = root.Position.Y
		if velocity.Y > 8 then
			play(rig, if velocity.Y >= SETTINGS.FlipSpeed then "Flip" else "Jump")
		end
	elseif air then
		rig.PeakY = math.max(rig.PeakY, root.Position.Y)
		-- Lancé par un pad alors qu'on était déjà en l'air (rebond sur un boss...).
		if velocity.Y >= SETTINGS.FlipSpeed and rig.Action ~= "Flip" and rig.Action ~= "LevelUp" then
			play(rig, "Flip")
		end
	elseif rig.InAir then
		local drop = (rig.PeakY - root.Position.Y) / scale
		if drop >= SETTINGS.SuperLandDrop then
			play(rig, "SuperLand")
		elseif drop >= SETTINGS.LandMinDrop then
			play(rig, "Land")
		end
	end
	rig.InAir = air

	local moving = air or Vector3.new(velocity.X, 0, velocity.Z).Magnitude > 0.6 or rig.Humanoid.MoveDirection.Magnitude > 0.05
	if moving or rig.Action then
		rig.StillSince = t
	end
end

---------------------------------------------------------------------
-- Écriture des poses (après l'Animator de Roblox)
---------------------------------------------------------------------

local function apply(rig: Rig, t: number, dt: number)
	-- Action en cours
	local action = rig.Action and Anims[rig.Action]
	local actionWeight, override = 0, 0
	local ai, aa = 0, 0
	if action then
		local elapsed = t - rig.ActionStart
		if elapsed >= action.Length then
			rig.Action = nil
			action = nil
		else
			ai, aa = RigPlayer.Locate(action, elapsed)
			actionWeight = math.min(1, elapsed / SETTINGS.FadeIn, (action.Length - elapsed) / SETTINGS.FadeOut)
			override = (SETTINGS.Override[rig.Action :: string] or 1) * actionWeight
		end
	end

	-- Respiration quand on est immobile
	local wantIdle = ENABLED.Idle and not action and t - rig.StillSince > SETTINGS.IdleDelay
	local step = dt / SETTINGS.IdleFade
	rig.IdleWeight = math.clamp(rig.IdleWeight + (if wantIdle then step else -step * 2), 0, 1)
	local idle = Anims.Idle
	local ii, ia = 0, 0
	if rig.IdleWeight > 0 and idle then
		ii, ia = RigPlayer.Locate(idle, t)
	end

	local scale = rig.Character:GetScale()
	for name, motor in rig.Motors do
		if not motor.Parent then
			rig.Motors[name] = nil
			rig.Base[motor] = nil
			rig.Written[motor] = nil
			continue
		end
		local actionTrack = action and action.Tracks[name]
		local idleTrack = rig.IdleWeight > 0 and idle and idle.Tracks[name]
		local written = rig.Written[motor]
		if not actionTrack and not idleTrack and override == 0 then
			if written then
				-- On rend l'articulation à l'Animator (si lui ne l'a pas réécrite entre-temps).
				if motor.Transform == written then
					motor.Transform = rig.Base[motor] or IDENTITY
				end
				rig.Written[motor] = nil
				rig.Base[motor] = nil
			end
			continue
		end

		-- Pose de Roblox : si Transform vaut encore ce qu'on a écrit, l'Animator
		-- n'a pas touché cette articulation et on garde l'ancienne base.
		local base = motor.Transform
		if written and base == written then
			base = rig.Base[motor] or IDENTITY
		else
			rig.Base[motor] = base
		end

		local offset = IDENTITY
		if idleTrack then
			offset = IDENTITY:Lerp(RigPlayer.SampleTrack(idleTrack, ii, ia), rig.IdleWeight)
		end
		if actionTrack then
			local cf = RigPlayer.SampleTrack(actionTrack, ai, aa)
			offset = offset:Lerp(cf, actionWeight)
		end
		-- Les déplacements (bassin) suivent la taille du personnage.
		if scale ~= 1 then
			offset = offset.Rotation + offset.Position * scale
		end
		local result = base:Lerp(IDENTITY, override) * offset
		motor.Transform = result
		rig.Written[motor] = result
	end
end

RunService.PreSimulation:Connect(function(dt: number)
	local t = os.clock()
	local camera = workspace.CurrentCamera
	local focus = camera and camera.CFrame.Position
	for character, rig in rigs do
		if not character.Parent or not rig.Root.Parent then
			removeCharacter(character)
			continue
		end
		if rig.Humanoid.Health <= 0 then
			continue
		end
		if focus and (rig.Root.Position - focus).Magnitude > SETTINGS.MaxDistance then
			continue
		end
		track(rig, t)
		apply(rig, t, dt)
	end
end)
