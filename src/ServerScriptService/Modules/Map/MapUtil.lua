--[[
	MapUtil.lua  (ModuleScript serveur)

	Petits outils de construction partagés par MapBuilder et par les
	modules de décor (Decorations, SecretZone, Ambience).
]]

local CollectionService = game:GetService("CollectionService")

local MapUtil = {}

-- Crée une instance, applique les propriétés, puis la range dans parent.
function MapUtil.create(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for key, value in props do
		(inst :: any)[key] = value
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

-- Crée une Part ancrée avec des valeurs par défaut propres.
function MapUtil.part(props: { [string]: any }, parent: Instance): BasePart
	local p = MapUtil.create("Part", {
		Anchored = true,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
		Material = Enum.Material.SmoothPlastic,
	})
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

-- Cylindre vertical (dans Roblox l'axe d'un cylindre est X : on le pivote).
function MapUtil.vCylinder(position: Vector3, height: number, diameter: number, props, parent): BasePart
	local p = MapUtil.part(props, parent)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, diameter, diameter)
	p.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	return p
end

function MapUtil.ball(position: Vector3, diameter: number, props, parent): BasePart
	local p = MapUtil.part(props, parent)
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * diameter
	p.Position = position
	return p
end

-- Texte affiché sur une face d'une part.
function MapUtil.surfaceText(target: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local gui = MapUtil.create("SurfaceGui", {
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 40,
		LightInfluence = 0,
	}, target)
	MapUtil.create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = color,
		TextScaled = true,
		Font = Enum.Font.FredokaOne,
		TextStrokeTransparency = 0,
	}, gui)
end

-- Panneau flottant toujours tourné vers la caméra.
function MapUtil.billboard(adornee: BasePart, text: string, color: Color3, size: UDim2, offsetY: number): BillboardGui
	local gui = MapUtil.create("BillboardGui", {
		Size = size,
		StudsOffset = Vector3.new(0, offsetY, 0),
		AlwaysOnTop = false,
		LightInfluence = 0,
		MaxDistance = 400,
	}, adornee)
	MapUtil.create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = color,
		TextScaled = true,
		Font = Enum.Font.FredokaOne,
		TextStrokeTransparency = 0.2,
	}, gui)
	return gui
end

-- Crée un jump pad : le client le détecte via le tag "JumpPad" et
-- propulse le joueur vers le haut avec la force "Boost".
-- zone = { PadBoost, RequiredLevel, Color }
function MapUtil.makeJumpPad(position: Vector3, zone, parent: Instance): BasePart
	local pad = MapUtil.vCylinder(position, 1, 10, {
		Name = "JumpPad",
		Material = Enum.Material.Neon,
		Color = zone.Color,
	}, parent)
	-- Anneau décoratif
	MapUtil.vCylinder(position - Vector3.new(0, 0.3, 0), 0.8, 12, {
		Name = "PadRing",
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(50, 50, 55),
	}, parent)

	pad:SetAttribute("Boost", zone.PadBoost)
	pad:SetAttribute("RequiredLevel", zone.RequiredLevel)
	pad:SetAttribute("ZoneColor", zone.Color)
	CollectionService:AddTag(pad, "JumpPad")

	MapUtil.create("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(zone.Color),
		Size = NumberSequence.new(0.5, 0),
		Lifetime = NumberRange.new(0.8, 1.2),
		Rate = 25,
		Speed = NumberRange.new(10, 14),
		EmissionDirection = Enum.NormalId.Right, -- "haut" du cylindre pivoté
		LightEmission = 1,
	}, pad)

	-- Étiquette "verrouillé", activée par le client si le niveau est trop bas.
	local lock = MapUtil.billboard(pad, "🔒 Niveau " .. zone.RequiredLevel, Color3.fromRGB(255, 90, 90), UDim2.fromScale(10, 2.5), 4)
	lock.Name = "LockLabel"
	lock.Enabled = false
	return pad
end

-- Mât gradué pour voir la hauteur atteinte.
function MapUtil.makeHeightPole(center: Vector3, maxHeight: number, step: number, color: Color3, parent: Instance): BasePart
	local pole = MapUtil.vCylinder(center + Vector3.new(0, maxHeight / 2, 0), maxHeight, 2, {
		Name = "HeightPole",
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(230, 230, 235),
	}, parent)
	for h = step, maxHeight, step do
		local marker = MapUtil.vCylinder(center + Vector3.new(0, h, 0), 0.6, 4, {
			Name = "Marker",
			Material = Enum.Material.Neon,
			Color = color,
			CanCollide = false,
		}, parent)
		MapUtil.billboard(marker, h .. " studs", Color3.new(1, 1, 1), UDim2.fromScale(8, 2), 0).Name = "HeightLabel"
	end
	return pole
end

-- Lumière qui ne s'allume que la nuit (gérée par Environment.client.lua).
-- La part passe en Neon avec onColor la nuit, et reprend offColor le jour.
function MapUtil.tagNightLight(bulb: BasePart, onColor: Color3?, offColor: Color3?)
	bulb:SetAttribute("OnColor", onColor or bulb.Color)
	bulb:SetAttribute("OffColor", offColor or Color3.fromRGB(200, 195, 180))
	CollectionService:AddTag(bulb, "NightLight")
end

-- Source sonore invisible placée dans le monde. Le son est positionnel :
-- on l'entend fort près de la source, puis il s'estompe jusqu'à maxDistance.
-- timeOfDay = "Day", "Night" ou nil (toujours) : le client ajuste le volume.
function MapUtil.soundEmitter(
	name: string,
	position: Vector3,
	soundId: string,
	volume: number,
	minDistance: number,
	maxDistance: number,
	timeOfDay: string?,
	parent: Instance
): Sound
	local emitter = MapUtil.part({
		Name = name .. "Emitter",
		Size = Vector3.one,
		Position = position,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, parent)
	local sound = MapUtil.create("Sound", {
		Name = name,
		SoundId = soundId,
		Volume = volume,
		Looped = true,
		RollOffMode = Enum.RollOffMode.InverseTapered,
		RollOffMinDistance = minDistance,
		RollOffMaxDistance = maxDistance,
	}, emitter)
	sound:SetAttribute("BaseVolume", volume)
	if timeOfDay then
		sound:SetAttribute("TimeOfDay", timeOfDay)
	end
	CollectionService:AddTag(sound, "AmbientSound")
	if soundId ~= "" then
		sound:Play()
	end
	return sound
end

-- Rotation qui fait "flotter" un fanion autour d'une charnière
-- (animée par Decorations.client.lua avec TweenService).
--   hinge : CFrame de la charnière (point d'accroche)
--   axis  : axe de rotation, dans le repère de la charnière
function MapUtil.tagFanion(flag: BasePart, hinge: CFrame, axis: Vector3, angleDeg: number, period: number)
	flag:SetAttribute("HingeCFrame", hinge)
	flag:SetAttribute("SwingAxis", axis)
	flag:SetAttribute("SwingAngle", angleDeg)
	flag:SetAttribute("SwingPeriod", period)
	CollectionService:AddTag(flag, "Fanion")
end

return MapUtil
