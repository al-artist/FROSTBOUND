--!strict
-- Fishing holes (Workspace.FishingSpots). Requires an equipped Fishing Rod, a cast duration,
-- proximity at completion, per-player cooldown and a busy flag per spot.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ItemDefinitions = require(Shared:WaitForChild("ItemDefinitions"))

local F = GameConfig.Fishing

local FishingService = {}
FishingService.__index = FishingService

function FishingService.new(services)
	local self = setmetatable({}, FishingService)
	self._services = services
	self._spots = {} :: { [string]: any }
	self._order = {} :: { string }
	self._playerCooldowns = {} :: { [any]: number }
	self._casts = {} :: { [any]: any }
	self._rng = Random.new(math.floor((os.clock() * 1000 + 77) % 2147483647))
	return self
end

function FishingService:_discover()
	local folder = Workspace:FindFirstChild("FishingSpots")
	if not folder then
		warn("[FROSTBOUND] Workspace.FishingSpots is missing; no fishing spots loaded.")
		return
	end
	for _, model in ipairs(folder:GetChildren()) do
		if model:IsA("Model") then
			local id = tostring(model:GetAttribute("SpotId") or model.Name)
			local interact = model.PrimaryPart or model:FindFirstChild("InteractPart")
			if interact and interact:IsA("BasePart") then
				local spot = {
					id = id,
					model = model,
					position = interact.Position,
					prompt = interact:FindFirstChildOfClass("ProximityPrompt"),
					busyUntil = 0,
					busy = false,
				}
				self._spots[id] = spot
				table.insert(self._order, id)
				model:SetAttribute("SpotId", id)
				model:SetAttribute("Busy", false)
			else
				warn(string.format("[FROSTBOUND] Fishing spot %s has no BasePart.", model:GetName()))
			end
		end
	end
end

function FishingService:_setBusy(spot: any, busy: boolean)
	spot.busy = busy
	spot.model:SetAttribute("Busy", busy)
end

function FishingService:Start()
	self:_discover()
	Players.PlayerRemoving:Connect(function(player)
		self._playerCooldowns[player] = nil
		self._casts[player] = nil
	end)
end

function FishingService:GetSpot(id: string)
	return self._spots[id]
end

-- Handles RequestInteract action "Fish". Returns ok, messageForPlayer
function FishingService:HandleFish(player: any, targetId: string, ctx: any): (boolean, string?)
	local spot = self._spots[targetId]
	if not spot then
		return false, "لا يوجد مكان صيد هنا."
	end
	local distance = (ctx.rootPosition - spot.position).Magnitude
	if distance > F.InteractDistance + F.DistanceTolerance then
		return false, "اقترب أكثر من ثقب الصيد."
	end
	local inventory = self._services.InventoryService
	if inventory:GetEquipped(player, "Tool") ~= F.RequiredTool then
		local def = ItemDefinitions.Get(F.RequiredTool)
		return false, string.format("جهّز %s لتصطاد هنا.", if def then def.Name else "صنارة صيد")
	end
	local now = os.clock()
	if self._casts[player] then
		return false, "أنت تصطاد بالفعل."
	end
	local nextAllowed = self._playerCooldowns[player] or 0
	if now < nextAllowed then
		return false, "انتظر لحظة حتى تعود الأسماك."
	end
	if spot.busy and now < spot.busyUntil then
		return false, "هذا الثقب مستخدم بالفعل."
	end

	-- Chilled hands cast slower (interaction speed debuff at Cold Level 1+).
	local speed = 1
	local survival = self._services.SurvivalService
	if survival and survival.GetInteractionSpeed then
		speed = survival:GetInteractionSpeed(player)
	end
	local castDuration = F.CastDurationSeconds / math.max(0.1, speed)
	local job = { spot = spot, player = player, endsAt = now + castDuration, duration = castDuration }
	self._casts[player] = job
	spot.busyUntil = job.endsAt
	self:_setBusy(spot, true)
	task.delay(castDuration, function()
		self:_finishCast(player, job)
	end)
	return true, "ألقيت الصنارة... ابقَ ثابتًا."
end

function FishingService:_finishCast(player: any, job: any)
	if self._casts[player] == job then
		self._casts[player] = nil
	end
	local spot = job.spot
	spot.busyUntil = 0
	self:_setBusy(spot, false)

	local interaction = self._services.InteractionService
	local function notify(level: string, text: string)
		if interaction then
			interaction:Notify(player, level, text)
		end
	end

	if typeof(player) == "Instance" and player:IsA("Player") and player.Parent ~= Players then
		return
	end
	local inventory = self._services.InventoryService
	if not inventory:GetInventory(player) then
		return
	end
	local now = os.clock()

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local stillThere = root ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		and (root.Position - spot.position).Magnitude <= F.InteractDistance + F.DistanceTolerance + F.MoveCancelTolerance
	if not stillThere then
		self._playerCooldowns[player] = now + F.MissCooldownSeconds
		notify("warning", "تحركت بعيدًا — أُلغي الصيد.")
		return
	end
	if inventory:GetEquipped(player, "Tool") ~= F.RequiredTool then
		self._playerCooldowns[player] = now + F.MissCooldownSeconds
		notify("warning", "أعدت الصنارة — أُلغي الصيد.")
		return
	end

	if self._rng:NextNumber() <= F.SuccessChance then
		local amount = 1
		if self._rng:NextNumber() <= F.ExtraFishChance then
			amount = math.min(F.MaxFishPerCatch, amount + 1)
		end
		local ok, _, added = inventory:AddItem(player, F.ResultItem, amount)
		if not ok then
			self._playerCooldowns[player] = now + F.MissCooldownSeconds
			notify("warning", "حقيبتك ممتلئة — هربت السمكة.")
			return
		end
		self._playerCooldowns[player] = now + F.SuccessCooldownSeconds
		local def = ItemDefinitions.Get(F.ResultItem)
		local name = if def then def.Name else F.ResultItem
		local caught = added or 1
		notify("success", if caught > 1 then string.format("أمسكت %s ×%d!", name, caught) else string.format("أمسكت %s!", name))
	else
		self._playerCooldowns[player] = now + F.MissCooldownSeconds
		notify("info", "هربت السمكة. حاول مرة أخرى.")
	end
end

return FishingService
