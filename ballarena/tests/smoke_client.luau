--[[
	Client smoke test: runs the real client scripts (UI, camera, aiming, rendering) in
	the fake Roblox from harness.luau and feeds them server messages for a whole round.
	It checks the scripts run without errors and build their visuals. It can't check
	how things look; that needs Studio.

		rojo build ballarena.project.json -o BallArena.rbxl
		lune run ballarena/tests/smoke_client.luau
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local Harness = require("./harness")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
		print("  ok   " .. msg)
	else
		failed += 1
		print("  FAIL " .. msg)
	end
end

local Instance = roblox.Instance
local Signal = Harness.Signal

-- Engine bits only the client needs
local guiSignals = {}
local function guiSignal(inst, name)
	local key = inst:GetFullName() .. "." .. name
	guiSignals[key] = guiSignals[key] or Signal.new()
	return guiSignals[key]
end
for _, className in { "TextButton", "Frame" } do
	for _, ev in { "Activated", "InputBegan", "MouseEnter", "MouseLeave" } do
		pcall(roblox.implementProperty, className, ev, function(self)
			return guiSignal(self, ev)
		end)
	end
	pcall(roblox.implementProperty, className, "AbsolutePosition", function()
		return roblox.Vector2.new(500, 600)
	end)
	pcall(roblox.implementProperty, className, "AbsoluteSize", function()
		return roblox.Vector2.new(200, 60)
	end)
end
roblox.implementProperty("Camera", "ViewportSize", function()
	return roblox.Vector2.new(1280, 720)
end)
roblox.implementMethod("Camera", "ViewportPointToRay", function(self, _x, _y)
	return roblox.Ray.new(self.CFrame.Position, self.CFrame.LookVector)
end)
roblox.implementMethod("ParticleEmitter", "Emit", function() end)
roblox.implementMethod("Workspace", "GetPropertyChangedSignal", function()
	return Signal.new()
end)

local world = Harness.newWorld({ placePath = process.args[1] or "BallArena.rbxl" })
world.fakes.RunService.isServer = false
local rs = world.place:GetService("ReplicatedStorage")
-- Remotes the server would have created
local net = Instance.new("Folder")
net.Name = "BallArenaNet"
for name, className in
	{
		MatchState = "RemoteEvent",
		Request = "RemoteEvent",
		Snapshot = "UnreliableRemoteEvent",
		LobbySnapshot = "UnreliableRemoteEvent",
	}
do
	local r = Instance.new(className)
	r.Name = name
	r.Parent = net
end
net.Parent = rs
local camera = Instance.new("Camera")
camera.Parent = world.workspace
camera.ViewportSize = roblox.Vector2.new(1280, 720) -- read-only in Roblox, settable in Lune
world.workspace.CurrentCamera = camera

local me = world.addPlayer("Alice", 101)
world.fakes.Players.LocalPlayer = me
world.localPlayer = me
local requests = {}
world.remoteSignals.Request = world.remoteSignals.Request
	or { OnServerEvent = Signal.new(), OnClientEvent = Signal.new() }
world.remoteSignals.Request.OnServerEvent:Connect(function(_p, ...)
	table.insert(requests, table.pack(...))
end)

local client = world.place:GetService("StarterPlayer").StarterPlayerScripts.BallArena
world.runScript(client.Main)
task.wait()

local function frames(n)
	for _ = 1, n do
		world.clock += 1 / 60
		world.renderStepped:Fire(1 / 60)
	end
	task.wait()
end

local function send(msg)
	world.remoteSignals.MatchState.OnClientEvent:Fire(msg)
	task.wait()
	frames(3)
end

local ui = me.PlayerGui:FindFirstChild("BallArenaUI")
-- Lune has no layout engine: give GUI objects a fake on-screen size
for _, d in me.PlayerGui:GetDescendants() do
	if d:IsA("GuiObject") then
		d.AbsolutePosition = roblox.Vector2.new(500, 600)
		d.AbsoluteSize = roblox.Vector2.new(200, 60)
	end
end
check(ui ~= nil, "UI built")
check(me.PlayerGui:FindFirstChild("BallArenaAim") ~= nil, "aim UI built")
frames(5)
check(ui.Lobby.Visible == true, "lobby instructions shown outside a match")

local base = {
	type = "State",
	matchId = 1,
	arenaId = 3,
	round = 1,
	score = { 0, 0 },
	mySide = 1,
	names = { "Alice", "Bob" },
	userIds = { 101, 102 },
	lockedIn = { false, false },
	aimConfirmed = { false, false },
}
local function state(extra)
	local s = table.clone(base)
	for k, v in extra do
		s[k] = v
	end
	return s
end

send(state({ phase = "Selection", endsAt = world.clock + 12, offers = { "Gun", "Default", "Heavy" } }))
check(ui.Intro.Visible, "VS intro shown at match start")
check(not ui.Selection.Visible, "cards wait for the intro")
task.wait(0.1)
check(ui.Intro.Side2.Avatar.ImageLabel.Image ~= "", "opponent headshot loaded")
task.wait(2.7) -- the intro lasts 2.6 real seconds
frames(2)
check(not ui.Intro.Visible, "intro hides itself")
check(ui.HUD.Visible and not ui.Lobby.Visible, "match HUD replaces lobby UI")
check(ui.Selection.Visible, "selection cards shown")
check(ui.Selection.Card1.Visible and ui.Selection.Card3.Visible, "three cards")
check(ui.Selection.Card1.Rarity.Text == "EPIC", "cards show the ball's rarity")
check(camera.CameraType == roblox.Enum.CameraType.Scriptable, "fixed match camera")
-- Click card 2
guiSignal(ui.Selection.Card2, "Activated"):Fire()
task.wait()
local r = requests[#requests]
check(r and r[1] == "Select" and r[4] == "Default", "clicking a card sends the selection")

send(state({
	phase = "Aiming",
	endsAt = world.clock + 8,
	balls = { "Default", "Gun" },
	myAim = { 1, 0 },
	lockedIn = { true, true },
}))
check(not ui.Selection.Visible, "cards hidden while aiming")
local aimGui = me.PlayerGui.BallArenaAim
check(aimGui.Enabled, "aim controls shown")
local arrow = camera:FindFirstChild("BallArenaAimArrow")
check(arrow ~= nil, "private aim arrow drawn")
guiSignal(aimGui.Confirm, "Activated"):Fire()
task.wait()
r = requests[#requests]
check(r and r[1] == "Aim" and type(r[4]) == "number", "confirm sends the aim")

send(state({
	phase = "Launch",
	endsAt = world.clock + 3,
	balls = { "Default", "Gun" },
	aimConfirmed = { true, true },
}))
check(ui.BigText.Visible and ui.BigText.Text == "3", "launch countdown 3")
local visuals = camera:FindFirstChild("BallArenaVisuals")
check(visuals ~= nil and #visuals:GetChildren() > 0, "balls rendered")
local hasNameTag = false
local highlights = 0
for _, d in visuals:GetDescendants() do
	if d:IsA("Highlight") then
		highlights += 1
	end
	if d:IsA("TextLabel") and (d.Text == "Bob" or d.Text == "Alice") then
		hasNameTag = true
	end
end
check(highlights == 2 and not hasNameTag, "balls outlined in side colours, no name tags")

send(state({ phase = "Combat", endsAt = world.clock + 60, balls = { "Default", "Gun" } }))
for i = 1, 30 do
	world.remoteSignals.Snapshot.OnClientEvent:Fire({
		m = 1,
		st = world.clock,
		t = i / 20,
		b = { { -22 + i, 0, 100 - i }, { 22 - i, 0, 100, 3 - (i % 60) / 20 } },
		p = { { 1, 0, 0, 2 } },
		e = if i == 10 then { { "hit", 1, 5, 0, 0 }, { "shot", 2, 0, 0, 0 } } else nil,
	})
	frames(3)
end
local hpText
for _, d in ui.HUD.Player1:GetDescendants() do
	if d:IsA("TextLabel") and string.find(d.Text, "/ 100") then
		hpText = d.Text
	end
end
check(hpText ~= nil, `numeric health shown ({hpText})`)

send(state({
	phase = "RoundResult",
	endsAt = world.clock + 4,
	balls = { "Default", "Gun" },
	score = { 1, 0 },
	roundResult = {
		round = 1,
		outcome = 1,
		reason = "knockout",
		health = { 40, 0 },
		maxHealth = { 100, 100 },
	},
}))
check(ui.BigText.Text == "YOU WON THE ROUND", "round result shown")
local loserHidden = false
for _, d in visuals:GetDescendants() do
	if d.Name == "Shell" and d.Parent.Name == "Gun" and d.Transparency == 1 then
		loserHidden = true
	end
end
check(loserHidden, "knocked-out ball bursts and disappears")

send(state({
	phase = "MatchResult",
	endsAt = world.clock + 6,
	score = { 2, 0 },
	balls = { "Default", "Gun" },
	matchResult = { outcome = 1, reason = "rounds", score = { 2, 0 } },
}))
check(ui.BigText.Text == "VICTORY!", "match result shown")
check(#ui.Confetti:GetChildren() > 0, "confetti on a match win")
check(world.place:GetService("SoundService"):FindFirstChild("BallArenaSounds") ~= nil, "sound effects loaded")

-- Lobby view of another arena
world.remoteSignals.LobbySnapshot.OnClientEvent:Fire({ 7, 9, world.clock, 0, 0, 5, 5, 1, 0.5, "Heavy", "Gun" })
frames(3)
check(visuals:FindFirstChild("Lobby7") ~= nil, "other arenas drawn in simplified form")

send({ type = "MatchEnded", matchId = 1, arenaId = 3 })
check(camera.CameraType == roblox.Enum.CameraType.Custom, "normal camera restored")
check(ui.Lobby.Visible, "back to lobby UI")

local errs = {}
for _, w in world.warnings do
	table.insert(errs, w)
end
check(#errs == 0, "no client errors: " .. table.concat(errs, " | "))

print(`\n{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
