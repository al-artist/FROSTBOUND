--!strict
-- FROSTBOUND server bootstrap (M2).
-- Ensures shared remotes exist, constructs services in dependency order and starts them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NetSchema = require(Shared:WaitForChild("NetSchema"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))

NetSchema.EnsureAll()

local servicesFolder = script.Parent:WaitForChild("Services")
local SERVICE_ORDER = {
	"WeatherService",
	"InventoryService",
	"CampfireService",
	"ResourceService",
	"SurvivalService",
	"CraftService",
	"LootService",
	"WildlifeService",
	"FishingService",
	"InteractionService",
	"RegionResetService",
}

local services = {} :: { [string]: any }
for _, name in ipairs(SERVICE_ORDER) do
	local module = servicesFolder:WaitForChild(name)
	local service = require(module).new(services)
	services[name] = service
end

for _, name in ipairs(SERVICE_ORDER) do
	services[name]:Start()
end

local fireCount = 0
for _ in pairs(services.CampfireService._stations or {}) do
	fireCount += 1
end
print(string.format(
	"[FROSTBOUND] World ready: %d gatherable nodes (trees + nodes), %d campfires, %d crates, %d animals.",
	#services.ResourceService:GetNodes(),
	fireCount,
	#services.LootService:GetContainers(),
	#services.WildlifeService:GetAnimals()
))
print(string.format("[FROSTBOUND] Server bootstrap complete (v%s, %s).", GameConfig.Version, GameConfig.Milestone))
