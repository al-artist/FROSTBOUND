--!strict
-- Per-player inventory (12 slots), equipment slots (Tool / Outerwear / Utility) and
-- item effect queries. Server-authoritative; only the owner receives snapshots.
-- M2: stack-aware slots, atomic multi-item grants, equip/unequip, effect getters.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ItemDefinitions = require(Shared:WaitForChild("ItemDefinitions"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local NetSchema = require(Shared:WaitForChild("NetSchema"))

local InvConfig = GameConfig.Inventory
local EquipSlots = GameConfig.Equipment.Slots
local EquipSlotLookup = {}
for _, slot in ipairs(EquipSlots) do
	EquipSlotLookup[slot] = true
end

local InventoryService = {}
InventoryService.__index = InventoryService

local function isRealPlayer(player: any): boolean
	return typeof(player) == "Instance" and (player :: Instance):IsA("Player")
end

local function copyInventory(inv: any): any
	local slotsCopy = {}
	for i, item in pairs(inv.slots) do
		slotsCopy[i] = { id = item.id, count = item.count }
	end
	local equipmentCopy = {}
	for slot, itemId in pairs(inv.equipment) do
		equipmentCopy[slot] = itemId
	end
	return { slots = slotsCopy, equipment = equipmentCopy, version = inv.version }
end

local function countRaw(inv: any, itemId: string): number
	local total = 0
	for _, item in pairs(inv.slots) do
		if item.id == itemId then
			total += item.count
		end
	end
	for _, equipped in pairs(inv.equipment) do
		if equipped == itemId then
			total += 1
		end
	end
	return total
end

-- Adds up to `amount`; returns how many were actually added.
local function addRaw(inv: any, itemId: string, amount: number): number
	local def = ItemDefinitions.Get(itemId)
	if not def or amount <= 0 then
		return 0
	end
	local remaining = amount
	if def.StackSize > 1 then
		for i = 1, InvConfig.MaxSlots do
			local item = inv.slots[i]
			if item and item.id == itemId and item.count < def.StackSize then
				local add = math.min(def.StackSize - item.count, remaining)
				item.count += add
				remaining -= add
				if remaining <= 0 then
					break
				end
			end
		end
	end
	for i = 1, InvConfig.MaxSlots do
		if remaining <= 0 then
			break
		end
		if not inv.slots[i] then
			if def.StackSize > 1 then
				local add = math.min(def.StackSize, remaining)
				inv.slots[i] = { id = itemId, count = add }
				remaining -= add
			else
				inv.slots[i] = { id = itemId, count = 1 }
				remaining -= 1
			end
		end
	end
	return amount - remaining
end

-- Removes up to `amount` (slots first, then matching equipped gear).
local function removeRaw(inv: any, itemId: string, amount: number): number
	local remaining = amount
	for i = InvConfig.MaxSlots, 1, -1 do
		if remaining <= 0 then
			break
		end
		local item = inv.slots[i]
		if item and item.id == itemId then
			local take = math.min(item.count, remaining)
			item.count -= take
			remaining -= take
			if item.count <= 0 then
				inv.slots[i] = nil
			end
		end
	end
	if remaining > 0 then
		for _, slot in ipairs(EquipSlots) do
			if remaining <= 0 then
				break
			end
			if inv.equipment[slot] == itemId then
				inv.equipment[slot] = false
				remaining -= 1
			end
		end
	end
	return amount - remaining
end

local function equipRaw(inv: any, itemId: string): (boolean, string?)
	local def = ItemDefinitions.Get(itemId)
	if not def then
		return false, "أداة غير معروفة."
	end
	if not def.GearSlot or not EquipSlotLookup[def.GearSlot] then
		return false, "لا يمكن تجهيز هذه الأداة."
	end
	if inv.equipment[def.GearSlot] == itemId then
		return false, "هذه الأداة مجهزة بالفعل."
	end
	for i = 1, InvConfig.MaxSlots do
		local item = inv.slots[i]
		if item and item.id == itemId then
			local previous = inv.equipment[def.GearSlot]
			inv.equipment[def.GearSlot] = itemId
			if item.count > 1 then
				item.count -= 1
				if previous and addRaw(inv, previous, 1) < 1 then
					item.count += 1
					inv.equipment[def.GearSlot] = previous
					return false, "حقيبتك ممتلئة."
				end
			else
				if previous then
					inv.slots[i] = { id = previous, count = 1 }
				else
					inv.slots[i] = nil
				end
			end
			return true, nil
		end
	end
	return false, "ليست لديك هذه الأداة في الحقيبة."
end

local function unequipRaw(inv: any, slot: string): (boolean, string?)
	if not EquipSlotLookup[slot] then
		return false, "خانة التجهيز غير معروفة."
	end
	local equipped = inv.equipment[slot]
	if not equipped then
		return false, "هذه الخانة فارغة بالفعل."
	end
	if addRaw(inv, equipped, 1) < 1 then
		return false, "حقيبتك ممتلئة."
	end
	inv.equipment[slot] = false
	return true, nil
end

local function entryFields(entry: any): (string, number)
	return entry.id or entry.Id, entry.amount or entry.Amount
end

function InventoryService.new(services)
	local self = setmetatable({}, InventoryService)
	self._services = services
	self._remote = NetSchema.Get("InventoryState")
	self._inventories = {} :: { [any]: any }
	return self
end

function InventoryService:_newInventory(): any
	local equipment = {}
	for _, slot in ipairs(EquipSlots) do
		equipment[slot] = false
	end
	return { slots = {}, equipment = equipment, version = 0 }
end

function InventoryService:_register(player: any)
	if self._inventories[player] then
		return
	end
	local inv = self:_newInventory()
	self._inventories[player] = inv
	for _, starter in ipairs(InvConfig.StarterItems) do
		addRaw(inv, starter.Id, starter.Amount or 1)
		if starter.Equip then
			equipRaw(inv, starter.Id)
		end
	end
	inv.version += 1
	self:Push(player)
	-- Re-push once shortly after join in case the client bootstrap was not listening yet.
	task.delay(2, function()
		if self._inventories[player] then
			self:Push(player)
		end
	end)
end

function InventoryService:Start()
	for _, player in ipairs(Players:GetPlayers()) do
		self:_register(player)
	end
	Players.PlayerAdded:Connect(function(player)
		self:_register(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._inventories[player] = nil
	end)
end

function InventoryService:GetInventory(player: any)
	return self._inventories[player]
end

function InventoryService:GetCount(player: any, itemId: string): number
	local inv = self._inventories[player]
	if not inv then
		return 0
	end
	return countRaw(inv, itemId)
end

function InventoryService:HasItem(player: any, itemId: string, amount: number?): boolean
	return self:GetCount(player, itemId) >= (amount or 1)
end

-- Adds a positive integer amount, spilling into new stacks/slots as needed.
-- Returns ok, errorMessage, amountActuallyAdded
function InventoryService:AddItem(player: any, itemId: string, amount: number): (boolean, string?, number?)
	local inv = self._inventories[player]
	local def = ItemDefinitions.Get(itemId)
	if not inv then
		return false, "الحقيبة غير جاهزة.", 0
	end
	if not def then
		return false, "أداة غير معروفة.", 0
	end
	if typeof(amount) ~= "number" or amount ~= math.floor(amount) or amount <= 0 then
		return false, "كمية غير صالحة.", 0
	end
	local added = addRaw(inv, itemId, amount)
	if added <= 0 then
		return false, "حقيبتك ممتلئة.", 0
	end
	inv.version += 1
	self:Push(player)
	return true, nil, added
end

-- Removes a positive integer amount if the player owns enough of it.
-- Atomic: checks and mutation happen without yielding.
function InventoryService:RemoveItem(player: any, itemId: string, amount: number): (boolean, string?)
	local inv = self._inventories[player]
	local def = ItemDefinitions.Get(itemId)
	if not inv then
		return false, "الحقيبة غير جاهزة."
	end
	if not def then
		return false, "أداة غير معروفة."
	end
	if typeof(amount) ~= "number" or amount ~= math.floor(amount) or amount <= 0 then
		return false, "كمية غير صالحة."
	end
	if countRaw(inv, itemId) < amount then
		return false, string.format("تحتاج إلى %d %s.", amount, def.Name)
	end
	removeRaw(inv, itemId, amount)
	inv.version += 1
	self:Push(player)
	return true, nil
end

-- Would every entry in `list` ({id=..., amount=...} or {Id=..., Amount=...}) fit?
function InventoryService:CanFitAll(player: any, list: { any }): boolean
	local inv = self._inventories[player]
	if not inv then
		return false
	end
	local copy = copyInventory(inv)
	for _, entry in ipairs(list) do
		local id, amount = entryFields(entry)
		if addRaw(copy, id, amount) < amount then
			return false
		end
	end
	return true
end

-- All-or-nothing multi-item grant. Returns ok, err, addedList
function InventoryService:AddItemsAtomic(player: any, list: { any }): (boolean, string?, { any })
	local inv = self._inventories[player]
	if not inv then
		return false, "الحقيبة غير جاهزة.", {}
	end
	local copy = copyInventory(inv)
	local addedList = {}
	for _, entry in ipairs(list) do
		local id, amount = entryFields(entry)
		if addRaw(copy, id, amount) < amount then
			return false, "حقيبتك ممتلئة.", {}
		end
		table.insert(addedList, { id = id, amount = amount })
	end
	local actuallyAdded = {}
	for _, entry in ipairs(list) do
		local id, amount = entryFields(entry)
		addRaw(inv, id, amount)
		table.insert(actuallyAdded, { id = id, amount = amount })
	end
	inv.version += 1
	self:Push(player)
	return true, nil, actuallyAdded
end

-- Partial multi-item grant: adds as much as fits, in order. Returns what was added.
function InventoryService:AddItemsFit(player: any, list: { any }): { any }
	local inv = self._inventories[player]
	local addedList = {}
	if not inv then
		return addedList
	end
	for _, entry in ipairs(list) do
		local id, amount = entryFields(entry)
		local added = addRaw(inv, id, amount)
		if added > 0 then
			table.insert(addedList, { id = id, amount = added })
		end
	end
	if #addedList > 0 then
		inv.version += 1
		self:Push(player)
	end
	return addedList
end

-- Simulates consuming `ingredients` and adding `output` (no mutation).
function InventoryService:CanCraft(player: any, ingredients: { any }, output: any): (boolean, string?)
	local inv = self._inventories[player]
	if not inv then
		return false, "الحقيبة غير جاهزة."
	end
	local copy = copyInventory(inv)
	for _, ing in ipairs(ingredients) do
		local id, amount = entryFields(ing)
		if countRaw(copy, id) < amount then
			local def = ItemDefinitions.Get(id)
			return false, string.format("ينقصك %s.", if def then def.Name else tostring(id))
		end
		removeRaw(copy, id, amount)
	end
	local outId, outAmount = entryFields(output)
	if addRaw(copy, outId, outAmount) < outAmount then
		return false, "حقيبتك ممتلئة."
	end
	return true, nil
end

-- Handles the validated RequestEquip payload: (itemId, nil) equips, (nil, slot) unequips.
function InventoryService:HandleEquipRequest(player: any, itemId: any, slot: any): (boolean, string?)
	local inv = self._inventories[player]
	if not inv then
		return false, "الحقيبة غير جاهزة."
	end
	if typeof(itemId) == "string" and slot == nil then
		local def = ItemDefinitions.Get(itemId)
		if not def then
			return false, "أداة غير معروفة."
		end
		local ok, err = equipRaw(inv, itemId)
		if not ok then
			return false, err
		end
		inv.version += 1
		self:Push(player)
		return true, string.format("أمسكت %s.", def.Name)
	elseif itemId == nil and typeof(slot) == "string" then
		local ok, err = unequipRaw(inv, slot)
		if not ok then
			return false, err
		end
		inv.version += 1
		self:Push(player)
		return true, string.format("أعدت %s إلى الحقيبة.", GameConfig.Equipment.SlotLabels[slot] or slot)
	end
	return false, "طلب تجهيز غير صالح."
end

function InventoryService:GetEquipped(player: any, slot: string): any
	local inv = self._inventories[player]
	if not inv then
		return false
	end
	return inv.equipment[slot] or false
end

-- Effects table of the equipped Tool (or an empty table).
function InventoryService:GetToolEffects(player: any): any
	local inv = self._inventories[player]
	if inv then
		local toolId = inv.equipment.Tool
		if toolId then
			local def = ItemDefinitions.Get(toolId)
			if def and def.Effects then
				return def.Effects
			end
		end
	end
	return {}
end

-- Warmth loss multiplier from Outerwear (1 = no insulation).
function InventoryService:GetWarmthLossMultiplier(player: any): number
	local inv = self._inventories[player]
	if inv then
		local coatId = inv.equipment.Outerwear
		if coatId then
			local def = ItemDefinitions.Get(coatId)
			if def and def.Effects and typeof(def.Effects.WarmthLossMultiplier) == "number" then
				return math.clamp(def.Effects.WarmthLossMultiplier, 0.25, 1)
			end
		end
	end
	return 1
end

-- Owner-only snapshot (version + 12 slots + equipment + active craft/cook job).
function InventoryService:Push(player: any)
	local inv = self._inventories[player]
	if not inv then
		return
	end
	local slots = {}
	for i = 1, InvConfig.MaxSlots do
		local item = inv.slots[i]
		slots[i] = if item then { id = item.id, count = item.count } else false
	end
	local equipment = {}
	for _, slot in ipairs(EquipSlots) do
		equipment[slot] = inv.equipment[slot] or false
	end
	local crafting = nil
	local craftService = self._services.CraftService
	if craftService and craftService.GetClientState then
		crafting = craftService:GetClientState(player)
	end
	local snapshot = {
		version = inv.version,
		maxSlots = InvConfig.MaxSlots,
		slots = slots,
		equipment = equipment,
		crafting = crafting,
	}
	if isRealPlayer(player) then
		self._remote:FireClient(player, snapshot)
	end
end

return InventoryService
