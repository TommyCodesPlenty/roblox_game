--[[
	InventoryController: the Ball Bag. Shows every ball you own and lets you choose the
	three you take into an arena.

	  Top row     your arena loadout: three slots, each showing the toy ball in it
	  Left        every ball you own, as cards (rarity colour, how many, which slot)
	  Right       the selected ball in detail: a large model, rarity, how many you own,
	              what it does, health and damage bars, ability and dispenser chance

	Everything shown comes from attributes the server sets on the player (BallInventory,
	BallLoadout, ...). Changes are asked of the server (SetLoadoutSlot) and only shown
	once the server has confirmed them.

	InventoryController.Open(ballId?) opens the bag from another menu (the dispenser
	uses it to show the ball you just won).
]]

local Players = game:GetService("Players")
local Http = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(script.Parent.State)
local Kit = require(script.Parent.Kit)
local BallCard = require(script.Parent.BallCard)
local Shared = ReplicatedStorage:WaitForChild("BallArena")
local Economy = require(Shared.Economy)
local Visuals = require(Shared.BallVisuals)
local Rules = require(Shared.Loadout)

local Inventory = {}
local started = false
local C = Kit.C
local openBag: ((id: string?) -> ())? = nil

local function decode(value)
	local ok, t = pcall(Http.JSONDecode, Http, value or "{}")
	return if ok and type(t) == "table" then t else {}
end

function Inventory.Open(id: string?)
	if openBag then
		openBag(id)
	end
end

function Inventory.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	local pg = player:WaitForChild("PlayerGui")
	if pg:FindFirstChild("BallInventoryUI") then
		return
	end
	local balls = State.Config.Balls
	local odds = Economy.GetOdds(balls)
	local remote = Shared:WaitForChild("SetLoadoutSlot")
	local gui = Kit.make("ScreenGui", pg, {
		Name = "BallInventoryUI",
		ResetOnSpawn = false,
		DisplayOrder = 60,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	gui:SetAttribute("Open", false)

	-- The bag button on the left edge, with a reminder bubble beside it
	local dock = Kit.make("Frame", gui, {
		Name = "BagDock",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.4, 0),
		Size = UDim2.fromOffset(300, 84),
		BackgroundTransparency = 1,
	})
	Kit.autoScale(dock)
	local bag = Kit.button(dock, {
		Name = "BallBag",
		Text = "",
		Size = UDim2.fromOffset(76, 84),
		Color = C.Orange,
		Radius = 18,
		Sound = "Open",
	})
	local handle = Kit.make("Frame", bag, {
		Position = UDim2.fromOffset(26, 8),
		Size = UDim2.fromOffset(24, 18),
		BackgroundTransparency = 1,
		ZIndex = 2,
	})
	Kit.corner(handle, 9)
	Kit.outline(handle, 4, C.White)
	local sack = Kit.make("Frame", bag, {
		Position = UDim2.fromOffset(14, 20),
		Size = UDim2.fromOffset(48, 36),
		BackgroundColor3 = C.Purple,
		BorderSizePixel = 0,
		ZIndex = 3,
	})
	Kit.corner(sack, 12)
	Kit.outline(sack, 3)
	for i = 1, 3 do
		local dot = Kit.make("Frame", sack, {
			Position = UDim2.fromOffset(6 + (i - 1) * 13, 13),
			Size = UDim2.fromOffset(10, 10),
			BackgroundColor3 = ({ C.Yellow, C.Green, C.Pink })[i],
			BorderSizePixel = 0,
			ZIndex = 4,
		})
		Kit.corner(dot, 8)
	end
	Kit.label(bag, {
		Name = "Caption",
		Text = "BAG",
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 0, 22),
		MaxText = 17,
		ZIndex = 4,
	})
	local warning = Kit.make("Frame", dock, {
		Name = "LoadoutWarning",
		Position = UDim2.fromOffset(88, 10),
		Size = UDim2.fromOffset(210, 64),
		BackgroundColor3 = C.White,
		BorderSizePixel = 0,
	})
	Kit.corner(warning, 16)
	Kit.outline(warning, 3)
	local warningText = Kit.label(warning, {
		Name = "Text",
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.new(1, -16, 1, -8),
		MaxText = 15,
		Color = C.Outline,
		Outline = false,
	})

	local window = Kit.window(gui, "Panel", "My Ball Bag", Vector2.new(900, 560))
	local shade, panel = window.shade, window.panel

	-- Loadout slots
	local slotFrame = Kit.make("Frame", panel, {
		Name = "LoadoutSlots",
		Position = UDim2.fromOffset(14, 60),
		Size = UDim2.new(1, -28, 0, 80),
		BackgroundTransparency = 1,
	})
	local slots = {}
	for i = 1, 3 do
		local cell = Kit.make("Frame", slotFrame, {
			Name = "Slot" .. i,
			Position = UDim2.new((i - 1) / 3, 4, 0, 0),
			Size = UDim2.new(1 / 3, -8, 1, 0),
			BackgroundTransparency = 1,
		})
		local select = Kit.make("TextButton", cell, {
			Name = "Select",
			Text = "",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.PanelDark,
			AutoButtonColor = false,
			BorderSizePixel = 0,
		})
		Kit.corner(select, 16)
		local border = Kit.outline(select, 3)
		Kit.shade(select)
		local view = Kit.make("ViewportFrame", select, {
			Name = "Preview",
			Position = UDim2.fromOffset(6, 4),
			Size = UDim2.fromOffset(72, 72),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(215, 215, 225),
			LightDirection = Vector3.new(-1, -1, -1),
		})
		Kit.label(select, {
			Name = "Caption",
			Text = "SLOT " .. i,
			Position = UDim2.fromOffset(84, 8),
			Size = UDim2.new(1, -140, 0, 20),
			MaxText = 15,
			Align = "Left",
			Color = C.Highlight,
			Outline = 2,
		})
		local name = Kit.label(select, {
			Name = "BallName",
			Position = UDim2.fromOffset(84, 28),
			Size = UDim2.new(1, -140, 0, 30),
			MaxText = 21,
			Align = "Left",
		})
		local rarity = Kit.label(select, {
			Name = "Rarity",
			Position = UDim2.fromOffset(84, 56),
			Size = UDim2.new(1, -140, 0, 16),
			MaxText = 13,
			Align = "Left",
			Outline = 2,
		})
		local clear = Kit.button(cell, {
			Name = "Unequip",
			Text = "X",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(44, 44),
			Color = C.Danger,
			Radius = 22,
			MaxText = 20,
		})
		slots[i] = {
			select = select,
			clear = clear,
			border = border,
			view = view,
			name = name,
			rarity = rarity,
			shown = nil,
		}
	end
	local count = Kit.label(panel, {
		Name = "EquippedCount",
		Position = UDim2.fromOffset(14, 144),
		Size = UDim2.new(1, -28, 0, 26),
		MaxText = 18,
		Align = "Left",
	})

	-- Owned balls
	local grid = Kit.make("ScrollingFrame", panel, {
		Name = "OwnedGrid",
		Position = UDim2.fromOffset(14, 176),
		Size = UDim2.fromOffset(566, 370),
		BackgroundColor3 = C.PanelDeep,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = C.Highlight,
	})
	Kit.corner(grid, 18)
	Kit.outline(grid, 3)
	Kit.make("UIPadding", grid, {
		PaddingTop = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
	})
	Kit.make("UIGridLayout", grid, {
		CellPadding = UDim2.fromOffset(10, 10),
		CellSize = UDim2.fromOffset(126, 146),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})

	-- Selected ball in detail
	local detail = BallCard.detail(panel, "Pick a ball to see what it does")
	detail.frame.Position = UDim2.fromOffset(592, 176)
	detail.frame.Size = UDim2.fromOffset(294, 310)
	local equip = Kit.button(panel, {
		Name = "EquipAction",
		Text = "",
		Position = UDim2.fromOffset(592, 496),
		Size = UDim2.fromOffset(294, 50),
		Color = C.Action,
		MaxText = 22,
	})
	local feedbackText = ""

	local counts, loadout = {}, { "", "", "" }
	local selected, signature = nil, nil
	local cards = {}
	local busy, replacing = false, false
	local render

	local function locked()
		return State.InMatch() or player:GetAttribute("LoadoutLocked") == true
	end
	local function setOpen(open: boolean)
		if open and locked() then
			return
		end
		if open then
			local shop = pg:FindFirstChild("BallStoreUI")
			if shop then
				shop.Enabled = false
			end
			local economy = pg:FindFirstChild("BallEconomyUI")
			if economy and economy:FindFirstChild("Backdrop") then
				economy.Backdrop.Visible = false
			end
		end
		window.open(open)
		gui:SetAttribute("Open", open)
		replacing = false
		if render then
			render()
		end
	end
	local function change(id: string, slot: number)
		if busy or locked() then
			return
		end
		busy = true
		feedbackText = "Saving..."
		render()
		local ok, success, message = pcall(remote.InvokeServer, remote, id, slot)
		busy = false
		replacing = false
		feedbackText = if ok
			then message or (success and "Loadout updated!" or "Please try again.")
			else "The bag is unavailable. Please try again."
		if ok and success then
			Kit.sound("Reward", 1.2)
			Kit.pop(slots[slot].select, 0.85, 0.3)
			if id ~= "" then
				Kit.starBurst(slots[slot].view, 8)
			end
		else
			Kit.shake(equip)
		end
		render()
	end
	local function selectBall(id: string)
		selected = id
		replacing = false
		feedbackText = ""
		render()
	end

	render = function()
		counts = decode(player:GetAttribute("BallInventory"))
		loadout = Rules.Validate(decode(player:GetAttribute("BallLoadout")), counts, balls, false)
		local n = Rules.Count(loadout)
		local ready = player:GetAttribute("InventoryReady") == true
		local blocked = locked()
		local shop = pg:FindFirstChild("BallStoreUI")
		local economy = pg:FindFirstChild("BallEconomyUI")
		local other = economy and economy:FindFirstChild("Backdrop") and economy.Backdrop.Visible
		dock.Visible = not blocked and not shade.Visible and not (shop and shop.Enabled) and not other
		warning.Visible = ready and n < 3
		local message = player:GetAttribute("LoadoutMessage") or ""
		warningText.Text = if message ~= "" then message else `Equip 3 different balls to play ({n}/3)`

		count.Text = if not ready
			then "Loading your bag..."
			elseif replacing then `Tap the slot to swap for {balls[selected].displayName}`
			elseif feedbackText ~= "" then feedbackText
			elseif
				player:GetAttribute("SaveMode") == "Temporary"
			then "Temporary session: changes will not be saved."
			else `ARENA LOADOUT  {n}/3` .. (if n < 3
				then "  ·  fill all three slots to play"
				else "  ·  ready to play!")
		count.TextColor3 = if replacing then C.Highlight else C.Ink

		for i = 1, 3 do
			local id = loadout[i]
			local def = balls[id]
			local slot = slots[i]
			slot.name.Text = if def then def.displayName else "Empty"
			slot.rarity.Text = if def then string.upper(def.rarity) else "tap a ball below"
			slot.rarity.TextColor3 = if def then BallCard.rarityColor(def) else C.InkSoft
			slot.select.Active = not busy
			slot.clear.Visible = def ~= nil and not replacing
			slot.clear.Active = not busy and not blocked
			slot.border.Color = if replacing then C.Highlight else C.Outline
			slot.border.Thickness = if replacing then 5 else 3
			if slot.shown ~= id then
				slot.shown = id
				slot.view:ClearAllChildren()
				if def then
					Visuals.Preview(slot.view, def)
				end
			end
		end

		local ids = {}
		for id, c in counts do
			if balls[id] and type(c) == "number" and c > 0 then
				table.insert(ids, id)
			end
		end
		ids = BallCard.sortedIds(ids)
		local sig = table.concat(ids, ",")
		if sig ~= signature then
			signature = sig
			for _, card in cards do
				card.button:Destroy()
			end
			table.clear(cards)
			for i, id in ids do
				local card = BallCard.tile(grid, balls[id], i)
				cards[id] = card
				card.button.Activated:Connect(function()
					selectBall(id)
				end)
			end
			if not selected or not cards[selected] then
				selected = ids[1]
			end
		end
		for id, card in cards do
			local slot = table.find(loadout, id)
			card.corner.Text = "x" .. tostring(counts[id])
			card.tag.Text = if slot then "IN SLOT " .. slot else string.upper(balls[id].rarity)
			card.tag.TextColor3 = if slot then C.Action else card.rarity
			card.button.BackgroundColor3 = if slot then C.Panel else C.PanelDark
			card.select(id == selected)
		end

		local def = selected and balls[selected]
		detail.set(def, def and { count = counts[selected] or 0, odds = odds[selected] })
		local equipped = selected and table.find(loadout, selected)
		equip.Visible = def ~= nil
		Kit.setText(
			equip,
			if busy
				then "Saving..."
				elseif equipped then "Unequip (slot " .. equipped .. ")"
				elseif n < 3 then "Equip in slot " .. table.find(loadout, "")
				elseif replacing then "Tap a slot above"
				else "Swap into a slot"
		)
		Kit.setEnabled(equip, ready and not busy and not blocked, if equipped then C.Danger else C.Action)
	end

	for i = 1, 3 do
		slots[i].select.Activated:Connect(function()
			Kit.sound("Click")
			if replacing and selected then
				change(selected, i)
			elseif loadout[i] ~= "" then
				selectBall(loadout[i])
			end
		end)
		slots[i].clear.Activated:Connect(function()
			change("", i)
		end)
	end
	equip.Activated:Connect(function()
		if busy or not selected or locked() then
			return
		end
		local slot = table.find(loadout, selected)
		if slot then
			change("", slot)
		else
			local empty = table.find(loadout, "")
			if empty then
				change(selected, empty)
			else
				replacing = true
				render()
			end
		end
	end)
	openBag = function(id: string?)
		setOpen(true)
		if id and shade.Visible then
			selected = id
			render()
		end
	end
	bag.Activated:Connect(function()
		setOpen(true)
	end)
	window.close.Activated:Connect(function()
		setOpen(false)
	end)
	shade.Activated:Connect(function()
		setOpen(false)
	end)
	UIS.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.Escape and shade.Visible then
			setOpen(false)
		end
	end)
	for _, attr in { "BallInventory", "BallLoadout", "InventoryReady", "SaveMode", "LoadoutMessage" } do
		player:GetAttributeChangedSignal(attr):Connect(render)
	end
	player:GetAttributeChangedSignal("LoadoutLocked"):Connect(function()
		if locked() then
			setOpen(false)
		else
			render()
		end
	end)
	State.OnChanged(function(m)
		if m then
			setOpen(false)
		else
			render()
		end
	end)
	player.CharacterAdded:Connect(function()
		setOpen(false)
	end)
	player.CharacterRemoving:Connect(function()
		setOpen(false)
	end)
	local function watch(child)
		if child.Name == "BallStoreUI" then
			child:GetPropertyChangedSignal("Enabled"):Connect(function()
				if child.Enabled then
					setOpen(false)
				else
					render()
				end
			end)
		elseif child.Name == "BallEconomyUI" then
			local backdrop = child:WaitForChild("Backdrop", 5)
			if backdrop then
				backdrop:GetPropertyChangedSignal("Visible"):Connect(function()
					if backdrop.Visible then
						setOpen(false)
					else
						render()
					end
				end)
			end
		end
	end
	pg.ChildAdded:Connect(watch)
	for _, child in pg:GetChildren() do
		watch(child)
	end
	render()
end

return Inventory
