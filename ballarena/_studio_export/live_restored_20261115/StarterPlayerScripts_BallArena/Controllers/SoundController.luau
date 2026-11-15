--[[
	SoundController: plays the short sound effects listed in Config/Sounds.luau.
	Sounds are local (only you hear your match). A sound whose id fails to load is
	simply silent; it never breaks the game.
]]

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Config"))

local SoundController = {}

local sounds: { [string]: Sound } = {}
local lastPlayed: { [string]: number } = {}

function SoundController.Start()
	local cfg = Config.Sounds
	if not cfg.Enabled then
		return
	end
	local group = Instance.new("Folder")
	group.Name = "BallArenaSounds"
	group.Parent = SoundService
	for name, def in cfg.List do
		if def.id ~= "" then
			local s = Instance.new("Sound")
			s.Name = name
			s.SoundId = def.id
			s.Volume = def.volume * cfg.Volume
			s.PlaybackSpeed = def.pitch
			s.Parent = group
			sounds[name] = s
		end
	end
end

-- pitch (optional) multiplies the sound's normal pitch, e.g. for a rising countdown
function SoundController.Play(name: string, pitch: number?)
	local s = sounds[name]
	if not s then
		return
	end
	-- Don't stack the same sound many times in one instant
	local now = os.clock()
	if lastPlayed[name] and now - lastPlayed[name] < 0.05 then
		return
	end
	lastPlayed[name] = now
	local def = Config.Sounds.List[name]
	s.PlaybackSpeed = def.pitch * (pitch or 1)
	pcall(function()
		s:Play()
	end)
end

return SoundController
