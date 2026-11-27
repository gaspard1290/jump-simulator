--[[
	UIKit.lua  (ModuleScript partagé, utilisé par les LocalScripts)

	Petits outils pour construire les interfaces par code, avec le même
	style que le HUD principal (police FredokaOne, panneaux sombres
	arrondis, texte avec contour noir).
]]

local UIKit = {}

UIKit.FONT = Enum.Font.FredokaOne
UIKit.GOLD = Color3.fromRGB(255, 215, 60)
UIKit.PANEL_BG = Color3.fromRGB(25, 25, 35)
UIKit.GREEN = Color3.fromRGB(110, 230, 120)
UIKit.MUTED = Color3.fromRGB(200, 200, 220)

-- Crée une instance avec ses propriétés et ses enfants.
-- Parent est appliqué en dernier (plus performant).
function UIKit.create(className: string, props: { [string]: any }, children: { Instance }?): any
	local inst = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(inst :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function UIKit.corner(radius: number)
	return UIKit.create("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function UIKit.stroke(color: Color3, thickness: number)
	return UIKit.create("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function UIKit.padding(px: number)
	return UIKit.create("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
	})
end

-- TextLabel transparent avec contour noir, texte à l'échelle.
function UIKit.label(props: { [string]: any })
	local defaults = {
		BackgroundTransparency = 1,
		Font = UIKit.FONT,
		TextColor3 = Color3.new(1, 1, 1),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for k, v in props do
		defaults[k] = v
	end
	local l = UIKit.create("TextLabel", defaults)
	UIKit.create("UIStroke", { Thickness = 1.5, Color = Color3.new(0, 0, 0), Transparency = 0.3, Parent = l })
	return l
end

-- Panneau sombre arrondi avec bordure blanche.
function UIKit.panel(props: { [string]: any }, children: { Instance }?)
	local defaults = {
		BackgroundColor3 = UIKit.PANEL_BG,
		BackgroundTransparency = 0.25,
	}
	for k, v in props do
		defaults[k] = v
	end
	local frame = UIKit.create("Frame", defaults, children)
	UIKit.corner(14).Parent = frame
	UIKit.stroke(Color3.new(1, 1, 1), 2).Parent = frame
	return frame
end

-- Barre de progression : renvoie (cadre, remplissage).
function UIKit.progressBar(props: { [string]: any }, fillColor: Color3)
	local defaults = { BackgroundColor3 = Color3.fromRGB(50, 50, 65) }
	for k, v in props do
		defaults[k] = v
	end
	local bar = UIKit.create("Frame", defaults, { UIKit.corner(6) })
	local fill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = fillColor,
		Parent = bar,
	}, { UIKit.corner(6) })
	return bar, fill
end

-- ScreenGui qui survit à la mort du personnage.
function UIKit.screenGui(name: string, displayOrder: number?)
	local player = game:GetService("Players").LocalPlayer
	return UIKit.create("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		DisplayOrder = displayOrder or 0,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
end

return UIKit
