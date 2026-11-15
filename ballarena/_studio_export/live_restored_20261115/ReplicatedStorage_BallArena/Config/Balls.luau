--[[
	Ball definitions. Every ball the game knows about lives here.

	To change a stat: edit the number below, save, and replay. Nothing else to touch.
	To add a ball: copy a block, give it a new unique `id`, and add the id to a
	player's inventory (see Config.Inventory.StarterBalls). If it needs a special
	power, write an ability module in Shared/Sim/Abilities and set `ability.type`.

	Shared physics (radius, speed, bounce) is the same for every ball and lives in
	Config.Combat, so balls only differ in health, damage, ability and looks.
]]

export type AbilityDef = {
	type: string,
	[string]: any,
}

export type BallDef = {
	id: string,
	displayName: string,
	description: string,
	maxHealth: number,
	impactDamage: number, -- damage dealt to the opponent once per collision encounter
	ability: AbilityDef?,
	rarity: string, -- a key of Config.Rarity (looks only: cards and effects)
	visual: {
		style: string, -- which model BallModels builds: "Core", "Armor" or "Reactor"
		color: { number }, -- shell colour, RGB 0-255
		accent: { number }, -- glow colour: stripes, trail, sparks
		material: string, -- name of an Enum.Material, e.g. "Metal"
		reflectance: number,
	},
}

local Balls: { [string]: BallDef } = {
	Default = {
		id = "Default",
		displayName = "Default",
		description = "All-rounder. Hits hard on impact.",
		maxHealth = 100,
		impactDamage = 15,
		ability = nil,
		rarity = "Common",
		visual = {
			style = "Core",
			color = { 22, 44, 110 },
			accent = { 25, 224, 255 },
			material = "SmoothPlastic",
			reflectance = 0.1,
		},
	},

	Heavy = {
		id = "Heavy",
		displayName = "Heavy",
		description = "Tough metal shell. More health, softer hits.",
		maxHealth = 150,
		impactDamage = 10,
		ability = nil,
		rarity = "Rare",
		visual = {
			style = "Armor",
			color = { 58, 62, 82 },
			accent = { 150, 110, 255 },
			material = "Metal",
			reflectance = 0.3,
		},
	},

	Gun = {
		id = "Gun",
		displayName = "Gun Ball",
		description = "No ramming damage. Shoots at the opponent every 3 s.",
		maxHealth = 100,
		impactDamage = 0,
		ability = {
			type = "Gun",
			firstShotDelay = 3, -- seconds after combat starts
			interval = 3, -- seconds between shots
			damage = 5,
			projectileSpeed = 55, -- studs per second
			projectileLifetime = 3, -- seconds
			projectileRadius = 0.4, -- studs
		},
		rarity = "Epic",
		visual = {
			style = "Reactor",
			color = { 44, 24, 56 },
			accent = { 255, 62, 165 },
			material = "SmoothPlastic",
			reflectance = 0.15,
		},
	},
}

return Balls
