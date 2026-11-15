--[[
	BallModels: builds the look of each ball out of parts. Looks only: the server never
	sees these, and every ball still collides as the same circle (Config.Combat.BallRadius).

	Each ball is a Model with:
	  - a shell sphere and decorations that ROLL with the ball,
	  - decorations that stay upright (they don't spin),
	  - small satellites that orbit it (rarer balls only).

	Add a new look by writing one more function in STYLES and naming it in the ball's
	`visual.style` (Config/Balls.luau).

	Usage:
		local ball = BallModels.Build(def, parent, true)
		ball:Update(cframe, rollAngle, timeSeconds)   -- every frame
		ball:SetFlash(true)                            -- red hit flash
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Config"))

local BallModels = {}
local Details = require(game.ReplicatedStorage.BallArena.BallDetails)

local R = Config.Combat.BallRadius
local D = R * 2
local FLASH = Color3.fromRGB(255, 70, 70)

local function rgb(c): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function material(name: string): Enum.Material
	local ok, m = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return ok and m or Enum.Material.SmoothPlastic
end

local function newPart(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

type Builder = {
	model: Model,
	def: any,
	color: Color3,
	accent: Color3,
	rolling: { { part: Part, offset: CFrame } },
	upright: { { part: Part, offset: CFrame } },
	flashParts: { { part: Part, color: Color3 } },
}

-- A piece that rolls with the ball
local function roll(b: Builder, props, offset: CFrame, flashes: boolean?): Part
	props.Parent = b.model
	local part = newPart(props)
	table.insert(b.rolling, { part = part, offset = offset })
	if flashes then
		table.insert(b.flashParts, { part = part, color = part.Color })
	end
	return part
end

-- A piece that follows the ball but never spins
local function upright(b: Builder, props, offset: CFrame): Part
	props.Parent = b.model
	local part = newPart(props)
	table.insert(b.upright, { part = part, offset = offset })
	return part
end

-- A band around the ball. `axis` is the CFrame that turns the cylinder's X axis.
local function band(
	b: Builder,
	name: string,
	width: number,
	color: Color3,
	mat: Enum.Material,
	axis: CFrame,
	extra: number?
)
	local d = D + (extra or 0.2)
	return roll(b, {
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(width, d, d),
		Color = color,
		Material = mat,
	}, axis)
end

local function shell(b: Builder): Part
	local v = b.def.visual
	return roll(b, {
		Name = "Shell",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(D, D, D),
		Color = b.color,
		Material = material(v.material),
		Reflectance = v.reflectance or 0,
	}, CFrame.new(), true)
end

local STYLES = {}

-- Default: a dark shell with one glowing stripe and a bright core you can see front and back
function STYLES.Core(b: Builder)
	shell(b)
	band(b, "Stripe", 1.1, b.accent, Enum.Material.Neon, CFrame.new())
	for _, z in { 1, -1 } do
		roll(b, {
			Name = "CoreRim",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.5, 4.2, 4.2),
			Color = Color3.fromRGB(235, 250, 255),
			Material = Enum.Material.SmoothPlastic,
		}, CFrame.new(0, 0, z * (R - 0.45)) * CFrame.Angles(0, math.rad(90), 0))
		roll(b, {
			Name = "Core",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(3, 3, 3),
			Color = b.accent,
			Material = Enum.Material.Neon,
		}, CFrame.new(0, 0, z * (R - 1.1)))
	end
end

-- Heavy: steel shell, two crossed armour plates, bolts and a glowing hub
function STYLES.Armor(b: Builder)
	shell(b)
	local plate = Color3.fromRGB(120, 126, 150)
	band(b, "PlateA", 2, plate, Enum.Material.DiamondPlate, CFrame.new(), 0.35)
	band(b, "PlateB", 2, plate, Enum.Material.DiamondPlate, CFrame.Angles(0, 0, math.rad(90)), 0.35)
	for _, z in { 1, -1 } do
		roll(b, {
			Name = "Hub",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.7, 3, 3),
			Color = b.accent,
			Material = Enum.Material.Neon,
		}, CFrame.new(0, 0, z * (R - 0.1)) * CFrame.Angles(0, math.rad(90), 0))
		for i = 0, 3 do
			local a = math.rad(45 + i * 90)
			local dir = Vector3.new(math.cos(a) * 0.62, math.sin(a) * 0.62, z * 0.48).Unit
			roll(b, {
				Name = "Bolt",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1.2, 1.2, 1.2),
				Color = Color3.fromRGB(200, 205, 225),
				Material = Enum.Material.Metal,
				Reflectance = 0.4,
			}, CFrame.new(dir * (R - 0.15)))
		end
	end
end

-- Gun Ball: dark shell, glowing reactor rings on the faces, gold trim
function STYLES.Reactor(b: Builder)
	shell(b)
	local gold = rgb(Config.Theme.Gold)
	band(b, "Trim", 0.6, gold, Enum.Material.Neon, CFrame.Angles(0, 0, math.rad(90)))
	for _, z in { 1, -1 } do
		local face = CFrame.Angles(0, math.rad(90), 0)
		roll(b, {
			Name = "ReactorRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.5, 5.2, 5.2),
			Color = b.accent,
			Material = Enum.Material.Neon,
		}, CFrame.new(0, 0, z * (R - 0.75)) * face)
		roll(b, {
			Name = "ReactorPlate",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.6, 3.8, 3.8),
			Color = Color3.fromRGB(24, 14, 32),
			Material = Enum.Material.Metal,
		}, CFrame.new(0, 0, z * (R - 0.55)) * face)
		roll(b, {
			Name = "ReactorCore",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.8, 1.8, 1.8),
			Color = gold,
			Material = Enum.Material.Neon,
		}, CFrame.new(0, 0, z * (R - 0.6)))
	end
end

local Ball = {}
Ball.__index = Ball

--[[
	def:   a ball definition from Config.Balls
	fancy: true for your own match (trail, light, satellites); false for the simple
	       far-away version shown on other arenas
]]
function BallModels.Build(def, parent: Instance, fancy: boolean?)
	local model = Instance.new("Model")
	model.Name = def.id
	local v = def.visual
	local b: Builder = {
		model = model,
		def = def,
		color = rgb(v.color),
		accent = rgb(v.accent or v.color),
		rolling = {},
		upright = {},
		flashParts = {},
	}
	local build = STYLES[v.style] or STYLES.Core
	build(b)

	local self = setmetatable({
		model = model,
		accent = b.accent,
		rolling = b.rolling,
		upright = b.upright,
		flashParts = b.flashParts,
		satellites = {},
		flashing = false,
		root = b.rolling[1].part,
	}, Ball)
	model.PrimaryPart = self.root
	self.details = Details.Create(model, def, R)

	if fancy then
		local rarity = Config.Rarity[def.rarity] or Config.Rarity.Common
		-- A never-spinning anchor holds the trail and light, so rolling can't wobble them
		local anchor = upright(b, {
			Name = "Anchor",
			Size = Vector3.new(0.2, 0.2, 0.2),
			Transparency = 1,
		}, CFrame.new())
		local light = Instance.new("PointLight")
		light.Color = b.accent
		light.Range = 12
		light.Brightness = 1.6
		light.Parent = anchor
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, R * 0.8, 0)
		a0.Parent = anchor
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -R * 0.8, 0)
		a1.Parent = anchor
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(b.accent, b.color)
		trail.Transparency = NumberSequence.new(0.25, 1)
		trail.Lifetime = rarity.trailLifetime
		trail.MinLength = 0.05
		trail.FaceCamera = true
		trail.LightEmission = 0.8
		trail.LightInfluence = 0
		trail.WidthScale = NumberSequence.new(1, 0.1)
		trail.Parent = anchor
		for i = 1, rarity.satellites do
			local sat = newPart({
				Name = "Satellite",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.9, 0.9, 0.9),
				Color = if i % 2 == 0 then b.accent else rgb(Config.Theme.Gold),
				Material = Enum.Material.Neon,
				Parent = model,
			})
			table.insert(self.satellites, { part = sat, phase = (i - 1) / rarity.satellites * math.pi * 2 })
		end
	end

	model.Parent = parent
	return self
end

-- cf: where the ball is, facing the camera, NOT rolled. roll: radians. t: seconds.
function Ball:Update(cf: CFrame, angle: number, t: number, state, origin)
	Details.Update(self.details, cf, state, origin)
	local rolled = cf * CFrame.Angles(0, 0, angle)
	for _, piece in self.rolling do
		piece.part.CFrame = rolled * piece.offset
	end
	for _, piece in self.upright do
		piece.part.CFrame = cf * piece.offset
	end
	for _, sat in self.satellites do
		local a = t * 2.6 + sat.phase
		-- A tilted orbit that passes in front of and behind the ball
		sat.part.CFrame = cf * CFrame.new(math.cos(a) * (R + 0.9), math.sin(a) * 1.6, math.sin(a) * (R + 0.9))
	end
end

function Ball:SetFlash(on: boolean)
	if on == self.flashing then
		return
	end
	self.flashing = on
	for _, f in self.flashParts do
		f.part.Color = if on then FLASH else f.color
	end
end

function Ball:SetVisible(visible: boolean)
	for _, d in self.model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Anchor" then
			d.Transparency = if visible then 0 else 1
		elseif d:IsA("Trail") or d:IsA("PointLight") or d:IsA("Highlight") then
			d.Enabled = visible
		end
	end
end

function Ball:Destroy()
	self.model:Destroy()
end

return BallModels
