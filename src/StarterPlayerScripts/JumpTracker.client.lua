--[[
	JumpTracker.client.lua  (LocalScript)

	Mesure la hauteur de chaque saut du joueur local :
	  - tant que le perso touche le sol, on retient sa hauteur (takeoff)
	  - dès qu'il est en l'air, on suit le point le plus haut (peak)
	  - à l'atterrissage : hauteur = peak - takeoff, envoyée au serveur

	Le serveur revérifie avec ses propres mesures (voir GameServer),
	ce script sert surtout à savoir QUAND un saut est terminé.

	Il publie aussi la hauteur en direct dans l'attribut
	"CurrentJumpHeight" du joueur, lu par le HUD, et l'attribut
	"Airborne" (true en l'air) lu par l'affichage des séries.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local JumpCompleted: RemoteEvent = Remotes:WaitForChild("JumpCompleted")

local player = Players.LocalPlayer

local connection: RBXScriptConnection? = nil

local function track(character: Model)
	if connection then
		connection:Disconnect()
		connection = nil
	end

	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart

	local airborne = false
	local groundY = root.Position.Y
	local takeoffY = groundY
	local peakY = groundY
	local airTime = 0

	connection = RunService.Heartbeat:Connect(function(dt)
		if humanoid.Health <= 0 then
			return
		end
		local y = root.Position.Y
		local onGround = humanoid.FloorMaterial ~= Enum.Material.Air

		if onGround then
			if airborne then
				-- Atterrissage : on calcule la hauteur du saut.
				airborne = false
				local height = peakY - takeoffY
				-- airTime > 0.15 évite de compter les micro-rebonds sur les bords
				if height >= Config.MinJumpHeight and airTime > 0.15 then
					-- On envoie aussi le temps passé en l'air : le serveur s'en sert
					-- pour les séries (le temps de vol ne compte pas comme "au sol").
					JumpCompleted:FireServer(height, airTime)
				end
				player:SetAttribute("CurrentJumpHeight", 0)
				player:SetAttribute("Airborne", false)
			end
			groundY = y
		else
			if not airborne then
				-- Décollage
				airborne = true
				takeoffY = groundY
				peakY = y
				airTime = 0
				player:SetAttribute("Airborne", true)
			end
			airTime += dt
			peakY = math.max(peakY, y)
			player:SetAttribute("CurrentJumpHeight", math.max(0, y - takeoffY))
		end
	end)
end

player.CharacterAdded:Connect(track)
if player.Character then
	task.spawn(track, player.Character)
end
