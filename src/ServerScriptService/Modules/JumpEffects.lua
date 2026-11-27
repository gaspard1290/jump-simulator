--[[
	JumpEffects.lua  (ModuleScript serveur)

	Particules attachées au HumanoidRootPart, qui s'allument quand le joueur
	monte haut. Créées par le SERVEUR pour que tous les joueurs les voient
	(un objet créé par un LocalScript n'est visible que par son créateur).

	  - Sous Config.JumpEffects.MinHeight : rien.
	  - Au-dessus : traînée d'étincelles dont la couleur et la quantité
	    changent par palier (Brise → Nuage → Or → Feu → Cosmos).
	  - Atterrissage d'un gros saut : explosion de particules au sol.

	La hauteur utilisée est celle mesurée par le serveur (même source que
	l'anti-triche), passée par GameServer à chaque Heartbeat.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local JumpEffects = {}

local Settings = Config.JumpEffects

-- Texture d'étincelle fournie par Roblox (aucun asset à importer).
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

type EffectState = {
	trail: ParticleEmitter,
	burst: ParticleEmitter,
	tier: any, -- palier actuellement affiché (nil = éteint)
	scale: number,
}

local states: { [Player]: EffectState } = {}

-- Taille des particules proportionnelle à la taille du personnage.
local function sizeSequence(scale: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6 * scale),
		NumberSequenceKeypoint.new(0.5, 0.9 * scale),
		NumberSequenceKeypoint.new(1, 0),
	})
end

-- Dégradé : couleur du palier → blanc.
local function colorSequence(color: Color3): ColorSequence
	return ColorSequence.new(color, Color3.new(1, 1, 1))
end

-- Crée les émetteurs sur le nouveau personnage.
function JumpEffects.Setup(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not root then
		return
	end

	-- Ancien perso : on oublie l'état (les émetteurs ont été détruits avec lui).
	states[player] = nil

	local attachment = Instance.new("Attachment")
	attachment.Name = "JumpEffectsAttachment"
	attachment.Parent = root

	-- Traînée continue pendant le vol
	local trail = Instance.new("ParticleEmitter")
	trail.Name = "JumpTrail"
	trail.Texture = SPARKLE_TEXTURE
	trail.Enabled = false
	trail.Rate = 0
	trail.Lifetime = NumberRange.new(0.6, 1.1)
	trail.Speed = NumberRange.new(2, 5)
	trail.SpreadAngle = Vector2.new(180, 180)
	trail.Rotation = NumberRange.new(0, 360)
	trail.RotSpeed = NumberRange.new(-90, 90)
	trail.LightEmission = 0.8
	trail.LightInfluence = 0
	trail.Transparency = NumberSequence.new(0, 1)
	-- Les particules restent dans le monde (traînée derrière le joueur)
	trail.LockedToPart = false
	trail.Parent = attachment

	-- Explosion ponctuelle à l'atterrissage (Rate 0 : on utilise :Emit())
	local burst = Instance.new("ParticleEmitter")
	burst.Name = "LandingBurst"
	burst.Texture = SPARKLE_TEXTURE
	burst.Enabled = true
	burst.Rate = 0
	burst.Lifetime = NumberRange.new(0.5, 0.9)
	burst.Speed = NumberRange.new(15, 30)
	burst.SpreadAngle = Vector2.new(180, 25) -- vers l'extérieur, à plat
	burst.Drag = 4
	burst.LightEmission = 1
	burst.LightInfluence = 0
	burst.Transparency = NumberSequence.new(0, 1)
	burst.Parent = attachment

	local scale = character:GetScale()
	trail.Size = sizeSequence(scale)
	burst.Size = sizeSequence(scale * 1.5)

	states[player] = { trail = trail, burst = burst, tier = nil, scale = scale }
end

--[[
	À appeler à chaque Heartbeat avec la hauteur actuelle au-dessus du
	point de décollage et la vitesse verticale.
]]
function JumpEffects.Update(player: Player, rise: number, verticalSpeed: number)
	local state = states[player]
	if not state or not state.trail.Parent then
		return
	end

	-- Au sol (quasi immobile verticalement) : on éteint même si "rise" est
	-- encore élevé (ex : joueur posé en haut du parcours en spirale).
	local inAir = math.abs(verticalSpeed) > 1
	local tier = inAir and Config.GetEffectTier(rise) or nil

	if tier == state.tier then
		return -- rien à changer : évite de réécrire les propriétés à chaque frame
	end
	state.tier = tier

	if tier then
		state.trail.Color = colorSequence(tier.Color)
		state.trail.Rate = tier.Rate
		state.trail.Enabled = true
	else
		state.trail.Enabled = false
	end
end

-- Explosion à l'atterrissage d'un saut validé.
function JumpEffects.OnLanding(player: Player, height: number)
	local state = states[player]
	if not state or not state.burst.Parent or height < Settings.LandingBurstHeight then
		return
	end
	local tier = Config.GetEffectTier(height)
	if tier then
		state.burst.Color = colorSequence(tier.Color)
	end
	-- Plus le saut est haut, plus l'explosion est grosse (20 à 80 particules).
	state.burst:Emit(math.clamp(math.floor(height / 4), 20, 80))
end

-- Le personnage a grandi : on agrandit les particules.
function JumpEffects.OnScaleChanged(player: Player, scale: number)
	local state = states[player]
	if not state or math.abs(state.scale - scale) < 0.001 then
		return
	end
	state.scale = scale
	state.trail.Size = sizeSequence(scale)
	state.burst.Size = sizeSequence(scale * 1.5)
end

function JumpEffects.Remove(player: Player)
	states[player] = nil
end

return JumpEffects
