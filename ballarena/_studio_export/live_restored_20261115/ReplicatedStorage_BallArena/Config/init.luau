--[[
	Config: every number for Ball Arena. Tuning means editing files in this folder only.
	Usage: local Config = require(ReplicatedStorage.BallArena.Config)
]]

return table.freeze({
	Balls = require(script.Balls),
	Combat = require(script.Combat),
	Timing = require(script.Timing),
	Rules = require(script.Rules),
	Inventory = require(script.Inventory),
	Layout = require(script.Layout),
	Practice = require(script.Practice),
	Sides = require(script.Sides),
	Rarity = require(script.Rarity),
	Sounds = require(script.Sounds),
	Theme = require(script.Theme),
})
