--!strict
-- FROSTBOUND item catalog (v0.4.0, Arabic): 27 definitions — the 25 GDD items + Hardwood
-- (DTE) + Flashlight (v0.4 hideout/night loop). `Available = true` marks the 21 items that
-- are fully functional and obtainable. All player-facing text is Arabic.

local ItemDefinitions = {}

ItemDefinitions.RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }

ItemDefinitions.RarityColors = {
	Common = Color3.fromRGB(178, 190, 204),
	Uncommon = Color3.fromRGB(120, 220, 150),
	Rare = Color3.fromRGB(110, 170, 255),
	Epic = Color3.fromRGB(190, 130, 255),
	Legendary = Color3.fromRGB(255, 170, 80),
	Mythic = Color3.fromRGB(255, 105, 120),
}

ItemDefinitions.RarityLabels = {
	Common = "عادي",
	Uncommon = "غير شائع",
	Rare = "نادر",
	Epic = "ملحمي",
	Legendary = "أسطوري",
	Mythic = "خرافي",
}

ItemDefinitions.CategoryLabels = {
	Material = "مادة",
	Food = "طعام",
	Tool = "أداة",
	Outerwear = "ملابس خارجية",
	Medical = "طبي",
	Utility = "عدّة",
	Blueprint = "مخطط",
	Relic = "أثر",
}

ItemDefinitions.Items = {
	Wood = {
		Id = "Wood", Name = "خشب", ShortName = "خشب", Rarity = "Common", Category = "Material",
		StackSize = 10, Value = 5, Available = true, Bankable = false,
		Description = "أخشاب جافة.", EffectText = "وقود للنار (+45 ثانية). يُستخدم في الصناعة البسيطة.",
	},
	Hardwood = {
		Id = "Hardwood", Name = "خشب صلب", ShortName = "خشب صلب", Rarity = "Uncommon", Category = "Material",
		StackSize = 10, Value = 12, Available = true, Bankable = false,
		Description = "خشب صلب جاف جدًا.", EffectText = "وقود ممتاز: قوِّ به النار المشتعلة (+60 ثانية وقود ودرع عاصفة 60 ثانية).",
	},
	Stone = {
		Id = "Stone", Name = "حجر", ShortName = "حجر", Rarity = "Common", Category = "Material",
		StackSize = 10, Value = 5, Available = true, Bankable = false,
		Description = "حجارة رمادية خشنة.", EffectText = "مادة للصناعة.",
	},
	Berries = {
		Id = "Berries", Name = "توت", ShortName = "توت", Rarity = "Common", Category = "Food",
		StackSize = 10, Value = 6, Available = true, Bankable = false,
		Description = "توت بري لاذع.", EffectText = "كل: يعيد 12 جوعًا وقوة.",
		Effects = { Hunger = 12 },
	},
	RawFish = {
		Id = "RawFish", Name = "سمك نيء", ShortName = "سمك نيء", Rarity = "Common", Category = "Food",
		StackSize = 5, Value = 8, Available = true, Bankable = false,
		Description = "صيد طازج.", EffectText = "كل نيئًا: 6 جوعًا. اطبخه على نار مشتعلة ليعطي 35.",
		Effects = { Hunger = 6 },
	},
	RawRabbitMeat = {
		Id = "RawRabbitMeat", Name = "لحم أرنب نيء", ShortName = "أرنب", Rarity = "Common", Category = "Food",
		StackSize = 5, Value = 8, Available = true, Bankable = false,
		Description = "لحم أرنب خفيف.", EffectText = "كل نيئًا: 6 جوعًا. اطبخه على نار مشتعلة ليعطي 45.",
		Effects = { Hunger = 6 },
	},
	CookedFish = {
		Id = "CookedFish", Name = "سمك مشوي", ShortName = "سمك مشوي", Rarity = "Common", Category = "Food",
		StackSize = 5, Value = 18, Available = true, Bankable = false,
		Description = "سمك مدخّن ساخن.", EffectText = "كل: يعيد 35 جوعًا.",
		Effects = { Hunger = 35 },
	},
	CookedMeat = {
		Id = "CookedMeat", Name = "لحم مشوي", ShortName = "لحم مشوي", Rarity = "Common", Category = "Food",
		StackSize = 5, Value = 20, Available = true, Bankable = false,
		Description = "لحم ساخن مشوي.", EffectText = "كل: يعيد 45 جوعًا.",
		Effects = { Hunger = 45 },
	},
	Cloth = {
		Id = "Cloth", Name = "قماش", ShortName = "قماش", Rarity = "Common", Category = "Material",
		StackSize = 10, Value = 6, Available = true, Bankable = false,
		Description = "قطع قماش سميك.", EffectText = "يُستخدم للمعاطف والحبال وحقائب الإسعاف.",
	},
	RustyAxe = {
		Id = "RustyAxe", Name = "فأس صدئ", ShortName = "فأس صدئ", Rarity = "Common", Category = "Tool",
		StackSize = 1, Value = 25, Available = true, Bankable = false, GearSlot = "Tool",
		Description = "فأس بسيط لكنه موثوق.", EffectText = "أداة: تقطيع الخشب كل 0.9 ثانية، وضرر الصيد 2.",
		Effects = { GatherCooldown = 0.9, GatherYield = 1, HuntDamage = 2 },
	},
	WornKnife = {
		Id = "WornKnife", Name = "سكين قديم", ShortName = "سكين", Rarity = "Common", Category = "Tool",
		StackSize = 1, Value = 22, Available = true, Bankable = false, GearSlot = "Tool",
		Description = "سكين صيد صغير.", EffectText = "أداة: ضرر الصيد 2، وتقطيع الخشب كل 1.8 ثانية.",
		Effects = { GatherCooldown = 1.8, GatherYield = 1, HuntDamage = 2 },
	},
	ScrapMetal = {
		Id = "ScrapMetal", Name = "خردة معدن", ShortName = "خردة", Rarity = "Common", Category = "Material",
		StackSize = 10, Value = 8, Available = true, Bankable = false,
		Description = "صفائح وبراغٍ معدنية.", EffectText = "تُستخدم لتقوية الأدوات.",
	},
	FishingRod = {
		Id = "FishingRod", Name = "صنارة صيد", ShortName = "صنارة", Rarity = "Uncommon", Category = "Tool",
		StackSize = 1, Value = 40, Available = true, Bankable = false, GearSlot = "Tool",
		Description = "صنارة شتوية بسيطة.", EffectText = "أداة: مطلوبة للصيد في ثقوب الصيد.",
		Effects = { Fishing = true, GatherCooldown = 1.9, GatherYield = 1, HuntDamage = 1 },
	},
	InsulatedCoat = {
		Id = "InsulatedCoat", Name = "معطف معزول", ShortName = "معطف", Rarity = "Uncommon", Category = "Outerwear",
		StackSize = 1, Value = 60, Available = true, Bankable = true, GearSlot = "Outerwear",
		Description = "معطف شتوي مبطن بالجلد.", EffectText = "يُلبس: يقلّل فقدان الدفء بنسبة 25%.",
		Effects = { WarmthLossMultiplier = 0.75 },
	},
	Hide = {
		Id = "Hide", Name = "جلد", ShortName = "جلد", Rarity = "Uncommon", Category = "Material",
		StackSize = 10, Value = 14, Available = true, Bankable = true,
		Description = "فرو شتوي سميك.", EffectText = "يُستخدم لصناعة الملابس المعزولة.",
	},
	RawVenison = {
		Id = "RawVenison", Name = "لحم غزال نيء", ShortName = "غزال", Rarity = "Uncommon", Category = "Food",
		StackSize = 5, Value = 14, Available = true, Bankable = false,
		Description = "لحم غزال غني.", EffectText = "كل نيئًا: 8 جوعًا. اطبخه على نار مشتعلة ليصير لحمًا مشويًا ×2.",
		Effects = { Hunger = 8 },
	},
	Rope = {
		Id = "Rope", Name = "حبل", ShortName = "حبل", Rarity = "Uncommon", Category = "Material",
		StackSize = 10, Value = 15, Available = true, Bankable = true,
		Description = "حبل مفتول من القماش.", EffectText = "يُستخدم للصنارات والأدوات المقوّاة.",
	},
	ReinforcedAxe = {
		Id = "ReinforcedAxe", Name = "فأس مقوّى", ShortName = "فأس مقوّى", Rarity = "Uncommon", Category = "Tool",
		StackSize = 1, Value = 70, Available = true, Bankable = true, GearSlot = "Tool",
		Description = "فأس مغطاة بالخردة.", EffectText = "أداة: +2 خشب لكل جمع (1.1 ثانية)، وضرر الصيد 3.",
		Effects = { GatherCooldown = 1.1, GatherYield = 2, HuntDamage = 3 },
	},
	Medkit = {
		Id = "Medkit", Name = "حقيبة إسعاف", ShortName = "إسعاف", Rarity = "Uncommon", Category = "Medical",
		StackSize = 3, Value = 45, Available = true, Bankable = true,
		Description = "ضمادات وعناية ميدانية.", EffectText = "استخدم: يعيد 40 صحة.",
		Effects = { Health = 40 },
	},
	Flashlight = {
		Id = "Flashlight", Name = "كشاف", ShortName = "كشاف", Rarity = "Uncommon", Category = "Utility",
		StackSize = 1, Value = 45, Available = true, Bankable = false, GearSlot = "Utility",
		Description = "كشاف يدوي صغير وشديد الإضاءة.", EffectText = "أمسكه (زر الكشاف أو حرف F) لترى طريقك في الظلام.",
		Effects = { Flashlight = true },
	},
	PortableHeater = {
		Id = "PortableHeater", Name = "مدفأة محمولة", ShortName = "مدفأة", Rarity = "Rare", Category = "Utility",
		StackSize = 1, Value = 120, Available = false, Bankable = true, GearSlot = "Utility",
		Description = "موقد جمر قابل للطي.", EffectText = "للمرحلة القادمة.",
	},
	PowerCell = {
		Id = "PowerCell", Name = "خلية طاقة", ShortName = "خلية", Rarity = "Rare", Category = "Material",
		StackSize = 3, Value = 100, Available = false, Bankable = true,
		Description = "خلية محكمة تشحن بالطاقة.", EffectText = "للمرحلة القادمة.",
	},
	CaveOre = {
		Id = "CaveOre", Name = "خام الكهف", ShortName = "خام الكهف", Rarity = "Rare", Category = "Material",
		StackSize = 10, Value = 55, Available = true, Bankable = true,
		Description = "خام ملمع بكريستال أزرق.", EffectText = "مادة ثمينة. قابلة للتكديس.",
	},
	ThermalGoggles = {
		Id = "ThermalGoggles", Name = "نظارة حرارية", ShortName = "نظارة", Rarity = "Epic", Category = "Utility",
		StackSize = 1, Value = 200, Available = false, Bankable = true, GearSlot = "Utility",
		Description = "عدسات حرارية بإطار نحاسي.", EffectText = "للمرحلة القادمة.",
	},
	HeaterBlueprint = {
		Id = "HeaterBlueprint", Name = "مخطط مدفأة", ShortName = "مخطط", Rarity = "Epic", Category = "Blueprint",
		StackSize = 1, Value = 150, Available = false, Bankable = true,
		Description = "أوراق مخطط مطوية.", EffectText = "للمرحلة القادمة.",
	},
	FrostSuit = {
		Id = "FrostSuit", Name = "بدلة الصقيع", ShortName = "بدلة الصقيع", Rarity = "Legendary", Category = "Outerwear",
		StackSize = 1, Value = 400, Available = false, Bankable = true, GearSlot = "Outerwear",
		Description = "بدلة حرارية برتقالية ورمادية.", EffectText = "للمرحلة القادمة.",
	},
	UnknownEnergyCore = {
		Id = "UnknownEnergyCore", Name = "نواة الطاقة الغامضة", ShortName = "النواة", Rarity = "Mythic", Category = "Relic",
		StackSize = 1, Value = 500, Available = false, Bankable = true,
		Description = "أثر ينبض بضوء أزرق بارد.", EffectText = "للمرحلة القادمة.",
	},
}

function ItemDefinitions.Get(itemId: any)
	if typeof(itemId) ~= "string" then
		return nil
	end
	return ItemDefinitions.Items[itemId]
end

function ItemDefinitions.Exists(itemId: any): boolean
	return ItemDefinitions.Get(itemId) ~= nil
end

function ItemDefinitions.IsAvailable(itemId: any): boolean
	local def = ItemDefinitions.Get(itemId)
	return def ~= nil and def.Available == true
end

-- Items of `rarity` that can currently be obtained (loot tables, etc.).
function ItemDefinitions.GetAvailableByRarity(rarity: string): { any }
	local list = {}
	for _, def in pairs(ItemDefinitions.Items) do
		if def.Available == true and def.Rarity == rarity then
			table.insert(list, def)
		end
	end
	table.sort(list, function(a, b)
		return a.Id < b.Id
	end)
	return list
end

function ItemDefinitions.GetRarityColor(rarity: string): Color3
	return ItemDefinitions.RarityColors[rarity] or Color3.fromRGB(178, 190, 204)
end

function ItemDefinitions.GetRarityLabel(rarity: string): string
	return ItemDefinitions.RarityLabels[rarity] or tostring(rarity)
end

function ItemDefinitions.GetCategoryLabel(category: string): string
	return ItemDefinitions.CategoryLabels[category] or tostring(category)
end

return ItemDefinitions
