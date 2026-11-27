--[[
	JumpPopup.lua  (ModuleScript client)

	Quand un saut rapporte des pièces :
	  1. un petit "+X 💰" apparaît un peu au-dessus du centre (effet "pop")
	  2. il monte vite et disparaît en fondu (~0,8 s en tout)
	  3. une à trois petites pièces s'envolent vers le compteur

	Volontairement discret : on saute toutes les secondes, le texte ne
	doit pas cacher le jeu. Plus le saut est haut, plus il est coloré :
	  < 15 studs  : blanc/or
	  15 - 60     : "SUPER SAUT !" orange
	  > 60        : "MÉGA SAUT !" violet/rose
]]

local UIKit = require(script.Parent.UIKit)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local create, label = UIKit.create, UIKit.label
local C = UIKit.Colors

local JumpPopup = {}
JumpPopup.__index = JumpPopup

-- Nombre max de popups affichés en même temps (évite d'encombrer l'écran).
local MAX_ACTIVE = 3

function JumpPopup.new(screenGui: ScreenGui, statsHud)
	local self = setmetatable({}, JumpPopup)
	self.statsHud = statsHud
	self.active = {}

	-- Calque dédié, au-dessus du HUD mais sous les menus.
	self.layer = create("Frame", {
		Name = "JumpPopups",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 20,
		Parent = screenGui,
	})
	return self
end

local function tierFor(height: number)
	if height >= 60 then
		return { Title = "MÉGA SAUT !", Color = Color3.fromRGB(255, 110, 230), Size = 1.15, Coins = 3 }
	elseif height >= 15 then
		return { Title = "SUPER SAUT !", Color = Color3.fromRGB(255, 160, 40), Size = 1.05, Coins = 2 }
	end
	return { Title = nil, Color = C.Gold, Size = 1, Coins = 1 }
end

function JumpPopup:show(amount: number, height: number, streakMult: number?)
	-- On retire le plus ancien popup si trop sont affichés.
	if #self.active >= MAX_ACTIVE then
		local oldest = table.remove(self.active, 1)
		if oldest and oldest.Parent then
			oldest:Destroy()
		end
	end

	local tier = tierFor(height)

	local holder = create("Frame", {
		Name = "Popup",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, math.random(-30, 30), 0.3, math.random(-8, 8)),
		Size = UDim2.fromOffset(170, 52),
		BackgroundTransparency = 1,
		Rotation = math.random(-3, 3),
		Parent = self.layer,
	})
	table.insert(self.active, holder)
	local scale = create("UIScale", { Scale = 0, Parent = holder })

	local amountLabel = label({
		Name = "Amount",
		Size = UDim2.new(1, 0, 0.62, 0),
		Position = UDim2.fromScale(0, tier.Title and 0.3 or 0.15),
		Text = "+" .. Config.FormatNumber(amount) .. " 💰",
		TextColor3 = tier.Color,
		StrokeThickness = 2,
		MaxTextSize = 26,
		Parent = holder,
	})
	create("UIGradient", {
		Color = ColorSequence.new(C.White, tier.Color),
		Rotation = 90,
		Parent = amountLabel,
	})

	if tier.Title then
		label({
			Name = "Title",
			Size = UDim2.new(1, 0, 0.3, 0),
			Text = tier.Title,
			TextColor3 = C.White,
			StrokeThickness = 2,
			MaxTextSize = 14,
			Parent = holder,
		})
	end
	label({
		Name = "Height",
		Size = UDim2.new(1, 0, 0.18, 0),
		Position = UDim2.fromScale(0, tier.Title and 0.9 or 0.78),
		-- Bonus de série (voir StreakDisplay.client.lua)
		Text = string.format("%.1f studs", height)
			.. (if streakMult and streakMult > 1 then "  🔥x" .. tostring(streakMult) else ""),
		TextColor3 = C.TextSoft,
		MaxTextSize = 12,
		Parent = holder,
	})

	-- 1) Pop rapide : 0 → un peu plus grand → taille normale
	local pop = UIKit.tween(scale, 0.12, { Scale = tier.Size * 1.12 }, Enum.EasingStyle.Quad)
	pop.Completed:Once(function()
		UIKit.tween(scale, 0.1, { Scale = tier.Size }, Enum.EasingStyle.Back)
	end)

	-- 2) Montée rapide + fondu
	task.delay(0.3, function()
		if not holder.Parent then
			return
		end
		UIKit.tween(holder, 0.5, { Position = holder.Position - UDim2.fromOffset(0, 40) }, Enum.EasingStyle.Sine)
		UIKit.fadeOutAndDestroy(holder, 0.5)
		task.delay(0.55, function()
			local i = table.find(self.active, holder)
			if i then
				table.remove(self.active, i)
			end
		end)
	end)

	-- 3) Pièces volantes vers le compteur
	self:_flyCoins(tier.Coins, holder)
end

-- Pièce ramassée au sol (Aimant) : petit "+X" discret qui s'envole.
function JumpPopup:showPickup(amount: number)
	local popup = label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, math.random(-120, 120), 0.56, 0),
		Size = UDim2.fromOffset(110, 22),
		Text = "+" .. Config.FormatNumber(amount) .. " 🪙",
		TextColor3 = C.Gold,
		MaxTextSize = 18,
		Parent = self.layer,
	})
	local scale = create("UIScale", { Scale = 0.5, Parent = popup })
	UIKit.tween(scale, 0.15, { Scale = 1 }, Enum.EasingStyle.Back)
	UIKit.tween(popup, 0.6, { Position = popup.Position - UDim2.fromOffset(0, 35) })
	UIKit.fadeOutAndDestroy(popup, 0.6)
	self:_flyCoins(1, popup)
end

function JumpPopup:_flyCoins(count: number, from: Frame)
	if not self.statsHud then
		return
	end
	local start = from.AbsolutePosition + from.AbsoluteSize / 2
	local target = self.statsHud:getCoinTarget()
	local layerOrigin = self.layer.AbsolutePosition

	for i = 1, count do
		task.delay(0.1 + i * 0.05, function()
			local coin = label({
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(18, 18),
				Position = UDim2.fromOffset(
					start.X - layerOrigin.X + math.random(-25, 25),
					start.Y - layerOrigin.Y + math.random(-10, 10)
				),
				Text = "💰",
				StrokeThickness = 0,
				ZIndex = 25,
				Parent = self.layer,
			})
			local flight = UIKit.tween(coin, 0.45, {
				Position = UDim2.fromOffset(target.X - layerOrigin.X, target.Y - layerOrigin.Y),
				Size = UDim2.fromOffset(12, 12),
				Rotation = math.random(-180, 180),
			}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			flight.Completed:Once(function()
				coin:Destroy()
				self.statsHud:bumpCoins()
			end)
		end)
	end
end

return JumpPopup
