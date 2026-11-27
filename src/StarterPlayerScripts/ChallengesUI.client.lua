--[[
	ChallengesUI.client.lua  (LocalScript)

	Panneau des 3 défis du jour (à droite de l'écran) :

	   📅 Défis du jour      ⏳ 5 h 12 min
	   Saute 60 fois                 +250 💰
	   [██████▒▒▒▒]  36 / 60
	   ...

	Bouton ▾ / ▸ pour le replier. Une bannière verte s'affiche quand
	un défi est réussi (la récompense est versée par le serveur).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UIKit = require(Shared:WaitForChild("UIKit"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ChallengesUpdated: RemoteEvent = Remotes:WaitForChild("ChallengesUpdated")
local ChallengeCompleted: RemoteEvent = Remotes:WaitForChild("ChallengeCompleted")

local ROW_HEIGHT = 58

---------------------------------------------------------------------
-- Panneau
---------------------------------------------------------------------

local gui = UIKit.screenGui("ChallengesGui", 1)

local panel = UIKit.panel({
	Name = "DailyChallenges",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -16, 0.42, 0),
	Size = UDim2.fromOffset(280, 46 + ROW_HEIGHT * Config.DailyChallenges.Count),
	ClipsDescendants = true,
	Parent = gui,
}, { UIKit.padding(10) })

local header = UIKit.create("Frame", {
	Name = "Header",
	Size = UDim2.new(1, 0, 0, 24),
	BackgroundTransparency = 1,
	Parent = panel,
})
UIKit.label({
	Size = UDim2.new(0.55, 0, 1, 0),
	Text = "📅 Défis du jour",
	TextColor3 = UIKit.GOLD,
	Parent = header,
})
local timerLabel = UIKit.label({
	Position = UDim2.fromScale(0.55, 0.1),
	Size = UDim2.new(0.33, 0, 0.8, 0),
	TextXAlignment = Enum.TextXAlignment.Right,
	TextColor3 = UIKit.MUTED,
	Text = "",
	Parent = header,
})
local toggle = UIKit.create("TextButton", {
	Name = "Toggle",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromScale(1, 0),
	Size = UDim2.fromOffset(24, 24),
	BackgroundTransparency = 1,
	Font = UIKit.FONT,
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "▾",
	Parent = header,
})

local list = UIKit.create("Frame", {
	Name = "List",
	Position = UDim2.fromOffset(0, 30),
	Size = UDim2.new(1, 0, 1, -30),
	BackgroundTransparency = 1,
	Parent = panel,
}, {
	UIKit.create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
})

-- Une ligne par défi, créées une fois puis mises à jour.
local rows = {}
for i = 1, Config.DailyChallenges.Count do
	local row = UIKit.create("Frame", {
		Name = "Challenge" .. i,
		Size = UDim2.new(1, 0, 0, ROW_HEIGHT - 4),
		BackgroundTransparency = 1,
		LayoutOrder = i,
		Parent = list,
	})
	local text = UIKit.label({ Size = UDim2.new(0.72, 0, 0, 22), Text = "…", Parent = row })
	local reward = UIKit.label({
		Position = UDim2.fromScale(0.72, 0),
		Size = UDim2.new(0.28, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = UIKit.GOLD,
		Text = "",
		Parent = row,
	})
	local bar, fill = UIKit.progressBar({
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = row,
	}, Color3.fromRGB(80, 170, 255))
	local count = UIKit.label({
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		ZIndex = 3,
		Parent = bar,
	})
	rows[i] = { frame = row, text = text, reward = reward, fill = fill, count = count }
end

-- Repli / dépli du panneau
local expanded = true
local fullSize = panel.Size
toggle.Activated:Connect(function()
	expanded = not expanded
	toggle.Text = expanded and "▾" or "▸"
	TweenService:Create(panel, TweenInfo.new(0.2), {
		Size = expanded and fullSize or UDim2.fromOffset(fullSize.X.Offset, 44),
	}):Play()
end)

---------------------------------------------------------------------
-- Mise à jour
---------------------------------------------------------------------

local resetAt = 0 -- os.clock() du prochain tirage

ChallengesUpdated.OnClientEvent:Connect(function(challenges, resetIn: number)
	resetAt = os.clock() + (resetIn or 0)
	for i, row in rows do
		local c = challenges[i]
		row.frame.Visible = c ~= nil
		if c then
			local progress = math.floor(c.Progress)
			row.text.Text = (c.Done and "✅ " or "") .. c.Text
			row.text.TextColor3 = c.Done and UIKit.GREEN or Color3.new(1, 1, 1)
			row.reward.Text = "+" .. Config.FormatNumber(c.Reward) .. " 💰"
			row.count.Text = c.Done and "TERMINÉ"
				or (Config.FormatNumber(progress) .. " / " .. Config.FormatNumber(c.Target))
			row.fill.BackgroundColor3 = c.Done and UIKit.GREEN or Color3.fromRGB(80, 170, 255)
			TweenService:Create(row.fill, TweenInfo.new(0.3), {
				Size = UDim2.fromScale(math.clamp(c.Progress / c.Target, 0, 1), 1),
			}):Play()
		end
	end
end)

-- Compte à rebours jusqu'aux nouveaux défis.
task.spawn(function()
	while true do
		local left = math.max(0, resetAt - os.clock())
		timerLabel.Text = "⏳ " .. Config.FormatDuration(left)
		task.wait(1)
	end
end)

---------------------------------------------------------------------
-- Bannière "Défi réussi !"
---------------------------------------------------------------------

local banner = UIKit.create("Frame", {
	Name = "ChallengeBanner",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.34),
	Size = UDim2.fromOffset(440, 80),
	BackgroundColor3 = Color3.fromRGB(60, 190, 100),
	Visible = false,
	Parent = gui,
}, {
	UIKit.corner(16),
	UIKit.stroke(Color3.new(1, 1, 1), 3),
})
local bannerTitle = UIKit.label({
	Position = UDim2.fromOffset(10, 6),
	Size = UDim2.new(1, -20, 0.5, 0),
	TextXAlignment = Enum.TextXAlignment.Center,
	Text = "DÉFI RÉUSSI !",
	Parent = banner,
})
local bannerSub = UIKit.label({
	Position = UDim2.new(0, 10, 0.55, 0),
	Size = UDim2.new(1, -20, 0.35, 0),
	TextXAlignment = Enum.TextXAlignment.Center,
	Text = "",
	Parent = banner,
})

local bannerToken = 0
ChallengeCompleted.OnClientEvent:Connect(function(text: string, reward: number)
	bannerToken += 1
	local myToken = bannerToken
	bannerTitle.Text = "✅ DÉFI RÉUSSI !"
	bannerSub.Text = text .. "   +" .. Config.FormatNumber(reward) .. " 💰"
	banner.Visible = true
	banner.Size = UDim2.fromOffset(0, 0)
	TweenService:Create(banner, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(440, 80) }):Play()
	task.delay(3, function()
		-- Si un autre défi a été réussi entre-temps, c'est lui qui fermera la bannière.
		if myToken == bannerToken then
			banner.Visible = false
		end
	end)
end)

-- On redemande nos défis au cas où on aurait raté le premier envoi.
ChallengesUpdated:FireServer()
