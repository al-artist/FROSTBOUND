-- DTESelfTest.luau — FROSTBOUND Dynamic Threat Engine + Adaptive Survival harness.
-- Run in a Server playtest context: print(require(game:GetService("ServerScriptService").Tests.DTESelfTest))
-- Yields ~10 s. Covers: wave timeline (Calm/Tension/Storm/Recovery), escalation + caps, wind
-- rotation, Snap Freeze scheduling/window/values/chance, exposed vs sheltered warmth loss,
-- grace period, Cold Levels 1/2/3 (no damage before Hypothermia, damage at 0), stamina-hunger
-- link, sprint/WalkSpeed/exhaustion, chilled interaction speed on gather/cook/fish, shelter
-- raycast (upwind wall + overhead roof), storm fire struggle, Hardwood Stoke/shield/heat,
-- and sprint intent validation.

local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local S = ServerScriptService.Services
local WeatherService = require(S.WeatherService)
local InventoryService = require(S.InventoryService)
local CampfireService = require(S.CampfireService)
local ResourceService = require(S.ResourceService)
local SurvivalService = require(S.SurvivalService)
local CraftService = require(S.CraftService)
local FishingService = require(S.FishingService)
local InteractionService = require(S.InteractionService)

local out = {}
local passCount, failCount = 0, 0
local function check(name, cond, details)
	if cond then
		passCount += 1
		table.insert(out, "PASS  " .. name)
	else
		failCount += 1
		table.insert(out, "FAIL  " .. name .. (details and ("  -> " .. tostring(details)) or ""))
	end
end
local function approx(a, b, tol)
	return math.abs(a - b) <= (tol or 0.011)
end
local function contains(text, part)
	return typeof(text) == "string" and string.find(text, part, 1, true) ~= nil
end

local function makeSignal()
	return { Connect = function(_, fn) return { Disconnect = function() end, fn = fn } end }
end
local function makeMock(name, x, y, z)
	local root = { Position = Vector3.new(x, y, z), AssemblyLinearVelocity = Vector3.zero }
	local humanoid = { Health = 100, MaxHealth = 100, MoveDirection = Vector3.zero, WalkSpeed = 16 }
	humanoid.IsA = function(_, c) return c == "Humanoid" end
	local character = {}
	function character:FindFirstChildOfClass(c) if c == "Humanoid" then return humanoid end return nil end
	function character:FindFirstChild(n) if n == "HumanoidRootPart" then return root end return nil end
	function character:WaitForChild(n) if n == "Humanoid" then return humanoid end return nil end
	return { Name = name, Character = character, CharacterAdded = makeSignal(), _root = root, _humanoid = humanoid }
end
local function move(mock, x, y, z)
	mock._root.Position = Vector3.new(x, y, z)
end

-- Synthetic fixtures (live folders are renamed temporarily and restored at the end) --------
local liveNames = { "FireStations", "ResourceNodes", "Trees", "Workbenches", "FishingSpots" }
local liveFolders = {}
local testFolders = {}

local function newFolder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = Workspace
	testFolders[name] = f
	return f
end
local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		if k ~= "Parent" then p[k] = v end
	end
	if props.Parent then p.Parent = props.Parent end
	return p
end
local function addPrompt(parentPart, action, targetId)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Parent = parentPart
	prompt:SetAttribute("Action", action)
	prompt:SetAttribute("TargetId", targetId)
	return prompt
end

local function buildFixtures()
	local fireFolder = newFolder("FireStations")
	local fm = Instance.new("Model"); fm.Name = "test_fire_a"; fm.Parent = fireFolder
	local fa = part{Name="Anchor", Parent=fm, Size=Vector3.new(2, 2, 2), CFrame=CFrame.new(0, 1, 2), Transparency=1}
	fm.PrimaryPart = fa
	fm:SetAttribute("StationId", "test_fire_a"); fm:SetAttribute("DisplayName", "Test Fire"); fm:SetAttribute("MaxFuel", 180); fm:SetAttribute("Radius", 20)

	local nodeFolder = newFolder("ResourceNodes")
	local nm = Instance.new("Model"); nm.Name = "test_node_wood"; nm.Parent = nodeFolder
	local ip = part{Name="InteractPart", Parent=nm, Size=Vector3.new(6, 3.4, 6), CFrame=CFrame.new(-14, 1.7, 21), Transparency=1}
	addPrompt(ip, "Gather", "test_node_wood")
	nm.PrimaryPart = ip
	nm:SetAttribute("NodeId", "test_node_wood"); nm:SetAttribute("ItemId", "Wood"); nm:SetAttribute("DisplayName", "wood pile")
	nm:SetAttribute("MaxUses", 4); nm:SetAttribute("RespawnSeconds", 45); nm:SetAttribute("RemainingUses", 4); nm:SetAttribute("Depleted", false)

	local benchFolder = newFolder("Workbenches")
	local bm = Instance.new("Model"); bm.Name = "test_bench"; bm.Parent = benchFolder
	local bi = part{Name="InteractPart", Parent=bm, Size=Vector3.new(8, 5, 5), CFrame=CFrame.new(0, 3, 24), Transparency=1}
	bm.PrimaryPart = bi; bm:SetAttribute("WorkbenchId", "test_bench")

	local fishFolder = newFolder("FishingSpots")
	local sm = Instance.new("Model"); sm.Name = "test_spot_a"; sm.Parent = fishFolder
	local si = part{Name="InteractPart", Parent=sm, Size=Vector3.new(3, 2, 3), CFrame=CFrame.new(50, 1.3, 50), Transparency=1}
	addPrompt(si, "Fish", "test_spot_a")
	sm.PrimaryPart = si; sm:SetAttribute("SpotId", "test_spot_a"); sm:SetAttribute("Busy", false)
end

local function run()
	local W = GameConfig.Weather
	local Snap = W.SnapFreeze
	local Shelter = W.Shelter
	local weather = WeatherService.new({})
	local function weatherAt(seconds)
		weather._elapsed = seconds
		weather._weather = nil
		return weather:_buildWeather()
	end

	-- 1. Timeline / cycles ----------------------------------------------------------------
	check("cycle length = 540 s (180 calm + 90 tension + 150 storm + 120 recovery)", WeatherService.CycleDuration == 540, tostring(WeatherService.CycleDuration))
	local function tl(seconds)
		return WeatherService.ResolveTimeline(seconds)
	end
	local a = tl(10)
	check("0-180 s is Calm (cycle 1, phase 1/4)", a.cycleIndex == 1 and a.phaseId == "Calm" and a.phaseIndex == 1 and a.phaseCount == 4 and approx(a.phaseRemaining, 170) and a.nextPhaseId == "Tension")
	local b = tl(180)
	check("180 s enters Tension (phase 2/4)", b.phaseId == "Tension" and b.phaseIndex == 2 and b.nextPhaseId == "Storm")
	local c = tl(270)
	check("270 s enters Storm (phase 3/4)", c.phaseId == "Storm" and c.phaseIndex == 3 and c.nextPhaseId == "Recovery")
	local d = tl(420)
	check("420 s enters Recovery (phase 4/4) and next is cycle 2 Calm", d.phaseId == "Recovery" and d.phaseIndex == 4 and d.nextPhaseId == "Calm" and d.nextCycleIndex == 2)
	local e = tl(540)
	check("540 s starts cycle 2 at Calm", e.cycleIndex == 2 and e.phaseId == "Calm")
	check("1080 s starts cycle 3 at Calm", tl(1080).cycleIndex == 3)

	-- 2. Phase values, escalation, caps ------------------------------------------------------
	weather._snapCycle = 0
	local calm = weatherAt(10)
	check("Calm: 0°C, base 0.16, no wind chill, fire struggle 1 / heat 100%",
		calm.phaseId == "Calm" and calm.ambient == 0 and approx(calm.baseLoss, 0.16, 1e-6) and approx(calm.windChill, 0, 1e-6) and approx(calm.exposedLoss, 0.16, 1e-6) and approx(calm.fireStruggle, 1, 1e-6) and approx(calm.fireHeat, 1, 1e-6) and calm.isStorm == false and calm.warningKind == nil)
	local tension = weatherAt(200)
	check("Tension (cycle 1): -12°C, base 0.20, wind chill 0.45 -> exposed 0.29 / sheltered 0.227",
		tension.phaseId == "Tension" and tension.ambient == -12 and approx(tension.baseLoss, 0.20, 1e-6) and approx(tension.windChill, 0.45, 1e-6) and approx(tension.exposedLoss, 0.29, 0.0001) and approx(tension.shelteredLoss, 0.227, 0.0001),
		string.format("exp=%.4f shl=%.4f", tension.exposedLoss, tension.shelteredLoss))
	check("Tension: fire struggle 1.15, fire heat 92%, next is Storm (-30°C)", approx(tension.fireStruggle, 1.15, 1e-6) and approx(tension.fireHeat, 0.92, 1e-6) and tension.nextPhaseId == "Storm" and tension.nextAmbient == -30 and tension.nextIsStorm == true)
	check("Tension with 70 s left: no warning yet", tension.warning == false and tension.warningKind == nil)
	local warn = weatherAt(265)
	check("Tension with 5 s left: Blizzard warning (warningKind storm)", warn.warning == true and warn.warningKind == "storm")
	local storm = weatherAt(300)
	check("Blizzard (cycle 1): -30°C, base 0.25, wind chill 1.5 -> exposed 0.625 / sheltered 0.3625",
		storm.phaseId == "Storm" and storm.isStorm == true and storm.ambient == -30 and approx(storm.baseLoss, 0.25, 1e-6) and approx(storm.windChill, 1.5, 1e-6) and approx(storm.exposedLoss, 0.625, 0.0001) and approx(storm.shelteredLoss, 0.3625, 0.0001),
		string.format("exp=%.4f shl=%.4f", storm.exposedLoss, storm.shelteredLoss))
	check("Blizzard: fire struggle 1.6, fire heat 78%, next is Recovery (-8°C)", approx(storm.fireStruggle, 1.6, 1e-6) and approx(storm.fireHeat, 0.78, 1e-6) and storm.nextPhaseId == "Recovery" and storm.nextAmbient == -8)
	local recovery = weatherAt(450)
	check("Recovery: -8°C, base 0.18, wind chill 0.15, fire normal; next is cycle 2 Calm (-7°C)",
		recovery.phaseId == "Recovery" and recovery.ambient == -8 and approx(recovery.exposedLoss, 0.18 * 1.15, 0.0001) and approx(recovery.fireStruggle, 1, 1e-6) and recovery.nextPhaseId == "Calm" and recovery.nextAmbient == -7)
	local storm2 = weatherAt(300 + 540)
	check("Cycle 2 Blizzard escalates: -37°C, base 0.28, wind 1.75, struggle 1.75, exposed 0.77",
		storm2.cycleIndex == 2 and storm2.ambient == -37 and approx(storm2.baseLoss, 0.28, 1e-4) and approx(storm2.windChill, 1.75, 1e-4) and approx(storm2.fireStruggle, 1.75, 1e-4) and approx(storm2.exposedLoss, 0.77, 0.0005),
		string.format("amb=%d base=%.4f wind=%.3f strug=%.3f exp=%.4f", storm2.ambient, storm2.baseLoss, storm2.windChill, storm2.fireStruggle, storm2.exposedLoss))
	local storm3 = weatherAt(300 + 1080)
	check("Cycle 3 Blizzard escalates: -44°C, base 0.3136, wind 2.0, struggle 1.9",
		storm3.cycleIndex == 3 and storm3.ambient == -44 and approx(storm3.baseLoss, 0.3136, 1e-4) and approx(storm3.windChill, 2.0, 1e-4) and approx(storm3.fireStruggle, 1.9, 1e-4),
		string.format("amb=%d base=%.4f wind=%.3f strug=%.3f", storm3.ambient, storm3.baseLoss, storm3.windChill, storm3.fireStruggle))
	local stormCap = weatherAt(300 + 540 * 29)
	check("Escalation caps hold at cycle 30: ambient -70, base 0.80, wind 3.0, struggle 2.6",
		stormCap.cycleIndex == 30 and stormCap.ambient == -70 and approx(stormCap.baseLoss, 0.80, 1e-6) and approx(stormCap.windChill, 3.0, 1e-6) and approx(stormCap.fireStruggle, 2.6, 1e-6),
		string.format("amb=%d base=%.3f wind=%.3f strug=%.3f", stormCap.ambient, stormCap.baseLoss, stormCap.windChill, stormCap.fireStruggle))
	local calm2 = weatherAt(10 + 540)
	local dot = calm.windDirection:Dot(calm2.windDirection)
	check("wind direction is unit length and rotates 22° per cycle", approx(calm.windDirection.Magnitude, 1, 0.001) and approx(dot, math.cos(math.rad(22)), 0.002), string.format("dot=%.4f", dot))

	-- 3. Snap Freeze ----------------------------------------------------------------------------
	local trigger = 180 + 90 + Snap.TriggerOffsetSeconds -- 285
	weather._snapRolledCycle = 1
	weather._snapCycle = 1
	weather._snapStartWithin = trigger
	weather._snapEndWithin = trigger + Snap.DurationSeconds
	local preStorm = weatherAt(270)
	check("no snap freeze at Blizzard start (15 s trigger offset)", preStorm.isSnapFreeze == false and preStorm.warningKind == nil and preStorm.label == "عاصفة ثلجية")
	local snapSoon = weatherAt(trigger - 5)
	check("Snap Freeze warning 5 s before it hits (warningKind snap, snapStartsIn 5)", snapSoon.warning == true and snapSoon.warningKind == "snap" and approx(snapSoon.snapStartsIn, 5, 0.001), string.format("kind=%s eta=%.2f", tostring(snapSoon.warningKind), snapSoon.snapStartsIn))
	local snap = weatherAt(trigger + 5)
	check("Snap Freeze active: label, -44°C ambient, wind chill 2.4, exposed 1.105 / sheltered 0.559",
		snap.isSnapFreeze == true and snap.label == "تجمّد مفاجئ" and snap.warningKind == "snap_active" and snap.ambient == -44 and approx(snap.windChill, 2.4, 1e-4) and approx(snap.baseLoss, 0.325, 1e-4) and approx(snap.exposedLoss, 1.105, 0.0005) and approx(snap.shelteredLoss, 0.559, 0.0005),
		string.format("amb=%d wind=%.3f base=%.4f exp=%.4f shl=%.4f", snap.ambient, snap.windChill, snap.baseLoss, snap.exposedLoss, snap.shelteredLoss))
	check("Snap Freeze intensifies fires: struggle 2.16, heat 60%", approx(snap.fireStruggle, 2.16, 1e-4) and approx(snap.fireHeat, 0.6, 1e-6), string.format("strug=%.3f heat=%.2f", snap.fireStruggle, snap.fireHeat))
	local postSnap = weatherAt(trigger + Snap.DurationSeconds + 3)
	check("Snap Freeze ends after 70 s (back to Blizzard values)", postSnap.isSnapFreeze == false and postSnap.label == "عاصفة ثلجية" and approx(postSnap.fireStruggle, 1.6, 1e-4) and approx(postSnap.windChill, 1.5, 1e-4) and postSnap.warningKind == nil)
	-- Probability over 20000 cycles with a seeded RNG
	weather._rng = Random.new(42)
	local hits = 0
	for cycle = 1, 20000 do
		weather._snapRolledCycle = cycle - 1
		weather._snapCycle = 0
		weather:_ensureSnapRolled(cycle)
		if weather._snapCycle == cycle then
			hits += 1
		end
	end
	local hitRate = hits / 20000
	check("Snap Freeze chance is ~20% per cycle (seeded 20000 rolls)", hitRate > 0.185 and hitRate < 0.215 and weather._snapStartWithin == trigger and weather._snapEndWithin == trigger + Snap.DurationSeconds, string.format("rate=%.4f", hitRate))
	weather._snapCycle = 0
	weather._snapRolledCycle = 100

	-- Survival stack (isolated) --------------------------------------------------------------
	local services = {}
	local inventory = InventoryService.new(services); services.InventoryService = inventory
	local campfire = CampfireService.new(services); services.CampfireService = campfire
	campfire:_discover()
	local station = campfire:GetStation("test_fire_a")
	station.state = campfire:_computeState(station)
	campfire:_applyAttributes(station, true)
	local survival = SurvivalService.new(services); services.SurvivalService = survival
	local interaction = InteractionService.new(services); services.InteractionService = interaction
	local craft = CraftService.new(services); services.CraftService = craft
	craft:Start()
	local fishing = FishingService.new(services); services.FishingService = fishing
	fishing:_discover()
	local resource = ResourceService.new(services); services.ResourceService = resource
	resource:_discover()
	services.WeatherService = weather

	local function register(mk)
		inventory:_register(mk)
		survival:_register(mk)
		interaction:_register(mk)
		return mk
	end
	local function resetBucket(mk)
		interaction._buckets[mk] = {
			tokens = GameConfig.Interaction.RateLimitCapacity,
			lastRefill = os.clock(),
			lastNotifyAt = 0,
			lastNotifyText = "",
			lastNotifyKey = "",
		}
	end
	local function sim(mk, dt, stage)
		survival:_simulate(mk, survival:GetState(mk), dt, stage or weatherAt(10), mk._root, mk._humanoid)
	end

	local SIM = register(makeMock("Sim", 400, 4, 400))
	local st = survival:GetState(SIM)
	move(SIM, 400, 4, 400)
	survival._shelterOverride = false

	-- 4. Exposed vs sheltered warmth loss -----------------------------------------------------
	weatherAt(300) -- Blizzard (no snap)
	st.warmth = 100; st.hunger = 80; st.health = 100; st.alive = true; st.coldLevel = 0; st.stamina = 100; st.exhausted = false; st.sprintWanted = false
	sim(SIM, 1, weatherAt(300))
	check("Blizzard exposed: warmth -0.625/s, sheltered=false", approx(st.warmth, 99.375, 0.001) and approx(st.warmthRate, -0.625, 0.001) and st.sheltered == false, string.format("warmth=%.4f rate=%.4f", st.warmth, st.warmthRate))
	survival._shelterOverride = true
	st.warmth = 100
	sim(SIM, 1, weatherAt(300))
	check("Blizzard sheltered: wind chill cut to 30% -> -0.3625/s, sheltered=true", st.sheltered == true and approx(st.warmth, 99.6375, 0.001) and approx(st.warmthRate, -0.3625, 0.001), string.format("warmth=%.4f rate=%.4f", st.warmth, st.warmthRate))
	survival._shelterOverride = false

	-- 5. Grace period --------------------------------------------------------------------------
	st.health = 10; st.warmth = 100; st.hunger = 80
	sim(SIM, 1, weatherAt(10))
	check("grace period: warmth loss halved while health < 15 (calm -0.08/s)", approx(st.warmth, 99.92, 0.001) and approx(st.warmthRate, -0.08, 0.001) and st.healthRate == 0, string.format("warmth=%.4f rate=%.4f", st.warmth, st.warmthRate))
	st.health = 100

	-- 6. Cold levels: no health drain at levels 1-2; Hypothermia drains at warmth 0 ---------------
	st.warmth = 60
	sim(SIM, 1, { baseLoss = 14.6, windChill = 0 }) -- cross Chilled threshold with a large step (60 -> 45.4)
	check("Cold Level 1 (Chilled, warmth <= 50): no health drain, interaction speed 0.8",
		st.coldLevel == 1 and st.health == 100 and st.healthRate == 0 and survival:GetInteractionSpeed(SIM) == 0.8, string.format("lvl=%d warmth=%.2f health=%.2f rate=%.2f", st.coldLevel, st.warmth, st.health, st.healthRate))
	st.warmth = 21.5
	sim(SIM, 1, { baseLoss = 0.16, windChill = 0 }) -- 21.5 -> 21.34 still level 1; force lower
	st.warmth = 20.3
	sim(SIM, 1, { baseLoss = 0.16, windChill = 0 }) -- 20.3 -> 20.14 still level 1
	st.warmth = 20.1
	sim(SIM, 1, { baseLoss = 0.16, windChill = 0 }) -- 20.1 -> 19.94 -> level 2
	check("Cold Level 2 (Freezing, warmth <= 20): still no health drain, interaction speed 0.8",
		st.coldLevel == 2 and st.health == 100 and st.healthRate == 0 and survival:GetInteractionSpeed(SIM) == 0.8 and approx(st.warmth, 19.94, 0.001), string.format("lvl=%d warmth=%.3f health=%.2f", st.coldLevel, st.warmth, st.health))
	st.warmth = 0.1; st.health = 100
	sim(SIM, 1, weatherAt(10))
	check("Cold Level 3 (Hypothermia, warmth 0): health drains 1.5/s", st.coldLevel == 3 and st.warmth == 0 and approx(st.health, 98.5, 0.001) and st.healthRate == -1.5, string.format("lvl=%d warmth=%.3f health=%.3f rate=%.2f", st.coldLevel, st.warmth, st.health, st.healthRate))
	st.warmth = 0; st.hunger = 0; st.health = 50
	sim(SIM, 1, weatherAt(10))
	check("Hypothermia + starvation stack: health drains 2.5/s, hunger clamps at 0", st.hunger == 0 and approx(st.health, 47.5, 0.001) and st.healthRate == -2.5, string.format("health=%.3f rate=%.2f", st.health, st.healthRate))

	-- 7. Stamina-Survival link + sprint ----------------------------------------------------------
	st.hunger = 100; st.warmth = 80; st.health = 100; st.stamina = 100; st.exhausted = false; st.coldLevel = 0; st.sprintWanted = false
	SIM._humanoid.MoveDirection = Vector3.zero
	sim(SIM, 1, weatherAt(10))
	check("hunger ~100 -> max stamina ~100 (99.94 after 1 s idle hunger drain)", approx(st.maxStamina, 99.94, 0.001), tostring(st.maxStamina))
	st.hunger = 50; st.stamina = 0; st.health = 100
	sim(SIM, 1, weatherAt(10))
	check("hunger ~50 -> max stamina ~70 (69.94), regenerates 8/s", approx(st.maxStamina, 69.94, 0.001) and approx(st.stamina, 8, 0.001), string.format("max=%.2f stamina=%.2f", st.maxStamina, st.stamina))
	st.hunger = 0; st.stamina = 100; st.health = 100
	sim(SIM, 1, weatherAt(10))
	check("hunger 0 (hungry player) caps max stamina at 40", approx(st.maxStamina, 40, 0.001) and st.stamina <= 40.001, string.format("max=%.2f stamina=%.2f", st.maxStamina, st.stamina))
	-- sprint
	st.hunger = 100; st.warmth = 80; st.health = 100; st.stamina = 100; st.exhausted = false; st.coldLevel = 0; st.sprintWanted = true
	SIM._humanoid.MoveDirection = Vector3.new(0, 0, -1)
	sim(SIM, 1, weatherAt(10))
	check("sprinting: stamina -12/s (87.91 after max cap of 99.91), WalkSpeed 22", st.sprinting == true and approx(st.stamina, 87.91, 0.001) and SIM._humanoid.WalkSpeed == 22, string.format("sprint=%s stamina=%.2f speed=%s", tostring(st.sprinting), st.stamina, tostring(SIM._humanoid.WalkSpeed)))
	st.warmth = 15; st.sprintWanted = true
	sim(SIM, 1, weatherAt(10))
	check("Freezing locks sprint: sprinting=false, intent cleared, WalkSpeed 16", st.coldLevel == 2 and st.sprinting == false and st.sprintWanted == false and SIM._humanoid.WalkSpeed == 16, string.format("lvl=%d sprint=%s wanted=%s speed=%s", st.coldLevel, tostring(st.sprinting), tostring(st.sprintWanted), tostring(SIM._humanoid.WalkSpeed)))
	-- exhaustion lockout
	st.warmth = 80; st.hunger = 100; st.stamina = 6; st.sprintWanted = true; st.exhausted = false; st.coldLevel = 0; st.health = 100
	sim(SIM, 1, weatherAt(10))
	check("hitting 0 stamina stops sprint and sets exhausted", st.exhausted == true and st.sprinting == false and SIM._humanoid.WalkSpeed == 16, string.format("exhausted=%s stamina=%.2f", tostring(st.exhausted), st.stamina))
	st.sprintWanted = true
	sim(SIM, 1, weatherAt(10))
	check("exhausted player cannot sprint while recovering", st.sprinting == false and st.exhausted == true and approx(st.stamina, 8, 0.001), string.format("stamina=%.2f", st.stamina))
	st.sprintWanted = false
	sim(SIM, 2, weatherAt(10))
	check("exhaustion clears once stamina reaches 20", st.exhausted == false, string.format("stamina=%.2f", st.stamina))
	SIM._humanoid.MoveDirection = Vector3.zero
	st.warmth = 80
	check("warm player interaction speed is 1.0", survival:GetInteractionSpeed(SIM) == 1)
	-- sprint intent handler (RequestSprint path)
	resetBucket(SIM)
	local okS0 = interaction:HandleSprintRequest(SIM, "on")
	check("non-boolean sprint intent is rejected", okS0 == false)
	resetBucket(SIM)
	local okS1 = interaction:HandleSprintRequest(SIM, true)
	check("sprint intent accepted when warm and rested", okS1 == true and st.sprintWanted == true)
	local okS2 = interaction:HandleSprintRequest(SIM, false)
	check("sprint intent released", okS2 == true and st.sprintWanted == false)
	st.warmth = 15; st.coldLevel = 2
	resetBucket(SIM)
	local okS3, msgS3 = interaction:HandleSprintRequest(SIM, true)
	check("sprint intent refused while Freezing", okS3 == false and contains(msgS3, "لا يمكنك الركض وأنت تتجمّد") and st.sprintWanted == false, msgS3)
	st.warmth = 80; st.coldLevel = 0

	-- 8. Shelter raycast (real parts) ------------------------------------------------------------
	survival._shelterOverride = nil
	weatherAt(300) -- cycle 1 Blizzard wind direction
	local wind = weatherAt(300).windDirection
	local upwind = Vector3.new(-wind.X, 0, -wind.Z).Unit
	local actorFolder = Instance.new("Folder"); actorFolder.Name = "TestActorDTE"; actorFolder.Parent = Workspace
	local fakeRoot = Instance.new("Part")
	fakeRoot.Name = "FakeRoot"; fakeRoot.Anchored = true; fakeRoot.CanCollide = false; fakeRoot.Transparency = 1; fakeRoot.Size = Vector3.new(1, 1, 1)
	fakeRoot.CFrame = CFrame.new(-200, 10, 100); fakeRoot.Parent = actorFolder
	check("shelter raycast: open ground is exposed", survival:_checkShelter(fakeRoot) == false)
	local wallPos = Vector3.new(-200, 10, 100) + upwind * 10
	local wall = part{Name="TestShelterWall", Parent=Workspace, Size=Vector3.new(12, 16, 12), CFrame=CFrame.new(wallPos), CanCollide=false}
	check("shelter raycast: a wall 10 studs upwind counts as cover", survival:_checkShelter(fakeRoot) == true)
	local downwindPos = Vector3.new(-200, 10, 100) - upwind * 12 -- put the player on the other side? wall must be UPWIND, so a wall at the player's downwind side should not cover
	wall.CFrame = CFrame.new(Vector3.new(-200, 10, 100) - upwind * 10)
	check("shelter raycast: a wall on the downwind side does not shelter", survival:_checkShelter(fakeRoot) == false)
	wall:Destroy()
	-- overhead roof
	fakeRoot.CFrame = CFrame.new(300, 10, 100)
	local roof = part{Name="TestShelterRoof", Parent=Workspace, Size=Vector3.new(12, 1, 12), CFrame=CFrame.new(300, 20, 100), CanCollide=false}
	check("shelter raycast: a roof overhead counts as cover", survival:_checkShelter(fakeRoot) == true)
	roof:Destroy()
	check("shelter raycast: removing the roof removes cover", survival:_checkShelter(fakeRoot) == false)
	fakeRoot:Destroy()
	actorFolder:Destroy()

	-- 9. Chilled interaction speed on gather / cooking / fishing ---------------------------------
	survival._shelterOverride = false
	weatherAt(10) -- calm for these isolated timing checks
	local lighter = register(makeMock("Lighter", 0, 4, 8))
	inventory:AddItem(lighter, "Wood", 2)
	resetBucket(lighter)
	local litOk = interaction:HandleRequest(lighter, "Light", "test_fire_a")
	check("campfire lit for interaction-speed tests", litOk == true and station.lit == true and approx(station.fuel, 90, 0.5))

	local gatherer = register(makeMock("ChilledGatherer", -11, 4, 21))
	survival:GetState(gatherer).warmth = 40 -- Chilled
	check("chilled gatherer interaction speed is 0.8", survival:GetInteractionSpeed(gatherer) == 0.8)
	resetBucket(gatherer)
	local g1 = interaction:HandleRequest(gatherer, "Gather", "test_node_wood")
	task.wait(0.95) -- Rusty Axe cooldown 0.9 s * (1 / 0.8) = 1.125 s when chilled
	local g2, g2msg = interaction:HandleRequest(gatherer, "Gather", "test_node_wood")
	task.wait(0.3)
	local g3 = interaction:HandleRequest(gatherer, "Gather", "test_node_wood")
	check("Chilled gathering: cooldown stretched to 1.125 s (rejected at 0.95 s, accepted at 1.25 s)",
		g1 == true and g2 == false and contains(g2msg, "لحظة") and g3 == true and inventory:GetCount(gatherer, "Wood") == 2, tostring(g2msg))

	local chef = register(makeMock("ChilledChef", 0, 4, 8))
	survival:GetState(chef).warmth = 40
	inventory:AddItem(chef, "RawRabbitMeat", 1)
	resetBucket(chef)
	local c1 = interaction:HandleCraftRequest(chef, "cooked_rabbit")
	local job = craft:GetClientState(chef)
	check("Chilled cooking duration is 3.0 / 0.8 = 3.75 s", c1 == true and job ~= nil and approx(job.duration, 3.75, 0.001), job and string.format("%.3f", job.duration) or "no job")
	task.wait(3.25)
	check("Chilled cooking is not done after 3.25 s", inventory:GetCount(chef, "CookedMeat") == 0 and craft:GetClientState(chef) ~= nil)
	task.wait(0.75)
	check("Chilled cooking completes after ~3.75 s", inventory:GetCount(chef, "CookedMeat") == 1 and craft:GetClientState(chef) == nil)

	local angler = register(makeMock("ChilledAngler", 50, 4, 48.2))
	survival:GetState(angler).warmth = 40
	inventory:AddItem(angler, "FishingRod", 1)
	resetBucket(angler)
	interaction:HandleEquipRequest(angler, "FishingRod", nil)
	local spotA = fishing:GetSpot("test_spot_a")
	fishing._rng = { NextNumber = function() return 0.01 end }
	resetBucket(angler)
	local castStart = os.clock()
	local f1 = interaction:HandleRequest(angler, "Fish", "test_spot_a")
	local castLen = spotA.busyUntil - castStart
	check("Chilled fishing cast duration is 2.6 / 0.8 = 3.25 s", f1 == true and castLen > 3.1 and castLen < 3.45, string.format("%.3f", castLen))
	task.wait(2.9)
	local midBusy = spotA.busy == true and inventory:GetCount(angler, "RawFish") == 0
	task.wait(0.7)
	check("Chilled fishing completes after ~3.25 s (still busy at 2.9 s)", midBusy and inventory:GetCount(angler, "RawFish") == 2 and spotA.busy == false, string.format("fish=%d", inventory:GetCount(angler, "RawFish")))

	-- 10. Fire storm struggle, Hardwood Stoke and Storm Shield ------------------------------------
	weather._snapCycle = 0
	weather._snapRolledCycle = 100
	local stoker = register(makeMock("Stoker", 0, 4, 8))
	local function burn5()
		campfire._lastTick = os.clock() - 5.005
		campfire._accum = 0
		campfire:_step()
	end
	station.lit = true; station.hasBurned = true; station.fuel = 90; station.stormShield = 0; station.stormShield = 0; station.effectiveStruggle = 1; station.heatFactor = 1
	station.state = campfire:_computeState(station)
	campfire:_applyAttributes(station, true)
	weatherAt(10) -- Calm
	burn5()
	check("Calm burn: 5 s burns exactly 5 fuel, struggle 1, heat 1", approx(station.fuel, 85, 0.05) and approx(station.effectiveStruggle, 1, 1e-6) and approx(station.heatFactor, 1, 1e-6) and approx(station.model:GetAttribute("Struggle"), 1, 0.001) and station.model:GetAttribute("Shield") == 0,
		string.format("fuel=%.2f strug=%.2f heat=%.2f", station.fuel, station.effectiveStruggle, station.heatFactor))
	weatherAt(300) -- Blizzard
	burn5()
	check("Blizzard burn: 5 s burns 8 fuel (struggle 1.6), heat factor 0.78, attributes mirrored",
		approx(station.fuel, 77, 0.1) and approx(station.effectiveStruggle, 1.6, 1e-4) and approx(station.heatFactor, 0.78, 1e-4) and approx(station.model:GetAttribute("Struggle"), 1.6, 0.001) and approx(station.model:GetAttribute("Heat"), 0.78, 0.001),
		string.format("fuel=%.2f strug=%.2f heat=%.2f", station.fuel, station.effectiveStruggle, station.heatFactor))
	-- warmth from a struggling fire is reduced (3 * 0.78 = 2.34/s)
	local bather = register(makeMock("Bather", 0, 4, 8))
	local stB = survival:GetState(bather)
	stB.warmth = 50; stB.hunger = 80; stB.health = 100; stB.stamina = 100
	survival._shelterOverride = true -- irrelevant at the fire
	sim(bather, 1, weatherAt(300))
	check("Blizzard fire gives reduced heat: +2.34/s instead of +3.0/s", stB.warming == true and approx(stB.warmth, 52.34, 0.001) and approx(stB.warmthRate, 2.34, 0.001), string.format("warmth=%.3f rate=%.3f", stB.warmth, stB.warmthRate))
	survival._shelterOverride = false
	-- Stoke without Hardwood
	resetBucket(stoker)
	local st0, st0msg = interaction:HandleRequest(stoker, "Stoke", "test_fire_a")
	check("Stoke without Hardwood is rejected without changing the fire", st0 == false and contains(st0msg, "ليس لديك خشب صلب") and approx(station.fuel, 77, 0.1) and station.stormShield == 0, st0msg)
	-- Stoke with Hardwood
	inventory:AddItem(stoker, "Hardwood", 2)
	resetBucket(stoker)
	local st1, st1msg = interaction:HandleRequest(stoker, "Stoke", "test_fire_a")
	check("Stoke with Hardwood: +60 s fuel, 60 s storm shield, 1 Hardwood consumed",
		st1 == true and contains(st1msg, "+60 ثانية وقود") and approx(station.fuel, 137, 0.1) and approx(station.stormShield, 60, 0.01) and inventory:GetCount(stoker, "Hardwood") == 1,
		string.format("%s fuel=%.2f shield=%.2f", tostring(st1msg), station.fuel, station.stormShield))
	burn5()
	check("Shielded fire ignores the Blizzard: burns 5 s in 5 s, full heat, shield ticks down",
		approx(station.fuel, 132, 0.15) and approx(station.effectiveStruggle, 1, 1e-6) and approx(station.heatFactor, 1, 1e-6) and approx(station.stormShield, 55, 0.05) and station.model:GetAttribute("Shield") == 55 and approx(station.model:GetAttribute("Struggle"), 1, 0.001),
		string.format("fuel=%.2f shield=%.2f strug=%.2f", station.fuel, station.stormShield, station.effectiveStruggle))
	stB.warmth = 50
	sim(bather, 1, weatherAt(300))
	check("Shielded fire in a Blizzard gives full +3.0/s warmth", approx(stB.warmth, 53, 0.001) and approx(stB.warmthRate, 3, 0.001), string.format("warmth=%.3f rate=%.3f", stB.warmth, stB.warmthRate))
	-- Shield expiry returns the fire to storm struggle
	station.stormShield = 0.5
	burn5()
	check("after the shield expires the fire struggles again (5 s burn 8 fuel, heat 0.78)",
		approx(station.fuel, 124, 0.2) and approx(station.effectiveStruggle, 1.6, 1e-4) and approx(station.heatFactor, 0.78, 1e-4) and station.stormShield == 0 and station.model:GetAttribute("Shield") == 0,
		string.format("fuel=%.2f strug=%.2f heat=%.2f", station.fuel, station.effectiveStruggle, station.heatFactor))
	-- Snap Freeze fire
	weather._snapRolledCycle = 1; weather._snapCycle = 1
	weather._snapStartWithin = trigger; weather._snapEndWithin = trigger + Snap.DurationSeconds
	weatherAt(trigger + 5) -- Snap Freeze active
	burn5()
	check("Snap Freeze burn: struggle 2.16, 5 s burns 10.8 fuel, heat 60%",
		approx(station.fuel, 113.2, 0.3) and approx(station.effectiveStruggle, 2.16, 1e-3) and approx(station.heatFactor, 0.6, 1e-4) and approx(station.model:GetAttribute("Struggle"), 2.16, 0.01) and approx(station.model:GetAttribute("Heat"), 0.6, 0.001),
		string.format("fuel=%.2f strug=%.3f heat=%.2f", station.fuel, station.effectiveStruggle, station.heatFactor))
	stB.warmth = 50
	sim(bather, 1, weatherAt(trigger + 5))
	check("Snap Freeze fire without shield gives only +1.8/s warmth", approx(stB.warmth, 51.8, 0.001) and approx(stB.warmthRate, 1.8, 0.001), string.format("warmth=%.3f rate=%.3f", stB.warmth, stB.warmthRate))
	resetBucket(stoker)
	local st2 = interaction:HandleRequest(stoker, "Stoke", "test_fire_a")
	burn5()
	check("Hardwood shield during a Snap Freeze restores full burn and full heat",
		st2 == true and approx(station.fuel, 168.2, 0.35) and approx(station.effectiveStruggle, 1, 1e-6) and approx(station.heatFactor, 1, 1e-6) and approx(station.stormShield, 55, 0.05),
		string.format("fuel=%.2f shield=%.2f strug=%.2f", station.fuel, station.stormShield, station.effectiveStruggle))
	-- Max stoke rejection
	station.fuel = station.maxFuel; station.stormShield = GameConfig.Fire.MaxShieldSeconds
	campfire:_applyAttributes(station, true)
	inventory:AddItem(stoker, "Hardwood", 1)
	resetBucket(stoker)
	local hardBefore = inventory:GetCount(stoker, "Hardwood")
	local st3, st3msg = interaction:HandleRequest(stoker, "Stoke", "test_fire_a")
	check("fully stoked + fully shielded fire rejects Stoke without consuming Hardwood", st3 == false and contains(st3msg, "ممتلئة بالوقود والدرع") and inventory:GetCount(stoker, "Hardwood") == hardBefore, st3msg)
	-- Unlit rejection
	station.lit = false; station.fuel = 0; station.stormShield = 0; station.state = "Out"
	campfire:_applyAttributes(station, true)
	resetBucket(stoker)
	local st4, st4msg = interaction:HandleRequest(stoker, "Stoke", "test_fire_a")
	check("Stoke on an unlit fire is rejected", st4 == false and contains(st4msg, "أعد إشعالها"), st4msg)
	weather._snapCycle = 0
	weather._snapRolledCycle = 100
	survival._shelterOverride = nil
end

-- Run + cleanup -----------------------------------------------------------------------------
for _, name in ipairs(liveNames) do
	local folder = Workspace:FindFirstChild(name)
	if folder then
		liveFolders[name] = folder
		folder.Name = name .. "__live"
	end
end
local fixturesOk, fixtureErr = pcall(buildFixtures)
local ok, result = false, fixtureErr
if fixturesOk then
	ok, result = pcall(run)
end
for name, folder in pairs(liveFolders) do
	if folder and folder.Parent then
		folder.Name = name
	end
end
for _, folder in pairs(testFolders) do
	if folder then
		folder:Destroy()
	end
end
for _, name in ipairs({ "TestActorDTE", "TestShelterWall", "TestShelterRoof" }) do
	local leftover = Workspace:FindFirstChild(name)
	if leftover then
		leftover:Destroy()
	end
end
table.insert(out, string.format("RESULT: %d passed, %d failed%s", passCount, failCount, ok and "" or (" | harness error: " .. tostring(result))))
return table.concat(out, "\n")
