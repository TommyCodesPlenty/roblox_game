local Players = game:GetService("Players")
local player = Players.LocalPlayer
local root = workspace:WaitForChild("BallArena")
while root.Parent do
 local character = player.Character
 local hrp = character and character:FindFirstChild("HumanoidRootPart")
 local nearest, best = nil, math.huge
 local arenas = {}
 for _, arena in root:GetChildren() do
  if arena:IsA("Model") and arena:GetAttribute("ArenaId") then
   local p1, p2 = arena:FindFirstChild("Pad1"), arena:FindFirstChild("Pad2")
   if p1 and p2 then
    table.insert(arenas, arena)
    if hrp then
     local center = (p1.Position + p2.Position) * 0.5
     local delta = hrp.Position - center
     local distance = delta.X * delta.X + delta.Z * delta.Z
     if distance < best then nearest, best = arena, distance end
    end
   end
  end
 end
 for _, arena in arenas do
  for _, name in {"Pad1", "Pad2"} do
   local pad = arena:FindFirstChild(name)
   local gui = pad and pad:FindFirstChild("Label")
   if gui then gui.Enabled = arena == nearest end
  end
 end
 task.wait(0.1)
end
