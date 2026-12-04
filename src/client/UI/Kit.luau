--[[
	Kit: small helpers so every screen is built the same way (colours, fonts, rounded corners).

		local Kit = require(script.Parent.Parent.UI.Kit)
		local button = Kit.Button(parent, "BUY", Kit.Colors.Green, function() ... end)
]]

local TweenService = game:GetService("TweenService")

local Kit = {}

Kit.Colors = {
	Panel = Color3.fromRGB(24, 28, 44),
	PanelLight = Color3.fromRGB(38, 44, 66),
	Text = Color3.fromRGB(255, 255, 255),
	Dim = Color3.fromRGB(170, 180, 205),
	Accent = Color3.fromRGB(0, 210, 255),
	Green = Color3.fromRGB(60, 200, 90),
	Red = Color3.fromRGB(230, 70, 70),
	Gold = Color3.fromRGB(255, 200, 50),
	Purple = Color3.fromRGB(170, 100, 255),
	Pink = Color3.fromRGB(255, 110, 210),
	Grey = Color3.fromRGB(90, 96, 115),
	Cash = Color3.fromRGB(120, 255, 120),
	Dust = Color3.fromRGB(200, 150, 255),
	Core = Color3.fromRGB(255, 120, 220),
}

Kit.Bold = Font.fromEnum(Enum.Font.GothamBold)
Kit.Black = Font.fromEnum(Enum.Font.GothamBlack)
Kit.Medium = Font.fromEnum(Enum.Font.GothamMedium)

function Kit.new(className: string, props: { [string]: any }?, parent: Instance?): any
	local instance = Instance.new(className)
	if props then
		for key, value in props do
			(instance :: any)[key] = value
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function Kit.Corner(parent: Instance, radius: number?)
	return Kit.new("UICorner", { CornerRadius = UDim.new(0, radius or 12) }, parent)
end

function Kit.Stroke(parent: Instance, color: Color3?, thickness: number?, border: boolean?)
	return Kit.new("UIStroke", {
		Color = color or Color3.new(0, 0, 0),
		Thickness = thickness or 2,
		ApplyStrokeMode = if border then Enum.ApplyStrokeMode.Border else Enum.ApplyStrokeMode.Contextual,
	}, parent)
end

function Kit.Padding(parent: Instance, px: number)
	local u = UDim.new(0, px)
	return Kit.new(
		"UIPadding",
		{ PaddingLeft = u, PaddingRight = u, PaddingTop = u, PaddingBottom = u },
		parent
	)
end

function Kit.List(parent: Instance, vertical: boolean, spacing: number?, align: Enum.HorizontalAlignment?)
	return Kit.new("UIListLayout", {
		FillDirection = if vertical then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, spacing or 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	}, parent)
end

function Kit.Label(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local label = Kit.new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = Kit.Bold,
		Text = text,
		TextColor3 = Kit.Colors.Text,
		TextScaled = true,
		Size = UDim2.fromScale(1, 1),
	}, parent)
	if props then
		for key, value in props do
			(label :: any)[key] = value
		end
	end
	return label
end

function Kit.Panel(parent: Instance, props: { [string]: any }?): Frame
	local frame = Kit.new("Frame", {
		BackgroundColor3 = Kit.Colors.Panel,
		BorderSizePixel = 0,
	}, parent)
	if props then
		for key, value in props do
			(frame :: any)[key] = value
		end
	end
	Kit.Corner(frame, 14)
	Kit.Stroke(frame, Color3.fromRGB(70, 80, 120), 2, true)
	return frame
end

-- A chunky button that squishes when pressed.
function Kit.Button(
	parent: Instance,
	text: string,
	color: Color3,
	onClick: () -> (),
	props: { [string]: any }?
): TextButton
	local button = Kit.new("TextButton", {
		BackgroundColor3 = color,
		AutoButtonColor = true,
		FontFace = Kit.Black,
		Text = text,
		TextColor3 = Kit.Colors.Text,
		TextScaled = true,
		Size = UDim2.fromOffset(120, 40),
	}, parent)
	if props then
		for key, value in props do
			(button :: any)[key] = value
		end
	end
	Kit.Corner(button, 10)
	Kit.Stroke(button, Color3.new(0, 0, 0), 2, true).Transparency = 0.4
	Kit.Stroke(button, Color3.new(0, 0, 0), 1.5)
	Kit.new("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 4),
	}, button)
	local scale = Kit.new("UIScale", {}, button)
	button.MouseButton1Down:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.06), { Scale = 0.92 }):Play()
	end)
	button.MouseButton1Up:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.1), { Scale = 1 }):Play()
	end)
	button.MouseLeave:Connect(function()
		scale.Scale = 1
	end)
	button.Activated:Connect(onClick)
	return button
end

function Kit.Tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
)
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		goal
	)
	tween:Play()
	-- A text outline (UIStroke) does not fade with the text: fade it along, or it stays on screen.
	if goal.TextTransparency ~= nil then
		for _, child in instance:GetChildren() do
			if child:IsA("UIStroke") and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
				TweenService:Create(
					child,
					TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
					{ Transparency = goal.TextTransparency }
				):Play()
			end
		end
	end
	return tween
end

-- Pops an element in (scale 0 -> 1).
function Kit.Pop(instance: GuiObject)
	local scale = instance:FindFirstChildOfClass("UIScale") or Kit.new("UIScale", {}, instance)
	scale.Scale = 0.6
	Kit.Tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
end

return Kit
