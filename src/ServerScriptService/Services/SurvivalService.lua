--!strict
-- Per-player Adaptive Survival simulation (DTE rework).
-- Warmth loss = weather base loss * (1 + windChill * shelter factor) * insulation,
-- halved while in the last-chance grace period. Wind chill is neutralised by shelter
-- (raycast: roof overhead or wall/mountain upwind). Cold debuffs replace direct cold damage:
--   Level 1 Chilled   -> camera shake + interaction speed -20%
--   Level 2 Freezing  -> sprint disabled + blurry vision
--   Level 3 Hypothermia -> health drains (accelerating) only from here.
-- Stamina is capped by hunger (hungry players cannot sprint far). One server tick for all.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ItemDefinitions = require(Shared:WaitForChild("ItemDefinitions"))
local NetSchema = require(Shared:WaitForChild("NetSchema"))

local S = GameConfig.Survival
local ColdLevels = S.ColdLevels
local StaminaCfg = S.Stamina
local Grace = S.Grace
local Damage = S.Damage
local ShelterCfg = GameConfig.Weather.Shelter

local SurvivalService = {}
SurvivalService.__index = SurvivalService

local function round2(value: number): number
	return math.floor(value * 100 + 0.5) / 100
end

local function isRealPlayer(player: any): boolean
	return typeof(player) == "Instance" and (player :: Instance):IsA("Player")
end

function SurvivalService.new(services)
	local self = setmetatable({}, SurvivalService)
	self._services = services
	self._states = {} :: { [any]: any }
	self._stateRemote = NetSchema.Get("PlayerState")
	self._notificationRemote = NetSchema.Get("Notification")
	self._lastTick = os.clock()
	self._connection = nil
	self._shelterOverride = nil -- tests may force sheltered (true) / exposed (false)
	return self
end

function SurvivalService:_coldLevel(warmth: number): number
	if warmth <= ColdLevels.HypothermiaAtOrBelow then
		return 3
	elseif warmth <= ColdLevels.FreezingAtOrBelow then
		return 2
	elseif warmth <= ColdLevels.ChilledAtOrBelow then
		return 1
	end
	return 0
end

function SurvivalService:_newState()
	return {
		health = S.MaxHealth,
		warmth = S.MaxWarmth,
		hunger = S.MaxHunger,
		stamina = StaminaCfg.Max,
		maxStamina = StaminaCfg.Max,
		alive = true,
		warming = false,
		warmthRate = 0,
		healthRate = 0,
		sprintWanted = false,
		sprinting = false,
		exhausted = false,
		coldLevel = 0,
		sheltered = false,
		warnedHunger = false,
		warnedStarving = false,
		deathToken = 0,
		boundaryWarnAt = 0,
		version = 0,
	}
end

function SurvivalService:_computeStatus(state: any): string
	if not state.alive then
		return "مُغمى عليه"
	end
	local cold = self:_coldLevel(state.warmth)
	if cold >= 3 and state.hunger <= 0 then
		return "انخفاض الحرارة + جوع"
	end
	if cold >= 3 then
		return "انخفاض الحرارة"
	end
	if state.hunger <= 0 then
		return "جائع"
	end
	if state.warming then
		if state.warmth >= S.MaxWarmth - 0.01 then
			return "دافئ"
		end
		return "يتدفأ"
	end
	if cold == 2 then
		return "متجمّد"
	end
	if cold == 1 then
		return "بارد"
	end
	return "مستقر"
end

function SurvivalService:_push(player: any, state: any)
	state.version += 1
	local coldLevel = self:_coldLevel(state.warmth)
	local snapshot = {
		version = state.version,
		alive = state.alive,
		health = round2(state.health),
		maxHealth = S.MaxHealth,
		warmth = round2(state.warmth),
		maxWarmth = S.MaxWarmth,
		hunger = round2(state.hunger),
		maxHunger = S.MaxHunger,
		stamina = round2(state.stamina),
		maxStamina = round2(state.maxStamina),
		sprinting = state.sprinting == true,
		exhausted = state.exhausted == true,
		warming = state.warming,
		warmthRate = round2(state.warmthRate),
		healthRate = round2(state.healthRate),
		coldLevel = coldLevel,
		coldLabel = ColdLevels.Labels[coldLevel] or "دافئ",
		sheltered = state.sheltered == true,
		frostOverlay = math.clamp(1 - state.warmth / S.MaxWarmth, 0, 1),
		shaking = coldLevel >= 1,
		status = self:_computeStatus(state),
	}
	if isRealPlayer(player) then
		self._stateRemote:FireClient(player, snapshot)
	end
end

function SurvivalService:_notify(player: any, level: string, text: string)
	if isRealPlayer(player) then
		self._notificationRemote:FireClient(player, { level = level, text = text })
	end
end

function SurvivalService:_notifyColdChange(player: any, previous: number, current: number)
	if current > previous then
		if current == 1 then
			self:_notify(player, "warning", "أصابك البرد: يداك أبطأ (-20% سرعة الجمع والطبخ).")
		elseif current == 2 then
			self:_notify(player, "warning", "أنت تتجمّد! لا تستطيع الركض - ابحث عن مأوى أو نار مشتعلة.")
		elseif current == 3 then
			self:_notify(player, "error", "انخفاض الحرارة! صحتك تنقص - تدفّأ الآن!")
		end
	else
		if current == 0 then
			self:_notify(player, "info", "عدت دافئًا.")
		elseif current == 1 and previous >= 2 then
			self:_notify(player, "info", "خفّ التجمّد - ما زلت تشعر بالبرد.")
		elseif current == 2 and previous == 3 then
			self:_notify(player, "warning", "خفّ انخفاض الحرارة - ما زلت تتجمّد.")
		end
	end
end

function SurvivalService:_onCharacterAdded(player: any, character: Model, state: any)
	if self._states[player] ~= state then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.MaxHealth = S.MaxHealth
	humanoid.Health = if state.alive then math.clamp(state.health, 0, S.MaxHealth) else 0
	humanoid.WalkSpeed = StaminaCfg.BaseWalkSpeed
end

function SurvivalService:_register(player: any)
	if self._states[player] then
		return
	end
	local state = self:_newState()
	self._states[player] = state
	player.CharacterAdded:Connect(function(character)
		self:_onCharacterAdded(player, character, state)
	end)
	if player.Character then
		self:_onCharacterAdded(player, player.Character, state)
	end
	self:_push(player, state)
end

function SurvivalService:Start()
	for _, player in ipairs(Players:GetPlayers()) do
		self:_register(player)
	end
	Players.PlayerAdded:Connect(function(player)
		self:_register(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._states[player] = nil
	end)
	self._lastTick = os.clock()
	self._connection = RunService.Heartbeat:Connect(function()
		self:_step()
	end)
end

function SurvivalService:GetState(player: any)
	return self._states[player]
end

function SurvivalService:IsAlive(player: any): boolean
	local state = self._states[player]
	return state ~= nil and state.alive
end

function SurvivalService:IsWarming(player: any): boolean
	local state = self._states[player]
	return state ~= nil and state.warming
end

-- Interaction speed multiplier (Chilled or worse: -20%). Used by gathering, cooking, fishing.
function SurvivalService:GetInteractionSpeed(player: any): number
	local state = self._states[player]
	if state and state.alive and self:_coldLevel(state.warmth) >= 1 then
		return ColdLevels.ChilledInteractionSpeed
	end
	return 1
end

-- Outerwear insulation multiplier (1 = no insulation). Equipped gear reduces cold loss.
function SurvivalService:_getInsulation(player: any): number
	local inventory = self._services.InventoryService
	if inventory and inventory.GetWarmthLossMultiplier then
		return inventory:GetWarmthLossMultiplier(player)
	end
	return 1
end

-- Wind protection: roof overhead OR wall/mountain on the upwind side (simple raycasts).
function SurvivalService:_checkShelter(root: any): boolean
	if self._shelterOverride ~= nil then
		return self._shelterOverride == true
	end
	if typeof(root) ~= "Instance" then
		return false
	end
	local basePart = root :: BasePart
	local position = basePart.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	if basePart.Parent ~= nil then
		table.insert(exclude, basePart.Parent)
	end
	params.FilterDescendantsInstances = exclude

	-- Roof / canopy straight above.
	local upHit = Workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, ShelterCfg.OverheadDistance, 0), params)
	if upHit ~= nil then
		return true
	end

	-- Wind direction (current weather, or config base): shelter is found upwind.
	local windDirection = GameConfig.Weather.Wind.BaseDirection
	local weatherService = self._services.WeatherService
	if weatherService and weatherService.GetWeather then
		local weather = weatherService:GetWeather()
		if weather and typeof(weather.windDirection) == "Vector3" then
			windDirection = weather.windDirection
		end
	end
	local upwind = Vector3.new(-windDirection.X, 0, -windDirection.Z)
	if upwind.Magnitude < 0.01 then
		return false
	end
	local origin = position + Vector3.new(0, ShelterCfg.OriginHeight, 0)
	local hit = Workspace:Raycast(origin, upwind.Unit * ShelterCfg.RaycastDistance, params)
	return hit ~= nil
end

function SurvivalService:_applyWalkSpeed(humanoid: any, sprinting: boolean)
	local target = if sprinting then StaminaCfg.SprintSpeed else StaminaCfg.BaseWalkSpeed
	if humanoid.WalkSpeed ~= target then
		humanoid.WalkSpeed = target
	end
end

function SurvivalService:_step()
	local now = os.clock()
	local elapsed = now - self._lastTick
	if elapsed < S.TickSeconds then
		return
	end
	local dt = math.clamp(elapsed, 0, S.MaxTickDelta)
	self._lastTick = now

	local weather = self._services.WeatherService:GetWeather()
	for player, state in pairs(self._states) do
		if state.alive then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if humanoid and root and humanoid.Health > 0 then
				self:_simulate(player, state, dt, weather, root, humanoid)
			end
		end
	end
end

function SurvivalService:_simulate(player: any, state: any, dt: number, stage: any, root: any, humanoid: any)
	local position = root.Position

	-- World boundary (huge circular map): gently pull the player back and warn in Arabic.
	local worldCfg = GameConfig.World
	local flatPosition = Vector3.new(position.X, 0, position.Z)
	local flatDistance = flatPosition.Magnitude
	if flatDistance > worldCfg.BoundaryRadius then
		local direction = flatPosition.Unit
		local clamped = Vector3.new(direction.X * worldCfg.BoundaryRadius, position.Y, direction.Z * worldCfg.BoundaryRadius)
		if typeof(root) == "Instance" and (root :: any):IsA("BasePart") then
			(root :: BasePart).CFrame = CFrame.new(clamped) * ((root :: BasePart).CFrame - position)
		end
		if os.clock() >= (state.boundaryWarnAt or 0) then
			state.boundaryWarnAt = os.clock() + worldCfg.BoundaryWarnCooldownSeconds
			self:_notify(player, "warning", worldCfg.BoundaryWarningText)
		end
		position = clamped
	end

	local baseLoss = math.max(0, tonumber(stage and stage.baseLoss) or 0.16)
	local windChill = math.max(0, tonumber(stage and stage.windChill) or 0)

	-- Shelter (wind protection) — checked once per tick.
	local sheltered = self:_checkShelter(root)
	state.sheltered = sheltered

	-- Warmth
	local nearFire, station = self._services.CampfireService:IsPositionWarmed(position)
	if nearFire then
		state.warming = true
		local heatFactor = 1.0
		if station and typeof(station.heatFactor) == "number" then
			heatFactor = station.heatFactor
		end
		local gain = S.WarmthGainPerSecondAtFire * heatFactor
		state.warmth = math.min(S.MaxWarmth, state.warmth + gain * dt)
		state.warmthRate = gain
	else
		state.warming = false
		local windFactor = 1 + windChill * (if sheltered then ShelterCfg.WindFactor else 1)
		local loss = baseLoss * windFactor * self:_getInsulation(player)
		-- Last-chance grace period: warmth loss is halved while health is critical.
		if state.health < Grace.HealthBelow then
			loss *= Grace.WarmthLossMultiplier
		end
		state.warmth = math.max(0, state.warmth - loss * dt)
		state.warmthRate = -loss
	end

	-- Hunger: drains faster while exerting (moving).
	local moving = humanoid.MoveDirection.Magnitude > 0.1
	local activity = if moving then S.ActiveHungerMultiplier else 1.0
	state.hunger = math.max(0, state.hunger - (S.HungerLossPerSecond * activity * dt))

	-- Cold level debuffs
	local coldLevel = self:_coldLevel(state.warmth)
	local previousLevel = state.coldLevel or 0
	state.coldLevel = coldLevel
	if coldLevel ~= previousLevel then
		self:_notifyColdChange(player, previousLevel, coldLevel)
	end

	-- Stamina-Survival link: hunger caps stamina, sprinting drains it.
	local hungerRatio = math.clamp(state.hunger / S.MaxHunger, 0, 1)
	local maxStamina = StaminaCfg.Max
		* (StaminaCfg.MinMaxFromHunger / 100 + (1 - StaminaCfg.MinMaxFromHunger / 100) * hungerRatio)
	state.maxStamina = maxStamina
	if state.stamina > maxStamina then
		state.stamina = maxStamina
	end
	if coldLevel >= 2 then
		state.sprintWanted = false -- Freezing disables sprint until the player asks again
	end
	local sprinting = state.sprintWanted == true
		and moving
		and coldLevel < 2
		and not state.exhausted
		and state.stamina > 0
	if sprinting then
		state.stamina = math.max(0, state.stamina - StaminaCfg.DrainPerSecond * dt)
		if state.stamina <= 0 then
			sprinting = false
			state.exhausted = true
			self:_notify(player, "warning", "نفدت أنفاسك! لا تستطيع الركض حتى ترتاح.")
		end
	else
		state.stamina = math.min(maxStamina, state.stamina + StaminaCfg.RegenPerSecond * dt)
		if state.exhausted and state.stamina >= StaminaCfg.ExhaustedRecoverAt then
			state.exhausted = false
		end
	end
	state.sprinting = sprinting
	self:_applyWalkSpeed(humanoid, sprinting)

	-- Health: only Hypothermia (Cold Level 3) and starvation drain health now.
	local drain = 0
	if state.warmth <= 0 then
		drain += Damage.HypothermiaHealthLossPerSecond
	end
	if state.hunger <= 0 then
		drain += Damage.StarvationHealthLossPerSecond
	end
	state.healthRate = -drain
	if drain > 0 then
		state.health = math.max(0, state.health - drain * dt)
	end

	-- Mirror canonical health onto the character so humanoids never drift from server state.
	humanoid.Health = math.max(0.01, state.health)

	-- Hunger warnings with hysteresis (cold warnings come from cold-level transitions).
	if state.hunger <= S.LowHungerWarnThreshold and state.hunger > 0 and not state.warnedHunger then
		state.warnedHunger = true
		self:_notify(player, "warning", "طعامك يكاد ينفد.")
	elseif state.hunger > S.LowHungerWarnThreshold + 10 then
		state.warnedHunger = false
	end
	if state.hunger <= 0 and not state.warnedStarving then
		state.warnedStarving = true
		self:_notify(player, "error", "أنت جائع جدًا! صحتك تنقص.")
	elseif state.hunger > 5 then
		state.warnedStarving = false
	end

	if state.health <= 0 then
		local reason = if state.warmth <= 0 and state.hunger <= 0 then
			"قضى عليك البرد والجوع."
		elseif state.warmth <= 0 then
			"قضى عليك البرد."
		else
			"قضى عليك الجوع."
		self:_kill(player, state, reason)
		return
	end
	self:_push(player, state)
end

-- Sprint intent from the client (RequestSprint). Server keeps authority over stamina/speed.
function SurvivalService:HandleSprintIntent(player: any, enabled: boolean): (boolean, string?)
	local state = self._states[player]
	if not state or not state.alive then
		return false, "لا يمكنك فعل ذلك الآن."
	end
	if enabled then
		if self:_coldLevel(state.warmth) >= 2 then
			state.sprintWanted = false
			return false, "لا يمكنك الركض وأنت تتجمّد - ابحث عن مأوى أو نار مشتعلة."
		end
		if state.exhausted then
			state.sprintWanted = false
			return false, "نفدت أنفاسك."
		end
		state.sprintWanted = true
	else
		state.sprintWanted = false
	end
	return true, nil
end

-- Server-validated consumable use (RequestUse). Returns ok, messageForPlayer
function SurvivalService:HandleUseItem(player: any, itemId: string): (boolean, string?)
	local state = self._states[player]
	if not state or not state.alive then
		return false, "لا يمكنك فعل ذلك الآن."
	end
	local def = ItemDefinitions.Get(itemId)
	if not def then
		return false, "أداة غير معروفة."
	end
	local effects = def.Effects
	if typeof(effects) ~= "table" or (tonumber(effects.Hunger) == nil and tonumber(effects.Health) == nil) then
		return false, string.format("لا يمكن استخدام %s بهذه الطريقة.", def.Name)
	end
	local inventory = self._services.InventoryService
	if inventory:GetCount(player, itemId) < 1 then
		return false, string.format("ليس لديك %s.", def.Name)
	end

	local hungerGain = tonumber(effects.Hunger) or 0
	local healthGain = tonumber(effects.Health) or 0
	local canEat = hungerGain > 0 and state.hunger < S.MaxHunger - S.FullStatEpsilon
	local canHeal = healthGain > 0 and state.health < S.MaxHealth - S.FullStatEpsilon
	if not canEat and not canHeal then
		if hungerGain > 0 and healthGain <= 0 then
			return false, "لست جائعًا."
		elseif healthGain > 0 and hungerGain <= 0 then
			return false, "لست مصابًا."
		end
		return false, "لا تحتاج إلى ذلك الآن."
	end

	local removed = inventory:RemoveItem(player, itemId, 1)
	if not removed then
		return false, string.format("ليس لديك %s.", def.Name)
	end

	local parts = {}
	if canEat then
		local applied = math.min(hungerGain, S.MaxHunger - state.hunger)
		state.hunger = math.min(S.MaxHunger, state.hunger + hungerGain)
		table.insert(parts, string.format("شبع +%d", math.floor(applied + 0.5)))
		state.warnedHunger = false
		state.warnedStarving = false
	end
	if canHeal then
		local applied = math.min(healthGain, S.MaxHealth - state.health)
		state.health = math.min(S.MaxHealth, state.health + healthGain)
		if player.Character then
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.Health = math.max(0.01, state.health)
			end
		end
		table.insert(parts, string.format("صحة +%d", math.floor(applied + 0.5)))
	end
	self:_push(player, state)
	local verb = if def.Category == "Medical" then "استخدمت" else "أكلت"
	return true, string.format("%s %s (%s).", verb, def.Name, table.concat(parts, "، "))
end

function SurvivalService:_kill(player: any, state: any, reason: string)
	if not state.alive then
		return
	end
	state.alive = false
	state.health = 0
	state.warming = false
	state.warmthRate = 0
	state.healthRate = 0
	state.sprinting = false
	state.sprintWanted = false
	state.deathToken += 1
	local token = state.deathToken

	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = 0
	end
	self:_push(player, state)
	self:_notify(player, "error", string.format("%s ستعود إلى القرية خلال %d ثوانٍ.", reason, S.RespawnDelaySeconds))

	-- M1/M2 behaviour kept: a death resets the player at the village. Banking/loss rules arrive with M5.
	task.delay(S.RespawnDelaySeconds, function()
		if self._states[player] ~= state or state.deathToken ~= token then
			return
		end
		if isRealPlayer(player) and player.Parent ~= Players then
			return
		end
		state.alive = true
		state.health = S.MaxHealth
		state.warmth = S.MaxWarmth
		state.hunger = S.MaxHunger
		state.stamina = StaminaCfg.Max
		state.maxStamina = StaminaCfg.Max
		state.exhausted = false
		state.sprinting = false
		state.sprintWanted = false
		state.coldLevel = 0
		state.sheltered = false
		state.warnedHunger = false
		state.warnedStarving = false
		if isRealPlayer(player) and player.Character then
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.Health = S.MaxHealth
				humanoid.WalkSpeed = StaminaCfg.BaseWalkSpeed
			end
			player:LoadCharacter()
		end
		self:_push(player, state)
		self:_notify(player, "info", "استيقظت في القرية بكامل قوتك.")
	end)
end

return SurvivalService
