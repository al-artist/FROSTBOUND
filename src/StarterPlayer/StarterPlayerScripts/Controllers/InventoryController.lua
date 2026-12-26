--!strict
-- Pack / equipment / cooking-crafting panel (v0.4, Arabic right-to-left, built in code).
-- Read-only view of the server's inventory snapshots; every action is an intent sent to the
-- server (RequestUse / RequestEquip / RequestCraft). Opened from the HUD pack card, Tab, or
-- the village workbench prompt. Flashlight can be held/stowed from here or with F / the HUD
-- flashlight button.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local InventoryController = {}
InventoryController.__index = InventoryController

local COL = {
	panel = Color3.fromRGB(13, 23, 35),
	panelSoft = Color3.fromRGB(20, 32, 47),
	panelStroke = Color3.fromRGB(126, 156, 188),
	tile = Color3.fromRGB(24, 36, 52),
	tileEmpty = Color3.fromRGB(17, 27, 40),
	text = Color3.fromRGB(228, 239, 250),
	dim = Color3.fromRGB(148, 170, 194),
	faint = Color3.fromRGB(104, 126, 150),
	amber = Color3.fromRGB(255, 180, 84),
	ice = Color3.fromRGB(191, 231, 255),
	warning = Color3.fromRGB(255, 170, 70),
	buttonOff = Color3.fromRGB(46, 60, 78),
	darkText = Color3.fromRGB(18, 30, 44),
	ok = Color3.fromRGB(155, 232, 168),
}
local FONT_BOLD = Enum.Font.BuilderSansBold
local FONT_MEDIUM = Enum.Font.BuilderSansMedium
local RTL = Enum.TextDirection.RightToLeft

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

local function makeLabel(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local label = add(parent, "TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = FONT_MEDIUM,
		TextColor3 = COL.text,
		TextSize = 11,
		TextDirection = RTL,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	for key, value in pairs(props) do
		label[key] = value
	end
	return label
end

function InventoryController.new(ctx)
	local self = setmetatable({}, InventoryController)
	self._player = ctx.player
	self._config = ctx.config
	self._items = ctx.items
	self._net = ctx.net
	self._hooks = ctx.hooks
	self._inventory = nil
	self._selectedSlot = nil
	self._craftReceivedAt = 0
	self._tiles = {} :: { any }
	self._equipmentEntries = {} :: { any }
	self._recipeEntries = {} :: { any }
	self._nearLitFire = false
	self._nearLitFireId = nil
	self._nearWorkbench = false
	self._stationAccum = 0
	self._open = false
	return self
end

-- Build ---------------------------------------------------------------------
function InventoryController:_build()
	local playerGui = self._player:WaitForChild("PlayerGui")
	local gui = add(playerGui, "ScreenGui", {
		Name = "FrostboundPack",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 20,
		IgnoreGuiInset = false,
		Enabled = false,
	})
	self._gui = gui

	local panel = add(gui, "Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(520, 330),
		BackgroundColor3 = COL.panel,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
	})
	add(panel, "UICorner", { CornerRadius = UDim.new(0, 14) })
	add(panel, "UIStroke", { Color = COL.panelStroke, Transparency = 0.45, Thickness = 1.2 })
	self._panel = panel
	self._scale = add(panel, "UIScale", { Scale = 1 })

	-- Header
	makeLabel(panel, "Title", {
		Position = UDim2.fromOffset(16, 9),
		Size = UDim2.fromOffset(80, 20),
		Font = FONT_BOLD,
		TextSize = 17,
		Text = "الحقيبة",
	})
	self._countLabel = makeLabel(panel, "Count", {
		Position = UDim2.fromOffset(92, 13),
		Size = UDim2.fromOffset(160, 14),
		TextSize = 11,
		TextColor3 = COL.dim,
		Text = "0 / 12 خانة",
	})
	local closeButton = add(panel, "TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 8),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = COL.panelSoft,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = FONT_BOLD,
		TextSize = 13,
		TextColor3 = COL.text,
		Text = "X",
	})
	add(closeButton, "UICorner", { CornerRadius = UDim.new(0, 8) })
	closeButton.Activated:Connect(function()
		self:Close()
	end)

	-- Equipment slots (RTL: first slot on the right)
	local slotCount = #self._config.Equipment.Slots
	for index, slotName in ipairs(self._config.Equipment.Slots) do
		local slotLabel = (self._config.Equipment.SlotLabels and self._config.Equipment.SlotLabels[slotName]) or slotName
		local x = 16 + (slotCount - index) * 88
		local box = add(panel, "TextButton", {
			Name = "Equip" .. slotName,
			Position = UDim2.fromOffset(x, 44),
			Size = UDim2.fromOffset(84, 48),
			BackgroundColor3 = COL.panelSoft,
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
		})
		add(box, "UICorner", { CornerRadius = UDim.new(0, 8) })
		local stroke = add(box, "UIStroke", { Color = COL.panelStroke, Transparency = 0.65, Thickness = 1.2 })
		makeLabel(box, "SlotName", {
			Position = UDim2.fromOffset(6, 5),
			Size = UDim2.fromOffset(72, 12),
			Font = FONT_BOLD,
			TextSize = 9,
			TextColor3 = COL.faint,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = slotLabel,
		})
		local itemLabel = makeLabel(box, "ItemName", {
			Position = UDim2.fromOffset(6, 20),
			Size = UDim2.fromOffset(72, 24),
			Font = FONT_BOLD,
			TextSize = 11,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextColor3 = COL.faint,
			Text = "-",
		})
		local entry = { slot = slotName, button = box, stroke = stroke, label = itemLabel }
		table.insert(self._equipmentEntries, entry)
		box.Activated:Connect(function()
			self:_onEquipSlotClicked(entry)
		end)
	end

	-- Inventory grid (12 tiles; RTL column order)
	for index = 1, self._config.Inventory.MaxSlots do
		local column = (index - 1) % 4
		local row = math.floor((index - 1) / 4)
		local tile = add(panel, "TextButton", {
			Name = "Slot" .. index,
			Position = UDim2.fromOffset(16 + (3 - column) * 68, 102 + row * 68),
			Size = UDim2.fromOffset(62, 62),
			BackgroundColor3 = COL.tileEmpty,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
		})
		add(tile, "UICorner", { CornerRadius = UDim.new(0, 8) })
		local stroke = add(tile, "UIStroke", { Color = COL.panelStroke, Transparency = 0.7, Thickness = 1.2 })
		local nameLabel = makeLabel(tile, "ItemName", {
			Position = UDim2.fromOffset(2, 10),
			Size = UDim2.fromOffset(58, 34),
			Font = FONT_BOLD,
			TextSize = 10,
			TextColor3 = COL.text,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			Text = "",
		})
		local countLabel = makeLabel(tile, "Count", {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -5, 1, -4),
			Size = UDim2.fromOffset(44, 13),
			Font = FONT_BOLD,
			TextSize = 10,
			TextColor3 = COL.amber,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = "",
		})
		local entry = { button = tile, stroke = stroke, nameLabel = nameLabel, countLabel = countLabel }
		self._tiles[index] = entry
		tile.Activated:Connect(function()
			self:_selectSlot(index)
		end)
	end

	-- Details card
	local details = add(panel, "Frame", {
		Name = "Details",
		Position = UDim2.fromOffset(290, 42),
		Size = UDim2.fromOffset(216, 100),
		BackgroundColor3 = COL.panelSoft,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
	})
	add(details, "UICorner", { CornerRadius = UDim.new(0, 10) })
	add(details, "UIStroke", { Color = COL.panelStroke, Transparency = 0.7, Thickness = 1 })
	self._detailName = makeLabel(details, "Name", {
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.fromOffset(196, 17),
		Font = FONT_BOLD,
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "اختر أداة",
	})
	self._detailRarity = makeLabel(details, "Rarity", {
		Position = UDim2.fromOffset(10, 24),
		Size = UDim2.fromOffset(196, 12),
		Font = FONT_BOLD,
		TextSize = 10,
		TextColor3 = COL.dim,
		Text = "",
	})
	self._detailEffect = makeLabel(details, "Effect", {
		Position = UDim2.fromOffset(10, 39),
		Size = UDim2.fromOffset(196, 38),
		Font = FONT_MEDIUM,
		TextSize = 10,
		TextColor3 = Color3.fromRGB(206, 220, 235),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "اضغط على خانة لرؤية التفاصيل. اضغط على خانة مجهزة لإعادتها. الوصفات على اليمين تعمل عند النار أو طاولة العمل.",
	})
	self._detailMeta = makeLabel(details, "Meta", {
		Position = UDim2.fromOffset(10, 80),
		Size = UDim2.fromOffset(196, 14),
		TextSize = 9,
		TextColor3 = COL.dim,
		Text = "",
	})

	-- Primary action button
	local action = add(panel, "TextButton", {
		Name = "PrimaryAction",
		Position = UDim2.fromOffset(290, 147),
		Size = UDim2.fromOffset(216, 26),
		BackgroundColor3 = COL.amber,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = FONT_BOLD,
		TextSize = 11,
		TextDirection = RTL,
		TextColor3 = COL.darkText,
		Text = "استخدم",
		Visible = false,
	})
	add(action, "UICorner", { CornerRadius = UDim.new(0, 8) })
	self._actionButton = action
	action.Activated:Connect(function()
		self:_onPrimaryAction()
	end)

	-- Recipes header + status line + list
	makeLabel(panel, "RecipesTitle", {
		Position = UDim2.fromOffset(290, 180),
		Size = UDim2.fromOffset(216, 12),
		Font = FONT_BOLD,
		TextSize = 9,
		TextColor3 = COL.faint,
		Text = "طبخ عند النار وصناعة عند طاولة العمل",
	})
	self._progressLabel = makeLabel(panel, "Progress", {
		Position = UDim2.fromOffset(290, 193),
		Size = UDim2.fromOffset(216, 14),
		Font = FONT_MEDIUM,
		TextSize = 9,
		TextColor3 = COL.dim,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
	})
	local list = add(panel, "ScrollingFrame", {
		Name = "Recipes",
		Position = UDim2.fromOffset(290, 210),
		Size = UDim2.fromOffset(216, 106),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = COL.dim,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	})
	add(list, "UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	})
	self._recipeList = list

	for order, recipe in ipairs(self._config.Recipes) do
		local outputDef = self._items.Get(recipe.Output.Id)
		local rarityColor = if outputDef then self._items.GetRarityColor(outputDef.Rarity) else COL.text
		local row = add(list, "Frame", {
			Name = "Recipe_" .. recipe.Id,
			LayoutOrder = order,
			Size = UDim2.new(1, -6, 0, 34),
			BackgroundColor3 = COL.panelSoft,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
		})
		add(row, "UICorner", { CornerRadius = UDim.new(0, 6) })
		local nameLabel = makeLabel(row, "Name", {
			Position = UDim2.fromOffset(58, 3),
			Size = UDim2.fromOffset(152, 14),
			Font = FONT_BOLD,
			TextSize = 11,
			TextColor3 = rarityColor,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = recipe.Name,
		})
		local parts = {}
		for _, ingredient in ipairs(recipe.Ingredients) do
			local def = self._items.Get(ingredient.Id)
			table.insert(parts, string.format("%s ×%d", if def then def.Name else ingredient.Id, ingredient.Amount))
		end
		local stationText = if recipe.Station == "Campfire" then "عند نار مشتعلة" else "عند طاولة العمل"
		local ingredientLabel = makeLabel(row, "Ingredients", {
			Position = UDim2.fromOffset(58, 18),
			Size = UDim2.fromOffset(154, 13),
			TextSize = 9,
			TextColor3 = COL.dim,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = table.concat(parts, " + ") .. "  -  " .. stationText,
		})
		local button = add(row, "TextButton", {
			Name = "Do",
			Position = UDim2.fromOffset(4, 5),
			Size = UDim2.fromOffset(50, 24),
			BackgroundColor3 = COL.buttonOff,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = FONT_BOLD,
			TextSize = 10,
			TextDirection = RTL,
			TextColor3 = COL.dim,
			Text = if recipe.Station == "Campfire" then "اطبخ" else "اصنع",
		})
		add(button, "UICorner", { CornerRadius = UDim.new(0, 6) })
		local entry = { recipe = recipe, row = row, nameLabel = nameLabel, ingredientLabel = ingredientLabel, button = button, craftable = false, reason = "" }
		table.insert(self._recipeEntries, entry)
		button.Activated:Connect(function()
			self:_onRecipeClicked(entry)
		end)
	end
end

-- Open / close -------------------------------------------------------------
function InventoryController:_updateScale()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	local scale = math.min((viewport.X - 24) / 520, (viewport.Y - 24) / 330)
	self._scale.Scale = math.clamp(scale, 0.5, 1)
end

function InventoryController:Open()
	if not self._gui then
		return
	end
	self._open = true
	self._gui.Enabled = true
	self._stationAccum = 1
	self:_updateScale()
	self:_refreshAll()
end

function InventoryController:Close()
	if not self._gui then
		return
	end
	self._open = false
	self._gui.Enabled = false
end

function InventoryController:Toggle()
	if self._open then
		self:Close()
	else
		self:Open()
	end
end

-- Helpers --------------------------------------------------------------------
function InventoryController:_slotEntry(index: number)
	local inv = self._inventory
	if not inv or typeof(inv.slots) ~= "table" then
		return nil
	end
	local entry = inv.slots[index]
	if typeof(entry) == "table" and typeof(entry.id) == "string" then
		return entry
	end
	return nil
end

function InventoryController:_countItem(itemId: string): number
	local inv = self._inventory
	if not inv then
		return 0
	end
	local total = 0
	if typeof(inv.slots) == "table" then
		for _, entry in ipairs(inv.slots) do
			if typeof(entry) == "table" and entry.id == itemId then
				total += tonumber(entry.count) or 0
			end
		end
	end
	if typeof(inv.equipment) == "table" then
		for _, equipped in pairs(inv.equipment) do
			if equipped == itemId then
				total += 1
			end
		end
	end
	return total
end

function InventoryController:_isFlashlightEquipped(): boolean
	return self._inventory ~= nil
		and typeof(self._inventory.equipment) == "table"
		and self._inventory.equipment.Utility == "Flashlight"
end

function InventoryController:_selectSlot(index: number)
	if self:_slotEntry(index) then
		self._selectedSlot = index
	else
		self._selectedSlot = nil
	end
	self:_refreshTiles()
	self:_refreshDetails()
end

-- Refresh --------------------------------------------------------------------
function InventoryController:_refreshTiles()
	local selected = self._selectedSlot
	for index, tile in ipairs(self._tiles) do
		local entry = self:_slotEntry(index)
		if entry then
			local def = self._items.Get(entry.id)
			local rarityColor = if def then self._items.GetRarityColor(def.Rarity) else COL.text
			tile.nameLabel.Text = if def then (def.ShortName or def.Name) else entry.id
			tile.nameLabel.TextColor3 = COL.text
			tile.countLabel.Text = if (tonumber(entry.count) or 0) > 1 then "×" .. tostring(entry.count) else ""
			tile.button.BackgroundColor3 = COL.tile
			tile.stroke.Color = if selected == index then COL.amber else rarityColor
			tile.stroke.Transparency = if selected == index then 0 else 0.45
			tile.stroke.Thickness = if selected == index then 2 else 1.2
		else
			tile.nameLabel.Text = ""
			tile.countLabel.Text = ""
			tile.button.BackgroundColor3 = COL.tileEmpty
			tile.stroke.Color = COL.panelStroke
			tile.stroke.Transparency = 0.72
			tile.stroke.Thickness = 1.2
		end
	end
end

function InventoryController:_refreshEquipment()
	local equipment = if self._inventory and typeof(self._inventory.equipment) == "table" then self._inventory.equipment else {}
	for _, entry in ipairs(self._equipmentEntries) do
		local equipped = equipment[entry.slot]
		if typeof(equipped) == "string" and equipped ~= "" then
			local def = self._items.Get(equipped)
			local rarityColor = if def then self._items.GetRarityColor(def.Rarity) else COL.text
			entry.label.Text = if def then (def.ShortName or def.Name) else equipped
			entry.label.TextColor3 = rarityColor
			entry.stroke.Color = rarityColor
			entry.stroke.Transparency = 0.35
		else
			entry.label.Text = "-"
			entry.label.TextColor3 = COL.faint
			entry.stroke.Color = COL.panelStroke
			entry.stroke.Transparency = 0.65
		end
	end
end

function InventoryController:_refreshDetails()
	local entry = self._selectedSlot and self:_slotEntry(self._selectedSlot) or nil
	if not entry then
		self._detailName.Text = "اختر أداة"
		self._detailName.TextColor3 = COL.text
		self._detailRarity.Text = ""
		self._detailEffect.Text = "اضغط على خانة لرؤية التفاصيل. اضغط على خانة مجهزة لإعادتها. الوصفات على اليمين تعمل عند النار أو طاولة العمل."
		self._detailMeta.Text = ""
		self._actionButton.Visible = false
		return
	end
	local def = self._items.Get(entry.id)
	if not def then
		self._detailName.Text = tostring(entry.id)
		self._detailRarity.Text = ""
		self._detailEffect.Text = ""
		self._detailMeta.Text = ""
		self._actionButton.Visible = false
		return
	end
	local rarityColor = self._items.GetRarityColor(def.Rarity)
	local rarityLabel = if self._items.GetRarityLabel then self._items.GetRarityLabel(def.Rarity) else def.Rarity
	local categoryLabel = if self._items.GetCategoryLabel then self._items.GetCategoryLabel(def.Category) else def.Category
	self._detailName.Text = def.Name
	self._detailName.TextColor3 = COL.text
	self._detailRarity.Text = string.format("%s  ·  %s", rarityLabel, categoryLabel)
	self._detailRarity.TextColor3 = rarityColor
	self._detailEffect.Text = def.EffectText or def.Description or ""
	self._detailMeta.Text = string.format("القيمة %d  ·  %d في الحقيبة  ·  خانة %d", def.Value or 0, self:_countItem(def.Id), self._selectedSlot)

	local actionText: string? = nil
	if def.Id == "Flashlight" then
		actionText = if self:_isFlashlightEquipped() then "أطفئ الكشاف" else "أمسك الكشاف"
	elseif def.Id == "Hardwood" then
		actionText = "قوِّ النار (خشب صلب)"
	elseif def.Effects and (tonumber(def.Effects.Hunger) or tonumber(def.Effects.Health)) then
		actionText = if def.Category == "Medical" then "استخدم " .. def.Name else "كل " .. def.Name
	elseif def.GearSlot then
		actionText = "أمسك " .. def.Name
	end
	if actionText then
		self._actionButton.Text = string.upper(actionText)
		self._actionButton.Visible = true
	else
		self._actionButton.Visible = false
	end
end

function InventoryController:_refreshCount()
	local used = 0
	if self._inventory and typeof(self._inventory.slots) == "table" then
		for index = 1, self._config.Inventory.MaxSlots do
			if self:_slotEntry(index) then
				used += 1
			end
		end
	end
	self._countLabel.Text = string.format("%d / %d خانة مستخدمة", used, self._config.Inventory.MaxSlots)
end

function InventoryController:_evaluateRecipe(recipe: any): (boolean, string?)
	if self._inventory and self._inventory.crafting then
		return false, "أنت تطبخ شيئًا بالفعل."
	end
	for _, ingredient in ipairs(recipe.Ingredients) do
		local have = self:_countItem(ingredient.Id)
		if have < ingredient.Amount then
			local def = self._items.Get(ingredient.Id)
			return false, string.format("ينقصك %s (%d/%d).", if def then def.Name else ingredient.Id, have, ingredient.Amount)
		end
	end
	if recipe.Station == "Campfire" then
		if not self._nearLitFire then
			return false, "قف قرب نار مشتعلة لتطبخ."
		end
	else
		if not self._nearWorkbench then
			return false, "استخدم طاولة العمل لصناعة هذا."
		end
	end
	return true, nil
end

function InventoryController:_refreshRecipes()
	for _, entry in ipairs(self._recipeEntries) do
		local craftable, reason = self:_evaluateRecipe(entry.recipe)
		entry.craftable = craftable
		entry.reason = reason or ""
		if craftable then
			entry.button.BackgroundColor3 = COL.amber
			entry.button.TextColor3 = COL.darkText
			entry.button.BackgroundTransparency = 0
		else
			entry.button.BackgroundColor3 = COL.buttonOff
			entry.button.TextColor3 = COL.dim
			entry.button.BackgroundTransparency = 0
		end
	end
end

function InventoryController:_refreshAll()
	if not self._inventory then
		return
	end
	self:_refreshCount()
	self:_refreshTiles()
	self:_refreshEquipment()
	self:_refreshDetails()
	self:_refreshRecipes()
	self:_updateCookingClock()
end

function InventoryController:_updateCookingClock()
	if not self._progressLabel then
		return
	end
	local crafting = self._inventory and self._inventory.crafting
	if typeof(crafting) == "table" and typeof(crafting.recipeId) == "string" then
		local entry = nil
		for _, e in ipairs(self._recipeEntries) do
			if e.recipe.Id == crafting.recipeId then
				entry = e
				break
			end
		end
		local remaining = math.max(0, (tonumber(crafting.remaining) or 0) - (os.clock() - self._craftReceivedAt))
		local name = if entry then entry.recipe.Name else crafting.recipeId
		self._progressLabel.Text = string.format("يطبخ %s... %.1f ث", name, remaining)
		self._progressLabel.TextColor3 = COL.amber
		return
	end
	if self._nearLitFire and self._nearWorkbench then
		self._progressLabel.Text = "قرب نار وطاولة عمل - الوصفات جاهزة."
		self._progressLabel.TextColor3 = COL.ok
	elseif self._nearLitFire then
		self._progressLabel.Text = "قرب نار مشتعلة - الطبخ متاح."
		self._progressLabel.TextColor3 = COL.ice
	elseif self._nearWorkbench then
		self._progressLabel.Text = "عند طاولة العمل - الصناعة متاحة."
		self._progressLabel.TextColor3 = COL.ice
	else
		self._progressLabel.Text = "اطبخ قرب نار مشتعلة - اصنع عند طاولة العمل."
		self._progressLabel.TextColor3 = COL.dim
	end
end

-- Station proximity (client-side hint only; the server validates everything) ----
function InventoryController:_updateStations()
	local character = self._player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		self:_setStationFlags(false, false)
		return
	end
	local position = root.Position
	local nearFire = false
	local nearFireId: string? = nil
	local fireFolder = Workspace:FindFirstChild("FireStations")
	if fireFolder then
		local maxDistance = self._config.Cooking.MaxDistance + 2
		local bestDistance = math.huge
		for _, model in ipairs(fireFolder:GetChildren()) do
			if model:IsA("Model") and model:GetAttribute("Lit") == true then
				local anchor = model.PrimaryPart or model:FindFirstChild("Anchor")
				if anchor and anchor:IsA("BasePart") then
					local distance = (position - anchor.Position).Magnitude
					if distance <= maxDistance and distance < bestDistance then
						bestDistance = distance
						nearFire = true
						nearFireId = tostring(model:GetAttribute("StationId") or model.Name)
					end
				end
			end
		end
	end
	self._nearLitFireId = nearFireId
	local nearBench = false
	local benchFolder = Workspace:FindFirstChild("Workbenches")
	if benchFolder then
		local maxDistance = self._config.Crafting.MaxDistance + 2
		for _, model in ipairs(benchFolder:GetChildren()) do
			if model:IsA("Model") then
				local base = model.PrimaryPart or model:FindFirstChild("InteractPart")
				if base and base:IsA("BasePart") and (position - base.Position).Magnitude <= maxDistance then
					nearBench = true
					break
				end
			end
		end
	end
	self:_setStationFlags(nearFire, nearBench)
end

function InventoryController:_setStationFlags(nearFire: boolean, nearBench: boolean)
	if nearFire ~= self._nearLitFire or nearBench ~= self._nearWorkbench then
		self._nearLitFire = nearFire
		self._nearWorkbench = nearBench
		if self._open then
			self:_refreshRecipes()
			self:_updateCookingClock()
		end
	end
end

-- User actions (intents only) --------------------------------------------------
function InventoryController:_onPrimaryAction()
	local entry = self._selectedSlot and self:_slotEntry(self._selectedSlot) or nil
	if not entry then
		return
	end
	local def = self._items.Get(entry.id)
	if not def then
		return
	end
	if def.Id == "Flashlight" then
		if self:_isFlashlightEquipped() then
			self._net.RequestEquip:FireServer(nil, "Utility")
		else
			self._net.RequestEquip:FireServer("Flashlight", nil)
		end
		return
	end
	if def.Id == "Hardwood" then
		if self._nearLitFireId then
			self._net.RequestInteract:FireServer("Stoke", self._nearLitFireId)
		elseif self._hooks and self._hooks.toast then
			self._hooks.toast("warning", "قف قرب نار مشتعلة لتقويتها بالخشب الصلب.")
		end
		return
	end
	if def.Effects and (tonumber(def.Effects.Hunger) or tonumber(def.Effects.Health)) then
		self._net.RequestUse:FireServer(def.Id)
	elseif def.GearSlot then
		self._net.RequestEquip:FireServer(def.Id, nil)
	end
end

function InventoryController:_onEquipSlotClicked(entry: any)
	local equipment = if self._inventory and typeof(self._inventory.equipment) == "table" then self._inventory.equipment else {}
	local equipped = equipment[entry.slot]
	if typeof(equipped) == "string" and equipped ~= "" then
		self._net.RequestEquip:FireServer(nil, entry.slot)
	elseif self._hooks and self._hooks.toast then
		self._hooks.toast("info", "لا شيء مجهز في هذه الخانة. اختر أداة أو معطفًا من الحقيبة وأمسكه.")
	end
end

function InventoryController:_onRecipeClicked(entry: any)
	local craftable, reason = self:_evaluateRecipe(entry.recipe)
	if craftable then
		self._net.RequestCraft:FireServer(entry.recipe.Id)
	elseif self._hooks and self._hooks.toast then
		self._hooks.toast("warning", reason or "غير متاح الآن.")
	end
end

-- Events --------------------------------------------------------------------------
function InventoryController:_onInventoryState(snap: any)
	if typeof(snap) ~= "table" or typeof(snap.slots) ~= "table" then
		return
	end
	self._inventory = snap
	self._craftReceivedAt = os.clock()
	if self._selectedSlot and not self:_slotEntry(self._selectedSlot) then
		self._selectedSlot = nil
	end
	if self._open then
		self:_refreshAll()
	end
end

function InventoryController:Start()
	self:_build()

	local hooks = self._hooks
	if hooks then
		hooks.togglePack = function()
			self:Toggle()
		end
		hooks.openPack = function()
			self:Open()
		end
	end

	self._connections = {
		self._net.InventoryState.OnClientEvent:Connect(function(snap)
			self:_onInventoryState(snap)
		end),
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then
				return
			end
			if input.KeyCode == Enum.KeyCode.Tab then
				self:Toggle()
			elseif input.KeyCode == Enum.KeyCode.Escape and self._open then
				self:Close()
			end
		end),
		Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			self:_updateScale()
		end),
		RunService.Heartbeat:Connect(function(dt)
			if not self._open then
				return
			end
			self._stationAccum += dt
			if self._stationAccum >= 0.25 then
				self._stationAccum = 0
				self:_updateStations()
				self:_updateCookingClock()
				self:_updateScale()
			end
		end),
	}
	local camera = Workspace.CurrentCamera
	if camera then
		table.insert(self._connections, camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			self:_updateScale()
		end))
	end
	self:_updateScale()

	-- One-time discoverability tip after the HUD has settled.
	task.delay(5, function()
		if hooks and hooks.toast then
			hooks.toast("info", "افتح الحقيبة (أعلى اليمين أو Tab) للأكل والتجهيز والطبخ والصناعة.")
		end
	end)
end

return InventoryController
