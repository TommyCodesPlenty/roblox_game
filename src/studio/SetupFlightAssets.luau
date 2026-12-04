--[[
	SetupFlightAssets (run once in Studio after importing FlightAssets.glb)

	In the Command Bar (View > Command Bar) run:
		require(game.ServerStorage.SetupFlightAssets)()

	It finds the imported model by its FlightMarker_Origin cube, then:
	  - fixes scale and rotation with the three marker cubes from Blender, so every model's
	    front faces the flight camera (+Z) and its top points up
	  - deletes the marker cubes
	  - moves every mesh (Rocket_*, Pickup_*, Hazard_*, Boss_*, Deco_*) into
	    ReplicatedStorage.FlightAssets, keeping its rotation; the flight run clones them from there
	Running it again replaces older copies with the same names.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PREFIXES = { "Rocket_", "Pickup_", "Hazard_", "Boss_", "Deco_" }

local function wanted(name: string): boolean
	for _, prefix in PREFIXES do
		if string.sub(name, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function findImported(): Instance?
	for _, item in Workspace:GetDescendants() do
		if item.Name == "FlightMarker_Origin" then
			local top: Instance = item
			while top.Parent and top.Parent ~= Workspace do
				top = top.Parent
			end
			return top
		end
	end
	return nil
end

return function()
	local import = findImported()
	assert(import, "No imported flight models found. Use File > Import 3D and pick FlightAssets.glb first.")

	local origin = import:FindFirstChild("FlightMarker_Origin", true) :: BasePart
	local xMarker = import:FindFirstChild("FlightMarker_X100", true) :: BasePart?
	local zMarker = import:FindFirstChild("FlightMarker_Z100", true) :: BasePart?
	assert(xMarker and zMarker, "The marker cubes are missing; import FlightAssets.glb again.")

	local o = origin.Position
	local distance = (xMarker.Position - o).Magnitude
	local scale = 100 / distance
	local ex = (xMarker.Position - o).Unit
	local ez = (zMarker.Position - o).Unit
	local ey = ez:Cross(ex).Unit
	ez = ex:Cross(ey).Unit
	-- How the import is turned compared with Blender; undo it for every part.
	local measured = CFrame.fromMatrix(o, ex, ey, ez)
	local fix = measured:Inverse()

	local folder = ReplicatedStorage:FindFirstChild("FlightAssets")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "FlightAssets"
		folder.Parent = ReplicatedStorage
	end

	local count = 0
	for _, part in import:GetDescendants() do
		if part:IsA("BasePart") and wanted(part.Name) then
			local old = folder:FindFirstChild(part.Name)
			if old then
				old:Destroy()
			end
			local rel = fix * part.CFrame
			part.Size *= scale
			part.CFrame = CFrame.new(rel.Position * scale) * rel.Rotation
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Locked = false
			-- Drop anything the importer attached (welds, extra models) and keep only the mesh.
			for _, child in part:GetChildren() do
				if child:IsA("JointInstance") or child:IsA("WeldConstraint") then
					child:Destroy()
				end
			end
			part.Parent = folder
			count += 1
		end
	end

	import:Destroy()
	print(`[SetupFlightAssets] done: {count} models in ReplicatedStorage.FlightAssets. Save the place now.`)
end
