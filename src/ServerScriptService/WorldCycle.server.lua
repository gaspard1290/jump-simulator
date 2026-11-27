--[[
	WorldCycle.server.lua  (Script serveur)

	Donne le "temps du monde" à tous les joueurs :
	  - l'heure de départ du cycle jour/nuit (attributs du Workspace)
	  - la météo actuelle : "Clear" ou "Rain", tirée au hasard

	Le serveur ne fait que publier ces attributs. Chaque client calcule
	l'heure lui-même (Environment.client.lua) avec
	workspace:GetServerTimeNow(), donc tout le monde voit le même ciel,
	sans envoyer l'heure sur le réseau 60 fois par seconde.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local DAY = Config.DayNight
local WEATHER = Config.Weather

workspace:SetAttribute("DayCycleStart", workspace:GetServerTimeNow())
workspace:SetAttribute("DayLength", DAY.DayLengthSeconds)
workspace:SetAttribute("StartClockTime", DAY.StartClockTime)
workspace:SetAttribute("Weather", "Clear")

local rng = Random.new()

task.spawn(function()
	while true do
		task.wait(rng:NextNumber(WEATHER.MinClearTime, WEATHER.MaxClearTime))
		if rng:NextNumber() < WEATHER.RainChance then
			workspace:SetAttribute("Weather", "Rain")
			print("[WorldCycle] Il commence à pleuvoir")
			task.wait(rng:NextNumber(WEATHER.MinRainTime, WEATHER.MaxRainTime))
			workspace:SetAttribute("Weather", "Clear")
			print("[WorldCycle] Fin de la pluie")
		end
	end
end)
