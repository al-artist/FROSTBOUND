-- BuildM3.luau — FROSTBOUND v0.4 world rebuild (Arabic kids edition, huge circular map).
-- HOW TO RUN: Roblox Studio Edit mode -> Command Bar / MCP execute_luau -> run this whole file.
-- Rebuilds: Workspace.Map (ground, village, trails, signs, pond, landmarks, boundary),
-- FireStations (6), Trees (~600 grounded choppable spruces), ResourceNodes (stones + berries),
-- Hideouts (14 shelters with lanterns), LootContainers (hideout caches + supply crates),
-- FishingSpots (2), Workbenches (1), Wildlife (rabbits + deer). Removes the old floating
-- Mesh_AlpTrees4 models (the "flying trees" bug) and replaces them with five procedural,
-- grounded giant landmark spruces plus a watchtower.
-- NOTE: the live v0.4 rebuild was executed in three stages (stage 1: ground/boundary/village/
-- signs; stage 2: fires/trails/pond/bench/crates/hideouts/nodes/landmarks; stage 3: trees/
-- wildlife/lighting), passing shared.BuildM3 = { blockers, trailSegments } from stage 2 to
-- stage 3. This file holds the same content as one runnable script.
-- Tree placement is deterministic (Random seed 20261224) and avoids trails, village, pond,
-- fires, hideouts, landmarks and fixed nodes. All signs/prompts are Arabic.

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

-- ---- World constants -------------------------------------------------------------------
local R_WORLD = 742
local R_GROUND = 880
local POND = Vector2.new(-12, -215)
local POND_R = 38
local VILLAGE_R = 58

local SNOW = Color3.fromRGB(226, 236, 244)
local SNOW_SHADE = Color3.fromRGB(202, 218, 232)
local ICE = Color3.fromRGB(168, 214, 238)
local ICE_DEEP = Color3.fromRGB(96, 152, 190)
local PATH = Color3.fromRGB(184, 202, 220)
local PINE = Color3.fromRGB(40, 82, 72)
local PINE_DARK = Color3.fromRGB(28, 62, 58)
local PINE_SNOW = Color3.fromRGB(238, 246, 252)
local WOOD = Color3.fromRGB(126, 92, 62)
local WOOD_DARK = Color3.fromRGB(86, 62, 44)
local WOOD_LIGHT = Color3.fromRGB(164, 128, 92)
local STONE = Color3.fromRGB(118, 128, 142)
local STONE_DARK = Color3.fromRGB(86, 96, 112)
local STONE_LIGHT = Color3.fromRGB(150, 160, 174)
local FLAME = Color3.fromRGB(255, 138, 52)
local FLAME_CORE = Color3.fromRGB(255, 214, 128)
local PANEL = Color3.fromRGB(14, 24, 36)
local TEXT_LIGHT = Color3.fromRGB(226, 236, 247)
local AMBER = Color3.fromRGB(255, 190, 110)
local TEAL = Color3.fromRGB(150, 236, 224)
local BRASS = Color3.fromRGB(214, 178, 98)

local RTL = Enum.TextDirection.RightToLeft
local FONT_BOLD = Enum.Font.BuilderSansBold
local FONT_BLACK = Enum.Font.BuilderSansExtraBold
local FONT_MEDIUM = Enum.Font.BuilderSansMedium

local function ang(x, y, z)
	return CFrame.Angles(math.rad(x or 0), math.rad(y or 0), math.rad(z or 0))
end

-- ---- Cleanup old world -----------------------------------------------------------------
for _, name in ipairs({
	"Map", "FireStations", "ResourceNodes", "Trees", "Hideouts", "LootContainers",
	"FishingSpots", "Workbenches", "Wildlife", "Baseplate", "SpawnLocation",
}) do
	local old = Workspace:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end
for _, c in ipairs(Workspace:GetChildren()) do
	if c.Name == "Mesh_AlpTrees4" then
		c:Destroy()
	end
end

-- ---- Helpers ----------------------------------------------------------------------------
local function newFolder(name, parent)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent or Workspace
	return f
end

local function makePart(parent, name, size, cf, color, material, style)
	style = style or {}
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = if style.anchored ~= nil then style.anchored else true
	p.CanCollide = if style.cn ~= nil then style.cn else true
	p.CanQuery = if style.cq ~= nil then style.cq else true
	p.CanTouch = false
	p.CastShadow = style.shadow == true
	p.Transparency = style.trans or 0
	if style.shape then
		p.Shape = style.shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeDisc(parent, name, x, y, z, radius, thickness, color, material, style)
	local cf = CFrame.new(x, y, z) * ang(0, 0, 90)
	return makePart(parent, name, Vector3.new(thickness, radius * 2, radius * 2), cf, color, material, style)
end

local function newPrompt(part, action, targetId, actionText, objectText, maxDistance)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = maxDistance
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt.Parent = part
	prompt:SetAttribute("Action", action)
	prompt:SetAttribute("TargetId", targetId)
	return prompt
end

local function dist2(ax, az, bx, bz)
	local dx = ax - bx
	local dz = az - bz
	return dx * dx + dz * dz
end

local function distToSegment(px, pz, ax, az, bx, bz)
	local vx, vz = bx - ax, bz - az
	local wx, wz = px - ax, pz - az
	local len2 = vx * vx + vz * vz
	if len2 < 0.0001 then
		return math.sqrt(wx * wx + wz * wz)
	end
	local t = math.clamp((wx * vx + wz * vz) / len2, 0, 1)
	return math.sqrt(dist2(px, pz, ax + vx * t, az + vz * t))
end

-- ---- Data tables --------------------------------------------------------------------------
local FIRES = {
	{ id = "village_campfire", name = "نار القرية", x = 0, z = 2, village = true },
	{ id = "forest_campfire", name = "نار الغابة", x = -250, z = 55 },
	{ id = "lake_campfire", name = "نار البحيرة", x = -12, z = -148 },
	{ id = "hill_campfire", name = "نار التل", x = 285, z = 170 },
	{ id = "east_campfire", name = "نار الشرق", x = 330, z = -165 },
	{ id = "south_campfire", name = "نار الجنوب", x = -125, z = 320 },
}

local TRAILS = {
	{ { -10, 14 }, { -70, 10 }, { -140, 30 }, { -205, 45 }, { -238, 53 } }, -- to forest fire
	{ { 0, -16 }, { 0, -56 }, { -6, -92 }, { -12, -132 }, { -12, -160 }, { -12, -176 } }, -- lake + dock
	{ { 10, 12 }, { 80, 40 }, { 160, 80 }, { 235, 135 }, { 272, 162 } }, -- hill fire
	{ { 12, 0 }, { 90, -30 }, { 180, -70 }, { 270, -130 }, { 318, -155 } }, -- east fire
	{ { -8, 12 }, { -40, 90 }, { -80, 180 }, { -110, 260 }, { -120, 305 } }, -- south fire
}

local HIDEOUTS = {
	{ id = "hideout_01", type = "igloo", x = -120, z = 110 },
	{ id = "hideout_02", type = "lean_to", x = 125, z = 165 },
	{ id = "hideout_03", type = "snow_cave", x = -175, z = -70 },
	{ id = "hideout_04", type = "igloo", x = 60, z = -130 },
	{ id = "hideout_05", type = "lean_to", x = -70, z = 250 },
	{ id = "hideout_06", type = "snow_cave", x = 190, z = -40 },
	{ id = "hideout_07", type = "igloo", x = -430, z = 190 },
	{ id = "hideout_08", type = "lean_to", x = 455, z = 250 },
	{ id = "hideout_09", type = "snow_cave", x = -360, z = -290 },
	{ id = "hideout_10", type = "igloo", x = 410, z = -360 },
	{ id = "hideout_11", type = "lean_to", x = -335, z = 500 },
	{ id = "hideout_12", type = "snow_cave", x = 150, z = 520 },
	{ id = "hideout_13", type = "igloo", x = 595, z = 60 },
	{ id = "hideout_14", type = "lean_to", x = -590, z = -170 },
}

local GIANTS = {
	{ x = -420, z = -260 },
	{ x = 470, z = 290 },
	{ x = -470, z = 380 },
	{ x = 520, z = -330 },
	{ x = -40, z = 560 },
}

local STONE_SPOTS = {
	{ 10, 21.5 }, { -25, 18 }, { -58, 10 }, { 70, -30 }, { -130, 80 }, { 150, 90 },
	{ -170, -120 }, { 170, -160 }, { -300, 260 }, { 360, 80 }, { -420, -320 }, { 240, 420 },
}
local BERRY_SPOTS = {
	{ -19, -4 }, { -34, 25 }, { -80, 12 }, { 40, 22 }, { -190, 70 }, { 120, 230 },
	{ 60, -160 }, { 240, -60 }, { -330, 180 }, { 430, 300 }, { -120, -330 }, { -450, 60 },
}
local WILD_RABBITS = {
	{ -36, 34, 30 }, { -62, -6, -40 }, { -265, 70, 70 }, { 12, -170, -15 }, { 150, 150, 20 }, { -140, 245, 60 },
}
local WILD_DEER = {
	{ -235, 20, 60 }, { 60, -110, -110 }, { 300, 160, 10 },
}
local SUPPLY_CRATES = {
	{ id = "crate_supply_village_1", x = -23.5, z = 16, rot = 20 },
	{ id = "crate_supply_village_2", x = 22, z = 17, rot = -25 },
	{ id = "crate_supply_pond_1", x = 16, z = -190, rot = 10 },
	{ id = "crate_supply_pond_2", x = -44, z = -238, rot = 35 },
}

-- ---- Folders --------------------------------------------------------------------------------
local mapFolder = newFolder("Map", Workspace)
local groundFolder = newFolder("Ground", mapFolder)
local signsFolder = newFolder("Signs", mapFolder)
local villageFolder = newFolder("Village", mapFolder)
local trailsFolder = newFolder("Trails", mapFolder)
local pondFolder = newFolder("Pond", mapFolder)
local landmarksFolder = newFolder("Landmarks", mapFolder)
local boundaryFolder = newFolder("Boundary", mapFolder)
local fireFolder = newFolder("FireStations", Workspace)
local nodesFolder = newFolder("ResourceNodes", Workspace)
local treesFolder = newFolder("Trees", Workspace)
local hideoutsFolder = newFolder("Hideouts", Workspace)
local cratesFolder = newFolder("LootContainers", Workspace)
local fishingFolder = newFolder("FishingSpots", Workspace)
local benchFolder = newFolder("Workbenches", Workspace)
local wildlifeFolder = newFolder("Wildlife", Workspace)

local blockers = {} -- { x, z, r } no-tree zones
local trailSegments = {} -- { ax, az, bx, bz }
local function block(x, z, r)
	table.insert(blockers, { x = x, z = z, r = r })
end

-- ---- 1. Ground ----------------------------------------------------------------------------
makeDisc(groundFolder, "SnowGround", 0, -5, 0, R_GROUND, 10, SNOW, Enum.Material.Snow, { cq = true, shadow = false })
-- A few soft snow drifts for depth (non-colliding, never queried by shelter rays).
local decorRng = Random.new(777)
for _ = 1, 70 do
	local a = decorRng:NextNumber(0, math.pi * 2)
	local r = decorRng:NextNumber(80, 700)
	local x, z = math.cos(a) * r, math.sin(a) * r
	if math.sqrt(dist2(x, z, POND.X, POND.Y)) > POND_R + 8 and r > VILLAGE_R + 8 then
		local w = decorRng:NextNumber(6, 14)
		makePart(groundFolder, "SnowDrift", Vector3.new(w, 0.6, w * 0.7), CFrame.new(x, 0.05, z) * ang(0, decorRng:NextNumber(0, 360), 0), SNOW_SHADE, Enum.Material.Snow, { shape = Enum.PartType.Ball, cn = false, cq = false })
	end
end

-- ---- 2. Boundary: invisible wall ring + snow mountain ring ----------------------------------
for i = 0, 95 do
	local a = (i / 96) * math.pi * 2
	local px, pz = math.cos(a) * 750, math.sin(a) * 750
	makePart(boundaryFolder, "BoundaryWall", Vector3.new(6, 130, 56), CFrame.new(px, 58, pz) * CFrame.Angles(0, -a, 0), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = true, cq = false })
end
local mountainRng = Random.new(4242)
for i = 0, 71 do
	local a = (i / 72) * math.pi * 2 + mountainRng:NextNumber(-0.02, 0.02)
	local r = mountainRng:NextNumber(792, 838)
	local h = mountainRng:NextNumber(52, 108)
	local w = mountainRng:NextNumber(78, 132)
	local d = mountainRng:NextNumber(62, 94)
	local px, pz = math.cos(a) * r, math.sin(a) * r
	local yaw = math.deg(-a) + mountainRng:NextNumber(-18, 18)
	local col = if i % 2 == 0 then SNOW_SHADE else Color3.fromRGB(186, 204, 224)
	makePart(boundaryFolder, "BoundaryPeak", Vector3.new(w, h, d), CFrame.new(px, h / 2 - 6, pz) * ang(0, yaw, 0), col, Enum.Material.Snow, { cn = false, cq = false, shape = Enum.PartType.Ball })
	makePart(boundaryFolder, "BoundaryPeakTop", Vector3.new(w * 0.5, h * 0.62, d * 0.52), CFrame.new(px, h * 0.94, pz) * ang(0, yaw + 30, 0), SNOW, Enum.Material.Snow, { cn = false, cq = false, shape = Enum.PartType.Ball })
end

-- ---- 3. Village ------------------------------------------------------------------------------
makeDisc(villageFolder, "VillagePlazaSnow", 0, -0.25, 2, 27, 0.7, PATH, Enum.Material.Snow, { cn = true, cq = true })
makeDisc(villageFolder, "VillagePlazaPacked", 0, -0.06, 2, 15, 0.5, Color3.fromRGB(206, 220, 236), Enum.Material.Snow, { cn = true, cq = true })
local spawn = Instance.new("SpawnLocation")
spawn.Name = "VillageSpawn"
spawn.Size = Vector3.new(10, 1, 10)
spawn.CFrame = CFrame.new(0, 0.75, 28)
spawn.Anchored = true
spawn.Neutral = true
spawn.Duration = 0
spawn.Color = Color3.fromRGB(196, 212, 230)
spawn.Material = Enum.Material.Snow
spawn.TopSurface = Enum.SurfaceType.Smooth
spawn.BottomSurface = Enum.SurfaceType.Smooth
spawn.Parent = villageFolder

local function cabin(name, x, z, rotDeg, w, h, d, wallColor)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = villageFolder
	local cf = CFrame.new(x, 0, z) * ang(0, rotDeg, 0)
	local function at(dx, y, dz, extraYaw)
		return cf * CFrame.new(dx, y, dz) * ang(0, extraYaw or 0, 0)
	end
	local function P(nm, sz, c, col, mat, extra)
		local style = { cn = true }
		if extra then
			for k, v in pairs(extra) do
				style[k] = v
			end
		end
		return makePart(m, nm, sz, c, col, mat, style)
	end
	P("Foundation", Vector3.new(w + 1.4, 0.6, d + 1.4), at(0, 0.3, 0), STONE_DARK, Enum.Material.Slate)
	P("Walls", Vector3.new(w - 1.6, h, d - 1.2), at(0, 0.6 + h / 2, 0), wallColor or WOOD, Enum.Material.WoodPlanks)
	P("Interior", Vector3.new(w - 3.6, h - 1.4, d - 2.9), at(0, 0.6 + h / 2 + 0.2, 0), Color3.fromRGB(26, 30, 36), Enum.Material.Slate, { cn = false })
	P("RoofLeft", Vector3.new(w / 2 + 1.4, 0.55, d + 2.2), at(-w / 4, 0.6 + h + 1.1, 0) * ang(0, 0, 30), WOOD_DARK, Enum.Material.Wood)
	P("RoofRight", Vector3.new(w / 2 + 1.4, 0.55, d + 2.2), at(w / 4, 0.6 + h + 1.1, 0) * ang(0, 0, -30), WOOD_DARK, Enum.Material.Wood)
	P("SnowLeft", Vector3.new(w / 2 + 1.2, 0.5, d + 2.4), at(-w / 4 - 0.2, 0.6 + h + 1.5, 0) * ang(0, 0, 30), SNOW, Enum.Material.Snow, { cn = false })
	P("SnowRight", Vector3.new(w / 2 + 1.2, 0.5, d + 2.4), at(w / 4 + 0.2, 0.6 + h + 1.5, 0) * ang(0, 0, -30), SNOW, Enum.Material.Snow, { cn = false })
	P("Door", Vector3.new(2.6, 5.4, 0.35), at(0, 0.6 + 2.7, d / 2 - 0.75), WOOD_DARK, Enum.Material.Wood)
	P("WindowLeft", Vector3.new(1.6, 1.6, 0.3), at(-w / 2 + 2.6, 0.6 + 3.6, d / 2 - 0.68), FLAME_CORE, Enum.Material.Neon, { cn = false })
	P("WindowRight", Vector3.new(1.6, 1.6, 0.3), at(w / 2 - 2.6, 0.6 + 3.6, d / 2 - 0.68), FLAME_CORE, Enum.Material.Neon, { cn = false })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 110)
	light.Range = 18
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = m:FindFirstChild("Door")
	return m
end
cabin("VillageCabin_SW", -30, 9, 12, 14, 10, 9, WOOD)
cabin("VillageCabin_SE", 30, 8, -14, 13, 9.5, 9, Color3.fromRGB(112, 84, 60))
cabin("VillageCabin_NW", -21, -25, 150, 12, 9, 8.5, Color3.fromRGB(112, 84, 60))
cabin("VillageCabin_NE", 22, -25, -150, 13, 9.5, 9, WOOD)
-- supply pile logs near the plaza (decoration)
for i = 0, 3 do
	makePart(villageFolder, "DecoLog", Vector3.new(1.0, 4.4, 1.0), CFrame.new(-9 + i * 1.15, 0.75 + (if i % 2 == 0 then 0 else 0.85), 11.5) * ang(0, 0, 90), WOOD_LIGHT, Enum.Material.Wood, { cn = false })
end

-- ---- 4. Signs (Arabic) -------------------------------------------------------------------------
local function makeSign(folder, name, x, z, rotY, width, height, titleText, bodyText, small)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = folder
	makePart(m, "Post", Vector3.new(0.6, 6.2, 0.6), CFrame.new(x, 3.1, z), WOOD_DARK, Enum.Material.Wood)
	makePart(m, "PostBase", Vector3.new(2.2, 0.5, 2.2), CFrame.new(x, 0.25, z), STONE_DARK, Enum.Material.Slate)
	local boardCF = CFrame.new(x, 4.5 + height / 2, z) * CFrame.Angles(0, rotY, 0)
	local board = makePart(m, "Board", Vector3.new(width, height, 0.4), boardCF, PANEL, Enum.Material.SmoothPlastic)
	makePart(m, "SnowCap", Vector3.new(width + 0.5, 0.45, 0.9), boardCF * CFrame.new(0, height / 2 + 0.25, 0), SNOW, Enum.Material.Snow, { cn = false })
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local sg = Instance.new("SurfaceGui")
		sg.Name = "Face" .. face.Name
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 42
		sg.LightInfluence = 0
		sg.Parent = board
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.05, 0)
		pad.PaddingRight = UDim.new(0.06, 0)
		pad.PaddingTop = UDim.new(0.06, 0)
		pad.PaddingBottom = UDim.new(0.06, 0)
		pad.Parent = sg
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, 0, 0.38, 0)
		title.Font = FONT_BLACK
		title.TextColor3 = AMBER
		title.TextDirection = RTL
		title.TextXAlignment = Enum.TextXAlignment.Center
		title.TextYAlignment = Enum.TextYAlignment.Center
		title.TextScaled = true
		title.TextWrapped = true
		title.Text = titleText
		local tc = Instance.new("UITextSizeConstraint")
		tc.MaxTextSize = if small then 30 else 38
		tc.MinTextSize = 10
		tc.Parent = title
		title.Parent = sg
		local body = Instance.new("TextLabel")
		body.Name = "Body"
		body.BackgroundTransparency = 1
		body.Position = UDim2.new(0, 0, 0.41, 0)
		body.Size = UDim2.new(1, 0, 0.59, 0)
		body.Font = FONT_MEDIUM
		body.TextColor3 = TEXT_LIGHT
		body.TextDirection = RTL
		body.TextXAlignment = Enum.TextXAlignment.Right
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.TextScaled = true
		body.TextWrapped = true
		body.Text = bodyText
		local bc = Instance.new("UITextSizeConstraint")
		bc.MaxTextSize = if small then 19 else 24
		bc.MinTextSize = 8
		bc.Parent = body
		body.Parent = sg
	end
	return m
end

makeSign(signsFolder, "WelcomeSign", 9.5, 22.5, math.pi, 12.5, 5.4,
	"فروستباوند",
	"اقطع الأشجار لتجمع الخشب، وأشعل النار لتبقى دافئًا. الكشاف يضيء لك الليل!")
makeSign(signsFolder, "CampfireInfoSign", 8.0, 13.5, math.pi, 11.5, 4.8,
	"نار المخيم",
	"أشعلها بـ 2 خشب. كل خشب يضيف 45 ثانية (حتى 180). الدفء يصل إلى 20 مترًا حولها.")
makeSign(signsFolder, "TrailSignWest", -14, 22, 125, 10.5, 4.2,
	"غربًا: الغابة",
	"أشجار كثيرة لتقطيع الخشب، ونار الغابة في نهاية الطريق.")
makeSign(signsFolder, "TrailSignNorth", 7, -36, math.pi, 11, 4.2,
	"شمالًا: البحيرة المتجمدة",
	"اصطد من الرصيف بالصنارة، وابحث عن المخابئ على طول الطريق.")
makeSign(signsFolder, "TrailSignEast", 22, -4, -80, 10.5, 4.2,
	"شرقًا: نار التل ونار الشرق",
	"اتبع الطريق المضغوط بين الأشجار.")
makeSign(signsFolder, "TrailSignSouth", -8, 44, 0, 10.5, 4.2,
	"جنوبًا: نار الجنوب",
	"اتبع الطريق المضغوط جنوبًا.")
-- boundary signs
for i = 0, 7 do
	local a = (i / 8) * math.pi * 2 + 0.3
	local x, z = math.cos(a) * 705, math.sin(a) * 705
	makeSign(signsFolder, "BoundarySign" .. i, x, z, math.deg(a) + 180, 9.5, 3.8,
		"حدود العالم",
		"ارجع إلى القرية — لا يمكنك الذهاب أبعد من هنا.", true)
end

-- ---- 5. Fire stations ---------------------------------------------------------------------------
local function buildFireStation(def, index)
	local model = Instance.new("Model")
	model.Name = def.id
	model.Parent = fireFolder
	local x, z = def.x, def.z
	makeDisc(model, "AshPad", x, 0.07, z, 4.7, 0.14, Color3.fromRGB(54, 52, 60), Enum.Material.Slate, { cn = false, cq = false })
	makeDisc(model, "EmberCore", x, 0.22, z, 1.9, 0.12, FLAME, Enum.Material.Neon, { cn = false, cq = false, trans = 0.25 })
	for i = 0, 7 do
		local a = (i / 8) * math.pi * 2 + 0.2
		makePart(model, "RingStone", Vector3.new(1.8, 1.3, 1.5), CFrame.new(x + math.cos(a) * 3.1, 0.62, z + math.sin(a) * 3.1) * ang(0, math.deg(-a) + i * 23, 0), STONE_DARK, Enum.Material.Slate)
	end
	makePart(model, "Log", Vector3.new(4.6, 0.8, 0.8), CFrame.new(x, 0.95, z) * ang(0, 35, 0), WOOD, Enum.Material.Wood)
	makePart(model, "Log", Vector3.new(4.6, 0.8, 0.8), CFrame.new(x, 0.95, z) * ang(0, -35, 0), WOOD_DARK, Enum.Material.Wood)
	local inner = makePart(model, "Flames", Vector3.new(2.0, 2.0, 2.0), CFrame.new(x, 1.95, z), FLAME_CORE, Enum.Material.Neon, { shape = Enum.PartType.Ball, cn = false, cq = false, trans = 0.05 })
	local outer = makePart(model, "Flames", Vector3.new(3.4, 3.4, 3.4), CFrame.new(x, 2.55, z), FLAME, Enum.Material.Neon, { shape = Enum.PartType.Ball, cn = false, cq = false, trans = 0.3 })
	local light = Instance.new("PointLight")
	light.Name = "Light"
	light.Color = Color3.fromRGB(255, 172, 86)
	light.Range = 34
	light.Brightness = 3.2
	light.Shadows = false
	light.Enabled = false
	light.Parent = outer
	-- smoke
	local smokeAnchor = makePart(model, "SmokeAnchor", Vector3.new(0.2, 0.2, 0.2), CFrame.new(x, 5.4, z), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = false, cq = false })
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(150, 160, 172), Color3.fromRGB(96, 106, 120))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4.2) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.7, 0.65), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(2.6, 4.2)
	smoke.Rate = 4
	smoke.Speed = NumberRange.new(4.5, 7)
	smoke.SpreadAngle = Vector2.new(7, 7)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Acceleration = Vector3.new(1.2, 1.2, 0.8)
	smoke.LightInfluence = 0.4
	smoke.Enabled = false
	smoke.Parent = smokeAnchor
	-- beacon (tall pale column, shown while burning)
	makePart(model, "Beacon", Vector3.new(1.8, 90, 1.8), CFrame.new(x, 47, z), Color3.fromRGB(255, 214, 160), Enum.Material.Neon, { trans = 0.86, cn = false, cq = false })
	-- invisible anchor + prompt
	local anchor = makePart(model, "Anchor", Vector3.new(6, 2.6, 6), CFrame.new(x, 1.3, z), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = false, cq = false })
	newPrompt(anchor, "Fire", def.id, "أشعل النار", def.name, 14)
	model.PrimaryPart = anchor
	model:SetAttribute("StationId", def.id)
	model:SetAttribute("DisplayName", def.name)
	model:SetAttribute("MaxFuel", 180)
	model:SetAttribute("Radius", 20)
	model:SetAttribute("Lit", false)
	model:SetAttribute("State", "Unlit")
	block(x, z, 17)
	-- station sign facing the village (non-village stations)
	if not def.village then
		local len = math.max(1, math.sqrt(x * x + z * z))
		local ux, uz = x / len, z / len
		local px, pz = math.cos(math.atan2(uz, ux) + math.pi / 2), math.sin(math.atan2(uz, ux) + math.pi / 2)
		local sx, sz = x - ux * 11 + px * 9, z - uz * 11 + pz * 9
		makeSign(signsFolder, "Sign_" .. def.id, sx, sz, math.atan2(-x, -z), 9.6, 4.0,
			def.name, "أشعل النار بـ 2 خشب. كل خشب يضيف 45 ثانية (حتى 180).", true)
		block(sx, sz, 8)
	end
end
for i, def in ipairs(FIRES) do
	buildFireStation(def, i)
end

-- ---- 6. Trails (packed snow pads + amber guide posts) -------------------------------------------
local postCounter = 0
for ti, pts in ipairs(TRAILS) do
	for i = 1, #pts - 1 do
		local ax, az = pts[i][1], pts[i][2]
		local bx, bz = pts[i + 1][1], pts[i + 1][2]
		table.insert(trailSegments, { ax, az, bx, bz })
		local dx, dz = bx - ax, bz - az
		local len = math.sqrt(dx * dx + dz * dz)
		local midX, midZ = (ax + bx) / 2, (az + bz) / 2
		local rotY = math.atan2(-dz, dx)
		makePart(trailsFolder, "TrailPad", Vector3.new(len + 3.2, 0.16, 7.4), CFrame.new(midX, 0.06, midZ) * ang(0, math.deg(rotY), 0), PATH, Enum.Material.Snow, { cn = false, cq = true })
		-- guide posts every ~46 studs
		local count = math.max(1, math.floor(len / 46 + 0.5))
		if count >= 1 then
			for k = 0, count - 1 do
				local t = (k + 0.5) / count
				local px, pz = ax + dx * t, az + dz * t
				local nx, nz = -dz / len, dx / len
				local side = if (postCounter % 2 == 0) then 4.9 else -4.9
				postCounter += 1
				local qx, qz = px + nx * side, pz + nz * side
				makePart(trailsFolder, "TrailPost", Vector3.new(0.4, 2.8, 0.4), CFrame.new(qx, 1.4, qz), WOOD_DARK, Enum.Material.Wood, { cn = false, cq = false })
				makePart(trailsFolder, "TrailPostLamp", Vector3.new(0.56, 0.56, 0.56), CFrame.new(qx, 3.0, qz), AMBER, Enum.Material.Neon, { shape = Enum.PartType.Ball, cn = false, cq = false })
			end
		end
	end
end

-- ---- 7. Frozen pond + dock + fishing spots ---------------------------------------------------------
makeDisc(pondFolder, "PondIce", POND.X, -0.24, POND.Y, POND_R, 0.6, ICE, Enum.Material.Ice, { cn = true, cq = true })
makeDisc(pondFolder, "PondDeep", POND.X, -0.14, POND.Y, POND_R * 0.6, 0.5, ICE_DEEP, Enum.Material.Ice, { cn = false, cq = false })
for i = 0, 13 do
	local a = (i / 14) * math.pi * 2 + 0.2
	makePart(pondFolder, "ShoreSnow", Vector3.new(9, 1.8, 5.4), CFrame.new(POND.X + math.cos(a) * (POND_R + 3.2), 0.55, POND.Y + math.sin(a) * (POND_R + 3.2)) * ang(0, math.deg(-a) + 90, 0), SNOW, Enum.Material.Snow, { shape = Enum.PartType.Ball, cn = false, cq = false })
end
local dockZ0 = POND.Y + POND_R - 1 -- -178
for i = 0, 11 do
	makePart(pondFolder, "DockPlank", Vector3.new(7.4, 0.35, 2.0), CFrame.new(-12, 0.36, dockZ0 - i * 2.1), WOOD, Enum.Material.WoodPlanks)
end
for _, px in ipairs({ -15.4, -8.6 }) do
	for _, pz in ipairs({ dockZ0 - 2, dockZ0 - 12, dockZ0 - 23 }) do
		makePart(pondFolder, "DockPost", Vector3.new(1.9, 0.6, 0.6), CFrame.new(px, 0.85, pz) * ang(0, 0, 90), WOOD_DARK, Enum.Material.Wood)
	end
end
local dockEndZ = dockZ0 - 23.1
-- frozen pond sign
makeSign(signsFolder, "PondSign", -24, dockZ0 + 5, 25, 11, 4.2,
	"البحيرة المتجمدة",
	"اصطد من الرصيف بالصنارة. اصنع الصنارة من طاولة العمل في القرية.")
block(-24, dockZ0 + 5, 8)

local function fishingSpot(id, x, z)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = fishingFolder
	local interact = makePart(model, "InteractPart", Vector3.new(3.6, 2.8, 3.6), CFrame.new(x, 1.4, z), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = false, cq = false })
	makeDisc(model, "IceHole", x, 0.12, z - 2.6, 1.35, 0.14, Color3.fromRGB(34, 62, 88), Enum.Material.SmoothPlastic, { cn = false, cq = false })
	makeDisc(model, "Bucket", x + 1.3, 0.9, z, 0.5, 1.0, STONE_LIGHT, Enum.Material.SmoothPlastic)
	makePart(model, "Rod", Vector3.new(3.6, 0.15, 0.15), CFrame.new(x - 1.2, 1.6, z - 0.5) * CFrame.Angles(0, 0, math.rad(90)) * ang(0, 0, 28), Color3.fromRGB(176, 142, 92), Enum.Material.Wood, { cn = false, cq = false })
	newPrompt(interact, "Fish", id, "اصطد", "ثقب صيد", 12)
	model.PrimaryPart = interact
	model:SetAttribute("SpotId", id)
	model:SetAttribute("DisplayName", "ثقب صيد")
	model:SetAttribute("Busy", false)
end
fishingSpot("fishing_spot_1", -14.2, dockEndZ + 0.4)
fishingSpot("fishing_spot_2", -9.8, dockEndZ + 0.4)

-- ---- 8. Workbench (village) -------------------------------------------------------------------------
do
	local id, x, z = "workbench_village", 13, 5.5
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = benchFolder
	makePart(model, "TableTop", Vector3.new(7.6, 0.5, 3.3), CFrame.new(x, 3.1, z), WOOD, Enum.Material.WoodPlanks)
	for _, dx in ipairs({ -3.3, 3.3 }) do
		for _, dz in ipairs({ -1.2, 1.2 }) do
			makePart(model, "Leg", Vector3.new(0.55, 3.0, 0.55), CFrame.new(x + dx, 1.45, z + dz), WOOD_DARK, Enum.Material.Wood)
		end
	end
	makePart(model, "BenchShelf", Vector3.new(7.0, 0.35, 1.4), CFrame.new(x, 1.0, z + 0.6), WOOD_DARK, Enum.Material.Wood)
	makePart(model, "BackBoard", Vector3.new(7.6, 3.8, 0.4), CFrame.new(x, 5.1, z + 1.45), WOOD_DARK, Enum.Material.Wood)
	makePart(model, "BackBoardSnow", Vector3.new(8.0, 0.45, 0.8), CFrame.new(x, 7.2, z + 1.45), SNOW, Enum.Material.Snow)
	makePart(model, "BoardSaw", Vector3.new(3.4, 1.0, 0.12), CFrame.new(x - 1.4, 5.4, z + 1.2), STONE_LIGHT, Enum.Material.SmoothPlastic)
	makePart(model, "BoardHammerHandle", Vector3.new(0.28, 1.9, 0.22), CFrame.new(x + 1.9, 5.3, z + 1.2), Color3.fromRGB(176, 142, 92), Enum.Material.Wood)
	makePart(model, "BoardHammerHead", Vector3.new(1.2, 0.5, 0.42), CFrame.new(x + 1.9, 6.15, z + 1.2), STONE_LIGHT, Enum.Material.SmoothPlastic)
	makePart(model, "PlankOnTable", Vector3.new(2.8, 0.35, 0.6), CFrame.new(x - 1.8, 3.5, z - 0.4) * ang(0, 18, 0), WOOD_LIGHT, Enum.Material.Wood)
	local interact = makePart(model, "InteractPart", Vector3.new(9, 6, 6.5), CFrame.new(x, 3, z), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = false, cq = false })
	newPrompt(interact, "OpenPack", id, "افتح الحقيبة", "طاولة العمل", 11)
	model.PrimaryPart = interact
	model:SetAttribute("WorkbenchId", id)
	model:SetAttribute("DisplayName", "طاولة العمل")
	block(x, z, 9)
end

-- ---- 9. Crates (supply crates + hideout caches) ---------------------------------------------------------
local function buildCrate(id, x, z, rotDeg, opts)
	opts = opts or {}
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = cratesFolder
	local cf = CFrame.new(x, 0, z) * ang(0, rotDeg or 0, 0)
	local function at(dx, y, dz)
		return cf * CFrame.new(dx, y, dz)
	end
	local bodyColor = if opts.hideout then Color3.fromRGB(132, 100, 66) else WOOD_LIGHT
	local trimColor = if opts.hideout then BRASS else STONE_DARK
	local s = if opts.hideout then 1.0 else 0.95
	makePart(model, "Body", Vector3.new(3.3 * s, 2.4 * s, 3.3 * s), at(0, 1.35, 0), bodyColor, Enum.Material.WoodPlanks)
	makePart(model, "Lid", Vector3.new(3.55 * s, 0.45 * s, 3.55 * s), at(0, 2.62 * s, 0), if opts.hideout then Color3.fromRGB(150, 116, 78) else WOOD_DARK, Enum.Material.WoodPlanks)
	makePart(model, "Lock", Vector3.new(0.7, 0.8, 0.22), at(0, 1.75, 1.68 * s), trimColor, Enum.Material.SmoothPlastic)
	for _, sx in ipairs({ -1, 1 }) do
		makePart(model, "Trim", Vector3.new(0.3, 2.5 * s, 3.5 * s), at(sx * 1.55 * s, 1.35, 0), trimColor, Enum.Material.WoodPlanks)
	end
	if opts.hideout then
		-- amber marker post so a hideout cache reads clearly at night
		makePart(model, "MarkerPost", Vector3.new(0.25, 1.5, 0.25), at(1.7, 3.2, -1.3), WOOD_DARK, Enum.Material.Wood, { cn = false, cq = false })
		makePart(model, "MarkerLamp", Vector3.new(0.6, 0.6, 0.6), at(1.7, 4.05, -1.3), AMBER, Enum.Material.Neon, { shape = Enum.PartType.Ball, cn = false, cq = false })
	end
	local interact = makePart(model, "InteractPart", Vector3.new(4.6, 3.6, 4.6), at(0, 1.8, 0), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = false, cq = false })
	newPrompt(interact, "Loot", id, if opts.hideout then "خذ المؤن" else "اجمع المؤن", if opts.hideout then "صندوق المخبأ" else "صندوق إمدادات", 10)
	model.PrimaryPart = interact
	model:SetAttribute("ContainerId", id)
	model:SetAttribute("Tier", opts.tier or "Early")
	model:SetAttribute("DisplayName", if opts.hideout then "صندوق المخبأ" else "صندوق إمدادات")
	model:SetAttribute("RespawnSeconds", opts.respawn or 200)
	model:SetAttribute("Looted", false)
	return model
end
for _, c in ipairs(SUPPLY_CRATES) do
	buildCrate(c.id, c.x, c.z, c.rot, { tier = "Early", respawn = 200 })
	block(c.x, c.z, 9)
end

-- ---- 10. Hideouts (igloo / lean-to / snow cave) + loot caches -------------------------------------------
local function buildHideout(def, index)
	local x, z = def.x, def.z
	local yaw = math.atan2(-x, -z) -- door (+Z local) faces the village
	local cf = CFrame.new(x, 0, z) * ang(0, math.deg(yaw), 0)
	local model = Instance.new("Model")
	model.Name = def.id
	model.Parent = hideoutsFolder
	local function at(dx, dy, dz, extraYaw)
		return cf * CFrame.new(dx, dy, dz) * ang(0, extraYaw or 0, 0)
	end
	local function P(name, size, c, color, mat, style)
		return makePart(model, name, size, c, color, mat, style)
	end
	local function lantern(dy, dx, dz)
		local bulb = P("Lantern", Vector3.new(0.5, 0.5, 0.5), at(dx or 0, dy, dz or 0), AMBER, Enum.Material.Neon, { shape = Enum.PartType.Ball, cn = false, cq = false })
		local light = Instance.new("PointLight")
		light.Name = "HideoutLight"
		light.Color = Color3.fromRGB(255, 190, 110)
		light.Range = 20
		light.Brightness = 1.9
		light.Shadows = false
		light.Parent = bulb
	end

	if def.type == "igloo" then
		makeDisc(model, "Floor", x, 0.12, z, 7.4, 0.24, Color3.fromRGB(186, 214, 234), Enum.Material.Snow, { cn = true, cq = true })
		local N = 14
		for slot = 0, N - 1 do
			if slot ~= 3 and slot ~= 4 then
				local a = slot * (math.pi * 2 / N)
				P("SnowBlock", Vector3.new(4.9, 6.4, 2.2), at(math.cos(a) * 7.0, 3.2, math.sin(a) * 7.0, math.deg(-(a + math.pi / 2))), SNOW_SHADE, Enum.Material.Snow)
			end
		end
		P("DoorLintel", Vector3.new(6.6, 1.6, 2.3), at(0, 6.9, 6.6), SNOW_SHADE, Enum.Material.Snow)
		P("Roof1", Vector3.new(15.8, 1.5, 15.8), at(0, 7.45, 0), SNOW, Enum.Material.Snow)
		P("Roof2", Vector3.new(12.6, 1.6, 12.6), at(0, 9.0, 0), SNOW_SHADE, Enum.Material.Snow)
		P("Roof3", Vector3.new(9.0, 1.6, 9.0), at(0, 10.5, 0), SNOW, Enum.Material.Snow)
		P("Roof4", Vector3.new(5.4, 1.5, 5.4), at(0, 11.95, 0), SNOW_SHADE, Enum.Material.Snow)
		P("Roof5", Vector3.new(2.6, 1.1, 2.6), at(0, 13.2, 0), SNOW, Enum.Material.Snow)
		lantern(5.9, 0, 0)
		local cratePos = cf * Vector3.new(0, 0.12, -2.0)
		buildCrate("cache_" .. def.id:gsub("hideout_", ""), cratePos.X, cratePos.Z, math.deg(yaw), { tier = "Hideout", hideout = true, respawn = 240 })
	elseif def.type == "lean_to" then
		P("Floor", Vector3.new(9.6, 0.26, 8.6), at(0, 0.13, 0), WOOD_LIGHT, Enum.Material.WoodPlanks)
		for _, sx in ipairs({ -4.4, 4.4 }) do
			P("PostFront", Vector3.new(0.6, 6.6, 0.6), at(sx, 3.3, 3.7), WOOD, Enum.Material.Wood)
			P("PostBack", Vector3.new(0.6, 5.2, 0.6), at(sx, 2.6, -3.7), WOOD_DARK, Enum.Material.Wood)
		end
		P("Roof", Vector3.new(11.4, 0.5, 9.6), at(0, 6.55, 0) * ang(-11, 0, 0), WOOD, Enum.Material.WoodPlanks)
		P("RoofSnow", Vector3.new(11.6, 0.5, 9.8), at(0, 7.2, 0) * ang(-11, 0, 0), SNOW, Enum.Material.Snow)
		P("BackWall", Vector3.new(9.4, 5.6, 0.5), at(0, 2.9, -3.9), WOOD_DARK, Enum.Material.WoodPlanks)
		for _, sx in ipairs({ -4.4, 4.4 }) do
			P("SideWall", Vector3.new(0.5, 4.2, 4.8), at(sx, 2.2, -1.6), WOOD_DARK, Enum.Material.WoodPlanks)
		end
		P("Bench", Vector3.new(6.0, 0.4, 1.4), at(-1.2, 1.3, -2.9), WOOD_LIGHT, Enum.Material.WoodPlanks)
		lantern(5.4, 0.5, 0.2)
		local cratePos = cf * Vector3.new(1.6, 0.26, -2.0)
		buildCrate("cache_" .. def.id:gsub("hideout_", ""), cratePos.X, cratePos.Z, math.deg(yaw), { tier = "Hideout", hideout = true, respawn = 240 })
	else -- snow_cave
		P("Floor", Vector3.new(11.6, 0.26, 10.6), at(0, 0.13, 0), Color3.fromRGB(120, 138, 158), Enum.Material.Slate)
		P("BackWall", Vector3.new(11.2, 7.4, 2.6), at(0, 3.7, -5.1), STONE_DARK, Enum.Material.Slate)
		for _, sx in ipairs({ -4.9, 4.9 }) do
			P("SideWall", Vector3.new(2.6, 6.9, 9.6), at(sx, 3.45, -0.7), STONE, Enum.Material.Slate)
		end
		P("Roof", Vector3.new(13.6, 1.8, 12.2), at(0, 7.55, -1.2), STONE_DARK, Enum.Material.Slate)
		P("RoofSnow", Vector3.new(14.0, 0.8, 12.6), at(0, 8.8, -1.2), SNOW, Enum.Material.Snow)
		P("BoulderL", Vector3.new(2.8, 2.4, 2.6), at(-6.2, 1.1, 3.6), STONE, Enum.Material.Slate, { shape = Enum.PartType.Ball })
		P("BoulderR", Vector3.new(2.4, 2.0, 2.4), at(6.2, 0.95, 3.2), STONE_DARK, Enum.Material.Slate, { shape = Enum.PartType.Ball })
		lantern(5.8, 0, -0.4)
		local cratePos = cf * Vector3.new(0, 0.26, -1.9)
		buildCrate("cache_" .. def.id:gsub("hideout_", ""), cratePos.X, cratePos.Z, math.deg(yaw), { tier = "Hideout", hideout = true, respawn = 240 })
	end

	-- invisible HideoutInfo anchor + small Arabic marker sign beside the entrance
	local info = P("Anchor", Vector3.new(8, 3, 8), at(0, 1.5, 0), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = false, cq = false })
	model.PrimaryPart = info
	model:SetAttribute("HideoutId", def.id)
	model:SetAttribute("DisplayName", "مخبأ")
	model:SetAttribute("HideoutType", def.type)
	local signPos = cf * Vector3.new(6.4, 0, 8.6)
	local marker = makeSign(signsFolder, "Marker_" .. def.id, signPos.X, signPos.Z, math.deg(yaw), 6.6, 3.2, "مخبأ", "استرح هنا وخذ المؤن.", true)
	block(x, z, 23)
	block(signPos.X, signPos.Z, 8)
	return marker
end
for i, def in ipairs(HIDEOUTS) do
	buildHideout(def, i)
end

-- ---- 11. Stones & berries (ResourceNodes) ------------------------------------------------------------------
local function makeStoneNode(id, x, z, rotDeg)
	local m = Instance.new("Model")
	m.Name = id
	m.Parent = nodesFolder
	local cf = CFrame.new(x, 0, z) * ang(0, rotDeg or 0, 0)
	local function at(dx, y, dz, extraYaw)
		return cf * CFrame.new(dx, y, dz) * ang(0, extraYaw or 0, 0)
	end
	makePart(m, "RockBase", Vector3.new(3.9, 2.3, 3.5), at(0, 1.05, 0), STONE_DARK, Enum.Material.Slate)
	makePart(m, "RockMid", Vector3.new(2.9, 1.75, 2.9), at(0.25, 2.6, -0.15, 22), STONE, Enum.Material.Slate)
	makePart(m, "RockTop", Vector3.new(1.9, 1.35, 1.9), at(-0.15, 3.85, 0.2, -18), STONE_LIGHT, Enum.Material.Slate)
	makePart(m, "SnowCap", Vector3.new(1.5, 0.38, 1.5), at(-0.15, 4.65, 0.2, 10), SNOW, Enum.Material.Snow, { cn = false })
	local interact = makePart(m, "InteractPart", Vector3.new(5.8, 3.0, 5.8), CFrame.new(x, 1.5, z), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = false, cq = false })
	newPrompt(interact, "Gather", id, "اجمع الحجر", "الصخرة", 12)
	m.PrimaryPart = interact
	m:SetAttribute("NodeId", id)
	m:SetAttribute("ItemId", "Stone")
	m:SetAttribute("DisplayName", "الصخرة")
	m:SetAttribute("NodeKind", "Rock")
	m:SetAttribute("MaxUses", 5)
	m:SetAttribute("RespawnSeconds", 60)
	m:SetAttribute("RemainingUses", 5)
	m:SetAttribute("Depleted", false)
	block(x, z, 8)
end
local function makeBerryNode(id, x, z, rotDeg)
	local m = Instance.new("Model")
	m.Name = id
	m.Parent = nodesFolder
	local cf = CFrame.new(x, 0, z) * ang(0, rotDeg or 0, 0)
	local function at(dx, y, dz, extraYaw)
		return cf * CFrame.new(dx, y, dz) * ang(0, extraYaw or 0, 0)
	end
	makePart(m, "Stem", Vector3.new(0.5, 1.6, 0.5), at(0, 0.8, 0), WOOD_DARK, Enum.Material.Wood)
	makePart(m, "BushBase", Vector3.new(3.1, 1.9, 3.1), at(0, 1.7, 0), Color3.fromRGB(34, 76, 58), Enum.Material.Grass)
	makePart(m, "BushTop", Vector3.new(2.3, 1.5, 2.3), at(0.15, 2.9, -0.1, 15), Color3.fromRGB(46, 94, 68), Enum.Material.Grass)
	makePart(m, "SnowDust", Vector3.new(2.6, 0.35, 2.6), at(0, 3.62, 0, 8), SNOW, Enum.Material.Snow, { cn = false })
	local berryPositions = { { 1.0, 2.5, 1.0 }, { -0.85, 2.2, 0.9 }, { 0.15, 3.0, 1.15 }, { 0.9, 2.0, -0.95 }, { -1.0, 2.6, -0.8 }, { -0.1, 1.6, 1.4 } }
	for _, bp in ipairs(berryPositions) do
		makePart(m, "Berry", Vector3.new(0.34, 0.34, 0.34), at(bp[1], bp[2], bp[3]), Color3.fromRGB(212, 58, 82), Enum.Material.SmoothPlastic, { shape = Enum.PartType.Ball, cn = false })
	end
	local interact = makePart(m, "InteractPart", Vector3.new(5.4, 3.2, 5.4), CFrame.new(x, 1.6, z), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = false, cq = false })
	newPrompt(interact, "Gather", id, "اجمع التوت", "شجيرة التوت", 12)
	m.PrimaryPart = interact
	m:SetAttribute("NodeId", id)
	m:SetAttribute("ItemId", "Berries")
	m:SetAttribute("DisplayName", "شجيرة التوت")
	m:SetAttribute("NodeKind", "Berry")
	m:SetAttribute("MaxUses", 3)
	m:SetAttribute("RespawnSeconds", 45)
	m:SetAttribute("RemainingUses", 3)
	m:SetAttribute("Depleted", false)
	block(x, z, 8)
end
for i, s in ipairs(STONE_SPOTS) do
	makeStoneNode(string.format("stone_%02d", i), s[1], s[2], i * 37)
end
for i, b in ipairs(BERRY_SPOTS) do
	makeBerryNode(string.format("berry_%02d", i), b[1], b[2], i * 53)
end

-- ---- 12. Landmarks (procedural giant trees + watchtower) --------------------------------------------------
-- Giant landmark spruces replace the old floating Mesh_AlpTrees4 models (which were removed:
-- their meshes hovered 7-15 studs above the ground and caused the "flying trees" bug).
for i, g in ipairs(GIANTS) do
	local x, z = g.x, g.z
	local m = Instance.new("Model")
	m.Name = "GiantTree_" .. i
	m.Parent = landmarksFolder
	makePart(m, "Trunk", Vector3.new(34, 7.4, 7.4), CFrame.new(x, 17, z) * ang(0, 0, 90), Color3.fromRGB(92, 66, 46), Enum.Material.Wood)
	makePart(m, "Tier1", Vector3.new(30, 15, 30), CFrame.new(x, 29, z) * ang(0, i * 17, 0), if i % 2 == 0 then PINE_DARK else PINE, Enum.Material.Grass, { cn = false })
	makePart(m, "Tier2", Vector3.new(23, 14, 23), CFrame.new(x, 42, z) * ang(0, i * 17 + 20, 0), PINE, Enum.Material.Grass, { cn = false })
	makePart(m, "Tier3", Vector3.new(15, 12, 15), CFrame.new(x, 54, z) * ang(0, i * 17 + 40, 0), PINE_DARK, Enum.Material.Grass, { cn = false })
	makePart(m, "SnowCap", Vector3.new(9, 5, 9), CFrame.new(x, 62.5, z) * ang(0, 12, 0), SNOW, Enum.Material.Snow, { cn = false })
	for k = 0, 4 do
		local a = k * (math.pi * 2 / 5) + i * 0.7
		makePart(m, "Root", Vector3.new(9, 2.6, 3.2), CFrame.new(x + math.cos(a) * 5.4, 1.1, z + math.sin(a) * 5.4) * ang(0, math.deg(-a), 0), Color3.fromRGB(92, 66, 46), Enum.Material.Wood)
	end
	block(x, z, 38)
end
-- watchtower landmark
do
	local x, z = 420, 40
	local m = Instance.new("Model")
	m.Name = "Watchtower"
	m.Parent = landmarksFolder
	for _, sx in ipairs({ -3.6, 3.6 }) do
		for _, sz in ipairs({ -3.6, 3.6 }) do
			makePart(m, "TowerLeg", Vector3.new(0.85, 22, 0.85), CFrame.new(x + sx, 11, z + sz), WOOD_DARK, Enum.Material.Wood)
		end
	end
	for _, y in ipairs({ 6.5, 13.5 }) do
		makePart(m, "TowerBraceX", Vector3.new(8.4, 0.5, 0.5), CFrame.new(x, y, z - 3.6), WOOD, Enum.Material.Wood)
		makePart(m, "TowerBraceX", Vector3.new(8.4, 0.5, 0.5), CFrame.new(x, y, z + 3.6), WOOD, Enum.Material.Wood)
		makePart(m, "TowerBraceZ", Vector3.new(0.5, 0.5, 8.4), CFrame.new(x - 3.6, y, z), WOOD, Enum.Material.Wood)
		makePart(m, "TowerBraceZ", Vector3.new(0.5, 0.5, 8.4), CFrame.new(x + 3.6, y, z), WOOD, Enum.Material.Wood)
	end
	makePart(m, "TowerPlatform", Vector3.new(10.4, 0.8, 10.4), CFrame.new(x, 22.2, z), WOOD, Enum.Material.WoodPlanks)
	for _, o in ipairs({ { 0, -5, 10.4, 0.9 }, { 0, 5, 10.4, 0.9 }, { -5, 0, 0.9, 10.4 }, { 5, 0, 0.9, 10.4 } }) do
		makePart(m, "TowerRail", Vector3.new(o[3], 1.5, o[4]), CFrame.new(x + o[1], 23.3, z + o[2]), WOOD_DARK, Enum.Material.Wood)
	end
	for _, sx in ipairs({ -4.2, 4.2 }) do
		for _, sz in ipairs({ -4.2, 4.2 }) do
			makePart(m, "TowerRoofPost", Vector3.new(0.45, 3.6, 0.45), CFrame.new(x + sx, 24.4, z + sz), WOOD_DARK, Enum.Material.Wood)
		end
	end
	makePart(m, "TowerRoof", Vector3.new(11, 0.7, 11), CFrame.new(x, 26.4, z), WOOD_DARK, Enum.Material.Wood)
	makePart(m, "TowerRoofSnow", Vector3.new(11.3, 0.5, 11.3), CFrame.new(x, 27.0, z), SNOW, Enum.Material.Snow, { cn = false })
	local beacon = makePart(m, "TowerBeacon", Vector3.new(1.5, 1.5, 1.5), CFrame.new(x, 28.1, z), AMBER, Enum.Material.Neon, { shape = Enum.PartType.Ball, cn = false, cq = false })
	local bl = Instance.new("PointLight")
	bl.Color = Color3.fromRGB(255, 200, 120)
	bl.Range = 46
	bl.Brightness = 2.6
	bl.Shadows = false
	bl.Parent = beacon
	makeSign(signsFolder, "WatchtowerSign", x - 2, z + 9.5, 10, 9.6, 3.8, "برج المراقبة", "علامة ترشدك إلى القرية وسط الثلوج.", true)
	block(x, z, 13)
	block(x - 2, z + 9.5, 8)
end

-- ---- 13. Trees (choppable, grounded, dense) -------------------------------------------------------------------
local rng = Random.new(20261224)
local treesBuilt = 0

local function densityAt(x, z)
	local n = 0.5 + 0.32 * math.sin(x / 173 + 1.3) * math.cos(z / 149 - 0.7) + 0.18 * math.sin((x + z) / 97)
	local d = 0.40 + 0.34 * math.clamp(n, -1, 1)
	if x < -80 then
		d += 0.10 -- western forest is extra dense
	end
	return math.clamp(d, 0.28, 0.82)
end

local function canPlaceTree(x, z)
	local r2 = x * x + z * z
	if r2 > (R_WORLD - 12) * (R_WORLD - 12) then
		return false
	end
	if r2 < (VILLAGE_R + 5) * (VILLAGE_R + 5) then
		return false
	end
	if dist2(x, z, POND.X, POND.Y) < (POND_R + 7) * (POND_R + 7) then
		return false
	end
	for _, s in ipairs(trailSegments) do
		if distToSegment(x, z, s[1], s[2], s[3], s[4]) < 8.6 then
			return false
		end
	end
	for _, b in ipairs(blockers) do
		if dist2(x, z, b.x, b.z) < b.r * b.r then
			return false
		end
	end
	return true
end

local function buildTree(x, z, s, rotDeg, idx)
	local nodeId = string.format("tree_%03d", idx)
	local model = Instance.new("Model")
	model.Name = string.format("Tree_%03d", idx)
	local foliage = if idx % 3 == 0 then PINE_DARK else PINE
	local snowC = if idx % 4 == 0 then SNOW_SHADE else PINE_SNOW
	-- trunk: vertical cylinder (axis X rotated to Y), bottom at y=0
	makePart(model, "Trunk", Vector3.new(5.6 * s, 1.9 * s, 1.9 * s), CFrame.new(x, 2.8 * s, z) * ang(0, 0, 90), Color3.fromRGB(96, 68, 46), Enum.Material.Wood)
	-- three stacked foliage tiers (non-colliding, overhead canopy gives wind shelter)
	makePart(model, "Tier1", Vector3.new(9.4 * s, 4.4 * s, 9.4 * s), CFrame.new(x, 6.1 * s, z) * ang(0, rotDeg, 0), foliage, Enum.Material.Grass, { cn = false })
	makePart(model, "Tier2", Vector3.new(6.8 * s, 4.0 * s, 6.8 * s), CFrame.new(x, 9.3 * s, z) * ang(0, rotDeg + 18, 0), foliage, Enum.Material.Grass, { cn = false })
	makePart(model, "Tier3", Vector3.new(4.3 * s, 3.7 * s, 4.3 * s), CFrame.new(x, 12.2 * s, z) * ang(0, rotDeg + 36, 0), foliage, Enum.Material.Grass, { cn = false })
	makePart(model, "SnowCap", Vector3.new(3.0 * s, 1.2 * s, 3.0 * s), CFrame.new(x, 14.1 * s, z) * ang(0, rotDeg + 10, 0), snowC, Enum.Material.Snow, { cn = false })
	local interact = makePart(model, "InteractPart", Vector3.new(5.6, 7.2, 5.6), CFrame.new(x, 3.4, z), SNOW, Enum.Material.SmoothPlastic, { trans = 1, cn = false, cq = false })
	newPrompt(interact, "Gather", nodeId, "اقطع الخشب", "الشجرة", 11)
	model.PrimaryPart = interact
	model:SetAttribute("NodeId", nodeId)
	model:SetAttribute("ItemId", "Wood")
	model:SetAttribute("DisplayName", "الشجرة")
	model:SetAttribute("NodeKind", "Tree")
	model:SetAttribute("MaxUses", 4)
	model:SetAttribute("RespawnSeconds", 45)
	model:SetAttribute("RemainingUses", 4)
	model:SetAttribute("Depleted", false)
	model.Parent = treesFolder
end

-- a few friendly trees right around the village edge (guaranteed first wood)
for k = 0, 9 do
	local a = math.rad(k * 36 + 18)
	local r = 67 + (k % 3) * 4
	local x, z = math.cos(a) * r, math.sin(a) * r + 2
	if canPlaceTree(x, z) then
		treesBuilt += 1
		buildTree(x, z, 1.0 + (k % 3) * 0.1, k * 41, treesBuilt)
	end
end
-- jittered grid over the whole circular map
local STEP = 38
for gx = -722, 722, STEP do
	for gz = -722, 722, STEP do
		local x = gx + rng:NextNumber(-13, 13)
		local z = gz + rng:NextNumber(-13, 13)
		if canPlaceTree(x, z) and rng:NextNumber() < densityAt(x, z) then
			treesBuilt += 1
			buildTree(x, z, rng:NextNumber(0.82, 1.44), rng:NextNumber(0, 360), treesBuilt)
			if treesBuilt % 40 == 0 then
				task.wait()
			end
		end
	end
end

-- ---- 14. Wildlife --------------------------------------------------------------------------------------------
local function finishAnimal(model, body, id, species, displayName, health, x, height, z, yawDeg)
	newPrompt(body, "Hunt", id, "اصطد", displayName, 9)
	model.PrimaryPart = body
	model:SetAttribute("AnimalId", id)
	model:SetAttribute("Species", species)
	model:SetAttribute("DisplayName", displayName)
	model:SetAttribute("MaxHealth", health)
	model:SetAttribute("Health", health)
	model:SetAttribute("State", "Wander")
	model:PivotTo(CFrame.new(x, height, z) * ang(0, yawDeg, 0))
end

local function buildRabbit(id, x, z, yawDeg)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = wildlifeFolder
	local fur = Color3.fromRGB(224, 228, 234)
	local furDark = Color3.fromRGB(198, 204, 214)
	local function rp(name, size, c, color, shape)
		return makePart(model, name, size, c, color or fur, Enum.Material.SmoothPlastic, { cn = false, shape = shape })
	end
	local body = rp("Body", Vector3.new(1.9, 1.3, 2.4), CFrame.new())
	rp("Head", Vector3.new(1.15, 1.05, 1.25), CFrame.new(0, 0.55, -1.35))
	rp("Nose", Vector3.new(0.24, 0.24, 0.24), CFrame.new(0, 0.42, -2.0), Color3.fromRGB(232, 150, 162), Enum.PartType.Ball)
	rp("Ear", Vector3.new(0.24, 1.05, 0.32), CFrame.new(-0.32, 1.42, -1.22) * ang(0, 0, 8), furDark)
	rp("Ear", Vector3.new(0.24, 1.05, 0.32), CFrame.new(0.32, 1.42, -1.22) * ang(0, 0, -8), furDark)
	rp("Tail", Vector3.new(0.56, 0.56, 0.56), CFrame.new(0, 0.22, 1.28), Color3.fromRGB(244, 246, 248), Enum.PartType.Ball)
	rp("Paw", Vector3.new(0.4, 0.5, 1.0), CFrame.new(-0.6, -0.7, 0.62))
	rp("Paw", Vector3.new(0.4, 0.5, 1.0), CFrame.new(0.6, -0.7, 0.62))
	rp("Paw", Vector3.new(0.34, 0.5, 0.5), CFrame.new(-0.5, -0.7, -1.0), furDark)
	rp("Paw", Vector3.new(0.34, 0.5, 0.5), CFrame.new(0.5, -0.7, -1.0), furDark)
	finishAnimal(model, body, id, "Rabbit", "أرنب", 2, x, 0.95, z, yawDeg)
end

local function buildDeer(id, x, z, yawDeg)
	local model = Instance.new("Model")
	model.Name = id
	model.Parent = wildlifeFolder
	local coat = Color3.fromRGB(122, 90, 62)
	local coatDark = Color3.fromRGB(96, 70, 48)
	local bone = Color3.fromRGB(222, 214, 194)
	local function dp(name, size, c, color)
		return makePart(model, name, size, c, color or coat, Enum.Material.SmoothPlastic, { cn = false })
	end
	local body = dp("Body", Vector3.new(1.5, 1.6, 3.4), CFrame.new())
	dp("Chest", Vector3.new(1.56, 1.7, 1.2), CFrame.new(0, 0.12, -1.35))
	dp("Neck", Vector3.new(0.75, 1.5, 0.8), CFrame.new(0, 1.1, -1.78))
	dp("Head", Vector3.new(0.85, 0.85, 1.35), CFrame.new(0, 1.95, -2.28), Color3.fromRGB(134, 100, 70))
	dp("Nose", Vector3.new(0.42, 0.36, 0.26), CFrame.new(0, 1.8, -2.98), Color3.fromRGB(40, 34, 30))
	dp("Ear", Vector3.new(0.22, 0.58, 0.42), CFrame.new(-0.58, 2.32, -2.0) * ang(0, 0, 24), coatDark)
	dp("Ear", Vector3.new(0.22, 0.58, 0.42), CFrame.new(0.58, 2.32, -2.0) * ang(0, 0, -24), coatDark)
	dp("Antler", Vector3.new(0.14, 1.25, 0.14), CFrame.new(-0.36, 2.78, -2.05) * ang(0, 0, 16), bone)
	dp("Antler", Vector3.new(0.14, 1.25, 0.14), CFrame.new(0.36, 2.78, -2.05) * ang(0, 0, -16), bone)
	dp("Antler", Vector3.new(0.12, 0.62, 0.12), CFrame.new(-0.7, 2.98, -2.05) * ang(0, 0, 40), bone)
	dp("Antler", Vector3.new(0.12, 0.62, 0.12), CFrame.new(0.7, 2.98, -2.05) * ang(0, 0, -40), bone)
	dp("Leg", Vector3.new(0.34, 1.72, 0.34), CFrame.new(-0.52, -1.14, -1.15), coatDark)
	dp("Leg", Vector3.new(0.34, 1.72, 0.34), CFrame.new(0.52, -1.14, -1.15), coatDark)
	dp("Leg", Vector3.new(0.34, 1.72, 0.34), CFrame.new(-0.52, -1.14, 1.2), coatDark)
	dp("Leg", Vector3.new(0.34, 1.72, 0.34), CFrame.new(0.52, -1.14, 1.2), coatDark)
	dp("Tail", Vector3.new(0.42, 0.5, 0.5), CFrame.new(0, 0.35, 1.78), Color3.fromRGB(240, 236, 228))
	finishAnimal(model, body, id, "Deer", "غزال", 5, x, 2.0, z, yawDeg)
end
for i, r in ipairs(WILD_RABBITS) do
	buildRabbit("rabbit_" .. i, r[1], r[2], r[3])
end
for i, d in ipairs(WILD_DEER) do
	buildDeer("deer_" .. i, d[1], d[2], d[3])
end

-- ---- 15. Lighting base (AtmosphereController animates day/night + weather at runtime) ---------------------------
Lighting.ClockTime = 10
Lighting.Brightness = 2.2
Lighting.Ambient = Color3.fromRGB(96, 106, 128)
Lighting.OutdoorAmbient = Color3.fromRGB(132, 146, 166)
Lighting.FogColor = Color3.fromRGB(176, 196, 214)
Lighting.FogStart = 120
Lighting.FogEnd = 620
Lighting.GlobalShadows = true
Lighting.EnvironmentDiffuseScale = 0.65
Lighting.EnvironmentSpecularScale = 0.6
local function ensureClass(className, name)
	local existing = Lighting:FindFirstChild(name)
	if existing then
		return existing
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = Lighting
	return inst
end
local atmo = ensureClass("Atmosphere", "FrostAtmosphere")
atmo.Density = 0.32
atmo.Offset = 0
atmo.Color = Color3.fromRGB(174, 192, 212)
atmo.Decay = Color3.fromRGB(112, 140, 172)
atmo.Glare = 0.12
atmo.Haze = 2.2
local bloom = ensureClass("BloomEffect", "FrostBloom")
bloom.Intensity = 0.55
bloom.Size = 26
bloom.Threshold = 0.92
local cc = ensureClass("ColorCorrectionEffect", "FrostColorCorrection")
cc.Brightness = 0
cc.Contrast = 0.06
cc.Saturation = -0.04
cc.TintColor = Color3.fromRGB(238, 245, 255)
local rays = ensureClass("SunRaysEffect", "FrostSunRays")
rays.Intensity = 0.05
rays.Spread = 0.8

-- ---- Summary ---------------------------------------------------------------------------------------------------
local counts = { parts = 0, trees = 0, hideouts = 0, fires = 0, crates = 0 }
for _, d in ipairs(Workspace:GetDescendants()) do
	if d:IsA("BasePart") then
		counts.parts += 1
	end
end
counts.trees = #treesFolder:GetChildren()
counts.hideouts = #hideoutsFolder:GetChildren()
counts.fires = #fireFolder:GetChildren()
counts.crates = #cratesFolder:GetChildren()
local summary = string.format(
	"BuildM3 done: parts=%d trees=%d hideouts=%d fires=%d crates=%d nodes=%d fishing=%d wildlife=%d signs=%d",
	counts.parts, counts.trees, counts.hideouts, counts.fires, counts.crates, #nodesFolder:GetChildren(),
	#fishingFolder:GetChildren(), #wildlifeFolder:GetChildren(), #signsFolder:GetChildren()
)
print(summary)
return summary
