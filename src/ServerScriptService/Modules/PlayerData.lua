--[[
	PlayerData.lua  (ModuleScript serveur)

	Gère les données de chaque joueur : chargement / sauvegarde
	DataStore, leaderstats visibles dans le classement, et accès
	simple aux valeurs (pièces, XP, niveau, améliorations).

	Si les DataStores ne sont pas disponibles (place non publiée,
	ou "Enable Studio Access to API Services" désactivé), le jeu
	fonctionne quand même : la progression n'est juste pas sauvegardée.
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PlayerData = {}

-- Valeurs par défaut d'un nouveau joueur.
local DEFAULT_DATA = {
	Coins = 0, -- monnaie dépensable
	XP = 0, -- gagnée depuis la dernière renaissance (détermine le niveau)
	Upgrades = { Spring = 0, Speed = 0, Magnet = 0, DoubleJump = 0, Vortex = 0 }, -- niveaux achetés en boutique
	Rebirths = 0, -- nombre de renaissances (multiplicateur permanent)
	BestJump = 0, -- record de hauteur en studs
	TotalJumps = 0,
	OwnedTrails = {}, -- [IdTraînée] = true (cosmétiques achetés)
	EquippedTrail = "", -- Id de la traînée portée ("" = aucune)
	OwnedAuras = {}, -- [IdAura] = true (auras de boutique achetées)
	EquippedAura = "", -- Id de l'aura portée ("" = aucune)
	AuraAutoLevel = 0, -- plus haute aura de niveau déjà équipée automatiquement

	-- Statistiques (ajoutées en v2, voir migrate())
	TotalCoinsEarned = 0, -- toutes les pièces gagnées à vie (sauts + défis)
	PlayTime = 0, -- temps de jeu total en secondes
	MaxLevel = 1, -- plus haut niveau atteint
	BestStreak = 0, -- plus longue série de sauts

	-- Récompense journalière de connexion (Économie)
	LastDailyDay = -1, -- numéro du dernier jour (UTC) où la récompense a été prise
	DailyStreak = 0, -- jours consécutifs

	-- Défis du jour (rempli par DailyChallenges.lua)
	Daily = {
		Day = -1, -- numéro du jour du tirage
		List = {}, -- { {Kind, Target, Reward, Progress, Done}, ... }
	},
}

-- Cache en mémoire : [Player] = table de données
local cache: { [Player]: { [string]: any } } = {}

-- Pour le temps de jeu : dernier moment où on a ajouté le temps écoulé.
local lastPlayTimeFlush: { [Player]: number } = {}

-- Le DataStore peut échouer à l'initialisation (ex : Studio sans accès API).
local store = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[PlayerData] DataStore indisponible, la progression ne sera pas sauvegardée :", result)
	end
end

local function keyFor(player: Player): string
	return "player_" .. player.UserId
end

-- Copie profonde (les sous-tables comme Daily ne doivent pas être partagées
-- entre joueurs, sinon modifier l'un modifierait l'autre).
local function deepCopy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

-- Copie les valeurs par défaut manquantes (utile si on ajoute un champ plus tard).
local function reconcile(data: { [string]: any }, defaults: { [string]: any })
	-- Migration : l'ancienne version stockait "SpringLevel" (0 à 15).
	if defaults == DEFAULT_DATA then
		if typeof(data.SpringLevel) == "number" and typeof(data.Upgrades) ~= "table" then
			data.Upgrades = { Spring = math.min(data.SpringLevel, Config.GetUpgradeMaxLevel("Spring")) }
		end
		data.SpringLevel = nil
		-- Les coffres des parcours de géants ont été retirés (v2).
		data.SizeCourseClaims = nil
	end

	for key, value in defaults do
		if typeof(data[key]) ~= typeof(value) then
			data[key] = deepCopy(value)
		elseif typeof(value) == "table" and next(value) ~= nil then
			reconcile(data[key], value)
		end
	end
	-- Sous-table des améliorations : on borne chaque niveau.
	if defaults == DEFAULT_DATA then
		for upgradeId in DEFAULT_DATA.Upgrades do
			local current = data.Upgrades[upgradeId]
			data.Upgrades[upgradeId] = math.clamp(math.floor(current), 0, Config.GetUpgradeMaxLevel(upgradeId))
		end
	end
	return data
end

-- Anciennes sauvegardes (avant les statistiques) : on reconstruit ce qu'on peut.
local function migrate(data: { [string]: any })
	-- Avant la v2, toutes les pièces gagnées étaient égales à l'XP.
	if data.TotalCoinsEarned < data.XP then
		data.TotalCoinsEarned = data.XP
	end
	data.MaxLevel = math.max(data.MaxLevel, Config.GetLevelFromXP(data.XP))
end

-- Crée le dossier "leaderstats" : Roblox l'affiche automatiquement
-- dans le classement en haut à droite.
local function createLeaderstats(player: Player, data)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"

	local level = Instance.new("IntValue")
	level.Name = "Niveau"
	level.Value = Config.GetLevelFromXP(data.XP)
	level.Parent = leaderstats

	local rebirths = Instance.new("IntValue")
	rebirths.Name = "Rebirths"
	rebirths.Value = data.Rebirths
	rebirths.Parent = leaderstats

	local coins = Instance.new("IntValue")
	coins.Name = "Pièces"
	coins.Value = data.Coins
	coins.Parent = leaderstats

	local best = Instance.new("IntValue")
	best.Name = "Record"
	best.Value = math.floor(data.BestJump)
	best.Parent = leaderstats

	leaderstats.Parent = player
end

-- Met à jour les leaderstats à partir du cache.
local function refreshLeaderstats(player: Player)
	local data = cache[player]
	local leaderstats = player:FindFirstChild("leaderstats")
	if not data or not leaderstats then
		return
	end
	local stats = leaderstats :: any
	stats["Niveau"].Value = Config.GetLevelFromXP(data.XP)
	stats["Rebirths"].Value = data.Rebirths
	stats["Pièces"].Value = math.floor(data.Coins)
	stats["Record"].Value = math.floor(data.BestJump)
end

---------------------------------------------------------------------
-- API publique
---------------------------------------------------------------------

-- Charge (ou crée) les données d'un joueur. À appeler dans PlayerAdded.
function PlayerData.Load(player: Player)
	local data = nil

	if store then
		local ok, result = pcall(function()
			return store:GetAsync(keyFor(player))
		end)
		if ok then
			data = result
		else
			warn("[PlayerData] Échec du chargement pour", player.Name, result)
		end
	end

	data = reconcile(typeof(data) == "table" and data or deepCopy(DEFAULT_DATA), DEFAULT_DATA)
	migrate(data)
	cache[player] = data
	lastPlayTimeFlush[player] = os.clock()
	createLeaderstats(player, data)
	return data
end

-- Ajoute au compteur le temps passé depuis le dernier appel.
local function flushPlayTime(player: Player)
	local data = cache[player]
	local last = lastPlayTimeFlush[player]
	if data and last then
		local now = os.clock()
		data.PlayTime += now - last
		lastPlayTimeFlush[player] = now
	end
end

-- Sauvegarde les données d'un joueur.
function PlayerData.Save(player: Player)
	flushPlayTime(player)
	local data = cache[player]
	if not data or not store then
		return
	end
	local ok, err = pcall(function()
		store:SetAsync(keyFor(player), data)
	end)
	if not ok then
		warn("[PlayerData] Échec de la sauvegarde pour", player.Name, err)
	end
end

-- Sauvegarde puis libère la mémoire. À appeler dans PlayerRemoving.
function PlayerData.Release(player: Player)
	PlayerData.Save(player)
	cache[player] = nil
	lastPlayTimeFlush[player] = nil
end

function PlayerData.Get(player: Player)
	return cache[player]
end

function PlayerData.GetLevel(player: Player): number
	local data = cache[player]
	return data and Config.GetLevelFromXP(data.XP) or 1
end

function PlayerData.GetUpgradeLevel(player: Player, upgradeId: string): number
	local data = cache[player]
	return data and data.Upgrades[upgradeId] or 0
end

-- Multiplicateur de gains total du joueur (niveau × rebirths × monde).
-- "WorldCoinMultiplier" est posé par le serveur (SkyWorld.server.lua)
-- quand le joueur est dans le Royaume Céleste : x2 sur tout.
function PlayerData.GetCoinMultiplier(player: Player): number
	local data = cache[player]
	if not data then
		return 1
	end
	local worldMultiplier = player:GetAttribute("WorldCoinMultiplier")
	if typeof(worldMultiplier) ~= "number" or worldMultiplier <= 0 then
		worldMultiplier = 1
	end
	return Config.GetCoinMultiplier(Config.GetLevelFromXP(data.XP), data.Rebirths) * worldMultiplier
end

-- Ajoute des pièces gagnées en jouant (comptent aussi comme XP).
-- Renvoie (ancienNiveau, nouveauNiveau).
function PlayerData.AddEarnings(player: Player, amount: number)
	local data = cache[player]
	if not data then
		return 1, 1
	end
	local oldLevel = Config.GetLevelFromXP(data.XP)
	data.Coins += amount
	data.XP += amount
	data.TotalCoinsEarned += amount
	local newLevel = Config.GetLevelFromXP(data.XP)
	data.MaxLevel = math.max(data.MaxLevel, newLevel)
	refreshLeaderstats(player)
	return oldLevel, newLevel
end

-- Pièces bonus (défis) : dépensables, comptent dans les statistiques,
-- mais ne donnent PAS d'XP (le niveau se gagne uniquement en sautant).
function PlayerData.AddBonusCoins(player: Player, amount: number)
	local data = cache[player]
	if not data then
		return
	end
	data.Coins += amount
	data.TotalCoinsEarned += amount
	refreshLeaderstats(player)
end

-- Enregistre la longueur d'une série si c'est un record.
function PlayerData.RecordStreak(player: Player, streak: number)
	local data = cache[player]
	if data and streak > data.BestStreak then
		data.BestStreak = streak
	end
end

-- Temps de jeu total en secondes, session en cours comprise.
function PlayerData.GetPlayTime(player: Player): number
	flushPlayTime(player)
	local data = cache[player]
	return data and data.PlayTime or 0
end

-- Gain d'un saut : pièces + XP + stats de saut.
function PlayerData.AddJumpReward(player: Player, amount: number, height: number)
	local data = cache[player]
	if not data then
		return 1, 1
	end
	data.TotalJumps += 1
	data.BestJump = math.max(data.BestJump, height)
	return PlayerData.AddEarnings(player, amount)
end

-- Ajoute des pièces SANS XP (récompense journalière).
function PlayerData.AddCoins(player: Player, amount: number)
	local data = cache[player]
	if not data then
		return
	end
	data.Coins += amount
	data.TotalCoinsEarned += amount
	refreshLeaderstats(player)
end

-- Retire des pièces si le joueur en a assez. Renvoie true si payé.
function PlayerData.Spend(player: Player, amount: number): boolean
	local data = cache[player]
	if not data or data.Coins < amount then
		return false
	end
	data.Coins -= amount
	refreshLeaderstats(player)
	return true
end

---------------------------------------------------------------------
-- Boutique
---------------------------------------------------------------------

-- Achète le niveau suivant d'une amélioration. Renvoie (ok, message).
function PlayerData.BuyUpgrade(player: Player, upgradeId: string): (boolean, string)
	local data = cache[player]
	if not data then
		return false, "Données non chargées"
	end
	local upgrade = Config.Upgrades[upgradeId]
	if not upgrade then
		return false, "Amélioration inconnue"
	end
	local current = data.Upgrades[upgradeId]
	local cost = Config.GetUpgradeCost(upgradeId, current)
	if not cost then
		return false, "Niveau maximum atteint"
	end
	-- Certaines améliorations demandent un niveau minimum (Double Saut : 15).
	local level = Config.GetLevelFromXP(data.XP)
	if upgrade.RequiredLevel and level < upgrade.RequiredLevel then
		return false, "Atteins le niveau " .. upgrade.RequiredLevel .. " pour débloquer " .. upgrade.DisplayName
	end
	if not PlayerData.Spend(player, cost) then
		return false, "Pas assez de pièces"
	end
	data.Upgrades[upgradeId] = current + 1
	if #upgrade.Levels == 1 then
		return true, upgrade.DisplayName .. " débloqué !"
	end
	return true, upgrade.DisplayName .. " niveau " .. (current + 1) .. " !"
end

---------------------------------------------------------------------
-- Récompense journalière
---------------------------------------------------------------------

-- Série qu'aurait le joueur s'il réclamait aujourd'hui (nil si déjà réclamée).
local function pendingStreak(data, today: number): number?
	if data.LastDailyDay == today then
		return nil
	elseif data.LastDailyDay == today - 1 then
		return data.DailyStreak + 1
	end
	return 1
end

function PlayerData.GetDailyInfo(player: Player)
	local data = cache[player]
	if not data then
		return nil
	end
	local today = Config.GetDayNumber(os.time())
	local streak = pendingStreak(data, today)
	local level = Config.GetLevelFromXP(data.XP)
	local secondsLeft = (today + 1) * Config.DailyReward.SecondsPerDay - os.time()
	return {
		Available = streak ~= nil,
		Streak = streak or data.DailyStreak, -- jour de la série (affiché)
		Multiplier = Config.GetDailyMultiplier(streak or data.DailyStreak),
		Reward = streak and Config.GetDailyReward(level, data.Rebirths, streak) or nil,
		SecondsUntilNext = secondsLeft,
	}
end

-- Réclame la récompense du jour. Renvoie (ok, montant ou message, série).
function PlayerData.ClaimDaily(player: Player)
	local data = cache[player]
	if not data then
		return false, "Données non chargées"
	end
	local today = Config.GetDayNumber(os.time())
	local streak = pendingStreak(data, today)
	if not streak then
		return false, "Déjà réclamée aujourd'hui"
	end
	local reward = Config.GetDailyReward(Config.GetLevelFromXP(data.XP), data.Rebirths, streak)
	data.LastDailyDay = today
	data.DailyStreak = streak
	PlayerData.AddCoins(player, reward)
	-- Sauvegarde immédiate : la série ne doit pas se perdre si le serveur plante.
	task.spawn(PlayerData.Save, player)
	return true, reward, streak
end

---------------------------------------------------------------------
-- Rebirth
---------------------------------------------------------------------

function PlayerData.CanRebirth(player: Player): boolean
	local data = cache[player]
	return data ~= nil and Config.GetLevelFromXP(data.XP) >= Config.Rebirth.RequiredLevel
end

-- Renaissance : reset niveau/XP/pièces (+ améliorations selon Config),
-- +1 rebirth. Renvoie (ok, message).
function PlayerData.Rebirth(player: Player): (boolean, string)
	local data = cache[player]
	if not data then
		return false, "Données non chargées"
	end
	if not PlayerData.CanRebirth(player) then
		return false, "Atteins le niveau " .. Config.Rebirth.RequiredLevel .. " pour renaître"
	end
	data.Rebirths += 1
	data.XP = 0
	data.Coins = 0
	if not Config.Rebirth.KeepUpgrades then
		data.Upgrades = table.clone(DEFAULT_DATA.Upgrades)
	end
	refreshLeaderstats(player)
	task.spawn(PlayerData.Save, player)
	return true, string.format("Renaissance %d ! Gains x%.2f pour toujours", data.Rebirths, Config.GetRebirthMultiplier(data.Rebirths))
end

---------------------------------------------------------------------
-- Résumé pour l'interface
---------------------------------------------------------------------

function PlayerData.GetSnapshot(player: Player)
	local data = cache[player]
	if not data then
		return nil
	end
	local level = Config.GetLevelFromXP(data.XP)

	local shop = {}
	for _, upgradeId in Config.ShopOrder do
		local current = data.Upgrades[upgradeId]
		local required = Config.Upgrades[upgradeId].RequiredLevel
		shop[upgradeId] = {
			Level = current,
			RequiredLevel = required, -- nil = pas de niveau minimum
			Locked = required ~= nil and level < required,
			MaxLevel = Config.GetUpgradeMaxLevel(upgradeId),
			Cost = Config.GetUpgradeCost(upgradeId, current), -- nil au max
			Value = Config.GetUpgradeValue(upgradeId, current),
			NextValue = Config.GetUpgradeCost(upgradeId, current) and Config.GetUpgradeValue(upgradeId, current + 1) or nil,
		}
	end

	return {
		Coins = data.Coins,
		XP = data.XP,
		Level = level,
		Scale = Config.GetScaleForLevel(level),
		Rebirths = data.Rebirths,
		RebirthMultiplier = Config.GetRebirthMultiplier(data.Rebirths),
		CoinMultiplier = PlayerData.GetCoinMultiplier(player), -- inclut le x2 du Royaume Céleste
		CanRebirth = level >= Config.Rebirth.RequiredLevel,
		Shop = shop,
		-- Cadeau de connexion (≠ data.Daily, qui contient les défis du jour)
		DailyReward = PlayerData.GetDailyInfo(player),
		JumpPower = Config.GetJumpPower(level, data.Upgrades.Spring),
		BestJump = data.BestJump,
		Stats = {
			TotalCoinsEarned = data.TotalCoinsEarned,
			BestJump = data.BestJump,
			PlayTime = PlayerData.GetPlayTime(player),
			MaxLevel = data.MaxLevel,
			TotalJumps = data.TotalJumps,
			BestStreak = data.BestStreak,
		},
		CurrentLevelXP = Config.LevelThresholds[level],
		NextLevelXP = Config.LevelThresholds[level + 1], -- nil au niveau max
		OwnedTrails = table.clone(data.OwnedTrails),
		EquippedTrail = data.EquippedTrail,
		OwnedAuras = table.clone(data.OwnedAuras),
		EquippedAura = data.EquippedAura,
		MaxLevel = data.MaxLevel, -- les auras de niveau se débloquent avec lui
	}
end

-- Sauvegarde tout le monde (fermeture du serveur / auto-save).
function PlayerData.SaveAll()
	for player in cache do
		task.spawn(PlayerData.Save, player)
	end
end

return PlayerData
