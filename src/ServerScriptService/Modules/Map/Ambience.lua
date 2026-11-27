--[[
	Ambience.lua  (ModuleScript serveur, appelé par MapBuilder)

	Sons d'ambiance placés dans le Workspace + particules propres à
	certaines zones (braises du Volcan, brume des Nuages).

	Les sons sont des objets Sound posés dans des parts invisibles : ils
	sont positionnels, donc on entend les oiseaux en se promenant dans la
	forêt, le grondement en approchant du Volcan, etc.
	Les IDs se règlent dans Config.Sounds.

	Les sons marqués "Day" ou "Night" sont baissés ou montés par
	Environment.client.lua selon l'heure (oiseaux le jour, grillons et
	grenouilles la nuit).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapUtil = require(script.Parent.MapUtil)

local create = MapUtil.create
local part = MapUtil.part
local soundEmitter = MapUtil.soundEmitter

local SOUNDS = Config.Sounds
local GROUND_Y = Config.Map.GroundY
local HUB_RADIUS = Config.Map.HubRadius
local ZONE_DISTANCE = Config.Map.ZoneDistance
local ZONE_RADIUS = Config.Map.ZoneRadius

local Ambience = {}

local function zoneCenter(name: string): Vector3?
	for _, zone in Config.Zones do
		if zone.Name == name then
			return zone.Direction * ZONE_DISTANCE + Vector3.new(0, GROUND_Y, 0)
		end
	end
	return nil
end

local function invisibleBox(name: string, size: Vector3, position: Vector3, parent: Instance): BasePart
	return part({
		Name = name,
		Size = size,
		Position = position,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, parent)
end

local function buildSounds(folder: Instance)
	-- HUB ET FORÊT ----------------------------------------------------
	-- Vent léger, entendu partout dans la map
	soundEmitter("Wind", Vector3.new(0, GROUND_Y + 30, 0), SOUNDS.Wind, 0.25, 150, 450, nil, folder)
	-- Fontaine
	soundEmitter("Fountain", Vector3.new(0, GROUND_Y + 5, 0), SOUNDS.Fountain, 0.6, 12, 70, nil, folder)
	-- Oiseaux (le jour) et grillons (la nuit) répartis dans la forêt,
	-- entre les chemins pour ne pas tomber dans les zones.
	for i = 0, 5 do
		local a = math.rad(45 + i * 60)
		local d = HUB_RADIUS + 55 + (i % 2) * 40
		local pos = Vector3.new(math.cos(a) * d, GROUND_Y + 14, math.sin(a) * d)
		soundEmitter("Birds", pos, SOUNDS.Birds, 0.5, 25, 110, "Day", folder)
		soundEmitter("Crickets", pos - Vector3.new(0, 12, 0), SOUNDS.Crickets, 0.4, 20, 90, "Night", folder)
	end
	-- Grenouilles à l'étang, la nuit
	soundEmitter("Frogs", Config.Map.PondCenter + Vector3.new(0, 2, 0), SOUNDS.Frogs, 0.5, 15, 70, "Night", folder)

	-- ZONES -------------------------------------------------------------
	local nuages = zoneCenter("Nuages")
	if nuages then
		soundEmitter("StrongWind", nuages + Vector3.new(0, 25, 0), SOUNDS.StrongWind, 0.6, 35, 130, nil, folder)
	end
	local volcan = zoneCenter("Volcan")
	if volcan then
		soundEmitter("VolcanoRumble", volcan + Vector3.new(0, 10, 0), SOUNDS.VolcanoRumble, 0.8, 35, 150, nil, folder)
		-- Bouillonnement près des rivières de lave
		for i = 1, 4 do
			local a = i / 4 * math.pi * 2
			local pos = volcan + Vector3.new(math.cos(a), 0, math.sin(a)) * (ZONE_RADIUS / 2 + 4) + Vector3.new(0, 2, 0)
			soundEmitter("LavaBubbles", pos, SOUNDS.LavaBubbles, 0.45, 8, 45, nil, folder)
		end
	end
	local cosmos = zoneCenter("Cosmos")
	if cosmos then
		soundEmitter("Space", cosmos + Vector3.new(0, 30, 0), SOUNDS.Space, 0.7, 40, 140, nil, folder)
	end

	-- ZONE SECRÈTE --------------------------------------------------------
	local secret = Config.SecretZone
	local secretCenter = secret.Direction * secret.Distance + Vector3.new(0, GROUND_Y, 0)
	local waterfall = secretCenter - secret.Direction * (secret.Radius + secret.CliffThickness + 1)
	soundEmitter("Waterfall", waterfall + Vector3.new(0, 6, 0), SOUNDS.Waterfall, 0.9, 15, 120, nil, folder)
	soundEmitter("Crystal", secretCenter + Vector3.new(0, 10, 0), SOUNDS.Crystal, 0.5, 20, secret.Radius + 10, nil, folder)
end

local function buildZoneParticles(folder: Instance)
	-- Braises et cendres qui montent du Volcan
	local volcan = zoneCenter("Volcan")
	if volcan then
		local embers = invisibleBox("VolcanoEmbers", Vector3.new(ZONE_RADIUS * 2, 1, ZONE_RADIUS * 2), volcan + Vector3.new(0, 2, 0), folder)
		create("ParticleEmitter", {
			Name = "Embers",
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 20)),
			Size = NumberSequence.new(0.35, 0),
			Lifetime = NumberRange.new(3, 6),
			Rate = 40,
			Speed = NumberRange.new(4, 9),
			SpreadAngle = Vector2.new(25, 25),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = Vector3.new(1.5, 1, 0),
			LightEmission = 1,
		}, embers)
		create("ParticleEmitter", {
			Name = "Ash",
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			Color = ColorSequence.new(Color3.fromRGB(70, 60, 60)),
			Size = NumberSequence.new(4, 12),
			Transparency = NumberSequence.new(0.7, 1),
			Lifetime = NumberRange.new(5, 8),
			Rate = 6,
			Speed = NumberRange.new(3, 6),
			EmissionDirection = Enum.NormalId.Top,
		}, embers)
	end

	-- Brume au ras du sol dans les Nuages (en plus du brouillard client)
	local nuages = zoneCenter("Nuages")
	if nuages then
		local mist = invisibleBox("CloudMist", Vector3.new(ZONE_RADIUS * 2.2, 2, ZONE_RADIUS * 2.2), nuages + Vector3.new(0, 2, 0), folder)
		create("ParticleEmitter", {
			Name = "Mist",
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			Color = ColorSequence.new(Color3.new(1, 1, 1)),
			Size = NumberSequence.new(8, 16),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 0.75),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Lifetime = NumberRange.new(6, 9),
			Rate = 10,
			Speed = NumberRange.new(0.5, 2),
			SpreadAngle = Vector2.new(180, 10),
			RotSpeed = NumberRange.new(-10, 10),
			Rotation = NumberRange.new(0, 360),
		}, mist)
	end
end

function Ambience.Build(map: Instance)
	local folder = create("Folder", { Name = "Ambience" }, map)
	buildSounds(folder)
	buildZoneParticles(folder)
end

return Ambience
