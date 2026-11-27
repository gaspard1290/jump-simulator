--[[
	PetController.client.lua  (LocalScript)

	Dessine et anime les pets de TOUS les joueurs, côté client.

	Le serveur (PetSystem.lua) publie l'Id du pet équipé dans l'attribut
	"EquippedPet" de chaque joueur. Ici, pour chaque joueur :
	  - on construit un petit modèle (sphère ou cube coloré, yeux,
	    oreilles / cornes / antenne) à partir de Config.Pets
	  - un BillboardGui affiche son nom, coloré selon sa rareté
	  - à chaque image, le pet glisse vers sa place (à droite, un peu
	    derrière le joueur) et regarde dans la même direction que lui
	  - un Tween (TweenService) en boucle le fait flotter de haut en bas

	Tout est local : aucune pièce n'est répliquée, donc le mouvement est
	fluide même avec de la latence. Les bonus, eux, sont 100 % serveur.

	Réglages : Config.Pets (apparence) et Config.PetFollow (mouvement).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local FOLLOW = Config.PetFollow
local PET_ATTRIBUTE = "EquippedPet"
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local EYE_COLOR = Color3.fromRGB(25, 25, 35)

-- Dossier local qui contient tous les pets affichés.
local petFolder = Instance.new("Folder")
petFolder.Name = "Pets"
petFolder.Parent = workspace

type PetState = {
	petId: string,
	model: Model,
	bob: NumberValue, -- décalage vertical animé par le Tween de flottaison
	tween: Tween,
	position: Vector3?, -- position lissée (nil = à replacer directement)
	rotation: CFrame,
	scale: number,
}

local states: { [Player]: PetState } = {}

---------------------------------------------------------------------
-- Construction du modèle
---------------------------------------------------------------------

-- Crée une pièce décorative : ancrée, sans collision, invisible aux rayons.
local function newPart(model: Model, props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = model
	return part
end

local function getMaterial(name: string?): Enum.Material
	local ok, material = pcall(function()
		return (Enum.Material :: any)[name or "SmoothPlastic"]
	end)
	return ok and material or Enum.Material.SmoothPlastic
end

-- Oreilles, cornes ou antenne posées sur la tête (le modèle regarde vers -Z).
local function addHeadDecor(model: Model, pet, size: number)
	local accent = pet.Accent or pet.Color
	local top = size / 2

	local function pair(partSize: Vector3, x: number, y: number, tiltDegrees: number, color: Color3)
		for _, side in { -1, 1 } do
			newPart(model, {
				Name = "Ear",
				Size = partSize,
				Color = color,
				CFrame = CFrame.new(side * x, y, 0) * CFrame.Angles(0, 0, math.rad(-side * tiltDegrees)),
			})
		end
	end

	if pet.Ears == "Pointy" then
		pair(Vector3.new(0.34, 0.42, 0.16) * size, 0.3 * size, top * 0.95, 20, accent)
	elseif pet.Ears == "Long" then
		pair(Vector3.new(0.3, 0.9, 0.14) * size, 0.3 * size, top * 1.5, 15, accent)
	elseif pet.Ears == "Horns" then
		pair(Vector3.new(0.16, 0.4, 0.16) * size, 0.26 * size, top * 1.15, 25, accent)
	elseif pet.Ears == "Antenna" then
		newPart(model, {
			Name = "Antenna",
			Size = Vector3.new(0.08, 0.5, 0.08) * size,
			Color = Color3.fromRGB(60, 65, 80),
			CFrame = CFrame.new(0, top + 0.25 * size, 0),
		})
		newPart(model, {
			Name = "AntennaTip",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.24 * size,
			Color = accent,
			Material = Enum.Material.Neon,
			CFrame = CFrame.new(0, top + 0.56 * size, 0),
		})
	elseif pet.Ears == "Horn" then
		-- Corne de licorne : penchée vers l'avant, lumineuse.
		newPart(model, {
			Name = "Horn",
			Size = Vector3.new(0.14, 0.7, 0.14) * size,
			Color = accent,
			Material = Enum.Material.Neon,
			CFrame = CFrame.new(0, top * 1.35, -0.22 * size) * CFrame.Angles(math.rad(-25), 0, 0),
		})
	end
end

local function buildModel(pet, ownerName: string): Model
	local size = pet.Size or 1.6
	local rarity = Config.PetRarities[pet.Rarity] or Config.PetRarities.Common
	local isBlock = pet.Shape == "Block"

	local model = Instance.new("Model")
	model.Name = ownerName .. "_" .. pet.Id

	-- Corps : sphère ou cube coloré, centré sur l'origine.
	local body = newPart(model, {
		Name = "Body",
		Shape = if isBlock then Enum.PartType.Block else Enum.PartType.Ball,
		Size = Vector3.one * size,
		Color = pet.Color,
		Material = getMaterial(pet.Material),
		Transparency = pet.Transparency or 0,
		CFrame = CFrame.new(),
	})
	model.PrimaryPart = body

	-- Yeux, sur la face avant (-Z).
	local eyeDepth = if isBlock then size * 0.5 else size * 0.43
	for _, side in { -1, 1 } do
		newPart(model, {
			Name = "Eye",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.2 * size,
			Color = EYE_COLOR,
			CFrame = CFrame.new(side * 0.2 * size, 0.1 * size, -eyeDepth),
		})
	end

	addHeadDecor(model, pet, size)

	-- Halo lumineux (pets légendaires)
	if (pet.Glow or 0) > 0 then
		local light = Instance.new("PointLight")
		light.Color = pet.Accent or pet.Color
		light.Range = pet.Glow
		light.Brightness = 1.2
		light.Shadows = false
		light.Parent = body
	end

	-- Étincelles (Licorne)
	if pet.Sparkles then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = SPARKLE_TEXTURE
		emitter.Color = ColorSequence.new(pet.Accent or pet.Color, Color3.new(1, 1, 1))
		emitter.Rate = 8
		emitter.Lifetime = NumberRange.new(0.6, 1)
		emitter.Speed = NumberRange.new(0.5, 1.5)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.45),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.LightEmission = 0.8
		emitter.Parent = body
	end

	-- Nom au-dessus du pet, de la couleur de sa rareté.
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NameTag"
	billboard.Adornee = body
	billboard.Size = UDim2.fromScale(6, 1)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, size * 0.5 + 1.4, 0)
	billboard.MaxDistance = 90
	billboard.LightInfluence = 0
	billboard.Parent = body

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.fromScale(1, 1)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = rarity.Color
	nameLabel.Text = pet.Icon .. " " .. pet.Name
	nameLabel.Parent = billboard

	local textStroke = Instance.new("UIStroke")
	textStroke.Thickness = 2
	textStroke.Color = Color3.new(0, 0, 0)
	textStroke.Transparency = 0.2
	textStroke.Parent = nameLabel

	return model
end

---------------------------------------------------------------------
-- Cycle de vie d'un pet
---------------------------------------------------------------------

local function removePet(player: Player)
	local state = states[player]
	if not state then
		return
	end
	states[player] = nil
	state.tween:Cancel()
	state.bob:Destroy()
	state.model:Destroy()
end

-- (Re)crée le pet d'un joueur d'après son attribut "EquippedPet".
local function refreshPet(player: Player)
	local petId = player:GetAttribute(PET_ATTRIBUTE)
	local pet = if typeof(petId) == "string" then Config.GetPet(petId) else nil

	local current = states[player]
	if current and pet and current.petId == pet.Id then
		return -- déjà le bon pet
	end
	removePet(player)
	if not pet then
		return
	end

	local model = buildModel(pet, player.Name)

	-- Flottaison : un Tween en boucle fait osciller une valeur entre
	-- -FloatHeight et +FloatHeight ; on l'ajoute à la hauteur du pet.
	local bob = Instance.new("NumberValue")
	bob.Name = player.Name .. "_Float"
	bob.Value = -FOLLOW.FloatHeight
	bob.Parent = petFolder
	local tween = TweenService:Create(
		bob,
		TweenInfo.new(FOLLOW.FloatTime, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Value = FOLLOW.FloatHeight }
	)
	tween:Play()

	states[player] = {
		petId = pet.Id,
		model = model,
		bob = bob,
		tween = tween,
		position = nil,
		rotation = CFrame.new(),
		scale = 1,
	}
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal(PET_ATTRIBUTE):Connect(function()
		refreshPet(player)
	end)
	refreshPet(player)
end

Players.PlayerAdded:Connect(watchPlayer)
for _, player in Players:GetPlayers() do
	watchPlayer(player)
end
Players.PlayerRemoving:Connect(removePet)

---------------------------------------------------------------------
-- Déplacement (à chaque image)
---------------------------------------------------------------------

RunService.RenderStepped:Connect(function(dt: number)
	-- Lissage indépendant du nombre d'images par seconde.
	local alpha = 1 - math.exp(-FOLLOW.Smoothness * dt)

	for player, state in states do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")

		if not character or not root or not humanoid or humanoid.Health <= 0 then
			-- Pas de personnage (mort, en cours de respawn) : on cache le pet.
			state.model.Parent = nil
			state.position = nil
			continue
		end

		if state.model.Parent ~= petFolder then
			state.model.Parent = petFolder
		end

		-- Le pet grossit un peu avec le personnage (moins vite que lui).
		local characterScale = character:GetScale()
		local petScale = 1 + (characterScale - 1) * 0.4
		if math.abs(petScale - state.scale) > 0.01 then
			state.scale = petScale
			state.model:ScaleTo(petScale)
		end

		-- Place visée : à droite et un peu derrière le joueur.
		local rootCFrame = root.CFrame
		local target = (rootCFrame * CFrame.new(FOLLOW.Offset * characterScale)).Position

		-- Direction du regard du joueur, à plat (le pet ne se penche pas).
		local look = rootCFrame.LookVector * Vector3.new(1, 0, 1)
		local targetRotation = if look.Magnitude > 0.01
			then CFrame.lookAt(Vector3.zero, look.Unit)
			else state.rotation

		local position = state.position
		if not position or (position - target).Magnitude > FOLLOW.TeleportDistance then
			-- Première image, respawn ou téléportation : on se place directement.
			position = target
			state.rotation = targetRotation
		else
			position = position:Lerp(target, alpha)
			state.rotation = state.rotation:Lerp(targetRotation, alpha)
		end
		state.position = position

		state.model:PivotTo(CFrame.new(position + Vector3.new(0, state.bob.Value, 0)) * state.rotation)
	end
end)
