--[[
	UIController: every screen element except the aiming controls.

	  Lobby:    how to join, which pad you're on / countdown, your W-L-D record.
	  Match:    top HUD with both names, ball names, numeric health bars, score, round
	            and timer; ball selection cards with stats; phase banner with the
	            selection/aiming timers, the 3-2-1 launch countdown, and round / match results.

	Layout uses screen-relative sizes with min/max limits so it reads well on desktop
	and phones.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(script.Parent.State)
local Net = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Net"))

local UIController = {}

local Config = State.Config
local player = Players.LocalPlayer

local WHITE = Color3.new(1, 1, 1)
local PANEL = Color3.fromRGB(18, 20, 30)
local ACCENT = Color3.fromRGB(255, 230, 60)
local GREEN = Color3.fromRGB(70, 220, 120)
local RED = Color3.fromRGB(240, 80, 80)

local ui = {}
local selectedFor = nil -- "matchId:round" -> ballId picked locally (waiting for server)

---------------------------------------------------------------------------
-- Small builders
---------------------------------------------------------------------------

local function make(className: string, props, children: { Instance }?)
	local inst = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

local function corner(scale: number?)
	return make("UICorner", { CornerRadius = UDim.new(scale or 0.15, 0) })
end

local function stroke(color: Color3?, thickness: number?)
	return make("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color or Color3.fromRGB(90, 100, 160),
		Thickness = thickness or 2,
		Transparency = 0.2,
	})
end

local function gradient()
	return make("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 195, 215)),
		Rotation = 90,
	})
end

local function textSize(maxSize: number, minSize: number?)
	return make("UITextSizeConstraint", { MaxTextSize = maxSize, MinTextSize = minSize or 8 })
end

local function text(props)
	local defaults = {
		BackgroundTransparency = 1,
		TextColor3 = WHITE,
		Font = Enum.Font.FredokaOne,
		TextScaled = true,
		TextStrokeTransparency = 0.6,
		Text = "",
	}
	for k, v in props do
		defaults[k] = v
	end
	local maxSize = defaults.MaxText or 28
	defaults.MaxText = nil
	return make("TextLabel", defaults, { textSize(maxSize) })
end

local function ballColor(id: string): Color3
	local def = Config.Balls[id]
	if not def then
		return WHITE
	end
	local c = def.visual.color
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function ballName(id: string?): string
	local def = id and Config.Balls[id]
	return def and def.displayName or "?"
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

local function buildLobby(parent)
	local frame = make("Frame", {
		Name = "Lobby",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0.62, 0, 0.13, 0),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.25,
		Parent = parent,
	}, {
		corner(0.2),
		stroke(),
		gradient(),
		make("UISizeConstraint", { MinSize = Vector2.new(280, 70), MaxSize = Vector2.new(760, 120) }),
	})
	ui.lobbyTitle = text({
		Size = UDim2.new(1, -16, 0.5, 0),
		Position = UDim2.new(0, 8, 0, 4),
		Text = "Stand on a green pad in front of any arena to join a 1v1",
		MaxText = 24,
		Parent = frame,
	})
	ui.lobbyStatus = text({
		Size = UDim2.new(1, -16, 0.4, 0),
		Position = UDim2.new(0, 8, 0.52, 0),
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(200, 255, 210),
		MaxText = 20,
		Parent = frame,
	})
	ui.lobby = frame
end

local function buildPlayerPanel(parent, side: number)
	local isLeft = side == 1
	local frame = make("Frame", {
		Name = `Player{side}`,
		AnchorPoint = Vector2.new(isLeft and 0 or 1, 0),
		Position = UDim2.new(isLeft and 0 or 1, 0, 0, 0),
		Size = UDim2.new(0.36, 0, 1, 0),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.2,
		Parent = parent,
	}, { corner(0.15), stroke(), gradient() })
	local align = isLeft and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right
	local name = text({
		Size = UDim2.new(1, -16, 0.34, 0),
		Position = UDim2.new(0, 8, 0.04, 0),
		TextXAlignment = align,
		MaxText = 22,
		Parent = frame,
	})
	local ball = text({
		Size = UDim2.new(1, -16, 0.24, 0),
		Position = UDim2.new(0, 8, 0.36, 0),
		TextXAlignment = align,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(200, 200, 220),
		MaxText = 16,
		Parent = frame,
	})
	local barBack = make("Frame", {
		Size = UDim2.new(1, -16, 0.3, 0),
		Position = UDim2.new(0, 8, 0.64, 0),
		BackgroundColor3 = Color3.fromRGB(50, 50, 60),
		Parent = frame,
	}, { corner(0.4) })
	local barFill = make("Frame", {
		AnchorPoint = Vector2.new(isLeft and 0 or 1, 0),
		Position = UDim2.fromScale(isLeft and 0 or 1, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = GREEN,
		Parent = barBack,
	}, { corner(0.4) })
	local hp = text({
		Size = UDim2.fromScale(1, 1),
		Text = "",
		TextStrokeTransparency = 0.2,
		MaxText = 16,
		ZIndex = 3,
		Parent = barBack,
	})
	return { frame = frame, name = name, ball = ball, fill = barFill, hp = hp }
end

local function buildHud(parent)
	local hud = make("Frame", {
		Name = "HUD",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.new(0.96, 0, 0.13, 0),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	}, { make("UISizeConstraint", { MinSize = Vector2.new(300, 56), MaxSize = Vector2.new(1100, 110) }) })
	ui.panels = { buildPlayerPanel(hud, 1), buildPlayerPanel(hud, 2) }
	local centre = make("Frame", {
		Name = "Centre",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0.24, 0, 1, 0),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.2,
		Parent = hud,
	}, { corner(0.15), stroke(), gradient() })
	ui.score = text({
		Size = UDim2.new(1, -8, 0.5, 0),
		Position = UDim2.new(0, 4, 0.04, 0),
		MaxText = 30,
		Parent = centre,
	})
	ui.roundInfo = text({
		Size = UDim2.new(1, -8, 0.4, 0),
		Position = UDim2.new(0, 4, 0.55, 0),
		Font = Enum.Font.GothamBold,
		TextColor3 = ACCENT,
		MaxText = 18,
		Parent = centre,
	})
	ui.hud = hud
end

local function buildBanner(parent)
	ui.banner = text({
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.17, 0),
		Size = UDim2.new(0.8, 0, 0.07, 0),
		TextStrokeTransparency = 0.2,
		MaxText = 34,
		Visible = false,
		Parent = parent,
	})
	ui.big = text({
		Name = "BigText",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.6, 0.22),
		Font = Enum.Font.FredokaOne,
		TextStrokeTransparency = 0,
		MaxText = 110,
		Visible = false,
		Parent = parent,
	})
	ui.bigScale = make("UIScale", { Scale = 1, Parent = ui.big })
	ui.sub = text({
		Name = "SubText",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.62, 0),
		Size = UDim2.fromScale(0.7, 0.07),
		TextStrokeTransparency = 0.2,
		MaxText = 30,
		Visible = false,
		Parent = parent,
	})
end

local function buildSelection(parent)
	local frame = make("Frame", {
		Name = "Selection",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(0.86, 0, 0.5, 0),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	}, {
		make("UISizeConstraint", { MaxSize = Vector2.new(900, 380) }),
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			Padding = UDim.new(0.02, 0),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	ui.cards = {}
	for i = 1, Config.Rules.OffersPerRound do
		local card = make("TextButton", {
			Name = `Card{i}`,
			LayoutOrder = i,
			Size = UDim2.new(0.3, 0, 1, 0),
			BackgroundColor3 = PANEL,
			BackgroundTransparency = 0.1,
			AutoButtonColor = true,
			Text = "",
			Parent = frame,
		}, { corner(0.08), gradient() })
		local cardStroke = make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = 3,
			Color = WHITE,
			Transparency = 0.7,
			Parent = card,
		})
		local swatch = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.06),
			Size = UDim2.fromScale(0.32, 0.32),
			BackgroundColor3 = WHITE,
			Parent = card,
		}, { corner(0.5), make("UIAspectRatioConstraint", { AspectRatio = 1 }) })
		local name = text({
			Position = UDim2.fromScale(0.05, 0.4),
			Size = UDim2.fromScale(0.9, 0.13),
			MaxText = 26,
			Parent = card,
		})
		local stats = text({
			Position = UDim2.fromScale(0.05, 0.54),
			Size = UDim2.fromScale(0.9, 0.2),
			Font = Enum.Font.GothamBold,
			TextColor3 = Color3.fromRGB(210, 210, 230),
			MaxText = 18,
			Parent = card,
		})
		local desc = text({
			Position = UDim2.fromScale(0.05, 0.76),
			Size = UDim2.fromScale(0.9, 0.2),
			Font = Enum.Font.GothamMedium,
			TextColor3 = Color3.fromRGB(180, 180, 200),
			TextWrapped = true,
			MaxText = 15,
			Parent = card,
		})
		local entry = {
			button = card,
			stroke = cardStroke,
			swatch = swatch,
			name = name,
			stats = stats,
			desc = desc,
			id = nil,
		}
		-- Grow a little on hover (desktop)
		local cardScale = make("UIScale", { Scale = 1, Parent = card })
		card.MouseEnter:Connect(function()
			TweenService:Create(cardScale, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
		end)
		card.MouseLeave:Connect(function()
			TweenService:Create(cardScale, TweenInfo.new(0.12), { Scale = 1 }):Play()
		end)
		card.Activated:Connect(function()
			local m = State.match
			if not m or m.phase ~= "Selection" or not entry.id or m.myChoice then
				return
			end
			local k = `{m.matchId}:{m.round}`
			if selectedFor and selectedFor.key == k then
				return -- already sent a pick this round
			end
			selectedFor = { key = k, id = entry.id }
			Net.Request:FireServer("Select", m.matchId, m.round, entry.id)
		end)
		ui.cards[i] = entry
	end
	ui.selection = frame
end

---------------------------------------------------------------------------
-- Update
---------------------------------------------------------------------------

local function myPadStatus(): string
	local root = Workspace:FindFirstChild("BallArena")
	if not root then
		return "Loading arenas..."
	end
	local myId = player.UserId
	for _, model in root:GetChildren() do
		local arenaId = model:GetAttribute("ArenaId")
		if arenaId then
			for pad = 1, 2 do
				if model:GetAttribute(`Pad{pad}UserId`) == myId then
					local other = model:GetAttribute(`Pad{3 - pad}Name`)
					local endsAt = model:GetAttribute("CountdownEndsAt")
					if model:GetAttribute("State") == "Countdown" and endsAt then
						local left = math.max(0, math.ceil(endsAt - State.Now()))
						return `Arena {arenaId}: vs {other or "?"}. Starting in {left}... (step off to cancel)`
					end
					local practiceAt = model:GetAttribute("PracticeAt")
					if practiceAt then
						local left = math.max(0, math.ceil(practiceAt - State.Now()))
						return `Arena {arenaId}: waiting for an opponent... practice bot joins in {left}s`
					end
					return `Arena {arenaId}: waiting for an opponent on the other pad...`
				end
			end
		end
	end
	local w = player:GetAttribute("Wins") or 0
	local l = player:GetAttribute("Losses") or 0
	local d = player:GetAttribute("Draws") or 0
	local mode = player:GetAttribute("SaveMode")
	local suffix = if mode == "Temporary" then "  (not saving this session)" else ""
	return `Your record: {w} W  {l} L  {d} D{suffix}`
end

local function currentHealth(m)
	local health, maxHealth = {}, {}
	if not m.balls then
		return health, maxHealth -- still secret during selection
	end
	for side = 1, 2 do
		local def = Config.Balls[m.balls[side]]
		health[side] = def.maxHealth
		maxHealth[side] = def.maxHealth
	end
	if m.phase == "Combat" then
		local latest = State.snapshots[#State.snapshots]
		if latest then
			for side = 1, 2 do
				health[side] = latest.b[side][3]
			end
		end
	elseif m.roundResult then
		health = m.roundResult.health
		maxHealth = m.roundResult.maxHealth
	end
	return health, maxHealth
end

local function outcomeText(m, outcome, isMatch: boolean): (string, Color3)
	if outcome == "draw" then
		return isMatch and "MATCH DRAW" or "ROUND DRAW", ACCENT
	elseif outcome == m.mySide then
		return isMatch and "VICTORY!" or "YOU WON THE ROUND", GREEN
	else
		return isMatch and "DEFEAT" or "YOU LOST THE ROUND", RED
	end
end

local function updateHud(m)
	local health, maxHealth = currentHealth(m)
	for side = 1, 2 do
		local panel = ui.panels[side]
		local name = m.names[side]
		panel.name.Text = if side == m.mySide then `{name} (you)` else name
		panel.name.TextColor3 = if side == m.mySide then ACCENT else WHITE
		if m.balls then
			panel.ball.Text = ballName(m.balls[side])
			panel.ball.TextColor3 = ballColor(m.balls[side])
			local h, mh = health[side], maxHealth[side]
			local frac = math.clamp(h / mh, 0, 1)
			panel.fill.Size = UDim2.fromScale(frac, 1)
			panel.fill.BackgroundColor3 = if frac > 0.5 then GREEN elseif frac > 0.25 then ACCENT else RED
			panel.hp.Text = `{math.ceil(h)} / {mh}`
		else
			local locked = m.lockedIn and m.lockedIn[side]
			panel.ball.Text = if locked then "Ball locked in" else "Choosing a ball..."
			panel.ball.TextColor3 = Color3.fromRGB(200, 200, 220)
			panel.fill.Size = UDim2.fromScale(1, 1)
			panel.fill.BackgroundColor3 = Color3.fromRGB(90, 90, 110)
			panel.hp.Text = ""
		end
	end
	ui.score.Text = `{m.score[1]}  -  {m.score[2]}`
	local timeLeft = math.ceil(State.TimeLeft())
	if m.phase == "Combat" then
		ui.roundInfo.Text = `Round {m.round}  ·  {timeLeft}s`
	else
		ui.roundInfo.Text = `Round {m.round}  ·  First to {Config.Rules.WinsToWinMatch}`
	end
end

local function updateSelection(m)
	local show = m.phase == "Selection"
	ui.selection.Visible = show
	if not show then
		return
	end
	local k = `{m.matchId}:{m.round}`
	local pending = selectedFor and selectedFor.key == k and selectedFor.id or nil
	local chosen = m.myChoice or pending
	for i, card in ui.cards do
		local id = m.offers and m.offers[i]
		card.button.Visible = id ~= nil
		card.id = id
		if id then
			local def = Config.Balls[id]
			card.name.Text = def.displayName
			card.swatch.BackgroundColor3 = ballColor(id)
			local lines = { `Health {def.maxHealth}`, `Impact damage {def.impactDamage}` }
			if def.ability and def.ability.type == "Gun" then
				local a = def.ability
				lines[2] = `Shoots {a.damage} dmg every {a.interval}s`
			end
			card.stats.Text = table.concat(lines, "\n")
			card.desc.Text = def.description
			local isChosen = chosen == id
			card.stroke.Color = if isChosen then GREEN else WHITE
			card.stroke.Transparency = if isChosen then 0 else 0.7
			card.button.BackgroundTransparency = if chosen and not isChosen then 0.6 else 0.1
		end
	end
end

local function updateBanner(m)
	local timeLeft = State.TimeLeft()
	local secs = math.ceil(timeLeft)
	local banner, big, sub = "", "", ""
	local bigColor = WHITE
	local phase = m.phase
	if phase == "Selection" then
		local opp = m.lockedIn and m.lockedIn[3 - m.mySide]
		local mine = m.myChoice ~= nil or (selectedFor and selectedFor.key == `{m.matchId}:{m.round}`)
		banner = if mine
			then `Locked in! Opponent: {opp and "locked in" or "choosing..."}  ·  {secs}s`
			else `Pick your ball  ·  {secs}s  ·  Opponent: {opp and "locked in" or "choosing..."}`
	elseif phase == "Aiming" then
		local opp = m.aimConfirmed and m.aimConfirmed[3 - m.mySide]
		banner = `Aim your launch  ·  {secs}s  ·  Opponent: {opp and "ready" or "aiming..."}`
	elseif phase == "Launch" then
		big = tostring(math.max(1, secs))
		bigColor = ACCENT
		banner = `{ballName(m.balls[1])}  vs  {ballName(m.balls[2])}`
	elseif phase == "Combat" then
		if m.endsAt - State.Now() > Config.Timing.Combat - 0.8 then
			big = "GO!"
			bigColor = GREEN
		end
	elseif phase == "RoundResult" and m.roundResult then
		local t, c = outcomeText(m, m.roundResult.outcome, false)
		big, bigColor = t, c
		sub = if m.roundResult.reason == "timeout" then "Time up: higher health % wins" else "Knockout!"
	elseif phase == "MatchResult" and m.matchResult then
		local t, c = outcomeText(m, m.matchResult.outcome, true)
		big, bigColor = t, c
		local s = m.matchResult.score or m.score
		sub = `Final score {s[1]} - {s[2]}`
		if m.matchResult.reason == "forfeit" then
			sub ..= "  (opponent left)"
		end
		sub ..= `  ·  back to the lobby in {secs}s`
	end
	ui.banner.Visible = banner ~= ""
	ui.banner.Text = banner
	ui.big.Visible = big ~= ""
	if big ~= "" and big ~= ui.big.Text then
		-- Pop in whenever the big text changes (3, 2, 1, GO!, results)
		ui.bigScale.Scale = 1.6
		TweenService:Create(ui.bigScale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
	ui.big.Text = big
	ui.big.TextColor3 = bigColor
	ui.sub.Visible = sub ~= ""
	ui.sub.Text = sub
end

local function update()
	local m = State.match
	ui.lobby.Visible = m == nil
	ui.hud.Visible = m ~= nil
	if not m then
		ui.selection.Visible = false
		ui.banner.Visible = false
		ui.big.Visible = false
		ui.sub.Visible = false
		ui.lobbyStatus.Text = myPadStatus()
		return
	end
	updateHud(m)
	updateSelection(m)
	updateBanner(m)
end

function UIController.Start()
	local screen = make("ScreenGui", {
		Name = "BallArenaUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	buildLobby(screen)
	buildHud(screen)
	buildBanner(screen)
	buildSelection(screen)
	State.OnChanged(function(new)
		if not new then
			selectedFor = nil
		end
	end)
	RunService.RenderStepped:Connect(update)
end

return UIController
