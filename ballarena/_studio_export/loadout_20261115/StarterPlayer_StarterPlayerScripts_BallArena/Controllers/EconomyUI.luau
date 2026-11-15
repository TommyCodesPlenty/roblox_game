local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local State = require(script.Parent.State)
local Shared = ReplicatedStorage.BallArena
local Economy = require(Shared.Economy)
local Daily = require(Shared.Daily)
local EconomyUI = {}

local ink = Color3.fromRGB(18, 23, 42)
local slate = Color3.fromRGB(36, 45, 72)
local cyan = Color3.fromRGB(101, 236, 255)
local violet = Color3.fromRGB(121, 82, 224)
local white = Color3.fromRGB(243, 248, 255)
local muted = Color3.fromRGB(177, 191, 222)

local function make(class, parent, props)
	local child = Instance.new(class)
	for key, value in props do child[key] = value end
	child.Parent = parent
	return child
end

local function corner(parent, radius)
	make("UICorner", parent, {CornerRadius = UDim.new(0, radius or 12)})
end

local function label(parent, value, pos, size, maxSize, color)
	local item = make("TextLabel", parent, {
		Text = value, Position = pos, Size = size, TextColor3 = color or white,
		BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextScaled = true,
		TextWrapped = true,
	})
	make("UITextSizeConstraint", item, {MaxTextSize = maxSize})
	return item
end

local function button(parent, value, pos, size, color)
	local item = make("TextButton", parent, {
		Text = value, Position = pos, Size = size, BackgroundColor3 = color or slate,
		TextColor3 = white, Font = Enum.Font.GothamBold, TextScaled = true,
		BorderSizePixel = 0,
	})
	corner(item)
	make("UITextSizeConstraint", item, {MaxTextSize = 17})
	return item
end

function EconomyUI.Start()
	local player = Players.LocalPlayer
	local pg = player:WaitForChild("PlayerGui")
	local remote = Shared:WaitForChild("DispenseBall")
	local balls = State.Config.Balls
	local ids = {} for id in balls do table.insert(ids,id) end table.sort(ids, function(a, b)
		local ra = Economy.Rarities[balls[a].rarity].order
		local rb = Economy.Rarities[balls[b].rarity].order
		if ra == rb then return a < b end
		return ra < rb
	end)
 local odds = Economy.GetOdds(balls)
 local Stats=require(Shared.BallStats)
 local Visuals=require(Shared.BallVisuals)

	local gui = make("ScreenGui", pg, {Name = "BallEconomyUI", ResetOnSpawn = false, DisplayOrder = 55})
	local quick = button(gui, "Inventory", UDim2.new(1, -180, 1, -62), UDim2.fromOffset(164, 42))
	local goalsButton = button(gui, "Daily Goals", UDim2.new(1, -180, 1, -110), UDim2.fromOffset(164, 42), violet)
	local shade = make("TextButton", gui, {
		Name = "Backdrop", Text = "", Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(), BackgroundTransparency = .32, AutoButtonColor = false, Visible = false,
	})
	local panel = make("Frame", shade, {
		Name = "Panel", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
		Size = UDim2.fromScale(.92, .90), BackgroundColor3 = ink, Active = true,
	})
	corner(panel, 18)
	make("UISizeConstraint", panel, {MaxSize = Vector2.new(650, 600)})
	make("UIStroke", panel, {Color = violet, Thickness = 2})
	local title = label(panel, "", UDim2.fromOffset(16, 10), UDim2.new(1, -72, 0, 31), 27, cyan)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local close = button(panel, "×", UDim2.new(1, -50, 0, 10), UDim2.fromOffset(38, 36))
	local balance = label(panel, "", UDim2.fromOffset(16, 43), UDim2.new(1, -32, 0, 23), 15, muted)
	balance.TextXAlignment = Enum.TextXAlignment.Left
	local list = make("ScrollingFrame", panel, {
		Name = "BallList", Position = UDim2.fromOffset(12, 74), Size = UDim2.new(1, -24, 1, -158),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 4, ScrollBarImageColor3 = cyan, BackgroundTransparency = 1, BorderSizePixel = 0,
	})
	make("UIListLayout", list, {Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder})
	local feedback = label(panel, "", UDim2.new(0, 12, 1, -81), UDim2.new(1, -24, 0, 30), 16, cyan)
	local pulse = make("UIScale", feedback, {Scale = 1})
	local action = button(panel, "", UDim2.new(0, 12, 1, -46), UDim2.new(1, -24, 0, 36), violet)

	local dailyList = make("ScrollingFrame", panel, {
		Name = "DailyList", Position = list.Position, Size = list.Size,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 4, ScrollBarImageColor3 = cyan, BackgroundTransparency = 1,
		BorderSizePixel = 0, Visible = false,
	})
	make("UIListLayout", dailyList, {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder})
	local dailyRows = {}
	for i, goal in Daily.Goals do
		local row = make("Frame", dailyList, {
			LayoutOrder = i, Size = UDim2.new(1, -8, 0, 64), BackgroundColor3 = slate,
		})
		corner(row)
		local heading = label(row, goal.text, UDim2.fromOffset(12, 4), UDim2.new(1, -24, 0, 25), 18)
		heading.TextXAlignment = Enum.TextXAlignment.Left
		local progress = label(row, "", UDim2.fromOffset(12, 30), UDim2.new(1, -24, 0, 22), 14, cyan)
		progress.TextXAlignment = Enum.TextXAlignment.Left
		local track = make("Frame", row, {
			Position = UDim2.new(0, 12, 1, -8), Size = UDim2.new(1, -24, 0, 4),
			BackgroundColor3 = ink, BorderSizePixel = 0,
		})
		corner(track, 2)
		local fill = make("Frame", track, {Size = UDim2.fromScale(0, 1), BackgroundColor3 = cyan, BorderSizePixel = 0})
		corner(fill, 2)
		dailyRows[i] = {label = progress, fill = fill}
	end
	local guide = make("Frame", dailyList, {
		LayoutOrder = #Daily.Goals + 1, Size = UDim2.new(1, -8, 0, 106), BackgroundColor3 = slate,
	})
	corner(guide)
	local guideTitle = label(guide, "How to play", UDim2.fromOffset(12, 6), UDim2.new(1, -24, 0, 24), 18)
	guideTitle.TextXAlignment = Enum.TextXAlignment.Left
	local guideBody = label(guide, "Stand on a green arena pad. A bot joins after 6 seconds if you’re alone. Pick a ball, aim and confirm. Win two rounds to take the match.", UDim2.fromOffset(12, 32), UDim2.new(1, -24, 0, 66), 16, muted)
	guideBody.TextXAlignment = Enum.TextXAlignment.Left

	local cards = {}
	for i, id in ids do
		local def = balls[id]
		local card = make("Frame", list, {
			Name = id, LayoutOrder = i, Size = UDim2.new(1, -7, 0, 68), BackgroundColor3 = slate,
		})
		corner(card)
		local view = make("ViewportFrame", card, {
			Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(60, 60),
			BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 150, 175),
			LightDirection = Vector3.new(-1, -1, -1),
		})
		local camera = make("Camera", view, {CFrame = CFrame.lookAt(Vector3.new(2, 1, 3.3), Vector3.zero)})
		view.CurrentCamera = camera
		make("Part", view, {
			Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Anchored = true,
			Color = Color3.fromRGB(table.unpack(def.visual.color)),
			Material = Enum.Material[def.visual.material],
		})
		local name = label(card, def.displayName .. " · " .. def.rarity, UDim2.fromOffset(67, 4), UDim2.new(1, -150, 0, 22), 18, Economy.Rarities[def.rarity].color)
		name.TextXAlignment = Enum.TextXAlignment.Left
		Visuals.Preview(view,def)
		local details = Stats.Summary(def)
		local stats = label(card, details, UDim2.fromOffset(67, 29), UDim2.new(1, -150, 0, 33), 14, muted)
		stats.TextXAlignment = Enum.TextXAlignment.Left
		local count = label(card, "", UDim2.new(1, -76, 0, 4), UDim2.fromOffset(68, 60), 16, cyan)
		cards[id] = {frame = card, count = count}
	end

	local mode
	local busy = false
	local message
	local function render()
		local coins = player:GetAttribute("Coins")
		local ready = coins ~= nil
		quick.Text = if ready then `Inventory · {coins}` else "Inventory"
		local shop = pg:FindFirstChild("BallStoreUI")
		quick.Visible = not State.InMatch() and not shade.Visible and not (shop and shop.Enabled)
		goalsButton.Visible = quick.Visible
		local goals = mode == "goals"
		title.Text = if goals then "Daily Goals" elseif mode == "dispenser" then "Ball Dispenser" else "Ball Inventory"
		dailyList.Visible = goals
		list.Visible = not goals
		local okDaily, daily = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute("DailyGoals") or "{}")
		if not okDaily or daily.day ~= Daily.Day() then daily = {} end
		local completed = 0
		for i, goal in Daily.Goals do
			local progress = math.min(goal.target, daily[goal.field] or 0)
			local done = progress == goal.target
			if done then completed += 1 end
			dailyRows[i].label.Text = if done then `Complete · +{goal.coins} coins earned`
				else `{progress}/{goal.target} · +{goal.coins} coins`
			dailyRows[i].fill.Size = UDim2.fromScale(progress / goal.target, 1)
		end
		goalsButton.Text = `Daily Goals · {completed}/{#Daily.Goals}`
		balance.Text = if ready then `{coins} coins · +{Economy.CoinsPerWin} per match win` else "Loading player data…"
		if player:GetAttribute("SaveMode") == "Temporary" then balance.Text ..= " · Temporary" end
		local ok, counts = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute("BallInventory") or "{}")
		if not ok then counts = {} end
		local dispenser = mode == "dispenser"
		local owned = 0
		for id, card in cards do
			local count = counts[id] or 0
			if count > 0 then owned += 1 end
			card.frame.Visible=not dispenser or not balls[id].freeClaim
   card.count.Text = if dispenser and odds[id] then string.format("%.2f%%", odds[id] * 100)
				elseif count > 0 then `×{count}` elseif balls[id].freeClaim then "Claim free" else "Locked"
		end
		local remaining = math.max(0, Economy.RollCost - (coins or 0))
		feedback.Text = message or (if dispenser and ready and remaining > 0 then `{remaining} more coins needed`
				elseif dispenser then "Every play awards one ball."
			elseif goals then "Resets at 00:00 UTC. Rewards are automatic."
			else `{owned}/{#ids} collected · Unlock balls at the dispenser or Ball Store.`)
		local enabled = not busy and (not dispenser or (ready and remaining == 0))
		action.Text = if not dispenser then "Close"
			elseif busy then "Dispensing…" else `Dispense · {Economy.RollCost} coins`
		action.BackgroundColor3 = if enabled then violet else slate
		action.Active = enabled
		action.Selectable = enabled
	end

	local function setMode(nextMode)
		mode = nextMode
		message = nil
		shade.Visible = mode ~= nil
		list.CanvasPosition = Vector2.zero
		dailyList.CanvasPosition = Vector2.zero
		render()
	end
	quick.Activated:Connect(function() setMode("inventory") end)
	goalsButton.Activated:Connect(function() setMode("goals") end)
	close.Activated:Connect(function() setMode(nil) end)
	action.Activated:Connect(function()
		if mode == "inventory" or mode == "goals" then setMode(nil) return end
		if mode ~= "dispenser" or busy or (player:GetAttribute("Coins") or 0) < Economy.RollCost then return end
		busy = true
		message = "Opening capsule…"
		render()
		local ok, id, response = pcall(remote.InvokeServer, remote)
		busy = false
		if mode == "dispenser" then
			message = if ok and balls[id] then `+1 {balls[id].displayName} · {balls[id].rarity}!`
				elseif ok then response or "Please try again." else "The dispenser is unavailable. Try again."
			pulse.Scale = 0.84
			TweenService:Create(pulse, TweenInfo.new(.3, Enum.EasingStyle.Back), {Scale = 1}):Play()
		end
		render()
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		if who == player and prompt.Name == "OpenBallDispenser" and not State.InMatch() then
			setMode("dispenser")
		end
	end)
	for _, attribute in {"Coins", "BallInventory", "SaveMode", "DailyGoals"} do
		player:GetAttributeChangedSignal(attribute):Connect(render)
	end
	State.OnChanged(function(match)
		if match and shade.Visible then setMode(nil) else render() end
	end)
	local function watchStore(store)
		if store.Name == "BallStoreUI" then store:GetPropertyChangedSignal("Enabled"):Connect(render) end
	end
	pg.ChildAdded:Connect(watchStore)
	local store = pg:FindFirstChild("BallStoreUI")
	if store then watchStore(store) end
	task.spawn(function()
		while gui.Parent do
			local day = Daily.Day()
			task.wait(math.max(1, (day + 1) * 86400 - os.time()))
			if gui.Parent then render() end
		end
	end)
	render()
end

return EconomyUI
