--[[
	BossCombatConfig.lua  (ModuleScript partagé)

	Réglages du combat contre TOUS les boss (Roi des Nuages, Dragon,
	Démon, Golem). Lu par le serveur (Events/BossCombat.lua) et par le
	client (BossHUD.client.lua, pour afficher ta puissance).

	Fichier séparé de Config.lua exprès : on peut rééquilibrer les boss
	sans toucher à l'économie.
]]

local BossCombatConfig = {}

---------------------------------------------------------------------
-- Puissance du joueur : multiplie TOUS ses dégâts sur les boss
---------------------------------------------------------------------
-- Puissance = (1 + (niveau - 1) x LevelBonus) x (1 + rebirths x RebirthBonus)
--   niveau 1,  0 rebirth   -> x1
--   niveau 10, 0 rebirth   -> x1.45
--   niveau 30, 0 rebirth   -> x2.45
--   niveau 20, 3 rebirths  -> x3.68
--   niveau 30, 10 rebirths -> x10
BossCombatConfig.Power = {
	LevelBonus = 0.05,
	RebirthBonus = 0.3082, -- réglé pour que niveau 30 + 10 rebirths = x10 pile
	Max = 50, -- plafond de sécurité
}

function BossCombatConfig.GetPower(level: number, rebirths: number): number
	local p = BossCombatConfig.Power
	local power = (1 + (math.max(1, level or 1) - 1) * p.LevelBonus) * (1 + math.max(0, rebirths or 0) * p.RebirthBonus)
	return math.min(p.Max, power)
end

-- Les PV du boss grossissent avec la puissance MOYENNE des joueurs présents,
-- mais moins vite que les dégâts : être fort fait quand même gagner du temps.
-- 0 = PV fixes (les forts tuent le boss en quelques coups), 1 = aucun avantage.
BossCombatConfig.HPScaleWithPower = 0.55

---------------------------------------------------------------------
-- Coups
---------------------------------------------------------------------

BossCombatConfig.Hits = {
	-- Combo : chaque coup enchaîné dans la fenêtre ajoute un bonus.
	ComboWindow = 3.5, -- secondes max entre deux coups pour garder le combo
	ComboBonus = 0.1, -- +10 % par coup enchaîné
	ComboMax = 2, -- plafond : x2

	-- Coup critique : x2. La chance monte avec la hauteur de chute.
	CritChance = 0.1,
	CritChancePerStud = 0.004, -- +0,4 % par stud de chute
	CritChanceMax = 0.5,
	CritMultiplier = 2,

	-- "Super chute" : tomber de très haut = onde de dégâts bonus.
	MeteorDropMin = 45, -- studs de chute pour déclencher la super chute
	MeteorDropMultiplier = 1.5,
}

---------------------------------------------------------------------
-- Phase de rage (sous RageAt de la vie du boss, voir chaque boss)
---------------------------------------------------------------------

BossCombatConfig.Rage = {
	AttackDamageMultiplier = 2, -- ses attaques font 2x plus mal
	KnockMultiplier = 1.3, -- et projettent plus loin
	SpeedMultiplier = 1.6, -- charges et tornades plus rapides
	DoubleAttackChance = 0.35, -- chance de lancer 2 attaques en même temps
}

---------------------------------------------------------------------
-- Dégâts que les attaques du boss font AUX JOUEURS (points de vie)
---------------------------------------------------------------------

BossCombatConfig.PlayerDamage = {
	Enabled = true,
	CanKill = false, -- false : on descend au minimum à MinHealth, on ne meurt pas
	MinHealth = 5,
	Shockwave = 15,
	Meteor = 20,
	Charge = 25,
	Tornado = 12,
}

---------------------------------------------------------------------
-- Récompenses
---------------------------------------------------------------------

-- Bonus si le boss meurt vite (secondes depuis son apparition).
-- Le premier palier atteint gagne. Multiplie la prime de chaque attaquant.
BossCombatConfig.FastKill = {
	{ Seconds = 60, Multiplier = 3, Label = "⚡ ÉCLAIR" },
	{ Seconds = 90, Multiplier = 2, Label = "🔥 RAPIDE" },
	{ Seconds = 120, Multiplier = 1.5, Label = "👍 BIEN JOUÉ" },
}

-- Coup de grâce : celui qui achève le boss gagne une prime en plus.
BossCombatConfig.FinalBlowSeconds = 45 -- secondes de revenu offertes

function BossCombatConfig.GetFastKill(elapsed: number)
	for _, tier in BossCombatConfig.FastKill do
		if elapsed <= tier.Seconds then
			return tier
		end
	end
	return nil
end

---------------------------------------------------------------------
-- Attaques spéciales (réglages communs, un boss peut les changer)
---------------------------------------------------------------------

BossCombatConfig.Charge = {
	Delay = 1.3, -- secondes d'alerte (couloir rouge au sol) avant la ruée
	Length = 110, -- longueur du couloir
	Width = 16,
	Speed = 120, -- studs / seconde
	DodgeHeight = 7, -- pieds plus hauts que ça = esquivé en sautant
	Knock = Vector3.new(95, 70, 0),
}

BossCombatConfig.Tornado = {
	Count = 3, -- tornades lancées (rage : +2)
	RageExtra = 2,
	Duration = 9, -- secondes de vie d'une tornade
	Speed = 15, -- vitesse de poursuite (studs / seconde)
	Radius = 7, -- rayon de contact
	Height = 34,
	Lift = 120, -- vitesse verticale donnée au joueur aspiré
	HitCooldown = 1.2, -- une même tornade ne retouche pas tout de suite
	Range = 120, -- elles poursuivent les joueurs à moins de cette distance
}

return BossCombatConfig
