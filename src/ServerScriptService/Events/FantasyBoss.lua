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
	Les dégâts (niveau + rebirths, combos, critiques), les attaques
	(onde de choc, projectiles, charge, tornades), la rage et les primes
	sont dans BossCombat.lua (réglages : Shared/BossCombatConfig).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local FantasyBosses = require(ReplicatedStorage.Shared.Fantasy.FantasyBosses)
local EventUtil = require(script.Parent.EventUtil)
local PlayerData = require(script.Parent.Parent.Modules.PlayerData)
local Auras = require(script.Parent.Parent.Modules.Auras)
local BossCombat = require(script.Parent.BossCombat)
local BossCombatConfig = require(ReplicatedStorage.Shared.BossCombatConfig)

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

	-- Hitbox de la tête : on peut aussi sauter sur la tête du boss
	-- (moins de dégâts que le point faible). Ne bloque pas les joueurs.
	if rig.HeadTop then
		newPart({
			Name = "Hitbox",
			Size = Vector3.new(9, 6, 9) * scale,
			CFrame = origin * CFrame.new(rig.HeadTop * scale - Vector3.new(0, 2.5 * scale, 0)),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}, model)
	end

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

---------------------------------------------------------------------
-- Combat
---------------------------------------------------------------------

-- Attaques du boss, dans l'ordre (redéfinissable par boss : champ Attacks).
-- Anim = animation Blender jouée, Event = moment de l'animation où l'attaque part.
local ATTACKS = {
	Shockwave = { Anim = "Attack1", Event = "Impact", Fallback = 1.1, Text = "Attack1Text" },
	Meteors = { Anim = "Attack2", Event = "Cast", Fallback = 0.9, Text = "Attack2Text" },
	Charge = { Anim = "Attack1", Event = "Impact", Fallback = 1.1, Text = "ChargeText" },
	Tornado = { Anim = "Attack2", Event = "Cast", Fallback = 0.9, Text = "TornadoText" },
}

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

	local fight = BossCombat.Start({
		Name = def.Name,
		Title = def.Title,
		Color = def.Color,
		BarColor = def.BarColor,
		RageColor = def.RageColor,
		BaseHP = def.BaseHP,
		HPPerPlayer = def.HPPerPlayer,
		Lifetime = def.Lifetime,
		Center = arenaTop,
	})
	local busyUntil = 0 -- le boss joue une animation (attaque, rage) jusqu'à cette heure

	local lastHit: { [Player]: number } = {}
	local peakY: { [Player]: number } = {}

	local function isAlive(): boolean
		return fight:IsAlive() and model.Parent ~= nil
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
		local ratio = math.clamp(fight.HP / fight.MaxHP, 0, 1)
		fill.Size = UDim2.fromScale(ratio, 1)
		fill.BackgroundColor3 = if fight.Raging then def.RageColor else def.BarColor
		hpLabel.Text = string.format("%s / %s", BossCombat.FormatNumber(math.max(0, math.ceil(fight.HP))), BossCombat.FormatNumber(fight.MaxHP))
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

	-- Attaque par saut : retomber sur le point faible (ou sur le dessus du corps).
	local function onTouched(hit: BasePart, part: BasePart, damageScale: number)
		if not fight:IsAlive() then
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
		-- Il faut arriver PAR LE HAUT, et à portée réelle de la pièce.
		local offset = root.Position - part.Position
		local reach = math.max(part.Size.Y, part.Size.Z) / 2 + 6
		if offset.Y < 0 or Vector3.new(offset.X, 0, offset.Z).Magnitude > reach then
			return
		end
		local drop = (peakY[player] or root.Position.Y) - root.Position.Y
		if drop < def.MinDrop then
			return
		end
		lastHit[player] = now
		peakY[player] = nil

		local scaled = if damageScale == 1 then def else setmetatable({ Damage = def.Damage * damageScale }, { __index = def })
		fight:Hit(player, drop, scaled, Vector3.new(root.Position.X, part.Position.Y + 3, root.Position.Z))
		refreshBar()
		model:SetAttribute("HitAt", workspace:GetServerTimeNow())
		EventUtil.Remote:FireAllClients("BossFX", { Kind = "Hit", Position = part.Position, Color = def.Color })
	end

	local connections = {
		weak.Touched:Connect(function(hit: BasePart)
			onTouched(hit, weak, 1)
		end),
	}
	-- Le corps et la tête comptent aussi, mais font moins mal que le point faible.
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and (part.Name == "Body" or part.Name == "Hitbox") then
			table.insert(
				connections,
				part.Touched:Connect(function(hit: BasePart)
					onTouched(hit, part, def.BodyDamageScale)
				end)
			)
		end
	end

	local function launch(attack: string, withAnim: boolean)
		local info = ATTACKS[attack]
		if not info then
			return
		end
		local delay = 0.4
		if withAnim then
			busyUntil = os.clock() + play(info.Anim)
			delay = eventTime(info.Anim, info.Event, info.Fallback)
		end
		local text = def[info.Text]
		if text then
			EventUtil.Announce(text, if fight.Raging then def.RageColor else def.Color, { Duration = 2.5, Chat = false })
		end
		fight:Spawn(function()
			task.wait(delay)
			if not isAlive() then
				return
			end
			if attack == "Shockwave" then
				fight:Shockwave(def, arenaTop)
			elseif attack == "Meteors" then
				local from = origin * ((rig.Mouth or rig.WeakSpot) * def.Scale)
				fight:Meteors(def, arenaTop, from)
			elseif attack == "Charge" then
				fight:Charge(arenaTop, def.Charge)
			elseif attack == "Tornado" then
				fight:Tornadoes(arenaTop, def.ArenaRadius, def.Color, def.Tornado)
			end
		end)
	end

	-- Entrée en scène : pas d'attaque tant que l'animation Spawn n'est pas finie.
	local spawnLength = anims.Spawn and anims.Spawn.Length or 0
	busyUntil = os.clock() + spawnLength
	local nextAttack = os.clock() + spawnLength + 4
	local order = def.Attacks or { "Shockwave", "Meteors", "Charge", "Tornado" }
	local attackIndex = 0
	local deadline = os.clock() + def.Lifetime

	while isAlive() and os.clock() < deadline do
		local now = os.clock()

		-- Rage sous 50 % de vie (une seule fois) : rouge, plus rapide, attaques x2.
		if not fight.Raging and fight.HP <= fight.MaxHP * def.RageAt and now >= busyUntil then
			fight:SetRage(true)
			model:SetAttribute("Rage", true)
			refreshBar()
			busyUntil = now + play("Rage")
			nextAttack = busyUntil + 1.5
			EventUtil.Announce(string.format("🔥 %s entre en RAGE ! Attaques plus rapides et deux fois plus fortes !", def.Name), def.RageColor, { Duration = 4, Chat = false })
		end

		if now >= nextAttack and now >= busyUntil then
			attackIndex += 1
			local attack = order[(attackIndex - 1) % #order + 1]
			launch(attack, true)
			-- En rage, il enchaîne parfois une deuxième attaque en même temps.
			if fight.Raging and rng:NextNumber() < BossCombatConfig.Rage.DoubleAttackChance then
				local other = order[rng:NextInteger(1, #order)]
				if other ~= attack then
					launch(other, false)
				end
			end
			nextAttack = busyUntil + (if fight.Raging then def.RageAttackInterval else def.AttackInterval)
		end
		task.wait(0.1)
	end

	heartbeat:Disconnect()
	for _, connection in connections do
		connection:Disconnect()
	end
	EventUtil.StopTimer("Boss")

	local won = fight.HP <= 0
	local result = fight:Finish(won, def.ParticipantSeconds, def.MVPMultiplier)

	if not won then
		model:Destroy()
		EventUtil.Announce(string.format("💨 %s est reparti... Il reviendra !", def.Name), def.Color)
		return false
	end

	-- Mort : on laisse l'animation se jouer, puis le modèle disparaît.
	weak.CanTouch = false
	CollectionService:RemoveTag(weak, "JumpPad")
	local deathLength = play("Death")
	model:SetAttribute("Dead", true)

	-- Aura du boss pour ceux qui l'ont frappé.
	local aura = def.AuraDrop and Config.GetAura(def.AuraDrop)
	for player in fight.Damage do
		local data = player.Parent and PlayerData.Get(player)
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

	task.delay(deathLength + 2.5, function()
		model:Destroy()
	end)

	-- Boss tué vite = pluie plus longue.
	local rainDuration = def.VictoryRainDuration
	if result.FastKill then
		rainDuration = math.floor(rainDuration * (1 + (result.FastKill.Multiplier - 1) * 0.5))
	end
	EventUtil.StartTimer("BossRain", "💰 Butin de " .. def.Name, rainDuration)
	EventUtil.RainCoins({
		Duration = rainDuration,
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
	BossCombat.Cleanup()
	for _, model in CollectionService:GetTagged(TAG) do
		model:Destroy()
	end
end

return FantasyBoss
