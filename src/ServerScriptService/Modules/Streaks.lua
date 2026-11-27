--[[
	Streaks.lua  (ModuleScript serveur)

	Séries de sauts : enchaîner les sauts rapporte un multiplicateur
	(x1.5, x2, x3...). Paliers et fenêtre réglables dans Config.Streak.

	Règle : la série continue si le joueur REDÉCOLLE moins de
	Config.Streak.WindowSeconds après son atterrissage précédent.
	Le serveur ne voit que les atterrissages (JumpCompleted), donc :

	    temps au sol = (atterrissage actuel - atterrissage précédent) - temps en l'air

	Le temps en l'air est envoyé par le client, mais plafonné par la
	physique : un saut de h studs ne peut pas durer plus de
	2 * sqrt(2h / g) secondes (montée + descente), plus une marge.
	Un exploit ne peut donc pas "étirer" ses sauts pour garder sa série.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Streaks = {}

-- Marge ajoutée au temps de vol maximal (latence, atterrissage plus bas
-- que le décollage, pads qui donnent une vitesse initiale...).
local AIRTIME_MARGIN = 0.75

type StreakState = {
	count: number,
	lastLanding: number,
}

local states: { [Player]: StreakState } = {}

-- Temps de vol maximal plausible pour un saut de `height` studs.
local function maxAirTime(height: number): number
	local g = workspace.Gravity
	return 2 * math.sqrt(2 * math.max(height, 0) / g) + AIRTIME_MARGIN
end

--[[
	À appeler à chaque saut validé par le serveur.
	Renvoie (série, multiplicateur, palier).
]]
function Streaks.RegisterJump(player: Player, height: number, reportedAirTime: any): (number, number, any)
	local now = os.clock()
	local state = states[player]

	-- Temps en l'air : valeur client, mais bornée par la physique.
	local airTime = 0
	if typeof(reportedAirTime) == "number" and reportedAirTime == reportedAirTime then
		airTime = math.clamp(reportedAirTime, 0, maxAirTime(height))
	end

	if state then
		local groundTime = (now - state.lastLanding) - airTime
		if groundTime <= Config.Streak.WindowSeconds then
			state.count += 1
		else
			state.count = 1
		end
		state.lastLanding = now
	else
		state = { count = 1, lastLanding = now }
		states[player] = state
	end

	local mult, tier = Config.GetStreakMultiplier(state.count)
	return state.count, mult, tier
end

-- Série actuelle (0 si cassée depuis trop longtemps).
function Streaks.Get(player: Player): number
	local state = states[player]
	if not state then
		return 0
	end
	-- Une fois la fenêtre dépassée de beaucoup (plus qu'un très gros saut),
	-- on considère la série comme perdue pour l'affichage.
	if os.clock() - state.lastLanding > Config.Streak.WindowSeconds + maxAirTime(Config.MaxCreditedHeight) then
		return 0
	end
	return state.count
end

function Streaks.Reset(player: Player)
	states[player] = nil
end

return Streaks
