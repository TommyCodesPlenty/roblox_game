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
	visual: {
		color: { number }, -- RGB 0-255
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
		visual = {
			color = { 80, 170, 255 },
			material = "SmoothPlastic",
			reflectance = 0,
		},
	},

	Heavy = {
		id = "Heavy",
		displayName = "Heavy",
		description = "Tough metal shell. More health, softer hits.",
		maxHealth = 150,
		impactDamage = 10,
		ability = nil,
		visual = {
			color = { 150, 155, 165 },
			material = "Metal",
			reflectance = 0.35,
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
		visual = {
			color = { 255, 120, 60 },
			material = "SmoothPlastic",
			reflectance = 0,
		},
	},
	Spark = {
		id = "Spark",
		displayName = "Spark",
		description = "Fragile striker. Make the first few impacts count.",
		maxHealth = 75,
		impactDamage = 22,
		visual = {color = {255, 218, 72}, material = "Neon", reflectance = 0},
	},

	Bastion = {
		id = "Bastion",
		displayName = "Bastion",
		description = "A defensive shell built for long fights.",
		maxHealth = 185,
		impactDamage = 8,
		visual = {color = {63, 225, 172}, material = "Metal", reflectance = 0.25},
	},

	Pulse = {
		id = "Pulse",
		displayName = "Pulse",
		description = "A light hybrid with a quick, low-damage pulse and a weak ram.",
		maxHealth = 85,
		impactDamage = 7,
		ability = {
			type = "Gun",
			firstShotDelay = 2,
			interval = 2,
			damage = 3,
			projectileSpeed = 62,
			projectileLifetime = 2,
			projectileRadius = 0.3,
		},
		visual = {color = {200, 105, 255}, material = "SmoothPlastic", reflectance = 0},
	},
}

return Balls
