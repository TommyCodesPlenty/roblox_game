--[[
	AimController: choosing the launch direction during the Aiming phase.

	  Desktop: the arrow follows the mouse (projected onto the arena plane). Click the
	           playfield, press Space/Enter, or press CONFIRM to lock it in.
	  Mobile:  drag inside the "drag to aim" pad (bottom right), then press CONFIRM.

	The arrow is drawn only on this client, and the direction is only sent when you
	confirm, so the opponent never sees it. If you don't confirm in time, the server
	launches you towards the opponent's starting position (the default arrow).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(script.Parent.State)
local Net = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Net"))

local AimController = {}

local Config = State.Config
local player = Players.LocalPlayer

local aim = Vector2.new(1, 0)
local confirmedFor = nil -- "matchId:round" once confirmed locally
local arrowFolder: Folder
local shaft: Part
local head: Part
local gui: ScreenGui
local confirmButton: TextButton
local hint: TextLabel
local touchPad: Frame
local touchKnob: Frame
local dragInput: InputObject? = nil
local dragStart: Vector2? = nil

local function key(m): string
	return `{m.matchId}:{m.round}`
end

local function isAiming(): boolean
	local m = State.match
	return m ~= nil and m.phase == "Aiming"
end

local function isConfirmed(): boolean
	local m = State.match
	return m ~= nil and (confirmedFor == key(m) or (m.aimConfirmed and m.aimConfirmed[m.mySide]))
end

local function myStart(): Vector2
	local m = State.match
	local s = Config.Combat.StartPositions[m and m.mySide or 1]
	return Vector2.new(s.x, s.y)
end

local function setAim(v: Vector2)
	if v.Magnitude > 0.05 then
		aim = v.Unit
	end
end

local function confirm()
	local m = State.match
	if not isAiming() or isConfirmed() then
		return
	end
	confirmedFor = key(m)
	Net.Request:FireServer("Aim", m.matchId, m.round, aim.X, aim.Y)
end

local OUTLINE = Color3.fromRGB(22, 30, 72)

-- Thick dark outline: around a frame or button, or around the letters of a label.
local function outline(target: Instance, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = OUTLINE
	stroke.Thickness = thickness
	if not target:IsA("TextLabel") then
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	stroke.Parent = target
end

local function makeArrowPart(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.Parent = arrowFolder
	return p
end

local function buildGui()
	gui = Instance.new("ScreenGui")
	gui.Name = "BallArenaAim"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 6
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	confirmButton = Instance.new("TextButton")
	confirmButton.Name = "Confirm"
	confirmButton.AnchorPoint = Vector2.new(0.5, 1)
	confirmButton.Position = UDim2.new(0.5, 0, 1, -12)
	confirmButton.Size = UDim2.new(0.22, 0, 0.09, 0)
	confirmButton.BackgroundColor3 = Color3.fromRGB(88, 214, 80)
	confirmButton.AutoButtonColor = false
	confirmButton.TextColor3 = Color3.new(1, 1, 1)
	confirmButton.TextStrokeColor3 = OUTLINE
	confirmButton.TextStrokeTransparency = 0
	confirmButton.Font = Enum.Font.FredokaOne
	confirmButton.TextScaled = true
	confirmButton.Text = "CONFIRM"
	confirmButton.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.3, 0)
	c.Parent = confirmButton
	outline(confirmButton, 4)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.14, 0)
	pad.PaddingBottom = UDim.new(0.14, 0)
	pad.Parent = confirmButton
	local sc = Instance.new("UISizeConstraint")
	sc.MinSize = Vector2.new(140, 44)
	sc.MaxSize = Vector2.new(320, 70)
	sc.Parent = confirmButton
	confirmButton.Activated:Connect(confirm)

	hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -90)
	hint.Size = UDim2.new(0.6, 0, 0, 28)
	hint.BackgroundTransparency = 1
	hint.TextColor3 = Color3.new(1, 1, 1)
	hint.Font = Enum.Font.FredokaOne
	outline(hint, 2.5)
	hint.TextScaled = true
	hint.Text = ""
	hint.Parent = gui

	-- Mobile aiming region
	touchPad = Instance.new("Frame")
	touchPad.Name = "AimPad"
	touchPad.AnchorPoint = Vector2.new(1, 1)
	touchPad.Position = UDim2.new(1, -16, 1, -16)
	touchPad.Size = UDim2.fromScale(0.26, 0.42)
	touchPad.BackgroundColor3 = Color3.fromRGB(62, 150, 255)
	touchPad.BackgroundTransparency = 0.25
	touchPad.Active = true
	touchPad.Visible = false
	touchPad.Parent = gui
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 1
	ratio.Parent = touchPad
	local pc = Instance.new("UICorner")
	pc.CornerRadius = UDim.new(0.5, 0)
	pc.Parent = touchPad
	outline(touchPad, 4)
	local padLabel = Instance.new("TextLabel")
	padLabel.Size = UDim2.new(1, 0, 0.18, 0)
	padLabel.Position = UDim2.fromScale(0, 0.06)
	padLabel.BackgroundTransparency = 1
	padLabel.TextColor3 = Color3.new(1, 1, 1)
	padLabel.Font = Enum.Font.FredokaOne
	outline(padLabel, 2)
	padLabel.TextScaled = true
	padLabel.Text = "DRAG TO AIM"
	padLabel.Parent = touchPad
	touchKnob = Instance.new("Frame")
	touchKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	touchKnob.Position = UDim2.fromScale(0.5, 0.5)
	touchKnob.Size = UDim2.fromScale(0.25, 0.25)
	touchKnob.BackgroundColor3 = Color3.fromRGB(255, 221, 51)
	touchKnob.Parent = touchPad
	outline(touchKnob, 3)
	local kc = Instance.new("UICorner")
	kc.CornerRadius = UDim.new(0.5, 0)
	kc.Parent = touchKnob

	touchPad.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and isAiming() and not isConfirmed() then
			dragInput = input
			dragStart = touchPad.AbsolutePosition + touchPad.AbsoluteSize / 2
		end
	end)
end

local function updateTouch(input: InputObject)
	if input ~= dragInput or not dragStart then
		return
	end
	local p = Vector2.new(input.Position.X, input.Position.Y)
	local delta = p - dragStart
	if delta.Magnitude > 6 then
		-- Screen Y grows downwards; arena Y grows upwards. Screen X = arena X (front camera).
		setAim(Vector2.new(delta.X, -delta.Y))
	end
	local half = touchPad.AbsoluteSize.X / 2
	local clamped = if delta.Magnitude > half then delta.Unit * half else delta
	touchKnob.Position = UDim2.new(0.5, clamped.X, 0.5, clamped.Y)
end

-- Mouse position projected onto the arena plane, in arena-local X/Y (or nil).
local function mouseOnPlane(): Vector2?
	local origin = State.Origin()
	local camera = Workspace.CurrentCamera
	if not origin or not camera then
		return nil
	end
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local normal = origin.LookVector -- arena-local -Z; the plane is local Z = 0
	local denom = ray.Direction:Dot(normal)
	if math.abs(denom) < 1e-6 then
		return nil
	end
	local t = (origin.Position - ray.Origin):Dot(normal) / denom
	if t < 0 then
		return nil
	end
	local hit = ray.Origin + ray.Direction * t
	local lp = origin:PointToObjectSpace(hit)
	return Vector2.new(lp.X, lp.Y)
end

-- True while the mouse is over the CONFIRM button (so reaching for it doesn't move the aim)
local function mouseOverButton(): boolean
	if not confirmButton.Visible then
		return false
	end
	local inset = GuiService:GetGuiInset()
	local m = UserInputService:GetMouseLocation() - inset
	local pos, size = confirmButton.AbsolutePosition, confirmButton.AbsoluteSize
	local pad = 30
	return m.X >= pos.X - pad
		and m.X <= pos.X + size.X + pad
		and m.Y >= pos.Y - pad
		and m.Y <= pos.Y + size.Y + pad
end

local function mouseOverField(): Vector2?
	if mouseOverButton() then
		return nil
	end
	local p = mouseOnPlane()
	if not p then
		return nil
	end
	local c = Config.Combat
	if math.abs(p.X) <= c.FieldWidth / 2 + 2 and math.abs(p.Y) <= c.FieldHeight / 2 + 2 then
		return p
	end
	return nil
end

local function drawArrow()
	local origin = State.Origin()
	local show = isAiming() and origin ~= nil
	arrowFolder.Parent = if show then (Workspace.CurrentCamera or Workspace) else nil
	if not show then
		return
	end
	local start = myStart()
	local r = Config.Combat.BallRadius
	local length = 9
	local from = start + aim * (r + 0.3)
	local mid = from + aim * (length / 2)
	local angle = math.atan2(aim.Y, aim.X)
	local color = if isConfirmed() then Color3.fromRGB(70, 230, 120) else Color3.fromRGB(255, 230, 60)
	shaft.Size = Vector3.new(length, 0.6, 0.6)
	shaft.CFrame = origin * CFrame.new(mid.X, mid.Y, 0.5) * CFrame.Angles(0, 0, angle)
	shaft.Color = color
	local tip = from + aim * (length + 0.6)
	head.CFrame = origin * CFrame.new(tip.X, tip.Y, 0.5) * CFrame.Angles(0, 0, angle + math.pi / 4)
	head.Color = color
end

local function onStateChanged(new, old)
	if new and new.phase == "Aiming" and (not old or old.phase ~= "Aiming" or old.round ~= new.round) then
		local a = new.myAim
		aim = if a then Vector2.new(a[1], a[2]) else Vector2.new(new.mySide == 1 and 1 or -1, 0)
		dragInput, dragStart = nil, nil
		if touchKnob then
			touchKnob.Position = UDim2.fromScale(0.5, 0.5)
		end
	end
end

function AimController.Start()
	arrowFolder = Instance.new("Folder")
	arrowFolder.Name = "BallArenaAimArrow"
	shaft = makeArrowPart("Shaft", Vector3.new(9, 0.6, 0.6))
	head = makeArrowPart("Head", Vector3.new(1.8, 1.8, 0.6))
	buildGui()

	State.OnChanged(onStateChanged)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not isAiming() or isConfirmed() then
			return
		end
		if processed then
			return -- typing in chat, clicking a button, etc.
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return then
			confirm()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			local p = mouseOverField()
			if p then
				setAim(p - myStart())
				confirm()
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			updateTouch(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == dragInput then
			dragInput = nil
		end
	end)

	RunService.RenderStepped:Connect(function()
		local aiming = isAiming()
		gui.Enabled = aiming
		if aiming then
			local confirmed = isConfirmed()
			local touch = UserInputService.TouchEnabled
			touchPad.Visible = touch and not confirmed
			confirmButton.Visible = not confirmed
			if confirmed then
				hint.Text = "Direction locked. Waiting for opponent..."
			elseif touch and not UserInputService.MouseEnabled then
				hint.Text = "Drag the pad to aim, then CONFIRM"
			else
				hint.Text = "Move the mouse to aim. Click the arena or CONFIRM"
			end
			if not confirmed and UserInputService.MouseEnabled and not dragInput then
				local p = mouseOverField()
				if p then
					setAim(p - myStart())
				end
			end
		end
		drawArrow()
	end)
end

return AimController
