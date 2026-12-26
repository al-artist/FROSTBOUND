-- BuildM1.luau — FROSTBOUND M1 graybox map builder.
-- HOW TO RUN: Roblox Studio -> open the FROSTBOUND place -> Command Bar (Edit mode) ->
-- paste this whole file and press Enter. It recreates Workspace.Map, Workspace.FireStations,
-- Workspace.ResourceNodes and the Lighting effects. It only removes those five roots plus
-- the template Baseplate/SpawnLocation. Map data is saved inside the place; this file is the
-- reproducible source of the M1 graybox.
--
-- NOTE: this Roblox version has CFrame.Angles (use it instead of CFrame.Angle, which is nil).

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

for _, name in ipairs({"Map", "FireStations", "ResourceNodes"}) do
	local old = Workspace:FindFirstChild(name)
	if old then old:Destroy() end
end
for _, name in ipairs({"Baseplate", "SpawnLocation"}) do
	local old = Workspace:FindFirstChild(name)
	if old and old:IsA("BasePart") then old:Destroy() end
end

local SNOW = Color3.fromRGB(226, 236, 244)
local SNOW_SHADE = Color3.fromRGB(208, 222, 236)
local PATH = Color3.fromRGB(196, 212, 228)
local STONE = Color3.fromRGB(96, 106, 120)
local STONE_DARK = Color3.fromRGB(70, 78, 92)
local WOOD = Color3.fromRGB(92, 66, 48)
local WOOD_DARK = Color3.fromRGB(64, 46, 36)
local WOOD_LIGHT = Color3.fromRGB(130, 96, 68)
local PINE = Color3.fromRGB(38, 74, 66)
local PINE_DARK = Color3.fromRGB(28, 58, 54)
local PINE_SNOW = Color3.fromRGB(214, 228, 238)
local AMBER = Color3.fromRGB(255, 176, 84)
local EMBER = Color3.fromRGB(255, 120, 48)
local PANEL = Color3.fromRGB(14, 24, 36)
local ANGLES = CFrame.Angles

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

local mapFolder = newFolder("Map", Workspace)
local villageFolder = newFolder("Village", mapFolder)
local forestFolder = newFolder("Forest", mapFolder)
local pathFolder = newFolder("Trails", mapFolder)
local signsFolder = newFolder("Signs", mapFolder)
local snowbanksFolder = newFolder("Snowbanks", mapFolder)
local fireFolder = newFolder("FireStations", Workspace)
local nodeFolder = newFolder("ResourceNodes", Workspace)

-- ===== Ground =====
part{Name="Ground", Parent=mapFolder, Size=Vector3.new(640, 8, 640), CFrame=CFrame.new(0, -4, 0), Color=SNOW, Material=Enum.Material.Snow, CastShadow=false}

-- ===== Distant snow ridges (horizon + natural north boundary) =====
local ridges = {
	{x=-115, z=-192, w=250, h=46, d=72, rot=8},
	{x=70, z=-208, w=230, h=64, d=82, rot=-6},
	{x=190, z=-160, w=140, h=38, d=64, rot=18},
	{x=-200, z=-150, w=120, h=34, d=60, rot=-14},
	{x=-40, z=-250, w=420, h=86, d=76, rot=3},
}
for i, r in ipairs(ridges) do
	part{Name="Ridge" .. i, Parent=snowbanksFolder, Size=Vector3.new(r.w, r.h, r.d), CFrame=CFrame.new(r.x, r.h / 2 - 2, r.z) * ANGLES(0, math.rad(r.rot), 0), Color=SNOW_SHADE, Material=Enum.Material.Snow, CastShadow=false}
end

-- ===== Village plaza + spawn =====
part{Name="VillagePlaza", Parent=villageFolder, Shape=Enum.PartType.Cylinder, Size=Vector3.new(1.0, 27, 27), CFrame=CFrame.new(0, -0.4, 2) * ANGLES(0, 0, math.rad(90)), Color=STONE, Material=Enum.Material.Slate}
local spawn = Instance.new("SpawnLocation")
spawn.Name = "VillageSpawn"
spawn.Parent = mapFolder
spawn.Anchored = true
spawn.Size = Vector3.new(12, 1, 12)
spawn.CFrame = CFrame.new(0, 0.5, 28)
spawn.Neutral = true
spawn.Duration = 0
spawn.Color = Color3.fromRGB(170, 200, 224)
spawn.Material = Enum.Material.Slate
spawn.TopSurface = Enum.SurfaceType.Smooth
spawn.BottomSurface = Enum.SurfaceType.Smooth

-- ===== Cabins (graybox) =====
local function cabin(name, x, z, w, d, h)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = villageFolder
	part{Name="Walls", Parent=model, Size=Vector3.new(w, h, d), CFrame=CFrame.new(x, h / 2, z), Color=WOOD, Material=Enum.Material.WoodPlanks}
	part{Name="RoofWood", Parent=model, Size=Vector3.new(w + 3, 0.7, d + 3), CFrame=CFrame.new(x, h + 0.2, z), Color=WOOD_DARK, Material=Enum.Material.Wood}
	part{Name="RoofSnow", Parent=model, Size=Vector3.new(w + 2.2, 1.1, d + 2.2), CFrame=CFrame.new(x, h + 1.05, z), Color=SNOW, Material=Enum.Material.Snow}
	part{Name="Door", Parent=model, Size=Vector3.new(3.2, 5.4, 0.35), CFrame=CFrame.new(x, 2.7, z + d / 2 + 0.12), Color=Color3.fromRGB(44, 32, 26), Material=Enum.Material.Wood}
	part{Name="WindowFrame", Parent=model, Size=Vector3.new(2.9, 2.7, 0.2), CFrame=CFrame.new(x - w * 0.27, 4.6, z + d / 2 + 0.06), Color=WOOD_DARK, Material=Enum.Material.Wood}
	part{Name="Window", Parent=model, Size=Vector3.new(2.2, 2.0, 0.3), CFrame=CFrame.new(x - w * 0.27, 4.6, z + d / 2 + 0.14), Color=AMBER, Material=Enum.Material.Neon}
	part{Name="SnowDrift", Parent=model, Size=Vector3.new(2.8, 1.3, d * 0.6), CFrame=CFrame.new(x + w / 2 + 1.4, 0.5, z + 1.2), Color=SNOW, Material=Enum.Material.Snow, CanCollide=false, CastShadow=false}
	part{Name="Chimney", Parent=model, Size=Vector3.new(1.6, 3.4, 1.6), CFrame=CFrame.new(x + w * 0.28, h + 2.2, z - d * 0.2), Color=STONE_DARK, Material=Enum.Material.Slate}
	part{Name="ChimneySnow", Parent=model, Size=Vector3.new(2.0, 0.5, 2.0), CFrame=CFrame.new(x + w * 0.28, h + 4.1, z - d * 0.2), Color=SNOW, Material=Enum.Material.Snow}
end
cabin("CabinWest", -28, 8, 14, 11, 8.5)
cabin("CabinEast", 28, 8, 14, 11, 8.5)
cabin("CabinNorthWest", -19, -22, 15, 11, 9.5)
cabin("CabinNorthEast", 21, -23, 15, 11, 9.5)

-- ===== Packed-snow trail from spawn to forest camp =====
local trail = {
	Vector2.new(0, 30), Vector2.new(0, 20), Vector2.new(-6, 15.5), Vector2.new(-16, 13),
	Vector2.new(-27, 10), Vector2.new(-38, 6), Vector2.new(-50, 2), Vector2.new(-62, -4),
	Vector2.new(-72, -10), Vector2.new(-75.5, -12),
}
for i = 1, #trail - 1 do
	local a, b = trail[i], trail[i + 1]
	local d = b - a
	local len = d.Magnitude
	local mid = (a + b) * 0.5
	local rotY = math.atan2(-d.Y, d.X)
	part{Name="TrailPad", Parent=pathFolder, Size=Vector3.new(len + 2.6, 0.12, 7), CFrame=CFrame.new(mid.X, 0.02, mid.Y) * ANGLES(0, rotY, 0), Color=PATH, Material=Enum.Material.Snow, CanCollide=false, CastShadow=false}
end

-- ===== Signs with SurfaceGui text =====
local function sign(name, x, z, rotY, width, titleText, bodyText)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = signsFolder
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
		pad.PaddingLeft = UDim.new(0.05, 0)
		pad.PaddingRight = UDim.new(0.05, 0)
		pad.PaddingTop = UDim.new(0.07, 0)
		pad.PaddingBottom = UDim.new(0.07, 0)
		pad.Parent = sg
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, 0, 0.4, 0)
		title.Font = Enum.Font.GothamBold
		title.TextSize = 34
		title.TextColor3 = AMBER
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextWrapped = true
		title.Text = titleText
		title.Parent = sg
		local body = Instance.new("TextLabel")
		body.Name = "Body"
		body.BackgroundTransparency = 1
		body.Position = UDim2.new(0, 0, 0.42, 0)
		body.Size = UDim2.new(1, 0, 0.58, 0)
		body.Font = Enum.Font.GothamMedium
		body.TextSize = 21
		body.TextColor3 = Color3.fromRGB(214, 228, 242)
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.TextWrapped = true
		body.Text = bodyText
		body.Parent = sg
	end
end
sign("WelcomeSign", 8.5, 23, math.pi, 12, "FROSTBOUND", "Gather wood. Light campfires. Stay warm - the cold only gets worse.")
sign("CampfireInfoSign", 7.5, 12.5, math.pi, 9.5, "CAMPFIRE", "Light with 2 Wood. Each wood adds 45 s (max 180 s). Warmth rises within 20 studs.")
sign("TrailSignVillage", -15, 18.5, math.rad(-122), 9.5, "WEST: FOREST TRAIL", "Follow the packed snow to the forest campfire and more wood piles.")
sign("TrailSignForest", -70.5, -8.2, math.rad(-101), 9.5, "FOREST TRAIL CAMP", "Relight with 2 Wood. The village lies east along the trail.")

-- ===== Spruce trees (chunky low-poly graybox) =====
local function spruce(parent, x, z, s, rotY)
	local model = Instance.new("Model")
	model.Name = "Spruce"
	model.Parent = parent
	part{Name="Trunk", Parent=model, Shape=Enum.PartType.Cylinder, Size=Vector3.new(5.2 * s, 1.9 * s, 1.9 * s), CFrame=CFrame.new(x, 2.6 * s, z) * ANGLES(0, 0, math.rad(90)), Color=WOOD_DARK, Material=Enum.Material.Wood}
	local tiers = {
		{y = 6.0 * s, w = 9.4 * s, h = 4.6 * s, color = PINE},
		{y = 9.4 * s, w = 6.9 * s, h = 4.3 * s, color = PINE_DARK},
		{y = 12.5 * s, w = 4.5 * s, h = 3.9 * s, color = PINE},
	}
	for i, t in ipairs(tiers) do
		part{Name="Foliage", Parent=model, Size=Vector3.new(t.w, t.h, t.w), CFrame=CFrame.new(x, t.y, z) * ANGLES(0, math.rad(45 + rotY + (i - 1) * 12), 0), Color=t.color, Material=Enum.Material.SmoothPlastic, CanCollide=false, CastShadow=false}
	end
	part{Name="SnowCap", Parent=model, Size=Vector3.new(3.1 * s, 1.2 * s, 3.1 * s), CFrame=CFrame.new(x, 14.5 * s, z) * ANGLES(0, math.rad(45 + rotY + 30), 0), Color=PINE_SNOW, Material=Enum.Material.Snow, CanCollide=false, CastShadow=false}
end
local trees = {
	{-34, -12, 1.25, 5}, {-46, -14, 1.05, 20}, {-56, -10, 1.4, -10}, {-52, -26, 1.1, 35}, {-64, -30, 1.0, 12},
	{-44, -32, 1.3, -25}, {-34, -30, 1.1, 8}, {-76, -34, 1.2, 15}, {-90, -32, 1.05, -18}, {-100, -22, 1.3, 28},
	{-106, -8, 1.15, -8}, {-97, 8, 1.05, 10}, {-110, -34, 1.1, 22}, {-112, -16, 1.25, -15}, {-108, 10, 1.2, 5},
	{-38, 20, 1.1, 30}, {-50, 24, 1.3, -20}, {-63, 20, 1.05, 14}, {-92, 16, 1.2, -12}, {-104, 22, 1.15, 18},
	{-99, -40, 1.25, 6}, {-58, -44, 1.2, -22}, {-30, -40, 1.15, 9}, {-86, -46, 1.3, 25},
	{22, -34, 1.15, 12}, {-30, 31, 1.2, -6}, {35, 29, 1.05, 16}, {-17, 35, 1.1, 4}, {38, -14, 1.2, 20},
}
for _, t in ipairs(trees) do
	spruce(forestFolder, t[1], t[2], t[3], t[4])
end

-- ===== Fire stations =====
local function fireStation(id, displayName, x, z)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = fireFolder
	local anchor = part{Name="Anchor", Parent=model, Size=Vector3.new(2, 2, 2), CFrame=CFrame.new(x, 1, z), Transparency=1, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false}
	for i = 1, 8 do
		local a = (i - 1) / 8 * math.pi * 2
		part{Name="RingStone", Parent=model, Size=Vector3.new(1.7, 0.9, 1.4), CFrame=CFrame.new(x + math.cos(a) * 3.5, 0.42, z + math.sin(a) * 3.5) * ANGLES(0, -a, 0), Color=(i % 2 == 0) and STONE or STONE_DARK, Material=Enum.Material.Slate}
	end
	for i = 0, 2 do
		part{Name="Log", Parent=model, Shape=Enum.PartType.Cylinder, Size=Vector3.new(4.6, 0.95, 0.95), CFrame=CFrame.new(x, 0.85, z) * ANGLES(0, math.rad(i * 60), 0), Color=WOOD_LIGHT, Material=Enum.Material.Wood}
	end
	part{Name="Flames", Parent=model, Size=Vector3.new(1.3, 1.9, 1.3), CFrame=CFrame.new(x, 2.1, z) * ANGLES(0, math.rad(45), 0), Color=Color3.fromRGB(255, 214, 120), Material=Enum.Material.Neon, Transparency=1, CanCollide=false, CastShadow=false}
	local flameOuter = part{Name="Flames", Parent=model, Size=Vector3.new(2.4, 3.0, 2.4), CFrame=CFrame.new(x, 2.6, z) * ANGLES(0, math.rad(45), 0), Color=EMBER, Material=Enum.Material.Neon, Transparency=1, CanCollide=false, CastShadow=false}
	local light = Instance.new("PointLight")
	light.Name = "Light"
	light.Enabled = false
	light.Color = AMBER
	light.Brightness = 3.2
	light.Range = 30
	light.Shadows = false
	light.Parent = flameOuter
	part{Name="Beacon", Parent=model, Size=Vector3.new(3, 72, 3), CFrame=CFrame.new(x, 37, z), Color=AMBER, Material=Enum.Material.Neon, Transparency=1, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false}
	local smokeAnchor = part{Name="SmokeAnchor", Parent=model, Size=Vector3.new(1, 1, 1), CFrame=CFrame.new(x, 4.4, z), Transparency=1, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false}
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Enabled = false
	smoke.Rate = 5
	smoke.Lifetime = NumberRange.new(3.5, 5)
	smoke.Speed = NumberRange.new(13, 18)
	smoke.SpreadAngle = Vector2.new(14, 14)
	smoke.Acceleration = Vector3.new(4, 2.5, 0)
	smoke.Color = ColorSequence.new(Color3.fromRGB(150, 160, 172), Color3.fromRGB(118, 128, 142))
	smoke.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(0.35, 6), NumberSequenceKeypoint.new(1, 16)})
	smoke.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1)})
	smoke.LightEmission = 0.15
	smoke.Parent = smokeAnchor
	local prompt = Instance.new("ProximityPrompt")
	prompt.Parent = anchor
	prompt.ActionText = "Light fire"
	prompt.ObjectText = displayName
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt:SetAttribute("Action", "Fire")
	prompt:SetAttribute("TargetId", id)
	model.PrimaryPart = anchor
	model:SetAttribute("StationId", id)
	model:SetAttribute("DisplayName", displayName)
	model:SetAttribute("MaxFuel", 180)
	model:SetAttribute("Radius", 20)
	model:SetAttribute("Fuel", 0)
	model:SetAttribute("Lit", false)
	model:SetAttribute("State", "Unlit")
	return model
end
fireStation("village_campfire", "Village Campfire", 0, 2)
fireStation("forest_campfire", "Forest Trail Campfire", -78, -14)

-- ===== Wood nodes =====
local function woodNode(id, x, z, rotY)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = nodeFolder
	local interact = part{Name="InteractPart", Parent=model, Size=Vector3.new(6.4, 3.4, 6.4), CFrame=CFrame.new(x, 1.7, z), Transparency=1, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false}
	local layout = {
		{y = 0.56, dz = -0.74, len = 5.4, dx = 0, jitter = -0.08, color = WOOD_LIGHT},
		{y = 0.56, dz = 0.74, len = 5.6, dx = 0.15, jitter = 0.06, color = Color3.fromRGB(118, 86, 60)},
		{y = 1.66, dz = -0.70, len = 5.1, dx = -0.25, jitter = 0.05, color = Color3.fromRGB(118, 86, 60)},
		{y = 1.66, dz = 0.70, len = 5.2, dx = 0.1, jitter = -0.07, color = WOOD_LIGHT},
		{y = 2.72, dz = 0.02, len = 4.5, dx = 0.05, jitter = 0.0, color = WOOD},
	}
	for _, l in ipairs(layout) do
		local angle = rotY + l.jitter
		local wx = x + (l.dx * math.cos(angle) + l.dz * math.sin(angle))
		local wz = z + (-l.dx * math.sin(angle) + l.dz * math.cos(angle))
		part{Name="Log", Parent=model, Shape=Enum.PartType.Cylinder, Size=Vector3.new(l.len, 1.1, 1.1), CFrame=CFrame.new(wx, l.y, wz) * ANGLES(0, angle, 0), Color=l.color, Material=Enum.Material.Wood}
	end
	part{Name="SnowCap", Parent=model, Size=Vector3.new(4.2, 0.32, 2.4), CFrame=CFrame.new(x, 3.3, z) * ANGLES(0, rotY, 0), Color=SNOW, Material=Enum.Material.Snow}
	local prompt = Instance.new("ProximityPrompt")
	prompt.Parent = interact
	prompt.ActionText = "Gather Wood"
	prompt.ObjectText = "Wood Pile"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt:SetAttribute("Action", "Gather")
	prompt:SetAttribute("TargetId", id)
	model.PrimaryPart = interact
	model:SetAttribute("NodeId", id)
	model:SetAttribute("MaxUses", 4)
	model:SetAttribute("RespawnSeconds", 45)
	model:SetAttribute("RemainingUses", 4)
	model:SetAttribute("Depleted", false)
	return model
end
woodNode("wood_village_1", -14, 21, math.rad(15))
woodNode("wood_village_2", 16, 17, math.rad(-20))
woodNode("wood_village_3", -10, -10, math.rad(70))
woodNode("wood_forest_1", -45, 12.5, math.rad(-35))
woodNode("wood_forest_2", -88, -2, math.rad(20))
woodNode("wood_forest_3", -72, -26, math.rad(100))

-- ===== Cold dusk lighting =====
Lighting.ClockTime = 16.7
Lighting.GeographicLatitude = 64
Lighting.Brightness = 2.0
Lighting.Ambient = Color3.fromRGB(96, 106, 128)
Lighting.OutdoorAmbient = Color3.fromRGB(132, 146, 166)
Lighting.EnvironmentDiffuseScale = 0.6
Lighting.EnvironmentSpecularScale = 0.6
Lighting.GlobalShadows = true
Lighting.FogColor = Color3.fromRGB(176, 196, 214)
Lighting.FogStart = 120
Lighting.FogEnd = 620
for _, name in ipairs({"FrostAtmosphere", "FrostBloom", "FrostColorCorrection", "FrostSunRays"}) do
	local old = Lighting:FindFirstChild(name)
	if old then old:Destroy() end
end
local atmosphere = Instance.new("Atmosphere")
atmosphere.Name = "FrostAtmosphere"
atmosphere.Density = 0.34
atmosphere.Offset = 0.15
atmosphere.Color = Color3.fromRGB(174, 192, 212)
atmosphere.Decay = Color3.fromRGB(112, 140, 172)
atmosphere.Glare = 0.15
atmosphere.Haze = 2.4
atmosphere.Parent = Lighting
local bloom = Instance.new("BloomEffect")
bloom.Name = "FrostBloom"
bloom.Intensity = 0.55
bloom.Size = 26
bloom.Threshold = 1.05
bloom.Parent = Lighting
local cc = Instance.new("ColorCorrectionEffect")
cc.Name = "FrostColorCorrection"
cc.Brightness = 0
cc.Contrast = 0.06
cc.Saturation = -0.06
cc.TintColor = Color3.fromRGB(238, 245, 255)
cc.Parent = Lighting
local rays = Instance.new("SunRaysEffect")
rays.Name = "FrostSunRays"
rays.Intensity = 0.05
rays.Spread = 0.7
rays.Parent = Lighting

local count = 0
for _, d in ipairs(Workspace:GetDescendants()) do
	if d:IsA("BasePart") then count += 1 end
end
print(string.format("M1 map built. Parts in Workspace: %d; fire stations: %d; wood nodes: %d; trees: %d", count, #fireFolder:GetChildren(), #nodeFolder:GetChildren(), #forestFolder:GetChildren()))
