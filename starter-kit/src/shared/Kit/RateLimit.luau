--[[
	RateLimit: token bucket per key (usually a Player). Stops exploiters spamming remotes.
	Pure Luau.

	  local limit = RateLimit.new(5, 10)  -- 5 calls per second, bursts of up to 10
	  if not limit:Allow(player) then return end
]]

local RateLimit = {}
RateLimit.__index = RateLimit

function RateLimit.new(perSecond: number, burst: number?)
	return setmetatable({
		rate = perSecond,
		burst = burst or perSecond,
		buckets = setmetatable({}, { __mode = "k" }), -- forget players who left
	}, RateLimit)
end

function RateLimit.Allow(self, key: any, now: number?): boolean
	now = now or os.clock()
	local b = self.buckets[key]
	if not b then
		b = { tokens = self.burst, at = now }
		self.buckets[key] = b
	end
	b.tokens = math.min(self.burst, b.tokens + (now - b.at) * self.rate)
	b.at = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

return RateLimit
