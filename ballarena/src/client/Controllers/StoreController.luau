--[[
	StoreController: the Ball Store window. Opens from the store stall's counter
	("OpenBallStore" prompt) and closes if you walk away or a match starts.

	  Left    the balls on offer, as cards
	  Right   the selected ball in detail (same card as the bag), and the Claim button

	Claims are asked of the server (ClaimBall); the card only says "Owned" once the
	server has added the ball to your bag.
]]

local Players = game:GetService("Players")
local PPS = game:GetService("ProximityPromptService")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local State = require(script.Parent.State)
local Kit = require(script.Parent.Kit)
local BallCard = require(script.Parent.BallCard)
local Shared = ReplicatedStorage:WaitForChild("BallArena")
local Catalogue = require(Shared.StoreCatalogue)

local Store = {}
local started = false
local player = Players.LocalPlayer
local C = Kit.C

function Store.Start()
	if started then
		return
	end
	started = true
	local pg = player:WaitForChild("PlayerGui")
	if pg:FindFirstChild("BallStoreUI") then
		return
	end
	local balls = State.Config.Balls
	local gui = Kit.make("ScreenGui", pg, {
		Name = "BallStoreUI",
		ResetOnSpawn = false,
		Enabled = false,
		DisplayOrder = 50,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local window = Kit.window(gui, "Window", "Ball Store", Vector2.new(860, 540))
	local shade, panel = window.shade, window.panel

	local tabs = {}
	local activeTab = "All"
	for i, name in { "All", "Balls", "Skins" } do
		tabs[name] = Kit.button(panel, {
			Name = name,
			Text = name,
			Position = UDim2.fromOffset(14 + (i - 1) * 160, 62),
			Size = UDim2.fromOffset(150, 44),
			MaxText = 20,
		})
	end
	local grid = Kit.make("ScrollingFrame", panel, {
		Name = "ProductGrid",
		Position = UDim2.fromOffset(14, 116),
		Size = UDim2.fromOffset(536, 410),
		BackgroundColor3 = C.PanelDeep,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = C.Highlight,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	})
	Kit.corner(grid, 18)
	Kit.outline(grid, 3)
	local cards = Kit.make("Frame", grid, {
		Name = "Cards",
		Size = UDim2.new(1, -20, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 10),
	})
	Kit.make("UIGridLayout", cards, {
		CellPadding = UDim2.fromOffset(10, 10),
		CellSize = UDim2.fromOffset(162, 176),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	local empty = Kit.label(grid, {
		Name = "EmptyState",
		Text = "New skins coming soon!",
		Position = UDim2.fromScale(0.08, 0.3),
		Size = UDim2.fromScale(0.84, 0.16),
		MaxText = 30,
		Color = C.Highlight,
	})
	local hint = Kit.label(grid, {
		Name = "EmptyHint",
		Text = "Check back for new balls and skins.",
		Position = UDim2.fromScale(0.1, 0.48),
		Size = UDim2.fromScale(0.8, 0.1),
		MaxText = 18,
		Color = C.InkSoft,
		Outline = 2,
	})

	local detail = BallCard.detail(panel, "Pick a ball to see what it does")
	detail.frame.Name = "ProductDetails"
	detail.frame.Position = UDim2.fromOffset(562, 116)
	detail.frame.Size = UDim2.fromOffset(284, 350)
	local action = Kit.button(panel, {
		Name = "Action",
		Text = "",
		Position = UDim2.fromOffset(562, 476),
		Size = UDim2.fromOffset(284, 50),
		Color = C.Action,
		MaxText = 22,
	})
	action.Visible = false

	local selectedItem, busy = nil, false
	local message: string? = nil
	local tiles = {}
	local remote = Shared:WaitForChild("ClaimBall")

	local function counts()
		local ok, t = pcall(Http.JSONDecode, Http, player:GetAttribute("BallInventory") or "{}")
		return if ok and type(t) == "table" then t else {}
	end
	local function refresh()
		local owned = counts()
		for id, tile in tiles do
			local has = (owned[id] or 0) > 0
			tile.corner.Text = if has then "OWNED" else "FREE"
			tile.corner.TextColor3 = if has then C.InkSoft else C.Action
			tile.select(selectedItem ~= nil and selectedItem.id == id)
		end
		local def = selectedItem and balls[selectedItem.id]
		action.Visible = def ~= nil
		if not def then
			detail.set(nil)
			return
		end
		local has = (owned[def.id] or 0) > 0
		detail.set(def, {
			count = owned[def.id] or 0,
			note = message or ("Price: " .. tostring(selectedItem.price or "Free")),
		})
		Kit.setText(action, if has then "Owned" elseif busy then "Claiming..." else "Claim for free!")
		Kit.setEnabled(action, not has and not busy, C.Action)
	end
	action.Activated:Connect(function()
		if busy or not selectedItem or (counts()[selectedItem.id] or 0) > 0 then
			return
		end
		busy = true
		message = nil
		refresh()
		local ok, success, response = pcall(remote.InvokeServer, remote, selectedItem.id)
		busy = false
		if ok and success then
			message = "Added to your bag!"
			Kit.sound("Reward")
			Kit.starBurst(detail.stage, 12)
			Kit.confetti(50, true)
			Kit.pop(detail.stage, 0.5, 0.35)
		else
			message = if ok then response or "Try again." else "The store is unavailable."
			Kit.shake(action)
		end
		refresh()
	end)
	player:GetAttributeChangedSignal("BallInventory"):Connect(refresh)

	local function render()
		selectedItem = nil
		message = nil
		for _, tile in tiles do
			tile.button:Destroy()
		end
		table.clear(tiles)
		local count = 0
		for _, item in Catalogue.Items do
			local def = balls[item.id]
			if def and (activeTab == "All" or item.category == activeTab) then
				count += 1
				local tile = BallCard.tile(cards, def, count)
				tiles[item.id] = tile
				tile.button.Activated:Connect(function()
					selectedItem = item
					message = nil
					refresh()
				end)
			end
		end
		empty.Visible = count == 0
		hint.Visible = count == 0
		for name, b in tabs do
			b.BackgroundColor3 = if name == activeTab then C.Orange else C.PanelDark
		end
		refresh()
	end

	local function inArea(): boolean
		local root = Workspace:FindFirstChild("BallArena")
		local lobby = root and root:FindFirstChild("MainLobby")
		local area = lobby and lobby:FindFirstChild("ShopArea")
		local c = player.Character
		local hrp = c and c:FindFirstChild("HumanoidRootPart")
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		if not area or not hrp or not hum or hum.Health <= 0 then
			return false
		end
		local p = area.CFrame:PointToObjectSpace(hrp.Position)
		return math.abs(p.X) <= area.Size.X / 2
			and math.abs(p.Y) <= area.Size.Y / 2
			and math.abs(p.Z) <= area.Size.Z / 2
	end
	local function closeStore()
		gui.Enabled = false
		shade.Visible = false
	end
	window.close.Activated:Connect(closeStore)
	shade.Activated:Connect(closeStore)
	for name, b in tabs do
		b.Activated:Connect(function()
			activeTab = name
			render()
		end)
	end
	PPS.PromptTriggered:Connect(function(prompt, triggerPlayer)
		if triggerPlayer and triggerPlayer ~= player then
			return
		end
		if prompt.Name ~= "OpenBallStore" or State.InMatch() or not inArea() then
			return
		end
		activeTab = "All"
		render()
		gui.Enabled = true
		window.open(true)
	end)
	State.OnChanged(function(match)
		if match then
			closeStore()
		end
	end)
	player.CharacterAdded:Connect(closeStore)
	player.CharacterRemoving:Connect(closeStore)
	UIS.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.Escape and gui.Enabled then
			closeStore()
		end
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.15 then
			return
		end
		elapsed = 0
		if gui.Enabled and (State.InMatch() or not inArea()) then
			closeStore()
		end
		local root = Workspace:FindFirstChild("BallArena")
		local lobby = root and root:FindFirstChild("MainLobby")
		local counter = lobby and lobby:FindFirstChild("StoreInteraction")
		local prompt = counter and counter:FindFirstChild("OpenBallStore")
		if prompt then
			prompt.Enabled = not State.InMatch() and not gui.Enabled
		end
	end)
	render()
end

return Store
