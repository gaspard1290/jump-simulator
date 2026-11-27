--[[
	UIKit.lua  (ModuleScript client)

	Petite boîte à outils partagée par tous les composants de l'interface :
	couleurs du thème, police, et fonctions pour créer des instances
	en une ligne (create, corner, stroke, label, button...).
]]

local TweenService = game:GetService("TweenService")

local UIKit = {}

---------------------------------------------------------------------
-- Thème
---------------------------------------------------------------------

UIKit.Font = Enum.Font.FredokaOne
UIKit.Colors = {
	Gold = Color3.fromRGB(255, 215, 60),
	GoldDark = Color3.fromRGB(200, 140, 20),
	Panel = Color3.fromRGB(28, 30, 46),
	PanelLight = Color3.fromRGB(48, 52, 78),
	White = Color3.new(1, 1, 1),
	Black = Color3.new(0, 0, 0),
	Green = Color3.fromRGB(80, 210, 110),
	GreenDark = Color3.fromRGB(40, 150, 70),
	Blue = Color3.fromRGB(70, 160, 255),
	Red = Color3.fromRGB(240, 80, 80),
	Grey = Color3.fromRGB(120, 124, 140),
	Purple = Color3.fromRGB(170, 100, 255),
	TextSoft = Color3.fromRGB(200, 205, 225),
}

-- Couleurs des confettis et des effets festifs.
UIKit.Festive = {
	Color3.fromRGB(255, 80, 80),
	Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(90, 230, 110),
	Color3.fromRGB(70, 170, 255),
	Color3.fromRGB(200, 100, 255),
	Color3.fromRGB(255, 140, 220),
}

---------------------------------------------------------------------
-- Création d'instances
---------------------------------------------------------------------

-- create("Frame", { Size = ..., Parent = ... }, { enfants })
-- Parent est appliqué en dernier (plus rapide, évite les "flashs").
function UIKit.create(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		else
			(inst :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local create = UIKit.create

function UIKit.corner(radius: number?)
	return create("UICorner", { CornerRadius = UDim.new(0, radius or 12) })
end

function UIKit.round()
	return create("UICorner", { CornerRadius = UDim.new(1, 0) })
end

function UIKit.stroke(color: Color3?, thickness: number?, transparency: number?)
	return create("UIStroke", {
		Color = color or UIKit.Colors.White,
		Thickness = thickness or 2,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function UIKit.padding(all: number)
	local u = UDim.new(0, all)
	return create("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function UIKit.gradient(c0: Color3, c1: Color3, rotation: number?)
	return create("UIGradient", { Color = ColorSequence.new(c0, c1), Rotation = rotation or 90 })
end

-- Texte stylé "simulator" : police ronde + contour noir.
function UIKit.label(props: { [string]: any })
	local merged = {
		BackgroundTransparency = 1,
		Font = UIKit.Font,
		TextColor3 = UIKit.Colors.White,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
	}
	for k, v in props do
		merged[k] = v
	end
	-- Options propres à UIKit (pas des propriétés Roblox) : on les retire.
	local strokeThickness = merged.StrokeThickness or 2
	local maxTextSize = merged.MaxTextSize or 60
	merged.StrokeThickness = nil
	merged.MaxTextSize = nil
	local l = create("TextLabel", merged)
	create("UIStroke", {
		Name = "TextStroke",
		Thickness = strokeThickness,
		Color = UIKit.Colors.Black,
		Transparency = 0.2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = l,
	})
	-- Évite le texte géant sur grand écran.
	create("UITextSizeConstraint", { MaxTextSize = maxTextSize, Parent = l })
	return l
end

-- Bouton coloré avec effet "enfoncé" au clic et léger grossissement au survol.
function UIKit.button(props: { [string]: any }, text: string?)
	local color = props.BackgroundColor3 or UIKit.Colors.Green
	local merged = {
		AutoButtonColor = false,
		BackgroundColor3 = color,
		Text = "",
	}
	for k, v in props do
		merged[k] = v
	end
	local b = create("TextButton", merged, {
		UIKit.corner(10),
		UIKit.stroke(UIKit.Colors.White, 2, 0.1),
		create("UIGradient", {
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)),
			Rotation = 90,
		}),
	})
	local scale = create("UIScale", { Parent = b })
	if text then
		UIKit.label({
			Name = "Label",
			Size = UDim2.new(1, -10, 1, -6),
			Position = UDim2.fromOffset(5, 3),
			Text = text,
			MaxTextSize = 26,
			Parent = b,
		})
	end

	local quick = TweenInfo.new(0.1, Enum.EasingStyle.Quad)
	b.MouseEnter:Connect(function()
		TweenService:Create(scale, quick, { Scale = 1.05 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(scale, quick, { Scale = 1 }):Play()
	end)
	b.MouseButton1Down:Connect(function()
		TweenService:Create(scale, quick, { Scale = 0.93 }):Play()
	end)
	b.MouseButton1Up:Connect(function()
		TweenService:Create(scale, quick, { Scale = 1 }):Play()
	end)
	return b
end

-- Change le texte d'un bouton créé avec UIKit.button.
function UIKit.setButtonText(b: TextButton, text: string)
	local l = b:FindFirstChild("Label") :: TextLabel?
	if l then
		l.Text = text
	end
end

---------------------------------------------------------------------
-- Animations
---------------------------------------------------------------------

function UIKit.tween(inst: Instance, duration: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local t = TweenService:Create(inst, TweenInfo.new(duration, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- Fait disparaître en fondu un objet ET tout ce qu'il contient
-- (textes, contours, fonds, images), puis le détruit.
function UIKit.fadeOutAndDestroy(root: Instance, duration: number)
	local function fade(inst: Instance)
		if inst:IsA("TextLabel") or inst:IsA("TextButton") then
			UIKit.tween(inst, duration, { TextTransparency = 1, BackgroundTransparency = 1 })
		elseif inst:IsA("ImageLabel") then
			UIKit.tween(inst, duration, { ImageTransparency = 1, BackgroundTransparency = 1 })
		elseif inst:IsA("Frame") then
			UIKit.tween(inst, duration, { BackgroundTransparency = 1 })
		elseif inst:IsA("UIStroke") then
			UIKit.tween(inst, duration, { Transparency = 1 })
		end
	end
	fade(root)
	for _, d in root:GetDescendants() do
		fade(d)
	end
	task.delay(duration + 0.05, function()
		root:Destroy()
	end)
end

-- Formate des secondes en "4:05".
function UIKit.formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

return UIKit
