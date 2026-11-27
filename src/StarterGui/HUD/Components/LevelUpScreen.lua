--[[
	LevelUpScreen.lua  (ModuleScript client)

	Écran plein écran "NIVEAU X ATTEINT !" :
	  - fond assombri + rayons lumineux qui tournent
	  - titre qui "explose" à l'écran (UIScale + Back)
	  - sous-titre : nouvelle taille en % et zone débloquée
	  - pluie de confettis multicolores
	  - tout disparaît en fondu au bout de ~3,5 s

	Il vit dans son propre ScreenGui (IgnoreGuiInset = true pour couvrir
	tout l'écran, DisplayOrder élevé pour passer au-dessus du HUD).
	Si plusieurs niveaux arrivent d'un coup, ils sont joués à la suite.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local UIKit = require(script.Parent.UIKit)

local create, label = UIKit.create, UIKit.label
local C = UIKit.Colors

local LevelUpScreen = {}
LevelUpScreen.__index = LevelUpScreen

local CONFETTI_COUNT = 90
local DISPLAY_TIME = 3.2
local LEVEL_UP_SOUND_ID = ""

function LevelUpScreen.new()
	local self = setmetatable({}, LevelUpScreen)
	self.queue = {}
	self.playing = false

	self.gui = create("ScreenGui", {
		Name = "LevelUpScreen",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 50,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})

	-- Son de victoire optionnel : mets un ID audio de la Toolbox dans
	-- LEVEL_UP_SOUND_ID (ex : "rbxassetid://123456") pour l'activer.
	if LEVEL_UP_SOUND_ID ~= "" then
		self.sound = create("Sound", { SoundId = LEVEL_UP_SOUND_ID, Volume = 0.6, Parent = SoundService })
	end
	return self
end

function LevelUpScreen:play(level: number, scale: number)
	table.insert(self.queue, { level = level, scale = scale })
	if not self.playing then
		self:_next()
	end
end

function LevelUpScreen:_next()
	local item = table.remove(self.queue, 1)
	if not item then
		self.playing = false
		return
	end
	self.playing = true
	self:_show(item.level, item.scale)
	task.delay(DISPLAY_TIME + 0.7, function()
		self:_next()
	end)
end

function LevelUpScreen:_show(level: number, scale: number)
	if self.sound then
		self.sound:Play()
	end

	local root = create("Frame", {
		Name = "LevelUp",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(10, 8, 30),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = self.gui,
	})

	-- Fond assombri en fondu
	UIKit.tween(root, 0.3, { BackgroundTransparency = 0.45 })

	-----------------------------------------------------------------
	-- Rayons lumineux qui tournent derrière le titre
	-----------------------------------------------------------------
	local rays = create("Frame", {
		Name = "Rays",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(10, 10),
		BackgroundTransparency = 1,
		Parent = root,
	})
	for i = 0, 11 do
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(70, 1400),
			Rotation = i * 15,
			BackgroundColor3 = C.Gold,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			Parent = rays,
		}, {
			create("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Rotation = 90,
			}),
		})
	end
	UIKit.tween(rays, DISPLAY_TIME + 0.6, { Rotation = 60 }, Enum.EasingStyle.Linear)

	-----------------------------------------------------------------
	-- Titre + sous-titre
	-----------------------------------------------------------------
	local card = create("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.new(0.8, 0, 0, 220),
		BackgroundTransparency = 1,
		Parent = root,
	}, {
		create("UISizeConstraint", { MaxSize = Vector2.new(820, 220) }),
	})
	local cardScale = create("UIScale", { Scale = 0, Parent = card })

	label({
		Name = "Star",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(80, 60),
		Text = "⭐",
		StrokeThickness = 0,
		MaxTextSize = 60,
		Parent = card,
	})
	local title = label({
		Name = "Title",
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 0, 100),
		Text = "NIVEAU " .. level .. " ATTEINT !",
		TextColor3 = C.Gold,
		StrokeThickness = 5,
		MaxTextSize = 96,
		Parent = card,
	})
	create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 200)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 210, 50)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 130, 30)),
		}),
		Rotation = 90,
		Parent = title,
	})

	local sub = string.format("Tu grandis ! Taille %d %%", math.floor(scale * 100 + 0.5))
	local unlocked = nil
	for _, zone in Config.Zones do
		if zone.RequiredLevel == level then
			unlocked = zone
		end
	end
	label({
		Name = "Subtitle",
		Position = UDim2.fromOffset(0, 160),
		Size = UDim2.new(1, 0, 0, 34),
		Text = sub,
		MaxTextSize = 34,
		Parent = card,
	})
	if unlocked then
		label({
			Name = "Unlocked",
			Position = UDim2.fromOffset(0, 194),
			Size = UDim2.new(1, 0, 0, 28),
			Text = "🔓 " .. unlocked.Label .. " débloquée !",
			TextColor3 = unlocked.Color,
			MaxTextSize = 28,
			Parent = card,
		})
	end

	-- Entrée explosive
	local pop = UIKit.tween(cardScale, 0.35, { Scale = 1.15 }, Enum.EasingStyle.Back)
	pop.Completed:Once(function()
		UIKit.tween(cardScale, 0.2, { Scale = 1 }, Enum.EasingStyle.Quad)
	end)

	-----------------------------------------------------------------
	-- Confettis
	-----------------------------------------------------------------
	self:_confetti(root)

	-----------------------------------------------------------------
	-- Sortie
	-----------------------------------------------------------------
	task.delay(DISPLAY_TIME, function()
		UIKit.tween(cardScale, 0.5, { Scale = 0.6 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		UIKit.fadeOutAndDestroy(root, 0.55)
	end)
end

function LevelUpScreen:_confetti(parent: Frame)
	local rng = Random.new()
	for i = 1, CONFETTI_COUNT do
		local w = rng:NextInteger(8, 16)
		local piece = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- Départ juste au-dessus de l'écran, à une position X aléatoire
			Position = UDim2.new(rng:NextNumber(0, 1), 0, 0, -rng:NextInteger(10, 200)),
			Size = UDim2.fromOffset(w, w * rng:NextNumber(1.4, 2.2)),
			Rotation = rng:NextInteger(0, 360),
			BackgroundColor3 = UIKit.Festive[rng:NextInteger(1, #UIKit.Festive)],
			BorderSizePixel = 0,
			ZIndex = 5,
			Parent = parent,
		})
		if i % 3 == 0 then
			UIKit.round().Parent = piece -- quelques confettis ronds
		end
		local fall = rng:NextNumber(1.8, 3.2)
		task.delay(rng:NextNumber(0, 0.6), function()
			UIKit.tween(piece, fall, {
				Position = UDim2.new(piece.Position.X.Scale + rng:NextNumber(-0.15, 0.15), 0, 1.1, 0),
				Rotation = piece.Rotation + rng:NextInteger(-720, 720),
			}, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		end)
	end
end

return LevelUpScreen
