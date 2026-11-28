--[[
	EconomyBar.lua  (ModuleScript client)

	Deux boutons à droite du bouton Boutique (bas gauche) :

	  [🛒 BOUTIQUE] [🎁 Jour 3 : 1.2K] [♻️ Renaître]

	  🎁 Cadeau journalier : RemoteFunction "ClaimDaily". Affiche le
	     montant du jour, ou le compte à rebours jusqu'au prochain.
	  ♻️ Renaître : visible seulement au niveau requis (Config.Rebirth).
	     Double clic pour confirmer → RemoteFunction "Rebirth".

	Montants, multiplicateurs et niveau requis viennent de Config et
	du résumé envoyé par le serveur (stats.DailyReward, stats.CanRebirth).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ClaimDaily: RemoteFunction = Remotes:WaitForChild("ClaimDaily")
local RebirthRemote: RemoteFunction = Remotes:WaitForChild("Rebirth")
local StatsUpdated: RemoteEvent = Remotes:WaitForChild("StatsUpdated")

local label = UIKit.label
local C = UIKit.Colors

local DAILY_COLOR = Color3.fromRGB(240, 90, 140)
local REBIRTH_COLOR = Color3.fromRGB(170, 80, 255)

local EconomyBar = {}
EconomyBar.__index = EconomyBar

local function formatCountdown(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%dh%02d", seconds // 3600, (seconds % 3600) // 60)
end

function EconomyBar.new(screenGui: ScreenGui)
	local self = setmetatable({}, EconomyBar)
	self.daily = nil
	self.rebirths = 0
	self.busy = false
	self.rebirthArmedUntil = 0

	self.dailyButton = UIKit.button({
		Name = "Daily",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 186, 1, -80),
		Size = UDim2.fromOffset(170, 56),
		BackgroundColor3 = C.Grey,
		Parent = screenGui,
	}, "🎁 Cadeau")
	self.dailyScale = self.dailyButton:FindFirstChildOfClass("UIScale")

	self.rebirthButton = UIKit.button({
		Name = "Rebirth",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 366, 1, -80),
		Size = UDim2.fromOffset(150, 56),
		BackgroundColor3 = REBIRTH_COLOR,
		Visible = false,
		Parent = screenGui,
	}, "♻️ Renaître")

	-- Message temporaire (résultat du cadeau / du rebirth)
	self.toast = label({
		Name = "EconomyToast",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -144),
		Size = UDim2.fromOffset(500, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		MaxTextSize = 24,
		Parent = screenGui,
	})
	self.toastToken = 0

	self.dailyButton.Activated:Connect(function()
		if self.daily and self.daily.Available then
			self:_invoke(ClaimDaily)
		end
	end)

	self.rebirthButton.Activated:Connect(function()
		local now = os.clock()
		if now > self.rebirthArmedUntil then
			-- 1er clic : on explique et on attend une confirmation.
			self.rebirthArmedUntil = now + 3
			UIKit.setButtonText(self.rebirthButton, "Sûr ? Re-clique")
			local nextTier = Config.GetRebirthTier(self.rebirths + 1)
			self:_showToast(
				string.format(
					"Tu repars niveau 1 (pièces%s remises à zéro), deviens %s %s et gagnes +%d %% de pièces pour toujours",
					Config.Rebirth.KeepUpgrades and "" or " et boutique",
					nextTier.Icon,
					nextTier.Name,
					math.floor(Config.Rebirth.CoinBonusPerRebirth * 100 + 0.5)
				),
				true
			)
			task.delay(3, function()
				if os.clock() >= self.rebirthArmedUntil then
					UIKit.setButtonText(self.rebirthButton, "♻️ Renaître")
				end
			end)
			return
		end
		self.rebirthArmedUntil = 0
		UIKit.setButtonText(self.rebirthButton, "♻️ Renaître")
		self:_invoke(RebirthRemote)
	end)

	-- Compte à rebours du prochain cadeau (rafraîchi chaque seconde).
	task.spawn(function()
		while self.dailyButton.Parent do
			local daily = self.daily
			if daily and not daily.Available then
				daily.SecondsUntilNext -= 1
				UIKit.setButtonText(self.dailyButton, "🎁 Dans " .. formatCountdown(daily.SecondsUntilNext))
				if daily.SecondsUntilNext <= 0 then
					self.daily = nil
					StatsUpdated:FireServer() -- le nouveau jour est arrivé
				end
			end
			task.wait(1)
		end
	end)

	-- Le bouton cadeau "respire" quand il est disponible.
	task.spawn(function()
		while self.dailyButton.Parent do
			if self.daily and self.daily.Available and self.dailyScale then
				UIKit.tween(self.dailyScale, 0.5, { Scale = 1.07 }, Enum.EasingStyle.Sine)
				task.wait(0.5)
				UIKit.tween(self.dailyScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Sine)
				task.wait(0.5)
			else
				task.wait(1)
			end
		end
	end)

	return self
end

-- Appelle une RemoteFunction (ok, message) sans jamais lancer deux appels à la fois.
function EconomyBar:_invoke(remote: RemoteFunction)
	if self.busy then
		return
	end
	self.busy = true
	local ok, success, message = pcall(remote.InvokeServer, remote)
	if ok then
		self:_showToast(tostring(message or ""), success == true)
	else
		self:_showToast("Erreur réseau, réessaie", false)
	end
	self.busy = false
end

function EconomyBar:_showToast(message: string, success: boolean)
	self.toastToken += 1
	local token = self.toastToken
	self.toast.Text = message
	self.toast.TextColor3 = success and Color3.fromRGB(130, 255, 140) or Color3.fromRGB(255, 120, 120)
	self.toast.TextTransparency = 0
	task.delay(3, function()
		if self.toastToken == token then
			UIKit.tween(self.toast, 0.4, { TextTransparency = 1 })
		end
	end)
end

function EconomyBar:update(stats)
	-- Cadeau journalier
	local daily = stats.DailyReward
	self.daily = daily and table.clone(daily) or nil
	if daily and daily.Available then
		UIKit.setButtonText(
			self.dailyButton,
			string.format("🎁 Jour %d : %s", daily.Streak, Config.FormatNumber(daily.Reward or 0))
		)
		self.dailyButton.BackgroundColor3 = DAILY_COLOR
	else
		self.dailyButton.BackgroundColor3 = C.Grey
		if daily then
			UIKit.setButtonText(self.dailyButton, "🎁 Dans " .. formatCountdown(daily.SecondsUntilNext))
		end
	end

	-- Rebirth
	self.rebirths = stats.Rebirths or 0
	self.rebirthButton.Visible = stats.CanRebirth == true
end

return EconomyBar
