--!strict
-- Cooking (Campfire recipes) and crafting (Workbench recipes).
-- One validated transaction: all ingredients are checked, the output's fit is simulated,
-- ingredients are consumed atomically, then the output is granted after the station duration.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ItemDefinitions = require(Shared:WaitForChild("ItemDefinitions"))

local CookingConfig = GameConfig.Cooking
local CraftingConfig = GameConfig.Crafting

local CraftService = {}
CraftService.__index = CraftService

function CraftService.new(services)
	local self = setmetatable({}, CraftService)
	self._services = services
	self._recipes = {} :: { [string]: any }
	self._order = {} :: { any }
	for _, recipe in ipairs(GameConfig.Recipes) do
		self._recipes[recipe.Id] = recipe
		table.insert(self._order, recipe)
	end
	self._jobs = {} :: { [any]: any } -- [player] = { recipeId, recipe, startedAt, endsAt, duration, token }
	self._benches = {} :: { Vector3 }
	self._jobCounter = 0
	return self
end

function CraftService:Start()
	local folder = Workspace:FindFirstChild("Workbenches")
	if folder then
		for _, model in ipairs(folder:GetChildren()) do
			if model:IsA("Model") then
				local base = model.PrimaryPart or model:FindFirstChild("InteractPart")
				if base and base:IsA("BasePart") then
					table.insert(self._benches, base.Position)
				end
			end
		end
	end
	if #self._benches == 0 then
		warn("[FROSTBOUND] No workbenches found in Workspace.Workbenches; workbench crafting is unavailable.")
	end
	Players.PlayerRemoving:Connect(function(player)
		self._jobs[player] = nil
	end)
end

function CraftService:GetRecipe(recipeId: string)
	return self._recipes[recipeId]
end

function CraftService:GetRecipes()
	return self._order
end

function CraftService:_nearWorkbench(position: Vector3): boolean
	local maxDistance = CraftingConfig.MaxDistance + CraftingConfig.DistanceTolerance
	for _, benchPosition in ipairs(self._benches) do
		if (position - benchPosition).Magnitude <= maxDistance then
			return true
		end
	end
	return false
end

function CraftService:_nearLitFire(position: Vector3): boolean
	local campfire = self._services.CampfireService
	if not campfire then
		return false
	end
	return campfire:GetNearestLitStation(position, CookingConfig.MaxDistance + CookingConfig.DistanceTolerance) ~= nil
end

-- Snapshot fragment for the inventory UI (nil when idle).
function CraftService:GetClientState(player: any)
	local job = self._jobs[player]
	if not job then
		return nil
	end
	return {
		recipeId = job.recipeId,
		remaining = math.max(0, job.endsAt - os.clock()),
		duration = job.duration,
	}
end

-- Handles RequestCraft(recipeId) after InteractionService payload validation.
-- Returns ok, messageForPlayer
function CraftService:HandleCraft(player: any, recipeId: string, ctx: any): (boolean, string?)
	local recipe = self._recipes[recipeId]
	if not recipe then
		return false, "هذه الوصفة غير متاحة."
	end
	if self._jobs[player] then
		return false, "أنت تطبخ شيئًا بالفعل."
	end
	local inventory = self._services.InventoryService

	-- Station proximity
	if recipe.Station == "Campfire" then
		if not self:_nearLitFire(ctx.rootPosition) then
			return false, "قف قرب نار مشتعلة لتطبخ."
		end
	else
		if not self:_nearWorkbench(ctx.rootPosition) then
			return false, "استخدم طاولة العمل لصناعة هذا."
		end
	end

	-- Ingredients (counts include equipped gear, e.g. the equipped Rusty Axe)
	for _, ingredient in ipairs(recipe.Ingredients) do
		if not inventory:HasItem(player, ingredient.Id, ingredient.Amount) then
			local def = ItemDefinitions.Get(ingredient.Id)
			return false, string.format("ينقصك %s (تحتاج %d).", if def then def.Name else ingredient.Id, ingredient.Amount)
		end
	end

	-- Atomicity pre-check: ingredients removed + output added must fit.
	local canCraft, reason = inventory:CanCraft(player, recipe.Ingredients, recipe.Output)
	if not canCraft then
		return false, reason or "حقيبتك ممتلئة."
	end

	-- Consume ingredients without yielding in between.
	for _, ingredient in ipairs(recipe.Ingredients) do
		local removed, err = inventory:RemoveItem(player, ingredient.Id, ingredient.Amount)
		if not removed then
			return false, err or "المكوّنات ناقصة."
		end
	end

	local outputDef = ItemDefinitions.Get(recipe.Output.Id)
	local outputName = if outputDef then outputDef.Name else recipe.Output.Id

	if recipe.Station == "Campfire" then
		self._jobCounter += 1
		-- Chilled hands cook slower (interaction speed debuff at Cold Level 1+).
		local speed = 1
		local survival = self._services.SurvivalService
		if survival and survival.GetInteractionSpeed then
			speed = survival:GetInteractionSpeed(player)
		end
		local duration = CookingConfig.DurationSeconds / math.max(0.1, speed)
		local job = {
			recipeId = recipeId,
			recipe = recipe,
			startedAt = os.clock(),
			duration = duration,
			endsAt = os.clock() + duration,
			token = self._jobCounter,
		}
		self._jobs[player] = job
		inventory:Push(player)
		task.delay(duration, function()
			self:_finishJob(player, job)
		end)
		return true, string.format("يطبخ %s (%d ثانية)...", outputName, math.floor(duration + 0.5))
	end

	-- Workbench recipes are instant.
	local added, err = inventory:AddItem(player, recipe.Output.Id, recipe.Output.Amount)
	if not added then
		for _, ingredient in ipairs(recipe.Ingredients) do
			inventory:AddItem(player, ingredient.Id, ingredient.Amount)
		end
		return false, err or "حقيبتك ممتلئة."
	end
	local quantity = if recipe.Output.Amount > 1 then " ×" .. recipe.Output.Amount else ""
	return true, string.format("صنعت %s%s.", outputName, quantity)
end

function CraftService:_finishJob(player: any, job: any)
	if self._jobs[player] ~= job then
		return
	end
	self._jobs[player] = nil
	if typeof(player) == "Instance" and player:IsA("Player") and player.Parent ~= Players then
		return
	end
	local inventory = self._services.InventoryService
	if not inventory:GetInventory(player) then
		return
	end
	local recipe = job.recipe
	local outputDef = ItemDefinitions.Get(recipe.Output.Id)
	local outputName = if outputDef then outputDef.Name else recipe.Output.Id
	local interaction = self._services.InteractionService

	local ok = inventory:AddItem(player, recipe.Output.Id, recipe.Output.Amount)
	if not ok then
		-- The pack filled up while cooking: return what still fits and report clearly.
		local refunded = inventory:AddItemsFit(player, recipe.Ingredients)
		local totalIngredients = 0
		for _, ingredient in ipairs(recipe.Ingredients) do
			totalIngredients += ingredient.Amount
		end
		local refundedCount = 0
		for _, entry in ipairs(refunded) do
			refundedCount += entry.amount
		end
		local message
		if refundedCount >= totalIngredients then
			message = "انتهى الطبخ لكن حقيبتك ممتلئة. أعدنا المكوّنات."
		else
			message = "انتهى الطبخ لكن حقيبتك ممتلئة وضاع بعض المكوّنات."
		end
		if interaction then
			interaction:Notify(player, "warning", message)
		end
		inventory:Push(player)
		return
	end

	-- AddItem already pushed a snapshot with the craft job cleared.
	if interaction then
		local quantity = if recipe.Output.Amount > 1 then " ×" .. recipe.Output.Amount else ""
		interaction:Notify(player, "success", string.format("%s%s جاهز.", outputName, quantity))
	end
end

return CraftService
