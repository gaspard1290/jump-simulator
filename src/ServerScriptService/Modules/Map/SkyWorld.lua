--[[
	SkyWorld.lua  (ModuleScript serveur, construction du monde 2)

	Construit le ROYAUME CÉLESTE (réglages : Shared/SkyWorldConfig.lua),
	entièrement en Luau : Parts, SpecialMesh, Terrain procédural. Aucun
	FBX à importer.

	              Île Améthyste (90°, niv. 15)
	                         |
	  Jardin d'Aurore ---- PLACE ---- Île de Brume (0°, niv. 10)
	  (180°, niv. 20)        |
	              Trône du Zénith (270°, niv. 25)

	  - mer de nuages : sol solide + centaines de "boules" de nuage,
	    bordure de nuages géants et murs invisibles
	  - place centrale : arrivée, portail retour au hub, grand cristal
	    flottant, classement local, 4 portails vers les îles
	  - arc-en-ciel au-dessus de la place
	  - parcours de nuages en spirale jusqu'au Sanctuaire des Étoiles
	  - 4 îles flottantes (dessous en Terrain), 3 jump pads chacune
	  - jump pads et nuages rebondissants sur la mer
	  - cristaux lumineux violets / bleus un peu partout

	Les portails sont tagués "SkyPortal" : c'est Modules/SkyPortals.lua
	(déjà branché dans GameServer) qui fait la téléportation et vérifie
	le niveau. Les jump pads utilisent MapUtil.makeJumpPad (gérés par
	JumpPads.client.lua comme ceux du monde 1).

	Build(map) renvoie { Board = Frame du classement, ShardSpots = {...} }
	pour le script SkyWorld.server.lua.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SW = require(ReplicatedStorage.Shared.SkyWorldConfig)
local MapUtil = require(script.Parent.MapUtil)

local create = MapUtil.create
local part = MapUtil.part
local vCylinder = MapUtil.vCylinder
local ball = MapUtil.ball
local billboard = MapUtil.billboard

local CENTER = SW.Center
local COLORS = SW.Colors

local SkyWorld = {}

export type ShardSpot = {
	Position: Vector3,
	Multiplier: number,
	RequiredLevel: number,
	Color: Color3,
}

local rng = Random.new(4242)
local shardSpots: { ShardSpot } = {}

local function addShardSpot(position: Vector3, multiplier: number, requiredLevel: number, color: Color3)
	table.insert(shardSpots, {
		Position = position + Vector3.new(0, SW.Shards.HoverHeight, 0),
		Multiplier = multiplier,
		RequiredLevel = requiredLevel,
		Color = color,
	})
end

-- Tag lu par SkyWorld.client.lua : rotation douce (attribut SpinSpeed,
-- en degrés/s) et flottement (BobHeight, en studs).
local function tagSpin(p: BasePart, speed: number, bob: number?)
	p:SetAttribute("SpinSpeed", speed)
	p:SetAttribute("BobHeight", bob or 0)
	p:SetAttribute("BaseCFrame", p.CFrame)
	CollectionService:AddTag(p, "SkyWorldSpin")
end

---------------------------------------------------------------------
-- Briques de décor
---------------------------------------------------------------------

-- Un "nuage" = grappe de boules douces (sans collision par défaut).
local function puff(center: Vector3, size: number, count: number, parent: Instance, solid: boolean?)
	local model = create("Model", { Name = "Puff" }, parent)
	for i = 1, count do
		local d = size * (i == 1 and 1 or rng:NextNumber(0.55, 0.85))
		local offset = i == 1 and Vector3.zero
			or Vector3.new(rng:NextNumber(-0.6, 0.6) * size, rng:NextNumber(-0.15, 0.25) * size, rng:NextNumber(-0.6, 0.6) * size)
		ball(center + offset, d, {
			Name = "CloudBall",
			Material = Enum.Material.SmoothPlastic,
			Color = COLORS.Cloud:Lerp(COLORS.CloudShade, rng:NextNumber(0, 0.6)),
			Transparency = 0.04,
			CanCollide = solid == true,
			CastShadow = false,
			CanQuery = solid == true,
			CanTouch = solid == true,
		}, model)
	end
	return model
end

-- Cristal : bloc allongé + pointe (SpecialMesh) en néon.
local function crystal(base: Vector3, height: number, width: number, color: Color3, tilt: Vector3, parent: Instance, light: boolean?)
	local cf = CFrame.new(base) * CFrame.Angles(tilt.X, tilt.Y, tilt.Z)
	local body = part({
		Name = "Crystal",
		Size = Vector3.new(width, height, width),
		CFrame = cf * CFrame.new(0, height / 2, 0),
		Material = Enum.Material.Neon,
		Color = color,
		Transparency = 0.12,
		CastShadow = false,
	}, parent)
	-- Pointe : un cube posé sur un coin (forme de diamant), sans mesh externe
	local tipSize = width * 0.72
	part({
		Name = "CrystalTip",
		Size = Vector3.one * tipSize,
		CFrame = cf * CFrame.new(0, height, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35.26)),
		Material = Enum.Material.Neon,
		Color = color:Lerp(Color3.new(1, 1, 1), 0.3),
		Transparency = 0.12,
		CastShadow = false,
	}, parent)
	if light then
		create("PointLight", { Color = color, Range = 18, Brightness = 1.4, Shadows = false }, body)
	end
	return body
end

local function crystalCluster(base: Vector3, scale: number, color: Color3, parent: Instance, light: boolean?)
	local model = create("Model", { Name = "CrystalCluster" }, parent)
	crystal(base, 7 * scale, 2 * scale, color, Vector3.new(0, rng:NextNumber(0, 6), 0), model, light)
	for _ = 1, rng:NextInteger(2, 4) do
		local a = rng:NextNumber(0, math.pi * 2)
		local off = Vector3.new(math.cos(a), 0, math.sin(a)) * 1.6 * scale
		local tilt = Vector3.new(math.sin(a) * 0.45, rng:NextNumber(0, 6), -math.cos(a) * 0.45)
		crystal(base + off, rng:NextNumber(3, 5) * scale, 1.3 * scale, color, tilt, model, false)
	end
	return model
end

-- Portail : anneau néon vertical + voile + dalle à toucher (tag SkyPortal).
local function makePortal(base: Vector3, facing: Vector3, color: Color3, text: string, parent: Instance): BasePart
	local folder = create("Model", { Name = "Portal" }, parent)
	local cf = CFrame.lookAt(base, base + facing)
	local radius = 5.5
	local segments = 18
	for i = 0, segments - 1 do
		local a = i / segments * math.pi * 2
		local pos = (cf * CFrame.new(math.cos(a) * radius, radius + 0.6 + math.sin(a) * radius, 0)).Position
		local tangent = cf:VectorToWorldSpace(Vector3.new(-math.sin(a), math.cos(a), 0))
		part({
			Name = "Ring",
			Size = Vector3.new(0.9, 0.9, 2 * math.pi * radius / segments + 0.3),
			CFrame = CFrame.lookAt(pos, pos + tangent),
			Material = Enum.Material.Neon,
			Color = i % 2 == 0 and color or color:Lerp(Color3.new(1, 1, 1), 0.4),
			CanCollide = false,
		}, folder)
	end
	local veil = part({
		Name = "Veil",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, radius * 2 - 0.6, radius * 2 - 0.6),
		CFrame = cf * CFrame.new(0, radius + 0.6, 0) * CFrame.Angles(0, math.rad(90), 0),
		Material = Enum.Material.ForceField,
		Color = color,
		Transparency = 0.15,
		CanCollide = false,
		CastShadow = false,
	}, folder)
	create("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(color, COLORS.Cyan),
		Size = NumberSequence.new(0.6, 0),
		Lifetime = NumberRange.new(1, 1.8),
		Rate = 26,
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 1,
	}, veil)
	create("PointLight", { Color = color, Range = 16, Brightness = 1.8 }, veil)

	local pad = vCylinder(base + Vector3.new(0, 0.7, 0), 0.6, 9, {
		Name = "PortalPad",
		Material = Enum.Material.Neon,
		Color = color,
	}, folder)
	billboard(pad, text, Color3.new(1, 1, 1), UDim2.fromScale(18, 3.6), 13.5).Name = "PortalLabel"
	return pad
end

local function tagPortal(pad: BasePart, requiredLevel: number, destination: Vector3, label: string, notice: string?)
	pad:SetAttribute("RequiredLevel", requiredLevel)
	pad:SetAttribute("Destination", destination)
	pad:SetAttribute("Label", label)
	if notice then
		pad:SetAttribute("Notice", notice)
	end
	CollectionService:AddTag(pad, "SkyPortal")
end

---------------------------------------------------------------------
-- 1) Mer de nuages
---------------------------------------------------------------------

local function buildSea(parent: Instance)
	local folder = create("Folder", { Name = "CloudSea" }, parent)
	local r = SW.SeaRadius

	-- Sol solide (on marche dessus), un peu sous la surface des boules
	vCylinder(CENTER - Vector3.new(0, 3, 0), 6, r * 2, {
		Name = "CloudFloor",
		Material = Enum.Material.SmoothPlastic,
		Color = COLORS.Cloud,
	}, folder)
	-- Dessous ondulé, visible de loin (sans collision)
	vCylinder(CENTER - Vector3.new(0, 10, 0), 10, r * 2 - 30, {
		Name = "CloudBelly",
		Material = Enum.Material.SmoothPlastic,
		Color = COLORS.CloudShade,
		CanCollide = false,
		CastShadow = false,
	}, folder)

	-- Boules de nuage à moitié enfoncées : la surface "moutonne"
	local surface = create("Folder", { Name = "Surface" }, folder)
	for _ = 1, 230 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = math.sqrt(rng:NextNumber(0.06, 1)) * (r - 10)
		local size = rng:NextNumber(10, 22)
		ball(CENTER + Vector3.new(math.cos(a) * d, -size * 0.42, math.sin(a) * d), size, {
			Name = "CloudBall",
			Material = Enum.Material.SmoothPlastic,
			Color = COLORS.Cloud:Lerp(COLORS.CloudShade, rng:NextNumber(0, 0.7)),
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}, surface)
	end

	-- Bordure : nuages géants tout autour (c'est le "bout du monde")
	local rim = create("Folder", { Name = "Rim" }, folder)
	local rimCount = 40
	for i = 1, rimCount do
		local a = i / rimCount * math.pi * 2
		local pos = CENTER + Vector3.new(math.cos(a) * (r + 4), rng:NextNumber(4, 14), math.sin(a) * (r + 4))
		puff(pos, rng:NextNumber(30, 46), 4, rim)
	end
	-- Murs invisibles pour ne pas tomber de la mer
	local wallCount = 48
	local wallLength = 2 * math.pi * (r + 2) / wallCount + 4
	for i = 1, wallCount do
		local a = i / wallCount * math.pi * 2
		local pos = CENTER + Vector3.new(math.cos(a) * (r + 2), 60, math.sin(a) * (r + 2))
		part({
			Name = "InvisibleWall",
			Size = Vector3.new(wallLength, 130, 2),
			CFrame = CFrame.lookAt(pos, Vector3.new(CENTER.X, pos.Y, CENTER.Z)),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
		}, rim)
	end

	-- Nuages qui dérivent au-dessus (décor lointain, animés par le client)
	local drift = create("Folder", { Name = "DriftClouds" }, folder)
	for _ = 1, 16 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(60, r + 120)
		local model = puff(CENTER + Vector3.new(math.cos(a) * d, rng:NextNumber(70, 260), math.sin(a) * d), rng:NextNumber(18, 34), 5, drift)
		model:SetAttribute("DriftSpeed", rng:NextNumber(2, 5))
		CollectionService:AddTag(model, "SkyWorldDrift")
	end

	-- Paillettes d'étoiles flottant au-dessus de toute la mer
	local sparkle = part({
		Name = "StarDust",
		Size = Vector3.new(r * 1.8, 1, r * 1.8),
		Position = CENTER + Vector3.new(0, 30, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	create("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(COLORS.Violet, COLORS.Cyan),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.7), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0.2),
		Lifetime = NumberRange.new(5, 8),
		Rate = 60,
		Speed = NumberRange.new(0.5, 2),
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 1,
	}, sparkle)

	-- Cristaux plantés dans les nuages (évite la place et le parcours)
	local crystals = create("Folder", { Name = "Crystals" }, folder)
	local palette = { COLORS.Violet, COLORS.Blue, COLORS.Cyan, COLORS.Pink }
	for i = 1, 34 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(SW.PlazaRadius + 50, r - 16)
		local base = CENTER + Vector3.new(math.cos(a) * d, -1, math.sin(a) * d)
		crystalCluster(base, rng:NextNumber(0.9, 2), palette[(i % #palette) + 1], crystals, i % 4 == 0)
	end

	-- Jump pads de la mer + nuages rebondissants
	local pads = create("Folder", { Name = "SeaPads" }, folder)
	local seaPad = SW.SeaPad
	for i = 1, seaPad.Count do
		local a = (i - 0.5) / seaPad.Count * math.pi * 2
		MapUtil.makeJumpPad(CENTER + Vector3.new(math.cos(a) * seaPad.Distance, 0.5, math.sin(a) * seaPad.Distance), seaPad, pads)
	end
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2 + 0.3
		local d = rng:NextNumber(175, r - 25) -- au-delà des îles
		local pos = CENTER + Vector3.new(math.cos(a) * d, 0.5, math.sin(a) * d)
		local pad = MapUtil.makeJumpPad(pos, SW.BounceCloud, pads)
		pad.Name = "BounceCloud"
		pad.Material = Enum.Material.SmoothPlastic
		puff(pos + Vector3.new(0, -1.5, 0), 9, 4, pad.Parent :: Instance)
	end

	-- Éclats d'étoile sur la mer
	for _ = 1, SW.Shards.SeaCount do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(SW.PlazaRadius + 8, r - 20)
		addShardSpot(CENTER + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d), 1, SW.RequiredLevel, COLORS.Cyan)
	end
end

---------------------------------------------------------------------
-- 2) Place centrale
---------------------------------------------------------------------

local function buildLeaderboard(parent: Instance, position: Vector3): Frame
	local board = part({
		Name = "LocalLeaderboard",
		Size = Vector3.new(20, 14, 1),
		CFrame = CFrame.lookAt(position, Vector3.new(CENTER.X, position.Y, CENTER.Z)),
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(40, 25, 80),
		Transparency = 0.15,
	}, parent)
	-- Cadre néon
	for _, offset in { Vector3.new(0, 7.3, 0), Vector3.new(0, -7.3, 0) } do
		part({
			Name = "Frame",
			Size = Vector3.new(21, 0.6, 1.2),
			CFrame = board.CFrame * CFrame.new(offset),
			Material = Enum.Material.Neon,
			Color = COLORS.Violet,
			CanCollide = false,
		}, parent)
	end
	for _, x in { -10.3, 10.3 } do
		part({
			Name = "Frame",
			Size = Vector3.new(0.6, 15.2, 1.2),
			CFrame = board.CFrame * CFrame.new(x, 0, 0),
			Material = Enum.Material.Neon,
			Color = COLORS.Blue,
			CanCollide = false,
		}, parent)
	end
	-- Pied
	part({
		Name = "Stand",
		Size = Vector3.new(2, position.Y - CENTER.Y - 7, 2),
		Position = Vector3.new(position.X, (position.Y - 7 + CENTER.Y) / 2, position.Z),
		Material = Enum.Material.Marble,
		Color = Color3.fromRGB(225, 215, 250),
	}, parent)

	local gui = create("SurfaceGui", {
		Name = "BoardGui",
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 30,
		LightInfluence = 0,
	}, board)
	create("TextLabel", {
		Name = "Title",
		Size = UDim2.new(1, 0, 0.16, 0),
		BackgroundTransparency = 1,
		Text = "👑 Classement du Royaume",
		TextColor3 = Color3.fromRGB(255, 225, 120),
		TextScaled = true,
		Font = Enum.Font.FredokaOne,
		TextStrokeTransparency = 0.3,
	}, gui)
	create("TextLabel", {
		Name = "Subtitle",
		Size = UDim2.new(1, 0, 0.07, 0),
		Position = UDim2.fromScale(0, 0.16),
		BackgroundTransparency = 1,
		Text = "Pièces gagnées ici pendant la session · x" .. SW.CoinMultiplier .. " dans ce monde",
		TextColor3 = Color3.fromRGB(200, 190, 255),
		TextScaled = true,
		Font = Enum.Font.GothamMedium,
	}, gui)
	local list = create("Frame", {
		Name = "Rows",
		Size = UDim2.new(0.92, 0, 0.72, 0),
		Position = UDim2.fromScale(0.04, 0.25),
		BackgroundTransparency = 1,
	}, gui)
	create("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, list)
	for i = 1, SW.Leaderboard.Rows do
		local row = create("Frame", {
			Name = "Row" .. i,
			LayoutOrder = i,
			Size = UDim2.new(1, 0, 1 / SW.Leaderboard.Rows, -4),
			BackgroundColor3 = i % 2 == 0 and Color3.fromRGB(70, 45, 130) or Color3.fromRGB(55, 35, 110),
			BackgroundTransparency = 0.25,
		}, list)
		create("UICorner", { CornerRadius = UDim.new(0, 8) }, row)
		create("TextLabel", {
			Name = "Rank",
			Size = UDim2.new(0.12, 0, 1, 0),
			BackgroundTransparency = 1,
			Text = "#" .. i,
			TextColor3 = i == 1 and Color3.fromRGB(255, 215, 60) or Color3.new(1, 1, 1),
			TextScaled = true,
			Font = Enum.Font.FredokaOne,
		}, row)
		create("TextLabel", {
			Name = "PlayerName",
			Size = UDim2.new(0.56, 0, 1, 0),
			Position = UDim2.fromScale(0.13, 0),
			BackgroundTransparency = 1,
			Text = "—",
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Color3.new(1, 1, 1),
			TextScaled = true,
			Font = Enum.Font.GothamBold,
		}, row)
		create("TextLabel", {
			Name = "Score",
			Size = UDim2.new(0.3, 0, 1, 0),
			Position = UDim2.fromScale(0.69, 0),
			BackgroundTransparency = 1,
			Text = "",
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = COLORS.Cyan,
			TextScaled = true,
			Font = Enum.Font.FredokaOne,
		}, row)
	end
	return list
end

local function buildPlaza(parent: Instance): Frame
	local folder = create("Folder", { Name = "Plaza" }, parent)
	local r = SW.PlazaRadius

	vCylinder(CENTER + Vector3.new(0, 0.5, 0), 2, r * 2, {
		Name = "PlazaFloor",
		Material = Enum.Material.Marble,
		Color = Color3.fromRGB(232, 225, 252),
	}, folder)
	vCylinder(CENTER + Vector3.new(0, 1.55, 0), 0.12, r * 2 - 10, {
		Name = "PlazaInlay",
		Material = Enum.Material.Glass,
		Color = COLORS.Blue,
		Transparency = 0.4,
		CanCollide = false,
	}, folder)
	vCylinder(CENTER + Vector3.new(0, 1.2, 0), 0.6, r * 2 + 1.5, {
		Name = "NeonEdge",
		Material = Enum.Material.Neon,
		Color = COLORS.Violet,
		CanCollide = false,
	}, folder)

	-- Colonnes de marbre surmontées d'orbes lumineuses
	for i = 1, 8 do
		local a = (i + 0.5) / 8 * math.pi * 2
		local base = CENTER + Vector3.new(math.cos(a) * (r - 2), 1.5, math.sin(a) * (r - 2))
		vCylinder(base + Vector3.new(0, 7, 0), 14, 2.4, {
			Name = "Column",
			Material = Enum.Material.Marble,
			Color = Color3.fromRGB(245, 240, 255),
		}, folder)
		local orb = ball(base + Vector3.new(0, 15.5, 0), 2.6, {
			Name = "Orb",
			Material = Enum.Material.Neon,
			Color = i % 2 == 0 and COLORS.Violet or COLORS.Cyan,
			CanCollide = false,
		}, folder)
		create("PointLight", { Color = orb.Color, Range = 20, Brightness = 1.2 }, orb)
	end

	-- Grand cristal flottant au centre (tourne, animé par le client)
	local core = part({
		Name = "SkyCore",
		Size = Vector3.new(6, 6, 6),
		CFrame = CFrame.new(CENTER + Vector3.new(0, 16, 0)) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		Material = Enum.Material.Neon,
		Color = COLORS.Violet,
		Transparency = 0.1,
		CanCollide = false,
	}, folder)
	create("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Scale = Vector3.new(0.75, 1.7, 0.75) }, core)
	create("PointLight", { Color = COLORS.Violet, Range = 40, Brightness = 2.5 }, core)
	create("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(COLORS.Violet, COLORS.Cyan),
		Size = NumberSequence.new(1, 0),
		Lifetime = NumberRange.new(1.5, 2.5),
		Rate = 30,
		Speed = NumberRange.new(4, 8),
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 1,
	}, core)
	tagSpin(core, 40, 1.5)
	-- Petits cristaux en orbite autour du grand cristal (animés par le client)
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local shard = part({
			Name = "OrbitCrystal",
			Size = Vector3.new(1.4, 2.6, 1.4),
			CFrame = CFrame.new(CENTER + Vector3.new(math.cos(a) * 8, 16 + math.sin(a * 2) * 1.5, math.sin(a) * 8)),
			Material = Enum.Material.Neon,
			Color = i % 2 == 0 and COLORS.Cyan or COLORS.Pink,
			CanCollide = false,
			CastShadow = false,
		}, folder)
		create("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Scale = Vector3.new(0.8, 1.3, 0.8) }, shard)
		shard:SetAttribute("OrbitCenter", CENTER + Vector3.new(0, 16, 0))
		shard:SetAttribute("OrbitSpeed", 0.6)
		CollectionService:AddTag(shard, "SkyWorldOrbit")
	end
	-- Pilier de lumière sous le cristal
	vCylinder(CENTER + Vector3.new(0, 7, 0), 12, 3, {
		Name = "LightBeam",
		Material = Enum.Material.Neon,
		Color = COLORS.Violet,
		Transparency = 0.7,
		CanCollide = false,
		CastShadow = false,
	}, folder)
	vCylinder(CENTER + Vector3.new(0, 2, 0), 1, 9, {
		Name = "CoreBase",
		Material = Enum.Material.Marble,
		Color = Color3.fromRGB(200, 185, 245),
	}, folder)

	-- Titre
	local title = part({
		Name = "Title",
		Size = Vector3.one,
		Position = CENTER + Vector3.new(0, 34, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	billboard(title, "✨ ROYAUME CÉLESTE ✨", Color3.fromRGB(220, 190, 255), UDim2.fromScale(46, 9), 0)
	billboard(title, string.format("Monde 2 · Pièces x%d", SW.CoinMultiplier), COLORS.Cyan, UDim2.fromScale(30, 4), -7)

	-- Portail retour au hub (au sud-ouest de la place, entre deux îles)
	local backDir = Vector3.new(-1, 0, 1).Unit
	local backBase = CENTER + Vector3.new(0, 1.5, 0) + backDir * (r - 6)
	local back = makePortal(backBase, -backDir, Color3.fromRGB(255, 255, 255), "🏠 Retour au hub", folder)
	tagPortal(back, 1, SW.HubReturnPoint, "Hub")

	-- 4 portails vers les îles, au bord de la place, tournés vers le centre
	local portals = create("Folder", { Name = "IslandPortals" }, folder)
	for _, island in SW.Islands do
		local a = math.rad(island.Angle)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local base = CENTER + Vector3.new(0, 1.5, 0) + dir * (r - 7)
		local pad = makePortal(base, -dir, island.Color, string.format("☁️ %s\n🔒 Niveau %d", island.Label, island.RequiredLevel), portals)
		local top = SW.GetIslandTop(island)
		local side = Vector3.new(-dir.Z, 0, dir.X)
		tagPortal(pad, island.RequiredLevel, top + side * 10, island.Label, "Saute du bord pour retomber sur la mer de nuages !")
	end

	-- Classement local (au sud-est de la place, face au centre)
	local boardPos = CENTER + Vector3.new(r * 0.55, 9.5, r * 0.55)
	return buildLeaderboard(folder, boardPos)
end

---------------------------------------------------------------------
-- 3) Arc-en-ciel au-dessus de la place
---------------------------------------------------------------------

local function buildRainbow(parent: Instance)
	local folder = create("Folder", { Name = "Rainbow" }, parent)
	local bands = {
		Color3.fromRGB(255, 120, 150),
		Color3.fromRGB(255, 180, 110),
		Color3.fromRGB(255, 240, 130),
		Color3.fromRGB(140, 255, 170),
		Color3.fromRGB(120, 210, 255),
		Color3.fromRGB(150, 140, 255),
		Color3.fromRGB(210, 130, 255),
	}
	local segments = 22
	local axisCF = CFrame.new(CENTER + Vector3.new(0, -4, 40)) -- l'arc passe au-dessus du sud de la place
	for b, color in bands do
		local radius = 70 - b * 2.2
		for i = 0, segments - 1 do
			local a0 = i / segments * math.pi
			local a1 = (i + 1) / segments * math.pi
			local p0 = (axisCF * CFrame.new(math.cos(a0) * radius, math.sin(a0) * radius, 0)).Position
			local p1 = (axisCF * CFrame.new(math.cos(a1) * radius, math.sin(a1) * radius, 0)).Position
			part({
				Name = "Band",
				Size = Vector3.new(2.2, 0.5, (p1 - p0).Magnitude + 0.2),
				CFrame = CFrame.lookAt((p0 + p1) / 2, p1),
				Material = Enum.Material.Neon,
				Color = color,
				Transparency = 0.35,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			}, folder)
		end
	end
	-- Un gros nuage à chaque pied de l'arc-en-ciel
	puff(CENTER + Vector3.new(-62, 2, 40), 22, 5, folder)
	puff(CENTER + Vector3.new(62, 2, 40), 22, 5, folder)
end

---------------------------------------------------------------------
-- 4) Parcours de nuages en spirale + Sanctuaire des Étoiles
---------------------------------------------------------------------

local function buildParkour(parent: Instance)
	local folder = create("Folder", { Name = "CloudParkour" }, parent)
	local cfg = SW.Parkour
	-- Départ au nord-est de la place (entre les portails Brume et Zénith)
	local startAngle = math.rad(-45)
	local lastPos = CENTER
	local a = startAngle
	for i = 1, cfg.Steps do
		local radius = cfg.StartRadius + cfg.RadiusGrowth * i
		if i > 1 then
			a += cfg.StepSpacing / radius -- même écart entre marches, quel que soit le rayon
		end
		local pos = CENTER + Vector3.new(math.cos(a) * radius, cfg.StepHeight * i - 1, math.sin(a) * radius)
		local size = i % 7 == 0 and 16 or 12
		local step = part({
			Name = "CloudStep" .. i,
			Size = Vector3.new(size, 2, size),
			CFrame = CFrame.new(pos) * CFrame.Angles(0, -a, 0),
			Material = Enum.Material.SmoothPlastic,
			Color = COLORS.Cloud,
		}, folder)
		-- Petites boules pour l'aspect nuage
		for _ = 1, 3 do
			ball(pos + Vector3.new(rng:NextNumber(-size / 2.5, size / 2.5), -0.6, rng:NextNumber(-size / 2.5, size / 2.5)), rng:NextNumber(4, 7), {
				Name = "CloudBall",
				Material = Enum.Material.SmoothPlastic,
				Color = COLORS.Cloud:Lerp(COLORS.CloudShade, 0.4),
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			}, folder)
		end
		-- Toutes les 5 marches : un cristal repère (et un éclat)
		if i % 5 == 0 then
			local outward = ((pos - CENTER) * Vector3.new(1, 0, 1)).Unit
			crystalCluster(pos + Vector3.new(0, 1, 0) + outward * 4, 0.6, COLORS.Pink, folder, true)
			addShardSpot(pos + Vector3.new(0, 1, 0), 2, SW.RequiredLevel, COLORS.Pink)
		end
		lastPos = pos
	end

	-- Sanctuaire au sommet
	-- Dans le prolongement de la dernière marche, vers l'extérieur
	local sr = cfg.SanctuaryRadius
	local flat = (lastPos - CENTER) * Vector3.new(1, 0, 1)
	local sanctuaryCenter = CENTER + flat.Unit * (flat.Magnitude + sr + 4) + Vector3.new(0, lastPos.Y - CENTER.Y + cfg.StepHeight, 0)
	vCylinder(sanctuaryCenter - Vector3.new(0, 1, 0), 2, sr * 2, {
		Name = "SanctuaryFloor",
		Material = Enum.Material.Marble,
		Color = Color3.fromRGB(250, 240, 255),
	}, folder)
	vCylinder(sanctuaryCenter - Vector3.new(0, 0.1, 0), 0.4, sr * 2 + 1, {
		Name = "SanctuaryEdge",
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 225, 120),
		CanCollide = false,
	}, folder)
	puff(sanctuaryCenter - Vector3.new(0, 5, 0), sr * 1.6, 6, folder)
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		crystalCluster(sanctuaryCenter + Vector3.new(math.cos(a) * (sr - 3), 0, math.sin(a) * (sr - 3)), 0.9, Color3.fromRGB(255, 225, 120), folder, i % 2 == 0)
	end
	local star = part({
		Name = "SanctuaryStar",
		Size = Vector3.new(4, 4, 4),
		CFrame = CFrame.new(sanctuaryCenter + Vector3.new(0, 9, 0)),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 225, 120),
		CanCollide = false,
	}, folder)
	create("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Scale = Vector3.new(1, 1, 1) }, star)
	create("PointLight", { Color = star.Color, Range = 30, Brightness = 2 }, star)
	tagSpin(star, 60, 1)
	local label = part({
		Name = "SanctuaryLabel",
		Size = Vector3.one,
		Position = sanctuaryCenter + Vector3.new(0, 16, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	billboard(label, "⭐ Sanctuaire des Étoiles ⭐", Color3.fromRGB(255, 225, 120), UDim2.fromScale(28, 5), 0)
	for i = 1, SW.Shards.SanctuaryCount do
		local a = i / SW.Shards.SanctuaryCount * math.pi * 2
		addShardSpot(sanctuaryCenter + Vector3.new(math.cos(a) * (sr * 0.5), 0, math.sin(a) * (sr * 0.5)), SW.Shards.SanctuaryMultiplier, SW.RequiredLevel, Color3.fromRGB(255, 225, 120))
	end
	-- Panneau au pied du parcours
	local startA = startAngle
	local signPos = CENTER + Vector3.new(math.cos(startA) * (cfg.StartRadius - 9), 6, math.sin(startA) * (cfg.StartRadius - 9))
	local sign = part({
		Name = "ParkourSign",
		Size = Vector3.one,
		Position = signPos,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	billboard(sign, "☁️ Escalier de nuages ⬆️\nÉclats x" .. SW.Shards.SanctuaryMultiplier .. " au sommet", Color3.new(1, 1, 1), UDim2.fromScale(20, 4), 0)
end

---------------------------------------------------------------------
-- 5) Îles flottantes
---------------------------------------------------------------------

-- Dessous rocheux en Terrain procédural (boules bruitées). Si le
-- Terrain refuse (hors limites), on retombe sur des disques en Parts.
local function terrainUnderside(top: Vector3, radius: number, seed: number, folder: Instance): boolean
	local terrain = workspace.Terrain
	local ok = pcall(function()
		local layers = 7
		for i = 0, layers - 1 do
			local t = i / layers
			local layerR = radius * (1 - t * 0.82)
			local y = top.Y - 4 - i * radius * 0.16
			local blobs = math.max(3, math.floor(9 * (1 - t)))
			for j = 1, blobs do
				local a = j / blobs * math.pi * 2 + seed
				local n = math.noise(seed * 0.37, i * 0.61, j * 0.83) -- -1..1
				local d = layerR * (0.45 + 0.2 * n)
				local pos = Vector3.new(top.X + math.cos(a) * d, y + n * 2, top.Z + math.sin(a) * d)
				terrain:FillBall(pos, layerR * (0.55 + 0.15 * n), i < 2 and Enum.Material.Rock or Enum.Material.Basalt)
			end
			terrain:FillBall(Vector3.new(top.X, y, top.Z), layerR * 0.7, Enum.Material.Rock)
		end
		-- Cristaux de terrain qui pendent sous l'île
		terrain:FillBall(Vector3.new(top.X, top.Y - radius * 1.25, top.Z), radius * 0.18, Enum.Material.Glacier)
	end)
	if not ok then
		for i = 1, 6 do
			local t = i / 6
			vCylinder(top - Vector3.new(0, 3 + i * 3.5, 0), 3.6, radius * 2 * (1 - t * 0.85), {
				Name = "IslandRock",
				Material = Enum.Material.Rock,
				Color = Color3.fromRGB(110, 100, 130):Lerp(Color3.fromRGB(60, 55, 80), t),
			}, folder)
		end
	end
	return ok
end

local function buildIsland(island, index: number, parent: Instance)
	local folder = create("Folder", { Name = island.Name }, parent)
	local top = SW.GetIslandTop(island)
	local r = island.Radius
	local color = island.Color

	-- Plateau + bordure néon
	vCylinder(top - Vector3.new(0, 1.5, 0), 3, r * 2, {
		Name = "IslandFloor",
		Material = island.Floor,
		Color = Color3.fromRGB(235, 230, 255):Lerp(color, 0.25),
	}, folder)
	vCylinder(top - Vector3.new(0, 0.05, 0), 0.3, r * 2 + 1.2, {
		Name = "NeonEdge",
		Material = Enum.Material.Neon,
		Color = color,
		CanCollide = false,
	}, folder)
	terrainUnderside(top - Vector3.new(0, 2, 0), r, index * 11.3, folder)
	-- Collier de nuages sous le bord
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		puff(top + Vector3.new(math.cos(a) * (r - 2), -5, math.sin(a) * (r - 2)), rng:NextNumber(9, 14), 3, folder)
	end

	-- Cristaux au bord
	for i = 1, 7 do
		local a = i / 7 * math.pi * 2 + 0.4
		crystalCluster(top + Vector3.new(math.cos(a) * (r - 4), 0, math.sin(a) * (r - 4)), rng:NextNumber(0.8, 1.3), color, folder, i % 3 == 0)
	end
	-- Rochers flottants autour (tournent lentement)
	for _ = 1, 5 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(r + 8, r + 16)
		local rock = part({
			Name = "FloatingCrystal",
			Size = Vector3.new(3, 5, 3),
			CFrame = CFrame.new(top + Vector3.new(math.cos(a) * d, rng:NextNumber(-12, 6), math.sin(a) * d)),
			Material = Enum.Material.Neon,
			Color = color,
			Transparency = 0.2,
			CanCollide = false,
		}, folder)
		create("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Scale = Vector3.new(0.7, 1.4, 0.7) }, rock)
		tagSpin(rock, rng:NextNumber(20, 50), rng:NextNumber(0.8, 2))
	end

	-- Mât gradué + 3 jump pads tournés vers la place
	local maxPadHeight = island.PadBoost ^ 2 / (2 * workspace.Gravity)
	local poleHeight = math.ceil((maxPadHeight + 20) / 50) * 50
	MapUtil.makeHeightPole(top, poleHeight, 50, color, folder)
	local a0 = math.rad(island.Angle) + math.pi -- vers la place
	for i = -1, 1 do
		local a = a0 + i * 0.8
		MapUtil.makeJumpPad(top + Vector3.new(math.cos(a) * (r * 0.55), 0.5, math.sin(a) * (r * 0.55)), island, folder)
	end

	-- Nom
	local title = part({
		Name = "Title",
		Size = Vector3.one,
		Position = top + Vector3.new(0, 26, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	billboard(title, string.format("☁️ %s ☁️\nNiveau %d+ · éclats x%d", island.Label, island.RequiredLevel, island.ShardMultiplier), color, UDim2.fromScale(30, 6), 0)

	-- Portail retour vers la place (côté extérieur de l'île)
	local outward = Vector3.new(math.cos(math.rad(island.Angle)), 0, math.sin(math.rad(island.Angle)))
	local back = makePortal(top + outward * (r - 7), -outward, Color3.fromRGB(255, 255, 255), "✨ Retour à la place", folder)
	tagPortal(back, 1, SW.GetPlazaArrival(), "Royaume", "Bienvenue sur la place du Royaume !")

	for _ = 1, SW.Shards.PerIsland do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(6, r - 6)
		addShardSpot(top + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d), island.ShardMultiplier, island.RequiredLevel, color)
	end
end

---------------------------------------------------------------------
-- 6) Portail du hub (monde 1 -> monde 2)
---------------------------------------------------------------------

local function buildHubPortal(map: Instance)
	local hub = map:FindFirstChild("Hub") or map
	local folder = create("Folder", { Name = "SkyWorldPortal" }, hub)
	local dir = SW.HubPortalDirection
	local base = dir * Config.SkyPortals.HubDistance + Vector3.new(0, Config.Map.GroundY + 1.2, 0)
	local pad = makePortal(
		base,
		-dir,
		COLORS.Violet,
		string.format("✨ Royaume Céleste (Monde 2)\nPièces x%d · 🔒 Niveau %d", SW.CoinMultiplier, SW.RequiredLevel),
		folder
	)
	tagPortal(pad, SW.RequiredLevel, SW.GetPlazaArrival(), "Royaume Céleste", string.format("Monde 2 : toutes tes pièces sont x%d ici !", SW.CoinMultiplier))
	-- Petits nuages autour du portail pour qu'on le repère
	local side = Vector3.new(-dir.Z, 0, dir.X)
	puff(base + Vector3.new(0, 1, 0) + dir * 4 + side * 7, 5, 3, folder)
	puff(base + Vector3.new(0, 1, 0) + dir * 4 - side * 7, 5, 3, folder)
end

---------------------------------------------------------------------

function SkyWorld.Build(map: Instance)
	local start = os.clock()
	local folder = create("Folder", { Name = "SkyWorld" }, map)
	buildSea(folder)
	local board = buildPlaza(folder)
	buildRainbow(folder)
	buildParkour(folder)
	local islands = create("Folder", { Name = "Islands" }, folder)
	for index, island in SW.Islands do
		buildIsland(island, index, islands)
	end
	buildHubPortal(map)
	print(string.format("[SkyWorld] Royaume Céleste construit en %.2f s", os.clock() - start))
	return { Board = board, ShardSpots = shardSpots, Folder = folder }
end

return SkyWorld
