--[[
	CameraController: the fixed front-facing match camera, plus turning the player's
	own movement controls off during a match and back on afterwards.

	Both players get exactly the same view: straight at the playfield, ball 1 on the
	left, ball 2 on the right. The distance is worked out from the screen's aspect
	ratio every frame, so the whole 70 x 50 field (plus a margin) always fits on
	desktop and on phones, leaving room at the top for the HUD.

	Respawns: the camera is re-applied every frame while in a match, so a reset
	character snaps straight back to the match view.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local State = require(script.Parent.State)

local CameraController = {}

local player = Players.LocalPlayer
local FOV = 50
local MARGIN = 4 -- studs around the playfield
local TOP_RESERVED = 0.16 -- fraction of the screen used by the HUD
local BOTTOM_RESERVED = 0.06

local active = false
local shakeUntil = 0
local shakeStrength = 0
local savedFov: number? = nil

local function getControls()
	local ok, controls = pcall(function()
		local scripts = player:FindFirstChild("PlayerScripts")
		local module = scripts and scripts:FindFirstChild("PlayerModule")
		if not module then return nil end
		local playerModule = require(module)
		return playerModule:GetControls()
	end)
	return ok and controls or nil
end

local function setControlsEnabled(enabled: boolean)
	local controls = getControls()
	if controls then
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end
end

-- Camera CFrame that fits the field for the current viewport. Exposed for AimController.
function CameraController.ComputeCFrame(origin: CFrame, viewport: Vector2): CFrame
	local combat = State.Config.Combat
	local halfW = combat.FieldWidth / 2 + 16
	local halfH = math.max(combat.FieldHeight / 2 + 10, math.abs(State.Config.Layout.FloorY) + 4)
	local aspect = math.max(0.3, viewport.X / math.max(1, viewport.Y))
	local tanHalf = math.tan(math.rad(FOV) / 2)
	local usable = 1 - TOP_RESERVED - BOTTOM_RESERVED
	local distForHeight = halfH / (tanHalf * usable)
	local distForWidth = halfW / (tanHalf * aspect)
	local distance = math.max(distForHeight, distForWidth) + 16
	-- Shift so the field sits in the middle of the usable (non-HUD) area
	local totalHalfH = distance * tanHalf
	local usableCentreFromTop = TOP_RESERVED + usable / 2 -- 0..1
	local offsetY = (usableCentreFromTop - 0.5) * 2 * totalHalfH
	return origin * CFrame.new(0, offsetY, distance)
end

local function apply()
	local origin = State.Origin()
	local camera = Workspace.CurrentCamera
	if not origin or not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV
	local cf = CameraController.ComputeCFrame(origin, camera.ViewportSize)
	local now = os.clock()
	if now < shakeUntil then
		local k = (shakeUntil - now) / 0.25 * shakeStrength
		cf = cf * CFrame.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
	end
	camera.CFrame = cf
end

-- Small screen shake when your ball takes a hit
function CameraController.Shake(strength: number)
	shakeStrength = math.max(strength, if os.clock() < shakeUntil then shakeStrength else 0)
	shakeUntil = os.clock() + 0.25
end

local function enter()
	if active then
		return
	end
	active = true
	local camera = Workspace.CurrentCamera
	savedFov = camera and camera.FieldOfView or 70
	setControlsEnabled(false)
	RunService:BindToRenderStep("BallArenaCamera", Enum.RenderPriority.Camera.Value + 1, apply)
end

local function exit()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep("BallArenaCamera")
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = savedFov or 70
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
	setControlsEnabled(true)
end

function CameraController.Start()
	State.OnChanged(function(new)
		if new then
			enter()
		else
			exit()
		end
	end)
	player.CharacterAdded:Connect(function()
		if active then
			-- New character: keep controls off; the render step restores the camera
			task.defer(setControlsEnabled, false)
		end
	end)
end

return CameraController
