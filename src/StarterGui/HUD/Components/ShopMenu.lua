--[[
	ShopMenu.lua  (ModuleScript client)

	LA boutique du jeu (une seule). Un onglet par amélioration de
	Config.Upgrades, plus les onglets de cosmétiques :

	  🦘 Ressorts   niveaux 1-3   (saut et jump pads plus puissants)
	  ⚡ Vitesse    niveaux 1-2   (WalkSpeed)
	  🧲 Aimant     niveaux 1-3   (rayon de ramassage des pièces)
	  ✨ Trails                   (traînées, Config.Trails)
	  🎩 Chapeaux                 (Config.Hats)
	  💥 Effets                   (effets de saut, Config.JumpBursts)
	  🌟 Auras                    (Config.Auras : de niveau ou à acheter)

	Les onglets tiennent sur deux lignes (4 par ligne).

	Chaque niveau d'amélioration est une carte (8 en tout) : déjà acheté,
	prochain achat possible, ou verrouillé tant que le précédent n'est
	pas pris. AUCUN prix n'est écrit ici : tout vient de Config
	(Config.Upgrades, Config.ShopOrder, Config.Trails, Config.Hats,
	Config.JumpBursts, Config.Auras), et l'état du
	joueur vient du résumé envoyé par le serveur (stats.Shop).

	Achat : RemoteEvent "ShopPurchase" (Id de l'amélioration ou du
	cosmétique). Le serveur revérifie tout et répond avec "ShopResult".

	Ouverture : bouton 🛒 BOUTIQUE en bas à gauche, ou touche B.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ShopPurchase: RemoteEvent = Remotes:WaitForChild("ShopPurchase")
local ShopResult: RemoteEvent = Remotes:WaitForChild("ShopResult")

local create, label, corner, stroke = UIKit.create, UIKit.label, UIKit.corner, UIKit.stroke
local C = UIKit.Colors

local ShopMenu = {}
ShopMenu.__index = ShopMenu

-- Couleur de chaque onglet (purement visuel).
local TAB_COLORS = {
	Spring = Color3.fromRGB(80, 200, 110),
	Speed = Color3.fromRGB(255, 170, 40),
	Magnet = Color3.fromRGB(240, 80, 110),
	Trails = Color3.fromRGB(170, 100, 255),
	Hats = Color3.fromRGB(235, 110, 190),
	JumpBursts = Color3.fromRGB(255, 120, 60),
	Auras = Color3.fromRGB(60, 200, 230),
}

-- Onglets de cosmétiques (traînées, chapeaux, effets de saut).
--   OwnedKey / EquippedKey : champs du résumé envoyé par le serveur
--   Removable : false = il y en a toujours un d'équipé (effets de saut)
local COSMETIC_TABS = {
	{
		Id = "Trails",
		Title = "✨ Trails",
		Subtitle = "Traînées derrière toi quand tu sautes. Vues par tous les joueurs",
		List = Config.Trails,
		OwnedKey = "OwnedTrails",
		EquippedKey = "EquippedTrail",
		Feminine = true,
		Removable = true,
	},
	{
		Id = "Hats",
		Title = "🎩 Chapeaux",
		Subtitle = "Sur ta tête, vus par tous les joueurs",
		List = Config.Hats,
		OwnedKey = "OwnedHats",
		EquippedKey = "EquippedHat",
		Feminine = false,
		Removable = true,
	},
	{
		Id = "JumpBursts",
		Title = "💥 Effets",
		Subtitle = "Particules au moment où tu décolles. Vues par tous les joueurs",
		List = Config.JumpBursts,
		OwnedKey = "OwnedJumpBursts",
		EquippedKey = "EquippedJumpBurst",
		Feminine = false,
		Removable = false,
	},
}

-- Titres courts des onglets d'amélioration (sinon : nom de Config).
local SHORT_TITLES = {
	Magnet = "🧲 Aimant",
}

-- Texte de l'effet d'un niveau : "Saut x1.20" / "Rayon 25 studs"
local function effectText(upgradeId: string, value: number): string
	if upgradeId == "Magnet" then
		return string.format("Rayon %d studs", value)
	elseif upgradeId == "Speed" then
		return string.format("Vitesse x%.2f", value)
	end
	return string.format("Saut x%.2f", value)
end

-- Construit la liste des onglets à partir de Config.
local function buildTabs()
	local tabs = {}
	for _, upgradeId in Config.ShopOrder do
		local upgrade = Config.Upgrades[upgradeId]
		local items = {}
		for tier, levelInfo in upgrade.Levels do
			table.insert(items, {
				Key = upgradeId .. "_" .. tier,
				Kind = "Upgrade",
				UpgradeId = upgradeId,
				Tier = tier,
				Icon = upgrade.Icon,
				Name = upgrade.DisplayName .. " " .. tier,
				Cost = levelInfo.Cost,
				Description = effectText(upgradeId, levelInfo.Value),
			})
		end
		table.insert(tabs, {
			Id = upgradeId,
			Title = SHORT_TITLES[upgradeId] or (upgrade.Icon .. " " .. upgrade.DisplayName),
			Subtitle = upgrade.Description,
			Items = items,
		})
	end
	for _, def in COSMETIC_TABS do
		local items = {}
		for _, item in def.List do
			table.insert(items, {
				Key = item.Id,
				Kind = "Cosmetic",
				Id = item.Id,
				Icon = item.Icon,
				Name = item.Name,
				Cost = item.Cost or 0,
				Description = item.Description,
				Colors = item.Colors,
				OwnedKey = def.OwnedKey,
				EquippedKey = def.EquippedKey,
				Feminine = def.Feminine,
				Removable = def.Removable,
			})
		end
		table.insert(tabs, { Id = def.Id, Title = def.Title, Subtitle = def.Subtitle, Items = items })
	end

	local auras = {}
	for _, aura in Config.Auras do
		table.insert(auras, {
			Key = aura.Id,
			Kind = "Aura",
			Id = aura.Id,
			Icon = aura.Icon,
			Name = aura.Name,
			Cost = aura.Cost or 0,
			RequiredLevel = aura.RequiredLevel,
			Description = aura.Description,
			Colors = aura.Colors,
		})
	end
	table.insert(tabs, {
		Id = "Auras",
		Title = "🌟 Auras",
		Subtitle = "Vues par tous les joueurs. Gratuites en montant de niveau, ou à acheter",
		Items = auras,
	})
	return tabs
end

function ShopMenu.new(screenGui: ScreenGui)
	local self = setmetatable({}, ShopMenu)
	self.stats = nil
	self.cards = {} -- [Key] = entrée de carte
	self.isOpen = false
	self.tabs = buildTabs()
	self.currentTab = self.tabs[1].Id

	-----------------------------------------------------------------
	-- Bouton d'ouverture (bas gauche, au-dessus de Stats / Classement)
	-----------------------------------------------------------------
	self.openButton = UIKit.button({
		Name = "OpenShop",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -80),
		Size = UDim2.fromOffset(160, 56),
		BackgroundColor3 = C.Blue,
		Parent = screenGui,
	}, "🛒 BOUTIQUE")
	-- Pastille "!" quand on peut acheter quelque chose
	self.notif = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = C.Red,
		Visible = false,
		Parent = self.openButton,
	}, { UIKit.round(), stroke(C.White, 2) })
	label({ Text = "!", Size = UDim2.fromScale(1, 1), Parent = self.notif })

	-----------------------------------------------------------------
	-- Fenêtre
	-----------------------------------------------------------------
	local window = create("Frame", {
		Name = "ShopWindow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.92, 0, 0.82, 0),
		BackgroundColor3 = C.Panel,
		Visible = false,
		ZIndex = 30,
		Parent = screenGui,
	}, {
		corner(20),
		stroke(C.White, 3),
		create("UISizeConstraint", { MaxSize = Vector2.new(700, 500) }),
	})
	self.window = window
	self.windowScale = create("UIScale", { Parent = window })

	-- En-tête
	local header = create("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundColor3 = Color3.fromRGB(255, 190, 40),
		Parent = window,
	}, {
		corner(20),
		UIKit.gradient(Color3.fromRGB(255, 220, 80), Color3.fromRGB(255, 150, 35)),
	})
	-- Cache les coins arrondis du bas de l'en-tête
	create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundColor3 = Color3.fromRGB(255, 152, 35),
		BorderSizePixel = 0,
		Parent = header,
	})
	label({
		Position = UDim2.fromOffset(18, 8),
		Size = UDim2.new(0.5, 0, 1, -16),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "🛒 BOUTIQUE",
		StrokeThickness = 3,
		Parent = header,
	})
	self.walletText = label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -70, 0, 14),
		Size = UDim2.new(0.4, 0, 1, -28),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "💰 0",
		Parent = header,
	})
	local closeButton = UIKit.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = C.Red,
		Parent = header,
	}, "X")
	closeButton.Activated:Connect(function()
		self:close()
	end)

	-- Onglets (sur plusieurs lignes : il y en a trop pour une seule)
	local TABS_PER_ROW, TAB_HEIGHT, TAB_GAP = 4, 36, 6
	local TAB_ROWS = math.ceil(#self.tabs / TABS_PER_ROW)
	local tabBar = create("Frame", {
		Name = "Tabs",
		Position = UDim2.fromOffset(16, 70),
		Size = UDim2.new(1, -32, 0, TAB_ROWS * TAB_HEIGHT + (TAB_ROWS - 1) * TAB_GAP),
		BackgroundTransparency = 1,
		Parent = window,
	}, {
		-- Grille : TABS_PER_ROW onglets par ligne, sur autant de lignes qu'il faut.
		create("UIGridLayout", {
			CellSize = UDim2.new(1 / TABS_PER_ROW, -TAB_GAP * (TABS_PER_ROW - 1) / TABS_PER_ROW, 0, TAB_HEIGHT),
			CellPadding = UDim2.fromOffset(TAB_GAP, TAB_GAP),
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local tabsBottom = 70 + TAB_ROWS * TAB_HEIGHT + (TAB_ROWS - 1) * TAB_GAP
	self.subtitle = label({
		Position = UDim2.fromOffset(16, tabsBottom + 4),
		Size = UDim2.new(1, -32, 0, 20),
		TextColor3 = C.TextSoft,
		Text = "",
		MaxTextSize = 20,
		Parent = window,
	})
	self.tabButtons = {}
	self.pages = {}

	for index, tab in self.tabs do
		local color = TAB_COLORS[tab.Id] or C.Blue
		local tabButton = UIKit.button({
			Name = tab.Id .. "Tab",
			Size = UDim2.fromOffset(120, TAB_HEIGHT), -- remplacée par la grille
			BackgroundColor3 = color,
			LayoutOrder = index,
			Parent = tabBar,
		}, tab.Title)
		tabButton.Activated:Connect(function()
			self:selectTab(tab.Id)
		end)
		self.tabButtons[tab.Id] = { button = tabButton, color = color, subtitle = tab.Subtitle }

		-- Page : grille de cartes défilante
		local page = create("ScrollingFrame", {
			Name = tab.Id .. "Page",
			Position = UDim2.fromOffset(16, tabsBottom + 28),
			Size = UDim2.new(1, -32, 1, -(tabsBottom + 28 + 46)),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = C.White,
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(),
			Visible = index == 1,
			Parent = window,
		}, {
			create("UIGridLayout", {
				CellSize = UDim2.new(0.5, -8, 0, 136),
				CellPadding = UDim2.fromOffset(12, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			create("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 2) }),
		})
		self.pages[tab.Id] = page

		for order, item in tab.Items do
			self:_buildCard(page, item, order)
		end
	end

	-- Message de résultat (succès / erreur)
	self.toast = label({
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -32, 0, 26),
		Text = "",
		MaxTextSize = 24,
		Parent = window,
	})
	self.toastToken = 0

	-----------------------------------------------------------------
	-- Évènements
	-----------------------------------------------------------------
	self.openButton.Activated:Connect(function()
		self:toggle()
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.B then
			self:toggle()
		elseif input.KeyCode == Enum.KeyCode.Escape and self.isOpen then
			self:close()
		end
	end)
	ShopResult.OnClientEvent:Connect(function(success: boolean, message: string, _itemId: string?)
		self:_showToast(message, success)
		for _, entry in self.cards do
			if entry.pending then
				entry.pending = false
				if success then
					-- Petit rebond de la carte achetée
					entry.scale.Scale = 1.08
					UIKit.tween(entry.scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
				end
			end
		end
		self:_renderAll()
	end)

	self:selectTab(self.currentTab)
	return self
end

---------------------------------------------------------------------
-- Cartes
---------------------------------------------------------------------

function ShopMenu:_buildCard(page: ScrollingFrame, item, order: number)
	local card = create("Frame", {
		Name = item.Key,
		BackgroundColor3 = C.PanelLight,
		LayoutOrder = order,
		Parent = page,
	}, { corner(14), stroke(C.White, 2, 0.5) })
	local scale = create("UIScale", { Parent = card })

	-- Icône (fond aux couleurs de la traînée pour les cosmétiques)
	local iconBg = create("Frame", {
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(62, 62),
		BackgroundColor3 = C.Panel,
		Parent = card,
	}, { corner(12) })
	if item.Colors then
		local keypoints = {}
		for i, color in item.Colors do
			table.insert(keypoints, ColorSequenceKeypoint.new((i - 1) / math.max(1, #item.Colors - 1), color))
		end
		iconBg.BackgroundColor3 = C.White
		create("UIGradient", { Color = ColorSequence.new(keypoints), Rotation = 45, Parent = iconBg })
	end
	label({ Text = item.Icon, Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), StrokeThickness = 0, Parent = iconBg })

	label({
		Position = UDim2.fromOffset(82, 10),
		Size = UDim2.new(1, -92, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = item.Name,
		MaxTextSize = 26,
		Parent = card,
	})
	label({
		Position = UDim2.fromOffset(82, 40),
		Size = UDim2.new(1, -92, 0, 32),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = C.TextSoft,
		Text = item.Description,
		StrokeThickness = 1,
		MaxTextSize = 18,
		Parent = card,
	})

	local button = UIKit.button({
		Name = "Buy",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -20, 0, 44),
		BackgroundColor3 = C.Grey,
		Parent = card,
	}, "…")

	local entry = { card = card, scale = scale, button = button, item = item, pending = false, disabled = true }
	self.cards[item.Key] = entry

	button.Activated:Connect(function()
		if entry.pending or entry.disabled then
			return
		end
		entry.pending = true
		UIKit.setButtonText(button, "…")
		-- Le serveur reçoit l'Id de l'amélioration (il achète toujours le
		-- niveau suivant) ou l'Id du cosmétique.
		ShopPurchase:FireServer(if item.Kind == "Upgrade" then item.UpgradeId else item.Id)
		-- Sécurité : si le serveur ne répond pas, on débloque le bouton.
		task.delay(3, function()
			if entry.pending then
				entry.pending = false
				self:_renderCard(entry)
			end
		end)
	end)
end

-- État d'une carte : (texte du bouton, couleur, désactivé ?)
function ShopMenu:_cardState(item)
	local stats = self.stats
	local coins = stats.Coins
	local price = "💰 " .. Config.FormatNumber(item.Cost)

	if item.Kind == "Upgrade" then
		local info = stats.Shop and stats.Shop[item.UpgradeId]
		local owned = info and info.Level or 0
		if item.Tier <= owned then
			return "✔ ACHETÉ", C.Purple, true
		elseif item.Tier == owned + 1 then
			return price, coins >= item.Cost and C.Green or C.Grey, false
		end
		return "🔒 " .. price, Color3.fromRGB(70, 72, 90), true
	elseif item.Kind == "Cosmetic" then
		local owned = stats[item.OwnedKey]
		local isOwned = item.Cost <= 0 or (owned and owned[item.Id])
		if isOwned then
			if stats[item.EquippedKey] == item.Id then
				local e = item.Feminine and "E" or ""
				if item.Removable then
					return "✔ ÉQUIPÉ" .. e .. " (retirer)", C.Purple, false
				end
				return "✔ ÉQUIPÉ" .. e, C.Purple, true
			end
			return "ÉQUIPER", C.Blue, false
		end
		return price, coins >= item.Cost and C.Green or C.Grey, false
	elseif item.Kind == "Aura" then
		local unlocked
		if item.RequiredLevel then
			unlocked = (stats.MaxLevel or stats.Level or 1) >= item.RequiredLevel
		else
			unlocked = stats.OwnedAuras and stats.OwnedAuras[item.Id]
		end
		if unlocked then
			if stats.EquippedAura == item.Id then
				return "✔ ÉQUIPÉE (retirer)", C.Purple, false
			end
			return "ÉQUIPER", C.Blue, false
		end
		if item.RequiredLevel then
			return "🔒 Niveau " .. item.RequiredLevel, Color3.fromRGB(70, 72, 90), true
		end
		return price, coins >= item.Cost and C.Green or C.Grey, false
	end
	return "?", C.Grey, true
end

function ShopMenu:_renderCard(entry)
	if not self.stats or entry.pending then
		return
	end
	local text, color, disabled = self:_cardState(entry.item)
	UIKit.setButtonText(entry.button, text)
	entry.button.BackgroundColor3 = color
	entry.disabled = disabled
end

function ShopMenu:_renderAll()
	for _, entry in self.cards do
		self:_renderCard(entry)
	end
end

-- Vrai si au moins un objet est achetable (pastille "!" sur le bouton).
function ShopMenu:_canAffordSomething(): boolean
	local stats = self.stats
	for _, info in stats.Shop or {} do
		if info.Cost and stats.Coins >= info.Cost then
			return true
		end
	end
	for _, def in COSMETIC_TABS do
		local owned = stats[def.OwnedKey]
		for _, item in def.List do
			local cost = item.Cost or 0
			if cost > 0 and not (owned and owned[item.Id]) and stats.Coins >= cost then
				return true
			end
		end
	end
	for _, aura in Config.Auras do
		if aura.Cost and not (stats.OwnedAuras and stats.OwnedAuras[aura.Id]) and stats.Coins >= aura.Cost then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------
-- API
---------------------------------------------------------------------

function ShopMenu:update(stats)
	self.stats = stats
	self.walletText.Text = "💰 " .. Config.FormatNumber(stats.Coins)
	self:_renderAll()
	self.notif.Visible = self:_canAffordSomething()
end

function ShopMenu:selectTab(tabId: string)
	self.currentTab = tabId
	for id, page in self.pages do
		page.Visible = id == tabId
	end
	for id, tab in self.tabButtons do
		local selected = id == tabId
		tab.button.BackgroundColor3 = selected and tab.color or C.Grey
		local s = tab.button:FindFirstChildOfClass("UIStroke")
		if s then
			s.Thickness = selected and 3 or 1
		end
		if selected then
			self.subtitle.Text = tab.subtitle or ""
		end
	end
end

function ShopMenu:_showToast(message: string, success: boolean)
	self.toastToken += 1
	local token = self.toastToken
	self.toast.Text = message or ""
	self.toast.TextColor3 = success and Color3.fromRGB(130, 255, 140) or Color3.fromRGB(255, 120, 120)
	self.toast.TextTransparency = 0
	task.delay(2.2, function()
		if self.toastToken == token then
			UIKit.tween(self.toast, 0.4, { TextTransparency = 1 })
		end
	end)
end

function ShopMenu:open()
	if self.isOpen then
		return
	end
	self.isOpen = true
	self.window.Visible = true
	self.windowScale.Scale = 0.6
	UIKit.tween(self.windowScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	if self.stats then
		self:update(self.stats)
	end
end

function ShopMenu:close()
	if not self.isOpen then
		return
	end
	self.isOpen = false
	local t = UIKit.tween(self.windowScale, 0.18, { Scale = 0.6 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	t.Completed:Once(function()
		if not self.isOpen then
			self.window.Visible = false
		end
	end)
end

function ShopMenu:toggle()
	if self.isOpen then
		self:close()
	else
		self:open()
	end
end

return ShopMenu
