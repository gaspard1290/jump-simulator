--[[
	BossHUD.client.lua  (LocalScript)

	Tout l'affichage "combat de boss" côté joueur, pour TOUS les boss
	(Roi des Nuages, Dragon, Démon, Golem) :

	  - grande barre de vie en haut de l'écran, visible par tous les joueurs,
	    lue dans les attributs de ReplicatedStorage.BossState (Events/BossCombat.lua) :
	    PV avec traînée blanche, RAGE, chrono, palier du bonus de vitesse,
	    top 3 des attaquants et ta puissance (niveau + rebirths)
	  - chiffres de dégâts flottants (critiques, combos, super chute)
	  - annonce du COUP DE GRÂCE (bandeau + secousse de caméra)
	  - flash rouge quand le boss te touche
	  - effets des nouvelles attaques : charge (couloir + ruée) et tornades
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BossCombatConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BossCombatConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local state = ReplicatedStorage:WaitForChild("BossState", 60)

local PANEL = Color3.fromRGB(24, 26, 40)
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 215, 70)
local CRIT = Color3.fromRGB(255, 190, 40)

local function now(): number
	return workspace:GetServerTimeNow()
end

local function create(className: string, props: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className)
	for key, value in props do
		(instance :: any)[key] = value
	end
	instance.Parent = parent
	return instance
end

local function label(props: { [string]: any }, parent: Instance): TextLabel
	props.BackgroundTransparency = 1
	props.Font = props.Font or Enum.Font.FredokaOne
	props.TextColor3 = props.TextColor3 or WHITE
	props.TextStrokeTransparency = props.TextStrokeTransparency or 0.3
	props.TextScaled = true
	return create("TextLabel", props, parent)
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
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

---------------------------------------------------------------------
-- Barre de vie en haut de l'écran
---------------------------------------------------------------------

local gui = create("ScreenGui", {
	Name = "BossHUD",
	ResetOnSpawn = false,
	DisplayOrder = 25,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local panel = create("Frame", {
	Name = "BossBar",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, -120),
	Size = UDim2.new(0.62, 0, 0, 74),
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.12,
	BorderSizePixel = 0,
	Visible = false,
}, gui)
create("UISizeConstraint", { MaxSize = Vector2.new(720, 74), MinSize = Vector2.new(300, 74) }, panel)
create("UICorner", { CornerRadius = UDim.new(0, 14) }, panel)
local panelStroke = create("UIStroke", { Thickness = 3, Color = GOLD }, panel)

local title = label({ Name = "Title", Position = UDim2.fromOffset(12, 4), Size = UDim2.new(0.6, -12, 0, 24), TextXAlignment = Enum.TextXAlignment.Left }, panel)
local rageTag = label({
	Name = "Rage",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 4),
	Size = UDim2.new(0.4, -12, 0, 24),
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = "",
}, panel)

local back = create("Frame", {
	Name = "Back",
	Position = UDim2.fromOffset(12, 30),
	Size = UDim2.new(1, -24, 0, 20),
	BackgroundColor3 = Color3.fromRGB(12, 12, 20),
	BorderSizePixel = 0,
	ClipsDescendants = true,
}, panel)
create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, back)
local ghost = create("Frame", { Name = "Ghost", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, back)
create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, ghost)
local fill = create("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = GOLD, BorderSizePixel = 0, ZIndex = 2 }, back)
create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, fill)
create("UIGradient", {
	Color = ColorSequence.new(WHITE, Color3.fromRGB(190, 190, 190)),
	Rotation = 90,
}, fill)
-- Repère de la rage (50 %)
create("Frame", {
	Name = "RageMark",
	Position = UDim2.new(0.5, -1, 0, 0),
	Size = UDim2.new(0, 2, 1, 0),
	BackgroundColor3 = WHITE,
	BackgroundTransparency = 0.4,
	BorderSizePixel = 0,
	ZIndex = 3,
}, back)
local hpText = label({ Name = "HP", Size = UDim2.fromScale(1, 1), ZIndex = 4, TextStrokeTransparency = 0 }, back)

local infoLeft = label({
	Name = "Info",
	Position = UDim2.fromOffset(12, 52),
	Size = UDim2.new(0.5, -12, 0, 18),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Color3.fromRGB(220, 225, 240),
}, panel)
local infoRight = label({
	Name = "Power",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 52),
	Size = UDim2.new(0.5, -12, 0, 18),
	TextXAlignment = Enum.TextXAlignment.Right,
	TextColor3 = GOLD,
}, panel)

-- Top 3 des attaquants, sous la barre à droite.
local topBox = create("Frame", {
	Name = "Top",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, 0, 1, 6),
	Size = UDim2.fromOffset(210, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.25,
	BorderSizePixel = 0,
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 10) }, topBox)
create("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, topBox)
create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }, topBox)
local topRows = {}
for i = 1, 3 do
	topRows[i] = label({ Name = "Row" .. i, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 17), TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, topBox)
end

-- La colonne d'annonces (EventsUI) descend sous la barre pendant le combat.
local function shiftEventsColumn(active: boolean)
	local eventsGui = playerGui:FindFirstChild("EventsUI")
	local column = eventsGui and eventsGui:FindFirstChild("Column")
	if column and column:IsA("GuiObject") then
		if active then
			if column:GetAttribute("OriginalPosition") == nil then
				column:SetAttribute("OriginalPosition", column.Position)
			end
			column.Position = UDim2.new(0.5, 0, 0, 150)
		else
			local original = column:GetAttribute("OriginalPosition")
			if typeof(original) == "UDim2" then
				column.Position = original
			end
		end
	end
end

local shownRatio = 1
local ghostRatio = 1
local ghostHoldUntil = 0

local function myPower(): number
	local stats = player:FindFirstChild("leaderstats")
	local level = stats and stats:FindFirstChild("Niveau")
	local rebirths = stats and stats:FindFirstChild("Rebirths")
	return BossCombatConfig.GetPower(level and level.Value or 1, rebirths and rebirths.Value or 0)
end

local function refreshStatic()
	if not state then
		return
	end
	local active = state:GetAttribute("Active") == true
	if active and not panel.Visible then
		panel.Visible = true
		shownRatio, ghostRatio = 1, 1
		panel.Position = UDim2.new(0.5, 0, 0, -120)
		TweenService:Create(panel, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 0, 6),
		}):Play()
		shiftEventsColumn(true)
	elseif not active and panel.Visible then
		local tween = TweenService:Create(panel, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0.5, 0, 0, -120),
		})
		tween:Play()
		tween.Completed:Once(function()
			if state:GetAttribute("Active") ~= true then
				panel.Visible = false
				shiftEventsColumn(false)
			end
		end)
	end

	local rage = state:GetAttribute("Rage") == true
	local color = state:GetAttribute(if rage then "RageColor" else "Color")
	color = if typeof(color) == "Color3" then color else GOLD
	fill.BackgroundColor3 = color
	panelStroke.Color = color
	title.Text = tostring(state:GetAttribute("Title") or "Boss")
	rageTag.Text = if rage then "🔥 RAGE x2" else ""
	rageTag.TextColor3 = color

	local top = tostring(state:GetAttribute("Top") or "")
	local i = 0
	for entry in string.gmatch(top, "[^;]+") do
		i += 1
		if i > 3 then
			break
		end
		local name, damage = string.match(entry, "^(.*)=(.*)$")
		local medal = ({ "🥇", "🥈", "🥉" })[i]
		topRows[i].Text = string.format("%s %s  %s", medal, name or "?", damage or "")
		topRows[i].TextColor3 = if name == player.DisplayName then GOLD else WHITE
	end
	for j = i + 1, 3 do
		topRows[j].Text = ""
	end
	topBox.Visible = i > 0

	local result = tostring(state:GetAttribute("Result") or "")
	if result == "Escaped" then
		rageTag.Text = "💨 ENFUI"
	elseif string.sub(result, 1, 7) == "Victory" then
		rageTag.Text = "🏆 VAINCU"
		rageTag.TextColor3 = GOLD
	end
end

if state then
	state.AttributeChanged:Connect(function(name: string)
		if name == "HP" then
			ghostHoldUntil = os.clock() + 0.45
		end
		refreshStatic()
	end)
	refreshStatic()
end

-- Animation de la barre, chrono, bonus de vitesse et puissance.
RunService.RenderStepped:Connect(function(dt: number)
	if not state or not panel.Visible then
		return
	end
	local hp = tonumber(state:GetAttribute("HP")) or 0
	local maxHP = math.max(1, tonumber(state:GetAttribute("MaxHP")) or 1)
	local ratio = math.clamp(hp / maxHP, 0, 1)
	shownRatio += (ratio - shownRatio) * math.min(1, dt * 14)
	if os.clock() > ghostHoldUntil then
		ghostRatio += (shownRatio - ghostRatio) * math.min(1, dt * 4)
	end
	ghostRatio = math.max(ghostRatio, shownRatio)
	fill.Size = UDim2.fromScale(shownRatio, 1)
	ghost.Size = UDim2.fromScale(ghostRatio, 1)
	hpText.Text = string.format("%s / %s", formatNumber(hp), formatNumber(maxHP))

	local startedAt = tonumber(state:GetAttribute("StartedAt")) or now()
	local endsAt = tonumber(state:GetAttribute("EndsAt")) or now()
	local elapsed = now() - startedAt
	local info = "⏱ " .. formatTime(endsAt - now())
	if state:GetAttribute("Result") == "" then
		local tier = BossCombatConfig.GetFastKill(elapsed)
		if tier then
			info ..= string.format("   %s x%s : %s", tier.Label, tostring(tier.Multiplier), formatTime(tier.Seconds - elapsed))
		end
	end
	infoLeft.Text = info
	infoRight.Text = string.format("💪 Ta puissance x%.2f", myPower())
end)

---------------------------------------------------------------------
-- Chiffres de dégâts, coup de grâce, flash rouge
---------------------------------------------------------------------

local function floatingText(position: Vector3, text: string, color: Color3, size: number, sub: string?)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = workspace.Terrain

	local billboard = create("BillboardGui", {
		Size = UDim2.fromScale(size * 2.2, size),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 400,
		StudsOffsetWorldSpace = Vector3.new(math.random(-40, 40) / 10, 3, 0),
	}, anchor)
	local main = label({ Size = UDim2.fromScale(1, if sub then 0.7 else 1), Text = text, TextColor3 = color, TextStrokeTransparency = 0 }, billboard)
	local subLabel: TextLabel? = nil
	if sub then
		subLabel = label({ Position = UDim2.fromScale(0, 0.68), Size = UDim2.fromScale(1, 0.32), Text = sub, TextColor3 = WHITE, TextStrokeTransparency = 0 }, billboard)
	end
	-- Le chiffre "pop" : il grossit d'un coup puis monte en s'effaçant.
	local targetSize = billboard.Size
	billboard.Size = UDim2.fromScale(targetSize.X.Scale * 0.3, targetSize.Y.Scale * 0.3)
	TweenService:Create(billboard, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = targetSize }):Play()
	TweenService:Create(billboard, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = billboard.StudsOffsetWorldSpace + Vector3.new(0, 9, 0),
	}):Play()
	task.delay(0.55, function()
		local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(main, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		if subLabel then
			TweenService:Create(subLabel, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
	Debris:AddItem(anchor, 1.2)
end

local camera = workspace.CurrentCamera
local shakeUntil = 0
local shakeStrength = 0

local function shake(strength: number, duration: number)
	shakeStrength = math.max(shakeStrength, strength)
	shakeUntil = math.max(shakeUntil, os.clock() + duration)
end

RunService:BindToRenderStep("BossShake", Enum.RenderPriority.Camera.Value + 1, function()
	local left = shakeUntil - os.clock()
	if left <= 0 then
		shakeStrength = 0
		return
	end
	local s = shakeStrength * math.min(1, left * 3)
	camera = workspace.CurrentCamera
	camera.CFrame *= CFrame.Angles(math.rad(math.random(-10, 10) / 10 * s), math.rad(math.random(-10, 10) / 10 * s), 0)
end)

local function onDamage(data)
	local mine = data.UserId == player.UserId
	local color = if data.Crit then CRIT elseif mine then WHITE else Color3.fromRGB(200, 205, 220)
	local text = "-" .. formatNumber(data.Amount)
	local subs = {}
	if data.Super then
		table.insert(subs, "☄️ SUPER CHUTE")
	end
	if data.Crit then
		text = "💥 " .. text
		table.insert(subs, "CRITIQUE !")
	end
	if (data.Combo or 1) >= 2 then
		table.insert(subs, "COMBO x" .. data.Combo)
	end
	local size = if mine then 5 else 3
	if data.Crit then
		size += 1.5
	end
	floatingText(data.Position, text, color, size, if #subs > 0 then table.concat(subs, "  ") else nil)
	if mine then
		shake(if data.Crit then 1.2 else 0.5, 0.18)
	end
end

-- Bandeau "COUP DE GRÂCE" au centre de l'écran.
local finalBanner = create("Frame", {
	Name = "FinalBlow",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.36),
	Size = UDim2.new(0.7, 0, 0, 110),
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
create("UISizeConstraint", { MaxSize = Vector2.new(760, 110) }, finalBanner)
local finalScale = create("UIScale", { Scale = 1 }, finalBanner)
local finalTitle = label({ Size = UDim2.new(1, 0, 0.62, 0), Text = "⚔️ COUP DE GRÂCE !", TextColor3 = GOLD, TextStrokeTransparency = 0 }, finalBanner)
local finalSub = label({ Position = UDim2.fromScale(0, 0.62), Size = UDim2.new(1, 0, 0.38, 0), TextStrokeTransparency = 0 }, finalBanner)

local function onFinalBlow(data)
	finalSub.Text = string.format("%s achève %s !", tostring(data.PlayerName), tostring(data.BossName))
	finalTitle.TextColor3 = if typeof(data.Color) == "Color3" then data.Color else GOLD
	finalBanner.Visible = true
	finalTitle.TextTransparency = 0
	finalSub.TextTransparency = 0
	finalScale.Scale = 2.4
	TweenService:Create(finalScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	shake(2.2, 0.6)

	-- Ralenti visuel : la caméra "zoome" un instant.
	camera = workspace.CurrentCamera
	local fov = camera.FieldOfView
	camera.FieldOfView = fov - 12
	TweenService:Create(camera, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = fov }):Play()

	if typeof(data.Position) == "Vector3" then
		local anchor = Instance.new("Attachment")
		anchor.WorldPosition = data.Position
		anchor.Parent = workspace.Terrain
		local emitter = create("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Color = ColorSequence.new(WHITE, finalTitle.TextColor3),
			LightEmission = 1,
			Size = NumberSequence.new(4, 0),
			Lifetime = NumberRange.new(0.8, 1.6),
			Speed = NumberRange.new(40, 90),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 2,
			Rate = 0,
		}, anchor)
		emitter:Emit(160)
		Debris:AddItem(anchor, 2.5)
	end

	task.delay(2.6, function()
		local info = TweenInfo.new(0.5)
		TweenService:Create(finalTitle, info, { TextTransparency = 1 }):Play()
		local tween = TweenService:Create(finalSub, info, { TextTransparency = 1 })
		tween:Play()
		tween.Completed:Wait()
		finalBanner.Visible = false
	end)
end

-- Flash rouge sur les bords de l'écran quand on est touché.
local vignette = create("Frame", {
	Name = "Hurt",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 30, 30),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 0,
}, create("ScreenGui", { Name = "BossHurt", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 24 }, playerGui))
create("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.25, 0.85),
		NumberSequenceKeypoint.new(0.75, 0.85),
		NumberSequenceKeypoint.new(1, 0),
	}),
}, vignette)

local function onHurt(data)
	vignette.BackgroundTransparency = 0.35
	TweenService:Create(vignette, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	shake(1.5, 0.3)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		floatingText(root.Position + Vector3.new(0, 3, 0), "-" .. tostring(data.Amount) .. " ❤", Color3.fromRGB(255, 80, 80), 3)
	end
end

---------------------------------------------------------------------
-- Effets des nouvelles attaques
---------------------------------------------------------------------

local fxFolder = Instance.new("Folder")
fxFolder.Name = "BossHUDEffects"
fxFolder.Parent = workspace

local function neonPart(props: { [string]: any }): Part
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Material = props.Material or Enum.Material.Neon
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	return create("Part", props, fxFolder)
end

-- Charge : couloir d'alerte qui se remplit, puis une silhouette lumineuse fonce dedans.
local function onCharge(data)
	local origin: Vector3 = data.Origin
	local direction: Vector3 = data.Direction
	local color: Color3 = data.Color
	local length: number = data.Length
	local width: number = data.Width
	local frame = CFrame.lookAt(origin, origin + direction)
	local remaining = math.max(0.1, data.Delay - (now() - data.Start))

	local lane = neonPart({
		Color = Color3.fromRGB(255, 50, 50),
		Transparency = 0.7,
		Size = Vector3.new(width, 0.2, length),
		CFrame = frame * CFrame.new(0, 0.15, -length / 2),
	})
	local laneFill = neonPart({
		Color = Color3.fromRGB(255, 90, 60),
		Transparency = 0.35,
		Size = Vector3.new(width, 0.25, 0.5),
		CFrame = frame * CFrame.new(0, 0.2, -0.25),
	})
	TweenService:Create(laneFill, TweenInfo.new(remaining, Enum.EasingStyle.Linear), {
		Size = Vector3.new(width, 0.25, length),
		CFrame = frame * CFrame.new(0, 0.2, -length / 2),
	}):Play()
	-- Flèches au sol
	for i = 1, 4 do
		local arrow = neonPart({
			Color = WHITE,
			Transparency = 0.4,
			Size = Vector3.new(width * 0.5, 0.3, 2),
			CFrame = frame * CFrame.new(0, 0.3, -length * i / 5) * CFrame.Angles(0, math.rad(45), 0),
		})
		Debris:AddItem(arrow, remaining)
	end

	task.delay(remaining, function()
		laneFill:Destroy()
		-- La ruée : un bélier lumineux avec une traînée.
		local ram = neonPart({
			Shape = Enum.PartType.Ball,
			Color = color,
			Transparency = 0.15,
			Size = Vector3.new(width * 0.9, width * 0.9, width * 0.9),
			CFrame = frame * CFrame.new(0, width * 0.4, 0),
		})
		local a0 = create("Attachment", { Position = Vector3.new(0, width * 0.4, 0) }, ram)
		local a1 = create("Attachment", { Position = Vector3.new(0, -width * 0.4, 0) }, ram)
		create("Trail", {
			Attachment0 = a0,
			Attachment1 = a1,
			Lifetime = 0.35,
			LightEmission = 1,
			Color = ColorSequence.new(WHITE, color),
			Transparency = NumberSequence.new(0.1, 1),
		}, ram)
		create("PointLight", { Color = color, Range = 30, Brightness = 3 }, ram)
		local duration = length / math.max(1, data.Speed)
		local started = os.clock()
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local k = math.clamp((os.clock() - started) / duration, 0, 1)
			ram.CFrame = frame * CFrame.new(0, width * 0.4, -length * k)
			if k >= 1 then
				connection:Disconnect()
				ram:Destroy()
				lane:Destroy()
			end
		end)
		shake(0.8, 0.4)
	end)
end

-- Tornades : le serveur déplace une pièce invisible taguée BossTornado,
-- on y accroche des anneaux qui tournent et de la fumée.
local tornadoes: { [BasePart]: { Rings: { Part }, Anchor: Attachment } } = {}

local function addTornado(part: Instance)
	if not part:IsA("BasePart") or tornadoes[part] then
		return
	end
	local color = part:GetAttribute("Color")
	color = if typeof(color) == "Color3" then color else Color3.fromRGB(210, 220, 240)
	local radius = tonumber(part:GetAttribute("Radius")) or 7
	local rings = {}
	for i = 1, 7 do
		local k = (i - 1) / 6
		table.insert(
			rings,
			neonPart({
				Shape = Enum.PartType.Cylinder,
				Color = color:Lerp(WHITE, 0.3 * (1 - k)),
				Transparency = 0.45 + 0.2 * k,
				Size = Vector3.new(1.2, radius * (0.7 + k * 1.6), radius * (0.7 + k * 1.6)),
			})
		)
	end
	local anchor = create("Attachment", { Position = Vector3.new(0, -part.Size.Y / 2, 0) }, part)
	create("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(color),
		Size = NumberSequence.new(4, 10),
		Transparency = NumberSequence.new(0.4, 1),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(10, 20),
		SpreadAngle = Vector2.new(25, 25),
		EmissionDirection = Enum.NormalId.Top,
		Rate = 30,
	}, anchor)
	tornadoes[part] = { Rings = rings, Anchor = anchor }
end

local function removeTornado(part: Instance)
	local entry = tornadoes[part :: BasePart]
	if entry then
		for _, ring in entry.Rings do
			ring:Destroy()
		end
		tornadoes[part :: BasePart] = nil
	end
end

CollectionService:GetInstanceAddedSignal("BossTornado"):Connect(addTornado)
CollectionService:GetInstanceRemovedSignal("BossTornado"):Connect(removeTornado)
for _, part in CollectionService:GetTagged("BossTornado") do
	addTornado(part)
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for part, entry in tornadoes do
		if not part.Parent then
			removeTornado(part)
			continue
		end
		local base = part.Position - Vector3.new(0, part.Size.Y / 2, 0)
		local count = #entry.Rings
		for i, ring in entry.Rings do
			local k = (i - 1) / (count - 1)
			local sway = Vector3.new(math.cos(t * 3 + i * 0.7), 0, math.sin(t * 3 + i * 0.7)) * (k * 2.5)
			ring.CFrame = CFrame.new(base + Vector3.new(0, k * part.Size.Y, 0) + sway)
				* CFrame.Angles(0, t * (8 - i * 0.6), 0)
				* CFrame.Angles(0, 0, math.rad(90))
		end
	end
end)

---------------------------------------------------------------------
-- Réception des messages du serveur
---------------------------------------------------------------------

local GameEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GameEvent", 30)
if GameEvent and GameEvent:IsA("RemoteEvent") then
	GameEvent.OnClientEvent:Connect(function(action: string, data: any)
		if action ~= "BossFX" or typeof(data) ~= "table" then
			return
		end
		if data.Kind == "Damage" then
			onDamage(data)
		elseif data.Kind == "FinalBlow" then
			onFinalBlow(data)
		elseif data.Kind == "Hurt" then
			onHurt(data)
		elseif data.Kind == "Charge" then
			onCharge(data)
		end
	end)
end
