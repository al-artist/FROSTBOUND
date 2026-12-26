--!strict
-- FROSTBOUND HUD (v0.4 Arabic kids edition). Built entirely in code, right-to-left Arabic.
-- Left: weather card (cycle, day/night label, temperature, warnings) + stats card
-- (health / warmth / hunger / stamina) + a contextual Arabic goal guide.
-- Right: pack card (tap to open), run timer, shelter badge. Bottom right: Sprint + Flashlight
-- buttons (also F key on desktop). Every label is Arabic; text + numbers + colour feedback.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local HUDController = {}
HUDController.__index = HUDController

local COL = {
	panel = Color3.fromRGB(13, 23, 35),
	panelStroke = Color3.fromRGB(126, 156, 188),
	text = Color3.fromRGB(228, 239, 250),
	textDim = Color3.fromRGB(148, 170, 194),
	textFaint = Color3.fromRGB(104, 126, 150),
	health = Color3.fromRGB(255, 122, 122),
	warmthWarm = Color3.fromRGB(255, 180, 84),
	warmthCool = Color3.fromRGB(127, 200, 240),
	warmthStable = Color3.fromRGB(191, 231, 255),
	hunger = Color3.fromRGB(224, 190, 110),
	stamina = Color3.fromRGB(122, 222, 235),
	ok = Color3.fromRGB(155, 232, 168),
	warning = Color3.fromRGB(255, 170, 70),
	error = Color3.fromRGB(255, 120, 104),
	info = Color3.fromRGB(191, 231, 255),
	barBack = Color3.fromRGB(36, 50, 68),
	amber = Color3.fromRGB(255, 180, 84),
	ice = Color3.fromRGB(191, 231, 255),
	storm = Color3.fromRGB(255, 154, 77),
	snap = Color3.fromRGB(255, 110, 90),
	night = Color3.fromRGB(150, 178, 255),
	darkText = Color3.fromRGB(18, 30, 44),
}

local DAY_ACCENT = {
	Day = Color3.fromRGB(191, 231, 255),
	Dusk = Color3.fromRGB(255, 173, 132),
	Night = Color3.fromRGB(150, 178, 255),
	Dawn = Color3.fromRGB(255, 220, 170),
}

local LEVEL_TAG = { info = "معلومة", success = "نجاح", warning = "تحذير", error = "تنبيه" }
local LEVEL_COLOR = { info = COL.info, success = COL.ok, warning = COL.warning, error = COL.error }
local LEVEL_DURATION = { info = 3.2, success = 2.4, warning = 4.2, error = 4.6 }

local FONT_BOLD = Enum.Font.BuilderSansBold
local FONT_BLACK = Enum.Font.BuilderSansExtraBold
local FONT_MEDIUM = Enum.Font.BuilderSansMedium
local RTL = Enum.TextDirection.RightToLeft

local function toHex(color: Color3): string
	return string.format(
		"%02X%02X%02X",
		math.floor(color.R * 255 + 0.5),
		math.floor(color.G * 255 + 0.5),
		math.floor(color.B * 255 + 0.5)
	)
end

local function formatTime(seconds: number, roundUp: boolean): string
	local s
	if roundUp then
		s = math.max(0, math.ceil(seconds - 0.0001))
	else
		s = math.max(0, math.floor(seconds + 0.0001))
	end
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
	end
	return string.format("%02d:%02d", s // 60, s % 60)
end

local function displayValue(value: number): number
	if value <= 0 then
		return 0
	end
	return math.max(1, math.floor(value + 0.5))
end

-- Total owned copies of an item across pack slots and equipped gear.
local function countItem(snap: any, itemId: string): number
	local total = 0
	if typeof(snap) ~= "table" then
		return 0
	end
	if typeof(snap.slots) == "table" then
		for _, entry in ipairs(snap.slots) do
			if typeof(entry) == "table" and entry.id == itemId then
				total += tonumber(entry.count) or 0
			end
		end
	end
	if typeof(snap.equipment) == "table" then
		for _, equipped in pairs(snap.equipment) do
			if equipped == itemId then
				total += 1
			end
		end
	end
	return total
end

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

local function makePanel(parent: Instance, name: string, size: UDim2, position: UDim2, anchorPoint: Vector2?): Frame
	local frame = add(parent, "Frame", {
		Name = name,
		Size = size,
		Position = position,
		AnchorPoint = anchorPoint or Vector2.zero,
		BackgroundColor3 = COL.panel,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
	})
	add(frame, "UICorner", { CornerRadius = UDim.new(0, 12) })
	add(frame, "UIStroke", { Color = COL.panelStroke, Transparency = 0.55, Thickness = 1 })
	return frame
end

local function makeLabel(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local label = add(parent, "TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = FONT_MEDIUM,
		TextColor3 = COL.text,
		TextSize = 13,
		TextDirection = RTL,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	for key, value in pairs(props) do
		label[key] = value
	end
	return label
end

function HUDController.new(ctx)
	local self = setmetatable({}, HUDController)
	self._player = ctx.player
	self._config = ctx.config
	self._items = ctx.items
	self._net = ctx.net
	self._hooks = ctx.hooks
	self._stats = nil
	self._inventory = nil
	self._weather = nil
	self._weatherReceivedAt = 0
	self._sprintWanted = false
	self._flashlightOn = false
	self._toasts = {} :: { Instance }
	self._connections = {} :: { RBXScriptConnection }
	self._uiAccum = 0
	self._rows = {} :: { [string]: any }
	return self
end

function HUDController:_build()
	local playerGui = self._player:WaitForChild("PlayerGui")
	local gui = add(playerGui, "ScreenGui", {
		Name = "FrostboundHUD",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 10,
		IgnoreGuiInset = false,
	})
	self._gui = gui

	-- Temperature / weather card (top-left)
	local tempCard = makePanel(gui, "WeatherCard", UDim2.fromOffset(250, 122), UDim2.fromOffset(14, 14))
	self._tempCard = tempCard
	self._tempStroke = tempCard:FindFirstChildOfClass("UIStroke")
	self._stageChip = makeLabel(tempCard, "StageChip", {
		Position = UDim2.fromOffset(12, 10),
		Size = UDim2.fromOffset(112, 14),
		Font = FONT_BOLD,
		TextSize = 11,
		TextColor3 = COL.ice,
		Text = "الدورة - · --",
	})
	self._warningChip = makeLabel(tempCard, "WarningChip", {
		Position = UDim2.fromOffset(126, 10),
		Size = UDim2.fromOffset(112, 14),
		Font = FONT_BOLD,
		TextSize = 10,
		TextColor3 = COL.warning,
		Text = "",
	})
	self._tempValue = makeLabel(tempCard, "Temperature", {
		Position = UDim2.fromOffset(118, 22),
		Size = UDim2.fromOffset(120, 46),
		Font = FONT_BLACK,
		TextSize = 38,
		TextColor3 = COL.text,
		Text = "--°م",
	})
	self._stageLabel = makeLabel(tempCard, "StageLabel", {
		Position = UDim2.fromOffset(12, 36),
		Size = UDim2.fromOffset(102, 22),
		Font = FONT_BOLD,
		TextSize = 15,
		Text = "جارٍ الاتصال...",
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self._nextLabel = makeLabel(tempCard, "NextShift", {
		Position = UDim2.fromOffset(12, 74),
		Size = UDim2.fromOffset(226, 40),
		Font = FONT_MEDIUM,
		TextSize = 12,
		TextColor3 = COL.textDim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "بانتظار حالة الطقس...",
	})

	-- Survival stats card (top-left, under weather card)
	local statsCard = makePanel(gui, "StatsCard", UDim2.fromOffset(250, 164), UDim2.fromOffset(14, 144))
	self:_buildStatRow(statsCard, 12, "health", "الصحة", COL.health)
	self:_buildStatRow(statsCard, 48, "warmth", "الدفء", COL.warmthStable)
	self:_buildStatRow(statsCard, 84, "hunger", "الجوع", COL.hunger)
	self:_buildStatRow(statsCard, 120, "stamina", "الطاقة", COL.stamina)

	-- Contextual goal / guide strip
	local guideCard = makePanel(gui, "GuideCard", UDim2.fromOffset(250, 0), UDim2.fromOffset(14, 316))
	guideCard.AutomaticSize = Enum.AutomaticSize.Y
	add(guideCard, "UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
	})
	self._guideLabel = makeLabel(guideCard, "GuideText", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = FONT_BOLD,
		TextSize = 13,
		TextColor3 = COL.ice,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "جارٍ الاتصال بالرحلة...",
	})

	-- Right column: pack + run timer + dev badge + cover badge
	local invCard = makePanel(gui, "PackCard", UDim2.fromOffset(126, 82), UDim2.new(1, -14, 0, 14), Vector2.new(1, 0))
	self._packTitle = makeLabel(invCard, "PackTitle", {
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.fromOffset(106, 12),
		Font = FONT_BOLD,
		TextSize = 9,
		TextColor3 = COL.textFaint,
		Text = "الحقيبة  0/12",
	})
	makeLabel(invCard, "WoodLabel", {
		Position = UDim2.fromOffset(58, 22),
		Size = UDim2.fromOffset(58, 16),
		Font = FONT_BOLD,
		TextSize = 12,
		TextColor3 = COL.text,
		Text = "الخشب",
	})
	self._woodCount = makeLabel(invCard, "WoodCount", {
		Position = UDim2.fromOffset(10, 19),
		Size = UDim2.fromOffset(46, 22),
		Font = FONT_BOLD,
		TextSize = 16,
		TextColor3 = COL.amber,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "× 0",
	})
	local woodBarBack = add(invCard, "Frame", {
		Name = "WoodBarBack",
		Position = UDim2.fromOffset(10, 45),
		Size = UDim2.fromOffset(106, 5),
		BackgroundColor3 = COL.barBack,
		BorderSizePixel = 0,
	})
	add(woodBarBack, "UICorner", { CornerRadius = UDim.new(0, 3) })
	self._woodFill = add(woodBarBack, "Frame", {
		Name = "Fill",
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = COL.amber,
		BorderSizePixel = 0,
	})
	add(self._woodFill, "UICorner", { CornerRadius = UDim.new(0, 3) })
	self._woodHint = makeLabel(invCard, "WoodHint", {
		Position = UDim2.fromOffset(10, 56),
		Size = UDim2.fromOffset(106, 14),
		Font = FONT_MEDIUM,
		TextSize = 10,
		TextColor3 = COL.textDim,
		Text = "اضغط لفتح الحقيبة",
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	-- Invisible click/tap target over the pack card: opens the pack & crafting panel.
	self._packButton = add(invCard, "TextButton", {
		Name = "PackButton",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
	})

	local timerCard = makePanel(gui, "TimerCard", UDim2.fromOffset(126, 38), UDim2.new(1, -14, 0, 102), Vector2.new(1, 0))
	self._timerLabel = makeLabel(timerCard, "RunTimer", {
		Size = UDim2.new(1, 0, 1, 0),
		Font = FONT_BOLD,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "المدة 00:00",
	})
	self._devBadge = makeLabel(gui, "DevClockBadge", {
		Position = UDim2.new(1, -14, 0, 146),
		Size = UDim2.fromOffset(126, 14),
		AnchorPoint = Vector2.new(1, 0),
		Font = FONT_BOLD,
		TextSize = 9,
		TextColor3 = COL.warning,
		Text = "",
	})
	self._coverBadge = makeLabel(gui, "CoverBadge", {
		Position = UDim2.new(1, -14, 0, 166),
		Size = UDim2.fromOffset(190, 14),
		AnchorPoint = Vector2.new(1, 0),
		Font = FONT_BOLD,
		TextSize = 10,
		TextColor3 = COL.ice,
		Text = "",
	})

	-- Flashlight control (tap target on mobile; F key also toggles on desktop).
	local flashlight = add(gui, "TextButton", {
		Name = "FlashlightButton",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -104, 1, -176),
		Size = UDim2.fromOffset(74, 74),
		BackgroundColor3 = COL.panel,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = FONT_BOLD,
		TextSize = 12,
		TextColor3 = COL.text,
		Text = "كشاف",
	})
	add(flashlight, "UICorner", { CornerRadius = UDim.new(1, 0) })
	self._flashlightStroke = add(flashlight, "UIStroke", { Color = COL.panelStroke, Thickness = 1.6, Transparency = 0.25 })
	self._flashlightButton = flashlight

	-- Sprint control (mobile tap target / desktop visual; desktop also uses Shift).
	local sprint = add(gui, "TextButton", {
		Name = "SprintButton",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -22, 1, -176),
		Size = UDim2.fromOffset(74, 74),
		BackgroundColor3 = COL.panel,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = FONT_BOLD,
		TextSize = 12,
		TextColor3 = COL.text,
		Text = "ركض",
	})
	add(sprint, "UICorner", { CornerRadius = UDim.new(1, 0) })
	self._sprintStroke = add(sprint, "UIStroke", { Color = COL.panelStroke, Thickness = 1.6, Transparency = 0.25 })
	self._sprintButton = sprint

	-- Toast stack (bottom center)
	self._toastContainer = add(gui, "Frame", {
		Name = "Notifications",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
		Size = UDim2.fromOffset(400, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	})
	add(self._toastContainer, "UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	})
end

function HUDController:_buildStatRow(parent: Frame, y: number, key: string, labelText: string, accent: Color3)
	local row = add(parent, "Frame", {
		Name = key .. "Row",
		Position = UDim2.fromOffset(12, y),
		Size = UDim2.fromOffset(226, 30),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	})
	local label = makeLabel(row, "Label", {
		Position = UDim2.fromOffset(156, 0),
		Size = UDim2.fromOffset(70, 16),
		Font = FONT_BOLD,
		TextSize = 12,
		TextColor3 = COL.text,
		Text = labelText,
	})
	local status = makeLabel(row, "Status", {
		Position = UDim2.fromOffset(36, 1),
		Size = UDim2.fromOffset(114, 14),
		Font = FONT_MEDIUM,
		TextSize = 10,
		TextColor3 = COL.textDim,
		Text = "مستقر",
	})
	local value = makeLabel(row, "Value", {
		Position = UDim2.fromOffset(0, -2),
		Size = UDim2.fromOffset(34, 18),
		Font = FONT_BOLD,
		TextSize = 14,
		TextColor3 = COL.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "100",
	})
	local barBack = add(row, "Frame", {
		Name = "BarBack",
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.fromOffset(226, 9),
		BackgroundColor3 = COL.barBack,
		BorderSizePixel = 0,
	})
	add(barBack, "UICorner", { CornerRadius = UDim.new(0, 4) })
	local fill = add(barBack, "Frame", {
		Name = "Fill",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
	})
	add(fill, "UICorner", { CornerRadius = UDim.new(0, 4) })
	self._rows[key] = { label = label, status = status, value = value, fill = fill, accent = accent }
end

function HUDController:_setBar(fill: Frame, pct: number, color: Color3)
	pct = math.clamp(pct, 0, 1)
	fill.BackgroundColor3 = color
	TweenService
		:Create(fill, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(pct, 0, 1, 0) })
		:Play()
end

function HUDController:_setRowStatus(key: string, text: string, color: Color3)
	local row = self._rows[key]
	if row then
		row.status.Text = text
		row.status.TextColor3 = color
	end
end

function HUDController:_onPlayerState(snap: any)
	if typeof(snap) ~= "table" then
		return
	end
	self._stats = snap
	local S = self._config.Survival
	local coldLevel = tonumber(snap.coldLevel) or 0

	-- Health (الصحة)
	local health = tonumber(snap.health) or 0
	local maxHealth = tonumber(snap.maxHealth) or S.MaxHealth
	local healthRate = tonumber(snap.healthRate) or 0
	local healthColor = if health <= S.LowWarmthWarnThreshold then COL.error else COL.health
	self._rows.health.value.Text = tostring(displayValue(health))
	self:_setBar(self._rows.health.fill, health / maxHealth, healthColor)
	if not snap.alive then
		self:_setRowStatus("health", "مُغمى عليه", COL.error)
	elseif healthRate < 0 then
		self:_setRowStatus("health", string.format("تفقد %.1f/ث", -healthRate), COL.error)
	elseif health < S.Grace.HealthBelow then
		self:_setRowStatus("health", "خطر", COL.error)
	elseif health <= 30 then
		self:_setRowStatus("health", "منخفضة", COL.warning)
	else
		self:_setRowStatus("health", "مستقرة", COL.textDim)
	end

	-- Warmth (الدفء) with cold-level labels
	local warmth = tonumber(snap.warmth) or 0
	local maxWarmth = tonumber(snap.maxWarmth) or S.MaxWarmth
	local warmthRate = tonumber(snap.warmthRate) or 0
	local warmthPct = warmth / maxWarmth
	local warmthColor = COL.warmthCool
	local warmthStatus, warmthStatusColor
	if snap.warming then
		warmthColor = COL.warmthWarm
		if warmth >= maxWarmth - 0.5 then
			warmthStatus = "دافئ"
		else
			warmthStatus = string.format("يتدفأ +%.1f/ث", warmthRate)
		end
		warmthStatusColor = COL.warmthWarm
	elseif coldLevel >= 3 then
		warmthColor = COL.error
		warmthStatus = string.format("انخفاض الحرارة %.2f/ث", -math.abs(warmthRate))
		warmthStatusColor = COL.error
	elseif coldLevel == 2 then
		warmthColor = COL.storm
		warmthStatus = string.format("متجمّد %.2f/ث", -math.abs(warmthRate))
		warmthStatusColor = COL.storm
	elseif coldLevel == 1 then
		warmthColor = COL.warning
		warmthStatus = string.format("بارد %.2f/ث", -math.abs(warmthRate))
		warmthStatusColor = COL.warning
	else
		warmthColor = COL.warmthCool
		warmthStatus = string.format("يبرد %.2f/ث", -math.abs(warmthRate))
		warmthStatusColor = COL.warmthCool
	end
	self._rows.warmth.value.Text = tostring(displayValue(warmth))
	self:_setBar(self._rows.warmth.fill, warmthPct, warmthColor)
	self:_setRowStatus("warmth", warmthStatus, warmthStatusColor)

	-- Hunger (الجوع)
	local hunger = tonumber(snap.hunger) or 0
	local maxHunger = tonumber(snap.maxHunger) or S.MaxHunger
	local hungerPct = hunger / maxHunger
	local hungerColor = COL.hunger
	if hunger <= 0 then
		hungerColor = COL.error
		self:_setRowStatus("hunger", "جوع شديد", COL.error)
	elseif hunger <= S.LowHungerWarnThreshold then
		hungerColor = COL.warning
		self:_setRowStatus("hunger", "منخفض", COL.warning)
	else
		self:_setRowStatus("hunger", "ثابت", COL.textDim)
	end
	self._rows.hunger.value.Text = tostring(displayValue(hunger))
	self:_setBar(self._rows.hunger.fill, hungerPct, hungerColor)

	-- Stamina (الطاقة)
	local stamina = tonumber(snap.stamina) or 0
	local maxStamina = math.max(1, tonumber(snap.maxStamina) or S.Stamina.Max)
	local sprinting = snap.sprinting == true
	local exhausted = snap.exhausted == true
	local stStatus: string
	local stTextColor: Color3
	local stBarColor: Color3
	if sprinting then
		stStatus = "يركض"
		stTextColor = COL.amber
		stBarColor = COL.amber
	elseif coldLevel >= 2 then
		stStatus = "الركض مقفل"
		stTextColor = COL.warning
		stBarColor = COL.warning
	elseif exhausted then
		stStatus = "منهك"
		stTextColor = COL.warning
		stBarColor = COL.warning
	elseif stamina <= maxStamina * 0.25 then
		stStatus = "منخفضة"
		stTextColor = COL.warning
		stBarColor = COL.warning
	else
		stStatus = "جاهزة"
		stTextColor = COL.textDim
		stBarColor = COL.stamina
	end
	self._rows.stamina.value.Text = tostring(displayValue(stamina))
	self:_setBar(self._rows.stamina.fill, stamina / maxStamina, stBarColor)
	self:_setRowStatus("stamina", stStatus, stTextColor)

	-- Cover badge (wind protection active while wind chill is present)
	if self._coverBadge then
		local windChill = self._weather and tonumber(self._weather.windChill) or 0
		if snap.alive and snap.sheltered == true and windChill > 0.05 then
			self._coverBadge.Text = "تحت مأوى - الرياح محجوبة"
			self._coverBadge.TextColor3 = COL.ice
		else
			self._coverBadge.Text = ""
		end
	end

	-- Sprint button feedback + resync of local intent when the server blocks sprinting
	if self._sprintButton then
		if sprinting then
			self._sprintButton.BackgroundColor3 = COL.amber
			self._sprintButton.TextColor3 = COL.darkText
			self._sprintButton.Text = "يركض!"
			self._sprintStroke.Color = COL.amber
		else
			self._sprintButton.BackgroundColor3 = COL.panel
			self._sprintButton.TextColor3 = COL.text
			self._sprintButton.Text = "ركض"
			self._sprintStroke.Color = if coldLevel >= 2 or exhausted then COL.warning else COL.panelStroke
		end
		if coldLevel >= 2 or exhausted or not snap.alive then
			self._sprintWanted = false
		end
	end
	self:_refreshGuide()
end

function HUDController:_refreshFlashlightButton()
	if not self._flashlightButton then
		return
	end
	if self._flashlightOn then
		self._flashlightButton.BackgroundColor3 = COL.amber
		self._flashlightButton.TextColor3 = COL.darkText
		self._flashlightButton.Text = "مضاء"
		self._flashlightStroke.Color = COL.amber
	else
		self._flashlightButton.BackgroundColor3 = COL.panel
		self._flashlightButton.TextColor3 = COL.text
		self._flashlightButton.Text = "كشاف"
		self._flashlightStroke.Color = COL.panelStroke
	end
end

function HUDController:_onInventoryState(snap: any)
	if typeof(snap) ~= "table" then
		return
	end
	self._inventory = snap
	local wood = countItem(snap, "Wood")
	local maxSlots = tonumber(snap.maxSlots) or self._config.Inventory.MaxSlots
	local used = 0
	if typeof(snap.slots) == "table" then
		for index = 1, maxSlots do
			if typeof(snap.slots[index]) == "table" then
				used += 1
			end
		end
	end
	if self._packTitle then
		self._packTitle.Text = string.format("الحقيبة  %d/%d", used, maxSlots)
	end
	self._woodCount.Text = string.format("× %d", wood)
	local def = self._items.Get("Wood")
	local cap = if def then def.StackSize else 10
	self:_setBar(self._woodFill, (wood % math.max(1, cap)) / math.max(1, cap), COL.amber)
	if wood >= self._config.Fire.LightWoodCost then
		self._woodHint.Text = "جاهز لإشعال النار"
		self._woodHint.TextColor3 = COL.amber
		self._woodHint.Font = FONT_BOLD
	else
		self._woodHint.Text = "اضغط لفتح الحقيبة"
		self._woodHint.TextColor3 = COL.textDim
		self._woodHint.Font = FONT_MEDIUM
	end
	self._flashlightOn = typeof(snap.equipment) == "table" and snap.equipment.Utility == "Flashlight"
	self:_refreshFlashlightButton()
	self:_refreshGuide()
end

function HUDController:_anyFireLit(): boolean
	local folder = Workspace:FindFirstChild("FireStations")
	if not folder then
		return false
	end
	for _, model in ipairs(folder:GetChildren()) do
		if model:IsA("Model") and model:GetAttribute("Lit") == true then
			return true
		end
	end
	return false
end

function HUDController:_refreshGuide()
	if not self._guideLabel then
		return
	end
	local wood = countItem(self._inventory, "Wood")
	local stats = self._stats
	local text: string
	local color = COL.ice
	local needed = self._config.Fire.LightWoodCost
	local isNight = self._weather ~= nil and self._weather.isNight == true
	if not stats then
		text = "جارٍ الاتصال بالرحلة..."
	elseif stats.hunger <= self._config.Survival.LowHungerWarnThreshold or stats.health <= 30 then
		text = "تحتاج طعامًا أو علاجًا - افتح الحقيبة (أعلى اليمين) وكل أو استخدم أداة."
		color = COL.warning
	elseif (tonumber(stats.coldLevel) or 0) >= 2 and not stats.warming then
		text = "أنت تتجمّد! احتمِ تحت سقف أو عند نار مشتعلة - لا تستطيع الركض."
		color = COL.storm
	elseif wood < needed then
		if wood <= 0 then
			text = "هدفك: اذهب إلى شجرة واضغط زر الجمع لتقطيع الخشب."
		else
			text = string.format("هدفك: اجمع %d خشبًا آخر لإشعال النار.", needed - wood)
		end
	elseif not self:_anyFireLit() then
		text = "هدفك: اذهب إلى النار واضغط زر الإشعال (تحتاج 2 خشب)."
	elseif isNight and not self._flashlightOn then
		text = "حلّ الليل! اضغط F أو زر الكشاف لتضيء طريقك في الظلام."
		color = COL.night
	elseif not stats.warming then
		text = "هدفك: قف قرب النار المشتعلة لتدفأ قبل أن تنطلق."
	else
		text = "أنت تتدفأ عند النار. انطلق لاستكشاف الغابة — راقب دفءك."
		color = COL.amber
	end
	self._guideLabel.Text = text
	self._guideLabel.TextColor3 = color
end

function HUDController:_onWeatherState(snap: any)
	if typeof(snap) ~= "table" then
		return
	end
	self._weather = snap
	self._weatherReceivedAt = os.clock()
	local dayPhase = snap.dayPhase or "Day"
	local accent = DAY_ACCENT[dayPhase] or COL.ice
	self._stageChip.Text = string.format(
		"الدورة %d · %s",
		tonumber(snap.cycleIndex) or 1,
		tostring(snap.dayLabel or "نهار")
	)
	self._stageChip.TextColor3 = accent
	self._tempValue.Text = string.format("%d°م", tonumber(snap.ambient) or 0)
	self._stageLabel.Text = tostring(snap.label or "")
	local kind = snap.warningKind
	if kind == "snap_active" then
		self._warningChip.Text = "تجمّد مفاجئ"
		self._warningChip.TextColor3 = COL.snap
	elseif kind == "snap" then
		self._warningChip.Text = "تجمّد قريب"
		self._warningChip.TextColor3 = COL.warning
	elseif kind == "storm" then
		self._warningChip.Text = "عاصفة قادمة"
		self._warningChip.TextColor3 = COL.warning
	else
		self._warningChip.Text = ""
	end
	local timeScale = tonumber(snap.timeScale) or 1
	self._devBadge.Text = if timeScale > 1 then string.format("ساعة الاختبار ×%d", math.floor(timeScale + 0.5)) else ""
	self:_updateWeatherClock()
	self:_refreshGuide()
end

function HUDController:_updateWeatherClock()
	local snap = self._weather
	if not snap or not self._timerLabel then
		return
	end
	local scale = tonumber(snap.timeScale) or 1
	local since = math.max(0, (os.clock() - self._weatherReceivedAt) * scale)
	local elapsed = math.max(0, (tonumber(snap.runElapsed) or 0) + since)
	self._timerLabel.Text = "المدة " .. formatTime(elapsed, false)

	local remaining = math.max(0, (tonumber(snap.phaseRemaining) or 0) - since)
	local kind = snap.warningKind
	local borderColor = COL.panelStroke
	local borderTransparency = 0.55

	if kind == "snap_active" then
		self._nextLabel.Text = string.format("تجمّد مفاجئ - النار تضعف ×%.1f", tonumber(snap.fireStruggle) or 1)
		self._nextLabel.TextColor3 = COL.snap
		borderColor, borderTransparency = COL.snap, 0.05
	elseif kind == "snap" then
		local eta = math.max(0, (tonumber(snap.snapStartsIn) or 0) - since)
		self._nextLabel.Text = string.format("تجمّد مفاجئ خلال %s - احتمِ!", formatTime(eta, true))
		self._nextLabel.TextColor3 = COL.warning
		borderColor, borderTransparency = COL.warning, 0.1
	elseif snap.isStorm == true then
		self._nextLabel.Text = string.format("العاصفة تُضعف النار ×%.1f - قوّها بالخشب الصلب", tonumber(snap.fireStruggle) or 1)
		self._nextLabel.TextColor3 = COL.storm
		borderColor, borderTransparency = COL.storm, 0.15
	elseif kind == "storm" then
		self._nextLabel.Text = string.format("عاصفة ثلجية خلال %s - ابحث عن نار أو مأوى", formatTime(remaining, true))
		self._nextLabel.TextColor3 = COL.warning
		borderColor, borderTransparency = COL.warning, 0.1
	else
		self._nextLabel.Text = string.format(
			"التالي: %s (%d°م) خلال %s",
			tostring(snap.nextLabel or "?"),
			tonumber(snap.nextAmbient) or 0,
			formatTime(remaining, true)
		)
		self._nextLabel.TextColor3 = COL.textDim
	end

	if self._tempStroke then
		self._tempStroke.Color = borderColor
		self._tempStroke.Transparency = borderTransparency
	end
end

function HUDController:AddToast(level: string, text: string, duration: number?)
	local accent = LEVEL_COLOR[level] or COL.info
	local tag = LEVEL_TAG[level] or "معلومة"
	local life = duration or LEVEL_DURATION[level] or 3.2

	local toast = add(self._toastContainer, "Frame", {
		Name = "Toast",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = COL.panel,
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
	})
	add(toast, "UICorner", { CornerRadius = UDim.new(0, 8) })
	local stroke = add(toast, "UIStroke", { Color = accent, Thickness = 1.2, Transparency = 0.4 })
	add(toast, "UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
	})
	local label = makeLabel(toast, "Text", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = FONT_MEDIUM,
		TextSize = 13,
		TextColor3 = COL.text,
		TextWrapped = true,
		RichText = true,
		Text = string.format('<font color="#%s"><b>%s</b></font>   %s', toHex(accent), tag, text),
	})

	table.insert(self._toasts, toast)
	while #self._toasts > 4 do
		local oldest = table.remove(self._toasts, 1)
		if oldest then
			oldest:Destroy()
		end
	end

	task.delay(life, function()
		if not toast.Parent then
			return
		end
		local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(toast, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
		TweenService:Create(label, info, { TextTransparency = 1 }):Play()
		task.delay(0.4, function()
			local index = table.find(self._toasts, toast)
			if index then
				table.remove(self._toasts, index)
			end
			if toast.Parent then
				toast:Destroy()
			end
		end)
	end)
end

function HUDController:_onNotification(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.text) ~= "string" then
		return
	end
	local text = payload.text
	if #text > 200 then
		text = string.sub(text, 1, 200)
	end
	local level = if LEVEL_TAG[payload.level] then payload.level else "info"
	local duration = tonumber(payload.duration)
	self:AddToast(level, text, duration)
end

function HUDController:_onSprintToggle()
	if not self._net.RequestSprint then
		return
	end
	self._sprintWanted = not self._sprintWanted
	self._net.RequestSprint:FireServer(self._sprintWanted)
end

function HUDController:_onFlashlightToggle()
	if not self._net.RequestEquip then
		return
	end
	if self._flashlightOn then
		self._net.RequestEquip:FireServer(nil, "Utility")
	else
		self._net.RequestEquip:FireServer("Flashlight", nil)
	end
end

function HUDController:Start()
	self:_build()
	if self._hooks then
		self._hooks.toggleFlashlight = function()
			self:_onFlashlightToggle()
		end
	end

	table.insert(self._connections, self._net.PlayerState.OnClientEvent:Connect(function(snap)
		self:_onPlayerState(snap)
	end))
	table.insert(self._connections, self._net.InventoryState.OnClientEvent:Connect(function(snap)
		self:_onInventoryState(snap)
	end))
	table.insert(self._connections, self._net.WeatherState.OnClientEvent:Connect(function(snap)
		self:_onWeatherState(snap)
	end))
	table.insert(self._connections, self._net.Notification.OnClientEvent:Connect(function(payload)
		self:_onNotification(payload)
	end))
	table.insert(self._connections, self._packButton.Activated:Connect(function()
		if self._hooks and self._hooks.togglePack then
			self._hooks.togglePack()
		end
	end))
	table.insert(self._connections, self._sprintButton.Activated:Connect(function()
		self:_onSprintToggle()
	end))
	table.insert(self._connections, self._flashlightButton.Activated:Connect(function()
		self:_onFlashlightToggle()
	end))

	table.insert(self._connections, RunService.Heartbeat:Connect(function(dt)
		self._uiAccum += dt
		if self._uiAccum >= 0.2 then
			self._uiAccum = 0
			self:_updateWeatherClock()
		end
	end))
end

return HUDController
