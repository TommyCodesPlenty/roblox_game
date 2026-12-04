--[[
	SetupSkyArt (run once in Studio after importing SkyArt.glb)

	In the Command Bar (View > Command Bar) run:
		require(game.ServerStorage.SetupSkyArt)()

	It finds the imported model by its SkyMarker_Origin cube, then:
	  - fixes its scale, rotation and position with the three marker cubes from Blender, so every
	    island sits exactly where Config/SkyMap.json says (the game's rewards use those spots)
	  - renames it to SkyArt in Workspace, anchors it and gives the islands walkable collisions
	  - moves the Prop_ models (the treasure chest) to ReplicatedStorage.SkyProps
	  - deletes the marker cubes
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MARKER_HEIGHT = -50

local function findImported(): Model?
	for _, item in Workspace:GetDescendants() do
		if item.Name == "SkyMarker_Origin" then
			local model = item:FindFirstAncestorOfClass("Model")
			while model and model.Parent ~= Workspace and model.Parent:IsA("Model") do
				model = model.Parent :: Model
			end
			return model
		end
	end
	local existing = Workspace:FindFirstChild("SkyArt")
	return if existing and existing:IsA("Model") then existing else nil
end

return function()
	local art = findImported()
	assert(art, "No imported sky found. Use File > Import 3D and pick SkyArt.glb first.")
	local old = Workspace:FindFirstChild("SkyArt")
	if old and old ~= art then
		old:Destroy()
	end
	art.Name = "SkyArt"
	art.Parent = Workspace

	local origin = art:FindFirstChild("SkyMarker_Origin", true) :: BasePart?
	local xMarker = art:FindFirstChild("SkyMarker_X100", true) :: BasePart?
	local zMarker = art:FindFirstChild("SkyMarker_Z100", true) :: BasePart?
	if origin and xMarker and zMarker then
		local distance = (xMarker.Position - origin.Position).Magnitude
		if math.abs(distance - 100) > 0.5 then
			art:ScaleTo(art:GetScale() * 100 / distance)
		end
		local o = origin.Position
		local ex = (xMarker.Position - o).Unit
		local ez = (zMarker.Position - o).Unit
		local ey = ez:Cross(ex).Unit
		ez = ex:Cross(ey).Unit
		local measured = CFrame.fromMatrix(o, ex, ey, ez)
		art:PivotTo(CFrame.new(0, MARKER_HEIGHT, 0) * measured:Inverse() * art:GetPivot())
		origin:Destroy()
		xMarker:Destroy()
		zMarker:Destroy()
	end

	local props = ReplicatedStorage:FindFirstChild("SkyProps")
	if not props then
		props = Instance.new("Folder")
		props.Name = "SkyProps"
		props.Parent = ReplicatedStorage
	end
	local count = 0
	for _, part in art:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.Locked = false
			if string.sub(part.Name, 1, 5) == "Prop_" then
				local existing = props:FindFirstChild(part.Name)
				if existing then
					existing:Destroy()
				end
				part.CanCollide = false
				part.Parent = props
			else
				count += 1
				if part:IsA("MeshPart") then
					part.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
				end
			end
		end
	end
	print(`[SetupSkyArt] done: {count} islands in Workspace.SkyArt. Save the place now.`)
end
