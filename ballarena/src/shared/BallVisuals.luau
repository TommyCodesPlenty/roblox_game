--[[
	BallVisuals: the toy-like look of every ball. Looks only: every ball still collides
	as the same circle, and the server never reads anything here.

	A ball is drawn as a plain round body (BallVisuals.Body) plus "details" laid on its
	front (BallVisuals.Create): a face, an accessory that makes its outline its own, and
	effects that show its rarity at a glance:

	  Common     plain
	  Rare       a glossy shine
	  Epic       twinkling sparkles
	  Legendary  a soft glowing aura and sparkles
	  Mythic     a colour-changing aura, sparkles and orbiting stars

	The details never roll with the ball, so faces always stay upright.

	API (used by RenderController and the menus):
	  BallVisuals.Body(parent, def, r)                  -> the body sphere
	  BallVisuals.Create(parent, def, r)                -> details object
	  BallVisuals.Update(details, cf, state, origin, t) -- every frame
	  BallVisuals.Preview(viewportFrame, def)           -- a still picture for menus

	To give a new ball a look, add an entry to LOOKS below. A ball with no entry gets
	the plain friendly face.
]]

local V = {}

local BLACK = Color3.fromRGB(26, 24, 40)
local WHITE = Color3.fromRGB(255, 255, 255)
local BLUSH = Color3.fromRGB(255, 150, 170)
local GOLD = Color3.fromRGB(255, 214, 64)

local function part(parent, name, size, color, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function round(p)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
end

function V.Color(def): Color3
	local c = def.visual.color
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- The round body every ball shares. Rare and better balls are a little glossy.
function V.Body(parent, def, r: number)
	local body = part(parent, def.id, Vector3.one * r * 2, V.Color(def), Enum.PartType.Ball)
	local ok, material = pcall(function()
		return (Enum.Material :: any)[def.visual.material]
	end)
	body.Material = ok and material or Enum.Material.SmoothPlastic
	body.Reflectance = if def.rarity == "Common" then 0 else math.max(def.visual.reflectance or 0, 0.12)
	return body
end

---------------------------------------------------------------------------
-- Drawing helpers. All sizes are in ball radii, so a look works at any size.
---------------------------------------------------------------------------

type Pen = {
	r: number,
	add: (
		name: string,
		x: number,
		y: number,
		w: number,
		h: number,
		color: Color3,
		phase: number?,
		angle: number?,
		depth: number?
	) -> Part,
	dot: (x: number, y: number, w: number, h: number, color: Color3?, phase: number?) -> Part,
	line: (
		x1: number,
		y1: number,
		x2: number,
		y2: number,
		width: number,
		color: Color3?,
		phase: number?
	) -> Part,
}

-- Two shiny eyes. style: "open", "happy" (closed arcs), "angry", "sleepy", "star"
local function eyes(pen: Pen, style: string?, y: number?, spread: number?, phase: number?)
	local ey = y or 0.18
	local ex = spread or 0.3
	for _, side in { -1, 1 } do
		local x = side * ex
		if style == "happy" then
			pen.line(x - 0.13, ey - 0.04, x, ey + 0.07, 0.07, BLACK, phase)
			pen.line(x, ey + 0.07, x + 0.13, ey - 0.04, 0.07, BLACK, phase)
		elseif style == "sleepy" then
			pen.line(x - 0.14, ey, x + 0.14, ey, 0.07, BLACK, phase)
		elseif style == "star" then
			for i = 0, 2 do
				pen.add("StarEye", x, ey, 0.34, 0.09, GOLD, phase, i * math.pi / 3)
			end
			pen.dot(x, ey, 0.12, 0.12, WHITE, phase)
		else
			pen.dot(x, ey, 0.2, 0.3, BLACK, phase)
			pen.dot(x - 0.03, ey + 0.07, 0.08, 0.1, WHITE, phase)
			if style == "angry" then
				pen.line(x - side * 0.17, ey + 0.31, x + side * 0.13, ey + 0.19, 0.08, BLACK, phase)
			end
		end
	end
end

-- A mouth. style: "smile", "grin", "o", "flat", "smirk", "tongue"
local function mouth(pen: Pen, style: string?, y: number?, phase: number?)
	local my = y or -0.25
	if style == "flat" then
		pen.line(-0.2, my, 0.2, my, 0.07, BLACK, phase)
	elseif style == "o" then
		pen.dot(0, my, 0.2, 0.24, BLACK, phase)
	elseif style == "smirk" then
		pen.line(-0.18, my - 0.03, 0.08, my - 0.03, 0.07, BLACK, phase)
		pen.line(0.08, my - 0.03, 0.24, my + 0.07, 0.07, BLACK, phase)
	elseif style == "grin" then
		pen.add("Grin", 0, my, 0.56, 0.26, BLACK, phase)
		pen.add("Teeth", 0, my + 0.04, 0.46, 0.11, WHITE, phase)
	else
		-- A curved smile from short straight pieces
		local last
		for i = 0, 6 do
			local t = -1 + i / 3
			local px, py = t * 0.24, my - 0.06 + 0.1 * t * t
			if last then
				pen.line(last[1], last[2], px, py, 0.07, BLACK, phase)
			end
			last = { px, py }
		end
		if style == "tongue" then
			pen.dot(0.06, my - 0.13, 0.17, 0.17, Color3.fromRGB(255, 110, 140), phase)
		end
	end
end

local function blush(pen: Pen)
	for _, side in { -1, 1 } do
		pen.dot(side * 0.52, -0.06, 0.2, 0.12, BLUSH)
	end
end

---------------------------------------------------------------------------
-- One function per ball. `pen` draws on the ball's front; `out` is the details object.
---------------------------------------------------------------------------

local LOOKS: { [string]: (pen: Pen, def: any, out: any, color: Color3, light: Color3) -> () } = {}

-- Default: the friendly one. Plain smile and rosy cheeks.
function LOOKS.Default(pen)
	eyes(pen, "open")
	mouth(pen, "smile")
	blush(pen)
end

-- Heavy: a helmet band with bolts, and a determined look.
function LOOKS.Heavy(pen, _, _, _, light)
	pen.add("Helmet", 0, 0.62, 1.5, 0.34, Color3.fromRGB(96, 104, 124))
	pen.add("HelmetRim", 0, 0.45, 1.66, 0.1, light)
	for _, x in { -0.5, 0, 0.5 } do
		pen.dot(x, 0.64, 0.12, 0.12, light)
	end
	eyes(pen, "angry", 0.1)
	mouth(pen, "flat", -0.3)
end

-- Gun Ball: sunglasses and a smirk.
function LOOKS.Gun(pen)
	pen.add("Shades", -0.3, 0.2, 0.44, 0.26, BLACK)
	pen.add("Shades", 0.3, 0.2, 0.44, 0.26, BLACK)
	pen.line(-0.1, 0.24, 0.1, 0.24, 0.06, BLACK)
	pen.add("Glint", -0.36, 0.25, 0.14, 0.05, WHITE, nil, 0.6)
	pen.add("Glint", 0.24, 0.25, 0.14, 0.05, WHITE, nil, 0.6)
	mouth(pen, "smirk", -0.28)
end

-- Spark: an excited grin and a lightning bolt on the forehead.
function LOOKS.Spark(pen)
	local bolt = Color3.fromRGB(255, 255, 255)
	pen.line(0.08, 0.92, -0.1, 0.62, 0.12, bolt)
	pen.line(-0.1, 0.62, 0.1, 0.62, 0.1, bolt)
	pen.line(0.1, 0.62, -0.06, 0.4, 0.12, bolt)
	eyes(pen, "open", 0.12)
	mouth(pen, "grin", -0.3)
end

-- Bastion: a shield badge and calm closed eyes.
function LOOKS.Bastion(pen, _, _, _, light)
	eyes(pen, "happy", 0.3)
	pen.add("Shield", 0, -0.22, 0.56, 0.44, WHITE)
	pen.add("ShieldTip", 0, -0.46, 0.4, 0.4, WHITE, nil, math.pi / 4)
	pen.add("ShieldCross", 0, -0.24, 0.12, 0.42, light)
	pen.add("ShieldCross", 0, -0.2, 0.4, 0.12, light)
end

-- Pulse: an antenna with a bobble and a surprised "o" mouth.
function LOOKS.Pulse(pen, _, _, _, light)
	pen.line(0, 0.9, 0, 1.25, 0.07, BLACK)
	pen.dot(0, 1.32, 0.24, 0.24, light)
	eyes(pen, "open")
	mouth(pen, "o", -0.3)
end

-- Ricochet: a headband with a knot, and its tongue out.
function LOOKS.Ricochet(pen)
	local band = Color3.fromRGB(255, 86, 96)
	pen.add("Headband", 0, 0.52, 1.72, 0.16, band)
	pen.add("Knot", 0.92, 0.6, 0.3, 0.12, band, nil, 0.6)
	pen.add("Knot", 0.94, 0.44, 0.3, 0.12, band, nil, -0.5)
	eyes(pen, "open", 0.14)
	mouth(pen, "tongue", -0.26)
end

-- Ember: a flame tuft on top and fiery brows.
function LOOKS.Ember(pen)
	local flames = {
		{ -0.26, 0.98, 0.3, 0.46, Color3.fromRGB(255, 190, 60) },
		{ 0.26, 0.98, 0.3, 0.46, Color3.fromRGB(255, 190, 60) },
		{ 0, 1.08, 0.38, 0.66, Color3.fromRGB(255, 232, 110) },
	}
	for _, f in flames do
		pen.dot(f[1], f[2], f[3], f[4], f[5])
	end
	eyes(pen, "angry", 0.12)
	mouth(pen, "grin", -0.3)
end

-- Bankshot: a monocle, a moustache and a tiny top hat.
function LOOKS.Bankshot(pen, _, _, _, light)
	pen.add("HatBrim", 0, 0.9, 0.8, 0.1, BLACK)
	pen.add("Hat", 0, 1.12, 0.5, 0.4, BLACK)
	pen.add("HatBand", 0, 0.98, 0.5, 0.08, light)
	eyes(pen, "open", 0.2)
	pen.dot(0.3, 0.2, 0.42, 0.42, GOLD)
	pen.dot(0.3, 0.2, 0.32, 0.32, WHITE)
	pen.dot(0.3, 0.2, 0.2, 0.3, BLACK)
	pen.line(-0.3, -0.2, -0.02, -0.14, 0.11, BLACK)
	pen.line(0.02, -0.14, 0.3, -0.2, 0.11, BLACK)
end

-- Rift: serene closed eyes and a ring of portal dots.
function LOOKS.Rift(pen)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		pen.dot(math.cos(a) * 0.74, math.sin(a) * 0.74, 0.12, 0.12, WHITE)
	end
	eyes(pen, "happy", 0.14)
	mouth(pen, "smile", -0.22)
end

-- Supernova: star eyes, a huge grin and a crown of rays.
function LOOKS.Supernova(pen)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		pen.add("NovaRay", math.cos(a) * 1.08, math.sin(a) * 1.08, 0.34, 0.12, GOLD, nil, a)
	end
	eyes(pen, "star", 0.16, 0.34)
	mouth(pen, "grin", -0.3)
end

-- Zone Ball: a grid visor over curious eyes.
function LOOKS.Zone(pen)
	for i = -1, 1 do
		pen.add("ZoneGrid", i * 0.4, 0.5, 0.04, 0.5, WHITE)
	end
	pen.add("ZoneGrid", 0, 0.62, 1.2, 0.04, WHITE)
	pen.add("ZoneGrid", 0, 0.38, 1.3, 0.04, WHITE)
	eyes(pen, "open", 0.02)
	mouth(pen, "o", -0.4)
end

-- 67 Ball: a little scoreboard showing 6 and 7.
function LOOKS.SixSeven(pen)
	pen.add("NumberPlate", 0, -0.05, 1.5, 1.1, BLACK)
	local lit = Color3.fromRGB(110, 240, 255)
	local segments = {
		top = { -0.19, 0.40, 0.19, 0.40 },
		middle = { -0.19, 0, 0.19, 0 },
		bottom = { -0.19, -0.40, 0.19, -0.40 },
		upperLeft = { -0.19, 0.40, -0.19, 0 },
		lowerLeft = { -0.19, 0, -0.19, -0.40 },
		upperRight = { 0.19, 0.40, 0.19, 0 },
		lowerRight = { 0.19, 0, 0.19, -0.40 },
	}
	local digits = {
		{ x = -0.34, keys = { "top", "upperLeft", "middle", "lowerLeft", "lowerRight", "bottom" } },
		{ x = 0.34, keys = { "top", "upperRight", "lowerRight" } },
	}
	for _, digit in digits do
		for _, key in digit.keys do
			local s = segments[key]
			pen.line(digit.x + s[1], s[2] - 0.05, digit.x + s[3], s[4] - 0.05, 0.1, lit)
		end
	end
	for _, x in { -1, 1 } do
		pen.dot(x * 0.3, 0.78, 0.16, 0.2, BLACK)
	end
end

-- Much Wow: the dog.
function LOOKS.Doge(pen)
	for _, x in { -1, 1 } do
		pen.add("Ear", x * 0.53, 0.72, 0.43, 0.53, Color3.fromRGB(150, 98, 46), nil, x * -0.3)
		pen.dot(x * 0.3, 0.17, 0.18, 0.23, BLACK)
		pen.dot(x * 0.27, 0.21, 0.055, 0.06, WHITE)
	end
	pen.dot(0, -0.25, 1.05, 0.65, Color3.fromRGB(255, 232, 178))
	pen.dot(0, -0.1, 0.27, 0.17, BLACK)
	pen.line(0, -0.18, 0, -0.37, 0.045, BLACK)
	pen.line(-0.27, -0.38, 0, -0.44, 0.045, BLACK)
	pen.line(0, -0.44, 0.27, -0.34, 0.045, BLACK)
end

-- Troll Ball: the smug grin.
function LOOKS.Troll(pen)
	for _, x in { -1, 1 } do
		pen.line(x * 0.25 - 0.15, 0.25, x * 0.25 + 0.16, 0.30, 0.08, BLACK)
		pen.line(x * 0.25 - 0.18, 0.45, x * 0.25 + 0.15, 0.38, 0.09, BLACK)
	end
	pen.add("Grin", 0, -0.24, 1.3, 0.55, BLACK, nil, 0.10)
	pen.add("Teeth", 0, -0.23, 1.16, 0.35, WHITE, nil, 0.10)
	for i = -3, 3 do
		pen.line(i * 0.15, -0.43, i * 0.15, -0.03, 0.035, BLACK)
	end
end

-- Verity Ball: three faces. Only the face for the current phase is shown.
function LOOKS.Verity(pen)
	-- Phase 1: sweet
	eyes(pen, "open", 0.22, 0.32, 1)
	mouth(pen, "smile", -0.3, 1)
	-- Phase 2: unimpressed
	eyes(pen, "sleepy", 0.22, 0.32, 2)
	pen.line(-0.4, -0.3, 0.4, -0.36, 0.08, BLACK, 2)
	-- Phase 3: furious, with teeth
	eyes(pen, "angry", 0.2, 0.32, 3)
	pen.dot(0, -0.42, 1.3, 0.75, BLACK, 3)
	for i = -4, 4 do
		local x = i * 0.13
		pen.dot(x, -0.24 + math.abs(i) * 0.025, 0.1, 0.2, WHITE, 3)
		pen.dot(x, -0.6 + math.abs(i) * 0.027, 0.1, 0.18, WHITE, 3)
	end
end

-- Tung Tung Tung Sahur: big round eyes, wood grain and a bat.
function LOOKS.Tung(pen, def, out)
	for _, x in { -0.36, 0.36 } do
		pen.dot(x, 0.29, 0.63, 0.78, BLACK)
		pen.dot(x, 0.29, 0.49, 0.63, WHITE)
		pen.dot(x, 0.27, 0.31, 0.43, BLACK)
		pen.line(x - 0.27, 0.85, x + 0.23, 0.75, 0.13, BLACK)
	end
	pen.line(-0.48, -0.34, 0, -0.55, 0.16, BLACK)
	pen.line(0, -0.55, 0.48, -0.31, 0.16, BLACK)
	local ability = def.ability
	local bat = part(
		out.model,
		"WoodenBat",
		Vector3.new(ability.length, ability.radius * 2, ability.radius * 2),
		Color3.fromRGB(214, 150, 86)
	)
	out.bat = bat
end

-- CR6 Ball: a football shirt with a 6, and boots that kick.
function LOOKS.CR6(pen)
	eyes(pen, "open", 0.42, 0.28)
	pen.add("Jersey", 0, -0.3, 1.6, 0.8, Color3.fromRGB(56, 152, 255))
	local plate = pen.add("Number6", 0, -0.3, 0.6, 0.6, WHITE)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.CanvasSize = Vector2.new(100, 100)
	gui.Parent = plate
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "6"
	t.TextColor3 = BLACK
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Parent = gui
	for _, x in { -0.58, 0.58 } do
		pen.add("FootballBoot", x, -0.95, 0.65, 0.4, BLACK, nil, 0, pen.r * 0.6)
	end
end

---------------------------------------------------------------------------
-- Rarity effects
---------------------------------------------------------------------------

local SPARKLE_SPOTS = { { -0.95, 0.75 }, { 1.0, 0.35 }, { -0.8, -0.8 }, { 0.75, -0.9 }, { 0.2, 1.15 } }

local function addRarity(pen: Pen, def, out, color: Color3)
	local rarity = def.rarity
	if rarity ~= "Common" then
		-- Glossy shine, top left
		local shine = pen.dot(-0.5, 0.56, 0.36, 0.2, WHITE)
		shine.Transparency = 0.25
		out.items[#out.items].keep = 0.25
		pen.dot(-0.7, 0.34, 0.1, 0.1, WHITE)
	end
	if rarity == "Epic" or rarity == "Legendary" or rarity == "Mythic" then
		local count = if rarity == "Epic" then 3 else 5
		for i = 1, count do
			local spot = SPARKLE_SPOTS[i]
			local a = pen.add("Sparkle", spot[1], spot[2], 0.34, 0.07, WHITE)
			local b = pen.add("Sparkle", spot[1], spot[2], 0.07, 0.34, WHITE)
			table.insert(out.sparkles, { a = a, b = b, offset = i * 1.7 })
		end
	end
	if rarity == "Legendary" or rarity == "Mythic" then
		local aura = part(
			out.model,
			"Aura",
			Vector3.one * pen.r * 2.7,
			if rarity == "Mythic" then color else GOLD,
			Enum.PartType.Ball
		)
		aura.Material = Enum.Material.ForceField
		aura.Transparency = 0.35
		out.aura = aura
		out.auraHue = rarity == "Mythic"
	end
	if rarity == "Mythic" then
		for i = 1, 3 do
			local star = part(out.model, "OrbitStar", Vector3.one * pen.r * 0.26, GOLD, Enum.PartType.Ball)
			table.insert(out.stars, { p = star, offset = i / 3 * math.pi * 2 })
		end
	end
end

---------------------------------------------------------------------------
-- API
---------------------------------------------------------------------------

function V.Create(parent, def, r: number)
	local model = Instance.new("Model")
	model.Name = def.id .. "Details"
	model.Parent = parent
	local out = { model = model, parent = parent, items = {}, phase = 1, sparkles = {}, stars = {}, r = r }
	local z = r + 0.06

	local function add(name, x, y, w, h, color, phase, angle, depth)
		local p = part(model, name, Vector3.new(w * r, h * r, depth or 0.13), color)
		out.items[#out.items + 1] = {
			p = p,
			cf = CFrame.new(x * r, y * r, z + #out.items * 0.012) * CFrame.Angles(0, 0, angle or 0),
			phase = phase,
		}
		return p
	end
	local pen: Pen = {
		r = r,
		add = add,
		dot = function(x, y, w, h, color, phase)
			local p = add("Dot", x, y, w, h, color or BLACK, phase, 0, 0.2)
			round(p)
			return p
		end,
		line = function(x1, y1, x2, y2, width, color, phase)
			local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
			return add(
				"Line",
				(x1 + x2) / 2,
				(y1 + y2) / 2,
				length + width * 0.6,
				width,
				color or BLACK,
				phase,
				math.atan2(y2 - y1, x2 - x1)
			)
		end,
	}

	local color = V.Color(def)
	local light = color:Lerp(WHITE, 0.6)
	local look = LOOKS[def.id]
	if not look and def.ability and def.ability.type == "Zone" then
		look = LOOKS.Zone
	end
	if look then
		look(pen, def, out, color, light)
	else
		LOOKS.Default(pen, def, out, color, light)
	end
	addRarity(pen, def, out, color)
	return out
end

--[[
	v:      the object from Create
	cf:     where the ball is, facing the camera, not rolled
	state:  extra ball state from the server snapshot (Verity's phase number, or a table
	        with the Tung bat's ends / the CR6 kick)
	origin: the arena origin (the bat is drawn in arena space)
	time:   seconds, for the twinkle and orbit animations (defaults to os.clock())
]]
function V.Update(v, cf: CFrame, state, origin: CFrame?, time: number?)
	local t = time or os.clock()
	local phase = if type(state) == "number" and v.model.Name == "VerityDetails" then state else 1
	for _, item in v.items do
		item.p.CFrame = cf * item.cf
		item.p.Transparency = if item.phase and item.phase ~= phase then 1 else (item.keep or 0)
		if item.p.Name == "FootballBoot" and type(state) == "table" and state.kick then
			item.p.CFrame *= CFrame.new(state.kick * 0.7, state.kick * 0.4, 0)
		end
	end
	for _, s in v.sparkles do
		-- Twinkle: each sparkle fades in and out on its own beat
		local alpha = 0.5 + 0.5 * math.sin(t * 4 + s.offset)
		s.a.Transparency = 1 - alpha
		s.b.Transparency = 1 - alpha
	end
	if v.aura then
		v.aura.CFrame = cf
		if v.auraHue then
			v.aura.Color = Color3.fromHSV((t * 0.15) % 1, 0.6, 1)
		end
	end
	for _, star in v.stars do
		local a = t * 2.4 + star.offset
		star.p.CFrame = cf
			* CFrame.new(math.cos(a) * v.r * 1.35, math.sin(a) * v.r * 0.45, math.sin(a) * v.r * 1.35)
	end
	if phase ~= v.phase and v.items[1] then
		v.phase = phase
		local flash = Instance.new("PointLight")
		flash.Color = Color3.fromRGB(255, 230, 40)
		flash.Range = 15
		flash.Brightness = 5
		flash.Parent = v.items[1].p
		game:GetService("Debris"):AddItem(flash, 0.3)
	end
	if v.bat then
		local g = type(state) == "table" and state or { 3, 0, 3 + v.bat.Size.X, 0 }
		v.bat.Size = Vector3.new(math.sqrt((g[3] - g[1]) ^ 2 + (g[4] - g[2]) ^ 2), v.bat.Size.Y, v.bat.Size.Z)
		local base = origin or cf
		v.bat.CFrame = base
			* CFrame.new((g[1] + g[3]) / 2, (g[2] + g[4]) / 2, 0.3)
			* CFrame.Angles(0, 0, math.atan2(g[4] - g[2], g[3] - g[1]))
	end
end

-- Hide or show every detail (used when a ball is knocked out)
function V.SetVisible(v, visible: boolean)
	v.model.Parent = if visible then v.parent else nil
end

-- Draws the ball into a ViewportFrame. Returns the details (and details.camera) so a
-- menu can animate them.
function V.Preview(view, def)
	for _, c in view:GetChildren() do
		if c:IsA("Camera") or c:IsA("WorldModel") or c:IsA("BasePart") then
			c:Destroy()
		end
	end
	local world = Instance.new("WorldModel")
	world.Parent = view
	local r = 2
	V.Body(world, def, r)
	local details = V.Create(world, def, r)
	V.Update(details, CFrame.new(), nil, nil, 1.2)
	if details.bat then
		details.bat.Size = Vector3.new(3, 0.4, 0.4)
		details.bat.CFrame = CFrame.new(2, -1, 0) * CFrame.Angles(0, 0, -0.7)
	end
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame =
		CFrame.lookAt(Vector3.new(0, 0.2, if def.id == "Tung" then 11.5 else 9), Vector3.new(0, 0.15, 0))
	cam.Parent = view
	view.CurrentCamera = cam
	details.camera = cam
	return details
end

return V
