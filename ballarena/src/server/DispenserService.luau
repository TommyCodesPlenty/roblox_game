-- One grant per monotonic client request number. Old requests never reroll.
local S = {}
S.__index = S
function S.new(deps)
	return setmetatable({ deps = deps, players = {} }, S)
end
function S:Forget(player)
	self.players[player] = nil
end
function S:Request(player, sequence, poolId)
	poolId = poolId or "Normal"
	if type(sequence) ~= "number" or sequence % 1 ~= 0 or sequence < 1 or sequence > 2147483647 then
		return nil, "Invalid dispense request."
	end
	local s = self.players[player]
	if not s then
		s = { sequence = 0, busy = false }
		self.players[player] = s
	end
	if sequence == s.sequence then
		if s.busy then
			return nil, "A dispense request is already in progress."
		end
		return s.id, s.response
	end
	if sequence < s.sequence then
		return nil, "This dispense request has already finished."
	end
	if sequence ~= s.sequence + 1 then
		return nil, "Please wait for the current dispense request."
	end
	if s.busy then
		return nil, "A dispense request is already in progress."
	end
	s.sequence = sequence
	s.busy = true
	local ok, id, response = pcall(function()
		local allowed, message = self.deps.canDispense(player, poolId)
		if not allowed then
			return nil, message
		end
		local reward, err = self.deps.roll(player, poolId)
		if not reward then
			return nil, err
		end
		return reward,
			{
				id = reward,
				pool = poolId,
				sequence = sequence,
				count = self.deps.count(player, reward),
				saved = self.deps.saved(player),
			}
	end)
	if not ok then
		id = nil
		response = "The dispenser is unavailable. Please check your inventory before trying again."
	end
	s.id = id
	s.response = response
	s.busy = false
	return id, response
end
return S
