--[[
	Decorations.client.lua  (LocalScript)

	Fait flotter au vent tous les fanions et drapeaux tagués "Fanion"
	(créés par Modules/Map/Decorations.lua).

	Chaque fanion porte ses réglages en attributs :
	  HingeCFrame  point d'accroche (charnière)
	  SwingAxis    axe de rotation, dans le repère de la charnière
	  SwingAngle   amplitude en degrés (de -angle à +angle)
	  SwingPeriod  durée d'un aller simple, en secondes
	  SwingPhase   (optionnel) décalage de départ, pour synchroniser
	               plusieurs pièces d'un même drapeau

	On utilise TweenService : un tween de -angle à +angle, en boucle
	infinie avec retour (Reverses = true) et un mouvement "Sine" qui
	ralentit aux extrémités, comme un vrai tissu.

	L'animation tourne sur le client : c'est fluide et ça ne coûte rien
	au réseau (un tween côté serveur enverrait la position de chaque
	fanion à tous les joueurs, plusieurs fois par seconde).
]]

local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local rng = Random.new()
local tweens: { [Instance]: Tween } = {}

local function setupFanion(flag: Instance)
	if not flag:IsA("BasePart") or tweens[flag] then
		return
	end
	local hinge = flag:GetAttribute("HingeCFrame")
	local axis = flag:GetAttribute("SwingAxis")
	if typeof(hinge) ~= "CFrame" or typeof(axis) ~= "Vector3" then
		return
	end
	local angle = math.rad(flag:GetAttribute("SwingAngle") or 15)
	local period = flag:GetAttribute("SwingPeriod") or 2

	-- Position du fanion par rapport à sa charnière
	local offset = hinge:ToObjectSpace(flag.CFrame)
	local from = hinge * CFrame.fromAxisAngle(axis, -angle) * offset
	local to = hinge * CFrame.fromAxisAngle(axis, angle) * offset

	flag.CFrame = from
	local tween = TweenService:Create(
		flag,
		TweenInfo.new(period, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ CFrame = to }
	)
	tweens[flag] = tween

	-- Départ décalé pour que les fanions ne bougent pas tous ensemble.
	local phase = flag:GetAttribute("SwingPhase") or rng:NextNumber(0, period)
	task.delay(phase, function()
		if tweens[flag] == tween then
			tween:Play()
		end
	end)
end

local function removeFanion(flag: Instance)
	local tween = tweens[flag]
	if tween then
		tween:Cancel()
		tweens[flag] = nil
	end
end

for _, flag in CollectionService:GetTagged("Fanion") do
	setupFanion(flag)
end
CollectionService:GetInstanceAddedSignal("Fanion"):Connect(setupFanion)
CollectionService:GetInstanceRemovedSignal("Fanion"):Connect(removeFanion)
