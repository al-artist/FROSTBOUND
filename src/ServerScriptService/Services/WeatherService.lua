--!strict
-- Dynamic Threat Engine — server-authoritative weather waves.
-- Timeline = repeating cycles Calm -> Tension -> Storm -> Recovery (durations in config);
-- each new cycle escalates (colder ambient, higher base loss, stronger wind chill and fire
-- struggle, all capped). Each cycle has a SnapFreeze.Chance to spawn a sudden "Snap Freeze"
-- inside the Storm phase. Studio-only clock acceleration via Workspace attribute.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetSchema = require(Shared:WaitForChild("NetSchema"))

local W = GameConfig.Weather
local Phases = W.Phases
local CycleOrder = W.CycleOrder
local Snap = W.SnapFreeze
local Esc = W.Escalation
local DN = GameConfig.DayNight

local WeatherService = {}
WeatherService.__index = WeatherService

local function computeCycleDuration(): number
	local total = 0
	for _, phaseId in ipairs(CycleOrder) do
		total += Phases[phaseId].Duration
	end
	return total
end

WeatherService.CycleDuration = computeCycleDuration()

-- Resolves an elapsed run time into cycle/phase information (pure function, used by tests).
function WeatherService.ResolveTimeline(elapsed: number)
	elapsed = math.max(0, elapsed)
	local cycleLen = WeatherService.CycleDuration
	local cycleIndex = math.floor(elapsed / cycleLen) + 1
	local within = elapsed - (cycleIndex - 1) * cycleLen
	local acc = 0
	for index, phaseId in ipairs(CycleOrder) do
		local phase = Phases[phaseId]
		if within < acc + phase.Duration then
			local phaseElapsed = within - acc
			local hasNext = CycleOrder[index + 1] ~= nil
			return {
				cycleIndex = cycleIndex,
				within = within,
				phaseId = phaseId,
				phaseIndex = index,
				phaseCount = #CycleOrder,
				phaseElapsed = phaseElapsed,
				phaseRemaining = phase.Duration - phaseElapsed,
				nextPhaseId = if hasNext then CycleOrder[index + 1] else CycleOrder[1],
				nextCycleIndex = if hasNext then cycleIndex else cycleIndex + 1,
			}
		end
		acc += phase.Duration
	end
	-- Numerical fallback (end of the last phase of the cycle).
	local first = Phases[CycleOrder[1]]
	return {
		cycleIndex = cycleIndex,
		within = 0,
		phaseId = CycleOrder[1],
		phaseIndex = 1,
		phaseCount = #CycleOrder,
		phaseElapsed = 0,
		phaseRemaining = first.Duration,
		nextPhaseId = CycleOrder[2],
		nextCycleIndex = cycleIndex,
	}
end

-- Day/night cycle (pure function, used by tests and the client atmosphere):
-- Day 06:00-18:00, Dusk 18:00-21:00, Night 21:00-05:00, Dawn 05:00-06:00.
function WeatherService.ResolveDayNight(elapsed: number)
	elapsed = math.max(0, elapsed)
	local cycle = DN.CycleSeconds
	local within = elapsed % cycle
	local dayEnd = DN.DaySeconds
	local duskEnd = dayEnd + DN.DuskSeconds
	local nightEnd = duskEnd + DN.NightSeconds
	local clock, phase, daylight
	if within < dayEnd then
		phase = "Day"
		clock = 6 + 12 * (within / DN.DaySeconds)
		daylight = 1
	elseif within < duskEnd then
		phase = "Dusk"
		local t = (within - dayEnd) / DN.DuskSeconds
		clock = 18 + 3 * t
		daylight = 1 - t
	elseif within < nightEnd then
		phase = "Night"
		local t = (within - duskEnd) / DN.NightSeconds
		clock = (21 + 8 * t) % 24
		daylight = 0
	else
		phase = "Dawn"
		local t = (within - nightEnd) / DN.DawnSeconds
		clock = 5 + t
		daylight = t
	end
	return {
		clockHour = clock,
		phase = phase,
		label = DN.Labels[phase] or phase,
		daylight = daylight,
		isNight = daylight < 0.35,
	}
end

-- Escalated phase values for a given cycle (cycle 1 = base config values).
local function escalated(phaseId: string, cycleIndex: number)
	local phase = Phases[phaseId]
	local steps = math.max(0, cycleIndex - 1)
	local ambient = math.max(Esc.AmbientMin, phase.Ambient + Esc.AmbientStepPerCycle * steps)
	local baseLoss = math.min(Esc.BaseLossCap, phase.Loss * (Esc.LossMulPerCycle ^ steps))
	local windChill = math.min(Esc.WindChillCap, phase.WindChill + Esc.WindChillAddPerCycle * steps)
	local fireStruggle = math.min(Esc.FireStruggleCap, phase.FireStruggle + Esc.FireStruggleAddPerCycle * steps)
	return ambient, baseLoss, windChill, fireStruggle, phase.FireHeat
end

local function windForCycle(cycleIndex: number): Vector3
	local base = W.Wind.BaseDirection
	local angle = math.rad(W.Wind.ShiftPerCycleDegrees * (cycleIndex - 1))
	local c, s = math.cos(angle), math.sin(angle)
	local rotated = Vector3.new(base.X * c + base.Z * s, 0, -base.X * s + base.Z * c)
	if rotated.Magnitude < 0.01 then
		return Vector3.new(1, 0, 0)
	end
	return rotated.Unit
end

function WeatherService.new(services)
	local self = setmetatable({}, WeatherService)
	self._services = services
	self._weatherRemote = NetSchema.Get("WeatherState")
	self._notificationRemote = NetSchema.Get("Notification")
	self._elapsed = 0
	self._lastTick = os.clock()
	self._stageAccum = 0
	self._timeScale = 1
	self._connections = {}
	self._rng = Random.new(math.floor((os.clock() * 1000) % 2147483647) + 901)
	self._snapRolledCycle = 0
	self._snapCycle = 0 -- cycle that has a Snap Freeze scheduled (0 = none)
	self._snapStartWithin = 0
	self._snapEndWithin = 0
	self._snapWarned = false
	self._stormWarnCycle = 0
	self._lastKey = ""
	self._lastDayPhase = nil
	self._weather = nil
	return self
end

function WeatherService:_readTimeScale(): number
	if not RunService:IsStudio() then
		return 1
	end
	local raw = Workspace:GetAttribute(GameConfig.Debug.DevTimeScaleAttribute)
	if typeof(raw) ~= "number" then
		return 1
	end
	return math.clamp(raw, GameConfig.Debug.DevTimeScaleMin, GameConfig.Debug.DevTimeScaleMax)
end

-- Rolls the Snap Freeze for a new cycle (once per cycle). Storm start offset is fixed.
function WeatherService:_ensureSnapRolled(cycleIndex: number)
	if self._snapRolledCycle >= cycleIndex then
		return
	end
	self._snapRolledCycle = cycleIndex
	self._snapWarned = false
	local acc = 0
	for _, phaseId in ipairs(CycleOrder) do
		local phase = Phases[phaseId]
		if phaseId == "Storm" then
			local trigger = acc + Snap.TriggerOffsetSeconds
			if self._rng:NextNumber() < Snap.Chance then
				self._snapCycle = cycleIndex
				self._snapStartWithin = trigger
				self._snapEndWithin = math.min(acc + phase.Duration, trigger + Snap.DurationSeconds)
			end
			return
		end
		acc += phase.Duration
	end
end

local function alert(self: any, level: string, text: string)
	self._notificationRemote:FireAllClients({ level = level, text = text })
end

function WeatherService:_buildWeather()
	local timeline = WeatherService.ResolveTimeline(self._elapsed)
	local cycleIndex = timeline.cycleIndex
	local phaseId = timeline.phaseId
	local ambient, baseLoss, windChill, fireStruggle, fireHeat = escalated(phaseId, cycleIndex)
	local label = Phases[phaseId].Label
	local isStorm = phaseId == "Storm"
	local isSnapFreeze = false
	local snapWarn = false
	local snapStartsIn = 0

	if isStorm and self._snapCycle == cycleIndex then
		local within = timeline.within
		if within >= self._snapStartWithin and within < self._snapEndWithin then
			isSnapFreeze = true
			ambient += Snap.AmbientOffset
			baseLoss = baseLoss * Snap.LossMul
			windChill += Snap.WindChillAdd
			fireStruggle *= Snap.FireStruggleMul
			fireHeat = Snap.FireHeat
			label = Snap.Label
		elseif within >= self._snapStartWithin - Snap.WarnLeadSeconds and within < self._snapStartWithin then
			snapWarn = true
			snapStartsIn = self._snapStartWithin - within
		end
	end
	windChill = math.min(windChill, Esc.WindChillCap + Snap.WindChillAdd)

	local shelterFactor = W.Shelter.WindFactor
	local exposedLoss = baseLoss * (1 + windChill)
	local shelteredLoss = baseLoss * (1 + windChill * shelterFactor)

	local nextAmbient, nextBaseLoss, nextWindChill = escalated(timeline.nextPhaseId, timeline.nextCycleIndex)
	local nextPhase = Phases[timeline.nextPhaseId]
	local dayNight = WeatherService.ResolveDayNight(self._elapsed)

	local warningKind: string? = nil
	local warning = false
	if isSnapFreeze then
		warning = true
		warningKind = "snap_active"
	elseif snapWarn then
		warning = true
		warningKind = "snap"
	elseif phaseId == "Tension" and timeline.phaseRemaining <= W.WarningLeadSeconds then
		warning = true
		warningKind = "storm"
	end

	return {
		phaseId = phaseId,
		phaseIndex = timeline.phaseIndex,
		phaseCount = timeline.phaseCount,
		label = label,
		ambient = math.floor(ambient + 0.5),
		baseLoss = baseLoss,
		windChill = windChill,
		exposedLoss = exposedLoss,
		shelteredLoss = shelteredLoss,
		isStorm = isStorm,
		isSnapFreeze = isSnapFreeze,
		cycleIndex = cycleIndex,
		runElapsed = self._elapsed,
		phaseRemaining = timeline.phaseRemaining,
		nextPhaseId = timeline.nextPhaseId,
		nextLabel = nextPhase.Label,
		nextAmbient = math.floor(nextAmbient + 0.5),
		nextIsStorm = timeline.nextPhaseId == "Storm",
		nextWindChill = nextWindChill,
		nextBaseLoss = nextBaseLoss,
		warning = warning,
		warningKind = warningKind,
		snapStartsIn = snapStartsIn,
		fireStruggle = fireStruggle,
		fireHeat = fireHeat,
		windDirection = windForCycle(cycleIndex),
		timeScale = self._timeScale,
		timeOfDay = dayNight.clockHour,
		dayPhase = dayNight.phase,
		dayLabel = dayNight.label,
		daylight = dayNight.daylight,
		isNight = dayNight.isNight,
	}
end

-- Current weather snapshot (built lazily for tests that never call Start()).
function WeatherService:GetWeather()
	if not self._weather then
		self._weather = self:_buildWeather()
	end
	return self._weather
end

function WeatherService:Push()
	self._weatherRemote:FireAllClients(self:GetWeather())
end

function WeatherService:_sendTo(player: Player)
	self._weatherRemote:FireClient(player, self:GetWeather())
end

function WeatherService:_announcePhase(weather: any)
	if weather.isSnapFreeze then
		return -- announced separately when the snap freeze starts
	end
	local hint = ""
	if weather.phaseId == "Tension" then
		hint = " بدأت الرياح الباردة - الجدران والأسقف تحميك."
	elseif weather.phaseId == "Storm" then
		hint = " العاصفة تُضعف النار؛ قوّها بالخشب الصلب أو احتمِ بمأوى."
	elseif weather.phaseId == "Recovery" then
		hint = " تتلاشى العاصفة."
	end
	local level = if weather.phaseId == "Storm" then "warning" else "info"
	alert(self, level, string.format("تغيّر الطقس: %s (%d°م)، الدورة %d.%s", weather.label, weather.ambient, weather.cycleIndex, hint))
end

function WeatherService:_step()
	local now = os.clock()
	local dt = math.min(now - self._lastTick, 5)
	self._lastTick = now
	self._timeScale = self:_readTimeScale()
	self._elapsed += dt * self._timeScale

	local timeline = WeatherService.ResolveTimeline(self._elapsed)
	self:_ensureSnapRolled(timeline.cycleIndex)
	local weather = self:_buildWeather()
	local previous = self._weather
	self._weather = weather

	local key = tostring(timeline.cycleIndex) .. ":" .. timeline.phaseId
	local phaseChanged = key ~= self._lastKey
	local snapStarted = weather.isSnapFreeze
		and not (previous ~= nil and previous.isSnapFreeze and previous.cycleIndex == weather.cycleIndex)

	if phaseChanged then
		self._lastKey = key
		self._stageAccum = 0
		self:Push()
		self:_announcePhase(weather)
	else
		self._stageAccum += dt
		if snapStarted then
			self:Push()
			alert(self, "error", "تجمّد مفاجئ! الرياح تشتد والنار تضعف. احتمِ بمأوى وقوِّ النار بالخشب الصلب!")
		elseif self._stageAccum >= W.BroadcastIntervalSeconds then
			self._stageAccum = 0
			self:Push()
		end
	end

	-- Day/night shift announcements (Arabic).
	if weather.dayPhase ~= self._lastDayPhase then
		local cameFromNight = self._lastDayPhase == "Night" or self._lastDayPhase == "Dusk"
		self._lastDayPhase = weather.dayPhase
		if weather.dayPhase == "Night" then
			alert(self, "warning", "حلّ الليل! أمسك الكشاف (زر الكشاف أو حرف F) لترى طريقك في الظلام.")
		elseif weather.dayPhase == "Day" and cameFromNight then
			alert(self, "info", "أشرق النهار من جديد.")
		end
	end

	-- Pre-storm warning while the Tension phase is ending.
	if timeline.phaseId == "Tension"
		and timeline.phaseRemaining <= W.WarningLeadSeconds
		and self._stormWarnCycle ~= timeline.cycleIndex
	then
		self._stormWarnCycle = timeline.cycleIndex
		local stormAmbient = math.floor(select(1, escalated("Storm", timeline.cycleIndex)) + 0.5)
		alert(
			self,
			"warning",
			string.format("عاصفة ثلجية خلال %d ثانية: %d°م ورياح أشد. جهّز مأوى ونارًا.", W.WarningLeadSeconds, stormAmbient)
		)
	end

	-- Snap Freeze brief warning (seconds before it hits).
	if weather.warningKind == "snap" and not self._snapWarned then
		self._snapWarned = true
		alert(
			self,
			"warning",
			string.format("تجمّد مفاجئ خلال %d ثوانٍ! ابحث عن مأوى وقوِّ النار بالخشب الصلب.", Snap.WarnLeadSeconds)
		)
	end
end

function WeatherService:Start()
	self._lastTick = os.clock()
	self._timeScale = self:_readTimeScale()
	self:_ensureSnapRolled(WeatherService.ResolveTimeline(self._elapsed).cycleIndex)
	self._weather = self:_buildWeather()
	self._lastKey = tostring(self._weather.cycleIndex) .. ":" .. self._weather.phaseId
	self._lastDayPhase = self._weather.dayPhase
	self:Push()

	table.insert(self._connections, RunService.Heartbeat:Connect(function()
		self:_step()
	end))

	table.insert(self._connections, Players.PlayerAdded:Connect(function(player)
		self:_sendTo(player)
	end))

	for _, player in ipairs(Players:GetPlayers()) do
		self:_sendTo(player)
	end

	task.delay(1, function()
		self:Push()
	end)
end

function WeatherService:GetElapsed(): number
	return self._elapsed
end

return WeatherService
