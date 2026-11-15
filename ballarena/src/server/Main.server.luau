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

local panel = workspace.BallArena.MainLobby.BallDispenser.PrimaryPart
local dispenser = Instance.new("RemoteFunction")
dispenser.Name = "DispenseBall"
dispenser.OnServerInvoke = function(player)
	if ArenaService.GetMatch(player) then
		return nil, "Finish your match first."
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not root
		or not humanoid
		or humanoid.Health <= 0
		or (root.Position - panel.Position).Magnitude > panel.OpenBallDispenser.MaxActivationDistance + 2
	then
		return nil, "Move closer to the dispenser."
	end
	return DataService.Roll(player)
end
dispenser.Parent = ReplicatedStorage.BallArena

local travel = Instance.new("RemoteFunction")
travel.Name = "TravelToDispenser"
local lastTravel = {}
travel.OnServerInvoke = function(player)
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

local claim = Instance.new("RemoteFunction")
claim.Name = "ClaimBall"
local lastClaim = {}
claim.OnServerInvoke = function(player, id)
	local now = os.clock()
	if now - (lastClaim[player] or -100) < 0.5 then
		return false, "Please wait."
	end
	lastClaim[player] = now
	if ArenaService.GetMatch(player) then
		return false, "Finish your match first."
	end
	local area = workspace.BallArena.MainLobby:FindFirstChild("ShopArea")
	local c = player.Character
	local root = c and c:FindFirstChild("HumanoidRootPart")
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if not area or not root or not hum or hum.Health <= 0 then
		return false, "Visit the Ball Store."
	end
	local p = area.CFrame:PointToObjectSpace(root.Position)
	if
		math.abs(p.X) > area.Size.X / 2
		or math.abs(p.Y) > area.Size.Y / 2
		or math.abs(p.Z) > area.Size.Z / 2
	then
		return false, "Visit the Ball Store."
	end
	return DataService.ClaimFree(player, id)
end
claim.Parent = ReplicatedStorage.BallArena
Players.PlayerRemoving:Connect(function(p)
	lastClaim[p] = nil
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
