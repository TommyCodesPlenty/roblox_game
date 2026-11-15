--[[
	Build: small helpers for making the cartoon world out of plain parts.
	Everything is SmoothPlastic and anchored, and colours come from Config.Theme.

	Used by ArenaBuilder (islands, arenas), LobbyExtension (plaza, store, showcase)
	and Dispenser. Decorations never collide, so they cost almost nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Config"))
local Theme = Config.Theme

local Build = {}

function Build.rgb(c): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

function Build.color(name: string): Color3
	return Build.rgb(Theme[name])
end

Build.Outline = Build.rgb(Theme.Outline)

-- A plain anchored part. `where` is a Vector3 (centre) or a CFrame.
function Build.part(
	parent: Instance,
	name: string,
	size: Vector3,
	where: Vector3 | CFrame,
	color: Color3,
	props: { [string]: any }?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.CFrame = if typeof(where) == "CFrame" then where else CFrame.new(where :: Vector3)
	p.Color = color
	if props then
		-- Collision first: the other collision switches only make sense once it is off
		if props.CanCollide ~= nil then
			p.CanCollide = props.CanCollide
		end
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- A decoration: no collisions, no touch, no shadow.
function Build.deco(
	parent: Instance,
	name: string,
	size: Vector3,
	where: Vector3 | CFrame,
	color: Color3,
	props: { [string]: any }?
): Part
	local p = Build.part(parent, name, size, where, color, props)
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end

-- An upright cylinder (a disc when it is short). `at` is its centre.
function Build.disc(
	parent: Instance,
	name: string,
	diameter: number,
	height: number,
	at: Vector3 | CFrame,
	color: Color3,
	props: { [string]: any }?
): Part
	local cf = if typeof(at) == "CFrame" then at else CFrame.new(at :: Vector3)
	local p = Build.part(
		parent,
		name,
		Vector3.new(height, diameter, diameter),
		cf * CFrame.Angles(0, 0, math.pi / 2),
		color,
		props
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

function Build.ball(
	parent: Instance,
	name: string,
	diameter: number,
	at: Vector3 | CFrame,
	color: Color3,
	props: { [string]: any }?
): Part
	local p = Build.deco(parent, name, Vector3.one * diameter, at, color, props)
	p.Shape = Enum.PartType.Ball
	return p
end

-- A soft blob: a box squashed into an ellipsoid (clouds, bushes, awnings).
function Build.blob(
	parent: Instance,
	name: string,
	size: Vector3,
	at: Vector3 | CFrame,
	color: Color3,
	props: { [string]: any }?
): Part
	local p = Build.deco(parent, name, size, at, color, props)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

--[[
	A flat slab with rounded corners, seen from above. `frame` is the slab's centre at
	its top surface; sizeX/sizeZ are its full size. Seven parts.
]]
function Build.roundSlab(
	parent: Instance,
	name: string,
	frame: CFrame,
	sizeX: number,
	sizeZ: number,
	thickness: number,
	radius: number,
	color: Color3,
	collide: boolean
)
	local y = -thickness / 2
	local props = { CanCollide = collide, CastShadow = false }
	Build.part(
		parent,
		name,
		Vector3.new(sizeX - 2 * radius, thickness, sizeZ),
		frame * CFrame.new(0, y, 0),
		color,
		props
	)
	for _, sx in { -1, 1 } do
		Build.part(
			parent,
			name .. "Side",
			Vector3.new(radius, thickness, sizeZ - 2 * radius),
			frame * CFrame.new(sx * (sizeX / 2 - radius / 2), y, 0),
			color,
			props
		)
		for _, sz in { -1, 1 } do
			Build.disc(
				parent,
				name .. "Corner",
				radius * 2,
				thickness,
				frame * CFrame.new(sx * (sizeX / 2 - radius), y, sz * (sizeZ / 2 - radius)),
				color,
				props
			)
		end
	end
end

-- A grassy island: a grass top you walk on, and a dirt cliff under it.
function Build.island(
	parent: Instance,
	name: string,
	frame: CFrame,
	sizeX: number,
	sizeZ: number,
	radius: number
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	Build.roundSlab(model, "Grass", frame, sizeX, sizeZ, 1, radius, Build.color("Grass"), true)
	Build.roundSlab(
		model,
		"Cliff",
		frame * CFrame.new(0, -1, 0),
		sizeX - 1.6,
		sizeZ - 1.6,
		3.5,
		radius - 0.8,
		Build.color("Dirt"),
		false
	)
	return model
end

-- Text on a part's face, in the chunky style: white FredokaOne with a thick dark outline.
function Build.sign(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	color: Color3?,
	pixelsPerStud: number?
): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixelsPerStud or 30
	gui.LightInfluence = 0
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.92, 0.86)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Build.Outline
	stroke.Thickness = 4
	stroke.Parent = label
	return label
end

-- A round cartoon tree. `at` is the ground point. Three parts.
function Build.tree(parent: Instance, at: Vector3, height: number?)
	local h = height or 9
	Build.disc(
		parent,
		"Trunk",
		1.8,
		h * 0.55,
		at + Vector3.new(0, h * 0.275, 0),
		Build.color("Wood"),
		{ CastShadow = false }
	)
	Build.ball(
		parent,
		"Leaves",
		h * 0.75,
		at + Vector3.new(0, h * 0.8, 0),
		Build.color("Leaf"),
		{ CastShadow = true }
	)
	Build.ball(
		parent,
		"Leaves",
		h * 0.5,
		at + Vector3.new(h * 0.22, h * 1.12, h * 0.1),
		Build.color("LeafLight")
	)
end

function Build.bush(parent: Instance, at: Vector3, size: number?)
	local s = size or 4
	Build.blob(
		parent,
		"Bush",
		Vector3.new(s * 1.4, s, s * 1.2),
		at + Vector3.new(0, s * 0.35, 0),
		Build.color("Leaf")
	)
	Build.blob(
		parent,
		"Bush",
		Vector3.new(s * 0.9, s * 0.8, s * 0.9),
		at + Vector3.new(s * 0.5, s * 0.5, s * 0.2),
		Build.color("LeafLight")
	)
end

local FLOWERS = { "Red", "Yellow", "Pink", "White", "Purple", "Orange" }

-- A patch of three flowers.
function Build.flowers(parent: Instance, at: Vector3, seed: number)
	for i = 0, 2 do
		local a = seed * 1.7 + i * 2.1
		local name = FLOWERS[(seed + i) % #FLOWERS + 1]
		Build.ball(
			parent,
			"Flower",
			0.9,
			at + Vector3.new(math.cos(a) * 1.1, 0.45, math.sin(a) * 1.1),
			Build.color(name)
		)
	end
end

-- A wooden fence from `from` to `to` (ground points): posts with two rails.
function Build.fence(parent: Instance, from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	if length < 1 then
		return
	end
	local mid = (from + to) / 2
	local frame = CFrame.lookAt(mid, to)
	for _, y in { 0.9, 1.7 } do
		Build.part(
			parent,
			"FenceRail",
			Vector3.new(0.3, 0.35, length),
			frame * CFrame.new(0, y, 0),
			Build.color("Wood"),
			{ CastShadow = false }
		)
	end
	local posts = math.max(2, math.floor(length / 10) + 1)
	for i = 0, posts - 1 do
		local p = from:Lerp(to, i / (posts - 1))
		Build.deco(
			parent,
			"FencePost",
			Vector3.new(0.7, 2.4, 0.7),
			p + Vector3.new(0, 1.2, 0),
			Build.color("WoodDark")
		)
	end
end

-- A puffy cloud made of three blobs.
function Build.cloud(parent: Instance, at: Vector3, size: number)
	Build.blob(parent, "Cloud", Vector3.new(size, size * 0.42, size * 0.7), at, Build.color("Cloud"))
	Build.blob(
		parent,
		"Cloud",
		Vector3.new(size * 0.6, size * 0.36, size * 0.5),
		at + Vector3.new(size * 0.38, size * 0.08, size * 0.1),
		Build.color("Cloud")
	)
	Build.blob(
		parent,
		"Cloud",
		Vector3.new(size * 0.55, size * 0.3, size * 0.45),
		at + Vector3.new(-size * 0.4, -size * 0.02, -size * 0.1),
		Build.color("Cloud")
	)
end

return Build
