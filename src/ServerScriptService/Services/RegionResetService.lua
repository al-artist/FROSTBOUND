--!strict
-- Distant-area natural reset (v0.4).
-- Any gatherable node (chopped trees, picked bushes, mined rocks), looted container or dead /
-- displaced animal that is farther than World.RegionResetDistance from every player returns
-- to its untouched natural state. Coming back to an area later makes it feel brand new:
-- trees stand tall again, crates are ready to loot and animals are home.
-- Campfires are shared warmth stations and are intentionally never reset.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Cfg = GameConfig.World

local RegionResetService = {}
RegionResetService.__index = RegionResetService

function RegionResetService.new(services)
	local self = setmetatable({}, RegionResetService)
	self._services = services
	self._lastTick = os.clock()
	self._connection = nil
	self._lastResetCount = 0
	self._totalResets = 0
	return self
end

function RegionResetService:_playerPositions(): { Vector3 }
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(list, root.Position)
		end
	end
	return list
end

local function nearestFlatDistance(position: Vector3, points: { Vector3 }): number
	local best = math.huge
	for _, point in ipairs(points) do
		local dx = position.X - point.X
		local dz = position.Z - point.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance < best then
			best = distance
		end
	end
	return best
end

-- One sweep. `positions` may be passed by tests; otherwise live player positions are used.
-- Returns the number of things that returned to nature during this sweep.
function RegionResetService:Step(positions: { Vector3 }?): number
	local points = positions or self:_playerPositions()
	if #points == 0 then
		return 0
	end
	local limit = Cfg.RegionResetDistance
	local resetCount = 0

	local resource = self._services.ResourceService
	if resource and resource.GetNodes then
		for _, node in ipairs(resource:GetNodes()) do
			if (node.depleted or node.remaining < node.maxUses) and nearestFlatDistance(node.position, points) > limit then
				if resource:ResetNode(node) then
					resetCount += 1
				end
			end
		end
	end

	local loot = self._services.LootService
	if loot and loot.GetContainers then
		for _, container in ipairs(loot:GetContainers()) do
			if container.looted and nearestFlatDistance(container.position, points) > limit then
				if loot:ResetContainer(container) then
					resetCount += 1
				end
			end
		end
	end

	local wildlife = self._services.WildlifeService
	if wildlife and wildlife.GetAnimals then
		for _, animal in ipairs(wildlife:GetAnimals()) do
			local animalPos = Vector3.new(animal.position.X, 0, animal.position.Z)
			if nearestFlatDistance(animalPos, points) > limit and wildlife:ResetAnimal(animal) then
				resetCount += 1
			end
		end
	end

	self._lastResetCount = resetCount
	self._totalResets += resetCount
	return resetCount
end

function RegionResetService:Start()
	self._lastTick = os.clock()
	self._connection = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - self._lastTick < Cfg.RegionResetCheckSeconds then
			return
		end
		self._lastTick = now
		self:Step()
	end)
end

return RegionResetService
