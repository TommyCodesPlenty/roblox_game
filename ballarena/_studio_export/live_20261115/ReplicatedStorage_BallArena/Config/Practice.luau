--[[
	Practice bot: lets one player test or warm up alone. If a player stands alone on an
	arena's pads for WaitSeconds, a bot takes the other pad. The bot picks a random
	offered ball and aims roughly at you after a short "thinking" pause.
	Set Enabled = false to turn it off.
]]

return table.freeze({
	Enabled = true,
	WaitSeconds = 6,
	ThinkMin = 1, -- seconds before the bot picks / aims
	ThinkMax = 3,
	AimSpreadDegrees = 35, -- random error added to the bot's aim
})
