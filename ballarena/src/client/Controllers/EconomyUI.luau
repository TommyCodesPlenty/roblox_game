--[[
	EconomyUI: coins and everything you do with them.

	  Coin counter   bottom right. Coins you earn fly into it and the number pops.
	  Daily Goals    three goals a day, each with a progress bar and a coin reward.
	  Dispensers     two capsule machines (Economy.Pools: Normal and Brainrot). Press
	                 Dispense: the prize strip scrolls (RewardRevealController), then the
	                 ball you won pops out with stars (and confetti for the rare ones).
	                 Every prize is listed with its chance and how many you own, and
	                 "Open my bag" takes you straight to the new ball in the Ball Bag.
	  Shop           Robux passes (coming soon).

	How the coins flow (numbers live in Shared/Economy and Shared/Daily):
	  earn   Economy.MatchReward for every match (win, loss or draw), plus daily goals
	  spend  the dispenser's cost per turn (0 while testing, shown as FREE)
	The server owns all of it: this file only shows the Coins / BallInventory /
	DailyGoals attributes the server sets, and asks the server to dispense.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local State = require(script.Parent.State)
local Kit = require(script.Parent.Kit)
local BallCard = require(script.Parent.BallCard)
local Shared = ReplicatedStorage:WaitForChild("BallArena")
local Economy = require(Shared.Economy)
local Daily = require(Shared.Daily)
local Stats = require(Shared.BallStats)
local Visuals = require(Shared.BallVisuals)
local Reveal = require(script.Parent.RewardRevealController)

local EconomyUI = {}
local C = Kit.C

local function formatCoins(value: number): string
	local digits = tostring(math.floor(value))
	return (digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function decode(value)
	local ok, t = pcall(HttpService.JSONDecode, HttpService, value or "{}")
	return if ok and type(t) == "table" then t else {}
end

local started = false
function EconomyUI.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	local pg = player:WaitForChild("PlayerGui")
	local remote = Shared:WaitForChild("DispenseBall")
	local balls = State.Config.Balls
	local activePool = "Normal"
	local poolOdds, poolIds = {}, {}
	for poolId in Economy.Pools do
		poolOdds[poolId], poolIds[poolId] = Economy.GetOdds(balls, poolId)
	end
	Reveal.Start()

	local gui = Kit.make("ScreenGui", pg, {
		Name = "BallEconomyUI",
		ResetOnSpawn = false,
		DisplayOrder = 55,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	---------------------------------------------------------------------
	-- Dock: menu buttons and the coin counter
	---------------------------------------------------------------------
	local dock = Kit.make("Frame", gui, {
		Name = "Dock",
		AnchorPoint = Vector2.one,
		Position = UDim2.new(1, -14, 1, -14),
		Size = UDim2.fromOffset(214, 306),
		BackgroundTransparency = 1,
	})
	Kit.autoScale(dock)
	local navigation = Kit.make(
		"Frame",
		dock,
		{ Name = "Navigation", Size = UDim2.fromOffset(214, 220), BackgroundTransparency = 1 }
	)
	local goalsButton = Kit.button(navigation, {
		Name = "Goals",
		Text = "Daily Goals",
		Size = UDim2.fromOffset(214, 48),
		Color = C.Orange,
		Sound = "Open",
	})
	local travelButton = Kit.button(navigation, {
		Name = "Dispenser",
		Text = "Ball Dispenser",
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.fromOffset(214, 48),
		Color = C.Red,
		Sound = "Open",
	})
	local brainrotButton = Kit.button(navigation, {
		Name = "BrainrotDispenser",
		Text = "Brainrot Dispenser",
		Position = UDim2.fromOffset(0, 112),
		Size = UDim2.fromOffset(214, 48),
		Color = C.Purple,
		Sound = "Open",
	})
	local premiumButton = Kit.button(navigation, {
		Name = "RobuxShop",
		Text = "Shop",
		Position = UDim2.fromOffset(0, 168),
		Size = UDim2.fromOffset(214, 48),
		Color = C.Action,
		Sound = "Open",
	})

	local wallet = Kit.make("Frame", dock, {
		Name = "Wallet",
		Position = UDim2.fromOffset(0, 232),
		Size = UDim2.fromOffset(214, 72),
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
	})
	Kit.corner(wallet, 24)
	Kit.outline(wallet, 4)
	Kit.shade(wallet)
	local coin = Kit.coin(wallet, 52)
	coin.Name = "CoinIcon"
	coin.Position = UDim2.fromOffset(10, 10)
	Kit.CoinTarget = coin
	Kit.label(wallet, {
		Name = "Caption",
		Text = "COINS",
		Position = UDim2.fromOffset(72, 6),
		Size = UDim2.fromOffset(132, 18),
		MaxText = 14,
		Align = "Left",
		Color = C.InkSoft,
		Outline = 2,
	})
	local coinAmount = Kit.label(wallet, {
		Name = "Amount",
		Text = "...",
		Position = UDim2.fromOffset(72, 22),
		Size = UDim2.fromOffset(134, 42),
		MaxText = 34,
		Align = "Left",
		Color = C.Highlight,
		Wrap = false,
	})
	local gain = Kit.label(dock, {
		Name = "CoinChange",
		Position = UDim2.fromOffset(-120, 246),
		Size = UDim2.fromOffset(120, 40),
		MaxText = 30,
		Align = "Right",
		Color = C.Highlight,
	})
	gain.Visible = false
	local travelStatus = Kit.label(dock, {
		Name = "TravelStatus",
		Position = UDim2.fromOffset(-250, 56),
		Size = UDim2.fromOffset(240, 48),
		MaxText = 17,
		Align = "Right",
	})
	travelStatus.Visible = false
	local function layoutDock()
		-- On touch screens the jump button lives bottom right, so the dock sits above it
		dock.Position = if UserInputService.TouchEnabled
			then UDim2.new(1, -12, 1, -128)
			else UDim2.new(1, -14, 1, -14)
	end
	layoutDock()
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(layoutDock)

	---------------------------------------------------------------------
	-- Window
	---------------------------------------------------------------------
	local window = Kit.window(gui, "Panel", "", Vector2.new(720, 560))
	local shade, panel, title = window.shade, window.panel, window.title
	local balance = Kit.label(panel, {
		Name = "Balance",
		Position = UDim2.fromOffset(18, 52),
		Size = UDim2.new(1, -100, 0, 22),
		MaxText = 17,
		Align = "Left",
		Color = C.InkSoft,
		Outline = 2,
	})
	local function page(name: string)
		return Kit.make("Frame", panel, {
			Name = name,
			Position = UDim2.fromOffset(14, 82),
			Size = UDim2.fromOffset(692, 464),
			BackgroundTransparency = 1,
			Visible = false,
		})
	end

	-- Dispenser page ---------------------------------------------------
	local dispenserPage = page("DispenserContent")
	local stage = Kit.make("Frame", dispenserPage, {
		Name = "Stage",
		Size = UDim2.fromOffset(692, 204),
		BackgroundColor3 = C.PanelDark,
		BorderSizePixel = 0,
	})
	Kit.corner(stage, 20)
	Kit.outline(stage, 3)
	local disc = Kit.make("Frame", stage, {
		Name = "RarityDisc",
		Position = UDim2.fromOffset(22, 22),
		Size = UDim2.fromOffset(160, 160),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
	})
	Kit.corner(disc, 100)
	Kit.outline(disc, 3)
	local reveal = Kit.make("ViewportFrame", stage, {
		Name = "Reveal",
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.fromOffset(192, 192),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(215, 215, 225),
		LightDirection = Vector3.new(-1, -1, -1),
		ZIndex = 2,
		Visible = false,
	})
	local capsule = Kit.make("Frame", stage, {
		Name = "Capsule",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(102, 102),
		Size = UDim2.fromOffset(118, 118),
		BackgroundColor3 = C.White,
		BorderSizePixel = 0,
		ZIndex = 3,
	})
	Kit.corner(capsule, 100)
	Kit.outline(capsule, 4)
	local capsuleColor = Kit.make("UIGradient", capsule, { Rotation = 90 })
	local function paintCapsule(color: Color3)
		capsuleColor.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color),
			ColorSequenceKeypoint.new(0.5, color),
			ColorSequenceKeypoint.new(0.501, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 228, 244)),
		})
	end
	paintCapsule(C.Red)
	Kit.label(capsule, { Name = "Mark", Text = "?", MaxText = 64, Size = UDim2.fromScale(1, 1), ZIndex = 4 })
	local headline = Kit.label(stage, {
		Name = "Headline",
		Position = UDim2.fromOffset(210, 12),
		Size = UDim2.fromOffset(468, 36),
		MaxText = 28,
		Align = "Left",
	})
	local badge = Kit.badge(stage, "", C.White, UDim2.fromOffset(120, 26))
	badge.Position = UDim2.fromOffset(210, 52)
	local chanceText = Kit.label(stage, {
		Name = "Chance",
		Position = UDim2.fromOffset(338, 52),
		Size = UDim2.fromOffset(340, 26),
		MaxText = 16,
		Align = "Left",
		Color = C.InkSoft,
		Outline = 2,
	})
	local sub = Kit.label(stage, {
		Name = "Sub",
		Position = UDim2.fromOffset(210, 84),
		Size = UDim2.fromOffset(468, 46),
		MaxText = 16,
		Align = "Left",
		Outline = 2,
	})
	local action = Kit.button(stage, {
		Name = "Dispense",
		Text = "",
		Position = UDim2.fromOffset(210, 138),
		Size = UDim2.fromOffset(262, 56),
		Color = C.Action,
		MaxText = 24,
		Sound = false,
	})
	local bagButton = Kit.button(stage, {
		Name = "OpenBag",
		Text = "Open my bag",
		Position = UDim2.fromOffset(484, 138),
		Size = UDim2.fromOffset(194, 56),
		Color = C.Orange,
		MaxText = 20,
		Sound = "Open",
	})
	Kit.label(dispenserPage, {
		Name = "PrizesTitle",
		Text = "PRIZES AND YOUR CHANCES  ·  tap one to see what it does",
		Position = UDim2.fromOffset(4, 210),
		Size = UDim2.fromOffset(470, 22),
		MaxText = 16,
		Align = "Left",
		Color = C.Highlight,
		Outline = 2,
	})
	local reduced = Kit.button(dispenserPage, {
		Name = "ReducedMotion",
		Text = "",
		Position = UDim2.fromOffset(482, 206),
		Size = UDim2.fromOffset(210, 28),
		Color = C.PanelDark,
		MaxText = 14,
	})
	local list = Kit.make("ScrollingFrame", dispenserPage, {
		Name = "BallList",
		Position = UDim2.fromOffset(0, 236),
		Size = UDim2.fromOffset(692, 228),
		BackgroundColor3 = C.PanelDeep,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = C.Highlight,
	})
	Kit.corner(list, 18)
	Kit.outline(list, 3)
	Kit.make("UIPadding", list, {
		PaddingTop = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
	})
	Kit.make("UIGridLayout", list, {
		CellPadding = UDim2.fromOffset(9, 9),
		CellSize = UDim2.fromOffset(126, 146),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	local shown = nil -- { def, won } : what the stage shows
	local tiles = {}
	local render
	local allIds = {}
	for id in balls do
		table.insert(allIds, id)
	end
	for i, id in BallCard.sortedIds(allIds) do
		local tile = BallCard.tile(list, balls[id], i)
		tiles[id] = tile
		tile.button.Activated:Connect(function()
			shown = { def = balls[id], won = false }
			Visuals.Preview(reveal, balls[id])
			Kit.pop(reveal, 0.6, 0.25)
			render()
		end)
	end

	-- Daily goals page --------------------------------------------------
	local goalsPage = page("DailyList")
	local dailyRows = {}
	for i, goal in Daily.Goals do
		local row = Kit.make("Frame", goalsPage, {
			Name = "Goal" .. i,
			Position = UDim2.fromOffset(0, (i - 1) * 92),
			Size = UDim2.fromOffset(692, 82),
			BackgroundColor3 = C.PanelDark,
			BorderSizePixel = 0,
		})
		Kit.corner(row, 18)
		Kit.outline(row, 3)
		local check = Kit.make("Frame", row, {
			Name = "Check",
			Position = UDim2.fromOffset(14, 15),
			Size = UDim2.fromOffset(52, 52),
			BackgroundColor3 = C.White,
			BorderSizePixel = 0,
		})
		Kit.corner(check, 30)
		Kit.outline(check, 3)
		local tick = Kit.label(check, { Name = "Tick", Text = "", MaxText = 34 })
		Kit.label(row, {
			Name = "Heading",
			Text = goal.text,
			Position = UDim2.fromOffset(80, 8),
			Size = UDim2.fromOffset(430, 30),
			MaxText = 22,
			Align = "Left",
		})
		local track = Kit.make("Frame", row, {
			Name = "Track",
			Position = UDim2.fromOffset(80, 44),
			Size = UDim2.fromOffset(430, 26),
			BackgroundColor3 = C.PanelDeep,
			BorderSizePixel = 0,
		})
		Kit.corner(track, 13)
		Kit.outline(track, 2.5)
		local fill = Kit.make(
			"Frame",
			track,
			{ Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.Action, BorderSizePixel = 0 }
		)
		Kit.corner(fill, 13)
		local progress = Kit.label(track, { Name = "Progress", MaxText = 16, Outline = 2, ZIndex = 2 })
		local reward = Kit.make("Frame", row, {
			Name = "Reward",
			Position = UDim2.fromOffset(526, 17),
			Size = UDim2.fromOffset(152, 48),
			BackgroundColor3 = C.Panel,
			BorderSizePixel = 0,
		})
		Kit.corner(reward, 24)
		Kit.outline(reward, 3)
		local icon = Kit.coin(reward, 34)
		icon.Position = UDim2.fromOffset(8, 7)
		local rewardText = Kit.label(reward, {
			Name = "Amount",
			Text = "+" .. goal.coins,
			Position = UDim2.fromOffset(46, 4),
			Size = UDim2.fromOffset(98, 40),
			MaxText = 24,
			Color = C.Highlight,
		})
		dailyRows[i] = {
			row = row,
			check = check,
			tick = tick,
			fill = fill,
			progress = progress,
			reward = reward,
			rewardText = rewardText,
			done = nil,
		}
	end
	local guide = Kit.make("Frame", goalsPage, {
		Name = "Guide",
		Position = UDim2.fromOffset(0, #Daily.Goals * 92 + 4),
		Size = UDim2.fromOffset(692, 118),
		BackgroundColor3 = C.PanelDeep,
		BorderSizePixel = 0,
	})
	Kit.corner(guide, 18)
	Kit.outline(guide, 3)
	Kit.label(guide, {
		Text = "HOW TO PLAY",
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(660, 24),
		MaxText = 19,
		Align = "Left",
		Color = C.Highlight,
	})
	Kit.label(guide, {
		Text = "Stand on a green arena pad. A practice bot joins after 6 seconds if you are alone. Pick a ball, aim and confirm. Win two rounds to take the match.",
		Position = UDim2.fromOffset(16, 36),
		Size = UDim2.fromOffset(660, 72),
		MaxText = 17,
		Align = "Left",
		Outline = 2,
	})

	-- Shop page -----------------------------------------------------------
	local premium = page("RobuxContent")
	local passTab = Kit.button(
		premium,
		{ Name = "PassesTab", Text = "Game passes", Size = UDim2.fromOffset(340, 48), Color = C.Orange }
	)
	local extrasTab = Kit.button(premium, {
		Name = "ExtrasTab",
		Text = "Extras",
		Position = UDim2.fromOffset(352, 0),
		Size = UDim2.fromOffset(340, 48),
	})
	local gem = Kit.make("Frame", premium, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(346, 190),
		Size = UDim2.fromOffset(84, 84),
		Rotation = 45,
		BackgroundColor3 = C.Action,
		BorderSizePixel = 0,
	})
	Kit.corner(gem, 18)
	Kit.outline(gem, 4)
	local coming = Kit.label(
		premium,
		{ Text = "", Position = UDim2.fromOffset(20, 270), Size = UDim2.fromOffset(652, 44), MaxText = 30 }
	)
	local explanation = Kit.label(premium, {
		Text = "",
		Position = UDim2.fromOffset(20, 318),
		Size = UDim2.fromOffset(652, 30),
		MaxText = 18,
		Color = C.InkSoft,
		Outline = 2,
	})
	local function premiumTab(extras: boolean)
		passTab.BackgroundColor3 = if extras then C.PanelDark else C.Orange
		extrasTab.BackgroundColor3 = if extras then C.Orange else C.PanelDark
		coming.Text = if extras then "Extras are coming soon" else "Game passes are coming soon"
		explanation.Text = if extras
			then "Future extras will appear here when available."
			else "Future passes will appear here when available."
	end
	premiumTab(false)
	passTab.Activated:Connect(function()
		premiumTab(false)
	end)
	extrasTab.Activated:Connect(function()
		premiumTab(true)
	end)

	---------------------------------------------------------------------
	-- Render
	---------------------------------------------------------------------
	local mode: string? = nil
	local busy = false
	local message: string? = nil
	local previousCoins: number? = nil
	local changeVersion = 0

	render = function()
		local coins = player:GetAttribute("Coins")
		local ready = coins ~= nil
		coinAmount.Text = if ready then formatCoins(coins) else "..."
		if ready and previousCoins ~= nil and coins ~= previousCoins then
			changeVersion += 1
			local version = changeVersion
			local difference = coins - previousCoins
			gain.Text = (if difference > 0 then "+" else "-") .. formatCoins(math.abs(difference))
			gain.TextColor3 = if difference > 0 then C.Highlight else C.Danger
			gain.Visible = true
			Kit.pop(gain, 0.4, 0.35)
			if difference > 0 then
				Kit.flyCoins(math.clamp(math.ceil(difference / 20), 3, 12))
				Kit.sound("Reward", 1.5)
			else
				Kit.shake(wallet, 4)
			end
			Kit.pop(coinAmount, 1.35, 0.4)
			task.delay(2.2, function()
				if changeVersion == version then
					gain.Visible = false
				end
			end)
		end
		previousCoins = coins

		local inventory = pg:FindFirstChild("BallInventoryUI")
		local covered = shade.Visible or (inventory and inventory:GetAttribute("Open"))
		navigation.Visible = not State.InMatch() and not player:GetAttribute("LoadoutLocked") and not covered
		wallet.Visible = not covered or mode == "dispenser"

		local goals, isPremium, dispenser = mode == "goals", mode == "robux", mode == "dispenser"
		title.Text = if isPremium
			then "Shop"
			elseif goals then "Daily Goals"
			else Economy.Pools[activePool].name
		goalsPage.Visible = goals
		dispenserPage.Visible = dispenser
		premium.Visible = isPremium

		-- Daily goals
		local daily = decode(player:GetAttribute("DailyGoals"))
		if daily.day ~= Daily.Day() then
			daily = {}
		end
		local completed = 0
		for i, goal in Daily.Goals do
			local row = dailyRows[i]
			local progress = math.min(goal.target, daily[goal.field] or 0)
			local done = progress == goal.target
			if done then
				completed += 1
			end
			row.progress.Text = if done then "DONE!" else `{progress} / {goal.target}`
			row.fill.Size = UDim2.fromScale(progress / goal.target, 1)
			row.check.BackgroundColor3 = if done then C.Action else C.White
			row.tick.Text = if done then "✓" else ""
			row.reward.BackgroundColor3 = if done then C.Action else C.Panel
			row.rewardText.Text = if done then "PAID" else "+" .. goal.coins
			if done and row.done == false and goals then
				Kit.pop(row.row, 0.9, 0.35)
				Kit.starBurst(row.check, 8)
			end
			row.done = done
		end
		Kit.setText(goalsButton, `Daily Goals {completed}/{#Daily.Goals}`)

		-- Balance line
		balance.Text = if isPremium
			then "Passes and extras"
			elseif goals then "New goals every day at 00:00 UTC. Rewards are paid automatically."
			elseif
				ready
			then `You have {formatCoins(coins)} coins  ·  Win +{Economy.CoinsPerWin}  ·  Loss or draw +{Economy.CoinsPerLoss}`
			else "Loading your coins..."
		if player:GetAttribute("SaveMode") == "Temporary" and not isPremium then
			balance.Text ..= "  ·  not saving this session"
		end

		-- Dispenser
		local counts = decode(player:GetAttribute("BallInventory"))
		local odds = poolOdds[activePool]
		local cost = Economy.GetCost(activePool)
		if shown and not odds[shown.def.id] then
			shown = nil -- that ball belongs to the other dispenser
		end
		for id, tile in tiles do
			local count = counts[id] or 0
			tile.button.Visible = odds[id] ~= nil
			tile.corner.Text = string.format("%.1f%%", (odds[id] or 0) * 100)
			tile.tag.Text = if count > 0 then `OWNED x{count}` else string.upper(balls[id].rarity)
			tile.tag.TextColor3 = if count > 0 then C.Action else tile.rarity
			tile.select(shown ~= nil and shown.def.id == id)
		end
		local remaining = math.max(0, cost - (coins or 0))
		local def = shown and shown.def
		capsule.Visible = busy or def == nil
		reveal.Visible = not busy and def ~= nil
		badge.Visible = not busy and def ~= nil
		chanceText.Visible = badge.Visible
		if busy then
			headline.Text = "Opening a capsule..."
			sub.Text = "What will it be?"
			disc.BackgroundColor3 = C.White
		elseif def then
			local count = counts[def.id] or 0
			local rarity = BallCard.rarityColor(def)
			disc.BackgroundColor3 = rarity
			badge.BackgroundColor3 = rarity
			badge.Text.Text = string.upper(def.rarity)
			chanceText.Text = string.format("%.2f%% chance", odds[def.id] * 100)
			if shown.won then
				headline.Text = `You got {def.displayName}!`
				sub.Text = (if count <= 1 then "NEW! It is in your bag now. " else `You now own x{count}. `)
					.. def.description
			else
				headline.Text = def.displayName
				sub.Text = Stats.Summary(def)
			end
		else
			headline.Text = if activePool == "Brainrot"
				then "Win a random brainrot ball!"
				else "Win a random ball!"
			sub.Text =
				"Every turn gives you one ball, and it goes straight into your bag. Rarer balls are harder to get."
			disc.BackgroundColor3 = C.White
		end
		if message then
			sub.Text = message
		elseif dispenser and ready and remaining > 0 and not busy then
			sub.Text =
				`You need {formatCoins(remaining)} more coins. Win matches and finish daily goals to earn them.`
		end
		local enabled = not busy
			and not Reveal.IsBusy()
			and not State.InMatch()
			and not player:GetAttribute("LoadoutLocked")
			and ready
			and remaining == 0
		Kit.setText(
			action,
			if busy
				then "Dispensing..."
				elseif cost == 0 then "Dispense  ·  FREE"
				else `Dispense  ·  {formatCoins(cost)} coins`
		)
		Kit.setText(reduced, "Reduced motion: " .. (if Reveal.ReducedMotion() then "On" else "Off"))
		Kit.setEnabled(action, enabled, C.Action)
	end

	local function setMode(nextMode: string?, poolId: string?)
		if poolId and Economy.Pools[poolId] then
			activePool = poolId
		end
		if not nextMode and busy then
			Reveal.Cancel()
		end
		if nextMode == "dispenser" and (State.InMatch() or player:GetAttribute("LoadoutLocked")) then
			return
		end
		mode = nextMode
		message = nil
		window.open(mode ~= nil)
		list.CanvasPosition = Vector2.zero
		render()
	end

	premiumButton.Activated:Connect(function()
		premiumTab(false)
		setMode("robux")
	end)
	local travelling = false
	local function travel(poolId: string, button: TextButton, text: string)
		if travelling then
			return
		end
		travelling = true
		Kit.setText(button, "Travelling...")
		local ok, success, response = pcall(function()
			return Shared:WaitForChild("TravelToDispenser"):InvokeServer(poolId)
		end)
		travelling = false
		Kit.setText(button, text)
		if ok and success and not State.InMatch() then
			setMode("dispenser", poolId)
		else
			travelStatus.Text = if ok
				then response or "Try again shortly."
				else "Travel is unavailable. Try again."
			travelStatus.Visible = true
			Kit.shake(button)
			task.delay(3, function()
				travelStatus.Visible = false
			end)
		end
	end
	travelButton.Activated:Connect(function()
		travel("Normal", travelButton, "Ball Dispenser")
	end)
	brainrotButton.Activated:Connect(function()
		travel("Brainrot", brainrotButton, "Brainrot Dispenser")
	end)
	reduced.Activated:Connect(function()
		Reveal.SetReducedMotion(not Reveal.ReducedMotion())
		render()
	end)
	Reveal.OnPreferenceChanged(function()
		render()
	end)
	shade.Activated:Connect(function()
		setMode(nil)
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.Escape and shade.Visible then
			setMode(nil)
		end
	end)
	shade:GetPropertyChangedSignal("Visible"):Connect(function()
		if not shade.Visible then
			mode = nil
			if busy then
				Reveal.Cancel()
			end
		end
		render()
	end)
	player.CharacterRemoving:Connect(function()
		setMode(nil)
	end)
	player:GetAttributeChangedSignal("LoadoutLocked"):Connect(render)
	goalsButton.Activated:Connect(function()
		setMode("goals")
	end)
	window.close.Activated:Connect(function()
		setMode(nil)
	end)
	bagButton.Activated:Connect(function()
		local wonId = shown and shown.won and shown.def.id or nil
		-- Loaded here, not at the top: InventoryController is started after this file
		require(script.Parent.InventoryController).Open(wonId)
	end)

	action.Activated:Connect(function()
		if
			mode ~= "dispenser"
			or busy
			or Reveal.IsBusy()
			or State.InMatch()
			or player:GetAttribute("LoadoutLocked")
		then
			return
		end
		if (player:GetAttribute("Coins") or 0) < Economy.GetCost(activePool) then
			Kit.shake(action)
			return
		end
		busy = true
		message = nil
		render()
		-- The capsule rattles and changes colour until the prize strip has finished
		task.spawn(function()
			local colors = { C.Red, C.Blue, C.Purple, C.Yellow, C.Pink, C.Green }
			local step = 0
			while busy do
				step += 1
				paintCapsule(colors[step % #colors + 1])
				capsule.Rotation = if step % 2 == 0 then 12 else -12
				task.wait(0.11)
			end
			capsule.Rotation = 0
			paintCapsule(C.Red)
		end)
		-- Asks the server (one grant per request number) and plays the prize strip.
		-- It returns when the player has seen the prize or closed the strip.
		local ok, id, response = pcall(Reveal.Dispense, remote, activePool)
		busy = false
		local def = ok and balls[id]
		if def and mode == "dispenser" then
			shown = { def = def, won = true }
			Visuals.Preview(reveal, def)
			render()
			-- The reveal: the ball pops out, with more fuss the rarer it is
			local order = Economy.Rarities[def.rarity].order
			Kit.pop(reveal, 0.2, 0.45)
			Kit.pop(headline, 0.6, 0.35)
			Kit.starBurst(reveal, 8 + order * 3, BallCard.rarityColor(def))
			Kit.sound("Reward", 1 + (order - 1) * 0.08)
			if order >= 3 then
				Kit.confetti(40 + order * 20, true)
			end
			if order >= 4 then
				Kit.shake(panel, 3)
				Kit.sound("Win")
			end
		else
			if not def then
				message = if ok
					then response or "Please try again."
					else "The dispenser is unavailable. Try again."
				Kit.shake(stage, 3)
			end
			render()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		if who == player and prompt.Name == "OpenBallDispenser" and not State.InMatch() then
			setMode("dispenser", prompt:GetAttribute("PoolId") or "Normal")
		end
	end)
	for _, attribute in { "Coins", "BallInventory", "SaveMode", "DailyGoals" } do
		player:GetAttributeChangedSignal(attribute):Connect(render)
	end
	State.OnChanged(function(match)
		if match and shade.Visible then
			setMode(nil)
		else
			render()
		end
	end)
	local function watchStore(store)
		if store.Name == "BallInventoryUI" then
			store:GetAttributeChangedSignal("Open"):Connect(render)
		end
	end
	pg.ChildAdded:Connect(watchStore)
	for _, store in pg:GetChildren() do
		watchStore(store)
	end
	task.spawn(function()
		while gui.Parent do
			local day = Daily.Day()
			task.wait(math.max(1, (day + 1) * 86400 - os.time()))
			if gui.Parent then
				render()
			end
		end
	end)
	render()
end

return EconomyUI
