--[[
	RigPlayer.lua  (ModuleScript partagé)

	Rejoue dans Roblox les animations faites dans Blender
	(dossier blender/fantasy/ du projet), sans rien publier :
	pas d'AnimationId, pas d'éditeur d'animation.

	Blender exporte deux modules par créature :
	  <Nom>Rig.lua    les os (pivot + parent), la liste des pièces du .fbx
	                  et des formes de secours en Parts ("proxys")
	  <Nom>Anims.lua  pour chaque animation, la rotation (quaternion) et
	                  le déplacement de chaque os, 10 fois par seconde

	Ici :
	  RigPlayer.SampleTrack   lit une piste à un instant donné
	  RigPlayer.BuildVisual   construit le modèle (vraies meshes si le
	                          .fbx est importé, sinon les proxys)
	  RigPlayer.new           un lecteur : :Play(), :Update()

	Les pièces sont ancrées et déplacées par CFrame à chaque image
	(workspace:BulkMoveTo). C'est fait côté client : rien ne passe par
	le réseau, et c'est fluide même avec un gros boss.
]]

local RigPlayer = {}

local IDENTITY = CFrame.identity

---------------------------------------------------------------------
-- Lecture d'une animation
---------------------------------------------------------------------

-- Position dans l'animation : (index de l'échantillon, fraction vers le suivant).
function RigPlayer.Locate(anim, t: number): (number, number)
	if anim.Loop then
		t %= anim.Length
	else
		t = math.clamp(t, 0, anim.Length)
	end
	local f = t * anim.Fps
	local i = math.min(math.floor(f), anim.Count - 2)
	return i, math.clamp(f - i, 0, 1)
end

-- Transformation locale d'un os : CFrame (déplacement + rotation).
function RigPlayer.SampleTrack(track, i: number, alpha: number): CFrame
	local cf = IDENTITY
	local r = track.R
	if r then
		local a = i * 4
		local q0 = CFrame.new(0, 0, 0, r[a + 1], r[a + 2], r[a + 3], r[a + 4])
		local q1 = CFrame.new(0, 0, 0, r[a + 5], r[a + 6], r[a + 7], r[a + 8])
		cf = q0:Lerp(q1, alpha)
	end
	local p = track.P
	if p then
		local a = i * 3
		local x = p[a + 1] + (p[a + 4] - p[a + 1]) * alpha
		local y = p[a + 2] + (p[a + 5] - p[a + 2]) * alpha
		local z = p[a + 3] + (p[a + 6] - p[a + 3]) * alpha
		cf = CFrame.new(x, y, z) * cf
	end
	return cf
end

---------------------------------------------------------------------
-- Construction du modèle
---------------------------------------------------------------------

local function stylePart(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function material(name: string): Enum.Material
	local ok, value = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return ok and value or Enum.Material.SmoothPlastic
end

-- Crée une Part à partir d'une ligne de proxy :
-- forme (1 boule, 2 cylindre, 3 bloc), puis les champs à partir de `at`.
-- Renvoie la part, sa position et sa rotation de repos.
function RigPlayer.ProxyPart(row, at: number, scale: number): (Part, Vector3, CFrame)
	local shape = row[1]
	local pos = Vector3.new(row[at], row[at + 1], row[at + 2])
	local rot = CFrame.new(0, 0, 0, row[at + 3], row[at + 4], row[at + 5], row[at + 6])
	local size = Vector3.new(row[at + 7], row[at + 8], row[at + 9]) * scale
	local part = Instance.new("Part")
	if shape == 2 then
		part.Shape = Enum.PartType.Cylinder
	elseif shape == 1 then
		-- Une "Ball" est toujours ronde : SpecialMesh pour une boule aplatie.
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.Size = size
	stylePart(part)
	return part, pos, rot
end

-- Retrouve comment le .fbx a été posé dans Studio (échelle, orientation)
-- en comparant le centre de ses pièces avec ceux prévus par Blender.
-- Renvoie (T, k) : position prévue d  ->  T * ((d - dbar) * k).
local UPS = { CFrame.identity, CFrame.Angles(-math.pi / 2, 0, 0), CFrame.Angles(math.pi / 2, 0, 0), CFrame.Angles(math.pi, 0, 0) }

local function fit(list: { { Data: Vector3, Real: Vector3 } }): (CFrame, number, Vector3)
	local dbar, cbar = Vector3.zero, Vector3.zero
	for _, p in list do
		dbar += p.Data
		cbar += p.Real
	end
	dbar /= #list
	cbar /= #list
	local sd, sc = 0, 0
	for _, p in list do
		sd += (p.Data - dbar).Magnitude ^ 2
		sc += (p.Real - cbar).Magnitude ^ 2
	end
	local k = math.sqrt(sc / math.max(sd, 1e-6))

	local best, bestErr = CFrame.identity, math.huge
	for _, up in UPS do
		local a, b = 0, 0
		local inv = up:Inverse()
		for _, p in list do
			local d = (p.Data - dbar) * k
			local c = inv * (p.Real - cbar)
			a += c.X * d.X + c.Z * d.Z
			b += c.X * d.Z - c.Z * d.X
		end
		local rot = up * CFrame.Angles(0, math.atan2(b, a), 0)
		local err = 0
		for _, p in list do
			err += (rot * ((p.Data - dbar) * k) - (p.Real - cbar)).Magnitude ^ 2
		end
		if err < bestErr then
			best, bestErr = rot, err
		end
	end
	return CFrame.new(cbar) * best, k, dbar
end

--[[
	Construit le modèle d'un rig.
	  rig       module <Nom>Rig
	  template  Model importé depuis le .fbx (ou nil : formes de secours)
	  scale     taille du boss (1 = taille Blender, en studs)
	  options   { VertexColors = true }  -- false : chaque pièce prend sa couleur unie
	Renvoie (model, pieces, usedMeshes) ; pieces = { {Part, Bone, Pos, Rot, Glow} }.
]]
function RigPlayer.BuildVisual(rig, template: Instance?, scale: number, options: { [string]: any }?)
	local model = Instance.new("Model")
	model.Name = rig.Name .. "Visual"
	local pieces = {}
	local vertexColors = not (options and options.VertexColors == false)

	-- 1) Vraies meshes (le .fbx importé dans ReplicatedStorage.BossMeshes)
	if template then
		local byName: { [string]: BasePart } = {}
		for _, d in template:GetDescendants() do
			if d:IsA("BasePart") then
				byName[d.Name] = d
			end
		end
		local matched = {}
		for _, info in rig.Parts do
			local source = byName[info.Name]
			if source then
				table.insert(matched, { Info = info, Source = source, Data = info.Center, Real = source.Position })
			end
		end
		if #matched >= 3 then
			local T, k, dbar = fit(matched)
			local inv = T:Inverse()
			for _, m in matched do
				local part = (m.Source :: BasePart):Clone()
				for _, child in part:GetChildren() do
					if not child:IsA("SurfaceAppearance") then
						child:Destroy()
					end
				end
				local rel = inv * (m.Source :: BasePart).CFrame
				stylePart(part)
				part.Size = part.Size * (scale / k)
				part.Material = material(m.Info.Material)
				part.Transparency = m.Info.Transparency
				local glow = m.Info.Material == "Neon"
				part.Color = if glow or not vertexColors then m.Info.Color else Color3.new(1, 1, 1)
				part.CastShadow = not glow
				part.Parent = model
				table.insert(pieces, {
					Part = part,
					Bone = m.Info.Bone,
					Pos = rel.Position / k + dbar,
					Rot = rel.Rotation,
					Glow = glow,
					Color = part.Color,
				})
			end
			if #matched < #rig.Parts then
				warn(string.format("[RigPlayer] %s : %d pièces sur %d trouvées dans le modèle importé", rig.Name, #matched, #rig.Parts))
			end
			return model, pieces, true
		end
		warn("[RigPlayer] " .. rig.Name .. " : modèle importé non reconnu (noms des MeshParts ?), formes de secours utilisées")
	end

	-- 2) Formes de secours : boules, cylindres et blocs
	local materials = {}
	for i, name in rig.ProxyMaterials do
		materials[i] = material(name)
	end
	for _, row in rig.Proxies do
		local part, pos, rot = RigPlayer.ProxyPart(row, 4, scale)
		local mat = materials[row[3]]
		part.Material = mat
		part.Color = Color3.fromRGB(row[14], row[15], row[16])
		part.Transparency = row[17]
		local glow = mat == Enum.Material.Neon
		part.CastShadow = not glow
		part.Parent = model
		table.insert(pieces, { Part = part, Bone = row[2], Pos = pos, Rot = rot, Glow = glow, Color = part.Color })
	end
	return model, pieces, false
end

---------------------------------------------------------------------
-- Lecteur
---------------------------------------------------------------------

local Player = {}
Player.__index = Player

function RigPlayer.new(rig, anims, pieces, scale: number)
	local self = setmetatable({}, Player)
	self.Rig = rig
	self.Anims = anims
	self.Scale = scale
	self.Local = table.create(#rig.Bones, IDENTITY) -- pose locale de chaque os
	self.Global = table.create(#rig.Bones, IDENTITY) -- transformation de chaque os dans le repère du rig
	self.From = nil -- pose de départ d'un fondu
	self.BlendStart = 0
	self.BlendTime = 0
	self.Name = nil
	self.Anim = nil
	self.Start = 0
	self._parts = table.create(#pieces)
	self._cframes = table.create(#pieces)
	self._pieces = pieces
	for i, piece in pieces do
		self._parts[i] = piece.Part
	end
	return self
end

-- Lance une animation. start = heure de début (même horloge que :Update).
function Player:Play(name: string, start: number, fade: number?)
	local anim = self.Anims[name]
	if not anim then
		return false
	end
	if self.Anim and (fade or 0.25) > 0 then
		self.From = table.clone(self.Local)
		self.BlendStart = start
		self.BlendTime = fade or 0.25
	else
		self.From = nil
	end
	self.Name = name
	self.Anim = anim
	self.Start = start
	return true
end

-- Vrai quand une animation non bouclée est arrivée au bout.
function Player:IsFinished(now: number): boolean
	local anim = self.Anim
	return anim ~= nil and not anim.Loop and now - self.Start >= anim.Length
end

-- Temps (s) auquel un évènement de l'animation en cours a lieu, ou nil.
function Player:EventTime(name: string): number?
	local anim = self.Anim
	return anim and anim.Events and anim.Events[name]
end

-- Calcule la pose à l'instant `now` et déplace les pièces. root = CFrame du boss au sol.
function Player:Update(now: number, root: CFrame)
	local anim = self.Anim
	local bones = self.Rig.Bones
	local locals, globals = self.Local, self.Global
	local scale = self.Scale

	local i, alpha = 0, 0
	local tracks = nil
	if anim then
		i, alpha = RigPlayer.Locate(anim, now - self.Start)
		tracks = anim.Tracks
	end
	local blend = 1
	local from = self.From
	if from then
		blend = math.clamp((now - self.BlendStart) / self.BlendTime, 0, 1)
		blend = blend * blend * (3 - 2 * blend)
		if blend >= 1 then
			self.From = nil
			from = nil
		end
	end

	for b, bone in bones do
		local track = tracks and tracks[b]
		local cf = track and RigPlayer.SampleTrack(track, i, alpha) or IDENTITY
		if from then
			cf = from[b]:Lerp(cf, blend)
		end
		locals[b] = cf
		local parent = bone.Parent > 0 and globals[bone.Parent] or IDENTITY
		local pivot = bone.Pivot
		globals[b] = parent * CFrame.new(pivot + cf.Position) * cf.Rotation * CFrame.new(-pivot)
	end

	local cframes = self._cframes
	for p, piece in self._pieces do
		local g = globals[piece.Bone]
		cframes[p] = root * CFrame.new((g * piece.Pos) * scale) * (g.Rotation * piece.Rot)
	end
	workspace:BulkMoveTo(self._parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Position dans le monde d'un point du rig (ex. rig.Mouth) attaché à un os.
function Player:PointWorld(root: CFrame, point: Vector3, boneIndex: number): Vector3
	local g = self.Global[boneIndex] or IDENTITY
	return root * ((g * point) * self.Scale)
end

function Player:BoneIndex(name: string): number
	for i, bone in self.Rig.Bones do
		if bone.Name == name then
			return i
		end
	end
	return 1
end

return RigPlayer
