--!strict
-- FROSTBOUND client bootstrap (v0.4 Arabic kids edition). Loads shared data and starts the
-- HUD, cold effects, day/night atmosphere, hand items (axe + flashlight), pack UI, world UI
-- and interaction controllers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ItemDefinitions = require(Shared:WaitForChild("ItemDefinitions"))
local NetSchema = require(Shared:WaitForChild("NetSchema"))

local ctx = {
	player = player,
	config = GameConfig,
	items = ItemDefinitions,
	hooks = {},
	net = {
		RequestInteract = NetSchema.Get("RequestInteract"),
		RequestCraft = NetSchema.Get("RequestCraft"),
		RequestUse = NetSchema.Get("RequestUse"),
		RequestEquip = NetSchema.Get("RequestEquip"),
		RequestSprint = NetSchema.Get("RequestSprint"),
		PlayerState = NetSchema.Get("PlayerState"),
		InventoryState = NetSchema.Get("InventoryState"),
		WeatherState = NetSchema.Get("WeatherState"),
		Notification = NetSchema.Get("Notification"),
	},
}

local controllersFolder = script.Parent:WaitForChild("Controllers")
local CONTROLLER_ORDER = {
	"HUDController",
	"EffectsController",
	"AtmosphereController",
	"HandItemsController",
	"InventoryController",
	"WorldUIController",
	"InteractionController",
}

local controllers = {}
for _, name in ipairs(CONTROLLER_ORDER) do
	local module = controllersFolder:WaitForChild(name)
	local controller = require(module).new(ctx)
	controllers[name] = controller
end
ctx.controllers = controllers

-- HUD toast helper for client-side hints (used by the pack UI).
ctx.hooks.toast = function(level: string, text: string)
	controllers.HUDController:AddToast(level, text)
end

-- Instant local feedback when the player starts chopping a tree: axe swing + wood chips.
ctx.hooks.onTreeChop = function(prompt: any)
	local ok = pcall(function()
		local interact = prompt and prompt.Parent
		local model = interact and interact.Parent
		local handItems = controllers.HandItemsController
		local worldUI = controllers.WorldUIController
		if worldUI and worldUI.PlayTreeHit and model and model:IsA("Model") then
			worldUI:PlayTreeHit(model)
		end
		if handItems and handItems.PlayAxeSwing then
			handItems:PlayAxeSwing()
		end
	end)
	if not ok then
		-- local feedback must never break gameplay intents
	end
end

for _, name in ipairs(CONTROLLER_ORDER) do
	controllers[name]:Start()
end

-- Client-side handle for Studio test automation and debugging (no server data here).
shared.FrostboundClient = {
	controllers = controllers,
	hooks = ctx.hooks,
	config = GameConfig,
	items = ItemDefinitions,
}
