--[[
	Ball Arena server entry point. Wires the services together in a fixed order.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Config"))
local DataService = require(script.Parent.DataService)
local ArenaService = require(script.Parent.ArenaService)

DataService.Init(Config)
ArenaService.Init()

local Economy = require(ReplicatedStorage.BallArena.Economy)
local HttpService = game:GetService("HttpService")

local panels = {}
for poolId in Economy.Pools do
	panels[poolId] = workspace.BallArena.MainLobby.Dispensers[poolId].PrimaryPart
end

-- One grant per request number, so a retry or a double click never rolls twice.
local dispenserService = require(script.Parent.DispenserService).new({
	canDispense = function(player, poolId)
		local panel = panels[poolId or "Normal"]
		if not panel then
			return false, "Choose a valid dispenser."
		end
		if ArenaService.GetMatch(player) or player:GetAttribute("LoadoutLocked") then
			return false, "Finish your match first."
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or humanoid.Health <= 0 then
			return false, "Wait for your character to respawn."
		end
		if (root.Position - panel.Position).Magnitude > panel.OpenBallDispenser.MaxActivationDistance + 2 then
			return false, "Move closer to the dispenser."
		end
		return true
	end,
	roll = DataService.Roll,
	count = function(player, id)
		local ok, counts =
			pcall(HttpService.JSONDecode, HttpService, player:GetAttribute("BallInventory") or "{}")
		return if ok then counts[id] or 0 else 0
	end,
	saved = function(player)
		return player:GetAttribute("SaveMode") == "Saved"
	end,
})
local dispenser = Instance.new("RemoteFunction")
dispenser.Name = "DispenseBall"
dispenser.OnServerInvoke = function(player, sequence, poolId)
	return dispenserService:Request(player, sequence, poolId)
end
Players.PlayerRemoving:Connect(function(player)
	dispenserService:Forget(player)
end)
dispenser.Parent = ReplicatedStorage.BallArena

local travel = Instance.new("RemoteFunction")
travel.Name = "TravelToDispenser"
local lastTravel = {}
travel.OnServerInvoke = function(player, poolId)
	local panel = panels[poolId or "Normal"]
	if not panel then
		return false, "Choose a valid dispenser."
	end
	local now = os.clock()
	if now - (lastTravel[player] or -10) < 2 then
		return false, "Please wait a moment."
	end
	lastTravel[player] = now
	if ArenaService.GetMatch(player) or player:GetAttribute("LoadoutLocked") then
		return false, "Finish your match before visiting the dispenser."
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return false, "Wait for your character to respawn."
	end
	local destination = panel.Position + Vector3.new(0, 0, 6)
	character:PivotTo(
		CFrame.lookAt(destination, Vector3.new(panel.Position.X, destination.Y, panel.Position.Z))
	)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	return true
end
travel.Parent = ReplicatedStorage.BallArena
Players.PlayerRemoving:Connect(function(player)
	lastTravel[player] = nil
end)

local equip = Instance.new("RemoteFunction")
equip.Name = "SetLoadoutSlot"
local lastEquip = {}
equip.OnServerInvoke = function(player, id, slot)
	local now = os.clock()
	if now - (lastEquip[player] or -100) < 0.25 then
		return false, "Please wait before changing another slot."
	end
	lastEquip[player] = now
	return DataService.SetLoadoutSlot(player, id, slot, function(p)
		return not ArenaService.GetMatch(p) and p:GetAttribute("LoadoutLocked") ~= true
	end)
end
equip.Parent = ReplicatedStorage.BallArena
Players.PlayerRemoving:Connect(function(p)
	lastEquip[p] = nil
end)

local function onPlayerAdded(player: Player)
	player:SetAttribute("LoadoutLocked", false)
	task.spawn(DataService.Load, player)
	player.CharacterAdded:Connect(function(character)
		ArenaService.OnCharacterAdded(player, character)
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player)
	-- Order matters: the match records a forfeit first, then the data is saved.
	ArenaService.HandleLeave(player)
	DataService.Release(player)
end)

DataService.Start()
ArenaService.Start()

print(`[BallArena] server started: {Config.Layout.ArenaCount} arenas`)
