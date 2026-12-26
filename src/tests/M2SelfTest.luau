-- M2SelfTest.luau — FROSTBOUND M2 automated server logic tests (isolated synthetic fixtures).
-- HOW TO RUN: start a Studio playtest, then in the Server command bar / execute_luau (Server):
--   print(require(game:GetService("ServerScriptService").Tests.M2SelfTest))
-- (The module yields ~20 s and returns a report string ending with "RESULT: N passed, M failed".)
-- It temporarily renames the live Workspace folders (FireStations, ResourceNodes, LootContainers,
-- FishingSpots, Workbenches, Wildlife), builds synthetic fixtures, and restores them at the end.
-- It also moves the first real player far away for the duration of the run (AI alert test).

local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local ItemDefinitions = require(Shared.ItemDefinitions)
local S = ServerScriptService.Services
local WeatherService = require(S.WeatherService)
local InventoryService = require(S.InventoryService)
local CampfireService = require(S.CampfireService)
local ResourceService = require(S.ResourceService)
local SurvivalService = require(S.SurvivalService)
local CraftService = require(S.CraftService)
local LootService = require(S.LootService)
local WildlifeService = require(S.WildlifeService)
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

-- Mocks ---------------------------------------------------------------------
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
local function move(mock, x, y, z)
	mock._root.Position = Vector3.new(x, y, z)
end

-- Fixtures --------------------------------------------------------------------
local liveNames = { "FireStations", "ResourceNodes", "Trees", "LootContainers", "FishingSpots", "Workbenches", "Wildlife" }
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

	local benchFolder = newFolder("Workbenches")
	local bm = Instance.new("Model"); bm.Name = "test_bench"; bm.Parent = benchFolder
	local bi = part{Name="InteractPart", Parent=bm, Size=Vector3.new(8, 5, 5), CFrame=CFrame.new(0, 3, 24), Transparency=1}
	bm.PrimaryPart = bi; bm:SetAttribute("WorkbenchId", "test_bench")

	local nodeFolder = newFolder("ResourceNodes")
	local function makeNode(id, itemId, x, y, z, uses, respawn)
		local m = Instance.new("Model"); m.Name = id; m.Parent = nodeFolder
		local ip = part{Name="InteractPart", Parent=m, Size=Vector3.new(6, 3.4, 6), CFrame=CFrame.new(x, y, z), Transparency=1}
		addPrompt(ip, "Gather", id)
		part{Name="Log", Parent=m, Size=Vector3.new(2, 1, 1), CFrame=CFrame.new(x, 0.5, z)}
		m.PrimaryPart = ip
		m:SetAttribute("NodeId", id); m:SetAttribute("ItemId", itemId); m:SetAttribute("DisplayName", string.lower(itemId))
		m:SetAttribute("MaxUses", uses); m:SetAttribute("RespawnSeconds", respawn); m:SetAttribute("RemainingUses", uses); m:SetAttribute("Depleted", false)
		return m
	end
	makeNode("test_node_wood", "Wood", -14, 1.7, 21, 4, 45)
	makeNode("test_node_stone", "Stone", 20, 1.5, 20, 5, 60)
	makeNode("test_node_berry", "Berries", -20, 1.6, 20, 3, 50)

	local lootFolder = newFolder("LootContainers")
	local function makeCrate(id, x, z)
		local m = Instance.new("Model"); m.Name = id; m.Parent = lootFolder
		local ip = part{Name="InteractPart", Parent=m, Size=Vector3.new(4.6, 3.6, 4.6), CFrame=CFrame.new(x, 1.8, z), Transparency=1}
		addPrompt(ip, "Loot", id)
		part{Name="Body", Parent=m, Size=Vector3.new(3, 2, 3), CFrame=CFrame.new(x, 1.2, z)}
		m.PrimaryPart = ip
		m:SetAttribute("ContainerId", id); m:SetAttribute("Tier", "Early"); m:SetAttribute("RespawnSeconds", 180)
		m:SetAttribute("DisplayName", "Supply Crate"); m:SetAttribute("Looted", false)
		return m
	end
	makeCrate("test_crate_a", 30, 0)
	makeCrate("test_crate_b", 30, -10)

	local fishFolder = newFolder("FishingSpots")
	local function makeSpot(id, x, z)
		local m = Instance.new("Model"); m.Name = id; m.Parent = fishFolder
		local ip = part{Name="InteractPart", Parent=m, Size=Vector3.new(3, 2, 3), CFrame=CFrame.new(x, 1.3, z), Transparency=1}
		addPrompt(ip, "Fish", id)
		m.PrimaryPart = ip
		m:SetAttribute("SpotId", id); m:SetAttribute("Busy", false)
		return m
	end
	makeSpot("test_spot_a", 50, 50)
	makeSpot("test_spot_b", 54, 50)

	local wildFolder = newFolder("Wildlife")
	local function makeAnimal(id, species, x, height, z)
		local m = Instance.new("Model"); m.Name = id; m.Parent = wildFolder
		local body = part{Name="Body", Parent=m, Size=Vector3.new(1.5, 1.2, 2), CFrame=CFrame.new(x, height, z)}
		addPrompt(body, "Hunt", id)
		m.PrimaryPart = body
		local maxHealth = if species == "Deer" then 5 else 2
		m:SetAttribute("AnimalId", id); m:SetAttribute("Species", species); m:SetAttribute("DisplayName", species)
		m:SetAttribute("MaxHealth", maxHealth); m:SetAttribute("Health", maxHealth); m:SetAttribute("State", "Wander")
		return m
	end
	makeAnimal("test_rabbit", "Rabbit", -40, 0.95, -20)
	makeAnimal("test_deer", "Deer", -60, 2.0, -20)
end

-- Main --------------------------------------------------------------------------
local function run()
	local realPlayer = Players:GetPlayers()[1]
	local realRoot = realPlayer and realPlayer.Character and realPlayer.Character:FindFirstChild("HumanoidRootPart")
	if realRoot then
		realRoot.CFrame = CFrame.new(420, 8, 420)
	end

	local services = {}
	local inventory = InventoryService.new(services); services.InventoryService = inventory
	local campfire = CampfireService.new(services); services.CampfireService = campfire
	campfire:_discover()
	local fireStation = campfire:GetStation("test_fire_a")
	fireStation.state = campfire:_computeState(fireStation)
	campfire:_applyAttributes(fireStation, true)
	campfire:_applyVisuals(fireStation)
	local resource = ResourceService.new(services); services.ResourceService = resource
	resource:_discover()
	local survival = SurvivalService.new(services); services.SurvivalService = survival
	local craft = CraftService.new(services); services.CraftService = craft
	craft:Start()
	local loot = LootService.new(services); services.LootService = loot
	loot:_discover()
	local wildlife = WildlifeService.new(services); services.WildlifeService = wildlife
	wildlife:_discover()
	local fishing = FishingService.new(services); services.FishingService = fishing
	fishing:_discover()
	local interaction = InteractionService.new(services); services.InteractionService = interaction

	local function register(m)
		inventory:_register(m)
		survival:_register(m)
		interaction:_register(m)
		return m
	end
	local function resetBucket(m)
		interaction._buckets[m] = {
			tokens = GameConfig.Interaction.RateLimitCapacity,
			lastRefill = os.clock(),
			lastNotifyAt = 0,
			lastNotifyText = "",
			lastNotifyKey = "",
		}
	end
	local function calm() return { baseLoss = 0.16, windChill = 0.0 } end
	survival._shelterOverride = false
	local function sim(mock, dt, stage)
		survival:_simulate(mock, survival:GetState(mock), dt, stage or calm(), mock._root, mock._humanoid)
	end

	-- ===== 0. Catalog / config integrity =======================================
	local itemCount, availableCount, missing = 0, 0, {}
	for _, def in pairs(ItemDefinitions.Items) do
		itemCount += 1
		if def.Available == true then
			availableCount += 1
		end
	end
	check("catalog defines 27 items (25 GDD + Hardwood + Flashlight v0.4)", itemCount == 27, tostring(itemCount))
	check("catalog marks 21 items available (6 deferred)", availableCount == 21, tostring(availableCount))
	local expectedIds = { "Wood", "Hardwood", "Stone", "Berries", "RawFish", "RawRabbitMeat", "CookedFish", "CookedMeat", "Cloth", "RustyAxe", "WornKnife", "ScrapMetal", "FishingRod", "InsulatedCoat", "Hide", "RawVenison", "Rope", "ReinforcedAxe", "Medkit", "Flashlight", "PortableHeater", "PowerCell", "CaveOre", "ThermalGoggles", "HeaterBlueprint", "FrostSuit", "UnknownEnergyCore" }
	for _, id in ipairs(expectedIds) do
		if not ItemDefinitions.Get(id) then
			table.insert(missing, id)
		end
	end
	check("catalog contains all 27 expected item ids", #missing == 0, table.concat(missing, ", "))
	local recipeOk, recipeProblem = true, nil
	for _, recipe in ipairs(GameConfig.Recipes) do
		if recipe.Station ~= "Campfire" and recipe.Station ~= "Workbench" then
			recipeOk, recipeProblem = false, recipe.Id .. " station"
		end
		if not ItemDefinitions.IsAvailable(recipe.Output.Id) then
			recipeOk, recipeProblem = false, recipe.Id .. " output"
		end
		for _, ingredient in ipairs(recipe.Ingredients) do
			if not ItemDefinitions.IsAvailable(ingredient.Id) then
				recipeOk, recipeProblem = false, recipe.Id .. " ingredient " .. tostring(ingredient.Id)
			end
		end
	end
	check("all recipes reference available items and valid stations", recipeOk and #GameConfig.Recipes == 9, recipeProblem)

	-- ===== A. Inventory slots & equipment =======================================
	local GA = register(makeMock("Gatherer", -11, 4, 21))
	check("starter kit: Worn Knife + Flashlight in pack, Rusty Axe equipped",
		inventory:GetEquipped(GA, "Tool") == "RustyAxe" and inventory:GetCount(GA, "WornKnife") == 1 and inventory:GetCount(GA, "Flashlight") == 1 and inventory:GetCount(GA, "RustyAxe") == 1)
	local okE1, msgE1 = interaction:HandleEquipRequest(GA, "WornKnife", nil)
	check("equip Worn Knife swaps tools (Rusty Axe returns to the pack)",
		okE1 == true and inventory:GetEquipped(GA, "Tool") == "WornKnife" and inventory:GetCount(GA, "RustyAxe") == 1 and inventory:GetEquipped(GA, "Tool") ~= "RustyAxe", msgE1)
	resetBucket(GA)
	local okE2 = interaction:HandleEquipRequest(GA, "RustyAxe", nil)
	check("equip Rusty Axe again", okE2 == true and inventory:GetEquipped(GA, "Tool") == "RustyAxe" and inventory:GetCount(GA, "WornKnife") == 1)
	resetBucket(GA)
	local okE3, msgE3 = interaction:HandleEquipRequest(GA, "Wood", nil)
	check("non-gear item cannot be equipped", okE3 == false and contains(msgE3, "لا يمكن تجهيز هذه الأداة"), msgE3)
	resetBucket(GA)
	local okE4, msgE4 = interaction:HandleEquipRequest(GA, "WornKnife", "Tool")
	check("equip request with both itemId and slot is rejected", okE4 == false and inventory:GetEquipped(GA, "Tool") == "RustyAxe")
	resetBucket(GA)
	local okE5, msgE5 = interaction:HandleEquipRequest(GA, "InsulatedCoat", nil)
	check("cannot equip an item you do not own", okE5 == false and contains(msgE5, "ليست لديك هذه الأداة"), msgE5)
	resetBucket(GA)
	local okE6, msgE6 = interaction:HandleEquipRequest(GA, nil, "Outerwear")
	check("unequip on empty slot is rejected", okE6 == false and contains(msgE6, "فارغة بالفعل"), msgE6)

	inventory:AddItem(GA, "InsulatedCoat", 1)
	resetBucket(GA)
	local okE7 = interaction:HandleEquipRequest(GA, "InsulatedCoat", nil)
	check("equip Insulated Coat into Outerwear", okE7 == true and inventory:GetEquipped(GA, "Outerwear") == "InsulatedCoat" and approx(inventory:GetWarmthLossMultiplier(GA), 0.75, 1e-9))
	resetBucket(GA)
	local okE8 = interaction:HandleEquipRequest(GA, nil, "Outerwear")
	check("unequip Outerwear returns the coat and restores multiplier 1",
		okE8 == true and inventory:GetEquipped(GA, "Outerwear") == false and approx(inventory:GetWarmthLossMultiplier(GA), 1, 1e-9) and inventory:GetCount(GA, "InsulatedCoat") == 1)

	local fullF = register(makeMock("FullEquip", 0, 4, 0))
	inventory:AddItem(fullF, "RustyAxe", 11) -- knife + 11 axes = 12 pack slots (Rusty Axe also equipped)
	resetBucket(fullF)
	local okE9, msgE9 = interaction:HandleEquipRequest(fullF, nil, "Tool")
	check("unequip fails when the pack is full", okE9 == false and contains(msgE9, "حقيبتك ممتلئة") and inventory:GetEquipped(fullF, "Tool") == "RustyAxe", msgE9)

	-- ===== B. Gathering: tool effects, node kinds ================================
	resetBucket(GA)
	local okG1, msgG1 = interaction:HandleRequest(GA, "Gather", "test_node_wood")
	check("gather wood with Rusty Axe: +1", okG1 == true and inventory:GetCount(GA, "Wood") == 1 and resource:GetNode("test_node_wood").remaining == 3 and contains(msgG1, "جمعت خشب (+1)."), msgG1)
	local okG2, msgG2 = interaction:HandleRequest(GA, "Gather", "test_node_wood")
	check("gather cooldown applies", okG2 == false and contains(msgG2, "لحظة"), msgG2)
	task.wait(0.95)
	local okG3 = interaction:HandleRequest(GA, "Gather", "test_node_wood")
	check("Rusty Axe cooldown (0.9 s) passes after 0.95 s", okG3 == true and inventory:GetCount(GA, "Wood") == 2)
	inventory:AddItem(GA, "ReinforcedAxe", 1)
	resetBucket(GA)
	interaction:HandleEquipRequest(GA, "ReinforcedAxe", nil)
	task.wait(1.15)
	resetBucket(GA)
	local okG4, msgG4 = interaction:HandleRequest(GA, "Gather", "test_node_wood")
	local woodNode = resource:GetNode("test_node_wood")
	check("Reinforced Axe gathers +2 (node had 2 uses left) and depletes it",
		okG4 == true and inventory:GetCount(GA, "Wood") == 4 and woodNode.remaining == 0 and woodNode.depleted == true and contains(msgG4, "جمعت خشب (+2).") and woodNode.prompt.Enabled == false, msgG4)

	move(GA, 22, 4, 20)
	task.wait(1.15)
	resetBucket(GA)
	local okG5, msgG5 = interaction:HandleRequest(GA, "Gather", "test_node_stone")
	check("stone node yields Stone (+1) regardless of axe", okG5 == true and inventory:GetCount(GA, "Stone") == 1 and resource:GetNode("test_node_stone").remaining == 4 and contains(msgG5, "جمعت حجر (+1)."), msgG5)
	task.wait(0.3)
	local okG6 = interaction:HandleRequest(GA, "Gather", "test_node_stone")
	check("stone gather cooldown (1.6 s) blocks a quick second try", okG6 == false and inventory:GetCount(GA, "Stone") == 1)

	move(GA, -18, 4, 20)
	task.wait(1.3)
	local okG7 = interaction:HandleRequest(GA, "Gather", "test_node_berry")
	check("berry bush yields Berries (+1)", okG7 == true and inventory:GetCount(GA, "Berries") == 1 and resource:GetNode("test_node_berry").remaining == 2)
	task.wait(1.05)
	local okG8 = interaction:HandleRequest(GA, "Gather", "test_node_berry")
	check("berry bush can be picked after its 1.0 s cooldown", okG8 == true and inventory:GetCount(GA, "Berries") == 2 and resource:GetNode("test_node_berry").remaining == 1)

	-- ===== C. Survival insulation ===============================================
	local S1 = register(makeMock("CoatTester", 400, 4, 400))
	inventory:AddItem(S1, "InsulatedCoat", 1)
	interaction:HandleEquipRequest(S1, "InsulatedCoat", nil)
	local stS1 = survival:GetState(S1)
	stS1.warmth = 100; stS1.hunger = 50; stS1.health = 100; stS1.alive = true
	sim(S1, 10, calm())
	check("Insulated Coat reduces warmth loss by 25% (-1.2 per 10 s of calm exposure)", approx(stS1.warmth, 98.8, 0.001) and approx(stS1.warmthRate, -0.12, 0.0001), string.format("warmth=%.3f rate=%.4f", stS1.warmth, stS1.warmthRate))
	interaction:HandleEquipRequest(S1, nil, "Outerwear")
	sim(S1, 10, calm())
	check("without coat warmth loss returns to -1.6 per 10 s", approx(stS1.warmth, 97.2, 0.001) and approx(stS1.warmthRate, -0.16, 0.0001), string.format("warmth=%.3f rate=%.4f", stS1.warmth, stS1.warmthRate))

	-- ===== D. Campfire light for cooking ========================================
	local CK = register(makeMock("Cook", 0, 4, 8))
	resetBucket(GA)
	move(GA, 0, 4, 8)
	interaction:HandleRequest(GA, "Light", "test_fire_a")
	check("campfire lit for cooking tests", fireStation.lit == true and approx(fireStation.fuel, 90, 0.5))

	-- ===== E. Cooking (Campfire recipes, 3 s) ====================================
	inventory:AddItem(CK, "RawFish", 1)
	inventory:AddItem(CK, "RawRabbitMeat", 2)
	inventory:AddItem(CK, "RawVenison", 1)
	move(CK, 0, 4, 21) -- near the workbench only, not the fire
	resetBucket(CK)
	local okC0, msgC0 = interaction:HandleCraftRequest(CK, "cooked_rabbit")
	check("cooking away from a lit campfire is rejected", okC0 == false and contains(msgC0, "نار مشتعلة") and inventory:GetCount(CK, "RawRabbitMeat") == 2, msgC0)

	move(CK, 0, 4, 8)
	resetBucket(CK)
	local okC1, msgC1 = interaction:HandleCraftRequest(CK, "cooked_rabbit")
	check("cooking starts: raw meat consumed immediately, job active", okC1 == true and inventory:GetCount(CK, "RawRabbitMeat") == 1 and inventory:GetCount(CK, "CookedMeat") == 0 and craft:GetClientState(CK) ~= nil, msgC1)
	local jobState = craft:GetClientState(CK)
	check("craft state exposes recipe and remaining time", jobState ~= nil and jobState.recipeId == "cooked_rabbit" and jobState.remaining > 2.0 and jobState.duration == 3.0, jobState and string.format("%s %.2f", jobState.recipeId, jobState.remaining))
	local okC2, msgC2 = interaction:HandleCraftRequest(CK, "cooked_fish")
	check("only one cooking job per player", okC2 == false and contains(msgC2, "تطبخ شيئًا بالفعل") and inventory:GetCount(CK, "RawFish") == 1, msgC2)
	resetBucket(CK)
	local okX1, msgX1 = interaction:HandleCraftRequest(CK, "not_a_recipe")
	check("unknown recipe rejected", okX1 == false and contains(msgX1, "غير متاحة"), msgX1)
	resetBucket(CK)
	local okX2 = interaction:HandleCraftRequest(CK, "bad id!")
	check("malformed recipe id rejected", okX2 == false)
	resetBucket(CK)
	local okX3 = interaction:HandleCraftRequest(CK, 123)
	check("non-string recipe id rejected", okX3 == false)
	task.wait(3.25)
	check("after 3 s: Cooked Meat granted, job cleared", inventory:GetCount(CK, "CookedMeat") == 1 and craft:GetClientState(CK) == nil and inventory:GetCount(CK, "RawRabbitMeat") == 1)
	resetBucket(CK)
	local okC3 = interaction:HandleCraftRequest(CK, "cooked_venison")
	task.wait(3.25)
	check("raw venison cooks into 2 Cooked Meat", okC3 == true and inventory:GetCount(CK, "CookedMeat") == 3 and inventory:GetCount(CK, "RawVenison") == 0, tostring(inventory:GetCount(CK, "CookedMeat")))
	resetBucket(CK)
	local okC4 = interaction:HandleCraftRequest(CK, "cooked_fish")
	task.wait(3.25)
	check("raw fish cooks into Cooked Fish", okC4 == true and inventory:GetCount(CK, "CookedFish") == 1 and inventory:GetCount(CK, "RawFish") == 0)
	-- a second player with no raw food
	local CK2 = register(makeMock("CookEmpty", 0, 4, 8))
	resetBucket(CK2)
	local okC5, msgC5 = interaction:HandleCraftRequest(CK2, "cooked_fish")
	check("cooking without ingredients is rejected", okC5 == false and contains(msgC5, "ينقصك سمك نيء"), msgC5)
	-- pack-full pre-check when the raw stack would not free its slot
	local FULL = register(makeMock("FullPack", 0, 4, 8))
	inventory:AddItem(FULL, "RawRabbitMeat", 3)
	inventory:AddItem(FULL, "RustyAxe", 11) -- knife + raw stack + 11 axes? (knife 1 + raw 1 + 10 axes = 12 slots)
	resetBucket(FULL)
	local okC6, msgC6 = interaction:HandleCraftRequest(FULL, "cooked_rabbit")
	check("cooking is rejected before consuming when the output cannot fit", okC6 == false and contains(msgC6, "حقيبتك ممتلئة") and inventory:GetCount(FULL, "RawRabbitMeat") == 3, msgC6)

	-- ===== F. Workbench crafting ================================================
	local CB = register(makeMock("Crafter", 0, 4, 21))
	inventory:AddItem(CB, "Cloth", 3)
	inventory:AddItem(CB, "Hide", 2)
	inventory:AddItem(CB, "Wood", 2)
	inventory:AddItem(CB, "Rope", 1)
	inventory:AddItem(CB, "ScrapMetal", 2)
	inventory:AddItem(CB, "Berries", 2)
	move(CB, 0, 4, 8) -- away from bench
	resetBucket(CB)
	local okB0, msgB0 = interaction:HandleCraftRequest(CB, "rope")
	check("workbench recipe away from a bench is rejected", okB0 == false and contains(msgB0, "طاولة العمل") and inventory:GetCount(CB, "Rope") == 1 and inventory:GetCount(CB, "Cloth") == 3, msgB0)

	move(CB, 0, 4, 21)
	resetBucket(CB)
	local okB1, msgB1 = interaction:HandleCraftRequest(CB, "rope")
	check("craft Rope at bench: Cloth 3->1, Rope 1->2", okB1 == true and inventory:GetCount(CB, "Cloth") == 1 and inventory:GetCount(CB, "Rope") == 2 and contains(msgB1, "صنعت حبل."), msgB1)
	resetBucket(CB)
	local okB2, msgB2 = interaction:HandleCraftRequest(CB, "insulated_coat")
	check("missing ingredients rejected atomically (coat needs 3 Cloth)", okB2 == false and contains(msgB2, "ينقصك قماش (تحتاج 3)") and inventory:GetCount(CB, "Hide") == 2 and inventory:GetCount(CB, "Cloth") == 1, msgB2)
	resetBucket(CB)
	local okB3, msgB3 = interaction:HandleCraftRequest(CB, "fishing_rod")
	check("craft Fishing Rod: Wood 2->0, Rope 2->1, rod added", okB3 == true and inventory:GetCount(CB, "Wood") == 0 and inventory:GetCount(CB, "Rope") == 1 and inventory:GetCount(CB, "FishingRod") == 1, msgB3)
	resetBucket(CB)
	local okB4, msgB4 = interaction:HandleCraftRequest(CB, "medkit")
	check("medkit rejected (needs 2 Cloth, have 1) without consuming", okB4 == false and contains(msgB4, "ينقصك قماش (تحتاج 2)") and inventory:GetCount(CB, "Berries") == 2, msgB4)
	resetBucket(CB)
	local okB5, msgB5 = interaction:HandleCraftRequest(CB, "reinforced_axe")
	check("craft Reinforced Axe consumes the EQUIPPED Rusty Axe + Scrap 2 + Rope 1",
		okB5 == true and inventory:GetEquipped(CB, "Tool") == false and inventory:GetCount(CB, "RustyAxe") == 0 and inventory:GetCount(CB, "ScrapMetal") == 0 and inventory:GetCount(CB, "Rope") == 0 and inventory:GetCount(CB, "ReinforcedAxe") == 1, msgB5)
	resetBucket(CB)
	interaction:HandleEquipRequest(CB, "ReinforcedAxe", nil)
	local cbEffects = inventory:GetToolEffects(CB)
	check("equipped Reinforced Axe gives GatherYield 2 / GatherCooldown 1.1 / HuntDamage 3",
		cbEffects.GatherYield == 2 and cbEffects.GatherCooldown == 1.1 and cbEffects.HuntDamage == 3)

	-- ===== G. Consumables (RequestUse) ===========================================
	resetBucket(CK)
	local sCK = survival:GetState(CK)
	sCK.hunger = 50; sCK.health = 60
	inventory:AddItem(CK, "Medkit", 1)
	inventory:AddItem(CK, "CookedMeat", 1)
	local okU1, msgU1 = interaction:HandleUseRequest(CK, "CookedMeat")
	check("eat Cooked Meat: hunger 50 -> 95, item consumed", okU1 == true and approx(sCK.hunger, 95, 0.001) and inventory:GetCount(CK, "CookedMeat") == 3 and contains(msgU1, "شبع +45"), msgU1)
	resetBucket(CK)
	local okU2, msgU2 = interaction:HandleUseRequest(CK, "CookedMeat")
	check("hunger clamps at 100 and reports only the applied amount", okU2 == true and sCK.hunger == 100 and contains(msgU2, "شبع +5"), msgU2)
	resetBucket(CK)
	local okU3, msgU3 = interaction:HandleUseRequest(CK, "Medkit")
	check("use Medkit: health 60 -> 100, humanoid synced", okU3 == true and sCK.health == 100 and CK._humanoid.Health == 100 and inventory:GetCount(CK, "Medkit") == 0 and contains(msgU3, "صحة +40"), msgU3)
	resetBucket(CK)
	inventory:AddItem(CK, "Medkit", 1)
	local okU4, msgU4 = interaction:HandleUseRequest(CK, "Medkit")
	check("Medkit refused at full health without consuming", okU4 == false and contains(msgU4, "لست مصابًا") and inventory:GetCount(CK, "Medkit") == 1, msgU4)
	resetBucket(CK)
	inventory:AddItem(CK, "Berries", 1)
	local okU5, msgU5 = interaction:HandleUseRequest(CK, "Berries")
	check("food refused at full hunger without consuming", okU5 == false and contains(msgU5, "لست جائعًا") and inventory:GetCount(CK, "Berries") == 1, msgU5)
	resetBucket(CK)
	sCK.hunger = 30
	inventory:AddItem(CK, "RawFish", 1)
	local okU6, msgU6 = interaction:HandleUseRequest(CK, "RawFish")
	check("raw fish can be eaten for a small restore (+6)", okU6 == true and approx(sCK.hunger, 36, 0.001) and inventory:GetCount(CK, "RawFish") == 0, msgU6)
	resetBucket(CK)
	local okU7, msgU7 = interaction:HandleUseRequest(CK, "Wood")
	check("non-consumable use rejected", okU7 == false and contains(msgU7, "لا يمكن استخدام"), msgU7)
	resetBucket(CK)
	local okU8, msgU8 = interaction:HandleUseRequest(CK, "RawVenison")
	check("using an item you do not have is rejected", okU8 == false and contains(msgU8, "ليس لديك لحم غزال نيء"), msgU8)
	resetBucket(CK)
	local okU9 = interaction:HandleUseRequest(CK, 123)
	local okU10 = interaction:HandleUseRequest(CK, "bad id!")
	check("invalid use payloads rejected", okU9 == false and okU10 == false)

	-- ===== H. Loot containers ====================================================
	local LA = register(makeMock("LooterA", 30, 4, 3.5))
	local LB = register(makeMock("LooterB", 30, 4, 3.5))
	resetBucket(LA); resetBucket(LB)
	local invA0 = 0
	local totalBeforeA = 0
	for _, id in ipairs(expectedIds) do totalBeforeA += inventory:GetCount(LA, id) end
	local okL1, msgL1 = interaction:HandleRequest(LA, "Loot", "test_crate_a")
	local crateA = loot:GetContainer("test_crate_a")
	local totalAfterA = 0
	for _, id in ipairs(expectedIds) do totalAfterA += inventory:GetCount(LA, id) end
	check("first claimant loots the crate (items granted, toast lists Found)", okL1 == true and contains(msgL1, "وجدت: ") and totalAfterA > totalBeforeA and crateA.looted == true and crateA.model:GetAttribute("Looted") == true, msgL1)
	check("looted crate disables its prompt and fades visuals", crateA.prompt.Enabled == false and crateA.fadeParts[1] ~= nil and crateA.fadeParts[1].part.Transparency >= 0.6)
	resetBucket(LB)
	local countLB = inventory:GetInventory(LB).version
	local okL2, msgL2 = interaction:HandleRequest(LB, "Loot", "test_crate_a")
	check("second player gets nothing from the same crate (single claimant)", okL2 == false and contains(msgL2, "لقد أخذت ما في هذا الصندوق") and inventory:GetInventory(LB).version == countLB, msgL2)
	-- cannot loot from far away
	crateA.looted = false; crateA.respawnAt = 0; loot:_applyState(crateA)
	move(LB, 100, 4, 100)
	resetBucket(LB)
	local okL3, msgL3 = interaction:HandleRequest(LB, "Loot", "test_crate_a")
	check("loot from far away rejected, crate stays unlooted", okL3 == false and contains(msgL3, "اقترب أكثر") and crateA.looted == false, msgL3)
	-- respawn after timer
	crateA.looted = true; crateA.respawnAt = os.clock() - 1; loot:_applyState(crateA)
	loot._lastTick = os.clock() - 1
	loot:_step()
	check("crate restocks after its respawn timer", crateA.looted == false and crateA.model:GetAttribute("Looted") == false and crateA.prompt.Enabled == true)
	move(LB, 30, 4, 3.5)
	resetBucket(LB)
	local okL4, msgL4 = interaction:HandleRequest(LB, "Loot", "test_crate_a")
	check("after restock another player can loot", okL4 == true and crateA.looted == true, msgL4)
	-- full pack cannot loot
	local FULLP = register(makeMock("FullLooter", 30, 4, -6.5))
	inventory:AddItem(FULLP, "RustyAxe", 11)
	resetBucket(FULLP)
	local okL5, msgL5 = interaction:HandleRequest(FULLP, "Loot", "test_crate_b")
	check("full pack rejects looting and the crate stays unlooted", okL5 == false and contains(msgL5, "حقيبتك ممتلئة") and loot:GetContainer("test_crate_b").looted == false, msgL5)
	-- rarity distribution sanity (server-only rolls)
	local rng = Random.new(1234)
	local rarityCount = { Common = 0, Uncommon = 0, Rare = 0, Epic = 0, Legendary = 0, Mythic = 0 }
	local totalItems, unavailableSeen = 0, 0
	for _ = 1, 2000 do
		for _, entry in ipairs(loot:RollContainer("Early", rng)) do
			local def = ItemDefinitions.Get(entry.id)
			if not def or def.Available ~= true then
				unavailableSeen += 1
			else
				rarityCount[def.Rarity] = (rarityCount[def.Rarity] or 0) + 1
				totalItems += 1
			end
		end
	end
	local commonPct = rarityCount.Common / totalItems * 100
	local uncommonPct = rarityCount.Uncommon / totalItems * 100
	local rarePct = rarityCount.Rare / totalItems * 100
	check("2000 loot rolls never include deferred/unavailable items", unavailableSeen == 0, tostring(unavailableSeen))
	check("early crate distribution is mostly Common with some Uncommon/Rare (75/20/4 weights, fallbacks applied)",
		commonPct > 68 and commonPct < 84 and uncommonPct > 12 and uncommonPct < 28 and rarePct > 1.5 and rarePct < 8 and rarityCount.Epic == 0 and rarityCount.Legendary == 0 and rarityCount.Mythic == 0,
		string.format("C=%.1f%% U=%.1f%% R=%.1f%% E=%d L=%d M=%d", commonPct, uncommonPct, rarePct, rarityCount.Epic, rarityCount.Legendary, rarityCount.Mythic))

	-- ===== I. Wildlife ============================================================
	local rabbit = wildlife:GetAnimal("test_rabbit")
	local deer = wildlife:GetAnimal("test_deer")
	check("animals discovered with prompts and attributes", rabbit ~= nil and deer ~= nil and rabbit.health == 2 and deer.health == 5 and rabbit.prompt ~= nil and rabbit.model:GetAttribute("Health") == 2)
	-- AI: flee when a player is near, then rest, then wander
	if rabbit then
		-- Deterministic alert check: inject a virtual nearby player instead of moving the real one.
		local originalNearest = wildlife._nearestPlayerPosition
		wildlife._nearestPlayerPosition = function(_, position, maxDistance)
			local fake = Vector3.new(-34, 0, -20)
			if (Vector3.new(position.X, 0, position.Z) - fake).Magnitude <= maxDistance then
				return fake
			end
			return nil
		end
		local before = rabbit.position
		wildlife:_step(os.clock(), 0.2)
		local afterPos = rabbit.position
		check("rabbit flees when a living player is within alert distance", rabbit.state == "Flee" and rabbit.model:GetAttribute("State") == "Flee" and (afterPos - before).Magnitude > 0.5, string.format("state=%s moved=%.2f", tostring(rabbit.state), (afterPos - before).Magnitude))
		wildlife._nearestPlayerPosition = function() return nil end
		local future = os.clock() + 10
		wildlife:_step(future, 0.2)
		check("fleeing ends in Rest after FleeDuration", rabbit.state == "Rest")
		wildlife:_step(future + 5, 0.2)
		check("Rest returns to Wander", rabbit.state == "Wander")
		wildlife._nearestPlayerPosition = originalNearest
		rabbit.position = Vector3.new(-40, 0, -20)
		wildlife:_applyPose(rabbit)
		rabbit.state = "Rest"
		rabbit.stateUntil = os.clock() + 9999
	end
	-- no-tool hunter
	local H2 = register(makeMock("BareHands", -58.5, 4, -20))
	interaction:HandleEquipRequest(H2, nil, "Tool")
	check("unequipped hunter has no tool effects", inventory:GetEquipped(H2, "Tool") == false and next(inventory:GetToolEffects(H2)) == nil)
	-- knife hunter
	local H1 = register(makeMock("KnifeHunter", -38.5, 4, -20))
	interaction:HandleEquipRequest(H1, "WornKnife", nil)
	-- full-pack hunter
	local H3 = register(makeMock("FullHunter", -38.5, 4, -20))
	inventory:AddItem(H3, "RustyAxe", 11) -- knife + 11 axes = full 12 slots, Rusty Axe equipped
	-- far hunter
	local HFAR = register(makeMock("FarHunter", 100, 4, 100))
	resetBucket(HFAR)
	local okH0, msgH0 = interaction:HandleRequest(HFAR, "Hunt", "test_rabbit")
	check("hunting from far away is rejected", okH0 == false and contains(msgH0, "اقترب أكثر من الحيوان") and rabbit.health == 2, msgH0)
	-- full pack: lethal blow refused BEFORE damage
	resetBucket(H3)
	local okH1, msgH1 = interaction:HandleRequest(H3, "Hunt", "test_rabbit")
	check("lethal blow refused when the meat cannot fit (rabbit unharmed)", okH1 == false and contains(msgH1, "حقيبتك ممتلئة") and rabbit.health == 2 and rabbit.state ~= "Dead", msgH1)
	-- knife hunter one-shots the rabbit (2 dmg vs 2 HP)
	resetBucket(H1)
	local meatBefore = inventory:GetCount(H1, "RawRabbitMeat")
	local hideBefore = inventory:GetCount(H1, "Hide")
	local okH2, msgH2 = interaction:HandleRequest(H1, "Hunt", "test_rabbit")
	local meatAfter = inventory:GetCount(H1, "RawRabbitMeat")
	check("Worn Knife (2 dmg) kills a 2 HP rabbit in one strike and grants meat",
		okH2 == true and rabbit.health == 0 and rabbit.state == "Dead" and contains(msgH2, "اصطدت أرنب: لحم أرنب نيء") and meatAfter >= meatBefore + 1 and meatAfter <= meatBefore + 2, msgH2)
	check("dead animal hides, disables prompt and updates attributes", rabbit.body.Transparency == 1 and rabbit.prompt.Enabled == false and rabbit.model:GetAttribute("State") == "Dead" and rabbit.model:GetAttribute("Health") == 0)
	local okH3, msgH3 = interaction:HandleRequest(H1, "Hunt", "test_rabbit")
	check("hunting a dead animal is rejected", okH3 == false and contains(msgH3, "اختفى بالفعل"), msgH3)
	-- respawn
	rabbit.deadUntil = os.clock() - 1
	wildlife:_step(os.clock(), 0.2)
	check("rabbit respawns near home after RespawnSeconds with full HP and visibility",
		rabbit.state == "Rest" and rabbit.health == 2 and rabbit.body.Transparency == 0 and rabbit.prompt.Enabled == true and rabbit.model:GetAttribute("Health") == 2 and (rabbit.position - rabbit.homePosition).Magnitude <= 6.01,
		string.format("state=%s hp=%d dist=%.2f", tostring(rabbit.state), rabbit.health, (rabbit.position - rabbit.homePosition).Magnitude))
	rabbit.stateUntil = os.clock() + 9999
	-- deer: bare-hand 1 dmg, cooldown, then knife combos
	resetBucket(H2)
	local okH4, msgH4 = interaction:HandleRequest(H2, "Hunt", "test_deer")
	check("bare-hand strike deals 1 damage (deer 5 -> 4) and starts flee", okH4 == true and deer.health == 4 and contains(msgH4, "أصبت غزال (الصحة 4/5)") and deer.state == "Flee", msgH4)
	local okH5, msgH5 = interaction:HandleRequest(H2, "Hunt", "test_deer")
	check("hunt hit cooldown blocks an immediate second strike", okH5 == false and contains(msgH5, "لحظة") and deer.health == 4, msgH5)
	deer.position = Vector3.new(-60, 0, -20); deer.state = "Rest"; deer.stateUntil = os.clock() + 9999
	task.wait(0.7)
	resetBucket(H1)
	move(H1, -58.5, 4, -20)
	local okH6, msgH6 = interaction:HandleRequest(H1, "Hunt", "test_deer")
	check("knife strike on deer: 4 -> 2", okH6 == true and deer.health == 2 and contains(msgH6, "أصبت غزال (الصحة 2/5)"), msgH6)
	deer.position = Vector3.new(-60, 0, -20); deer.state = "Rest"; deer.stateUntil = os.clock() + 9999
	task.wait(0.7)
	resetBucket(H1)
	local venisonBefore = inventory:GetCount(H1, "RawVenison")
	local okH7, msgH7 = interaction:HandleRequest(H1, "Hunt", "test_deer")
	check("lethal knife strike on deer grants Raw Venison x2 and Hide x1",
		okH7 == true and deer.health == 0 and deer.state == "Dead" and inventory:GetCount(H1, "RawVenison") == venisonBefore + 2 and inventory:GetCount(H1, "Hide") >= hideBefore + 1 and contains(msgH7, "لحم غزال نيء ×2") and contains(msgH7, "جلد"),
		msgH7)
	-- unknown animal
	resetBucket(H1)
	local okH8, msgH8 = interaction:HandleRequest(H1, "Hunt", "no_such_animal")
	check("hunting an unknown animal is rejected", okH8 == false and contains(msgH8, "لا يوجد شيء لاصطياده"), msgH8)

	-- ===== J. Fishing ==============================================================
	local F1 = register(makeMock("Fisher1", 50, 4, 48.2))
	local F2 = register(makeMock("Fisher2", 50, 4, 48.2))
	local F3 = register(makeMock("NoRod", 50, 4, 48.2))
	resetBucket(F3)
	local okF0, msgF0 = interaction:HandleRequest(F3, "Fish", "test_spot_a")
	check("fishing without a Fishing Rod equipped is rejected", okF0 == false and contains(msgF0, "جهّز صنارة صيد"), msgF0)
	inventory:AddItem(F1, "FishingRod", 1); interaction:HandleEquipRequest(F1, "FishingRod", nil)
	inventory:AddItem(F2, "FishingRod", 1); interaction:HandleEquipRequest(F2, "FishingRod", nil)
	local spotA = fishing:GetSpot("test_spot_a")
	resetBucket(F1); resetBucket(F2)
	fishing._rng = { NextNumber = function() return 0.01 end } -- always success + extra fish
	local okF1, msgF1 = interaction:HandleRequest(F1, "Fish", "test_spot_a")
	check("cast starts: spot becomes busy (attribute + prompt state), casting toast", okF1 == true and contains(msgF1, "ألقيت الصنارة") and spotA.busy == true and spotA.model:GetAttribute("Busy") == true, msgF1)
	local okF2, msgF2 = interaction:HandleRequest(F2, "Fish", "test_spot_a")
	check("second player cannot use a busy fishing hole", okF2 == false and contains(msgF2, "مستخدم بالفعل"), msgF2)
	local okF3, msgF3 = interaction:HandleRequest(F1, "Fish", "test_spot_a")
	check("same player cannot start a second cast", okF3 == false and contains(msgF3, "تصطاد بالفعل"), msgF3)
	task.wait(2.9)
	check("cast completes with success: 2 Raw Fish granted (extra-fish roll), spot freed", inventory:GetCount(F1, "RawFish") == 2 and spotA.busy == false and spotA.model:GetAttribute("Busy") == false, tostring(inventory:GetCount(F1, "RawFish")))
	resetBucket(F1)
	local okF4, msgF4 = interaction:HandleRequest(F1, "Fish", "test_spot_a")
	check("per-player fishing cooldown after a catch (4 s)", okF4 == false and contains(msgF4, "تعود الأسماك"), msgF4)
	-- miss path + cooldown
	fishing._playerCooldowns[F1] = nil
	fishing._rng = { NextNumber = function() return 0.99 end }
	resetBucket(F1)
	local okF5 = interaction:HandleRequest(F1, "Fish", "test_spot_a")
	task.wait(2.9)
	check("missed catch grants nothing and frees the spot", okF5 == true and inventory:GetCount(F1, "RawFish") == 2 and spotA.busy == false)
	resetBucket(F1)
	local okF6, msgF6 = interaction:HandleRequest(F1, "Fish", "test_spot_a")
	check("miss cooldown (2 s) blocks an immediate recast", okF6 == false and contains(msgF6, "تعود الأسماك"), msgF6)
	-- moving away cancels the catch
	fishing._playerCooldowns[F1] = nil
	fishing._rng = { NextNumber = function() return 0.01 end }
	resetBucket(F1)
	local okF7 = interaction:HandleRequest(F1, "Fish", "test_spot_a")
	move(F1, 200, 4, 200)
	task.wait(2.9)
	check("walking away during the cast cancels the catch (no fish, spot freed)", okF7 == true and inventory:GetCount(F1, "RawFish") == 2 and spotA.busy == false and spotA.model:GetAttribute("Busy") == false)
	-- unknown spot
	resetBucket(F1)
	local okF8, msgF8 = interaction:HandleRequest(F1, "Fish", "no_such_spot")
	check("unknown fishing spot rejected", okF8 == false and contains(msgF8, "لا يوجد مكان صيد"), msgF8)

	-- ===== K. Shared rate limit across all remotes ==================================
	local RL = register(makeMock("RateLimited", 400, 4, 400))
	resetBucket(RL)
	local results = {}
	results[1] = interaction:HandleRequest(RL, "Gather", "missing_node")
	results[2] = interaction:HandleCraftRequest(RL, "rope")
	results[3] = interaction:HandleUseRequest(RL, "Berries")
	results[4] = interaction:HandleEquipRequest(RL, "Wood", nil) -- non-gear item: fails but costs a token
	results[5] = interaction:HandleRequest(RL, "Gather", "missing_node")
	results[6] = interaction:HandleUseRequest(RL, "Wood")
	local _, msg7 = interaction:HandleRequest(RL, "Gather", "missing_node")
	local firstSixAccepted = true
	for i = 1, 6 do
		if results[i] ~= false then firstSixAccepted = false end
	end
	check("one token bucket is shared by interact/craft/use/equip (6 then blocked)", firstSixAccepted and msg7 == "تمهّل! أنت تتحرك بسرعة كبيرة.", tostring(msg7))
	local _, msg8 = interaction:HandleEquipRequest(RL, "WornKnife", nil)
	check("equip requests are rate limited too", msg8 == "تمهّل! أنت تتحرك بسرعة كبيرة.", tostring(msg8))
end

-- Run + cleanup ---------------------------------------------------------------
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
-- Restore live folders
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
local realPlayer = Players:GetPlayers()[1]
local realRoot = realPlayer and realPlayer.Character and realPlayer.Character:FindFirstChild("HumanoidRootPart")
if realRoot then
	realRoot.CFrame = CFrame.new(0, 6, 28)
end
table.insert(out, string.format("RESULT: %d passed, %d failed%s", passCount, failCount, ok and "" or (" | harness error: " .. tostring(result))))
return table.concat(out, "\n")
