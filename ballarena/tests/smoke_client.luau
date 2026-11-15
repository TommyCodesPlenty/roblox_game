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
	for _, ev in
		{ "Activated", "InputBegan", "MouseEnter", "MouseLeave", "MouseButton1Down", "MouseButton1Up" }
	do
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
-- RemoteFunctions the server would have created, answered by a pretend server
for _, name in { "DispenseBall", "TravelToDispenser", "SetLoadoutSlot" } do
	local r = Instance.new("RemoteFunction")
	r.Name = name
	r.Parent = rs.BallArena
end
local invoked = {}
world.onInvokeServer = function(name, ...)
	table.insert(invoked, { name, ... })
	if name == "DispenseBall" then
		local sequence, poolId = ...
		return "Spark", { id = "Spark", pool = poolId, sequence = sequence, count = 1, saved = true }
	end
	return true, nil
end
local camera = Instance.new("Camera")
camera.Parent = world.workspace
camera.ViewportSize = roblox.Vector2.new(1280, 720) -- read-only in Roblox, settable in Lune
world.workspace.CurrentCamera = camera

local me = world.addPlayer("Alice", 101)
world.fakes.Players.LocalPlayer = me
world.localPlayer = me
me:SetAttribute("Coins", 0)
me:SetAttribute("BallInventory", '{"Default":1,"Heavy":2,"Gun":1}')
me:SetAttribute("BallLoadout", '["Default","Heavy","Gun"]')
me:SetAttribute("InventoryReady", true)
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

---------------------------------------------------------------------------
print("Lobby menus")
local pg = me.PlayerGui
local economy, bagGui = pg:FindFirstChild("BallEconomyUI"), pg:FindFirstChild("BallInventoryUI")
local revealGui = pg:FindFirstChild("BallRewardRevealUI")
check(economy ~= nil and bagGui ~= nil and revealGui ~= nil, "economy, bag and prize reveal menus built")
check(pg:FindFirstChild("BallStoreUI") == nil, "there is no store menu")
check(#world.warnings == 0, "no errors while building the menus: " .. table.concat(world.warnings, " | "))
if economy and bagGui and revealGui then
	me:SetAttribute("Coins", 1250)
	task.wait()
	check(economy.Dock.Wallet.Amount.Text == "1,250", "coin counter shows the coins with a comma")
	check(pg:FindFirstChild("BallArenaJuice") ~= nil, "coins fly to the counter when coins are earned")

	-- Dispenser: walk up, press Dispense, the ball is revealed
	local machinePrompt = Instance.new("ProximityPrompt")
	machinePrompt.Name = "OpenBallDispenser"
	machinePrompt:SetAttribute("PoolId", "Normal")
	world.fakes.ProximityPromptService.PromptTriggered:Fire(machinePrompt, me)
	task.wait()
	local panel = economy.Backdrop.Panel
	check(
		economy.Backdrop.Visible and panel.Title.Text == "Normal Ball Dispenser",
		"dispenser window opens at the machine"
	)
	local prizes = 0
	for _, child in panel.DispenserContent.BallList:GetChildren() do
		if child:IsA("TextButton") and child.Visible then
			prizes += 1
		end
	end
	check(prizes == 15, `every prize of this dispenser is listed with its chance ({prizes})`)
	-- In its own thread: the handler waits for the prize strip to be closed
	task.spawn(function()
		guiSignal(panel.DispenserContent.Stage.Dispense, "Activated"):Fire()
	end)
	frames(10)
	local call = invoked[#invoked]
	check(
		call and call[1] == "DispenseBall" and call[2] == 1 and call[3] == "Normal",
		"Dispense asks the server, with a request number and the dispenser"
	)
	-- The prize strip: skip to the prize, then continue
	local strip = revealGui:FindFirstChild("Overlay")
	check(strip ~= nil and revealGui:GetAttribute("Open") == true, "the prize strip opens")
	if strip then
		check(
			strip.RevealPanel.CardWindow.Strip:FindFirstChild("Card29"):GetAttribute("BallId") == "Spark",
			"the winning card is the ball the server gave"
		)
		guiSignal(strip.RevealPanel.Action, "Activated"):Fire()
		frames(3)
		check(revealGui:GetAttribute("Phase") == "Revealed", "Skip jumps to the prize")
		check(string.find(strip.RevealPanel.RewardName.Text, "Spark", 1, true) ~= nil, "and names it")
		guiSignal(strip.RevealPanel.Action, "Activated"):Fire()
		frames(3)
	end
	check(revealGui:GetAttribute("Open") == false, "Continue closes the prize strip")
	check(panel.DispenserContent.Stage.Headline.Text == "You got Spark!", "the ball you won is revealed")
	check(panel.DispenserContent.Stage.Reveal.Visible, "with its model on show")

	-- Bag: opens from the dispenser on the new ball, shows details
	guiSignal(panel.DispenserContent.Stage.OpenBag, "Activated"):Fire()
	task.wait()
	check(bagGui.Backdrop.Visible and bagGui:GetAttribute("Open") == true, "Open my bag opens the Ball Bag")
	local bagPanel = bagGui.Backdrop.Panel
	local owned = 0
	for _, child in bagPanel.OwnedGrid:GetChildren() do
		if child:IsA("TextButton") then
			owned += 1
		end
	end
	check(owned == 3, "the bag shows a card for every owned ball")
	check(bagPanel.OwnedGrid.Heavy.Corner.Text == "x2", "cards show how many you own")
	guiSignal(bagPanel.OwnedGrid.Heavy, "Activated"):Fire()
	task.wait()
	local details = bagPanel.Details.Content
	check(details.BallName.Text == "Heavy", "selecting a ball shows it in detail")
	check(details.Stage.Preview:FindFirstChildOfClass("WorldModel") ~= nil, "with a model of the ball")
	check(details.Ability.Text.Text ~= "" and details.Description.Text ~= "", "and what it does")
	check(details.HEALTH.Track.Value.Text == "165", "and its health")
	check(
		bagPanel.LoadoutSlots.Slot2.Select.BallName.Text == "Heavy",
		"loadout slots show the equipped balls"
	)
	guiSignal(bagPanel.EquipAction, "Activated"):Fire()
	task.wait()
	local last = invoked[#invoked]
	check(last[1] == "SetLoadoutSlot" and last[2] == "" and last[3] == 2, "unequip asks the server")
	guiSignal(bagPanel.Close, "Activated"):Fire()
	task.wait()
	check(not bagGui.Backdrop.Visible, "the bag closes")

	-- Daily goals
	me:SetAttribute("DailyGoals", "{}")
	guiSignal(economy.Dock.Navigation.Goals, "Activated"):Fire()
	task.wait()
	check(panel.Title.Text == "Daily Goals" and panel.DailyList.Visible, "daily goals window opens")
	check(panel.DailyList.Goal1.Track.Progress.Text == "0 / 1", "goals show their progress")
	guiSignal(panel.Close, "Activated"):Fire()
	task.wait()
	check(not economy.Backdrop.Visible, "the window closes")
	check(#world.warnings == 0, "no errors using the menus: " .. table.concat(world.warnings, " | "))
end

---------------------------------------------------------------------------
print("Match")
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
check(ui.Selection.Card1.Rarity.Text == "RARE", "cards show the ball's rarity")
check(ui.Selection.Card1:FindFirstChild("BallPreview", true) ~= nil, "cards show a model of the ball")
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
	if d:IsA("TextLabel") and string.find(d.Text, "^%d+ / %d+$") then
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
	if d.Name == "Gun" and d:IsA("BasePart") and d.Transparency == 1 then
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
check(#me.PlayerGui.BallArenaJuice:GetChildren() > 0, "confetti and stars on a match win")
check(table.find(world.soundsPlayed, "Win") ~= nil, "win sound played")
check(table.find(world.soundsPlayed, "Hit") ~= nil, "hit sound played")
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
