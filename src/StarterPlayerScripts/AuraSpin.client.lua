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

	Options des auras fantasy (facultatives) :
	  Flap + Hinge     : battement d'aile, en degrés, autour de la charnière
	  Flicker          : scintillement d'éclair (0 à 1)
	  Pulse            : la transparence respire doucement (0 à 1)
	  BaseTransparency : transparence normale de la pièce
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local TAG = "AuraSpin"
local BOB_SPEED = 2 -- oscillations par seconde (en radians × 1)
local FLAP_SPEED = 3.2 -- vitesse du battement des ailes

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
		local c0 = CFrame.new(0, bob, 0) * pivot * CFrame.Angles(0, spin, 0)

		-- Ailes : battement autour de la charnière (côté gauche et droit en miroir).
		local flap = weld:GetAttribute("Flap")
		if flap then
			local hinge = weld:GetAttribute("Hinge") or Vector3.zero
			-- L'aile droite est du côté +X du personnage.
			local side = if pivot.Position.X > 0 then 1 else -1
			-- Battement lent, avec un coup d'aile plus vif de temps en temps.
			local beat = math.sin(t * FLAP_SPEED) * 0.6 + math.sin(t * FLAP_SPEED * 0.37) * 0.4
			local angle = math.rad(flap) * beat * side
			c0 = c0 * CFrame.new(hinge) * CFrame.Angles(0, 0, angle) * CFrame.new(-hinge)
		end
		weld.C0 = c0 * localCF

		local flicker = weld:GetAttribute("Flicker")
		local pulse = weld:GetAttribute("Pulse")
		if flicker or pulse then
			local part = weld.Part1
			if part then
				local base = weld:GetAttribute("BaseTransparency") or 0
				local extra = 0
				if flicker then
					-- Valeur pseudo-aléatoire qui change 18 fois par seconde.
					local n = math.noise(math.floor(t * 18) * 0.731, base * 7.3 + 1.7)
					extra = math.clamp(n * 2 + 0.25, 0, 1) * flicker
				elseif pulse then
					extra = (0.5 + 0.5 * math.sin(t * 2.4)) * pulse
				end
				part.Transparency = base + (1 - base) * extra
			end
		end
	end
end)
