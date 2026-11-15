--[[
	Effects: one-shot visual effects (hit bursts, shock rings, knockouts, muzzle flashes).
	Everything here is client-only, short-lived and cleaned up by itself.

	Performance rules this file follows:
	  - particles are emitted in one burst (Emit), never left running,
	  - glow comes from the Neon material and LightEmission, with at most one real light
	    per effect, switched off after a moment.
]]

local TweenService = game:GetService("TweenService")

local Effects = {}

local folder: Instance

function Effects.SetFolder(f: Instance)
	folder = f
end

local function holder(cf: CFrame, life: number): Part
	local p = Instance.new("Part")
	p.Name = "Effect"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = cf
	p.Parent = folder
	task.delay(life, function()
		p:Destroy()
	end)
	return p
end

local function burst(
	parent: Instance,
	color: ColorSequence,
	amount: number,
	speed: NumberRange,
	size: number,
	life: NumberRange
)
	local e = Instance.new("ParticleEmitter")
	e.Color = color
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Size = NumberSequence.new(size, 0)
	e.Lifetime = life
	e.Speed = speed
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 5
	e.Rate = 0
	e.Parent = parent
	e:Emit(amount)
	return e
end

-- A flat glowing ring that grows and fades. `cf` faces the camera (ring lies in its XY plane).
function Effects.Ring(cf: CFrame, color: Color3, fromSize: number, toSize: number, duration: number)
	local ring = holder(cf * CFrame.Angles(0, math.rad(90), 0), duration + 0.1)
	ring.Name = "ShockRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.35
	ring.Size = Vector3.new(0.15, fromSize, fromSize)
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(ring, info, { Size = Vector3.new(0.15, toSize, toSize), Transparency = 1 }):Play()
end

-- A hit between balls or from a shot. power: 0..1 (how hard it was).
function Effects.Impact(cf: CFrame, color: Color3, power: number)
	local h = holder(cf, 1)
	local white = Color3.fromRGB(255, 255, 255)
	burst(
		h,
		ColorSequence.new(white, color),
		math.floor(10 + 22 * power),
		NumberRange.new(12, 20 + 16 * power),
		0.5 + 0.5 * power,
		NumberRange.new(0.2, 0.45)
	)
	Effects.Ring(cf, color, 1.5, 7 + 7 * power, 0.28)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14
	light.Brightness = 3 + 3 * power
	light.Parent = h
	TweenService:Create(light, TweenInfo.new(0.3), { Brightness = 0 }):Play()
end

-- A soft wall or ball bump that deals no damage
function Effects.Bump(cf: CFrame, color: Color3)
	local h = holder(cf, 0.8)
	burst(h, ColorSequence.new(color), 6, NumberRange.new(6, 14), 0.4, NumberRange.new(0.15, 0.3))
end

-- A ball is destroyed: two rings, a big burst and a white flash
function Effects.Knockout(cf: CFrame, color: Color3)
	local h = holder(cf, 1.6)
	local white = Color3.fromRGB(255, 255, 255)
	burst(h, ColorSequence.new(white, color), 60, NumberRange.new(18, 46), 1.1, NumberRange.new(0.4, 0.9))
	Effects.Ring(cf, white, 2, 16, 0.3)
	Effects.Ring(cf, color, 2, 30, 0.6)
	local flash = holder(cf, 0.3)
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = white
	flash.Transparency = 0.1
	flash.Size = Vector3.new(6, 6, 6)
	TweenService:Create(flash, TweenInfo.new(0.25), { Size = Vector3.new(15, 15, 15), Transparency = 1 })
		:Play()
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 30
	light.Brightness = 8
	light.Parent = h
	TweenService:Create(light, TweenInfo.new(0.6), { Brightness = 0 }):Play()
end

-- The winner's ball celebrates: gold sparks rising and a slow ring
function Effects.Victory(cf: CFrame, color: Color3)
	local h = holder(cf, 1.6)
	local gold = Color3.fromRGB(255, 210, 62)
	local e =
		burst(h, ColorSequence.new(gold, color), 40, NumberRange.new(8, 20), 0.7, NumberRange.new(0.6, 1.2))
	e.Acceleration = Vector3.new(0, 14, 0)
	Effects.Ring(cf, gold, 8, 20, 0.7)
end

return Effects
