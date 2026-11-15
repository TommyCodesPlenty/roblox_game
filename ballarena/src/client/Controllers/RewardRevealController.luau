--[[
	RewardRevealController: the dispenser's prize reveal. A strip of ball cards scrolls
	past a marker and slows down on the ball the server already gave you.

	The server decides the prize first (one grant per request number, see
	DispenserService), so closing or skipping the reveal never changes or loses it.
	Numbers (speed, card count, sounds) are in Shared/DispenserRevealConfig.
	"Reduced motion" swaps the scroll for a quick fade.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")
local Http = game:GetService("HttpService")
local State = require(script.Parent.State)
local Shared = game.ReplicatedStorage.BallArena
local Economy = require(Shared.Economy)
local Visuals = require(Shared.BallVisuals)
local Settings = require(Shared.DispenserRevealConfig)
local Layout = require(Shared.DispenserRevealLayout)
local R = {}
local player = Players.LocalPlayer
local sequence = 0
local busy = false
local generation = 0
local active = nil
local started = false
local gui
local override = nil
local listeners = {}
local navy = Color3.fromRGB(table.unpack(Settings.Colors.Background))
local slate = Color3.fromRGB(table.unpack(Settings.Colors.Card))
local cyan = Color3.fromRGB(table.unpack(Settings.Colors.Accent))
local white = Color3.fromRGB(table.unpack(Settings.Colors.Text))
local muted = Color3.fromRGB(table.unpack(Settings.Colors.Muted))
local outline = Color3.fromRGB(table.unpack(Settings.Colors.Outline))
local well = Color3.fromRGB(table.unpack(Settings.Colors.Well))
local rng = Random.new()
local function make(class, parent, props)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	make("UICorner", o, { CornerRadius = UDim.new(0, r or 12) })
end
local function text(parent, name, value, pos, size, max, color)
	local o = make("TextLabel", parent, {
		Name = name,
		Text = value,
		Position = pos,
		Size = size,
		BackgroundTransparency = 1,
		TextColor3 = color or white,
		TextScaled = true,
		TextWrapped = true,
		Font = Enum.Font.FredokaOne,
	})
	make("UITextSizeConstraint", o, { MaxTextSize = max, MinTextSize = 10 })
	make("UIStroke", o, { Color = outline, Thickness = 2 })
	return o
end
local function button(parent, name, value, pos, size)
	local o = make("TextButton", parent, {
		Name = name,
		Text = value,
		Position = pos,
		Size = size,
		BackgroundColor3 = slate,
		TextColor3 = white,
		TextScaled = true,
		Font = Enum.Font.FredokaOne,
		BorderSizePixel = 0,
	})
	corner(o, 16)
	make("UITextSizeConstraint", o, { MaxTextSize = 20, MinTextSize = 11 })
	make("UIStroke", o, { Color = outline, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
	return o
end
local function locked()
	return State.InMatch() or player:GetAttribute("LoadoutLocked") == true
end
function R.ReducedMotion()
	local system = false
	pcall(function()
		system = GuiService.ReducedMotionEnabled
	end)
	return system or override == true
end
function R.OnPreferenceChanged(fn)
	table.insert(listeners, fn)
end
function R.SetReducedMotion(value)
	override = value == true
	for _, fn in listeners do
		task.spawn(fn)
	end
	if R.ReducedMotion() and active and active.show then
		active.show(true)
	end
end
local function stopConnection(rec)
	if rec.connection then
		rec.connection:Disconnect()
		rec.connection = nil
	end
end
function R.Cancel()
	generation += 1
	local rec = active
	if not rec then
		return
	end
	stopConnection(rec)
	if rec.inventoryConnection then
		rec.inventoryConnection:Disconnect()
	end
	if rec.resizeConnection then
		rec.resizeConnection:Disconnect()
	end
	if rec.tick then
		rec.tick:Stop()
	end
	if rec.chime then
		rec.chime:Stop()
	end
	if rec.layer then
		rec.layer:Destroy()
	end
	rec.done = true
	active = nil
	if gui then
		gui:SetAttribute("Phase", "Closed")
		gui:SetAttribute("Open", false)
	end
	rec.finished:Fire()
end
function R.Skip()
	if active and active.show then
		active.show(false)
	end
end
local function play(sound)
	if sound and sound.SoundId ~= "" then
		sound.TimePosition = 0
		sound:Play()
	end
end
function R.Start()
	if started then
		return
	end
	started = true
	local pg = player:WaitForChild("PlayerGui")
	gui = pg:FindFirstChild("BallRewardRevealUI")
	if not gui then
		gui = make("ScreenGui", pg, {
			Name = "BallRewardRevealUI",
			ResetOnSpawn = false,
			DisplayOrder = 85,
			ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		})
	end
	gui:SetAttribute("Open", false)
	gui:SetAttribute("Phase", "Closed")
	player.CharacterRemoving:Connect(R.Cancel)
	player.CharacterAdded:Connect(R.Cancel)
	player:GetAttributeChangedSignal("LoadoutLocked"):Connect(function()
		if locked() then
			R.Cancel()
		end
	end)
	State.OnChanged(function(m)
		if m then
			R.Cancel()
		end
	end)
	pcall(function()
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
			if R.ReducedMotion() and active and active.show then
				active.show(true)
			end
			for _, fn in listeners do
				task.spawn(fn)
			end
		end)
	end)
end
local function inventoryHas(receipt)
	local ok, counts = pcall(Http.JSONDecode, Http, player:GetAttribute("BallInventory") or "{}")
	return ok and type(counts) == "table" and (counts[receipt.id] or 0) >= receipt.count
end
local function present(id, receipt)
	local balls = State.Config.Balls
	local ids = Layout.Build(id, balls, Economy, rng, Settings, receipt.pool)
	local def = balls[id]
	local tier = Economy.Rarities[def.rarity]
	local color = tier and tier.color or cyan
	local rec = {
		done = false,
		phase = "Scrolling",
		finished = Instance.new("BindableEvent"),
		cards = {},
		width = 0,
		elapsed = 0,
		skip = false,
	}
	active = rec
	gui:SetAttribute("Open", true)
	gui:SetAttribute("AwardId", id)
	gui:SetAttribute("Sequence", receipt.sequence)
	gui:SetAttribute("Phase", "Scrolling")
	local layer = make("Frame", gui, {
		Name = "Overlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(),
		BackgroundTransparency = Settings.OverlayTransparency,
		Active = true,
	})
	rec.layer = layer
	local panel = make("Frame", layer, {
		Name = "RevealPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.94, 0.84),
		BackgroundColor3 = navy,
		BorderSizePixel = 0,
	})
	corner(panel, 26)
	make("UISizeConstraint", panel, { MaxSize = Vector2.new(980, 460) })
	make("UIStroke", panel, { Color = outline, Thickness = 4 })
	text(
		panel,
		"Title",
		(Economy.Pools[receipt.pool or "Normal"].name):upper(),
		UDim2.fromOffset(16, 10),
		UDim2.new(1, -80, 0, 28),
		24,
		cyan
	)
	local subtitle = text(
		panel,
		"Status",
		"Your reward is on its way…",
		UDim2.fromOffset(16, 41),
		UDim2.new(1, -32, 0, 22),
		14,
		muted
	)
	local close = button(panel, "Close", "×", UDim2.new(1, -54, 0, 8), UDim2.fromOffset(44, 44))
	local window = make("Frame", panel, {
		Name = "CardWindow",
		Position = UDim2.new(0, 12, 0.24, 0),
		Size = UDim2.new(1, -24, 0.42, 0),
		ClipsDescendants = true,
		BackgroundColor3 = well,
		BorderSizePixel = 0,
	})
	corner(window, 16)
	make("UIStroke", window, { Color = outline, Thickness = 3 })
	local strip =
		make("Frame", window, { Name = "Strip", Size = UDim2.new(0, 1, 1, 0), BackgroundTransparency = 1 })
	local marker = make("Frame", panel, {
		Name = "SelectionMarker",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.215),
		Size = UDim2.new(0, 2, 0.47, 0),
		BackgroundColor3 = cyan,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = 4,
	})
	text(panel, "Pointer", "▼", UDim2.new(0.5, -13, 0.20, -5), UDim2.fromOffset(26, 24), 23, cyan).ZIndex =
		5
	local result =
		text(panel, "RewardName", "", UDim2.fromScale(0.04, 0.685), UDim2.fromScale(0.92, 0.105), 27, color)
	local action = button(panel, "Action", "Skip", UDim2.new(0.5, -100, 1, -56), UDim2.fromOffset(200, 44))
	action.BackgroundColor3 = Color3.fromRGB(table.unpack(Settings.Colors.Button))
	local tick = make(
		"Sound",
		layer,
		{ Name = "CardTick", SoundId = Settings.TickSoundId, Volume = Settings.TickVolume }
	)
	local chime = make(
		"Sound",
		layer,
		{ Name = "RevealChime", SoundId = Settings.ChimeSoundId, Volume = Settings.ChimeVolume }
	)
	tick.PlaybackSpeed = Settings.TickPitch
	chime.PlaybackSpeed = Settings.ChimePitch
	rec.tick = tick
	rec.chime = chime
	for index, ballId in ids do
		local d = balls[ballId]
		local rarity = Economy.Rarities[d.rarity]
		local cardColor = rarity and rarity.color or cyan
		local card = make("Frame", strip, {
			Name = "Card" .. index,
			Size = UDim2.new(0, 140, 1, -12),
			Position = UDim2.fromOffset(0, 6),
			BackgroundColor3 = slate,
			BorderSizePixel = 0,
		})
		card:SetAttribute("BallId", ballId)
		corner(card, 14)
		local stroke = make("UIStroke", card, { Color = cardColor, Thickness = 2.5, Transparency = 0.2 })
		local view = make("ViewportFrame", card, {
			Name = "BallArtwork",
			Position = UDim2.fromScale(0.06, 0.02),
			Size = UDim2.fromScale(0.88, 0.62),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(210, 210, 220),
			LightDirection = Vector3.new(-1, -1, -1),
		})
		Visuals.Preview(view, d)
		text(card, "Name", d.displayName, UDim2.fromScale(0.04, 0.62), UDim2.fromScale(0.92, 0.22), 17)
		local bar = make("Frame", card, {
			Name = "RarityBand",
			Position = UDim2.fromScale(0, 0.86),
			Size = UDim2.fromScale(1, 0.14),
			BackgroundColor3 = cardColor,
			BorderSizePixel = 0,
		})
		text(
			bar,
			"Rarity",
			d.rarity or "",
			UDim2.fromScale(0.04, 0),
			UDim2.fromScale(0.92, 1),
			12,
			Color3.fromRGB(15, 20, 32)
		)
		rec.cards[index] = { frame = card, stroke = stroke }
	end
	local function setPosition(u)
		local width = window.AbsoluteSize.X
		if width < 1 then
			return
		end
		local cardWidth = Layout.CardWidth(width, Settings)
		if width ~= rec.width then
			rec.width = width
			rec.cardWidth = cardWidth
			strip.Size = UDim2.new(0, #ids * (cardWidth + Settings.Gap), 1, 0)
			for i, c in rec.cards do
				c.frame.Size = UDim2.new(0, cardWidth, 1, -12)
				c.frame.Position = UDim2.fromOffset((i - 1) * (cardWidth + Settings.Gap), 6)
			end
		end
		local markerLocal = marker.AbsolutePosition.X + marker.AbsoluteSize.X / 2 - window.AbsolutePosition.X
		local first = Layout.Offset(Settings.StartIndex, cardWidth, Settings.Gap, markerLocal * 2)
		local last = Layout.Offset(Settings.WinnerIndex, cardWidth, Settings.Gap, markerLocal * 2)
		local x = first + (last - first) * u
		strip.Position = UDim2.fromOffset(x, 0)
		return math.floor((width / 2 - x) / (cardWidth + Settings.Gap)) + 1
	end
	local function syncText()
		if rec.phase == "Revealed" then
			subtitle.Text = if inventoryHas(receipt)
				then (if receipt.saved
					then "Added to inventory"
					else "Added to inventory · This session only")
				else "Reward granted · Inventory is syncing…"
		end
	end
	local function celebrate()
		if R.ReducedMotion() then
			return
		end
		for i = 1, Settings.ParticleCount do
			local dot = make("Frame", panel, {
				Name = "Celebration",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.45),
				Size = UDim2.fromOffset(4, 6),
				Rotation = rng:NextInteger(-60, 60),
				BackgroundColor3 = if i % 2 == 0 then color else cyan,
				BorderSizePixel = 0,
				ZIndex = 6,
			})
			TweenService:Create(
				dot,
				TweenInfo.new(Settings.ParticleDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					Position = UDim2.fromScale(
						0.5 + rng:NextNumber(-0.2, 0.2),
						0.45 + rng:NextNumber(-0.18, 0.12)
					),
					BackgroundTransparency = 1,
					Rotation = dot.Rotation + 70,
				}
			):Play()
			game:GetService("Debris"):AddItem(dot, Settings.ParticleDuration + 0.1)
		end
	end
	local function revealNow(fade)
		if rec.done or rec.phase == "Revealed" then
			return
		end
		stopConnection(rec)
		rec.phase = "Revealed"
		setPosition(1)
		tick:Stop()
		local winner = rec.cards[Settings.WinnerIndex]
		winner.stroke.Transparency = 0
		winner.stroke.Thickness = Settings.HighlightThickness
		winner.frame.BackgroundColor3 = Color3.fromRGB(table.unpack(Settings.Colors.Winner))
		result.Text = def.displayName .. (if def.rarity then " · " .. def.rarity else "")
		action.Text = "Continue"
		gui:SetAttribute("Phase", "Revealed")
		gui:SetAttribute("WinnerIndex", Settings.WinnerIndex)
		gui:SetAttribute("WinningBallId", ids[Settings.WinnerIndex])
		task.spawn(function()
			RunService.RenderStepped:Wait()
			if active == rec and not rec.done then
				local winner = rec.cards[Settings.WinnerIndex].frame
				gui:SetAttribute(
					"StopError",
					math.abs(
						winner.AbsolutePosition.X
							+ winner.AbsoluteSize.X / 2
							- marker.AbsolutePosition.X
							- marker.AbsoluteSize.X / 2
					)
				)
			end
		end)
		syncText()
		celebrate()
		play(chime)
	end
	-- Fade the whole card strip on reduced-motion reveal, without translating it.
	rec.show = function(fade)
		if rec.done or rec.phase == "Revealed" then
			return
		end
		if fade then
			for _, c in rec.cards do
				c.frame.Visible = false
			end
			local winner = rec.cards[Settings.WinnerIndex]
			winner.frame.Visible = true
			revealNow(false)
			winner.frame.BackgroundTransparency = 1
			TweenService
				:Create(winner.frame, TweenInfo.new(Settings.ReducedFade), { BackgroundTransparency = 0 })
				:Play()
			for _, o in winner.frame:GetDescendants() do
				if o:IsA("TextLabel") then
					o.TextTransparency = 1
					TweenService:Create(o, TweenInfo.new(Settings.ReducedFade), { TextTransparency = 0 })
						:Play()
				elseif o:IsA("ViewportFrame") then
					o.ImageTransparency = 1
					TweenService:Create(o, TweenInfo.new(Settings.ReducedFade), { ImageTransparency = 0 })
						:Play()
				end
			end
			result.TextTransparency = 1
			TweenService:Create(result, TweenInfo.new(Settings.ReducedFade), { TextTransparency = 0 }):Play()
		else
			revealNow(false)
		end
	end
	close.Activated:Connect(R.Cancel)
	action.Activated:Connect(function()
		if rec.phase == "Revealed" then
			R.Cancel()
		else
			rec.skip = true
			R.Skip()
		end
	end)
	rec.inventoryConnection = player:GetAttributeChangedSignal("BallInventory"):Connect(syncText)
	rec.resizeConnection = window:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.defer(function()
			if not rec.done then
				setPosition(
					if rec.phase == "Revealed" or rec.phase == "Stopping"
						then 1
						else Layout.Ease(rec.elapsed / Settings.Duration, Settings.EasePower)
				)
				if rec.phase == "Revealed" then
					local winner = rec.cards[Settings.WinnerIndex].frame
					gui:SetAttribute(
						"StopError",
						math.abs(
							winner.AbsolutePosition.X
								+ winner.AbsoluteSize.X / 2
								- marker.AbsolutePosition.X
								- marker.AbsoluteSize.X / 2
						)
					)
				end
			end
		end)
	end)
	RunService.RenderStepped:Wait()
	if rec.done then
		rec.finished:Destroy()
		return
	end
	setPosition(0)
	if R.ReducedMotion() then
		rec.show(true)
	else
		rec.lastTick = 0
		rec.lastIndex = Settings.StartIndex
		rec.connection = RunService.RenderStepped:Connect(function(dt)
			if rec.done then
				return
			end
			rec.elapsed += dt
			local u = math.clamp(rec.elapsed / Settings.Duration, 0, 1)
			local index = setPosition(Layout.Ease(u, Settings.EasePower))
			if index and index ~= rec.lastIndex then
				rec.lastIndex = index
				if rec.elapsed - rec.lastTick >= Settings.TickInterval then
					rec.lastTick = rec.elapsed
					play(tick)
				end
			end
			if u >= 1 then
				stopConnection(rec)
				rec.phase = "Stopping"
				gui:SetAttribute("Phase", "Stopping")
				task.delay(Settings.StopPause, function()
					if active == rec and not rec.done then
						rec.show(false)
					end
				end)
			end
		end)
	end
	while not rec.done do
		rec.finished.Event:Wait()
	end
	if rec.inventoryConnection then
		rec.inventoryConnection:Disconnect()
	end
	if rec.resizeConnection then
		rec.resizeConnection:Disconnect()
	end
	rec.finished:Destroy()
end
function R.Dispense(remote, poolId)
	poolId = poolId or "Normal"
	R.Start()
	if busy or locked() then
		return nil, "Finish the current action first."
	end
	busy = true
	local token = generation
	sequence += 1
	local ok, id, response = pcall(remote.InvokeServer, remote, sequence, poolId)
	if not ok then
		busy = false
		return nil, "The dispenser could not confirm the request. Check your inventory before trying again."
	end
	if not id then
		busy = false
		return nil, response or "The dispenser is unavailable."
	end
	if
		not State.Config.Balls[id]
		or type(response) ~= "table"
		or response.id ~= id
		or response.sequence ~= sequence
	then
		busy = false
		return nil, "Reward received, but its reveal could not be displayed. Check your inventory."
	end
	if token == generation and not locked() then
		local success, err = pcall(present, id, response)
		if not success then
			warn("[DispenserReveal] " .. tostring(err))
			R.Cancel()
		end
	end
	busy = false
	return id, "Added to inventory."
end
function R.IsBusy()
	return busy
end
return R
