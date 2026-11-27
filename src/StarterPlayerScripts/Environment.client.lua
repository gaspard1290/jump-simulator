--[[
	Environment.client.lua  (LocalScript)

	Tout ce qui change l'ambiance visuelle et sonore, calculé sur le
	client du joueur :

	  1) CYCLE JOUR / NUIT : l'heure (Lighting.ClockTime) avance en
	     continu, calée sur l'horloge du serveur (WorldCycle.server.lua),
	     donc tous les joueurs voient le même ciel. La lumière ambiante
	     baisse la nuit, et les lampes taguées "NightLight" s'allument.

	  2) MÉTÉO : quand le serveur passe l'attribut Workspace.Weather à
	     "Rain", une pluie de particules tombe autour de la caméra, le ciel
	     se couvre et le son de pluie monte. Pas de pluie dans le Cosmos.

	  3) AMBIANCE PAR ZONE : en approchant d'une zone, l'Atmosphere se
	     mélange progressivement avec celle de la zone :
	       Nuages  → brouillard blanc épais
	       Volcan  → air orangé et chaud
	       Cosmos  → teinte violette, air clair
	       Cristal → reflets turquoise (zone secrète)
	     Note : Lighting.FogStart / FogEnd sont ignorés par Roblox dès
	     qu'un objet Atmosphere existe. On règle donc le brouillard avec
	     Atmosphere.Density et Atmosphere.Haze, qui donnent un meilleur rendu.

	  4) SONS JOUR / NUIT : les sons tagués "AmbientSound" avec l'attribut
	     TimeOfDay = "Day" (oiseaux) ou "Night" (grillons, grenouilles)
	     montent ou baissent selon l'heure.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)

local player = Players.LocalPlayer
local rng = Random.new()

---------------------------------------------------------------------
-- Profils d'ambiance
---------------------------------------------------------------------

-- Plein jour (mêmes valeurs que MapBuilder.setupLighting)
local DAY = {
	Brightness = 2.5,
	Ambient = Color3.fromRGB(90, 90, 110),
	OutdoorAmbient = Color3.fromRGB(140, 140, 150),
	Density = 0.28,
	Haze = 1.2,
	Glare = 0.3,
	Color = Color3.fromRGB(200, 225, 255),
	Decay = Color3.fromRGB(110, 140, 190),
	Tint = Color3.new(1, 1, 1),
}

-- Pleine nuit : sombre mais on voit encore où on marche.
local NIGHT = {
	Brightness = 1,
	Ambient = Color3.fromRGB(45, 50, 85),
	OutdoorAmbient = Color3.fromRGB(70, 78, 115),
	Glare = 0,
	Haze = 0.6,
	Color = Color3.fromRGB(55, 65, 105),
	Decay = Color3.fromRGB(25, 30, 60),
	Tint = Color3.fromRGB(215, 225, 255),
}

-- Temps de pluie
local RAIN = {
	BrightnessFactor = 0.55,
	OutdoorAmbient = Color3.fromRGB(105, 110, 120),
	DensityBonus = 0.12,
	Haze = 2.6,
	Glare = 0,
	Color = Color3.fromRGB(150, 160, 175),
	Decay = Color3.fromRGB(90, 95, 110),
	Tint = Color3.fromRGB(225, 230, 240),
}

local MAP = Config.Map

local function zoneCenter(name: string): Vector3
	for _, zone in Config.Zones do
		if zone.Name == name then
			return zone.Direction * MAP.ZoneDistance
		end
	end
	return Vector3.zero
end

local SECRET = Config.SecretZone

-- inner : distance où l'effet est à 100 %, outer : où il disparaît.
local ZONE_MOODS = {
	{
		center = zoneCenter("Nuages"),
		inner = MAP.ZoneRadius,
		outer = MAP.ZoneRadius + 65,
		Density = 0.62,
		Haze = 3.6,
		Glare = 0,
		Color = Color3.fromRGB(240, 245, 255),
		Decay = Color3.fromRGB(205, 215, 235),
		Tint = Color3.fromRGB(248, 250, 255),
	},
	{
		center = zoneCenter("Volcan"),
		inner = MAP.ZoneRadius,
		outer = MAP.ZoneRadius + 55,
		Density = 0.4,
		Haze = 2.2,
		Glare = 0.6,
		Color = Color3.fromRGB(255, 170, 120),
		Decay = Color3.fromRGB(130, 50, 30),
		Tint = Color3.fromRGB(255, 230, 212),
	},
	{
		center = zoneCenter("Cosmos"),
		inner = MAP.ZoneRadius,
		outer = MAP.ZoneRadius + 55,
		Density = 0.22,
		Haze = 0.4,
		Glare = 0,
		Color = Color3.fromRGB(140, 100, 200),
		Decay = Color3.fromRGB(40, 20, 80),
		Tint = Color3.fromRGB(232, 220, 255),
		NoRain = true, -- pas de pluie dans l'espace !
	},
	{
		center = SECRET.Direction * SECRET.Distance,
		inner = SECRET.Radius,
		outer = SECRET.Radius + 30,
		Density = 0.32,
		Haze = 1.4,
		Glare = 0.2,
		Color = Color3.fromRGB(170, 255, 235),
		Decay = Color3.fromRGB(60, 140, 150),
		Tint = Color3.fromRGB(228, 255, 250),
	},
}

---------------------------------------------------------------------
-- Outils
---------------------------------------------------------------------

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smoothstep(e0: number, e1: number, x: number): number
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Heure actuelle (0-24), identique pour tous les joueurs.
local function getClock(): number
	local start = workspace:GetAttribute("DayCycleStart")
	if not start then
		return Lighting.ClockTime
	end
	local length = workspace:GetAttribute("DayLength") or Config.DayNight.DayLengthSeconds
	local startClock = workspace:GetAttribute("StartClockTime") or Config.DayNight.StartClockTime
	return (startClock + (workspace:GetServerTimeNow() - start) / length * 24) % 24
end

-- 0 en plein jour, 1 en pleine nuit, avec aube (5h-7h) et crépuscule (17h30-19h30).
local function getNightFactor(clock: number): number
	if clock < 12 then
		return 1 - smoothstep(5, 7, clock)
	end
	return smoothstep(17.5, 19.5, clock)
end

local function isLightTime(clock: number): boolean
	return clock >= Config.DayNight.NightStart or clock < Config.DayNight.NightEnd
end

-- Position du joueur au sol (ou de la caméra s'il n'a pas encore de perso).
local function getFocus(): Vector3
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		return root.Position
	end
	return workspace.CurrentCamera.CFrame.Position
end

---------------------------------------------------------------------
-- Lumières de nuit
---------------------------------------------------------------------

-- nil au départ : la première image force l'état de toutes les lampes
-- (sinon les lampadaires du hub, allumés par défaut, resteraient allumés le jour).
local lightsOn: boolean? = nil
local offMaterials: { [BasePart]: Enum.Material } = {}

local function applyLight(bulb: Instance, on: boolean)
	if not bulb:IsA("BasePart") then
		return
	end
	if not offMaterials[bulb] then
		-- Matériau "éteint" : celui d'origine, sauf s'il brille déjà.
		offMaterials[bulb] = bulb.Material == Enum.Material.Neon and Enum.Material.SmoothPlastic or bulb.Material
	end
	bulb.Material = on and Enum.Material.Neon or offMaterials[bulb]
	local color = bulb:GetAttribute(on and "OnColor" or "OffColor")
	if typeof(color) == "Color3" then
		bulb.Color = color
	end
	for _, child in bulb:GetChildren() do
		if child:IsA("Light") then
			child.Enabled = on
		end
	end
end

local function setAllLights(on: boolean)
	lightsOn = on
	for _, bulb in CollectionService:GetTagged("NightLight") do
		-- Petit décalage aléatoire : les lampes s'allument une par une.
		task.delay(rng:NextNumber(0, 2), function()
			if lightsOn == on then
				applyLight(bulb, on)
			end
		end)
	end
end

CollectionService:GetInstanceAddedSignal("NightLight"):Connect(function(bulb)
	applyLight(bulb, lightsOn == true)
end)
CollectionService:GetInstanceRemovedSignal("NightLight"):Connect(function(bulb)
	offMaterials[bulb :: BasePart] = nil
end)

---------------------------------------------------------------------
-- Pluie
---------------------------------------------------------------------

local RAIN_MAX_RATE = 700
local RAIN_AREA = 120

local rainCloud = Instance.new("Part")
rainCloud.Name = "RainCloud"
rainCloud.Anchored = true
rainCloud.CanCollide = false
rainCloud.CanQuery = false
rainCloud.CanTouch = false
rainCloud.Transparency = 1
rainCloud.Size = Vector3.new(RAIN_AREA, 1, RAIN_AREA)
rainCloud.Parent = workspace.CurrentCamera -- objet local, invisible pour les autres

local rainEmitter = Instance.new("ParticleEmitter")
rainEmitter.Name = "Rain"
rainEmitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
rainEmitter.Color = ColorSequence.new(Color3.fromRGB(205, 220, 240))
rainEmitter.Transparency = NumberSequence.new(0.35, 0.5)
rainEmitter.Size = NumberSequence.new(0.45)
rainEmitter.Squash = NumberSequence.new(2.6) -- étire les gouttes en traits
rainEmitter.Orientation = Enum.ParticleOrientation.VelocityParallel
rainEmitter.EmissionDirection = Enum.NormalId.Bottom
rainEmitter.Speed = NumberRange.new(95, 115)
rainEmitter.Lifetime = NumberRange.new(0.6, 0.7)
rainEmitter.Acceleration = Vector3.new(6, -20, 3) -- un peu de vent
rainEmitter.LightEmission = 0.1
rainEmitter.LightInfluence = 0.6
rainEmitter.Rate = 0
rainEmitter.Parent = rainCloud

local rainSound = Instance.new("Sound")
rainSound.Name = "RainSound"
rainSound.SoundId = Config.Sounds.Rain
rainSound.Looped = true
rainSound.Volume = 0
rainSound.Parent = SoundService -- non positionnel : on l'entend partout
if rainSound.SoundId ~= "" then
	rainSound:Play()
end

local rainAmount = 0 -- 0 = beau temps, 1 = pluie complète (transition douce)

---------------------------------------------------------------------
-- Sons jour / nuit
---------------------------------------------------------------------

local function updateAmbientSounds(night: number)
	for _, sound in CollectionService:GetTagged("AmbientSound") do
		if sound:IsA("Sound") then
			local base = sound:GetAttribute("BaseVolume") or 0.5
			local timeOfDay = sound:GetAttribute("TimeOfDay")
			local factor = 1
			if timeOfDay == "Day" then
				factor = (1 - night) * (1 - rainAmount * 0.7) -- les oiseaux se taisent sous la pluie
			elseif timeOfDay == "Night" then
				factor = night
			end
			sound.Volume = base * factor
		end
	end
end

---------------------------------------------------------------------
-- Boucle principale
---------------------------------------------------------------------

local soundTimer = 0

RunService.RenderStepped:Connect(function(dt)
	local camera = workspace.CurrentCamera

	-- 1) Heure
	local clock = getClock()
	Lighting.ClockTime = clock
	local night = getNightFactor(clock)
	local wantLights = isLightTime(clock)
	if wantLights ~= lightsOn then
		setAllLights(wantLights)
	end

	-- 2) Ambiance par zone : on part du jour, on mélange avec chaque zone
	local focus = getFocus()
	local flat = Vector3.new(focus.X, 0, focus.Z)
	local mood = {
		Density = DAY.Density,
		Haze = DAY.Haze,
		Glare = DAY.Glare,
		Color = DAY.Color,
		Decay = DAY.Decay,
		Tint = DAY.Tint,
	}
	local noRain = 0
	for _, zone in ZONE_MOODS do
		local w = 1 - smoothstep(zone.inner, zone.outer, (flat - zone.center).Magnitude)
		if w > 0 then
			mood.Density = lerp(mood.Density, zone.Density, w)
			mood.Haze = lerp(mood.Haze, zone.Haze, w)
			mood.Glare = lerp(mood.Glare, zone.Glare, w)
			mood.Color = mood.Color:Lerp(zone.Color, w)
			mood.Decay = mood.Decay:Lerp(zone.Decay, w)
			mood.Tint = mood.Tint:Lerp(zone.Tint, w)
			if zone.NoRain then
				noRain = math.max(noRain, w)
			end
		end
	end

	-- 3) Météo (transition sur ~5 secondes)
	local targetRain = workspace:GetAttribute("Weather") == "Rain" and 1 or 0
	rainAmount += math.clamp(targetRain - rainAmount, -dt * 0.2, dt * 0.2)
	local rain = rainAmount * (1 - noRain)

	-- 4) Mélange final : zone → nuit → pluie
	local brightness = lerp(DAY.Brightness, NIGHT.Brightness, night) * lerp(1, RAIN.BrightnessFactor, rain)
	local outdoor = DAY.OutdoorAmbient:Lerp(NIGHT.OutdoorAmbient, night)
	outdoor = outdoor:Lerp(RAIN.OutdoorAmbient:Lerp(NIGHT.OutdoorAmbient, night), rain)
	Lighting.Brightness = brightness
	Lighting.Ambient = DAY.Ambient:Lerp(NIGHT.Ambient, night)
	Lighting.OutdoorAmbient = outdoor

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		local nightColorWeight = night * 0.85 -- on garde un peu la couleur de la zone la nuit
		atmosphere.Density = mood.Density + RAIN.DensityBonus * rain
		atmosphere.Haze = lerp(lerp(mood.Haze, NIGHT.Haze, night * 0.5), RAIN.Haze, rain * 0.6)
		atmosphere.Glare = lerp(lerp(mood.Glare, NIGHT.Glare, night), RAIN.Glare, rain)
		atmosphere.Color = mood.Color:Lerp(NIGHT.Color, nightColorWeight):Lerp(RAIN.Color, rain * 0.6)
		atmosphere.Decay = mood.Decay:Lerp(NIGHT.Decay, nightColorWeight):Lerp(RAIN.Decay, rain * 0.6)
	end
	local colorCorrection = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if colorCorrection then
		colorCorrection.TintColor = mood.Tint:Lerp(NIGHT.Tint, night * 0.6):Lerp(RAIN.Tint, rain * 0.5)
	end

	-- 5) La pluie suit la caméra
	rainCloud.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 50, 0))
	rainEmitter.Rate = RAIN_MAX_RATE * rain
	rainSound.Volume = 0.6 * rain

	-- 6) Les sons n'ont pas besoin d'être mis à jour à chaque image
	soundTimer += dt
	if soundTimer > 0.25 then
		soundTimer = 0
		updateAmbientSounds(night)
	end
end)
