--!strict
-- FROSTBOUND shared tuning (v0.4.0 — Arabic kids edition + huge circular world).
-- Weather is a wave-based "atmospheric pressure" timeline (Calm -> Tension -> Storm ->
-- Recovery cycles that escalate each cycle) with a 20% chance of a sudden Snap Freeze.
-- v0.4 adds: a day/night cycle (the flashlight matters at night), a huge circular map with a
-- soft boundary, distant-area reset (RegionReset) and Hideout loot tiers.
-- All player-facing labels live here in Arabic.

local GameConfig = {}

GameConfig.Version = "0.4.0-arabic"
GameConfig.Milestone = "Arabic Kids World (M3-lite)"
GameConfig.Locale = "ar"

GameConfig.Debug = {
	DevTimeScaleAttribute = "FrostboundDevTimeScale",
	DevTimeScaleMin = 1,
	DevTimeScaleMax = 60,
}

-- Day/night cycle (server clock, accelerated with the same Studio dev time-scale attribute).
-- Day: 06:00-18:00, Dusk: 18:00-21:00, Night: 21:00-05:00, Dawn: 05:00-06:00.
GameConfig.DayNight = {
	CycleSeconds = 420,
	DaySeconds = 220,
	DuskSeconds = 40,
	NightSeconds = 120,
	DawnSeconds = 40,
	Labels = {
		Day = "نهار",
		Dusk = "غروب",
		Night = "ليل",
		Dawn = "فجر",
	},
}

-- Huge circular world: soft boundary + distance-based natural reset of far-away areas.
GameConfig.World = {
	BoundaryRadius = 742, -- players beyond this are gently pulled back
	HardBoundaryRadius = 752, -- never further than this
	GroundRadius = 880,
	BoundaryWarnCooldownSeconds = 5,
	BoundaryWarningText = "لقد وصلت إلى حدود العالم! عُد إلى القرية.",
	RegionResetCheckSeconds = 1,
	RegionResetDistance = 300, -- areas farther than this from every player return to nature
}

GameConfig.Weather = {
	BroadcastIntervalSeconds = 1,
	WarningLeadSeconds = 30, -- pre-storm (Blizzard) warning while the Tension phase is ending
	TickSeconds = 1,
	-- Each cycle walks these phases in CycleOrder.
	-- Loss = base warmth loss per second when there is no wind; WindChill is the extra
	-- fraction added when fully exposed: exposedLoss = Loss * (1 + WindChill).
	-- Sheltered players only take WindChill * Shelter.WindFactor.
	Phases = {
		Calm = { Id = "Calm", Label = "جوّ هادئ", Ambient = 0, Loss = 0.16, WindChill = 0.00, FireStruggle = 1.00, FireHeat = 1.00, Duration = 180 },
		Tension = { Id = "Tension", Label = "رياح متصاعدة", Ambient = -12, Loss = 0.20, WindChill = 0.45, FireStruggle = 1.15, FireHeat = 0.92, Duration = 90 },
		Storm = { Id = "Storm", Label = "عاصفة ثلجية", Ambient = -30, Loss = 0.25, WindChill = 1.50, FireStruggle = 1.60, FireHeat = 0.78, Duration = 150 },
		Recovery = { Id = "Recovery", Label = "هدأة البرد", Ambient = -8, Loss = 0.18, WindChill = 0.15, FireStruggle = 1.00, FireHeat = 1.00, Duration = 120 },
	},
	CycleOrder = { "Calm", "Tension", "Storm", "Recovery" },
	-- Every completed cycle makes the next one harsher (capped, endless).
	Escalation = {
		AmbientStepPerCycle = -7,
		AmbientMin = -70,
		LossMulPerCycle = 1.12,
		BaseLossCap = 0.80,
		WindChillAddPerCycle = 0.25,
		WindChillCap = 3.0,
		FireStruggleAddPerCycle = 0.15,
		FireStruggleCap = 2.6,
	},
	-- Snap Freeze: 20% chance per cycle, hits TriggerOffsetSeconds into the Storm phase.
	SnapFreeze = {
		Chance = 0.20,
		TriggerOffsetSeconds = 15,
		DurationSeconds = 70,
		WarnLeadSeconds = 6,
		AmbientOffset = -14,
		LossMul = 1.30,
		WindChillAdd = 0.90,
		FireStruggleMul = 1.35,
		FireHeat = 0.60,
		Label = "تجمّد مفاجئ",
	},
	Wind = {
		BaseDirection = Vector3.new(0.82, 0, 0.57), -- direction the wind blows toward (XZ)
		ShiftPerCycleDegrees = 22,
	},
	-- Wind protection ("shelter"): a wall/mountain upwind or any roof overhead.
	Shelter = {
		WindFactor = 0.3, -- share of WindChill that still applies when sheltered
		RaycastDistance = 16, -- studs cast upwind (towards the wind source)
		OverheadDistance = 14, -- studs cast straight up for roofs/canopies
		OriginHeight = 1.6,
	},
}

GameConfig.Survival = {
	MaxHealth = 100,
	MaxWarmth = 100,
	MaxHunger = 100,
	HungerLossPerSecond = 0.10,
	ActiveHungerMultiplier = 1.5, -- while moving
	WarmthGainPerSecondAtFire = 3.0, -- multiplied by the station's heat factor (storms reduce it)
	LowWarmthWarnThreshold = 20,
	LowHungerWarnThreshold = 20,
	RespawnDelaySeconds = 3,
	TickSeconds = 1,
	MaxTickDelta = 3,
	FullStatEpsilon = 0.5,
	-- Cold severity bands (warmth at or below the value => that level).
	ColdLevels = {
		ChilledAtOrBelow = 50, -- Level 1: light camera shake + interaction speed -20%
		FreezingAtOrBelow = 20, -- Level 2: sprint disabled + blurry vision
		HypothermiaAtOrBelow = 0, -- Level 3: accelerating health drain begins here only
		ChilledInteractionSpeed = 0.80,
		Labels = { [0] = "دافئ", [1] = "بارد", [2] = "متجمّد", [3] = "انخفاض الحرارة" },
	},
	Damage = {
		HypothermiaHealthLossPerSecond = 1.5,
		StarvationHealthLossPerSecond = 1.0,
	},
	Grace = {
		HealthBelow = 15,
		WarmthLossMultiplier = 0.5,
	},
	Stamina = {
		Max = 100,
		MinMaxFromHunger = 40,
		DrainPerSecond = 12,
		RegenPerSecond = 8,
		ExhaustedRecoverAt = 20,
		BaseWalkSpeed = 16,
		SprintSpeed = 22,
	},
}

GameConfig.Fire = {
	Radius = 20,
	LightWoodCost = 2,
	FuelPerWoodSeconds = 45,
	RefuelWoodAmount = 1,
	HardwoodFuelSeconds = 60,
	HardwoodShieldSeconds = 60,
	MaxShieldSeconds = 120,
	MaxFuelSeconds = 180,
	LowFuelThresholdSeconds = 40,
	InteractDistance = 14,
	DistanceTolerance = 3,
	BurnRatePerSecond = 1,
	StormStruggleThreshold = 1.05,
	States = {
		Unlit = "Unlit",
		Lit = "Lit",
		Low = "Low",
		Out = "Out",
	},
}

GameConfig.Gather = {
	ItemId = "Wood",
	AmountPerGather = 1,
	PlayerCooldownSeconds = 2.0, -- bare hands
	InteractDistance = 12,
	DistanceTolerance = 3,
	DefaultNodeUses = 4,
	DefaultRespawnSeconds = 45,
	-- Choppable trees (Workspace.Trees): the main wood source in v0.4.
	Tree = {
		MaxUses = 4,
		RespawnSeconds = 45,
		DisplayName = "الشجرة",
		ActionText = "اقطع الخشب",
		ObjectText = "الشجرة",
	},
	Items = {
		Wood = { UseToolEffects = true, Cooldown = 0.9, Yield = 1 },
		Stone = { UseToolEffects = false, Cooldown = 1.6, Yield = 1 },
		Berries = { UseToolEffects = false, Cooldown = 1.0, Yield = 1 },
	},
}

GameConfig.Inventory = {
	MaxSlots = 12,
	StarterItems = {
		{ Id = "WornKnife", Amount = 1 },
		{ Id = "RustyAxe", Amount = 1, Equip = true },
		{ Id = "Flashlight", Amount = 1 },
	},
}

GameConfig.Equipment = {
	Slots = { "Tool", "Outerwear", "Utility" },
	SlotLabels = { Tool = "أداة", Outerwear = "معطف", Utility = "إضافي" },
}

GameConfig.Flashlight = {
	Range = 80,
	Angle = 58,
	BrightnessDay = 2.0,
	BrightnessNight = 9.0,
	Color = Color3.fromRGB(255, 240, 205),
	Key = Enum.KeyCode.F,
}

GameConfig.Cooking = {
	DurationSeconds = 3.0,
	MaxDistance = 14,
	DistanceTolerance = 3,
	MaxConcurrentPerPlayer = 1,
}

GameConfig.Crafting = {
	MaxDistance = 10,
	DistanceTolerance = 3,
	MaxRecipeIdLength = 40,
}

GameConfig.Fishing = {
	CastDurationSeconds = 2.6,
	SuccessChance = 0.85,
	SuccessCooldownSeconds = 4.0,
	MissCooldownSeconds = 2.0,
	ExtraFishChance = 0.20,
	InteractDistance = 12,
	DistanceTolerance = 4,
	RequiredTool = "FishingRod",
	ResultItem = "RawFish",
	MaxFishPerCatch = 2,
	MoveCancelTolerance = 3,
	MaxTargetIdLength = 48,
}

GameConfig.Wildlife = {
	TickInterval = 0.2,
	MaxStepFromHome = 26,
	MaxHomeRadius = 20,
	Hunt = {
		ActionText = "اصطد",
		InteractDistance = 9,
		DistanceTolerance = 3,
		HitCooldownSeconds = 0.65,
		BareHandDamage = 1,
	},
	Species = {
		Rabbit = {
			DisplayName = "أرنب",
			Health = 2,
			WanderSpeed = 3.2,
			FleeSpeed = 12.0,
			AlertDistance = 12,
			FleeDuration = 1.5,
			RestDuration = 1.1,
			WanderStepSeconds = 2.4,
			RespawnSeconds = 40,
			RespawnRadius = 6,
			Drops = {
				{ Id = "RawRabbitMeat", Min = 1, Max = 2 },
			},
			Extras = {
				{ Id = "Hide", Chance = 0.45, Amount = 1 },
			},
		},
		Deer = {
			DisplayName = "غزال",
			Health = 5,
			WanderSpeed = 3.6,
			FleeSpeed = 14.0,
			AlertDistance = 15,
			FleeDuration = 1.5,
			RestDuration = 2.1,
			WanderStepSeconds = 2.8,
			RespawnSeconds = 75,
			RespawnRadius = 10,
			Drops = {
				{ Id = "RawVenison", Min = 2, Max = 2 },
			},
			Extras = {
				{ Id = "Hide", Chance = 1.0, Amount = 1 },
			},
		},
	},
}

GameConfig.Loot = {
	InteractDistance = 10,
	DistanceTolerance = 3,
	RespawnSeconds = 180,
	DefaultTier = "Early",
	DefaultRespawnSeconds = 180,
	RollCount = { Min = 2, Max = 3 },
	StackableAmount = { Min = 1, Max = 2 },
	-- Hideout caches roll more items and better odds (Flashlight, Medkit, Hardwood, Coat...).
	TierRollCount = {
		Hideout = { Min = 3, Max = 4 },
	},
	TierWeights = {
		Early = { Common = 75, Uncommon = 20, Rare = 4, Epic = 0.9, Legendary = 0.1, Mythic = 0 },
		Hideout = { Common = 30, Uncommon = 38, Rare = 22, Epic = 7, Legendary = 2.2, Mythic = 0.8 },
	},
}

GameConfig.Recipes = {
	-- Station = "Workbench" (instant) or "Campfire" (needs a lit station + cooking duration).
	{ Id = "cooked_fish", Name = "سمك مشوي", Station = "Campfire", Output = { Id = "CookedFish", Amount = 1 }, Ingredients = { { Id = "RawFish", Amount = 1 } } },
	{ Id = "cooked_rabbit", Name = "لحم مشوي (أرنب)", Station = "Campfire", Output = { Id = "CookedMeat", Amount = 1 }, Ingredients = { { Id = "RawRabbitMeat", Amount = 1 } } },
	{ Id = "cooked_venison", Name = "لحم مشوي (غزال ×2)", Station = "Campfire", Output = { Id = "CookedMeat", Amount = 2 }, Ingredients = { { Id = "RawVenison", Amount = 1 } } },
	{ Id = "hardwood", Name = "خشب صلب", Station = "Workbench", Output = { Id = "Hardwood", Amount = 1 }, Ingredients = { { Id = "Wood", Amount = 2 } } },
	{ Id = "rope", Name = "حبل", Station = "Workbench", Output = { Id = "Rope", Amount = 1 }, Ingredients = { { Id = "Cloth", Amount = 2 } } },
	{ Id = "insulated_coat", Name = "معطف معزول", Station = "Workbench", Output = { Id = "InsulatedCoat", Amount = 1 }, Ingredients = { { Id = "Cloth", Amount = 3 }, { Id = "Hide", Amount = 2 } } },
	{ Id = "fishing_rod", Name = "صنارة صيد", Station = "Workbench", Output = { Id = "FishingRod", Amount = 1 }, Ingredients = { { Id = "Wood", Amount = 2 }, { Id = "Rope", Amount = 1 } } },
	{ Id = "medkit", Name = "حقيبة إسعاف", Station = "Workbench", Output = { Id = "Medkit", Amount = 1 }, Ingredients = { { Id = "Cloth", Amount = 2 }, { Id = "Berries", Amount = 2 } } },
	{ Id = "reinforced_axe", Name = "فأس مقوّى", Station = "Workbench", Output = { Id = "ReinforcedAxe", Amount = 1 }, Ingredients = { { Id = "RustyAxe", Amount = 1 }, { Id = "ScrapMetal", Amount = 2 }, { Id = "Rope", Amount = 1 } } },
}

GameConfig.Interaction = {
	Actions = {
		Gather = true,
		Light = true,
		Fuel = true,
		Stoke = true, -- Hardwood: +60 s fuel and a storm shield for the fire
		Loot = true,
		Fish = true,
		Hunt = true,
	},
	RateLimitCapacity = 6,
	RateLimitRefillPerSecond = 4,
	MaxActionLength = 24,
	MaxTargetIdLength = 48,
	MaxItemIdLength = 32,
	TargetIdPattern = "^[%w_%-]+$",
	ItemIdPattern = "^[%w_]+$",
	NotifyDuplicateWindowSeconds = 0.8,
	NotifyRateLimitWindowSeconds = 1.0,
}

return GameConfig
