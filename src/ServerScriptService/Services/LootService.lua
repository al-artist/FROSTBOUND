--!strict
-- Loot containers (Workspace.LootContainers: supply crates and hideout caches).
-- Server-only loot rolls, single claimant per restock cycle, atomic partial-capacity grants,
-- timed restock and distant-area reset (ResetContainer).
-- v0.4: Arabic messages, Hideout tier (better odds + more items), Flashlight in the pool.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ItemDefinitions = require(Shared:WaitForChild("ItemDefinitions"))

local LootConfig = GameConfig.Loot

local LootService = {}
LootService.__index = LootService

function LootService.new(services)
	local self = setmetatable({}, LootService)
	self._services = services
	self._containers = {} :: { [string]: any }
	self._order = {} :: { string }
	self._rng = Random.new(math.floor((os.clock() * 1000) % 2147483647) + 17)
	self._lastTick = os.clock()
	self._connection = nil
	return self
end

function LootService:_discover()
	local folder = Workspace:FindFirstChild("LootContainers")
	if not folder then
		warn("[FROSTBOUND] Workspace.LootContainers is missing; no loot containers loaded.")
		return
	end
	for _, model in ipairs(folder:GetChildren()) do
		if model:IsA("Model") then
			local id = tostring(model:GetAttribute("ContainerId") or model.Name)
			local interact = model.PrimaryPart or model:FindFirstChild("InteractPart")
			if not interact or not interact:IsA("BasePart") then
				interact = model:FindFirstChildWhichIsA("BasePart", true)
			end
			if interact and interact:IsA("BasePart") then
				local fadeParts = {}
				for _, descendant in ipairs(model:GetDescendants()) do
					if descendant:IsA("BasePart") and descendant ~= interact then
						table.insert(fadeParts, { part = descendant, original = descendant.Transparency })
					end
				end
				local container = {
					id = id,
					model = model,
					position = interact.Position,
					prompt = interact:FindFirstChildOfClass("ProximityPrompt"),
					tier = tostring(model:GetAttribute("Tier") or LootConfig.DefaultTier),
					displayName = tostring(model:GetAttribute("DisplayName") or "صندوق إمدادات"),
					respawnSeconds = tonumber(model:GetAttribute("RespawnSeconds")) or LootConfig.DefaultRespawnSeconds,
					looted = false,
					respawnAt = 0,
					fadeParts = fadeParts,
				}
				self._containers[id] = container
				table.insert(self._order, id)
				model:SetAttribute("ContainerId", id)
				model:SetAttribute("Tier", container.tier)
				model:SetAttribute("DisplayName", container.displayName)
				model:SetAttribute("RespawnSeconds", container.respawnSeconds)
				model:SetAttribute("Looted", false)
			else
				warn(string.format("[FROSTBOUND] Loot container %s has no BasePart.", model:GetName()))
			end
		end
	end
end

function LootService:_applyState(container: any)
	container.model:SetAttribute("Looted", container.looted)
	if container.prompt then
		container.prompt.Enabled = not container.looted
	end
	for _, entry in ipairs(container.fadeParts) do
		local part = entry.part
		if part:IsA("BasePart") then
			part.Transparency = if container.looted then math.min(1, entry.original + 0.62) else entry.original
		end
	end
end

function LootService:Start()
	self:_discover()
	for _, id in ipairs(self._order) do
		self:_applyState(self._containers[id])
	end
	self._lastTick = os.clock()
	self._connection = RunService.Heartbeat:Connect(function()
		self:_step()
	end)
end

function LootService:_step()
	local now = os.clock()
	if now - self._lastTick < 0.5 then
		return
	end
	self._lastTick = now
	for _, id in ipairs(self._order) do
		local container = self._containers[id]
		if container.looted and now >= container.respawnAt then
			container.looted = false
			container.respawnAt = 0
			self:_applyState(container)
		end
	end
end

function LootService:GetContainer(id: string)
	return self._containers[id]
end

-- Ordered list of every container (used by RegionResetService).
function LootService:GetContainers(): { any }
	local list = {}
	for _, id in ipairs(self._order) do
		table.insert(list, self._containers[id])
	end
	return list
end

-- Restores a container to its fresh, unlooted state. Returns true when something changed.
function LootService:ResetContainer(container: any): boolean
	if not container or not container.looted then
		return false
	end
	container.looted = false
	container.respawnAt = 0
	self:_applyState(container)
	return true
end

-- Picks a rarity by tier weights; rarities without any Available item fall back downward.
function LootService:_rollRarity(tier: string, rng: Random): string
	local weights = LootConfig.TierWeights[tier] or LootConfig.TierWeights[LootConfig.DefaultTier]
	local order = ItemDefinitions.RarityOrder
	local total = 0
	for _, rarity in ipairs(order) do
		total += tonumber(weights[rarity]) or 0
	end
	if total <= 0 then
		return order[1]
	end
	local roll = rng:NextNumber() * total
	local acc = 0
	local chosen = order[1]
	for _, rarity in ipairs(order) do
		local weight = tonumber(weights[rarity]) or 0
		acc += weight
		if weight > 0 and roll <= acc then
			chosen = rarity
			break
		end
	end
	local index = table.find(order, chosen) or 1
	for i = index, 1, -1 do
		if #ItemDefinitions.GetAvailableByRarity(order[i]) > 0 then
			return order[i]
		end
	end
	return order[1]
end

-- Rolls a container's loot list: { { id = itemId, amount = n }, ... } (server-only).
function LootService:RollContainer(tier: string, rng: Random?): { any }
	local random = rng or self._rng
	local rollCount = LootConfig.RollCount
	if LootConfig.TierRollCount and LootConfig.TierRollCount[tier] then
		rollCount = LootConfig.TierRollCount[tier]
	end
	local count = random:NextInteger(rollCount.Min, rollCount.Max)
	local totals = {} :: { [string]: number }
	local orderedIds = {} :: { string }
	for _ = 1, count do
		local rarity = self:_rollRarity(tier, random)
		local pool = ItemDefinitions.GetAvailableByRarity(rarity)
		if #pool > 0 then
			local def = pool[random:NextInteger(1, #pool)]
			local amount = 1
			if def.StackSize > 1 then
				amount = random:NextInteger(LootConfig.StackableAmount.Min, LootConfig.StackableAmount.Max)
			end
			if not totals[def.Id] then
				totals[def.Id] = 0
				table.insert(orderedIds, def.Id)
			end
			totals[def.Id] += amount
		end
	end
	local list = {}
	for _, id in ipairs(orderedIds) do
		table.insert(list, { id = id, amount = totals[id] })
	end
	return list
end

-- Server-validated container loot (single claimant, no double-claim).
-- Returns ok, messageForPlayer
function LootService:HandleLoot(player: any, targetId: string, ctx: any): (boolean, string?)
	local container = self._containers[targetId]
	if not container then
		return false, "لا يوجد صندوق هنا."
	end
	if container.looted then
		return false, "لقد أخذت ما في هذا الصندوق. سيتجدد لاحقًا."
	end
	local distance = (ctx.rootPosition - container.position).Magnitude
	if distance > LootConfig.InteractDistance + LootConfig.DistanceTolerance then
		return false, "اقترب أكثر من الصندوق."
	end

	local inventory = self._services.InventoryService
	local rolled = self:RollContainer(container.tier)
	if #rolled == 0 then
		return false, "الصندوق فارغ."
	end
	local totalRolled = 0
	for _, entry in ipairs(rolled) do
		totalRolled += entry.amount
	end
	-- Atomic claim: inventory snapshot is written before the container flips to looted.
	local added = inventory:AddItemsFit(player, rolled)
	if #added == 0 then
		return false, "حقيبتك ممتلئة."
	end

	container.looted = true
	container.respawnAt = os.clock() + container.respawnSeconds
	self:_applyState(container)

	local parts = {}
	local totalAdded = 0
	for _, entry in ipairs(added) do
		totalAdded += entry.amount
		local def = ItemDefinitions.Get(entry.id)
		local name = if def then def.Name else entry.id
		table.insert(parts, if entry.amount > 1 then string.format("%s ×%d", name, entry.amount) else name)
	end
	local message = "وجدت: " .. table.concat(parts, "، ") .. "."
	local leftover = totalRolled - totalAdded
	if leftover > 0 then
		message ..= string.format(" حقيبتك ممتلئة - تركت %d.", leftover)
	end
	return true, message
end

return LootService
