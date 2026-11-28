--[[
	FantasyBosses.lua  (ModuleScript partagé)

	Les boss fantasy modélisés dans Blender (blender/fantasy/) :
	  Dragon  IGNAROK, dragon de braise      (zone Volcan)
	  Demon   MALGRATH, seigneur démon       (zone Cosmos)
	  Golem   RUNARK, golem des arcanes      (zone Prairie)

	Le serveur (Events/FantasyBoss.lua) gère les points de vie, les
	attaques et les récompenses. Chaque client (FantasyBossClient)
	construit le modèle et joue les animations.

	Comme BossEvent : on blesse le boss en retombant sur son POINT FAIBLE
	(le cristal lumineux), et plus on tombe de haut, plus ça fait mal.
	En plus, le boss attaque :
	  Attack1  onde de choc au sol : il faut SAUTER par-dessus
	  Attack2  projectiles : des cercles au sol préviennent, il faut en sortir
	  Charge   couloir rouge au sol puis ruée : en sortir ou sauter
	  Tornado  tornades qui poursuivent les joueurs et les aspirent
	Un joueur touché est projeté et perd des PV (sans mourir par défaut).
	Sous 50 % de vie, le boss entre en rage : rouge, plus rapide, attaques x2.

	Modèles : importer blender/export/fantasy/<Id>.fbx dans Studio et
	ranger le Model dans ReplicatedStorage.BossMeshes (voir
	blender/fantasy/README.md). Sans import, le boss apparaît quand même,
	construit en Parts (formes de secours générées par Blender).
]]

local FantasyBosses = {}

-- Dossier (dans ReplicatedStorage) où ranger les modèles importés.
FantasyBosses.MeshFolder = "BossMeshes"

-- Réglages communs (un boss peut les redéfinir dans sa table).
FantasyBosses.Defaults = {
	Lifetime = 180, -- secondes pour le battre avant qu'il s'enfuie
	Scale = 1, -- taille (1 = taille Blender : 25 à 33 studs de haut)
	VertexColors = true, -- false si le modèle importé apparaît tout blanc

	BaseHP = 900,
	HPPerPlayer = 500,
	Damage = 10, -- dégâts d'un coup de base
	HeightBonusPerStud = 0.05, -- +5 % par stud de chute
	MaxHeightBonus = 2, -- plafond : x3
	MinDrop = 3, -- chute minimale pour compter comme un saut
	HitCooldown = 0.5,
	BodyDamageScale = 0.6, -- sauter sur la tête / le corps : 60 % des dégâts du point faible
	-- Dégâts finaux = Damage x hauteur x PUISSANCE (niveau + rebirths) x combo x critique :
	-- voir Shared/BossCombatConfig.lua.

	-- Ordre des attaques (Shockwave, Meteors, Charge, Tornado). Un boss peut avoir sa liste.
	Attacks = { "Shockwave", "Meteors", "Charge", "Tornado" },
	ChargeText = "Le boss charge ! Sortez du couloir rouge ou sautez !",
	TornadoText = "Tornades ! Fuyez-les ou vous serez aspiré dans le ciel !",

	PadBoost = 150, -- pads autour du boss (~57 studs)
	PadRadius = 18, -- distance des pads au centre
	WeakSpotBoost = 100, -- rebond sur le point faible
	WeakSpotRadius = 5,
	BodyRadius = 4, -- colonne invisible sous le point faible (on ne traverse pas le boss)

	AttackInterval = 9, -- secondes entre deux attaques
	RageAttackInterval = 5.5,
	RageAt = 0.5, -- part de vie sous laquelle il entre en rage

	-- Onde de choc (Attack1)
	WaveSpeed = 42, -- studs / seconde
	WaveRadius = 110, -- portée
	WaveWidth = 4, -- épaisseur de l'anneau
	WaveHeight = 3.5, -- il faut avoir les pieds plus haut que ça pour l'éviter
	WaveKnock = Vector3.new(75, 62, 0), -- recul (horizontal, vertical)

	-- Projectiles (Attack2)
	MeteorDelay = 1.5, -- secondes entre le cercle d'alerte et l'impact
	MeteorRadius = 10,
	MeteorExtra = 5, -- projectiles en plus de ceux qui visent les joueurs
	RageMeteorExtra = 9,
	MeteorKnock = Vector3.new(55, 85, 0),

	ParticipantSeconds = 90, -- prime : secondes de revenu pour chaque attaquant
	MVPMultiplier = 2,
	VictoryRainDuration = 18,
	VictoryCoinSeconds = 3,
}

FantasyBosses.List = {
	{
		Id = "Dragon",
		Name = "Ignarok",
		Title = "🐉 Ignarok, dragon de braise",
		ZoneName = "Volcan",
		Offset = Vector3.new(-78, 0, 0), -- position par rapport au centre de la zone
		Color = Color3.fromRGB(255, 140, 40),
		BarColor = Color3.fromRGB(240, 80, 50),
		RageColor = Color3.fromRGB(255, 60, 30),
		AuraDrop = "AuraInferno", -- aura offerte à ceux qui l'ont frappé
		Intro = "🐉 Ignarok descend sur le Volcan ! Sautez sur le cristal de son dos !",
		Attack1Text = "Ignarok se cabre : sautez par-dessus l'onde de choc !",
		Attack2Text = "Boules de feu ! Sortez des cercles !",
		ChargeText = "Ignarok fonce sur vous ! Sortez du couloir de feu !",
		TornadoText = "Tornades de flammes ! Ne vous laissez pas aspirer !",
		ArenaRadius = 36,
		PadRadius = 15,
		WeakSpotRadius = 5.5,
		BodyRadius = 3.5,
	},
	{
		Id = "Demon",
		Name = "Malgrath",
		Title = "😈 Malgrath, seigneur démon",
		ZoneName = "Cosmos",
		Offset = Vector3.new(0, 0, -78),
		Color = Color3.fromRGB(255, 70, 130),
		BarColor = Color3.fromRGB(220, 50, 110),
		RageColor = Color3.fromRGB(255, 40, 60),
		AuraDrop = "AuraAbyss",
		Intro = "😈 Malgrath sort des abysses près du Cosmos ! Visez le cristal entre ses cornes !",
		Attack1Text = "Malgrath abat son épée : sautez par-dessus l'onde de choc !",
		Attack2Text = "Piliers de feu ! Sortez des cercles !",
		ChargeText = "Malgrath charge, épée en avant ! Sortez du couloir !",
		TornadoText = "Tourbillons des abysses ! Fuyez-les !",
		ArenaRadius = 34,
		PadRadius = 19,
		BaseHP = 1100,
	},
	{
		Id = "Golem",
		Name = "Runark",
		Title = "🗿 Runark, golem des arcanes",
		ZoneName = "Prairie",
		Offset = Vector3.new(-78, 0, 0),
		Color = Color3.fromRGB(90, 230, 255),
		BarColor = Color3.fromRGB(70, 190, 240),
		RageColor = Color3.fromRGB(190, 110, 255),
		AuraDrop = "AuraArcane",
		Intro = "🗿 Runark s'assemble près de la Prairie ! Visez sa couronne de cristal !",
		Attack1Text = "Runark frappe le sol : sautez par-dessus l'onde de choc !",
		Attack2Text = "Pluie de cristaux ! Sortez des cercles !",
		ChargeText = "Runark roule vers vous ! Sautez ou écartez-vous !",
		TornadoText = "Tempêtes arcaniques ! Ne vous laissez pas attraper !",
		Tornado = { Count = 4, Speed = 12 }, -- plus lent mais plus de tornades
		ArenaRadius = 34,
		PadRadius = 20,
		BaseHP = 1300,
		Damage = 9,
	},
}

-- Réglage d'un boss : sa valeur, sinon celle de Defaults.
function FantasyBosses.Get(id: string)
	for _, boss in FantasyBosses.List do
		if boss.Id == id then
			return setmetatable(table.clone(boss), { __index = FantasyBosses.Defaults })
		end
	end
	return nil
end

-- Modules générés par Blender pour ce boss : (rig, animations).
function FantasyBosses.Load(id: string)
	local folder = script.Parent:WaitForChild("Bosses")
	return require(folder:WaitForChild(id .. "Rig")), require(folder:WaitForChild(id .. "Anims"))
end

return FantasyBosses
