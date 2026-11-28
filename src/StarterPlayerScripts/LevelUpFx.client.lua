--[[
	LevelUpFx.client.lua  (LocalScript) — v3

	Effets des montées de niveau et des renaissances, envoyés par le
	serveur (Modules/LevelUpFx.lua) via le RemoteEvent "LevelUpFx" :

	  Pour TOUS les joueurs (on voit les autres monter de niveau) :
	    - colonne de lumière néon qui jaillit du personnage
	    - explosion d'étincelles + onde au sol
	    - message stylé dans le chat
	  Pour SOI uniquement :
	    - flash doré à l'écran + petit "zoom" de caméra
	    - pastille "🚀 SAUT +50 %" avec compte à rebours pendant le boost

	La fanfare du level up reste jouée par GameSounds.client.lua.
	Réglages : Config.LevelUpFx et Config.RebirthTiers.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local FxRemote: RemoteEvent = Remotes:WaitForChild("LevelUpFx") :: RemoteEvent

local SETTINGS = Config.LevelUpFx
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FONT = Enum.Font.FredokaOne
local GOLD = Color3.fromRGB(255, 215, 60)

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

---------------------------------------------------------------------
-- Chat
---------------------------------------------------------------------

local function escapeRichText(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- parts = { {texte, couleur}, ... } : chaque morceau a sa couleur.
local function postToChat(parts: { { any } })
	task.spawn(function()
		pcall(function()
			if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
				local channels = TextChatService:WaitForChild("TextChannels", 10)
				local general = channels and channels:WaitForChild("RBXGeneral", 10)
				if general then
					local rich = {}
					for _, part in parts do
						table.insert(rich, string.format('<font color="#%s">%s</font>', (part[2] :: Color3):ToHex(), escapeRichText(part[1])))
					end
					(general :: TextChannel):DisplaySystemMessage("<b>" .. table.concat(rich) .. "</b>")
				end
			else
				local plain = {}
				for _, part in parts do
					table.insert(plain, part[1])
				end
				StarterGui:SetCore("ChatMakeSystemMessage", {
					Text = table.concat(plain),
					Color = parts[1][2],
					Font = Enum.Font.SourceSansBold,
				})
			end
		end)
	end)
end

---------------------------------------------------------------------
-- Effets 3D autour d'un personnage
---------------------------------------------------------------------

local function burstAt(character: Model, color: Color3, color2: Color3, strength: number)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local scale = character:GetScale()
	local feetY = root.Position.Y - 3 * scale

	-- 1) Colonne de lumière (cylindre néon qui monte puis s'efface)
	local column = Instance.new("Part")
	column.Name = "LevelUpColumn"
	column.Shape = Enum.PartType.Cylinder
	column.Material = Enum.Material.Neon
	column.Color = color
	column.Anchored = true
	column.CanCollide = false
	column.CanQuery = false
	column.CanTouch = false
	column.CastShadow = false
	column.Transparency = 0.25
	local radius = 3.2 * scale
	column.Size = Vector3.new(1, radius * 2, radius * 2)
	-- Cylindre : l'axe est X, on le tourne pour qu'il soit vertical.
	column.CFrame = CFrame.new(root.Position.X, feetY, root.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
	column.Parent = workspace
	local height = 40 * scale * strength
	tween(column, 0.35, {
		Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(root.Position.X, feetY + height / 2, root.Position.Z) * CFrame.Angles(0, 0, math.rad(90)),
	}, Enum.EasingStyle.Quart)
	task.delay(0.35, function()
		tween(column, 0.6, { Transparency = 1, Size = Vector3.new(height * 1.1, 0.2, 0.2) })
	end)

	-- 2) Onde au sol (anneau qui s'agrandit)
	local wave = Instance.new("Part")
	wave.Name = "LevelUpWave"
	wave.Shape = Enum.PartType.Cylinder
	wave.Material = Enum.Material.Neon
	wave.Color = color2
	wave.Anchored = true
	wave.CanCollide = false
	wave.CanQuery = false
	wave.CanTouch = false
	wave.CastShadow = false
	wave.Transparency = 0.2
	wave.Size = Vector3.new(0.3, 2, 2)
	wave.CFrame = CFrame.new(root.Position.X, feetY + 0.2, root.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
	wave.Parent = workspace
	local waveSize = 26 * scale * strength
	tween(wave, 0.8, { Size = Vector3.new(0.3, waveSize, waveSize), Transparency = 1 }, Enum.EasingStyle.Quart)

	-- 3) Explosion d'étincelles
	local attachment = Instance.new("Attachment")
	attachment.Name = "LevelUpBurst"
	attachment.Parent = root
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SPARKLE
	emitter.Color = ColorSequence.new(color, color2)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Enabled = false
	emitter.Lifetime = NumberRange.new(0.8, 1.6)
	emitter.Speed = NumberRange.new(14 * scale, 30 * scale)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3
	emitter.Acceleration = Vector3.new(0, -10 * scale, 0)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9 * scale),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = attachment
	emitter:Emit(math.floor(SETTINGS.BurstParticles * strength))

	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 6
	light.Range = 30 * scale
	light.Parent = attachment
	tween(light, 1.2, { Brightness = 0 })

	task.delay(2, function()
		column:Destroy()
		wave:Destroy()
		attachment:Destroy()
	end)
end

---------------------------------------------------------------------
-- Flash d'écran + boost (joueur local)
---------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "LevelUpFx"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 45 -- sous l'écran "NIVEAU X ATTEINT" (50)
gui.Parent = player:WaitForChild("PlayerGui")

local flash = Instance.new("Frame")
flash.Name = "Flash"
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundColor3 = SETTINGS.FlashColor
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.Parent = gui

local baseFov = 70
local fovUntil = 0

local function screenFlash(color: Color3)
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = 0.25
	tween(flash, 0.7, { BackgroundTransparency = 1 })

	-- "Coup de zoom" de la caméra
	-- (on retient le FOV de base : deux level up d'affilée ne doivent pas
	-- laisser la caméra zoomée)
	local camera = workspace.CurrentCamera
	if camera then
		if fovUntil < os.clock() then
			baseFov = camera.FieldOfView
		end
		fovUntil = os.clock() + 0.6
		camera.FieldOfView = baseFov + 8
		tween(camera, 0.5, { FieldOfView = baseFov }, Enum.EasingStyle.Back)
	end
end

-- Pastille du boost (sous la hauteur en direct, en haut au centre)
local boostPill = Instance.new("Frame")
boostPill.Name = "JumpBoost"
boostPill.AnchorPoint = Vector2.new(0.5, 0)
boostPill.Position = UDim2.new(0.5, 0, 0, 120)
boostPill.Size = UDim2.fromOffset(260, 40)
boostPill.BackgroundColor3 = Color3.fromRGB(255, 120, 40)
boostPill.Visible = false
boostPill.Parent = gui
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = boostPill
	local s = Instance.new("UIStroke")
	s.Color = Color3.new(1, 1, 1)
	s.Thickness = 2.5
	s.Parent = boostPill
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.fromRGB(255, 200, 60), Color3.fromRGB(255, 80, 40))
	g.Parent = boostPill
end
local boostBar = Instance.new("Frame")
boostBar.Name = "Timer"
boostBar.AnchorPoint = Vector2.new(0, 1)
boostBar.Position = UDim2.new(0, 16, 1, -4)
boostBar.Size = UDim2.new(1, -32, 0, 4)
boostBar.BackgroundColor3 = Color3.new(1, 1, 1)
boostBar.BorderSizePixel = 0
boostBar.Parent = boostPill
local boostText = Instance.new("TextLabel")
boostText.BackgroundTransparency = 1
boostText.Size = UDim2.new(1, -12, 1, -8)
boostText.Position = UDim2.fromOffset(6, 1)
boostText.Font = FONT
boostText.TextScaled = true
boostText.TextColor3 = Color3.new(1, 1, 1)
boostText.TextStrokeTransparency = 0.3
boostText.Text = ""
boostText.Parent = boostPill
local boostScale = Instance.new("UIScale")
boostScale.Parent = boostPill

local boostConnection: RBXScriptConnection? = nil

local function updateBoost()
	local untilTime = player:GetAttribute("JumpBoostUntil")
	local left = typeof(untilTime) == "number" and (untilTime - workspace:GetServerTimeNow()) or 0
	if left <= 0 then
		boostPill.Visible = false
		if boostConnection then
			boostConnection:Disconnect()
			boostConnection = nil
		end
		return
	end
	local mult = player:GetAttribute("JumpBoostMultiplier") or SETTINGS.BoostMultiplier
	boostPill.Visible = true
	boostText.Text = string.format("🚀 SAUT +%d %%  •  %.1f s", math.floor((mult - 1) * 100 + 0.5), left)
	boostBar.Size = UDim2.new(math.clamp(left / SETTINGS.BoostDuration, 0, 1), -32, 0, 4)
end

player:GetAttributeChangedSignal("JumpBoostUntil"):Connect(function()
	if player:GetAttribute("JumpBoostUntil") then
		boostScale.Scale = 1.35
		tween(boostScale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
		if not boostConnection then
			boostConnection = RunService.RenderStepped:Connect(updateBoost)
		end
	end
	updateBoost()
end)

---------------------------------------------------------------------
-- Réception
---------------------------------------------------------------------

FxRemote.OnClientEvent:Connect(function(kind: string, who: Player, value: number, gained: number, announce: boolean)
	if typeof(who) ~= "Instance" or not who:IsA("Player") then
		return
	end
	local isMe = who == player
	local character = who.Character

	if kind == "LevelUp" then
		local tier = Config.GetRebirthTier(who:GetAttribute("Rebirths") or 0)
		local strength = math.clamp(0.8 + value / 30, 0.8, 1.8)
		if character then
			burstAt(character, GOLD, tier.Color2, strength)
		end
		if isMe then
			screenFlash(SETTINGS.FlashColor)
		end
		if announce then
			local name = isMe and "Tu es" or (who.DisplayName .. " est")
			local extra = gained > 1 and string.format(" (+%d niveaux d'un coup !)", gained) or ""
			postToChat({
				{ "⭐ ", GOLD },
				{ name .. " passé ", Color3.new(1, 1, 1) },
				{ "NIVEAU " .. value, GOLD },
				{ " !" .. extra, Color3.new(1, 1, 1) },
				{ string.format("  🚀 saut +%d %%", math.floor((SETTINGS.BoostMultiplier - 1) * 100 + 0.5)), Color3.fromRGB(255, 150, 70) },
			})
		end
	elseif kind == "Rebirth" then
		local tier = Config.GetRebirthTier(value)
		if character then
			-- Le personnage vient d'être rapetissé : on attend une frame.
			task.delay(0.1, function()
				if who.Character then
					burstAt(who.Character, tier.Color, tier.Color2, 1.8)
				end
			end)
		end
		if isMe then
			screenFlash(tier.Color)
		end
		if announce then
			local name = isMe and "Tu deviens" or (who.DisplayName .. " devient")
			postToChat({
				{ "♻️ ", tier.Color },
				{ name .. " ", Color3.new(1, 1, 1) },
				{ tier.Icon .. " " .. string.upper(tier.Name), tier.Color },
				{
					string.format(" (renaissance %d/%d, gains x%.2f) !", value, Config.Rebirth.MaxRebirths, Config.GetRebirthMultiplier(value)),
					Color3.new(1, 1, 1),
				},
			})
		end
	end
end)
