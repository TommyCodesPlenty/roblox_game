--[[
	End-to-end server smoke test: runs the real server scripts from the built place
	file against fake players (see harness.luau).

		rojo build ballarena.project.json -o BallArena.rbxl
		lune run ballarena/tests/smoke_server.luau

	Covers: building 10 arenas, pad reservation by position, countdown + cancel,
	two simultaneous matches, selection timeout, aiming, combat snapshots, lobby
	snapshots, respawn mid-match, disconnect forfeit, cleanup / arena reopening,
	result recording, and DataStore saving / failed-load safety.
]]

local process = require("@lune/process")
local task = require("@lune/task")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Harness = require("./harness")

local placePath = process.args[1] or "BallArena.rbxl"

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
		print("  ok   " .. msg)
	else
		failed += 1
		print("  FAIL " .. msg)
	end
	return cond
end

local function startServer(opts)
	opts = opts or {}
	opts.placePath = placePath
	local world = Harness.newWorld(opts)
	local main = world.place:GetService("ServerScriptService").BallArena.Main
	world.runScript(main)
	world.syncPositions(world.workspace.BallArena)
	return world
end

-- Yields to Lune's scheduler now and then so deferred/spawned threads run.
local function advance(world, seconds)
	local chunk = 0.5
	local t = 0
	while t < seconds - 1e-9 do
		local s = math.min(chunk, seconds - t)
		world.advance(s)
		task.wait()
		t += s
	end
end

local function arenaModel(world, id)
	return world.workspace.BallArena:FindFirstChild(string.format("Arena%02d", id))
end

local function padWorldPos(world, arenaId, pad)
	local part = arenaModel(world, arenaId):FindFirstChild("Pad" .. pad)
	return part.CFrame.Position + roblox.Vector3.new(0, 3, 0)
end

local function root(player)
	return player.Character:FindFirstChild("HumanoidRootPart")
end

local function humanoid(player)
	return player.Character:FindFirstChildOfClass("Humanoid")
end

-- Auto-play: answers selection/aim for the given players using their latest state
local function autoplay(world, players, opts)
	opts = opts or {}
	for _, p in players do
		if p.Parent and not (opts.skip and opts.skip[p]) then
			local s = world.lastState(p)
			if s and s.type == "State" then
				if s.phase == "Selection" and not s.myChoice and s.offers then
					world.request(p, "Select", s.matchId, s.round, s.offers[1])
				elseif s.phase == "Aiming" and not s.aimConfirmed[s.mySide] then
					local dir = s.mySide == 1 and 1 or -1
					world.request(p, "Aim", s.matchId, s.round, dir, 0.3)
				end
			end
		end
	end
end

---------------------------------------------------------------------------
print("Server boot")
local world = startServer({ seed = 7 })
task.wait()
local root10 = world.workspace:FindFirstChild("BallArena")
check(root10 ~= nil, "Workspace.BallArena built")
local arenaCount = 0
for _, child in root10:GetChildren() do
	if child:GetAttribute("ArenaId") then
		arenaCount += 1
		assert(child:FindFirstChild("Pad1") and child:FindFirstChild("Pad2"), "pads missing")
	end
end
check(arenaCount == 10, "10 arenas, each with two pads")
check(#world.warnings == 0, "no warnings at boot " .. table.concat(world.warnings, " | "))

---------------------------------------------------------------------------
print("Pads and countdown")
local A = world.addPlayer("Alice", 101)
local B = world.addPlayer("Bob", 102)
local C = world.addPlayer("Cara", 103)
local D = world.addPlayer("Dan", 104)
task.wait()
advance(world, 0.5)
check(A:GetAttribute("SaveMode") == "Temporary", "no DataStore access -> temporary mode (still playable)")

world.moveTo(A, padWorldPos(world, 1, 1))
advance(world, 0.3)
local arena1 = arenaModel(world, 1)
check(arena1:GetAttribute("Pad1UserId") == 101, "standing on pad reserves it")
check(arena1.Pad1.Label.Text.Text == "Alice", "pad shows the player's name")
world.moveTo(A, padWorldPos(world, 2, 1))
advance(world, 0.3)
check(arena1:GetAttribute("Pad1UserId") == nil, "stepping off releases the pad")
check(arenaModel(world, 2):GetAttribute("Pad1UserId") == 101, "...and only the new pad is held")
world.moveTo(A, padWorldPos(world, 1, 1))
world.moveTo(B, padWorldPos(world, 1, 2))
advance(world, 1)
check(arena1:GetAttribute("State") == "Countdown", "two players -> countdown")
world.moveTo(B, roblox.Vector3.new(0, 3, 0))
advance(world, 0.3)
check(arena1:GetAttribute("State") == "Open", "one leaves -> countdown cancelled")
world.moveTo(B, padWorldPos(world, 1, 2))
world.moveTo(C, padWorldPos(world, 2, 1))
world.moveTo(D, padWorldPos(world, 2, 2))
advance(world, 3.4)
local sA = world.lastState(A)
local sC = world.lastState(C)
check(sA and sA.phase == "Selection" and sA.arenaId == 1, "arena 1 match started")
check(sC and sC.phase == "Selection" and sC.arenaId == 2, "arena 2 match started at the same time")
check(arena1:GetAttribute("State") == "InMatch", "arena 1 marked in match")
check(arena1.Pad1.Label.Text.Text == "In match", "pads disabled during match")
check(root(A).Anchored and humanoid(A).WalkSpeed == 0, "participant frozen at viewing spot")
check(#sA.offers == 3, "three ball cards offered")

-- Someone walking onto a busy arena's pad is ignored
local E = world.addPlayer("Eve", 105)
world.moveTo(E, padWorldPos(world, 1, 1))
advance(world, 0.3)
check(arena1:GetAttribute("Pad1UserId") == nil, "busy arena's pad can't be reserved")

---------------------------------------------------------------------------
print("Selection, aiming and combat")
-- Bad requests are ignored
world.request(A, "Select", sA.matchId, sA.round, "NotABall")
world.request(A, "Select", sA.matchId + 99, sA.round, sA.offers[1])
world.request(A, "Select", "x", {}, nil)
world.request(A, "Bogus", sA.matchId, sA.round)
check(world.lastState(A).myChoice == nil, "malformed / stale / unoffered selections rejected")
world.request(A, "Select", sA.matchId, sA.round, sA.offers[2])
check(world.lastState(A).myChoice == sA.offers[2], "valid selection accepted")
check(
	world.lastState(B).lockedIn[1] == true and world.lastState(B).myChoice == nil,
	"opponent sees 'locked in' only"
)
local offersB = world.lastState(B).offers
advance(world, 12.2) -- Bob never picks
local afterSel = world.lastState(B)
check(afterSel.phase == "Aiming", "selection timeout -> aiming")
check(table.find(offersB, afterSel.balls[2]) ~= nil, "timeout picked one of Bob's offered balls")

autoplay(world, { C, D })
advance(world, 0.1)
autoplay(world, { C, D })

world.request(A, "Aim", afterSel.matchId, afterSel.round, 0, 1)
advance(world, 8.2) -- Bob doesn't aim -> default
check(world.lastState(A).phase == "Launch", "aiming timeout -> launch countdown")
advance(world, 3.1)
check(world.lastState(A).phase == "Combat", "combat started")
advance(world, 2)
local snaps = world.received(A, "Snapshot")
check(#snaps > 20, `combat snapshots streaming to players ({#snaps})`)
local lobbySnaps = world.received(E, "LobbySnapshot")
check(#lobbySnaps > 0, "lobby players receive simplified snapshots")
local lastSnap = snaps[#snaps][1]
check(type(lastSnap.st) == "number" and #lastSnap.b == 2, "snapshot has server time and both balls")

---------------------------------------------------------------------------
print("Respawn and disconnect")
-- Arena 2: Cara resets her character mid-match
local cState = world.lastState(C)
check(cState and cState.arenaId == 2, "arena 2 still running")
C:LoadCharacter()
task.wait(0.4)
advance(world, 0.1)
check(root(C).Anchored and humanoid(C).WalkSpeed == 0, "respawned character re-frozen")
local resync = world.lastState(C)
check(resync.matchId == cState.matchId, "respawn keeps match membership and resends state")

-- Dan disconnects -> Cara wins by forfeit
world.removePlayer(D)
advance(world, 0.1)
local cRes = world.lastState(C)
check(cRes.phase == "MatchResult" and cRes.matchResult.reason == "forfeit", "disconnect = forfeit")
check(cRes.matchResult.outcome == cRes.mySide, "remaining player wins")
check(C:GetAttribute("Wins") == 1, "win recorded for Cara")
advance(world, 6.2)
local ended = false
for _, e in world.received(C, "MatchState") do
	if e[1].type == "MatchEnded" then
		ended = true
	end
end
check(ended, "MatchEnded sent after the results screen")
check(not root(C).Anchored and humanoid(C).WalkSpeed == 16, "controls restored")
local arena2 = arenaModel(world, 2)
check(arena2:GetAttribute("State") == "Open", "arena 2 reopened")
local cp = root(C).CFrame.Position
local pad1 = padWorldPos(world, 2, 1)
local pad2 = padWorldPos(world, 2, 2)
check((cp - pad1).Magnitude > 6 and (cp - pad2).Magnitude > 6, "moved outside the entry pads")
advance(world, 0.5)
check(arena2:GetAttribute("Pad1UserId") == nil, "not instantly re-reserved")

---------------------------------------------------------------------------
print("Full match in arena 1")
local guard = 0
while guard < 1200 do
	guard += 1
	autoplay(world, { A, B })
	advance(world, 0.5)
	local s = world.lastState(A)
	if s.type == "MatchEnded" then
		break
	end
end
local aWins, bWins = A:GetAttribute("Wins") or 0, B:GetAttribute("Wins") or 0
local aL, bL = A:GetAttribute("Losses") or 0, B:GetAttribute("Losses") or 0
local aD, bD = A:GetAttribute("Draws") or 0, B:GetAttribute("Draws") or 0
check(aWins + aL + aD == 1 and bWins + bL + bD == 1, "exactly one result recorded per player")
check(aWins == bL and bWins == aL and aD == bD, "results are consistent")
check(arena1:GetAttribute("State") == "Open", "arena 1 reopened")
check(not root(A).Anchored, "Alice free to move")
local rounds = 0
for _, e in world.received(A, "MatchState") do
	local m = e[1]
	if m.phase == "RoundResult" then
		rounds = math.max(rounds, m.round)
	end
end
check(rounds >= 2 and rounds <= 5, `match lasted {rounds} rounds (2-5)`)
local unexpected = {}
for _, w in world.warnings do
	if not string.find(w, "DataStores unavailable", 1, true) then
		table.insert(unexpected, w)
	end
end
check(#unexpected == 0, "no script errors or warnings: " .. table.concat(unexpected, " | "))

---------------------------------------------------------------------------
print("Practice bot")
world.moveTo(E, padWorldPos(world, 4, 1))
advance(world, 0.5)
check(arenaModel(world, 4):GetAttribute("PracticeAt") ~= nil, "lone player sees a practice bot coming")
advance(world, 6.5)
local eState = world.lastState(E)
check(eState and eState.phase == "Selection" and eState.names[2] == "Practice Bot", "bot match started")
local botGuard = 0
while botGuard < 1200 do
	botGuard += 1
	autoplay(world, { E })
	advance(world, 0.5)
	task.wait(0.01)
	local s = world.lastState(E)
	if s.type == "MatchEnded" then
		break
	end
end
local eTotal = (E:GetAttribute("Wins") or 0)
	+ (E:GetAttribute("Losses") or 0)
	+ (E:GetAttribute("Draws") or 0)
check(eTotal == 1, "bot match finished and recorded the player's result")
check(arenaModel(world, 4):GetAttribute("State") == "Open", "arena reopened after bot match")
local botWarnings = {}
for _, w in world.warnings do
	if not string.find(w, "DataStores unavailable", 1, true) then
		table.insert(botWarnings, w)
	end
end
check(#botWarnings == 0, "no errors in bot match: " .. table.concat(botWarnings, " | "))

---------------------------------------------------------------------------
print("Persistence")
local store = Harness.fakeDataStore()
store.data["u_201"] =
	{ version = 1, ownedBalls = { "Default", "Heavy", "Gun" }, wins = 5, losses = 2, draws = 1 }
store.data["u_202"] =
	{ version = 1, ownedBalls = { "Default", "Heavy", "Gun" }, wins = 9, losses = 9, draws = 9 }
store.failGets = 0
local w2 = startServer({ dataStore = store, seed = 3 })
task.wait()
local P = w2.addPlayer("Pat", 201)
task.wait()
check(P:GetAttribute("SaveMode") == "Saved" and P:GetAttribute("Wins") == 5, "existing data loaded")
-- Q's load fails every time -> temporary mode
store.failGets = 3
local Q = w2.addPlayer("Quinn", 202)
task.wait(5) -- retries back off (real seconds)
check(Q:GetAttribute("SaveMode") == "Temporary", "failed load -> temporary mode")
w2.moveTo(P, padWorldPos(w2, 5, 1))
w2.moveTo(Q, padWorldPos(w2, 5, 2))
advance(w2, 3.5)
check(w2.lastState(P) and w2.lastState(P).phase == "Selection", "match starts in arena 5")
w2.removePlayer(Q) -- Quinn quits: loss for Quinn, win for Pat
advance(w2, 0.2)
check(store.data["u_202"].losses == 9, "temporary-mode player's saved data NOT overwritten")
w2.removePlayer(P)
task.wait()
check(store.data["u_201"].wins == 6, "win saved on leave (5 -> 6)")
check(store.data["u_201"].losses == 2, "other stats preserved")
local savedP = store.data["u_201"]
check(
	savedP.ballCounts.Default == 1 and savedP.ballCounts.Heavy == 1 and savedP.ballCounts.Gun == 1,
	"owned balls saved as counts"
)
check(savedP.coins >= 100, "coins for the win saved")

-- New player, no data yet
local w3store = Harness.fakeDataStore()
local w3 = startServer({ dataStore = w3store, seed = 9 })
task.wait()
local N = w3.addPlayer("Newbie", 301)
task.wait()
check(N:GetAttribute("SaveMode") == "Saved" and N:GetAttribute("Wins") == 0, "new player starts at 0")
w3.removePlayer(N)
task.wait()
local newRecord = w3store.data["u_301"]
check(
	newRecord == nil or (newRecord.ballCounts.Default == 1 and (newRecord.wins or 0) == 0),
	"a new player's first record holds the starter balls and no wins"
)

---------------------------------------------------------------------------
print("World")
local lobbyModel = w3.workspace.BallArena.MainLobby
local showcase = 0
for _, child in lobbyModel.Showcase:GetChildren() do
	if child:GetAttribute("BallId") then
		showcase += 1
	end
end
check(showcase == 18, "showcase has a pedestal for all 18 balls")
local plateUp = true
for _, child in lobbyModel.Showcase:GetChildren() do
	local anchor = child:FindFirstChild("PlateAnchor")
	if anchor then
		local up = child.CFrame:VectorToWorldSpace(anchor.Position)
		if up.Y < 9 or math.abs(up.X) > 0.01 or child.Plate.Adornee ~= anchor then
			plateUp = false
		end
	elseif child:GetAttribute("BallId") then
		plateUp = false
	end
end
check(plateUp, "ball name plates float above their pedestals, not on the floor")
check(lobbyModel:FindFirstChild("StoreInteraction") == nil, "there is no store (balls come from dispensers)")
for _, poolId in { "Normal", "Brainrot" } do
	local machine = lobbyModel.Dispensers:FindFirstChild(poolId)
	local prompt = machine and machine.PrimaryPart:FindFirstChild("OpenBallDispenser")
	check(prompt ~= nil and prompt:GetAttribute("PoolId") == poolId, `the {poolId} dispenser has its prompt`)
end
check(w3.workspace.BallArena:FindFirstChild("LobbySpawn") ~= nil, "spawn point exists")
local Layout = w3.require(w3.place:GetService("ReplicatedStorage").BallArena.Config).Layout
local onHub = true
for index = 1, Layout.ArenaCount do
	for _, exit in Layout.ExitPositions do
		local p = Layout.GetOrigin(index):PointToWorldSpace(exit)
		if math.abs(p.Z) > 28 or math.abs(p.X) > 250 then
			onHub = false
		end
	end
end
check(onHub, "players leaving a match are put down on the hub island")
local plastic = true
for _, d in w3.workspace.BallArena:GetDescendants() do
	if d:IsA("BasePart") and d.Material ~= roblox.Enum.Material.SmoothPlastic then
		plastic = false
	end
end
check(plastic, "every world part is SmoothPlastic (no neon)")

---------------------------------------------------------------------------
print("Economy: dispensers, match coins and loadout")
local w4 = startServer({ dataStore = Harness.fakeDataStore(), seed = 21 })
task.wait()
local R = w4.addPlayer("Rio", 401)
task.wait()
local lobby4 = w4.workspace.BallArena.MainLobby
local function bagOf(p)
	return serde.decode("json", p:GetAttribute("BallInventory"))
end
local function totalOf(p)
	local n = 0
	for _, c in bagOf(p) do
		n += c
	end
	return n
end
check(totalOf(R) == 3, "new player owns the three starter balls")
check(w4.invokeHandlers.DispenseBall(R, 1, "Normal") == nil, "dispenser refuses a player who is far away")
w4.moveTo(R, lobby4.Dispensers.Normal.PrimaryPart.CFrame.Position + roblox.Vector3.new(0, 0, 6))
local won, receipt = w4.invokeHandlers.DispenseBall(R, 2, "Normal")
check(type(won) == "string" and totalOf(R) == 4, "one dispenser turn puts exactly one ball in the bag")
check(
	type(receipt) == "table" and receipt.id == won and receipt.sequence == 2 and receipt.pool == "Normal",
	"the turn comes back with a receipt"
)
check(won ~= "Tung" and won ~= "Verity" and won ~= "SixSeven", "the normal dispenser gives no brainrot ball")
local again = w4.invokeHandlers.DispenseBall(R, 2, "Normal")
check(again == won and totalOf(R) == 4, "repeating the same request never gives a second ball")
check(R:GetAttribute("Coins") == 0, "a free turn costs no coins")
check(w4.invokeHandlers.ClaimBall == nil, "there is no store claim any more")
check(
	w4.invokeHandlers.DispenseBall(R, 3, "Brainrot") == nil and totalOf(R) == 4,
	"the brainrot dispenser refuses a player who is at the other machine"
)
w4.moveTo(R, lobby4.Dispensers.Brainrot.PrimaryPart.CFrame.Position + roblox.Vector3.new(0, 0, 6))
local brainrot = w4.invokeHandlers.DispenseBall(R, 4, "Brainrot")
check(
	(brainrot == "Tung" or brainrot == "Verity" or brainrot == "SixSeven") and totalOf(R) == 5,
	"the brainrot dispenser gives a brainrot ball"
)
check(w4.invokeHandlers.DispenseBall(R, 5, "Nope") == nil, "an unknown dispenser is refused")
task.wait(0.3)
local changed = w4.invokeHandlers.SetLoadoutSlot(R, brainrot, 1)
check(
	changed == true and serde.decode("json", R:GetAttribute("BallLoadout"))[1] == brainrot,
	"an owned ball can be equipped"
)
task.wait(0.3)
local unowned = if bagOf(R).Rift then "Bastion" else "Rift"
if not bagOf(R)[unowned] then
	check(w4.invokeHandlers.SetLoadoutSlot(R, unowned, 2) ~= true, "an unowned ball cannot be equipped")
end

print(`\n{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
