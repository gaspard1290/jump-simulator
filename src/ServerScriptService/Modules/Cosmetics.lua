--[[
	Cosmetics.lua  (ModuleScript serveur)

	Les cosmétiques achetables de la boutique. Purement visuels, et créés
	par le SERVEUR : tous les joueurs les voient.

	  ✨ Traînées (Config.Trails)
	       Un objet Trail entre deux Attachments du HumanoidRootPart.
	       CosmeticsClient ne l'allume que pendant les sauts
	       (Config.TrailSettings.OnlyWhileJumping).
	  🎩 Chapeaux (Config.Hats)
	       Quelques parts simples soudées à la tête (modèle "CosmeticHat").
	  💥 Effets de saut (Config.JumpBursts)
	       Le serveur écrit seulement l'attribut "JumpBurst" sur le
	       personnage ; c'est CosmeticsClient qui joue les particules chez
	       chaque joueur, au moment exact du décollage.

	Achat unique (PlayerData.Spend), puis équiper / retirer gratuitement.
	Le client n'envoie que l'Id : prix et possession sont relus ici.

	Cosmetics.Apply(player) reconstruit tout à la taille actuelle du
	personnage : à appeler après chaque réapparition, changement de
	taille ou d'équipement.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)

local Cosmetics = {}

-- Noms des objets créés sur le personnage (lus aussi par CosmeticsClient).
Cosmetics.TRAIL_NAME = "CosmeticTrail"
Cosmetics.HAT_NAME = "CosmeticHat"
Cosmetics.BURST_ATTRIBUTE = "JumpBurst"

local TRAIL_ATTACHMENTS = { "CosmeticTrailA0", "CosmeticTrailA1" }
-- Anciens noms (traînées créées par Shop.lua avant ce module).
local LEGACY_TRAIL = { "ShopTrail", "ShopTrailA0", "ShopTrailA1" }

-- Textures fournies avec Roblox (aucun asset à importer).
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

-- Les trois familles de cosmétiques.
--   Owned / Equipped : champs de la sauvegarde (voir PlayerData)
--   Removable        : false = il y en a toujours un d'équipé
local KINDS = {
	{
		Name = "Trail",
		List = Config.Trails,
		Owned = "OwnedTrails",
		Equipped = "EquippedTrail",
		Label = "Traînée",
		Feminine = true,
		Removable = true,
	},
	{
		Name = "Hat",
		List = Config.Hats,
		Owned = "OwnedHats",
		Equipped = "EquippedHat",
		Label = "Chapeau",
		Feminine = false,
		Removable = true,
	},
	{
		Name = "JumpBurst",
		List = Config.JumpBursts,
		Owned = "OwnedJumpBursts",
		Equipped = "EquippedJumpBurst",
		Label = "Effet",
		Feminine = false,
		Removable = false,
	},
}

---------------------------------------------------------------------
-- Recherche / possession
---------------------------------------------------------------------

-- Renvoie (famille, objet) pour un Id, ou nil si ce n'est pas un cosmétique.
function Cosmetics.Find(itemId: string)
	for _, kind in KINDS do
		for _, item in kind.List do
			if item.Id == itemId then
				return kind, item
			end
		end
	end
	return nil, nil
end

-- Vrai si le joueur possède l'objet (les objets gratuits sont à tout le monde).
local function isOwned(data, kind, item): boolean
	return (item.Cost or 0) <= 0 or data[kind.Owned][item.Id] == true
end

function Cosmetics.IsOwned(player: Player, itemId: string): boolean
	local data = PlayerData.Get(player)
	local kind, item = Cosmetics.Find(itemId)
	return data ~= nil and kind ~= nil and isOwned(data, kind, item)
end

---------------------------------------------------------------------
-- Traînée
---------------------------------------------------------------------

local function colorSequence(colors: { Color3 }): ColorSequence
	if #colors == 1 then
		return ColorSequence.new(colors[1])
	end
	local keypoints = {}
	for i, color in colors do
		table.insert(keypoints, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keypoints)
end

local function clearTrail(root: BasePart)
	for _, list in { { Cosmetics.TRAIL_NAME }, TRAIL_ATTACHMENTS, LEGACY_TRAIL } do
		for _, name in list do
			local old = root:FindFirstChild(name)
			if old then
				old:Destroy()
			end
		end
	end
end

local function buildTrail(character: Model, root: BasePart, item)
	local s = character:GetScale()
	local half = Config.TrailSettings.Width / 2

	-- Deux attachments l'un au-dessus de l'autre, dans le dos : l'écart
	-- entre eux donne la hauteur du ruban.
	local a0 = Instance.new("Attachment")
	a0.Name = TRAIL_ATTACHMENTS[1]
	a0.Position = Vector3.new(0, half, 0.4) * s
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = TRAIL_ATTACHMENTS[2]
	a1.Position = Vector3.new(0, -half, 0.4) * s
	a1.Parent = root

	local trail = Instance.new("Trail")
	trail.Name = Cosmetics.TRAIL_NAME
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = colorSequence(item.Colors)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.7, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	-- Le ruban s'affine vers la fin.
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Lifetime = item.Lifetime or 0.6
	trail.MinLength = 0.1
	trail.LightEmission = item.LightEmission or 0.6
	trail.LightInfluence = 0
	trail.FaceCamera = true
	if item.Texture == "Sparkle" then
		trail.Texture = SPARKLE_TEXTURE
		trail.TextureMode = Enum.TextureMode.Wrap
		trail.TextureLength = 2 * s
	end
	-- Allumée par défaut : CosmeticsClient l'éteint quand le joueur est
	-- au sol (si ce script ne tourne pas, elle reste simplement visible).
	trail.Enabled = true
	trail.Parent = root
end

---------------------------------------------------------------------
-- Chapeaux
---------------------------------------------------------------------

-- Petit outil de construction : toutes les tailles et positions sont
-- données pour un personnage de taille 1, par rapport au SOMMET de la
-- tête (y = 0), et multipliées par la taille réelle du personnage.
--   -Z = devant le visage, +Y = vers le haut.
local function newBuilder(character: Model, head: BasePart)
	local s = character:GetScale()
	local top = head.Size.Y / 2
	local base = head.CFrame * CFrame.new(0, top, 0)

	local model = Instance.new("Model")
	model.Name = Cosmetics.HAT_NAME

	local builder = {
		Scale = s,
		-- Hauteur du centre de la tête (négatif : sous le sommet).
		HeadCenterY = -top / s,
		Model = model,
	}

	-- props : Size, CFrame, Color, + facultatifs Shape, Material,
	-- Transparency, ClassName ("WedgePart").
	function builder.add(props): BasePart
		local part = Instance.new(props.ClassName or "Part")
		part.Name = props.Name or "HatPart"
		if props.Shape then
			(part :: Part).Shape = props.Shape
		end
		part.Size = props.Size * s
		part.Color = props.Color
		part.Material = props.Material or Enum.Material.SmoothPlastic
		part.Transparency = props.Transparency or 0
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = false
		part.Anchored = false

		local cf: CFrame = props.CFrame
		part.CFrame = base * (CFrame.new(cf.Position * s) * cf.Rotation)
		part.Parent = model

		-- Soudure créée APRÈS le placement : elle garde ce décalage.
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = part
		weld.Parent = part
		return part
	end

	-- Cylindre debout (l'axe d'un cylindre Roblox est X : on le tourne).
	function builder.cylinder(height: number, diameter: number, y: number, color: Color3, material: Enum.Material?)
		return builder.add({
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(height, diameter, diameter),
			CFrame = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
			Material = material,
		})
	end

	-- Triangle plein d'épaisseur donnée, fait de deux WedgeParts.
	function builder.triangle(a: Vector3, b: Vector3, c: Vector3, thickness: number, color: Color3, material: Enum.Material?)
		local ab, ac, bc = b - a, c - a, c - b
		local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
		-- On fait de bc le plus long côté (a = l'angle opposé).
		if abd > acd and abd > bcd then
			c, a = a, c
		elseif acd > bcd and acd > abd then
			a, b = b, a
		end
		ab, ac, bc = b - a, c - a, c - b

		local right = ac:Cross(ab).Unit
		local up = bc:Cross(right).Unit
		local back = bc.Unit
		local height = math.abs(ab:Dot(up))

		builder.add({
			ClassName = "WedgePart",
			Size = Vector3.new(thickness, height, math.abs(ab:Dot(back))),
			CFrame = CFrame.fromMatrix((a + b) / 2, right, up, back),
			Color = color,
			Material = material,
		})
		builder.add({
			ClassName = "WedgePart",
			Size = Vector3.new(thickness, height, math.abs(ac:Dot(back))),
			CFrame = CFrame.fromMatrix((a + c) / 2, -right, up, -back),
			Color = color,
			Material = material,
		})
	end

	function builder.light(part: BasePart, color: Color3, range: number, brightness: number?)
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = range * s
		light.Brightness = brightness or 1.2
		light.Shadows = false
		light.Parent = part
	end

	return builder
end

local HAT_SHAPES = {}

-- 👑 Couronne : bandeau doré, 6 pointes en losange, une gemme par pointe.
function HAT_SHAPES.Crown(b, item)
	local gold, gem = item.Colors[1], item.Colors[2]
	b.cylinder(0.32, 1.3, 0.1, gold, Enum.Material.Metal)
	for i = 1, 6 do
		local turn = CFrame.Angles(0, math.rad(i * 60), 0)
		b.add({
			Size = Vector3.new(0.3, 0.3, 0.1),
			CFrame = turn * CFrame.new(0, 0.3, -0.58) * CFrame.Angles(0, 0, math.rad(45)),
			Color = gold,
			Material = Enum.Material.Metal,
		})
		b.add({
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.15, 0.15, 0.15),
			CFrame = turn * CFrame.new(0, 0.56, -0.58),
			Color = gem,
			Material = Enum.Material.Neon,
		})
	end
end

-- 🎩 Haut de forme : bord large, tube, ruban.
function HAT_SHAPES.TopHat(b, item)
	local black, band = item.Colors[1], item.Colors[2]
	b.cylinder(0.1, 1.9, 0, black)
	b.cylinder(1.1, 1.2, 0.55, black)
	b.cylinder(0.2, 1.24, 0.17, band)
end

-- 😇 Auréole : anneau de 16 segments lumineux qui flotte.
function HAT_SHAPES.Halo(b, item)
	local radius, count = 0.7, 16
	local length = 2 * math.pi * radius / count * 1.15
	local first
	for i = 1, count do
		local part = b.add({
			Size = Vector3.new(length, 0.1, 0.12),
			CFrame = CFrame.Angles(0, math.rad(i * 360 / count), 0) * CFrame.new(0, 0.5, -radius),
			Color = item.Colors[1],
			Material = Enum.Material.Neon,
		})
		first = first or part
	end
	b.light(first, item.Colors[2], 10)
end

-- ⚔️ Casque de chevalier : heaume rond, fente pour les yeux, cimier rouge.
function HAT_SHAPES.Knight(b, item)
	local steel, plume = item.Colors[1], item.Colors[2]
	local c = b.HeadCenterY
	local dark = Color3.fromRGB(25, 25, 30)
	b.add({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.7, 1.7, 1.7),
		CFrame = CFrame.new(0, c, 0),
		Color = steel,
		Material = Enum.Material.Metal,
	})
	-- Fente horizontale et barre verticale de la visière
	b.add({ Size = Vector3.new(1.0, 0.16, 0.2), CFrame = CFrame.new(0, c + 0.12, -0.77), Color = dark })
	b.add({ Size = Vector3.new(0.14, 0.6, 0.2), CFrame = CFrame.new(0, c - 0.15, -0.76), Color = dark })
	-- Bord doré en bas du casque
	b.cylinder(0.12, 1.62, c - 0.35, Color3.fromRGB(230, 190, 70), Enum.Material.Metal)
	-- Cimier (crête rouge d'avant en arrière)
	b.add({ Size = Vector3.new(0.16, 0.42, 1.1), CFrame = CFrame.new(0, c + 0.96, 0.1), Color = plume })
	b.add({ Size = Vector3.new(0.16, 0.3, 0.4), CFrame = CFrame.new(0, c + 0.7, 0.72), Color = plume })
end

-- ⭐ Étoile : étoile à 5 branches, lumineuse, qui flotte face à l'avant.
function HAT_SHAPES.Star(b, item)
	local center = Vector3.new(0, 0.95, 0)
	local outer, inner, thickness = 0.55, 0.23, 0.14
	local color = item.Colors[1]

	local function point(radius: number, degrees: number): Vector3
		local angle = math.rad(degrees)
		return center + Vector3.new(math.sin(angle) * radius, math.cos(angle) * radius, 0)
	end

	-- Chaque branche : une pointe entre deux creux.
	for i = 0, 4 do
		local angle = i * 72
		b.triangle(point(inner, angle - 36), point(outer, angle), point(inner, angle + 36), thickness, color, Enum.Material.Neon)
	end
	-- Le centre : un disque (axe tourné vers l'avant).
	local core = b.add({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thickness, inner * 2, inner * 2),
		CFrame = CFrame.new(center) * CFrame.Angles(0, math.rad(90), 0),
		Color = color,
		Material = Enum.Material.Neon,
	})
	b.light(core, item.Colors[2], 9)
end

local function clearHat(character: Model)
	local old = character:FindFirstChild(Cosmetics.HAT_NAME)
	if old then
		old:Destroy()
	end
end

local function buildHat(character: Model, item)
	local head = character:FindFirstChild("Head") :: BasePart?
	local shape = HAT_SHAPES[item.Shape]
	if not head or not shape then
		return
	end
	local builder = newBuilder(character, head)
	shape(builder, item)
	builder.Model.Parent = character
end

---------------------------------------------------------------------
-- Application sur le personnage
---------------------------------------------------------------------

-- (Re)pose la traînée, le chapeau et l'effet de saut équipés.
function Cosmetics.Apply(player: Player)
	local data = PlayerData.Get(player)
	local character = player.Character
	if not data or not character or not character.Parent then
		return
	end

	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		clearTrail(root)
		local trail = Config.GetTrail(data.EquippedTrail)
		if trail and data.OwnedTrails[trail.Id] then
			buildTrail(character, root, trail)
		end
	end

	clearHat(character)
	local hat = Config.GetHat(data.EquippedHat)
	if hat and data.OwnedHats[hat.Id] then
		buildHat(character, hat)
	end

	-- Effet de saut : simple attribut, lu par CosmeticsClient.
	local kind, burst = Cosmetics.Find(data.EquippedJumpBurst)
	if not (burst and kind.Name == "JumpBurst" and isOwned(data, kind, burst)) then
		data.EquippedJumpBurst = Config.DefaultJumpBurst
	end
	character:SetAttribute(Cosmetics.BURST_ATTRIBUTE, data.EquippedJumpBurst)
end

---------------------------------------------------------------------
-- Boutique
---------------------------------------------------------------------

-- Bouton de la boutique sur un cosmétique : acheter, équiper ou retirer.
-- Renvoie (succès, message).
function Cosmetics.Use(player: Player, itemId: string): (boolean, string)
	local data = PlayerData.Get(player)
	if not data then
		return false, "Données non chargées"
	end
	local kind, item = Cosmetics.Find(itemId)
	if not kind then
		return false, "Objet inconnu"
	end
	local e = kind.Feminine and "e" or ""
	local title = item.Icon .. " " .. kind.Label .. " " .. item.Name

	if not isOwned(data, kind, item) then
		if not PlayerData.Spend(player, item.Cost) then
			return false, "Pas assez de pièces"
		end
		data[kind.Owned][item.Id] = true
		data[kind.Equipped] = item.Id
		Cosmetics.Apply(player)
		return true, string.format("%s acheté%s et équipé%s !", title, e, e)
	end

	if data[kind.Equipped] == item.Id then
		if not kind.Removable then
			return true, title .. " déjà équipé" .. e
		end
		data[kind.Equipped] = ""
		Cosmetics.Apply(player)
		return true, string.format("%s %s retiré%s", kind.Label, item.Name, e)
	end

	data[kind.Equipped] = item.Id
	Cosmetics.Apply(player)
	return true, string.format("%s équipé%s !", title, e)
end

return Cosmetics
