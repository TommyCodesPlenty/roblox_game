--[[
	Ability registry: maps a ball's `ability.type` (Config.Balls) to its module.
	To add an ability, create a module next to this file and add one line below.
]]

return table.freeze({
	Gun = require(script.Gun),
})
