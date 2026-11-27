--[[
	SecretZone.lua  (ModuleScript serveur, appelé par MapBuilder)

	La 5e zone, cachée : la GROTTE DE CRISTAL.

	        (falaises de 60 studs tout autour)
	              ________________
	             /   cristaux     \
	            |   [pads + mât]   |     vallée fermée, au sud-ouest
	             \___      ______/
	                 |tunnel|  <- barrière (s'ouvre au niveau 5)
	                 |~~~~~~|  <- CASCADE (on passe à travers)
	                  bassin
	                    ↓
	                  vers le hub

	- Côté client, SecretPortal.client.lua rend la barrière traversable
	  pour les joueurs de niveau 5+.
	- Côté serveur, ce module surveille la vallée : un joueur de niveau
	  trop bas qui y entre quand même (saut par-dessus les falaises,
	  exploit) est renvoyé devant la cascade.
]]

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapUtil = require(script.Parent.MapUtil)

local create = MapUtil.create
local part = MapUtil.part
local vCylinder = MapUtil.vCylinder
local ball = MapUtil.ball

local Terrain = workspace.Terrain
local SECRET = Config.SecretZone
local GROUND_Y = Config.Map.GroundY

local DIR = SECRET.Direction -- du hub vers la vallée
local CENTER = DIR * SECRET.Distance + Vector3.new(0, GROUND_Y, 0)
local R = SECRET.Radius
local T = SECRET.CliffThickness
local H = SECRET.CliffHeight
-- Un vecteur "sur le côté", perpendiculaire à DIR
local SIDE = Vector3.new(-DIR.Z, 0, DIR.X)

local WALL_DIST = R + T -- distance centre -> face extérieure des falaises
local BARRIER_POS = CENTER - DIR * (R + T / 2) + Vector3.new(0, 7, 0)
local WATERFALL_POS = CENTER - DIR * (WALL_DIST + 0.6)
local POOL_POS = CENTER - DIR * (WALL_DIST + 8)
local KICK_POS = CENTER - DIR * (WALL_DIST + 20) + Vector3.new(0, 4, 0)

local CRYSTAL_COLORS = {
	Color3.fromRGB(80, 255, 220),
	Color3.fromRGB(120, 180, 255),
	Color3.fromRGB(230, 120, 255),
	Color3.fromRGB(255, 140, 200),
}

local rng = Random.new(555)

local SecretZone = {}

---------------------------------------------------------------------
-- Terrain : falaises, vallée, tunnel, bassin
---------------------------------------------------------------------

local function carveTerrain()
	-- Gros cylindre de roche...
	Terrain:FillCylinder(CFrame.new(CENTER + Vector3.new(0, H / 2 - 4, 0)), H + 8, WALL_DIST, Enum.Material.Rock)
	-- ... avec un sommet irrégulier (rochers et herbe sur le bord)
	for i = 1, 18 do
		local a = i / 18 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
		local edge = CENTER + Vector3.new(math.cos(a), 0, math.sin(a)) * (R + T * 0.55)
		local radius = rng:NextNumber(8, 13)
		local top = edge + Vector3.new(0, H - rng:NextNumber(1, 6), 0)
		Terrain:FillBall(top, radius, Enum.Material.Rock)
		Terrain:FillBall(top + Vector3.new(0, radius * 0.45, 0), radius * 0.7, Enum.Material.LeafyGrass)
	end
	-- ... qu'on creuse pour faire la vallée (de l'air jusqu'au ciel)
	Terrain:FillCylinder(CFrame.new(CENTER + Vector3.new(0, 70, 0)), 140, R, Enum.Material.Air)
	-- Sol de la vallée : herbe avec quelques taches plus foncées
	Terrain:FillCylinder(CFrame.new(CENTER + Vector3.new(0, -2, 0)), 4, R, Enum.Material.Grass)
	for _ = 1, 8 do
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(14, R - 6)
		Terrain:FillBlock(
			CFrame.new(CENTER + Vector3.new(math.cos(a) * d, -1.5, math.sin(a) * d)) * CFrame.Angles(0, a, 0),
			Vector3.new(rng:NextNumber(8, 14), 3, rng:NextNumber(8, 14)),
			Enum.Material.LeafyGrass
		)
	end
	-- Petit lac aux reflets turquoise sur le côté de la vallée
	local lake = CENTER + SIDE * 20 + DIR * 6
	Terrain:FillCylinder(CFrame.new(lake + Vector3.new(0, -2, 0)), 4, 7, Enum.Material.Sand)
	Terrain:FillCylinder(CFrame.new(lake + Vector3.new(0, -1.5, 0)), 3, 6, Enum.Material.Water)

	-- Tunnel à travers la falaise, côté hub
	local tunnelCF = CFrame.lookAt(BARRIER_POS, BARRIER_POS + DIR)
	Terrain:FillBlock(tunnelCF, Vector3.new(12, 14, T + 10), Enum.Material.Air)
	Terrain:FillBlock(tunnelCF * CFrame.new(0, -9, 0), Vector3.new(12, 4, T + 10), Enum.Material.Cobblestone)

	-- Bassin au pied de la cascade
	local poolCF = CFrame.lookAt(POOL_POS + Vector3.new(0, -2, 0), POOL_POS + Vector3.new(0, -2, 0) + DIR)
	Terrain:FillBlock(poolCF, Vector3.new(28, 4, 18), Enum.Material.Sand)
	Terrain:FillBlock(poolCF * CFrame.new(0, 0.4, 0), Vector3.new(20, 3.2, 12), Enum.Material.Water)
end

---------------------------------------------------------------------
-- La cascade
---------------------------------------------------------------------

local function buildWaterfall(folder: Instance)
	local faceCF = CFrame.lookAt(WATERFALL_POS, WATERFALL_POS - DIR) -- tournée vers le hub

	-- Rideau d'eau (on le traverse, il n'a pas de collision)
	part({
		Name = "WaterfallSheet",
		Size = Vector3.new(14, H, 0.6),
		CFrame = faceCF * CFrame.new(0, H / 2, 0),
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(150, 210, 240),
		Transparency = 0.45,
		CanCollide = false,
		CastShadow = false,
	}, folder)

	-- L'eau qui tombe : des particules lâchées tout en haut.
	-- Chute de ~59 studs avec v0 = 27 et g = 60 → environ 1 s.
	local top = part({
		Name = "WaterfallTop",
		Size = Vector3.new(14, 1, 1.5),
		CFrame = faceCF * CFrame.new(0, H - 1, -0.8),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	create("ParticleEmitter", {
		Name = "Falling",
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(230, 245, 255), Color3.fromRGB(170, 215, 245)),
		Size = NumberSequence.new(2.4, 3.6),
		Transparency = NumberSequence.new(0.35, 0.7),
		Lifetime = NumberRange.new(1, 1.05),
		Rate = 140,
		Speed = NumberRange.new(26, 28),
		EmissionDirection = Enum.NormalId.Bottom,
		Acceleration = Vector3.new(0, -60, 0),
		LightEmission = 0.2,
	}, top)

	-- Éclaboussures et brume en bas
	local splash = part({
		Name = "WaterfallSplash",
		Size = Vector3.new(14, 1, 3),
		CFrame = faceCF * CFrame.new(0, 0.5, -2),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	create("ParticleEmitter", {
		Name = "Splash",
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(240, 250, 255)),
		Size = NumberSequence.new(1, 2.5),
		Transparency = NumberSequence.new(0.4, 1),
		Lifetime = NumberRange.new(0.5, 0.9),
		Rate = 60,
		Speed = NumberRange.new(8, 14),
		SpreadAngle = Vector2.new(50, 50),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -40, 0),
	}, splash)
	create("ParticleEmitter", {
		Name = "Mist",
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(240, 250, 255)),
		Size = NumberSequence.new(5, 10),
		Transparency = NumberSequence.new(0.8, 1),
		Lifetime = NumberRange.new(2, 3),
		Rate = 10,
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(90, 90),
		EmissionDirection = Enum.NormalId.Front,
	}, splash)

	-- Rochers autour du bassin
	for i = 1, 9 do
		local t = (i - 5) / 4 -- de -1 à 1
		local pos = POOL_POS + SIDE * (t * 13) - DIR * (7 - math.abs(t) * 5)
		local grey = rng:NextNumber(0.4, 0.55)
		part({
			Name = "PoolRock",
			Size = Vector3.new(rng:NextNumber(3, 5), rng:NextNumber(1.5, 3), rng:NextNumber(3, 5)),
			CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0)) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, math.pi), 0),
			Material = Enum.Material.Slate,
			Color = Color3.new(grey, grey, grey * 1.08),
		}, folder)
	end
end

---------------------------------------------------------------------
-- Barrière du tunnel (niveau 5)
---------------------------------------------------------------------

local function buildBarrier(folder: Instance)
	local barrier = part({
		Name = "SecretBarrier",
		Size = Vector3.new(12, 14, 1),
		CFrame = CFrame.lookAt(BARRIER_POS, BARRIER_POS - DIR),
		Material = Enum.Material.ForceField,
		Color = SECRET.Color,
		CanCollide = true, -- le client l'ouvre pour les joueurs de niveau suffisant
	}, folder)
	barrier:SetAttribute("RequiredLevel", SECRET.RequiredLevel)
	CollectionService:AddTag(barrier, "LevelBarrier")
	local label = MapUtil.billboard(
		barrier,
		"🔒 " .. SECRET.Label .. "\nNiveau " .. SECRET.RequiredLevel .. " requis",
		Color3.fromRGB(180, 255, 240),
		UDim2.fromScale(12, 4),
		2
	)
	label.Name = "LockLabel"
	label.MaxDistance = 70

	-- Cristaux qui éclairent le tunnel
	for _, s in { -1, 1 } do
		for k = 0, 2 do
			local pos = BARRIER_POS + SIDE * (s * 5.6) + DIR * (k * 6 - 6) + Vector3.new(0, -3, 0)
			local crystal = part({
				Name = "TunnelCrystal",
				Size = Vector3.new(1, 3, 1),
				CFrame = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi), s * 0.35),
				Material = Enum.Material.Neon,
				Color = CRYSTAL_COLORS[k + 1],
				CanCollide = false,
			}, folder)
			create("PointLight", { Color = crystal.Color, Range = 10, Brightness = 1.2 }, crystal)
		end
	end
end

---------------------------------------------------------------------
-- Intérieur de la vallée
---------------------------------------------------------------------

local function makeCrystalCluster(base: Vector3, scale: number, folder: Instance)
	local cluster = create("Model", { Name = "CrystalCluster" }, folder)
	local color = CRYSTAL_COLORS[rng:NextInteger(1, #CRYSTAL_COLORS)]
	for i = 1, rng:NextInteger(3, 5) do
		local h = rng:NextNumber(4, 10) * scale * (i == 1 and 1.4 or 1)
		local w = rng:NextNumber(1.2, 2.4) * scale
		local tilt = CFrame.Angles(rng:NextNumber(-0.45, 0.45), rng:NextNumber(0, math.pi), rng:NextNumber(-0.45, 0.45))
		local offset = Vector3.new(rng:NextNumber(-1.5, 1.5), 0, rng:NextNumber(-1.5, 1.5)) * scale
		local crystal = part({
			Name = "Crystal",
			Size = Vector3.new(w, h, w),
			CFrame = CFrame.new(base + offset) * tilt * CFrame.new(0, h / 2 - 0.5, 0),
			Material = i % 2 == 0 and Enum.Material.Glass or Enum.Material.Neon,
			Transparency = i % 2 == 0 and 0.25 or 0,
			Color = color:Lerp(Color3.new(1, 1, 1), rng:NextNumber(0, 0.25)),
		}, cluster)
		if i == 1 then
			create("PointLight", { Color = color, Range = 14 * scale, Brightness = 1.5 }, crystal)
		end
	end
end

local function makeMushroom(base: Vector3, s: number, folder: Instance)
	local stemH = 2 * s
	vCylinder(base + Vector3.new(0, stemH / 2, 0), stemH, 0.6 * s, {
		Name = "MushroomStem",
		Color = Color3.fromRGB(240, 235, 220),
		CanCollide = false,
	}, folder)
	local cap = ball(base + Vector3.new(0, stemH + 0.2 * s, 0), 2 * s, {
		Name = "MushroomCap",
		Color = Color3.fromRGB(140, 120, 200),
		CanCollide = false,
	}, folder)
	-- Les chapeaux brillent la nuit
	MapUtil.tagNightLight(cap, CRYSTAL_COLORS[rng:NextInteger(1, #CRYSTAL_COLORS)], Color3.fromRGB(140, 120, 200))
end

local function buildValley(folder: Instance)
	-- Plateforme centrale en marbre avec bordure lumineuse
	vCylinder(CENTER + Vector3.new(0, 0.6, 0), 1.2, 32, {
		Name = "SecretFloor",
		Material = Enum.Material.Marble,
		Color = Color3.fromRGB(225, 250, 245),
	}, folder)
	vCylinder(CENTER + Vector3.new(0, 0.5, 0), 1, 33.5, {
		Name = "SecretEdge",
		Material = Enum.Material.Neon,
		Color = SECRET.Color,
		CanCollide = false,
	}, folder)

	-- Mât gradué au centre + 4 jump pads autour
	local maxHeight = (SECRET.PadBoost ^ 2) / (2 * workspace.Gravity)
	local poleHeight = math.ceil((maxHeight + 20) / 20) * 20
	MapUtil.makeHeightPole(CENTER + Vector3.new(0, 1.2, 0), poleHeight, 20, SECRET.Color, folder)
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		MapUtil.makeJumpPad(CENTER + Vector3.new(math.cos(a) * 10, 1.7, math.sin(a) * 10), SECRET, folder)
	end

	-- 4 grands piliers de cristal au bord de la plateforme
	for i = 0, 3 do
		local a = math.rad(i * 90)
		makeCrystalCluster(CENTER + Vector3.new(math.cos(a) * 16, 1, math.sin(a) * 16), 1.3, folder)
	end

	-- Cristaux le long des falaises (sauf devant le tunnel)
	local tunnelAngle = math.atan2(-DIR.Z, -DIR.X)
	for i = 1, 16 do
		local a = i / 16 * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
		local gap = math.abs(math.atan2(math.sin(a - tunnelAngle), math.cos(a - tunnelAngle)))
		if gap > 0.35 then
			local d = R - rng:NextNumber(3, 6)
			makeCrystalCluster(CENTER + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d), rng:NextNumber(0.8, 1.4), folder)
		end
	end

	-- Champignons lumineux
	for _ = 1, 24 do
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(19, R - 3)
		makeMushroom(CENTER + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d), rng:NextNumber(0.7, 1.4), folder)
	end
	-- Quelques champignons devant la cascade, comme indice...
	for i = 1, 5 do
		local pos = POOL_POS - DIR * (10 + i * 3) + SIDE * rng:NextNumber(-9, 9)
		makeMushroom(pos, rng:NextNumber(0.6, 1), folder)
	end

	-- Lucioles qui flottent dans toute la vallée
	local fireflies = part({
		Name = "Fireflies",
		Size = Vector3.new(R * 1.8, 14, R * 1.8),
		Position = CENTER + Vector3.new(0, 8, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	create("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(210, 255, 150), Color3.fromRGB(120, 255, 220)),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, 0.35),
			NumberSequenceKeypoint.new(0.8, 0.35),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Lifetime = NumberRange.new(4, 7),
		Rate = 30,
		Speed = NumberRange.new(0.5, 1.5),
		SpreadAngle = Vector2.new(180, 180),
		RotSpeed = NumberRange.new(-30, 30),
		LightEmission = 1,
	}, fireflies)

	-- Titre flottant
	local titleAnchor = part({
		Name = "SecretTitle",
		Size = Vector3.one,
		Position = CENTER + Vector3.new(0, 34, 0),
		Transparency = 1,
		CanCollide = false,
	}, folder)
	MapUtil.billboard(titleAnchor, "✨ " .. string.upper(SECRET.Label) .. " ✨", SECRET.Color, UDim2.fromScale(40, 7), 0)
	MapUtil.billboard(titleAnchor, "Zone secrète • Pads " .. SECRET.PadBoost, Color3.new(1, 1, 1), UDim2.fromScale(30, 3), -5)
end

---------------------------------------------------------------------
-- Surveillance côté serveur (anti-triche)
---------------------------------------------------------------------

local function getLevel(player: Player): number
	local stats = player:FindFirstChild("leaderstats")
	local level = stats and stats:FindFirstChild("Niveau")
	return level and (level :: IntValue).Value or 1
end

-- Vrai si la position est DANS la vallée (au-delà de la barrière,
-- sous le haut des falaises).
local function isInsideValley(pos: Vector3): boolean
	local flat = Vector3.new(pos.X - CENTER.X, 0, pos.Z - CENTER.Z)
	return flat.Magnitude < R + T / 2 - 1 and pos.Y < GROUND_Y + H - 4
end

local function startGuard()
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and isInsideValley(root.Position) and getLevel(player) < SECRET.RequiredLevel then
					character:PivotTo(CFrame.lookAt(KICK_POS, KICK_POS - DIR))
					player:SetAttribute("SecretKicked", os.clock()) -- le client affiche un message
				end
			end
		end
	end)
end

---------------------------------------------------------------------

function SecretZone.Build(map: Instance)
	local folder = create("Folder", { Name = "Secret_" .. SECRET.Name }, map:FindFirstChild("Zones") or map)
	carveTerrain()
	buildWaterfall(folder)
	buildBarrier(folder)
	buildValley(folder)
	startGuard()
end

-- Positions utiles pour les autres modules (sons, particules).
SecretZone.Center = CENTER
SecretZone.WaterfallPosition = WATERFALL_POS

return SecretZone
