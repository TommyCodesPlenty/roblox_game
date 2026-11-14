--[[
	DataService
	Loads/saves each player's profile with ProfileStore (session lock). Owns inventory (catchId|size|mutation keys), cash, upgrades, rebirths, index and player settings.

	Design doc sections: Sizes, mutations and luck (Data); Code layout; Decided
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the server bootstrap calls
	Init() on every module first, then Start().
]]

local DataService = {}

-- Set up state here. Do not talk to other modules yet.
function DataService.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function DataService.Start() end

return DataService
