--[[
	LobbyExtension: everything on the hub island. A cheerful plaza where players spawn,
	with the two ball dispensers as colourful capsule-machine stalls, a showcase of
	every ball on pedestals, and benches, trees and flowers. There is no store: every
	ball comes from a dispenser.

	Names other scripts rely on (do not rename):
	  MainLobby                      the model returned by Build
	  MainLobby.Dispensers.<poolId>  one machine per pool, built by Dispenser.luau
	  MainLobby.Showcase.<ballId>    pedestals; clients draw the toy balls on top
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Build = require(script.Parent.Build)
local Shared = ReplicatedStorage:WaitForChild("BallArena")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)

local LobbyExtension = {}

local WHITE = Color3.new(1, 1, 1)

LobbyExtension.DispenserPositions = {
	Normal = Vector3.new(36, 0, -11),
	Brainrot = Vector3.new(-36, 0, -11),
}

local function buildPlaza(model: Model, root: Instance)
	-- A big round plaza with a star in the middle
	local centre = Vector3.new(0, 0, 4)
	Build.disc(
		model,
		"PlazaRim",
		34,
		0.16,
		centre + Vector3.new(0, 0.08, 0),
		WHITE,
		{ CanCollide = false, CastShadow = false }
	)
	Build.disc(
		model,
		"ArrivalPlaza",
		31,
		0.2,
		centre + Vector3.new(0, 0.1, 0),
		Build.color("Sand"),
		{ CanCollide = false, CastShadow = false }
	)
	Build.disc(
		model,
		"PlazaRing",
		14,
		0.24,
		centre + Vector3.new(0, 0.12, 0),
		Build.color("Blue"),
		{ CanCollide = false, CastShadow = false }
	)
	Build.disc(
		model,
		"PlazaCentre",
		11,
		0.28,
		centre + Vector3.new(0, 0.14, 0),
		Build.color("Yellow"),
		{ CanCollide = false, CastShadow = false }
	)
	local spawn = root:FindFirstChild("LobbySpawn")
	if spawn then
		spawn.CFrame = CFrame.new(centre + Vector3.new(0, 0.1, 0))
	end
	for _, x in { -30, 30 } do
		Build.deco(
			model,
			"PlazaPath",
			Vector3.new(18, 0.12, 7),
			Vector3.new(x * 0.82, 0.06, 4),
			Build.color("Path")
		)
	end
	for _, z in { -22, 22 } do
		Build.deco(
			model,
			"PlazaPath",
			Vector3.new(8, 0.12, 6),
			Vector3.new(0, 0.06, if z < 0 then -15.5 else 21),
			Build.color("Path")
		)
	end
end

-- Every ball on its own pedestal, in rarity order. Clients draw the toy balls.
local function buildShowcase(model: Model)
	local showcase = Instance.new("Model")
	showcase.Name = "Showcase"
	showcase.Parent = model
	local balls = Config.Balls
	local ids = {}
	for id in balls do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local ra, rb = Economy.Rarities[balls[a].rarity].order, Economy.Rarities[balls[b].rarity].order
		if ra == rb then
			return a < b
		end
		return ra < rb
	end)
	local perSide = math.ceil(#ids / 2)
	for i, id in ids do
		local def = balls[id]
		local side = if i <= perSide then -1 else 1
		local slot = if i <= perSide then i else i - perSide
		local x = side * (62 + (slot - 1) * 9)
		local z = if slot % 2 == 0 then -7 else 1
		local rarity = Economy.Rarities[def.rarity].color
		local base = Build.disc(showcase, id, 5.4, 1, Vector3.new(x, 0.5, z), WHITE, { CastShadow = false })
		base:SetAttribute("BallId", id)
		Build.disc(
			showcase,
			"PedestalColumn",
			3.6,
			1.6,
			Vector3.new(x, 1.8, z),
			rarity,
			{ CanCollide = false, CastShadow = false }
		)
		Build.disc(
			showcase,
			"PedestalTop",
			4.6,
			0.5,
			Vector3.new(x, 2.85, z),
			WHITE,
			{ CanCollide = false, CastShadow = false }
		)
		local gui = Instance.new("BillboardGui")
		gui.Name = "Plate"
		gui.Size = UDim2.fromScale(9, 2.4)
		-- The pedestal is a cylinder lying on its side, so "up" is worked out in its own
		-- space. (An offset on the gui itself would follow the cylinder and land on the floor.)
		local anchor = Instance.new("Attachment")
		anchor.Name = "PlateAnchor"
		anchor.Position = base.CFrame:VectorToObjectSpace(Vector3.new(0, 9.3, 0))
		anchor.Parent = base
		gui.Adornee = anchor
		gui.MaxDistance = 70
		gui.LightInfluence = 0
		gui.Parent = base
		for row, spec in { { def.displayName, WHITE, 0.58 }, { string.upper(def.rarity), rarity, 0.42 } } do
			local text = Instance.new("TextLabel")
			text.Name = if row == 1 then "BallName" else "Rarity"
			text.Position = UDim2.fromScale(0, if row == 1 then 0 else 0.58)
			text.Size = UDim2.fromScale(1, spec[3])
			text.BackgroundTransparency = 1
			text.Font = Enum.Font.FredokaOne
			text.TextScaled = true
			text.TextColor3 = spec[2]
			text.Text = spec[1]
			text.Parent = gui
			local stroke = Instance.new("UIStroke")
			stroke.Color = Build.Outline
			stroke.Thickness = 2.5
			stroke.Parent = text
		end
	end
	for _, side in { -1, 1 } do
		local banner = Build.part(
			showcase,
			"ShowcaseSign",
			Vector3.new(16, 3, 0.6),
			CFrame.new(side * 98, 3.4, -13) * CFrame.Angles(0, math.pi, 0),
			Build.color("Orange"),
			{ CanCollide = false }
		)
		Build.deco(
			showcase,
			"ShowcaseSignBack",
			Vector3.new(17, 4, 0.4),
			Vector3.new(side * 98, 3.4, -13.25),
			WHITE
		)
		Build.sign(banner, Enum.NormalId.Front, "BALL SHOWCASE", WHITE)
		for _, sx in { -1, 1 } do
			Build.disc(
				showcase,
				"ShowcasePost",
				0.8,
				2,
				Vector3.new(side * 98 + sx * 6, 1, -13),
				Build.color("Wood"),
				{ CastShadow = false }
			)
		end
	end
end

local function buildScenery(model: Model)
	local scenery = Instance.new("Model")
	scenery.Name = "Scenery"
	scenery.Parent = model
	-- Benches: a seat, a back and two legs
	for _, x in { -150, 150, -200, 200 } do
		for _, z in { -8, 8 } do
			local facing = if z < 0 then 1 else -1
			Build.part(
				scenery,
				"BenchSeat",
				Vector3.new(10, 0.6, 2.6),
				Vector3.new(x, 1.7, z),
				Build.color("Orange"),
				{ CastShadow = false }
			)
			Build.part(
				scenery,
				"BenchBack",
				Vector3.new(10, 2, 0.6),
				Vector3.new(x, 3, z - facing * 1.2),
				Build.color("Orange"),
				{ CastShadow = false }
			)
			for _, dx in { -3.6, 3.6 } do
				Build.deco(
					scenery,
					"BenchLeg",
					Vector3.new(0.7, 1.4, 2.2),
					Vector3.new(x + dx, 0.7, z),
					WHITE
				)
			end
		end
	end
	for i, x in { -236, -175, -22, 22, 175, 236 } do
		Build.tree(scenery, Vector3.new(x, 0, if i % 2 == 0 then -12 else 12), 11)
	end
	for i, x in { -225, -175, -150, -52, -14, 14, 52, 150, 175, 225 } do
		Build.flowers(scenery, Vector3.new(x, 0, if i % 2 == 0 then 14 else -15), i)
		Build.bush(scenery, Vector3.new(x + 5, 0, if i % 2 == 0 then -16 else 15), 3.5)
	end
	-- Balloons by the plaza
	local colours = { "Red", "Yellow", "Blue", "Green", "Pink", "Purple" }
	for i, spot in { { -17, 15 }, { 17, 15 }, { -19, -6 }, { 19, -6 } } do
		Build.deco(
			scenery,
			"BalloonPole",
			Vector3.new(0.3, 7, 0.3),
			Vector3.new(spot[1], 3.5, spot[2]),
			WHITE
		)
		for j = 0, 2 do
			Build.ball(
				scenery,
				"Balloon",
				2.4,
				Vector3.new(spot[1] + (j - 1) * 1.6, 7.6 + (j % 2) * 1.3, spot[2]),
				Build.color(colours[(i + j) % #colours + 1])
			)
		end
	end
end

function LobbyExtension.Build(root: Instance)
	local model = Instance.new("Model")
	model.Name = "MainLobby"
	model.Parent = root
	buildPlaza(model, root)
	buildShowcase(model)
	buildScenery(model)
	local holders = Instance.new("Folder")
	holders.Name = "Dispensers"
	holders.Parent = model
	local Dispenser = require(script.Parent.Dispenser)
	for _, poolId in Economy.PoolOrder do
		Dispenser.Build(holders, poolId, LobbyExtension.DispenserPositions[poolId])
	end
	return model
end

return LobbyExtension
