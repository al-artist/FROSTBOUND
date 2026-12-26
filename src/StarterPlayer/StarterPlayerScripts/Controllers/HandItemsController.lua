--!strict
-- Player hand items (client-only visuals, v0.4):
--   * The starter axe is visible in the right hand (R15 RightHand / R6 Right Arm) and swings
--     with a natural overhead chop when the player triggers a tree prompt.
--   * Holding the Flashlight (equipped in the Utility slot via F / HUD button / pack) swaps
--     the axe for a detailed flashlight model, raises and bends the right arm into a natural
--     carry pose, aims the arm with the camera pitch, and projects a real SpotLight beam from
--     the lens along the camera's view (brighter at night, subtle idle/walk sway).
-- Supports both classic Motor6D avatars and the newer Avatar Joint Upgrade rigs that use
-- AnimationConstraint joints (we offset the joint's Attachment0.CFrame so default animations
-- keep playing on top of the carry pose).
-- The server stays authoritative: this controller only reads inventory equipment snapshots
-- and animates local rig joints / local models.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HandItemsController = {}
HandItemsController.__index = HandItemsController

local WOOD = Color3.fromRGB(118, 84, 56)
local LEATHER = Color3.fromRGB(64, 46, 36)
local STEEL = Color3.fromRGB(156, 168, 184)
local STEEL_LIGHT = Color3.fromRGB(206, 216, 228)
local RUST = Color3.fromRGB(140, 112, 92)
local FLASH_BODY = Color3.fromRGB(44, 52, 66)
local FLASH_HEAD = Color3.fromRGB(72, 82, 98)
local BRASS = Color3.fromRGB(214, 178, 98)
local LENS_WARM = Color3.fromRGB(255, 244, 214)
local LENS_OFF = Color3.fromRGB(150, 164, 178)
local SWITCH_AMBER = Color3.fromRGB(255, 176, 84)

local function setNetwork(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function newPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	setNetwork(p)
	p.Parent = parent
	return p
end

local function weldAll(root: BasePart, others: { BasePart })
	for _, other in ipairs(others) do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = other
		weld.Parent = root
	end
end

-- Finds the right arm joints on either rig technology (Motor6D or AnimationConstraint).
local function findJoint(character: Instance, name: string?): (Motor6D?, AnimationConstraint?)
	if not name then
		return nil, nil
	end
	local motor: Motor6D? = nil
	local constraint: AnimationConstraint? = nil
	for _, d in ipairs(character:GetDescendants()) do
		if d.Name == name then
			if d:IsA("Motor6D") then
				motor = d
			elseif d:IsA("AnimationConstraint") then
				constraint = d
			end
		end
	end
	return motor, constraint
end

function HandItemsController.new(ctx)
	local self = setmetatable({}, HandItemsController)
	self._player = ctx.player
	self._config = ctx.config
	self._net = ctx.net
	self._rig = nil
	self._axeModel = nil
	self._axeParts = {}
	self._flashModel = nil
	self._flashParts = {}
	self._flashLens = nil
	self._glowLight = nil
	self._beamPart = nil
	self._spot = nil
	self._toolId = false
	self._utilityId = false
	self._holdBlend = 0
	self._swingStart = -1
	self._swingDuration = 0.36
	self._aimDir = Vector3.new(0, 0, -1)
	self._daylight = 1
	self._moveBob = 0
	self._showAxe = false
	self._showFlash = false
	self._pendingShoulder = nil
	self._pendingElbow = nil
	self._poseShoulderActive = false
	self._poseElbowActive = false
	self._connections = {}

	-- Live-tunable grip / pose offsets (used while polishing visuals in Studio playtests).
	self.tunables = {
		-- Axe handle axis is local X. RotY(90) points it forward (-Z); RotZ(55) tilts it up.
		axeGrip = CFrame.new(0, -0.22, -0.02) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(55)),
		-- Flashlight body axis (+X toward the lens) points along the raised forearm.
		flashlightGrip = CFrame.new(0, -0.05, -0.05) * CFrame.Angles(0, 0, math.rad(-90)),
		-- Arm pose in TORSO space (+X = character right, +Y = up, -Z = forward):
		-- +X pitch raises the arm forward; negative Z roll tucks it slightly inward.
		holdPitch = math.rad(48),
		holdRoll = math.rad(-14),
		holdYaw = 0,
		holdElbow = math.rad(44),
		-- Axe chop swing (torso-space X pitch): overhead raise, then a forward-down strike.
		swingUp = math.rad(150),
		swingDown = math.rad(30),
		R6GripDown = CFrame.new(0, -0.9, 0),
	}
	return self
end

-- Model builders ----------------------------------------------------------------
function HandItemsController:_buildAxe(character: Instance)
	local model = Instance.new("Model")
	model.Name = "FrostboundAxe"
	local reinforced = self._toolId == "ReinforcedAxe"
	local headColor = if reinforced then Color3.fromRGB(206, 178, 112) else RUST
	local edgeColor = if reinforced then Color3.fromRGB(240, 226, 176) else STEEL_LIGHT

	local handle = newPart(model, "Handle", Vector3.new(3.0, 0.3, 0.3), CFrame.new(), WOOD, Enum.Material.Wood, Enum.PartType.Cylinder)
	local wrap = newPart(model, "GripWrap", Vector3.new(0.62, 0.38, 0.38), CFrame.new(-0.72, 0, 0), LEATHER, Enum.Material.Fabric, Enum.PartType.Cylinder)
	local head = newPart(model, "Head", Vector3.new(0.52, 1.12, 0.78), CFrame.new(1.12, 0.1, 0), headColor, Enum.Material.SmoothPlastic)
	local edge = newPart(model, "Edge", Vector3.new(0.2, 1.0, 0.92), CFrame.new(1.4, 0.1, 0), edgeColor, Enum.Material.SmoothPlastic)
	local pommel = newPart(model, "Pommel", Vector3.new(0.22, 0.42, 0.42), CFrame.new(-1.46, 0, 0), STEEL, Enum.Material.SmoothPlastic)
	weldAll(handle, { wrap, head, edge, pommel })
	model.PrimaryPart = handle
	model.Parent = character
	self._axeModel = model
	self._axeParts = { handle, wrap, head, edge, pommel }
end

function HandItemsController:_buildFlashlight(character: Instance)
	local model = Instance.new("Model")
	model.Name = "FrostboundFlashlight"
	local body = newPart(model, "Body", Vector3.new(1.9, 0.5, 0.5), CFrame.new(), FLASH_BODY, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	local head = newPart(model, "Head", Vector3.new(0.55, 0.84, 0.84), CFrame.new(1.1, 0, 0), FLASH_HEAD, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	local bezel = newPart(model, "Bezel", Vector3.new(0.16, 0.96, 0.96), CFrame.new(1.42, 0, 0), BRASS, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	local lens = newPart(model, "Lens", Vector3.new(0.08, 0.76, 0.76), CFrame.new(1.52, 0, 0), LENS_OFF, Enum.Material.Neon, Enum.PartType.Cylinder)
	local grip = newPart(model, "Grip", Vector3.new(0.7, 0.58, 0.64), CFrame.new(-0.35, -0.26, 0), FLASH_BODY, Enum.Material.SmoothPlastic)
	local switch = newPart(model, "Switch", Vector3.new(0.34, 0.14, 0.2), CFrame.new(-0.2, 0.29, 0), SWITCH_AMBER, Enum.Material.SmoothPlastic)
	weldAll(body, { head, bezel, lens, grip, switch })
	model.PrimaryPart = body
	model.Parent = character
	self._flashModel = model
	self._flashParts = { body, head, bezel, lens, grip, switch }
	self._flashLens = lens

	-- Tiny local glow around the lens when lit (extra sparkle besides the beam).
	local glow = Instance.new("PointLight")
	glow.Name = "LensGlow"
	glow.Color = LENS_WARM
	glow.Range = 9
	glow.Brightness = 0.9
	glow.Shadows = false
	glow.Enabled = false
	glow.Parent = lens
	self._glowLight = glow
end

function HandItemsController:_buildBeam()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if not self._beamPart then
		local part = Instance.new("Part")
		part.Name = "FrostboundBeamLens"
		part.Size = Vector3.new(0.2, 0.2, 0.2)
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Massless = true
		part.Parent = camera
		self._beamPart = part

		local spot = Instance.new("SpotLight")
		spot.Name = "FlashlightBeam"
		local cfg = self._config.Flashlight
		spot.Face = Enum.NormalId.Front
		spot.Angle = cfg.Angle
		spot.Range = cfg.Range
		spot.Color = cfg.Color
		spot.Brightness = cfg.BrightnessNight
		spot.Shadows = true
		spot.Enabled = false
		spot.Parent = part
		self._spot = spot
	end
end

-- Joint pose helpers ---------------------------------------------------------------
-- Rotates the joint by `offset` (expressed in the joint's PARENT part space) around the
-- joint's own position, so the child limb rotates but the joint never slides away.
local function posedJointCFrame(baseCF: CFrame, offset: CFrame): CFrame
	local p = baseCF.Position
	return CFrame.new(p) * offset * CFrame.new(-p) * baseCF
end

function HandItemsController:_applyShoulder(offset: CFrame, writeConstraint: boolean)
	local rig = self._rig
	if not rig then
		return
	end
	if rig.shoulderMotor and rig.baseShoulder then
		rig.shoulderMotor.C0 = posedJointCFrame(rig.baseShoulder, offset)
	elseif writeConstraint and rig.shoulderConstraint then
		-- Avatar Joint Upgrade rigs: the Animator rewrites the rig attachments every step,
		-- so the supported procedural hook is the joint's Transform (same channel animations
		-- use). We only write it while carrying / swinging, so normal arm animations play
		-- untouched the rest of the time.
		rig.shoulderConstraint.Transform = offset
	end
end

function HandItemsController:_applyElbow(offset: CFrame, writeConstraint: boolean)
	local rig = self._rig
	if not rig then
		return
	end
	if rig.elbowMotor and rig.baseElbow then
		rig.elbowMotor.C0 = posedJointCFrame(rig.baseElbow, offset)
	elseif writeConstraint and rig.elbowConstraint then
		rig.elbowConstraint.Transform = offset
	end
end

-- Rig capture ----------------------------------------------------------------------
function HandItemsController:_captureRig(character: Instance)
	self._rig = nil
	self._axeModel = nil
	self._flashModel = nil
	self._flashParts = {}
	self._axeParts = {}
	self._flashLens = nil

	-- R15 first, R6 fallback.
	local rightHand = character:FindFirstChild("RightHand")
	local rightArm = character:FindFirstChild("Right Arm")
	local handPart: BasePart? = nil
	local kind = "R15"
	local handOffset = CFrame.identity
	if rightHand and rightHand:IsA("BasePart") then
		handPart = rightHand
	elseif rightArm and rightArm:IsA("BasePart") then
		handPart = rightArm
		kind = "R6"
		handOffset = self.tunables.R6GripDown
	end
	if not handPart then
		return
	end

	local shoulderName = if kind == "R15" then "RightShoulder" else "Right Shoulder"
	local shoulderMotor, shoulderConstraint = findJoint(character, shoulderName)
	local elbowMotor, elbowConstraint = findJoint(character, if kind == "R15" then "RightElbow" else nil)

	local rig: any = {
		kind = kind,
		hand = handPart,
		handOffset = handOffset,
		shoulderMotor = shoulderMotor,
		shoulderConstraint = shoulderConstraint,
		elbowMotor = elbowMotor,
		elbowConstraint = elbowConstraint,
	}
	-- Base pose for Motor6D rigs (C0). AnimationConstraint rigs are driven via Transform.
	if shoulderMotor then
		rig.baseShoulder = shoulderMotor.C0
		rig.shoulderMode = "motor"
	elseif shoulderConstraint then
		rig.shoulderMode = "constraint"
	end
	if elbowMotor then
		rig.baseElbow = elbowMotor.C0
	elseif elbowConstraint then
		rig.elbowMode = "constraint"
	end
	self._rig = rig

	self:_buildAxe(character)
	self:_buildFlashlight(character)
	local handCF = handPart.CFrame * handOffset
	local axeHandle = self._axeModel.PrimaryPart
	if axeHandle then
		axeHandle.CFrame = handCF * self.tunables.axeGrip
		local w1 = Instance.new("WeldConstraint")
		w1.Name = "AxeToHand"
		w1.Part0 = axeHandle
		w1.Part1 = handPart
		w1.Parent = axeHandle
	end
	local flashBody = self._flashModel.PrimaryPart
	if flashBody then
		flashBody.CFrame = handCF * self.tunables.flashlightGrip
		local w2 = Instance.new("WeldConstraint")
		w2.Name = "FlashlightToHand"
		w2.Part0 = flashBody
		w2.Part1 = handPart
		w2.Parent = flashBody
	end
	self:_buildBeam()
	self:_refreshVisibility()
	self._player:SetAttribute("FB_RigMode", tostring(rig.shoulderMode))
	self._player:SetAttribute("FB_RigKind", kind)
end

function HandItemsController:_setPartsVisible(parts: { BasePart }, visible: boolean)
	for _, part in ipairs(parts) do
		if part and part.Parent then
			part.LocalTransparencyModifier = if visible then 0 else 1
		end
	end
end

function HandItemsController:_refreshVisibility()
	local showFlash = self._utilityId == "Flashlight"
	local isAxeTool = self._toolId == "RustyAxe" or self._toolId == "ReinforcedAxe"
	local showAxe = isAxeTool and not showFlash
	self._showAxe = showAxe
	self._showFlash = showFlash
	if self._axeModel then
		self:_setPartsVisible(self._axeParts, showAxe)
	end
	if self._flashModel then
		self:_setPartsVisible(self._flashParts, showFlash)
	end
	if self._flashLens then
		self._flashLens.Color = if showFlash then LENS_WARM else LENS_OFF
		self._flashLens.Transparency = if showFlash then 0.15 else 0.35
	end
	if self._glowLight then
		self._glowLight.Enabled = showFlash
	end
	if not showFlash and self._spot then
		self._spot.Enabled = false
	end
end

-- Called by the interaction controller when the player starts chopping a tree.
function HandItemsController:PlayAxeSwing()
	if self._showFlash then
		return
	end
	self._swingStart = os.clock()
end

function HandItemsController:_onInventoryState(snap: any)
	if typeof(snap) ~= "table" or typeof(snap.equipment) ~= "table" then
		return
	end
	local equipment = snap.equipment
	local tool = equipment.Tool
	local utility = equipment.Utility
	local changedTool = (tool ~= self._toolId)
	self._toolId = if typeof(tool) == "string" and tool ~= "" then tool else false
	self._utilityId = if typeof(utility) == "string" and utility ~= "" then utility else false
	if changedTool and self._axeModel and self._rig and self._rig.hand then
		-- Rebuild the axe if a different axe was equipped so the head colour matches.
		self._axeModel:Destroy()
		self._axeModel = nil
		self:_buildAxe(self._player.Character :: any)
		local axeHandle = self._axeModel and self._axeModel.PrimaryPart
		if axeHandle then
			axeHandle.CFrame = self._rig.hand.CFrame * self._rig.handOffset * self.tunables.axeGrip
			local w = Instance.new("WeldConstraint")
			w.Name = "AxeToHand"
			w.Part0 = axeHandle
			w.Part1 = self._rig.hand
			w.Parent = axeHandle
		end
	end
	self:_refreshVisibility()
end

function HandItemsController:_onWeatherState(snap: any)
	if typeof(snap) == "table" then
		self._daylight = math.clamp(tonumber(snap.daylight) or 1, 0, 1)
	end
end

function HandItemsController:_onCharacterAdded(character: Model)
	-- Wait until the rig parts and joints exist, then capture the rest pose.
	task.spawn(function()
		local hand = character:WaitForChild("RightHand", 6) or character:WaitForChild("Right Arm", 2)
		if not hand then
			self._player:SetAttribute("FB_CaptureErr", "no hand part")
			return
		end
		local humanoid = character:WaitForChild("Humanoid", 4)
		local root = character:WaitForChild("HumanoidRootPart", 4)
		if not humanoid or not root then
			return
		end
		task.wait(0.05)
		if self._player.Character ~= character then
			return
		end
		local ok, err = pcall(function()
			self:_captureRig(character)
		end)
		self._player:SetAttribute("FB_CaptureErr", if ok then "" else tostring(err))
	end)
end

-- Frame update -------------------------------------------------------------------------
function HandItemsController:_update(dt: number)
	local character = self._player.Character
	local rig = self._rig
	if not character or not rig or not rig.hand or not rig.hand.Parent then
		return
	end
	local now = os.clock()
	local camera = Workspace.CurrentCamera

	local flashWanted = self._utilityId == "Flashlight" and self._showFlash == true
	local targetHold = if flashWanted then 1 else 0
	self._holdBlend += (targetHold - self._holdBlend) * math.min(1, dt * 9)
	if math.abs(self._holdBlend - targetHold) < 0.002 then
		self._holdBlend = targetHold
	end
	local hold = self._holdBlend

	-- Subtle walking bob while holding the flashlight.
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local moving = humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
	self._moveBob += ((if moving then 1 else 0) - self._moveBob) * math.min(1, dt * 6)

	local pitch = 0
	local lookDir = Vector3.new(0, 0, -1)
	if camera then
		lookDir = camera.CFrame.LookVector
		pitch = math.asin(math.clamp(lookDir.Y, -1, 1))
	end

	-- Right shoulder: flashlight carry pose (blended), or axe chop swing on top of rest pose.
	local shoulderOffset = CFrame.identity
	if hold > 0.001 then
		local swayY = math.sin(now * 1.7) * 0.012 + self._moveBob * math.sin(now * 10) * 0.025
		local swayX = math.cos(now * 8.5) * 0.014 * self._moveBob
		local aimPitch = math.clamp(pitch * 0.85, math.rad(-55), math.rad(55))
		local holdOffset = CFrame.new(swayX, swayY, 0)
			* CFrame.Angles(self.tunables.holdPitch + aimPitch, self.tunables.holdYaw, self.tunables.holdRoll)
		shoulderOffset = shoulderOffset:Lerp(holdOffset, hold)
	end
	if self._swingStart >= 0 and hold < 0.25 then
		local p = (now - self._swingStart) / self._swingDuration
		if p >= 1 then
			self._swingStart = -1
		else
			local angle: number
			if p < 0.3 then
				local t = p / 0.3
				angle = self.tunables.swingUp * (t * t * (3 - 2 * t))
			else
				local t = (p - 0.3) / 0.7
				angle = self.tunables.swingUp + (self.tunables.swingDown - self.tunables.swingUp) * (t * (2 - t))
			end
			shoulderOffset = shoulderOffset * CFrame.Angles(angle, 0, 0)
		end
	end
	-- Queue the joint pose; it is written during Stepped (before physics) so it lines up
	-- with the frame the Animator and the AnimationConstraint solver evaluate.
	self._pendingShoulder = shoulderOffset
	self._poseShoulderActive = hold > 0.001 or self._swingStart >= 0
	self._pendingElbow = CFrame.Angles(self.tunables.holdElbow * hold, 0, 0)
	self._poseElbowActive = hold > 0.001

	-- Flashlight beam: lens -> camera look direction (smoothly aimed), brightness by daylight.
	if self._spot and self._beamPart and self._flashLens then
		local beamOn = flashWanted and hold > 0.35 and camera ~= nil
		if beamOn then
			self._aimDir = self._aimDir:Lerp(lookDir, math.min(1, dt * 16))
			if self._aimDir.Magnitude < 0.01 then
				self._aimDir = lookDir
			end
			self._aimDir = self._aimDir.Unit
			local lensPos = self._flashLens.Position
			local origin = lensPos + self._aimDir * 0.1
			self._beamPart.CFrame = CFrame.lookAt(origin, origin + self._aimDir * 20)
			local cfg = self._config.Flashlight
			self._spot.Brightness = cfg.BrightnessDay + (cfg.BrightnessNight - cfg.BrightnessDay) * (1 - self._daylight)
			self._spot.Enabled = true
			if self._glowLight then
				self._glowLight.Enabled = true
			end
		else
			self._spot.Enabled = false
			if self._glowLight then
				self._glowLight.Enabled = flashWanted
			end
		end
	end

	-- Axe visibility: hide it while the flashlight is being carried.
	if self._axeModel then
		local axeShow = self._showAxe == true and hold < 0.4
		self:_setPartsVisible(self._axeParts, axeShow)
	end

	-- Debug mirrors (cheap, readable from tests): beam + pose are actually applied.
	self._player:SetAttribute("FB_Hold", hold)
	self._player:SetAttribute("FB_BeamOn", self._spot ~= nil and self._spot.Enabled or false)
end

-- Written every Stepped (pre-physics): Motor6D rigs get C0 offsets (animations layer on top);
-- AnimationConstraint rigs get Transform (the same channel the Animator writes), only while
-- carrying or swinging, so normal arm animations play untouched otherwise.
function HandItemsController:_applyPose()
	local rig = self._rig
	if not rig then
		return
	end
	local shoulderOffset = self._pendingShoulder or CFrame.identity
	if rig.shoulderMotor and rig.baseShoulder then
		rig.shoulderMotor.C0 = posedJointCFrame(rig.baseShoulder, shoulderOffset)
	elseif rig.shoulderConstraint and self._poseShoulderActive then
		rig.shoulderConstraint.Transform = shoulderOffset
	end
	local elbowOffset = self._pendingElbow or CFrame.identity
	if rig.elbowMotor and rig.baseElbow then
		rig.elbowMotor.C0 = posedJointCFrame(rig.baseElbow, elbowOffset)
	elseif rig.elbowConstraint and self._poseElbowActive then
		rig.elbowConstraint.Transform = elbowOffset
	end
end

function HandItemsController:Start()
	self:_buildBeam()
	table.insert(self._connections, RunService.Stepped:Connect(function()
		self:_applyPose()
	end))
	table.insert(self._connections, self._net.InventoryState.OnClientEvent:Connect(function(snap)
		self:_onInventoryState(snap)
	end))
	table.insert(self._connections, self._net.WeatherState.OnClientEvent:Connect(function(snap)
		self:_onWeatherState(snap)
	end))
	self._player.CharacterAdded:Connect(function(character)
		self:_onCharacterAdded(character)
	end)
	if self._player.Character then
		self:_onCharacterAdded(self._player.Character)
	end
	table.insert(self._connections, RunService.RenderStepped:Connect(function(dt)
		self:_update(dt)
	end))
end

return HandItemsController
