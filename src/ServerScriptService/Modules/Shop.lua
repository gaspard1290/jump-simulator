--[[
	Shop.lua  (ModuleScript serveur)

	Traite les achats envoyés par le menu boutique (RemoteEvent
	"ShopPurchase"). Le client n'envoie QUE l'Id de l'objet :
	prix et effets sont toujours relus dans Config, côté serveur.

	  - Améliorations (Config.Upgrades : Ressorts, Vitesse, Aimant)
	      → PlayerData.BuyUpgrade achète le niveau suivant
	  - Cosmétiques (Config.Trails, Config.Hats, Config.JumpBursts,
	    voir Cosmetics.lua : traînées, chapeaux, effets de saut)
	      → achat unique, puis équiper / retirer gratuitement
	  - Auras (Config.Auras, voir Auras.lua)
	      → de niveau (gratuites) ou de boutique (achat unique)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)
local Auras = require(script.Parent.Auras)
local Cosmetics = require(script.Parent.Cosmetics)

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

	-- 3) Cosmétique : traînée, chapeau ou effet de saut
	if Cosmetics.Find(itemId) then
		local ok, message = Cosmetics.Use(player, itemId)
		hooks.pushStats(player)
		return ok, message
	end
	return false, "Objet inconnu"
end

return Shop
