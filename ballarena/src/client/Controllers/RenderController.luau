--[[
	RenderController: draws the balls. All visuals are client-side, anchored, non-colliding
	parts; the server only sends numbers (snapshots).

	Your match: full detail, interpolated between 20/s snapshots and rendered slightly in
	the past (Config.Combat.InterpolationDelay) so motion is smooth. Every ball is a toy
	with a face (BallVisuals), leaves a trail in its own colour, and pops with stars and
	a ring when it is hit. A knocked-out ball bursts. Includes the gun attachment with
	muzzle flash and reload animation, projectiles and damage numbers. Each ball has an
	outline in its side colour, and yours has a "YOU" tag.

	Other arenas (seen from the lobby): plain balls only, from ~6/s lobby snapshots.

	Lobby: the toy balls on the showcase pedestals, and the bounce of a queue pad when
	someone steps on it, are drawn here too (local only, so they cost the server nothing).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(script.Parent.State)
local CameraController = require(script.Parent.CameraController)
local Net = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Net"))

local BallVisuals = require(ReplicatedStorage.BallArena.BallVisuals)
local Kit = require(script.Parent.Kit)
local RenderController = {}

local Config = State.Config
local Layout = Config.Layout

local folder: Folder -- everything we draw lives here (under the camera = local only)
local matchVisual = nil -- visuals for my match
local lobbyVisuals = {} -- [arenaId] = { balls = {part, part}, buffer = {...}, lastSeen }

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

local function sideColour(side: number): Color3
	local c = Config.Sides.Colors[side]
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function ballColor(def): Color3
	local c = def.visual.color
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function makeBallPart(def, parent: Instance, fancy: boolean?): Part
	local part = BallVisuals.Body(parent, def, Config.Combat.BallRadius)
	if fancy then
		-- Colour trail. Attachments sit on the spin axis so rolling doesn't wobble it.
		local color = ballColor(def)
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0, 0.9)
		a0.Parent = part
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, 0, -0.9)
		a1.Parent = part
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(color, color:Lerp(Color3.new(1, 1, 1), 0.6))
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.Lifetime = 0.35
		trail.MinLength = 0.05
		trail.FaceCamera = true
		trail.LightEmission = 0
		trail.LightInfluence = 0
		trail.WidthScale = NumberSequence.new(1, 0.1)
		trail.Parent = part
	end
	return part
end

-- The pop at a hit (arena-local x, y): a burst of chunky bits and a ring that grows and fades.
local function sparks(origin: CFrame, x: number, y: number, color: Color3, amount: number)
	local holder = newPart({
		Name = "Pop",
		Size = Vector3.new(0.2, 0.2, 0.2),
		Transparency = 1,
		CFrame = origin * CFrame.new(x, y, 1),
		Parent = folder,
	})
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	emitter.LightEmission = 0
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new(1.1, 0)
	emitter.Lifetime = NumberRange.new(0.25, 0.5)
	emitter.Speed = NumberRange.new(12, 26)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-240, 240)
	emitter.Drag = 4
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(amount)
	local size = 2 + amount * 0.3
	local ring = newPart({
		Name = "PopRing",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.SmoothPlastic,
		Size = Vector3.new(0.1, size * 0.4, size * 0.4),
		Color = Color3.new(1, 1, 1),
		Transparency = 0.25,
		CFrame = origin * CFrame.new(x, y, Config.Combat.BallRadius + 0.4) * CFrame.Angles(0, math.pi / 2, 0),
		Parent = folder,
	})
	TweenService:Create(
		ring,
		TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.1, size, size), Transparency = 1 }
	):Play()
	task.delay(1, function()
		holder:Destroy()
		ring:Destroy()
	end)
end

local function tag(parent: Instance, text: string, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(110, 26)
	gui.StudsOffsetWorldSpace = Vector3.new(0, Config.Combat.BallRadius + 1.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = parent
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.FredokaOne
	tl.TextScaled = true
	tl.TextColor3 = color
	tl.Text = text
	tl.Parent = gui
	local outline = Instance.new("UIStroke")
	outline.Color = Kit.C.Outline
	outline.Thickness = 2.5
	outline.Parent = tl
	return gui
end

---------------------------------------------------------------------------
-- My match
---------------------------------------------------------------------------

local function destroyMatchVisual()
	if matchVisual then
		matchVisual.model:Destroy()
		matchVisual = nil
	end
end

local function buildMatchVisual(m)
	destroyMatchVisual()
	local model = Instance.new("Folder")
	model.Name = `Match{m.matchId}_R{m.round}`
	model.Parent = folder
	local visual = {
		matchId = m.matchId,
		round = m.round,
		model = model,
		balls = {},
		guns = {},
		details = {},
		zones = {},
		markers = {},
		projectiles = {}, -- [id] = part
		lastPos = {},
		flashUntil = { 0, 0 },
		knockedOut = { false, false },
	}
	for side = 1, 2 do
		local def = Config.Balls[m.balls[side]]
		local part = makeBallPart(def, model, true)
		visual.balls[side] = part
		visual.details[side] = BallVisuals.Create(model, def, Config.Combat.BallRadius)
		visual.roll = visual.roll or { 0, 0 }
		-- Outline in the player's side colour (left = blue, right = red)
		local sideColor = sideColour(side)
		local hl = Instance.new("Highlight")
		hl.FillColor = sideColor
		hl.FillTransparency = 0.8
		hl.OutlineColor = sideColor
		hl.OutlineTransparency = 0
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Adornee = part
		hl.Parent = part
		if side == m.mySide then
			-- "YOU" marker on a separate, non-rotating anchor (shown before and at launch)
			local marker = newPart({
				Name = "YouMarker",
				Size = Vector3.new(0.2, 0.2, 0.2),
				Transparency = 1,
				Parent = model,
			})
			visual.youGui = tag(marker, "▼ YOU", sideColor)
			visual.youMarker = marker
		end
		if def.ability and def.ability.type == "Gun" then
			local barrel = newPart({
				Name = "GunBarrel",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(3, 1.3, 1.3),
				Color = Kit.C.Outline,
				Material = Enum.Material.SmoothPlastic,
				Parent = model,
			})
			local ring = newPart({
				Name = "ReloadRing",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.5, 2, 2),
				Color = Kit.C.Yellow,
				Material = Enum.Material.SmoothPlastic,
				Parent = model,
			})
			local flash = newPart({
				Name = "MuzzleFlash",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1.6, 1.6, 1.6),
				Color = Color3.fromRGB(255, 250, 200),
				Material = Enum.Material.SmoothPlastic,
				Transparency = 1,
				Parent = model,
			})
			visual.guns[side] = {
				barrel = barrel,
				ring = ring,
				flash = flash,
				flashUntil = 0,
				recoilUntil = 0,
				spin = 0,
			}
		end
	end
	matchVisual = visual
	return visual
end

local function startPos(side: number)
	local s = Config.Combat.StartPositions[side]
	return s.x, s.y
end

-- Interpolated ball positions/health at render time; falls back to start positions.
local function sampleSnapshots()
	local list = State.snapshots
	local n = #list
	if n == 0 then
		return nil
	end
	local renderTime = State.Now() - Config.Combat.InterpolationDelay
	local older, newer = list[1], list[n]
	if renderTime <= older.st then
		return older, older, 0
	end
	if renderTime >= newer.st then
		return newer, newer, 0
	end
	for i = n - 1, 1, -1 do
		if list[i].st <= renderTime then
			older, newer = list[i], list[i + 1]
			break
		end
	end
	local span = newer.st - older.st
	local alpha = if span > 0 then (renderTime - older.st) / span else 0
	return older, newer, alpha
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function flashBall(visual, side: number)
	visual.flashUntil[side] = os.clock() + 0.15
end

local function damagePopup(origin: CFrame, x: number, y: number, amount: number)
	local anchor = newPart({
		Name = "DamagePopup",
		Size = Vector3.new(0.2, 0.2, 0.2),
		Transparency = 1,
		CFrame = origin * CFrame.new(x, y + 2.5, 2.5),
		Parent = folder,
	})
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(84, 42)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = anchor
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.FredokaOne
	tl.TextScaled = true
	tl.TextColor3 = if amount >= 10 then Kit.C.Yellow else Color3.new(1, 1, 1)
	tl.Text = `-{amount}`
	tl.Parent = gui
	local outline = Instance.new("UIStroke")
	outline.Color = Kit.C.Danger
	outline.Thickness = 3
	outline.Parent = tl
	-- Pop in big, then float up and fade
	local scale = Instance.new("UIScale")
	scale.Scale = 2
	scale.Parent = tl
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(anchor, TweenInfo.new(0.8), { CFrame = anchor.CFrame * CFrame.new(0, 3, 0) }):Play()
	TweenService
		:Create(
			tl,
			TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ TextTransparency = 1 }
		)
		:Play()
	TweenService
		:Create(
			outline,
			TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Transparency = 1 }
		)
		:Play()
	task.delay(0.85, function()
		anchor:Destroy()
	end)
end

local function onSnapshotEvents(snap)
	local visual = matchVisual
	local origin = State.Origin()
	if not visual or not origin or not snap.e then
		return
	end
	-- Events are shown when they arrive (a frame or two early is fine for effects)
	for _, e in snap.e do
		local kind, side, damage, x, y = e[1], e[2], e[3], e[4], e[5]
		if kind == "hit" and (side == 1 or side == 2) then
			flashBall(visual, side)
			damagePopup(origin, x, y, damage)
			local m = State.match
			local hitDef = m and m.balls and Config.Balls[m.balls[side]]
			sparks(
				origin,
				x,
				y,
				if hitDef then ballColor(hitDef) else Kit.C.Yellow,
				if damage >= 10 then 24 else 12
			)
			Kit.sound("Hit", if damage >= 10 then 0.85 else 1.1)
			if m and side == m.mySide then
				CameraController.Shake(if damage >= 10 then 0.8 else 0.4)
			end
		elseif kind == "bump" then
			sparks(origin, x, y, Color3.new(1, 1, 1), 6)
			Kit.sound("Bump")
		elseif kind == "shot" and visual.guns[side] then
			local gun = visual.guns[side]
			gun.flashUntil = os.clock() + 0.08
			gun.recoilUntil = os.clock() + 0.25
			Kit.sound("Shot")
		end
	end
end

local function renderMatch()
	local m = State.match
	local origin = State.Origin()
	if not m or not origin or not m.balls then
		destroyMatchVisual()
		return
	end
	local phase = m.phase
	if phase ~= "Aiming" and phase ~= "Launch" and phase ~= "Combat" and phase ~= "RoundResult" then
		destroyMatchVisual()
		return
	end
	local visual = matchVisual
	if not visual or visual.matchId ~= m.matchId or visual.round ~= m.round then
		visual = buildMatchVisual(m)
	end

	local older, newer, alpha = sampleSnapshots()
	local positions = {}
	if older and (phase == "Combat" or phase == "RoundResult") then
		for side = 1, 2 do
			local a, b = older.b[side], newer.b[side]
			local abilityState = b[4]
			if
				Config.Balls[m.balls[side]].ability
				and Config.Balls[m.balls[side]].ability.type == "Bat"
				and type(a[4]) == "table"
				and type(b[4]) == "table"
			then
				abilityState = {}
				for k = 1, 4 do
					abilityState[k] = lerp(a[4][k], b[4][k], alpha)
				end
			end
			positions[side] = { lerp(a[1], b[1], alpha), lerp(a[2], b[2], alpha), abilityState }
		end
	else
		for side = 1, 2 do
			local x, y = startPos(side)
			positions[side] = { x, y, nil }
		end
	end

	local now = os.clock()
	for side = 1, 2 do
		local pos = positions[side]
		local part = visual.balls[side]
		-- Roll the ball as it moves (purely visual)
		local last = visual.lastPos[side]
		if last then
			local dx = pos[1] - last[1]
			local dy = pos[2] - last[2]
			local dist = math.sqrt(dx * dx + dy * dy)
			if dist > 0 and dist < 5 then
				visual.roll[side] -= dist / Config.Combat.BallRadius * (if dx >= 0 then 1 else -1)
			end
		end
		visual.lastPos[side] = { pos[1], pos[2] }
		local world = origin * CFrame.new(pos[1], pos[2], 0) * CFrame.Angles(0, 0, visual.roll[side])
		part.CFrame = world
		BallVisuals.Update(visual.details[side], origin * CFrame.new(pos[1], pos[2], 0), pos[3], origin)
		local def = Config.Balls[m.balls[side]]
		part.Color = if now < visual.flashUntil[side] then Color3.new(1, 1, 1) else ballColor(def)

		-- Knockout: the losing ball bursts into stars and disappears
		local result = m.roundResult
		local out = phase == "RoundResult"
			and result ~= nil
			and result.health ~= nil
			and (result.health[side] or 1) <= 0
		if out and not visual.knockedOut[side] then
			visual.knockedOut[side] = true
			sparks(origin, pos[1], pos[2], ballColor(def), 40)
			sparks(origin, pos[1], pos[2], Kit.C.Yellow, 20)
			Kit.sound("Knockout")
			part.Transparency = 1
			local trail = part:FindFirstChildOfClass("Trail")
			if trail then
				trail.Enabled = false
			end
			local hl = part:FindFirstChildOfClass("Highlight")
			if hl then
				hl.Enabled = false
			end
			BallVisuals.SetVisible(visual.details[side], false)
			local gun = visual.guns[side]
			if gun then
				gun.barrel.Transparency = 1
				gun.ring.Transparency = 1
				gun.hidden = true
			end
		end
	end

	-- Zones and pending markers use the same interpolated snapshot as the bodies.
	local zoneSeen = {}
	for side = 1, 2 do
		if Config.Balls[m.balls[side]].ability and Config.Balls[m.balls[side]].ability.type == "Zone" then
			local data = positions[side][3]
			if type(data) == "table" then
				for i, z in data.zones or {} do
					local key = side .. ":" .. i
					zoneSeen[key] = true
					local area = visual.zones[key]
					if not area then
						area = newPart({
							Name = "DamageZone",
							Color = sideColour(side),
							Transparency = 0.7,
							Material = Enum.Material.SmoothPlastic,
							Parent = visual.model,
						})
						local outline = Instance.new("SelectionBox")
						outline.Adornee = area
						outline.LineThickness = 0.035
						outline.Color3 = sideColour(side)
						outline.SurfaceTransparency = 1
						outline.Parent = area
						visual.zones[key] = area
					end
					area.Size = Vector3.new(z.x2 - z.x1, z.y2 - z.y1, 0.04)
					area.CFrame = origin
						* CFrame.new((z.x1 + z.x2) / 2, (z.y1 + z.y2) / 2, -(Config.Combat.BallRadius + 0.8))
				end
				local p = data.pending
				if p then
					local marker = visual.markers[side]
					if not marker then
						marker = newPart({
							Name = "WallMarker",
							Shape = Enum.PartType.Ball,
							Size = Vector3.one * 1.2,
							Color = sideColour(side),
							Material = Enum.Material.SmoothPlastic,
							Parent = visual.model,
						})
						visual.markers[side] = marker
					end
					marker.CFrame = origin * CFrame.new(p.x, p.y, 0)
				elseif visual.markers[side] then
					visual.markers[side]:Destroy()
					visual.markers[side] = nil
				end
			end
		end
	end
	for key, area in visual.zones do
		if not zoneSeen[key] then
			area:Destroy()
			visual.zones[key] = nil
		end
	end

	-- "YOU" marker: never rotates, shown while aiming, during the countdown and just after GO
	if visual.youMarker then
		local me = positions[m.mySide]
		visual.youMarker.CFrame = origin * CFrame.new(me[1], me[2], 0)
		local justLaunched = phase == "Combat" and (m.endsAt - State.Now()) > Config.Timing.Combat - 1.5
		visual.youGui.Enabled = phase == "Aiming" or phase == "Launch" or justLaunched
	end

	-- Gun attachments point at the opponent; reload ring spins and slides back as it reloads
	for side, gun in visual.guns do
		local me, them = positions[side], positions[3 - side]
		local dx, dy = them[1] - me[1], them[2] - me[2]
		local mag = math.sqrt(dx * dx + dy * dy)
		if mag < 1e-3 then
			dx, dy, mag = (side == 1 and 1 or -1), 0, 1
		end
		dx, dy = dx / mag, dy / mag
		local angle = math.atan2(dy, dx)
		local recoil = if now < gun.recoilUntil then (gun.recoilUntil - now) / 0.25 * 0.6 else 0
		local r = Config.Combat.BallRadius
		local rot = CFrame.Angles(0, 0, angle) -- cylinder axis = local X -> points along aim
		local barrelDist = r + 0.6 - recoil
		gun.barrel.CFrame = origin * CFrame.new(me[1] + dx * barrelDist, me[2] + dy * barrelDist, 0) * rot
		local cooldown = me[3] -- seconds until next shot (from the server)
		local interval = Config.Balls[m.balls[side]].ability.interval
		local reloading = cooldown and cooldown > 0 and phase == "Combat"
		if reloading then
			gun.spin += 0.25
		end
		local ringDist = r + 0.2 + (if reloading then 0.8 * (1 - cooldown / interval) else 0.8)
		gun.ring.CFrame = origin
			* CFrame.new(me[1] + dx * ringDist, me[2] + dy * ringDist, 0)
			* rot
			* CFrame.Angles(gun.spin, 0, 0)
		gun.ring.Transparency = if gun.hidden then 1 elseif reloading then 0 else 0.4
		local tip = barrelDist + 1.7
		gun.flash.CFrame = origin * CFrame.new(me[1] + dx * tip, me[2] + dy * tip, 0)
		local flashing = now < gun.flashUntil
		gun.flash.Transparency = if flashing and not gun.hidden then 0.1 else 1
	end

	-- Projectiles: interpolate by id; remove any no longer in the snapshot
	local seen = {}
	if older and phase == "Combat" then
		local olderById = {}
		for _, p in older.p do
			olderById[p[1]] = p
		end
		for _, p in newer.p do
			local id = p[1]
			seen[id] = true
			local o = olderById[id]
			local x = if o then lerp(o[2], p[2], alpha) else p[2]
			local y = if o then lerp(o[3], p[3], alpha) else p[3]
			local part = visual.projectiles[id]
			if not part then
				part = newPart({
					Name = if p[5] == "football" then "Football" else "Projectile",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * (p[6] or 0.4) * 2,
					Color = if p[5] == "football" then Color3.new(1, 1, 1) else Color3.fromRGB(255, 230, 90),
					Material = Enum.Material.SmoothPlastic,
					Parent = visual.model,
				})
				if p[5] == "football" then
					local gui = Instance.new("SurfaceGui")
					gui.Face = Enum.NormalId.Back
					gui.CanvasSize = Vector2.new(64, 64)
					gui.Parent = part
					local t = Instance.new("TextLabel")
					t.Size = UDim2.fromScale(1, 1)
					t.BackgroundTransparency = 1
					t.Text = "⬟"
					t.TextScaled = true
					t.TextColor3 = Color3.new()
					t.Parent = gui
				end
				if p[7] then
					local critical = p[8] == true
					part.Transparency = 0.8
					part.Color = if critical
						then Color3.fromRGB(255, 204, 64)
						else Color3.fromRGB(132, 236, 255)
					local gui = Instance.new("BillboardGui")
					gui.Name = "ProjectileText"
					gui.Size = UDim2.fromScale((p[6] or 0.6) * 4, (p[6] or 0.6) * 3)
					gui.AlwaysOnTop = false
					gui.LightInfluence = 0
					gui.Parent = part
					local label = Instance.new("TextLabel")
					label.Size = UDim2.fromScale(1, 1)
					label.BackgroundTransparency = 1
					label.Text = p[7]
					label.TextScaled = true
					label.Font = Enum.Font.FredokaOne
					label.TextColor3 = part.Color
					label.TextStrokeColor3 = Color3.fromRGB(15, 20, 35)
					label.TextStrokeTransparency = 0
					label.Parent = gui
				end
				visual.projectiles[id] = part
			end
			part.CFrame = origin * CFrame.new(x, y, 0)
		end
	end
	for id, part in visual.projectiles do
		if not seen[id] then
			part:Destroy()
			visual.projectiles[id] = nil
		end
	end
end

---------------------------------------------------------------------------
-- Other arenas (simplified, for lobby viewers)
---------------------------------------------------------------------------

local function onLobbySnapshot(data)
	if type(data) ~= "table" then
		return
	end
	local arenaId, matchId, st = data[1], data[2], data[3]
	if type(arenaId) ~= "number" or arenaId < 1 or arenaId > Layout.ArenaCount then
		return
	end
	local m = State.match
	if m and m.arenaId == arenaId then
		return -- my own arena is drawn in full detail
	end
	local entry = lobbyVisuals[arenaId]
	if entry and entry.matchId ~= matchId then
		entry.model:Destroy()
		entry = nil
	end
	if not entry then
		local model = Instance.new("Folder")
		model.Name = `Lobby{arenaId}`
		model.Parent = folder
		local balls = {}
		for side = 1, 2 do
			local def = Config.Balls[data[9 + side]] or Config.Balls.Default
			balls[side] = makeBallPart(def, model)
		end
		entry = { model = model, balls = balls, matchId = matchId, buffer = {} }
		lobbyVisuals[arenaId] = entry
	end
	table.insert(entry.buffer, { st = st, data = data })
	while #entry.buffer > 4 do
		table.remove(entry.buffer, 1)
	end
	entry.lastSeen = os.clock()
end

local function renderLobby()
	local renderTime = State.Now() - 2 / Config.Combat.LobbySnapshotRate
	local m = State.match
	for arenaId, entry in lobbyVisuals do
		if os.clock() - entry.lastSeen > 1 or (m and m.arenaId == arenaId) then
			entry.model:Destroy()
			lobbyVisuals[arenaId] = nil
			continue
		end
		local buf = entry.buffer
		local a, b = buf[1], buf[#buf]
		for i = #buf - 1, 1, -1 do
			if buf[i].st <= renderTime then
				a, b = buf[i], buf[i + 1]
				break
			end
		end
		local span = b.st - a.st
		local t = if span > 0 then math.clamp((renderTime - a.st) / span, 0, 1) else 1
		local origin = Layout.GetOrigin(arenaId)
		for side = 1, 2 do
			local xi, yi = 2 + side * 2, 3 + side * 2 -- data[4],data[5] / data[6],data[7]
			local x = lerp(a.data[xi], b.data[xi], t)
			local y = lerp(a.data[yi], b.data[yi], t)
			entry.balls[side].CFrame = origin * CFrame.new(x, y, 0)
		end
	end
end

---------------------------------------------------------------------------
-- Lobby: showcase balls and bouncy pads
---------------------------------------------------------------------------

local SHOWCASE_RADIUS = 1.9
local SHOWCASE_DISTANCE = 140 -- studs; further away the toy balls are not drawn at all
local showcase = {} -- { base, def, seed, model?, body?, details? }

local function watchLobby()
	local root = Workspace:WaitForChild("BallArena", 60)
	if not root then
		return
	end
	-- Pads squash and spring back when someone steps on them
	local function hookArena(model: Instance)
		if not model:GetAttribute("ArenaId") then
			return
		end
		for pad = 1, 2 do
			local rest: Vector3? = nil
			model:GetAttributeChangedSignal(`Pad{pad}UserId`):Connect(function()
				local part = model:FindFirstChild(`Pad{pad}`) :: BasePart?
				local userId = model:GetAttribute(`Pad{pad}UserId`)
				if not part or not userId then
					return
				end
				rest = rest or part.Size
				local size = rest :: Vector3
				part.Size = Vector3.new(size.X * 0.4, size.Y * 1.15, size.Z * 1.15)
				TweenService:Create(
					part,
					TweenInfo.new(0.5, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
					{ Size = size }
				):Play()
				if userId == Players.LocalPlayer.UserId then
					Kit.sound("Launch", 1.3)
				end
			end)
		end
	end
	for _, child in root:GetChildren() do
		hookArena(child)
	end
	root.ChildAdded:Connect(function(child)
		task.defer(hookArena, child)
	end)

	local lobby = root:WaitForChild("MainLobby", 60)
	local pedestals = lobby and lobby:WaitForChild("Showcase", 60)
	if not pedestals then
		return
	end
	local function addPedestal(base: Instance)
		local id = base:GetAttribute("BallId")
		local def = id and Config.Balls[id]
		if def and base:IsA("BasePart") then
			table.insert(showcase, { base = base, def = def, seed = #showcase * 0.9 })
		end
	end
	for _, child in pedestals:GetChildren() do
		addPedestal(child)
	end
	pedestals.ChildAdded:Connect(function(child)
		task.defer(addPedestal, child)
	end)
end

local function renderShowcase()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local inMatch = State.InMatch()
	local t = os.clock()
	for _, entry in showcase do
		local base = entry.base
		local near = not inMatch
			and base.Parent ~= nil
			and (base.Position - eye).Magnitude < SHOWCASE_DISTANCE
		if not near then
			if entry.model then
				entry.model:Destroy()
				entry.model = nil
			end
			continue
		end
		if not entry.model then
			local model = Instance.new("Folder")
			model.Name = "Showcase" .. entry.def.id
			model.Parent = folder
			entry.model = model
			entry.body = BallVisuals.Body(model, entry.def, SHOWCASE_RADIUS)
			entry.details = BallVisuals.Create(model, entry.def, SHOWCASE_RADIUS)
		end
		-- Bob gently and turn to face whoever is looking
		local pos = base.Position
			+ Vector3.new(0, 3.3 + SHOWCASE_RADIUS + math.sin(t * 1.6 + entry.seed) * 0.3, 0)
		local away = Vector3.new(pos.X - eye.X, 0, pos.Z - eye.Z)
		local cf = if away.Magnitude > 0.1 then CFrame.lookAt(pos, pos + away) else CFrame.new(pos)
		entry.body.CFrame = cf
		BallVisuals.Update(entry.details, cf, nil, nil, t + entry.seed)
	end
end

function RenderController.Start()
	folder = Instance.new("Folder")
	folder.Name = "BallArenaVisuals"
	folder.Parent = Workspace.CurrentCamera or Workspace
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		if Workspace.CurrentCamera then
			folder.Parent = Workspace.CurrentCamera
		end
	end)

	State.OnSnapshot(onSnapshotEvents)
	Net.LobbySnapshot.OnClientEvent:Connect(onLobbySnapshot)
	RunService.RenderStepped:Connect(function()
		renderMatch()
		renderLobby()
		renderShowcase()
	end)
	task.spawn(watchLobby)
end

return RenderController
