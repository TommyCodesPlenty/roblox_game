-- The coin icon: a small golden ball, used wherever coins are shown.
local C = {}
function C.Mount(parent, size, position)
	local view = Instance.new("ViewportFrame")
	view.Name = "GoldenBallIcon"
	view.Size = size or UDim2.fromOffset(28, 28)
	view.Position = position or UDim2.new()
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(145, 122, 65)
	view.LightColor = Color3.fromRGB(255, 246, 216)
	view.LightDirection = Vector3.new(-1, -1, -1)
	local ball = Instance.new("Part")
	ball.Name = "GoldenBall"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * 2
	ball.Color = Color3.fromRGB(244, 184, 43)
	ball.Material = Enum.Material.SmoothPlastic
	ball.Reflectance = 0.18
	ball.Anchored = true
	ball.CanCollide = false
	ball.Parent = view
	local camera = Instance.new("Camera")
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.4, 3.5), Vector3.zero)
	camera.FieldOfView = 42
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = parent
	return view
end
return table.freeze(C)
