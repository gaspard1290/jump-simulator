--[[
	GameServer.server.lua  (Script serveur principal)

	Rôle :
	  - charger / sauvegarder les joueurs (PlayerData)
	  - recevoir les sauts envoyés par le client, les VÉRIFIER, puis
	    donner les pièces et l'XP
	  - gérer les montées de niveau et faire grandir le personnage
	  - séries de sauts (Streaks), défis quotidiens, classement mondial,
	    effets visuels de saut (voir les modules du même nom)
	  - gérer la boutique (Ressorts, Vitesse, Aimant, Double Saut, Vortex)
	  - pièces à ramasser (+ Vortex), récompense journalière, rebirth
	  - portails vers les îles célestes (SkyPortals)

	Anti-triche : le client dit "j'ai sauté de X studs", mais le serveur
	garde l'historique de la hauteur réelle du personnage sur les
	dernières secondes. Il ne crédite jamais plus que ce qu'il a lui-même
	observé, donc un exploit qui envoie "1 000 000 studs" ne gagne rien.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.Modules.PlayerData)
local CharacterScaler = require(script.Parent.Modules.CharacterScaler)
local Shop = require(script.Parent.Modules.Shop)
local Streaks = require(script.Parent.Modules.Streaks)
local DailyChallenges = require(script.Parent.Modules.DailyChallenges)
local Leaderboard = require(script.Parent.Modules.Leaderboard)
local JumpEffects = require(script.Parent.Modules.JumpEffects)
local CoinSpawner = require(script.Parent.Modules.CoinSpawner)
local Auras = require(script.Parent.Modules.Auras)
local SkyPortals = require(script.Parent.Modules.SkyPortals)
local LevelUpFx = require(script.Parent.Modules.LevelUpFx)
local RebirthAura = require(script.Parent.Modules.RebirthAura)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local JumpCompleted: RemoteEvent = Remotes:WaitForChild("JumpCompleted")
local JumpRewarded: RemoteEvent = Remotes:WaitForChild("JumpRewarded")
local StatsUpdated: RemoteEvent = Remotes:WaitForChild("StatsUpdated")
local LevelUp: RemoteEvent = Remotes:WaitForChild("LevelUp")
local BuyUpgrade: RemoteFunction = Remotes:WaitForChild("BuyUpgrade")
local ShopPurchase: RemoteEvent = Remotes:WaitForChild("ShopPurchase")
local ShopResult: RemoteEvent = Remotes:WaitForChild("ShopResult")
local ChallengesUpdated: RemoteEvent = Remotes:WaitForChild("ChallengesUpdated")
local ClaimDaily: RemoteFunction = Remotes:WaitForChild("ClaimDaily")
local RebirthRemote: RemoteFunction = Remotes:WaitForChild("Rebirth")
local CoinCollected: RemoteEvent = Remotes:WaitForChild("CoinCollected")
local AuraUnlocked: RemoteEvent = Remotes:WaitForChild("AuraUnlocked")
local Notify: RemoteEvent = Remotes:WaitForChild("Notify")

---------------------------------------------------------------------
-- Historique de hauteur (anti-triche)
---------------------------------------------------------------------

-- Fenêtre d'observation : un saut avec le plus gros pad (Mont Olympe +
-- Ressorts 4) dure ~8 s, on garde de la marge.
local HISTORY_WINDOW = 12
-- Marge tolérée entre la mesure client et la mesure serveur (latence).
local HEIGHT_TOLERANCE = 3

-- [Player] = { {t = temps, y = hauteur}, ... }
local heightHistory: { [Player]: { { t: number, y: number } } } = {}
local lastRewardTime: { [Player]: number } = {}

RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local history = heightHistory[player]
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if history and root then
			local rootPart = root :: BasePart
			local y = rootPart.Position.Y
			table.insert(history, { t = now, y = y })
			-- On jette les mesures trop anciennes.
			while #history > 0 and now - history[1].t > HISTORY_WINDOW do
				table.remove(history, 1)
			end

			-- Effets visuels : hauteur actuelle au-dessus du point le plus bas
			-- récent (= le décollage, puisque l'historique est vidé à chaque saut).
			local lowest = y
			for _, sample in history do
				lowest = math.min(lowest, sample.y)
			end
			JumpEffects.Update(player, y - lowest, rootPart.AssemblyLinearVelocity.Y)
		end
	end
end)

-- Plus grande élévation vue par le serveur dans la fenêtre :
-- le point le plus haut moins le point le plus bas situé AVANT lui.
local function getObservedRise(player: Player): number
	local history = heightHistory[player]
	if not history or #history == 0 then
		return 0
	end
	local lowest = math.huge
	local bestRise = 0
	for _, sample in history do
		lowest = math.min(lowest, sample.y)
		bestRise = math.max(bestRise, sample.y - lowest)
	end
	return bestRise
end

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------

local function pushStats(player: Player)
	local snapshot = PlayerData.GetSnapshot(player)
	if snapshot then
		StatsUpdated:FireClient(player, snapshot)
	end
end

local function applyCharacter(player: Player)
	local data = PlayerData.Get(player)
	if data then
		local level = PlayerData.GetLevel(player)
		CharacterScaler.Apply(player, level, data.Upgrades)
		JumpEffects.OnScaleChanged(player, Config.GetScaleForLevel(level))
		-- Aura reconstruite à la nouvelle taille (+ nouvelle aura débloquée ?)
		local unlocked = Auras.Apply(player)
		if unlocked then
			AuraUnlocked:FireClient(player, unlocked.Id)
		end
		-- Aura de renaissance (couleur du rang, v3)
		RebirthAura.Apply(player, data.Rebirths)
	end
end

-- Taille inchangée : on ne règle que saut / vitesse (fin du boost de level up).
local function refreshMovement(player: Player)
	local data = PlayerData.Get(player)
	if data then
		CharacterScaler.Apply(player, PlayerData.GetLevel(player), data.Upgrades)
	end
end

LevelUpFx.Init({ refreshMovement = refreshMovement })

-- Montée de niveau : le personnage grandit, boost de saut + effets (v3).
local function onLevelChanged(player: Player, oldLevel: number, newLevel: number)
	if newLevel > oldLevel then
		applyCharacter(player)
		LevelUp:FireClient(player, newLevel, Config.GetScaleForLevel(newLevel))
		LevelUpFx.OnLevelUp(player, oldLevel, newLevel)
	end
end

---------------------------------------------------------------------
-- Réception d'un saut
---------------------------------------------------------------------

JumpCompleted.OnServerEvent:Connect(function(player: Player, reportedHeight: any, reportedAirTime: any)
	-- 1) Validation du type (un exploit peut envoyer n'importe quoi)
	if typeof(reportedHeight) ~= "number" or reportedHeight ~= reportedHeight then -- NaN
		return
	end

	-- 2) Cooldown
	local now = os.clock()
	if now - (lastRewardTime[player] or 0) < Config.JumpCooldown then
		return
	end

	-- 3) On ne crédite jamais plus que ce que le serveur a vu
	local observed = getObservedRise(player)
	local height = math.min(reportedHeight, observed + HEIGHT_TOLERANCE, Config.MaxCreditedHeight)
	if height < Config.MinJumpHeight then
		return
	end
	lastRewardTime[player] = now

	-- Le saut est "consommé" : on remet l'historique à zéro pour qu'il
	-- ne puisse pas être déclaré deux fois.
	heightHistory[player] = {}

	-- 4) Série : enchaîner les sauts donne un multiplicateur
	local streak, streakMult = Streaks.RegisterJump(player, height, reportedAirTime)
	PlayerData.RecordStreak(player, streak)

	-- 5) Calcul de la récompense (niveau × rebirths × bonus de série)
	local multiplier = PlayerData.GetCoinMultiplier(player) * streakMult
	local reward = math.max(1, math.floor(height * Config.CoinsPerStud * multiplier))

	local oldLevel, newLevel = PlayerData.AddJumpReward(player, reward, height)
	JumpRewarded:FireClient(player, reward, height, streak, streakMult)
	JumpEffects.OnLanding(player, height)

	-- 6) Défis du jour (peut verser des pièces bonus)
	DailyChallenges.OnJump(player, height, reward, streak)

	-- 7) Montée de niveau → le personnage grandit, boost de saut, effets
	onLevelChanged(player, oldLevel, newLevel)

	pushStats(player)
end)

---------------------------------------------------------------------
-- Boutique
---------------------------------------------------------------------

Shop.Init({ applyCharacter = applyCharacter, pushStats = pushStats })

-- Menu boutique (RemoteEvent) : le client envoie l'Id de l'objet
-- (amélioration de Config.Upgrades ou cosmétique de Config.Cosmetics),
-- le serveur répond avec ShopResult(succès, message, Id).
local lastPurchase: { [Player]: number } = {}
ShopPurchase.OnServerEvent:Connect(function(player: Player, itemId: any)
	-- Anti-spam : un achat toutes les 0,3 s max.
	local t = os.clock()
	if t - (lastPurchase[player] or 0) < 0.3 then
		return
	end
	lastPurchase[player] = t
	local success, message = Shop.Purchase(player, itemId)
	ShopResult:FireClient(player, success, message, itemId)
end)

-- Même achat via RemoteFunction (ancienne API, gardée pour compatibilité).
BuyUpgrade.OnServerInvoke = function(player: Player, upgradeId: any)
	return Shop.Purchase(player, upgradeId)
end

---------------------------------------------------------------------
-- Récompense journalière
---------------------------------------------------------------------

ClaimDaily.OnServerInvoke = function(player: Player)
	local ok, result, streak = PlayerData.ClaimDaily(player)
	if ok then
		pushStats(player)
		return true, string.format("Jour %d : +%s 💰 (x%d)", streak, Config.FormatNumber(result), Config.GetDailyMultiplier(streak))
	end
	return false, result
end

---------------------------------------------------------------------
-- Rebirth
---------------------------------------------------------------------

RebirthRemote.OnServerInvoke = function(player: Player)
	local ok, message = PlayerData.Rebirth(player)
	if ok then
		applyCharacter(player) -- le personnage redevient petit (+ nouvelle couleur d'aura)
		pushStats(player)
		local data = PlayerData.Get(player)
		if data then
			LevelUpFx.OnRebirth(player, data.Rebirths)
		end
	end
	return ok, message
end

---------------------------------------------------------------------
-- Pièces à ramasser (Aimant)
---------------------------------------------------------------------

CoinSpawner.Start({
	getLevel = PlayerData.GetLevel,
	getRadius = function(player: Player)
		return Config.GetUpgradeValue("Magnet", PlayerData.GetUpgradeLevel(player, "Magnet"))
	end,
	getVortexInterval = function(player: Player)
		return Config.GetUpgradeValue("Vortex", PlayerData.GetUpgradeLevel(player, "Vortex"))
	end,
	onCollect = function(player: Player, baseValue: number)
		local amount = math.max(1, math.floor(baseValue * PlayerData.GetCoinMultiplier(player)))
		local oldLevel, newLevel = PlayerData.AddEarnings(player, amount)
		CoinCollected:FireClient(player, amount)
		onLevelChanged(player, oldLevel, newLevel)
		pushStats(player)
	end,
	-- Vortex : toutes les pièces aspirées d'un coup, un seul message
	onVortex = function(player: Player, baseValue: number, count: number)
		local amount = math.max(1, math.floor(baseValue * PlayerData.GetCoinMultiplier(player)))
		local oldLevel, newLevel = PlayerData.AddEarnings(player, amount)
		CoinCollected:FireClient(player, amount)
		Notify:FireClient(player, "🌀 Vortex", string.format("%d pièces aspirées : +%s", count, Config.FormatNumber(amount)), "Vortex")
		onLevelChanged(player, oldLevel, newLevel)
		pushStats(player)
	end,
})

---------------------------------------------------------------------
-- Portails des îles célestes
---------------------------------------------------------------------

SkyPortals.Start({
	getLevel = PlayerData.GetLevel,
	onTeleport = function(player: Player)
		-- La montée (ou la descente) de la téléportation n'est pas un saut.
		heightHistory[player] = {}
	end,
	notify = function(player: Player, title: string, text: string, sfxName: string?)
		Notify:FireClient(player, title, text, sfxName)
	end,
})

---------------------------------------------------------------------
-- Cycle de vie des joueurs
---------------------------------------------------------------------

local function onCharacterAdded(player: Player, character: Model)
	heightHistory[player] = {}
	Streaks.Reset(player) -- mourir casse la série
	task.spawn(JumpEffects.Setup, player, character)
	-- On attend que l'apparence (vêtements, accessoires) soit chargée avant
	-- de redimensionner, sinon les accessoires arrivés après ne suivent pas.
	if not player:HasAppearanceLoaded() then
		player.CharacterAppearanceLoaded:Wait()
	end
	if player.Character == character then
		applyCharacter(player)
		Shop.ApplyTrail(player)
	end
end

local function onPlayerAdded(player: Player)
	PlayerData.Load(player)
	heightHistory[player] = {}

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end

	-- Petit délai pour que le client ait eu le temps de brancher ses écouteurs.
	task.delay(1, function()
		if player.Parent then
			pushStats(player)
			DailyChallenges.Init(player)
			Leaderboard.SendTo(player)
		end
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	Leaderboard.OnPlayerLeaving(player) -- avant Release : a besoin des données
	PlayerData.Release(player)
	Streaks.Reset(player)
	JumpEffects.Remove(player)
	LevelUpFx.Remove(player)
	heightHistory[player] = nil
	lastRewardTime[player] = nil
	lastPurchase[player] = nil
end)

-- Le client peut redemander ses stats / défis (ex : HUD rechargé).
StatsUpdated.OnServerEvent:Connect(pushStats)
ChallengesUpdated.OnServerEvent:Connect(DailyChallenges.Push)

---------------------------------------------------------------------
-- Classement mondial + tick des défis (temps de jeu, changement de jour)
---------------------------------------------------------------------

Leaderboard.Start()

task.spawn(function()
	while true do
		task.wait(10)
		for _, player in Players:GetPlayers() do
			if PlayerData.Get(player) then
				DailyChallenges.Tick(player)
				-- Met aussi à jour le temps de jeu affiché (et les pièces si un
				-- défi "Joue N minutes" vient d'être terminé).
				pushStats(player)
			end
		end
	end
end)

---------------------------------------------------------------------
-- Sauvegardes
---------------------------------------------------------------------

task.spawn(function()
	while true do
		task.wait(Config.AutoSaveInterval)
		PlayerData.SaveAll()
	end
end)

game:BindToClose(function()
	-- En Studio, on n'attend pas (sinon l'arrêt du test est lent).
	if RunService:IsStudio() then
		return
	end
	for _, player in Players:GetPlayers() do
		Leaderboard.OnPlayerLeaving(player)
		PlayerData.Save(player)
	end
end)
