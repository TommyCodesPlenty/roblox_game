--[[
	HUD: what you see in the lobby.
	  - Wallet (Cash, Stardust, Cores) with "+X" pops.
	  - Your layer and your barrier's shared HP bar (also painted on the lobby's barrier billboard).
	  - Active boosts and sky events.
	  - LAUNCH and AUTO buttons, and buttons for the four menus.
	  - Banners, the flight results card, the daily/offline popup and first-minute hints.
	It hides while you fly (FlightController) and reacts to server events.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Game.Format)
local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Kit = require(script.Parent.Parent.UI.Kit)
local DataClient = require(script.Parent.DataClient)
local FlightController = require(script.Parent.FlightController)
local Menus = require(script.Parent.Menus)

local Layers = Config.Layers
local C = Kit.Colors

local HUD = {}

local gui: ScreenGui
local walletLabels: { [string]: TextLabel } = {}
local walletRows: { [string]: Frame } = {}
local layerLabel: TextLabel
local barrierName: TextLabel
local barrierFill: Frame
local barrierText: TextLabel
local gateLabel: TextLabel
local pills: Frame
local launchButton: TextButton
local autoButton: TextButton
local rebirthButton: TextButton
local hintLabel: TextLabel
local lastWallet: { [string]: number } = {}

local function walletRow(parent: Instance, key: string, icon: string, color: Color3, order: number)
	local row = Kit.Panel(parent, {
		Size = UDim2.fromOffset(210, 40),
		LayoutOrder = order,
		BackgroundTransparency = 0.15,
	})
	Kit.Label(row, icon, {
		Size = UDim2.fromOffset(36, 36),
		Position = UDim2.fromOffset(4, 2),
		TextColor3 = color,
		FontFace = Kit.Black,
	})
	local value = Kit.Label(row, "0", {
		Size = UDim2.new(1, -48, 1, -8),
		Position = UDim2.fromOffset(44, 4),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color,
		FontFace = Kit.Black,
	})
	Kit.Stroke(value, Color3.new(0, 0, 0), 1.5)
	walletLabels[key] = value
	walletRows[key] = row
end

-- "+123" floating up from a wallet row.
local function floatGain(key: string, amount: number)
	local row = walletRows[key]
	if not row or not row.Visible or amount <= 0 then
		return
	end
	local label = Kit.Label(gui, `+{Format.Number(amount)}`, {
		Size = UDim2.fromOffset(160, 30),
		Position = UDim2.fromOffset(row.AbsolutePosition.X + 220, row.AbsolutePosition.Y + 6),
		TextColor3 = walletLabels[key].TextColor3,
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Kit.Black,
		ZIndex = 20,
	})
	Kit.Stroke(label, Color3.new(0, 0, 0), 1.5)
	Kit.Tween(label, 1.2, { Position = label.Position - UDim2.fromOffset(0, 40), TextTransparency = 1 })
	task.delay(1.3, function()
		label:Destroy()
	end)
end

local function paintLobbyBarrier(layer, share: number, blocked: boolean)
	local lobby = Workspace:FindFirstChild("Lobby")
	local barrier = lobby and lobby:FindFirstChild("Barrier")
	local billboard = barrier and barrier:FindFirstChild("BarrierBillboard")
	if not billboard then
		return
	end
	local title = billboard:FindFirstChild("Title") :: TextLabel?
	local bar = billboard:FindFirstChild("HPBar")
	local fill = bar and bar:FindFirstChild("HPFill") :: Frame?
	local text = bar and bar:FindFirstChild("HPText") :: TextLabel?
	if title then
		title.Text = if blocked then `{layer.Barrier} (locked)` else layer.Barrier
	end
	if fill then
		fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
	end
	if text then
		text.Text = `{math.ceil(share * 100)}%`
	end
	if barrier:IsA("BasePart") then
		barrier.Color = layer.Accent
	end
end

local function refreshBarrier()
	local data = DataClient.Data
	if not data then
		return
	end
	local allBroken = Progress.AllBroken(data)
	local layer = Layers.Get(data.Layer)
	layerLabel.Text = `LAYER {math.min(data.Layer, Layers.Count)} · {string.upper(layer.Name)}`
	if allBroken then
		barrierName.Text = "Earth sky complete!"
		barrierFill.Size = UDim2.fromScale(0, 1)
		barrierText.Text = ""
		gateLabel.Text = "The Moon is coming in a future update"
		return
	end
	local share = DataClient.Barriers[data.Layer] or 1
	barrierName.Text = `{layer.Barrier} at {Format.Altitude(layer.Top)}`
	barrierFill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
	barrierText.Text = `{math.ceil(share * 100)}%`
	local canFight, gateText = Progress.CanFight(data)
	gateLabel.Text = if canFight then "Fly up and ram it with everyone in the server!" else gateText or ""
	gateLabel.TextColor3 = if canFight then C.Dim else C.Red
	paintLobbyBarrier(layer, share, not canFight)
end

local function refreshPills(data, ctx)
	for _, child in pills:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local now = os.time()
	local function pill(text: string, color: Color3)
		local label = Kit.Label(pills, text, {
			Size = UDim2.fromOffset(170, 26),
			BackgroundTransparency = 0.2,
			BackgroundColor3 = color,
			TextColor3 = C.Text,
		})
		Kit.Corner(label, 13)
		Kit.Padding(label, 4)
	end
	for stat, ends in data.Boosts do
		if ends > now then
			pill(`2x {stat} {Format.Time(ends - now)}`, C.Green)
		end
	end
	local event = ctx.Event
	if event and event.Ends > now then
		pill(`{event.Name} {Format.Time(event.Ends - now)}`, C.Gold)
	end
end

local function refreshHint(data)
	local text = ""
	if data.Launches == 0 then
		text = "Press LAUNCH (or E at your pad) to fly!"
	elseif data.Launches < 6 and (data.Up.Engine or 0) == 0 and data.Cash >= 50 then
		text = "Open UPGRADES and buy an Engine level!"
	elseif data.Layer == 2 and data.Scans == 0 then
		text = "Radar scans unlocked: visit the Relic Museum!"
	end
	hintLabel.Text = text
	hintLabel.Visible = text ~= ""
end

local function refresh(data, ctx)
	for key, color in { Cash = C.Cash, Stardust = C.Dust, Cores = C.Core } do
		local value = data[key] or 0
		local before = lastWallet[key]
		if before and value > before then
			floatGain(key, value - before)
		end
		lastWallet[key] = value
		walletLabels[key].Text = Format.Number(value)
		walletLabels[key].TextColor3 = color
	end
	walletRows.Stardust.Visible = data.Stardust > 0 or data.Layer >= 3
	walletRows.Cores.Visible = data.CoresTotal > 0

	autoButton.Text = if data.AutoLaunch then "AUTO: ON" else "AUTO: OFF"
	autoButton.BackgroundColor3 = if data.AutoLaunch then C.Green else C.Grey
	launchButton.Visible = not data.AutoLaunch
	rebirthButton.BackgroundColor3 = if Progress.CanRebirth(data) then C.Pink else C.Grey

	refreshBarrier()
	refreshPills(data, ctx)
	refreshHint(data)
end

-- Big text in the middle of the screen.
function HUD.Banner(info)
	local holder = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.fromScale(0.8, 0.18),
		BackgroundTransparency = 1,
		ZIndex = 50,
	}, gui)
	local title = Kit.Label(holder, info.Title or "", {
		Size = UDim2.fromScale(1, 0.62),
		FontFace = Kit.Black,
		TextColor3 = info.Color or C.Gold,
		ZIndex = 50,
	})
	Kit.Stroke(title, Color3.new(0, 0, 0), 4)
	local sub = Kit.Label(holder, info.Subtitle or "", {
		Size = UDim2.fromScale(1, 0.32),
		Position = UDim2.fromScale(0, 0.66),
		ZIndex = 50,
	})
	Kit.Stroke(sub, Color3.new(0, 0, 0), 2.5)
	Kit.Pop(holder)
	task.delay(3.2, function()
		Kit.Tween(title, 0.5, { TextTransparency = 1 })
		Kit.Tween(sub, 0.5, { TextTransparency = 1 })
		for _, s in holder:GetDescendants() do
			if s:IsA("UIStroke") then
				Kit.Tween(s, 0.5, { Transparency = 1 })
			end
		end
		task.wait(0.6)
		holder:Destroy()
	end)
end

local function closeButton(window: Frame, onClose: () -> ())
	Kit.Button(window, "X", C.Red, onClose, {
		Size = UDim2.fromOffset(40, 40),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 12, 0, -12),
		ZIndex = 61,
	})
end

-- The card after a flight.
function HUD.ShowResult(payout)
	if not payout or not payout.Ok then
		if payout and payout.Message then
			HUD.Banner({ Title = payout.Message, Color = C.Red })
		end
		return
	end
	local card = Kit.Panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(360, 330),
		ZIndex = 60,
	})
	Kit.Padding(card, 16)
	local list =
		Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 60 }, card)
	Kit.List(list, true, 6, Enum.HorizontalAlignment.Center)
	local function line(text: string, color: Color3, height: number)
		local label = Kit.Label(list, text, {
			Size = UDim2.new(1, 0, 0, height),
			TextColor3 = color,
			FontFace = Kit.Black,
			ZIndex = 60,
		})
		Kit.Stroke(label, Color3.new(0, 0, 0), 1.5)
		return label
	end
	line(
		if payout.NewRecord then "NEW RECORD!" else "LANDED",
		if payout.NewRecord then C.Gold else C.Accent,
		40
	)
	line(Format.Altitude(payout.Altitude), C.Text, 46)
	line(`+{Format.Number(payout.Cash)} Cash`, C.Cash, 32)
	if payout.Dust > 0 then
		line(`+{Format.Number(payout.Dust)} Stardust`, C.Dust, 26)
	end
	if payout.Damage > 0 then
		line(`{Format.Number(payout.Damage)} barrier damage`, C.Red, 26)
	end
	line(`{payout.Coins} coins · {payout.Tanks} fuel cans · {payout.Hits} hits`, C.Dim, 20)
	Kit.Button(list, "NEXT FLIGHT", C.Green, function()
		card:Destroy()
		FlightController.Launch()
	end, { Size = UDim2.fromOffset(200, 46), ZIndex = 61 })
	closeButton(card, function()
		card:Destroy()
	end)
	Kit.Pop(card)
	task.delay(12, function()
		if card.Parent then
			card:Destroy()
		end
	end)
end

local function showPopup(info)
	local card = Kit.Panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(380, 280),
		ZIndex = 60,
	})
	Kit.Padding(card, 18)
	local list =
		Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 60 }, card)
	Kit.List(list, true, 8, Enum.HorizontalAlignment.Center)
	local function line(text: string, color: Color3, height: number)
		local label = Kit.Label(list, text, {
			Size = UDim2.new(1, 0, 0, height),
			TextColor3 = color,
			FontFace = Kit.Black,
			ZIndex = 60,
		})
		Kit.Stroke(label, Color3.new(0, 0, 0), 1.5)
	end
	line("WELCOME BACK!", C.Gold, 40)
	if info.Offline then
		line(`While you were away ({Format.Time(info.Offline.Minutes * 60)}):`, C.Dim, 22)
		line(`+{Format.Number(info.Offline.Cash)} Cash`, C.Cash, 32)
	end
	if info.Daily then
		local r = info.Daily.Reward
		line(`Daily streak: day {info.Daily.Streak}`, C.Accent, 28)
		local parts = { `{r.Scans} free scans` }
		if r.Boost then
			table.insert(parts, `{r.Minutes} min 2x {r.Boost}`)
		end
		if r.Stardust then
			table.insert(parts, `{r.Stardust} Stardust`)
		end
		line(table.concat(parts, " · "), C.Text, 24)
	end
	Kit.Button(list, "AWESOME", C.Green, function()
		card:Destroy()
	end, { Size = UDim2.fromOffset(180, 46), ZIndex = 61 })
	Kit.Pop(card)
end

local function autoFloat(payout)
	local label =
		Kit.Label(gui, `Auto flight: {Format.Altitude(payout.Altitude)}  +{Format.Number(payout.Cash)}`, {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -20, 1, -250),
			Size = UDim2.fromOffset(330, 26),
			TextColor3 = C.Cash,
			FontFace = Kit.Black,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
	Kit.Stroke(label, Color3.new(0, 0, 0), 1.5)
	Kit.Tween(label, 2.5, { Position = label.Position - UDim2.fromOffset(0, 50), TextTransparency = 1 })
	task.delay(2.6, function()
		label:Destroy()
	end)
end

local function build()
	gui = Kit.new("ScreenGui", {
		Name = "HUD",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	-- Wallet (top left, under the Roblox menu buttons)
	local wallet = Kit.new("Frame", {
		Position = UDim2.fromOffset(12, 60),
		Size = UDim2.fromOffset(210, 140),
		BackgroundTransparency = 1,
	}, gui)
	Kit.List(wallet, true, 6)
	walletRow(wallet, "Cash", "$", C.Cash, 1)
	walletRow(wallet, "Stardust", "*", C.Dust, 2)
	walletRow(wallet, "Cores", "@", C.Core, 3)

	-- Layer and barrier (top centre)
	local top = Kit.Panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(420, 92),
		BackgroundTransparency = 0.15,
	})
	layerLabel = Kit.Label(top, "LAYER 1", {
		Size = UDim2.new(1, -20, 0, 24),
		Position = UDim2.fromOffset(10, 4),
		FontFace = Kit.Black,
		TextColor3 = C.Accent,
	})
	barrierName = Kit.Label(top, "", {
		Size = UDim2.new(1, -20, 0, 18),
		Position = UDim2.fromOffset(10, 28),
		TextColor3 = C.Text,
	})
	local bar = Kit.new("Frame", {
		Position = UDim2.fromOffset(16, 48),
		Size = UDim2.new(1, -32, 0, 18),
		BackgroundColor3 = Color3.fromRGB(15, 15, 25),
	}, top)
	Kit.Corner(bar, 9)
	barrierFill = Kit.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Red,
	}, bar)
	Kit.Corner(barrierFill, 9)
	barrierText = Kit.Label(bar, "100%", { ZIndex = 2 })
	Kit.Stroke(barrierText, Color3.new(0, 0, 0), 1.5)
	gateLabel = Kit.Label(top, "", {
		Size = UDim2.new(1, -20, 0, 16),
		Position = UDim2.fromOffset(10, 70),
		TextColor3 = C.Dim,
		FontFace = Kit.Medium,
	})

	pills = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 106),
		Size = UDim2.fromOffset(560, 26),
		BackgroundTransparency = 1,
	}, gui)
	local pillList = Kit.List(pills, false, 6)
	pillList.HorizontalAlignment = Enum.HorizontalAlignment.Center

	hintLabel = Kit.Label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 138),
		Size = UDim2.fromOffset(520, 30),
		TextColor3 = C.Gold,
		FontFace = Kit.Black,
		Visible = false,
	})
	Kit.Stroke(hintLabel, Color3.new(0, 0, 0), 2)

	-- Menu buttons (left middle)
	local menus = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.55, 0),
		Size = UDim2.fromOffset(130, 230),
		BackgroundTransparency = 1,
	}, gui)
	Kit.List(menus, true, 8)
	Kit.Button(menus, "UPGRADES", C.Accent, function()
		Menus.Open("Workshop")
	end, { Size = UDim2.fromOffset(130, 48), LayoutOrder = 1 })
	Kit.Button(menus, "RELICS", C.Purple, function()
		Menus.Open("Index")
	end, { Size = UDim2.fromOffset(130, 48), LayoutOrder = 2 })
	rebirthButton = Kit.Button(menus, "REBIRTH", C.Grey, function()
		Menus.Open("Rebirth")
	end, { Size = UDim2.fromOffset(130, 48), LayoutOrder = 3 })
	Kit.Button(menus, "STORE", C.Gold, function()
		Menus.Open("Shop")
	end, { Size = UDim2.fromOffset(130, 48), LayoutOrder = 4 })
	Kit.Button(menus, "HOME", C.Accent, function()
		local ok, message = Remotes.Function("GoHome"):InvokeServer()
		if not ok and message then
			HUD.Banner({ Title = message, Color = C.Red })
		end
	end, { Size = UDim2.fromOffset(130, 48), LayoutOrder = 5 })

	-- Launch and auto (bottom right)
	launchButton = Kit.Button(gui, "LAUNCH!", C.Red, function()
		FlightController.Launch()
	end, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -110),
		Size = UDim2.fromOffset(190, 80),
	})
	autoButton = Kit.Button(gui, "AUTO: OFF", C.Grey, function()
		local data = DataClient.Data
		if not data then
			return
		end
		local ok, message = Remotes.Function("SetAutoLaunch"):InvokeServer(not data.AutoLaunch)
		if not ok and message then
			HUD.Banner({ Title = message, Color = C.Red })
		end
	end, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -50),
		Size = UDim2.fromOffset(190, 50),
	})

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function HUD.Init()
	build()
end

function HUD.Start()
	DataClient.OnChange(refresh)
	DataClient.OnBarriers(function()
		refreshBarrier()
	end)
	Remotes.Event("Banner").OnClientEvent:Connect(HUD.Banner)
	Remotes.Event("Popup").OnClientEvent:Connect(showPopup)
	Remotes.Event("AutoResult").OnClientEvent:Connect(autoFloat)
	FlightController.OnFlying(function(flying: boolean)
		gui.Enabled = not flying
	end)
	FlightController.OnResult(function(payout)
		HUD.ShowResult(payout)
	end)
	FlightController.OnMessage(function(text: string)
		HUD.Banner({ Title = text, Color = C.Red })
	end)
	-- Timers on boost pills.
	task.spawn(function()
		while true do
			task.wait(1)
			if DataClient.Data then
				refreshPills(DataClient.Data, DataClient.Ctx)
			end
		end
	end)
end

return HUD
