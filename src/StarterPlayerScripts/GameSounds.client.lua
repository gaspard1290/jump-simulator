--[[
	GameSounds.client.lua  (LocalScript)

	Tous les effets sonores du jeu (réglages dans Config.SFX / Config.Music) :

	  - saut normal          : "whoosh" léger
	  - lancé par un pad     : gros "whoosh" grave
	  - pièces d'un saut     : petit "ding"
	  - pièce ramassée       : "ding" plus aigu
	  - level up             : fanfare de 4 notes (ou ton propre son)
	  - achat en boutique    : "ding" ; erreur : note grave
	  - coffre des parcours  : "ding" grave + notification
	  - musique de fond      : en boucle si Config.Music.Id est rempli
	                           (touche M pour couper / remettre)

	Les sons sont joués en local (dans SoundService) : chacun entend
	SES sons, pas ceux des autres joueurs.

	Il affiche aussi les petites notifications Roblox (coin de l'écran)
	pour une nouvelle aura débloquée et pour les coffres.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local SFX = Config.SFX

-- Vitesse verticale au décollage au-delà de laquelle on considère que
-- c'est un jump pad (le plus petit pad, Prairie, donne 85).
local PAD_LAUNCH_SPEED = 75

---------------------------------------------------------------------
-- Lecture d'un son
---------------------------------------------------------------------

local folder = Instance.new("Folder")
folder.Name = "GameSounds"
folder.Parent = SoundService

-- Un Sound par réglage, réutilisé ; PlayOnRemove sur un clone permet de
-- jouer plusieurs fois le même son en même temps (pièces rapprochées).
local templates: { [any]: Sound } = {}

local function getTemplate(setting): Sound?
	if not setting or setting.Id == nil or setting.Id == "" then
		return nil
	end
	local sound = templates[setting]
	if not sound then
		sound = Instance.new("Sound")
		sound.SoundId = setting.Id
		sound.Volume = setting.Volume or 0.5
		sound.PlaybackSpeed = setting.Speed or 1
		sound.Parent = folder
		templates[setting] = sound
	end
	return sound
end

-- speedOverride : pour varier la hauteur (fanfare, petites variations).
local function play(setting, speedOverride: number?)
	local template = getTemplate(setting)
	if not template then
		return
	end
	local sound = template:Clone()
	sound.PlaybackSpeed = speedOverride or setting.Speed or 1
	sound.Parent = folder
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	-- Sécurité si le son ne charge pas (Ended ne viendrait jamais).
	task.delay(6, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

local function playLevelUp()
	if SFX.LevelUp.Id ~= "" then
		play(SFX.LevelUp)
		return
	end
	-- Fanfare : la même note jouée de plus en plus aigu (do - mi - sol - do).
	for i, speed in SFX.FanfareSpeeds do
		task.delay((i - 1) * 0.13, function()
			play(SFX.FanfareNote, speed)
		end)
	end
	task.delay(#SFX.FanfareSpeeds * 0.13 + 0.05, function()
		play(SFX.FanfareNote, SFX.FanfareSpeeds[#SFX.FanfareSpeeds])
	end)
end

local function notify(title: string, text: string)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = title, Text = text, Duration = 4 })
	end)
end

---------------------------------------------------------------------
-- Sauts
---------------------------------------------------------------------

local lastJumpTime = 0

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.StateChanged:Connect(function(_old, new)
		if new == Enum.HumanoidStateType.Jumping then
			lastJumpTime = os.clock()
			-- petite variation pour que ça ne sonne pas "robot"
			play(SFX.Jump, (SFX.Jump.Speed or 1) * (0.94 + math.random() * 0.12))
		end
	end)
end

-- Jump pad : le perso décolle sans passer par l'état "Jumping".
-- JumpTracker publie l'attribut "Airborne" au décollage.
player:GetAttributeChangedSignal("Airborne"):Connect(function()
	if not player:GetAttribute("Airborne") then
		return
	end
	task.wait(0.05) -- laisse le pad appliquer sa vitesse
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and os.clock() - lastJumpTime > 0.3 and root.AssemblyLinearVelocity.Y > PAD_LAUNCH_SPEED then
		play(SFX.PadLaunch)
	end
end)

player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	task.spawn(watchCharacter, player.Character)
end

---------------------------------------------------------------------
-- Évènements du serveur
---------------------------------------------------------------------

Remotes:WaitForChild("JumpRewarded").OnClientEvent:Connect(function()
	play(SFX.Coin)
end)

Remotes:WaitForChild("CoinCollected").OnClientEvent:Connect(function()
	play(SFX.Pickup, (SFX.Pickup.Speed or 1) * (0.95 + math.random() * 0.1))
end)

Remotes:WaitForChild("LevelUp").OnClientEvent:Connect(playLevelUp)

Remotes:WaitForChild("ShopResult").OnClientEvent:Connect(function(success: boolean)
	play(success and SFX.Purchase or SFX.Error)
end)

Remotes:WaitForChild("AuraUnlocked").OnClientEvent:Connect(function(auraId: string)
	local aura = Config.GetAura(auraId)
	if aura then
		notify(aura.Icon .. " Nouvelle aura !", "Aura " .. aura.Name .. " débloquée (Boutique > Auras)")
	end
end)

Remotes:WaitForChild("SizeCourseReward").OnClientEvent:Connect(function(courseName: string, amount: number, waitLeft: number?)
	if amount and amount > 0 then
		play(SFX.Chest)
		task.delay(0.15, function()
			play(SFX.Chest, 1.35)
		end)
		notify("🎁 " .. courseName, "+" .. Config.FormatNumber(amount) .. " pièces !")
	elseif waitLeft then
		notify("🎁 " .. courseName, "Coffre déjà ouvert. Reviens dans " .. Config.FormatDuration(waitLeft))
	end
end)

---------------------------------------------------------------------
-- Musique de fond
---------------------------------------------------------------------

local music: Sound? = nil
if Config.Music.Id ~= "" then
	music = Instance.new("Sound")
	music.Name = "Music"
	music.SoundId = Config.Music.Id
	music.Volume = Config.Music.Volume
	music.Looped = true
	music.Parent = SoundService
	music:Play()
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.KeyCode ~= Enum.KeyCode.M or not music then
		return
	end
	if music.IsPlaying then
		music:Pause()
		notify("🔇 Musique", "Coupée (M pour la remettre)")
	else
		music:Resume()
		notify("🔊 Musique", "Remise")
	end
end)
