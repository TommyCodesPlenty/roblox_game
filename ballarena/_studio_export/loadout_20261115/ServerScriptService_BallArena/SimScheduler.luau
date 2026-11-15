--[[
	SimScheduler: ONE Heartbeat loop that drives every active match.

	  * Every frame: match:Update(now) (phase timers).
	  * Fixed step (Config.Combat.FixedStep, 60/s): match:FixedStep(dt) for matches in combat.
	    An accumulator keeps the step size constant no matter the frame rate, with a
	    catch-up limit so a lag spike can't freeze the server.
	  * SnapshotRate per second: sends each fighting match's state to its 2 players.
	  * LobbySnapshotRate per second: sends a simplified view of every fight to everyone.
	  * 10 times a second: the lobby/pad tick (provided by ArenaService).

	Matches never share state; the scheduler only calls into them one by one.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SimScheduler = {}

local matches = {} -- [match] = true
local hooks
local combat
local connection: RBXScriptConnection? = nil

-- hooks = { sendSnapshot = (match, serverTime), sendLobbySnapshot = (match, serverTime), lobbyTick = (now) }
function SimScheduler.Init(combatConfig, schedulerHooks)
	combat = combatConfig
	hooks = schedulerHooks
end

function SimScheduler.Add(match)
	matches[match] = true
end

function SimScheduler.Remove(match)
	matches[match] = nil
end

function SimScheduler.Count(): number
	local n = 0
	for _ in matches do
		n += 1
	end
	return n
end

-- One broken match must never stop the loop for the other arenas
local function safeCall(fn, ...)
	local ok = xpcall(fn, function(err)
		warn(`[SimScheduler] {err}\n{debug.traceback()}`)
	end, ...)
	return ok
end

function SimScheduler.Start()
	if connection then
		return
	end
	local accumulator = 0
	local snapshotTimer = 0
	local lobbyTimer = 0
	local padTimer = 0
	local dt = combat.FixedStep
	connection = RunService.Heartbeat:Connect(function(frameDt)
		local now = Workspace:GetServerTimeNow()

		-- Lobby pads: 10 Hz is plenty and cheap
		padTimer += frameDt
		if padTimer >= 0.1 then
			padTimer = 0
			safeCall(hooks.lobbyTick, now)
		end

		-- Phase timers
		for match in matches do
			safeCall(match.Update, match, now)
		end

		-- Fixed-step combat
		accumulator = math.min(accumulator + frameDt, dt * combat.MaxStepsPerFrame)
		while accumulator >= dt do
			accumulator -= dt
			for match in matches do
				if match:IsSimulating() then
					safeCall(match.FixedStep, match, dt)
				end
			end
		end

		-- Replication
		snapshotTimer += frameDt
		if snapshotTimer >= 1 / combat.SnapshotRate then
			snapshotTimer = 0
			for match in matches do
				if match.phase == "Combat" or match.phase == "Launch" then
					safeCall(hooks.sendSnapshot, match, now)
				end
			end
		end
		lobbyTimer += frameDt
		if lobbyTimer >= 1 / combat.LobbySnapshotRate then
			lobbyTimer = 0
			for match in matches do
				if match.phase == "Combat" then
					safeCall(hooks.sendLobbySnapshot, match, now)
				end
			end
		end
	end)
end

return SimScheduler
