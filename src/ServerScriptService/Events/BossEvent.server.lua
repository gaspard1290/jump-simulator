--[[
	BossEvent.server.lua  (Script serveur)

	LE ROI DES NUAGES — boss coopératif, toutes les 5 minutes.
	Il alterne avec les boss fantasy (dragon, démon, golem) : voir ROTATION
	en bas de ce script et Events/FantasyBoss.lua.

	Un nuage d'orage géant apparaît à côté de la zone Nuages, sur sa
	propre petite arène. Tous les joueurs (même niveau 1) peuvent
	l'attaquer :
	  - 4 jump pads d'évènement (sans niveau requis) entourent le boss
	  - il faut retomber sur sa COURONNE dorée (le point faible)
	  - la couronne fait rebondir : on peut enchaîner les coups
	  - plus on tombe de haut, plus le coup fait mal

	À sa mort : pluie de pièces pour tout le monde, prime pour ceux qui
	l'ont frappé (doublée pour le meilleur attaquant), annonce dans le chat.
	S'il n'est pas battu à temps, il s'enfuit sans rien donner.

	Les pads et la couronne portent le tag "JumpPad" : c'est le script
	client JumpPads existant qui lance le joueur, rien à ajouter côté client.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local EventUtil = require(script.Parent.EventUtil)

---------------------------------------------------------------------
-- Réglages
---------------------------------------------------------------------

local SETTINGS = {
	Interval = 300, -- un boss toutes les 5 minutes (de début à début)
	Lifetime = 150, -- secondes pour le battre avant qu'il s'enfuie

	Name = "Roi des Nuages",
	ZoneName = "Nuages",
	Offset = Vector3.new(0, 0, -66), -- position par rapport au centre de la zone
	BodyHeight = 26, -- hauteur du centre du boss au-dessus du sol
	BodySize = 22, -- diamètre du corps

	BaseHP = 600,
	HPPerPlayer = 400, -- PV ajoutés par joueur présent à l'apparition

	Damage = 10, -- dégâts d'un coup de base
	HeightBonusPerStud = 0.05, -- +5 % de dégâts par stud de chute
	MaxHeightBonus = 2, -- plafond : x3 au total
	MinDrop = 3, -- chute minimale (studs) pour que ça compte comme un saut
	HitCooldown = 0.5, -- secondes entre deux coups du même joueur

	PadBoost = 140, -- pads d'évènement autour du boss (~50 studs)
	PadRadius = 15, -- distance des pads au centre du boss
	CrownBoost = 95, -- rebond sur la couronne (~23 studs)

	ParticipantSeconds = 60, -- prime : secondes de revenu pour chaque attaquant
	MVPMultiplier = 2, -- prime multipliée pour le meilleur attaquant
	VictoryRainDuration = 15, -- durée de la pluie de pièces après la victoire
	VictoryCoinSeconds = 3, -- valeur d'une pièce de cette pluie

	BodyColor = Color3.fromRGB(96, 106, 132),
	RageColor = Color3.fromRGB(150, 60, 70), -- couleur quand il n'a presque plus de PV
	CrownColor = Color3.fromRGB(255, 205, 50),
	BarColor = Color3.fromRGB(240, 80, 80),
}

---------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------

local function newPart(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

-- Cylindre debout (l'axe X du cylindre devient la verticale).
local function standingCylinder(position: Vector3, height: number, diameter: number, props: { [string]: any }, parent: Instance): Part
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, diameter, diameter)
	props.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	return newPart(props, parent)
end

-- Transforme une pièce en jump pad utilisable par tous les niveaux.
local function makeBouncy(pad: BasePart, boost: number, color: Color3)
	pad:SetAttribute("Boost", boost)
	pad:SetAttribute("RequiredLevel", 1)
	pad:SetAttribute("ZoneColor", color)
	CollectionService:AddTag(pad, "JumpPad")
end

type Boss = {
	Model: Model,
	Body: Part,
	Crown: Part,
	Fill: Frame,
	HPLabel: TextLabel,
}

local function buildBoss(ground: Vector3, lookAt: Vector3): Boss
	local model = Instance.new("Model")
	model.Name = "CloudBoss"

	local bodyPos = ground + Vector3.new(0, SETTINGS.BodyHeight, 0)
	local radius = SETTINGS.BodySize / 2
	-- Le visage regarde vers la zone Nuages.
	local facing = CFrame.lookAt(bodyPos, Vector3.new(lookAt.X, bodyPos.Y, lookAt.Z))

	-- Arène : un disque de nuage au sol, pour un terrain plat sous le boss.
	standingCylinder(ground + Vector3.new(0, 0.6, 0), 1.2, (SETTINGS.PadRadius + 9) * 2, {
		Name = "Arena",
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(235, 242, 255),
	}, model)

	-- Corps
	local body = newPart({
		Name = "Body",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * SETTINGS.BodySize,
		CFrame = facing,
		Material = Enum.Material.SmoothPlastic,
		Color = SETTINGS.BodyColor,
	}, model)
	model.PrimaryPart = body

	-- Boules de nuage autour du corps (décor, on passe à travers).
	for i = 1, 8 do
		local angle = (i / 8) * math.pi * 2
		local size = 9 + (i % 3) * 2
		newPart({
			Name = "Puff",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size,
			Position = bodyPos + Vector3.new(math.cos(angle) * radius * 0.85, -3 + (i % 2) * 2, math.sin(angle) * radius * 0.85),
			Material = Enum.Material.SmoothPlastic,
			Color = SETTINGS.BodyColor:Lerp(Color3.new(1, 1, 1), 0.15),
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}, model)
	end

	-- Visage : deux yeux blancs, pupilles, sourcils froncés.
	for _, side in { -1, 1 } do
		newPart({
			Name = "Eye",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 4,
			CFrame = facing * CFrame.new(side * 4, 3, -(radius - 1.2)),
			Material = Enum.Material.Neon,
			Color = Color3.new(1, 1, 1),
			CanCollide = false,
		}, model)
		newPart({
			Name = "Pupil",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 1.8,
			CFrame = facing * CFrame.new(side * 4, 2.8, -(radius + 0.4)),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.new(0, 0, 0),
			CanCollide = false,
		}, model)
		newPart({
			Name = "Brow",
			Size = Vector3.new(5, 1, 1),
			CFrame = facing * CFrame.new(side * 4, 5.8, -(radius - 0.6)) * CFrame.Angles(0, 0, math.rad(side * 22)),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(40, 44, 60),
			CanCollide = false,
		}, model)
	end

	-- Couronne = point faible. Elle fait rebondir (tag JumpPad).
	local crown = standingCylinder(bodyPos + Vector3.new(0, radius + 0.4, 0), 1.6, 13, {
		Name = "WeakSpot",
		Material = Enum.Material.Neon,
		Color = SETTINGS.CrownColor,
	}, model)
	makeBouncy(crown, SETTINGS.CrownBoost, SETTINGS.CrownColor)

	-- 4 pads d'évènement au sol, autour du boss.
	for i = 1, 4 do
		local angle = (i / 4) * math.pi * 2 + math.pi / 4
		local padPos = ground + Vector3.new(math.cos(angle) * SETTINGS.PadRadius, 1.7, math.sin(angle) * SETTINGS.PadRadius)
		local pad = standingCylinder(padPos, 1, 9, {
			Name = "EventPad",
			Material = Enum.Material.Neon,
			Color = SETTINGS.CrownColor,
		}, model)
		makeBouncy(pad, SETTINGS.PadBoost, SETTINGS.CrownColor)
	end

	-- Faisceau lumineux pour repérer le boss de loin.
	standingCylinder(bodyPos + Vector3.new(0, 110, 0), 180, 3, {
		Name = "Beacon",
		Material = Enum.Material.Neon,
		Color = SETTINGS.CrownColor,
		Transparency = 0.65,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	}, model)

	-- Barre de vie (BillboardGui visible à travers le décor).
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	billboard.Adornee = body
	billboard.Size = UDim2.fromScale(30, 7)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, radius + 12, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 700
	billboard.LightInfluence = 0

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.fromScale(1, 0.48)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeTransparency = 0.2
	title.Text = "👑 " .. SETTINGS.Name
	title.Parent = billboard

	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Position = UDim2.fromScale(0, 0.54)
	back.Size = UDim2.fromScale(1, 0.4)
	back.BackgroundColor3 = Color3.fromRGB(28, 30, 46)
	back.BorderSizePixel = 0
	back.Parent = billboard
	local backCorner = Instance.new("UICorner")
	backCorner.CornerRadius = UDim.new(0.5, 0)
	backCorner.Parent = back
	local backStroke = Instance.new("UIStroke")
	backStroke.Thickness = 2
	backStroke.Color = Color3.new(1, 1, 1)
	backStroke.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = SETTINGS.BarColor
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HP"
	hpLabel.Size = UDim2.fromScale(1, 1)
	hpLabel.BackgroundTransparency = 1
	hpLabel.Font = Enum.Font.FredokaOne
	hpLabel.TextScaled = true
	hpLabel.TextColor3 = Color3.new(1, 1, 1)
	hpLabel.TextStrokeTransparency = 0.2
	hpLabel.ZIndex = 2
	hpLabel.Parent = back

	billboard.Parent = body
	model.Parent = workspace

	return { Model = model, Body = body, Crown = crown, Fill = fill, HPLabel = hpLabel }
end

-- Chiffre de dégâts qui s'envole au-dessus de la couronne.
local function showDamage(position: Vector3, damage: number)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = workspace.Terrain

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(8, 4)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.StudsOffsetWorldSpace = Vector3.new(math.random(-4, 4), 4, 0)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 235, 120)
	label.TextStrokeTransparency = 0
	label.Text = "-" .. damage
	label.Parent = billboard
	billboard.Parent = anchor

	TweenService:Create(billboard, TweenInfo.new(0.8), {
		StudsOffsetWorldSpace = billboard.StudsOffsetWorldSpace + Vector3.new(0, 7, 0),
	}):Play()
	TweenService:Create(label, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(anchor, 0.9)
end

-- Nuage de fumée quand le boss disparaît.
local function burst(position: Vector3, color: Color3)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = workspace.Terrain

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new(6, 14)
	emitter.Transparency = NumberSequence.new(0.2, 1)
	emitter.Lifetime = NumberRange.new(1, 2)
	emitter.Speed = NumberRange.new(20, 45)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = anchor
	emitter:Emit(60)
	Debris:AddItem(anchor, 3)
end

---------------------------------------------------------------------
-- Déroulement d'un combat
---------------------------------------------------------------------

-- Renvoie true si le boss a été battu.
local function runBoss(): boolean
	local zoneCenter = EventUtil.GetZoneCenter(SETTINGS.ZoneName)
	if not zoneCenter then
		warn("[BossEvent] Zone introuvable dans Config.Zones :", SETTINGS.ZoneName)
		return false
	end

	local maxHP = SETTINGS.BaseHP + SETTINGS.HPPerPlayer * #Players:GetPlayers()
	local hp = maxHP
	local boss = buildBoss(zoneCenter + SETTINGS.Offset, zoneCenter)
	local crownTop = boss.Crown.Position.Y

	local damageDone: { [Player]: number } = {}
	local lastHit: { [Player]: number } = {}
	-- Point le plus haut atteint par chaque joueur depuis son dernier coup.
	local peakY: { [Player]: number } = {}

	local function refreshBar()
		local ratio = math.clamp(hp / maxHP, 0, 1)
		boss.Fill.Size = UDim2.fromScale(ratio, 1)
		boss.HPLabel.Text = string.format("%d / %d", math.max(0, math.ceil(hp)), maxHP)
		-- Le boss rougit de colère en perdant ses PV.
		boss.Body.Color = SETTINGS.RageColor:Lerp(SETTINGS.BodyColor, ratio)
	end
	refreshBar()

	EventUtil.Announce(
		string.format("👑 Le %s apparaît dans la zone Nuages ! Sautez sur sa couronne !", SETTINGS.Name),
		SETTINGS.CrownColor,
		{ Duration = 6 }
	)
	EventUtil.StartTimer("Boss", "👑 " .. SETTINGS.Name, SETTINGS.Lifetime, SETTINGS.BarColor)

	local heartbeat = RunService.Heartbeat:Connect(function()
		for _, player in Players:GetPlayers() do
			local root = EventUtil.GetAliveRoot(player)
			if root then
				peakY[player] = math.max(peakY[player] or root.Position.Y, root.Position.Y)
			else
				peakY[player] = nil
			end
		end
	end)

	local touched = boss.Crown.Touched:Connect(function(hit: BasePart)
		if hp <= 0 then
			return
		end
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		local root = player and EventUtil.GetAliveRoot(player)
		if not player or not root then
			return
		end
		local now = os.clock()
		if now - (lastHit[player] or 0) < SETTINGS.HitCooldown then
			return
		end
		-- Il faut arriver PAR LE HAUT, et à portée réelle de la couronne.
		local offset = root.Position - boss.Crown.Position
		if offset.Y < 0 or Vector3.new(offset.X, 0, offset.Z).Magnitude > SETTINGS.BodySize then
			return
		end
		-- Hauteur de chute = point le plus haut récent - hauteur actuelle.
		local drop = (peakY[player] or root.Position.Y) - root.Position.Y
		if drop < SETTINGS.MinDrop then
			return -- il marche sur la couronne, ce n'est pas un saut
		end
		lastHit[player] = now
		peakY[player] = nil

		local bonus = math.min(SETTINGS.MaxHeightBonus, drop * SETTINGS.HeightBonusPerStud)
		local damage = math.floor(SETTINGS.Damage * (1 + bonus))
		hp -= damage
		damageDone[player] = (damageDone[player] or 0) + damage
		refreshBar()
		showDamage(Vector3.new(root.Position.X, crownTop + 2, root.Position.Z), damage)

		-- Flash blanc sur la couronne.
		boss.Crown.Color = Color3.new(1, 1, 1)
		TweenService:Create(boss.Crown, TweenInfo.new(0.25), { Color = SETTINGS.CrownColor }):Play()
	end)

	-- On attend la mort du boss ou la fin du temps.
	local deadline = os.clock() + SETTINGS.Lifetime
	while hp > 0 and os.clock() < deadline do
		task.wait(0.2)
	end

	heartbeat:Disconnect()
	touched:Disconnect()
	EventUtil.StopTimer("Boss")
	burst(boss.Body.Position, hp <= 0 and SETTINGS.CrownColor or SETTINGS.BodyColor)
	boss.Model:Destroy()

	if hp > 0 then
		EventUtil.Announce(string.format("💨 Le %s s'est enfui... Il reviendra !", SETTINGS.Name), SETTINGS.BodyColor)
		return false
	end

	-- Meilleur attaquant
	local mvp: Player? = nil
	local mvpDamage = 0
	for player, damage in damageDone do
		if player.Parent and damage > mvpDamage then
			mvp, mvpDamage = player, damage
		end
	end

	local message = string.format("💥 Le %s est vaincu ! Pluie de pièces pour tout le monde !", SETTINGS.Name)
	if mvp then
		message ..= string.format(" Meilleur attaquant : %s (%d dégâts)", mvp.DisplayName, mvpDamage)
	end
	EventUtil.Announce(message, SETTINGS.CrownColor, { Duration = 7 })

	-- Prime pour ceux qui ont frappé le boss.
	for player in damageDone do
		if player.Parent then
			local prime = EventUtil.IncomeFor(player, SETTINGS.ParticipantSeconds)
			if player == mvp then
				prime *= SETTINGS.MVPMultiplier
			end
			EventUtil.GiveBonus(player, prime)
		end
	end

	-- Pluie de pièces pour TOUS les joueurs, où qu'ils soient.
	EventUtil.StartTimer("BossRain", "💰 Butin du boss", SETTINGS.VictoryRainDuration)
	EventUtil.RainCoins({
		Duration = SETTINGS.VictoryRainDuration,
		MapRate = 4,
		PlayerRate = 3,
		PlayerRadius = 35,
		IncomeSeconds = SETTINGS.VictoryCoinSeconds,
	})
	EventUtil.StopTimer("BossRain")
	return true
end

---------------------------------------------------------------------
-- Boucle : un boss toutes les SETTINGS.Interval secondes
---------------------------------------------------------------------

EventUtil.WaitForMap()

-- Ordre des boss. "Cloud" = le Roi des Nuages de ce script ; les autres sont
-- les boss fantasy (Events/FantasyBoss.lua, réglages dans Shared/Fantasy/FantasyBosses).
-- Retire un nom de la liste pour ne plus le voir, ou répète-le pour le voir plus souvent.
local ROTATION = { "Cloud", "Dragon", "Demon", "Golem" }

local FantasyBoss = require(script.Parent.FantasyBoss)

local nextSpawn = os.clock() + SETTINGS.Interval
local turn = 0
while true do
	task.wait(math.max(1, nextSpawn - os.clock()))
	if #Players:GetPlayers() > 0 then
		turn += 1
		local id = ROTATION[(turn - 1) % #ROTATION + 1]
		local ok, err = pcall(function()
			if id == "Cloud" then
				return runBoss()
			end
			return FantasyBoss.Run(id)
		end)
		if not ok then
			warn("[BossEvent] Erreur pendant le combat contre", id, ":", err)
			EventUtil.StopTimer("Boss")
			FantasyBoss.Cleanup()
			local leftover = workspace:FindFirstChild("CloudBoss")
			if leftover then
				leftover:Destroy()
			end
		end
	end
	-- Le prochain boss arrive SETTINGS.Interval secondes après le début de
	-- celui-ci, mais jamais moins d'une minute après sa fin.
	nextSpawn = math.max(nextSpawn + SETTINGS.Interval, os.clock() + 60)
end
