--[[
	ReelService
	Server side of the reel-in minigame for Rare+ catches: picks the layer's reel pattern, judges the result, handles escapes and the Tension pity stack.

	Design doc sections: Skill and engagement (2. Reel-in); Difficulty table
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the server bootstrap calls
	Init() on every module first, then Start().
]]

local ReelService = {}

-- Set up state here. Do not talk to other modules yet.
function ReelService.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function ReelService.Start() end

return ReelService
