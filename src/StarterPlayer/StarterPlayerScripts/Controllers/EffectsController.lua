--!strict
-- Cold visual feedback (client-only): frost vignette overlay, blurry/tinted vision at
-- Cold Level 2+, and a subtle camera shake from Cold Level 1. Driven by the server's
-- PlayerState snapshot (frostOverlay, coldLevel, shaking) so the server stays authoritative
-- over how cold you are while the client only interpolates visuals.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local EffectsController = {}
EffectsController.__index = EffectsController

local FROST_COLOR = Color3.fromRGB(206, 231, 253)

local function add(parent: Instance, className: string, props: { [string]: any }): any
	local instance = Instance.new(className)
	for key, value in pairs(props) do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	instance.Parent = parent
	return instance
end

function EffectsController.new(ctx)
	local self = setmetatable({}, EffectsController)
	self._player = ctx.player
	self._net = ctx.net
	self._targetFrost = 0
	self._frost = 0
	self._coldLevel = 0
	self._shaking = false
	self._blurSize = 0
	self._lastVisual = -1
	self._accum = 0
	return self
end

function EffectsController:_onPlayerState(snap: any)
	if typeof(snap) ~= "table" then
		return
	end
	self._targetFrost = math.clamp(tonumber(snap.frostOverlay) or 0, 0, 1)
	self._coldLevel = math.clamp(math.floor(tonumber(snap.coldLevel) or 0), 0, 3)
	self._shaking = snap.shaking == true and snap.alive ~= false
end

function EffectsController:_build()
	local playerGui = self._player:WaitForChild("PlayerGui")
	local gui = add(playerGui, "ScreenGui", {
		Name = "FrostboundEffects",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
		IgnoreGuiInset = true,
	})
	self._gui = gui

	local function edge(name: string, size: UDim2, position: UDim2, anchor: Vector2, rotation: number)
		local frame = add(gui, "Frame", {
			Name = name,
			Size = size,
			Position = position,
			AnchorPoint = anchor,
			BackgroundColor3 = FROST_COLOR,
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			Active = false,
		})
		local gradient = add(frame, "UIGradient", {
			Rotation = rotation,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
		})
		return gradient
	end
	self._edgeTop = edge("FrostTop", UDim2.new(1, 0, 0.26, 0), UDim2.new(0, 0, 0, 0), Vector2.new(0, 0), 90)
	self._edgeBottom = edge("FrostBottom", UDim2.new(1, 0, 0.26, 0), UDim2.new(0, 0, 1, 0), Vector2.new(0, 1), 90)
	self._edgeLeft = edge("FrostLeft", UDim2.new(0, 0.2, 1, 0), UDim2.new(0, 0, 0, 0), Vector2.new(0, 0), 0)
	self._edgeRight = edge("FrostRight", UDim2.new(0, 0.2, 1, 0), UDim2.new(1, 0, 0, 0), Vector2.new(1, 0), 0)

	-- Client-local post effects for blurry/tinted freezing vision.
	local blur = Lighting:FindFirstChild("ClientFrostBlur")
	if not blur then
		blur = Instance.new("BlurEffect")
		blur.Name = "ClientFrostBlur"
		blur.Size = 0
		blur.Parent = Lighting
	end
	self._blur = blur
	local tint = Lighting:FindFirstChild("ClientFrostTint")
	if not tint then
		tint = Instance.new("ColorCorrectionEffect")
		tint.Name = "ClientFrostTint"
		tint.Brightness = 0
		tint.Contrast = 0
		tint.Saturation = 0
		tint.TintColor = Color3.fromRGB(255, 255, 255)
		tint.Parent = Lighting
	end
	self._tint = tint
end

function EffectsController:_applyOverlay(frost: number)
	local a = 1 - 0.72 * frost -- edge alpha at the screen border (1 = invisible)
	local fade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, a),
		NumberSequenceKeypoint.new(0.55, math.min(1, a + 0.35)),
		NumberSequenceKeypoint.new(1, 1),
	})
	local fadeReverse = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, math.min(1, a + 0.35)),
		NumberSequenceKeypoint.new(1, a),
	})
	if self._edgeTop then
		self._edgeTop.Transparency = fade
		self._edgeBottom.Transparency = fadeReverse
	end
	if self._edgeLeft then
		self._edgeLeft.Transparency = fade
		self._edgeRight.Transparency = fadeReverse
	end
end

function EffectsController:Start()
	self:_build()
	self:_applyOverlay(0)
	self._connections = {
		self._net.PlayerState.OnClientEvent:Connect(function(snap)
			self:_onPlayerState(snap)
		end),
		RunService.RenderStepped:Connect(function(dt)
			-- Smooth frost overlay + post effects
			self._frost += (self._targetFrost - self._frost) * math.min(1, dt * 3)
			local cold = self._coldLevel
			local targetBlur = 0
			if cold >= 3 then
				targetBlur = 18 + self._frost * 6
			elseif cold == 2 then
				targetBlur = 9 + self._frost * 5
			end
			self._blurSize += (targetBlur - self._blurSize) * math.min(1, dt * 3)
			if self._blur then
				self._blur.Size = self._blurSize
			end
			if self._tint then
				local chill = math.clamp(cold / 3 + self._frost * 0.25, 0, 1)
				self._tint.Saturation = -0.28 * chill
				self._tint.Contrast = 0.05 * chill
				self._tint.Brightness = -0.03 * math.clamp(cold - 2, 0, 1)
				self._tint.TintColor = Color3.fromRGB(255 - 22 * chill, 255 - 8 * chill, 255)
			end
			self._accum += dt
			if self._accum >= 0.08 and math.abs(self._frost - self._lastVisual) > 0.004 then
				self._accum = 0
				self._lastVisual = self._frost
				self:_applyOverlay(self._frost)
			end

			-- Camera shake via Humanoid.CameraOffset (local visual only).
			local character = self._player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				if self._shaking and cold >= 1 and humanoid.Health > 0 then
					local amp = if cold == 1 then 0.06 elseif cold == 2 then 0.12 else 0.2
					local t = os.clock()
					local offset = Vector3.new(
						(math.sin(t * 31.7) + 0.5 * math.sin(t * 17.3)) * amp,
						(math.cos(t * 27.1) + 0.5 * math.sin(t * 41.9)) * amp * 0.8,
						0
					)
					humanoid.CameraOffset = humanoid.CameraOffset:Lerp(offset, math.min(1, dt * 18))
				elseif humanoid.CameraOffset.Magnitude > 0.0005 then
					humanoid.CameraOffset = humanoid.CameraOffset:Lerp(Vector3.zero, math.min(1, dt * 8))
				end
			end
		end),
	}
end

return EffectsController
