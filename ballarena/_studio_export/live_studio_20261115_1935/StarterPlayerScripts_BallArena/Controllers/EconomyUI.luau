local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local State = require(script.Parent.State)
local Shared = ReplicatedStorage.BallArena
local Economy = require(Shared.Economy)
local Daily = require(Shared.Daily)
local CurrencyIcon=require(Shared.CurrencyIcon)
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

local started=false
function EconomyUI.Start()
 if started then return end;started=true
	local player = Players.LocalPlayer
	local pg = player:WaitForChild("PlayerGui")
	local remote = Shared:WaitForChild("DispenseBall")
 local Reveal=require(script.Parent.RewardRevealController)
 Reveal.Start()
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

	local gui = make("ScreenGui", pg, {Name = "BallEconomyUI", ResetOnSpawn = false, DisplayOrder = 55, ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets})

	local wallet = make("Frame", gui, {
		Name = "Wallet", AnchorPoint = Vector2.one, Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.fromOffset(194, 62), BackgroundColor3 = ink, BorderSizePixel = 0,
	})
	corner(wallet, 16)
	make("UIStroke", wallet, {Color = Color3.fromRGB(224, 175, 73), Transparency = .25, Thickness = 1.5})
	local coin=CurrencyIcon.Mount(wallet,UDim2.fromOffset(40,40),UDim2.fromOffset(12,11))
 coin.Name="CoinIcon"
	local coinCaption = label(wallet, "COINS", UDim2.fromOffset(63, 8), UDim2.fromOffset(118, 16), 11, muted)
	coinCaption.TextXAlignment = Enum.TextXAlignment.Left
	local coinAmount = label(wallet, "…", UDim2.fromOffset(63, 25), UDim2.fromOffset(118, 28), 24, white)
	coinAmount.Name = "Amount"
	coinAmount.TextXAlignment = Enum.TextXAlignment.Left
	local walletScale = make("UIScale", coin, {Scale = 1})
	local gain = label(gui, "", UDim2.new(1, -210, 1, -105), UDim2.fromOffset(194, 24), 18, Color3.fromRGB(255, 220, 99))
	gain.Name = "CoinChange"
 CurrencyIcon.Mount(gain,UDim2.fromOffset(20,20),UDim2.new(0,-22,.5,-10))
	gain.Visible = false
	local navigation = make("Frame", gui, {
		Name = "Navigation", AnchorPoint = Vector2.one, Position = UDim2.new(1, -16, 1, -88),
		Size = UDim2.fromOffset(194, 189), BackgroundTransparency = 1,
	})
	local goalsButton = button(navigation, "Daily Goals", UDim2.fromOffset(0, 0), UDim2.fromOffset(194, 42), slate)
	goalsButton.Name = "Goals"
	local travelButton = button(navigation, "Normal dispenser", UDim2.fromOffset(0, 49), UDim2.fromOffset(194, 42), violet)
	travelButton.Name = "Dispenser"
	local brainrotButton=button(navigation,"Brainrot dispenser",UDim2.fromOffset(0,98),UDim2.fromOffset(194,42),Color3.fromRGB(106,74,160))
 brainrotButton.Name="BrainrotDispenser"
 local premiumButton = button(navigation, "Robux shop", UDim2.fromOffset(0, 147), UDim2.fromOffset(194, 42), Color3.fromRGB(33, 104, 91))
	premiumButton.Name = "RobuxShop"
	local travelStatus = label(gui, "", UDim2.new(1, -286, 1, -270), UDim2.fromOffset(270, 38), 14, cyan)
	travelStatus.Visible = false
	local function layoutDock()
		local touch = UserInputService.TouchEnabled
		wallet.Position = UDim2.new(1, -12, 1, if touch then -135 else -16)
		navigation.Position = if touch then UDim2.new(1, -12, .52, 0) else UDim2.new(1, -16, 1, -88)
		gain.Position = wallet.Position + UDim2.fromOffset(-194, -92)
		travelStatus.Position = navigation.Position + UDim2.fromOffset(-270, -184)
	end
	layoutDock()
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(layoutDock)
	local function formatCoins(value)
		local digits = tostring(math.floor(value))
		return digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	end
	local previousCoins
	local changeVersion = 0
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
 balance.Position=UDim2.fromOffset(40,43);balance.Size=UDim2.new(1,-56,0,23)
 local balanceIcon=CurrencyIcon.Mount(panel,UDim2.fromOffset(20,20),UDim2.fromOffset(16,44))
	local list = make("ScrollingFrame", panel, {
		Name = "BallList", Position = UDim2.fromOffset(12, 74), Size = UDim2.new(1, -24, 1, -158),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 4, ScrollBarImageColor3 = cyan, BackgroundTransparency = 1, BorderSizePixel = 0,
	})
	make("UIListLayout", list, {Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder})
	local feedback = label(panel, "", UDim2.new(0, 12, 1, -81), UDim2.new(1, -24, 0, 30), 16, cyan)
	local pulse = make("UIScale", feedback, {Scale = 1})
	local action = button(panel, "", UDim2.new(0, 12, 1, -46), UDim2.new(1, -24, 0, 44), violet)
 action.Name="DispenseAction"
 CurrencyIcon.Mount(action,UDim2.fromOffset(28,28),UDim2.new(0,12,.5,-14))
 close.Name="Close"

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
  CurrencyIcon.Mount(row,UDim2.fromOffset(18,18),UDim2.fromOffset(10,32))
  progress.Position=UDim2.fromOffset(34,30);progress.Size=UDim2.new(1,-46,0,22)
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


	local premium = make("Frame", panel, {
		Name = "RobuxContent", Position = list.Position, Size = list.Size,
		BackgroundTransparency = 1, Visible = false,
	})
	local passTab = button(premium, "Game passes", UDim2.fromScale(0, 0), UDim2.new(.49, 0, 0, 40), violet)
	passTab.Name = "PassesTab"
	local extrasTab = button(premium, "Extras", UDim2.fromScale(.51, 0), UDim2.new(.49, 0, 0, 40), slate)
	extrasTab.Name = "ExtrasTab"
	local emblem = make("Frame", premium, {
		AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .38),
		Size = UDim2.fromOffset(58, 58), Rotation = 25,
		BackgroundColor3 = Color3.fromRGB(120, 245, 188), BorderSizePixel = 0,
	})
	corner(emblem, 12)
	local hole = make("Frame", emblem, {
		Position = UDim2.fromScale(.32, .32), Size = UDim2.fromScale(.36, .36),
		BackgroundColor3 = ink, BorderSizePixel = 0,
	})
	corner(hole, 4)
	local coming = label(premium, "Game passes are coming soon", UDim2.fromScale(.04, .58), UDim2.fromScale(.92, .17), 22)
	local explanation = label(premium, "Future passes will appear here when available.", UDim2.fromScale(.05, .77), UDim2.fromScale(.9, .17), 15, muted)
	local function premiumTab(extras)
		passTab.BackgroundColor3 = if extras then slate else violet
		extrasTab.BackgroundColor3 = if extras then violet else slate
		coming.Text = if extras then "Extras are coming soon" else "Game passes are coming soon"
		explanation.Text = if extras then "Future extras will appear here when available." else "Future passes will appear here when available."
	end
	passTab.Activated:Connect(function() premiumTab(false) end)
	extrasTab.Activated:Connect(function() premiumTab(true) end)

	local cards = {}
	for i, id in ids do
		local def = balls[id]
		local card = make("Frame", list, {
			Name = id, LayoutOrder = i, Size = UDim2.new(1, -7, 0, 92), BackgroundColor3 = slate,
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
		local name = label(card, def.displayName .. " · " .. def.rarity, UDim2.fromOffset(67, 4), UDim2.new(1, -150, 0, 30), 17, Economy.Rarities[def.rarity].color)
		name.TextXAlignment = Enum.TextXAlignment.Left
		Visuals.Preview(view,def)
		local details = Stats.Summary(def)
		local stats = label(card, details, UDim2.fromOffset(67, 36), UDim2.new(1, -150, 0, 49), 13, muted)
		stats.TextXAlignment = Enum.TextXAlignment.Left
		local count = label(card, "", UDim2.new(1, -76, 0, 4), UDim2.fromOffset(68, 60), 16, cyan)
		cards[id] = {frame = card, count = count}
	end

	local reduced=button(panel,"",UDim2.new(1,-200,1,-96),UDim2.fromOffset(188,44),slate)
 reduced.Name="ReducedMotion"
 feedback.Size=UDim2.new(1,-220,0,30)
 local activePool="Normal"
 local mode
	local busy = false
	local message
	local function render()
		local coins = player:GetAttribute("Coins")
		local ready = coins ~= nil
		coinAmount.Text = if ready then formatCoins(coins) else "…"
		if ready and previousCoins ~= nil and coins ~= previousCoins then
			changeVersion += 1
			local version = changeVersion
			local difference = coins - previousCoins
			gain.Text = (if difference > 0 then "+" else "−") .. formatCoins(math.abs(difference))
			gain.Visible = true
			walletScale.Scale = 1.12
			TweenService:Create(walletScale, TweenInfo.new(.3, Enum.EasingStyle.Back), {Scale = 1}):Play()
			task.delay(2, function() if changeVersion == version then gain.Visible = false end end)
		end
		previousCoins = coins
		
		local inventory=pg:FindFirstChild("BallInventoryUI")

		navigation.Visible = not State.InMatch() and not player:GetAttribute("LoadoutLocked") and not shade.Visible and not (inventory and inventory:GetAttribute("Open"))
		wallet.Visible = not State.InMatch() and not shade.Visible and not (inventory and inventory:GetAttribute("Open"))
		local goals = mode == "goals"
		local isPremium = mode == "robux"
  balanceIcon.Visible=not isPremium
		title.Text = if isPremium then "Robux Shop" elseif goals then "Daily Goals" elseif mode == "dispenser" then Economy.Pools[activePool].name else "Ball Inventory"
		dailyList.Visible = goals
		list.Visible = not goals and not isPremium
		premium.Visible = isPremium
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
		balance.Text = if ready then `{coins} coins · Wins +100 · Losses/draws +20` else "Loading player data…"
		if player:GetAttribute("SaveMode") == "Temporary" then balance.Text ..= " · Temporary" end
		local ok, counts = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute("BallInventory") or "{}")
		if not ok then counts = {} end
		local dispenser = mode == "dispenser"
  local eligible=Economy.GetPool(balls,activePool)
  local odds=Economy.GetOdds(balls,activePool)
  local cost=Economy.GetCost(activePool)
		local owned = 0
		for id, card in cards do
			local count = counts[id] or 0
			if count > 0 then owned += 1 end
			card.frame.Visible=not dispenser or table.find(eligible,id)~=nil
   card.count.Text = if dispenser and odds[id] then string.format("%.2f%%", odds[id] * 100)
				elseif count > 0 then `×{count}` else "At dispenser"
		end
		if isPremium then
			balance.Text = "Passes and extras"
		end
		local remaining = math.max(0, cost - (coins or 0))
		feedback.Text = message or (if isPremium then "Coming soon" elseif dispenser and ready and remaining > 0 then `{remaining} more coins needed`
				elseif dispenser then "Every play awards one ball."
			elseif goals then "Resets at 00:00 UTC. Rewards are automatic."
			else `{owned}/{#ids} collected · Unlock balls at the dispensers.`)
		reduced.Visible=dispenser
 reduced.Text="Reduced motion: "..(Reveal.ReducedMotion() and "On" or "Off")
 local enabled = not busy and not Reveal.IsBusy() and not State.InMatch() and not player:GetAttribute("LoadoutLocked") and (not dispenser or (ready and remaining == 0))
		action.Text = if not dispenser then "Close"
			elseif busy then "Dispensing…" else (if cost==0 then "Dispense · Free" else `Dispense · {cost} coins`)
		action.BackgroundColor3 = if enabled then violet else slate
		action.Active = enabled
		action.Selectable = enabled
	end

	local function setMode(nextMode,poolId)
  if poolId and Economy.Pools[poolId] then activePool=poolId end
 if not nextMode and busy then Reveal.Cancel() end
 if nextMode=="dispenser" and (State.InMatch() or player:GetAttribute("LoadoutLocked")) then return end
		mode = nextMode
		message = nil

		shade.Visible = mode ~= nil
		list.CanvasPosition = Vector2.zero
		dailyList.CanvasPosition = Vector2.zero
		render()
	end

	premiumButton.Activated:Connect(function()
		premiumTab(false)
		setMode("robux")
	end)
	local travelling = false
	local function travel(poolId)
  if travelling then return end
  travelling=true
  local ok,success,response=pcall(function() return Shared:WaitForChild("TravelToDispenser"):InvokeServer(poolId) end)
  travelling=false
  if ok and success and not State.InMatch() then setMode("dispenser",poolId)
  else travelStatus.Text=if ok then response or "Try again shortly." else "Travel is unavailable.";travelStatus.Visible=true;task.delay(3,function() travelStatus.Visible=false end) end
 end
 travelButton.Activated:Connect(function() travel("Normal") end)
 brainrotButton.Activated:Connect(function() travel("Brainrot") end)
	shade.Activated:Connect(function() setMode(nil) end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.Escape and shade.Visible then setMode(nil) end
	end)
	shade:GetPropertyChangedSignal("Visible"):Connect(function()
		if not shade.Visible then mode = nil;if busy then Reveal.Cancel() end end
		render()
	end)
	player.CharacterRemoving:Connect(function() setMode(nil) end)
	player:GetAttributeChangedSignal("LoadoutLocked"):Connect(render)
	reduced.Activated:Connect(function() Reveal.SetReducedMotion(not Reveal.ReducedMotion());render() end)
 Reveal.OnPreferenceChanged(render)
 goalsButton.Activated:Connect(function() setMode("goals") end)
	close.Activated:Connect(function() setMode(nil) end)
	action.Activated:Connect(function()
		if mode == "inventory" or mode == "goals" or mode == "robux" then setMode(nil) return end
		if mode ~= "dispenser" or busy or Reveal.IsBusy() or State.InMatch() or player:GetAttribute("LoadoutLocked") or (player:GetAttribute("Coins") or 0) < Economy.GetCost(activePool) then return end
		busy = true
		message = "Opening capsule…"
		render()
		local ok, id, response = pcall(Reveal.Dispense, remote,activePool)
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
			setMode("dispenser",prompt:GetAttribute("PoolId") or "Normal")
		end
	end)
	for _, attribute in {"Coins", "BallInventory", "SaveMode", "DailyGoals"} do
		player:GetAttributeChangedSignal(attribute):Connect(render)
	end
	State.OnChanged(function(match)
		if match and shade.Visible then setMode(nil) else render() end
	end)
	local function watchStore(store)
		if store.Name=="BallInventoryUI" then store:GetAttributeChangedSignal("Open"):Connect(render) end
	end
	pg.ChildAdded:Connect(watchStore)
	for _,store in pg:GetChildren() do watchStore(store) end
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
