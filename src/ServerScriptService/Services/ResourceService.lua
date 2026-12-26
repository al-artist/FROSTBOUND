--!strict
-- Wood/stone/berry gathering nodes. Nodes live in Workspace.ResourceNodes and choppable
-- trees in Workspace.Trees; each carries a NodeId, MaxUses and a ProximityPrompt. The server
-- owns remaining uses, cooldowns, natural regrowth and distant-area reset (ResetNode).
-- v0.4: Arabic messages; trees are the main Wood source; reset support for RegionResetService.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ItemDefinitions = require(Shared:WaitForChild("ItemDefinitions"))

local GatherConfig = GameConfig.Gather

local ResourceService = {}
ResourceService.__index = ResourceService

function ResourceService.new(services)
	local self = setmetatable({}, ResourceService)
	self._services = services
	self._nodes = {} :: { [string]: any }
	self._order = {} :: { string }
	self._playerCooldowns = {} :: { [any]: number }
	self._lastTick = os.clock()
	self._connection = nil
	return self
end

function ResourceService:_discover()
	local folders = {}
	for _, folderName in ipairs({ "ResourceNodes", "Trees" }) do
		local folder = Workspace:FindFirstChild(folderName)
		if folder then
			table.insert(folders, folder)
		end
	end
	if #folders == 0 then
		warn("[FROSTBOUND] Workspace.ResourceNodes and Workspace.Trees are missing; no gatherable nodes loaded.")
		return
	end
	for _, folder in ipairs(folders) do
		for _, model in ipairs(folder:GetChildren()) do
			if model:IsA("Model") then
				local id = tostring(model:GetAttribute("NodeId") or model.Name)
				local interact = model.PrimaryPart or model:FindFirstChild("InteractPart")
				if not interact or not interact:IsA("BasePart") then
					interact = model:FindFirstChildWhichIsA("BasePart", true)
				end
				if interact and interact:IsA("BasePart") then
					local prompt = interact:FindFirstChildOfClass("ProximityPrompt")
					local maxUses = tonumber(model:GetAttribute("MaxUses")) or GameConfig.Gather.DefaultNodeUses
					local respawnSeconds = tonumber(model:GetAttribute("RespawnSeconds"))
						or GameConfig.Gather.DefaultRespawnSeconds
					local nodeKind = tostring(model:GetAttribute("NodeKind") or (if folder.Name == "Trees" then "Tree" else "Node"))
					local fadeParts = {}
					for _, descendant in ipairs(model:GetDescendants()) do
						if descendant:IsA("BasePart") and descendant ~= interact then
							table.insert(fadeParts, { part = descendant, original = descendant.Transparency })
						end
					end
					local node = {
						id = id,
						model = model,
						position = interact.Position,
						prompt = prompt,
						itemId = tostring(model:GetAttribute("ItemId") or GatherConfig.ItemId),
						displayName = tostring(model:GetAttribute("DisplayName") or "الشجرة"),
						nodeKind = nodeKind,
						maxUses = maxUses,
						remaining = maxUses,
						respawnSeconds = respawnSeconds,
						respawnAt = 0,
						depleted = false,
						fadeParts = fadeParts,
					}
					self._nodes[id] = node
					table.insert(self._order, id)
					model:SetAttribute("NodeId", id)
					model:SetAttribute("ItemId", node.itemId)
					model:SetAttribute("DisplayName", node.displayName)
					model:SetAttribute("NodeKind", nodeKind)
					model:SetAttribute("MaxUses", maxUses)
					model:SetAttribute("RemainingUses", maxUses)
					model:SetAttribute("Depleted", false)
				else
					warn(string.format("[FROSTBOUND] Resource node %s has no BasePart.", model:GetName()))
				end
			end
		end
	end
end

function ResourceService:_applyNodeState(node: any)
	node.model:SetAttribute("RemainingUses", node.remaining)
	node.model:SetAttribute("Depleted", node.depleted)
	if node.prompt then
		node.prompt.Enabled = not node.depleted
	end
	for _, entry in ipairs(node.fadeParts) do
		local part = entry.part
		if part:IsA("BasePart") then
			if node.depleted then
				-- Trees fall/fade out completely; small nodes only fade back a little.
				part.Transparency = if node.nodeKind == "Tree" then 1 else math.min(1, entry.original + 0.65)
			else
				part.Transparency = entry.original
			end
		end
	end
end

function ResourceService:Start()
	self:_discover()
	Players.PlayerRemoving:Connect(function(player)
		self._playerCooldowns[player] = nil
	end)
	self._lastTick = os.clock()
	self._connection = RunService.Heartbeat:Connect(function()
		self:_step()
	end)
end

function ResourceService:_step()
	local now = os.clock()
	if now - self._lastTick < 0.5 then
		return
	end
	self._lastTick = now
	for _, id in ipairs(self._order) do
		local node = self._nodes[id]
		if node.depleted and now >= node.respawnAt then
			node.depleted = false
			node.remaining = node.maxUses
			node.respawnAt = 0
			self:_applyNodeState(node)
		end
	end
end

function ResourceService:GetNode(id: string)
	return self._nodes[id]
end

-- Ordered list of every node (used by RegionResetService).
function ResourceService:GetNodes(): { any }
	local list = {}
	for _, id in ipairs(self._order) do
		table.insert(list, self._nodes[id])
	end
	return list
end

-- Returns a node to its untouched natural state (full uses, prompt enabled, regrown).
-- Returns true when something actually changed.
function ResourceService:ResetNode(node: any): boolean
	if not node then
		return false
	end
	if not node.depleted and node.remaining >= node.maxUses then
		return false
	end
	node.depleted = false
	node.remaining = node.maxUses
	node.respawnAt = 0
	self:_applyNodeState(node)
	return true
end

-- Server-validated gather: cooldown, availability, proximity, inventory capacity.
-- Returns ok, messageForPlayer
function ResourceService:HandleGather(player: any, targetId: string, ctx: any): (boolean, string?)
	local node = self._nodes[targetId]
	if not node then
		return false, "لا يوجد شيء لتجمعه هنا."
	end
	local now = os.clock()
	local nextAllowed = self._playerCooldowns[player] or 0
	if now < nextAllowed then
		return false, "انتظر لحظة قبل الجمع مرة أخرى."
	end
	if node.depleted then
		return false, "لا يوجد المزيد هنا. سيتجدد قريبًا."
	end
	local distance = (ctx.rootPosition - node.position).Magnitude
	if distance > GatherConfig.InteractDistance + GatherConfig.DistanceTolerance then
		return false, string.format("اقترب أكثر من %s.", node.displayName)
	end

	local itemCfg = GatherConfig.Items[node.itemId]
		or { UseToolEffects = false, Cooldown = GatherConfig.PlayerCooldownSeconds, Yield = GatherConfig.AmountPerGather }
	local inventory = self._services.InventoryService
	local yieldAmount = itemCfg.Yield or 1
	local cooldown = itemCfg.Cooldown or GatherConfig.PlayerCooldownSeconds
	if itemCfg.UseToolEffects then
		local effects = inventory:GetToolEffects(player)
		yieldAmount = math.max(1, math.floor(tonumber(effects.GatherYield) or yieldAmount))
		cooldown = math.max(0.5, tonumber(effects.GatherCooldown) or cooldown)
	end
	local wanted = math.min(yieldAmount, node.remaining)
	local ok, err, added = inventory:AddItem(player, node.itemId, wanted)
	if not ok then
		return false, err or "حقيبتك ممتلئة."
	end

	-- Chilled hands work slower (interaction speed debuff at Cold Level 1+).
	local speed = 1
	local survival = self._services.SurvivalService
	if survival and survival.GetInteractionSpeed then
		speed = survival:GetInteractionSpeed(player)
	end
	cooldown = cooldown / math.max(0.1, speed)

	self._playerCooldowns[player] = now + cooldown
	local taken = math.min(added or 0, wanted)
	node.remaining = math.max(0, node.remaining - taken)
	if node.remaining <= 0 then
		node.depleted = true
		node.respawnAt = now + node.respawnSeconds
	end
	self:_applyNodeState(node)
	local def = ItemDefinitions.Get(node.itemId)
	local name = if def then def.Name else node.itemId
	return true, string.format("جمعت %s (+%d).", name, taken)
end

return ResourceService
