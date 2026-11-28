--[[
	LevelUpFx.lua  (ModuleScript serveur) — v3

	Rend chaque montée de niveau (et chaque renaissance) plus fun :

	  - boost de saut temporaire : JumpPower et jump pads
	    x Config.LevelUpFx.BoostMultiplier pendant BoostDuration secondes.
	    Le boost passe par les attributs du joueur "JumpBoostUntil"
	    (heure serveur) et "JumpBoostMultiplier", lus par CharacterScaler
	    (serveur) et par LevelUpFx.client.lua (compte à rebours à l'écran).
	  - prévient TOUS les clients (RemoteEvent "LevelUpFx", créé ici au
	    lancement) : chaque client joue la colonne de lumière + particules
	    autour du joueur, et écrit le message dans le chat.

	Le flash d'écran et la fanfare ne sont joués que chez le joueur concerné.

	Utilisation (GameServer) :
	  LevelUpFx.Init({ refreshMovement = function(player) ... end })
	  LevelUpFx.OnLevelUp(player, oldLevel, newLevel)
	  LevelUpFx.OnRebirth(player, rebirths)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local LevelUpFx = {}

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local remote = Remotes:FindFirstChild("LevelUpFx") :: RemoteEvent?
if not remote then
	local created = Instance.new("RemoteEvent")
	created.Name = "LevelUpFx"
	created.Parent = Remotes
	remote = created
end
local FxRemote = remote :: RemoteEvent

-- Jeton par joueur : si un nouveau level up relance le boost, la fin
-- programmée par l'ancien est ignorée.
local boostToken: { [Player]: number } = {}

local hooks = {
	refreshMovement = function(_player: Player) end,
}

function LevelUpFx.Init(callbacks)
	for key, fn in callbacks do
		hooks[key] = fn
	end
end

-- Lance (ou relance) le boost de saut.
function LevelUpFx.StartBoost(player: Player)
	local settings = Config.LevelUpFx
	local duration = settings.BoostDuration
	player:SetAttribute("JumpBoostMultiplier", settings.BoostMultiplier)
	player:SetAttribute("JumpBoostUntil", workspace:GetServerTimeNow() + duration)

	local token = (boostToken[player] or 0) + 1
	boostToken[player] = token
	hooks.refreshMovement(player)

	task.delay(duration + 0.05, function()
		if boostToken[player] ~= token or not player.Parent then
			return
		end
		boostToken[player] = nil
		player:SetAttribute("JumpBoostUntil", nil)
		hooks.refreshMovement(player)
	end)
end

-- À appeler après chaque montée de niveau (newLevel > oldLevel).
function LevelUpFx.OnLevelUp(player: Player, oldLevel: number, newLevel: number)
	LevelUpFx.StartBoost(player)
	local settings = Config.LevelUpFx
	local announce = settings.ChatMessages and newLevel >= settings.ChatEveryLevelFrom
	-- "LevelUp", joueur, nouveau niveau, nombre de niveaux gagnés d'un coup, écrire dans le chat ?
	FxRemote:FireAllClients("LevelUp", player, newLevel, newLevel - oldLevel, announce)
end

-- À appeler après une renaissance réussie.
function LevelUpFx.OnRebirth(player: Player, rebirths: number)
	FxRemote:FireAllClients("Rebirth", player, rebirths, 0, Config.LevelUpFx.ChatMessages)
end

function LevelUpFx.Remove(player: Player)
	boostToken[player] = nil
end

return LevelUpFx
