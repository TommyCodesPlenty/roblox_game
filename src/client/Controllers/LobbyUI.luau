--[[
	LobbyUI
	Shows short messages from the server ("Notify" remote) as a toast at the top of the screen,
	for example when a player presses a station or their launch pad.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local LobbyUI = {}

local SHOW_SECONDS = 3
local FADE = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local toast: TextLabel
local stroke: UIStroke
local showCount = 0

local function setVisible(visible: boolean)
	local goal = if visible then 0 else 1
	TweenService:Create(toast, FADE, {
		TextTransparency = goal,
		BackgroundTransparency = if visible then 0.25 else 1,
	}):Play()
	TweenService:Create(stroke, FADE, { Transparency = goal }):Play()
end

local function show(text: string)
	showCount += 1
	local myCount = showCount
	toast.Text = text
	toast.Visible = true
	setVisible(true)
	task.delay(SHOW_SECONDS, function()
		if showCount == myCount then
			setVisible(false)
		end
	end)
end

function LobbyUI.Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LobbyUI"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false

	toast = Instance.new("TextLabel")
	toast.Name = "Toast"
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 70)
	toast.Size = UDim2.fromOffset(520, 50)
	toast.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
	toast.BackgroundTransparency = 1
	toast.Font = Enum.Font.GothamBold
	toast.TextColor3 = Color3.fromRGB(255, 255, 255)
	toast.TextTransparency = 1
	toast.TextScaled = true
	toast.Visible = false
	toast.Parent = gui

	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(520, 50)
	sizeLimit.Parent = toast
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = toast
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 16)
	padding.PaddingRight = UDim.new(0, 16)
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.Parent = toast
	stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 220, 255)
	stroke.Thickness = 2
	stroke.Transparency = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = toast

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function LobbyUI.Start()
	Remotes.Event("Notify").OnClientEvent:Connect(show)
end

return LobbyUI
