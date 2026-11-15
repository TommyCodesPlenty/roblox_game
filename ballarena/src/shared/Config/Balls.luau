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
	rarity: "Common" | "Rare" | "Epic" | "Legendary" | "Mythic",
	id: string,
	displayName: string,
	freeClaim: boolean?,
	description: string,
	maxHealth: number,
	impactDamage: number, -- damage dealt to the opponent once per collision encounter
	ability: AbilityDef?,
	visual: {
		color: { number }, -- RGB 0-255
		material: string, -- name of an Enum.Material (the cartoon style uses SmoothPlastic)
		reflectance: number,
	},
}

local Balls: { [string]: BallDef } = {
	Default = {
		id = "Default",
		rarity = "Common",
		displayName = "Default",
		description = "All-rounder. Hits hard on impact.",
		maxHealth = 118,
		impactDamage = 15.5,
		ability = nil,
		visual = {
			color = { 80, 170, 255 },
			material = "SmoothPlastic",
			reflectance = 0,
		},
	},

	Heavy = {
		id = "Heavy",
		rarity = "Common",
		displayName = "Heavy",
		description = "Tough metal shell. More health, softer hits.",
		maxHealth = 165,
		impactDamage = 11.2,
		ability = nil,
		visual = {
			color = { 150, 155, 165 },
			material = "SmoothPlastic",
			reflectance = 0.35,
		},
	},

	Gun = {
		id = "Gun",
		rarity = "Rare",
		displayName = "Gun Ball",
		description = "Straight shots aimed at the opponent.",
		maxHealth = 90,
		impactDamage = 0,
		ability = {
			type = "Gun",
			firstShotDelay = 1.1, -- seconds after combat starts
			interval = 1.1, -- seconds between shots
			damage = 9.5,
			projectileSpeed = 80, -- studs per second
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
		rarity = "Rare",
		displayName = "Spark",
		description = "Fragile striker. Make the first few impacts count.",
		maxHealth = 88,
		impactDamage = 20,
		visual = { color = { 255, 218, 72 }, material = "SmoothPlastic", reflectance = 0 },
	},

	Bastion = {
		id = "Bastion",
		rarity = "Epic",
		displayName = "Bastion",
		description = "A defensive shell built for long fights.",
		maxHealth = 182,
		impactDamage = 10,
		visual = { color = { 63, 225, 172 }, material = "SmoothPlastic", reflectance = 0.25 },
	},

	Pulse = {
		id = "Pulse",
		rarity = "Common",
		displayName = "Pulse",
		description = "A sturdy hybrid: a solid ram plus a steady, light pulse shot.",
		maxHealth = 118,
		impactDamage = 10.2,
		ability = {
			type = "Gun",
			firstShotDelay = 2,
			interval = 2,
			damage = 5,
			projectileSpeed = 62,
			projectileLifetime = 2,
			projectileRadius = 0.3,
		},
		visual = { color = { 200, 105, 255 }, material = "SmoothPlastic", reflectance = 0 },
	},

	Ricochet = {
		id = "Ricochet",
		displayName = "Ricochet",
		rarity = "Common",
		description = "A light striker that trades health for heavier impacts.",
		maxHealth = 100,
		impactDamage = 18,
		visual = { color = { 65, 215, 210 }, material = "SmoothPlastic", reflectance = 0 },
	},

	Ember = {
		id = "Ember",
		displayName = "Ember",
		rarity = "Rare",
		description = "Pelts opponents with fast embers while dealing light impact damage.",
		maxHealth = 100,
		impactDamage = 5,
		ability = {
			type = "Gun",
			firstShotDelay = 1,
			interval = 1.25,
			damage = 7,
			projectileSpeed = 75,
			projectileLifetime = 3,
			projectileRadius = 0.38,
		},
		visual = { color = { 255, 105, 52 }, material = "SmoothPlastic", reflectance = 0 },
	},

	Bankshot = {
		id = "Bankshot",
		displayName = "Bankshot",
		rarity = "Epic",
		description = "Fires heavy shots that can bounce off a wall and hit from behind.",
		maxHealth = 95,
		impactDamage = 3,
		ability = {
			type = "CR6",
			damage = 12,
			interval = 1.55,
			projectileSpeed = 72,
			projectileLifetime = 6,
			projectileRadius = 0.55,
		},
		visual = { color = { 145, 93, 245 }, material = "SmoothPlastic", reflectance = 0.22 },
	},

	Rift = {
		id = "Rift",
		displayName = "Rift",
		rarity = "Legendary",
		description = "Cross the arena to create long-lasting damage zones that stack.",
		maxHealth = 110,
		impactDamage = 4,
		ability = { type = "Zone", dps = 7.6, tick = 0.25, minThickness = 3, duration = 18 },
		visual = { color = { 255, 187, 57 }, material = "SmoothPlastic", reflectance = 0 },
	},

	Supernova = {
		id = "Supernova",
		displayName = "Supernova",
		rarity = "Mythic",
		description = "Unleashes a five-shot fan that can catch dodges and hits hard at close range.",
		maxHealth = 100,
		impactDamage = 4,
		ability = {
			type = "Gun",
			firstShotDelay = 1.3,
			interval = 1.7,
			damage = 3.2,
			projectileSpeed = 85,
			projectileLifetime = 3,
			projectileRadius = 0.42,
			projectileCount = 5,
			spreadDegrees = 40,
		},
		visual = { color = { 255, 77, 178 }, material = "SmoothPlastic", reflectance = 0 },
	},
}

Balls.Verity = {
	id = "Verity",
	rarity = "Epic",
	displayName = "Verity Ball",
	description = "Taking damage can awaken a stronger face.",
	maxHealth = 110,
	impactDamage = 6,
	ability = { type = "Verity", chance = 0.25, phases = { 8.5, 14, 30 } },
	visual = { color = { 255, 221, 15 }, material = "SmoothPlastic", reflectance = 0 },
	freeClaim = true,
}
Balls.Zone = {
	id = "Zone",
	rarity = "Epic",
	displayName = "Zone Ball",
	description = "Opposite wall contacts create stacking damage zones.",
	maxHealth = 115,
	impactDamage = 0,
	ability = { type = "Zone", dps = 8.5, tick = 0.25, minThickness = 2, duration = 16 },
	visual = { color = { 111, 85, 245 }, material = "SmoothPlastic", reflectance = 0 },
	freeClaim = true,
}
Balls.CR6 = {
	id = "CR6",
	rarity = "Rare",
	displayName = "CR6 Ball",
	description = "Kicks straight footballs that bounce once.",
	maxHealth = 95,
	impactDamage = 0,
	ability = {
		type = "CR6",
		damage = 13.5,
		interval = 1.45,
		projectileSpeed = 65,
		projectileLifetime = 6,
		projectileRadius = 0.6,
	},
	visual = { color = { 235, 240, 248 }, material = "SmoothPlastic", reflectance = 0 },
	freeClaim = true,
}
Balls.Tung = {
	id = "Tung",
	rarity = "Rare",
	displayName = "Tung Tung Tung Sahur",
	description = "A wooden bat sweeps toward the opponent.",
	maxHealth = 105,
	impactDamage = 0,
	ability = {
		type = "Bat",
		damage = 14,
		length = 6,
		arc = 120,
		cycle = 1.2,
		cooldown = 0.95,
		radius = 0.5,
		pivotOffset = 3,
		turnSpeed = 4,
	},
	visual = { color = { 166, 101, 43 }, material = "SmoothPlastic", reflectance = 0 },
	freeClaim = true,
}

Balls.SixSeven = {
	id = "SixSeven",
	displayName = "67 Ball",
	rarity = "Legendary",
	description = "Alternates visible 6s and 7s. Each shot has a 1% chance to become a golden 67 dealing 67 damage.",
	maxHealth = 106,
	impactDamage = 4,
	ability = {
		type = "Gun",
		firstShotDelay = 1.2,
		interval = 1.2,
		damage = 7.2,
		projectileSpeed = 58,
		projectileLifetime = 3,
		projectileRadius = 0.65,
		projectileTexts = { "6", "7" },
		criticalChance = 0.01,
		criticalText = "67",
		criticalDamage = 67,
		criticalRadius = 1,
	},
	visual = { color = { 72, 182, 255 }, material = "SmoothPlastic", reflectance = 0.1 },
}
Balls.Doge = {
	id = "Doge",
	displayName = "Much Wow",
	rarity = "Epic",
	description = "Such aim. Much wow. Fires a three-shot WOW fan.",
	maxHealth = 100,
	impactDamage = 3,
	ability = {
		type = "Gun",
		firstShotDelay = 1.5,
		interval = 1.5,
		damage = 4.4,
		projectileSpeed = 60,
		projectileLifetime = 3,
		projectileRadius = 0.55,
		projectileCount = 3,
		spreadDegrees = 30,
		projectileTexts = { "WOW" },
	},
	visual = { color = { 214, 163, 77 }, material = "SmoothPlastic", reflectance = 0 },
}
Balls.Troll = {
	id = "Troll",
	displayName = "Troll Ball",
	rarity = "Rare",
	description = "A smug trickster. LOL shots bounce twice to catch opponents from awkward angles.",
	maxHealth = 105,
	impactDamage = 2,
	ability = {
		type = "Gun",
		firstShotDelay = 1.6,
		interval = 1.6,
		damage = 10.5,
		projectileSpeed = 48,
		projectileLifetime = 5,
		projectileRadius = 0.6,
		projectileTexts = { "LOL" },
		projectileBounces = 2,
	},
	visual = { color = { 230, 235, 242 }, material = "SmoothPlastic", reflectance = 0 },
}

return Balls
