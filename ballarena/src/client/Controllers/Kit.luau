--[[
	Kit: the shared look and feel of every menu. One place for the cartoon style:

	  colours       Kit.C.<name>, read from Config.Theme
	  builders      label (chunky white text with a thick dark outline), button (big,
	                rounded, outlined, bounces when pressed), window (pop-in panel with a
	                title and a round close button), coin (the golden ball coin icon)
	  animations    pop, shake
	  celebrations  confetti, starBurst, flyCoins (coins fly to the coin counter)
	  sounds        Kit.sound("Click"), from Config.Sounds

	Sizes are in pixels inside a container that Kit.autoScale shrinks or grows with the
	screen, so menus stay readable on phones and big monitors.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Config"))
local Theme = Config.Theme

local Kit = {}

Kit.Font = Enum.Font.FredokaOne

local C = {}
for name, value in Theme do
	if type(value[1]) == "number" then
		C[name] = Color3.fromRGB(value[1], value[2], value[3])
	end
end
Kit.C = C

Kit.CONFETTI = { C.Red, C.Orange, C.Yellow, C.Green, C.Blue, C.Purple, C.Pink }

---------------------------------------------------------------------------
-- Builders
---------------------------------------------------------------------------

function Kit.make(class: string, parent: Instance?, props: { [string]: any }?)
	local inst = Instance.new(class)
	for k, v in props or {} do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

function Kit.corner(obj: Instance, radius: number?)
	return Kit.make("UICorner", obj, { CornerRadius = UDim.new(0, radius or 14) })
end

-- A thick dark outline around a frame or button.
function Kit.outline(obj: Instance, thickness: number?, color: Color3?)
	return Kit.make("UIStroke", obj, {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color or C.Outline,
		Thickness = thickness or 3,
	})
end

-- A soft top-to-bottom shade that makes flat colours look like chunky plastic.
function Kit.shade(obj: Instance)
	return Kit.make("UIGradient", obj, {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(214, 220, 236)),
	})
end

--[[
	Chunky text: white, with a thick dark outline. Options (all optional):
	  Text, Size, Position, AnchorPoint, Color, MaxText (largest text size), Align
	  ("Left"/"Right"/"Center"), Name, LayoutOrder, ZIndex, Wrap (default true),
	  Outline (false for plain text, or a thickness)
]]
function Kit.label(parent: Instance?, o: { [string]: any }): TextLabel
	local item = Kit.make("TextLabel", nil, {
		Name = o.Name or "Label",
		Text = o.Text or "",
		Size = o.Size or UDim2.fromScale(1, 1),
		Position = o.Position or UDim2.new(),
		AnchorPoint = o.AnchorPoint or Vector2.zero,
		BackgroundTransparency = 1,
		Font = Kit.Font,
		TextColor3 = o.Color or C.Ink,
		TextScaled = true,
		TextWrapped = o.Wrap ~= false,
		TextXAlignment = Enum.TextXAlignment[o.Align or "Center"],
		LayoutOrder = o.LayoutOrder or 0,
		ZIndex = o.ZIndex or 1,
	})
	Kit.make("UITextSizeConstraint", item, { MaxTextSize = o.MaxText or 22, MinTextSize = 8 })
	if o.Outline ~= false then
		Kit.make("UIStroke", item, {
			Color = C.Outline,
			Thickness = if type(o.Outline) == "number"
				then o.Outline
				else math.clamp((o.MaxText or 22) / 9, 1.6, 4),
		})
	end
	item.Parent = parent
	return item
end

-- Tween a UIScale from `from` back to 1 with a bounce.
function Kit.pop(obj: Instance, from: number?, seconds: number?)
	local scale = obj:FindFirstChild("PopScale") :: UIScale?
	if not scale then
		scale = Kit.make("UIScale", obj, { Name = "PopScale" })
	end
	(scale :: UIScale).Scale = from or 0.7
	TweenService:Create(
		scale :: UIScale,
		TweenInfo.new(seconds or 0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
end

-- A quick left-right wiggle (wrong action, big hit, jackpot).
function Kit.shake(obj: GuiObject, degrees: number?)
	local d = degrees or 6
	local base = obj:GetAttribute("BaseRotation") or obj.Rotation
	obj:SetAttribute("BaseRotation", base)
	task.spawn(function()
		for i = 1, 6 do
			obj.Rotation = base + (if i % 2 == 0 then d else -d) * (1 - i / 7)
			task.wait(0.04)
		end
		obj.Rotation = base
	end)
end

--[[
	A big rounded button with a thick dark outline. Its text lives in a child label
	(so it can have its own outline): change it with Kit.setText(button, "...").
	Options: Text, Size, Position, AnchorPoint, Color, MaxText, Name, LayoutOrder, Radius,
	Sound (default "Click", false for none)
]]
function Kit.button(parent: Instance?, o: { [string]: any }): TextButton
	local item = Kit.make("TextButton", nil, {
		Name = o.Name or "Button",
		Text = "",
		Size = o.Size or UDim2.fromOffset(160, 48),
		Position = o.Position or UDim2.new(),
		AnchorPoint = o.AnchorPoint or Vector2.zero,
		BackgroundColor3 = o.Color or C.PanelDark,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		LayoutOrder = o.LayoutOrder or 0,
		ZIndex = o.ZIndex or 1,
	})
	Kit.corner(item, o.Radius or 14)
	Kit.outline(item, 3)
	Kit.shade(item)
	Kit.label(item, {
		Name = "Label",
		Text = o.Text or "",
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(1, -14, 1, -10),
		MaxText = o.MaxText or 20,
		ZIndex = (o.ZIndex or 1) + 1,
	})
	local scale = Kit.make("UIScale", item, { Name = "PopScale" })
	local function to(value: number, seconds: number)
		TweenService:Create(
			scale,
			TweenInfo.new(seconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = value }
		):Play()
	end
	item.MouseEnter:Connect(function()
		if item.Active then
			to(1.05, 0.12)
		end
	end)
	item.MouseLeave:Connect(function()
		to(1, 0.12)
	end)
	item.MouseButton1Down:Connect(function()
		to(0.92, 0.08)
	end)
	item.MouseButton1Up:Connect(function()
		to(1, 0.2)
	end)
	item.Activated:Connect(function()
		if o.Sound ~= false then
			Kit.sound(o.Sound or "Click")
		end
		scale.Scale = 0.9
		to(1, 0.25)
	end)
	item.Parent = parent
	return item
end

function Kit.setText(button: Instance, text: string)
	local label = button:FindFirstChild("Label")
	if label then
		(label :: TextLabel).Text = text
	end
end

-- Grey out a button that can't be used right now.
function Kit.setEnabled(button: TextButton, enabled: boolean, color: Color3?)
	button.Active = enabled
	button.Selectable = enabled
	button.BackgroundColor3 = if enabled
		then (color or button.BackgroundColor3)
		else Color3.fromRGB(150, 162, 190)
end

-- The coin: a golden ball.
function Kit.coin(parent: Instance?, size: number): Frame
	local coin = Kit.make("Frame", nil, {
		Name = "Coin",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Color3.fromRGB(255, 204, 51),
		BorderSizePixel = 0,
	})
	Kit.corner(coin, size)
	Kit.outline(coin, math.max(2, size / 14))
	local inner = Kit.make("Frame", coin, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.72, 0.72),
		BackgroundColor3 = Color3.fromRGB(255, 232, 110),
		BorderSizePixel = 0,
	})
	Kit.corner(inner, size)
	-- A small shine, so it reads as a golden ball
	local shine = Kit.make("Frame", coin, {
		Name = "Shine",
		Position = UDim2.fromScale(0.2, 0.16),
		Size = UDim2.fromScale(0.26, 0.2),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	})
	Kit.corner(shine, size)
	coin.Parent = parent
	return coin
end

-- A rarity badge: a rounded pill in the rarity colour.
function Kit.badge(parent: Instance?, text: string, color: Color3, size: UDim2?): Frame
	local badge = Kit.make("Frame", nil, {
		Name = "Badge",
		Size = size or UDim2.fromOffset(96, 24),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
	})
	Kit.corner(badge, 12)
	Kit.outline(badge, 2.5)
	Kit.label(badge, {
		Name = "Text",
		Text = text,
		MaxText = 15,
		Size = UDim2.new(1, -8, 1, -2),
		Position = UDim2.fromOffset(4, 1),
	})
	badge.Parent = parent
	return badge
end

--[[
	A pop-in window: a dimmed backdrop (click it to close), a blue panel with a thick
	outline, a big yellow title and a round red close button.

	The panel is laid out in pixels at `designSize` and then scaled as a whole to fit
	the screen, so a window looks the same on a phone as on a monitor, only smaller.
	Returns { shade, panel, title, close, open = function(visible) }.
	The space below the title starts at y = 62.
]]
function Kit.window(gui: LayerCollector, name: string, titleText: string, designSize: Vector2)
	local shade = Kit.make("TextButton", gui, {
		Name = "Backdrop",
		Text = "",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(20, 40, 90),
		BackgroundTransparency = 0.45,
		AutoButtonColor = false,
		Visible = false,
	})
	local panel = Kit.make("Frame", shade, {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(designSize.X, designSize.Y),
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		Active = true,
	})
	Kit.corner(panel, 24)
	Kit.outline(panel, 5)
	Kit.make("UIGradient", panel, {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 214, 250)),
	})
	local fit = Kit.make("UIScale", panel, { Name = "FitScale" })
	local function fitScale(): number
		local size = gui.AbsoluteSize
		local camera = Workspace.CurrentCamera
		if (size.X < 1 or size.Y < 1) and camera then
			size = camera.ViewportSize -- a disabled ScreenGui can report no size
		end
		if size.X < 1 or size.Y < 1 then
			return 1
		end
		return math.clamp(math.min(size.X * 0.96 / designSize.X, size.Y * 0.94 / designSize.Y), 0.3, 1.3)
	end
	fit.Scale = fitScale()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		fit.Scale = fitScale()
	end)
	local title = Kit.label(panel, {
		Name = "Title",
		Text = titleText,
		Position = UDim2.fromOffset(18, 8),
		Size = UDim2.new(1, -90, 0, 44),
		MaxText = 34,
		Align = "Left",
		Color = C.Highlight,
	})
	local close = Kit.button(panel, {
		Name = "Close",
		Text = "X",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 8),
		Size = UDim2.fromOffset(46, 46),
		Color = C.Danger,
		Radius = 23,
		MaxText = 24,
	})
	local window = { shade = shade, panel = panel, title = title, close = close }
	function window.open(visible: boolean)
		if visible and not shade.Visible then
			local goal = fitScale()
			fit.Scale = goal * 0.75
			TweenService:Create(
				fit,
				TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = goal }
			):Play()
			Kit.sound("Open")
		end
		shade.Visible = visible
	end
	return window
end

-- Keeps a pixel-sized container readable on every screen: phones shrink it, 4K grows it.
function Kit.autoScale(container: Instance, designHeight: number?)
	local scale = Kit.make("UIScale", container, { Name = "ScreenScale" })
	local function refresh()
		local camera = Workspace.CurrentCamera
		local height = if camera then camera.ViewportSize.Y else 720
		scale.Scale = math.clamp(height / (designHeight or 720), 0.62, 1.5)
	end
	refresh()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
	end
	return scale
end

---------------------------------------------------------------------------
-- Sounds
---------------------------------------------------------------------------

local sounds: { [string]: Sound } = {}
local lastPlayed: { [string]: number } = {}

local function soundFolder(): Instance
	local folder = SoundService:FindFirstChild("BallArenaSounds")
	if not folder then
		folder = Kit.make("Folder", SoundService, { Name = "BallArenaSounds" })
		for name, spec in Config.Sounds.List do
			if spec.id ~= "" then
				sounds[name] = Kit.make("Sound", folder, {
					Name = name,
					SoundId = spec.id,
					Volume = (spec.volume or 0.5) * Config.Sounds.Volume,
					PlaybackSpeed = spec.pitch or 1,
				})
			end
		end
	end
	return folder :: Instance
end

-- Plays a sound from Config.Sounds by name. Very quick repeats are skipped.
function Kit.sound(name: string, pitch: number?)
	if not Config.Sounds.Enabled then
		return
	end
	soundFolder()
	local sound = sounds[name]
	local now = os.clock()
	if not sound or now - (lastPlayed[name] or 0) < 0.05 then
		return
	end
	lastPlayed[name] = now
	if pitch then
		sound.PlaybackSpeed = (Config.Sounds.List[name].pitch or 1) * pitch
	end
	SoundService:PlayLocalSound(sound)
end

---------------------------------------------------------------------------
-- Celebrations (drawn on their own layer above every menu)
---------------------------------------------------------------------------

local layer: ScreenGui? = nil

local function juiceLayer(): ScreenGui
	if not layer or not layer.Parent then
		layer = Kit.make("ScreenGui", Players.LocalPlayer:WaitForChild("PlayerGui"), {
			Name = "BallArenaJuice",
			ResetOnSpawn = false,
			DisplayOrder = 100,
			ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		})
	end
	return layer :: ScreenGui
end

local function star(parent: Instance, size: number, color: Color3?): TextLabel
	local s = Kit.label(parent, {
		Name = "Star",
		Text = "★",
		Color = color or C.Yellow,
		MaxText = size,
		Size = UDim2.fromOffset(size, size),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Outline = 2,
	})
	return s
end

-- Paper confetti (and stars) raining down the whole screen for about three seconds.
function Kit.confetti(amount: number?, withStars: boolean?)
	local gui = juiceLayer()
	local size = gui.AbsoluteSize
	local pieces = {}
	for i = 1, amount or 60 do
		local piece: GuiObject
		if withStars and i % 4 == 0 then
			piece = star(gui, math.random(22, 38))
		else
			piece = Kit.make("Frame", gui, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(math.random(9, 15), math.random(6, 10)),
				BackgroundColor3 = Kit.CONFETTI[math.random(#Kit.CONFETTI)],
				BorderSizePixel = 0,
			})
			Kit.corner(piece, 2)
		end
		pieces[i] = {
			gui = piece,
			x = math.random() * size.X,
			y = -20 - math.random() * size.Y * 0.5,
			vx = (math.random() - 0.5) * 140,
			vy = 260 + math.random() * 320,
			spin = (math.random() - 0.5) * 720,
			sway = math.random() * 6,
		}
	end
	local started = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		local age = os.clock() - started
		for _, p in pieces do
			p.y += p.vy * dt
			p.x += (p.vx + math.sin(age * 5 + p.sway) * 60) * dt
			p.gui.Position = UDim2.fromOffset(p.x, p.y)
			p.gui.Rotation += p.spin * dt
		end
		if age > 3.4 then
			connection:Disconnect()
			for _, p in pieces do
				p.gui:Destroy()
			end
		end
	end)
end

-- Stars shooting out from the middle of a GUI object (a reward, a purchase).
function Kit.starBurst(from: GuiObject | Vector2, amount: number?, color: Color3?)
	local gui = juiceLayer()
	local centre = if typeof(from) == "Vector2"
		then from
		else (from :: GuiObject).AbsolutePosition + (from :: GuiObject).AbsoluteSize / 2
	local count = amount or 10
	for i = 1, count do
		local s = star(gui, math.random(20, 34), color)
		s.Position = UDim2.fromOffset(centre.X, centre.Y)
		local angle = i / count * math.pi * 2 + math.random() * 0.4
		local reach = 90 + math.random() * 90
		local goal = UDim2.fromOffset(centre.X + math.cos(angle) * reach, centre.Y + math.sin(angle) * reach)
		local tween = TweenService:Create(
			s,
			TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = goal, Rotation = 180, TextTransparency = 1 }
		)
		tween:Play()
		local stroke = s:FindFirstChildOfClass("UIStroke")
		if stroke then
			TweenService:Create(stroke, TweenInfo.new(0.55), { Transparency = 1 }):Play()
		end
		task.delay(0.6, function()
			s:Destroy()
		end)
	end
end

Kit.CoinTarget = nil :: GuiObject? -- the coin icon in the wallet; set by EconomyUI

-- Coins pop out of `from` (default: the middle of the screen) and fly to the counter.
function Kit.flyCoins(amount: number?, from: Vector2?)
	local target = Kit.CoinTarget
	if not target then
		return
	end
	local gui = juiceLayer()
	local start = from or gui.AbsoluteSize / 2
	local count = math.clamp(amount or 8, 1, 16)
	for i = 1, count do
		local coin = Kit.coin(gui, 30)
		coin.AnchorPoint = Vector2.new(0.5, 0.5)
		coin.Position = UDim2.fromOffset(start.X, start.Y)
		local spread = Vector2.new((math.random() - 0.5) * 180, (math.random() - 0.5) * 140)
		task.delay((i - 1) * 0.05, function()
			local out = TweenService:Create(
				coin,
				TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = UDim2.fromOffset(start.X + spread.X, start.Y + spread.Y) }
			)
			out:Play()
			task.wait(0.3)
			local goal = (target :: GuiObject).AbsolutePosition + (target :: GuiObject).AbsoluteSize / 2
			TweenService:Create(
				coin,
				TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = UDim2.fromOffset(goal.X, goal.Y), Size = UDim2.fromOffset(18, 18) }
			):Play()
			task.wait(0.46)
			coin:Destroy()
			Kit.sound("Coin", 1 + i * 0.04)
			Kit.pop(target :: GuiObject, 1.3, 0.2)
		end)
	end
end

return Kit
