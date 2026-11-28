--[[
	XPBar.lua  (ModuleScript client) — v3

	Grande barre d'XP en bas au centre de l'écran :

	         🥇 Or  •  gains x2.25
	   ╭──╮━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━╮
	   │12│██████████████▒▒▒▒▒▒  1.2K / 3.5K XP │ 13
	   ╰──╯━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━╯
	              +128 XP   ← monte et s'efface à chaque gain

	  - le badge à gauche affiche le niveau actuel, la pastille à droite
	    le suivant
	  - le remplissage glisse en douceur, avec un reflet qui balaie la barre
	  - au level up : la barre se remplit jusqu'au bout, flash blanc,
	    le badge "pop", puis la barre repart de zéro
	  - la couleur du remplissage suit le rang de renaissance
	  - au niveau max : "NIVEAU MAX" (+ "Renaissance dispo !" si possible)

	Toutes les valeurs viennent du résumé du serveur (stats.XP,
	stats.CurrentLevelXP, stats.NextLevelXP, stats.Level, stats.Rebirths).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local UIKit = require(script.Parent.UIKit)

local create, label, stroke = UIKit.create, UIKit.label, UIKit.stroke
local C = UIKit.Colors

local XPBar = {}
XPBar.__index = XPBar

local BAR_HEIGHT = 30
local BADGE = 62

function XPBar.new(screenGui: ScreenGui)
	local self = setmetatable({}, XPBar)
	self.last = nil
	self.levelingUp = false
	self.targetProgress = 0

	local root = create("Frame", {
		Name = "XPBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.new(0.42, 0, 0, BADGE + 22),
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, {
		create("UISizeConstraint", { MinSize = Vector2.new(300, 0), MaxSize = Vector2.new(640, math.huge) }),
	})
	self.root = root

	-- Rang de renaissance au-dessus de la barre
	self.rankText = label({
		Name = "Rank",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.new(0.8, 0, 0, 20),
		Text = "",
		MaxTextSize = 18,
		Parent = root,
	})

	-- Barre
	local barHolder = create("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, BADGE / 2, 0, 22 + BADGE / 2),
		Size = UDim2.new(1, -BADGE / 2 - 22, 0, BAR_HEIGHT),
		BackgroundColor3 = Color3.fromRGB(15, 16, 26),
		BackgroundTransparency = 0.1,
		ClipsDescendants = true,
		Parent = root,
	}, { UIKit.round(), stroke(C.White, 2.5, 0.1) })
	self.bar = barHolder

	self.fill = create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = C.White,
		BorderSizePixel = 0,
		Parent = barHolder,
	}, { UIKit.round() })
	self.fillGradient = create("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(130, 240, 100), Color3.fromRGB(50, 190, 255)),
		Parent = self.fill,
	})
	-- Reflet en haut
	create("Frame", {
		Size = UDim2.new(1, 0, 0.42, 0),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0.7,
		BorderSizePixel = 0,
		Parent = self.fill,
	}, { UIKit.round() })
	-- Éclat qui balaie la barre de gauche à droite
	local shine = create("Frame", {
		Name = "Shine",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Parent = self.fill,
	}, { UIKit.round() })
	self.shineGradient = create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.5, 0.45),
			NumberSequenceKeypoint.new(0.58, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Offset = Vector2.new(-1, 0),
		Parent = shine,
	})

	-- Flash blanc du level up
	self.flash = create("Frame", {
		Name = "Flash",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = barHolder,
	}, { UIKit.round() })

	self.xpText = label({
		Name = "XPText",
		Position = UDim2.new(0, BADGE / 2 + 8, 0, 3),
		Size = UDim2.new(1, -BADGE / 2 - 60, 1, -6),
		Text = "0 / 100 XP",
		ZIndex = 5,
		MaxTextSize = 20,
		Parent = barHolder,
	})
	self.percentText = label({
		Name = "Percent",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 4),
		Size = UDim2.new(0, 50, 1, -8),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "0 %",
		TextColor3 = C.Gold,
		ZIndex = 5,
		MaxTextSize = 18,
		Parent = barHolder,
	})

	-- Badge du niveau actuel (à gauche, par-dessus la barre)
	local badge = create("Frame", {
		Name = "LevelBadge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, BADGE / 2, 0, 22 + BADGE / 2),
		Size = UDim2.fromOffset(BADGE, BADGE),
		BackgroundColor3 = C.Gold,
		ZIndex = 6,
		Parent = root,
	}, {
		UIKit.round(),
		stroke(C.White, 3),
		UIKit.gradient(Color3.fromRGB(255, 235, 110), Color3.fromRGB(240, 150, 20)),
	})
	self.badgeScale = create("UIScale", { Parent = badge })
	label({
		Text = "NIV.",
		Position = UDim2.fromScale(0.15, 0.1),
		Size = UDim2.fromScale(0.7, 0.24),
		ZIndex = 7,
		StrokeThickness = 1.5,
		Parent = badge,
	})
	self.levelText = label({
		Name = "Level",
		Text = "1",
		Position = UDim2.fromScale(0.1, 0.3),
		Size = UDim2.fromScale(0.8, 0.58),
		ZIndex = 7,
		StrokeThickness = 2.5,
		Parent = badge,
	})

	-- Pastille du niveau suivant (à droite)
	local nextBadge = create("Frame", {
		Name = "NextBadge",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0, 22 + BADGE / 2),
		Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = C.PanelLight,
		ZIndex = 6,
		Parent = root,
	}, { UIKit.round(), stroke(C.White, 2.5) })
	self.nextText = label({
		Text = "2",
		Position = UDim2.fromScale(0.12, 0.15),
		Size = UDim2.fromScale(0.76, 0.7),
		ZIndex = 7,
		TextColor3 = C.TextSoft,
		Parent = nextBadge,
	})

	-- Reflet qui balaie la barre en boucle (toutes les ~3 s)
	task.spawn(function()
		while root.Parent do
			self.shineGradient.Offset = Vector2.new(-1, 0)
			UIKit.tween(self.shineGradient, 1.1, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine)
			task.wait(3)
		end
	end)

	return self
end

-- Texte "+123 XP" qui monte au-dessus de la barre.
function XPBar:_floatGain(amount: number)
	local text = label({
		Text = "+" .. Config.FormatNumber(amount) .. " XP",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5 + (math.random() - 0.5) * 0.3, 0, 0, 20),
		Size = UDim2.fromOffset(160, 26),
		TextColor3 = Color3.fromRGB(150, 255, 140),
		MaxTextSize = 22,
		ZIndex = 8,
		Parent = self.root,
	})
	UIKit.tween(text, 1.1, { Position = text.Position - UDim2.fromOffset(0, 36), TextTransparency = 1 })
	local s = text:FindFirstChild("TextStroke")
	if s then
		UIKit.tween(s, 1.1, { Transparency = 1 })
	end
	task.delay(1.2, function()
		text:Destroy()
	end)
end

function XPBar:update(stats)
	local previous = self.last
	self.last = stats

	local tier = Config.GetRebirthTier(stats.Rebirths or 0)
	local rebirths = stats.Rebirths or 0
	if rebirths > 0 then
		self.rankText.Text = string.format(
			"%s %s  •  renaissance %d/%d  •  gains x%.2f",
			tier.Icon,
			tier.Name,
			rebirths,
			Config.Rebirth.MaxRebirths,
			stats.RebirthMultiplier or 1
		)
		self.rankText.TextColor3 = tier.Color
		self.fillGradient.Color = ColorSequence.new(tier.Color, tier.Color2)
	else
		self.rankText.Text = ""
		self.fillGradient.Color = ColorSequence.new(Color3.fromRGB(130, 240, 100), Color3.fromRGB(50, 190, 255))
	end

	local isMax = stats.NextLevelXP == nil
	local progress = 1
	if isMax then
		self.xpText.Text = stats.CanRebirth and "NIVEAU MAX  •  ♻️ Renaissance dispo !" or "NIVEAU MAX !"
		self.percentText.Text = ""
		self.nextText.Text = "★"
	else
		local span = math.max(1, stats.NextLevelXP - stats.CurrentLevelXP)
		progress = math.clamp((stats.XP - stats.CurrentLevelXP) / span, 0, 1)
		self.xpText.Text = string.format(
			"%s / %s XP",
			Config.FormatNumber(stats.XP - stats.CurrentLevelXP),
			Config.FormatNumber(span)
		)
		self.percentText.Text = math.floor(progress * 100) .. " %"
		self.nextText.Text = tostring(stats.Level + 1)
	end

	-- Gain d'XP : petit texte flottant
	if previous and stats.XP > previous.XP then
		self:_floatGain(stats.XP - previous.XP)
	end

	self.targetProgress = progress
	local leveledUp = previous ~= nil and stats.Level > previous.Level
	if leveledUp then
		self.levelingUp = true
		-- 1) on finit de remplir la barre, 2) flash + pop du badge,
		-- 3) le nouveau niveau s'affiche et la barre repart de zéro.
		local fill = UIKit.tween(self.fill, 0.25, { Size = UDim2.fromScale(1, 1) })
		fill.Completed:Once(function()
			self.flash.BackgroundTransparency = 0
			UIKit.tween(self.flash, 0.5, { BackgroundTransparency = 1 })
			-- (self.last / targetProgress : d'autres gains ont pu arriver pendant l'animation)
			self.levelText.Text = tostring(self.last.Level)
			self.badgeScale.Scale = 1.5
			UIKit.tween(self.badgeScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
			self.fill.Size = UDim2.fromScale(0, 1)
			UIKit.tween(self.fill, 0.45, { Size = UDim2.fromScale(self.targetProgress, 1) })
			self.levelingUp = false
	self.targetProgress = 0
		end)
	else
		self.levelText.Text = tostring(stats.Level)
		if not self.levelingUp then
			UIKit.tween(self.fill, 0.4, { Size = UDim2.fromScale(progress, 1) }, Enum.EasingStyle.Quart)
		end
	end
end

return XPBar
