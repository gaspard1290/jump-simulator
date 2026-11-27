--[[
	SizeGates.client.lua  (LocalScript)

	Barrières des Parcours de géants (tag "SizeGate", attribut
	RequiredScale, construites par Modules/Map/SizeCourses.lua).

	Côté serveur, la barrière est solide pour tout le monde. Ce script la
	rend traversable POUR CE JOUEUR SEULEMENT si son personnage est assez
	grand. Ça marche parce que Roblox calcule la physique du personnage
	sur l'appareil du joueur : un CanCollide changé en local suffit.

	  trop petit  : barrière rouge, "🔒 Taille x2.50 requise (toi : x1.60)"
	  assez grand : barrière verte presque invisible, "✔ Tu es assez grand !"
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local player = Players.LocalPlayer

local LOCKED_COLOR = Color3.fromRGB(255, 80, 80)
local OPEN_COLOR = Color3.fromRGB(90, 255, 120)

local function currentScale(): number
	local character = player.Character
	if not character then
		return 1
	end
	-- Attribut posé par CharacterScaler (serveur), sinon la vraie échelle.
	return character:GetAttribute("Scale") or character:GetScale()
end

local function refreshGate(gate: BasePart)
	local required = gate:GetAttribute("RequiredScale") or 1
	local scale = currentScale()
	local open = scale >= required - 0.001

	gate.CanCollide = not open
	gate.Color = open and OPEN_COLOR or LOCKED_COLOR
	gate.Transparency = open and 0.85 or 0.3

	local gui = gate:FindFirstChild("GateLabel")
	local textLabel = gui and gui:FindFirstChildOfClass("TextLabel")
	if textLabel then
		if open then
			textLabel.Text = "✔ Tu es assez grand !"
			textLabel.TextColor3 = OPEN_COLOR
		else
			textLabel.Text = string.format(
				"🔒 Taille x%.2f requise (niveau %d)\nToi : x%.2f",
				required,
				gate:GetAttribute("RequiredLevel") or 1,
				scale
			)
			textLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
		end
	end
end

local function refreshAll()
	for _, gate in CollectionService:GetTagged("SizeGate") do
		if gate:IsA("BasePart") then
			refreshGate(gate)
		end
	end
end

CollectionService:GetInstanceAddedSignal("SizeGate"):Connect(function(gate)
	if gate:IsA("BasePart") then
		refreshGate(gate)
	end
end)

local function onCharacter(character: Model)
	character:GetAttributeChangedSignal("Scale"):Connect(refreshAll)
	refreshAll()
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	onCharacter(player.Character)
end

-- Filet de sécurité (ex : taille changée sans attribut) : petit rafraîchissement régulier.
task.spawn(function()
	while true do
		task.wait(2)
		refreshAll()
	end
end)
