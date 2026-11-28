--[[
	FantasyBoss.lua  (ModuleScript serveur)

	Combat contre un boss fantasy (Dragon, Démon, Golem) : voir
	ReplicatedStorage.Shared.Fantasy.FantasyBosses pour les réglages.
	Appelé par BossEvent.server.lua, qui alterne avec le Roi des Nuages.

	Le serveur ne crée que le "squelette" du combat :
	  - une arène, des jump pads, un point faible invisible qui rebondit
	  - la barre de vie
	  - des attributs sur le modèle (BossId, Scale, Anim, AnimStart, Rage)
	Le modèle animé est construit par chaque client à partir de ces
	attributs (FantasyBossClient.client.lua).

	Messages envoyés aux clients par la remote GameEvent (action "BossFX") :
	  { Kind = "Shockwave", Origin, Start, Speed, Radius, Color }
	  { Kind = "Meteors", Targets, Start, Delay, Radius, Color, From }
	  { Kind = "Knockback", Velocity }      (au joueur touché seulement)
	  { Kind = "Hit", Position }
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local FantasyBosses = require(ReplicatedStorage.Shared.Fantasy.FantasyBosses)
local EventUtil = require(script.Parent.EventUtil)
local PlayerData = require(script.Parent.Parent.Modules.PlayerData)
local Auras = require(script.Parent.Parent.Modules.Auras)

local FantasyBoss = {}

local TAG = "FantasyBoss"
local MODEL_NAME = "FantasyBossFight"
local rng = Random.new()

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Notify = Remotes:FindFirstChild("Notify")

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

local function makeBouncy(pad: BasePart, boost: number, color: Color3)
	pad:SetAttribute("Boost", boost)
	pad:SetAttribute("RequiredLevel", 1)
	pad:SetAttribute("ZoneColor", color)
	CollectionService:AddTag(pad, "JumpPad")
end

local function buildHealthBar(def, adornee: BasePart)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	billboard.Adornee = adornee
	billboard.Size = UDim2.fromScale(34, 7.5)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 13, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 800
	billboard.LightInfluence = 0

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.fromScale(1, 0.48)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeTransparency = 0.2
	title.Text = def.Title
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
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = def.BarColor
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

	billboard.Parent = adornee
	return fill, hpLabel
end

-- Arène + pads + point faible. origin = CFrame du boss au sol (regarde vers -Z).
local function buildFight(def, rig, origin: CFrame)
	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	local scale = def.Scale
	local ground = origin.Position

	-- Repère du boss : c'est lui que les clients lisent pour placer le modèle.
	local root = newPart({
		Name = "Origin",
		Size = Vector3.one,
		CFrame = origin,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, model)
	model.PrimaryPart = root

	-- Arène : disque de pierre sombre, liseré lumineux.
	standingCylinder(ground + Vector3.new(0, 0.5, 0), 1, def.ArenaRadius * 2, {
		Name = "Arena",
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(46, 44, 58),
	}, model)
	standingCylinder(ground + Vector3.new(0, 0.56, 0), 1, def.ArenaRadius * 2 + 2.4, {
		Name = "ArenaRim",
		Material = Enum.Material.Neon,
		Color = def.Color,
		Transparency = 0.35,
		CanCollide = false,
		CastShadow = false,
	}, model)

	-- Point faible : disque invisible qui rebondit, posé sur le cristal du modèle.
	local weakWorld = origin * (rig.WeakSpot * scale)
	local weak = standingCylinder(weakWorld, 1.4, def.WeakSpotRadius * 2 * scale, {
		Name = "WeakSpot",
		Transparency = 1,
		CastShadow = false,
	}, model)
	makeBouncy(weak, def.WeakSpotBoost, def.Color)
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(def.Color)
	sparkle.LightEmission = 1
	sparkle.Size = NumberSequence.new(1.6 * scale, 0)
	sparkle.Lifetime = NumberRange.new(0.6, 1.2)
	sparkle.Rate = 26
	sparkle.Speed = NumberRange.new(4, 9)
	sparkle.SpreadAngle = Vector2.new(60, 60)
	sparkle.Parent = weak
	local light = Instance.new("PointLight")
	light.Color = def.Color
	light.Range = 28 * scale
	light.Brightness = 2
	light.Parent = weak

	-- Colonne invisible sous le point faible : on ne traverse pas le boss.
	local bodyHeight = math.max(2, weakWorld.Y - ground.Y - 1.5)
	standingCylinder(Vector3.new(weakWorld.X, ground.Y + 1 + bodyHeight / 2, weakWorld.Z), bodyHeight, def.BodyRadius * 2 * scale, {
		Name = "Body",
		Transparency = 1,
		CanQuery = false,
		CastShadow = false,
	}, model)

	-- 4 jump pads d'évènement autour du boss.
	for i = 1, 4 do
		local angle = (i / 4) * math.pi * 2 + math.pi / 4
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * def.PadRadius * scale
		local pad = standingCylinder(Vector3.new(weakWorld.X, ground.Y + 1.5, weakWorld.Z) + offset, 1, 10, {
			Name = "EventPad",
			Material = Enum.Material.Neon,
			Color = def.Color,
		}, model)
		makeBouncy(pad, def.PadBoost, def.Color)
	end

	-- Faisceau pour repérer le boss de loin.
	standingCylinder(weakWorld + Vector3.new(0, 130, 0), 240, 3, {
		Name = "Beacon",
		Material = Enum.Material.Neon,
		Color = def.Color,
		Transparency = 0.7,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	}, model)

	local fill, hpLabel = buildHealthBar(def, weak)

	model:SetAttribute("BossId", def.Id)
	model:SetAttribute("Scale", scale)
	model:SetAttribute("VertexColors", def.VertexColors)
	model:SetAttribute("Rage", false)
	model:SetAttribute("Anim", "Spawn")
	model:SetAttribute("AnimStart", workspace:GetServerTimeNow())
	CollectionService:AddTag(model, TAG)
	model.Parent = workspace
	return model, weak, fill, hpLabel
end

local function showDamage(position: Vector3, damage: number, color: Color3)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = workspace.Terrain

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(9, 4.5)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.StudsOffsetWorldSpace = Vector3.new(rng:NextInteger(-4, 4), 4, 0)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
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

---------------------------------------------------------------------
-- Attaques
---------------------------------------------------------------------

-- Hauteur des pieds d'un joueur (le HumanoidRootPart est à ~3 studs du sol pour un perso x1).
local function feetY(root: BasePart): number
	local character = root.Parent :: Model
	return root.Position.Y - 3 * character:GetScale()
end

local function knock(player: Player, direction: Vector3, strength: Vector3)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(1, 0, 0)
	EventUtil.Remote:FireClient(player, "BossFX", { Kind = "Knockback", Velocity = flat * strength.X + Vector3.new(0, strength.Y, 0) })
end

-- Onde de choc : anneau qui s'élargit au sol. On l'évite en sautant.
local function shockwave(def, center: Vector3, isAlive: () -> boolean)
	local start = workspace:GetServerTimeNow()
	EventUtil.Remote:FireAllClients("BossFX", {
		Kind = "Shockwave",
		Origin = center,
		Start = start,
		Speed = def.WaveSpeed,
		Radius = def.WaveRadius,
		Color = def.Color,
	})
	local touched: { [Player]: boolean } = {}
	local previous = 0
	while isAlive() do
		local radius = (workspace:GetServerTimeNow() - start) * def.WaveSpeed
		if radius > def.WaveRadius then
			break
		end
		for _, player in Players:GetPlayers() do
			local root = EventUtil.GetAliveRoot(player)
			if root and not touched[player] then
				local offset = root.Position - center
				local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
				-- L'anneau vient de passer sur le joueur depuis la dernière vérification.
				if distance <= radius and distance >= previous - def.WaveWidth then
					touched[player] = true
					if feetY(root) < center.Y + def.WaveHeight then
						knock(player, offset, def.WaveKnock)
					end
				end
			end
		end
		previous = radius
		task.wait(0.05)
	end
end

-- Projectiles : un cercle d'alerte sous chaque joueur proche + quelques-uns au hasard.
local function meteors(def, model: Model, center: Vector3, from: Vector3, isAlive: () -> boolean)
	local targets = {}
	for _, player in Players:GetPlayers() do
		local root = EventUtil.GetAliveRoot(player)
		if root and (root.Position - center).Magnitude < 170 then
			-- Vise là où le joueur sera dans une demi-seconde.
			local v = root.AssemblyLinearVelocity
			table.insert(targets, Vector3.new(root.Position.X + v.X * 0.5, center.Y, root.Position.Z + v.Z * 0.5))
		end
	end
	local extra = if model:GetAttribute("Rage") then def.RageMeteorExtra else def.MeteorExtra
	for _ = 1, extra do
		local angle = rng:NextNumber(0, math.pi * 2)
		local distance = rng:NextNumber(def.PadRadius * 0.6, def.ArenaRadius * 1.5)
		table.insert(targets, center + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance))
	end
	EventUtil.Remote:FireAllClients("BossFX", {
		Kind = "Meteors",
		Targets = targets,
		Start = workspace:GetServerTimeNow(),
		Delay = def.MeteorDelay,
		Radius = def.MeteorRadius,
		Color = def.Color,
		From = from,
	})
	task.wait(def.MeteorDelay)
	if not isAlive() then
		return
	end
	for _, player in Players:GetPlayers() do
		local root = EventUtil.GetAliveRoot(player)
		if root then
			for _, target in targets do
				local offset = root.Position - target
				local flat = Vector3.new(offset.X, 0, offset.Z)
				if flat.Magnitude <= def.MeteorRadius and feetY(root) < target.Y + 14 then
					knock(player, if flat.Magnitude > 0.5 then flat else root.Position - center, def.MeteorKnock)
					break
				end
			end
		end
	end
end

---------------------------------------------------------------------
-- Combat
---------------------------------------------------------------------

-- Lance le combat contre le boss `id`. ATTEND la fin. Renvoie true s'il a été battu.
function FantasyBoss.Run(id: string): boolean
	local def = FantasyBosses.Get(id)
	if not def then
		warn("[FantasyBoss] Boss inconnu :", id)
		return false
	end
	local zoneCenter = EventUtil.GetZoneCenter(def.ZoneName)
	if not zoneCenter then
		warn("[FantasyBoss] Zone introuvable dans Config.Zones :", def.ZoneName)
		return false
	end
	local rig, anims = FantasyBosses.Load(id)

	local ground = zoneCenter + def.Offset
	local origin = CFrame.lookAt(ground, Vector3.new(zoneCenter.X, ground.Y, zoneCenter.Z))
	local model, weak, fill, hpLabel = buildFight(def, rig, origin)
	local arenaTop = ground + Vector3.new(0, 1, 0)

	local maxHP = def.BaseHP + def.HPPerPlayer * #Players:GetPlayers()
	local hp = maxHP
	local raging = false
	local busyUntil = 0 -- le boss joue une animation (attaque, rage) jusqu'à cette heure

	local damageDone: { [Player]: number } = {}
	local lastHit: { [Player]: number } = {}
	local peakY: { [Player]: number } = {}

	local function isAlive(): boolean
		return hp > 0 and model.Parent ~= nil
	end

	local function play(name: string): number
		-- Anim d'abord, AnimStart ensuite : les clients réagissent à AnimStart
		-- (qui change toujours, même si la même animation est rejouée).
		model:SetAttribute("Anim", name)
		model:SetAttribute("AnimStart", workspace:GetServerTimeNow())
		local anim = anims[name]
		return anim and anim.Length or 0
	end

	local function eventTime(name: string, event: string, fallback: number): number
		local anim = anims[name]
		return anim and anim.Events and anim.Events[event] or fallback
	end

	local function refreshBar()
		local ratio = math.clamp(hp / maxHP, 0, 1)
		fill.Size = UDim2.fromScale(ratio, 1)
		fill.BackgroundColor3 = if raging then def.RageColor else def.BarColor
		hpLabel.Text = string.format("%d / %d", math.max(0, math.ceil(hp)), maxHP)
	end
	refreshBar()

	EventUtil.Announce(def.Intro, def.Color, { Duration = 6 })
	EventUtil.StartTimer("Boss", def.Title, def.Lifetime, def.BarColor)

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

	local touched = weak.Touched:Connect(function(hit: BasePart)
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
		if now - (lastHit[player] or 0) < def.HitCooldown then
			return
		end
		-- Il faut arriver PAR LE HAUT, et à portée réelle du point faible.
		local offset = root.Position - weak.Position
		if offset.Y < 0 or Vector3.new(offset.X, 0, offset.Z).Magnitude > def.WeakSpotRadius * def.Scale + 6 then
			return
		end
		local drop = (peakY[player] or root.Position.Y) - root.Position.Y
		if drop < def.MinDrop then
			return
		end
		lastHit[player] = now
		peakY[player] = nil

		local bonus = math.min(def.MaxHeightBonus, drop * def.HeightBonusPerStud)
		local damage = math.floor(def.Damage * (1 + bonus))
		hp -= damage
		damageDone[player] = (damageDone[player] or 0) + damage
		refreshBar()
		showDamage(Vector3.new(root.Position.X, weak.Position.Y + 2, root.Position.Z), damage, def.Color)
		model:SetAttribute("HitAt", workspace:GetServerTimeNow())
		EventUtil.Remote:FireAllClients("BossFX", { Kind = "Hit", Position = weak.Position, Color = def.Color })
	end)

	-- Entrée en scène : pas d'attaque tant que l'animation Spawn n'est pas finie.
	local spawnLength = anims.Spawn and anims.Spawn.Length or 0
	busyUntil = os.clock() + spawnLength
	local nextAttack = os.clock() + spawnLength + 4
	local attackIndex = 0
	local deadline = os.clock() + def.Lifetime

	while hp > 0 and os.clock() < deadline do
		local now = os.clock()

		-- Rage sous 50 % de vie (une seule fois).
		if not raging and hp <= maxHP * def.RageAt and now >= busyUntil then
			raging = true
			model:SetAttribute("Rage", true)
			refreshBar()
			busyUntil = now + play("Rage")
			nextAttack = busyUntil + 1.5
			EventUtil.Announce(string.format("🔥 %s entre en rage ! Ses attaques s'accélèrent !", def.Name), def.RageColor, { Duration = 4, Chat = false })
		end

		if now >= nextAttack and now >= busyUntil then
			attackIndex += 1
			local name = if attackIndex % 2 == 1 then "Attack1" else "Attack2"
			busyUntil = now + play(name)
			nextAttack = busyUntil + (if raging then def.RageAttackInterval else def.AttackInterval)
			EventUtil.Announce(if name == "Attack1" then def.Attack1Text else def.Attack2Text, def.Color, { Duration = 2.5, Chat = false })
			task.spawn(function()
				if name == "Attack1" then
					task.wait(eventTime(name, "Impact", 1.1))
					if isAlive() then
						shockwave(def, arenaTop, isAlive)
					end
				else
					task.wait(eventTime(name, "Cast", 0.9))
					if isAlive() then
						local from = origin * ((rig.Mouth or rig.WeakSpot) * def.Scale)
						meteors(def, model, arenaTop, from, isAlive)
					end
				end
			end)
		end
		task.wait(0.1)
	end

	heartbeat:Disconnect()
	touched:Disconnect()
	EventUtil.StopTimer("Boss")

	if hp > 0 then
		model:Destroy()
		EventUtil.Announce(string.format("💨 %s est reparti... Il reviendra !", def.Name), def.Color)
		return false
	end

	-- Mort : on laisse l'animation se jouer, puis le modèle disparaît.
	weak.CanTouch = false
	CollectionService:RemoveTag(weak, "JumpPad")
	local deathLength = play("Death")
	model:SetAttribute("Dead", true)

	local mvp: Player? = nil
	local mvpDamage = 0
	for player, damage in damageDone do
		if player.Parent and damage > mvpDamage then
			mvp, mvpDamage = player, damage
		end
	end
	local message = string.format("💥 %s est vaincu ! Pluie de pièces pour tout le monde !", def.Name)
	if mvp then
		message ..= string.format(" Meilleur attaquant : %s (%d dégâts)", mvp.DisplayName, mvpDamage)
	end
	EventUtil.Announce(message, def.Color, { Duration = 7 })

	-- Prime + aura du boss pour ceux qui l'ont frappé.
	local aura = def.AuraDrop and Config.GetAura(def.AuraDrop)
	for player in damageDone do
		if player.Parent then
			local prime = EventUtil.IncomeFor(player, def.ParticipantSeconds)
			if player == mvp then
				prime *= def.MVPMultiplier
			end
			EventUtil.GiveBonus(player, prime)

			local data = PlayerData.Get(player)
			if aura and data and not data.OwnedAuras[aura.Id] then
				data.OwnedAuras[aura.Id] = true
				data.EquippedAura = aura.Id
				Auras.Apply(player)
				if Notify then
					Notify:FireClient(player, aura.Icon .. " Aura " .. aura.Name, "Butin de " .. def.Name .. " : aura débloquée et équipée !", "LevelUp")
				end
				local snapshot = PlayerData.GetSnapshot(player)
				local statsUpdated = Remotes:FindFirstChild("StatsUpdated")
				if snapshot and statsUpdated then
					statsUpdated:FireClient(player, snapshot)
				end
			end
		end
	end

	task.delay(deathLength + 2.5, function()
		model:Destroy()
	end)

	EventUtil.StartTimer("BossRain", "💰 Butin de " .. def.Name, def.VictoryRainDuration)
	EventUtil.RainCoins({
		Duration = def.VictoryRainDuration,
		MapRate = 4,
		PlayerRate = 3,
		PlayerRadius = 35,
		IncomeSeconds = def.VictoryCoinSeconds,
	})
	EventUtil.StopTimer("BossRain")
	return true
end

-- Nettoyage après une erreur.
function FantasyBoss.Cleanup()
	EventUtil.StopTimer("Boss")
	for _, model in CollectionService:GetTagged(TAG) do
		model:Destroy()
	end
end

return FantasyBoss
