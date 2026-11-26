--[[
	RelicService
	Radar scans at the Relic Museum: pay Cash (or use a free scan), roll a relic from a layer you
	have flown into, and add it to your index. Prismatic finds are announced to the whole server.
	Scanning needs you near the Museum unless you own the Pocket Radar pass.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local Relics = Config.Relics
local Economy = Config.Economy

local RelicService = {}

local lastScan: { [Player]: number } = {}
local notifyRemote: RemoteEvent
local museumPosition: Vector3? = nil
local MUSEUM_RANGE = 70

local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local function nearMuseum(player: Player): boolean
	if not museumPosition then
		return true
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - museumPosition).Magnitude <= MUSEUM_RANGE
end

local function scan(player: Player, layer: any)
	local data = DataService.Get(player)
	local ctx = DataService.Context(player)
	local stats = DataService.Stats(player)
	if not data or not stats then
		return { Ok = false, Message = "Loading..." }
	end
	if data.Layer < Economy.Scan.UnlockLayer then
		return { Ok = false, Message = "Break the Fog Wall to unlock radar scans" }
	end
	if not ctx.Passes.ScanAnywhere and not nearMuseum(player) then
		return { Ok = false, Message = "Scan at the Relic Museum (or get the Pocket Radar pass)" }
	end
	local now = os.clock()
	if now - (lastScan[player] or 0) < Economy.Scan.Cooldown then
		return { Ok = false, Message = "Radar recharging..." }
	end
	local maxLayer = Progress.ScanLayers(data)
	layer = if type(layer) == "number" then math.clamp(math.floor(layer), 1, maxLayer) else maxLayer

	local free = data.FreeScans > 0
	local cost = Progress.ScanCost(data)
	if not free and data.Cash < cost then
		return { Ok = false, Message = "Not enough Cash" }
	end
	lastScan[player] = now
	if free then
		data.FreeScans -= 1
	else
		data.Cash -= cost
	end

	local prismaticMult = if ctx.Passes.PrismaticHunter then 2 else 1
	local id, prismatic = Progress.RollRelic(layer, stats.Luck, prismaticMult, rand)
	if ctx.Passes.RelicMaster then
		local id2, prismatic2 = Progress.RollRelic(layer, stats.Luck, prismaticMult, rand)
		local _, r1 = Relics.Parse(id)
		local _, r2 = Relics.Parse(id2)
		if r2 > r1 then
			id = id2
		end
		prismatic = prismatic or prismatic2
	end

	local isNew = (data.Relics[id] or 0) == 0
	data.Relics[id] = (data.Relics[id] or 0) + 1
	local newPrismatic = false
	if prismatic then
		newPrismatic = (data.Prismatic[id] or 0) == 0
		data.Prismatic[id] = (data.Prismatic[id] or 0) + 1
	end
	data.Scans += 1
	DataService.Changed(player)

	local _, rarity = Relics.Parse(id)
	local name = Relics.Name(id)
	if prismatic then
		notifyRemote:FireAllClients(`{player.DisplayName} found a PRISMATIC {name}!`)
	elseif rarity >= 5 then
		notifyRemote:FireAllClients(`{player.DisplayName} found a Legendary {name}!`)
	end

	return {
		Ok = true,
		Id = id,
		Name = name,
		Rarity = rarity,
		Prismatic = prismatic,
		New = isNew or newPrismatic,
		Free = free,
	}
end

function RelicService.Init()
	notifyRemote = Remotes.Event("Notify")
	Remotes.Function("Scan").OnServerInvoke = scan
end

function RelicService.Start()
	-- The Museum counter from the lobby (tagged Station, StationId "Index").
	local CollectionService = game:GetService("CollectionService")
	for _, prompt in CollectionService:GetTagged("Station") do
		if prompt:GetAttribute("StationId") == "Index" then
			local parent = prompt.Parent
			if parent and parent:IsA("Attachment") then
				museumPosition = parent.WorldPosition
			elseif parent and parent:IsA("BasePart") then
				museumPosition = parent.Position
			end
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		lastScan[player] = nil
	end)
end

return RelicService
