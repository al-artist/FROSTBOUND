-- BuildM2.luau — FROSTBOUND M2 world content builder (Studio Edit context).
-- HOW TO RUN: Roblox Studio -> open FROSTBOUND place -> Command Bar (Edit mode) -> paste & run.
-- Adds: frozen pond + dock + 2 fishing spots, village workbench, 6 loot crates,
-- 3 stone outcrops + 3 berry bushes (in Workspace.ResourceNodes), 4 rabbits + 2 deer
-- (Workspace.Wildlife), pond trail pads (Map.Trails) and the pond sign (Map.Signs).
-- Safe to re-run: it only replaces the M2-created folders/nodes and "TrailPadM2"/"PondSign".
-- NOTE: use CFrame.Angles (CFrame.Angle is nil in this Roblox build).

local Workspace = game:GetService("Workspace")

local SNOW = Color3.fromRGB(226, 236, 244)
local PATH = Color3.fromRGB(196, 212, 228)
local STONE = Color3.fromRGB(96, 106, 120)
local STONE_DARK = Color3.fromRGB(70, 78, 92)
local WOOD = Color3.fromRGB(92, 66, 48)
local WOOD_DARK = Color3.fromRGB(64, 46, 36)
local WOOD_LIGHT = Color3.fromRGB(130, 96, 68)
local PINE = Color3.fromRGB(38, 74, 66)
local PINE_DARK = Color3.fromRGB(28, 58, 54)
local BERRY = Color3.fromRGB(196, 48, 60)
local ICE = Color3.fromRGB(168, 212, 232)
local ICE_DARK = Color3.fromRGB(96, 148, 176)
local STEEL = Color3.fromRGB(96, 122, 142)
local PANEL = Color3.fromRGB(14, 24, 36)
local AMBER = Color3.fromRGB(255, 176, 84)
local TEAL = Color3.fromRGB(120, 232, 220)
local ANGLES = CFrame.Angles

local mapFolder = Workspace:WaitForChild("Map")
local resourceFolder = Workspace:FindFirstChild("ResourceNodes")
assert(resourceFolder, "Workspace.ResourceNodes missing; run BuildM1.luau first")

-- ===== Clean previous M2 additions =====
for _, folderName in ipairs({"Workbenches", "LootContainers", "FishingSpots", "Wildlife"}) do
	local old = Workspace:FindFirstChild(folderName)
	if old then old:Destroy() end
end
for _, child in ipairs(mapFolder:GetChildren()) do
	if child.Name == "Pond" and child:IsA("Folder") then child:Destroy() end
end
local trails = mapFolder:FindFirstChild("Trails")
if trails then
	for _, child in ipairs(trails:GetChildren()) do
		if child.Name == "TrailPadM2" then child:Destroy() end
	end
end
local signs = mapFolder:FindFirstChild("Signs")
if signs then
	local old = signs:FindFirstChild("PondSign")
	if old then old:Destroy() end
end
for _, child in ipairs(resourceFolder:GetChildren()) do
	local id = tostring(child:GetAttribute("NodeId") or child.Name)
	if string.match(id, "^stone_") or string.match(id, "^berry_") then child:Destroy() end
end

local function newFolder(name, parent)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(200, 200, 200)
	for k, v in pairs(props) do
		if k ~= "Parent" then p[k] = v end
	end
	if props.Parent then p.Parent = props.Parent end
	return p
end

local function newPrompt(interactPart, action, targetId, actionText, objectText, maxDistance)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Parent = interactPart
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = maxDistance
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt:SetAttribute("Action", action)
	prompt:SetAttribute("TargetId", targetId)
	return prompt
end

-- ===== 1. Pond trail + sign =====
if trails then
	local waypoints = { Vector2.new(0, -12), Vector2.new(1.5, -23), Vector2.new(-2, -33), Vector2.new(-8, -39.5), Vector2.new(-8, -42) }
	for i = 1, #waypoints - 1 do
		local a, b = waypoints[i], waypoints[i + 1]
		local d = b - a
		local len = d.Magnitude
		local mid = (a + b) * 0.5
		local rotY = math.atan2(-d.Y, d.X)
		part{Name="TrailPadM2", Parent=trails, Size=Vector3.new(len + 2.6, 0.12, 6.5), CFrame=CFrame.new(mid.X, 0.025, mid.Y) * ANGLES(0, rotY, 0), Color=PATH, Material=Enum.Material.Snow, CanCollide=false, CastShadow=false}
	end
end

if signs then
	local x, z, rotY, width = 4, -13, math.pi, 10.5
	local model = Instance.new("Model")
	model.Name = "PondSign"
	model.Parent = signs
	part{Name="PostBase", Parent=model, Size=Vector3.new(2.6, 0.6, 2.6), CFrame=CFrame.new(x, 0.3, z), Color=STONE_DARK, Material=Enum.Material.Slate}
	part{Name="Post", Parent=model, Size=Vector3.new(0.7, 6.2, 0.7), CFrame=CFrame.new(x, 3.1, z), Color=WOOD_DARK, Material=Enum.Material.Wood}
	local boardCF = CFrame.new(x, 6.4, z) * ANGLES(0, rotY, 0)
	local board = part{Name="Board", Parent=model, Size=Vector3.new(width, 3.8, 0.4), CFrame=boardCF, Color=PANEL, Material=Enum.Material.SmoothPlastic}
	part{Name="SnowCap", Parent=model, Size=Vector3.new(width + 0.6, 0.5, 0.9), CFrame=boardCF * CFrame.new(0, 2.08, 0), Color=SNOW, Material=Enum.Material.Snow}
	for _, face in ipairs({Enum.NormalId.Front, Enum.NormalId.Back}) do
		local sg = Instance.new("SurfaceGui")
		sg.Name = "Face" .. face.Name
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 50
		sg.LightInfluence = 0
		sg.Parent = board
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.05, 0); pad.PaddingRight = UDim.new(0.05, 0)
		pad.PaddingTop = UDim.new(0.07, 0); pad.PaddingBottom = UDim.new(0.07, 0)
		pad.Parent = sg
		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1; title.Size = UDim2.new(1, 0, 0.4, 0)
		title.Font = Enum.Font.GothamBold; title.TextSize = 32; title.TextColor3 = TEAL
		title.TextXAlignment = Enum.TextXAlignment.Left; title.TextWrapped = true
		title.Text = "NORTH: FROZEN POND"; title.Parent = sg
		local body = Instance.new("TextLabel")
		body.BackgroundTransparency = 1; body.Position = UDim2.new(0, 0, 0.42, 0); body.Size = UDim2.new(1, 0, 0.58, 0)
		body.Font = Enum.Font.GothamMedium; body.TextSize = 20; body.TextColor3 = Color3.fromRGB(214, 228, 242)
		body.TextXAlignment = Enum.TextXAlignment.Left; body.TextYAlignment = Enum.TextYAlignment.Top; body.TextWrapped = true
		body.Text = "Fish from the dock with a Fishing Rod. Craft and cook from your pack near the village workbench."; body.Parent = sg
	end
end

-- ===== 2. Frozen pond + dock + fishing spots =====
local pondFolder = newFolder("Pond", mapFolder)
part{Name="PondIce", Parent=pondFolder, Shape=Enum.PartType.Cylinder, Size=Vector3.new(0.6, 44, 44), CFrame=CFrame.new(-8, -0.24, -62) * ANGLES(0, 0, math.rad(90)), Color=ICE, Material=Enum.Material.Ice, CastShadow=false}
part{Name="PondDeep", Parent=pondFolder, Shape=Enum.PartType.Cylinder, Size=Vector3.new(0.5, 26, 26), CFrame=CFrame.new(-8, -0.14, -62) * ANGLES(0, 0, math.rad(90)), Color=ICE_DARK, Material=Enum.Material.Ice, CanCollide=false, CastShadow=false}
for i = 1, 10 do
	local a = (i - 1) / 10 * math.pi * 2 + 0.25
	part{Name="ShoreSnow", Parent=pondFolder, Size=Vector3.new(7, 1.6, 4.2), CFrame=CFrame.new(-8 + math.cos(a) * 23.4, 0.5, -62 + math.sin(a) * 23.4) * ANGLES(0, -a + math.rad(90), 0), Color=SNOW, Material=Enum.Material.Snow, CanCollide=false, CastShadow=false}
end
-- Dock (planks along -Z from shore at z=-40 to z=-52)
for i = 0, 5 do
	part{Name="DockPlank", Parent=pondFolder, Size=Vector3.new(7.2, 0.35, 1.95), CFrame=CFrame.new(-8, 0.35, -41.2 - i * 2.05), Color=WOOD, Material=Enum.Material.WoodPlanks}
end
for _, px in ipairs({-11.4, -4.6}) do
	for _, pz in ipairs({-41.6, -46.8, -51.8}) do
		part{Name="DockPost", Parent=pondFolder, Shape=Enum.PartType.Cylinder, Size=Vector3.new(1.7, 0.55, 0.55), CFrame=CFrame.new(px, 0.8, pz) * ANGLES(0, 0, math.rad(90)), Color=WOOD_DARK, Material=Enum.Material.Wood}
	end
end
part{Name="DockSignBoard", Parent=pondFolder, Size=Vector3.new(0.4, 2.2, 2.2), CFrame=CFrame.new(-8, 1.6, -52.2), Color=WOOD_DARK, Material=Enum.Material.Wood}

local fishingFolder = newFolder("FishingSpots", Workspace)
local function fishingSpot(id, x, z)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = fishingFolder
	local interact = part{Name="InteractPart", Parent=model, Size=Vector3.new(3.2, 2.6, 3.2), CFrame=CFrame.new(x, 1.3, z), Transparency=1, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false}
	-- ice hole just beyond the dock edge
	part{Name="IceHole", Parent=model, Shape=Enum.PartType.Cylinder, Size=Vector3.new(0.12, 2.4, 2.4), CFrame=CFrame.new(x, 0.1, z - 2.4) * ANGLES(0, 0, math.rad(90)), Color=Color3.fromRGB(38, 68, 92), Material=Enum.Material.SmoothPlastic, CanCollide=false, CastShadow=false}
	-- bucket + leaning rod
	part{Name="Bucket", Parent=model, Shape=Enum.PartType.Cylinder, Size=Vector3.new(1.0, 1.0, 1.0), CFrame=CFrame.new(x + 1.0, 0.85, z) * ANGLES(0, 0, math.rad(90)), Color=STEEL, Material=Enum.Material.SmoothPlastic}
	part{Name="Rod", Parent=model, Shape=Enum.PartType.Cylinder, Size=Vector3.new(3.4, 0.14, 0.14), CFrame=CFrame.new(x - 1.0, 1.5, z - 0.6) * ANGLES(math.rad(55), 0, math.rad(90)), Color=Color3.fromRGB(176, 142, 92), Material=Enum.Material.Wood}
	newPrompt(interact, "Fish", id, "Fish", "Fishing Hole", 12)
	model.PrimaryPart = interact
	model:SetAttribute("SpotId", id)
	model:SetAttribute("DisplayName", "Fishing Hole")
	model:SetAttribute("Busy", false)
end
fishingSpot("fishing_spot_1", -11.0, -49.4)
fishingSpot("fishing_spot_2", -5.0, -49.4)

-- ===== 3. Workbench (village, east edge of the plaza) =====
local benchFolder = newFolder("Workbenches", Workspace)
local function bench(id, x, z)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = benchFolder
	part{Name="TableTop", Parent=model, Size=Vector3.new(7.6, 0.5, 3.3), CFrame=CFrame.new(x, 3.1, z), Color=WOOD, Material=Enum.Material.WoodPlanks}
	for _, dx in ipairs({-3.3, 3.3}) do
		for _, dz in ipairs({-1.2, 1.2}) do
			part{Name="Leg", Parent=model, Size=Vector3.new(0.55, 3.0, 0.55), CFrame=CFrame.new(x + dx, 1.45, z + dz), Color=WOOD_DARK, Material=Enum.Material.Wood}
		end
	end
	part{Name="BenchShelf", Parent=model, Size=Vector3.new(7.0, 0.35, 1.4), CFrame=CFrame.new(x, 1.0, z + 0.6), Color=WOOD_DARK, Material=Enum.Material.Wood}
	part{Name="BackBoard", Parent=model, Size=Vector3.new(7.6, 3.8, 0.4), CFrame=CFrame.new(x, 5.1, z + 1.45), Color=WOOD_DARK, Material=Enum.Material.Wood}
	part{Name="BackBoardSnow", Parent=model, Size=Vector3.new(8.0, 0.45, 0.8), CFrame=CFrame.new(x, 7.2, z + 1.45), Color=SNOW, Material=Enum.Material.Snow}
	part{Name="BoardSaw", Parent=model, Size=Vector3.new(3.4, 1.0, 0.12), CFrame=CFrame.new(x - 1.4, 5.4, z + 1.2), Color=STEEL, Material=Enum.Material.SmoothPlastic}
	part{Name="BoardHammerHandle", Parent=model, Size=Vector3.new(0.28, 1.9, 0.22), CFrame=CFrame.new(x + 1.9, 5.3, z + 1.2), Color=Color3.fromRGB(176, 142, 92), Material=Enum.Material.Wood}
	part{Name="BoardHammerHead", Parent=model, Size=Vector3.new(1.2, 0.5, 0.42), CFrame=CFrame.new(x + 1.9, 6.15, z + 1.2), Color=STEEL, Material=Enum.Material.SmoothPlastic}
	part{Name="AnvilBase", Parent=model, Size=Vector3.new(1.5, 0.7, 1.1), CFrame=CFrame.new(x + 2.3, 3.7, z - 0.3), Color=Color3.fromRGB(60, 66, 76), Material=Enum.Material.Slate}
	part{Name="AnvilTop", Parent=model, Size=Vector3.new(2.0, 0.45, 1.2), CFrame=CFrame.new(x + 2.3, 4.25, z - 0.3), Color=STEEL, Material=Enum.Material.SmoothPlastic}
	part{Name="PlankOnTable", Parent=model, Size=Vector3.new(2.8, 0.35, 0.6), CFrame=CFrame.new(x - 1.8, 3.5, z - 0.4) * ANGLES(0, math.rad(18), 0), Color=WOOD_LIGHT, Material=Enum.Material.Wood}
	local interact = part{Name="InteractPart", Parent=model, Size=Vector3.new(9, 6, 6.5), CFrame=CFrame.new(x, 3, z), Transparency=1, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false}
	newPrompt(interact, "OpenPack", id, "Open pack & craft", "Workbench", 11)
	model.PrimaryPart = interact
	model:SetAttribute("WorkbenchId", id)
	model:SetAttribute("DisplayName", "Workbench")
end
bench("workbench_village", 13, 5.5)

-- ===== 4. Loot crates =====
local crateFolder = newFolder("LootContainers", Workspace)
local function crate(id, x, z, rotDeg)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = crateFolder
	local rot = math.rad(rotDeg)
	local cf = CFrame.new(x, 0, z) * ANGLES(0, rot, 0)
	local function at(dx, y, dz) return cf * CFrame.new(dx, y, dz) end
	part{Name="Body", Parent=model, Size=Vector3.new(3.2, 2.4, 3.2), CFrame=at(0, 1.35, 0), Color=WOOD_LIGHT, Material=Enum.Material.WoodPlanks}
	part{Name="BandLow", Parent=model, Size=Vector3.new(3.42, 0.34, 3.42), CFrame=at(0, 0.62, 0), Color=STEEL, Material=Enum.Material.SmoothPlastic}
	part{Name="BandHigh", Parent=model, Size=Vector3.new(3.42, 0.34, 3.42), CFrame=at(0, 2.12, 0), Color=STEEL, Material=Enum.Material.SmoothPlastic}
	part{Name="Lid", Parent=model, Size=Vector3.new(3.5, 0.4, 3.5), CFrame=at(0, 2.72, 0), Color=WOOD_DARK, Material=Enum.Material.Wood}
	part{Name="SnowCap", Parent=model, Size=Vector3.new(3.3, 0.34, 3.0), CFrame=at(-0.05, 3.06, -0.1), Color=SNOW, Material=Enum.Material.Snow}
	part{Name="Marker", Parent=model, Size=Vector3.new(0.5, 0.5, 0.5), CFrame=at(1.25, 3.35, 1.25) * ANGLES(0, math.rad(45), 0), Color=TEAL, Material=Enum.Material.Neon, CastShadow=false}
	local interact = part{Name="InteractPart", Parent=model, Size=Vector3.new(4.6, 3.6, 4.6), CFrame=at(0, 1.8, 0), Transparency=1, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false}
	newPrompt(interact, "Loot", id, "Loot crate", "Supply Crate", 10)
	model.PrimaryPart = interact
	model:SetAttribute("ContainerId", id)
	model:SetAttribute("Tier", "Early")
	model:SetAttribute("RespawnSeconds", 180)
	model:SetAttribute("DisplayName", "Supply Crate")
	model:SetAttribute("Looted", false)
	model:SetAttribute("RestockSeconds", 180)
end
crate("crate_village_1", -23.5, 15.8, 20)
crate("crate_village_2", 21, 17.5, -15)
crate("crate_forest_1", -52, 14.5, 35)
crate("crate_forest_2", -88, -16.5, -25)
crate("crate_pond_1", 13.5, -53, 10)
crate("crate_pond_2", -31, -70, 50)

-- ===== 5. Resource nodes: stone outcrops + berry bushes =====
local function stoneNode(id, x, z, rotDeg)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = resourceFolder
	local rot = math.rad(rotDeg)
	local cf = CFrame.new(x, 0, z) * ANGLES(0, rot, 0)
	local function at(dx, y, dz, extraYaw)
		return cf * CFrame.new(dx, y, dz) * ANGLES(0, math.rad(extraYaw or 0), 0)
	end
	local interact = part{Name="InteractPart", Parent=model, Size=Vector3.new(5.8, 3.0, 5.8), CFrame=CFrame.new(x, 1.5, z), Transparency=1, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false}
	part{Name="Rock", Parent=model, Size=Vector3.new(2.7, 1.9, 2.3), CFrame=at(0, 0.85, 0, 20), Color=STONE, Material=Enum.Material.Slate}
	part{Name="Rock", Parent=model, Size=Vector3.new(1.8, 1.4, 1.7), CFrame=at(1.65, 0.6, 0.55, -30), Color=STONE_DARK, Material=Enum.Material.Slate}
	part{Name="Rock", Parent=model, Size=Vector3.new(1.5, 1.1, 1.3), CFrame=at(-1.55, 0.45, 0.75, 45), Color=STONE, Material=Enum.Material.Slate}
	part{Name="Rock", Parent=model, Size=Vector3.new(1.2, 0.9, 1.2), CFrame=at(-0.3, 0.4, -1.55, 10), Color=STONE_DARK, Material=Enum.Material.Slate}
	part{Name="SnowCap", Parent=model, Size=Vector3.new(1.9, 0.34, 1.6), CFrame=at(0.05, 1.92, 0, 20), Color=SNOW, Material=Enum.Material.Snow}
	newPrompt(interact, "Gather", id, "Gather Stone", "Stone Outcrop", 12)
	model.PrimaryPart = interact
	model:SetAttribute("NodeId", id)
	model:SetAttribute("ItemId", "Stone")
	model:SetAttribute("DisplayName", "stone outcrop")
	model:SetAttribute("MaxUses", 5)
	model:SetAttribute("RespawnSeconds", 60)
	model:SetAttribute("RemainingUses", 5)
	model:SetAttribute("Depleted", false)
end
stoneNode("stone_1", 10, 21.5, 10)
stoneNode("stone_2", -25, 17.5, -35)
stoneNode("stone_3", -58, 8.5, 60)

local function berryNode(id, x, z, rotDeg)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = resourceFolder
	local rot = math.rad(rotDeg)
	local cf = CFrame.new(x, 0, z) * ANGLES(0, rot, 0)
	local function at(dx, y, dz, extraYaw)
		return cf * CFrame.new(dx, y, dz) * ANGLES(0, math.rad(extraYaw or 0), 0)
	end
	local interact = part{Name="InteractPart", Parent=model, Size=Vector3.new(5.4, 3.2, 5.4), CFrame=CFrame.new(x, 1.6, z), Transparency=1, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false}
	part{Name="Foliage", Parent=model, Size=Vector3.new(3.6, 2.1, 3.6), CFrame=at(0, 1.5, 0, 0), Color=PINE, Material=Enum.Material.SmoothPlastic, CanCollide=false, CastShadow=false}
	part{Name="Foliage", Parent=model, Size=Vector3.new(2.8, 1.9, 2.8), CFrame=at(0.1, 2.75, 0.1, 25), Color=PINE_DARK, Material=Enum.Material.SmoothPlastic, CanCollide=false, CastShadow=false}
	part{Name="Foliage", Parent=model, Size=Vector3.new(1.9, 1.5, 1.9), CFrame=at(-0.05, 3.75, 0.05, 45), Color=PINE, Material=Enum.Material.SmoothPlastic, CanCollide=false, CastShadow=false}
	part{Name="Foliage", Parent=model, Size=Vector3.new(1.6, 1.5, 1.6), CFrame=at(1.85, 1.05, 0.7, 15), Color=PINE_DARK, Material=Enum.Material.SmoothPlastic, CanCollide=false, CastShadow=false}
	part{Name="Foliage", Parent=model, Size=Vector3.new(1.7, 1.4, 1.7), CFrame=at(-1.8, 1.0, -0.5, 30), Color=PINE, Material=Enum.Material.SmoothPlastic, CanCollide=false, CastShadow=false}
	local berryOffsets = {
		{1.9, 2.05, 0.4}, {-0.2, 2.15, 2.05}, {-1.95, 1.7, 0.5}, {0.9, 3.05, -0.9},
		{-0.9, 3.9, 0.6}, {0.6, 1.1, 2.15}, {-0.6, 2.6, -1.5}, {2.1, 1.2, -0.9},
	}
	for i, o in ipairs(berryOffsets) do
		part{Name="Berry", Parent=model, Shape=Enum.PartType.Ball, Size=Vector3.new(0.52, 0.52, 0.52), CFrame=at(o[1], o[2], o[3]), Color=(i % 3 == 0) and Color3.fromRGB(160, 34, 48) or BERRY, Material=Enum.Material.SmoothPlastic, CanCollide=false, CastShadow=false}
	end
	part{Name="SnowCap", Parent=model, Size=Vector3.new(1.4, 0.28, 1.4), CFrame=at(-0.05, 4.55, 0.05, 45), Color=SNOW, Material=Enum.Material.Snow, CanCollide=false, CastShadow=false}
	newPrompt(interact, "Gather", id, "Pick Berries", "Berry Bush", 12)
	model.PrimaryPart = interact
	model:SetAttribute("NodeId", id)
	model:SetAttribute("ItemId", "Berries")
	model:SetAttribute("DisplayName", "berry bush")
	model:SetAttribute("MaxUses", 3)
	model:SetAttribute("RespawnSeconds", 50)
	model:SetAttribute("RemainingUses", 3)
	model:SetAttribute("Depleted", false)
end
berryNode("berry_1", -19, -2, 15)
berryNode("berry_2", -34, 24, -20)
berryNode("berry_3", -82, 8, 40)

-- ===== 6. Wildlife =====
local wildlifeFolder = newFolder("Wildlife", Workspace)

local function finishAnimal(model, body, id, species, displayName, health, x, height, z, yawDeg, promptAction)
	newPrompt(body, "Hunt", id, promptAction, displayName, 9)
	model.PrimaryPart = body
	model:SetAttribute("AnimalId", id)
	model:SetAttribute("Species", species)
	model:SetAttribute("DisplayName", displayName)
	model:SetAttribute("MaxHealth", health)
	model:SetAttribute("Health", health)
	model:SetAttribute("State", "Wander")
	model:PivotTo(CFrame.new(x, height, z) * ANGLES(0, math.rad(yawDeg), 0))
end

local function rabbit(id, x, z, yawDeg)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = wildlifeFolder
	local fur = Color3.fromRGB(220, 225, 230)
	local furDark = Color3.fromRGB(196, 202, 210)
	local function rp(name, size, cf, color, shape, extra)
		local props = {Name=name, Parent=model, Size=size, CFrame=cf, Color=color or fur, Material=Enum.Material.SmoothPlastic, CanCollide=false}
		if shape then props.Shape = shape end
		if extra then for k, v in pairs(extra) do props[k] = v end end
		return part(props)
	end
	local body = rp("Body", Vector3.new(1.9, 1.3, 2.4), CFrame.new(0, 0, 0))
	rp("Head", Vector3.new(1.15, 1.05, 1.25), CFrame.new(0, 0.55, -1.35))
	rp("Nose", Vector3.new(0.24, 0.24, 0.24), CFrame.new(0, 0.42, -2.0), Color3.fromRGB(232, 150, 162), Enum.PartType.Ball)
	rp("Ear", Vector3.new(0.24, 1.05, 0.32), CFrame.new(-0.32, 1.42, -1.22) * ANGLES(0, 0, math.rad(8)), furDark)
	rp("Ear", Vector3.new(0.24, 1.05, 0.32), CFrame.new(0.32, 1.42, -1.22) * ANGLES(0, 0, math.rad(-8)), furDark)
	rp("Tail", Vector3.new(0.56, 0.56, 0.56), CFrame.new(0, 0.22, 1.28), Color3.fromRGB(244, 246, 248), Enum.PartType.Ball)
	rp("Paw", Vector3.new(0.4, 0.5, 1.0), CFrame.new(-0.6, -0.7, 0.62), fur)
	rp("Paw", Vector3.new(0.4, 0.5, 1.0), CFrame.new(0.6, -0.7, 0.62), fur)
	rp("Paw", Vector3.new(0.34, 0.5, 0.5), CFrame.new(-0.5, -0.7, -1.0), furDark)
	rp("Paw", Vector3.new(0.34, 0.5, 0.5), CFrame.new(0.5, -0.7, -1.0), furDark)
	finishAnimal(model, body, id, "Rabbit", "Rabbit", 2, x, 0.95, z, yawDeg, "Hunt")
end

local function deer(id, x, z, yawDeg)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = wildlifeFolder
	local coat = Color3.fromRGB(122, 90, 62)
	local coatDark = Color3.fromRGB(96, 70, 48)
	local bone = Color3.fromRGB(222, 214, 194)
	local function dp(name, size, cf, color, extra)
		local props = {Name=name, Parent=model, Size=size, CFrame=cf, Color=color or coat, Material=Enum.Material.SmoothPlastic, CanCollide=false}
		if extra then for k, v in pairs(extra) do props[k] = v end end
		return part(props)
	end
	local body = dp("Body", Vector3.new(1.5, 1.6, 3.4), CFrame.new(0, 0, 0))
	dp("Chest", Vector3.new(1.56, 1.7, 1.2), CFrame.new(0, 0.12, -1.35))
	dp("Neck", Vector3.new(0.75, 1.5, 0.8), CFrame.new(0, 1.1, -1.78))
	dp("Head", Vector3.new(0.85, 0.85, 1.35), CFrame.new(0, 1.95, -2.28), Color3.fromRGB(134, 100, 70))
	dp("Nose", Vector3.new(0.42, 0.36, 0.26), CFrame.new(0, 1.8, -2.98), Color3.fromRGB(40, 34, 30))
	dp("Ear", Vector3.new(0.22, 0.58, 0.42), CFrame.new(-0.58, 2.32, -2.0) * ANGLES(0, 0, math.rad(24)), coatDark)
	dp("Ear", Vector3.new(0.22, 0.58, 0.42), CFrame.new(0.58, 2.32, -2.0) * ANGLES(0, 0, math.rad(-24)), coatDark)
	dp("Antler", Vector3.new(0.14, 1.25, 0.14), CFrame.new(-0.36, 2.78, -2.05) * ANGLES(0, 0, math.rad(16)), bone)
	dp("Antler", Vector3.new(0.14, 1.25, 0.14), CFrame.new(0.36, 2.78, -2.05) * ANGLES(0, 0, math.rad(-16)), bone)
	dp("Antler", Vector3.new(0.12, 0.62, 0.12), CFrame.new(-0.7, 2.98, -2.05) * ANGLES(0, 0, math.rad(40)), bone)
	dp("Antler", Vector3.new(0.12, 0.62, 0.12), CFrame.new(0.7, 2.98, -2.05) * ANGLES(0, 0, math.rad(-40)), bone)
	dp("Antler", Vector3.new(0.12, 0.6, 0.12), CFrame.new(-0.42, 3.12, -2.38) * ANGLES(math.rad(-28), 0, math.rad(6)), bone)
	dp("Antler", Vector3.new(0.12, 0.6, 0.12), CFrame.new(0.42, 3.12, -2.38) * ANGLES(math.rad(-28), 0, math.rad(-6)), bone)
	dp("Leg", Vector3.new(0.34, 1.72, 0.34), CFrame.new(-0.52, -1.14, -1.15), coatDark)
	dp("Leg", Vector3.new(0.34, 1.72, 0.34), CFrame.new(0.52, -1.14, -1.15), coatDark)
	dp("Leg", Vector3.new(0.34, 1.72, 0.34), CFrame.new(-0.52, -1.14, 1.2), coatDark)
	dp("Leg", Vector3.new(0.34, 1.72, 0.34), CFrame.new(0.52, -1.14, 1.2), coatDark)
	dp("Tail", Vector3.new(0.42, 0.5, 0.5), CFrame.new(0, 0.35, 1.78), Color3.fromRGB(240, 236, 228))
	finishAnimal(model, body, id, "Deer", "Deer", 5, x, 2.0, z, yawDeg, "Hunt")
end

rabbit("rabbit_1", -24, 31, 30)
rabbit("rabbit_2", -42, 20, -40)
rabbit("rabbit_3", -93, 8, 70)
rabbit("rabbit_4", 14, -44, -15)
deer("deer_1", -72, 6, 60)
deer("deer_2", 34, -40, -110)

local counts = { parts = 0 }
for _, d in ipairs(Workspace:GetDescendants()) do
	if d:IsA("BasePart") then counts.parts += 1 end
end
print(string.format("M2 content built. Workspace parts: %d | crates: %d | fishing spots: %d | wildlife: %d | bench: %d",
	counts.parts, #crateFolder:GetChildren(), #fishingFolder:GetChildren(), #wildlifeFolder:GetChildren(), #benchFolder:GetChildren()))
