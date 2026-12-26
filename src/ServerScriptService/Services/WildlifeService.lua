--!strict
-- Server-authoritative wildlife (Workspace.Wildlife). Each animal is a model moved by the
-- server with a simple state machine: Wander -> Flee -> Rest -> Wander, plus Dead -> respawn.
-- Hunting is a server-validated interaction (RequestInteract action "Hunt") with tool damage.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ItemDefinitions = require(Shared:WaitForChild("ItemDefinitions"))

local W = GameConfig.Wildlife
local HuntConfig = W.Hunt
local Species = W.Species

local WildlifeService = {}
WildlifeService.__index = WildlifeService

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

function WildlifeService.new(services)
	local self = setmetatable({}, WildlifeService)
	self._services = services
	self._animals = {} :: { [string]: any }
	self._order = {} :: { string }
	self._rng = Random.new(math.floor((os.clock() * 1000 + 311) % 2147483647))
	self._hitCooldowns = {} :: { [any]: number }
	self._lastTick = os.clock()
	self._accum = 0
	self._connection = nil
	return self
end

function WildlifeService:_discover()
	local folder = Workspace:FindFirstChild("Wildlife")
	if not folder then
		warn("[FROSTBOUND] Workspace.Wildlife is missing; no animals loaded.")
		return
	end
	for _, model in ipairs(folder:GetChildren()) do
		if model:IsA("Model") then
			local id = tostring(model:GetAttribute("AnimalId") or model.Name)
			local speciesName = tostring(model:GetAttribute("Species") or "Rabbit")
			local species = Species[speciesName]
			local body = model.PrimaryPart or model:FindFirstChild("Body")
			if species and body and body:IsA("BasePart") then
				local others = {}
				for _, descendant in ipairs(model:GetDescendants()) do
					if descendant:IsA("BasePart") and descendant ~= body then
						table.insert(others, { part = descendant, original = descendant.Transparency })
					end
				end
				local home = model:GetPivot()
				local look = home.LookVector
				local animal = {
					id = id,
					model = model,
					body = body,
					prompt = body:FindFirstChildOfClass("ProximityPrompt"),
					speciesName = speciesName,
					species = species,
					homePosition = flat(home.Position),
					position = flat(home.Position),
					height = home.Position.Y,
					yaw = math.atan2(-look.X, -look.Z),
					health = species.Health,
					maxHealth = species.Health,
					state = "Wander", -- Wander / Flee / Rest / Dead
					stateUntil = 0,
					moveDir = Vector3.new(0, 0, 1),
					deadUntil = 0,
					bodyOriginalTransparency = body.Transparency,
					otherParts = others,
				}
				self._animals[id] = animal
				table.insert(self._order, id)
				model:SetAttribute("AnimalId", id)
				model:SetAttribute("Species", speciesName)
				model:SetAttribute("DisplayName", species.DisplayName)
				model:SetAttribute("MaxHealth", species.Health)
				model:SetAttribute("Health", species.Health)
				model:SetAttribute("State", "Wander")
				local prompt = animal.prompt
				if prompt then
					prompt.ActionText = HuntConfig.ActionText
					prompt.ObjectText = species.DisplayName
					prompt.MaxActivationDistance = HuntConfig.InteractDistance
					prompt.KeyboardKeyCode = Enum.KeyCode.E
					prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
					prompt.HoldDuration = 0
					prompt.RequiresLineOfSight = false
				end
				self:_applyPose(animal)
			else
				warn(string.format("[FROSTBOUND] Wildlife model %s is invalid (unknown species or no Body part).", model:GetName()))
			end
		end
	end
end

function WildlifeService:_applyPose(animal: any)
	local cf = CFrame.new(animal.position.X, animal.height, animal.position.Z) * CFrame.Angles(0, animal.yaw, 0)
	animal.model:PivotTo(cf)
end

function WildlifeService:_setVisible(animal: any, visible: boolean)
	animal.body.Transparency = if visible then animal.bodyOriginalTransparency else 1
	for _, entry in ipairs(animal.otherParts) do
		entry.part.Transparency = if visible then entry.original else 1
	end
	if animal.prompt then
		animal.prompt.Enabled = visible
	end
	animal.model:SetAttribute("State", animal.state)
	animal.model:SetAttribute("Health", animal.health)
end

function WildlifeService:_setStateAttr(animal: any)
	animal.model:SetAttribute("State", animal.state)
end

function WildlifeService:_pickWanderDir(animal: any)
	local angle = self._rng:NextNumber() * math.pi * 2
	local radius = self._rng:NextNumber() * W.MaxHomeRadius
	local target = animal.homePosition + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
	local dir = flat(target - animal.position)
	if dir.Magnitude < 0.5 then
		dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	end
	animal.moveDir = dir.Unit
end

-- Nearest living player within maxDistance (XZ plane). Returns position or nil.
function WildlifeService:_nearestPlayerPosition(position: Vector3, maxDistance: number): Vector3?
	local best = nil
	local bestDistance = maxDistance
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		if character then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = character:FindFirstChild("HumanoidRootPart")
			if humanoid and root and humanoid.Health > 0 then
				local playerPos = flat(root.Position)
				local distance = (playerPos - position).Magnitude
				if distance <= bestDistance then
					best = playerPos
					bestDistance = distance
				end
			end
		end
	end
	return best
end

function WildlifeService:Start()
	self:_discover()
	Players.PlayerRemoving:Connect(function(player)
		self._hitCooldowns[player] = nil
	end)
	self._lastTick = os.clock()
	self._connection = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		self._accum += now - self._lastTick
		self._lastTick = now
		if self._accum < W.TickInterval then
			return
		end
		local stepDt = math.min(self._accum, 0.5)
		self._accum = 0
		self:_step(now, stepDt)
	end)
end

function WildlifeService:_step(now: number, dt: number)
	for _, id in ipairs(self._order) do
		local animal = self._animals[id]
		local species = animal.species

		if animal.state == "Dead" then
			if now >= animal.deadUntil then
				local angle = self._rng:NextNumber() * math.pi * 2
				local radius = self._rng:NextNumber() * (species.RespawnRadius or 6)
				animal.position = animal.homePosition + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
				animal.health = animal.maxHealth
				animal.state = "Rest"
				animal.stateUntil = now + 1.2
				self:_applyPose(animal)
				self:_setVisible(animal, true)
			end
			continue
		end

		-- Alert: someone close while calm -> flee away from them.
		if animal.state == "Wander" or animal.state == "Rest" then
			local nearest = self:_nearestPlayerPosition(animal.position, species.AlertDistance)
			if nearest then
				local away = flat(animal.position - nearest)
				if away.Magnitude < 0.01 then
					away = Vector3.new(1, 0, 0)
				end
				local tangent = Vector3.new(-away.Z, 0, away.X) * (self._rng:NextNumber() * 1.2 - 0.6)
				animal.moveDir = (away.Unit + tangent).Unit
				animal.state = "Flee"
				animal.stateUntil = now + species.FleeDuration
				self:_setStateAttr(animal)
			end
		end

		local moving = false
		if animal.state == "Flee" then
			if now >= animal.stateUntil then
				animal.state = "Rest"
				animal.stateUntil = now + species.RestDuration
				self:_setStateAttr(animal)
			else
				moving = true
			end
		elseif animal.state == "Rest" then
			if now >= animal.stateUntil then
				animal.state = "Wander"
				animal.stateUntil = now + species.WanderStepSeconds
				self:_setStateAttr(animal)
				self:_pickWanderDir(animal)
			end
		elseif animal.state == "Wander" then
			if now >= animal.stateUntil then
				if self._rng:NextNumber() < 0.35 then
					animal.state = "Rest"
					animal.stateUntil = now + 0.6 + self._rng:NextNumber() * 0.8
					self:_setStateAttr(animal)
				else
					self:_pickWanderDir(animal)
					animal.stateUntil = now + species.WanderStepSeconds
				end
			else
				moving = true
			end
		end

		if moving then
			local speed = if animal.state == "Flee" then species.FleeSpeed else species.WanderSpeed
			local newPos = animal.position + animal.moveDir * speed * dt
			local offset = flat(newPos - animal.homePosition)
			if offset.Magnitude > W.MaxStepFromHome then
				newPos = animal.homePosition + offset.Unit * W.MaxStepFromHome
				-- slide along the boundary in a consistent direction
				local tangent = Vector3.new(-animal.moveDir.Z, 0, animal.moveDir.X)
				local toHome = flat(animal.homePosition - newPos)
				animal.moveDir = if tangent:Dot(toHome) >= 0 then tangent else -tangent
			end
			animal.position = flat(newPos)
			animal.yaw = math.atan2(-animal.moveDir.X, -animal.moveDir.Z)
			self:_applyPose(animal)
		end
	end
end

function WildlifeService:GetAnimal(id: string)
	return self._animals[id]
end

-- Ordered list of every animal (used by RegionResetService).
function WildlifeService:GetAnimals(): { any }
	local list = {}
	for _, id in ipairs(self._order) do
		table.insert(list, self._animals[id])
	end
	return list
end

-- Returns a far-away animal to its untouched natural state (alive at home).
function WildlifeService:ResetAnimal(animal: any): boolean
	if not animal then
		return false
	end
	local away = (animal.position - animal.homePosition).Magnitude > 1
	if animal.state ~= "Dead" and not away and animal.health >= animal.maxHealth then
		return false
	end
	animal.position = animal.homePosition
	animal.health = animal.maxHealth
	animal.state = "Wander"
	animal.stateUntil = 0
	animal.moveDir = Vector3.new(0, 0, 1)
	animal.deadUntil = 0
	self:_applyPose(animal)
	self:_setVisible(animal, true)
	return true
end

-- Server-validated hunting strike (RequestInteract action "Hunt").
-- Returns ok, messageForPlayer
function WildlifeService:HandleHunt(player: any, targetId: string, ctx: any): (boolean, string?)
	local animal = self._animals[targetId]
	if not animal then
		return false, "لا يوجد شيء لاصطياده هنا."
	end
	if animal.state == "Dead" then
		return false, "هذا الحيوان اختفى بالفعل."
	end
	local now = os.clock()
	local nextHit = self._hitCooldowns[player] or 0
	if now < nextHit then
		return false, "انتظر لحظة قبل الضربة التالية."
	end
	local animalPos = Vector3.new(animal.position.X, animal.height, animal.position.Z)
	if (ctx.rootPosition - animalPos).Magnitude > HuntConfig.InteractDistance + HuntConfig.DistanceTolerance then
		return false, "اقترب أكثر من الحيوان."
	end

	local species = animal.species
	local inventory = self._services.InventoryService
	local effects = inventory:GetToolEffects(player)
	local damage = math.max(1, math.floor(tonumber(effects.HuntDamage) or HuntConfig.BareHandDamage))
	local lethal = damage >= animal.health

	local loot = {}
	if lethal then
		for _, drop in ipairs(species.Drops or {}) do
			local amount = self._rng:NextInteger(drop.Min, drop.Max)
			table.insert(loot, { id = drop.Id, amount = amount })
		end
		for _, extra in ipairs(species.Extras or {}) do
			if self._rng:NextNumber() < extra.Chance then
				table.insert(loot, { id = extra.Id, amount = extra.Amount })
			end
		end
		-- The killer must be able to carry the main meat before the lethal blow lands.
		if #loot > 0 and not inventory:CanFitAll(player, { loot[1] }) then
			return false, "حقيبتك ممتلئة — أفرغ مكانًا للحوم أولًا."
		end
	end

	self._hitCooldowns[player] = now + HuntConfig.HitCooldownSeconds
	animal.health -= damage

	if lethal then
		animal.health = 0
		animal.state = "Dead"
		animal.deadUntil = now + species.RespawnSeconds
		self:_setVisible(animal, false)
		local added = inventory:AddItemsFit(player, loot)
		local totalLoot = 0
		for _, entry in ipairs(loot) do
			totalLoot += entry.amount
		end
		local totalAdded = 0
		local parts = {}
		for _, entry in ipairs(added) do
			totalAdded += entry.amount
			local def = ItemDefinitions.Get(entry.id)
			local name = if def then def.Name else entry.id
			table.insert(parts, if entry.amount > 1 then string.format("%s ×%d", name, entry.amount) else name)
		end
		local message = string.format("اصطدت %s", species.DisplayName)
		if #parts > 0 then
			message ..= ": " .. table.concat(parts, "، ")
		end
		local leftover = totalLoot - totalAdded
		if leftover > 0 then
			message ..= string.format(" (تركت %d - الحقيبة ممتلئة)", leftover)
		end
		message ..= "."
		return true, message
	end

	animal.model:SetAttribute("Health", animal.health)
	local away = flat(animal.position - ctx.rootPosition)
	if away.Magnitude < 0.01 then
		away = Vector3.new(1, 0, 0)
	end
	animal.moveDir = away.Unit
	animal.state = "Flee"
	animal.stateUntil = now + species.FleeDuration
	self:_setStateAttr(animal)
	return true, string.format("أصبت %s (الصحة %d/%d).", species.DisplayName, animal.health, animal.maxHealth)
end

return WildlifeService
