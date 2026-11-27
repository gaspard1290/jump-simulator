--[[
	DailyChallenges.lua  (ModuleScript serveur)

	3 défis par jour et par joueur, tirés au hasard dans Config.DailyChallenges.Pool.

	  - Le tirage utilise une graine "jour + UserId" : le même joueur a les
	    mêmes défis toute la journée, même s'il change de serveur.
	  - Les objectifs sont calculés selon le niveau du joueur au moment du
	    tirage, puis sauvegardés (data.Daily) : ils ne bougent plus de la journée.
	  - Quand un défi est terminé, la récompense est versée tout de suite.

	Types de défis (Kind) :
	  Jumps     nombre de sauts validés
	  Height    hauteur d'un seul saut
	  Coins     pièces gagnées en sautant
	  Streak    longueur d'une série
	  BigJumps  nombre de sauts au-dessus de Config.DailyChallenges.BigJumpHeight
	  PlayTime  minutes de jeu
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ChallengesUpdated: RemoteEvent = Remotes:WaitForChild("ChallengesUpdated")
local ChallengeCompleted: RemoteEvent = Remotes:WaitForChild("ChallengeCompleted")

local DailyChallenges = {}

local Settings = Config.DailyChallenges

-- Retrouve la définition d'un type de défi dans le pool.
local function getDefinition(kind: string)
	for _, def in Settings.Pool do
		if def.Kind == kind then
			return def
		end
	end
	return nil
end

-- XP nécessaire pour passer du niveau actuel au suivant (sert d'échelle
-- pour les récompenses et le défi "Coins").
local function levelSpan(level: number): number
	local current = Config.LevelThresholds[level]
	local nextXP = Config.LevelThresholds[level + 1]
	if not nextXP then
		-- Niveau max : on prend l'écart du dernier niveau.
		nextXP = current
		current = Config.LevelThresholds[level - 1] or 0
	end
	return math.max(nextXP - current, 100)
end

-- Calcule l'objectif d'un défi pour un niveau donné.
local function computeTarget(def, level: number): number
	if def.Kind == "Coins" then
		-- Environ la moitié d'un niveau à gagner.
		return math.max(def.Base, math.floor(levelSpan(level) * 0.5))
	elseif def.Kind == "Height" then
		-- Ne demande jamais plus que la hauteur max créditée.
		return math.min(math.floor(def.Base + (level - 1) * def.PerLevel), Config.MaxCreditedHeight - 20)
	end
	return math.floor(def.Base + (level - 1) * def.PerLevel)
end

-- Tire les défis du jour pour ce joueur.
local function generate(player: Player, day: number)
	local level = PlayerData.GetLevel(player)
	local rng = Random.new(day * 100_003 + player.UserId)

	-- Mélange du pool (Fisher-Yates) puis on prend les N premiers :
	-- garantit 3 types différents.
	local pool = table.clone(Settings.Pool)
	for i = #pool, 2, -1 do
		local j = rng:NextInteger(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	local list = {}
	for i = 1, math.min(Settings.Count, #pool) do
		local def = pool[i]
		table.insert(list, {
			Kind = def.Kind,
			Target = computeTarget(def, level),
			Reward = math.max(Settings.MinReward, math.floor(levelSpan(level) * def.Reward)),
			Progress = 0,
			Done = false,
		})
	end
	return list
end

-- Texte affiché pour un défi.
local function describe(challenge): string
	local def = getDefinition(challenge.Kind)
	if not def then
		return "?"
	end
	if challenge.Kind == "Coins" then
		return string.format(def.Text, Config.FormatNumber(challenge.Target))
	end
	return string.format(def.Text, challenge.Target)
end

-- Envoie l'état des défis au client.
local function push(player: Player)
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	local payload = {}
	for _, c in data.Daily.List do
		table.insert(payload, {
			Text = describe(c),
			Progress = c.Progress,
			Target = c.Target,
			Reward = c.Reward,
			Done = c.Done,
		})
	end
	-- Secondes restantes avant le prochain tirage (minuit UTC).
	local resetIn = (Config.GetDayNumber() + 1) * 86400 - os.time()
	ChallengesUpdated:FireClient(player, payload, resetIn)
end

-- Vérifie qu'on est toujours le même jour, sinon tire de nouveaux défis.
local function ensureToday(player: Player): boolean
	local data = PlayerData.Get(player)
	if not data then
		return false
	end
	local today = Config.GetDayNumber()
	if data.Daily.Day ~= today then
		data.Daily.Day = today
		data.Daily.List = generate(player, today)
		return true
	end
	return false
end

-- Met à jour la progression d'un type de défi.
--   mode "add" : on ajoute amount (compteurs)
--   mode "max" : on garde la meilleure valeur (record)
local function progress(player: Player, kind: string, amount: number, mode: "add" | "max")
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	local changed = ensureToday(player)

	for _, c in data.Daily.List do
		if c.Kind == kind and not c.Done then
			local before = c.Progress
			if mode == "add" then
				c.Progress = math.min(c.Progress + amount, c.Target)
			else
				c.Progress = math.min(math.max(c.Progress, amount), c.Target)
			end
			if c.Progress >= c.Target then
				c.Done = true
				PlayerData.AddBonusCoins(player, c.Reward)
				-- Notification "défi réussi" (le client affiche une bannière).
				ChallengeCompleted:FireClient(player, describe(c), c.Reward)
			end
			changed = changed or c.Progress ~= before
		end
	end

	if changed then
		push(player)
	end
end

---------------------------------------------------------------------
-- API publique
---------------------------------------------------------------------

-- À appeler quand le joueur arrive (après PlayerData.Load).
function DailyChallenges.Init(player: Player)
	ensureToday(player)
	push(player)
end

-- À appeler après chaque saut récompensé.
function DailyChallenges.OnJump(player: Player, height: number, coins: number, streak: number)
	progress(player, "Jumps", 1, "add")
	progress(player, "Height", math.floor(height), "max")
	progress(player, "Coins", coins, "add")
	progress(player, "Streak", streak, "max")
	if height >= Settings.BigJumpHeight then
		progress(player, "BigJumps", 1, "add")
	end
end

-- À appeler régulièrement (toutes les ~10 s) : temps de jeu + changement de jour.
function DailyChallenges.Tick(player: Player)
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	if ensureToday(player) then
		push(player)
	end
	-- Défi "Joue N minutes" : chaque tick de 10 s ajoute 1/6 de minute
	-- (le client arrondit à la minute inférieure pour l'affichage).
	progress(player, "PlayTime", 10 / 60, "add")
end

-- Le client peut redemander ses défis (HUD rechargé).
function DailyChallenges.Push(player: Player)
	ensureToday(player)
	push(player)
end

return DailyChallenges
