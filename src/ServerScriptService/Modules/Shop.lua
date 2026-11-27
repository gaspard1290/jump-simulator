--[[
	Shop.lua  (ModuleScript serveur)

	Traite les achats envoyés par le menu boutique (RemoteEvent
	"ShopPurchase"). Le client n'envoie QUE l'Id de l'objet :
	prix et effets sont toujours relus dans Config, côté serveur.

	  - Améliorations (Config.Upgrades : Ressorts, Vitesse, Aimant,
	    Double Saut, Vortex)
	      → PlayerData.BuyUpgrade achète le niveau suivant (et vérifie
	        le niveau minimum, ex : Double Saut au niveau 15)
	  - Cosmétiques (Config.Cosmetics : traînées)
	      → achat unique, puis équiper / retirer gratuitement
	  - Auras (Config.Auras, voir Auras.lua)
	      → de niveau (gratuites) ou de boutique (achat unique)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)
local Auras = require(script.Parent.Auras)

local Shop = {}

-- Fonctions fournies par GameServer (évite une dépendance circulaire).
local hooks = {
	applyCharacter = function(_player: Player) end,
	pushStats = function(_player: Player) end,
}

function Shop.Init(newHooks)
	for key, fn in newHooks do
		hooks[key] = fn
	end
end

---------------------------------------------------------------------
-- Traînées
---------------------------------------------------------------------

-- Pose (ou retire) la traînée équipée sur le personnage actuel.
function Shop.ApplyTrail(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	for _, name in { "ShopTrail", "ShopTrailA0", "ShopTrailA1" } do
		local old = root:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	local data = PlayerData.Get(player)
	local item = data and Config.GetCosmetic(data.EquippedTrail)
	if not item then
		return
	end

	-- Deux attachments verticaux = largeur de la traînée, proportionnelle
	-- à la taille actuelle du perso (les prochains ScaleTo les suivront).
	local s = (character :: Model):GetScale()
	local a0 = Instance.new("Attachment")
	a0.Name = "ShopTrailA0"
	a0.Position = Vector3.new(0, 0.9, 0.4) * s
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = "ShopTrailA1"
	a1.Position = Vector3.new(0, -0.9, 0.4) * s
	a1.Parent = root

	local keypoints = {}
	for i, color in item.Colors do
		table.insert(keypoints, ColorSequenceKeypoint.new((i - 1) / math.max(1, #item.Colors - 1), color))
	end
	if #keypoints == 1 then
		table.insert(keypoints, ColorSequenceKeypoint.new(1, item.Colors[1]))
	end

	local trail = Instance.new("Trail")
	trail.Name = "ShopTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(keypoints)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Lifetime = 0.6
	trail.LightEmission = 0.6
	trail.FaceCamera = true
	trail.Parent = root
end

---------------------------------------------------------------------
-- Achat
---------------------------------------------------------------------

-- Renvoie (succès, message).
function Shop.Purchase(player: Player, itemId: any): (boolean, string)
	if typeof(itemId) ~= "string" then
		return false, "Objet inconnu"
	end
	local data = PlayerData.Get(player)
	if not data then
		return false, "Données non chargées"
	end

	-- 1) Amélioration (niveau suivant)
	local upgrade = Config.Upgrades[itemId]
	if upgrade then
		local ok, message = PlayerData.BuyUpgrade(player, itemId)
		if ok then
			hooks.applyCharacter(player)
			hooks.pushStats(player)
			return true, upgrade.Icon .. " " .. message
		end
		return false, message
	end

	-- 2) Aura
	local aura = Config.GetAura(itemId)
	if aura then
		local ok, message = Auras.Use(player, aura)
		hooks.pushStats(player)
		return ok, message
	end

	-- 3) Cosmétique
	local item = Config.GetCosmetic(itemId)
	if not item then
		return false, "Objet inconnu"
	end
	if data.OwnedTrails[item.Id] then
		-- Déjà acheté : le bouton sert à équiper / retirer.
		if data.EquippedTrail == item.Id then
			data.EquippedTrail = ""
			Shop.ApplyTrail(player)
			hooks.pushStats(player)
			return true, item.Name .. " retiré"
		end
		data.EquippedTrail = item.Id
		Shop.ApplyTrail(player)
		hooks.pushStats(player)
		return true, item.Icon .. " " .. item.Name .. " équipé !"
	end
	if not PlayerData.Spend(player, item.Cost) then
		return false, "Pas assez de pièces"
	end
	data.OwnedTrails[item.Id] = true
	data.EquippedTrail = item.Id
	Shop.ApplyTrail(player)
	hooks.pushStats(player)
	return true, item.Icon .. " " .. item.Name .. " acheté et équipé !"
end

return Shop
