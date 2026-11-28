--[[
	RebirthAura.lua  (ModuleScript serveur) — v3

	Aura de renaissance : dès la 1re renaissance, des étincelles montent
	autour du personnage dans la couleur du rang (Config.RebirthTiers),
	avec une lueur au sol. Plus le rang est haut, plus il y a de particules.
	Le rang final (Divin) passe par toutes les couleurs.

	Elle s'ajoute à l'aura normale (Modules/Auras.lua) sans la remplacer :
	l'aura choisie par le joueur garde sa forme, la renaissance ajoute
	sa couleur par-dessus. Créée par le serveur : tout le monde la voit.

	RebirthAura.Apply(player, rebirths) est appelé par GameServer à chaque
	changement de taille et après chaque renaissance.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local RebirthAura = {}

local NAME = "RebirthAura"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

-- Personnages dont l'aura est arc-en-ciel : [Model] = { emitters }
local rainbow: { [Model]: { ParticleEmitter | PointLight } } = {}

local function clear(character: Model)
	rainbow[character] = nil
	for _, child in character:GetChildren() do
		if child.Name == NAME then
			child:Destroy()
		end
	end
end

-- Part invisible soudée au HumanoidRootPart : sert de volume d'émission.
local function emitterPart(character: Model, root: BasePart, size: Vector3, offset: Vector3): Part
	local part = Instance.new("Part")
	part.Name = NAME
	part.Size = size
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.CFrame = root.CFrame * CFrame.new(offset)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
	part.Parent = character
	return part
end

function RebirthAura.Apply(player: Player, rebirths: number)
	-- Lu par les clients (couleur des effets de level up de ce joueur).
	player:SetAttribute("Rebirths", rebirths or 0)
	local character = player.Character
	if not character then
		return
	end
	clear(character)

	local count = math.clamp(math.floor(rebirths or 0), 0, Config.Rebirth.MaxRebirths)
	if count <= 0 then
		return
	end
	local rootInst = character:FindFirstChild("HumanoidRootPart")
	if not rootInst or not rootInst:IsA("BasePart") then
		return
	end
	local root = rootInst :: BasePart

	local tier = Config.GetRebirthTier(count)
	local scale = character:GetScale()
	local power = count / Config.Rebirth.MaxRebirths -- 0.05 .. 1

	-- Étincelles qui montent du corps
	local body = emitterPart(character, root, Vector3.new(2.6, 4.6, 2.6) * scale, Vector3.new(0, -0.6 * scale, 0))

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = SPARKLE
	sparks.Color = ColorSequence.new(tier.Color, tier.Color2)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Rate = 6 + 24 * power
	sparks.Lifetime = NumberRange.new(0.8, 1.4)
	sparks.Speed = NumberRange.new(2 * scale, 4 * scale)
	sparks.SpreadAngle = Vector2.new(25, 25)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Shape = Enum.ParticleEmitterShape.Cylinder
	sparks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	sparks.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35 * scale),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Parent = body

	-- Halo au sol (anneau de particules plates à hauteur des pieds)
	local feet = emitterPart(character, root, Vector3.new(4.5, 0.2, 4.5) * scale, Vector3.new(0, -2.9 * scale, 0))

	local ring = Instance.new("ParticleEmitter")
	ring.Name = "Ring"
	ring.Texture = SPARKLE
	ring.Color = ColorSequence.new(tier.Color)
	ring.LightEmission = 1
	ring.LightInfluence = 0
	ring.Rate = 4 + 10 * power
	ring.Lifetime = NumberRange.new(0.6, 0.9)
	ring.Speed = NumberRange.new(0)
	ring.Shape = Enum.ParticleEmitterShape.Disc
	ring.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	ring.ShapePartial = 0.9 -- on émet sur le bord : un anneau
	ring.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6 * scale),
		NumberSequenceKeypoint.new(1, 0.1 * scale),
	})
	ring.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	ring.Parent = feet

	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Color = tier.Color
	light.Brightness = 1 + 2 * power
	light.Range = (8 + 8 * power) * scale
	light.Shadows = false
	light.Parent = body

	if tier.Rainbow then
		rainbow[character] = { sparks, ring, light }
	end

	character.Destroying:Once(function()
		rainbow[character] = nil
	end)
end

-- Rang Divin : la couleur tourne en continu (une mise à jour toutes les 0,2 s).
task.spawn(function()
	while true do
		task.wait(0.2)
		if next(rainbow) ~= nil then
			local hue = (os.clock() * 0.15) % 1
			local c1 = Color3.fromHSV(hue, 0.7, 1)
			local c2 = Color3.fromHSV((hue + 0.3) % 1, 0.5, 1)
			for character, parts in rainbow do
				if not character.Parent then
					rainbow[character] = nil
					continue
				end
				for _, inst in parts do
					if inst:IsA("ParticleEmitter") then
						inst.Color = ColorSequence.new(c1, c2)
					else
						inst.Color = c1
					end
				end
			end
		end
	end
end)

return RebirthAura
