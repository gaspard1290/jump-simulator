--[[
	FantasyBossClient.client.lua  (LocalScript)

	Affiche et anime les boss fantasy (dragon, démon, golem).

	Le serveur (Events/FantasyBoss.lua) pose dans le Workspace un modèle
	tagué "FantasyBoss" qui ne contient que l'arène, les pads et le point
	faible, avec des attributs : BossId, Scale, Anim, AnimStart, Rage.
	Ici, chaque client :
	  - construit le modèle du boss : les meshes importées depuis
	    blender/export/fantasy/<Id>.fbx si elles sont dans
	    ReplicatedStorage.BossMeshes, sinon des formes de secours en Parts
	  - rejoue les animations Blender (Shared/Fantasy/RigPlayer)
	  - dessine les attaques (onde de choc, projectiles) et applique le
	    recul quand le serveur dit que le joueur est touché
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Fantasy = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Fantasy")
local FantasyBosses = require(Fantasy:WaitForChild("FantasyBosses"))
local RigPlayer = require(Fantasy:WaitForChild("RigPlayer"))

local player = Players.LocalPlayer
local TAG = "FantasyBoss"

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local function now(): number
	return workspace:GetServerTimeNow()
end

---------------------------------------------------------------------
-- Boss affichés
---------------------------------------------------------------------

type Shown = {
	Fight: Model,
	Visual: Model,
	Rig: any,
	Def: any,
	Root: CFrame,
	Pieces: { any },
	Emitters: { ParticleEmitter },
	Connections: { RBXScriptConnection },
	HitUntil: number,
}

local shown: { [Model]: Shown } = {}

local visualFolder = Instance.new("Folder")
visualFolder.Name = "FantasyBossVisuals"
visualFolder.Parent = workspace

-- Modèle importé depuis le .fbx : ReplicatedStorage.BossMeshes.<Id>
local function findTemplate(id: string): Instance?
	local folder = ReplicatedStorage:FindFirstChild(FantasyBosses.MeshFolder)
	return folder and folder:FindFirstChild(id)
end

-- Fumée / braises accrochées à quelques pièces lumineuses (plus fortes en rage).
local function addEmitters(entry: Shown)
	local count = 0
	for _, piece in entry.Pieces do
		if piece.Glow and count < 6 and piece.Part.Size.Magnitude > 2.5 * entry.Rig.Scale then
			count += 1
			local emitter = Instance.new("ParticleEmitter")
			emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			emitter.Color = ColorSequence.new(entry.Def.Color)
			emitter.LightEmission = 1
			emitter.Size = NumberSequence.new(1.4 * entry.Rig.Scale, 0)
			emitter.Transparency = NumberSequence.new(0.2, 1)
			emitter.Lifetime = NumberRange.new(0.6, 1.3)
			emitter.Speed = NumberRange.new(2, 6)
			emitter.Acceleration = Vector3.new(0, 8, 0)
			emitter.SpreadAngle = Vector2.new(180, 180)
			emitter.Rate = 6
			emitter.Parent = piece.Part
			table.insert(entry.Emitters, emitter)
		end
	end
end

local function applyRage(entry: Shown)
	local rage = entry.Fight:GetAttribute("Rage") == true
	for _, piece in entry.Pieces do
		if piece.Glow then
			piece.Part.Color = if rage then piece.Color:Lerp(entry.Def.RageColor, 0.6) else piece.Color
		end
	end
	for _, emitter in entry.Emitters do
		emitter.Rate = if rage then 22 else 6
		emitter.Color = ColorSequence.new(if rage then entry.Def.RageColor else entry.Def.Color)
	end
end

local function remove(fight: Model)
	local entry = shown[fight]
	if not entry then
		return
	end
	shown[fight] = nil
	for _, connection in entry.Connections do
		connection:Disconnect()
	end
	-- Petit nuage quand le boss disparaît.
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = entry.Root.Position + Vector3.new(0, 10 * entry.Rig.Scale, 0)
	anchor.Parent = workspace.Terrain
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(entry.Def.Color)
	smoke.Size = NumberSequence.new(8, 18)
	smoke.Transparency = NumberSequence.new(0.3, 1)
	smoke.Lifetime = NumberRange.new(1, 2)
	smoke.Speed = NumberRange.new(15, 40)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Rate = 0
	smoke.Parent = anchor
	smoke:Emit(50)
	Debris:AddItem(anchor, 3)
	entry.Visual:Destroy()
end

local function add(fight: Instance)
	if not fight:IsA("Model") or shown[fight] then
		return
	end
	local id = fight:GetAttribute("BossId")
	local def = id and FantasyBosses.Get(id)
	if not def then
		return
	end
	local origin = fight:WaitForChild("Origin", 10)
	if not origin or not origin:IsA("BasePart") then
		return
	end
	local scale = fight:GetAttribute("Scale") or 1
	local rigData, anims = FantasyBosses.Load(id)
	local visual, pieces = RigPlayer.BuildVisual(rigData, findTemplate(id), scale, {
		VertexColors = fight:GetAttribute("VertexColors") ~= false,
	})
	local rig = RigPlayer.new(rigData, anims, pieces, scale)

	local entry: Shown = {
		Fight = fight,
		Visual = visual,
		Rig = rig,
		Def = def,
		Root = origin.CFrame,
		Pieces = pieces,
		Emitters = {},
		Connections = {},
		HitUntil = 0,
	}

	local function playCurrent(fade: number)
		local name = fight:GetAttribute("Anim") or "Idle"
		local start = fight:GetAttribute("AnimStart") or now()
		if not rig:Play(name, start, fade) then
			rig:Play("Idle", now(), fade)
		end
	end
	playCurrent(0)
	rig:Update(now(), entry.Root)
	visual.Parent = visualFolder
	addEmitters(entry)
	applyRage(entry)

	table.insert(entry.Connections, fight:GetAttributeChangedSignal("AnimStart"):Connect(function()
		playCurrent(0.25)
	end))
	table.insert(entry.Connections, fight:GetAttributeChangedSignal("Rage"):Connect(function()
		applyRage(entry)
	end))
	-- Coup reçu : petit sursaut, seulement si le boss ne fait rien d'autre.
	table.insert(entry.Connections, fight:GetAttributeChangedSignal("HitAt"):Connect(function()
		if rig.Name == "Idle" then
			rig:Play("Hit", now(), 0.08)
		end
		-- Flash blanc des pièces lumineuses.
		entry.HitUntil = now() + 0.18
	end))
	shown[fight] = entry
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(function(instance)
	task.spawn(add, instance)
end)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
	remove(instance :: Model)
end)
for _, instance in CollectionService:GetTagged(TAG) do
	task.spawn(add, instance)
end

RunService.RenderStepped:Connect(function()
	local t = now()
	for fight, entry in shown do
		if not fight.Parent then
			remove(fight)
			continue
		end
		local rig = entry.Rig
		-- Une animation ponctuelle est finie : retour à Idle (sauf la mort, qui reste au sol).
		if rig:IsFinished(t) and rig.Name ~= "Death" then
			rig:Play("Idle", t, 0.35)
		end
		rig:Update(t, entry.Root)

		local flash = t < entry.HitUntil
		if flash ~= (entry :: any).Flashing then
			(entry :: any).Flashing = flash
			if flash then
				for _, piece in entry.Pieces do
					if piece.Glow then
						piece.Part.Color = Color3.new(1, 1, 1)
					end
				end
			else
				applyRage(entry)
			end
		end
	end
end)

---------------------------------------------------------------------
-- Effets des attaques
---------------------------------------------------------------------

local function neonPart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = visualFolder
	return p
end

local function burst(position: Vector3, color: Color3, count: number, size: number)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new(size, 0)
	emitter.Lifetime = NumberRange.new(0.4, 0.9)
	emitter.Speed = NumberRange.new(18, 46)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3
	emitter.Rate = 0
	emitter.Parent = anchor
	emitter:Emit(count)
	Debris:AddItem(anchor, 1.5)
end

-- Onde de choc : anneau de blocs lumineux qui s'élargit + disque translucide.
local SEGMENTS = 36

local function shockwave(data)
	local origin: Vector3 = data.Origin
	local color: Color3 = data.Color
	local segments = table.create(SEGMENTS)
	for i = 1, SEGMENTS do
		segments[i] = neonPart({ Color = color, Size = Vector3.new(1.2, 2.6, 2) })
	end
	local disc = neonPart({
		Shape = Enum.PartType.Cylinder,
		Color = color,
		Transparency = 0.82,
		Size = Vector3.new(0.3, 2, 2),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
	})
	burst(origin + Vector3.new(0, 2, 0), color, 60, 3)

	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local radius = (now() - data.Start) * data.Speed
		if radius >= data.Radius then
			connection:Disconnect()
			for _, part in segments do
				part:Destroy()
			end
			disc:Destroy()
			return
		end
		radius = math.max(radius, 0.5)
		local fade = math.clamp((radius / data.Radius - 0.75) / 0.25, 0, 1)
		local length = 2 * math.pi * radius / SEGMENTS * 1.05
		for i, part in segments do
			local theta = i / SEGMENTS * math.pi * 2
			local pos = origin + Vector3.new(math.cos(theta) * radius, 1.3, math.sin(theta) * radius)
			part.Size = Vector3.new(1.2, 2.6 * (1 - fade * 0.7), length)
			part.CFrame = CFrame.lookAt(pos, pos + Vector3.new(-math.sin(theta), 0, math.cos(theta)))
			part.Transparency = 0.1 + 0.9 * fade
		end
		disc.Size = Vector3.new(0.3, radius * 2, radius * 2)
		disc.Transparency = 0.82 + 0.18 * fade
	end)
end

-- Projectiles : cercle d'alerte qui se remplit, projectile qui tombe, explosion.
local function meteors(data)
	local color: Color3 = data.Color
	local remaining = math.max(0.1, data.Delay - (now() - data.Start))
	for _, target: Vector3 in data.Targets do
		local flat = CFrame.new(target + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
		local ring = neonPart({
			Shape = Enum.PartType.Cylinder,
			Color = color,
			Transparency = 0.75,
			Size = Vector3.new(0.25, data.Radius * 2, data.Radius * 2),
			CFrame = flat,
		})
		local fillDisc = neonPart({
			Shape = Enum.PartType.Cylinder,
			Color = color,
			Transparency = 0.35,
			Size = Vector3.new(0.3, 1, 1),
			CFrame = flat + Vector3.new(0, 0.05, 0),
		})
		TweenService:Create(fillDisc, TweenInfo.new(remaining, Enum.EasingStyle.Linear), {
			Size = Vector3.new(0.3, data.Radius * 2, data.Radius * 2),
		}):Play()

		-- Le projectile part de la gueule / de l'orbe du boss, monte, puis s'abat sur la cible.
		local from: Vector3 = data.From or (target + Vector3.new(0, 120, 0))
		local ball = neonPart({ Shape = Enum.PartType.Ball, Color = color, Size = Vector3.one * 4.5, Position = from })
		local trailA = Instance.new("Attachment")
		trailA.Position = Vector3.new(0, 2, 0)
		trailA.Parent = ball
		local trailB = Instance.new("Attachment")
		trailB.Position = Vector3.new(0, -2, 0)
		trailB.Parent = ball
		local trail = Instance.new("Trail")
		trail.Attachment0 = trailA
		trail.Attachment1 = trailB
		trail.Lifetime = 0.45
		trail.LightEmission = 1
		trail.Color = ColorSequence.new(color)
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.Parent = ball
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 22
		light.Parent = ball

		local apex = from:Lerp(target, 0.5) + Vector3.new(0, 70, 0)
		local started = os.clock()
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local k = math.clamp((os.clock() - started) / remaining, 0, 1)
			-- Courbe de Bézier : départ, sommet, cible.
			local a = from:Lerp(apex, k)
			local b = apex:Lerp(target, k)
			ball.Position = a:Lerp(b, k * k * (3 - 2 * k))
			if k >= 1 then
				connection:Disconnect()
				ball:Destroy()
				ring:Destroy()
				fillDisc:Destroy()
				burst(target + Vector3.new(0, 2, 0), color, 45, 3.5)
				local flashPart = neonPart({
					Shape = Enum.PartType.Ball,
					Color = Color3.new(1, 1, 1),
					Transparency = 0.2,
					Size = Vector3.one * 3,
					Position = target + Vector3.new(0, 2, 0),
				})
				TweenService:Create(flashPart, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Size = Vector3.one * data.Radius * 2,
					Transparency = 1,
					Color = color,
				}):Play()
				Debris:AddItem(flashPart, 0.4)
			end
		end)
	end
end

local function knockback(data)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	root.AssemblyLinearVelocity = data.Velocity
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
end

local GameEvent = Remotes:WaitForChild("GameEvent", 30)
if GameEvent and GameEvent:IsA("RemoteEvent") then
	GameEvent.OnClientEvent:Connect(function(action: string, data: any)
		if action ~= "BossFX" or typeof(data) ~= "table" then
			return
		end
		if data.Kind == "Shockwave" then
			shockwave(data)
		elseif data.Kind == "Meteors" then
			meteors(data)
		elseif data.Kind == "Knockback" then
			knockback(data)
		elseif data.Kind == "Hit" then
			burst(data.Position, data.Color, 24, 2.2)
		end
	end)
end
