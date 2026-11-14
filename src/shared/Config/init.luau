--[[
	Config: the only place game numbers live. Tuning after a playtest means editing
	files in this folder, never the services.
	Usage: local Config = require(ReplicatedStorage.Shared.Config)
]]

return table.freeze({
	Rarities = require(script.Rarities),
	Worlds = require(script.Worlds),
	Catches = require(script.Catches),
	Sizes = require(script.Sizes),
	Mutations = require(script.Mutations),
	Luck = require(script.Luck),
	Upgrades = require(script.Upgrades),
	Events = require(script.Events),
	Products = require(script.Products),
})
