--[[
	BossCombat.lua  (ModuleScript serveur)

	Tout ce qui est commun aux combats de boss (Roi des Nuages dans
	BossEvent.server.lua, Dragon / Démon / Golem dans FantasyBoss.lua) :

	  - dégâts progressifs : niveau + rebirths du joueur (Shared/BossCombatConfig)
	  - combos, coups critiques, super chute
	  - coup de grâce, bonus si le boss meurt vite, meilleur attaquant
	  - attaques : onde de choc, pluie de projectiles, charge, tornades
	  - phase de rage : attaques x2, plus rapides, parfois deux à la fois
	  - état du boss publié dans ReplicatedStorage.BossState (attributs),
	    lu par BossHUD.client.lua pour la barre de vie en haut de l'écran

	Messages "BossFX" envoyés aux clients par la remote GameEvent (en plus
	de ceux de FantasyBoss : Shockwave, Meteors, Knockback, Hit) :
	  { Kind = "Damage", Position, Amount, Crit, Combo, Super, UserId }
	  { Kind = "FinalBlow", Position, Color, PlayerName, BossName }
	  { Kind = "Hurt", Amount }                (au joueur touché seulement)
	  { Kind = "Charge", Origin, Direction, Length, Width, Start, Delay, Speed, Color }

	Utilisation :
	  local fight = BossCombat.Start({ Name, Title, Color, BarColor, RageColor,
	      BaseHP, HPPerPlayer, Lifetime, Center })
	  fight:Hit(player, drop, def, position)   -- quand un joueur retombe sur le point faible
	  fight:SetRage(true)
	  fight:Shockwave(def, center) / fight:Meteors(...) / fight:Charge(...) / fight:Tornadoes(...)
	  local result = fight:Finish(won)         -- annonces + primes, renvoie le résumé
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossCombatConfig = require(ReplicatedStorage.Shared.BossCombatConfig)
local EventUtil = require(script.Parent.EventUtil)
local PlayerData = require(script.Parent.Parent.Modules.PlayerData)

local BossCombat = {}
BossCombat.__index = BossCombat

local rng = Random.new()
local TORNADO_TAG = "BossTornado"

---------------------------------------------------------------------
-- État visible par les clients (barre de vie du HUD)
---------------------------------------------------------------------

local stateFolder = ReplicatedStorage:FindFirstChild("BossState")
if not stateFolder then
	stateFolder = Instance.new("Folder")
	stateFolder.Name = "BossState"
	stateFolder.Parent = ReplicatedStorage
end
stateFolder:SetAttribute("Active", false)

local effectsFolder = workspace:FindFirstChild("BossEffects")
if not effectsFolder then
	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "BossEffects"
	effectsFolder.Parent = workspace
end

---------------------------------------------------------------------
-- Puissance des joueurs
---------------------------------------------------------------------

function BossCombat.GetPower(player: Player): number
	local data = PlayerData.Get(player)
	if not data then
		return 1
	end
	return BossCombatConfig.GetPower(PlayerData.GetLevel(player), data.Rebirths or 0)
end

-- PV max : base + par joueur, multipliés selon la puissance moyenne des joueurs.
function BossCombat.ComputeMaxHP(baseHP: number, hpPerPlayer: number): number
	local players = Players:GetPlayers()
	local total = 0
	for _, player in players do
		total += BossCombat.GetPower(player)
	end
	local average = if #players > 0 then total / #players else 1
	local scale = 1 + (average - 1) * BossCombatConfig.HPScaleWithPower
	return math.floor((baseHP + hpPerPlayer * #players) * scale)
end

---------------------------------------------------------------------
-- Utilitaires
---------------------------------------------------------------------

-- Hauteur des pieds d'un joueur (le HumanoidRootPart est à ~3 studs du sol pour un perso x1).
function BossCombat.FeetY(root: BasePart): number
	local character = root.Parent :: Model
	return root.Position.Y - 3 * character:GetScale()
end

local function flatUnit(v: Vector3): Vector3
	local flat = Vector3.new(v.X, 0, v.Z)
	return if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(1, 0, 0)
end

local function formatNumber(n: number): string
	n = math.floor(n)
	if n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e4 then
		return string.format("%.1fk", n / 1e3)
	end
	return tostring(n)
end
BossCombat.FormatNumber = formatNumber

---------------------------------------------------------------------
-- Session de combat
---------------------------------------------------------------------

export type Options = {
	Name: string,
	Title: string,
	Color: Color3,
	BarColor: Color3,
	RageColor: Color3,
	BaseHP: number,
	HPPerPlayer: number,
	Lifetime: number,
	Center: Vector3,
}

function BossCombat.Start(options: Options)
	local self = setmetatable({}, BossCombat)
	self.Options = options
	self.MaxHP = BossCombat.ComputeMaxHP(options.BaseHP, options.HPPerPlayer)
	self.HP = self.MaxHP
	self.Raging = false
	self.StartedAt = os.clock()
	self.Damage = {} :: { [Player]: number }
	self.Combo = {} :: { [Player]: { Count: number, Last: number } }
	self.FinalBlow = nil :: Player?
	self.Threads = {} :: { thread }
	self.Ended = false

	local serverNow = workspace:GetServerTimeNow()
	stateFolder:SetAttribute("Title", options.Title)
	stateFolder:SetAttribute("Color", options.BarColor)
	stateFolder:SetAttribute("RageColor", options.RageColor)
	stateFolder:SetAttribute("MaxHP", self.MaxHP)
	stateFolder:SetAttribute("HP", self.HP)
	stateFolder:SetAttribute("Rage", false)
	stateFolder:SetAttribute("StartedAt", serverNow)
	stateFolder:SetAttribute("EndsAt", serverNow + options.Lifetime)
	stateFolder:SetAttribute("Top", "")
	stateFolder:SetAttribute("Result", "")
	stateFolder:SetAttribute("Active", true)
	return self
end

function BossCombat:IsAlive(): boolean
	return self.HP > 0 and not self.Ended
end

function BossCombat:Elapsed(): number
	return os.clock() - self.StartedAt
end

-- Classement des 3 meilleurs attaquants, envoyé au HUD sous forme de texte.
function BossCombat:_publishTop()
	local list = {}
	for player, damage in self.Damage do
		if player.Parent then
			table.insert(list, { Name = player.DisplayName, Damage = damage })
		end
	end
	table.sort(list, function(a, b)
		return a.Damage > b.Damage
	end)
	local parts = {}
	for i = 1, math.min(3, #list) do
		table.insert(parts, list[i].Name .. "=" .. formatNumber(list[i].Damage))
	end
	stateFolder:SetAttribute("Top", table.concat(parts, ";"))
end

function BossCombat:SetRage(on: boolean)
	self.Raging = on
	stateFolder:SetAttribute("Rage", on)
end

-- Un joueur retombe sur le point faible. `def` fournit Damage,
-- HeightBonusPerStud, MaxHeightBonus. Renvoie les dégâts infligés.
function BossCombat:Hit(player: Player, drop: number, def, position: Vector3): number
	if not self:IsAlive() then
		return 0
	end
	local hits = BossCombatConfig.Hits
	local now = os.clock()

	-- Combo
	local combo = self.Combo[player]
	if combo and now - combo.Last <= hits.ComboWindow then
		combo.Count += 1
		combo.Last = now
	else
		combo = { Count = 1, Last = now }
		self.Combo[player] = combo
	end
	local comboMult = math.min(hits.ComboMax, 1 + (combo.Count - 1) * hits.ComboBonus)

	-- Hauteur
	local heightMult = 1 + math.min(def.MaxHeightBonus, drop * def.HeightBonusPerStud)
	local super = drop >= hits.MeteorDropMin
	local superMult = if super then hits.MeteorDropMultiplier else 1

	-- Critique
	local critChance = math.min(hits.CritChanceMax, hits.CritChance + drop * hits.CritChancePerStud)
	local crit = rng:NextNumber() < critChance
	local critMult = if crit then hits.CritMultiplier else 1

	local damage = math.max(1, math.floor(def.Damage * heightMult * BossCombat.GetPower(player) * comboMult * superMult * critMult))
	damage = math.min(damage, math.ceil(self.HP)) -- pas de dégâts "dans le vide" pour le classement

	self.HP -= damage
	self.Damage[player] = (self.Damage[player] or 0) + damage
	stateFolder:SetAttribute("HP", math.max(0, math.ceil(self.HP)))
	self:_publishTop()

	EventUtil.Remote:FireAllClients("BossFX", {
		Kind = "Damage",
		Position = position,
		Amount = damage,
		Crit = crit,
		Combo = combo.Count,
		Super = super,
		UserId = player.UserId,
	})

	if self.HP <= 0 then
		self.FinalBlow = player
		EventUtil.Remote:FireAllClients("BossFX", {
			Kind = "FinalBlow",
			Position = position,
			Color = self.Options.Color,
			PlayerName = player.DisplayName,
			BossName = self.Options.Name,
		})
	end
	return damage
end

---------------------------------------------------------------------
-- Dégâts sur les joueurs
---------------------------------------------------------------------

-- Projette le joueur et lui retire des PV (x2 en rage).
-- kind : "Shockwave", "Meteor", "Charge" ou "Tornado" (voir PlayerDamage).
function BossCombat:Hurt(player: Player, kind: string, velocity: Vector3)
	local rage = BossCombatConfig.Rage
	if self.Raging then
		velocity = Vector3.new(velocity.X * rage.KnockMultiplier, velocity.Y * rage.KnockMultiplier, velocity.Z * rage.KnockMultiplier)
	end
	EventUtil.Remote:FireClient(player, "BossFX", { Kind = "Knockback", Velocity = velocity })

	local cfg = BossCombatConfig.PlayerDamage
	local amount = cfg[kind]
	if not cfg.Enabled or type(amount) ~= "number" then
		return
	end
	if self.Raging then
		amount *= rage.AttackDamageMultiplier
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or character:FindFirstChildOfClass("ForceField") then
		return
	end
	local floor = if cfg.CanKill then 0 else math.min(humanoid.Health, cfg.MinHealth)
	humanoid.Health = math.max(floor, humanoid.Health - amount)
	EventUtil.Remote:FireClient(player, "BossFX", { Kind = "Hurt", Amount = amount })
end

-- Recul horizontal + vertical (strength.X = horizontal, strength.Y = vertical).
local function knockVelocity(direction: Vector3, strength: Vector3): Vector3
	return flatUnit(direction) * strength.X + Vector3.new(0, strength.Y, 0)
end

---------------------------------------------------------------------
-- Attaques
---------------------------------------------------------------------

-- Onde de choc : anneau qui s'élargit au sol. On l'évite en sautant.
-- def : WaveSpeed, WaveRadius, WaveWidth, WaveHeight, WaveKnock, Color
function BossCombat:Shockwave(def, center: Vector3)
	local start = workspace:GetServerTimeNow()
	EventUtil.Remote:FireAllClients("BossFX", {
		Kind = "Shockwave",
		Origin = center,
		Start = start,
		Speed = def.WaveSpeed,
		Radius = def.WaveRadius,
		Color = if self.Raging then self.Options.RageColor else def.Color,
	})
	local touched: { [Player]: boolean } = {}
	local previous = 0
	while self:IsAlive() do
		local radius = (workspace:GetServerTimeNow() - start) * def.WaveSpeed
		if radius > def.WaveRadius then
			break
		end
		for _, player in Players:GetPlayers() do
			local root = EventUtil.GetAliveRoot(player)
			if root and not touched[player] then
				local offset = root.Position - center
				local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
				if distance <= radius and distance >= previous - def.WaveWidth then
					touched[player] = true
					if BossCombat.FeetY(root) < center.Y + def.WaveHeight then
						self:Hurt(player, "Shockwave", knockVelocity(offset, def.WaveKnock))
					end
				end
			end
		end
		previous = radius
		task.wait(0.05)
	end
end

-- Pluie de projectiles (feu, cristaux, éclairs...) : un cercle d'alerte
-- sous chaque joueur proche + quelques-uns au hasard.
-- def : MeteorDelay, MeteorRadius, MeteorExtra, RageMeteorExtra, MeteorKnock, Color, ArenaRadius, PadRadius
function BossCombat:Meteors(def, center: Vector3, from: Vector3?)
	local targets = {}
	for _, player in Players:GetPlayers() do
		local root = EventUtil.GetAliveRoot(player)
		if root and (root.Position - center).Magnitude < 170 then
			-- Vise là où le joueur sera dans une demi-seconde.
			local v = root.AssemblyLinearVelocity
			table.insert(targets, Vector3.new(root.Position.X + v.X * 0.5, center.Y, root.Position.Z + v.Z * 0.5))
		end
	end
	local extra = if self.Raging then def.RageMeteorExtra else def.MeteorExtra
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
		Color = if self.Raging then self.Options.RageColor else def.Color,
		From = from,
	})
	task.wait(def.MeteorDelay)
	if not self:IsAlive() then
		return
	end
	for _, player in Players:GetPlayers() do
		local root = EventUtil.GetAliveRoot(player)
		if root then
			for _, target in targets do
				local offset = root.Position - target
				local flat = Vector3.new(offset.X, 0, offset.Z)
				if flat.Magnitude <= def.MeteorRadius and BossCombat.FeetY(root) < target.Y + 14 then
					self:Hurt(player, "Meteor", knockVelocity(if flat.Magnitude > 0.5 then flat else root.Position - center, def.MeteorKnock))
					break
				end
			end
		end
	end
end

-- Le joueur vivant le plus proche de `center` (dans `range`).
local function nearestPlayer(center: Vector3, range: number): (Player?, BasePart?)
	local best, bestRoot, bestDistance = nil, nil, range
	for _, player in Players:GetPlayers() do
		local root = EventUtil.GetAliveRoot(player)
		if root then
			local distance = (root.Position - center).Magnitude
			if distance < bestDistance then
				best, bestRoot, bestDistance = player, root, distance
			end
		end
	end
	return best, bestRoot
end

-- Charge : un couloir rouge apparaît vers un joueur, puis le boss fonce
-- dedans (une silhouette lumineuse traverse le couloir). On l'évite en
-- sortant du couloir ou en SAUTANT au bon moment.
-- options (facultatif) : remplace les champs de BossCombatConfig.Charge
function BossCombat:Charge(origin: Vector3, options: { [string]: any }?)
	local cfg = setmetatable(table.clone(options or {}), { __index = BossCombatConfig.Charge }) :: any
	local _, targetRoot = nearestPlayer(origin, cfg.Length + 40)
	local direction = if targetRoot then flatUnit(targetRoot.Position - origin) else flatUnit(rng:NextUnitVector())
	local speed = cfg.Speed * (if self.Raging then BossCombatConfig.Rage.SpeedMultiplier else 1)
	local start = workspace:GetServerTimeNow()

	EventUtil.Remote:FireAllClients("BossFX", {
		Kind = "Charge",
		Origin = origin,
		Direction = direction,
		Length = cfg.Length,
		Width = cfg.Width,
		Start = start,
		Delay = cfg.Delay,
		Speed = speed,
		Color = if self.Raging then self.Options.RageColor else self.Options.Color,
	})

	task.wait(cfg.Delay)
	local touched: { [Player]: boolean } = {}
	local sweepStart = workspace:GetServerTimeNow()
	local previous = -cfg.Width
	while self:IsAlive() do
		local front = (workspace:GetServerTimeNow() - sweepStart) * speed
		for _, player in Players:GetPlayers() do
			local root = EventUtil.GetAliveRoot(player)
			if root and not touched[player] then
				local offset = root.Position - origin
				local along = offset:Dot(direction)
				local side = (Vector3.new(offset.X, 0, offset.Z) - direction * along).Magnitude
				if along >= previous - 4 and along <= front and along <= cfg.Length and side <= cfg.Width / 2 then
					touched[player] = true
					if BossCombat.FeetY(root) < origin.Y + cfg.DodgeHeight then
						-- Projeté sur le côté et vers l'avant.
						local sideDir = Vector3.new(offset.X, 0, offset.Z) - direction * along
						local push = direction + (if sideDir.Magnitude > 0.1 then sideDir.Unit else Vector3.zero) * 0.8
						self:Hurt(player, "Charge", knockVelocity(push, cfg.Knock))
					end
				end
			end
		end
		if front > cfg.Length then
			break
		end
		previous = front
		task.wait(0.04)
	end
end

-- Tornades : elles apparaissent autour du boss et poursuivent les joueurs.
-- Une tornade qui touche un joueur l'aspire vers le ciel en le faisant tourner.
-- Les clients (BossHUD.client.lua) ajoutent les effets aux pièces taguées BossTornado.
function BossCombat:Tornadoes(center: Vector3, arenaRadius: number, color: Color3?, options: { [string]: any }?)
	local cfg = setmetatable(table.clone(options or {}), { __index = BossCombatConfig.Tornado }) :: any
	local count = cfg.Count + (if self.Raging then cfg.RageExtra else 0)
	local speed = cfg.Speed * (if self.Raging then BossCombatConfig.Rage.SpeedMultiplier else 1)
	local tint = color or self.Options.Color
	if self.Raging then
		tint = self.Options.RageColor
	end

	local tornadoes = {}
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local position = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (arenaRadius * 0.7)
		local part = Instance.new("Part")
		part.Name = "Tornado"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(cfg.Radius * 2, cfg.Height, cfg.Radius * 2)
		part.CFrame = CFrame.new(position + Vector3.new(0, cfg.Height / 2, 0))
		part:SetAttribute("Color", tint)
		part:SetAttribute("Radius", cfg.Radius)
		part.Parent = effectsFolder
		CollectionService:AddTag(part, TORNADO_TAG)
		-- Chaque tornade ondule un peu pour ne pas suivre toutes le même chemin.
		table.insert(tornadoes, { Part = part, Position = position, Phase = rng:NextNumber(0, math.pi * 2), Hit = {} })
	end

	local finish = os.clock() + cfg.Duration
	local last = os.clock()
	while self:IsAlive() and os.clock() < finish do
		local now = os.clock()
		local dt = now - last
		last = now
		for _, t in tornadoes do
			local _, targetRoot = nearestPlayer(t.Position, cfg.Range)
			local wobble = Vector3.new(math.cos(now * 1.7 + t.Phase), 0, math.sin(now * 1.3 + t.Phase)) * 0.6
			local move = wobble
			if targetRoot then
				move += flatUnit(targetRoot.Position - t.Position)
			end
			t.Position += flatUnit(move) * speed * dt
			-- Elles ne s'éloignent pas trop de l'arène.
			local fromCenter = Vector3.new(t.Position.X - center.X, 0, t.Position.Z - center.Z)
			local maxDistance = arenaRadius * 2.2
			if fromCenter.Magnitude > maxDistance then
				t.Position = Vector3.new(center.X, t.Position.Y, center.Z) + fromCenter.Unit * maxDistance
			end
			t.Part.CFrame = CFrame.new(t.Position + Vector3.new(0, cfg.Height / 2, 0)) * CFrame.Angles(0, now * 4, 0)

			for _, player in Players:GetPlayers() do
				local root = EventUtil.GetAliveRoot(player)
				if root and now - (t.Hit[player] or 0) > cfg.HitCooldown then
					local offset = root.Position - t.Position
					local flat = Vector3.new(offset.X, 0, offset.Z)
					local feet = BossCombat.FeetY(root)
					if flat.Magnitude <= cfg.Radius and feet < t.Position.Y + cfg.Height and feet > t.Position.Y - 4 then
						t.Hit[player] = now
						-- Aspiré vers le haut en tournant autour de la tornade.
						local tangent = Vector3.new(-flat.Z, 0, flat.X)
						local spin = if tangent.Magnitude > 0.1 then tangent.Unit * 35 else Vector3.zero
						self:Hurt(player, "Tornado", spin + Vector3.new(0, cfg.Lift, 0))
					end
				end
			end
		end
		task.wait(0.03)
	end
	for _, t in tornadoes do
		t.Part:Destroy()
	end
end

-- Lance une attaque dans un nouveau fil (le combat continue pendant ce temps).
function BossCombat:Spawn(fn: () -> ())
	local thread = task.spawn(function()
		local ok, err = pcall(fn)
		if not ok then
			warn("[BossCombat] Erreur dans une attaque :", err)
		end
	end)
	table.insert(self.Threads, thread)
end

---------------------------------------------------------------------
-- Fin du combat
---------------------------------------------------------------------

-- Annonces + primes. `participantSeconds` = prime de base en secondes de revenu,
-- `mvpMultiplier` = prime multipliée pour le meilleur attaquant.
-- Renvoie { Won, Elapsed, FastKill, MVP, MVPDamage, FinalBlow }.
function BossCombat:Finish(won: boolean, participantSeconds: number, mvpMultiplier: number)
	self.Ended = true
	for _, tornado in effectsFolder:GetChildren() do
		tornado:Destroy()
	end
	local elapsed = self:Elapsed()
	local result = { Won = won, Elapsed = elapsed, FastKill = nil, MVP = nil, MVPDamage = 0, FinalBlow = self.FinalBlow }
	stateFolder:SetAttribute("HP", math.max(0, math.ceil(self.HP)))

	if not won then
		stateFolder:SetAttribute("Result", "Escaped")
		task.delay(3, function()
			stateFolder:SetAttribute("Active", false)
		end)
		return result
	end

	local mvp: Player? = nil
	local mvpDamage = 0
	for player, damage in self.Damage do
		if player.Parent and damage > mvpDamage then
			mvp, mvpDamage = player, damage
		end
	end
	result.MVP, result.MVPDamage = mvp, mvpDamage

	local tier = BossCombatConfig.GetFastKill(elapsed)
	result.FastKill = tier
	local fastMult = if tier then tier.Multiplier else 1

	local name = self.Options.Name
	if self.FinalBlow and self.FinalBlow.Parent then
		EventUtil.Announce(string.format("⚔️ COUP DE GRÂCE de %s sur %s !", self.FinalBlow.DisplayName, name), self.Options.Color, { Duration = 4 })
		EventUtil.GiveBonus(self.FinalBlow, EventUtil.IncomeFor(self.FinalBlow, BossCombatConfig.FinalBlowSeconds))
	end

	local capitalized = string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
	local message = string.format("💥 %s est vaincu en %d s ! Pluie de pièces pour tout le monde !", capitalized, math.floor(elapsed))
	if tier then
		message ..= string.format(" %s : primes x%s !", tier.Label, tostring(tier.Multiplier))
	end
	if mvp then
		message ..= string.format(" Meilleur attaquant : %s (%s dégâts)", mvp.DisplayName, formatNumber(mvpDamage))
	end
	task.delay(2, function()
		EventUtil.Announce(message, self.Options.Color, { Duration = 7 })
	end)

	for player in self.Damage do
		if player.Parent then
			local prime = EventUtil.IncomeFor(player, participantSeconds) * fastMult
			if player == mvp then
				prime *= mvpMultiplier
			end
			EventUtil.GiveBonus(player, prime)
		end
	end

	stateFolder:SetAttribute("Result", if tier then "Victory:" .. tier.Label else "Victory")
	task.delay(5, function()
		stateFolder:SetAttribute("Active", false)
	end)
	return result
end

-- Nettoyage après une erreur.
function BossCombat.Cleanup()
	for _, child in effectsFolder:GetChildren() do
		child:Destroy()
	end
	stateFolder:SetAttribute("Active", false)
end

return BossCombat
