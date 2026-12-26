--!strict
-- Shared, server-authoritative campfire stations.
-- DTE rework: storms make fires "struggle" (fuel burns faster: effectiveStruggle > 1) and
-- give less heat (heatFactor < 1). Stoking with Hardwood (action "Stoke") adds premium fuel
-- and a Storm Shield: while shielded the fire ignores storm struggle and keeps full heat.
-- Stations are fixed anchors (Workspace.FireStations). The server owns fuel, burn-down and
-- visuals; clients read replicated attributes for world UI.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetSchema = require(Shared:WaitForChild("NetSchema"))

local FireConfig = GameConfig.Fire
local States = FireConfig.States
local WARM_COLOR = Color3.fromRGB(255, 176, 84)
local LOW_COLOR = Color3.fromRGB(255, 112, 48)
local BEACON_LIT_TRANSPARENCY = 0.82
local BEACON_LOW_TRANSPARENCY = 0.70
local LIGHT_BRIGHTNESS_LIT = 3.2
local LIGHT_BRIGHTNESS_LOW = 2.2

local CampfireService = {}
CampfireService.__index = CampfireService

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

function CampfireService.new(services)
	local self = setmetatable({}, CampfireService)
	self._services = services
	self._stations = {} :: { [string]: any }
	self._order = {} :: { string }
	self._notificationRemote = NetSchema.Get("Notification")
	self._lastTick = os.clock()
	self._accum = 0
	self._connection = nil
	return self
end

function CampfireService:_discover()
	local folder = Workspace:FindFirstChild("FireStations")
	if not folder then
		warn("[FROSTBOUND] Workspace.FireStations is missing; no campfires loaded.")
		return
	end
	for _, model in ipairs(folder:GetChildren()) do
		if model:IsA("Model") then
			local anchor = model.PrimaryPart or model:FindFirstChild("Anchor")
			if anchor and anchor:IsA("BasePart") then
				local id = tostring(model:GetAttribute("StationId") or model.Name)
				local station = {
					id = id,
					model = model,
					anchor = anchor,
					position = anchor.Position,
					displayName = tostring(model:GetAttribute("DisplayName") or model.Name),
					radius = FireConfig.Radius,
					maxFuel = FireConfig.MaxFuelSeconds,
					fuel = 0,
					lit = false,
					hasBurned = false,
					state = States.Unlit,
					stormShield = 0,
					effectiveStruggle = 1,
					heatFactor = 1,
					lastPushedFuel = -1,
					lastPushedState = "",
					lastPushedStruggle = -1,
					lastPushedShield = -1,
					lastPushedHeat = -1,
					flames = collectNamed(model, "Flames"),
					beacons = collectNamed(model, "Beacon"),
					lights = collectNamed(model, "Light"),
					smoke = collectNamed(model, "Smoke"),
				}
				for _, light in ipairs(station.lights) do
					if light:IsA("PointLight") then
						light.Color = WARM_COLOR
						light.Range = 30
					end
				end
				self._stations[id] = station
				table.insert(self._order, id)
			else
				warn(string.format("[FROSTBOUND] Fire station %s has no Anchor part.", model:GetName()))
			end
		end
	end
end

function CampfireService:_computeState(station: any): string
	if not station.lit then
		return if station.hasBurned then States.Out else States.Unlit
	end
	if station.fuel <= FireConfig.LowFuelThresholdSeconds then
		return States.Low
	end
	return States.Lit
end

function CampfireService:_applyVisuals(station: any)
	local lit = station.lit
	local low = station.state == States.Low
	for _, flame in ipairs(station.flames) do
		if flame:IsA("BasePart") then
			flame.Transparency = if lit then 0 else 1
		end
	end
	for _, beacon in ipairs(station.beacons) do
		if beacon:IsA("BasePart") then
			beacon.Transparency = if lit then (if low then BEACON_LOW_TRANSPARENCY else BEACON_LIT_TRANSPARENCY) else 1
			beacon.Color = if low then LOW_COLOR else WARM_COLOR
		end
	end
	for _, light in ipairs(station.lights) do
		if light:IsA("PointLight") then
			light.Enabled = lit
			light.Brightness = if low then LIGHT_BRIGHTNESS_LOW else LIGHT_BRIGHTNESS_LIT
		end
	end
	for _, emitter in ipairs(station.smoke) do
		if emitter:IsA("ParticleEmitter") then
			emitter.Enabled = lit
		end
	end
end

function CampfireService:_applyAttributes(station: any, force: boolean?)
	local roundedFuel = math.floor(station.fuel + 0.5)
	local roundedStruggle = math.floor(station.effectiveStruggle * 100 + 0.5) / 100
	local shieldInt = math.floor(station.stormShield + 0.5)
	local roundedHeat = math.floor(station.heatFactor * 100 + 0.5) / 100
	if
		not force
		and roundedFuel == station.lastPushedFuel
		and station.state == station.lastPushedState
		and roundedStruggle == station.lastPushedStruggle
		and shieldInt == station.lastPushedShield
		and roundedHeat == station.lastPushedHeat
	then
		return
	end
	local stateChanged = station.state ~= station.lastPushedState
	station.lastPushedFuel = roundedFuel
	station.lastPushedState = station.state
	station.lastPushedStruggle = roundedStruggle
	station.lastPushedShield = shieldInt
	station.lastPushedHeat = roundedHeat
	local model = station.model
	model:SetAttribute("StationId", station.id)
	model:SetAttribute("DisplayName", station.displayName)
	model:SetAttribute("Radius", station.radius)
	model:SetAttribute("MaxFuel", station.maxFuel)
	model:SetAttribute("Fuel", roundedFuel)
	model:SetAttribute("Lit", station.lit)
	model:SetAttribute("State", station.state)
	model:SetAttribute("Struggle", roundedStruggle)
	model:SetAttribute("Shield", shieldInt)
	model:SetAttribute("Heat", roundedHeat)
	if stateChanged then
		self:_applyVisuals(station)
	end
end

function CampfireService:Start()
	self:_discover()
	for _, id in ipairs(self._order) do
		local station = self._stations[id]
		station.state = self:_computeState(station)
		self:_applyAttributes(station, true)
		self:_applyVisuals(station)
	end
	self._lastTick = os.clock()
	self._connection = RunService.Heartbeat:Connect(function()
		self:_step()
	end)
end

function CampfireService:_step()
	local now = os.clock()
	local dt = math.min(now - self._lastTick, 5)
	self._lastTick = now
	self._accum += dt
	if self._accum < GameConfig.Weather.BroadcastIntervalSeconds then
		return
	end
	local stepDt = self._accum
	self._accum = 0

	-- Current weather (guarded so isolated tests without WeatherService still burn normally).
	local struggle = 1.0
	local heatWeather = 1.0
	local weatherService = self._services.WeatherService
	if weatherService and weatherService.GetWeather then
		local weather = weatherService:GetWeather()
		if weather then
			struggle = tonumber(weather.fireStruggle) or 1.0
			heatWeather = tonumber(weather.fireHeat) or 1.0
		end
	end

	for _, id in ipairs(self._order) do
		local station = self._stations[id]
		if station.stormShield > 0 then
			station.stormShield = math.max(0, station.stormShield - stepDt)
		end
		local shielded = station.stormShield > 0.001
		station.effectiveStruggle = if station.lit and not shielded then struggle else 1.0
		station.heatFactor = if station.lit and not shielded then heatWeather else 1.0

		if station.lit then
			station.fuel -= stepDt * FireConfig.BurnRatePerSecond * station.effectiveStruggle
			if station.fuel <= 0 then
				station.fuel = 0
				station.lit = false
				station.stormShield = 0
				station.effectiveStruggle = 1.0
				station.heatFactor = 1.0
				station.state = self:_computeState(station)
				self:_applyAttributes(station, true)
				self._notificationRemote:FireAllClients({
					level = "warning",
					text = string.format("انطفأت %s.", station.displayName),
				})
			else
				station.state = self:_computeState(station)
				self:_applyAttributes(station, false)
			end
		else
			station.stormShield = 0
			station.effectiveStruggle = 1.0
			station.heatFactor = 1.0
			self:_applyAttributes(station, false)
		end
	end
end

-- True if the position is inside the warmth radius of at least one lit station.
-- Multiple fires never stack: the result is a boolean (plus the station for heat factor).
function CampfireService:IsPositionWarmed(position: Vector3): (boolean, any?)
	for _, id in ipairs(self._order) do
		local station = self._stations[id]
		if station.lit and (position - station.position).Magnitude <= station.radius then
			return true, station
		end
	end
	return false, nil
end

function CampfireService:GetStation(id: string)
	return self._stations[id]
end

-- Nearest lit station within maxDistance of position (used for cooking proximity).
function CampfireService:GetNearestLitStation(position: Vector3, maxDistance: number)
	local best = nil
	local bestDistance = maxDistance
	for _, id in ipairs(self._order) do
		local station = self._stations[id]
		if station.lit then
			local distance = (position - station.position).Magnitude
			if distance <= bestDistance then
				best = station
				bestDistance = distance
			end
		end
	end
	return best
end

-- Server-validated fire actions:
--   "Light" (2 Wood -> 90 s), "Fuel" (1 Wood -> +45 s), "Stoke" (1 Hardwood -> +60 s fuel
--   and a 60 s Storm Shield). Returns ok, messageForPlayer
function CampfireService:HandleAction(player: any, action: string, targetId: string, ctx: any): (boolean, string?)
	local station = self._stations[targetId]
	if not station then
		return false, "لا توجد نار هنا."
	end

	local distance = (ctx.rootPosition - station.position).Magnitude
	if distance > FireConfig.InteractDistance + FireConfig.DistanceTolerance then
		return false, "اقترب أكثر من النار."
	end

	local inventory = self._services.InventoryService

	if action == "Light" then
		if station.lit then
			return false, "النار مشتعلة بالفعل — أضف خشبًا لتبقى مشتعلة."
		end
		local cost = FireConfig.LightWoodCost
		local removed = inventory:RemoveItem(player, "Wood", cost)
		if not removed then
			return false, string.format("تحتاج إلى %d خشب لإشعال النار.", cost)
		end
		station.fuel = math.min(station.maxFuel, station.fuel + cost * FireConfig.FuelPerWoodSeconds)
		station.lit = true
		station.hasBurned = true
		station.stormShield = 0
		station.state = self:_computeState(station)
		self:_applyAttributes(station, true)
		return true, string.format("تم إشعال %s (وقود %s).", station.displayName, formatClock(station.fuel))
	elseif action == "Fuel" then
		if not station.lit then
			if station.hasBurned then
				return false, "انطفأت النار — أعد إشعالها بـ 2 خشب."
			end
			return false, "أشعل النار أولًا (تحتاج 2 خشب)."
		end
		local perWood = FireConfig.FuelPerWoodSeconds
		if station.fuel > station.maxFuel - perWood then
			return false, string.format("النار ممتلئة بالوقود (%s متبقٍ).", formatClock(station.fuel))
		end
		local amount = FireConfig.RefuelWoodAmount
		local removed = inventory:RemoveItem(player, "Wood", amount)
		if not removed then
			return false, "ليس لديك خشب لتضيفه."
		end
		station.fuel = math.min(station.maxFuel, station.fuel + perWood * amount)
		station.state = self:_computeState(station)
		self:_applyAttributes(station, true)
		return true, string.format("أضفت خشبًا إلى %s (وقود %s).", station.displayName, formatClock(station.fuel))
	elseif action == "Stoke" then
		if not station.lit then
			if station.hasBurned then
				return false, "انطفأت النار — أعد إشعالها بـ 2 خشب أولًا."
			end
			return false, "أشعل النار أولًا (تحتاج 2 خشب)."
		end
		local fuelAdd = FireConfig.HardwoodFuelSeconds
		local shieldAdd = FireConfig.HardwoodShieldSeconds
		local fuelRoom = station.fuel <= station.maxFuel - fuelAdd
		local shieldRoom = station.stormShield <= FireConfig.MaxShieldSeconds - shieldAdd
		if not fuelRoom and not shieldRoom then
			return false, string.format("%s ممتلئة بالوقود والدرع.", station.displayName)
		end
		local removed = inventory:RemoveItem(player, "Hardwood", 1)
		if not removed then
			return false, "ليس لديك خشب صلب لتقوية النار."
		end
		station.fuel = math.min(station.maxFuel, station.fuel + fuelAdd)
		station.stormShield = math.min(FireConfig.MaxShieldSeconds, station.stormShield + shieldAdd)
		station.state = self:_computeState(station)
		self:_applyAttributes(station, true)
		return true, string.format(
			"قوّيت %s بالخشب الصلب: +%d ثانية وقود، ودرع عاصفة %s.",
			station.displayName,
			fuelAdd,
			formatClock(station.stormShield)
		)
	end

	return false, "هذا الإجراء غير متاح لهذه النار."
end

return CampfireService
