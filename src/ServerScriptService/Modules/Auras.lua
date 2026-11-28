--[[
	Auras.lua  (ModuleScript serveur)

	Aura lumineuse autour du personnage (Config.Auras).
	Elle est créée par le SERVEUR, donc tous les joueurs la voient.

	  - Auras de niveau : débloquées gratuitement au niveau requis
	    (on regarde le plus haut niveau jamais atteint, data.MaxLevel,
	    donc une renaissance ne les fait pas perdre).
	  - Auras de boutique : achetées une fois (Shop.lua), puis équiper /
	    retirer gratuitement.

	Construction : une part invisible et sans masse, soudée au
	HumanoidRootPart et de la taille du corps, sert de "volume"
	d'émission aux particules (forme boîte, émission en surface).
	L'aura est reconstruite après chaque changement de taille, pour que
	les particules suivent la taille du personnage.

	Auras 3D (champ Mesh dans Config.Auras) : en plus des particules,
	une forme (halo, tore, spirale, anneau cosmique) faite dans Blender
	(dossier blender/ du projet). On prend, dans l'ordre :
	  1) ReplicatedStorage.AuraMeshes.<Mesh.Name> : la MeshPart importée
	     depuis le .fbx (ou un Model qui en contient une)
	  2) Mesh.MeshId : chargé une fois au démarrage avec
	     AssetService:CreateMeshPartAsync
	  3) une forme de secours en Parts néon (Mesh.Fallback), pour que
	     l'aura existe même avant l'import des .fbx
	Les pièces de la forme sont soudées avec des Weld (tag "AuraSpin") :
	AuraSpin.client.lua les fait tourner / flotter en local, c'est fluide
	et ça ne coûte rien au serveur.

	Auras fantasy (champ Layers dans Config.Auras) : plusieurs couches
	superposées (flammes + coeur + braises...), chacune avec sa couleur,
	son matériau et sa vitesse. Leur géométrie (taille, centre, forme de
	secours) vient de Shared/Fantasy/AuraShapes, généré par
	blender/fantasy/auras_fantasy.py. Les meshes se rangent aussi dans
	ReplicatedStorage.AuraMeshes : on peut y déposer directement le Model
	importé (AuraInferno, AuraGlacier...), les couches sont retrouvées par
	leur nom à l'intérieur.

	Auras du Pack Vent (champ Wind) : spirales de rubans dessinées par
	chaque client (StarterPlayerScripts/WindAuras.client.lua, code dans
	ReplicatedStorage.WindAuras). Ici on pose seulement l'attribut
	"EquippedWindAura" sur le Player.

	Auras de boss (champ BossDrop) : offertes en battant le boss
	(Events/FantasyBoss.lua les ajoute à data.OwnedAuras).
]]

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local AuraShapes = require(ReplicatedStorage.Shared.Fantasy.AuraShapes)
local RigPlayer = require(ReplicatedStorage.Shared.Fantasy.RigPlayer)
local PlayerData = require(script.Parent.PlayerData)

local Auras = {}

-- Textures fournies avec Roblox (aucun asset à importer).
local TEXTURES = {
	Fire = "rbxasset://textures/particles/fire_main.dds",
	Sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
}

local AURA_PART = "AuraPart"
local MESH_FOLDER = "AuraMeshes" -- dans ReplicatedStorage (à créer dans Studio)
local SPIN_TAG = "AuraSpin"
local WIND_ATTRIBUTE = "EquippedWindAura" -- lu par WindAuras.client.lua (Pack Vent)

-- MeshParts chargées depuis Mesh.MeshId : [MeshId] = MeshPart, ou false si échec.
local loadedMeshes: { [string]: any } = {}

local function colorSequence(colors: { Color3 }): ColorSequence
	if #colors == 1 then
		return ColorSequence.new(colors[1])
	end
	local keypoints = {}
	for i, color in colors do
		table.insert(keypoints, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keypoints)
end

-- Vrai si le joueur peut porter cette aura.
function Auras.IsUnlocked(data, aura): boolean
	if aura.Cost or aura.BossDrop then
		return data.OwnedAuras[aura.Id] == true
	end
	return (data.MaxLevel or 1) >= (aura.RequiredLevel or 1)
end

-- Équipe automatiquement la meilleure aura de niveau quand une nouvelle
-- se débloque. Ne remplace jamais une aura achetée, et ne rééquipe pas
-- une aura que le joueur a retirée lui-même (AuraAutoLevel).
-- Renvoie l'aura nouvellement débloquée (ou nil).
local function autoEquip(data)
	local best = nil
	for _, aura in Config.Auras do
		if not aura.Cost and not aura.BossDrop and Auras.IsUnlocked(data, aura) then
			if not best or aura.RequiredLevel > best.RequiredLevel then
				best = aura
			end
		end
	end
	if not best or data.AuraAutoLevel >= best.RequiredLevel then
		return nil
	end
	data.AuraAutoLevel = best.RequiredLevel
	local current = Config.GetAura(data.EquippedAura)
	if current == nil or not (current.Cost or current.BossDrop) then
		data.EquippedAura = best.Id
	end
	return best
end

-- Supprime l'aura actuelle du personnage.
local function clear(character: Model)
	local old = character:FindFirstChild(AURA_PART)
	if old then
		old:Destroy()
	end
end

---------------------------------------------------------------------
-- Formes 3D (auras Blender)
---------------------------------------------------------------------

-- MeshPart importée dans Studio : ReplicatedStorage.AuraMeshes.<Name>.
-- L'import d'un .fbx donne souvent un Model qui contient la MeshPart :
-- on accepte les deux.
local function findImportedMesh(mesh): MeshPart?
	local folder = ReplicatedStorage:FindFirstChild(MESH_FOLDER)
	-- Cherche aussi à l'intérieur des Models importés (une couche d'aura fantasy).
	local found = folder and folder:FindFirstChild(mesh.Name, true)
	if not found then
		return nil
	end
	if found:IsA("MeshPart") then
		return found
	end
	return found:FindFirstChildWhichIsA("MeshPart", true)
end

-- Règle une pièce de la forme : néon, sans collision ni masse.
local function styleShapePart(p: BasePart, mesh)
	p.Name = "AuraShape"
	local ok, mat = pcall(function()
		return (Enum.Material :: any)[mesh.Material or "Neon"]
	end)
	p.Material = if ok and mat then mat else Enum.Material.Neon
	p.Color = mesh.Color or Color3.new(1, 1, 1)
	p.Transparency = mesh.Transparency or 0
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Anchored = false
end

-- Soude une pièce au HumanoidRootPart. pivot = centre + inclinaison de la
-- forme ; localCF = place de la pièce dans la forme. Le client
-- (AuraSpin.client.lua) recalcule C0 = bob × pivot × rotation × localCF.
local function attach(root: BasePart, holder: BasePart, p: BasePart, pivot: CFrame, localCF: CFrame, mesh, s: number)
	p.CFrame = root.CFrame * pivot * localCF
	p.Parent = holder
	local weld = Instance.new("Weld")
	weld.Name = "AuraWeld"
	weld.Part0 = root
	weld.Part1 = p
	weld.C0 = pivot * localCF
	weld:SetAttribute("Pivot", pivot)
	weld:SetAttribute("Local", localCF)
	weld:SetAttribute("Spin", mesh.Spin or 0)
	weld:SetAttribute("Bob", (mesh.Bob or 0) * s)
	-- Options des auras fantasy (lues par AuraSpin.client.lua)
	if mesh.Flap then
		weld:SetAttribute("Flap", mesh.Flap) -- battement d'aile (degrés)
		weld:SetAttribute("Hinge", (mesh.Hinge or Vector3.zero) * s) -- charnière, depuis le centre de la couche
	end
	if mesh.Flicker then
		weld:SetAttribute("Flicker", mesh.Flicker) -- scintillement (0 à 1)
		weld:SetAttribute("BaseTransparency", mesh.Transparency or 0)
	end
	if mesh.Pulse then
		weld:SetAttribute("Pulse", mesh.Pulse) -- respiration de la transparence (0 à 1)
		weld:SetAttribute("BaseTransparency", mesh.Transparency or 0)
	end
	weld.Parent = p
	if (mesh.Spin or 0) ~= 0 or (mesh.Bob or 0) ~= 0 or mesh.Flap or mesh.Flicker or mesh.Pulse then
		CollectionService:AddTag(weld, SPIN_TAG)
	end
end

local function newPart(shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

-- Anneau horizontal de "count" segments, rayon r. width(theta) donne
-- l'épaisseur du segment. Appelle add(part, localCF) pour chacun.
local function ring(r: number, count: number, height: number, width: (number) -> number, add)
	local length = 2 * math.pi * r / count * 1.08 -- léger recouvrement
	for i = 0, count - 1 do
		local theta = i / count * math.pi * 2
		local pos = Vector3.new(math.cos(theta) * r, 0, math.sin(theta) * r)
		local tangent = Vector3.new(-math.sin(theta), 0, math.cos(theta))
		local p = newPart()
		local w = width(theta)
		p.Size = Vector3.new(w, height, length)
		add(p, CFrame.lookAt(pos, pos + tangent))
	end
end

local function ball(position: Vector3, diameter: number, add)
	local p = newPart(Enum.PartType.Ball)
	p.Size = Vector3.one * diameter
	add(p, CFrame.new(position))
end

-- Formes de secours : même encombrement que les .fbx de blender/
-- (Mesh.Size), construites avec des Parts néon.
local FALLBACKS = {
	-- Anneau plat au-dessus de la tête + 8 rayons
	Halo = function(size: Vector3, s: number, add)
		local r = size.X / 2 * 0.66
		local t = math.max(size.Y, 0.08 * s)
		ring(r, 20, t, function()
			return t * 1.6
		end, add)
		for i = 0, 7 do
			local theta = i / 8 * math.pi * 2
			local dir = Vector3.new(math.cos(theta), 0, math.sin(theta))
			local len = size.X / 2 - r
			local pos = dir * (r + len / 2)
			local p = newPart()
			p.Size = Vector3.new(t * 0.6, t * 0.6, len)
			add(p, CFrame.lookAt(pos, pos + dir))
		end
	end,

	-- Tore ondulé autour de la taille
	Torus = function(size: Vector3, _s: number, add)
		local r = size.X / 2 * 0.86
		local t = size.Y * 0.6
		ring(r, 28, t, function(theta)
			return t * (1 + 0.45 * math.sin(theta * 8))
		end, add)
	end,

	-- Double hélice de perles qui se resserre vers le haut
	Spiral = function(size: Vector3, s: number, add)
		local steps = 22
		for strand = 0, 1 do
			for i = 0, steps - 1 do
				local t = i / (steps - 1)
				local angle = strand * math.pi + t * 2.5 * math.pi * 2
				local r = size.X / 2 * (0.92 - 0.36 * t)
				local pos = Vector3.new(math.cos(angle) * r, (t - 0.5) * size.Y * 0.95, math.sin(angle) * r)
				ball(pos, (0.42 - 0.26 * t) * s, add)
			end
		end
	end,

	-- Anneau de planète + étoiles + 3 petites planètes
	CosmicRing = function(size: Vector3, s: number, add)
		local r = size.X / 2 * 0.8
		ring(r, 30, size.Y * 0.2, function()
			return 0.5 * s
		end, add)
		for i = 0, 9 do
			local theta = i / 10 * math.pi * 2 + 0.2
			ball(Vector3.new(math.cos(theta) * r, 0.05 * s, math.sin(theta) * r), 0.28 * s, add)
		end
		local outer = size.X / 2 * 0.96
		for i = 0, 2 do
			local theta = i / 3 * math.pi * 2 + 0.9
			ball(Vector3.new(math.cos(theta) * outer, 0, math.sin(theta) * outer), 0.6 * s, add)
		end
	end,
}

-- Ajoute la forme 3D de l'aura, à la taille s du personnage.
local function buildMesh(root: BasePart, holder: BasePart, s: number, mesh)
	local tilt = mesh.Tilt or Vector3.zero
	local offset = (mesh.Offset or Vector3.zero) * s
	local pivot = CFrame.new(offset) * CFrame.Angles(math.rad(tilt.X), math.rad(tilt.Y), math.rad(tilt.Z))
	local size = (mesh.Size or Vector3.new(4, 0.5, 4)) * s

	-- 1) / 2) Vraie mesh (importée ou chargée par MeshId)
	local template: MeshPart? = findImportedMesh(mesh)
	if not template and mesh.MeshId then
		local loaded = loadedMeshes[mesh.MeshId]
		if loaded then
			template = loaded :: MeshPart
		end
	end
	if template then
		local p = template:Clone()
		p.Size = size
		styleShapePart(p, mesh)
		attach(root, holder, p, pivot, CFrame.identity, mesh, s)
		return
	end

	-- 3) Forme de secours générée par Blender (auras fantasy)
	if mesh.Proxies then
		for _, row in mesh.Proxies do
			local p, pos, rot = RigPlayer.ProxyPart(row, 2, s)
			p.Anchored = false
			styleShapePart(p, mesh)
			attach(root, holder, p, pivot, CFrame.new(pos * s) * rot, mesh, s)
		end
		return
	end

	-- 3 bis) Forme de secours en Parts (auras Halo, Tore, Spirale, Anneau)
	local fallback = FALLBACKS[mesh.Fallback or ""]
	if not fallback then
		return
	end
	fallback(size, s, function(p: BasePart, localCF: CFrame)
		styleShapePart(p, mesh)
		attach(root, holder, p, pivot, localCF, mesh, s)
	end)
end

-- Construit l'aura sur le personnage, à sa taille actuelle.
local function build(character: Model, aura)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local s = character:GetScale()

	-- Volume d'émission : boîte invisible qui entoure le corps.
	local holder = Instance.new("Part")
	holder.Name = AURA_PART
	holder.Size = Vector3.new(3.4, 5, 3) * s
	holder.CFrame = root.CFrame * CFrame.new(0, -0.4 * s, 0)
	holder.Transparency = 1
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Massless = true
	holder.CastShadow = false
	holder.Anchored = false
	holder.Parent = character

	-- Soudure créée APRÈS le placement : elle garde ce décalage.
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = holder
	weld.Parent = holder

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Aura"
	emitter.Texture = TEXTURES[aura.Texture] or TEXTURES.Sparkle
	emitter.Color = colorSequence(aura.Colors)
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Speed = NumberRange.new(0.2 * s, 0.8 * s)
	emitter.Lifetime = NumberRange.new(0.8, 1.4)
	emitter.Rate = aura.Rate or 25
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, (aura.Size or 0.8) * s),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.3, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Acceleration = Vector3.new(0, (aura.Rise or 2) * s, 0)
	emitter.RotSpeed = NumberRange.new(-(aura.Spin or 30), aura.Spin or 30)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.LightEmission = aura.Texture == "Smoke" and 0 or 0.8
	emitter.LockedToPart = false
	emitter.Parent = holder

	-- Deuxième couche de fumée sombre (aura Tempête)
	if aura.Smoke then
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "AuraSmoke"
		smoke.Texture = TEXTURES.Smoke
		smoke.Color = ColorSequence.new(aura.Smoke)
		smoke.Shape = Enum.ParticleEmitterShape.Box
		smoke.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		smoke.EmissionDirection = Enum.NormalId.Top
		smoke.Speed = NumberRange.new(0.5 * s, 1 * s)
		smoke.Lifetime = NumberRange.new(1, 1.6)
		smoke.Rate = 10
		smoke.Size = NumberSequence.new(1.2 * s, 2 * s)
		smoke.Transparency = NumberSequence.new(0.7, 1)
		smoke.Acceleration = Vector3.new(0, 2 * s, 0)
		smoke.Parent = holder
	end

	-- Halo de lumière autour du joueur
	if (aura.Light or 0) > 0 then
		local light = Instance.new("PointLight")
		light.Color = aura.Colors[math.min(2, #aura.Colors)]
		light.Range = aura.Light * s
		light.Brightness = 1.5
		light.Shadows = false
		light.Parent = holder
	end

	-- Forme 3D (Blender) autour du personnage
	if aura.Mesh then
		buildMesh(root, holder, s, aura.Mesh)
	end

	-- Auras fantasy : plusieurs couches. La géométrie vient d'AuraShapes
	-- (généré par Blender), le style (couleur, vitesse...) de Config.
	if aura.Layers then
		for _, layer in aura.Layers do
			local shape = AuraShapes[layer.Name]
			if shape then
				local mesh = table.clone(layer)
				mesh.Size = layer.Size or shape.Size
				mesh.Offset = shape.Center + (layer.Offset or Vector3.zero)
				mesh.Hinge = shape.Hinge
				mesh.Proxies = shape.Proxies
				buildMesh(root, holder, s, mesh)
			else
				warn("[Auras] Couche inconnue dans AuraShapes :", layer.Name)
			end
		end
	end
end

-- (Re)pose l'aura équipée sur le personnage actuel.
-- À appeler après chaque changement de taille / d'équipement / de niveau.
-- Renvoie l'aura qui vient de se débloquer (pour prévenir le joueur), ou nil.
function Auras.Apply(player: Player)
	local data = PlayerData.Get(player)
	if not data then
		return nil
	end
	local unlocked = autoEquip(data)

	local character = player.Character
	if not character or not character.Parent then
		return unlocked
	end
	clear(character)

	local aura = Config.GetAura(data.EquippedAura)
	local wind = ""
	if aura and Auras.IsUnlocked(data, aura) then
		build(character, aura)
		wind = aura.Wind or ""
	end
	-- Pack Vent : les spirales sont dessinées par chaque client
	-- (WindAuras.client.lua) d'après cet attribut, vu par tous.
	player:SetAttribute(WIND_ATTRIBUTE, wind)
	return unlocked
end

-- Bouton de la boutique sur une aura : acheter, équiper ou retirer.
-- Renvoie (succès, message).
function Auras.Use(player: Player, aura): (boolean, string)
	local data = PlayerData.Get(player)
	if not data then
		return false, "Données non chargées"
	end

	if not Auras.IsUnlocked(data, aura) then
		if aura.BossDrop then
			return false, "Bats le boss " .. aura.BossDrop .. " pour débloquer " .. aura.Name
		end
		if not aura.Cost then
			return false, "Atteins le niveau " .. aura.RequiredLevel .. " pour débloquer " .. aura.Name
		end
		if not PlayerData.Spend(player, aura.Cost) then
			return false, "Pas assez de pièces"
		end
		data.OwnedAuras[aura.Id] = true
		data.EquippedAura = aura.Id
		Auras.Apply(player)
		return true, aura.Icon .. " Aura " .. aura.Name .. " achetée et équipée !"
	end

	if data.EquippedAura == aura.Id then
		data.EquippedAura = ""
		Auras.Apply(player)
		return true, "Aura " .. aura.Name .. " retirée"
	end
	data.EquippedAura = aura.Id
	Auras.Apply(player)
	return true, aura.Icon .. " Aura " .. aura.Name .. " équipée !"
end

-- Charge une fois les MeshId remplis dans Config (si pas de MeshPart
-- importée dans ReplicatedStorage.AuraMeshes). En tâche de fond : tant
-- que ce n'est pas chargé, l'aura utilise sa forme de secours.
task.spawn(function()
	for _, aura in Config.Auras do
		local mesh = aura.Mesh
		if mesh and mesh.MeshId and mesh.MeshId ~= "" and not findImportedMesh(mesh) and loadedMeshes[mesh.MeshId] == nil then
			local ok, result = pcall(function()
				return AssetService:CreateMeshPartAsync(mesh.MeshId)
			end)
			if ok and result then
				loadedMeshes[mesh.MeshId] = result
			else
				loadedMeshes[mesh.MeshId] = false
				warn("[Auras] Impossible de charger la mesh", mesh.MeshId, "pour", aura.Id, ":", result)
			end
		end
	end
end)

return Auras
