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
	Theme = require(script.Theme),
	Sounds = require(script.Sounds),
})
