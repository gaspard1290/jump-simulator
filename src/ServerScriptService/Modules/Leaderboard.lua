--[[
	Leaderboard.lua  (ModuleScript serveur)

	Classement mondial : top 10 par record de hauteur et par pièces
	totales gagnées, stocké dans deux OrderedDataStore.

	Les DataStores ont des quotas par minute, on ne peut donc pas écrire
	à chaque saut. Le module fonctionne en 3 boucles :

	  1. ÉCRITURE  (toutes les 60 s + à la déconnexion)
	     le score de chaque joueur présent est envoyé, seulement s'il a changé.
	  2. LECTURE   (toutes les 60 s)
	     on récupère le top 10 mondial.
	  3. DIFFUSION (toutes les 3 s)
	     on fusionne ce top mondial avec les scores EN DIRECT des joueurs du
	     serveur, puis on l'envoie à tous les clients. Ton propre score monte
	     donc dans le classement en temps réel, sans attendre la sauvegarde.

	Sans accès aux DataStores (Studio sans "API Services"), seul le
	classement des joueurs du serveur est affiché.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local LeaderboardUpdated: RemoteEvent = Remotes:WaitForChild("LeaderboardUpdated")

local Settings = Config.Leaderboard

local Leaderboard = {}

-- Les deux classements. Getter = comment lire le score dans les données joueur.
-- (OrderedDataStore n'accepte que des entiers.)
type Board = {
	id: string,
	storeName: string,
	store: OrderedDataStore?,
	getter: (data: any) -> number,
	globalTop: { { userId: number, name: string, value: number } },
	lastWritten: { [number]: number }, -- [UserId] = dernière valeur envoyée
}

local boards: { Board } = {
	{
		id = "Height",
		storeName = Settings.HeightStoreName,
		getter = function(data)
			return math.floor(data.BestJump)
		end,
		globalTop = {},
		lastWritten = {},
	},
	{
		id = "Coins",
		storeName = Settings.CoinsStoreName,
		getter = function(data)
			return math.floor(data.TotalCoinsEarned)
		end,
		globalTop = {},
		lastWritten = {},
	},
}

-- Ouverture des stores (peut échouer en Studio).
for _, board in boards do
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(board.storeName)
	end)
	if ok then
		board.store = result
	else
		warn("[Leaderboard] OrderedDataStore indisponible (" .. board.id .. ") :", result)
	end
end

---------------------------------------------------------------------
-- Noms des joueurs (cache, car GetNameFromUserIdAsync est lent)
---------------------------------------------------------------------

local nameCache: { [number]: string } = {}

local function getName(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local online = Players:GetPlayerByUserId(userId)
	if online then
		nameCache[userId] = online.DisplayName
		return online.DisplayName
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	nameCache[userId] = ok and name or ("Joueur " .. userId)
	return nameCache[userId]
end

---------------------------------------------------------------------
-- 1. Écriture
---------------------------------------------------------------------

local function writePlayer(player: Player)
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	for _, board in boards do
		local value = board.getter(data)
		if board.store and value > 0 and board.lastWritten[player.UserId] ~= value then
			local ok, err = pcall(function()
				(board.store :: OrderedDataStore):SetAsync(tostring(player.UserId), value)
			end)
			if ok then
				board.lastWritten[player.UserId] = value
			else
				warn("[Leaderboard] Écriture échouée", board.id, player.Name, err)
			end
		end
	end
end

---------------------------------------------------------------------
-- 2. Lecture du top mondial
---------------------------------------------------------------------

local function fetchBoard(board: Board)
	if not board.store then
		return
	end
	local ok, pages = pcall(function()
		return (board.store :: OrderedDataStore):GetSortedAsync(false, Settings.Size)
	end)
	if not ok then
		warn("[Leaderboard] Lecture échouée", board.id, pages)
		return
	end
	local top = {}
	for _, entry in (pages :: DataStorePages):GetCurrentPage() do
		local userId = tonumber(entry.key)
		if userId then
			table.insert(top, { userId = userId, name = getName(userId), value = entry.value })
		end
	end
	board.globalTop = top
end

---------------------------------------------------------------------
-- 3. Fusion avec les scores en direct + diffusion
---------------------------------------------------------------------

local function buildLiveTop(board: Board)
	-- On part du top mondial, indexé par UserId...
	local byUser: { [number]: { userId: number, name: string, value: number } } = {}
	for _, entry in board.globalTop do
		byUser[entry.userId] = { userId = entry.userId, name = entry.name, value = entry.value }
	end
	-- ...et on remplace par la valeur en direct des joueurs présents si elle est meilleure.
	for _, player in Players:GetPlayers() do
		local data = PlayerData.Get(player)
		if data then
			local live = board.getter(data)
			local existing = byUser[player.UserId]
			if live > 0 and (not existing or live > existing.value) then
				byUser[player.UserId] = { userId = player.UserId, name = player.DisplayName, value = live }
			end
		end
	end

	local list = {}
	for _, entry in byUser do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		return a.value > b.value
	end)
	while #list > Settings.Size do
		table.remove(list)
	end
	return list
end

local function broadcast()
	local payload = {}
	for _, board in boards do
		payload[board.id] = buildLiveTop(board)
	end
	LeaderboardUpdated:FireAllClients(payload)
	return payload
end

---------------------------------------------------------------------
-- API publique
---------------------------------------------------------------------

-- Démarre les 3 boucles (à appeler une fois au lancement du serveur).
function Leaderboard.Start()
	task.spawn(function()
		while true do
			for _, board in boards do
				fetchBoard(board)
			end
			task.wait(Settings.FetchInterval)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Settings.WriteInterval)
			for _, player in Players:GetPlayers() do
				task.spawn(writePlayer, player)
			end
		end
	end)

	task.spawn(function()
		while true do
			broadcast()
			task.wait(Settings.BroadcastInterval)
		end
	end)
end

-- Envoie immédiatement le classement à un joueur (ex : à son arrivée).
function Leaderboard.SendTo(player: Player)
	local payload = {}
	for _, board in boards do
		payload[board.id] = buildLiveTop(board)
	end
	LeaderboardUpdated:FireClient(player, payload)
end

-- À appeler à la déconnexion, AVANT PlayerData.Release.
function Leaderboard.OnPlayerLeaving(player: Player)
	writePlayer(player)
	for _, board in boards do
		board.lastWritten[player.UserId] = nil
	end
end

return Leaderboard
