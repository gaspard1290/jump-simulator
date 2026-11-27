--[[
	CoinVisuals.client.lua  (LocalScript)

	Effets visuels des pièces à ramasser (créées par CoinSpawner) :
	  - elles tournent sur elles-mêmes
	  - celles d'une zone pas encore débloquée sont grises pour ce joueur
	Le serveur reste seul juge de la collecte : ceci n'est que de l'affichage.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local LOCKED_COLOR = Color3.fromRGB(110, 110, 115)

local coinsFolder = workspace:WaitForChild("Coins")
local originalColors: { [BasePart]: Color3 } = {}

local function getLevel(): number
	local stats = player:FindFirstChild("leaderstats")
	local level = stats and stats:FindFirstChild("Niveau")
	return level and (level :: IntValue).Value or 1
end

local function refreshColors()
	local level = getLevel()
	for _, coin in coinsFolder:GetChildren() do
		if coin:IsA("BasePart") then
			originalColors[coin] = originalColors[coin] or coin.Color
			local unlocked = level >= (coin:GetAttribute("RequiredLevel") or 1)
			coin.Color = unlocked and originalColors[coin] or LOCKED_COLOR
		end
	end
end

-- Rotation locale, seulement autour de l'axe vertical.
local angle = 0
RunService.RenderStepped:Connect(function(dt)
	angle = (angle + dt * 3) % (math.pi * 2)
	local spin = CFrame.Angles(0, angle, 0) * CFrame.Angles(0, 0, math.rad(90))
	for _, coin in coinsFolder:GetChildren() do
		if coin:IsA("BasePart") and coin.Transparency == 0 then
			coin.CFrame = CFrame.new(coin.Position) * spin
		end
	end
end)

task.spawn(function()
	local stats = player:WaitForChild("leaderstats")
	local level = stats:WaitForChild("Niveau") :: IntValue
	level.Changed:Connect(refreshColors)
	refreshColors()
end)
coinsFolder.ChildAdded:Connect(refreshColors)
