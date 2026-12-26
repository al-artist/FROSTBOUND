--!strict
-- Turns ProximityPrompt triggers into validated server intents, plus the Shift sprint keys
-- and the F flashlight toggle. The client only sends (action, targetId) / boolean sprint
-- intent / equip intents; the server owns every authoritative value. "OpenPack" (workbench
-- prompt) is handled locally and never sent. Local hooks add instant feel (axe swing, wood
-- chips) when the player starts chopping a tree.

local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")

local InteractionController = {}
InteractionController.__index = InteractionController

function InteractionController.new(ctx)
	local self = setmetatable({}, InteractionController)
	self._player = ctx.player
	self._interactRemote = ctx.net.RequestInteract
	self._sprintRemote = ctx.net.RequestSprint
	self._config = ctx.config
	self._hooks = ctx.hooks
	self._connections = {}
	return self
end

function InteractionController:_isSprintKey(input: InputObject): boolean
	local key = input.KeyCode
	return key == Enum.KeyCode.LeftShift or key == Enum.KeyCode.RightShift
end

function InteractionController:Start()
	table.insert(self._connections, ProximityPromptService.PromptTriggered:Connect(function(prompt, triggeredPlayer)
		if triggeredPlayer and triggeredPlayer ~= self._player then
			return
		end
		local action = prompt:GetAttribute("Action")
		local targetId = prompt:GetAttribute("TargetId")
		if action == "OpenPack" then
			if self._hooks and self._hooks.openPack then
				self._hooks.openPack()
			end
			return
		end
		local I = self._config.Interaction
		if typeof(action) ~= "string" or #action == 0 or #action > I.MaxActionLength then
			return
		end
		if typeof(targetId) ~= "string" or #targetId == 0 or #targetId > I.MaxTargetIdLength then
			return
		end
		-- Instant local feedback when starting to chop a tree (axe swing + wood chips).
		if action == "Gather" and self._hooks and self._hooks.onTreeChop then
			self._hooks.onTreeChop(prompt)
		end
		self._interactRemote:FireServer(action, targetId)
	end))

	-- Hold Shift to sprint (desktop). The server decides if stamina/cold allows it.
	if self._sprintRemote then
		table.insert(self._connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then
				return
			end
			if self:_isSprintKey(input) then
				self._sprintRemote:FireServer(true)
			end
		end))
		table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
			if self:_isSprintKey(input) then
				self._sprintRemote:FireServer(false)
			end
		end))
	end

	-- F to toggle the flashlight (also works from the HUD button on touch devices).
	table.insert(self._connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		local flashlightKey = (self._config.Flashlight and self._config.Flashlight.Key) or Enum.KeyCode.F
		if input.KeyCode == flashlightKey then
			if self._hooks and self._hooks.toggleFlashlight then
				self._hooks.toggleFlashlight()
			end
		end
	end))
end

return InteractionController
