--[[
	EventsUI.client.lua  (LocalScript)

	Affiche tout ce qui concerne les évènements du serveur
	(boss, pluie de pièces, tournoi de saut) :
	  - un BANDEAU en haut de l'écran pour chaque annonce
	  - le même message dans le CHAT
	  - des CHRONOS ("🌧 Pluie de pièces 0:27") pendant les évènements
	  - le TABLEAU du tournoi de saut (top 3 en direct, puis résultats)

	Les messages arrivent par le RemoteEvent "GameEvent", créé par le
	serveur (ServerScriptService/Events/EventUtil.lua). Ce script ne
	décide de rien : il ne fait qu'afficher.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

-- Le serveur crée cette remote au lancement : on lui laisse le temps.
local GameEvent = Remotes:WaitForChild("GameEvent", 60) :: RemoteEvent?
if not GameEvent then
	warn("[EventsUI] Remote 'GameEvent' introuvable : les scripts Events du serveur sont-ils installés ?")
	return
end

---------------------------------------------------------------------
-- Thème (mêmes couleurs et même police que le HUD)
---------------------------------------------------------------------

local FONT = Enum.Font.FredokaOne
local PANEL = Color3.fromRGB(28, 30, 46)
local WHITE = Color3.new(1, 1, 1)
local SOFT = Color3.fromRGB(200, 205, 225)
local GOLD = Color3.fromRGB(255, 215, 60)
local MEDALS = { "🥇", "🥈", "🥉" }

local ANNOUNCE_SOUND = "rbxasset://sounds/electronicpingshort.wav"

---------------------------------------------------------------------
-- Petites fonctions de construction
---------------------------------------------------------------------

local function create(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for key, value in props do
		(inst :: any)[key] = value
	end
	inst.Parent = parent
	return inst
end

local function label(props: { [string]: any }, maxTextSize: number, parent: Instance): TextLabel
	local l = create("TextLabel", {
		BackgroundTransparency = 1,
		Font = FONT,
		TextColor3 = WHITE,
		TextScaled = true,
		Text = "",
	}, nil)
	for key, value in props do
		(l :: any)[key] = value
	end
	create("UIStroke", { Thickness = 2, Color = Color3.new(0, 0, 0), Transparency = 0.3 }, l)
	create("UITextSizeConstraint", { MaxTextSize = maxTextSize, MinTextSize = 8 }, l)
	l.Parent = parent
	return l
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

---------------------------------------------------------------------
-- Interface
---------------------------------------------------------------------

local gui = create("ScreenGui", {
	Name = "EventsUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	DisplayOrder = 20,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))

-- Colonne centrée en haut de l'écran : bandeau, chronos, tableau.
local column = create("Frame", {
	BorderSizePixel = 0,
	Name = "Column",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0.13, 0),
	Size = UDim2.new(0.7, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
}, gui)
create("UISizeConstraint", { MaxSize = Vector2.new(640, math.huge) }, column)
create("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 6),
}, column)

-- 1) Bandeau d'annonce
local banner = create("Frame", {
	BorderSizePixel = 0,
	Name = "Banner",
	LayoutOrder = 1,
	Size = UDim2.new(1, 0, 0, 58),
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.1,
	Visible = false,
}, column)
create("UICorner", { CornerRadius = UDim.new(0, 14) }, banner)
local bannerStroke = create("UIStroke", { Thickness = 3, Color = GOLD }, banner)
local bannerScale = create("UIScale", { Scale = 0 }, banner)
local bannerText = label({
	Name = "Text",
	Position = UDim2.fromOffset(14, 6),
	Size = UDim2.new(1, -28, 1, -12),
	TextWrapped = true,
}, 26, banner)

-- 2) Chronos des évènements en cours
local timerRow = create("Frame", {
	BorderSizePixel = 0,
	Name = "Timers",
	LayoutOrder = 2,
	Size = UDim2.new(1, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
}, column)
create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 8),
	Wraps = true,
}, timerRow)

-- 3) Tableau du tournoi
local board = create("Frame", {
	BorderSizePixel = 0,
	Name = "Tournament",
	LayoutOrder = 3,
	Size = UDim2.new(0.75, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.15,
	Visible = false,
}, column)
create("UICorner", { CornerRadius = UDim.new(0, 12) }, board)
create("UIStroke", { Thickness = 2, Color = Color3.fromRGB(255, 170, 60) }, board)
create("UIPadding", {
	PaddingTop = UDim.new(0, 8),
	PaddingBottom = UDim.new(0, 8),
	PaddingLeft = UDim.new(0, 12),
	PaddingRight = UDim.new(0, 12),
}, board)
create("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 2),
}, board)

local boardTitle = label({ Name = "Title", LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 26), TextColor3 = GOLD }, 22, board)
local boardRows: { TextLabel } = {}
for i = 1, 3 do
	boardRows[i] = label({ Name = "Row" .. i, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 22) }, 18, board)
end
local boardMine = label({ Name = "Mine", LayoutOrder = 9, Size = UDim2.new(1, 0, 0, 20), TextColor3 = SOFT }, 16, board)

---------------------------------------------------------------------
-- Chat
---------------------------------------------------------------------

local function escapeRichText(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- Écrit un message système dans le chat (nouveau chat, sinon ancien chat).
local function postToChat(text: string, color: Color3)
	task.spawn(function()
		-- pcall : le chat peut être désactivé dans le jeu, le bandeau suffit alors.
		pcall(function()
			if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
				local channels = TextChatService:WaitForChild("TextChannels", 10)
				local general = channels and channels:WaitForChild("RBXGeneral", 10)
				if general then
					(general :: TextChannel):DisplaySystemMessage(
						string.format('<font color="#%s"><b>%s</b></font>', color:ToHex(), escapeRichText(text))
					)
				end
			else
				StarterGui:SetCore("ChatMakeSystemMessage", {
					Text = text,
					Color = color,
					Font = Enum.Font.SourceSansBold,
				})
			end
		end)
	end)
end

---------------------------------------------------------------------
-- Bandeau (file d'attente : une annonce à la fois)
---------------------------------------------------------------------

local sound = create("Sound", { Name = "EventPing", SoundId = ANNOUNCE_SOUND, Volume = 0.4 }, gui)

local queue: { { Text: string, Color: Color3, Duration: number } } = {}
local bannerBusy = false

local function runBannerQueue()
	if bannerBusy then
		return
	end
	bannerBusy = true
	while #queue > 0 do
		local item = table.remove(queue, 1) :: { Text: string, Color: Color3, Duration: number }
		bannerText.Text = item.Text
		bannerStroke.Color = item.Color
		bannerScale.Scale = 0
		banner.Visible = true
		sound:Play()
		TweenService:Create(bannerScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		-- S'il y a d'autres annonces en attente, on raccourcit celle-ci.
		task.wait(#queue > 0 and math.min(item.Duration, 2.5) or item.Duration)
		local out = TweenService:Create(bannerScale, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 })
		out:Play()
		out.Completed:Wait()
		banner.Visible = false
	end
	bannerBusy = false
end

local function announce(data: { [string]: any })
	local text = tostring(data.Text or "")
	local color = typeof(data.Color) == "Color3" and data.Color or GOLD
	local duration = tonumber(data.Duration) or 5
	if data.Chat ~= false then
		postToChat(text, color)
	end
	if duration > 0 then -- Duration = 0 : message de chat uniquement
		table.insert(queue, { Text = text, Color = color, Duration = duration })
		task.spawn(runBannerQueue)
	end
end

---------------------------------------------------------------------
-- Chronos
---------------------------------------------------------------------

type Timer = { Pill: Frame, Text: TextLabel, Label: string, EndTime: number }
local timers: { [string]: Timer } = {}

local function removeTimer(id: string)
	local timer = timers[id]
	if timer then
		timers[id] = nil
		timer.Pill:Destroy()
	end
end

local function addTimer(data: { [string]: any })
	local id = tostring(data.Id)
	removeTimer(id)
	local color = typeof(data.Color) == "Color3" and data.Color or GOLD

	local pill = create("Frame", {
	BorderSizePixel = 0,
		Name = id,
		Size = UDim2.fromOffset(230, 32),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.15,
	}, timerRow)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, pill)
	create("UIStroke", { Thickness = 2, Color = color }, pill)
	local text = label({ Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 1, -8) }, 18, pill)

	timers[id] = {
		Pill = pill,
		Text = text,
		Label = tostring(data.Label or ""),
		EndTime = os.clock() + (tonumber(data.Seconds) or 0),
	}
end

-- Mise à jour des chronos 5 fois par seconde (suffisant pour un "0:27").
local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.2 then
		return
	end
	accumulator = 0
	local now = os.clock()
	for id, timer in timers do
		local left = timer.EndTime - now
		if left <= 0 then
			removeTimer(id)
		else
			timer.Text.Text = timer.Label .. "  " .. formatTime(left)
		end
	end
end)

---------------------------------------------------------------------
-- Tableau du tournoi
---------------------------------------------------------------------

local boardToken = 0 -- évite qu'un ancien "cacher dans 10 s" ferme un nouveau tableau

local function showLiveBoard(data: { [string]: any })
	boardToken += 1
	local token = boardToken
	boardTitle.Text = "🏆 TOURNOI DE SAUT  " .. formatTime(tonumber(data.TimeLeft) or 0)
	local top = typeof(data.Top) == "table" and data.Top or {}
	for i = 1, 3 do
		local entry = top[i]
		if entry then
			boardRows[i].Text = string.format("%s %s : %d studs", MEDALS[i], tostring(entry.Name), tonumber(entry.Height) or 0)
			boardRows[i].TextColor3 = WHITE
		else
			boardRows[i].Text = MEDALS[i] .. " ..."
			boardRows[i].TextColor3 = SOFT
		end
		boardRows[i].Visible = true
	end
	local mine = tonumber(data.Mine) or 0
	boardMine.Text = mine > 0 and string.format("Ton meilleur saut : %d studs", mine) or "Saute le plus haut possible !"
	boardMine.Visible = true
	board.Visible = true

	-- Sécurité : si le serveur arrête d'envoyer des mises à jour, on ferme.
	task.delay(4, function()
		if boardToken == token then
			board.Visible = false
		end
	end)
end

local function showResults(data: { [string]: any })
	boardToken += 1
	local token = boardToken
	local results = typeof(data.Results) == "table" and data.Results or {}
	boardTitle.Text = "🏆 RÉSULTATS DU TOURNOI"
	for i = 1, 3 do
		local entry = results[i]
		if entry then
			boardRows[i].Text = string.format(
				"%s %s : %d studs  (x%d = +%s 💰)",
				MEDALS[i],
				tostring(entry.Name),
				tonumber(entry.Height) or 0,
				tonumber(entry.Multiplier) or 1,
				Config.FormatNumber(tonumber(entry.Bonus) or 0)
			)
			boardRows[i].TextColor3 = WHITE
		end
		boardRows[i].Visible = entry ~= nil
	end
	boardMine.Text = #results == 0 and "Personne n'a sauté..." or ""
	boardMine.Visible = #results == 0
	board.Visible = true

	task.delay(10, function()
		if boardToken == token then
			board.Visible = false
		end
	end)
end

---------------------------------------------------------------------
-- Réception des messages du serveur
---------------------------------------------------------------------

GameEvent.OnClientEvent:Connect(function(action: string, data: any)
	if typeof(data) ~= "table" then
		return
	end
	if action == "Announce" then
		announce(data)
	elseif action == "Timer" then
		addTimer(data)
	elseif action == "TimerEnd" then
		removeTimer(tostring(data.Id))
	elseif action == "Tournament" then
		showLiveBoard(data)
	elseif action == "TournamentResult" then
		showResults(data)
	end
end)
