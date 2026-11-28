--[[
	HUDController.client.lua  (LocalScript dans StarterGui.HUD)

	Point d'entrée de toute l'interface. Chaque morceau est un
	ModuleScript dans HUD/Components :

	  UIKit          thème + fonctions utilitaires
	  StatsHud       pièces animées, niveau + barre, taille %, boosts  (haut gauche)
	  JumpPopup      "+X 💰" au centre après un saut + pièces volantes
	  LevelUpScreen  "NIVEAU X ATTEINT !" plein écran + confettis
	  XPBar          grande barre d'XP + niveau + rang de renaissance (bas centre, v3)
	  ShopMenu       LA boutique : Ressorts / Vitesse / Aimant / Cosmétiques (bas gauche, touche B)
	  EconomyBar     🎁 cadeau journalier + ♻️ rebirth               (à droite de la boutique)
	  Minimap        radar avec hub, 4 zones et joueurs               (bas droite)

	Ce script ne fait que brancher les RemoteEvents du serveur sur
	ces composants.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local screenGui = script.Parent :: ScreenGui
local Components = screenGui:WaitForChild("Components")

local StatsHud = require(Components:WaitForChild("StatsHud"))
local JumpPopup = require(Components:WaitForChild("JumpPopup"))
local LevelUpScreen = require(Components:WaitForChild("LevelUpScreen"))
local ShopMenu = require(Components:WaitForChild("ShopMenu"))
local Minimap = require(Components:WaitForChild("Minimap"))
local EconomyBar = require(Components:WaitForChild("EconomyBar"))
local XPBar = require(Components:WaitForChild("XPBar"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StatsUpdated: RemoteEvent = Remotes:WaitForChild("StatsUpdated")
local JumpRewarded: RemoteEvent = Remotes:WaitForChild("JumpRewarded")
local LevelUp: RemoteEvent = Remotes:WaitForChild("LevelUp")
local CoinCollected: RemoteEvent = Remotes:WaitForChild("CoinCollected")

---------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------

local hud = StatsHud.new(screenGui)
local popups = JumpPopup.new(screenGui, hud)
local levelUpScreen = LevelUpScreen.new()
local shop = ShopMenu.new(screenGui)
local minimap = Minimap.new(screenGui)
local economyBar = EconomyBar.new(screenGui)
local xpBar = XPBar.new(screenGui)

---------------------------------------------------------------------
-- Branchements serveur → interface
---------------------------------------------------------------------

StatsUpdated.OnClientEvent:Connect(function(stats)
	if typeof(stats) ~= "table" then
		return
	end
	hud:update(stats)
	shop:update(stats)
	minimap:update(stats)
	economyBar:update(stats)
	xpBar:update(stats)
end)

JumpRewarded.OnClientEvent:Connect(function(amount: number, height: number, _streak: number?, streakMult: number?)
	popups:show(amount, height, streakMult)
end)

CoinCollected.OnClientEvent:Connect(function(amount: number)
	popups:showPickup(amount)
end)

LevelUp.OnClientEvent:Connect(function(newLevel: number, scale: number)
	levelUpScreen:play(newLevel, scale)
end)

-- On demande nos stats au serveur au cas où on aurait raté le premier envoi.
StatsUpdated:FireServer()
