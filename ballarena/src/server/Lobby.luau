--[[
	Lobby: pad reservations and the ready countdown for every arena (no Roblox APIs).

	ArenaService measures, on the server, which players are standing inside which pad
	(by position, not Touched events) and passes that in through Update(). Lobby then:
	  * reserves a free pad for a player standing on it (one reservation per player),
	  * releases it as soon as that player steps off,
	  * starts a ready countdown when both pads of an arena hold two different players,
	  * cancels the countdown if either leaves,
	  * calls deps.startMatch when the countdown completes and marks the arena busy.

	Practice bot: if one player stands alone on an arena's pads for `practiceWait`
	seconds (and deps.makeBot is set), a bot takes the empty side and the match starts.

	deps = { now = () -> number, readyCountdown = number, arenaCount = number,
	         startMatch = (arenaId, playerLeft, playerRight), onChanged = (arenaId),
	         practiceWait = number?, makeBot = (() -> bot)? }
]]

local Lobby = {}
Lobby.__index = Lobby

function Lobby.new(deps)
	local self = setmetatable({}, Lobby)
	self.deps = deps
	self.arenas = {}
	for id = 1, deps.arenaCount do
		self.arenas[id] = {
			id = id,
			state = "Open", -- Open | Countdown | InMatch
			pads = { nil, nil }, -- occupant players
			countdownEndsAt = nil,
			practiceAt = nil, -- when a practice bot will join (one player waiting alone)
		}
	end
	self.reservations = {} -- [player] = { arenaId, pad }
	self.inMatch = {} -- [player] = arenaId
	return self
end

function Lobby:GetArena(id: number)
	return self.arenas[id]
end

function Lobby:IsBusy(player): boolean
	return self.reservations[player] ~= nil or self.inMatch[player] ~= nil
end

function Lobby:_release(player)
	local res = self.reservations[player]
	if not res then
		return
	end
	self.reservations[player] = nil
	local arena = self.arenas[res.arenaId]
	if arena.pads[res.pad] == player then
		arena.pads[res.pad] = nil
	end
	self.deps.onChanged(arena.id)
end

-- presence: { [player] = { arenaId = number, pad = number } } for players inside a pad right now
function Lobby:Update(presence)
	local now = self.deps.now()

	-- 1. Release reservations whose player stepped off their pad
	for player, res in self.reservations do
		local here = presence[player]
		if not here or here.arenaId ~= res.arenaId or here.pad ~= res.pad then
			self:_release(player)
		end
	end

	-- 2. Reserve free pads for players standing on them (if they hold nothing else)
	for player, here in presence do
		if not self:IsBusy(player) then
			local arena = self.arenas[here.arenaId]
			if arena and arena.state ~= "InMatch" and arena.pads[here.pad] == nil then
				arena.pads[here.pad] = player
				self.reservations[player] = { arenaId = here.arenaId, pad = here.pad }
				self.deps.onChanged(arena.id)
			end
		end
	end

	-- 3. Ready countdowns
	for _, arena in self.arenas do
		if arena.state ~= "InMatch" then
			local a, b = arena.pads[1], arena.pads[2]
			local validA = a and (not self.deps.canStart or self.deps.canStart(a))
			local validB = b and (not self.deps.canStart or self.deps.canStart(b))
			local ready = a ~= nil and b ~= nil and a ~= b and validA and validB
			if ready and arena.state == "Open" then
				arena.state = "Countdown"
				arena.countdownEndsAt = now + self.deps.readyCountdown
				arena.practiceAt = nil -- a real opponent arrived
				self.deps.onChanged(arena.id)
			elseif not ready and arena.state == "Countdown" then
				arena.state = "Open"
				arena.countdownEndsAt = nil
				self.deps.onChanged(arena.id)
			elseif ready and arena.state == "Countdown" and now >= arena.countdownEndsAt then
				self:_begin(arena, a, b)
			end
			-- Practice bot for a player waiting alone
			if arena.state == "Open" then
				local alone = ((a ~= nil) ~= (b ~= nil)) and (if a then validA else validB)
				if not alone or not self.deps.makeBot then
					if arena.practiceAt then
						arena.practiceAt = nil
						self.deps.onChanged(arena.id)
					end
				elseif not arena.practiceAt then
					arena.practiceAt = now + (self.deps.practiceWait or 6)
					self.deps.onChanged(arena.id)
				elseif now >= arena.practiceAt then
					local bot = self.deps.makeBot()
					if a then
						self:_begin(arena, a, bot)
					else
						self:_begin(arena, bot, b)
					end
				end
			end
		end
	end
end

function Lobby:_begin(arena, a, b)
	if self.deps.canStart and (not self.deps.canStart(a) or not self.deps.canStart(b)) then
		arena.state = "Open"
		arena.countdownEndsAt = nil
		arena.practiceAt = nil
		self.deps.onChanged(arena.id)
		return
	end
	arena.state = "InMatch"
	arena.countdownEndsAt = nil
	arena.practiceAt = nil
	arena.pads = { nil, nil }
	self.reservations[a] = nil
	self.reservations[b] = nil
	self.inMatch[a] = arena.id
	self.inMatch[b] = arena.id
	self.deps.onChanged(arena.id)
	self.deps.startMatch(arena.id, a, b)
end

-- Player left the game (or must be removed): drop any reservation.
function Lobby:RemovePlayer(player)
	self:_release(player)
	-- Countdown cancellation happens on the next Update (the pad is now empty).
end

-- Called when a match finishes: frees its players and reopens the arena.
function Lobby:MatchEnded(arenaId: number, players)
	local arena = self.arenas[arenaId]
	for _, player in players do
		if self.inMatch[player] == arenaId then
			self.inMatch[player] = nil
		end
	end
	arena.state = "Open"
	arena.pads = { nil, nil }
	arena.countdownEndsAt = nil
	arena.practiceAt = nil
	self.deps.onChanged(arenaId)
end

return Lobby
