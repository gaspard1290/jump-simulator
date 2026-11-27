--[[
	MapBuilder.server.lua  (Script serveur)

	Génère toute la map au lancement du serveur, par code :

	                         [ Zone PRAIRIE ]  (nord, niveau 1)
	                                |
	   [ Zone COSMOS ] ---------- [HUB] ---------- [ Zone NUAGES ]
	   (ouest, niveau 8)            |               (est, niveau 3)
	                         [ Zone VOLCAN ]   (sud, niveau 5)

	  - Terrain : prairie d'herbe, montagnes tout autour, un étang avec
	    plage de sable et ponton, chemins pavés vers chaque zone.
	  - Hub central : place ronde pavée, fontaine animée, 4 spawns,
	    haies, lampadaires, bancs, parterres de fleurs, grand titre.
	  - Forêt : ~150 arbres (chênes, sapins, bouleaux) placés de façon
	    déterministe (même graine = même map à chaque lancement),
	    buissons, rochers, fleurs, nuages dans le ciel.
	  - 4 zones de saut : chacune a son décor, des jump pads, un
	    parcours en spirale qui monte et un mât gradué pour voir sa hauteur.
	  - Puis les modules de Modules/Map :
	      Decorations : fanions animés, jets de la fontaine, lanternes
	      SecretZone  : la Grotte de Cristal (niveau 5+) derrière une cascade
	      Ambience    : sons d'ambiance et particules par zone
	      SizeCourses : parcours de géants au sud-est (taille minimale)
	      SkyIslands  : 3 îles célestes (niveaux 22, 25, 28) + portails du hub
	    Le cycle jour/nuit, la pluie et le brouillard sont gérés côté
	    client (Environment.client.lua) à partir de WorldCycle.server.lua.

	Tout est rangé dans Workspace.Map. Pour modifier la map à la main,
	lance le jeu dans Studio, copie Workspace.Map, arrête le test et
	colle-la, puis désactive ce script.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapModules = script.Parent.Modules.Map
local MapUtil = require(MapModules.MapUtil)
local SizeCourses = require(MapModules.SizeCourses)

local Terrain = workspace.Terrain
local rng = Random.new(2024) -- graine fixe : la forêt est toujours identique

-- Dimensions générales (en studs), réglables dans Config.Map
local HUB_RADIUS = Config.Map.HubRadius -- rayon de la place centrale
local ZONE_DISTANCE = Config.Map.ZoneDistance -- distance hub -> centre d'une zone
local ZONE_RADIUS = Config.Map.ZoneRadius -- rayon de la plateforme d'une zone
local WORLD_HALF = Config.Map.WorldHalf -- demi-largeur du sol
local GROUND_Y = Config.Map.GroundY -- hauteur du sol

-- Zone secrète (vallée + cascade) : on n'y pose pas d'arbres.
local SECRET = Config.SecretZone
local SECRET_CENTER = Vector2.new(SECRET.Direction.X, SECRET.Direction.Z) * SECRET.Distance
local SECRET_ENTRANCE = Vector2.new(SECRET.Direction.X, SECRET.Direction.Z) * (SECRET.Distance - SECRET.Radius - 24)

---------------------------------------------------------------------
-- Outils de construction (voir Modules/Map/MapUtil.lua)
---------------------------------------------------------------------

local create = MapUtil.create
local part = MapUtil.part
local vCylinder = MapUtil.vCylinder
local ball = MapUtil.ball
local surfaceText = MapUtil.surfaceText
local billboard = MapUtil.billboard


-- Vrai si le point (x, z) est sur un chemin, dans le hub ou dans une zone :
-- on n'y met pas d'arbres.
local function isReserved(x: number, z: number, margin: number): boolean
	local flat = Vector2.new(x, z)
	if flat.Magnitude < HUB_RADIUS + 15 + margin then
		return true
	end
	-- vallée secrète, falaises, cascade et bassin devant l'entrée
	if (flat - SECRET_CENTER).Magnitude < SECRET.Radius + SECRET.CliffThickness + 8 + margin then
		return true
	end
	if (flat - SECRET_ENTRANCE).Magnitude < 20 + margin then
		return true
	end
	-- Parcours de géants (sud-est)
	if SizeCourses.IsReserved(x, z, margin) then
		return true
	end
	for _, zone in Config.Zones do
		local dir = Vector2.new(zone.Direction.X, zone.Direction.Z)
		local center = dir * ZONE_DISTANCE
		if (flat - center).Magnitude < ZONE_RADIUS + 18 + margin then
			return true
		end
		-- distance au segment hub -> zone (le chemin)
		local along = math.clamp(flat:Dot(dir), 0, ZONE_DISTANCE)
		if (flat - dir * along).Magnitude < 14 + margin then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------
-- Dossiers
---------------------------------------------------------------------

local existing = workspace:FindFirstChild("Map")
if existing then
	existing:Destroy()
end
local Map = create("Folder", { Name = "Map" }, workspace)
local HubFolder = create("Folder", { Name = "Hub" }, Map)
local NatureFolder = create("Folder", { Name = "Nature" }, Map)
local ZonesFolder = create("Folder", { Name = "Zones" }, Map)
local SkyFolder = create("Folder", { Name = "Sky" }, Map)

-- La Baseplate par défaut du template gêne : on la retire.
local baseplate = workspace:FindFirstChild("Baseplate")
if baseplate then
	baseplate:Destroy()
end

---------------------------------------------------------------------
-- 1) ÉCLAIRAGE / AMBIANCE
---------------------------------------------------------------------

local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.5
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.Ambient = Color3.fromRGB(90, 90, 110)
	Lighting.OutdoorAmbient = Color3.fromRGB(140, 140, 150)

	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") or child:IsA("PostEffect") then
			child:Destroy()
		end
	end
	create("Atmosphere", {
		Density = 0.28,
		Offset = 0.2,
		Color = Color3.fromRGB(200, 225, 255),
		Decay = Color3.fromRGB(110, 140, 190),
		Glare = 0.3,
		Haze = 1.2,
	}, Lighting)
	create("BloomEffect", { Intensity = 0.6, Size = 30, Threshold = 1.4 }, Lighting)
	create("SunRaysEffect", { Intensity = 0.06, Spread = 0.8 }, Lighting)
	create("ColorCorrectionEffect", { Saturation = 0.15, Contrast = 0.05, Brightness = 0.02 }, Lighting)
end

---------------------------------------------------------------------
-- 2) TERRAIN : sol, montagnes, étang, chemins
---------------------------------------------------------------------

local POND_CENTER = Config.Map.PondCenter -- entre la Prairie et les Nuages

local function buildTerrain()
	Terrain:Clear()
	Terrain.WaterColor = Color3.fromRGB(60, 150, 200)
	Terrain.WaterTransparency = 0.6
	Terrain.WaterWaveSize = 0.15
	Terrain.WaterReflectance = 0.4
	Terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(95, 170, 70))
	Terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(80, 150, 60))

	-- Sol : un grand bloc d'herbe dont le dessus est à GROUND_Y.
	Terrain:FillBlock(
		CFrame.new(0, GROUND_Y - 10, 0),
		Vector3.new(WORLD_HALF * 2, 20, WORLD_HALF * 2),
		Enum.Material.Grass
	)

	-- Taches d'herbe plus haute pour casser l'uniformité.
	for _ = 1, 40 do
		local x = rng:NextNumber(-WORLD_HALF + 40, WORLD_HALF - 40)
		local z = rng:NextNumber(-WORLD_HALF + 40, WORLD_HALF - 40)
		if not isReserved(x, z, 10) then
			Terrain:FillBlock(
				CFrame.new(x, GROUND_Y - 2, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
				Vector3.new(rng:NextNumber(16, 40), 4, rng:NextNumber(16, 40)),
				Enum.Material.LeafyGrass
			)
		end
	end

	-- Petites collines douces dans la forêt.
	for _ = 1, 14 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(110, 260)
		local x, z = math.cos(angle) * dist, math.sin(angle) * dist
		if not isReserved(x, z, 25) then
			Terrain:FillBall(Vector3.new(x, GROUND_Y - 14, z), rng:NextNumber(18, 26), Enum.Material.Grass)
		end
	end

	-- Montagnes en anneau tout autour de la map (servent aussi de limite).
	local mountainCount = 28
	for i = 1, mountainCount do
		local angle = (i / mountainCount) * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
		local dist = rng:NextNumber(310, 345)
		local radius = rng:NextNumber(45, 75)
		local center = Vector3.new(math.cos(angle) * dist, GROUND_Y - radius * 0.35, math.sin(angle) * dist)
		Terrain:FillBall(center, radius, Enum.Material.Rock)
		-- Chapeau d'herbe sur le flanc + neige au sommet des plus hautes
		Terrain:FillBall(center + Vector3.new(0, -radius * 0.25, 0), radius * 0.92, Enum.Material.Grass)
		if radius > 62 then
			Terrain:FillBall(center + Vector3.new(0, radius * 0.55, 0), radius * 0.35, Enum.Material.Snow)
		end
	end

	-- Étang : plage de sable, creux, puis eau.
	Terrain:FillCylinder(CFrame.new(POND_CENTER + Vector3.new(0, -3, 0)), 6, 30, Enum.Material.Sand)
	Terrain:FillCylinder(CFrame.new(POND_CENTER + Vector3.new(0, 1, 0)), 10, 23, Enum.Material.Air)
	Terrain:FillCylinder(CFrame.new(POND_CENTER + Vector3.new(0, -6, 0)), 2, 23, Enum.Material.Sand)
	Terrain:FillCylinder(CFrame.new(POND_CENTER + Vector3.new(0, -3, 0)), 4, 23, Enum.Material.Water)

	-- Chemins pavés du hub vers chaque zone.
	for _, zone in Config.Zones do
		local dir = zone.Direction
		local length = ZONE_DISTANCE - ZONE_RADIUS - HUB_RADIUS + 8
		local mid = dir * (HUB_RADIUS + length / 2 - 4)
		local cf = CFrame.lookAt(Vector3.new(mid.X, GROUND_Y - 2, mid.Z), Vector3.new(mid.X, GROUND_Y - 2, mid.Z) + dir)
		Terrain:FillBlock(cf, Vector3.new(12, 4, length), Enum.Material.Cobblestone)
		-- Bordures en terre
		Terrain:FillBlock(cf * CFrame.new(8, 0, 0), Vector3.new(4, 4, length), Enum.Material.Ground)
		Terrain:FillBlock(cf * CFrame.new(-8, 0, 0), Vector3.new(4, 4, length), Enum.Material.Ground)
	end

	-- Le sol du volcan : basalte et lave autour de la zone sud.
	local volcano = Config.Zones[3].Direction * ZONE_DISTANCE
	Terrain:FillCylinder(CFrame.new(volcano + Vector3.new(0, -3, 0)), 6, ZONE_RADIUS + 25, Enum.Material.Basalt)
	for _ = 1, 10 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(ZONE_RADIUS + 4, ZONE_RADIUS + 20)
		Terrain:FillBlock(
			CFrame.new(volcano + Vector3.new(math.cos(a) * d, -2, math.sin(a) * d)) * CFrame.Angles(0, a, 0),
			Vector3.new(4, 4, rng:NextNumber(10, 22)),
			Enum.Material.CrackedLava
		)
	end
end

---------------------------------------------------------------------
-- 3) NATURE : arbres, buissons, rochers, fleurs
---------------------------------------------------------------------

local LEAF_COLORS = {
	Color3.fromRGB(70, 150, 60),
	Color3.fromRGB(85, 170, 70),
	Color3.fromRGB(60, 130, 55),
	Color3.fromRGB(100, 180, 80),
}
local FLOWER_COLORS = {
	Color3.fromRGB(255, 90, 110),
	Color3.fromRGB(255, 220, 80),
	Color3.fromRGB(250, 250, 255),
	Color3.fromRGB(170, 110, 255),
	Color3.fromRGB(255, 150, 60),
}

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

-- Chêne : tronc + 3 à 4 boules de feuillage.
local function makeOak(base: Vector3, s: number, parent: Instance)
	local tree = create("Model", { Name = "Oak" }, parent)
	local trunkH = 12 * s
	vCylinder(base + Vector3.new(0, trunkH / 2, 0), trunkH, 2.4 * s, {
		Name = "Trunk",
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(105, 70, 45),
	}, tree)
	local leafColor = pick(LEAF_COLORS)
	local top = base + Vector3.new(0, trunkH, 0)
	ball(top, 11 * s, { Material = Enum.Material.Grass, Color = leafColor }, tree)
	for _ = 1, rng:NextInteger(2, 3) do
		local offset = Vector3.new(rng:NextNumber(-3, 3), rng:NextNumber(-1.5, 2.5), rng:NextNumber(-3, 3)) * s
		ball(top + offset, rng:NextNumber(6, 8.5) * s, {
			Material = Enum.Material.Grass,
			Color = leafColor:Lerp(Color3.new(1, 1, 0.6), rng:NextNumber(0, 0.12)),
		}, tree)
	end
end

-- Sapin : tronc + disques empilés de plus en plus petits.
local function makePine(base: Vector3, s: number, parent: Instance)
	local tree = create("Model", { Name = "Pine" }, parent)
	local trunkH = 6 * s
	vCylinder(base + Vector3.new(0, trunkH / 2, 0), trunkH, 1.8 * s, {
		Name = "Trunk",
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(90, 60, 40),
	}, tree)
	local color = Color3.fromRGB(40, 100, 55):Lerp(Color3.fromRGB(60, 120, 70), rng:NextNumber())
	local layers = 5
	for i = 1, layers do
		local diameter = (12 - i * 1.9) * s
		local y = trunkH + (i - 1) * 3.2 * s
		vCylinder(base + Vector3.new(0, y + 1.4 * s, 0), 2.8 * s, diameter, {
			Material = Enum.Material.Grass,
			Color = color,
		}, tree)
	end
	-- Pointe
	ball(base + Vector3.new(0, trunkH + layers * 3.2 * s + 0.5 * s, 0), 2 * s, {
		Material = Enum.Material.Grass,
		Color = color,
	}, tree)
end

-- Bouleau : tronc blanc fin, feuillage clair.
local function makeBirch(base: Vector3, s: number, parent: Instance)
	local tree = create("Model", { Name = "Birch" }, parent)
	local trunkH = 15 * s
	vCylinder(base + Vector3.new(0, trunkH / 2, 0), trunkH, 1.5 * s, {
		Name = "Trunk",
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(235, 230, 220),
	}, tree)
	-- Taches noires sur l'écorce
	for i = 1, 4 do
		part({
			Size = Vector3.new(1.6 * s, 0.4 * s, 0.5 * s),
			CFrame = CFrame.new(base + Vector3.new(0, i * trunkH / 5, 0)) * CFrame.Angles(0, i * 1.3, 0) * CFrame.new(0, 0, 0.55 * s),
			Color = Color3.fromRGB(40, 40, 40),
			CanCollide = false,
		}, tree)
	end
	local top = base + Vector3.new(0, trunkH, 0)
	ball(top, 8 * s, { Material = Enum.Material.Grass, Color = Color3.fromRGB(150, 200, 90) }, tree)
	ball(top + Vector3.new(1.5, -2, 1) * s, 6 * s, { Material = Enum.Material.Grass, Color = Color3.fromRGB(165, 210, 100) }, tree)
end

local function makeBush(pos: Vector3, s: number, parent: Instance)
	local color = pick(LEAF_COLORS)
	for _ = 1, 3 do
		ball(pos + Vector3.new(rng:NextNumber(-1.5, 1.5), 1.2, rng:NextNumber(-1.5, 1.5)) * s, rng:NextNumber(2.5, 4) * s, {
			Name = "Bush",
			Material = Enum.Material.Grass,
			Color = color,
		}, parent)
	end
	-- Quelques baies
	if rng:NextNumber() < 0.4 then
		for _ = 1, 4 do
			ball(pos + Vector3.new(rng:NextNumber(-2, 2), rng:NextNumber(1.5, 3), rng:NextNumber(-2, 2)) * s, 0.5, {
				Color = Color3.fromRGB(220, 40, 60),
				Material = Enum.Material.Neon,
				CanCollide = false,
			}, parent)
		end
	end
end

local function makeRock(pos: Vector3, s: number, parent: Instance)
	local grey = rng:NextNumber(0.45, 0.62)
	part({
		Name = "Rock",
		Size = Vector3.new(rng:NextNumber(3, 6), rng:NextNumber(2, 4), rng:NextNumber(3, 6)) * s,
		CFrame = CFrame.new(pos + Vector3.new(0, 0.8 * s, 0))
			* CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, math.pi), rng:NextNumber(-0.4, 0.4)),
		Material = Enum.Material.Slate,
		Color = Color3.new(grey, grey, grey * 1.05),
	}, parent)
end

local function makeFlower(pos: Vector3, parent: Instance)
	part({
		Name = "Stem",
		Size = Vector3.new(0.15, 1, 0.15),
		Position = pos + Vector3.new(0, 0.5, 0),
		Color = Color3.fromRGB(60, 140, 50),
		CanCollide = false,
		CastShadow = false,
	}, parent)
	ball(pos + Vector3.new(0, 1.1, 0), 0.7, {
		Name = "Flower",
		Color = pick(FLOWER_COLORS),
		CanCollide = false,
		CastShadow = false,
	}, parent)
end

local function buildNature()
	local trees = create("Folder", { Name = "Trees" }, NatureFolder)
	local bushes = create("Folder", { Name = "Bushes" }, NatureFolder)
	local rocks = create("Folder", { Name = "Rocks" }, NatureFolder)
	local flowers = create("Folder", { Name = "Flowers" }, NatureFolder)

	-- Arbres : on tire des positions dans un anneau autour du hub et on
	-- garde celles qui ne gênent pas (chemins, zones, étang, autres arbres).
	local placed: { Vector3 } = {}
	local attempts = 0
	while #placed < 150 and attempts < 3000 do
		attempts += 1
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(HUB_RADIUS + 22, 300)
		local pos = Vector3.new(math.cos(angle) * dist, GROUND_Y, math.sin(angle) * dist)

		local ok = not isReserved(pos.X, pos.Z, 4) and (pos - POND_CENTER).Magnitude > 36
		if ok then
			for _, other in placed do
				if (other - pos).Magnitude < 13 then
					ok = false
					break
				end
			end
		end
		if ok then
			table.insert(placed, pos)
			local s = rng:NextNumber(0.85, 1.4)
			local roll = rng:NextNumber()
			-- Plus de sapins loin du centre, plus de chênes près du hub.
			local pineChance = math.clamp((dist - 120) / 200, 0.1, 0.6)
			if roll < pineChance then
				makePine(pos, s, trees)
			elseif roll < pineChance + 0.15 then
				makeBirch(pos, s, trees)
			else
				makeOak(pos, s, trees)
			end
		end
	end

	-- Buissons, rochers et fleurs
	for _ = 1, 90 do
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(HUB_RADIUS + 12, 290)
		local x, z = math.cos(a) * d, math.sin(a) * d
		if not isReserved(x, z, 0) then
			makeBush(Vector3.new(x, GROUND_Y, z), rng:NextNumber(0.8, 1.5), bushes)
		end
	end
	for _ = 1, 60 do
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(HUB_RADIUS + 15, 295)
		local x, z = math.cos(a) * d, math.sin(a) * d
		if not isReserved(x, z, 0) then
			makeRock(Vector3.new(x, GROUND_Y, z), rng:NextNumber(0.7, 2), rocks)
		end
	end
	for _ = 1, 260 do
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(HUB_RADIUS + 6, 200)
		local x, z = math.cos(a) * d, math.sin(a) * d
		if not isReserved(x, z, -6) and (Vector3.new(x, 0, z) - POND_CENTER).Magnitude > 32 then
			makeFlower(Vector3.new(x, GROUND_Y, z), flowers)
		end
	end

	-- Rochers et ponton autour de l'étang
	local pond = create("Folder", { Name = "Pond" }, NatureFolder)
	for i = 1, 12 do
		local a = i / 12 * math.pi * 2
		makeRock(POND_CENTER + Vector3.new(math.cos(a) * 25, -0.5, math.sin(a) * 25), rng:NextNumber(0.6, 1.2), pond)
	end
	local dockDir = (Vector3.zero - POND_CENTER).Unit -- ponton tourné vers le hub
	local dockStart = POND_CENTER + dockDir * 27
	local dockCF = CFrame.lookAt(dockStart, dockStart - dockDir)
	for i = 0, 7 do
		part({
			Name = "DockPlank",
			Size = Vector3.new(6, 0.5, 1.8),
			CFrame = dockCF * CFrame.new(0, 0.3, -i * 2),
			Material = Enum.Material.WoodPlanks,
			Color = Color3.fromRGB(140, 100, 65),
		}, pond)
	end
	for _, side in { -2.6, 2.6 } do
		for i = 0, 2 do
			part({
				Name = "DockPost",
				Size = Vector3.new(0.6, 4, 0.6),
				CFrame = dockCF * CFrame.new(side, -1, -i * 6),
				Material = Enum.Material.Wood,
				Color = Color3.fromRGB(100, 70, 45),
			}, pond)
		end
	end
	-- Nénuphars
	for _ = 1, 10 do
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(4, 18)
		vCylinder(POND_CENTER + Vector3.new(math.cos(a) * d, -1, math.sin(a) * d), 0.2, rng:NextNumber(1.5, 2.6), {
			Name = "LilyPad",
			Color = Color3.fromRGB(70, 160, 70),
			CanCollide = false,
		}, pond)
	end
end

---------------------------------------------------------------------
-- 4) LE HUB CENTRAL
---------------------------------------------------------------------

local function buildHub()
	local stoneColor = Color3.fromRGB(200, 195, 185)

	-- Place ronde (2 couches : bord foncé + dalle claire)
	vCylinder(Vector3.new(0, GROUND_Y + 0.5, 0), 1, HUB_RADIUS * 2 + 4, {
		Name = "PlazaBorder",
		Material = Enum.Material.Cobblestone,
		Color = Color3.fromRGB(120, 115, 110),
	}, HubFolder)
	vCylinder(Vector3.new(0, GROUND_Y + 0.6, 0), 1.2, HUB_RADIUS * 2, {
		Name = "Plaza",
		Material = Enum.Material.Pavement,
		Color = stoneColor,
	}, HubFolder)
	-- Motif en étoile (dalles colorées de chaque zone)
	for _, zone in Config.Zones do
		local dir = zone.Direction
		local mid = dir * (HUB_RADIUS * 0.6)
		part({
			Name = "PlazaStripe",
			Size = Vector3.new(5, 0.2, HUB_RADIUS * 0.75),
			CFrame = CFrame.lookAt(Vector3.new(mid.X, GROUND_Y + 1.25, mid.Z), Vector3.new(mid.X, GROUND_Y + 1.25, mid.Z) + dir),
			Material = Enum.Material.Marble,
			Color = zone.Color,
			CanCollide = false,
		}, HubFolder)
	end

	-- Fontaine centrale
	local fountain = create("Model", { Name = "Fountain" }, HubFolder)
	local fy = GROUND_Y + 1.2
	vCylinder(Vector3.new(0, fy + 1.5, 0), 3, 26, { Material = Enum.Material.Marble, Color = Color3.fromRGB(235, 235, 240) }, fountain)
	vCylinder(Vector3.new(0, fy + 2.4, 0), 2.2, 23, {
		Name = "Water",
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(80, 170, 230),
		Transparency = 0.35,
		CanCollide = false,
	}, fountain)
	vCylinder(Vector3.new(0, fy + 6, 0), 8, 3, { Material = Enum.Material.Marble, Color = Color3.fromRGB(235, 235, 240) }, fountain)
	vCylinder(Vector3.new(0, fy + 10.5, 0), 1.5, 9, { Material = Enum.Material.Marble, Color = Color3.fromRGB(235, 235, 240) }, fountain)
	local spout = ball(Vector3.new(0, fy + 12, 0), 2.5, { Material = Enum.Material.Neon, Color = Color3.fromRGB(120, 210, 255) }, fountain)
	create("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(170, 225, 255)),
		Size = NumberSequence.new(0.6, 0.1),
		Lifetime = NumberRange.new(1.2, 1.8),
		Rate = 60,
		Speed = NumberRange.new(18, 24),
		SpreadAngle = Vector2.new(18, 18),
		Acceleration = Vector3.new(0, -40, 0),
		LightEmission = 0.6,
	}, spout)
	create("PointLight", { Color = Color3.fromRGB(120, 200, 255), Range = 18, Brightness = 1.5 }, spout)

	-- Grand titre flottant au-dessus de la fontaine
	local titleAnchor = part({
		Name = "TitleAnchor",
		Size = Vector3.one,
		Position = Vector3.new(0, fy + 30, 0),
		Transparency = 1,
		CanCollide = false,
	}, HubFolder)
	billboard(titleAnchor, "JUMP SIMULATOR", Color3.fromRGB(255, 225, 70), UDim2.fromScale(60, 12), 0)
	billboard(titleAnchor, "Saute haut. Gagne des pièces. Deviens géant !", Color3.new(1, 1, 1), UDim2.fromScale(50, 4), -8)

	-- 4 points d'apparition, en diagonale (entre les chemins)
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		create("SpawnLocation", {
			Name = "Spawn",
			Anchored = true,
			Size = Vector3.new(8, 1, 8),
			Position = Vector3.new(math.cos(a) * 24, GROUND_Y + 1.3, math.sin(a) * 24),
			Material = Enum.Material.Marble,
			Color = Color3.fromRGB(255, 230, 120),
			Duration = 0, -- pas de bouclier
			TopSurface = Enum.SurfaceType.Smooth,
		}, HubFolder)
	end

	-- Haies autour de la place, coupées aux 4 chemins
	local hedges = create("Folder", { Name = "Hedges" }, HubFolder)
	local segments = 48
	for i = 0, segments - 1 do
		local a = (i + 0.5) / segments * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local nearPath = false
		for _, zone in Config.Zones do
			if dir:Dot(zone.Direction) > 0.985 then
				nearPath = true
			end
		end
		if not nearPath then
			local pos = dir * (HUB_RADIUS + 3)
			part({
				Name = "Hedge",
				Size = Vector3.new(1.8, 3.5, (2 * math.pi * (HUB_RADIUS + 3)) / segments + 0.4),
				CFrame = CFrame.lookAt(Vector3.new(pos.X, GROUND_Y + 1.75, pos.Z), Vector3.new(0, GROUND_Y + 1.75, 0))
					* CFrame.Angles(0, math.rad(90), 0),
				Material = Enum.Material.Grass,
				Color = Color3.fromRGB(55, 125, 50),
			}, hedges)
		end
	end

	-- Lampadaires, bancs et parterres en cercle
	local deco = create("Folder", { Name = "Decorations" }, HubFolder)
	for i = 0, 7 do
		local a = math.rad(22.5 + i * 45)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))

		-- Lampadaire
		local lampPos = dir * (HUB_RADIUS - 4)
		vCylinder(lampPos + Vector3.new(0, GROUND_Y + 5, 0), 9, 0.6, {
			Material = Enum.Material.Metal,
			Color = Color3.fromRGB(40, 40, 45),
		}, deco)
		local bulb = ball(lampPos + Vector3.new(0, GROUND_Y + 10, 0), 1.6, {
			Material = Enum.Material.Neon,
			Color = Color3.fromRGB(255, 230, 170),
		}, deco)
		create("PointLight", { Color = Color3.fromRGB(255, 210, 150), Range = 20, Brightness = 1.2, Shadows = true }, bulb)
		-- Allumé seulement la nuit (voir Environment.client.lua)
		MapUtil.tagNightLight(bulb, Color3.fromRGB(255, 230, 170), Color3.fromRGB(225, 220, 205))

		-- Banc tourné vers la fontaine
		local benchPos = dir * (HUB_RADIUS - 9)
		local benchCF = CFrame.lookAt(benchPos + Vector3.new(0, GROUND_Y + 2, 0), Vector3.new(0, GROUND_Y + 2, 0))
		part({
			Name = "BenchSeat",
			Size = Vector3.new(6, 0.4, 1.8),
			CFrame = benchCF,
			Material = Enum.Material.WoodPlanks,
			Color = Color3.fromRGB(150, 105, 65),
		}, deco)
		part({
			Name = "BenchBack",
			Size = Vector3.new(6, 1.6, 0.3),
			CFrame = benchCF * CFrame.new(0, 1, 0.8),
			Material = Enum.Material.WoodPlanks,
			Color = Color3.fromRGB(150, 105, 65),
		}, deco)
		for _, x in { -2.6, 2.6 } do
			part({
				Size = Vector3.new(0.3, 1, 1.6),
				CFrame = benchCF * CFrame.new(x, -0.7, 0),
				Material = Enum.Material.Metal,
				Color = Color3.fromRGB(40, 40, 45),
			}, deco)
		end

		-- Parterre de fleurs à côté
		local bedPos = benchPos + Vector3.new(-dir.Z, 0, dir.X) * 6 -- décalé sur le côté du banc
		vCylinder(bedPos + Vector3.new(0, GROUND_Y + 1.6, 0), 0.8, 5, {
			Material = Enum.Material.Ground,
			Color = Color3.fromRGB(95, 65, 45),
		}, deco)
		for _ = 1, 7 do
			makeFlower(bedPos + Vector3.new(rng:NextNumber(-1.8, 1.8), GROUND_Y + 1.7, rng:NextNumber(-1.8, 1.8)), deco)
		end
	end
end

---------------------------------------------------------------------
-- 5) LES ZONES DE SAUT
---------------------------------------------------------------------

local makeJumpPad = MapUtil.makeJumpPad

-- Parcours en spirale autour du mât, avec un pad tout en haut.
local function makeSpiral(center: Vector3, steps: number, zone, platformProps, parent: Instance)
	local stepHeight = 4
	local radius = 16
	local last = center
	for i = 1, steps do
		local a = i * 0.55
		local pos = center + Vector3.new(math.cos(a) * radius, i * stepHeight, math.sin(a) * radius)
		local p = part(platformProps, parent)
		p.Name = "SpiralStep" .. i
		p.Size = Vector3.new(7, 1, 7)
		p.CFrame = CFrame.new(pos) * CFrame.Angles(0, -a, 0)
		last = pos
	end
	-- Plateforme du sommet + super pad
	local topPos = last + Vector3.new(0, stepHeight, 0)
	local top = part(platformProps, parent)
	top.Name = "SpiralTop"
	top.Size = Vector3.new(14, 1, 14)
	top.Position = topPos
	makeJumpPad(topPos + Vector3.new(0, 1, 0), zone, parent)
end

-- Décor propre à chaque zone.
local THEMES = {
	Prairie = function(center: Vector3, zone, folder: Instance)
		-- Clôture en bois autour de la zone + bottes de foin
		for i = 0, 23 do
			local a = i / 24 * math.pi * 2
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			if dir:Dot(-zone.Direction) < 0.95 then -- ouverture côté hub
				part({
					Name = "Fence",
					Size = Vector3.new(0.6, 3, 10.5),
					CFrame = CFrame.lookAt(center + dir * (ZONE_RADIUS + 1) + Vector3.new(0, 2.5, 0), center + Vector3.new(0, 2.5, 0))
						* CFrame.Angles(0, math.rad(90), 0),
					Material = Enum.Material.WoodPlanks,
					Color = Color3.fromRGB(160, 115, 70),
				}, folder)
			end
		end
		for i = 1, 5 do
			local a = i * 1.2
			part({
				Name = "HayBale",
				Size = Vector3.new(4, 3, 3),
				CFrame = CFrame.new(center + Vector3.new(math.cos(a) * 30, 3, math.sin(a) * 30)) * CFrame.Angles(0, a, 0),
				Material = Enum.Material.Fabric,
				Color = Color3.fromRGB(225, 190, 90),
			}, folder)
		end
		return { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(170, 120, 75) }
	end,

	Nuages = function(center: Vector3, zone, folder: Instance)
		-- Nuages flottants décoratifs autour et au-dessus de la zone
		for _ = 1, 14 do
			local cloudCenter = center
				+ Vector3.new(rng:NextNumber(-45, 45), rng:NextNumber(10, 60), rng:NextNumber(-45, 45))
			for _ = 1, 4 do
				ball(cloudCenter + Vector3.new(rng:NextNumber(-4, 4), rng:NextNumber(-1, 1.5), rng:NextNumber(-4, 4)), rng:NextNumber(5, 9), {
					Name = "Cloud",
					Material = Enum.Material.SmoothPlastic,
					Color = Color3.fromRGB(250, 252, 255),
					Transparency = 0.1,
					CastShadow = false,
				}, folder)
			end
		end
		return { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(245, 250, 255) }
	end,

	Volcan = function(center: Vector3, zone, folder: Instance)
		-- Pics rocheux avec du feu
		for i = 1, 8 do
			local a = i / 8 * math.pi * 2 + 0.3
			local d = ZONE_RADIUS - 6
			local h = rng:NextNumber(8, 16)
			local spike = part({
				Name = "LavaRock",
				Size = Vector3.new(5, h, 5),
				CFrame = CFrame.new(center + Vector3.new(math.cos(a) * d, h / 2 + 1, math.sin(a) * d))
					* CFrame.Angles(rng:NextNumber(-0.2, 0.2), a, rng:NextNumber(-0.2, 0.2)),
				Material = Enum.Material.Basalt,
				Color = Color3.fromRGB(45, 35, 35),
			}, folder)
			if i % 2 == 0 then
				create("Fire", { Size = 6, Heat = 12, Color = Color3.fromRGB(255, 120, 30) }, spike)
			end
		end
		-- Rivières de lave (déco seulement, sans dégâts)
		for i = 1, 4 do
			local a = i / 4 * math.pi * 2
			part({
				Name = "LavaStream",
				Size = Vector3.new(2.5, 0.2, ZONE_RADIUS - 14),
				CFrame = CFrame.new(center + Vector3.new(math.cos(a), 0, math.sin(a)) * (ZONE_RADIUS / 2 + 4) + Vector3.new(0, 1.55, 0))
					* CFrame.Angles(0, -a + math.pi / 2, 0),
				Material = Enum.Material.Neon,
				Color = Color3.fromRGB(255, 100, 20),
				CanCollide = false,
			}, folder)
		end
		return { Material = Enum.Material.Basalt, Color = Color3.fromRGB(70, 50, 45) }
	end,

	Cosmos = function(center: Vector3, zone, folder: Instance)
		-- Planètes flottantes avec anneaux
		local planetColors = {
			Color3.fromRGB(255, 150, 80),
			Color3.fromRGB(100, 180, 255),
			Color3.fromRGB(230, 90, 200),
			Color3.fromRGB(120, 255, 200),
		}
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			local pos = center + Vector3.new(math.cos(a) * 55, rng:NextNumber(30, 120), math.sin(a) * 55)
			local size = rng:NextNumber(8, 18)
			ball(pos, size, { Name = "Planet", Material = Enum.Material.Neon, Color = planetColors[(i % #planetColors) + 1], CanCollide = false }, folder)
			if i % 2 == 1 then
				local ring = part({
					Name = "PlanetRing",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(0.3, size * 1.8, size * 1.8),
					CFrame = CFrame.new(pos) * CFrame.Angles(0.4, 0, math.rad(90)),
					Material = Enum.Material.Glass,
					Transparency = 0.5,
					Color = Color3.fromRGB(220, 220, 255),
					CanCollide = false,
				}, folder)
				ring.Shape = Enum.PartType.Cylinder
			end
		end
		-- Bordure lumineuse + poussière d'étoiles
		local glow = vCylinder(center + Vector3.new(0, 1.05, 0), 0.2, ZONE_RADIUS * 2 + 1.5, {
			Name = "NeonEdge",
			Material = Enum.Material.Neon,
			Color = zone.Color,
			CanCollide = false,
		}, folder)
		create("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Color = ColorSequence.new(Color3.fromRGB(220, 200, 255)),
			Size = NumberSequence.new(0.4, 0),
			Lifetime = NumberRange.new(3, 5),
			Rate = 30,
			Speed = NumberRange.new(2, 6),
			SpreadAngle = Vector2.new(180, 180),
			LightEmission = 1,
		}, glow)
		return { Material = Enum.Material.Glass, Color = Color3.fromRGB(150, 90, 230), Transparency = 0.2 }
	end,
}

local BASE_MATERIALS = {
	Prairie = { Enum.Material.Grass, Color3.fromRGB(110, 185, 80) },
	Nuages = { Enum.Material.SmoothPlastic, Color3.fromRGB(235, 245, 255) },
	Volcan = { Enum.Material.Basalt, Color3.fromRGB(55, 45, 42) },
	Cosmos = { Enum.Material.Slate, Color3.fromRGB(25, 20, 40) },
}

local function buildZones()
	for index, zone in Config.Zones do
		local folder = create("Folder", { Name = zone.Name }, ZonesFolder)
		local center = zone.Direction * ZONE_DISTANCE + Vector3.new(0, GROUND_Y, 0)

		-- Plateforme de base
		local base = BASE_MATERIALS[zone.Name]
		vCylinder(center + Vector3.new(0, 0.5, 0), 1, ZONE_RADIUS * 2, {
			Name = "ZoneFloor",
			Material = base[1],
			Color = base[2],
		}, folder)

		-- Arche d'entrée (côté hub) avec le nom et le niveau requis
		local archPos = zone.Direction * (HUB_RADIUS + 12)
		local archCF = CFrame.lookAt(Vector3.new(archPos.X, GROUND_Y, archPos.Z), Vector3.new(archPos.X, GROUND_Y, archPos.Z) + zone.Direction)
		for _, side in { -9, 9 } do
			part({
				Name = "ArchPillar",
				Size = Vector3.new(2.5, 16, 2.5),
				CFrame = archCF * CFrame.new(side, 8, 0),
				Material = Enum.Material.Marble,
				Color = Color3.fromRGB(240, 240, 240),
			}, folder)
		end
		local beam = part({
			Name = "ArchBeam",
			Size = Vector3.new(22, 4, 2.5),
			CFrame = archCF * CFrame.new(0, 17, 0),
			Material = Enum.Material.Neon,
			Color = zone.Color,
		}, folder)
		local label = zone.Label .. "\nNiveau " .. zone.RequiredLevel .. "+"
		surfaceText(beam, Enum.NormalId.Front, label, Color3.new(1, 1, 1))
		surfaceText(beam, Enum.NormalId.Back, label, Color3.new(1, 1, 1))

		-- Décor du thème (renvoie le style des plateformes du parcours)
		local platformProps = THEMES[zone.Name](center, zone, folder)

		-- Mât de hauteur au centre, gradué jusqu'à la hauteur max de la zone
		local maxPadHeight = (zone.PadBoost ^ 2) / (2 * workspace.Gravity)
		local spiralSteps = 6 + index * 2
		local poleHeight = math.ceil((maxPadHeight + spiralSteps * 4 + 20) / 10) * 10
		local markerStep = ({ 10, 25, 25, 50 })[index]
		MapUtil.makeHeightPole(center, poleHeight, markerStep, zone.Color, folder)

		-- Spirale + super pad au sommet
		makeSpiral(center, spiralSteps, zone, platformProps, folder)

		-- 3 jump pads au sol, en arc face au hub
		for i = -1, 1 do
			local a = math.atan2(-zone.Direction.Z, -zone.Direction.X) + i * 0.6
			local padPos = center + Vector3.new(math.cos(a) * 28, 1.5, math.sin(a) * 28)
			makeJumpPad(padPos, zone, folder)
		end
	end
end

---------------------------------------------------------------------
-- 6) LE CIEL
---------------------------------------------------------------------

local function buildSky()
	for _ = 1, 22 do
		local center = Vector3.new(rng:NextNumber(-300, 300), rng:NextNumber(160, 230), rng:NextNumber(-300, 300))
		local cloud = create("Model", { Name = "Cloud" }, SkyFolder)
		for _ = 1, rng:NextInteger(4, 7) do
			ball(center + Vector3.new(rng:NextNumber(-14, 14), rng:NextNumber(-3, 4), rng:NextNumber(-8, 8)), rng:NextNumber(10, 22), {
				Material = Enum.Material.SmoothPlastic,
				Color = Color3.new(1, 1, 1),
				Transparency = 0.15,
				CanCollide = false,
				CastShadow = false,
			}, cloud)
		end
	end
end

---------------------------------------------------------------------
-- Lancement
---------------------------------------------------------------------

local start = os.clock()
setupLighting()
buildTerrain()
buildHub()
buildNature()
buildZones()
buildSky()

-- Enrichissements : décor animé, zone secrète, sons et particules d'ambiance
require(MapModules.Decorations).Build(Map)
require(MapModules.SecretZone).Build(Map)
require(MapModules.Ambience).Build(Map)
SizeCourses.Build(Map)
require(MapModules.SkyIslands).Build(Map)

-- Signale aux scripts client que la map est prête.
Map:SetAttribute("Built", true)
print(string.format("[MapBuilder] Map générée en %.2f s", os.clock() - start))
