--[[
	RenderController: draws the balls. All visuals are client-side, anchored, non-colliding
	parts; the server only sends numbers (snapshots).

	Your match: full detail, interpolated between 20/s snapshots and rendered slightly in
	the past (Config.Combat.InterpolationDelay) so motion is smooth. Includes the gun
	attachment with muzzle flash and reload animation, projectiles, hit flashes and
	damage numbers. Balls are outlined in their side colour, and yours gets a "YOU" tag.

	What a ball looks like lives in Visuals/BallModels.luau. Hit, knockout and win
	effects live in Visuals/Effects.luau.

	Other arenas (seen from the lobby): simplified balls only, from ~6/s lobby snapshots.
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(script.Parent.State)
local CameraController = require(script.Parent.CameraController)
local SoundController = require(script.Parent.SoundController)
local BallModels = require(script.Parent.Parent.Visuals.BallModels)
local Effects = require(script.Parent.Parent.Visuals.Effects)
local Net = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Net"))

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

local function accentColour(def): Color3
	local c = def.visual.accent or def.visual.color
	return Color3.fromRGB(c[1], c[2], c[3])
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
	tl.Font = Enum.Font.GothamBlack
	tl.TextScaled = true
	tl.TextColor3 = color
	tl.TextStrokeTransparency = 0.2
	tl.Text = text
	tl.Parent = gui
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
		projectiles = {}, -- [id] = part
		lastPos = {},
		flashUntil = { 0, 0 },
		accents = {},
		resultShown = false,
	}
	for side = 1, 2 do
		local def = Config.Balls[m.balls[side]]
		local ball = BallModels.Build(def, model, true)
		visual.balls[side] = ball
		visual.accents[side] = accentColour(def)
		visual.roll = visual.roll or { 0, 0 }
		-- Outline in the player's side colour (left = blue, right = red)
		local sideColor = sideColour(side)
		local hl = Instance.new("Highlight")
		hl.FillColor = sideColor
		hl.FillTransparency = 0.8
		hl.OutlineColor = sideColor
		hl.OutlineTransparency = 0
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Adornee = ball.model
		hl.Parent = ball.model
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
				Size = Vector3.new(3.4, 1.5, 1.5),
				Color = Color3.fromRGB(28, 20, 38),
				Material = Enum.Material.Metal,
				Reflectance = 0.2,
				Parent = model,
			})
			-- Glowing sleeve at the muzzle and a wider collar where the barrel meets the ball
			local muzzle = newPart({
				Name = "GunMuzzle",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.7, 1.9, 1.9),
				Color = accentColour(def),
				Material = Enum.Material.Neon,
				Parent = model,
			})
			local collar = newPart({
				Name = "GunCollar",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.8, 2.6, 2.6),
				Color = Color3.fromRGB(60, 44, 76),
				Material = Enum.Material.Metal,
				Parent = model,
			})
			local ring = newPart({
				Name = "ReloadRing",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.5, 2.3, 2.3),
				Color = Color3.fromRGB(255, 210, 62),
				Material = Enum.Material.Neon,
				Parent = model,
			})
			local flash = newPart({
				Name = "MuzzleFlash",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1.6, 1.6, 1.6),
				Color = Color3.fromRGB(255, 240, 150),
				Material = Enum.Material.Neon,
				Transparency = 1,
				Parent = model,
			})
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 220, 120)
			light.Range = 10
			light.Brightness = 0
			light.Parent = flash
			visual.guns[side] = {
				barrel = barrel,
				muzzle = muzzle,
				collar = collar,
				ring = ring,
				flash = flash,
				light = light,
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

-- World position of an arena-local point, just in front of the playfield
local function at(origin: CFrame, x: number, y: number): CFrame
	return origin * CFrame.new(x, y, 1)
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
	gui.Size = UDim2.fromOffset(60, 30)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = anchor
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBlack
	tl.TextScaled = true
	tl.TextColor3 = Color3.fromRGB(255, 80, 80)
	tl.TextStrokeTransparency = 0.2
	tl.Text = `-{amount}`
	tl.Parent = gui
	TweenService:Create(anchor, TweenInfo.new(0.8), { CFrame = anchor.CFrame * CFrame.new(0, 3, 0) }):Play()
	TweenService:Create(tl, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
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
			-- The burst takes the attacker's glow colour
			local power = math.clamp(damage / 15, 0.2, 1)
			Effects.Impact(at(origin, x, y), visual.accents[3 - side], power)
			SoundController.Play("Hit", 0.9 + 0.3 * power)
			local m = State.match
			CameraController.Shake(if m and side == m.mySide then 0.3 + 0.5 * power else 0.15 + 0.2 * power)
		elseif kind == "bump" then
			Effects.Bump(at(origin, x, y), Color3.fromRGB(200, 220, 255))
			SoundController.Play("Bump")
		elseif kind == "shot" and visual.guns[side] then
			local gun = visual.guns[side]
			gun.flashUntil = os.clock() + 0.08
			gun.recoilUntil = os.clock() + 0.25
			SoundController.Play("Shot")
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
			positions[side] = { lerp(a[1], b[1], alpha), lerp(a[2], b[2], alpha), b[4] }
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
		local ball = visual.balls[side]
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
		ball:Update(origin * CFrame.new(pos[1], pos[2], 0), visual.roll[side], now, pos[3], origin)
		ball:SetFlash(now < visual.flashUntil[side])
	end

	-- End of a round: the loser's ball bursts and the winner's ball celebrates (once)
	if phase == "RoundResult" and not visual.resultShown and m.roundResult then
		visual.resultShown = true
		local result = m.roundResult
		for side = 1, 2 do
			local pos = positions[side]
			local where = at(origin, pos[1], pos[2])
			if result.health and result.health[side] <= 0 then
				Effects.Knockout(where, visual.accents[side])
				visual.balls[side]:SetVisible(false)
				if visual.guns[side] then
					for _, piece in { "barrel", "muzzle", "collar", "ring" } do
						visual.guns[side][piece].Transparency = 1
					end
					visual.guns[side].hidden = true
				end
				SoundController.Play("Knockout")
				CameraController.Shake(1)
			elseif result.outcome == side then
				Effects.Victory(where, visual.accents[side])
			end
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
		local muzzleDist = barrelDist + 1.5
		gun.muzzle.CFrame = origin * CFrame.new(me[1] + dx * muzzleDist, me[2] + dy * muzzleDist, 0) * rot
		local collarDist = r - 0.3
		gun.collar.CFrame = origin * CFrame.new(me[1] + dx * collarDist, me[2] + dy * collarDist, 0) * rot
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
		if not gun.hidden then
			gun.ring.Transparency = if reloading then 0 else 0.4
		end
		local tip = barrelDist + 2.2
		gun.flash.CFrame = origin * CFrame.new(me[1] + dx * tip, me[2] + dy * tip, 0)
		local flashing = now < gun.flashUntil
		gun.flash.Transparency = if flashing then 0.1 else 1
		gun.light.Brightness = if flashing then 4 else 0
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
					Name = "Projectile",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * (p[6] or .5) * 2,
					Color = Color3.fromRGB(255, 240, 200),
					Material = Enum.Material.Neon,
					Parent = visual.model,
				})
				-- A short streak in the gun's glow colour (no real light: shots are many)
				local t0 = Instance.new("Attachment")
				t0.Position = Vector3.new(0, 0.4, 0)
				t0.Parent = part
				local t1 = Instance.new("Attachment")
				t1.Position = Vector3.new(0, -0.4, 0)
				t1.Parent = part
				local streak = Instance.new("Trail")
				streak.Attachment0 = t0
				streak.Attachment1 = t1
				streak.Color = ColorSequence.new(Color3.fromRGB(255, 62, 165))
				streak.Transparency = NumberSequence.new(0.1, 1)
				streak.Lifetime = 0.18
				streak.FaceCamera = true
				streak.LightEmission = 1
				streak.LightInfluence = 0
				streak.Parent = part
				if p[7] then
					local gui=Instance.new("BillboardGui")
					gui.Size=UDim2.fromScale((p[6] or .6)*4,(p[6] or .6)*3)
					gui.LightInfluence=0
					gui.Parent=part
					local label=Instance.new("TextLabel")
					label.Size=UDim2.fromScale(1,1)
					label.BackgroundTransparency=1
					label.Text=p[7]
					label.TextScaled=true
					label.Font=Enum.Font.GothamBlack
					label.TextColor3=if p[8] then Color3.fromRGB(255,204,64) else Color3.fromRGB(132,236,255)
					label.TextStrokeTransparency=0
					label.Parent=gui
					part.Transparency=.8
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
			balls[side] = BallModels.Build(def, model, false)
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
			entry.balls[side]:Update(origin * CFrame.new(x, y, 0), -x / Config.Combat.BallRadius, 0)
		end
	end
end

---------------------------------------------------------------------------
-- Lobby decoration: the ball display and the spinning hologram (local only)
---------------------------------------------------------------------------

local ambient = { balls = {}, spinners = {} }

local function setupAmbient(world: Instance)
	for _, d in world:GetDescendants() do
		if not d:IsA("BasePart") then
			continue
		end
		local ballId = d:GetAttribute("ShowcaseBall")
		local def = ballId and Config.Balls[ballId]
		if def then
			local ball = BallModels.Build(def, folder, false)
			table.insert(ambient.balls, { ball = ball, cf = CFrame.new(d.Position + Vector3.new(0, 7, 0)) })
		end
		local speed = d:GetAttribute("SpinSpeed")
		if type(speed) == "number" then
			table.insert(ambient.spinners, { part = d, base = d.CFrame, speed = speed })
		end
	end
end

local function renderAmbient()
	local t = os.clock()
	for i, entry in ambient.balls do
		-- Turn slowly on the spot and bob a little
		local cf = entry.cf * CFrame.new(0, math.sin(t * 1.2 + i) * 0.5, 0) * CFrame.Angles(0, t * 0.6 + i, 0)
		entry.ball:Update(cf, 0, t)
	end
	for _, s in ambient.spinners do
		s.part.CFrame = CFrame.new(s.base.Position) * CFrame.Angles(0, t * s.speed, 0) * s.base.Rotation
	end
end

function RenderController.Start()
	folder = Instance.new("Folder")
	folder.Name = "BallArenaVisuals"
	folder.Parent = Workspace.CurrentCamera or Workspace
	Effects.SetFolder(folder)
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
		renderAmbient()
	end)
	-- The server builds the lobby; decorate it once it has arrived
	task.spawn(function()
		for _ = 1, 30 do
			local world = Workspace:FindFirstChild("BallArena")
			if world and world:FindFirstChild("LobbyFloor") then
				task.wait(1) -- let the rest of the lobby replicate
				setupAmbient(world)
				return
			end
			task.wait(1)
		end
	end)
end

return RenderController
