--[[
	WindAuraCatalog.lua  (ModuleScript, ReplicatedStorage.WindAuras)

	Catalogue du "Pack Auras Roblox" (spirales de vent multicolores).
	Les clés (pearl, zephyr...) relient Config.Auras (champ Wind) à l'effet
	dessiné par WindSpirals. Le niveau de déblocage se règle dans
	Config.Auras, pas ici.

	streams : nombre de spirales ; spin : vitesse ; width : largeur des rubans.
	(Les champs prix / vitesse / saut du pack d'origine ont été retirés :
	dans Jump Simulator les auras sont purement visuelles.)
]]

local rgb = Color3.fromRGB

local offers = {
	{
		key = "pearl",
		name = "Pearl Mist",
		streams = 2,
		spin = 0.89,
		width = 0.15,
		colors = { rgb(114, 229, 255), rgb(167, 145, 255), rgb(255, 175, 228), rgb(174, 255, 227) },
	},
	{
		key = "zephyr",
		name = "Jade Zephyr",
		streams = 2,
		spin = 1.22,
		width = 0.19,
		colors = { rgb(28, 186, 166), rgb(88, 255, 180), rgb(230, 255, 130), rgb(68, 224, 233) },
	},
	{
		key = "tide",
		name = "Tidal Waltz",
		streams = 3,
		spin = 1.47,
		width = 0.23,
		colors = { rgb(58, 88, 245), rgb(23, 199, 255), rgb(170, 255, 252), rgb(132, 104, 255) },
	},
	{
		key = "solar",
		name = "Solar Flare",
		streams = 3,
		spin = 1.78,
		width = 0.27,
		colors = { rgb(255, 56, 104), rgb(255, 129, 41), rgb(255, 239, 105), rgb(255, 134, 172) },
	},
	{
		key = "aurora",
		name = "Aurora Veil",
		streams = 4,
		spin = 1.99,
		width = 0.30,
		colors = { rgb(120, 72, 255), rgb(255, 94, 222), rgb(84, 255, 212), rgb(91, 178, 255) },
	},
	{
		key = "eclipse",
		name = "Prismatic Eclipse",
		streams = 5,
		spin = 2.18,
		width = 0.34,
		colors = { rgb(155, 81, 255), rgb(255, 67, 168), rgb(255, 208, 88), rgb(71, 255, 226), rgb(66, 149, 255) },
	},
}

local catalog = { offers = offers, byKey = {} }
for tier, offer in ipairs(offers) do
	offer.tier = tier
	catalog.byKey[offer.key] = offer
end

return catalog
