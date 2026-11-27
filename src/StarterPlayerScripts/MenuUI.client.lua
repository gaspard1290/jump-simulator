--[[
	MenuUI.client.lua  (LocalScript)

	Deux boutons en bas à gauche :

	  [📊 Stats]      fenêtre des statistiques sauvegardées du joueur
	  [🏆 Classement] top 10 mondial, onglets "Hauteur" et "Pièces"

	Le classement est envoyé par le serveur toutes les 3 s (voir
	Leaderboard.lua) : il bouge en temps réel quand tu sautes.
	Ta propre ligne est surlignée en or.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UIKit = require(Shared:WaitForChild("UIKit"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StatsUpdated: RemoteEvent = Remotes:WaitForChild("StatsUpdated")
local LeaderboardUpdated: RemoteEvent = Remotes:WaitForChild("LeaderboardUpdated")

local player = Players.LocalPlayer
local gui = UIKit.screenGui("MenuGui", 2)

local WINDOW_SIZE = UDim2.fromOffset(380, 440)

---------------------------------------------------------------------
-- Fenêtres (une seule ouverte à la fois)
---------------------------------------------------------------------

local windows: { [string]: Frame } = {}
local openName: string? = nil

local function makeWindow(name: string, titleText: string): Frame
	local window = UIKit.panel({
		Name = name .. "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = WINDOW_SIZE,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = gui,
	}, { UIKit.padding(14) })

	UIKit.label({
		Name = "Title",
		Size = UDim2.new(1, -40, 0, 36),
		Text = titleText,
		TextColor3 = UIKit.GOLD,
		Parent = window,
	})
	local close = UIKit.create("TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = Color3.fromRGB(220, 70, 70),
		Font = UIKit.FONT,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "X",
		Parent = window,
	}, { UIKit.corner(8) })
	close.Activated:Connect(function()
		window.Visible = false
		openName = nil
	end)

	windows[name] = window
	return window
end

local function toggleWindow(name: string)
	for _, w in windows do
		w.Visible = false
	end
	if openName == name then
		openName = nil
		return
	end
	openName = name
	local w = windows[name]
	w.Visible = true
	w.Size = UDim2.fromOffset(WINDOW_SIZE.X.Offset * 0.8, WINDOW_SIZE.Y.Offset * 0.8)
	TweenService:Create(w, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Size = WINDOW_SIZE }):Play()
end

---------------------------------------------------------------------
-- Boutons du menu (bas gauche)
---------------------------------------------------------------------

local buttonBar = UIKit.create("Frame", {
	Name = "MenuButtons",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 16, 1, -16),
	Size = UDim2.fromOffset(300, 52),
	BackgroundTransparency = 1,
	Parent = gui,
}, {
	UIKit.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

local function menuButton(text: string, color: Color3, order: number, windowName: string)
	local b = UIKit.create("TextButton", {
		Size = UDim2.fromOffset(145, 52),
		BackgroundColor3 = color,
		Font = UIKit.FONT,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
		LayoutOrder = order,
		Parent = buttonBar,
	}, {
		UIKit.corner(12),
		UIKit.stroke(Color3.new(1, 1, 1), 2),
		UIKit.padding(8),
	})
	b.Activated:Connect(function()
		toggleWindow(windowName)
	end)
end

menuButton("📊 Stats", Color3.fromRGB(90, 120, 230), 1, "Stats")
menuButton("🏆 Classement", Color3.fromRGB(230, 150, 40), 2, "Leaderboard")

---------------------------------------------------------------------
-- Fenêtre Statistiques
---------------------------------------------------------------------

local statsWindow = makeWindow("Stats", "📊 Mes statistiques")
local statsList = UIKit.create("Frame", {
	Position = UDim2.fromOffset(0, 48),
	Size = UDim2.new(1, 0, 1, -48),
	BackgroundTransparency = 1,
	Parent = statsWindow,
}, {
	UIKit.create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
})

-- Ordre d'affichage et format de chaque statistique.
local STAT_ROWS = {
	{ key = "TotalCoinsEarned", icon = "💰", name = "Pièces gagnées", fmt = Config.FormatNumber },
	{ key = "BestJump", icon = "🏆", name = "Record de hauteur", fmt = function(v)
		return string.format("%.1f studs", v)
	end },
	{ key = "MaxLevel", icon = "⭐", name = "Niveau max", fmt = tostring },
	{ key = "PlayTime", icon = "⏱️", name = "Temps de jeu", fmt = Config.FormatDuration },
	{ key = "TotalJumps", icon = "🦘", name = "Sauts", fmt = Config.FormatNumber },
	{ key = "BestStreak", icon = "🔥", name = "Meilleure série", fmt = tostring },
}

local statValueLabels: { [string]: TextLabel } = {}
for i, def in STAT_ROWS do
	local row = UIKit.create("Frame", {
		Size = UDim2.new(1, 0, 0, 50),
		BackgroundColor3 = Color3.fromRGB(45, 45, 60),
		LayoutOrder = i,
		Parent = statsList,
	}, { UIKit.corner(10), UIKit.padding(10) })
	UIKit.label({
		Size = UDim2.fromScale(0.6, 1),
		Text = def.icon .. " " .. def.name,
		TextColor3 = UIKit.MUTED,
		Parent = row,
	})
	statValueLabels[def.key] = UIKit.label({
		Position = UDim2.fromScale(0.6, 0),
		Size = UDim2.fromScale(0.4, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "0",
		Parent = row,
	})
end

StatsUpdated.OnClientEvent:Connect(function(snapshot)
	local stats = snapshot and snapshot.Stats
	if not stats then
		return
	end
	for _, def in STAT_ROWS do
		local value = stats[def.key]
		if value ~= nil then
			statValueLabels[def.key].Text = def.fmt(value)
		end
	end
end)

---------------------------------------------------------------------
-- Fenêtre Classement
---------------------------------------------------------------------

local boardWindow = makeWindow("Leaderboard", "🏆 Classement mondial")

-- Onglets
local TABS = {
	{ id = "Height", text = "📏 Hauteur", fmt = function(v)
		return Config.FormatNumber(v) .. " studs"
	end },
	{ id = "Coins", text = "💰 Pièces", fmt = function(v)
		return Config.FormatNumber(v) .. " 💰"
	end },
}
local currentTab = "Height"
local lastPayload = nil

local tabBar = UIKit.create("Frame", {
	Position = UDim2.fromOffset(0, 44),
	Size = UDim2.new(1, 0, 0, 34),
	BackgroundTransparency = 1,
	Parent = boardWindow,
}, {
	UIKit.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

local rowsFrame = UIKit.create("Frame", {
	Position = UDim2.fromOffset(0, 86),
	Size = UDim2.new(1, 0, 1, -86),
	BackgroundTransparency = 1,
	Parent = boardWindow,
}, {
	UIKit.create("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }),
})

-- 10 lignes réutilisées
local MEDALS = { "🥇", "🥈", "🥉" }
local boardRows = {}
for i = 1, Config.Leaderboard.Size do
	local row = UIKit.create("Frame", {
		Size = UDim2.new(1, 0, 0, 29),
		BackgroundColor3 = Color3.fromRGB(45, 45, 60),
		LayoutOrder = i,
		Visible = false,
		Parent = rowsFrame,
	}, { UIKit.corner(6), UIKit.padding(4) })
	local rank = UIKit.label({ Size = UDim2.fromScale(0.13, 1), Text = MEDALS[i] or ("#" .. i), Parent = row })
	local name = UIKit.label({ Position = UDim2.fromScale(0.13, 0), Size = UDim2.fromScale(0.5, 1), Text = "", Parent = row })
	local value = UIKit.label({
		Position = UDim2.fromScale(0.63, 0),
		Size = UDim2.fromScale(0.37, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = UIKit.GOLD,
		Text = "",
		Parent = row,
	})
	boardRows[i] = { frame = row, rank = rank, name = name, value = value }
end

local emptyLabel = UIKit.label({
	Position = UDim2.fromOffset(0, 120),
	Size = UDim2.new(1, 0, 0, 26),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = UIKit.MUTED,
	Text = "Saute pour entrer dans le classement !",
	Parent = boardWindow,
})

local function renderBoard()
	local tab = TABS[1]
	for _, t in TABS do
		if t.id == currentTab then
			tab = t
		end
	end
	local entries = lastPayload and lastPayload[currentTab] or {}
	emptyLabel.Visible = #entries == 0

	for i, row in boardRows do
		local e = entries[i]
		row.frame.Visible = e ~= nil
		if e then
			local isMe = e.userId == player.UserId
			row.name.Text = e.name
			row.value.Text = tab.fmt(e.value)
			row.frame.BackgroundColor3 = isMe and Color3.fromRGB(120, 95, 20) or Color3.fromRGB(45, 45, 60)
		end
	end
end

local tabButtons = {}
for i, t in TABS do
	local b = UIKit.create("TextButton", {
		Size = UDim2.new(0.5, -4, 1, 0),
		BackgroundColor3 = Color3.fromRGB(60, 60, 80),
		Font = UIKit.FONT,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = t.text,
		LayoutOrder = i,
		Parent = tabBar,
	}, { UIKit.corner(8), UIKit.padding(5) })
	tabButtons[t.id] = b
	b.Activated:Connect(function()
		currentTab = t.id
		for id, btn in tabButtons do
			btn.BackgroundColor3 = id == currentTab and Color3.fromRGB(230, 150, 40) or Color3.fromRGB(60, 60, 80)
		end
		renderBoard()
	end)
end
tabButtons[currentTab].BackgroundColor3 = Color3.fromRGB(230, 150, 40)

LeaderboardUpdated.OnClientEvent:Connect(function(payload)
	lastPayload = payload
	renderBoard()
end)
