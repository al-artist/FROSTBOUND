--!strict
-- In-world UI and local tree feedback (v0.4, Arabic right-to-left).
-- Built on the client from replicated station/node attributes: campfire status boards,
-- crate/fishing/workbench/animal tags, Arabic prompt labels, local fire flicker, AND
-- choppable-tree feedback: hit shake + wood chips + falling/regrowing animation
-- (driven by the server's Depleted attribute; the tree itself is owned by the server).

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local WorldUIController = {}
WorldUIController.__index = WorldUIController

local COL = {
	panel = Color3.fromRGB(13, 23, 35),
	stroke = Color3.fromRGB(126, 156, 188),
	text = Color3.fromRGB(228, 239, 250),
	dim = Color3.fromRGB(150, 172, 196),
	amber = Color3.fromRGB(255, 180, 84),
	ice = Color3.fromRGB(191, 231, 255),
	warning = Color3.fromRGB(255, 170, 70),
	error = Color3.fromRGB(255, 128, 96),
	barBack = Color3.fromRGB(40, 54, 72),
	lit = Color3.fromRGB(255, 176, 84),
	teal = Color3.fromRGB(120, 232, 220),
	ok = Color3.fromRGB(155, 232, 168),
}

local FONT_BOLD = Enum.Font.BuilderSansBold
local FONT_MEDIUM = Enum.Font.BuilderSansMedium
local RTL = Enum.TextDirection.RightToLeft

local function add(parent: Instance, className: string, props: { [string]: any }): any
	local instance = Instance.new(className)
	for key, value in pairs(props) do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	instance.Parent = parent
	return instance
end

local function formatClock(seconds: number): string
	local s = math.max(0, math.floor(seconds + 0.5))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function collectNamed(root: Instance, name: string): { Instance }
	local found = {}
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant.Name == name then
			table.insert(found, descendant)
		end
	end
	return found
end

function WorldUIController.new(ctx)
	local self = setmetatable({}, WorldUIController)
	self._player = ctx.player
	self._config = ctx.config
	self._stations = {} :: { any }
	self._nodes = {} :: { any }
	self._trees = {} :: { [Instance]: any }
	self._treeOrder = {} :: { any }
	self._connections = {} :: { RBXScriptConnection }
	self._flickerConnection = nil
	self._treeAccum = 0
	return self
end

function WorldUIController:_makeBillboard(adornee: BasePart, size: UDim2, offsetY: number, maxDistance: number): BillboardGui
	local billboard = add(adornee, "BillboardGui", {
		Name = "WorldUI",
		Adornee = adornee,
		Size = size,
		StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0),
		AlwaysOnTop = false,
		LightInfluence = 0,
		MaxDistance = maxDistance,
		Active = false,
		ResetOnSpawn = false,
	})
	return billboard
end

function WorldUIController:_makeInfoTag(adornee: BasePart, width: number, height: number, offsetY: number, maxDistance: number, accent: Color3)
	local billboard = self:_makeBillboard(adornee, UDim2.fromOffset(width, height), offsetY, maxDistance)
	local frame = add(billboard, "Frame", {
		Name = "Board",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COL.panel,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
	})
	add(frame, "UICorner", { CornerRadius = UDim.new(0, 8) })
	local stroke = add(frame, "UIStroke", { Color = accent, Thickness = 1, Transparency = 0.45 })
	local title = add(frame, "TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(0, 4),
		Size = UDim2.new(1, 0, 0, 12),
		BackgroundTransparency = 1,
		Font = FONT_BOLD,
		TextSize = 11,
		TextDirection = RTL,
		TextColor3 = COL.text,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
	})
	local info = add(frame, "TextLabel", {
		Name = "Info",
		Position = UDim2.fromOffset(0, 19),
		Size = UDim2.new(1, 0, 0, 12),
		BackgroundTransparency = 1,
		Font = FONT_MEDIUM,
		TextSize = 10,
		TextDirection = RTL,
		TextColor3 = accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
	})
	return { billboard = billboard, frame = frame, stroke = stroke, title = title, info = info }
end

-- Watches a Workspace folder for models (handles replication order).
function WorldUIController:_watchFolder(folderName: string, setupFn: (Instance) -> ())
	local folder = Workspace:WaitForChild(folderName, 20)
	if not folder then
		return
	end
	local function onChild(child: Instance)
		if child:IsA("Model") then
			task.spawn(function()
				setupFn(child)
			end)
		end
	end
	for _, child in ipairs(folder:GetChildren()) do
		onChild(child)
	end
	table.insert(self._connections, folder.ChildAdded:Connect(onChild))
end

-- Campfires -------------------------------------------------------------------
function WorldUIController:_setupStation(model: Model)
	local anchor = model:WaitForChild("Anchor", 10) or model.PrimaryPart
	if not anchor or not anchor:IsA("BasePart") then
		return
	end
	local prompt = anchor:FindFirstChildOfClass("ProximityPrompt")
	local billboard = self:_makeBillboard(anchor, UDim2.fromOffset(224, 62), 5.4, 170)
	local frame = add(billboard, "Frame", {
		Name = "Board",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COL.panel,
		BackgroundTransparency = 0.14,
		BorderSizePixel = 0,
	})
	add(frame, "UICorner", { CornerRadius = UDim.new(0, 10) })
	local stroke = add(frame, "UIStroke", { Color = COL.ice, Thickness = 1.2, Transparency = 0.35 })
	local title = add(frame, "TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Font = FONT_BOLD,
		TextSize = 14,
		TextDirection = RTL,
		TextColor3 = COL.text,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = tostring(model:GetAttribute("DisplayName") or model.Name),
	})
	local status = add(frame, "TextLabel", {
		Name = "Status",
		Position = UDim2.fromOffset(0, 27),
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundTransparency = 1,
		Font = FONT_BOLD,
		TextSize = 11,
		TextDirection = RTL,
		TextColor3 = COL.ice,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "غير مشتعلة",
	})
	local barBack = add(frame, "Frame", {
		Name = "FuelBarBack",
		Position = UDim2.new(0, 10, 1, -12),
		Size = UDim2.new(1, -20, 0, 4),
		BackgroundColor3 = COL.barBack,
		BorderSizePixel = 0,
	})
	add(barBack, "UICorner", { CornerRadius = UDim.new(0, 2) })
	local fill = add(barBack, "Frame", {
		Name = "Fill",
		Size = UDim2.new(0, 0, 1, 0),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		BackgroundColor3 = COL.amber,
		BorderSizePixel = 0,
	})
	add(fill, "UICorner", { CornerRadius = UDim.new(0, 2) })

	local entry = {
		model = model,
		anchor = anchor,
		prompt = prompt,
		stroke = stroke,
		title = title,
		status = status,
		fill = fill,
		flames = collectNamed(model, "Flames"),
		flameSizes = {} :: { [Instance]: Vector3 },
		lights = {} :: { any },
		beacons = collectNamed(model, "Beacon"),
		phase = math.random() * math.pi * 2,
	}
	for _, flame in ipairs(entry.flames) do
		if flame:IsA("BasePart") then
			entry.flameSizes[flame] = flame.Size
		end
	end
	for _, light in ipairs(collectNamed(model, "Light")) do
		if light:IsA("PointLight") then
			entry.lights[light] = true
		end
	end
	table.insert(self._stations, entry)
	self:_updateStation(entry)

	local function refresh()
		self:_updateStation(entry)
	end
	table.insert(self._connections, model:GetAttributeChangedSignal("State"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("Fuel"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("MaxFuel"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("DisplayName"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("Struggle"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("Shield"):Connect(refresh))
end

function WorldUIController:_updateStation(entry: any)
	local model = entry.model
	local state = tostring(model:GetAttribute("State") or "Unlit")
	local fuel = tonumber(model:GetAttribute("Fuel")) or 0
	local maxFuel = tonumber(model:GetAttribute("MaxFuel")) or self._config.Fire.MaxFuelSeconds
	local displayName = tostring(model:GetAttribute("DisplayName") or model.Name)
	local fuelPerWood = self._config.Fire.FuelPerWoodSeconds
	local lightCost = self._config.Fire.LightWoodCost

	entry.title.Text = displayName
	local accent = COL.ice
	local pct = 0
	local promptAction = string.format("أشعل النار (%d خشب)", lightCost)
	local statusText = ""
	if state == "Lit" then
		statusText = string.format("مشتعلة · وقود %s", formatClock(fuel))
		accent = COL.amber
		pct = fuel / math.max(1, maxFuel)
		if fuel > maxFuel - fuelPerWood then
			promptAction = "النار ممتلئة"
		else
			promptAction = "+ أضف خشبًا (1 خشب)"
		end
	elseif state == "Low" then
		statusText = string.format("وقود منخفض · %s", formatClock(fuel))
		accent = COL.warning
		pct = fuel / math.max(1, maxFuel)
		promptAction = "+ أضف خشبًا (1 خشب)"
	elseif state == "Out" then
		statusText = string.format("منطفئة · أشعلها بـ %d خشب", lightCost)
		accent = COL.error
		promptAction = string.format("أشعل النار (%d خشب)", lightCost)
	else
		statusText = string.format("غير مشتعلة · تحتاج %d خشب", lightCost)
		accent = COL.ice
		promptAction = string.format("أشعل النار (%d خشب)", lightCost)
	end
	-- Storm struggle / Hardwood storm shield on the board.
	if state == "Lit" or state == "Low" then
		local struggle = tonumber(model:GetAttribute("Struggle")) or 1
		local shield = tonumber(model:GetAttribute("Shield")) or 0
		if shield > 0 then
			statusText ..= string.format(" · درع %s", formatClock(shield))
			if state == "Lit" then
				accent = COL.teal
			end
		elseif struggle > (self._config.Fire.StormStruggleThreshold or 1.05) then
			statusText ..= string.format(" · عاصفة ×%.1f", struggle)
			if state == "Lit" then
				accent = COL.warning
			end
		end
	end
	entry.status.Text = statusText
	entry.status.TextColor3 = accent
	entry.stroke.Color = accent
	entry.fill.Size = UDim2.new(math.clamp(pct, 0, 1), 0, 1, 0)
	entry.fill.BackgroundColor3 = accent

	if entry.prompt then
		entry.prompt.ObjectText = displayName
		entry.prompt.ActionText = promptAction
	end
end

-- Non-tree resource nodes (stones, berry bushes) --------------------------------
function WorldUIController:_setupNode(model: Model)
	local interact = model:WaitForChild("InteractPart", 10) or model.PrimaryPart
	if not interact or not interact:IsA("BasePart") then
		return
	end
	local billboard = self:_makeBillboard(interact, UDim2.fromOffset(150, 38), 3.4, 85)
	local frame = add(billboard, "Frame", {
		Name = "Board",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COL.panel,
		BackgroundTransparency = 0.22,
		BorderSizePixel = 0,
	})
	add(frame, "UICorner", { CornerRadius = UDim.new(0, 8) })
	local stroke = add(frame, "UIStroke", { Color = COL.amber, Thickness = 1, Transparency = 0.5 })
	local title = add(frame, "TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(0, 4),
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Font = FONT_BOLD,
		TextSize = 11,
		TextDirection = RTL,
		TextColor3 = COL.text,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "مورد",
	})
	local info = add(frame, "TextLabel", {
		Name = "Info",
		Position = UDim2.fromOffset(0, 19),
		Size = UDim2.new(1, 0, 0, 13),
		BackgroundTransparency = 1,
		Font = FONT_MEDIUM,
		TextSize = 10,
		TextDirection = RTL,
		TextColor3 = COL.amber,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
	})
	local entry = { model = model, stroke = stroke, title = title, info = info }
	table.insert(self._nodes, entry)
	self:_updateNode(entry)
	local function refresh()
		self:_updateNode(entry)
	end
	table.insert(self._connections, model:GetAttributeChangedSignal("RemainingUses"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("Depleted"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("DisplayName"):Connect(refresh))
end

function WorldUIController:_updateNode(entry: any)
	local remaining = tonumber(entry.model:GetAttribute("RemainingUses")) or 0
	local depleted = entry.model:GetAttribute("Depleted") == true
	entry.title.Text = tostring(entry.model:GetAttribute("DisplayName") or "مورد")
	if depleted then
		entry.info.Text = "يتجدد قريبًا..."
		entry.info.TextColor3 = COL.dim
		entry.stroke.Color = COL.stroke
	else
		entry.info.Text = string.format("اجمع · بقي %d", remaining)
		entry.info.TextColor3 = COL.amber
		entry.stroke.Color = COL.amber
	end
end

-- Choppable trees: hit shake + wood chips + fall / regrow animation ---------------
function WorldUIController:_setupTree(model: Model)
	local interact = model:WaitForChild("InteractPart", 10) or model.PrimaryPart
	if not interact or not interact:IsA("BasePart") then
		return
	end
	local parts = {}
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant ~= interact then
			table.insert(parts, { part = descendant, original = descendant.Transparency })
		end
	end
	local prompt = interact:FindFirstChildOfClass("ProximityPrompt")
	-- Local-only wood chip particles (brown splinters popping out of the trunk).
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "LocalWoodChips"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.35, 0.7)
	emitter.Speed = NumberRange.new(9, 16)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.Acceleration = Vector3.new(0, -32, 0)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.34),
		NumberSequenceKeypoint.new(1, 0.08),
	})
	emitter.Color = ColorSequence.new(Color3.fromRGB(150, 108, 72), Color3.fromRGB(110, 78, 52))
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = interact

	local entry = {
		model = model,
		interact = interact,
		prompt = prompt,
		parts = parts,
		emitter = emitter,
		originalPivot = model:GetPivot(),
		baseCF = CFrame.new((model:GetPivot() * CFrame.new(0, -(interact.Position.Y - 0.2), 0)).Position),
		yaw = (math.random() * 2 - 1) * math.pi,
		fallen = false,
		progress = 0,
		shakeUntil = 0,
	}
	self._trees[model] = entry
	table.insert(self._treeOrder, entry)

	local function refresh()
		local depleted = model:GetAttribute("Depleted") == true
		entry.fallen = depleted
		if not depleted then
			entry.shakeUntil = 0
		end
	end
	refresh()
	table.insert(self._connections, model:GetAttributeChangedSignal("Depleted"):Connect(refresh))
end

-- Called by InteractionController when the player triggers a tree prompt (instant feedback).
function WorldUIController:PlayTreeHit(model: Instance?)
	local entry = model and self._trees[model]
	if not entry or entry.fallen then
		return
	end
	entry.shakeUntil = os.clock() + 0.24
	entry.emitter:Emit(12)
end

function WorldUIController:_applyTreePose(entry: any, elapsed: number)
	local p = math.clamp(entry.progress, 0, 1)
	local ease = p * p * (3 - 2 * p)
	local baseCF = entry.baseCF
	local pivot = entry.originalPivot
	if ease > 0.001 then
		local turn = CFrame.Angles(0, entry.yaw, 0)
		local rot = turn * CFrame.Angles(0, 0, math.rad(84 * ease)) * turn:Inverse()
		local base = CFrame.new(baseCF.Position)
		local transform = base * rot * base:Inverse()
		pivot = transform * entry.originalPivot
	end
	-- Small hit shake around the base while being chopped.
	if elapsed < entry.shakeUntil then
		local k = (entry.shakeUntil - elapsed) / 0.24
		local jiggle = math.sin(elapsed * 46) * math.rad(2.6) * k
		local turn = CFrame.Angles(0, entry.yaw, 0)
		local base = CFrame.new(baseCF.Position)
		pivot = (base * turn * CFrame.Angles(0, 0, jiggle) * turn:Inverse() * base:Inverse()) * pivot
	end
	entry.model:PivotTo(pivot)
	local fade = if p > 0.45 then math.clamp((p - 0.45) / 0.45, 0, 1) else 0
	for _, entryPart in ipairs(entry.parts) do
		local part = entryPart.part
		if part:IsA("BasePart") then
			part.Transparency = entryPart.original + (1 - entryPart.original) * fade
		end
	end
end

function WorldUIController:_updateTrees(dt: number)
	local now = os.clock()
	for _, entry in ipairs(self._treeOrder) do
		local target = if entry.fallen then 1 else 0
		local speed = if entry.fallen then 4.4 else 6.5
		local changed = false
		if entry.progress ~= target then
			local step = dt * speed
			if entry.progress < target then
				entry.progress = math.min(target, entry.progress + step)
			else
				entry.progress = math.max(target, entry.progress - step)
			end
			changed = true
		end
		local shaking = now < entry.shakeUntil
		local settled = entry.progress <= 0 or entry.progress >= 1
		if changed or shaking or (settled and entry._settled == false) then
			self:_applyTreePose(entry, now)
			if settled then
				entry._settled = true
			end
		elseif not settled then
			entry._settled = false
		end
	end
end

function WorldUIController:_flicker()
	local t = os.clock()
	for _, entry in ipairs(self._stations) do
		local lit = entry.model:GetAttribute("Lit") == true
		if lit then
			local low = entry.model:GetAttribute("State") == "Low"
			local phase = entry.phase
			local pulse = 0.5 + 0.5 * math.sin(t * 6 + phase)
			local wave = 0.86 + 0.10 * math.sin(t * 9 + phase) + 0.05 * math.sin(t * 17.3 + phase * 1.7)
			for light in pairs(entry.lights) do
				light.Brightness = (if low then 2.2 else 3.2) * wave
			end
			for flame, baseSize in pairs(entry.flameSizes) do
				if flame:IsA("BasePart") then
					flame.Size = Vector3.new(
						baseSize.X * (0.97 + 0.04 * math.sin(t * 7 + phase)),
						baseSize.Y * (0.94 + 0.08 * math.sin(t * 11 + phase) + 0.04 * math.sin(t * 19 + phase)),
						baseSize.Z * (0.97 + 0.04 * math.cos(t * 8 + phase))
					)
				end
			end
			for _, beacon in ipairs(entry.beacons) do
				if beacon:IsA("BasePart") then
					beacon.Transparency = if low then 0.6 + 0.1 * pulse else 0.82
				end
			end
		end
	end
end

function WorldUIController:Start()
	local fireFolder = Workspace:WaitForChild("FireStations", 20)
	if fireFolder then
		local function onStation(child: Instance)
			if child:IsA("Model") then
				task.spawn(function()
					self:_setupStation(child)
				end)
			end
		end
		for _, child in ipairs(fireFolder:GetChildren()) do
			onStation(child)
		end
		table.insert(self._connections, fireFolder.ChildAdded:Connect(onStation))
		self._flickerConnection = RunService.Heartbeat:Connect(function()
			self:_flicker()
		end)
	end

	local nodeFolder = Workspace:WaitForChild("ResourceNodes", 20)
	if nodeFolder then
		local function onNode(child: Instance)
			if child:IsA("Model") then
				task.spawn(function()
					self:_setupNode(child)
				end)
			end
		end
		for _, child in ipairs(nodeFolder:GetChildren()) do
			onNode(child)
		end
		table.insert(self._connections, nodeFolder.ChildAdded:Connect(onNode))
	end

	-- Choppable trees (Workspace.Trees) get local fall / regrow animation.
	self:_watchFolder("Trees", function(model)
		self:_setupTree(model)
	end)

	-- M2/M3 world objects
	self:_watchFolder("LootContainers", function(model)
		self:_setupCrate(model)
	end)
	self:_watchFolder("FishingSpots", function(model)
		self:_setupFishingSpot(model)
	end)
	self:_watchFolder("Workbenches", function(model)
		self:_setupWorkbench(model)
	end)
	self:_watchFolder("Wildlife", function(model)
		self:_setupAnimal(model)
	end)

	-- Tree animation tick (heartbeat, throttled to ~30 Hz).
	table.insert(self._connections, RunService.Heartbeat:Connect(function(dt)
		self._treeAccum += dt
		if self._treeAccum >= 0.033 then
			local stepDt = self._treeAccum
			self._treeAccum = 0
			self:_updateTrees(stepDt)
		end
	end))
end

-- Supply crates & hideout caches ---------------------------------------------------
function WorldUIController:_setupCrate(model: Model)
	local interact = model:WaitForChild("InteractPart", 10) or model.PrimaryPart
	if not interact or not interact:IsA("BasePart") then
		return
	end
	local isHideout = tostring(model:GetAttribute("Tier") or "") == "Hideout"
	local tag = self:_makeInfoTag(interact, 160, 36, 3.4, 100, if isHideout then COL.amber else COL.teal)
	local function refresh()
		local displayName = tostring(model:GetAttribute("DisplayName") or (if isHideout then "صندوق المخبأ" else "صندوق إمدادات"))
		tag.title.Text = displayName
		local looted = model:GetAttribute("Looted") == true
		if looted then
			tag.info.Text = "أُخذ ما فيه · يتجدد..."
			tag.info.TextColor3 = COL.dim
			tag.stroke.Color = COL.stroke
		else
			tag.info.Text = if isHideout then "مخبأ · مؤن مفيدة" else "صندوق · مؤن مجانية"
			tag.info.TextColor3 = if isHideout then COL.amber else COL.teal
			tag.stroke.Color = if isHideout then COL.amber else COL.teal
		end
	end
	refresh()
	table.insert(self._connections, model:GetAttributeChangedSignal("Looted"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("DisplayName"):Connect(refresh))
end

-- Fishing holes -----------------------------------------------------------------
function WorldUIController:_setupFishingSpot(model: Model)
	local interact = model:WaitForChild("InteractPart", 10) or model.PrimaryPart
	if not interact or not interact:IsA("BasePart") then
		return
	end
	local tag = self:_makeInfoTag(interact, 160, 36, 2.6, 90, COL.ice)
	tag.title.Text = "ثقب صيد"
	local function refresh()
		local busy = model:GetAttribute("Busy") == true
		if busy then
			tag.info.Text = "الصنارة في الماء..."
			tag.info.TextColor3 = COL.amber
			tag.stroke.Color = COL.amber
		else
			tag.info.Text = "تحتاج صنارة صيد (أداة)"
			tag.info.TextColor3 = COL.ice
			tag.stroke.Color = COL.ice
		end
	end
	refresh()
	table.insert(self._connections, model:GetAttributeChangedSignal("Busy"):Connect(refresh))
end

-- Workbench ---------------------------------------------------------------------
function WorldUIController:_setupWorkbench(model: Model)
	local interact = model:WaitForChild("InteractPart", 10) or model.PrimaryPart
	if not interact or not interact:IsA("BasePart") then
		return
	end
	local tag = self:_makeInfoTag(interact, 176, 36, 5.2, 110, COL.amber)
	tag.title.Text = "طاولة العمل"
	tag.info.Text = "افتح الحقيبة للصناعة والطبخ"
	tag.info.TextColor3 = COL.amber
end

-- Wildlife ----------------------------------------------------------------------
function WorldUIController:_setupAnimal(model: Model)
	local body = model:WaitForChild("Body", 10) or model.PrimaryPart
	if not body or not body:IsA("BasePart") then
		return
	end
	local species = tostring(model:GetAttribute("Species") or "Rabbit")
	local offsetY = if species == "Deer" then 2.9 else 2.1
	local tag = self:_makeInfoTag(body, 130, 36, offsetY, 80, COL.ice)
	local function refresh()
		local state = tostring(model:GetAttribute("State") or "Wander")
		local health = tonumber(model:GetAttribute("Health")) or 0
		local maxHealth = tonumber(model:GetAttribute("MaxHealth")) or math.max(1, health)
		tag.billboard.Enabled = state ~= "Dead"
		local displayName = tostring(model:GetAttribute("DisplayName") or species)
		tag.title.Text = displayName
		local stateText = "يتجول"
		local color = COL.ice
		if state == "Flee" then
			stateText = "يهرب"
			color = COL.warning
		elseif state == "Rest" then
			stateText = "يرتاح"
			color = COL.ok
		elseif state == "Dead" then
			stateText = "اختفى"
			color = COL.dim
		end
		tag.info.Text = string.format("%s · %d/%d صحة", stateText, math.floor(health + 0.5), math.floor(maxHealth + 0.5))
		tag.info.TextColor3 = color
		tag.stroke.Color = color
	end
	refresh()
	table.insert(self._connections, model:GetAttributeChangedSignal("State"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("Health"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("MaxHealth"):Connect(refresh))
	table.insert(self._connections, model:GetAttributeChangedSignal("DisplayName"):Connect(refresh))
end

return WorldUIController
