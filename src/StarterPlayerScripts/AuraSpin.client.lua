--[[
	AuraSpin.client.lua  (LocalScript)

	Fait tourner et flotter les formes 3D des auras (halo, tore,
	spirale, anneau cosmique) de TOUS les joueurs, en local.

	Le serveur (Modules/Auras.lua) soude chaque pièce de la forme au
	HumanoidRootPart avec un Weld tagué "AuraSpin", qui porte :
	  Pivot  (CFrame) : centre + inclinaison de la forme
	  Local  (CFrame) : place de la pièce dans la forme
	  Spin   (nombre) : degrés par seconde autour de l'axe vertical
	  Bob    (nombre) : amplitude de l'oscillation verticale (studs)
	Ici on recalcule juste Weld.C0 à chaque image. Un changement de C0
	fait par le client reste local : ça ne charge pas le réseau.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local TAG = "AuraSpin"
local BOB_SPEED = 2 -- oscillations par seconde (en radians × 1)

local welds: { [Weld]: boolean } = {}

local function add(instance: Instance)
	if instance:IsA("Weld") then
		welds[instance] = true
	end
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
	welds[instance :: Weld] = nil
end)
for _, instance in CollectionService:GetTagged(TAG) do
	add(instance)
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for weld in welds do
		if not weld.Parent then
			welds[weld] = nil
			continue
		end
		local pivot = weld:GetAttribute("Pivot")
		local localCF = weld:GetAttribute("Local")
		if typeof(pivot) ~= "CFrame" or typeof(localCF) ~= "CFrame" then
			continue
		end
		local spin = math.rad((weld:GetAttribute("Spin") or 0) * t)
		local bob = math.sin(t * BOB_SPEED) * (weld:GetAttribute("Bob") or 0)
		weld.C0 = CFrame.new(0, bob, 0) * pivot * CFrame.Angles(0, spin, 0) * localCF
	end
end)
