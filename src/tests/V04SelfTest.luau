-- V04SelfTest.luau — FROSTBOUND v0.4 feature checks (no fixture folders, no yields needed):
-- day/night resolver + weather snapshot fields, distant-area natural reset sweep, Hideout loot
-- tier (richer rolls incl. Flashlight), starter Flashlight equip/unequip, Arabic item labels.
-- HOW TO RUN (Server playtest): print(require(game:GetService("ServerScriptService").Tests.V04SelfTest))

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ItemDefinitions = require(Shared:WaitForChild("ItemDefinitions"))
local S = ServerScriptService.Services
local WeatherService = require(S.WeatherService)
local InventoryService = require(S.InventoryService)
local LootService = require(S.LootService)
local RegionResetService = require(S.RegionResetService)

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
local function makeMock(name)
	return { Name = name, Character = nil, CharacterAdded = makeSignal() }
end

-- A. Day/night cycle resolver ---------------------------------------------------------------
local DN = GameConfig.DayNight
check("day/night config sums to CycleSeconds (420)", DN.DaySeconds + DN.DuskSeconds + DN.NightSeconds + DN.DawnSeconds == DN.CycleSeconds and DN.CycleSeconds == 420)
local d0 = WeatherService.ResolveDayNight(0)
check("t=0 starts at Day 06:00, daylight 1, label نهار", d0.phase == "Day" and approx(d0.clockHour, 6, 1e-6) and d0.daylight == 1 and d0.isNight == false and d0.label == "نهار", d0.label)
local d1 = WeatherService.ResolveDayNight(110)
check("t=110 (midday) -> clock 12:00", d1.phase == "Day" and approx(d1.clockHour, 12, 1e-6) and d1.isNight == false, tostring(d1.clockHour))
local d2 = WeatherService.ResolveDayNight(220)
check("t=220 starts Dusk 18:00 (daylight 1)", d2.phase == "Dusk" and approx(d2.clockHour, 18, 1e-6) and approx(d2.daylight, 1, 1e-6) and d2.label == "غروب" and d2.isNight == false, d2.label)
local d3 = WeatherService.ResolveDayNight(240)
check("t=240 mid-Dusk -> clock 19:30, daylight 0.5, not yet night", d3.phase == "Dusk" and approx(d3.clockHour, 19.5, 1e-6) and approx(d3.daylight, 0.5, 1e-6) and d3.isNight == false)
local d4 = WeatherService.ResolveDayNight(258)
check("t=258 late Dusk (daylight 0.05) counts as night", d4.phase == "Dusk" and d4.daylight < 0.35 and d4.isNight == true)
local d5 = WeatherService.ResolveDayNight(260)
check("t=260 starts Night 21:00, daylight 0, isNight, label ليل", d5.phase == "Night" and approx(d5.clockHour, 21, 1e-6) and d5.daylight == 0 and d5.isNight == true and d5.label == "ليل", d5.label)
local d6 = WeatherService.ResolveDayNight(320)
check("t=320 mid-Night wraps past midnight (01:00)", d6.phase == "Night" and approx(d6.clockHour, 1, 1e-6) and d6.isNight == true, tostring(d6.clockHour))
local d7 = WeatherService.ResolveDayNight(380)
check("t=380 starts Dawn 05:00, daylight 0, label فجر", d7.phase == "Dawn" and approx(d7.clockHour, 5, 1e-6) and d7.daylight == 0 and d7.label == "فجر" and d7.isNight == true, d7.label)
local d8 = WeatherService.ResolveDayNight(400)
check("t=400 mid-Dawn -> 05:30, daylight 0.5, no longer night", d8.phase == "Dawn" and approx(d8.clockHour, 5.5, 1e-6) and approx(d8.daylight, 0.5, 1e-6) and d8.isNight == false)
local d9 = WeatherService.ResolveDayNight(420)
check("t=420 wraps to Day 06:00", d9.phase == "Day" and approx(d9.clockHour, 6, 1e-6) and d9.daylight == 1)
local d10 = WeatherService.ResolveDayNight(420 * 3 + 110)
check("cycle repeats every 420 s", d10.phase == "Day" and approx(d10.clockHour, 12, 1e-6))

-- A2. Weather snapshot carries day/night fields ---------------------------------------------
local weather = WeatherService.new({})
weather._elapsed = 300 -- Storm phase, night
weather._timeScale = 1
weather._rng = {
	NextNumber = function() return 0.99 end,
	NextInteger = function(_, a, _b) return a end,
}
weather._snapRolledCycle = 1
weather._snapCycle = 0
local w = weather:_buildWeather()
check("snapshot at t=300 is Storm + Night with Arabic labels",
	w.phaseId == "Storm" and w.dayPhase == "Night" and w.isNight == true and w.daylight == 0 and w.dayLabel == "ليل" and w.label == "عاصفة ثلجية" and approx(w.timeOfDay, 23.6667, 0.01),
	string.format("%s %s %.2f", tostring(w.phaseId), tostring(w.dayPhase), tonumber(w.timeOfDay) or -1))
weather._elapsed = 60
local w2 = weather:_buildWeather()
check("snapshot at t=60 is Calm + Day (dayLabel نهار, isNight false)", w2.phaseId == "Calm" and w2.dayPhase == "Day" and w2.isNight == false and w2.dayLabel == "نهار" and approx(w2.timeOfDay, 6 + 12 * 60 / 220, 0.01))

-- B. Distant-area natural reset sweep ---------------------------------------------------------
local nodes = {
	{ id = "n1", position = Vector3.new(0, 2, 0), depleted = true, remaining = 0, maxUses = 4 },
	{ id = "n2", position = Vector3.new(20, 2, 5), depleted = true, remaining = 1, maxUses = 4 },
	{ id = "n3", position = Vector3.new(0, 2, 10), depleted = false, remaining = 4, maxUses = 4 },
	{ id = "n4", position = Vector3.new(500, 2, 0), depleted = false, remaining = 2, maxUses = 4 },
}
local containers = {
	{ id = "c1", position = Vector3.new(0, 1, 30), looted = true },
	{ id = "c2", position = Vector3.new(420, 1, -420), looted = true },
	{ id = "c3", position = Vector3.new(-500, 1, 0), looted = false },
}
local animals = {
	{ id = "a1", position = Vector3.new(0, 0, 40), state = "Dead", homePosition = Vector3.new(0, 0, 40) },
	{ id = "a2", position = Vector3.new(-500, 0, 0), state = "Dead", homePosition = Vector3.new(-500, 0, 0) },
	{ id = "a3", position = Vector3.new(600, 0, 600), state = "Wander", homePosition = Vector3.new(600, 0, 600) },
}
local mockServices = {
	ResourceService = {
		GetNodes = function() return nodes end,
		ResetNode = function(_, node)
			if node.depleted or node.remaining < node.maxUses then
				node.depleted = false
				node.remaining = node.maxUses
				return true
			end
			return false
		end,
	},
	LootService = {
		GetContainers = function() return containers end,
		ResetContainer = function(_, container)
			if container.looted then
				container.looted = false
				return true
			end
			return false
		end,
	},
	WildlifeService = {
		GetAnimals = function() return animals end,
		ResetAnimal = function(_, animal)
			if animal.state == "Dead" then
				animal.state = "Wander"
				return true
			end
			return false
		end,
	},
}
local region = RegionResetService.new(mockServices)
local r1 = region:Step({ Vector3.new(0, 5, 0) })
check("sweep with player at origin resets exactly the 3 far dirty things (n4, c2, a2)", r1 == 3, tostring(r1))
check("near dirty things stay untouched (n1, n2, c1, a1)", mockServices.ResourceService.GetNodes()[1].depleted == true and mockServices.ResourceService.GetNodes()[2].remaining == 1 and mockServices.LootService.GetContainers()[1].looted == true and mockServices.WildlifeService.GetAnimals()[1].state == "Dead")
check("far items returned to nature (n4 full, c2 unlooted, a2 alive)", mockServices.ResourceService.GetNodes()[4].remaining == 4 and mockServices.LootService.GetContainers()[2].looted == false and mockServices.WildlifeService.GetAnimals()[2].state == "Wander")
local r2 = region:Step({ Vector3.new(0, 5, 0) })
check("second sweep at the same spot resets nothing (already natural)", r2 == 0, tostring(r2))
local r3 = region:Step({ Vector3.new(1000, 5, 1000) })
check("moving far away resets the area left behind (n1, n2, c1, a1 = 4)", r3 == 4 and mockServices.ResourceService.GetNodes()[1].remaining == 4 and mockServices.LootService.GetContainers()[1].looted == false and mockServices.WildlifeService.GetAnimals()[1].state == "Wander", tostring(r3))
check("already-natural n3 is never counted; totals accumulate", mockServices.ResourceService.GetNodes()[3].remaining == 4 and region._totalResets == 7, tostring(region._totalResets))
local r4 = region:Step({})
check("sweep with no players nearby resets nothing", r4 == 0)
check("region reset config is 300 studs / 1 s checks", GameConfig.World.RegionResetDistance == 300 and GameConfig.World.RegionResetCheckSeconds == 1)

-- C. Hideout loot tier ------------------------------------------------------------------------
local loot = LootService.new({})
local rng = Random.new(20261225)
local seenFlash, seenUncommon, seenRare, seenCommon, badRolls, totalAmount = 0, 0, 0, 0, 0, 0
for _ = 1, 600 do
	local list = loot:RollContainer("Hideout", rng)
	local amount = 0
	for _, entry in ipairs(list) do
		amount += entry.amount
		local def = ItemDefinitions.Get(entry.id)
		if not def or def.Available ~= true then
			badRolls += 1
		else
			if entry.id == "Flashlight" then seenFlash += entry.amount end
			if def.Rarity == "Uncommon" then seenUncommon += 1 elseif def.Rarity == "Rare" then seenRare += 1 else seenCommon += 1 end
		end
	end
	totalAmount += amount
	if amount < 3 or amount > 8 then
		badRolls += 1
	end
end
check("600 Hideout rolls: every roll has 3-8 total items and only available items", badRolls == 0 and totalAmount >= 1800 and totalAmount <= 4800, tostring(badRolls) .. " amount=" .. totalAmount)
check("Hideout rolls include Flashlight, Uncommon, Rare (CaveOre) and Common drops", seenFlash > 0 and seenUncommon > 0 and seenRare > 0 and seenCommon > 0, string.format("flash=%d U=%d R=%d C=%d", seenFlash, seenUncommon, seenRare, seenCommon))
local earlyFlash, earlyTotal = 0, 0
for _ = 1, 600 do
	for _, entry in ipairs(loot:RollContainer("Early", rng)) do
		earlyTotal += 1
		if entry.id == "Flashlight" then earlyFlash += 1 end
	end
end
check("Hideout tier is richer than Early for Flashlight (higher Uncommon weight)", seenFlash > earlyFlash and earlyTotal > 0, string.format("hideoutFlash=%d earlyFlash=%d", seenFlash, earlyFlash))

-- D. Starter kit + Flashlight equip/unequip -----------------------------------------------------
local inventory = InventoryService.new({})
local INV = makeMock("V04Inv")
inventory:_register(INV)
check("starter kit has Rusty Axe equipped + Flashlight in the pack", inventory:GetEquipped(INV, "Tool") == "RustyAxe" and inventory:GetEquipped(INV, "Utility") == false and inventory:GetCount(INV, "Flashlight") == 1)
local okF1, msgF1 = inventory:HandleEquipRequest(INV, "Flashlight", nil)
check("equipping Flashlight fills the Utility slot with Arabic message", okF1 == true and inventory:GetEquipped(INV, "Utility") == "Flashlight" and inventory:GetCount(INV, "Flashlight") == 1 and contains(msgF1, "أمسكت كشاف"), msgF1)
local okF2 = inventory:HandleEquipRequest(INV, "Flashlight", nil)
check("re-equipping the held Flashlight is rejected", okF2 == false and inventory:GetEquipped(INV, "Utility") == "Flashlight")
local okF3, msgF3 = inventory:HandleEquipRequest(INV, nil, "Utility")
check("unequipping Utility stows the Flashlight back into the pack", okF3 == true and inventory:GetEquipped(INV, "Utility") == false and inventory:GetCount(INV, "Flashlight") == 1 and contains(msgF3, "إلى الحقيبة"), msgF3)
local okF4, msgF4 = inventory:HandleEquipRequest(INV, "Wood", nil)
check("non-gear items still cannot be equipped (Arabic)", okF4 == false and contains(msgF4, "لا يمكن تجهيز هذه الأداة"), msgF4)
local flashDef = ItemDefinitions.Get("Flashlight")
check("Flashlight definition: available Utility gear with Flashlight effect", flashDef ~= nil and flashDef.Available == true and flashDef.Effects.Flashlight == true and flashDef.GearSlot == "Utility" and flashDef.Name == "كشاف")

-- E. Arabic labels / config sanity --------------------------------------------------------------
check("Arabic item labels (Wood=خشب, rarity/category labels)", ItemDefinitions.Get("Wood").Name == "خشب" and ItemDefinitions.GetRarityLabel("Uncommon") == "غير شائع" and ItemDefinitions.GetCategoryLabel("Food") == "طعام" and ItemDefinitions.GetRarityLabel("Mythic") == "خرافي")
local recipesArabic = true
for _, recipe in ipairs(GameConfig.Recipes) do
	if typeof(recipe.Name) ~= "string" or not string.find(recipe.Name, "[\216-\219]") then
		recipesArabic = false
	end
end
check("all 9 recipe names are Arabic", recipesArabic and #GameConfig.Recipes == 9)
check("world/day-night/flashlight config present (v0.4.0)", GameConfig.Version == "0.4.0-arabic" and GameConfig.World.BoundaryRadius == 742 and GameConfig.DayNight.CycleSeconds == 420 and GameConfig.Flashlight.Range == 80)
check("weather phase labels are Arabic (4 phases + Snap Freeze)", GameConfig.Weather.Phases.Calm.Label == "جوّ هادئ" and GameConfig.Weather.Phases.Storm.Label == "عاصفة ثلجية" and GameConfig.Weather.SnapFreeze.Label == "تجمّد مفاجئ")
check("tree gather config exists with Arabic prompt labels", GameConfig.Gather.Tree.MaxUses == 4 and GameConfig.Gather.Tree.ActionText == "اقطع الخشب" and GameConfig.Gather.Tree.ObjectText == "الشجرة")

table.insert(out, string.format("RESULT: %d passed, %d failed", passCount, failCount))
return table.concat(out, "\n")
