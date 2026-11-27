--[[
	DoubleJump.client.lua  (LocalScript)

	Double Saut (amélioration "Pouvoirs" de la boutique, niveau 15+) :
	une fois en l'air, appuyer de nouveau sur Saut relance le personnage
	vers le haut. Un seul saut en l'air, rechargé à l'atterrissage.

	Ça marche aussi après un jump pad : au sommet d'un gros saut, le
	double saut ajoute encore quelques studs (et des pièces).

	Pourquoi côté client ? Comme les jump pads : c'est le joueur qui
	calcule la physique de son personnage, une vitesse posée ici est
	instantanée. Le serveur ne fait pas confiance au client pour autant :
	il ne crédite que la hauteur qu'il a lui-même observée (GameServer),
	et l'attribut "DoubleJump" n'est mis à true que par le serveur
	(CharacterScaler) quand l'amélioration est achetée.

	Réglages : Config.DoubleJump (PowerFactor, MinDelay).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local player = Players.LocalPlayer
local SETTINGS = Config.DoubleJump

local AIR_STATES = {
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.Freefall] = true,
}

local humanoid: Humanoid? = nil
local root: BasePart? = nil
local used = false -- double saut déjà utilisé depuis le dernier atterrissage
local airborneSince = 0

-- Petit nuage de particules sous les pieds au moment du double saut.
local function puff(at: BasePart)
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, -at.Size.Y * 1.5, 0) -- sous les pieds
	attachment.Parent = at
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(235, 245, 255))
	emitter.Size = NumberSequence.new(1.5, 3)
	emitter.Transparency = NumberSequence.new(0.3, 1)
	emitter.Lifetime = NumberRange.new(0.4, 0.6)
	emitter.Speed = NumberRange.new(6, 10)
	emitter.SpreadAngle = Vector2.new(180, 20)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(16)
	task.delay(1, function()
		attachment:Destroy()
	end)
end

local function onCharacter(character: Model)
	humanoid = character:WaitForChild("Humanoid") :: Humanoid
	root = character:WaitForChild("HumanoidRootPart") :: BasePart
	used = false
	local h = humanoid :: Humanoid
	h.StateChanged:Connect(function(_old, new)
		if AIR_STATES[new] then
			if airborneSince == 0 then
				airborneSince = os.clock()
			end
		elseif new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
			used = false
			airborneSince = 0
		end
	end)
end

UserInputService.JumpRequest:Connect(function()
	if not player:GetAttribute("DoubleJump") or used then
		return
	end
	local h, r = humanoid, root
	if not h or not r or h.Health <= 0 or not h.Parent then
		return
	end
	-- Il faut être en l'air depuis un petit moment (sinon c'est le saut normal)
	if not AIR_STATES[h:GetState()] or airborneSince == 0 or os.clock() - airborneSince < SETTINGS.MinDelay then
		return
	end
	local v = r.AssemblyLinearVelocity
	local power = h.JumpPower * SETTINGS.PowerFactor
	-- Pendant la montée d'un jump pad, on monte déjà plus vite : on garde
	-- le double saut pour plus tard (au sommet).
	if v.Y >= power then
		return
	end
	used = true
	r.AssemblyLinearVelocity = Vector3.new(v.X, power, v.Z)
	h:ChangeState(Enum.HumanoidStateType.Jumping)
	puff(r)
	-- Compteur lu par GameSounds.client.lua pour jouer le son
	player:SetAttribute("DoubleJumps", (player:GetAttribute("DoubleJumps") or 0) + 1)
end)

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end
