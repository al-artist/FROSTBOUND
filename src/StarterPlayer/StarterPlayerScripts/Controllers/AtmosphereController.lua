--!strict
-- Dynamic day/night + weather atmosphere (client-only visuals, v0.4).
-- Driven by the server's WeatherState snapshot (timeOfDay, daylight, dayPhase, phase,
-- isStorm, isSnapFreeze, windDirection) so the server stays authoritative over time and
-- weather; this controller only smooths Lighting, fog, atmosphere and snowfall. Nights are
-- dark and blue so the player-held flashlight becomes the real way to see and navigate.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AtmosphereController = {}
AtmosphereController.__index = AtmosphereController

local COLOR = {
	nightAmbient = Color3.fromRGB(44, 52, 82),
	dayAmbient = Color3.fromRGB(96, 106, 128),
	nightOutdoor = Color3.fromRGB(58, 68, 100),
	dayOutdoor = Color3.fromRGB(132, 146, 166),
	nightFog = Color3.fromRGB(38, 50, 80),
	dayFog = Color3.fromRGB(176, 196, 214),
	stormFog = Color3.fromRGB(150, 168, 190),
	snapFog = Color3.fromRGB(128, 146, 174),
	nightAtmo = Color3.fromRGB(52, 66, 104),
	dayAtmo = Color3.fromRGB(174, 192, 212),
	stormAtmo = Color3.fromRGB(188, 200, 214),
}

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

function AtmosphereController.new(ctx)
	local self = setmetatable({}, AtmosphereController)
	self._player = ctx.player
	self._config = ctx.config
	self._net = ctx.net
	self._weather = nil
	self._receivedAt = 0
	self._light = 1 -- smoothed daylight 0..1
	self._storm = 0 -- smoothed storm intensity 0..1
	self._snap = 0 -- smoothed snap-freeze intensity 0..1
	self._wind = Vector3.new(0, 0, 0)
	self._snowRate = 0
	self._connections = {}
	return self
end

function AtmosphereController:_build()
	self._atmosphere = Lighting:FindFirstChild("FrostAtmosphere")
	self._bloom = Lighting:FindFirstChild("FrostBloom")
	self._correction = Lighting:FindFirstChild("FrostColorCorrection")
	self._sunRays = Lighting:FindFirstChild("FrostSunRays")

	-- Snow emitter follows the camera (client-local, invisible, never queried).
	local camera = Workspace.CurrentCamera
	if camera and not self._snowPart then
		local part = add(camera, "Part", {
			Name = "FrostboundSnowEmitter",
			Size = Vector3.new(1, 1, 1),
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Massless = true,
		})
		local emitter = add(part, "ParticleEmitter", {
			Name = "Snow",
			Enabled = true,
			Rate = 0,
			Lifetime = NumberRange.new(1.5, 2.6),
			Speed = NumberRange.new(34, 58),
			SpreadAngle = Vector2.new(26, 26),
			EmissionDirection = Enum.NormalId.Bottom,
			Acceleration = Vector3.new(0, -14, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-70, 70),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.24),
				NumberSequenceKeypoint.new(0.5, 0.36),
				NumberSequenceKeypoint.new(1, 0.18),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(0.7, 0.3),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Color = ColorSequence.new(Color3.fromRGB(238, 246, 255), Color3.fromRGB(214, 228, 246)),
			LightEmission = 0.25,
			LightInfluence = 0.2,
			Texture = "rbxasset://textures/particles/smoke_main.dds",
		})
		pcall(function()
			local e: any = emitter
			e.Shape = Enum.ParticleEmitterShape.Box
			e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
			e.Squash = NumberSequence.new(1)
		end)
		self._snowPart = part
		self._snowEmitter = emitter
	end
end

function AtmosphereController:_onWeatherState(snap: any)
	if typeof(snap) ~= "table" then
		return
	end
	self._weather = snap
	self._receivedAt = os.clock()
end

function AtmosphereController:_update(dt: number)
	local snap = self._weather
	if not snap then
		return
	end
	local scale = tonumber(snap.timeScale) or 1
	local since = math.max(0, (os.clock() - self._receivedAt) * scale)
	local cycleSeconds = self._config.DayNight.CycleSeconds
	local clock = ((tonumber(snap.timeOfDay) or 12) + since * (24 / cycleSeconds)) % 24
	local daylight = math.clamp(tonumber(snap.daylight) or 1, 0, 1)
	local stormTarget = 0
	if snap.isSnapFreeze == true then
		stormTarget = 1
	elseif snap.isStorm == true then
		stormTarget = 0.8
	elseif snap.phaseId == "Tension" then
		stormTarget = 0.3
	end
	local snapTarget = if snap.isSnapFreeze == true then 1 else 0
	local k = math.min(1, dt * 1.1)
	self._light += (daylight - self._light) * k
	self._storm += (stormTarget - self._storm) * k
	self._snap += (snapTarget - self._snap) * k
	local light = math.clamp(self._light, 0, 1)
	local storm = math.clamp(self._storm, 0, 1)
	local snapF = math.clamp(self._snap, 0, 1)

	local wind = snap.windDirection
	if typeof(wind) == "Vector3" and wind.Magnitude > 0.01 then
		self._wind = self._wind:Lerp(wind.Unit, k)
	end

	-- Sky clock: sun & moon move; brightness/ambient follow the daylight curve.
	Lighting.ClockTime = clock
	Lighting.Brightness = (0.5 + 1.7 * light) * (1 - 0.28 * storm - 0.14 * snapF)
	Lighting.Ambient = COLOR.nightAmbient:Lerp(COLOR.dayAmbient, light)
	Lighting.OutdoorAmbient = COLOR.nightOutdoor:Lerp(COLOR.dayOutdoor, light)
	Lighting.EnvironmentDiffuseScale = 0.35 + 0.3 * light
	Lighting.EnvironmentSpecularScale = 0.3 + 0.3 * light
	Lighting.ExposureCompensation = 0.22 * (1 - light)

	-- Fog closes in during storms and nights.
	local fogColor = COLOR.nightFog:Lerp(COLOR.dayFog, light)
	fogColor = fogColor:Lerp(if snapF > 0.5 then COLOR.snapFog else COLOR.stormFog, storm * 0.65)
	local fogStart = 26 + 94 * light
	local fogEnd = 300 + 320 * light
	fogStart = fogStart * (1 - 0.55 * storm - 0.25 * snapF)
	fogEnd = fogEnd * (1 - 0.45 * storm - 0.22 * snapF)
	Lighting.FogColor = fogColor
	Lighting.FogStart = math.max(6, fogStart)
	Lighting.FogEnd = math.max(Lighting.FogStart + 60, fogEnd)

	local atmosphere = self._atmosphere
	if atmosphere then
		atmosphere.Density = 0.32 + 0.06 * (1 - light) + 0.24 * storm + 0.1 * snapF
		atmosphere.Haze = 2.2 + 1.6 * storm + 0.8 * snapF
		local atmoColor = COLOR.nightAtmo:Lerp(COLOR.dayAtmo, light)
		atmosphere.Color = atmoColor:Lerp(COLOR.stormAtmo, storm * 0.6)
		atmosphere.Decay = Color3.fromRGB(112, 140, 172):Lerp(Color3.fromRGB(56, 70, 104), (1 - light) * 0.8)
		atmosphere.Glare = 0.12 * light
	end
	if self._correction then
		self._correction.Saturation = -0.04 - 0.1 * (1 - light) - 0.08 * storm
		self._correction.Contrast = 0.06 + 0.04 * storm
		self._correction.Brightness = -0.02 * storm
		self._correction.TintColor = Color3.fromRGB(232, 240, 255):Lerp(Color3.fromRGB(226, 234, 255), 1 - light)
	end
	if self._sunRays then
		self._sunRays.Intensity = 0.05 * light * (1 - storm)
	end

	-- Snowfall particles around the camera.
	local camera = Workspace.CurrentCamera
	if camera and self._snowPart and self._snowEmitter then
		self._snowPart.CFrame = camera.CFrame * CFrame.new(0, 10, -44)
		local phaseRate = 10
		if snap.isSnapFreeze == true then
			phaseRate = 420
		elseif snap.isStorm == true then
			phaseRate = 260
		elseif snap.phaseId == "Tension" then
			phaseRate = 70
		elseif snap.phaseId == "Recovery" then
			phaseRate = 24
		end
		self._snowRate += (phaseRate - self._snowRate) * k
		self._snowEmitter.Rate = self._snowRate
		local strength = 1 + 4 * storm
		self._snowEmitter.Acceleration = Vector3.new(self._wind.X * 16 * strength, -12, self._wind.Z * 16 * strength)
	end
end

function AtmosphereController:Start()
	self:_build()
	table.insert(self._connections, self._net.WeatherState.OnClientEvent:Connect(function(snap)
		self:_onWeatherState(snap)
	end))
	table.insert(self._connections, RunService.RenderStepped:Connect(function(dt)
		self:_update(dt)
	end))
end

return AtmosphereController
