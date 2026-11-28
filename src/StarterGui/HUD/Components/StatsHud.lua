--[[
	StatsHud.lua  (ModuleScript client)

	HUD principal, en haut à gauche :

	  ┌───────────────────────┐
	  │ 💰  12 480            │  ← compteur animé (tween)
	  ├───────────────────────┤
	  │ ⭐ NIVEAU 3      → 4  │
	  │ [██████▒▒▒▒] 62 %     │  ← progression vers le niveau suivant
	  ├───────────────────────┤
	  │ 📏 Taille 150 %       │
	  │ 🏆 Record 48 studs    │
	  └───────────────────────┘
	  [♻️ 2  •  gains x1.56]    ← rebirths (si au moins 1)

	Plus la hauteur du saut en direct, en haut au centre.

	v3 : la carte niveau + barre est masquée (SHOW_LEVEL_CARD), la grande
	barre XPBar en bas au centre la remplace. La pastille des rebirths
	affiche le rang (Config.RebirthTiers) dans sa couleur.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local UIKit = require(script.Parent.UIKit)

local create, label, corner, stroke = UIKit.create, UIKit.label, UIKit.corner, UIKit.stroke
local C = UIKit.Colors

local StatsHud = {}
StatsHud.__index = StatsHud

local WIDTH = 250
-- v3 : la barre d'XP est maintenant en bas au centre (XPBar.lua).
local SHOW_LEVEL_CARD = false

function StatsHud.new(screenGui: ScreenGui)
	local self = setmetatable({}, StatsHud)
	self.lastStats = nil

	local root = create("Frame", {
		Name = "StatsHud",
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, {
		create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	self.root = root

	-----------------------------------------------------------------
	-- Pièces
	-----------------------------------------------------------------
	local coinPill = create("Frame", {
		Name = "Coins",
		Size = UDim2.new(1, 0, 0, 54),
		BackgroundColor3 = C.Gold,
		LayoutOrder = 1,
		Parent = root,
	}, {
		UIKit.round(),
		stroke(C.White, 3),
		UIKit.gradient(Color3.fromRGB(255, 235, 110), Color3.fromRGB(240, 160, 20)),
	})
	self.coinScale = create("UIScale", { Parent = coinPill })
	local coinIcon = create("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 5, 0.5, 0),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = Color3.fromRGB(255, 250, 220),
		Parent = coinPill,
	}, { UIKit.round(), stroke(C.GoldDark, 2) })
	label({ Text = "💰", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), StrokeThickness = 0, Parent = coinIcon })
	self.coinText = label({
		Name = "Amount",
		Position = UDim2.fromOffset(58, 6),
		Size = UDim2.new(1, -72, 1, -12),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "0",
		StrokeThickness = 2.5,
		MaxTextSize = 40,
		Parent = coinPill,
	})
	self.coinIcon = coinIcon

	-- Le compteur affiché suit une NumberValue que l'on tweene :
	-- il "défile" jusqu'à la nouvelle valeur au lieu de sauter.
	self.coinValue = create("NumberValue", { Value = 0 })
	self.coinValue.Changed:Connect(function(v)
		self.coinText.Text = Config.FormatNumber(v)
	end)

	-----------------------------------------------------------------
	-- Niveau + barre de progression
	-----------------------------------------------------------------
	local levelCard = create("Frame", {
		Name = "Level",
		Size = UDim2.new(1, 0, 0, 74),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.15,
		LayoutOrder = 2,
		Visible = SHOW_LEVEL_CARD,
		Parent = root,
	}, { corner(14), stroke(C.White, 2, 0.3) })
	self.levelScale = create("UIScale", { Parent = levelCard })

	self.levelText = label({
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(0.7, -12, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "⭐ NIVEAU 1",
		TextColor3 = C.Gold,
		Parent = levelCard,
	})
	self.nextLevelText = label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.new(0.3, 0, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.TextSoft,
		Text = "→ 2",
		Parent = levelCard,
	})

	local bar = create("Frame", {
		Name = "ProgressBar",
		Position = UDim2.new(0, 12, 0, 40),
		Size = UDim2.new(1, -24, 0, 24),
		BackgroundColor3 = Color3.fromRGB(15, 16, 26),
		ClipsDescendants = true,
		Parent = levelCard,
	}, { UIKit.round(), stroke(C.Black, 2, 0.4) })
	self.barFill = create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = C.Green,
		Parent = bar,
	}, {
		UIKit.round(),
		UIKit.gradient(Color3.fromRGB(130, 240, 100), Color3.fromRGB(50, 190, 255), 0),
	})
	-- Reflet brillant sur la moitié haute de la barre
	create("Frame", {
		Size = UDim2.new(1, 0, 0.45, 0),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		Parent = self.barFill,
	}, { UIKit.round() })
	self.barText = label({
		Size = UDim2.new(1, -8, 1, -4),
		Position = UDim2.fromOffset(4, 2),
		Text = "0 / 100 XP",
		ZIndex = 3,
		MaxTextSize = 18,
		Parent = bar,
	})

	-----------------------------------------------------------------
	-- Taille + record
	-----------------------------------------------------------------
	local sizeCard = create("Frame", {
		Name = "Size",
		Size = UDim2.new(1, 0, 0, 62),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.15,
		LayoutOrder = 3,
		Parent = root,
	}, { corner(14), stroke(C.White, 2, 0.3) })
	self.sizeScale = create("UIScale", { Parent = sizeCard })
	self.sizeText = label({
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "📏 Taille 100 %",
		Parent = sizeCard,
	})
	self.bestText = label({
		Position = UDim2.fromOffset(12, 34),
		Size = UDim2.new(1, -24, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.TextSoft,
		Text = "🏆 Record 0 studs",
		Parent = sizeCard,
	})

	-----------------------------------------------------------------
	-- Rebirths (affiché après la première renaissance)
	-----------------------------------------------------------------
	self.rebirthPill = create("Frame", {
		Name = "Rebirths",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Color3.fromRGB(150, 70, 240),
		LayoutOrder = 4,
		Visible = false,
		Parent = root,
	}, { UIKit.round(), stroke(C.White, 2) })
	self.rebirthText = label({
		Size = UDim2.new(1, -16, 1, -8),
		Position = UDim2.fromOffset(8, 4),
		MaxTextSize = 22,
		Parent = self.rebirthPill,
	})

	-----------------------------------------------------------------
	-- Hauteur en direct (haut, centre)
	-----------------------------------------------------------------
	local heightLabel = label({
		Name = "LiveHeight",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.fromOffset(340, 52),
		Text = "",
		StrokeThickness = 3,
		Parent = screenGui,
	})
	local player = Players.LocalPlayer
	player:GetAttributeChangedSignal("CurrentJumpHeight"):Connect(function()
		local h = player:GetAttribute("CurrentJumpHeight") or 0
		if h >= 1 then
			heightLabel.Text = string.format("↑ %.1f studs", h)
			heightLabel.TextColor3 = h >= Config.MinJumpHeight and C.Gold or C.White
		else
			heightLabel.Text = ""
		end
	end)

	return self
end

---------------------------------------------------------------------
-- Effets
---------------------------------------------------------------------

local function pulse(scale: UIScale, amount: number)
	scale.Scale = amount
	UIKit.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- Petit rebond du compteur (appelé quand une pièce "arrive").
function StatsHud:bumpCoins()
	pulse(self.coinScale, 1.12)
end

-- Position écran (pixels) de l'icône pièce, cible des pièces volantes.
function StatsHud:getCoinTarget(): Vector2
	local icon = self.coinIcon
	return icon.AbsolutePosition + icon.AbsoluteSize / 2
end

---------------------------------------------------------------------
-- Mise à jour à partir des stats envoyées par le serveur
---------------------------------------------------------------------

function StatsHud:update(stats)
	local previous = self.lastStats
	self.lastStats = stats

	-- Pièces : le compteur défile jusqu'à la nouvelle valeur.
	if previous == nil then
		self.coinValue.Value = stats.Coins
		self.coinText.Text = Config.FormatNumber(stats.Coins)
	else
		local diff = math.abs(stats.Coins - self.coinValue.Value)
		local duration = math.clamp(0.25 + diff / 2000, 0.35, 1.2)
		UIKit.tween(self.coinValue, duration, { Value = stats.Coins }, Enum.EasingStyle.Quart)
		if stats.Coins < previous.Coins then
			-- Dépense : petit flash rouge
			self.coinText.TextColor3 = Color3.fromRGB(255, 120, 120)
			UIKit.tween(self.coinText, 0.6, { TextColor3 = C.White })
		end
	end

	-- Niveau
	local isMax = stats.NextLevelXP == nil
	self.levelText.Text = "⭐ NIVEAU " .. stats.Level
	self.nextLevelText.Text = isMax and "MAX" or ("→ " .. (stats.Level + 1))

	local progress = 1
	if not isMax then
		local span = stats.NextLevelXP - stats.CurrentLevelXP
		progress = math.clamp((stats.XP - stats.CurrentLevelXP) / span, 0, 1)
		self.barText.Text = string.format(
			"%s / %s XP  •  %d %%",
			Config.FormatNumber(stats.XP),
			Config.FormatNumber(stats.NextLevelXP),
			math.floor(progress * 100)
		)
	else
		self.barText.Text = "NIVEAU MAX !"
	end

	local leveledUp = previous ~= nil and stats.Level > previous.Level
	if leveledUp then
		-- La barre se remplit jusqu'au bout, puis repart de zéro.
		pulse(self.levelScale, 1.15)
		local fill = UIKit.tween(self.barFill, 0.25, { Size = UDim2.fromScale(1, 1) })
		fill.Completed:Once(function()
			self.barFill.Size = UDim2.fromScale(0, 1)
			UIKit.tween(self.barFill, 0.45, { Size = UDim2.fromScale(progress, 1) })
		end)
	else
		UIKit.tween(self.barFill, 0.4, { Size = UDim2.fromScale(progress, 1) })
	end

	-- Taille en %
	local percent = math.floor(stats.Scale * 100 + 0.5)
	self.sizeText.Text = "📏 Taille " .. percent .. " %"
	if previous and stats.Scale > previous.Scale then
		pulse(self.sizeScale, 1.2)
		self.sizeText.TextColor3 = C.Green
		UIKit.tween(self.sizeText, 1.5, { TextColor3 = C.White })
	end
	self.bestText.Text = string.format("🏆 Record %.0f studs", stats.BestJump)

	-- Rebirths
	local rebirths = stats.Rebirths or 0
	self.rebirthPill.Visible = rebirths > 0
	local tier = Config.GetRebirthTier(rebirths)
	self.rebirthPill.BackgroundColor3 = tier.Color
	self.rebirthText.Text = string.format(
		"%s %s  •  ♻️ %d/%d  •  x%.2f",
		tier.Icon,
		tier.Name,
		rebirths,
		Config.Rebirth.MaxRebirths,
		stats.RebirthMultiplier or 1
	)
end

return StatsHud
