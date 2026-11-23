--[[
	SetupLobbyArt (run once in Studio after importing RocketLobby.glb)

	In the Command Bar (View > Command Bar) run:
		require(game.ServerStorage.SetupLobbyArt)()

	It finds the imported model, then:
	  - renames it to LobbyArt and puts it in Workspace
	  - fixes its scale, rotation and position using three marker cubes from Blender, so the
	    models line up with the pads and prompts the game builds
	  - anchors everything and sets up collisions (precise for the ground, none for decoration
	    that moves or that you should walk through)
	  - deletes the marker cubes
	Running it again on an already set-up LobbyArt does nothing harmful.
]]

local Workspace = game:GetService("Workspace")

local MARKER_HEIGHT = -50 -- the markers sit 50 studs under the ground in Blender

local NO_COLLIDE = {
	ShowcaseRocket = true,
	Ocean = true,
	Floodlights = false,
}

local PRECISE_PREFIXES = { "Terrain_", "Complex_Ground", "City_Block", "Roads", "City_Roads", "LaunchMount" }

local function startsWithAny(name: string, prefixes: { string }): boolean
	for _, prefix in prefixes do
		if string.sub(name, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function findImported(): Model?
	local existing = Workspace:FindFirstChild("LobbyArt")
	if existing and existing:IsA("Model") then
		return existing
	end
	for _, item in Workspace:GetDescendants() do
		if item.Name == "Marker_Origin" then
			local model = item:FindFirstAncestorOfClass("Model")
			while model and model.Parent ~= Workspace and model.Parent:IsA("Model") do
				model = model.Parent :: Model
			end
			return model
		end
	end
	return nil
end

return function()
	local art = findImported()
	assert(art, "No imported lobby found. Use File > Import 3D and pick RocketLobby.glb first.")
	art.Name = "LobbyArt"
	art.Parent = Workspace

	local origin = art:FindFirstChild("Marker_Origin", true) :: BasePart?
	local xMarker = art:FindFirstChild("Marker_X100", true) :: BasePart?
	local zMarker = art:FindFirstChild("Marker_Z100", true) :: BasePart?

	if origin and xMarker and zMarker then
		-- Scale: the X marker is 100 studs from the origin marker in Blender.
		local distance = (xMarker.Position - origin.Position).Magnitude
		if math.abs(distance - 100) > 0.5 then
			art:ScaleTo(art:GetScale() * 100 / distance)
		end
		-- Rotation and position: put the markers back where Blender had them.
		local o = origin.Position
		local ex = (xMarker.Position - o).Unit
		local ez = (zMarker.Position - o).Unit
		local ey = ez:Cross(ex).Unit
		ez = ex:Cross(ey).Unit
		local measured = CFrame.fromMatrix(o, ex, ey, ez)
		local wanted = CFrame.new(0, MARKER_HEIGHT, 0)
		art:PivotTo(wanted * measured:Inverse() * art:GetPivot())
		print(`[SetupLobbyArt] fixed scale/rotation; origin marker now at {origin.Position}`)
		origin:Destroy()
		xMarker:Destroy()
		zMarker:Destroy()
	else
		print("[SetupLobbyArt] markers already removed; only refreshing part settings")
	end

	local count = 0
	for _, part in art:GetDescendants() do
		if part:IsA("BasePart") then
			count += 1
			part.Anchored = true
			part.Locked = false
			if NO_COLLIDE[part.Name] then
				part.CanCollide = false
				part.CanQuery = false
			end
			if part.Name == "Ocean" then
				part.Transparency = 0.2
				part.CastShadow = false
			end
			if part:IsA("MeshPart") and startsWithAny(part.Name, PRECISE_PREFIXES) then
				part.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
			end
		end
	end
	print(`[SetupLobbyArt] done: {count} parts in Workspace.LobbyArt. Save the place now.`)
end
