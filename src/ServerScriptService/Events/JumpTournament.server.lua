--[[
	JumpTournament.server.lua  (Script serveur)

	TOURNOI DE SAUT — une seule fois par partie (par serveur).

	60 secondes après le démarrage du serveur, le tournoi est annoncé.
	Après un court compte à rebours, les joueurs ont 30 secondes pour
	faire le PLUS GRAND SAUT possible. Les 3 meilleurs gagnent un bonus :

	    1er : gains du tournoi x5      2e : x3      3e : x2

	"Gains du tournoi" = toutes les pièces gagnées pendant les 30 s.
	Le bonus versé complète ces gains jusqu'au multiplicateur (x5 = on
	ajoute 4 fois ce qui a été gagné), avec un minimum garanti égal à
	multiplicateur × la valeur du meilleur saut.

	Anti-triche : comme GameServer, on écoute la hauteur annoncée par le
	client (JumpCompleted) mais on ne retient jamais plus que ce que le
	serveur a lui-même observé sur les dernières secondes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.Parent.Modules.PlayerData)
local EventUtil = require(script.Parent.EventUtil)

local JumpCompleted: RemoteEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("JumpCompleted")

---------------------------------------------------------------------
-- Réglages
---------------------------------------------------------------------

local SETTINGS = {
	StartDelay = 60, -- secondes après le démarrage du serveur
	Countdown = 5, -- secondes entre l'annonce et le départ
	Duration = 30, -- durée du tournoi

	Multipliers = { 5, 3, 2 }, -- 1er, 2e, 3e
	Medals = { "🥇", "🥈", "🥉" },

	HistoryWindow = 8, -- secondes d'historique de hauteur (comme GameServer)
	HeightTolerance = 3, -- marge client/serveur en studs (latence)
	ReportCooldown = 0.2, -- anti-spam de la remote

	Color = Color3.fromRGB(255, 170, 60),
}

---------------------------------------------------------------------
-- État
---------------------------------------------------------------------

local running = false -- true pendant les 30 s où les sauts comptent
local tracking = false -- true dès le compte à rebours (on remplit l'historique de hauteur)
local bestJump: { [Player]: number } = {} -- meilleur saut validé du tournoi
local earnedAtStart: { [Player]: number } = {} -- TotalCoinsEarned au départ
local history: { [Player]: { { t: number, y: number } } } = {}
local lastReport: { [Player]: number } = {}

-- Plus grande montée vue par le serveur : le point le plus haut moins
-- le point le plus bas situé AVANT lui (même calcul que GameServer).
local function getObservedRise(player: Player): number
	local samples = history[player]
	if not samples then
		return 0
	end
	local lowest = math.huge
	local bestRise = 0
	for _, sample in samples do
		lowest = math.min(lowest, sample.y)
		bestRise = math.max(bestRise, sample.y - lowest)
	end
	return bestRise
end

-- Classement actuel : { {Player, Height}, ... } du plus grand au plus petit.
local function getRanking(): { { Player: Player, Height: number } }
	local ranking = {}
	for player, height in bestJump do
		if player.Parent and height >= Config.MinJumpHeight then
			table.insert(ranking, { Player = player, Height = height })
		end
	end
	table.sort(ranking, function(a, b)
		return a.Height > b.Height
	end)
	return ranking
end

-- Envoie le tableau en direct à chaque joueur (avec son propre record).
local function pushBoard(timeLeft: number)
	local ranking = getRanking()
	local top = {}
	for i = 1, math.min(3, #ranking) do
		top[i] = { Name = ranking[i].Player.DisplayName, Height = math.floor(ranking[i].Height) }
	end
	for _, player in Players:GetPlayers() do
		EventUtil.Remote:FireClient(player, "Tournament", {
			TimeLeft = timeLeft,
			Top = top,
			Mine = math.floor(bestJump[player] or 0),
		})
	end
end

---------------------------------------------------------------------
-- Suivi des sauts (actif seulement autour du tournoi)
---------------------------------------------------------------------

RunService.Heartbeat:Connect(function()
	if not tracking then
		return
	end
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		-- Joueur arrivé en cours de tournoi : son compteur part de maintenant.
		if earnedAtStart[player] == nil then
			local data = PlayerData.Get(player)
			if data then
				earnedAtStart[player] = data.TotalCoinsEarned
			end
		end

		local root = EventUtil.GetAliveRoot(player)
		if root then
			local samples = history[player]
			if not samples then
				samples = {}
				history[player] = samples
			end
			table.insert(samples, { t = now, y = root.Position.Y })
			while #samples > 0 and now - samples[1].t > SETTINGS.HistoryWindow do
				table.remove(samples, 1)
			end
		else
			history[player] = nil -- mort ou réapparition : on repart de zéro
		end
	end
end)

JumpCompleted.OnServerEvent:Connect(function(player: Player, reportedHeight: any)
	if not running then
		return
	end
	if typeof(reportedHeight) ~= "number" or reportedHeight ~= reportedHeight then -- NaN
		return
	end
	local now = os.clock()
	if now - (lastReport[player] or 0) < SETTINGS.ReportCooldown then
		return
	end
	lastReport[player] = now

	local observed = getObservedRise(player)
	local height = math.min(reportedHeight, observed + SETTINGS.HeightTolerance, Config.MaxCreditedHeight)
	if height >= Config.MinJumpHeight and height > (bestJump[player] or 0) then
		bestJump[player] = height
	end
end)

Players.PlayerRemoving:Connect(function(player)
	bestJump[player] = nil
	earnedAtStart[player] = nil
	history[player] = nil
	lastReport[player] = nil
end)

---------------------------------------------------------------------
-- Déroulement
---------------------------------------------------------------------

local function runTournament()
	-- Annonce + compte à rebours
	EventUtil.Announce(
		string.format("🏆 TOURNOI DE SAUT dans %d secondes ! Le plus grand saut gagne x5 pièces !", SETTINGS.Countdown),
		SETTINGS.Color,
		{ Duration = SETTINGS.Countdown }
	)
	tracking = true
	EventUtil.StartTimer("TournamentSoon", "🏆 Départ du tournoi", SETTINGS.Countdown, SETTINGS.Color)
	task.wait(SETTINGS.Countdown)
	EventUtil.StopTimer("TournamentSoon")

	-- Départ
	for _, player in Players:GetPlayers() do
		local data = PlayerData.Get(player)
		if data then
			earnedAtStart[player] = data.TotalCoinsEarned
		end
	end
	running = true
	EventUtil.Announce("🏆 C'est parti ! Fais ton plus grand saut !", SETTINGS.Color, { Duration = 3, Chat = false })

	local endTime = os.clock() + SETTINGS.Duration
	while os.clock() < endTime do
		pushBoard(math.ceil(endTime - os.clock()))
		task.wait(1)
	end
	-- Petite marge : un saut encore en l'air à la fin compte s'il atterrit vite.
	task.wait(0.5)
	running = false
	tracking = false

	-- Résultats
	local ranking = getRanking()
	local results = {}
	for place = 1, math.min(#SETTINGS.Multipliers, #ranking) do
		local entry = ranking[place]
		local player = entry.Player
		local data = PlayerData.Get(player)
		if data then
			local multiplier = SETTINGS.Multipliers[place]
			-- Gains pendant le tournoi, complétés jusqu'au multiplicateur.
			local earned = math.max(0, data.TotalCoinsEarned - (earnedAtStart[player] or data.TotalCoinsEarned))
			local fromEarnings = earned * (multiplier - 1)
			-- Minimum garanti : multiplicateur × valeur du meilleur saut.
			local jumpValue = entry.Height * Config.CoinsPerStud * PlayerData.GetCoinMultiplier(player)
			local bonus = math.max(1, math.floor(math.max(fromEarnings, jumpValue * multiplier)))

			EventUtil.GiveBonus(player, bonus)
			table.insert(results, {
				Name = player.DisplayName,
				Height = math.floor(entry.Height),
				Multiplier = multiplier,
				Bonus = bonus,
			})
		end
	end

	EventUtil.Remote:FireAllClients("TournamentResult", { Results = results })

	if #results == 0 then
		EventUtil.Announce("🏆 Tournoi terminé... personne n'a sauté !", SETTINGS.Color)
	else
		-- Une ligne par gagnant dans le chat, et le vainqueur en bandeau.
		for place, result in results do
			EventUtil.Announce(
				string.format(
					"%s %s : %d studs (x%d, +%s pièces)",
					SETTINGS.Medals[place],
					result.Name,
					result.Height,
					result.Multiplier,
					Config.FormatNumber(result.Bonus)
				),
				SETTINGS.Color,
				{ Duration = place == 1 and 6 or 0 } -- 0 = chat uniquement
			)
		end
	end

	-- Nettoyage (le tournoi ne revient pas avant le prochain serveur).
	table.clear(bestJump)
	table.clear(earnedAtStart)
	table.clear(history)
	table.clear(lastReport)
end

---------------------------------------------------------------------
-- Lancement : une seule fois
---------------------------------------------------------------------

task.wait(SETTINGS.StartDelay)

-- Un serveur démarre toujours avec un joueur, mais s'il est déjà reparti
-- on attend le prochain pour que le tournoi ne se joue pas dans le vide.
while #Players:GetPlayers() == 0 do
	Players.PlayerAdded:Wait()
	task.wait(5)
end

local ok, err = pcall(runTournament)
if not ok then
	running = false
	tracking = false
	warn("[JumpTournament] Erreur pendant le tournoi :", err)
	EventUtil.StopTimer("TournamentSoon")
end
