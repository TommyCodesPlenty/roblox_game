--[[
	Every upgrade in the game, in three trees:
	  Cash     (Workshop, reset on rebirth)
	  Stardust (Workshop, Stardust tab, kept on rebirth)
	  Cores    (Core Reactor, kept forever)

	Cost of the next level = Base * Growth^level, times TierJump for every full 10 levels.
	UnlockLayer: the layer you must have unlocked before you can buy it.
	What each level does lives in Shared.Game.Stats; Desc is the text shown in the shop.
]]

export type Upgrade = {
	Id: string,
	Tree: "Cash" | "Stardust" | "Cores",
	Name: string,
	Desc: string,
	Base: number,
	Growth: number,
	TierJump: number?,
	Max: number?,
	UnlockLayer: number?,
	Order: number,
}

local list: { Upgrade } = {
	-- Cash tree
	{
		Id = "Engine",
		Tree = "Cash",
		Name = "Engine",
		Desc = "+11% climb speed",
		Base = 50,
		Growth = 1.16,
		TierJump = 1.6,
		Order = 1,
	},
	{
		Id = "Fuel",
		Tree = "Cash",
		Name = "Fuel Tank",
		Desc = "+0.6 s of fuel",
		Base = 40,
		Growth = 1.2,
		TierJump = 1.6,
		Max = 60,
		Order = 2,
	},
	{
		Id = "Economy",
		Tree = "Cash",
		Name = "Sponsors",
		Desc = "+10% Cash from flights",
		Base = 120,
		Growth = 1.2,
		TierJump = 1.6,
		Order = 3,
	},
	{
		Id = "Hull",
		Tree = "Cash",
		Name = "Hull",
		Desc = "Hits cost less fuel, +13% barrier damage",
		Base = 150,
		Growth = 1.22,
		TierJump = 1.6,
		UnlockLayer = 2,
		Order = 4,
	},
	{
		Id = "Magnet",
		Tree = "Cash",
		Name = "Magnet",
		Desc = "Bigger pickup range",
		Base = 300,
		Growth = 1.3,
		Max = 25,
		UnlockLayer = 2,
		Order = 5,
	},
	{
		Id = "Stabilisers",
		Tree = "Cash",
		Name = "Stabilisers",
		Desc = "Sharper steering, less wind push",
		Base = 20000,
		Growth = 1.35,
		Max = 20,
		UnlockLayer = 3,
		Order = 6,
	},
	{
		Id = "HeatShield",
		Tree = "Cash",
		Name = "Heat Shield",
		Desc = "Lets you hurt the Aurora Serpent",
		Base = 2e8,
		Growth = 1,
		Max = 1,
		UnlockLayer = 5,
		Order = 7,
	},

	-- Stardust tree (Stardust drifts in from the Jet Stream up)
	{
		Id = "Luck",
		Tree = "Stardust",
		Name = "Lucky Stars",
		Desc = "+10% relic luck",
		Base = 10,
		Growth = 1.25,
		Max = 50,
		Order = 1,
	},
	{
		Id = "StardustGain",
		Tree = "Stardust",
		Name = "Dust Collector",
		Desc = "+20% Stardust",
		Base = 15,
		Growth = 1.3,
		Max = 40,
		Order = 2,
	},
	{
		Id = "Breaker",
		Tree = "Stardust",
		Name = "Barrier Breaker",
		Desc = "+10% barrier damage",
		Base = 20,
		Growth = 1.28,
		Max = 50,
		Order = 3,
	},
	{
		Id = "AutoPilot",
		Tree = "Stardust",
		Name = "Auto-Pilot",
		Desc = "Unlocks auto-launch, then +5% auto payout",
		Base = 60,
		Growth = 1.45,
		Max = 9,
		Order = 4,
	},
	{
		Id = "Thrifty",
		Tree = "Stardust",
		Name = "Thrifty Engineers",
		Desc = "Cash upgrades cost 3% less",
		Base = 40,
		Growth = 1.4,
		Max = 15,
		Order = 5,
	},

	-- Core tree (Cores come from rebirth)
	{
		Id = "CoreCash",
		Tree = "Cores",
		Name = "Core Bank",
		Desc = "+30% Cash",
		Base = 1,
		Growth = 1.45,
		Order = 1,
	},
	{
		Id = "CoreThrust",
		Tree = "Cores",
		Name = "Core Thrust",
		Desc = "+8% climb speed",
		Base = 1,
		Growth = 1.5,
		Order = 2,
	},
	{
		Id = "HeadStart",
		Tree = "Cores",
		Name = "Head Start",
		Desc = "Start each run with +5 Engine and Fuel",
		Base = 2,
		Growth = 1.8,
		Max = 6,
		Order = 3,
	},
	{
		Id = "CoreLuck",
		Tree = "Cores",
		Name = "Core Luck",
		Desc = "+20% relic luck, +15% Stardust",
		Base = 2,
		Growth = 1.6,
		Order = 4,
	},
	{
		Id = "CoreRam",
		Tree = "Cores",
		Name = "Core Battering Ram",
		Desc = "+25% barrier damage",
		Base = 1,
		Growth = 1.5,
		Order = 5,
	},
	{
		Id = "AutoBoost",
		Tree = "Cores",
		Name = "Core Auto-Pilot",
		Desc = "+10% auto-launch payout",
		Base = 3,
		Growth = 1.8,
		Max = 4,
		Order = 6,
	},
}

local Upgrades = {}
Upgrades.List = list
Upgrades.ById = {} :: { [string]: Upgrade }
Upgrades.ByTree = { Cash = {}, Stardust = {}, Cores = {} } :: { [string]: { Upgrade } }

for _, upgrade in list do
	Upgrades.ById[upgrade.Id] = upgrade
	table.insert(Upgrades.ByTree[upgrade.Tree], upgrade)
end
for _, tree in Upgrades.ByTree do
	table.sort(tree, function(a, b)
		return a.Order < b.Order
	end)
end

-- Price of the next level (level = the level you have now). discount: 0..1 multiplier.
function Upgrades.Cost(upgrade: Upgrade, level: number, discount: number?): number
	local cost = upgrade.Base * upgrade.Growth ^ level
	if upgrade.TierJump then
		cost *= upgrade.TierJump ^ (level // 10)
	end
	if upgrade.Tree ~= "Cores" then
		cost *= discount or 1
	end
	return math.ceil(cost)
end

return Upgrades
