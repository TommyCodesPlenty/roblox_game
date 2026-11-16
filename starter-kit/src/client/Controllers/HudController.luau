--[[
	HudController: a working example HUD built from UIKit. Shows the coin counter,
	the round timer, toasts from the server, a shop window and the daily goals.
	Copy it, change it, or delete it; nothing else depends on it.
]]
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Daily = require(ReplicatedStorage.Shared.Kit.Daily)
local Net = require(ReplicatedStorage.Shared.Kit.Net)
local Shop = require(ReplicatedStorage.Shared.Kit.Shop)
local Kit = require(script.Parent.Parent.UIKit)

local player = Players.LocalPlayer
local C = Kit.C
local daily = Daily.new(Config.Daily.Goals)

local HudController = {}

local function decode(name: string)
	local raw = player:GetAttribute(name)
	if type(raw) ~= "string" then
		return {}
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok then value else {}
end

local function data()
	return { Coins = player:GetAttribute("Coins") or 0, items = decode("items") }
end

function HudController.Start()
	local gui = Kit.make("ScreenGui", player:WaitForChild("PlayerGui"), {
		Name = "Hud",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
	})
	local root = Kit.make("Frame", gui, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	Kit.autoScale(root)

	-- Coin counter (top left)
	local wallet = Kit.make("Frame", root, {
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(170, 52),
		BackgroundColor3 = C.PanelDark,
	})
	Kit.corner(wallet, 26)
	Kit.outline(wallet, 3)
	local icon = Kit.coin(wallet, 40)
	icon.Position = UDim2.fromOffset(6, 6)
	Kit.CoinTarget = icon
	local coins = Kit.label(wallet, {
		Position = UDim2.fromOffset(52, 6),
		Size = UDim2.new(1, -62, 1, -12),
		Align = "Left",
		MaxText = 28,
		Color = C.Highlight,
	})
	local shown = 0
	local function refreshCoins()
		local now = player:GetAttribute("Coins") or 0
		if now > shown and shown > 0 then
			Kit.flyCoins(math.min(12, now - shown))
		end
		shown = now
		coins.Text = tostring(now)
	end
	player:GetAttributeChangedSignal("Coins"):Connect(refreshCoins)
	refreshCoins()

	-- Round timer (top middle)
	local timer = Kit.label(root, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.fromOffset(320, 44),
		MaxText = 30,
	})
	RunService.Heartbeat:Connect(function()
		local phase = Workspace:GetAttribute("RoundPhase")
		local ends = Workspace:GetAttribute("RoundEndsAt")
		if not phase or not ends then
			timer.Text = ""
			return
		end
		local left = math.max(0, math.ceil(ends - Workspace:GetServerTimeNow()))
		timer.Text = `{phase}  {left}s`
	end)

	-- Toasts from the server
	local toast = Kit.label(root, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -110),
		Size = UDim2.fromOffset(520, 40),
		MaxText = 26,
		Text = "",
	})
	local toastId = 0
	Net.Remotes.Toast.OnClientEvent:Connect(function(text: string, kind: string?)
		toastId += 1
		local id = toastId
		toast.Text = text
		toast.TextColor3 = if kind == "bad" then C.Red elseif kind == "reward" then C.Highlight else C.Ink
		Kit.pop(toast, 1.3)
		if kind == "bad" then
			Kit.shake(toast)
		elseif kind == "reward" then
			Kit.confetti(30, true)
		end
		task.delay(2.5, function()
			if toastId == id then
				toast.Text = ""
			end
		end)
	end)

	-- Shop window
	local list = Shop.List(Config.Shop)
	local shop = Kit.window(gui, "Shop", "SHOP", Vector2.new(420, 80 + #list * 64))
	shop.close.Activated:Connect(function()
		shop.open(false)
	end)
	local buttons = {}
	for i, entry in list do
		local b = Kit.button(shop.panel, {
			Text = `{entry.name}  ({entry.price})`,
			Position = UDim2.fromOffset(20, 62 + (i - 1) * 64),
			Size = UDim2.new(1, -40, 0, 54),
		})
		b.Activated:Connect(function()
			Net.Remotes.Buy:FireServer(entry.id)
		end)
		buttons[entry.id] = b
	end
	local function refreshShop()
		local d = data()
		for id, b in buttons do
			local ok, reason = Shop.Check(Config.Shop, d, id)
			Kit.setEnabled(b, ok, C.PanelDark)
			Kit.setText(b, `{Config.Shop[id].name}  ({if reason == "Already owned." then "owned" else Config.Shop[id].price})`)
		end
	end
	player:GetAttributeChangedSignal("Coins"):Connect(refreshShop)
	player:GetAttributeChangedSignal("items"):Connect(refreshShop)

	-- Daily goals window
	local goals = Kit.window(gui, "Daily", "DAILY GOALS", Vector2.new(460, 80 + #Config.Daily.Goals * 56))
	goals.close.Activated:Connect(function()
		goals.open(false)
	end)
	local rows = {}
	for i in Config.Daily.Goals do
		rows[i] = Kit.label(goals.panel, {
			Position = UDim2.fromOffset(20, 62 + (i - 1) * 56),
			Size = UDim2.new(1, -40, 0, 46),
			Align = "Left",
		})
	end
	local function refreshGoals()
		local progress = decode("daily")[daily:Key()]
		for i, s in daily:Status(progress) do
			rows[i].Text = `{if s.done then "DONE" else `{s.have}/{s.target}`}  {s.text}  (+{s.reward})`
			rows[i].TextColor3 = if s.done then C.Highlight else C.Ink
		end
	end
	player:GetAttributeChangedSignal("daily"):Connect(refreshGoals)

	-- Menu buttons (left side)
	local shopButton = Kit.button(root, { Text = "SHOP", Position = UDim2.fromOffset(16, 84), Color = C.Orange })
	shopButton.Activated:Connect(function()
		refreshShop()
		shop.open(true)
	end)
	local goalsButton = Kit.button(root, { Text = "GOALS", Position = UDim2.fromOffset(16, 144), Color = C.Green })
	goalsButton.Activated:Connect(function()
		refreshGoals()
		goals.open(true)
	end)
end

return HudController
