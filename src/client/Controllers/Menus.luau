--[[
	Menus: the four station windows. Opened by the station prompts in the lobby (OpenMenu remote)
	or the HUD buttons.
	  Workshop  - Cash and Stardust upgrade trees
	  Index     - Radar scans and the relic index (Relic Museum)
	  Rebirth   - Rebirth and the Core tree (Core Reactor)
	  Shop      - Codes, gamepasses and active boosts (Store)
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Game.Format)
local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Stats = require(ReplicatedStorage.Shared.Game.Stats)
local Kit = require(script.Parent.Parent.UI.Kit)
local DataClient = require(script.Parent.DataClient)

local Upgrades = Config.Upgrades
local Relics = Config.Relics
local Layers = Config.Layers
local Economy = Config.Economy
local C = Kit.Colors

local Menus = {}

local gui: ScreenGui
local window: Frame
local titleLabel: TextLabel
local tabsFrame: Frame
local content: ScrollingFrame
local messageLabel: TextLabel
local current: string? = nil
local currentTab = "Cash"
local scanLayer: number? = nil
local renderers = {}

local TITLES = {
	Workshop = "WORKSHOP",
	Index = "RELIC MUSEUM",
	Rebirth = "CORE REACTOR",
	Shop = "STORE",
}

local function say(text: string?, color: Color3?)
	messageLabel.Text = text or ""
	messageLabel.TextColor3 = color or C.Dim
end

local function clear()
	for _, child in content:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function section(text: string, order: number)
	local label = Kit.Label(content, text, {
		Size = UDim2.new(1, -8, 0, 26),
		TextColor3 = C.Accent,
		FontFace = Kit.Black,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = order,
	})
	return label
end

local function row(order: number, height: number?): Frame
	local frame = Kit.new("Frame", {
		Size = UDim2.new(1, -8, 0, height or 64),
		BackgroundColor3 = C.PanelLight,
		LayoutOrder = order,
	}, content)
	Kit.Corner(frame, 10)
	return frame
end

-- One upgrade line: name, level, what it does, price, BUY and MAX.
local function upgradeRow(data, upgrade, order: number)
	local frame = row(order)
	local level = Stats.Level(data, upgrade.Id)
	local maxed = upgrade.Max and level >= upgrade.Max
	local unlocked = Progress.UpgradeUnlocked(data, upgrade)
	local wallet = if upgrade.Tree == "Cash"
		then "Cash"
		elseif upgrade.Tree == "Stardust" then "Stardust"
		else "Cores"
	local walletColor = if wallet == "Cash" then C.Cash elseif wallet == "Stardust" then C.Dust else C.Core

	Kit.Label(frame, `{upgrade.Name}  Lv {level}{if upgrade.Max then "/" .. upgrade.Max else ""}`, {
		Size = UDim2.new(0.55, 0, 0, 26),
		Position = UDim2.fromOffset(10, 6),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Kit.Black,
	})
	Kit.Label(frame, if unlocked then upgrade.Desc else `Unlocks in {Layers.Get(upgrade.UnlockLayer).Name}`, {
		Size = UDim2.new(0.55, 0, 0, 20),
		Position = UDim2.fromOffset(10, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.Dim,
		FontFace = Kit.Medium,
	})
	if maxed then
		Kit.Label(frame, "MAX", {
			Size = UDim2.new(0.4, -10, 0, 40),
			Position = UDim2.new(0.6, 0, 0, 12),
			TextColor3 = C.Gold,
			FontFace = Kit.Black,
		})
		return
	end
	local cost = Progress.UpgradeCost(data, upgrade.Id)
	local canBuy = Progress.CanBuy(data, upgrade.Id)
	Kit.Label(frame, `{Format.Number(cost)} {wallet}`, {
		Size = UDim2.new(0.22, 0, 0, 22),
		Position = UDim2.new(0.56, 0, 0, 21),
		TextColor3 = walletColor,
		FontFace = Kit.Black,
	})
	local function buy(amount)
		local ok, message = Remotes.Function("BuyUpgrade"):InvokeServer(upgrade.Id, amount)
		say(if ok then message or `Bought {upgrade.Name}!` else message, if ok then C.Green else C.Red)
	end
	Kit.Button(frame, "BUY", if canBuy then C.Green else C.Grey, function()
		buy(1)
	end, { Size = UDim2.new(0.11, 0, 0, 40), Position = UDim2.new(0.785, 0, 0, 12) })
	Kit.Button(frame, "MAX", if canBuy then C.Accent else C.Grey, function()
		buy("max")
	end, { Size = UDim2.new(0.09, 0, 0, 40), Position = UDim2.new(0.905, 0, 0, 12) })
end

local function setTabs(list: { string }?)
	for _, child in tabsFrame:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	tabsFrame.Visible = list ~= nil
	if not list then
		return
	end
	for i, name in list do
		Kit.Button(tabsFrame, string.upper(name), if name == currentTab then C.Accent else C.Grey, function()
			currentTab = name
			Menus.Refresh()
		end, { Size = UDim2.fromOffset(140, 34), LayoutOrder = i })
	end
end

renderers.Workshop = function(data)
	if currentTab ~= "Cash" and currentTab ~= "Stardust" then
		currentTab = "Cash"
	end
	setTabs({ "Cash", "Stardust" })
	local stats = DataClient.Stats()
	section(
		`Speed {Format.Number(stats.Speed)} m/s · Fuel {string.format("%.1f", stats.FuelMax)} s · Ram {Format.Number(
			stats.RamDamage
		)}/s · Cash x{Format.Number(stats.CashMult)}`,
		0
	)
	for i, upgrade in Upgrades.ByTree[currentTab] do
		upgradeRow(data, upgrade, i)
	end
	if currentTab == "Stardust" then
		section("Stardust drifts in from the Jet Stream up. These upgrades stay after rebirth.", 100)
	end
end

local function rarityColor(index: number, prismatic: boolean?): Color3
	if prismatic then
		return Color3.fromHSV((os.clock() * 0.3) % 1, 0.6, 1)
	end
	return Relics.Rarities[index].Color
end

renderers.Index = function(data)
	setTabs(nil)
	if data.Layer < Economy.Scan.UnlockLayer then
		section("Break the Fog Wall to unlock radar scans.", 0)
	else
		local maxLayer = Progress.ScanLayers(data)
		scanLayer = math.clamp(scanLayer or maxLayer, 1, maxLayer)
		local scanRow = row(1, 70)
		Kit.Button(scanRow, "<", C.Grey, function()
			scanLayer = math.max(1, (scanLayer :: number) - 1)
			Menus.Refresh()
		end, { Size = UDim2.fromOffset(40, 50), Position = UDim2.fromOffset(10, 10) })
		Kit.Label(scanRow, Layers.Get(scanLayer).Name, {
			Size = UDim2.fromOffset(170, 50),
			Position = UDim2.fromOffset(56, 10),
			FontFace = Kit.Black,
		})
		Kit.Button(scanRow, ">", C.Grey, function()
			scanLayer = math.min(maxLayer, (scanLayer :: number) + 1)
			Menus.Refresh()
		end, { Size = UDim2.fromOffset(40, 50), Position = UDim2.fromOffset(232, 10) })
		local free = data.FreeScans > 0
		local label = if free
			then `SCAN (free x{data.FreeScans})`
			else `SCAN {Format.Number(Progress.ScanCost(data))}`
		Kit.Button(scanRow, label, C.Purple, function()
			local result = Remotes.Function("Scan"):InvokeServer(scanLayer)
			if not result.Ok then
				say(result.Message, C.Red)
				return
			end
			local rarity = Relics.Rarities[result.Rarity]
			say(
				`{if result.Prismatic then "PRISMATIC " else ""}{rarity.Name}: {result.Name}{if result.New
					then "  (NEW!)"
					else ""}`,
				rarityColor(result.Rarity, result.Prismatic)
			)
		end, { Size = UDim2.new(1, -300, 0, 50), Position = UDim2.fromOffset(288, 10) })
	end

	local stats = DataClient.Stats()
	section(
		`Index bonus: Cash x{string.format("%.2f", stats.RelicCash)} · Speed x{string.format(
			"%.2f",
			stats.RelicSpeed
		)} · Luck x{string.format("%.1f", stats.Luck)}`,
		2
	)
	for layerIndex, names in Relics.ByLayer do
		local frame = row(10 + layerIndex, 86)
		local layer = Layers.Get(layerIndex)
		Kit.Label(frame, layer.Name, {
			Size = UDim2.new(1, -16, 0, 20),
			Position = UDim2.fromOffset(8, 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = layer.Accent,
			FontFace = Kit.Black,
		})
		for rarity, name in names do
			local id = Relics.Id(layerIndex, rarity)
			local count = data.Relics[id] or 0
			local prismatic = (data.Prismatic[id] or 0) > 0
			local tile = Kit.new("Frame", {
				Size = UDim2.new(0.2, -8, 0, 54),
				Position = UDim2.new(0.2 * (rarity - 1), 4, 0, 28),
				BackgroundColor3 = if count > 0
					then rarityColor(rarity, prismatic)
					else Color3.fromRGB(30, 32, 45),
			}, frame)
			Kit.Corner(tile, 8)
			Kit.Label(tile, if count > 0 then `{name}\nx{count}` else "???", {
				Size = UDim2.new(1, -6, 1, -6),
				Position = UDim2.fromOffset(3, 3),
				TextColor3 = if count > 0 then Color3.new(0, 0, 0) else C.Dim,
				FontFace = Kit.Bold,
			})
		end
	end
end

renderers.Rebirth = function(data)
	setTabs(nil)
	local can, reason = Progress.CanRebirth(data)
	local info = row(1, 120)
	local needed = Layers.Get(Progress.RebirthLayer(data))
	Kit.Label(
		info,
		`Rebirth {data.Rebirths + 1}: break the {needed.Barrier}.\nResets Cash, Cash upgrades and layers.\nKeeps relics, Stardust upgrades and Cores.\nEvery Core ever earned: +{math.floor(
			Economy.Rebirth.CashBonusPerCore * 100
		)}% Cash forever.`,
		{
			Size = UDim2.new(0.62, 0, 1, -16),
			Position = UDim2.fromOffset(10, 8),
			TextXAlignment = Enum.TextXAlignment.Left,
			FontFace = Kit.Medium,
		}
	)
	Kit.Button(
		info,
		if can then `REBIRTH +{Progress.RebirthCores(data)} CORES` else "LOCKED",
		if can then C.Pink else C.Grey,
		function()
			local ok, message = Remotes.Function("Rebirth"):InvokeServer()
			say(message, if ok then C.Pink else C.Red)
		end,
		{ Size = UDim2.new(0.34, 0, 0, 70), Position = UDim2.new(0.64, 0, 0, 25) }
	)
	if not can then
		say(reason, C.Dim)
	end
	section(
		`Cores: {Format.Number(data.Cores)} to spend · {Format.Number(data.CoresTotal)} earned · {data.Rebirths} rebirths`,
		2
	)
	for i, upgrade in Upgrades.ByTree.Cores do
		upgradeRow(data, upgrade, 10 + i)
	end
end

renderers.Shop = function(_data)
	setTabs(nil)
	local codeRow = row(1, 64)
	local box = Kit.new("TextBox", {
		Size = UDim2.new(0.6, 0, 0, 44),
		Position = UDim2.fromOffset(10, 10),
		BackgroundColor3 = Color3.fromRGB(15, 15, 25),
		PlaceholderText = "Enter a code",
		Text = "",
		TextScaled = true,
		FontFace = Kit.Bold,
		TextColor3 = C.Text,
		ClearTextOnFocus = false,
	}, codeRow)
	Kit.Corner(box, 8)
	Kit.Button(codeRow, "REDEEM", C.Green, function()
		local ok, message = Remotes.Function("RedeemCode"):InvokeServer(box.Text)
		say(message, if ok then C.Green else C.Red)
	end, { Size = UDim2.new(0.36, -20, 0, 44), Position = UDim2.new(0.62, 0, 0, 10) })

	section("Gamepasses", 2)
	for i, pass in Economy.Passes do
		local frame = row(10 + i, 60)
		local owned = DataClient.Ctx.Passes and DataClient.Ctx.Passes[pass.Key]
		Kit.Label(frame, pass.Name, {
			Size = UDim2.new(0.6, 0, 0, 26),
			Position = UDim2.fromOffset(10, 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			FontFace = Kit.Black,
		})
		Kit.Label(frame, pass.Desc, {
			Size = UDim2.new(0.6, 0, 0, 20),
			Position = UDim2.fromOffset(10, 32),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.Dim,
			FontFace = Kit.Medium,
		})
		local label = if owned then "OWNED" elseif pass.Id == 0 then "SOON" else `R$ {pass.Price}`
		Kit.Button(frame, label, if owned or pass.Id == 0 then C.Grey else C.Gold, function()
			if not owned and pass.Id ~= 0 then
				MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, pass.Id)
			end
		end, { Size = UDim2.new(0.3, 0, 0, 44), Position = UDim2.new(0.68, 0, 0, 8) })
	end
end

function Menus.Refresh()
	local data = DataClient.Data
	if not current or not data then
		return
	end
	clear()
	titleLabel.Text = TITLES[current] or current
	renderers[current](data)
end

function Menus.Open(name: string)
	if not renderers[name] then
		return
	end
	if current ~= name then
		say("")
	end
	current = name
	window.Visible = true
	Kit.Pop(window)
	Menus.Refresh()
end

function Menus.Close()
	current = nil
	window.Visible = false
end

function Menus.IsOpen(): boolean
	return current ~= nil
end

local function build()
	gui = Kit.new("ScreenGui", {
		Name = "Menus",
		ResetOnSpawn = false,
		DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	window = Kit.Panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromScale(0.62, 0.74),
		Visible = false,
	})
	Kit.new("UISizeConstraint", { MinSize = Vector2.new(480, 360), MaxSize = Vector2.new(860, 640) }, window)
	titleLabel = Kit.Label(window, "", {
		Size = UDim2.new(1, -120, 0, 40),
		Position = UDim2.fromOffset(16, 8),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Kit.Black,
		TextColor3 = C.Gold,
	})
	Kit.Stroke(titleLabel, Color3.new(0, 0, 0), 2)
	Kit.Button(window, "X", C.Red, Menus.Close, {
		Size = UDim2.fromOffset(44, 44),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 8),
	})
	tabsFrame = Kit.new("Frame", {
		Size = UDim2.new(1, -32, 0, 36),
		Position = UDim2.fromOffset(16, 54),
		BackgroundTransparency = 1,
	}, window)
	Kit.List(tabsFrame, false, 8)
	messageLabel = Kit.Label(window, "", {
		Size = UDim2.new(1, -32, 0, 24),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -8),
		TextColor3 = C.Dim,
	})
	content = Kit.new("ScrollingFrame", {
		Position = UDim2.fromOffset(16, 96),
		Size = UDim2.new(1, -32, 1, -132),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	}, window)
	Kit.List(content, true, 8)
	Kit.new("UIPadding", { PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 2) }, content)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function Menus.Init()
	build()
end

function Menus.Start()
	Remotes.Event("OpenMenu").OnClientEvent:Connect(function(name)
		Menus.Open(name)
	end)
	DataClient.OnChange(function()
		-- The Store has a text box; rebuilding it would wipe what the player is typing.
		if current and current ~= "Shop" then
			Menus.Refresh()
		end
	end)
end

return Menus
