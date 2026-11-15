--[[
	Match: one 1v1 match in one arena, as a state machine. Each arena gets its own
	Match object, so 10 matches run side by side without sharing any state.

	Phases (per round):
	  Selection -> Aiming -> Launch -> Combat -> RoundResult -> (next round | MatchResult) -> Ended

	The server decides everything here: which cards are offered, what was picked, the
	launch direction, the fight and the result. Clients only send "I pick X" and
	"I aim at (x, y)"; every request is checked against this match's id, round, phase
	and the cards offered to that player, and repeats are rejected.

	No Roblox APIs are used directly. Everything that touches the game (sending
	messages, freezing characters, saving results) comes in through `deps`, which is
	also how the tests in ballarena/tests drive it with fake players and a fake clock.

	deps = {
		now = () -> number,                    -- server time (seconds)
		rng = Random,                          -- :NextInteger / :NextNumber
		config = Config,
		abilities = AbilityRegistry,
		modules = { CombatSim, Sampling, MatchRules },
		getLoadout = (player) -> { string }, -- validated at lock
		send = (player, message),              -- reliable, private to that player
		recordResult = (player, "win" | "loss" | "draw", reason, resultId) -> coins earned,
		resultId = unique id for this match's result (so it is paid once),
		lockPlayer = (player, side, arenaId),  -- freeze at the viewing spot
		unlockPlayer = (player, side, arenaId),-- restore controls, move outside the pads
		onEnded = (match),                     -- arena reopens
	}
]]

local Match = {}
Match.__index = Match

local nextMatchId = 0

local PHASE_ORDER = { "Selection", "Aiming", "Launch", "Combat", "RoundResult", "MatchResult", "Ended" }
Match.Phases = table.freeze(PHASE_ORDER)

function Match.new(arenaId: number, playerA, playerB, deps)
	nextMatchId += 1
	local self = setmetatable({}, Match)
	self.id = nextMatchId
	self.arenaId = arenaId
	self.deps = deps
	self.config = deps.config
	self.players = { playerA, playerB }
	self.present = { true, true }
	self.phase = "Starting"
	self.phaseEndsAt = 0
	self.round = 0
	self.roundsPlayed = 0
	self.score = { 0, 0 }
	self.offers = { {}, {} }
	self.loadouts = {}
	for side = 1, 2 do
		local slots = deps.getLoadout(self.players[side])
		assert(type(slots) == "table" and #slots == 3, "A complete loadout is required at match lock")
		local seen = {}
		for _, id in slots do
			assert(type(id) == "string" and deps.config.Balls[id] and not seen[id], "Invalid match loadout")
			seen[id] = true
		end
		self.loadouts[side] = table.freeze(table.clone(slots))
	end
	self.selections = { nil, nil }
	self.aims = { nil, nil }
	self.aimConfirmed = { false, false }
	self.sim = nil
	self.lastRound = nil -- { outcome, reason, health = {h1, h2}, maxHealth = {...} }
	self.result = nil -- { outcome, reason }
	self.started = false
	self.resultId = deps.resultId or tostring(self.id)
	self.recorded = false
	self.ended = false
	return self
end

function Match:SideOf(player): number?
	if self.players[1] == player then
		return 1
	elseif self.players[2] == player then
		return 2
	end
	return nil
end

function Match:Start()
	if self.started or self.starting or self.ended then
		return
	end
	self.starting = true
	for side = 1, 2 do
		self.deps.lockPlayer(self.players[side], side, self.arenaId)
		if self.ended then
			return
		end
	end
	self.started = true
	self.starting = false
	self:_enterSelection()
end

---------------------------------------------------------------------------
-- Messages
---------------------------------------------------------------------------

function Match:_ballIds()
	if not self.selections[1] or not self.selections[2] then
		return nil
	end
	if self.phase == "Selection" or self.phase == "Starting" then
		return nil -- secret until both have locked in
	end
	return { self.selections[1], self.selections[2] }
end

-- Full public state for one player (their own private offers/choice/aim included).
function Match:GetStateFor(player)
	local side = self:SideOf(player)
	if not side then
		return nil
	end
	local p1, p2 = self.players[1], self.players[2]
	local state = {
		type = "State",
		matchId = self.id,
		arenaId = self.arenaId,
		phase = self.phase,
		round = self.round,
		endsAt = self.phaseEndsAt,
		score = { self.score[1], self.score[2] },
		mySide = side,
		names = { p1.DisplayName or p1.Name, p2.DisplayName or p2.Name },
		userIds = { p1.UserId, p2.UserId },
		balls = self:_ballIds(),
		lockedIn = { self.selections[1] ~= nil, self.selections[2] ~= nil },
		aimConfirmed = { self.aimConfirmed[1], self.aimConfirmed[2] },
	}
	if self.phase == "Selection" then
		state.offers = table.clone(self.offers[side])
		state.myChoice = self.selections[side]
	end
	if self.phase == "Aiming" then
		local aim = self.aims[side]
		state.myAim = { aim.x, aim.y } -- private: only ever sent to its owner
	end
	if self.lastRound and (self.phase == "RoundResult" or self.phase == "MatchResult") then
		state.roundResult = table.clone(self.lastRound)
	end
	if self.result then
		state.matchResult = table.clone(self.result)
	end
	return state
end

function Match:_broadcastState()
	for side = 1, 2 do
		if self.present[side] then
			local player = self.players[side]
			self.deps.send(player, self:GetStateFor(player))
		end
	end
end

-- Public summary for the arena sign / lobby (no secrets).
function Match:GetPublicSummary()
	local p1, p2 = self.players[1], self.players[2]
	return {
		phase = self.phase,
		round = self.round,
		score = { self.score[1], self.score[2] },
		names = { p1.DisplayName or p1.Name, p2.DisplayName or p2.Name },
		result = self.result,
	}
end

---------------------------------------------------------------------------
-- Phases
---------------------------------------------------------------------------

function Match:_setPhase(phase: string, duration: number)
	self.phase = phase
	self.phaseEndsAt = self.deps.now() + duration
end

function Match:_enterSelection()
	local cfg = self.config
	local Sampling = self.deps.modules.Sampling
	self.round += 1
	self.selections = { nil, nil }
	self.aims = { nil, nil }
	self.aimConfirmed = { false, false }
	self.sim = nil
	self.lastRound = nil
	for side = 1, 2 do
		self.offers[side] = table.clone(self.loadouts[side])
	end
	self:_setPhase("Selection", cfg.Timing.Selection)
	self:_broadcastState()
end

function Match:_finishSelection()
	local Sampling = self.deps.modules.Sampling
	for side = 1, 2 do
		if not self.selections[side] then
			-- Timed out: pick randomly from what was offered
			self.selections[side] = Sampling.Pick(self.offers[side], self.deps.rng)
		end
	end
	self:_enterAiming()
end

function Match:_defaultAim(side: number)
	local starts = self.config.Combat.StartPositions
	local me, them = starts[side], starts[3 - side]
	local dx, dy = them.x - me.x, them.y - me.y
	local m = math.sqrt(dx * dx + dy * dy)
	if m < 1e-6 then
		return { x = side == 1 and 1 or -1, y = 0 }
	end
	return { x = dx / m, y = dy / m }
end

function Match:_enterAiming()
	for side = 1, 2 do
		self.aims[side] = self:_defaultAim(side)
		self.aimConfirmed[side] = false
	end
	self:_setPhase("Aiming", self.config.Timing.Aiming)
	self:_broadcastState()
end

function Match:_enterLaunch()
	local cfg = self.config
	local CombatSim = self.deps.modules.CombatSim
	-- Unconfirmed aims keep the default (towards the opponent's start)
	self.sim = CombatSim.new({
		combat = cfg.Combat,
		rng = self.deps.rng,
		abilities = self.deps.abilities,
		balls = {
			{ def = cfg.Balls[self.selections[1]], dirX = self.aims[1].x, dirY = self.aims[1].y },
			{ def = cfg.Balls[self.selections[2]], dirX = self.aims[2].x, dirY = self.aims[2].y },
		},
	})
	self:_setPhase("Launch", cfg.Timing.LaunchCountdown)
	self:_broadcastState()
end

function Match:_enterCombat()
	self:_setPhase("Combat", self.config.Timing.Combat)
	self:_broadcastState()
end

function Match:_enterRoundResult()
	local sim = self.sim
	local MatchRules = self.deps.modules.MatchRules
	self.roundsPlayed += 1
	MatchRules.ApplyRound(self.score, sim.outcome)
	self.lastRound = {
		round = self.round,
		outcome = sim.outcome,
		reason = sim.reason,
		health = { sim.balls[1].health, sim.balls[2].health },
		maxHealth = { sim.balls[1].maxHealth, sim.balls[2].maxHealth },
	}
	self:_setPhase("RoundResult", self.config.Timing.RoundResult)
	self:_broadcastState()
end

function Match:_afterRoundResult()
	local MatchRules = self.deps.modules.MatchRules
	local over, outcome = MatchRules.CheckMatchEnd(self.score, self.roundsPlayed, self.config.Rules)
	if over then
		self:_finishMatch(outcome, "rounds")
	else
		self:_enterSelection()
	end
end

-- Records the result exactly once and shows the match result screen.
function Match:_finishMatch(outcome, reason: string)
	-- A match that never started (a player left during setup) pays nothing.
	if not self.started then
		self:End()
		return
	end
	if self.recorded then
		return
	end
	self.recorded = true
	self.sim = nil
	self.result =
		{ outcome = outcome, reason = reason, score = { self.score[1], self.score[2] }, coins = { 0, 0 } }
	for side = 1, 2 do
		local verdict
		if outcome == "draw" then
			verdict = "draw"
		elseif outcome == side then
			verdict = "win"
		else
			verdict = "loss"
		end
		-- Recorded even for a player who just left (their data is saved after this runs)
		self.result.coins[side] = self.deps.recordResult(self.players[side], verdict, reason, self.resultId)
			or 0
	end
	if not self.present[1] and not self.present[2] then
		self:End()
		return
	end
	self:_setPhase("MatchResult", self.config.Timing.MatchResult)
	self:_broadcastState()
end

-- Cleans up and hands the arena back. Safe to call more than once.
function Match:End()
	if self.ended then
		return
	end
	self.ended = true
	self.phase = "Ended"
	self.sim = nil
	for side = 1, 2 do
		if self.present[side] then
			local player = self.players[side]
			self.deps.unlockPlayer(player, side, self.arenaId)
			self.deps.send(player, { type = "MatchEnded", matchId = self.id, arenaId = self.arenaId })
		end
	end
	self.deps.onEnded(self)
end

---------------------------------------------------------------------------
-- Ticking (called by the shared scheduler)
---------------------------------------------------------------------------

-- Called every frame: moves to the next phase when its timer runs out.
function Match:Update(now: number)
	if self.ended then
		return
	end
	local phase = self.phase
	if phase == "Combat" then
		return -- combat ends from FixedStep (knockout or sim time limit)
	end
	if now < self.phaseEndsAt then
		return
	end
	if phase == "Selection" then
		self:_finishSelection()
	elseif phase == "Aiming" then
		self:_enterLaunch()
	elseif phase == "Launch" then
		self:_enterCombat()
	elseif phase == "RoundResult" then
		self:_afterRoundResult()
	elseif phase == "MatchResult" then
		self:End()
	end
end

-- Called at the fixed simulation rate while this match is in combat.
function Match:FixedStep(dt: number)
	if self.phase ~= "Combat" or not self.sim then
		return
	end
	local sim = self.sim
	sim:Step(dt)
	if not sim.finished and sim.time >= self.config.Timing.Combat - 1e-9 then
		sim:ResolveTimeout()
	end
	if sim.finished then
		self:_enterRoundResult()
	end
end

function Match:IsSimulating(): boolean
	return self.phase == "Combat" and self.sim ~= nil
end

---------------------------------------------------------------------------
-- Player input (already rate-limited and type-checked by ArenaService)
---------------------------------------------------------------------------

local function isFiniteNumber(v): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Returns (ok, reason)
function Match:HandleSelect(player, matchId, round, ballId)
	local side = self:SideOf(player)
	if not side or not self.present[side] then
		return false, "not in match"
	end
	if matchId ~= self.id or round ~= self.round then
		return false, "stale"
	end
	if self.phase ~= "Selection" then
		return false, "wrong phase"
	end
	if self.selections[side] ~= nil then
		return false, "already locked"
	end
	if type(ballId) ~= "string" or not table.find(self.offers[side], ballId) then
		return false, "not offered"
	end
	self.selections[side] = ballId
	if self.selections[1] and self.selections[2] then
		self:_enterAiming() -- both locked: skip the rest of the timer
	else
		self:_broadcastState() -- the other player sees "opponent locked in" (not what)
	end
	return true, nil
end

function Match:HandleAim(player, matchId, round, x, y)
	local side = self:SideOf(player)
	if not side or not self.present[side] then
		return false, "not in match"
	end
	if matchId ~= self.id or round ~= self.round then
		return false, "stale"
	end
	if self.phase ~= "Aiming" then
		return false, "wrong phase"
	end
	if self.aimConfirmed[side] then
		return false, "already confirmed"
	end
	if not isFiniteNumber(x) or not isFiniteNumber(y) or math.abs(x) > 1e4 or math.abs(y) > 1e4 then
		return false, "bad direction"
	end
	local m = math.sqrt(x * x + y * y)
	if m < 1e-3 then
		return false, "bad direction"
	end
	self.aims[side] = { x = x / m, y = y / m }
	self.aimConfirmed[side] = true
	if self.aimConfirmed[1] and self.aimConfirmed[2] then
		self:_enterLaunch()
	else
		self:_broadcastState()
	end
	return true, nil
end

-- Character respawned mid-match: freeze it again and resend the state.
function Match:HandleRespawn(player)
	local side = self:SideOf(player)
	if not side or not self.present[side] or self.ended then
		return
	end
	self.deps.lockPlayer(player, side, self.arenaId)
	self.deps.send(player, self:GetStateFor(player))
end

-- Disconnect (or any other forced exit) = forfeit, in every phase.
function Match:HandlePlayerLeft(player)
	local side = self:SideOf(player)
	if not side or not self.present[side] then
		return
	end
	self.present[side] = false
	if self.ended then
		return
	end
	if self.recorded then
		-- Result already saved; if nobody is left, finish now
		if not self.present[1] and not self.present[2] then
			self:End()
		end
		return
	end
	self:_finishMatch(3 - side, "forfeit")
end

return Match
