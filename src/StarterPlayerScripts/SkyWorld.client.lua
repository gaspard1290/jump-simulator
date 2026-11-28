--[[
	SkyWorld.client.lua  (LocalScript)

	Côté joueur du Royaume Céleste (monde 2) :
	  - ambiance violette / bleue quand l'attribut joueur "InSkyWorld"
	    (posé par le serveur) est vrai : teinte + bloom dans la caméra,
	    sans toucher à Lighting (géré par Environment.client.lua)
	  - badge "Pièces x2" en haut de l'écran
	  - animations locales : cristaux qui tournent et flottent (tag
	    SkyWorldSpin), petits cristaux en orbite (SkyWorldOrbit), nuages
	    qui dérivent (SkyWorldDrift)
	  - les éclats d'étoile trop hauts pour ton niveau sont pâles

	Les animations ne tournent que dans le monde (économie de calcul).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local SW = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SkyWorldConfig"))

local player = Players.LocalPlayer
local COLORS = SW.Colors

---------------------------------------------------------------------
-- Ambiance (caméra)
---------------------------------------------------------------------

local tint = Instance.new("ColorCorrectionEffect")
tint.Name = "SkyWorldTint"
tint.Enabled = false
local bloom = Instance.new("BloomEffect")
bloom.Name = "SkyWorldBloom"
bloom.Enabled = false
bloom.Intensity = 0
bloom.Size = 30
bloom.Threshold = 0.9

local function attachEffects()
	local camera = workspace.CurrentCamera
	if camera then
		tint.Parent = camera
		bloom.Parent = camera
	end
end
attachEffects()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(attachEffects)

local OFF = { TintColor = Color3.new(1, 1, 1), Saturation = 0, Contrast = 0, Brightness = 0 }
local ON = { TintColor = Color3.fromRGB(232, 220, 255), Saturation = 0.12, Contrast = 0.06, Brightness = 0.03 }

---------------------------------------------------------------------
-- Badge "Pièces x2"
---------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "SkyWorldHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.Parent = player:WaitForChild("PlayerGui")

local badge = Instance.new("Frame")
badge.Name = "Badge"
badge.AnchorPoint = Vector2.new(0.5, 0)
badge.Position = UDim2.new(0.5, 0, 0, -60)
badge.Size = UDim2.fromOffset(300, 44)
badge.BackgroundColor3 = Color3.fromRGB(60, 35, 120)
badge.BackgroundTransparency = 0.15
badge.Parent = gui
Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 14)
local stroke = Instance.new("UIStroke")
stroke.Color = COLORS.Cyan
stroke.Thickness = 2
stroke.Parent = badge
local gradient = Instance.new("UIGradient")
gradient.Color = ColorSequence.new(COLORS.Violet, COLORS.Blue)
gradient.Parent = badge
local label = Instance.new("TextLabel")
label.Size = UDim2.fromScale(1, 1)
label.BackgroundTransparency = 1
label.Font = Enum.Font.FredokaOne
label.TextScaled = true
label.TextColor3 = Color3.new(1, 1, 1)
label.TextStrokeTransparency = 0.4
label.Text = string.format("✨ Royaume Céleste · Pièces x%d", SW.CoinMultiplier)
label.Parent = badge
local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 6)
padding.PaddingBottom = UDim.new(0, 6)
padding.PaddingLeft = UDim.new(0, 10)
padding.PaddingRight = UDim.new(0, 10)
padding.Parent = label

local active = false

local function setActive(value: boolean)
	if value == active then
		return
	end
	active = value
	local info = TweenInfo.new(1.2, Enum.EasingStyle.Sine)
	if value then
		tint.Enabled = true
		bloom.Enabled = true
		TweenService:Create(tint, info, ON):Play()
		TweenService:Create(bloom, info, { Intensity = 0.6 }):Play()
		TweenService:Create(badge, TweenInfo.new(0.5, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0, 8) }):Play()
	else
		TweenService:Create(tint, info, OFF):Play()
		local fade = TweenService:Create(bloom, info, { Intensity = 0 })
		fade:Play()
		fade.Completed:Once(function()
			if not active then
				tint.Enabled = false
				bloom.Enabled = false
			end
		end)
		TweenService:Create(badge, TweenInfo.new(0.4), { Position = UDim2.new(0.5, 0, 0, -60) }):Play()
	end
end

player:GetAttributeChangedSignal("InSkyWorld"):Connect(function()
	setActive(player:GetAttribute("InSkyWorld") == true)
end)
setActive(player:GetAttribute("InSkyWorld") == true)

---------------------------------------------------------------------
-- Éclats trop hauts pour le niveau : pâles
---------------------------------------------------------------------

local function getLevel(): number
	local stats = player:FindFirstChild("leaderstats")
	local level = stats and stats:FindFirstChild("Niveau")
	return level and (level :: IntValue).Value or 1
end

local function refreshShard(p: Instance)
	if p:IsA("BasePart") and p.Name == "StarShard" then
		local required = p:GetAttribute("RequiredLevel") or 1
		p.LocalTransparencyModifier = getLevel() >= required and 0 or 0.75
	end
end

local function refreshAllShards()
	for _, p in CollectionService:GetTagged("SkyWorldSpin") do
		refreshShard(p)
	end
end

task.spawn(function()
	local stats = player:WaitForChild("leaderstats", 30)
	local level = stats and stats:WaitForChild("Niveau", 10)
	if level then
		(level :: IntValue).Changed:Connect(refreshAllShards)
	end
	refreshAllShards()
end)

---------------------------------------------------------------------
-- Animations locales
---------------------------------------------------------------------

type Spinner = { Part: BasePart, Base: CFrame, Speed: number, Bob: number, Phase: number }
type Orbiter = { Part: BasePart, Center: Vector3, Radius: number, Angle: number, Height: number, Speed: number }
type Drifter = { Model: Model, Speed: number }

local spinners: { [Instance]: Spinner } = {}
local orbiters: { [Instance]: Orbiter } = {}
local drifters: { [Instance]: Drifter } = {}

local function addSpinner(p: Instance)
	if not p:IsA("BasePart") then
		return
	end
	local base = p:GetAttribute("BaseCFrame")
	spinners[p] = {
		Part = p,
		Base = typeof(base) == "CFrame" and base or p.CFrame,
		Speed = math.rad(p:GetAttribute("SpinSpeed") or 30),
		Bob = p:GetAttribute("BobHeight") or 0,
		Phase = math.random() * math.pi * 2,
	}
	refreshShard(p)
end

local function addOrbiter(p: Instance)
	if not p:IsA("BasePart") then
		return
	end
	local center = p:GetAttribute("OrbitCenter")
	if typeof(center) ~= "Vector3" then
		return
	end
	local offset = p.Position - center
	orbiters[p] = {
		Part = p,
		Center = center,
		Radius = Vector3.new(offset.X, 0, offset.Z).Magnitude,
		Angle = math.atan2(offset.Z, offset.X),
		Height = offset.Y,
		Speed = p:GetAttribute("OrbitSpeed") or 0.5,
	}
end

local function addDrifter(m: Instance)
	if m:IsA("Model") then
		drifters[m] = { Model = m, Speed = m:GetAttribute("DriftSpeed") or 3 }
	end
end

local function watch(tag: string, add: (Instance) -> (), list: { [Instance]: any })
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
		list[inst] = nil
	end)
	for _, inst in CollectionService:GetTagged(tag) do
		add(inst)
	end
end
watch("SkyWorldSpin", addSpinner, spinners)
watch("SkyWorldOrbit", addOrbiter, orbiters)
watch("SkyWorldDrift", addDrifter, drifters)

local CENTER = SW.Center
local clock = 0

RunService.RenderStepped:Connect(function(dt)
	if not active then
		return
	end
	clock += dt
	for _, s in spinners do
		if s.Part.Parent then
			local bob = s.Bob > 0 and math.sin(clock * 1.5 + s.Phase) * s.Bob or 0
			s.Part.CFrame = CFrame.new(0, bob, 0) * s.Base * CFrame.Angles(0, clock * s.Speed, 0)
		end
	end
	for _, o in orbiters do
		local a = o.Angle + clock * o.Speed
		o.Part.CFrame = CFrame.new(o.Center + Vector3.new(math.cos(a) * o.Radius, o.Height + math.sin(clock * 2 + o.Angle) * 0.8, math.sin(a) * o.Radius))
			* CFrame.Angles(0, -a, 0)
	end
	-- Les nuages tournent lentement autour du centre du monde
	for _, d in drifters do
		local pivot = d.Model:GetPivot()
		local offset = pivot.Position - CENTER
		local radius = math.max(Vector3.new(offset.X, 0, offset.Z).Magnitude, 1)
		local angle = d.Speed / radius * dt
		d.Model:PivotTo(CFrame.new(CENTER) * CFrame.Angles(0, -angle, 0) * CFrame.new(-CENTER) * pivot)
	end
end)
