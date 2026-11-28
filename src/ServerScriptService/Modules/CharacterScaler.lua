--[[
	CharacterScaler.lua  (ModuleScript serveur)

	Fait grandir le personnage selon son niveau, et règle sa
	puissance de saut / vitesse de marche.

	On utilise Model:ScaleTo(), qui redimensionne tout le modèle
	(R6 comme R15, accessoires compris) de façon propre. La
	modification faite par le serveur est répliquée à tous les joueurs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CharacterScaler = {}

-- Boost de saut du level up (v3) : actif tant que l'attribut
-- "JumpBoostUntil" (heure serveur, workspace:GetServerTimeNow()) n'est
-- pas dépassé. Posé par Modules/LevelUpFx.lua.
function CharacterScaler.GetJumpBoost(player: Player): number
	local untilTime = player:GetAttribute("JumpBoostUntil")
	if typeof(untilTime) == "number" and untilTime > workspace:GetServerTimeNow() then
		return player:GetAttribute("JumpBoostMultiplier") or Config.LevelUpFx.BoostMultiplier
	end
	return 1
end

-- Applique taille + stats de mouvement au personnage actuel du joueur.
-- upgrades = { Spring = n, Speed = n, Magnet = n, DoubleJump = n, Vortex = n }
function CharacterScaler.Apply(player: Player, level: number, upgrades: { [string]: number })
	-- Attributs lus par le client : multiplicateur des jump pads (Ressorts)
	-- et rayon de l'aimant (affichage). Réglés même sans personnage.
	local boost = CharacterScaler.GetJumpBoost(player)
	player:SetAttribute("PadBoostMultiplier", Config.GetUpgradeValue("Spring", upgrades.Spring) * boost)
	player:SetAttribute("MagnetRadius", Config.GetUpgradeValue("Magnet", upgrades.Magnet))
	-- Double saut : lu par DoubleJump.client.lua (le saut se fait côté client,
	-- le serveur ne crédite de toute façon que la hauteur qu'il observe).
	player:SetAttribute("DoubleJump", (upgrades.DoubleJump or 0) > 0)

	local character = player.Character
	if not character or not character.Parent then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	-- 1) Taille
	local targetScale = Config.GetScaleForLevel(level)
	if math.abs(character:GetScale() - targetScale) > 0.001 then
		-- ScaleTo peut échouer si le modèle n'est pas encore prêt : on protège.
		local ok, err = pcall(function()
			character:ScaleTo(targetScale)
		end)
		if not ok then
			warn("[CharacterScaler] ScaleTo a échoué pour", player.Name, err)
		end
	end

	-- 2) Mouvement (réglé APRÈS ScaleTo pour que nos valeurs gagnent)
	humanoid.UseJumpPower = true
	humanoid.JumpPower = Config.GetJumpPower(level, upgrades.Spring) * boost
	humanoid.WalkSpeed = Config.GetWalkSpeed(level, upgrades.Speed)

	-- Attribut lisible par le client (affichage "Taille x1.50")
	character:SetAttribute("Scale", targetScale)
end

return CharacterScaler
