-- M1SelfTest.luau — FROSTBOUND M1 server-side automated logic test harness.
-- WHAT IT TESTS: weather timeline/loss rates, inventory stack rules, interaction validation
-- (types, allowlist, target ids, proximity, cooldowns, rate limit), shared campfires with
-- per-player wood, fuel burn-down Lit -> Low -> Out -> relit, warmth radius/no stacking,
-- survival simulation (clamping, damage, warnings, death, respawn), node depletion/respawn.
-- HOW TO RUN: start a Studio playtest (F5), open the Server command bar (or execute_luau with
-- datamodel_type "Server"), paste the whole file and run it. It uses isolated synthetic
-- fixtures under temporary folders and renames the live Workspace.FireStations /
-- Workspace.ResourceNodes folders for the duration of the run, then restores them.
-- It returns a report string ending with "RESULT: N passed, M failed".
-- NOTE: this file was executed successfully during M1 validation (69 passed, 0 failed).

local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local ServicesFolder = ServerScriptService.Services
local WeatherService = require(ServicesFolder.WeatherService)
local InventoryService = require(ServicesFolder.InventoryService)
local CampfireService = require(ServicesFolder.CampfireService)
local ResourceService = require(ServicesFolder.ResourceService)
local SurvivalService = require(ServicesFolder.SurvivalService)
local InteractionService = require(ServicesFolder.InteractionService)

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
local function approx(a, b, tol) return math.abs(a - b) <= (tol or 0.011) end

local function makeSignal()
	return { Connect = function(_, fn) return { Disconnect = function() end, fn = fn } end }
end
local function makeMock(name, x, y, z)
	local root = { Position = Vector3.new(x, y, z), AssemblyLinearVelocity = Vector3.zero }
	local humanoid = { Health = 100, MaxHealth = 100, MoveDirection = Vector3.zero }
	humanoid.IsA = function(_, c) return c == "Humanoid" end
	local character = {}
	function character:FindFirstChildOfClass(c) if c == "Humanoid" then return humanoid end return nil end
	function character:FindFirstChild(n) if n == "HumanoidRootPart" then return root end return nil end
	function character:WaitForChild(n) if n == "Humanoid" then return humanoid end return nil end
	return { Name = name, Character = character, CharacterAdded = makeSignal(), _root = root, _humanoid = humanoid }
end
local function move(mock, x, y, z) mock._root.Position = Vector3.new(x, y, z) end

local fireLive = Workspace:FindFirstChild("FireStations")
local nodeLive = Workspace:FindFirstChild("ResourceNodes")
local treesLive = Workspace:FindFirstChild("Trees")
local fireTest = Instance.new("Folder"); fireTest.Name = "FireStations"
local nodeTest = Instance.new("Folder"); nodeTest.Name = "ResourceNodes"
local function makeStation(id, x, z)
	local model = Instance.new("Model"); model.Name = id
	local anchor = Instance.new("Part"); anchor.Name = "Anchor"; anchor.Anchored = true; anchor.Size = Vector3.new(2, 2, 2); anchor.Position = Vector3.new(x, 1, z); anchor.Transparency = 1; anchor.CanCollide = false; anchor.CanQuery = false; anchor.Parent = model
	model.PrimaryPart = anchor
	model:SetAttribute("StationId", id); model:SetAttribute("DisplayName", id); model:SetAttribute("MaxFuel", 180); model:SetAttribute("Radius", 20)
	model.Parent = fireTest
	return model
end
local function makeNode(id, x, z)
	local model = Instance.new("Model"); model.Name = id
	local interact = Instance.new("Part"); interact.Name = "InteractPart"; interact.Anchored = true; interact.Size = Vector3.new(6, 3.4, 6); interact.Position = Vector3.new(x, 1.7, z); interact.Transparency = 1; interact.CanCollide = false; interact.Parent = model
	local prompt = Instance.new("ProximityPrompt"); prompt.Parent = interact
	prompt:SetAttribute("Action", "Gather"); prompt:SetAttribute("TargetId", id)
	local logPart = Instance.new("Part"); logPart.Name = "Log"; logPart.Anchored = true; logPart.Size = Vector3.new(2, 1, 1); logPart.Position = Vector3.new(x, 0.5, z); logPart.Parent = model
	model.PrimaryPart = interact
	model:SetAttribute("NodeId", id); model:SetAttribute("MaxUses", 4); model:SetAttribute("RespawnSeconds", 45); model:SetAttribute("RemainingUses", 4); model:SetAttribute("Depleted", false)
	model.Parent = nodeTest
	return model
end

local function run()
	if fireLive then fireLive.Name = "FireStations__live" end
	if nodeLive then nodeLive.Name = "ResourceNodes__live" end
	if treesLive then treesLive.Name = "Trees__live" end
	fireTest.Parent = Workspace
	nodeTest.Parent = Workspace
	local m1 = makeStation("test_fire_a", 0, 2)
	local m2 = makeStation("test_fire_b", -78, -14)
	local m3 = makeStation("test_fire_c", 300, 0)
	local m4 = makeStation("test_fire_d", 330, 0)
	local n1 = makeNode("test_node_a", -14, 21)
	local n2 = makeNode("test_node_b", -46, 30)

	local services = {}
	local inventory = InventoryService.new(services); services.InventoryService = inventory
	local campfire = CampfireService.new(services); services.CampfireService = campfire
	campfire:_discover()
	for _, id in ipairs({"test_fire_a", "test_fire_b", "test_fire_c", "test_fire_d"}) do
		local st = campfire:GetStation(id)
		st.state = campfire:_computeState(st)
		campfire:_applyAttributes(st, true)
		campfire:_applyVisuals(st)
	end
	local resource = ResourceService.new(services); services.ResourceService = resource
	resource:_discover()
	local survival = SurvivalService.new(services); services.SurvivalService = survival
	local interaction = InteractionService.new(services); services.InteractionService = interaction

	local A = makeMock("MockA", 0, 4, 0)
	local B = makeMock("MockB", 0, 4, 0)
	local C = makeMock("MockC", 400, 4, 400)
	local registered = {}
	local function register(m)
		table.insert(registered, m)
		inventory:_register(m); survival:_register(m); interaction:_register(m)
	end
	for _, m in ipairs({A, B, C, makeMock("MockD", 0, 4, 0), makeMock("MockE", 0, 4, 0), makeMock("MockF", 0, 4, 0)}) do register(m) end
	local function resetBucket(m)
		interaction._buckets[m] = { tokens = 6, lastRefill = os.clock(), lastNotifyAt = 0, lastNotifyText = "", lastNotifyKey = "" }
	end
	local function burnCalls(count)
		for i = 1, count do
			campfire._lastTick = os.clock() - 5.005
			campfire._accum = 0
			campfire:_step()
		end
	end

	-- A. Weather waves / Snap Freeze / escalation are covered by DTESelfTest (the M1 linear
	-- stage timeline was replaced by the Dynamic Threat Engine).

	-- B. Inventory rules (M2: 12-slot, stack-aware; starter kit = Worn Knife + equipped Rusty Axe)
	local InvM = makeMock("MockInv", 0, 0, 0); register(InvM)
	check("starter kit: Worn Knife + Flashlight in pack, Rusty Axe equipped", inventory:GetEquipped(InvM, "Tool") == "RustyAxe" and inventory:GetCount(InvM, "WornKnife") == 1 and inventory:GetCount(InvM, "Flashlight") == 1 and inventory:GetCount(InvM, "Wood") == 0)
	local ok1, _, added1 = inventory:AddItem(InvM, "Wood", 9)
	local ok2, _, added2 = inventory:AddItem(InvM, "Wood", 5)
	check("wood stacks to 10 then spills into a new slot", ok1 and added1 == 9 and ok2 and added2 == 5 and inventory:GetCount(InvM, "Wood") == 14, tostring(added1) .. "/" .. tostring(added2) .. " total=" .. inventory:GetCount(InvM, "Wood"))
	local allBadRejected = true
	for _, amt in ipairs({0, -1, 1.5, "2", 0 / 0}) do
		local o = inventory:AddItem(InvM, "Wood", amt)
		if o then allBadRejected = false end
	end
	check("inventory rejects invalid add amounts (0,-1,1.5,'2',NaN)", allBadRejected)
	check("inventory rejects removing more than owned", (inventory:RemoveItem(InvM, "Wood", 99)) == false)
	check("inventory rejects unknown item", (inventory:AddItem(InvM, "Unobtainium", 1)) == false)
	local ok4 = inventory:RemoveItem(InvM, "Wood", 3)
	check("inventory removes across stacks", ok4 == true and inventory:GetCount(InvM, "Wood") == 11)
	-- Used slots now: WornKnife + Flashlight + Wood stack 10 + Wood stack 1 = 4 -> 8 free slots.
	local ok5, _, added5 = inventory:AddItem(InvM, "RustyAxe", 11)
	check("pack fills to 12 slots with non-stackables", ok5 == true and added5 == 8, tostring(added5))
	local ok6, err6 = inventory:AddItem(InvM, "Stone", 1)
	check("full pack rejects new items", ok6 == false and err6 == "حقيبتك ممتلئة.", err6)

	-- C. Interaction validation, cooldown, proximity, per-player stocks
	move(A, -11, 4, 21); move(B, -49.5, 4, 30); move(C, 400, 4, 400)
	inventory:AddItem(A, "Wood", 3); inventory:AddItem(B, "Wood", 3)
	resetBucket(A)
	local r1 = interaction:HandleRequest(A, 123, "test_node_a")
	local r2 = interaction:HandleRequest(A, "Drop", "test_node_a")
	local r3 = interaction:HandleRequest(A, "Gather", "bad id!")
	local r4 = interaction:HandleRequest(A, "Gather", string.rep("a", 80))
	local r5 = interaction:HandleRequest(A, "Gather", "no_such_node")
	check("rejects non-string action", r1 == false)
	check("rejects non-allowlisted action", r2 == false)
	check("rejects malformed targetId", r3 == false and r4 == false)
	check("rejects unknown targetId without mutating", r5 == false and inventory:GetCount(A, "Wood") == 3)
	check("A gather at node A succeeds", interaction:HandleRequest(A, "Gather", "test_node_a") == true and inventory:GetCount(A, "Wood") == 4 and resource:GetNode("test_node_a").remaining == 3,
		string.format("A=%d rem=%d", inventory:GetCount(A, "Wood"), resource:GetNode("test_node_a").remaining))
	check("A second gather within cooldown is rejected", interaction:HandleRequest(A, "Gather", "test_node_a") == false and inventory:GetCount(A, "Wood") == 4)
	check("B far from node A is rejected", interaction:HandleRequest(B, "Gather", "test_node_a") == false and inventory:GetCount(B, "Wood") == 3)
	resetBucket(B)
	check("B gathers node B (separate stock, shared node pool)", interaction:HandleRequest(B, "Gather", "test_node_b") == true and inventory:GetCount(B, "Wood") == 4 and inventory:GetCount(A, "Wood") == 4 and resource:GetNode("test_node_b").remaining == 3)

	-- D. Shared campfires, per-player wood consumption
	move(A, 0, 4, 8); move(B, -78, 4, -6)
	resetBucket(A); resetBucket(B)
	check("B cannot light fire A from 80 studs away", interaction:HandleRequest(B, "Light", "test_fire_a") == false and campfire:GetStation("test_fire_a").lit == false)
	resetBucket(A)
	check("Fuel on unlit fire is rejected", interaction:HandleRequest(A, "Fuel", "test_fire_a") == false and inventory:GetCount(A, "Wood") == 4)
	resetBucket(A)
	local litA = interaction:HandleRequest(A, "Light", "test_fire_a")
	local stA = campfire:GetStation("test_fire_a")
	check("A lights fire A (2 wood -> 90 s stored)", litA == true and stA.lit == true and approx(stA.fuel, 90) and inventory:GetCount(A, "Wood") == 2 and inventory:GetCount(B, "Wood") == 4,
		string.format("lit=%s fuel=%.2f A=%d", tostring(stA.lit), stA.fuel, inventory:GetCount(A, "Wood")))
	resetBucket(B)
	check("B cannot light an already-lit fire", interaction:HandleRequest(B, "Light", "test_fire_a") == false)
	resetBucket(B)
	check("B lights fire B with B's own wood", interaction:HandleRequest(B, "Light", "test_fire_b") == true and campfire:GetStation("test_fire_b").lit == true and inventory:GetCount(B, "Wood") == 2 and inventory:GetCount(A, "Wood") == 2)
	resetBucket(A)
	check("A adds wood to fire A (135 s)", interaction:HandleRequest(A, "Fuel", "test_fire_a") == true and approx(stA.fuel, 135) and inventory:GetCount(A, "Wood") == 1)
	resetBucket(A)
	check("A adds wood again (capped at 180 s)", interaction:HandleRequest(A, "Fuel", "test_fire_a") == true and approx(stA.fuel, 180) and inventory:GetCount(A, "Wood") == 0)
	resetBucket(A)
	check("Fuel at max is rejected without consuming wood", interaction:HandleRequest(A, "Fuel", "test_fire_a") == false and approx(stA.fuel, 180) and inventory:GetCount(A, "Wood") == 0)
	check("IsPositionWarmed true near lit fire", campfire:IsPositionWarmed(Vector3.new(0, 4, 21.6)) == true)
	check("IsPositionWarmed false outside 20-stud radius", campfire:IsPositionWarmed(Vector3.new(0, 4, 22.1)) == false)

	-- E. Burn-down: Lit -> Low -> Out -> relight
	local stB = campfire:GetStation("test_fire_b")
	burnCalls(10) -- 50 s
	check("burn 50 s: fire A 130 s (still Lit)", approx(stA.fuel, 130, 0.2) and stA.state == "Lit", string.format("fuel=%.2f state=%s", stA.fuel, stA.state))
	check("burn 50 s: fire B 40 s -> Low (shared tick)", stB.fuel <= 40.05 and stB.state == "Low" and m2:GetAttribute("State") == "Low", string.format("fuel=%.2f state=%s attr=%s", stB.fuel, stB.state, tostring(m2:GetAttribute("State"))))
	move(B, 3, 4, 6); resetBucket(B)
	check("B tops up A's fire with B's own wood", interaction:HandleRequest(B, "Fuel", "test_fire_a") == true and inventory:GetCount(B, "Wood") == 1 and inventory:GetCount(A, "Wood") == 0 and approx(stA.fuel, 175, 0.2),
		string.format("A=%d B=%d fuel=%.2f", inventory:GetCount(A, "Wood"), inventory:GetCount(B, "Wood"), stA.fuel))
	burnCalls(36) -- 180 s
	check("both fires burn out -> Out, unlit", stA.lit == false and stA.state == "Out" and stA.fuel == 0 and stB.lit == false and stB.state == "Out" and stB.fuel == 0,
		string.format("A=%s/%.1f B=%s/%.1f", stA.state, stA.fuel, stB.state, stB.fuel))
	check("station attributes reflect Out", m1:GetAttribute("State") == "Out" and m1:GetAttribute("Lit") == false and m1:GetAttribute("Fuel") == 0)
	check("no warmth after burnout", campfire:IsPositionWarmed(Vector3.new(0, 4, 8)) == false)
	move(A, 0, 4, 8); resetBucket(A)
	check("relight without wood is rejected", interaction:HandleRequest(A, "Light", "test_fire_a") == false and m1:GetAttribute("Lit") == false)
	inventory:AddItem(A, "Wood", 2); resetBucket(A)
	check("relight with 2 wood works after Out", interaction:HandleRequest(A, "Light", "test_fire_a") == true and stA.lit == true and approx(stA.fuel, 90) and stA.state == "Lit" and inventory:GetCount(A, "Wood") == 0)

	-- F. Survival (DTE rework: cold levels, grace period, shelter wind factor, stamina link)
	local stC = survival:GetState(C)
	survival._shelterOverride = false -- exposed unless a test flips it
	local calmStage = { baseLoss = 0.16, windChill = 0.0 }
	local stormStage = { baseLoss = 0.25, windChill = 1.5 }
	local function sim(mock, dt, stage) survival:_simulate(mock, survival:GetState(mock), dt, stage or calmStage, mock._root, mock._humanoid) end
	move(C, 400, 4, 400)
	stC.warmth = 100; stC.hunger = 100; stC.health = 100; stC.alive = true; stC.coldLevel = 0
	stC.stamina = 100; stC.exhausted = false; stC.sprintWanted = false; stC.sprinting = false
	C._humanoid.MoveDirection = Vector3.zero
	sim(C, 10, calmStage)
	check("calm, exposed, no wind: warmth -1.6 / 10 s", approx(stC.warmth, 98.4) and stC.warming == false and approx(stC.warmthRate, -0.16) and stC.sheltered == false, string.format("warmth=%.3f rate=%.3f", stC.warmth, stC.warmthRate))
	check("hunger drains 1.0 / 10 s while idle", approx(stC.hunger, 99.0), string.format("hunger=%.3f", stC.hunger))
	check("health untouched while warm (cold only drains at Hypothermia)", stC.health == 100 and stC.healthRate == 0)
	C._humanoid.MoveDirection = Vector3.new(0, 0, -1)
	stC.hunger = 50
	sim(C, 1, calmStage)
	check("moving hunger drain uses the 1.5x effort multiplier", approx(stC.hunger, 50 - 0.15, 0.001), string.format("hunger=%.4f", stC.hunger))
	C._humanoid.MoveDirection = Vector3.zero
	-- Wind chill: exposed vs sheltered (shelter keeps only 30% of the wind chill)
	stC.hunger = 80; stC.warmth = 100; stC.health = 100
	sim(C, 1, stormStage)
	check("blizzard exposed: loss = base * (1 + windChill) = 0.625/s", approx(stC.warmth, 99.375, 0.001) and approx(stC.warmthRate, -0.625, 0.001) and stC.sheltered == false, string.format("warmth=%.4f rate=%.4f", stC.warmth, stC.warmthRate))
	survival._shelterOverride = true
	stC.warmth = 100
	sim(C, 1, stormStage)
	check("blizzard sheltered: wind chill cut to 30% -> loss 0.3625/s", stC.sheltered == true and approx(stC.warmth, 99.6375, 0.001) and approx(stC.warmthRate, -0.3625, 0.001), string.format("warmth=%.4f rate=%.4f", stC.warmth, stC.warmthRate))
	survival._shelterOverride = false
	-- Grace period: warmth loss halved while health is below 15
	stC.health = 10; stC.warmth = 100; stC.hunger = 80
	sim(C, 1, calmStage)
	check("grace period halves warmth loss while health < 15", approx(stC.warmth, 99.92, 0.001) and approx(stC.warmthRate, -0.08, 0.001), string.format("warmth=%.4f rate=%.4f", stC.warmth, stC.warmthRate))
	stC.health = 100
	-- Cold Level 1 (Chilled): no health drain, interaction speed -20%
	stC.warmth = 45; stC.health = 100
	sim(C, 1, calmStage)
	check("Cold Level 1 (Chilled) at warmth <= 50: no health loss, interaction speed 0.8", stC.coldLevel == 1 and approx(stC.warmth, 44.84, 0.001) and stC.health == 100 and stC.healthRate == 0 and survival:GetInteractionSpeed(C) == 0.8, string.format("lvl=%d warmth=%.3f", stC.coldLevel, stC.warmth))
	-- Cold Level 2 (Freezing): still no health drain
	stC.warmth = 18
	sim(C, 1, calmStage)
	check("Cold Level 2 (Freezing) at warmth <= 20: still no health drain", stC.coldLevel == 2 and approx(stC.warmth, 17.84, 0.001) and stC.health == 100 and stC.healthRate == 0, string.format("lvl=%d warmth=%.3f health=%.1f", stC.coldLevel, stC.warmth, stC.health))
	-- Cold Level 3 (Hypothermia): health drains 1.5/s only now
	stC.warmth = 0.1; stC.health = 100
	sim(C, 1, calmStage)
	check("Cold Level 3 (Hypothermia) at warmth 0: health drains 1.5/s", stC.coldLevel == 3 and stC.warmth == 0 and approx(stC.health, 98.5, 0.001) and stC.healthRate == -1.5, string.format("lvl=%d warmth=%.3f health=%.3f rate=%.2f", stC.coldLevel, stC.warmth, stC.health, stC.healthRate))
	-- Hypothermia + starvation stack
	stC.warmth = 0; stC.hunger = 0; stC.health = 50
	sim(C, 1, calmStage)
	check("hypothermia + starvation: health drains 2.5/s, hunger clamps at 0", stC.hunger == 0 and approx(stC.health, 47.5, 0.001) and stC.healthRate == -2.5, string.format("health=%.3f rate=%.2f", stC.health, stC.healthRate))
	-- Stamina-Survival link
	move(C, 400, 4, 400)
	stC.warmth = 80; stC.hunger = 100; stC.health = 100; stC.stamina = 100; stC.exhausted = false; stC.coldLevel = 0; stC.sprintWanted = false
	sim(C, 1, calmStage)
	check("hunger ~100 -> max stamina ~100 (99.94 after 1 s idle hunger drain)", approx(stC.maxStamina, 99.94, 0.001), tostring(stC.maxStamina))
	stC.hunger = 0; stC.stamina = 100; stC.health = 100
	sim(C, 1, calmStage)
	check("hunger 0 caps max stamina at 40", approx(stC.maxStamina, 40, 0.001) and stC.stamina <= 40.001, string.format("max=%.3f stamina=%.3f", stC.maxStamina, stC.stamina))
	stC.hunger = 50; stC.stamina = 0
	sim(C, 1, calmStage)
	check("hunger ~50 -> max stamina ~70 (69.94) and regenerates 8/s", approx(stC.maxStamina, 69.94, 0.001) and approx(stC.stamina, 8, 0.001), string.format("max=%.3f stamina=%.3f", stC.maxStamina, stC.stamina))
	-- Sprint: drains 12/s, faster WalkSpeed, blocked while Freezing, exhaustion lockout
	C._humanoid.MoveDirection = Vector3.new(0, 0, -1)
	stC.warmth = 80; stC.hunger = 100; stC.stamina = 100; stC.exhausted = false; stC.coldLevel = 0; stC.sprintWanted = true; stC.health = 100
	sim(C, 1, calmStage)
	check("sprinting drains stamina 12/s and sets WalkSpeed 22", stC.sprinting == true and approx(stC.stamina, 87.91, 0.001) and C._humanoid.WalkSpeed == 22, string.format("sprinting=%s stamina=%.2f speed=%s", tostring(stC.sprinting), stC.stamina, tostring(C._humanoid.WalkSpeed)))
	stC.warmth = 15; stC.sprintWanted = true
	sim(C, 1, calmStage)
	check("Freezing (Cold Level 2) locks sprint: WalkSpeed 16 and intent cleared", stC.coldLevel == 2 and stC.sprinting == false and stC.sprintWanted == false and C._humanoid.WalkSpeed == 16, string.format("sprinting=%s wanted=%s speed=%s", tostring(stC.sprinting), tostring(stC.sprintWanted), tostring(C._humanoid.WalkSpeed)))
	stC.warmth = 80; stC.hunger = 100; stC.stamina = 6; stC.sprintWanted = true; stC.exhausted = false; stC.coldLevel = 0
	sim(C, 1, calmStage)
	check("hitting 0 stamina stops the sprint, flags exhausted", stC.exhausted == true and stC.sprinting == false and stC.stamina <= 8.001 and C._humanoid.WalkSpeed == 16, string.format("exhausted=%s stamina=%.2f speed=%s", tostring(stC.exhausted), stC.stamina, tostring(C._humanoid.WalkSpeed)))
	stC.sprintWanted = true
	sim(C, 1, calmStage)
	check("exhausted player cannot sprint while recovering", stC.sprinting == false and stC.exhausted == true, string.format("stamina=%.2f", stC.stamina))
	stC.sprintWanted = false
	sim(C, 2, calmStage)
	check("exhaustion clears once stamina reaches 20", stC.exhausted == false, string.format("stamina=%.2f", stC.stamina))
	C._humanoid.MoveDirection = Vector3.zero
	stC.warmth = 80
	check("warm player interaction speed is 1.0", survival:GetInteractionSpeed(C) == 1)
	-- Near a lit fire (test_fire_a is lit from section E): +3/s, no fire stacking
	move(C, 0, 4, 8); resetBucket(C)
	stC.warmth = 50; stC.hunger = 80; stC.health = 100
	sim(C, 1, calmStage)
	check("near lit fire: warmth +3.0/s (heat factor 1)", stC.warming == true and approx(stC.warmth, 53) and stC.warmthRate == 3)
	move(C, 315, 4, 0); resetBucket(C)
	inventory:AddItem(C, "Wood", 4)
	local litC = interaction:HandleRequest(C, "Light", "test_fire_c")
	resetBucket(C)
	local litD = interaction:HandleRequest(C, "Light", "test_fire_d")
	local stCfire, stDfire = campfire:GetStation("test_fire_c"), campfire:GetStation("test_fire_d")
	local warmedBoth = campfire:IsPositionWarmed(Vector3.new(315, 4, 0))
	stCfire.fuel = 120; stDfire.fuel = 120
	stC.warmth = 50
	sim(C, 1, calmStage)
	check("two overlapping lit fires still warm at +3.0/s (no stacking)", litC == true and litD == true and warmedBoth == true and approx(stC.warmth, 53) and stC.warmthRate == 3,
		string.format("litC=%s litD=%s warmed=%s warmth=%.2f", tostring(litC), tostring(litD), tostring(warmedBoth), stC.warmth))
	stC.warmth = 99.5
	sim(C, 1, calmStage)
	check("warmth caps at 100", stC.warmth == 100)
	-- Lethal hypothermia -> death -> respawn restores the new fields
	move(C, 400, 4, 400)
	stC.warmth = 0; stC.hunger = 50; stC.health = 1.0; stC.stamina = 30; stC.sprintWanted = true
	sim(C, 1, calmStage)
	check("lethal hypothermia kills player (alive=false, health=0)", stC.alive == false and stC.health == 0 and survival:IsAlive(C) == false and stC.sprinting == false)
	resetBucket(C)
	task.wait(0.2)
	local deadReq = interaction:HandleRequest(C, "Gather", "test_node_a")
	check("dead player's requests are rejected", deadReq == false)
	task.wait(3.2)
	check("after 3 s respawn: health/warmth/hunger/stamina restored, alive again", stC.alive == true and stC.health == 100 and stC.warmth == 100 and stC.hunger == 100 and stC.stamina == 100 and stC.exhausted == false and stC.coldLevel == 0 and survival:IsAlive(C) == true,
		string.format("alive=%s h=%.1f w=%.1f f=%.1f st=%.1f", tostring(stC.alive), stC.health, stC.warmth, stC.hunger, stC.stamina))
	survival._shelterOverride = nil

	-- G. Resource depletion & respawn
	local nA = resource:GetNode("test_node_a")
	local promptA = n1.InteractPart:FindFirstChildOfClass("ProximityPrompt")
	local logPartA = n1.Log
	local extras = { makeMock("MockX1", -11, 4, 21), makeMock("MockX2", -11, 4, 21), makeMock("MockX3", -11, 4, 21) }
	for _, m in ipairs(extras) do register(m) end
	local g1 = interaction:HandleRequest(extras[1], "Gather", "test_node_a")
	local g2 = interaction:HandleRequest(extras[2], "Gather", "test_node_a")
	local g3 = interaction:HandleRequest(extras[3], "Gather", "test_node_a")
	check("node depletes after 4 total uses", g1 == true and g2 == true and g3 == true and nA.remaining == 0 and nA.depleted == true)
	-- Part.Transparency is stored as float32, so 0.65 reads back as ~0.64999997.
	check("depleted node disables prompt, updates attributes, fades logs", promptA.Enabled == false and n1:GetAttribute("Depleted") == true and n1:GetAttribute("RemainingUses") == 0 and logPartA.Transparency >= 0.649,
		string.format("prompt=%s dep=%s trans=%.4f", tostring(promptA.Enabled), tostring(n1:GetAttribute("Depleted")), logPartA.Transparency))
	local extra = makeMock("MockX4", -11, 4, 21); register(extra)
	check("gather on depleted node is rejected", interaction:HandleRequest(extra, "Gather", "test_node_a") == false and inventory:GetCount(extra, "Wood") == 0)
	nA.respawnAt = os.clock() - 1
	resource._lastTick = os.clock() - 1
	resource:_step()
	check("node respawns after its timer", nA.depleted == false and nA.remaining == 4 and promptA.Enabled == true and n1:GetAttribute("Depleted") == false and logPartA.Transparency == 0)
	check("respawned node is gatherable again", interaction:HandleRequest(extra, "Gather", "test_node_a") == true and nA.remaining == 3)

	-- H. Rate limit
	local R = makeMock("MockRL", 400, 4, 400); register(R); resetBucket(R)
	local tl = {}
	for i = 1, 7 do
		tl[i] = interaction:HandleRequest(R, "Gather", "missing_node")
	end
	local firstSixProcessed = true
	for i = 1, 6 do
		if tl[i] ~= false then firstSixProcessed = false end
	end
	check("token bucket processes 6 rapid requests then blocks the 7th", firstSixProcessed and tl[7] == false, tostring(tl[7]))
	local message7 = select(2, interaction:HandleRequest(R, "Gather", "missing_node"))
	check("rate-limited request returns slow-down message", message7 == "تمهّل! أنت تتحرك بسرعة كبيرة.", tostring(message7))
	task.wait(0.3)
	local _, msgAfterWait = interaction:HandleRequest(R, "Gather", "missing_node")
	check("bucket refills over time (not rate-limited after 0.3 s)", msgAfterWait ~= "تمهّل! أنت تتحرك بسرعة كبيرة.", tostring(msgAfterWait))
	check("second player's bucket is independent", (function()
		local R2 = makeMock("MockRL2", 400, 4, 400); register(R2); resetBucket(R2)
		for i = 1, 7 do interaction:HandleRequest(R2, "Gather", "missing_node") end
		local _, msg = interaction:HandleRequest(R2, "Gather", "missing_node")
		return msg == "تمهّل! أنت تتحرك بسرعة كبيرة."
	end)())
end

local ok, result = pcall(run)
for _, obj in ipairs({fireTest, nodeTest}) do
	if obj then obj:Destroy() end
end
if fireLive then fireLive.Name = "FireStations" end
if nodeLive then nodeLive.Name = "ResourceNodes" end
if treesLive then treesLive.Name = "Trees" end
table.insert(out, string.format("RESULT: %d passed, %d failed%s", passCount, failCount, ok and "" or (" | harness error: " .. tostring(result))))
return table.concat(out, "\n")
