--[[
	Decorations.lua  (ModuleScript serveur, appelé par MapBuilder)

	Ajoute au hub et aux chemins :
	  - des guirlandes de fanions entre les lampadaires (+ ampoules)
	  - des drapeaux sur les arches des zones et 4 grands mâts autour du hub
	  - de vrais jets d'eau dans la fontaine (ParticleEmitter)
	  - des projecteurs colorés dans le bassin et des lanternes le long
	    des chemins, qui s'allument la nuit

	Ici on ne fait que CONSTRUIRE. Les animations (fanions qui bougent,
	lumières qui s'allument) tournent côté client, pour être fluides
	sans charger le réseau : voir Decorations.client.lua et
	Environment.client.lua.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapUtil = require(script.Parent.MapUtil)

local create = MapUtil.create
local part = MapUtil.part
local vCylinder = MapUtil.vCylinder
local ball = MapUtil.ball

local HUB_RADIUS = Config.Map.HubRadius
local ZONE_DISTANCE = Config.Map.ZoneDistance
local ZONE_RADIUS = Config.Map.ZoneRadius
local GROUND_Y = Config.Map.GroundY

local WATER_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local WATER_COLOR = ColorSequence.new(Color3.fromRGB(215, 240, 255), Color3.fromRGB(150, 210, 250))
local WARM_LIGHT = Color3.fromRGB(255, 205, 140)
local METAL = Color3.fromRGB(40, 40, 45)

local rng = Random.new(77)

local Decorations = {}

---------------------------------------------------------------------
-- Guirlandes de fanions
---------------------------------------------------------------------

-- Couleurs des fanions : celles des zones + blanc + jaune.
local function pennantColors(): { Color3 }
	local colors = {}
	for _, zone in Config.Zones do
		table.insert(colors, zone.Color)
	end
	table.insert(colors, Color3.fromRGB(255, 255, 255))
	table.insert(colors, Color3.fromRGB(255, 220, 70))
	return colors
end

-- Point d'une corde qui pend entre a et b (parabole, creux "sag").
local function ropePoint(a: Vector3, b: Vector3, t: number, sag: number): Vector3
	return a:Lerp(b, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
end

local function buildBunting(a: Vector3, b: Vector3, colors: { Color3 }, folder: Instance)
	local sag = 2.2
	local ropeSegments = 10
	for i = 0, ropeSegments - 1 do
		local p0 = ropePoint(a, b, i / ropeSegments, sag)
		local p1 = ropePoint(a, b, (i + 1) / ropeSegments, sag)
		part({
			Name = "Rope",
			Size = Vector3.new(0.12, 0.12, (p1 - p0).Magnitude + 0.05),
			CFrame = CFrame.lookAt((p0 + p1) / 2, p1),
			Color = Color3.fromRGB(235, 225, 200),
			CanCollide = false,
			CastShadow = false,
		}, folder)
	end

	-- Fanions triangulaires accrochés à la corde
	local count = math.floor((b - a).Magnitude / 2.3)
	for k = 1, count - 1 do
		local t = k / count
		local hingePos = ropePoint(a, b, t, sag)
		local tangent = (ropePoint(a, b, t + 0.01, sag) - hingePos).Unit
		-- Repère de la charnière : Z le long de la corde, Y vers le haut.
		local hinge = CFrame.lookAt(hingePos, hingePos + tangent)

		if k % 4 == 0 then
			-- Une petite ampoule de temps en temps (s'allume la nuit)
			local bulb = ball(hingePos - Vector3.new(0, 0.3, 0), 0.45, {
				Name = "StringBulb",
				Material = Enum.Material.SmoothPlastic,
				Color = Color3.fromRGB(225, 220, 205),
				CanCollide = false,
				CastShadow = false,
			}, folder)
			MapUtil.tagNightLight(bulb, Color3.fromRGB(255, 225, 150))
		else
			local height = 1.6
			local flag = create("WedgePart", {
				Name = "Pennant",
				Anchored = true,
				CanCollide = false,
				CastShadow = false,
				Material = Enum.Material.Fabric,
				Color = colors[(k % #colors) + 1],
				Size = Vector3.new(0.08, height, 1.4),
				-- Le coin pivoté de 180° : bord droit en haut, pointe en bas.
				CFrame = hinge * CFrame.new(0, -height / 2, 0) * CFrame.Angles(0, 0, math.pi),
			}, folder)
			-- Balancement autour de la corde (axe Z de la charnière)
			MapUtil.tagFanion(flag, hinge, Vector3.zAxis, rng:NextNumber(14, 24), rng:NextNumber(1.4, 2.2))
		end
	end
end

local function buildHubBunting(hubDeco: Instance)
	local folder = create("Folder", { Name = "Bunting" }, hubDeco)
	local colors = pennantColors()
	local lampRadius = HUB_RADIUS - 4
	local ropeY = GROUND_Y + 9.2
	-- Les 8 lampadaires du hub sont à 22,5° + i * 45° (voir MapBuilder).
	for i = 0, 7 do
		local a1 = math.rad(22.5 + i * 45)
		local a2 = math.rad(22.5 + (i + 1) * 45)
		local p1 = Vector3.new(math.cos(a1) * lampRadius, ropeY, math.sin(a1) * lampRadius)
		local p2 = Vector3.new(math.cos(a2) * lampRadius, ropeY, math.sin(a2) * lampRadius)
		buildBunting(p1, p2, colors, folder)
	end
end

---------------------------------------------------------------------
-- Drapeaux
---------------------------------------------------------------------

-- Drapeau rectangulaire sur un mât, qui ondule autour du mât.
--   base   : CFrame du pied du mât (Y vers le haut)
--   side   : +1 ou -1, de quel côté du mât flotte le drapeau
local function makeFlagpole(base: CFrame, poleHeight: number, flagSize: Vector2, color: Color3, side: number, folder: Instance)
	vCylinder(base.Position + Vector3.new(0, poleHeight / 2, 0), poleHeight, 0.35, {
		Name = "FlagPole",
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(220, 220, 225),
	}, folder)
	ball(base.Position + Vector3.new(0, poleHeight + 0.3, 0), 0.7, {
		Name = "PoleTop",
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(255, 210, 60),
	}, folder)

	local hinge = base * CFrame.new(0, poleHeight - flagSize.Y / 2 - 0.2, 0)
	local flag = part({
		Name = "Flag",
		Size = Vector3.new(flagSize.X, flagSize.Y, 0.12),
		CFrame = hinge * CFrame.new(side * (flagSize.X / 2 + 0.15), 0, 0),
		Material = Enum.Material.Fabric,
		Color = color,
		CanCollide = false,
	}, folder)
	-- Bande blanche au milieu du drapeau (elle suit la même charnière)
	local stripe = part({
		Name = "FlagStripe",
		Size = Vector3.new(flagSize.X, flagSize.Y * 0.2, 0.14),
		CFrame = flag.CFrame,
		Material = Enum.Material.Fabric,
		Color = Color3.new(1, 1, 1),
		CanCollide = false,
	}, folder)
	local angle, period = rng:NextNumber(18, 28), rng:NextNumber(1.8, 2.6)
	MapUtil.tagFanion(flag, hinge, Vector3.yAxis, angle, period)
	MapUtil.tagFanion(stripe, hinge, Vector3.yAxis, angle, period)
	-- Même phase pour les deux (lu par le client)
	local phase = rng:NextNumber(0, period)
	flag:SetAttribute("SwingPhase", phase)
	stripe:SetAttribute("SwingPhase", phase)
end

local function buildFlags(map: Instance)
	local folder = create("Folder", { Name = "Flags" }, map:FindFirstChild("Hub"))

	-- 4 grands mâts entre les chemins, juste derrière les haies.
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		local pos = Vector3.new(math.cos(a) * (HUB_RADIUS + 9), GROUND_Y, math.sin(a) * (HUB_RADIUS + 9))
		-- Repère tourné vers le centre : X = tangente au cercle.
		local base = CFrame.lookAt(pos, Vector3.new(0, GROUND_Y, 0))
		local zone = Config.Zones[i + 1]
		vCylinder(pos + Vector3.new(0, GROUND_Y + 0.5, 0), 1, 3, {
			Name = "FlagBase",
			Material = Enum.Material.Marble,
			Color = Color3.fromRGB(235, 235, 240),
		}, folder)
		makeFlagpole(base, 26, Vector2.new(7, 4.5), zone.Color, 1, folder)
	end

	-- Un petit drapeau sur chaque pilier des arches d'entrée des zones.
	for _, zone in Config.Zones do
		local archPos = zone.Direction * (HUB_RADIUS + 12)
		local archCF = CFrame.lookAt(
			Vector3.new(archPos.X, GROUND_Y, archPos.Z),
			Vector3.new(archPos.X, GROUND_Y, archPos.Z) + zone.Direction
		)
		for _, side in { -9, 9 } do
			-- Le pilier fait 16 de haut (voir MapBuilder.buildZones)
			local base = archCF * CFrame.new(side, 16, 0)
			makeFlagpole(base, 6, Vector2.new(3.4, 2.2), zone.Color, side > 0 and 1 or -1, folder)
		end
	end
end

---------------------------------------------------------------------
-- Fontaine : vrais jets d'eau
---------------------------------------------------------------------

-- Attachment dont l'axe +Y pointe vers "direction" (les ParticleEmitter
-- avec EmissionDirection = Top émettent selon cet axe).
local function aimedAttachment(holder: BasePart, position: Vector3, direction: Vector3): Attachment
	local up = direction.Unit
	local right = up:Cross(Vector3.zAxis)
	if right.Magnitude < 0.01 then
		right = Vector3.xAxis
	end
	return create("Attachment", {
		CFrame = holder.CFrame:ToObjectSpace(CFrame.fromMatrix(position, right.Unit, up)),
	}, holder)
end

local function waterEmitter(attachment: Attachment, props: { [string]: any })
	local emitter = create("ParticleEmitter", {
		Texture = WATER_TEXTURE,
		Color = WATER_COLOR,
		LightEmission = 0.25,
		LightInfluence = 0.8,
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -60, 0),
		Drag = 0.2,
	}, attachment)
	for key, value in props do
		(emitter :: any)[key] = value
	end
	return emitter
end

local function buildFountainJets(map: Instance)
	local fountain = map:FindFirstChild("Hub") and map.Hub:FindFirstChild("Fountain")
	if not fountain then
		return
	end
	-- Hauteurs reprises de MapBuilder.buildHub
	local fy = GROUND_Y + 1.2
	local waterTop = fy + 3.5
	local upperBasinTop = fy + 11.25
	local upperBasinRadius = 4.5

	local holder = part({
		Name = "Jets",
		Size = Vector3.one,
		CFrame = CFrame.new(0, waterTop, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, fountain)

	-- Eau dans la vasque du haut
	vCylinder(Vector3.new(0, upperBasinTop + 0.1, 0), 0.4, upperBasinRadius * 2 - 0.8, {
		Name = "UpperWater",
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(80, 170, 230),
		Transparency = 0.35,
		CanCollide = false,
	}, fountain)

	-- 1) Grand jet central, au-dessus de la boule
	local central = aimedAttachment(holder, Vector3.new(0, fy + 13.4, 0), Vector3.yAxis)
	waterEmitter(central, {
		Name = "CentralJet",
		Rate = 140,
		Lifetime = NumberRange.new(1.2, 1.5),
		Speed = NumberRange.new(34, 40),
		SpreadAngle = Vector2.new(5, 5),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(0.5, 0.7),
			NumberSequenceKeypoint.new(1, 0.3),
		}),
		Transparency = NumberSequence.new(0.15, 0.7),
	})

	-- 2) Huit jets en arc qui partent du bord et retombent au centre.
	-- Portée d'un tir : v² sin(2θ) / g. Avec θ = 60°, g = 60 et 11 studs
	-- à parcourir, il faut v ≈ 27,5.
	local rimRadius = 11.5
	local angle = math.rad(60)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local outward = Vector3.new(math.cos(a), 0, math.sin(a))
		local dir = -outward * math.cos(angle) + Vector3.yAxis * math.sin(angle)
		local att = aimedAttachment(holder, outward * rimRadius + Vector3.new(0, waterTop + 0.2, 0), dir)
		waterEmitter(att, {
			Name = "ArcJet",
			Rate = 45,
			Lifetime = NumberRange.new(0.8, 0.85),
			Speed = NumberRange.new(27, 28),
			SpreadAngle = Vector2.new(2, 2),
			Size = NumberSequence.new(0.5, 0.35),
			Transparency = NumberSequence.new(0.2, 0.6),
		})
	end

	-- 3) Rideau d'eau qui déborde de la vasque du haut
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		local outward = Vector3.new(math.cos(a), 0, math.sin(a))
		local att = aimedAttachment(
			holder,
			outward * (upperBasinRadius + 0.1) + Vector3.new(0, upperBasinTop, 0),
			(outward + Vector3.new(0, 0.3, 0))
		)
		waterEmitter(att, {
			Name = "Overflow",
			Rate = 30,
			Lifetime = NumberRange.new(0.5, 0.6),
			Speed = NumberRange.new(2.5, 4),
			SpreadAngle = Vector2.new(10, 10),
			Size = NumberSequence.new(0.45, 0.3),
			Transparency = NumberSequence.new(0.3, 0.75),
		})
	end

	-- 4) Brume et éclaboussures à la surface du bassin
	local mist = aimedAttachment(holder, Vector3.new(0, waterTop + 0.3, 0), Vector3.yAxis)
	waterEmitter(mist, {
		Name = "Mist",
		Rate = 12,
		Lifetime = NumberRange.new(1.5, 2.5),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(80, 80),
		Acceleration = Vector3.new(0, 0.5, 0),
		Size = NumberSequence.new(2.5, 5),
		Transparency = NumberSequence.new(0.75, 1),
	})

	-- 5) Projecteurs colorés au fond du bassin, allumés la nuit
	for i, zone in Config.Zones do
		local a = (i - 0.5) / #Config.Zones * math.pi * 2
		local bulb = part({
			Name = "PoolLight",
			Size = Vector3.new(1.2, 0.4, 1.2),
			Position = Vector3.new(math.cos(a) * 8, fy + 3.1, math.sin(a) * 8),
			Material = Enum.Material.Glass,
			Color = Color3.fromRGB(200, 200, 210),
			CanCollide = false,
		}, fountain)
		create("PointLight", { Color = zone.Color, Range = 14, Brightness = 2, Enabled = false }, bulb)
		MapUtil.tagNightLight(bulb, zone.Color, Color3.fromRGB(200, 200, 210))
	end
end

---------------------------------------------------------------------
-- Lanternes le long des chemins
---------------------------------------------------------------------

local function makeLantern(pos: Vector3, folder: Instance)
	local lantern = create("Model", { Name = "Lantern" }, folder)
	vCylinder(pos + Vector3.new(0, 3.5, 0), 7, 0.45, { Material = Enum.Material.Metal, Color = METAL }, lantern)
	part({
		Name = "Cap",
		Size = Vector3.new(2, 0.3, 2),
		Position = pos + Vector3.new(0, 8.6, 0),
		Material = Enum.Material.Metal,
		Color = METAL,
	}, lantern)
	part({
		Name = "Glass",
		Size = Vector3.new(1.5, 1.5, 1.5),
		Position = pos + Vector3.new(0, 7.7, 0),
		Material = Enum.Material.Glass,
		Transparency = 0.5,
		Color = Color3.fromRGB(255, 240, 210),
		CanCollide = false,
	}, lantern)
	local core = ball(pos + Vector3.new(0, 7.7, 0), 0.8, {
		Name = "Core",
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(225, 220, 205),
		CanCollide = false,
	}, lantern)
	create("PointLight", { Color = WARM_LIGHT, Range = 16, Brightness = 1.4, Enabled = false }, core)
	MapUtil.tagNightLight(core, Color3.fromRGB(255, 215, 140))
end

local function buildPathLanterns(map: Instance)
	local folder = create("Folder", { Name = "PathLanterns" }, map:FindFirstChild("Hub"))
	local first = HUB_RADIUS + 23
	local last = ZONE_DISTANCE - ZONE_RADIUS - 10
	for _, zone in Config.Zones do
		local dir = zone.Direction
		local side = Vector3.new(-dir.Z, 0, dir.X)
		for r = first, last, 18 do
			for _, s in { -11, 11 } do
				makeLantern(dir * r + side * s + Vector3.new(0, GROUND_Y, 0), folder)
			end
		end
	end
end

---------------------------------------------------------------------

function Decorations.Build(map: Instance)
	local hubDeco = map.Hub:FindFirstChild("Decorations") or map.Hub
	buildHubBunting(hubDeco)
	buildFlags(map)
	buildFountainJets(map)
	buildPathLanterns(map)
end

return Decorations
