--[[
	Minimap.lua  (ModuleScript client)

	Petit radar en bas à droite (en haut à droite sur mobile, pour ne pas
	gêner le bouton de saut) :

	        N
	    ┌────────┐
	    │   🟢   │   Prairie (nord)
	    │🟣 ⚪ 🔵│   Cosmos ← Hub → Nuages
	    │   🟠   │   Volcan (sud)
	    └────────┘

	Le fond (sol, chemins, hub, 4 zones) est dessiné une seule fois :
	c'est l'image statique. Seuls les points des joueurs bougent.
	La flèche blanche = toi (elle tourne selon ta direction),
	les petits points gris = les autres joueurs.
	Les zones encore verrouillées affichent un cadenas.

	Les dimensions viennent de Config.Map (les mêmes que MapBuilder).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local UIKit = require(script.Parent.UIKit)

local create, label, corner, stroke = UIKit.create, UIKit.label, UIKit.corner, UIKit.stroke
local C = UIKit.Colors

-- Géométrie partagée avec MapBuilder (Config.Map)
local MAP_HUB_RADIUS = Config.Map.HubRadius
local MAP_ZONE_DISTANCE = Config.Map.ZoneDistance
local MAP_ZONE_RADIUS = Config.Map.ZoneRadius

-- Demi-largeur (en studs) de la zone affichée par la minimap.
local VIEW_HALF = 225
local SIZE = 190 -- taille en pixels

local Minimap = {}
Minimap.__index = Minimap

-- Convertit une position du monde (X, Z) en position dans la minimap (0..1).
-- Nord (-Z) en haut, Est (+X) à droite.
local function toMap(x: number, z: number): (number, number)
	return 0.5 + x / (2 * VIEW_HALF), 0.5 + z / (2 * VIEW_HALF)
end

local function studs(n: number): number
	return n / (2 * VIEW_HALF) -- studs → fraction de la minimap
end

function Minimap.new(screenGui: ScreenGui)
	local self = setmetatable({}, Minimap)
	self.zoneMarkers = {}
	self.otherDots = {}

	local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

	local frame = create("Frame", {
		Name = "Minimap",
		AnchorPoint = if isTouch then Vector2.new(1, 0) else Vector2.new(1, 1),
		Position = if isTouch then UDim2.new(1, -14, 0, 14) else UDim2.new(1, -14, 1, -14),
		Size = UDim2.fromOffset(SIZE, SIZE + 20),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.1,
		Parent = screenGui,
	}, { corner(16), stroke(C.White, 3) })
	if isTouch then
		create("UIScale", { Scale = 0.75, Parent = frame })
	end

	label({
		Position = UDim2.fromOffset(0, 3),
		Size = UDim2.new(1, 0, 0, 22),
		Text = "🗺️ CARTE",
		MaxTextSize = 20,
		Parent = frame,
	})

	-- Zone de dessin (clippée pour que rien ne dépasse)
	local map = create("Frame", {
		Name = "Map",
		Position = UDim2.fromOffset(8, 28),
		Size = UDim2.fromOffset(SIZE - 16, SIZE - 16), -- carré, pour garder les proportions
		BackgroundColor3 = Color3.fromRGB(80, 160, 70),
		ClipsDescendants = true,
		Parent = frame,
	}, {
		corner(12),
		UIKit.gradient(Color3.fromRGB(110, 190, 90), Color3.fromRGB(60, 130, 60), 45),
	})
	self.map = map

	-----------------------------------------------------------------
	-- Fond statique
	-----------------------------------------------------------------

	-- Chemins hub → zones
	for _, zone in Config.Zones do
		local d = zone.Direction
		local mx, my = toMap(d.X * MAP_ZONE_DISTANCE / 2, d.Z * MAP_ZONE_DISTANCE / 2)
		local horizontal = math.abs(d.X) > 0.5
		local len = studs(MAP_ZONE_DISTANCE)
		create("Frame", {
			Name = "Path",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(mx, my),
			Size = if horizontal then UDim2.new(len, 0, 0, 6) else UDim2.new(0, 6, len, 0),
			BackgroundColor3 = Color3.fromRGB(210, 190, 150),
			BorderSizePixel = 0,
			Parent = map,
		})
	end

	-- Hub
	local hx, hy = toMap(0, 0)
	local hub = create("Frame", {
		Name = "Hub",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(hx, hy),
		Size = UDim2.fromScale(studs(MAP_HUB_RADIUS * 2), studs(MAP_HUB_RADIUS * 2)),
		BackgroundColor3 = Color3.fromRGB(200, 200, 210),
		Parent = map,
	}, { UIKit.round(), stroke(C.White, 2) })
	label({ Text = "HUB", Size = UDim2.fromScale(0.8, 0.4), Position = UDim2.fromScale(0.1, 0.3), MaxTextSize = 14, StrokeThickness = 1.5, Parent = hub })

	-- Zones
	for _, zone in Config.Zones do
		local d = zone.Direction
		local zx, zy = toMap(d.X * MAP_ZONE_DISTANCE, d.Z * MAP_ZONE_DISTANCE)
		local circle = create("Frame", {
			Name = zone.Name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(zx, zy),
			Size = UDim2.fromScale(studs(MAP_ZONE_RADIUS * 2), studs(MAP_ZONE_RADIUS * 2)),
			BackgroundColor3 = zone.Color,
			Parent = map,
		}, { UIKit.round(), stroke(C.White, 2) })
		local nameLabel = label({
			Text = zone.Name,
			Size = UDim2.fromScale(1.3, 0.32),
			Position = UDim2.fromScale(-0.15, 0.18),
			MaxTextSize = 13,
			StrokeThickness = 1.5,
			Parent = circle,
		})
		local lockLabel = label({
			Text = "🔒 " .. zone.RequiredLevel,
			Size = UDim2.fromScale(1, 0.32),
			Position = UDim2.fromScale(0, 0.52),
			MaxTextSize = 12,
			StrokeThickness = 1.5,
			Parent = circle,
		})
		self.zoneMarkers[zone.Name] = { circle = circle, lock = lockLabel, name = nameLabel, zone = zone }
	end

	-- Îles célestes (dans le ciel : cercle plus clair, bord pointillé = blanc fin)
	for _, zone in Config.SkyZones do
		local center = Config.GetSkyZoneCenter(zone)
		local zx, zy = toMap(center.X, center.Z)
		local circle = create("Frame", {
			Name = "Sky" .. zone.Name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(zx, zy),
			Size = UDim2.fromScale(studs(zone.Radius * 2), studs(zone.Radius * 2)),
			BackgroundColor3 = zone.Color,
			ZIndex = 3,
			Parent = map,
		}, { UIKit.round(), stroke(Color3.fromRGB(200, 230, 255), 1) })
		local nameLabel = label({
			Text = "☁️" .. zone.Name,
			Size = UDim2.fromScale(1.3, 0.32),
			Position = UDim2.fromScale(-0.15, 0.18),
			MaxTextSize = 12,
			StrokeThickness = 1.5,
			ZIndex = 3,
			Parent = circle,
		})
		local lockLabel = label({
			Text = "🔒 " .. zone.RequiredLevel,
			Size = UDim2.fromScale(1, 0.32),
			Position = UDim2.fromScale(0, 0.52),
			MaxTextSize = 12,
			StrokeThickness = 1.5,
			ZIndex = 3,
			Parent = circle,
		})
		self.zoneMarkers["Sky" .. zone.Name] = { circle = circle, lock = lockLabel, name = nameLabel, zone = zone }
	end

	-- Repère "N" pour le nord
	label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 1),
		Size = UDim2.fromOffset(16, 14),
		Text = "N",
		TextColor3 = C.Gold,
		MaxTextSize = 13,
		StrokeThickness = 1.5,
		ZIndex = 4,
		Parent = map,
	})

	-----------------------------------------------------------------
	-- Joueur local : flèche orientée
	-----------------------------------------------------------------
	local me = create("Frame", {
		Name = "Me",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
		ZIndex = 10,
		Parent = map,
	})
	-- "Nez" de la flèche (petit carré tourné à 45° devant le point)
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(9, 9),
		Rotation = 45,
		BackgroundColor3 = C.White,
		BorderSizePixel = 0,
		ZIndex = 10,
		Parent = me,
	})
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(13, 13),
		BackgroundColor3 = Color3.fromRGB(255, 70, 70),
		ZIndex = 11,
		Parent = me,
	}, { UIKit.round(), stroke(C.White, 2) })
	self.me = me

	-----------------------------------------------------------------
	-- Mise à jour à chaque image
	-----------------------------------------------------------------
	local localPlayer = Players.LocalPlayer
	RunService.RenderStepped:Connect(function()
		self:_updateDot(localPlayer, me, true)
		-- Autres joueurs
		local seen = {}
		for _, other in Players:GetPlayers() do
			if other ~= localPlayer then
				seen[other] = true
				local dot = self.otherDots[other]
				if not dot then
					dot = create("Frame", {
						Name = other.Name,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Size = UDim2.fromOffset(8, 8),
						BackgroundColor3 = Color3.fromRGB(230, 230, 240),
						ZIndex = 8,
						Parent = map,
					}, { UIKit.round(), stroke(C.Black, 1, 0.3) })
					self.otherDots[other] = dot
				end
				self:_updateDot(other, dot, false)
			end
		end
		for other, dot in self.otherDots do
			if not seen[other] then
				dot:Destroy()
				self.otherDots[other] = nil
			end
		end
	end)

	return self
end

function Minimap:_updateDot(player: Player, dot: Frame, rotate: boolean)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		dot.Visible = false
		return
	end
	dot.Visible = true
	local pos = root.Position
	local x, y = toMap(pos.X, pos.Z)
	-- Hors de la carte : on garde le point collé au bord.
	dot.Position = UDim2.fromScale(math.clamp(x, 0.03, 0.97), math.clamp(y, 0.03, 0.97))
	if rotate then
		local look = root.CFrame.LookVector
		-- 0° = nord (-Z), sens horaire comme la propriété Rotation.
		dot.Rotation = math.deg(math.atan2(look.X, -look.Z))
	end
end

-- Met à jour les cadenas selon le niveau du joueur.
function Minimap:update(stats)
	for _, marker in self.zoneMarkers do
		local unlocked = stats.Level >= marker.zone.RequiredLevel
		marker.lock.Visible = not unlocked
		marker.circle.BackgroundTransparency = unlocked and 0 or 0.5
		marker.name.Position = unlocked and UDim2.fromScale(-0.15, 0.34) or UDim2.fromScale(-0.15, 0.18)
	end
end

return Minimap
