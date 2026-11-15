--[[
	BallCard: how a ball is shown in menus. Used by the bag, the store and the dispenser,
	so a ball looks the same everywhere.

	  BallCard.tile(parent, def)    a small card: the toy ball, its name and its rarity
	  BallCard.detail(parent)       the big information card: a large swaying model of
	                                the ball, its rarity, how many you own, what it does,
	                                health and damage bars, its ability and its drop chance
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Kit)
local Shared = ReplicatedStorage:WaitForChild("BallArena")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Stats = require(Shared.BallStats)
local Visuals = require(Shared.BallVisuals)

local BallCard = {}

local C = Kit.C

local maxHealth, maxDamage = 1, 1
for _, def in Config.Balls do
	maxHealth = math.max(maxHealth, def.maxHealth)
	maxDamage = math.max(maxDamage, def.impactDamage)
end

function BallCard.rarityColor(def): Color3
	return Economy.Rarities[def.rarity].color
end

-- Every ball id, sorted by rarity and then by name.
function BallCard.sortedIds(ids: { string }?): { string }
	local list = {}
	if ids then
		for _, id in ids do
			table.insert(list, id)
		end
	else
		for id in Config.Balls do
			table.insert(list, id)
		end
	end
	table.sort(list, function(a, b)
		local ra = Economy.Rarities[Config.Balls[a].rarity].order
		local rb = Economy.Rarities[Config.Balls[b].rarity].order
		if ra == rb then
			return a < b
		end
		return ra < rb
	end)
	return list
end

local function viewport(parent: Instance, props)
	local view = Kit.make("ViewportFrame", parent, {
		Name = "Preview",
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(215, 215, 225),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-1, -1, -1),
	})
	for k, v in props do
		(view :: any)[k] = v
	end
	return view
end

--[[
	A small card for grids. Returns:
	  button    the TextButton (connect Activated)
	  corner    a small label in the top right corner (a count, a chance, "FREE")
	  tag       a small label along the bottom ("EQUIPPED", "OWNED")
	  select(on)  thick yellow outline when selected
]]
function BallCard.tile(parent: Instance?, def, layoutOrder: number?)
	local rarity = BallCard.rarityColor(def)
	local button = Kit.make("TextButton", nil, {
		Name = def.id,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = C.PanelDark,
		BorderSizePixel = 0,
		LayoutOrder = layoutOrder or 0,
	})
	Kit.corner(button, 16)
	local outline = Kit.outline(button, 3)
	Kit.shade(button)
	-- A soft disc in the rarity colour behind the ball
	local glow = Kit.make("Frame", button, {
		Name = "RarityDisc",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0.62, 0, 0.62, 0),
		BackgroundColor3 = rarity,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
	})
	Kit.make("UIAspectRatioConstraint", glow, { AspectRatio = 1 })
	Kit.corner(glow, 200)
	local view = viewport(button, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.new(0.74, 0, 0.7, 0),
		ZIndex = 2,
	})
	Kit.make("UIAspectRatioConstraint", view, { AspectRatio = 1 })
	Visuals.Preview(view, def)
	Kit.label(button, {
		Name = "BallName",
		Text = def.displayName,
		Position = UDim2.new(0, 4, 0.66, 0),
		Size = UDim2.new(1, -8, 0.2, 0),
		MaxText = 16,
		ZIndex = 3,
	})
	local tag = Kit.label(button, {
		Name = "Tag",
		Text = string.upper(def.rarity),
		Color = rarity,
		Position = UDim2.new(0, 4, 0.85, 0),
		Size = UDim2.new(1, -8, 0.13, 0),
		MaxText = 12,
		Outline = 2,
		ZIndex = 3,
	})
	local corner = Kit.label(button, {
		Name = "Corner",
		Text = "",
		Color = C.Highlight,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -6, 0, 4),
		Size = UDim2.new(0.5, 0, 0.17, 0),
		MaxText = 17,
		Align = "Right",
		ZIndex = 4,
	})
	local scale = Kit.make("UIScale", button, { Name = "PopScale" })
	button.MouseButton1Down:Connect(function()
		scale.Scale = 0.94
	end)
	button.MouseButton1Up:Connect(function()
		scale.Scale = 1
	end)
	button.MouseLeave:Connect(function()
		scale.Scale = 1
	end)
	button.Activated:Connect(function()
		Kit.sound("Click")
		Kit.pop(button, 0.9, 0.2)
	end)
	button.Parent = parent
	return {
		button = button,
		corner = corner,
		tag = tag,
		rarity = rarity,
		select = function(on: boolean)
			outline.Color = if on then C.Highlight else C.Outline
			outline.Thickness = if on then 5 else 3
		end,
	}
end

local function statBar(parent: Instance, name: string, order: number, color: Color3)
	local row = Kit.make(
		"Frame",
		parent,
		{ Name = name, LayoutOrder = order, Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1 }
	)
	Kit.label(row, {
		Name = "Caption",
		Text = name,
		Size = UDim2.new(0.3, 0, 1, 0),
		MaxText = 14,
		Align = "Left",
		Outline = 2,
	})
	local track = Kit.make("Frame", row, {
		Name = "Track",
		Position = UDim2.new(0.31, 0, 0, 2),
		Size = UDim2.new(0.69, 0, 1, -4),
		BackgroundColor3 = C.PanelDeep,
		BorderSizePixel = 0,
	})
	Kit.corner(track, 10)
	Kit.outline(track, 2.5)
	local fill = Kit.make(
		"Frame",
		track,
		{ Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = color, BorderSizePixel = 0 }
	)
	Kit.corner(fill, 10)
	local value = Kit.label(track, { Name = "Value", Text = "", MaxText = 15, Outline = 2, ZIndex = 2 })
	return function(amount: number, most: number)
		fill.Size = UDim2.fromScale(math.clamp(amount / most, 0.04, 1), 1)
		value.Text = string.format("%g", amount)
	end
end

--[[
	The big information card. Returns:
	  frame                 a Frame (give it a Size and Position)
	  set(def?, info?)      shows a ball. info = { count = number?, odds = number?, note = string? }
	  view                  the ViewportFrame
	With no ball it shows `emptyText`.
]]
function BallCard.detail(parent: Instance?, emptyText: string?)
	local frame = Kit.make("ScrollingFrame", nil, {
		Name = "Details",
		BackgroundColor3 = C.PanelDark,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = C.Highlight,
	})
	Kit.corner(frame, 18)
	Kit.outline(frame, 3)
	local content = Kit.make("Frame", frame, {
		Name = "Content",
		Position = UDim2.fromOffset(12, 10),
		Size = UDim2.new(1, -24, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	})
	Kit.make("UIListLayout", content, {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	})

	local stage = Kit.make(
		"Frame",
		content,
		{ Name = "Stage", LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 150), BackgroundTransparency = 1 }
	)
	local disc = Kit.make("Frame", stage, {
		Name = "RarityDisc",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(132, 132),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
	})
	Kit.corner(disc, 100)
	Kit.outline(disc, 3)
	local view = viewport(stage, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(170, 170),
		ZIndex = 2,
	})
	local name = Kit.label(content, {
		Name = "BallName",
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 32),
		MaxText = 26,
		Text = emptyText or "",
	})
	local badgeRow = Kit.make(
		"Frame",
		content,
		{ Name = "BadgeRow", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1 }
	)
	local badge = Kit.badge(badgeRow, "", C.White, UDim2.fromOffset(110, 26))
	local owned = Kit.label(badgeRow, {
		Name = "Owned",
		Position = UDim2.fromOffset(118, 0),
		Size = UDim2.new(1, -118, 1, 0),
		MaxText = 17,
		Align = "Left",
		Color = C.Highlight,
	})
	local description = Kit.label(content, {
		Name = "Description",
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, 44),
		MaxText = 16,
		Color = C.InkSoft,
		Outline = 2,
	})
	local setHealth = statBar(content, "HEALTH", 5, C.Green)
	local setDamage = statBar(content, "BODY HIT", 6, C.Red)
	local abilityCard = Kit.make("Frame", content, {
		Name = "Ability",
		LayoutOrder = 7,
		Size = UDim2.new(1, 0, 0, 74),
		BackgroundColor3 = C.PanelDeep,
		BorderSizePixel = 0,
	})
	Kit.corner(abilityCard, 12)
	Kit.outline(abilityCard, 2.5)
	Kit.label(abilityCard, {
		Name = "Caption",
		Text = "WHAT IT DOES",
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 18),
		MaxText = 14,
		Align = "Left",
		Color = C.Highlight,
		Outline = 2,
	})
	local ability = Kit.label(abilityCard, {
		Name = "Text",
		Position = UDim2.fromOffset(10, 24),
		Size = UDim2.new(1, -20, 1, -30),
		MaxText = 15,
		Align = "Left",
		Outline = 2,
	})
	local chance = Kit.label(content, {
		Name = "Chance",
		LayoutOrder = 8,
		Size = UDim2.new(1, 0, 0, 20),
		MaxText = 15,
		Color = C.InkSoft,
		Outline = 2,
	})

	local parts = { stage, badgeRow, description, abilityCard, chance }
	local shownId: string? = nil
	local camera: Camera? = nil
	local base: CFrame? = nil

	local function set(def, info)
		for _, item in parts do
			item.Visible = def ~= nil
		end
		content.HEALTH.Visible = def ~= nil
		content["BODY HIT"].Visible = def ~= nil
		if not def then
			name.Text = emptyText or ""
			shownId = nil
			return
		end
		local rarity = BallCard.rarityColor(def)
		name.Text = def.displayName
		badge.BackgroundColor3 = rarity
		badge.Text.Text = string.upper(def.rarity)
		disc.BackgroundColor3 = rarity
		local count = info and info.count
		owned.Text = if count == nil then "" elseif count > 0 then `x{count} in your bag` else "Not owned yet"
		owned.TextColor3 = if count and count > 0 then C.Highlight else C.InkSoft
		description.Text = def.description
		setHealth(def.maxHealth, maxHealth)
		setDamage(def.impactDamage, maxDamage)
		ability.Text = Stats.Ability(def)
		local odds = info and info.odds
		chance.Text = (info and info.note)
			or (
				if odds
					then string.format("Dispenser chance: %.2f%%", odds * 100)
					elseif def.freeClaim then "Free at the Ball Store"
					else ""
			)
		if shownId ~= def.id then
			shownId = def.id
			camera = Visuals.Preview(view, def).camera
			base = camera and camera.CFrame
			Kit.pop(stage, 0.6, 0.3)
		end
	end
	set(nil)

	-- The model sways from side to side while it is on screen
	RunService.RenderStepped:Connect(function()
		if camera and base and shownId and frame.Parent and frame.Visible then
			camera.CFrame = CFrame.Angles(0, math.sin(os.clock() * 1.4) * 0.5, 0) * base
		end
	end)

	frame.Parent = parent
	return { frame = frame, set = set, view = view, stage = stage }
end

return BallCard
