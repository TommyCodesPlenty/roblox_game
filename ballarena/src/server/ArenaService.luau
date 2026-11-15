--[[
	ArenaService: ties the lobby, the 10 arenas and their matches together.

	  * Builds the arenas (ArenaBuilder) and keeps one Lobby (pads + ready countdowns).
	  * Checks pad occupancy on the server by character position (spatial bounds), not
	    Touched events.
	  * Creates an independent Match for each arena when its countdown completes, and
	    registers it with the single SimScheduler.
	  * Validates every client request (types, rate limit, player's own match) before
	    passing it to that player's match. Other arenas can never be reached.
	  * Handles respawns and disconnects in every phase.
	  * Updates the arena signs and pad labels that everyone in the lobby sees.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("BallArena")
local Config = require(Shared.Config)
local Abilities = require(Shared.Sim.Abilities)
local CombatSim = require(Shared.Sim.CombatSim)
local Sampling = require(Shared.Sampling)
local MatchRules = require(Shared.MatchRules)
local Net = require(Shared.Net)

local ArenaBuilder = require(script.Parent.ArenaBuilder)
local CharacterLock = require(script.Parent.CharacterLock)
local DataService = require(script.Parent.DataService)
local Lobby = require(script.Parent.Lobby)
local Match = require(script.Parent.Match)
local SimScheduler = require(script.Parent.SimScheduler)

local ArenaService = {}

local arenas = {} -- [arenaId] = built arena (model, origin, pads, statusLabel)
local lobby
local matchByArena = {} -- [arenaId] = Match
local matchByPlayer = {} -- [player] = Match
local rateLimits = {} -- [player] = { tokens, last }
local rng = Random.new()

local PAD_COLORS = {
	Open = Color3.fromRGB(88, 214, 80),
	Reserved = Color3.fromRGB(255, 221, 51),
	Disabled = Color3.fromRGB(190, 198, 214),
}

---------------------------------------------------------------------------
-- Positions
---------------------------------------------------------------------------

local function standCFrame(origin: CFrame, localPos: Vector3): CFrame
	-- Stand on top of the given floor point, facing the screen (arena-local -Z)
	local world = origin:PointToWorldSpace(localPos + Vector3.new(0, 3.5, 0))
	return CFrame.lookAt(world, world + origin.LookVector)
end

local function viewingCFrame(arenaId: number, side: number): CFrame
	local origin = arenas[arenaId].origin
	return standCFrame(origin, Config.Layout.ViewingPositions[side] + Vector3.new(0, 1, 0))
end

local function exitCFrame(arenaId: number, side: number): CFrame
	local origin = arenas[arenaId].origin
	return standCFrame(origin, Config.Layout.ExitPositions[side])
end

---------------------------------------------------------------------------
-- Signs and pad labels (what lobby players see)
---------------------------------------------------------------------------

local function refreshArenaVisuals(arenaId: number)
	local arena = arenas[arenaId]
	local state = lobby:GetArena(arenaId)
	local match = matchByArena[arenaId]
	local model = arena.model

	for padIndex, pad in arena.pads do
		local occupant = state.pads[padIndex]
		if state.state == "InMatch" then
			pad.part.Color = PAD_COLORS.Disabled
			pad.label.Text = "In match"
		elseif occupant then
			pad.part.Color = PAD_COLORS.Reserved
			pad.label.Text = if occupant:GetAttribute("LoadoutMessage")
					and occupant:GetAttribute("LoadoutMessage") ~= ""
				then "Complete loadout"
				else occupant.DisplayName
		else
			pad.part.Color = PAD_COLORS.Open
			pad.label.Text = "Open"
		end
		model:SetAttribute(`Pad{padIndex}UserId`, if occupant then occupant.UserId else nil)
		model:SetAttribute(`Pad{padIndex}Name`, if occupant then occupant.DisplayName else nil)
	end

	model:SetAttribute("State", state.state)
	model:SetAttribute("CountdownEndsAt", state.countdownEndsAt)
	model:SetAttribute("PracticeAt", state.practiceAt)

	local text
	if state.state == "Countdown" then
		text = "Starting..."
	elseif state.state == "InMatch" and match then
		local s = match:GetPublicSummary()
		if s.phase == "MatchResult" or s.phase == "Ended" then
			text = `{s.names[1]} {s.score[1]} - {s.score[2]} {s.names[2]}  (finished)`
		else
			text = `{s.names[1]} {s.score[1]} - {s.score[2]} {s.names[2]}  · Round {s.round}`
		end
	elseif state.state == "InMatch" then
		text = "In match"
	elseif state.practiceAt then
		text = "Waiting... a practice bot will join"
	else
		text = "Open: equip 3 balls, then stand on a pad"
	end
	arena.statusLabel.Text = text
	model:SetAttribute("StatusText", text)
end

---------------------------------------------------------------------------
-- Pad occupancy (server-side spatial check)
---------------------------------------------------------------------------

local PAD_HEIGHT_MIN = -1 -- studs relative to the pad's floor point
local PAD_HEIGHT_MAX = 7

local function computePresence()
	local presence = {}
	local layout = Config.Layout
	local r2 = layout.PadRadius * layout.PadRadius
	for _, player in Players:GetPlayers() do
		if matchByPlayer[player] then
			continue
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or not humanoid or humanoid.Health <= 0 then
			continue
		end
		local pos = root.CFrame.Position
		for arenaId, arena in arenas do
			local lp = arena.origin:PointToObjectSpace(pos)
			for padIndex, padPos in layout.PadPositions do
				local dx, dz = lp.X - padPos.X, lp.Z - padPos.Z
				local dy = lp.Y - padPos.Y
				if dx * dx + dz * dz <= r2 and dy >= PAD_HEIGHT_MIN and dy <= PAD_HEIGHT_MAX then
					presence[player] = { arenaId = arenaId, pad = padIndex }
					break
				end
			end
			if presence[player] then
				break
			end
		end
	end
	return presence
end

---------------------------------------------------------------------------
-- Matches
---------------------------------------------------------------------------

local function onMatchEnded(match)
	SimScheduler.Remove(match)
	for side = 1, 2 do
		local player = match.players[side]
		if matchByPlayer[player] == match then
			matchByPlayer[player] = nil
			if typeof(player) == "Instance" then
				player:SetAttribute("LoadoutLocked", false)
				player:SetAttribute("LoadoutMessage", "")
			end
		end
	end
	if matchByArena[match.arenaId] == match then
		matchByArena[match.arenaId] = nil
	end
	lobby:MatchEnded(match.arenaId, match.players)
	refreshArenaVisuals(match.arenaId)
end

---------------------------------------------------------------------------
-- Practice bot (a fake player the server plays for)
---------------------------------------------------------------------------

local function makeBot()
	return { Name = "PracticeBot", DisplayName = "Practice Bot", UserId = 0, IsBot = true }
end

local function isBot(player): boolean
	return type(player) == "table" and player.IsBot == true
end

-- Reacts to the state the match would have sent to a real client.
local function botThink(match, bot, message)
	if type(message) ~= "table" or message.type ~= "State" then
		return
	end
	local key = `{message.matchId}:{message.round}:{message.phase}`
	if bot.lastKey == key then
		return
	end
	bot.lastKey = key
	local practice = Config.Practice
	local delay = practice.ThinkMin + rng:NextNumber() * (practice.ThinkMax - practice.ThinkMin)
	if message.phase == "Selection" and message.offers and #message.offers > 0 then
		local pick = message.offers[rng:NextInteger(1, #message.offers)]
		task.delay(delay, function()
			match:HandleSelect(bot, message.matchId, message.round, pick)
		end)
	elseif message.phase == "Aiming" then
		local starts = Config.Combat.StartPositions
		local me, them = starts[message.mySide], starts[3 - message.mySide]
		local angle = math.atan2(them.y - me.y, them.x - me.x)
		local spread = math.rad(practice.AimSpreadDegrees)
		angle += (rng:NextNumber() * 2 - 1) * spread
		task.delay(math.min(delay, Config.Timing.Aiming - 1), function()
			match:HandleAim(bot, message.matchId, message.round, math.cos(angle), math.sin(angle))
		end)
	end
end

local function getReadyLoadout(player)
	if isBot(player) then
		return table.clone(Config.Inventory.StarterBalls)
	end
	local slots, message = DataService.GetLoadout(player)
	player:SetAttribute("LoadoutMessage", if slots then "" else message)
	return slots
end

local function startMatch(arenaId: number, playerA: Player, playerB: Player)
	local left, right = getReadyLoadout(playerA), getReadyLoadout(playerB)
	if not left or not right then
		lobby:MatchEnded(arenaId, { playerA, playerB })
		return
	end
	local locked = { [playerA] = left, [playerB] = right }
	local match
	match = Match.new(arenaId, playerA, playerB, {
		now = function()
			return Workspace:GetServerTimeNow()
		end,
		rng = Random.new(rng:NextInteger(1, 2147483646)),
		resultId = game:GetService("HttpService"):GenerateGUID(false),
		config = Config,
		abilities = Abilities,
		modules = { CombatSim = CombatSim, Sampling = Sampling, MatchRules = MatchRules },
		getLoadout = function(player)
			return table.clone(locked[player])
		end,
		send = function(player, message)
			if isBot(player) then
				botThink(match, player, message)
			elseif player.Parent == Players then
				Net.MatchState:FireClient(player, message)
			end
			if message and message.type == "State" then
				-- Keep the sign up to date on every phase change
				task.defer(refreshArenaVisuals, arenaId)
			end
		end,
		recordResult = DataService.RecordResult,
		lockPlayer = function(player, side)
			if isBot(player) then
				return
			end
			CharacterLock.Lock(player, viewingCFrame(arenaId, side))
		end,
		unlockPlayer = function(player, side)
			if isBot(player) then
				return
			end
			CharacterLock.Unlock(player, exitCFrame(arenaId, side))
		end,
		onEnded = onMatchEnded,
	})
	matchByArena[arenaId] = match
	matchByPlayer[playerA] = match
	matchByPlayer[playerB] = match
	for _, p in { playerA, playerB } do
		if not isBot(p) then
			p:SetAttribute("LoadoutLocked", true)
		end
	end
	SimScheduler.Add(match)
	local ok, err = pcall(match.Start, match)
	if not ok then
		-- Never leave an arena stuck "in match": give everyone back their controls
		warn(`[ArenaService] arena {arenaId} failed to start a match: {err}`)
		match:End()
	end
	refreshArenaVisuals(arenaId)
end

local function sendSnapshot(match, serverTime: number)
	local sim = match.sim
	if not sim then
		return
	end
	local snap = sim:Snapshot()
	snap.m = match.id
	snap.st = serverTime
	local events = sim:DrainEvents()
	if #events > 0 then
		-- Only what the effects need; keeps the unreliable packet small
		local compact = table.create(#events)
		for i, e in events do
			compact[i] = { e.kind, e.side or 0, e.damage or 0, e.x or 0, e.y or 0 }
		end
		snap.e = compact
	end
	for side = 1, 2 do
		if match.present[side] and not isBot(match.players[side]) then
			Net.Snapshot:FireClient(match.players[side], snap)
		end
	end
end

local function sendLobbySnapshot(match, serverTime: number)
	local sim = match.sim
	if not sim then
		return
	end
	local a, b = sim.balls[1], sim.balls[2]
	Net.LobbySnapshot:FireAllClients({
		match.arenaId,
		match.id,
		serverTime,
		a.x,
		a.y,
		b.x,
		b.y,
		a.health / a.maxHealth,
		b.health / b.maxHealth,
		a.def.id,
		b.def.id,
	})
end

---------------------------------------------------------------------------
-- Client requests
---------------------------------------------------------------------------

local RATE_PER_SECOND = 10
local RATE_BURST = 15

local function allowRequest(player: Player): boolean
	local now = os.clock()
	local bucket = rateLimits[player]
	if not bucket then
		bucket = { tokens = RATE_BURST, last = now }
		rateLimits[player] = bucket
	end
	bucket.tokens = math.min(RATE_BURST, bucket.tokens + (now - bucket.last) * RATE_PER_SECOND)
	bucket.last = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

local function isInteger(v): boolean
	return type(v) == "number" and v == v and v % 1 == 0 and math.abs(v) < 2 ^ 31
end

local function onRequest(player: Player, kind, matchId, round, a, b)
	if not allowRequest(player) then
		return
	end
	if type(kind) ~= "string" or not isInteger(matchId) or not isInteger(round) then
		return
	end
	local match = matchByPlayer[player]
	if not match then
		return
	end
	local ok, reason
	if kind == "Select" then
		ok, reason = match:HandleSelect(player, matchId, round, a)
	elseif kind == "Aim" then
		ok, reason = match:HandleAim(player, matchId, round, a, b)
	else
		return
	end
	if not ok and reason ~= "stale" then
		-- Not an error for the player; useful when testing
		print(`[ArenaService] rejected {kind} from {player.Name}: {reason}`)
	end
end

---------------------------------------------------------------------------
-- Player lifecycle
---------------------------------------------------------------------------

function ArenaService.OnCharacterAdded(player: Player, character: Model)
	local match = matchByPlayer[player]
	if not match then
		return
	end
	-- Wait until the character is in the world and has its parts
	character:WaitForChild("HumanoidRootPart", 5)
	character:WaitForChild("Humanoid", 5)
	task.wait(0.2) -- let Roblox finish placing the new character at a spawn first
	if matchByPlayer[player] == match and player.Character == character then
		match:HandleRespawn(player)
	end
end

-- Must run BEFORE DataService.Release so a forfeit is saved with the leaver's data.
function ArenaService.HandleLeave(player: Player)
	rateLimits[player] = nil
	lobby:RemovePlayer(player)
	local match = matchByPlayer[player]
	if match then
		match:HandlePlayerLeft(player)
		matchByPlayer[player] = nil
	end
	CharacterLock.Forget(player)
	-- Pads/countdowns update on the next lobby tick
end

function ArenaService.GetMatch(player: Player)
	return matchByPlayer[player]
end

function ArenaService.Init()
	arenas = ArenaBuilder.BuildAll(Config)
	lobby = Lobby.new({
		now = function()
			return Workspace:GetServerTimeNow()
		end,
		readyCountdown = Config.Timing.ReadyCountdown,
		canStart = function(player)
			return getReadyLoadout(player) ~= nil
		end,
		practiceWait = Config.Practice.WaitSeconds,
		makeBot = if Config.Practice.Enabled then makeBot else nil,
		arenaCount = Config.Layout.ArenaCount,
		startMatch = startMatch,
		onChanged = function(arenaId)
			refreshArenaVisuals(arenaId)
		end,
	})
	SimScheduler.Init(Config.Combat, {
		sendSnapshot = sendSnapshot,
		sendLobbySnapshot = sendLobbySnapshot,
		lobbyTick = function()
			lobby:Update(computePresence())
		end,
	})
	for arenaId in arenas do
		refreshArenaVisuals(arenaId)
	end
end

function ArenaService.Start()
	Net.Request.OnServerEvent:Connect(onRequest)
	SimScheduler.Start()
end

return ArenaService
