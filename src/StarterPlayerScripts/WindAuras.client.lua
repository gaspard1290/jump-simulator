--[[
	WindAuras.client.lua  (LocalScript)

	Affiche les auras du "Pack Auras Roblox" (spirales de vent) autour de
	TOUS les joueurs, en local. Le serveur (Modules/Auras.lua) indique
	l'aura portée avec l'attribut "EquippedWindAura" sur le Player
	("pearl", "zephyr"... ou "" = aucune). Chaque client dessine ensuite
	les spirales lui-même : fluide, et rien à envoyer sur le réseau.

	Économies : pas d'effet au-delà d'une certaine distance de la caméra,
	version allégée (moins de rubans) de loin, et 30 img/s pour les
	autres joueurs. workspace:SetAttribute("ReducedEffects", true) passe
	tout en version allégée.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local pack = ReplicatedStorage:WaitForChild("WindAuras")
local catalog = require(pack:WaitForChild("WindAuraCatalog"))
local wind = require(pack:WaitForChild("WindSpirals"))

local ATTRIBUTE = "EquippedWindAura"
local views = {}

local function clear(view)
	if view.effect then
		view.effect:destroy()
		view.effect = nil
	end
end

local function reconcile(player: Player, view, camera: Camera?, reduced: boolean)
	local model = player.Character
	local root = model and model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local torso = model and (model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")) :: BasePart?
	local choice = player:GetAttribute(ATTRIBUTE)
	local offer = if typeof(choice) == "string" then catalog.byKey[choice] else nil
	if not (offer and root and torso and model) then
		clear(view)
		return
	end

	-- Les distances grandissent avec le perso (la caméra recule quand il grossit).
	local scale = wind.scaleOf(root)
	local distance = if camera then (camera.CFrame.Position - root.Position).Magnitude else math.huge
	local limit = (if reduced then 65 else 100) * math.max(1, scale)
	local visible = distance < limit
		and torso.Transparency < 0.65
		and torso.LocalTransparencyModifier < 0.85
		and model:GetAttribute("IridescentAuraEnabled") ~= false
	if not visible then
		clear(view)
		return
	end

	local lite = reduced or distance > (if view.lite then 42 else 52) * math.max(1, scale)
	if view.effect and view.root == root and view.offer == offer and view.lite == lite then
		return
	end
	clear(view)
	view.root, view.offer, view.lite = root, offer, lite
	view.effect = wind.new(root, offer, lite, (player.UserId % 31) * 0.21)
	view.elapsed = 0
end

local function watch(player: Player)
	if views[player] then
		return
	end
	local view = { elapsed = 0, dirty = true }
	views[player] = view
	view.change = player:GetAttributeChangedSignal(ATTRIBUTE):Connect(function()
		view.dirty = true
	end)
	view.removing = player.CharacterRemoving:Connect(function()
		clear(view)
		view.dirty = true
	end)
end

Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end

Players.PlayerRemoving:Connect(function(player)
	local view = views[player]
	if view then
		clear(view)
		view.change:Disconnect()
		view.removing:Disconnect()
		views[player] = nil
	end
end)

local poll = 0
RunService.PreRender:Connect(function(dt)
	poll += dt
	local refresh = poll >= 0.12
	if refresh then
		poll = 0
	end
	local camera = workspace.CurrentCamera
	local reduced = workspace:GetAttribute("ReducedEffects") == true
	for player, view in views do
		if refresh or view.dirty then
			reconcile(player, view, camera, reduced)
			view.dirty = false
		end
		if view.effect and view.root.Parent then
			view.elapsed += dt
			local period = if view.lite then 1 / 24 elseif player ~= Players.LocalPlayer then 1 / 30 else 1 / 60
			if view.elapsed >= period then
				view.effect:update(view.elapsed)
				view.elapsed = 0
			end
		end
	end
end)
