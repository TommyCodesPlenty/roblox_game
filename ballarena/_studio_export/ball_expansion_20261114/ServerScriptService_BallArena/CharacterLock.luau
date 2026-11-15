--[[
	CharacterLock: parks a participant's character at a safe viewing spot with movement
	off during a match, and restores their previous movement settings afterwards.

	The previous settings are remembered once per match, so a respawn mid-match (which
	creates a fresh character) is locked again without losing the original values.
	The client also turns off its own controls and sets the match camera; this is the
	server-side guarantee that the character can't wander off.
]]

local CharacterLock = {}

local saved = {} -- [player] = { WalkSpeed, JumpPower, JumpHeight, AutoRotate }

local function parts(player: Player)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return character, humanoid, root
end

function CharacterLock.Lock(player: Player, cframe: CFrame)
	local character, humanoid, root = parts(player)
	if humanoid and not saved[player] then
		saved[player] = {
			WalkSpeed = humanoid.WalkSpeed,
			JumpPower = humanoid.JumpPower,
			JumpHeight = humanoid.JumpHeight,
			AutoRotate = humanoid.AutoRotate,
		}
	end
	player:SetAttribute("BallArenaLocked", true)
	if humanoid then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
		humanoid.AutoRotate = false
	end
	if character and root then
		root.Anchored = false
		character:PivotTo(cframe)
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
	end
end

function CharacterLock.Unlock(player: Player, cframe: CFrame?)
	local character, humanoid, root = parts(player)
	local prev = saved[player]
	saved[player] = nil
	player:SetAttribute("BallArenaLocked", nil)
	if humanoid then
		humanoid.WalkSpeed = prev and prev.WalkSpeed or 16
		humanoid.JumpPower = prev and prev.JumpPower or 50
		humanoid.JumpHeight = prev and prev.JumpHeight or 7.2
		humanoid.AutoRotate = if prev then prev.AutoRotate else true
	end
	if character and root then
		root.Anchored = false
		if cframe then
			character:PivotTo(cframe)
		end
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

function CharacterLock.Forget(player: Player)
	saved[player] = nil
end

return CharacterLock
