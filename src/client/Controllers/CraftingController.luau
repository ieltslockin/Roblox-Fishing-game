-- CraftingController: cửa sổ Bàn Chế Tạo & Thớt Mổ Cá (tới gần bàn và nhấn F),
-- cùng hiệu ứng phía client khi thu hoạch ở nhà xí / ruộng lúa mì và cutscene "đi cầu".
-- Giao diện to, ít chữ: cột tab biểu tượng bên trái, lưới thẻ bên phải.
--   Công thức = ô vật phẩm:  [Phân x2] + [Lúa x2]  ➜  [Mồi nền x2]   (số đỏ = thiếu)
--   Thiếu nguyên liệu? Ô đó có nút 📍 dịch chuyển thẳng tới nơi lấy:
--     Phân Thải -> nhà xí, Lúa Mì -> ruộng lúa, Nguyên liệu cấp N -> bãi câu có cá độ hiếm N.
--   Đang chế / mổ (attribute CraftAction trên nhân vật): thanh tiến độ ở đáy cửa sổ.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local CraftData = require(Shared.CraftData)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Motion = require(UI.Motion)
local Icons = require(UI.Icons)
local ItemIcons = require(UI.ItemIcons)
local ItemInfo = require(UI.ItemInfo)

local CraftingController = {}

local ctx
local window, tabs, grid, gridLayout, topBar
local progressStrip, progressFill, progressIcon
local TABS = {
	{ Id = "GroundBait", Key = "Crafting.TabGroundBait", Icon = "GroundBait" },
	{ Id = "Bait", Key = "Crafting.TabBait", Icon = "Bait" },
	{ Id = "Gear", Key = "WorldBoss.TabGear", Icon = "Rod" }, -- trang bị cấp 10–11 từ nguyên liệu boss
	{ Id = "Gut", Key = "Crafting.TabGut", Icon = "Knife" },
	{ Id = "Materials", Key = "Crafting.TabMaterials", Icon = "Scale" },
}
-- Tên tab cũ (tiếng Việt) vẫn mở được
local LEGACY_TABS = {
	["Mồi nền"] = "GroundBait",
	["Mồi câu"] = "Bait",
	["Mổ cá"] = "Gut",
	["Nguyên liệu"] = "Materials",
}

local WINDOW_W, WINDOW_H = 940, 600
local TAB_W = 156
local TOP_H = 48
local RECIPE_CELL = UDim2.fromOffset(354, 222)
local SMALL_CELL = UDim2.fromOffset(170, 232)
local MAX_CRAFT_TIMES = 50 -- server chế tối đa 50 lần mỗi lượt (CraftingService)

local function count(itemId)
	return ctx.StateController:ItemCount(itemId)
end

local function derived()
	return ctx.StateController:Derived() or {}
end

local function percent(value)
	return string.format("%.1f%%", value * 100)
end

-- Nơi lấy một nguyên liệu: (điểm đến, tham số) hoặc nil (vd. đồ mua ở tiệm)
local function sourceOf(itemId)
	local item = ItemData.ById[itemId]
	if itemId == "Waste" then
		return "Outhouse"
	elseif itemId == "Wheat" then
		return "Wheat"
	elseif item and item.Type == "Material" and item.Tier and item.Tier <= ItemData.MaxTier then
		return "Fishing", item.Tier -- nguyên liệu boss (bậc 11) chỉ có từ Boss Thế Giới
	end
	return nil
end

local function goGet(itemId)
	local destination, arg = sourceOf(itemId)
	if destination then
		ctx.TeleportController:Go(destination, arg)
	end
end

-- ===== Mảnh giao diện nhỏ =====
local function fitLabel(props, maxSize)
	props.TextScaled = true
	local label = UIKit.label(props)
	UIKit.create("UITextSizeConstraint", { MaxTextSize = maxSize or 18, Parent = label })
	return label
end

-- Nội dung nút: biểu tượng bên trái + chữ ngắn (hoặc chỉ biểu tượng)
local function decorate(button, iconName, text, textColor)
	if iconName then
		Icons.make(iconName, {
			AnchorPoint = Vector2.new(if text then 0 else 0.5, 0.5),
			Position = if text then UDim2.new(0, 6, 0.5, 0) else UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(28, 28),
			Parent = button,
		})
	end
	if text then
		local label = fitLabel({
			Name = "Caption",
			Text = text,
			Font = Theme.FontBlack,
			TextColor3 = textColor or Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(if iconName then 36 else 4, 0),
			Size = UDim2.new(1, if iconName then -40 else -8, 1, 0),
			Parent = button,
		}, 20)
		UIKit.textStroke(label, 2)
	end
end

local function bigButton(props, iconName, text, enabled, onClick)
	props.Text = ""
	local button = UIKit.button(props, onClick)
	decorate(button, iconName, text)
	UIKit.setEnabled(button, enabled ~= false, props.BackgroundColor3)
	local caption = button:FindFirstChild("Caption")
	if caption then
		caption.TextTransparency = if enabled ~= false then 0 else 0.3
	end
	return button
end

local function chip(parent, order, iconName, text, color)
	local frame = UIKit.create("Frame", {
		Name = "Chip",
		BackgroundColor3 = Theme.PanelDark,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Parent = parent,
	})
	UIKit.corner(frame, 14)
	UIKit.padding(frame, if iconName then 4 else 10, 0, 10, 0)
	UIKit.list(
		frame,
		Enum.FillDirection.Horizontal,
		4,
		Enum.HorizontalAlignment.Left,
		Enum.VerticalAlignment.Center
	)
	if iconName then
		Icons.make(iconName, { Size = UDim2.fromOffset(22, 22), LayoutOrder = 1, Parent = frame })
	end
	UIKit.label({
		Text = text,
		Font = Theme.FontBold,
		TextSize = 16,
		TextColor3 = color or Theme.Text,
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Parent = frame,
	})
	return frame
end

local function chipRow(parent, position, size, alignment)
	local row = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = position,
		Size = size,
		Parent = parent,
	})
	UIKit.list(
		row,
		Enum.FillDirection.Horizontal,
		6,
		alignment or Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	)
	return row
end

local function fishTile(tier, props)
	local rarity = Rarities[tier] or Rarities[1]
	local frame = UIKit.create("Frame", {
		Name = "FishTile",
		BackgroundColor3 = Color3.fromRGB(18, 28, 44):Lerp(rarity.Color, 0.28),
		BorderSizePixel = 0,
	})
	UIKit.create("UICorner", { CornerRadius = UDim.new(0.18, 0), Parent = frame })
	UIKit.create("UIStroke", { Color = rarity.Color, Thickness = 2.5, Parent = frame })
	Icons.make("Fish", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.7, 0.7),
		Parent = frame,
	})
	if props.Count then
		local amount = UIKit.label({
			Text = "x" .. tostring(props.Count),
			Font = Theme.FontBlack,
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -4, 1, -2),
			Size = UDim2.fromScale(0.7, 0.3),
			Parent = frame,
		})
		UIKit.textStroke(amount, 1.5)
	end
	props.Count = nil
	for key, value in props do
		if key ~= "Parent" then
			frame[key] = value
		end
	end
	frame.Parent = props.Parent
	return frame
end

local function itemTile(itemId, props)
	local tile = ItemIcons.tile(itemId, props)
	ItemInfo.bind(tile, itemId)
	return tile
end

-- Nút 📍 nhỏ ở góc ô nguyên liệu còn thiếu
local function pinButton(tile, itemId)
	if not sourceOf(itemId) then
		return
	end
	local button = UIKit.iconButton("Pin", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = Theme.Accent,
		ZIndex = tile.ZIndex + 2,
		Parent = tile,
	}, function()
		goGet(itemId)
	end)
	Motion.breathe(button, 1.1, 1.4)
end

local function card(order, stroke)
	local frame = UIKit.card({ Name = "Card", LayoutOrder = order, Parent = grid })
	local outline = frame:FindFirstChildOfClass("UIStroke")
	if outline then
		if stroke then
			outline.Color = stroke
			outline.Transparency = 0
		end
		local baseColor, baseTransparency = outline.Color, outline.Transparency
		frame.MouseEnter:Connect(function()
			outline.Color = Theme.Accent
			outline.Transparency = 0
		end)
		frame.MouseLeave:Connect(function()
			outline.Color = baseColor
			outline.Transparency = baseTransparency
		end)
	end
	return frame
end

local function cardName(frame, text, color, y)
	local label = fitLabel({
		Text = text,
		Font = Theme.FontBold,
		TextColor3 = color or Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(6, y),
		Size = UDim2.new(1, -12, 0, 24),
		Parent = frame,
	}, 18)
	UIKit.textStroke(label, 1.5)
	return label
end

local function symbol(parent, order, text, width)
	local label = UIKit.label({
		Text = text,
		Font = Theme.FontBlack,
		TextSize = 30,
		TextColor3 = Theme.Accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(width or 22, 80),
		LayoutOrder = order,
		Parent = parent,
	})
	UIKit.textStroke(label, 2)
end

-- Vật phẩm bay từ thẻ vào nút Items trên HUD (tọa độ tính ngay, thẻ có bị vẽ lại cũng không sao)
local function flyItem(fromGui, itemId, amount)
	local hud = ctx.HudController
	local target = hud and hud.GetButton and hud:GetButton("Items")
	if not target or not fromGui or not fromGui.Parent then
		return
	end
	local inset = GuiService:GetGuiInset()
	local start = fromGui.AbsolutePosition + fromGui.AbsoluteSize / 2 + inset
	Motion.flyTo(start, target, function()
		return ItemIcons.make(itemId)
	end, { Count = math.clamp(amount or 1, 1, 5) })
end

-- ===== Thanh tiến độ chế tạo / mổ cá (theo attribute CraftAction trên nhân vật) =====
local progressToken
local function startProgress(kind)
	if not progressStrip then
		return
	end
	local token = {}
	progressToken = token
	local length = if kind == "Gut" then Config.Crafting.GutActionTime else Config.Crafting.ActionTime
	Icons.apply(progressIcon, if kind == "Gut" then "Knife" else "Craft")
	progressStrip.Visible = true
	progressFill.Size = UDim2.fromScale(0, 1)
	progressFill.BackgroundColor3 = Theme.Progress
	Motion.tween(progressFill, length, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Linear)
end

local function endProgress()
	if not progressStrip or not progressStrip.Visible then
		return
	end
	local token = {}
	progressToken = token
	Motion.tween(progressFill, 0.1, { Size = UDim2.fromScale(1, 1) })
	progressFill.BackgroundColor3 = Theme.Accent
	Motion.pulse(progressIcon, 1.4)
	Motion.sound("Success")
	task.delay(0.45, function()
		if progressToken == token then
			progressStrip.Visible = false
		end
	end)
end

local characterConnection
local function watchCharacter(character)
	if characterConnection then
		characterConnection:Disconnect()
	end
	characterConnection = character:GetAttributeChangedSignal("CraftAction"):Connect(function()
		local kind = character:GetAttribute("CraftAction")
		if kind then
			startProgress(kind)
		else
			endProgress()
		end
	end)
	if character:GetAttribute("CraftAction") then
		startProgress(character:GetAttribute("CraftAction"))
	end
end

-- Bấm chế / mổ khi hoạt ảnh trước chưa xong: server nối thêm lượt (attribute không đổi) -> chạy lại thanh
local function restartIfBusy()
	local character = Players.LocalPlayer.Character
	local kind = character and character:GetAttribute("CraftAction")
	if kind then
		startProgress(kind)
	end
end

-- ===== Chế tạo =====
local function maxCraftable(recipe)
	local possible = math.huge
	for _, input in recipe.Inputs do
		possible = math.min(possible, math.floor(count(input.ItemId) / input.Count))
	end
	return possible
end

-- Ô nguyên liệu: ô vật phẩm + "có/cần" bên dưới (đỏ khi thiếu) + nút 📍 khi thiếu
local function inputColumn(parent, order, input)
	local have = count(input.ItemId)
	local enough = have >= input.Count
	local column = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(76, 104),
		LayoutOrder = order,
		Parent = parent,
	})
	local tile = itemTile(input.ItemId, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(76, 76),
		Parent = column,
	})
	local amount = fitLabel({
		Text = Util.formatNumber(have) .. "/" .. input.Count,
		Font = Theme.FontBlack,
		TextColor3 = if enough then Theme.Good else Theme.Bad,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 80),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = column,
	}, 18)
	UIKit.textStroke(amount, 1.5)
	if not enough then
		pinButton(tile, input.ItemId)
	end
	return column
end

local function recipeCard(order, recipe, output)
	local possible = maxCraftable(recipe)
	local frame = card(order, if possible >= 1 then Theme.Good else nil)

	-- Hàng công thức
	local row = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 10),
		Size = UDim2.new(1, -12, 0, 104),
		Parent = frame,
	})
	UIKit.list(row, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Center)
	local index = 0
	for inputIndex, input in recipe.Inputs do
		if inputIndex > 1 then
			index += 1
			symbol(row, index, "+")
		end
		index += 1
		inputColumn(row, index, input)
	end
	index += 1
	symbol(row, index, "➜", 34)
	index += 1
	local outputColumn = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(92, 104),
		LayoutOrder = index,
		Parent = row,
	})
	local outputTile = itemTile(output.Id, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(84, 84),
		Count = recipe.Output.Count,
		Parent = outputColumn,
	})
	-- Đang có bao nhiêu (gộp mọi chất lượng)
	local owned = 0
	for quality in ItemData.Qualities do
		owned += count(ItemData.qualityVariant(output.BaseId or output.Id, quality))
	end
	local ownedRow = chipRow(outputColumn, UDim2.fromOffset(0, 84), UDim2.new(1, 0, 0, 22))
	Icons.make("Bag", { Size = UDim2.fromOffset(18, 18), LayoutOrder = 1, Parent = ownedRow })
	UIKit.label({
		Text = Util.formatNumber(owned),
		Font = Theme.FontBold,
		TextSize = 15,
		TextColor3 = Theme.SubText,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Parent = ownedRow,
	})

	-- Chip: tên + chỉ số chính của thành phẩm
	local chips = chipRow(frame, UDim2.fromOffset(6, 118), UDim2.new(1, -12, 0, 28))
	local rarity = Rarities[output.Tier or 1]
	chip(chips, 1, nil, Locale.N(output), rarity and rarity.Color)
	if output.Luck then
		chip(chips, 2, "LUK", "+" .. output.Luck)
	end
	if output.MaxFishTier then
		local minTier = Formulas.catchTierRange(10, output.MaxFishTier)
		chip(chips, 3, "Fish", minTier .. "–" .. output.MaxFishTier, Rarities[output.MaxFishTier].Color)
	end

	-- Nút chế: x1, x5, Tối đa
	local buttons = chipRow(frame, UDim2.new(0, 8, 1, -62), UDim2.new(1, -16, 0, 52))
	local function craft(times)
		Net.fireServer("Craft", recipe.Id, times)
		flyItem(outputTile, output.Id, times * recipe.Output.Count)
		restartIfBusy()
	end
	for buttonIndex, times in { 1, 5 } do
		bigButton(
			{
				Size = UDim2.fromOffset(104, 50),
				BackgroundColor3 = Theme.Good,
				LayoutOrder = buttonIndex,
				Parent = buttons,
			},
			if buttonIndex == 1 then "Craft" else nil,
			"x" .. times,
			possible >= times,
			function()
				craft(times)
			end
		)
	end
	bigButton(
		{
			Size = UDim2.fromOffset(110, 50),
			BackgroundColor3 = Theme.Button,
			LayoutOrder = 3,
			Parent = buttons,
		},
		nil,
		if possible >= 1 then "x" .. math.min(possible, MAX_CRAFT_TIMES) else Locale.T("Common.Max"),
		possible >= 1,
		function()
			craft(math.min(possible, MAX_CRAFT_TIMES))
		end
	)
end

-- outputType: "GroundBait" | "Bait" | "Gear" (mọi trang bị: cần, móc, giáp, bùa — không có chất lượng)
local function recipeCards(outputType)
	local fine, perfect = Formulas.craftQualityChances(derived().Luck or 0)
	local strip = chipRow(topBar, UDim2.new(), UDim2.fromScale(1, 1), Enum.HorizontalAlignment.Left)
	if outputType ~= "Gear" then
		chip(strip, 1, "LUK", "★ " .. percent(fine), ItemData.Qualities[2].Color)
		chip(strip, 2, nil, "★★ " .. percent(perfect), ItemData.Qualities[3].Color)
	end
	if outputType == "GroundBait" then
		chip(strip, 3, "Bubbles", Locale.T("Crafting.MakesBubbles"), Theme.Water)
	end
	local order = 0
	for _, recipe in CraftData.List do
		local output = ItemData.ById[recipe.Output.ItemId]
		if output and (output.Type == outputType or (outputType == "Gear" and ItemData.isGear(output))) then
			order += 1
			recipeCard(order, recipe, output)
		end
	end
end

-- ===== Mổ cá =====
-- Thẻ: [ô cá] ➜ [ô nguyên liệu], tên, chip, nút 🔪
local function gutCard(order, tier, fishCount, title, chips, yield, onGut)
	local rarity = Rarities[tier] or Rarities[1]
	local frame = card(order, if fishCount then rarity.Color else nil)
	fishTile(tier, {
		Position = UDim2.fromOffset(10, 12),
		Size = UDim2.fromOffset(80, 80),
		Count = fishCount,
		Parent = frame,
	})
	UIKit.label({
		Text = "➜",
		Font = Theme.FontBlack,
		TextSize = 22,
		TextColor3 = Theme.Accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(90, 36),
		Size = UDim2.fromOffset(18, 30),
		Parent = frame,
	})
	local materialId = ItemData.materialFor(tier)
	local materialTile = itemTile(materialId, {
		Position = UDim2.fromOffset(108, 26),
		Size = UDim2.fromOffset(54, 54),
		Count = yield,
		Parent = frame,
	})
	cardName(frame, title, rarity.Color, 100)
	local row = chipRow(frame, UDim2.fromOffset(4, 128), UDim2.new(1, -8, 0, 28))
	for index, info in chips do
		chip(row, index, info.Icon, info.Text, info.Color)
	end
	bigButton(
		{
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -10),
			Size = UDim2.new(1, -20, 0, 50),
			BackgroundColor3 = Theme.Warn,
			Parent = frame,
		},
		"Knife",
		Locale.T("Crafting.GutShort"),
		true,
		function()
			onGut()
			flyItem(materialTile, materialId, yield or 1)
			restartIfBusy()
		end
	)
end

local function gutCards(data)
	local sellMultiplier = derived().SellMultiplier or 1
	local fishes = table.clone(data.FishBag)
	table.sort(fishes, function(a, b)
		if a.Tier ~= b.Tier then
			return a.Tier > b.Tier
		end
		return a.Weight > b.Weight
	end)

	-- Thanh trên: số cá trong giỏ, cơ hội thêm nguyên liệu, nút Mổ hết
	local strip = chipRow(topBar, UDim2.new(), UDim2.new(1, -200, 1, 0), Enum.HorizontalAlignment.Left)
	-- Sức chứa thật (đã tính Game Pass Túi Cá Lớn); thiếu thì dùng Config
	chip(strip, 1, "Fish", #fishes .. "/" .. (derived().FishBagCapacity or Config.FishBagCapacity))
	chip(strip, 2, "CHA", "+1 " .. percent(derived().GutBonusChance or 0))
	bigButton(
		{
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(190, 44),
			BackgroundColor3 = Theme.Warn,
			Parent = topBar,
		},
		"Knife",
		Locale.T("Crafting.GutAllShort"),
		#fishes > 0,
		function()
			Net.fireServer("GutFish", "ALL")
			restartIfBusy()
		end
	)

	-- Mổ nhanh theo độ hiếm (chỉ khi có từ 2 con trở lên)
	local byTier = {}
	for _, fish in fishes do
		byTier[fish.Tier] = (byTier[fish.Tier] or 0) + 1
	end
	local order = 0
	for tier = 10, 1, -1 do
		if (byTier[tier] or 0) > 1 then
			order += 1
			gutCard(
				order,
				tier,
				byTier[tier],
				Locale.N(Rarities[tier]),
				{
					{ Icon = "Fish", Text = "x" .. byTier[tier] },
				},
				nil,
				function()
					Net.fireServer("GutFish", tier)
				end
			)
		end
	end
	for index, fish in fishes do
		local species = FishData.ById[fish.Species]
		local yield = species and Formulas.gutYield(species, fish.Weight) or 1
		local price = species and Formulas.fishPrice(species, fish.Weight, sellMultiplier) or 0
		gutCard(
			100 + index,
			fish.Tier,
			nil,
			species and Locale.N(species) or "?",
			{
				{ Text = Util.formatWeight(fish.Weight, Locale.Current) },
				{ Icon = "Coin", Text = Util.formatNumber(price), Color = Theme.Coin },
			},
			yield,
			function()
				Net.fireServer("GutFish", fish.Uid)
			end
		)
	end
end

-- ===== Nguyên liệu =====
local function materialCard(order, itemId)
	local item = ItemData.ById[itemId]
	if not item then
		return
	end
	local have = count(itemId)
	local frame = card(order)
	itemTile(itemId, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(96, 96),
		Count = if have > 0 then have else nil,
		Parent = frame,
	})
	cardName(frame, Locale.N(item), if item.Tier then Rarities[item.Tier].Color else nil, 112)
	local row = chipRow(frame, UDim2.fromOffset(4, 140), UDim2.new(1, -8, 0, 28))
	chip(row, 1, "Bag", Util.formatNumber(have), if have > 0 then Theme.Text else Theme.SubText)
	if item.Tier then
		chip(row, 2, "Fish", tostring(item.Tier), Rarities[item.Tier].Color)
	end
	bigButton(
		{
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -10),
			Size = UDim2.new(1, -20, 0, 50),
			BackgroundColor3 = Theme.Accent,
			Parent = frame,
		},
		"Pin",
		Locale.T("Help.Get"),
		sourceOf(itemId) ~= nil,
		function()
			goGet(itemId)
		end
	)
end

local function materialCards()
	local order = 0
	for _, itemId in { "Waste", "Wheat" } do
		order += 1
		materialCard(order, itemId)
	end
	for tier = 1, ItemData.BossTier do
		order += 1
		materialCard(order, ItemData.materialFor(tier))
	end
end

local gutEmpty -- trạng thái rỗng của tab Mổ cá (tạo khi cần)

local function render()
	if not window or not window:IsOpen() then
		return
	end
	local data = ctx.StateController:Data()
	if not data then
		return
	end
	local scroll = grid.CanvasPosition
	UIKit.clear(grid)
	if gutEmpty then
		gutEmpty.Visible = tabs.Current == "Gut" and #data.FishBag == 0
	end
	topBar:ClearAllChildren()
	local tab = tabs.Current
	local recipeTab = tab == "GroundBait" or tab == "Bait" or tab == "Gear"
	gridLayout.CellSize = if recipeTab then RECIPE_CELL else SMALL_CELL
	if recipeTab then
		recipeCards(tab)
	elseif tab == "Gut" then
		gutCards(data)
		if not gutEmpty then
			gutEmpty = UIKit.emptyState(grid.Parent, "Knife", "Crafting.GutEmpty")
		end
		gutEmpty.Visible = #data.FishBag == 0
	elseif tab == "Materials" then
		local strip = chipRow(topBar, UDim2.new(), UDim2.fromScale(1, 1), Enum.HorizontalAlignment.Left)
		chip(strip, 1, "Pin", Locale.T("Crafting.TapPin"), Theme.Accent)
		materialCards()
	end
	grid.CanvasPosition = scroll
end

function CraftingController:Open(tabId)
	window:Open()
	tabs:Select(LEGACY_TABS[tabId or ""] or tabId or tabs.Current)
end

-- ===== Nhà xí: lúc trống, prompt đổi thành "Đi cầu" cho tới khi có phân lại =====
local outhouseToken = 0

local function setPromptAction(prompt, key)
	if not prompt or not prompt:IsA("ProximityPrompt") then
		return
	end
	prompt:SetAttribute("ActionKey", key)
	prompt.ActionText = Locale.T(key or "Common.PromptOuthouseAction")
end

local function markOuthouseEmpty(prompt, seconds)
	outhouseToken += 1
	local token = outhouseToken
	setPromptAction(prompt, "Gather.PromptPoopAction")
	task.delay(seconds, function()
		if token == outhouseToken and prompt.Parent then
			setPromptAction(prompt, nil)
		end
	end)
end

local function onPoop(payload)
	local prompt = payload.Prompt
	local duration = payload.Duration or Config.Gathering.PoopDuration
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = false
		task.delay(duration, function()
			if prompt.Parent then
				prompt.Enabled = true
			end
		end)
	end
	UIKit.closeAllWindows()
	local played = ctx.CutsceneController
		and ctx.CutsceneController:Play("Poop", {
			Duration = duration,
			Outhouse = payload.Outhouse,
			Position = payload.Position,
		})
	if not played then
		-- Chưa có cutscene (bên đồ họa chưa làm) -> chỉ báo bằng chữ
		ctx.HudController:Toast(Locale.T("Gather.PoopFallback", duration), "Info")
	end
end

-- ===== Thu hoạch: ẩn prompt / cây lúa phía client trong lúc chờ hồi =====
local function onWorldEvent(eventName, payload)
	if eventName == "Poop" then
		onPoop(payload)
		return
	end
	if eventName ~= "Harvested" then
		return
	end
	local prompt = payload.Prompt
	if payload.Kind == "Outhouse" then
		-- Nhà xí vẫn bấm được khi trống (để đi cầu), chỉ đổi chữ hành động
		if prompt and prompt:IsA("ProximityPrompt") then
			markOuthouseEmpty(prompt, payload.Cooldown)
		end
		return
	end
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = false
		task.delay(payload.Cooldown, function()
			if prompt.Parent then
				prompt.Enabled = true
			end
		end)
	end
	local target = payload.Target
	if target and target:IsA("Model") then
		local hidden = {}
		for _, part in target:GetDescendants() do
			if part:IsA("BasePart") and part.Name == "Ear" then
				hidden[part] = part.Transparency
				part.Transparency = 1
			end
		end
		task.delay(payload.Cooldown, function()
			for part, transparency in hidden do
				if part.Parent then
					part.Transparency = transparency
				end
			end
		end)
	end
end

function CraftingController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Crafting.TitleShort", WINDOW_W, WINDOW_H, {
		Icon = "Craft",
		HeaderColor = Theme.Header:Lerp(Theme.MenuColors.Craft, 0.35),
	})
	tabs = UIKit.tabs(window.Content, TABS, function()
		grid.CanvasPosition = Vector2.zero
		render()
		window:Stagger(grid)
	end, { Vertical = true, Width = TAB_W, Height = 64 })
	local right = UIKit.create("Frame", {
		Name = "Right",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(TAB_W + 12, 0),
		Size = UDim2.new(1, -(TAB_W + 12), 1, 0),
		Parent = window.Content,
	})
	topBar = UIKit.create("Frame", {
		Name = "TopBar",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, TOP_H),
		Parent = right,
	})
	grid = UIKit.create("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, TOP_H + 6),
		Size = UDim2.new(1, 0, 1, -(TOP_H + 6)),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Accent,
		Parent = right,
	})
	gridLayout = UIKit.create("UIGridLayout", {
		CellSize = RECIPE_CELL,
		CellPadding = UDim2.fromOffset(10, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		Parent = grid,
	})
	UIKit.padding(grid, 4, 6, 12, 8)

	-- Thanh tiến độ ở đáy (hiện khi đang chế / mổ)
	progressStrip = UIKit.create("Frame", {
		Name = "Progress",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.new(1, -40, 0, 46),
		BackgroundColor3 = Theme.PanelDark,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 20,
		Parent = right,
	})
	UIKit.corner(progressStrip, 14)
	UIKit.stroke(progressStrip, Theme.Outline, 2.5, 0)
	progressIcon = Icons.make("Craft", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(36, 36),
		ZIndex = 21,
		Parent = progressStrip,
	})
	local track = UIKit.create("Frame", {
		Position = UDim2.fromOffset(52, 11),
		Size = UDim2.new(1, -64, 0, 24),
		BackgroundColor3 = Color3.fromRGB(12, 18, 28),
		BorderSizePixel = 0,
		ZIndex = 21,
		Parent = progressStrip,
	})
	UIKit.corner(track, 12)
	progressFill = UIKit.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Progress,
		BorderSizePixel = 0,
		ZIndex = 22,
		Parent = track,
	})
	UIKit.corner(progressFill, 12)

	Net.onClientEvent("World", onWorldEvent)
end

function CraftingController:Start()
	ctx.StateController.Changed:Connect(render)
	Locale.Changed:Connect(render)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("Interaction") == "Craft" then
			self:Open()
		end
	end)
	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end
end

return CraftingController
