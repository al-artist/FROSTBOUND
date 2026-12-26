--!strict
-- Single entry point for all client intents:
--   RequestInteract(action, targetId) -> Gather / Light / Fuel / Loot / Fish / Hunt
--   RequestCraft(recipeId)            -> cooking / crafting
--   RequestUse(itemId)                -> eat / use consumable
--   RequestEquip(itemId, slot)        -> equip gear / unequip slot
-- Validates sender rate limits, payload shape/type, allowlisted actions and actor state,
-- then delegates to the owning service (which performs proximity, state and inventory checks).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetSchema = require(Shared:WaitForChild("NetSchema"))

local I = GameConfig.Interaction

local InteractionService = {}
InteractionService.__index = InteractionService

local function isRealPlayer(player: any): boolean
	return typeof(player) == "Instance" and (player :: Instance):IsA("Player")
end

function InteractionService.new(services)
	local self = setmetatable({}, InteractionService)
	self._services = services
	self._remote = NetSchema.Get("RequestInteract")
	self._craftRemote = NetSchema.Get("RequestCraft")
	self._useRemote = NetSchema.Get("RequestUse")
	self._equipRemote = NetSchema.Get("RequestEquip")
	self._sprintRemote = NetSchema.Get("RequestSprint")
	self._notificationRemote = NetSchema.Get("Notification")
	self._buckets = {} :: { [any]: any }
	self._connections = {} :: { RBXScriptConnection }
	return self
end

function InteractionService:_register(player: any)
	self._buckets[player] = {
		tokens = I.RateLimitCapacity,
		lastRefill = os.clock(),
		lastNotifyAt = 0,
		lastNotifyText = "",
		lastNotifyKey = "",
	}
end

function InteractionService:Start()
	for _, player in ipairs(Players:GetPlayers()) do
		self:_register(player)
	end
	Players.PlayerAdded:Connect(function(player)
		self:_register(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._buckets[player] = nil
	end)
	table.insert(self._connections, self._remote.OnServerEvent:Connect(function(player, action, targetId)
		self:HandleRequest(player, action, targetId)
	end))
	table.insert(self._connections, self._craftRemote.OnServerEvent:Connect(function(player, recipeId)
		self:HandleCraftRequest(player, recipeId)
	end))
	table.insert(self._connections, self._useRemote.OnServerEvent:Connect(function(player, itemId)
		self:HandleUseRequest(player, itemId)
	end))
	table.insert(self._connections, self._equipRemote.OnServerEvent:Connect(function(player, itemId, slot)
		self:HandleEquipRequest(player, itemId, slot)
	end))
	table.insert(self._connections, self._sprintRemote.OnServerEvent:Connect(function(player, enabled)
		self:HandleSprintRequest(player, enabled)
	end))
end

function InteractionService:_consumeToken(player: any): boolean
	local bucket = self._buckets[player]
	if not bucket then
		return false
	end
	local now = os.clock()
	bucket.tokens = math.min(I.RateLimitCapacity, bucket.tokens + (now - bucket.lastRefill) * I.RateLimitRefillPerSecond)
	bucket.lastRefill = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

-- Sends a toast to the player, suppressing duplicate spam.
-- `key` groups repeated messages (e.g. "ratelimit") for a stricter throttle window.
function InteractionService:Notify(player: any, level: string, text: string, key: string?)
	if not isRealPlayer(player) then
		return
	end
	local bucket = self._buckets[player]
	local now = os.clock()
	if bucket then
		local window = if key then I.NotifyRateLimitWindowSeconds else I.NotifyDuplicateWindowSeconds
		if bucket.lastNotifyText == text and now - bucket.lastNotifyAt < window then
			return
		end
		if key and bucket.lastNotifyKey == key and now - bucket.lastNotifyAt < window then
			return
		end
		bucket.lastNotifyAt = now
		bucket.lastNotifyText = text
		bucket.lastNotifyKey = key or ""
	end
	self._notificationRemote:FireClient(player, { level = level, text = text })
end

function InteractionService:_getActorContext(player: any)
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		return nil
	end
	if humanoid.Health <= 0 then
		return nil
	end
	local position = root.Position
	if typeof(position) ~= "Vector3" then
		return nil
	end
	return {
		character = character,
		humanoid = humanoid,
		root = root,
		rootPosition = position,
	}
end

-- Common gate: sender validity, token bucket, alive state. Notifies on rejection.
-- Returns allowed, message (message is set when rejected).
function InteractionService:_precheck(player: any): (boolean, string?)
	if isRealPlayer(player) and player.Parent ~= Players then
		return false, nil
	end
	if not self._buckets[player] then
		self:_register(player)
	end
	if not self:_consumeToken(player) then
		local message = "تمهّل! أنت تتحرك بسرعة كبيرة."
		self:Notify(player, "warning", message, "ratelimit")
		return false, message
	end
	if not self._services.SurvivalService:IsAlive(player) then
		local message = "لا يمكنك فعل ذلك الآن."
		self:Notify(player, "warning", message)
		return false, message
	end
	return true, nil
end

function InteractionService:_reject(player: any, message: string): (boolean, string?)
	self:Notify(player, "error", message)
	return false, message
end

function InteractionService:_validItemId(itemId: any): boolean
	return typeof(itemId) == "string"
		and #itemId > 0
		and #itemId <= I.MaxItemIdLength
		and string.match(itemId, I.ItemIdPattern) ~= nil
end

-- RequestInteract handler. Exposed for automated tests.
function InteractionService:HandleRequest(player: any, action: any, targetId: any): (boolean, string?)
	local allowed, gateMessage = self:_precheck(player)
	if not allowed then
		return false, gateMessage
	end
	if typeof(action) ~= "string" or #action == 0 or #action > I.MaxActionLength or not I.Actions[action] then
		return self:_reject(player, "هذا الإجراء غير متاح.")
	end
	if
		typeof(targetId) ~= "string"
		or #targetId == 0
		or #targetId > I.MaxTargetIdLength
		or not string.match(targetId, I.TargetIdPattern)
	then
		return self:_reject(player, "هذا الهدف غير صالح.")
	end
	local ctx = self:_getActorContext(player)
	if not ctx then
		self:Notify(player, "warning", "لا يمكنك فعل ذلك الآن.")
		return false, nil
	end

	local ok, message
	if action == "Gather" then
		ok, message = self._services.ResourceService:HandleGather(player, targetId, ctx)
	elseif action == "Light" or action == "Fuel" or action == "Stoke" then
		ok, message = self._services.CampfireService:HandleAction(player, action, targetId, ctx)
	elseif action == "Loot" then
		ok, message = self._services.LootService:HandleLoot(player, targetId, ctx)
	elseif action == "Fish" then
		ok, message = self._services.FishingService:HandleFish(player, targetId, ctx)
	elseif action == "Hunt" then
		ok, message = self._services.WildlifeService:HandleHunt(player, targetId, ctx)
	else
		return self:_reject(player, "هذا الإجراء غير متاح.")
	end

	if message then
		self:Notify(player, if ok then "success" else "warning", message)
	end
	return ok, message
end

-- RequestCraft handler. Exposed for automated tests.
function InteractionService:HandleCraftRequest(player: any, recipeId: any): (boolean, string?)
	local allowed, gateMessage = self:_precheck(player)
	if not allowed then
		return false, gateMessage
	end
	if typeof(recipeId) ~= "string"
		or #recipeId == 0
		or #recipeId > GameConfig.Crafting.MaxRecipeIdLength
		or not string.match(recipeId, I.ItemIdPattern)
	then
		return self:_reject(player, "هذه الوصفة غير صالحة.")
	end
	local ctx = self:_getActorContext(player)
	if not ctx then
		self:Notify(player, "warning", "لا يمكنك فعل ذلك الآن.")
		return false, nil
	end
	local ok, message = self._services.CraftService:HandleCraft(player, recipeId, ctx)
	if message then
		self:Notify(player, if ok then "success" else "warning", message)
	end
	return ok, message
end

-- RequestUse handler. Exposed for automated tests.
function InteractionService:HandleUseRequest(player: any, itemId: any): (boolean, string?)
	local allowed, gateMessage = self:_precheck(player)
	if not allowed then
		return false, gateMessage
	end
	if not self:_validItemId(itemId) then
		return self:_reject(player, "هذه الأداة غير صالحة.")
	end
	local ok, message = self._services.SurvivalService:HandleUseItem(player, itemId)
	if message then
		self:Notify(player, if ok then "success" else "warning", message)
	end
	return ok, message
end

-- RequestEquip handler. Exposed for automated tests.
function InteractionService:HandleEquipRequest(player: any, itemId: any, slot: any): (boolean, string?)
	local allowed, gateMessage = self:_precheck(player)
	if not allowed then
		return false, gateMessage
	end
	local validEquip = typeof(itemId) == "string" and slot == nil and self:_validItemId(itemId)
	local validUnequip = itemId == nil and typeof(slot) == "string" and #slot <= 16
	if not validEquip and not validUnequip then
		return self:_reject(player, "طلب التجهيز غير صالح.")
	end
	local ok, message = self._services.InventoryService:HandleEquipRequest(player, itemId, slot)
	if message then
		self:Notify(player, if ok then "success" else "warning", message)
	end
	return ok, message
end

-- RequestSprint handler. The client only sends a boolean intent; the server decides whether
-- sprinting is allowed (stamina, cold debuffs) and owns the WalkSpeed. Exposed for tests.
function InteractionService:HandleSprintRequest(player: any, enabled: any): (boolean, string?)
	local allowed, gateMessage = self:_precheck(player)
	if not allowed then
		return false, gateMessage
	end
	if typeof(enabled) ~= "boolean" then
		return self:_reject(player, "طلب الركض غير صالح.")
	end
	local ok, message = self._services.SurvivalService:HandleSprintIntent(player, enabled)
	if message then
		self:Notify(player, if ok then "success" else "warning", message)
	end
	return ok, message
end

return InteractionService
