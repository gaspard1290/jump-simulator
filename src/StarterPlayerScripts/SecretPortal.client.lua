--[[
	SecretPortal.client.lua  (LocalScript)

	Gère l'entrée de la zone secrète (Grotte de Cristal) :
	  - les barrières taguées "LevelBarrier" deviennent traversables et
	    invisibles quand le joueur a le niveau requis (attribut
	    RequiredLevel). Le joueur contrôle la physique de son personnage,
	    donc désactiver la collision localement suffit pour passer.
	  - message "Zone secrète découverte !" la première fois qu'on entre
	  - message si le serveur nous renvoie dehors (niveau trop bas)

	La vraie protection est côté serveur (Modules/Map/SecretZone.lua) :
	un exploit qui supprime la barrière se fait quand même renvoyer.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)

local player = Players.LocalPlayer
local SECRET = Config.SecretZone
local CENTER = SECRET.Direction * SECRET.Distance

local function getLevel(): number
	local stats = player:FindFirstChild("leaderstats")
	local level = stats and stats:FindFirstChild("Niveau")
	return level and (level :: IntValue).Value or 1
end

---------------------------------------------------------------------
-- Barrières
---------------------------------------------------------------------

local function refreshBarrier(barrier: Instance)
	if not barrier:IsA("BasePart") then
		return
	end
	local unlocked = getLevel() >= (barrier:GetAttribute("RequiredLevel") or 1)
	barrier.CanCollide = not unlocked
	barrier.Transparency = unlocked and 1 or 0
	local label = barrier:FindFirstChild("LockLabel")
	if label and label:IsA("BillboardGui") then
		label.Enabled = not unlocked
	end
end

local function refreshAll()
	for _, barrier in CollectionService:GetTagged("LevelBarrier") do
		refreshBarrier(barrier)
	end
end

CollectionService:GetInstanceAddedSignal("LevelBarrier"):Connect(refreshBarrier)
refreshAll()

task.spawn(function()
	local stats = player:WaitForChild("leaderstats")
	local level = stats:WaitForChild("Niveau") :: IntValue
	level.Changed:Connect(refreshAll)
	refreshAll()
end)

---------------------------------------------------------------------
-- Messages à l'écran
---------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "SecretZoneMessages"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function showMessage(title: string, subtitle: string, color: Color3)
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.fromScale(0.5, 0.16)
	frame.Size = UDim2.fromOffset(460, 90)
	frame.BackgroundTransparency = 1
	frame.Parent = gui

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, 0, 0.6, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.TextScaled = true
	titleLabel.Text = title
	titleLabel.TextColor3 = color
	titleLabel.TextStrokeTransparency = 0.2
	titleLabel.TextTransparency = 1
	titleLabel.Parent = frame

	local subLabel = titleLabel:Clone()
	subLabel.Position = UDim2.fromScale(0, 0.62)
	subLabel.Size = UDim2.new(1, 0, 0.38, 0)
	subLabel.Text = subtitle
	subLabel.TextColor3 = Color3.new(1, 1, 1)
	subLabel.Parent = frame

	local fadeIn = TweenInfo.new(0.4)
	for _, label in { titleLabel, subLabel } do
		TweenService:Create(label, fadeIn, { TextTransparency = 0 }):Play()
	end
	task.delay(3.5, function()
		for _, label in { titleLabel, subLabel } do
			TweenService:Create(label, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		task.wait(0.9)
		frame:Destroy()
	end)
end

-- Découverte de la zone (une fois par partie)
local discovered = false
task.spawn(function()
	while not discovered do
		task.wait(0.5)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local flat = Vector3.new(root.Position.X - CENTER.X, 0, root.Position.Z - CENTER.Z)
			if flat.Magnitude < SECRET.Radius - 2 and getLevel() >= SECRET.RequiredLevel then
				discovered = true
				showMessage("✨ Zone secrète découverte ! ✨", SECRET.Label .. " • pads " .. SECRET.PadBoost, SECRET.Color)
			end
		end
	end
end)

-- Renvoyé dehors par le serveur
player:GetAttributeChangedSignal("SecretKicked"):Connect(function()
	showMessage(
		"🔒 " .. SECRET.Label,
		"Reviens quand tu seras niveau " .. SECRET.RequiredLevel .. " !",
		Color3.fromRGB(255, 110, 110)
	)
end)
