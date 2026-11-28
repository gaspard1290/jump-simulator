--[[
	SkyPortals.lua  (ModuleScript serveur)

	Portails vers les îles célestes (construits par Modules/Map/SkyIslands.lua,
	tag "SkyPortal", attributs RequiredLevel / Destination / Label).

	Toucher un portail téléporte le personnage à Destination si son
	niveau est suffisant. Le niveau est vérifié ICI, par le serveur :
	un exploit qui toucherait le portail sans le niveau ne part pas.

	Attribut optionnel "Notice" : texte affiché à l'arrivée (sinon
	"Saute du bord pour redescendre !"). SkyPortals.Teleport est public
	(utilisé par le Royaume Céleste).

	Après une téléportation, GameServer remet à zéro l'historique de
	hauteur du joueur (sinon la montée de 90+ studs compterait comme un
	saut).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local SkyPortals = {}

local lastUse: { [Player]: number } = {}
local lastNotice: { [Player]: number } = {}

local hooks = nil

local function onTouched(pad: BasePart, hit: BasePart)
	local character = hit:FindFirstAncestorOfClass("Model")
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player or not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local now = os.clock()
	if now - (lastUse[player] or 0) < Config.SkyPortals.Cooldown then
		return
	end

	local required = pad:GetAttribute("RequiredLevel") or 1
	local label = pad:GetAttribute("Label") or "?"
	if hooks.getLevel(player) < required then
		if now - (lastNotice[player] or 0) > 3 then
			lastNotice[player] = now
			hooks.notify(player, "🔒 " .. label, "Atteins le niveau " .. required .. " pour y aller !", "Error")
		end
		return
	end

	local destination = pad:GetAttribute("Destination")
	if typeof(destination) ~= "Vector3" then
		return
	end
	lastUse[player] = now
	SkyPortals.Teleport(player, destination)
	if label ~= "Hub" then
		local notice = pad:GetAttribute("Notice")
		hooks.notify(player, "☁️ " .. label, typeof(notice) == "string" and notice or "Saute du bord pour redescendre !", "Portal")
	end
end

-- Téléporte le personnage en "destination" (point au sol) et remet à
-- zéro son historique de hauteur. Utilisé par les portails et par le
-- Royaume Céleste (SkyWorld.server.lua) pour ramener un joueur tombé.
function SkyPortals.Teleport(player: Player, destination: Vector3)
	local character = player.Character
	if not character or not hooks then
		return
	end
	-- Avec StreamingEnabled, on charge d'abord la zone d'arrivée chez le
	-- client (le Royaume Céleste est à 1 600 studs de haut).
	if workspace.StreamingEnabled then
		pcall(function()
			player:RequestStreamAroundAsync(destination, 5)
		end)
		if player.Character ~= character or not character.Parent then
			return
		end
	end
	-- On pose le perso au-dessus du sol d'arrivée (plus haut s'il est géant),
	-- en gardant son orientation horizontale.
	local scale = character:GetScale()
	local look = character:GetPivot().LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	end
	local target = destination + Vector3.new(0, 3.5 * scale, 0)
	character:PivotTo(CFrame.lookAt(target, target + flatLook.Unit))
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
	end
	hooks.onTeleport(player)
end

-- callbacks = { getLevel(player), onTeleport(player), notify(player, title, text, sfx) }
function SkyPortals.Start(callbacks)
	hooks = callbacks

	local function watch(pad: Instance)
		if pad:IsA("BasePart") then
			pad.Touched:Connect(function(hit)
				onTouched(pad, hit)
			end)
		end
	end
	CollectionService:GetInstanceAddedSignal("SkyPortal"):Connect(watch)
	for _, pad in CollectionService:GetTagged("SkyPortal") do
		watch(pad)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
		lastNotice[player] = nil
	end)
end

return SkyPortals
