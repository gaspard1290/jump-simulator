--[[
	SizeCourses.lua  (ModuleScript serveur, construction de la map)

	Les "Parcours de géants", au sud-est du hub (Config.SizeCourses).
	Trois parcours côte à côte, chacun :

	  [panneau]  escalier  [barrière]  départ  ▢   ▢   ▢   ▢   arrivée + 🏆
	                                          <gap> <gap> ...

	  - Les blocs sont à Height studs du sol. Le vide entre deux blocs
	    vient de Config.GetCourseGap() : la portée d'un saut (vitesse de
	    marche × temps en l'air + largeur du corps) au niveau requis,
	    × GapFactor. Plus petit, on tombe : il faut grandir.
	  - Barrière à l'entrée (tag "SizeGate", attribut RequiredScale) :
	    solide pour tout le monde côté serveur, le client la rend
	    traversable si son personnage est assez grand (SizeGates.client.lua).
	  - Arrivée : un grand panneau "FÉLICITATIONS" (arche + feux
	    d'artifice) et des pièces à ramasser, posées par CoinSpawner
	    (SizeCourses.GetFinishCenter). Plus de coffre.

	Appelé à la fin de MapBuilder.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapUtil = require(script.Parent.MapUtil)

local create = MapUtil.create
local part = MapUtil.part
local surfaceText = MapUtil.surfaceText
local billboard = MapUtil.billboard

local SETTINGS = Config.SizeCourses
local GROUND_Y = Config.Map.GroundY

local STEP_RISE = 2
local STEP_DEPTH = 2.5
local STAIR_WIDTH = 10
local START_DEPTH = 14
local END_DEPTH = 14
local PLATFORM_WIDTH = 18
local GATE_WIDTH = 30

local SizeCourses = {}

-- Repère d'un parcours : origine (bas de la barrière), avant, côté.
local function courseFrame(index: number)
	local forward = SETTINGS.Direction
	local side = Vector3.new(-forward.Z, 0, forward.X) -- perpendiculaire, à plat
	local offset = (index - (#SETTINGS.Courses + 1) / 2) * SETTINGS.Spacing
	local origin = forward * SETTINGS.Distance + side * offset + Vector3.new(0, GROUND_Y, 0)
	return origin, forward, side
end

-- Longueur totale d'un parcours (de la barrière au bout de l'arrivée).
local function courseLength(course): number
	local gap = Config.GetCourseGap(course)
	return START_DEPTH + (course.Blocks + 1) * gap + course.Blocks * course.BlockSize + END_DEPTH
end

-- Centre du dessus de la plateforme d'arrivée (utilisé par CoinSpawner
-- pour y poser les pièces de récompense).
function SizeCourses.GetFinishCenter(index: number): Vector3
	local course = SETTINGS.Courses[index]
	local origin, forward = courseFrame(index)
	local gap = Config.GetCourseGap(course)
	local along = START_DEPTH + course.Blocks * (gap + course.BlockSize) + gap
	return origin + forward * (along + END_DEPTH / 2) + Vector3.new(0, GROUND_Y + SETTINGS.Height, 0)
end

-- Vrai si (x, z) est sur un parcours ou son escalier : pas d'arbres ici.
function SizeCourses.IsReserved(x: number, z: number, margin: number): boolean
	local p = Vector3.new(x, GROUND_Y, z)
	for index, course in SETTINGS.Courses do
		local origin, forward, side = courseFrame(index)
		local rel = p - origin
		local along = rel:Dot(forward)
		local across = math.abs(rel:Dot(side))
		local stairs = math.ceil(SETTINGS.Height / STEP_RISE) * STEP_DEPTH
		if along > -stairs - 14 - margin and along < courseLength(course) + 6 + margin and across < GATE_WIDTH / 2 + 4 + margin then
			return true
		end
	end
	return false
end

-- Bloc posé à "along" studs devant l'origine, dessus à la hauteur top.
-- CFrame orienté dans le sens du parcours.
local function slab(origin: Vector3, forward: Vector3, along: number, depth: number, width: number, top: number, thickness: number, props, parent)
	local center = origin + forward * along + Vector3.new(0, top - thickness / 2, 0)
	local p = part(props, parent)
	p.Size = Vector3.new(width, thickness, depth)
	p.CFrame = CFrame.lookAt(center, center + forward)
	return p
end

-- Pilier décoratif sous un bloc.
local function pillar(position: Vector3, height: number, size: number, color: Color3, parent)
	part({
		Name = "Pillar",
		Size = Vector3.new(size, height, size),
		CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)),
		Material = Enum.Material.Concrete,
		Color = color,
	}, parent)
end

local function buildCourse(index: number, course, parent: Instance)
	local folder = create("Folder", { Name = course.Name }, parent)
	local origin, forward, side = courseFrame(index)
	local H = SETTINGS.Height
	local gap = Config.GetCourseGap(course)
	local requiredScale = Config.GetScaleForLevel(course.RequiredLevel)
	local stoneColor = Color3.fromRGB(205, 200, 190)
	local accent = course.Color

	-- 1) Escalier (marches pleines, du sol au départ)
	local steps = math.ceil(H / STEP_RISE)
	for k = 1, steps do
		local top = math.min(k * STEP_RISE, H)
		slab(origin, forward, -(steps - k + 0.5) * STEP_DEPTH, STEP_DEPTH, STAIR_WIDTH, GROUND_Y + top, top, {
			Name = "Step",
			Material = Enum.Material.Slate,
			Color = if k % 2 == 0 then stoneColor else Color3.fromRGB(180, 175, 165),
		}, folder)
	end

	-- 2) Plateforme de départ
	slab(origin, forward, START_DEPTH / 2, START_DEPTH, PLATFORM_WIDTH, GROUND_Y + H, 2, {
		Name = "StartPlatform",
		Material = Enum.Material.Slate,
		Color = stoneColor,
	}, folder)
	for _, s in { -1, 1 } do
		pillar(origin + forward * (START_DEPTH / 2) + side * s * 6, H - 2, 3, stoneColor, folder)
	end

	-- 3) Barrière de taille, juste après la dernière marche
	local gateCenter = origin + forward * 1 + Vector3.new(0, GROUND_Y + H + 11, 0)
	local gate = part({
		Name = "SizeGate",
		Size = Vector3.new(GATE_WIDTH, 22, 1),
		CFrame = CFrame.lookAt(gateCenter, gateCenter + forward),
		Material = Enum.Material.ForceField,
		Color = Color3.fromRGB(255, 80, 80),
		Transparency = 0.3,
		CastShadow = false,
	}, folder)
	gate:SetAttribute("RequiredScale", requiredScale)
	gate:SetAttribute("RequiredLevel", course.RequiredLevel)
	gate:SetAttribute("CourseName", course.Name)
	CollectionService:AddTag(gate, "SizeGate")
	local gateLabel = billboard(
		gate,
		string.format("🔒 Taille x%.2f requise", requiredScale),
		Color3.fromRGB(255, 120, 120),
		UDim2.fromScale(16, 3),
		13
	)
	gateLabel.Name = "GateLabel"

	-- 4) Les blocs séparés par le vide
	local along = START_DEPTH
	for b = 1, course.Blocks do
		along += gap
		local block = slab(origin, forward, along + course.BlockSize / 2, course.BlockSize, course.BlockSize, GROUND_Y + H, 2, {
			Name = "Block" .. b,
			Material = Enum.Material.Neon,
			Color = accent,
		}, folder)
		block:SetAttribute("Gap", gap)
		pillar(origin + forward * (along + course.BlockSize / 2), H - 2, 2, stoneColor, folder)
		along += course.BlockSize
	end

	-- 5) Arrivée + panneau FÉLICITATIONS
	along += gap
	slab(origin, forward, along + END_DEPTH / 2, END_DEPTH, PLATFORM_WIDTH, GROUND_Y + H, 2, {
		Name = "EndPlatform",
		Material = Enum.Material.Slate,
		Color = stoneColor,
	}, folder)
	for _, s in { -1, 1 } do
		pillar(origin + forward * (along + END_DEPTH / 2) + side * s * 6, H - 2, 3, stoneColor, folder)
	end

	-- Arche "FÉLICITATIONS" au-dessus de l'arrivée (plus de coffre :
	-- la récompense, ce sont les pièces posées par CoinSpawner ici).
	local finishCenter = origin + forward * (along + END_DEPTH / 2) + Vector3.new(0, GROUND_Y + H, 0)
	local archCF = CFrame.lookAt(finishCenter, finishCenter + forward)
	for _, s in { -1, 1 } do
		part({
			Name = "FinishPillar",
			Size = Vector3.new(1.6, 16, 1.6),
			CFrame = archCF * CFrame.new(s * (PLATFORM_WIDTH / 2 - 1), 8, END_DEPTH / 2 - 1.5),
			Material = Enum.Material.Marble,
			Color = Color3.fromRGB(245, 240, 230),
		}, folder)
	end
	local banner = part({
		Name = "FinishBanner",
		Size = Vector3.new(PLATFORM_WIDTH, 4.5, 0.8),
		CFrame = archCF * CFrame.new(0, 15, END_DEPTH / 2 - 1.5),
		Material = Enum.Material.Neon,
		Color = accent,
	}, folder)
	local finishText = string.format("🏆 FÉLICITATIONS ! 🏆\n%s réussi", course.Name)
	surfaceText(banner, Enum.NormalId.Front, finishText, Color3.new(1, 1, 1))
	surfaceText(banner, Enum.NormalId.Back, finishText, Color3.new(1, 1, 1))
	-- Feux d'artifice (confettis) en continu au-dessus de la bannière
	create("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 220, 60)),
			ColorSequenceKeypoint.new(0.66, Color3.fromRGB(90, 220, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 100, 255)),
		}),
		Size = NumberSequence.new(0.7, 0),
		Lifetime = NumberRange.new(1.2, 2),
		Rate = 25,
		Speed = NumberRange.new(10, 18),
		SpreadAngle = Vector2.new(35, 35),
		Acceleration = Vector3.new(0, -12, 0),
		EmissionDirection = Enum.NormalId.Top,
		LightEmission = 1,
	}, banner)
	-- Zone invisible sur l'arrivée : le client fête l'arrivée du joueur
	-- (son + message, voir SizeGates.client.lua). Purement visuel.
	local finishZone = part({
		Name = "FinishZone",
		Size = Vector3.new(PLATFORM_WIDTH, 8, END_DEPTH),
		CFrame = archCF * CFrame.new(0, 4, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	}, folder)
	finishZone:SetAttribute("CourseName", course.Name)
	finishZone:SetAttribute("CourseIndex", index)
	CollectionService:AddTag(finishZone, "SizeCourseFinish")

	-- 6) Panneau à côté du bas de l'escalier, tourné vers le hub
	local signAlong = -(steps * STEP_DEPTH) + 4
	local signBase = origin + forward * signAlong + side * (STAIR_WIDTH / 2 + 5)
	for _, s in { -3.5, 3.5 } do
		part({
			Name = "SignPost",
			Size = Vector3.new(0.8, 9, 0.8),
			CFrame = CFrame.new(signBase + side * s + Vector3.new(0, GROUND_Y + 4.5, 0)),
			Material = Enum.Material.Wood,
			Color = Color3.fromRGB(120, 80, 45),
		}, folder)
	end
	local boardCenter = signBase + Vector3.new(0, GROUND_Y + 7, 0)
	local board = part({
		Name = "Sign",
		Size = Vector3.new(9, 5, 0.6),
		CFrame = CFrame.lookAt(boardCenter, boardCenter - forward), -- face avant vers le hub
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(160, 110, 60),
	}, folder)
	surfaceText(
		board,
		Enum.NormalId.Front,
		string.format("%s\nTaille x%.2f minimum\n(niveau %d)\nVide : %d studs", course.Name, requiredScale, course.RequiredLevel, math.floor(gap + 0.5)),
		Color3.new(1, 1, 1)
	)
	-- Bandeau lumineux au-dessus du panneau
	part({
		Name = "SignStripe",
		Size = Vector3.new(9, 0.6, 0.7),
		CFrame = board.CFrame * CFrame.new(0, 2.8, 0),
		Material = Enum.Material.Neon,
		Color = accent,
	}, folder)
end

function SizeCourses.Build(map: Instance)
	local folder = create("Folder", { Name = "SizeCourses" }, map)
	for index, course in SETTINGS.Courses do
		buildCourse(index, course, folder)
	end

	-- Grand titre au-dessus des trois parcours
	local first = courseFrame(1)
	local last = courseFrame(#SETTINGS.Courses)
	local titleAnchor = part({
		Name = "Title",
		Size = Vector3.one,
		Position = (first + last) / 2 + Vector3.new(0, GROUND_Y + SETTINGS.Height + 26, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	billboard(titleAnchor, "🦶 PARCOURS DE GÉANTS 🦶\nGrandis pour sauter plus loin !", Color3.fromRGB(255, 235, 120), UDim2.fromScale(40, 8), 0)
	return folder
end

return SizeCourses
