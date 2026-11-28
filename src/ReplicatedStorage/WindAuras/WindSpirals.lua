--[[
	WindSpirals.lua  (ModuleScript, ReplicatedStorage.WindAuras)

	Effet du "Pack Auras Roblox" : des rubans (Beams) en spirale autour du
	HumanoidRootPart, qui tournent plus vite quand le joueur court, avec
	des paillettes. Tout est créé côté CLIENT (WindAuras.client.lua), donc
	aucun coût réseau ni serveur.

	Adapté pour Jump Simulator : l'effet suit la taille du personnage
	(jusqu'à x5.5) au lieu d'être bloqué à x1.65.
]]

local Wind = {}

local tau = 2 * math.pi
local white = Color3.new(1, 1, 1)
local MAX_SCALE = 6 -- taille max du perso dans le jeu : 5.5
local swatches = {}

local function paletteAt(colors, t)
	local f = (t % 1) * #colors
	local i = math.floor(f)
	return colors[i + 1]:Lerp(colors[(i + 1) % #colors + 1], f - i)
end

-- Les ColorSequence sont partagées entre avatars ; la teinte change moins
-- souvent que la géométrie.
local function swatch(offer, step)
	local cache = swatches[offer.key]
	if not cache then
		cache = {}
		swatches[offer.key] = cache
	end
	step %= 64
	if not cache[step] then
		local a = paletteAt(offer.colors, step / 64)
		local b = paletteAt(offer.colors, (step + 9) / 64)
		cache[step] = {
			ColorSequence.new(a, b),
			ColorSequence.new(a:Lerp(white, 0.45), b:Lerp(white, 0.65)),
		}
	end
	return cache[step]
end

local function band(a: Attachment, b: Attachment, alpha: number): Beam
	local beam = Instance.new("Beam")
	beam.Name = "Wind"
	beam.Attachment0, beam.Attachment1 = a, b
	beam.FaceCamera = true
	beam.Segments = 6
	beam.LightEmission = 0.78
	beam.LightInfluence = 0
	beam.Brightness = 1.5
	beam.Transparency = NumberSequence.new(alpha)
	beam.Parent = a
	return beam
end

local function glints(node: Attachment, offer)
	local p = Instance.new("ParticleEmitter")
	p.Name = "WindGlints"
	p.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	p.Color = ColorSequence.new(offer.colors[2], offer.colors[#offer.colors])
	p.LightEmission = 1
	p.LightInfluence = 0
	p.LockedToPart = true
	p.Lifetime = NumberRange.new(0.24, 0.58)
	p.Speed = NumberRange.new(0.1, 0.55)
	p.Rate = 2 + offer.tier
	p.Rotation = NumberRange.new(-24, 24)
	p.SpreadAngle = Vector2.new(40, 40)
	p.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.32, 0.09 + offer.tier * 0.014),
		NumberSequenceKeypoint.new(1, 0),
	})
	p.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.3, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	p.Parent = node
	return p
end

-- Échelle de l'effet d'après la taille du HumanoidRootPart (2 studs à x1).
function Wind.scaleOf(root: BasePart): number
	return math.clamp(root.Size.Y / 2, 0.65, MAX_SCALE)
end

function Wind.new(root: BasePart, offer, lite: boolean, seed: number)
	local streams = {}
	local count = if lite then math.min(offer.streams, 2) else offer.streams
	local sections = if lite then 3 else 5
	local angle = seed
	local time = 0
	local tintTick = -1
	local stride = 0
	local sparkles = {}

	for r = 1, count do
		local stream = { nodes = {}, bands = {} }
		for j = 0, sections do
			local node = Instance.new("Attachment")
			node.Name = "WindAuraNode"
			node.Parent = root
			stream.nodes[j + 1] = node
			if j > 0 then
				local a = stream.nodes[j]
				local face = band(a, node, 0.27)
				local edge = if lite then nil else band(a, node, 0.12)
				if edge then
					edge.ZOffset = 0.012
				end
				stream.bands[j] = { face = face, edge = edge }
			end
		end
		if not lite and (r == 1 or (offer.tier >= 4 and r == 3)) then
			table.insert(sparkles, glints(stream.nodes[sections], offer))
		end
		streams[r] = stream
	end

	local lastScale = -1
	local controller = {}

	function controller:update(dt: number)
		time += dt
		local velocity = root.AssemblyLinearVelocity
		local rootScale = Wind.scaleOf(root)
		-- la vitesse "normale" grandit avec le perso
		local target = math.min(Vector2.new(velocity.X, velocity.Z).Magnitude / (30 * rootScale), 1)
		stride += (target - stride) * (1 - math.exp(-dt * 7))
		angle += dt * offer.spin * (1 + stride * 0.38)
		local tick = math.floor(time * 5)

		if rootScale ~= lastScale then
			lastScale = rootScale
			for _, p in sparkles do
				p.Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.32, (0.09 + offer.tier * 0.014) * rootScale),
					NumberSequenceKeypoint.new(1, 0),
				})
			end
		end

		for r, stream in ipairs(streams) do
			local reverse = r >= 3 and r % 2 == 1
			local sign = if reverse then -1 else 1
			local offset = tau * (r - 1) / count
			local sweep = sign * tau * (if reverse then 0.66 else 0.85 + 0.035 * offer.tier)
			local radius = (if reverse then 1.66 else 1.39) + 0.045 * offer.tier
			local span = if reverse then 2.8 else 4.85
			local base = if reverse then -1.85 else -2.4
			for j, node in ipairs(stream.nodes) do
				local t = (j - 1) / sections
				local wave = t * math.pi
				local curl = time * 1.75 + t * 4.1 + offset
				local theta = sign * angle + offset + sweep * t + 0.12 * math.sin(curl)
				local dTheta = sweep + 0.492 * math.cos(curl)
				local rad = radius + 0.38 * math.sin(wave) + 0.09 * math.sin(curl)
				local dRad = 0.38 * math.pi * math.cos(wave) + 0.369 * math.cos(curl)
				local lift = 0.16 * math.sin(curl) + 0.11 * math.sin(time * 2 + offset)
				local dLift = 0.656 * math.cos(curl)
				if offer.key == "solar" then
					rad += 0.53 * t * t
					dRad += 1.06 * t
				elseif offer.key == "aurora" or offer.key == "eclipse" then
					local fold = 2 * wave + offset + time
					lift += 0.32 * math.sin(fold)
					dLift += 0.32 * tau * math.cos(fold)
				end
				local c, s = math.cos(theta), math.sin(theta)
				local tangent = Vector3.new(dRad * c - rad * s * dTheta, span + dLift, dRad * s + rad * c * dTheta)
				node.Position = Vector3.new(rad * c, base + span * t + lift, rad * s) * rootScale
				node.Axis = tangent.Unit
				local curve = tangent.Magnitude * rootScale / (3 * sections)
				local width = (0.012 + math.max(0, math.sin(wave)) ^ 0.78 * offer.width)
					* (if reverse then 0.70 else 1)
					* rootScale
				if j > 1 then
					local last = stream.bands[j - 1]
					last.face.CurveSize1, last.face.Width1 = curve, width
					if last.edge then
						last.edge.CurveSize1, last.edge.Width1 = curve, width * 0.16
					end
				end
				local current = stream.bands[j]
				if current then
					current.face.CurveSize0, current.face.Width0 = curve, width
					if current.edge then
						current.edge.CurveSize0, current.edge.Width0 = curve, width * 0.16
					end
					if tick ~= tintTick then
						local colors = swatch(offer, tick + (j - 1) * 9 + r * 13)
						current.face.Color = colors[1]
						if current.edge then
							current.edge.Color = colors[2]
						end
					end
				end
			end
		end
		tintTick = tick
	end

	function controller:destroy()
		for _, stream in ipairs(streams) do
			for _, node in ipairs(stream.nodes) do
				node:Destroy()
			end
		end
	end

	controller:update(0)
	return controller
end

return Wind
