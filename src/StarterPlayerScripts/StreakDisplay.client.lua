--[[
	StreakDisplay.client.lua  (LocalScript)

	Affiche la série de sauts en cours sous la hauteur en direct :

	        🔥 SÉRIE 7   x2
	        [██████▒▒▒▒]      ← temps restant pour redécoller
	        encore 3 sauts → x3

	La barre se vide pendant Config.Streak.WindowSeconds quand le joueur
	est au sol, et se met en pause en l'air (le temps de vol ne compte pas,
	comme côté serveur). Le serveur reste seul juge du vrai multiplicateur :
	cet affichage ne fait que le montrer.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UIKit = require(Shared:WaitForChild("UIKit"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local JumpRewarded: RemoteEvent = Remotes:WaitForChild("JumpRewarded")

local player = Players.LocalPlayer
local WINDOW = Config.Streak.WindowSeconds

---------------------------------------------------------------------
-- Interface
---------------------------------------------------------------------

local gui = UIKit.screenGui("StreakGui", 1)

local container = UIKit.create("Frame", {
	Name = "Streak",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 115),
	Size = UDim2.fromOffset(300, 78),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = gui,
})

local title = UIKit.label({
	Name = "Title",
	Size = UDim2.new(1, 0, 0, 36),
	TextXAlignment = Enum.TextXAlignment.Center,
	Text = "",
	Parent = container,
})

local bar, fill = UIKit.progressBar({
	Name = "Timer",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 40),
	Size = UDim2.new(0.8, 0, 0, 10),
	Parent = container,
}, Color3.fromRGB(255, 150, 40))

local hint = UIKit.label({
	Name = "Hint",
	Position = UDim2.fromOffset(0, 54),
	Size = UDim2.new(1, 0, 0, 20),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = UIKit.MUTED,
	Text = "",
	Parent = container,
})

---------------------------------------------------------------------
-- État
---------------------------------------------------------------------

local streak = 0
local timeLeft = 0 -- secondes au sol restantes avant de perdre la série

-- Prochain palier à atteindre (nil si déjà au dernier).
local function nextTier(count: number)
	for _, t in Config.Streak.Tiers do
		if t.Count > count then
			return t
		end
	end
	return nil
end

local function render(mult: number)
	local _, tier = Config.GetStreakMultiplier(streak)
	local color = tier and tier.Color or Color3.new(1, 1, 1)

	if mult > 1 then
		title.Text = string.format("🔥 SÉRIE %d   x%s", streak, tostring(mult))
	else
		title.Text = string.format("🔥 SÉRIE %d", streak)
	end
	title.TextColor3 = color
	fill.BackgroundColor3 = color

	local nt = nextTier(streak)
	if nt then
		local missing = nt.Count - streak
		hint.Text = string.format("encore %d saut%s → x%s", missing, missing > 1 and "s" or "", tostring(nt.Mult))
	else
		hint.Text = "multiplicateur MAX !"
	end
end

-- Petit effet "pop" quand on passe un palier.
local function pop()
	title.Size = UDim2.new(1, 0, 0, 48)
	TweenService:Create(title, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = UDim2.new(1, 0, 0, 36) }):Play()
end

JumpRewarded.OnClientEvent:Connect(function(_reward: number, _height: number, newStreak: number?, mult: number?)
	if not newStreak then
		return
	end
	local _, oldTier = Config.GetStreakMultiplier(streak)
	streak = newStreak
	timeLeft = WINDOW
	local _, newTier = Config.GetStreakMultiplier(streak)

	-- On n'affiche rien pour un saut isolé : la série commence au 2e saut.
	container.Visible = streak >= 2
	render(mult or 1)
	if newTier and newTier ~= oldTier then
		pop()
	end
end)

-- La barre se vide uniquement au sol.
RunService.RenderStepped:Connect(function(dt)
	if streak == 0 then
		return
	end
	if not player:GetAttribute("Airborne") then
		timeLeft -= dt
	end
	fill.Size = UDim2.fromScale(math.clamp(timeLeft / WINDOW, 0, 1), 1)

	if timeLeft <= 0 then
		-- Série perdue
		if streak >= 2 then
			title.Text = "Série perdue…"
			title.TextColor3 = Color3.fromRGB(255, 110, 110)
			hint.Text = ""
			task.delay(1, function()
				if streak == 0 then
					container.Visible = false
				end
			end)
		end
		streak = 0
	end
end)

-- Mourir casse la série (comme côté serveur).
player.CharacterAdded:Connect(function()
	streak = 0
	container.Visible = false
end)
