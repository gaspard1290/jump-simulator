--[[
	CoinRain.server.lua  (Script serveur)

	PLUIE DE PIÈCES — toutes les 3 minutes, pendant 30 secondes.

	Des pièces physiques tombent du ciel sur toute la map (hub + les
	4 zones) et autour de chaque joueur, pour que personne ne soit
	oublié même en haut d'une spirale. On les ramasse en les touchant.

	Chaque pièce vaut quelques secondes du revenu normal du joueur
	(voir EventUtil.IncomeFor) : c'est donc aussi rentable au niveau 1
	qu'au niveau 20. Ce sont des pièces bonus : elles se dépensent en
	boutique mais ne donnent pas d'XP, comme les récompenses de défis.
]]

local Players = game:GetService("Players")

local EventUtil = require(script.Parent.EventUtil)

---------------------------------------------------------------------
-- Réglages
---------------------------------------------------------------------

local SETTINGS = {
	Interval = 180, -- une pluie toutes les 3 minutes (de début à début)
	Duration = 30, -- durée de la pluie en secondes

	MapRate = 8, -- pièces par seconde réparties sur toute la map
	PlayerRate = 2, -- pièces par seconde autour de chaque joueur
	PlayerRadius = 40, -- rayon autour du joueur
	CoinSeconds = 2, -- valeur d'une pièce, en secondes de revenu du joueur

	Color = Color3.fromRGB(110, 190, 255),
}

---------------------------------------------------------------------
-- Boucle
---------------------------------------------------------------------

EventUtil.WaitForMap()

local nextRain = os.clock() + SETTINGS.Interval
while true do
	task.wait(math.max(1, nextRain - os.clock()))
	nextRain = os.clock() + SETTINGS.Interval

	-- Pas de pluie sur un serveur vide.
	if #Players:GetPlayers() > 0 then
		EventUtil.Announce("🌧 PLUIE DE PIÈCES ! Ramassez-les !", SETTINGS.Color, { Duration = 5 })
		EventUtil.StartTimer("CoinRain", "🌧 Pluie de pièces", SETTINGS.Duration, SETTINGS.Color)

		local ok, err = pcall(EventUtil.RainCoins, {
			Duration = SETTINGS.Duration,
			MapRate = SETTINGS.MapRate,
			PlayerRate = SETTINGS.PlayerRate,
			PlayerRadius = SETTINGS.PlayerRadius,
			IncomeSeconds = SETTINGS.CoinSeconds,
		})
		if not ok then
			warn("[CoinRain] Erreur pendant la pluie :", err)
		end

		EventUtil.StopTimer("CoinRain")
		EventUtil.Announce("☀️ La pluie de pièces est terminée.", SETTINGS.Color, { Duration = 3, Chat = false })
	end
end
