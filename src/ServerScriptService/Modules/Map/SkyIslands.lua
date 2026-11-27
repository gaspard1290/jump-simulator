--[[
	SkyIslands.lua  (ModuleScript serveur, construction de la map)

	Les 3 îles célestes (Config.SkyZones), zones de saut des niveaux
	22, 25 et 28. Elles flottent au-dessus des diagonales de la map :

	          Aurore (NO, 22)        Tempête (NE, 25)
	                     \\            /
	                        [ HUB ]
	                     /
	          Olympe (SO, 28)

	Chaque île :
	  - un rocher flottant (cônes empilés) avec un plateau aux couleurs de l'île
	  - 3 jump pads (MapUtil.makeJumpPad : ils marchent comme ceux des zones)
	  - un mât gradué, des cristaux, une bordure lumineuse
	  - un portail retour vers le hub

	Dans le hub : un portail par île, sur sa diagonale. Les portails sont
	tagués "SkyPortal" (attributs RequiredLevel, Destination, Label) et
	gérés par Modules/SkyPortals.lua (téléportation vérifiée par le serveur).

	Appelé à la fin de MapBuilder.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapUtil = require(script.Parent.MapUtil)

local create = MapUtil.create
local part = MapUtil.part
local vCylinder = MapUtil.vCylinder
local ball = MapUtil.ball
local billboard = MapUtil.billboard

local GROUND_Y = Config.Map.GroundY
local PORTALS = Config.SkyPortals

local SkyIslands = {}

-- Matériau du plateau de chaque île (le reste vient de zone.Color).
local FLOORS = {
	Aurore = { Enum.Material.Glacier, Color3.fromRGB(190, 255, 235) },
	Tempete = { Enum.Material.Slate, Color3.fromRGB(70, 75, 95) },
	Olympe = { Enum.Material.Marble, Color3.fromRGB(245, 240, 225) },
}

---------------------------------------------------------------------
-- Portail : anneau vertical néon + dalle à toucher
---------------------------------------------------------------------

-- Construit un portail posé en "base" (centre au sol), tourné vers "facing".
-- Renvoie la dalle à toucher.
local function makePortal(base: Vector3, facing: Vector3, color: Color3, text: string, parent: Instance): BasePart
	local folder = create("Model", { Name = "Portal" }, parent)
	local cf = CFrame.lookAt(base, base + facing)
	local radius = 5
	local segments = 16
	for i = 0, segments - 1 do
		local a = i / segments * math.pi * 2
		local pos = (cf * CFrame.new(math.cos(a) * radius, radius + 0.6 + math.sin(a) * radius, 0)).Position
		local tangent = cf:VectorToWorldSpace(Vector3.new(-math.sin(a), math.cos(a), 0))
		part({
			Name = "Ring",
			Size = Vector3.new(0.8, 0.8, 2 * math.pi * radius / segments + 0.3),
			CFrame = CFrame.lookAt(pos, pos + tangent),
			Material = Enum.Material.Neon,
			Color = color,
			CanCollide = false,
		}, folder)
	end
	-- Voile lumineux au centre de l'anneau
	local veil = part({
		Name = "Veil",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, radius * 2 - 0.6, radius * 2 - 0.6),
		CFrame = cf * CFrame.new(0, radius + 0.6, 0) * CFrame.Angles(0, math.rad(90), 0),
		Material = Enum.Material.ForceField,
		Color = color,
		Transparency = 0.2,
		CanCollide = false,
		CastShadow = false,
	}, folder)
	create("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(color),
		Size = NumberSequence.new(0.5, 0),
		Lifetime = NumberRange.new(1, 1.6),
		Rate = 20,
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 1,
	}, veil)
	create("PointLight", { Color = color, Range = 14, Brightness = 1.5 }, veil)

	-- Dalle au sol : c'est elle qu'on touche pour partir
	local pad = vCylinder(base + Vector3.new(0, 0.7, 0), 0.6, 8, {
		Name = "PortalPad",
		Material = Enum.Material.Neon,
		Color = color,
	}, folder)
	billboard(pad, text, Color3.new(1, 1, 1), UDim2.fromScale(16, 3), 12).Name = "PortalLabel"
	return pad
end

local function tagPortal(pad: BasePart, requiredLevel: number, destination: Vector3, label: string)
	pad:SetAttribute("RequiredLevel", requiredLevel)
	pad:SetAttribute("Destination", destination)
	pad:SetAttribute("Label", label)
	CollectionService:AddTag(pad, "SkyPortal")
end

---------------------------------------------------------------------
-- Une île
---------------------------------------------------------------------

local function buildIsland(zone, parent: Instance)
	local folder = create("Folder", { Name = zone.Name }, parent)
	local top = Config.GetSkyZoneCenter(zone) -- dessus du plateau
	local r = zone.Radius
	local floor = FLOORS[zone.Name] or { Enum.Material.Slate, zone.Color }
	local rock = Color3.fromRGB(105, 95, 90)

	-- 1) Plateau + bordure lumineuse
	vCylinder(top - Vector3.new(0, 1.5, 0), 3, r * 2, {
		Name = "IslandFloor",
		Material = floor[1],
		Color = floor[2],
	}, folder)
	vCylinder(top - Vector3.new(0, 0.05, 0), 0.3, r * 2 + 1.2, {
		Name = "NeonEdge",
		Material = Enum.Material.Neon,
		Color = zone.Color,
		CanCollide = false,
	}, folder)

	-- 2) Dessous rocheux : disques de plus en plus petits (cône)
	local layers = 6
	for i = 1, layers do
		local t = i / layers
		vCylinder(top - Vector3.new(0, 3 + i * 3.5, 0), 3.6, r * 2 * (1 - t * 0.85), {
			Name = "IslandRock",
			Material = Enum.Material.Rock,
			Color = rock:Lerp(Color3.fromRGB(60, 55, 55), t),
		}, folder)
	end
	-- Petits rochers qui flottent autour
	local rng = Random.new(zone.RequiredLevel)
	for _ = 1, 6 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(r + 6, r + 14)
		ball(top + Vector3.new(math.cos(a) * d, rng:NextNumber(-16, -4), math.sin(a) * d), rng:NextNumber(3, 6), {
			Name = "FloatingRock",
			Material = Enum.Material.Rock,
			Color = rock,
			CanCollide = false,
		}, folder)
	end

	-- 3) Cristaux aux couleurs de l'île, sur le bord
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2 + 0.2
		local h = rng:NextNumber(5, 10)
		local crystal = part({
			Name = "Crystal",
			Size = Vector3.new(2, h, 2),
			CFrame = CFrame.new(top + Vector3.new(math.cos(a) * (r - 3), h / 2, math.sin(a) * (r - 3)))
				* CFrame.Angles(rng:NextNumber(-0.25, 0.25), a, rng:NextNumber(-0.25, 0.25)),
			Material = Enum.Material.Neon,
			Color = zone.Color,
			Transparency = 0.15,
		}, folder)
		if i % 3 == 0 then
			create("PointLight", { Color = zone.Color, Range = 16, Brightness = 1.2 }, crystal)
		end
	end

	-- 4) Mât gradué au centre + 3 jump pads face au hub
	local maxPadHeight = zone.PadBoost ^ 2 / (2 * workspace.Gravity)
	local poleHeight = math.ceil((maxPadHeight + 20) / 50) * 50
	MapUtil.makeHeightPole(top, poleHeight, 50, zone.Color, folder)
	local toHub = -zone.Direction
	for i = -1, 1 do
		local a = math.atan2(toHub.Z, toHub.X) + i * 0.8
		-- (centre du pad 0,5 stud au-dessus du plateau, comme dans les zones)
		MapUtil.makeJumpPad(top + Vector3.new(math.cos(a) * (r * 0.55), 0.5, math.sin(a) * (r * 0.55)), zone, folder)
	end

	-- 5) Nom de l'île
	local title = part({
		Name = "Title",
		Size = Vector3.one,
		Position = top + Vector3.new(0, 26, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, folder)
	billboard(title, string.format("☁️ %s ☁️\nNiveau %d+", zone.Label, zone.RequiredLevel), zone.Color, UDim2.fromScale(30, 6), 0)

	-- 6) Portail retour vers le hub (côté opposé aux pads)
	local backBase = top + zone.Direction * (r - 7)
	local back = makePortal(backBase, toHub, Color3.fromRGB(255, 255, 255), "🏠 Retour au hub", folder)
	-- Arrivée dans le hub : sur la place, à 45° du portail (loin des
	-- spawns, de la fontaine et du portail, même pour un géant).
	local side = CFrame.Angles(0, math.rad(45), 0):VectorToWorldSpace(zone.Direction)
	tagPortal(back, 1, side * 22 + Vector3.new(0, GROUND_Y + 1.2, 0), "Hub")
end

---------------------------------------------------------------------

function SkyIslands.Build(map: Instance)
	local folder = create("Folder", { Name = "SkyIslands" }, map)
	local hubPortals = create("Folder", { Name = "SkyPortals" }, map:FindFirstChild("Hub") or folder)
	for _, zone in Config.SkyZones do
		buildIsland(zone, folder)

		-- Portail du hub, sur la diagonale de l'île, tourné vers le centre
		local base = zone.Direction * PORTALS.HubDistance + Vector3.new(0, GROUND_Y + 1.2, 0)
		local pad = makePortal(
			base,
			-zone.Direction,
			zone.Color,
			string.format("☁️ %s\n🔒 Niveau %d", zone.Label, zone.RequiredLevel),
			hubPortals
		)
		-- Arrivée : sur le côté de l'île, loin du mât, des pads et du portail
		local side = Vector3.new(-zone.Direction.Z, 0, zone.Direction.X)
		local arrival = Config.GetSkyZoneCenter(zone) + side * 11
		tagPortal(pad, zone.RequiredLevel, arrival, zone.Label)
	end
	return folder
end

return SkyIslands
