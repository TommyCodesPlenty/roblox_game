--[[
	RoundService: a simple server round loop that most party/minigame games use.

	  Intermission (wait for Config.Rounds.MinPlayers) -> Round -> Results -> repeat

	Clients read workspace attributes: RoundPhase ("Intermission" | "Round" | "Results")
	and RoundEndsAt (workspace:GetServerTimeNow() when the phase ends).

	Plug your game in:
	  RoundService.OnRoundStart = function(players) ... end    -- teleport, give tools
	  RoundService.OnRoundEnd = function(players) return winners end  -- list of Players
	  RoundService.EndRoundEarly()                              -- e.g. one player left
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Packages.Signal)
local DataService = require(script.Parent.DataService)
local DailyService = require(script.Parent.DailyService)

local RoundService = {
	PhaseChanged = Signal.new(),
	OnRoundStart = function(_players: { Player }) end,
	OnRoundEnd = function(_players: { Player }): { Player }
		return {}
	end,
}

local endEarly = false

local function setPhase(phase: string, seconds: number)
	Workspace:SetAttribute("RoundPhase", phase)
	Workspace:SetAttribute("RoundEndsAt", Workspace:GetServerTimeNow() + seconds)
	RoundService.PhaseChanged:Fire(phase, seconds)
end

local function waitPhase(seconds: number)
	local deadline = os.clock() + seconds
	while os.clock() < deadline and not endEarly do
		task.wait(0.25)
	end
end

function RoundService.EndRoundEarly()
	endEarly = true
end

local function loop()
	local rules = Config.Rounds
	while true do
		setPhase("Intermission", rules.Intermission)
		repeat
			task.wait(1)
		until #Players:GetPlayers() >= rules.MinPlayers
		waitPhase(rules.Intermission)

		local playing = Players:GetPlayers()
		endEarly = false
		setPhase("Round", rules.RoundLength)
		task.spawn(RoundService.OnRoundStart, playing)
		waitPhase(rules.RoundLength)
		endEarly = false

		local ok, winners = pcall(RoundService.OnRoundEnd, playing)
		winners = if ok and type(winners) == "table" then winners else {}
		for _, player in playing do
			if player.Parent == Players then
				local won = table.find(winners, player) ~= nil
				DataService.Update(player, function(data)
					data.Played += 1
					data.Coins += rules.CoinsForPlaying + (if won then rules.CoinsForWinning else 0)
					if won then
						data.Wins += 1
					end
				end)
				DailyService.Record(player, { played = 1, won = if won then 1 else 0 })
			end
		end
		setPhase("Results", rules.Results)
		task.wait(rules.Results)
	end
end

function RoundService.Init() end

function RoundService.Start()
	if Config.Rounds.Enabled then
		task.spawn(loop)
	end
end

return RoundService
