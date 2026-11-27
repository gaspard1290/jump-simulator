--[[
	PetSystem.lua  (ModuleScript serveur)

	Pets (compagnons) : définis dans Config.Pets, achetés dans l'onglet 🐾
	de la boutique, sauvegardés dans PlayerData (OwnedPets / EquippedPet).

	Le serveur ne crée AUCUN modèle : il publie seulement l'Id du pet
	équipé dans l'attribut "EquippedPet" du joueur. Chaque client lit cet
	attribut et dessine lui-même le pet de tous les joueurs
	(PetController.client.lua). Résultat : un mouvement parfaitement
	fluide et zéro trafic réseau pour l'animation.

	Bonus passifs du pet équipé (un seul pet à la fois) :
	  Coins   +X % de pièces        -> PlayerData.GetCoinMultiplier
	  Streak  série boostée de X %  -> PetSystem.BoostStreak (GameServer)
	  Magnet  +X studs de rayon     -> PetSystem.GetBonus (CoinSpawner)

	Tout est décidé ici, côté serveur : le client n'envoie que l'Id du
	pet sur lequel il a cliqué, prix et bonus sont relus dans Config.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)

local PetSystem = {}

-- Attributs du joueur lus par les clients.
local PET_ATTRIBUTE = "EquippedPet"
local MAGNET_ATTRIBUTE = "MagnetRadius"

-- Vrai si le joueur possède ce pet.
function PetSystem.IsOwned(data, pet): boolean
	return data.OwnedPets[pet.Id] == true
end

-- Pet actuellement équipé (définition de Config.Pets), ou nil.
function PetSystem.GetEquipped(player: Player)
	local data = PlayerData.Get(player)
	return data and Config.GetPet(data.EquippedPet) or nil
end

-- Valeur d'un bonus du pet équipé : "Coins", "Streak" ou "Magnet" (0 sans pet).
function PetSystem.GetBonus(player: Player, kind: string): number
	local data = PlayerData.Get(player)
	return data and Config.GetPetBonus(data.EquippedPet, kind) or 0
end

-- Applique le bonus de série du pet à un multiplicateur de série.
-- Un saut hors série (x1) reste à x1 : le pet récompense ceux qui enchaînent.
function PetSystem.BoostStreak(player: Player, streakMult: number): number
	local bonus = PetSystem.GetBonus(player, "Streak")
	if bonus <= 0 or streakMult <= 1 then
		return streakMult
	end
	-- Arrondi à 2 décimales pour un affichage propre ("x3.6" et pas "x3.5999").
	return math.floor(streakMult * (1 + bonus) * 100 + 0.5) / 100
end

-- Publie le pet équipé (et le rayon d'aimant total) pour les clients.
-- À appeler au chargement, après un achat et après chaque changement
-- d'amélioration (GameServer.applyCharacter s'en charge).
function PetSystem.Apply(player: Player)
	local data = PlayerData.Get(player)
	if not data then
		return
	end

	-- Sauvegarde abîmée ou pet retiré de Config : on déséquipe proprement.
	local pet = Config.GetPet(data.EquippedPet)
	if not pet or not PetSystem.IsOwned(data, pet) then
		data.EquippedPet = ""
		pet = nil
	end

	player:SetAttribute(PET_ATTRIBUTE, data.EquippedPet)
	player:SetAttribute(
		MAGNET_ATTRIBUTE,
		Config.GetUpgradeValue("Magnet", data.Upgrades.Magnet) + Config.GetPetBonus(data.EquippedPet, "Magnet")
	)
end

-- Bouton de la boutique sur un pet : acheter, équiper ou retirer.
-- Renvoie (succès, message).
function PetSystem.Use(player: Player, pet): (boolean, string)
	local data = PlayerData.Get(player)
	if not data then
		return false, "Données non chargées"
	end

	if not PetSystem.IsOwned(data, pet) then
		if not PlayerData.Spend(player, pet.Cost) then
			return false, "Pas assez de pièces"
		end
		data.OwnedPets[pet.Id] = true
		data.EquippedPet = pet.Id
		PetSystem.Apply(player)
		-- Sauvegarde immédiate : un gros achat ne doit pas se perdre si le serveur plante.
		task.spawn(PlayerData.Save, player)
		return true, pet.Icon .. " " .. pet.Name .. " adopté ! " .. Config.DescribePetBonus(pet)
	end

	if data.EquippedPet == pet.Id then
		data.EquippedPet = ""
		PetSystem.Apply(player)
		return true, pet.Name .. " se repose"
	end
	data.EquippedPet = pet.Id
	PetSystem.Apply(player)
	return true, pet.Icon .. " " .. pet.Name .. " te suit ! " .. Config.DescribePetBonus(pet)
end

return PetSystem
