--[[
	Dispenser: a ball dispenser stall, a big toy capsule machine. A coloured cabinet, a
	clear globe full of capsules (one per ball you can win, in that ball's colour), a
	sign with the price and a console you walk up to. One is built per pool in
	Economy.Pools (Normal and Brainrot).

	Names other scripts rely on (do not rename):
	  The model is named after its pool and has the attribute PoolId.
	  Its PrimaryPart ("Console") holds the "OpenBallDispenser" prompt (attribute PoolId).
	  The console faces +Z; "Go to dispenser" puts the player 6 studs in front of it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("BallArena")
local Economy = require(Shared.Economy)
local Config = require(Shared.Config)
local Build = require(script.Parent.Build)

local Dispenser = {}

local WHITE = Color3.new(1, 1, 1)

local LOOKS = {
	Normal = {
		cabinet = "Red",
		platform = "Purple",
		console = "Blue",
		flag = "Green",
		title = "BALL DISPENSER",
	},
	Brainrot = {
		cabinet = "Purple",
		platform = "Pink",
		console = "Orange",
		flag = "Pink",
		title = "BRAINROT DISPENSER",
	},
}

function Dispenser.PriceText(poolId: string?): string
	local cost = Economy.GetCost(poolId)
	return if cost == 0 then "FREE!" else `{cost} COINS`
end

function Dispenser.Build(parent: Instance, poolId: string?, position: Vector3?)
	local pool = poolId or "Normal"
	local definition = Economy.Pools[pool]
	local look = LOOKS[pool] or LOOKS.Normal
	local model = Instance.new("Model")
	model.Name = pool
	model:SetAttribute("PoolId", pool)
	model.Parent = parent
	local origin = position or Vector3.new(if pool == "Brainrot" then -36 else 36, 0, -11)
	local red = Build.color(look.cabinet)
	local yellow = Build.color("Yellow")

	local function at(x: number, y: number, z: number): Vector3
		return origin + Vector3.new(x, y, z)
	end

	Build.disc(
		model,
		"Platform",
		20,
		0.5,
		at(0, 0.25, 1),
		Build.color(look.platform):Lerp(WHITE, 0.35),
		{ CastShadow = false }
	)
	Build.disc(
		model,
		"PlatformRim",
		22,
		0.3,
		at(0, 0.15, 1),
		WHITE,
		{ CanCollide = false, CastShadow = false }
	)
	Build.part(model, "Cabinet", Vector3.new(9, 5, 6), at(0, 3, 0), red)
	Build.deco(model, "CabinetBand", Vector3.new(9.4, 0.8, 6.4), at(0, 5.4, 0), yellow)
	Build.deco(model, "CabinetFoot", Vector3.new(9.6, 0.7, 6.6), at(0, 0.85, 0), WHITE)

	-- The globe and its capsules
	Build.ball(
		model,
		"CapsuleChamber",
		9.5,
		at(0, 10, 0),
		Build.color("Blue"):Lerp(WHITE, 0.6),
		{ Transparency = 0.6 }
	)
	local ids = Economy.GetPool(Config.Balls, pool)
	for i, id in ids do
		local angle = (i - 1) / #ids * math.pi * 2
		local ring = if #ids <= 4 then 1.8 elseif i % 2 == 0 then 2.6 else 1.5
		local y = 8.3 + (i % 3) * 1.25
		Build.ball(
			model,
			id,
			1.7,
			at(math.cos(angle) * ring, y, math.sin(angle) * ring),
			Build.rgb(Config.Balls[id].visual.color)
		)
	end
	Build.disc(model, "GlobeCap", 4, 1, at(0, 15, 0), red, { CanCollide = false, CastShadow = false })
	Build.ball(model, "GlobeKnob", 2, at(0, 16, 0), yellow)

	-- Chute and handle
	Build.deco(model, "Chute", Vector3.new(3, 1.6, 0.5), at(-2.4, 1.9, 3.1), Build.Outline)
	Build.deco(model, "ChuteFlap", Vector3.new(3.4, 0.4, 0.7), at(-2.4, 2.9, 3.2), WHITE)
	Build.disc(
		model,
		"Handle",
		2,
		0.6,
		CFrame.new(at(2.6, 2.2, 3.2)) * CFrame.Angles(math.pi / 2, 0, 0),
		yellow,
		{ CanCollide = false, CastShadow = false }
	)
	Build.deco(model, "HandleBar", Vector3.new(2.4, 0.5, 0.5), at(2.6, 2.2, 3.6), WHITE)

	-- Console: the sign you walk up to
	local console = Build.part(
		model,
		"Console",
		Vector3.new(8, 2.4, 0.5),
		at(0, 4.4, 3.2),
		Build.color(look.console),
		{ CanCollide = false }
	)
	Build.deco(model, "ConsoleBack", Vector3.new(8.8, 3.2, 0.3), at(0, 4.4, 3.0), WHITE)
	local text =
		Build.sign(console, Enum.NormalId.Back, look.title .. "\n" .. Dispenser.PriceText(pool), yellow)
	text.Name = "Title"

	-- A flag sign on top so it can be found from far away
	local flag = Build.part(
		model,
		"Flag",
		Vector3.new(10, 2.6, 0.5),
		at(0, 18.6, 0),
		Build.color(look.flag),
		{ CanCollide = false, CastShadow = false }
	)
	Build.deco(model, "FlagPole", Vector3.new(0.4, 2, 0.4), at(0, 17, 0), WHITE)
	Build.sign(
		flag,
		Enum.NormalId.Back,
		if pool == "Brainrot" then "WIN A BRAINROT!" else "WIN A BALL!",
		WHITE
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OpenBallDispenser"
	prompt.ObjectText = definition.name
	prompt:SetAttribute("PoolId", pool)
	prompt.ActionText = "View prizes"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = console
	model.PrimaryPart = console
	return model
end

return Dispenser
