--[[
	Auras.lua  (ModuleScript serveur)

	Aura lumineuse autour du personnage (Config.Auras).
	Elle est créée par le SERVEUR, donc tous les joueurs la voient.

	  - Auras de niveau : débloquées gratuitement au niveau requis
	    (on regarde le plus haut niveau jamais atteint, data.MaxLevel,
	    donc une renaissance ne les fait pas perdre).
	  - Auras de boutique : achetées une fois (Shop.lua), puis équiper /
	    retirer gratuitement.

	Construction : une part invisible et sans masse, soudée au
	HumanoidRootPart et de la taille du corps, sert de "volume"
	d'émission aux particules (forme boîte, émission en surface).
	L'aura est reconstruite après chaque changement de taille, pour que
	les particules suivent la taille du personnage.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)

local Auras = {}

-- Textures fournies avec Roblox (aucun asset à importer).
local TEXTURES = {
	Fire = "rbxasset://textures/particles/fire_main.dds",
	Sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
}

local AURA_PART = "AuraPart"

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

-- Vrai si le joueur peut porter cette aura.
function Auras.IsUnlocked(data, aura): boolean
	if aura.Cost then
		return data.OwnedAuras[aura.Id] == true
	end
	return (data.MaxLevel or 1) >= (aura.RequiredLevel or 1)
end

-- Équipe automatiquement la meilleure aura de niveau quand une nouvelle
-- se débloque. Ne remplace jamais une aura achetée, et ne rééquipe pas
-- une aura que le joueur a retirée lui-même (AuraAutoLevel).
-- Renvoie l'aura nouvellement débloquée (ou nil).
local function autoEquip(data)
	local best = nil
	for _, aura in Config.Auras do
		if not aura.Cost and Auras.IsUnlocked(data, aura) then
			if not best or aura.RequiredLevel > best.RequiredLevel then
				best = aura
			end
		end
	end
	if not best or data.AuraAutoLevel >= best.RequiredLevel then
		return nil
	end
	data.AuraAutoLevel = best.RequiredLevel
	local current = Config.GetAura(data.EquippedAura)
	if current == nil or not current.Cost then
		data.EquippedAura = best.Id
	end
	return best
end

-- Supprime l'aura actuelle du personnage.
local function clear(character: Model)
	local old = character:FindFirstChild(AURA_PART)
	if old then
		old:Destroy()
	end
end

-- Construit l'aura sur le personnage, à sa taille actuelle.
local function build(character: Model, aura)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local s = character:GetScale()

	-- Volume d'émission : boîte invisible qui entoure le corps.
	local holder = Instance.new("Part")
	holder.Name = AURA_PART
	holder.Size = Vector3.new(3.4, 5, 3) * s
	holder.CFrame = root.CFrame * CFrame.new(0, -0.4 * s, 0)
	holder.Transparency = 1
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Massless = true
	holder.CastShadow = false
	holder.Anchored = false
	holder.Parent = character

	-- Soudure créée APRÈS le placement : elle garde ce décalage.
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = holder
	weld.Parent = holder

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Aura"
	emitter.Texture = TEXTURES[aura.Texture] or TEXTURES.Sparkle
	emitter.Color = colorSequence(aura.Colors)
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Speed = NumberRange.new(0.2 * s, 0.8 * s)
	emitter.Lifetime = NumberRange.new(0.8, 1.4)
	emitter.Rate = aura.Rate or 25
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, (aura.Size or 0.8) * s),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.3, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Acceleration = Vector3.new(0, (aura.Rise or 2) * s, 0)
	emitter.RotSpeed = NumberRange.new(-(aura.Spin or 30), aura.Spin or 30)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.LightEmission = aura.Texture == "Smoke" and 0 or 0.8
	emitter.LockedToPart = false
	emitter.Parent = holder

	-- Deuxième couche de fumée sombre (aura Tempête)
	if aura.Smoke then
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "AuraSmoke"
		smoke.Texture = TEXTURES.Smoke
		smoke.Color = ColorSequence.new(aura.Smoke)
		smoke.Shape = Enum.ParticleEmitterShape.Box
		smoke.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		smoke.EmissionDirection = Enum.NormalId.Top
		smoke.Speed = NumberRange.new(0.5 * s, 1 * s)
		smoke.Lifetime = NumberRange.new(1, 1.6)
		smoke.Rate = 10
		smoke.Size = NumberSequence.new(1.2 * s, 2 * s)
		smoke.Transparency = NumberSequence.new(0.7, 1)
		smoke.Acceleration = Vector3.new(0, 2 * s, 0)
		smoke.Parent = holder
	end

	-- Halo de lumière autour du joueur
	if (aura.Light or 0) > 0 then
		local light = Instance.new("PointLight")
		light.Color = aura.Colors[math.min(2, #aura.Colors)]
		light.Range = aura.Light * s
		light.Brightness = 1.5
		light.Shadows = false
		light.Parent = holder
	end
end

-- (Re)pose l'aura équipée sur le personnage actuel.
-- À appeler après chaque changement de taille / d'équipement / de niveau.
-- Renvoie l'aura qui vient de se débloquer (pour prévenir le joueur), ou nil.
function Auras.Apply(player: Player)
	local data = PlayerData.Get(player)
	if not data then
		return nil
	end
	local unlocked = autoEquip(data)

	local character = player.Character
	if not character or not character.Parent then
		return unlocked
	end
	clear(character)

	local aura = Config.GetAura(data.EquippedAura)
	if aura and Auras.IsUnlocked(data, aura) then
		build(character, aura)
	end
	return unlocked
end

-- Bouton de la boutique sur une aura : acheter, équiper ou retirer.
-- Renvoie (succès, message).
function Auras.Use(player: Player, aura): (boolean, string)
	local data = PlayerData.Get(player)
	if not data then
		return false, "Données non chargées"
	end

	if not Auras.IsUnlocked(data, aura) then
		if not aura.Cost then
			return false, "Atteins le niveau " .. aura.RequiredLevel .. " pour débloquer " .. aura.Name
		end
		if not PlayerData.Spend(player, aura.Cost) then
			return false, "Pas assez de pièces"
		end
		data.OwnedAuras[aura.Id] = true
		data.EquippedAura = aura.Id
		Auras.Apply(player)
		return true, aura.Icon .. " Aura " .. aura.Name .. " achetée et équipée !"
	end

	if data.EquippedAura == aura.Id then
		data.EquippedAura = ""
		Auras.Apply(player)
		return true, "Aura " .. aura.Name .. " retirée"
	end
	data.EquippedAura = aura.Id
	Auras.Apply(player)
	return true, aura.Icon .. " Aura " .. aura.Name .. " équipée !"
end

return Auras
