-- ShopController: cửa sổ tiệm tạp hóa của Ông Tư (mở bằng cách tới gần NPC và nhấn F).
-- Giao diện to, ít chữ: cột tab biểu tượng bên trái, lưới thẻ lớn bên phải.
-- Mỗi thẻ: ô vật phẩm (ấn giữ / chuột phải = xem chi tiết), tên ngắn, vài chip biểu tượng + số, một nút lớn.
--   ShopController:Open(tab?)  -- tab: Rod | Hook | Gear | Consumables | Sell | Essence | Skills | Robux

local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TextChatService = game:GetService("TextChatService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local SkillData = require(Shared.SkillData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Motion = require(UI.Motion)
local Icons = require(UI.Icons)
local ItemIcons = require(UI.ItemIcons)
local ItemInfo = require(UI.ItemInfo)

local ShopController = {}

local ctx
local window, tabs, grid
local quantities = {} -- [itemId] = số lượng đang chọn (x1 / x5 / x10) ở tab Mồi & Thuốc

local TAB_ENTRIES = {
	{ Id = "Rod", Key = "Shop.TabRod", Icon = "Rod" },
	{ Id = "Hook", Key = "Shop.TabHook", Icon = "Hook" },
	{ Id = "Gear", Key = "Shop.TabGear", Icon = "Armor" },
	{ Id = "Consumables", Key = "Shop.TabConsumables", Icon = "Bait" },
	{ Id = "Sell", Key = "Shop.TabSell", Icon = "Sell" },
	{ Id = "Essence", Key = "Shop.TabEssence", Icon = "Sparkle" },
	{ Id = "Skills", Key = "Shop.TabSkills", Icon = "Skill" },
	{ Id = "Robux", Key = "Shop.TabRobux", Icon = "Robux" },
}

local WINDOW_W, WINDOW_H = 1000, 600
local TAB_W = 156
-- Thẻ rộng 184: đủ chỗ cho 3 chip chỉ số (trước 170, chip tràn ra ngoài thẻ)
local CARD_W, CARD_H = 184, 252
local QUANTITIES = { 1, 5, 10 }
local PEARL_COLOR = Color3.fromRGB(120, 80, 190)
local ROBUX_COLOR = Color3.fromRGB(40, 160, 90)

-- Sức chứa giỏ cá (Game Pass Túi Cá Lớn nhân đôi) — server tính trong derived stats
local function bagCapacity()
	local state = ctx.StateController.State
	return state and state.Derived and state.Derived.FishBagCapacity or Config.FishBagCapacity
end

local function canAfford(data, currency, amount)
	return (data[currency] or 0) >= amount
end

local function currencyIcon(currency)
	return if currency == "Pearls" then "Pearl" else "Coin"
end

-- ===== Mảnh giao diện nhỏ (dùng riêng trong cửa sổ này) =====

-- Nhãn chữ tự co nhỏ cho vừa khung (tối đa maxSize)
local function fitLabel(props, maxSize)
	props.TextScaled = true
	local label = UIKit.label(props)
	UIKit.create("UITextSizeConstraint", { MaxTextSize = maxSize or 18, Parent = label })
	return label
end

-- Nội dung nút: biểu tượng bên trái + chữ ngắn (hoặc chỉ biểu tượng ở giữa)
local function decorate(button, iconName, text, textColor)
	if iconName then
		Icons.make(iconName, {
			AnchorPoint = Vector2.new(if text then 0 else 0.5, 0.5),
			Position = if text then UDim2.new(0, 8, 0.5, 0) else UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(30, 30),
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
			Position = UDim2.fromOffset(if iconName then 40 else 6, 0),
			Size = UDim2.new(1, if iconName then -46 else -12, 1, 0),
			Parent = button,
		}, 21)
		UIKit.textStroke(label, 2)
	end
end

local function setEnabled(button, enabled, color)
	UIKit.setEnabled(button, enabled, color)
	local caption = button:FindFirstChild("Caption")
	if caption then
		caption.TextTransparency = if enabled then 0 else 0.3
	end
end

-- Chip nhỏ: biểu tượng + số (thay cho câu chữ dài)
local function chip(parent, order, iconName, text, color)
	local frame = UIKit.create("Frame", {
		Name = "Chip",
		BackgroundColor3 = Theme.PanelDark,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Parent = parent,
	})
	UIKit.corner(frame, 13)
	UIKit.padding(frame, if iconName then 3 else 7, 0, 6, 0)
	UIKit.list(
		frame,
		Enum.FillDirection.Horizontal,
		2,
		Enum.HorizontalAlignment.Left,
		Enum.VerticalAlignment.Center
	)
	if iconName then
		Icons.make(iconName, { Size = UDim2.fromOffset(20, 20), LayoutOrder = 1, Parent = frame })
	end
	UIKit.label({
		Text = text,
		Font = Theme.FontBold,
		TextSize = 14,
		TextColor3 = color or Theme.Text,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Parent = frame,
	})
	return frame
end

-- Ô cá (cá không phải vật phẩm): nền + viền màu độ hiếm, biểu tượng cá ở giữa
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
		local count = UIKit.label({
			Text = "x" .. tostring(props.Count),
			Font = Theme.FontBlack,
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -4, 1, -2),
			Size = UDim2.fromScale(0.7, 0.3),
			Parent = frame,
		})
		UIKit.textStroke(count, 1.5)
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

-- Huy hiệu tròn lớn dùng làm "ô" cho thứ không phải vật phẩm (chỉ số, kỹ năng, gói ngọc)
local function badgeTile(iconName, color)
	return function(props)
		props.Color = color
		return Icons.badge(iconName, props)
	end
end

-- Vật phẩm bay từ thẻ vào nút trên HUD (Items / Coins). Tính tọa độ ngay để thẻ có bị vẽ lại cũng không sao.
local function flyToHud(fromGui, buttonName, makeIcon, count)
	local hud = ctx.HudController
	local target = hud and hud.GetButton and hud:GetButton(buttonName)
	if not target or not fromGui or not fromGui.Parent then
		return
	end
	local inset = GuiService:GetGuiInset()
	local start = fromGui.AbsolutePosition + fromGui.AbsoluteSize / 2 + inset
	Motion.flyTo(start, target, makeIcon, { Count = math.clamp(count or 1, 1, 5) })
end

local function flyItem(fromGui, itemId, count)
	flyToHud(fromGui, "Items", function()
		return ItemIcons.make(itemId)
	end, count)
end

local function flyCoins(fromGui, amount)
	flyToHud(fromGui, "Coins", function()
		return Icons.make("Coin")
	end, math.ceil((amount or 1) / 200))
end

local function priceButton(currency, amount, enabled, onClick)
	return {
		Icon = currencyIcon(currency),
		Text = Util.formatNumber(amount),
		TextColor = if enabled then nil else Theme.Bad,
		Color = if currency == "Pearls" then PEARL_COLOR else Theme.Good,
		Enabled = enabled,
		OnClick = onClick,
	}
end

-- Thẻ lớn. spec:
--   Order, ItemId (ô vật phẩm + ấn giữ xem chi tiết) | Tile(props) (ô tự dựng), Count, Equipped,
--   Name, NameColor, Badge (biểu tượng góc phải), Stroke (màu viền),
--   Chips = { { Icon, Text, Color } }, Bar = { Fraction, Text, Color },
--   Quantity + OnQuantity(q) (nút x1 / x5 / x10), Button = { Icon, Text, TextColor, Color, Enabled, OnClick(tile) }
local function card(spec)
	local frame = UIKit.card({
		Name = "Card",
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		LayoutOrder = spec.Order or 0,
		Parent = spec.Parent or grid,
	})
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	if spec.Stroke and stroke then
		stroke.Color = spec.Stroke
		stroke.Transparency = 0
	end
	-- Rê chuột: viền sáng lên
	if stroke then
		local baseColor, baseTransparency = stroke.Color, stroke.Transparency
		frame.MouseEnter:Connect(function()
			stroke.Color = Theme.Accent
			stroke.Transparency = 0
		end)
		frame.MouseLeave:Connect(function()
			stroke.Color = baseColor
			stroke.Transparency = baseTransparency
		end)
	end

	local tileProps = {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(96, 96),
		Parent = frame,
	}
	local tile
	if spec.ItemId then
		tileProps.Count = spec.Count
		tileProps.Equipped = spec.Equipped
		tile = ItemIcons.tile(spec.ItemId, tileProps)
		ItemInfo.bind(tile, spec.ItemId)
	elseif spec.Tile then
		tile = spec.Tile(tileProps)
	end

	if spec.Badge then
		Icons.badge(spec.Badge, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 6),
			Size = UDim2.fromOffset(36, 36),
			Parent = frame,
		})
	end

	local name = fitLabel({
		Text = spec.Name or "",
		Font = Theme.FontBold,
		TextColor3 = spec.NameColor or Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(6, 110),
		Size = UDim2.new(1, -12, 0, 24),
		Parent = frame,
	}, 18)
	UIKit.textStroke(name, 1.5)

	if spec.Chips and #spec.Chips > 0 then
		local row = UIKit.create("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(4, 138),
			Size = UDim2.new(1, -8, 0, 26),
			Parent = frame,
		})
		UIKit.list(
			row,
			Enum.FillDirection.Horizontal,
			3,
			Enum.HorizontalAlignment.Center,
			Enum.VerticalAlignment.Center
		)
		for index, info in spec.Chips do
			chip(row, index, info.Icon, info.Text, info.Color)
		end
	end

	if spec.Bar then
		local bar = UIKit.bar({
			Position = UDim2.fromOffset(12, 172),
			Size = UDim2.new(1, -24, 0, 20),
			Color = spec.Bar.Color or Theme.Progress,
			TextSize = 13,
			Parent = frame,
		})
		bar:Set(spec.Bar.Fraction, spec.Bar.Text)
	end

	if spec.Quantity then
		local row = UIKit.create("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(6, 168),
			Size = UDim2.new(1, -12, 0, 28),
			Parent = frame,
		})
		UIKit.list(
			row,
			Enum.FillDirection.Horizontal,
			6,
			Enum.HorizontalAlignment.Center,
			Enum.VerticalAlignment.Center
		)
		for index, quantity in QUANTITIES do
			local active = quantity == spec.Quantity
			local button = UIKit.button({
				Text = "x" .. quantity,
				TextSize = 15,
				Font = Theme.FontBlack,
				Size = UDim2.fromOffset(46, 28),
				BackgroundColor3 = if active then Theme.Accent else Theme.PanelLight,
				TextColor3 = if active then Theme.Dark else Theme.Text,
				LayoutOrder = index,
				Parent = row,
			}, function()
				if spec.OnQuantity then
					spec.OnQuantity(quantity)
				end
			end)
			button:SetAttribute("Sound", "Tab")
		end
	end

	local info = spec.Button
	if info then
		local button = UIKit.button({
			Text = "",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -10),
			Size = UDim2.new(1, -20, 0, 48),
			BackgroundColor3 = info.Color or Theme.Button,
			Parent = frame,
		}, function()
			if info.OnClick then
				info.OnClick(tile or frame)
			end
		end)
		decorate(button, info.Icon, info.Text, info.TextColor)
		setEnabled(button, info.Enabled ~= false, info.Color)
	end
	return frame, tile
end

-- Chỉ số của vật phẩm thành chip biểu tượng + số (tối đa 3)
local function statChips(item)
	local chips = {}
	local function add(iconName, text)
		if #chips < 3 then
			table.insert(chips, { Icon = iconName, Text = text })
		end
	end
	if item.ATK then
		add("Sword", "+" .. item.ATK)
	end
	if item.ReelPower and item.ReelPower ~= 1 then
		add("Rod", string.format("x%.2f", item.ReelPower))
	end
	if item.TensionResist and item.TensionResist > 0 then
		add("Shield", math.floor(item.TensionResist * 100 + 0.5) .. "%")
	end
	if item.Luck then
		add("LUK", "+" .. item.Luck)
	end
	if item.BiteSpeed then
		add("Clock", "+" .. math.floor(item.BiteSpeed * 100 + 0.5) .. "%")
	end
	if item.HP and item.HP > 0 then
		add("Heart", "+" .. item.HP)
	end
	for _, stat in Config.StatOrder do
		local value = item.Stats and item.Stats[stat]
		if value then
			add(stat, "+" .. value)
		end
	end
	return chips
end

-- Dùng lại ở cửa sổ khác (MarketController): ShopController.card({ Parent = lưới, ... }), statChips(item)
ShopController.card = card
ShopController.statChips = statChips
ShopController.CardSize = Vector2.new(CARD_W, CARD_H)

-- ===== Các tab =====
local function repairCard(data)
	local rodId = data.Equipped.Rod
	local rod = rodId and ItemData.ById[rodId]
	if not rod or not data.BrokenRods[rodId] then
		return
	end
	local affordable = canAfford(data, "Coins", rod.RepairCost)
	card({
		Order = -1,
		ItemId = rod.Id,
		Name = Locale.N(rod),
		NameColor = Theme.Bad,
		Badge = "Wrench",
		Stroke = Theme.Bad,
		Chips = { { Icon = "Wrench", Text = Locale.T("Shop.Broken"), Color = Theme.Bad } },
		Button = {
			Icon = "Wrench",
			Text = if rod.RepairCost > 0 then Util.formatNumber(rod.RepairCost) else Locale.T("Shop.Free"),
			TextColor = if affordable then nil else Theme.Bad,
			Color = Theme.Warn,
			Enabled = affordable,
			OnClick = function()
				Net.fireServer("RepairRod")
			end,
		},
	})
end

local function gearCards(data, types)
	local order = 0
	for _, item in ItemData.List do
		if table.find(types, item.Type) and ItemData.isSoldInShop(item) then
			order += 1
			local owned = (data.Inventory[item.Id] or 0) > 0
			local equipped = data.Equipped[item.Type] == item.Id
			local button
			if equipped then
				button = { Icon = "Check", Text = Locale.T("Shop.InUse"), Enabled = false }
			elseif owned then
				button = {
					Icon = "Check",
					Text = Locale.T("Shop.Equip"),
					Color = Theme.Button,
					OnClick = function()
						Net.fireServer("EquipItem", item.Id)
					end,
				}
			else
				local affordable = canAfford(data, item.Currency, item.Price)
				button = priceButton(item.Currency, item.Price, affordable, function(tile)
					Net.fireServer("Buy", item.Id, 1)
					flyItem(tile, item.Id, 1)
				end)
				if item.Price == 0 then
					button.Icon = "Gift"
					button.Text = Locale.T("Shop.Free")
				end
			end
			card({
				Order = order,
				ItemId = item.Id,
				Equipped = equipped,
				Badge = if owned and not equipped then "Bag" else nil,
				Name = Locale.N(item),
				NameColor = if item.Currency == "Pearls" then Theme.Pearl else nil,
				Chips = statChips(item),
				Button = button,
			})
		end
	end
end

local function consumableCards(data)
	local order = 0
	for _, item in ItemData.List do
		if ItemData.isConsumable(item) and ItemData.isSoldInShop(item) then
			order += 1
			local have = data.Inventory[item.Id] or 0
			local quantity = quantities[item.Id] or 1
			local total = item.Price * quantity
			card({
				Order = order,
				ItemId = item.Id,
				Count = if have > 0 then have else nil,
				Name = Locale.N(item),
				NameColor = if item.Currency == "Pearls" then Theme.Pearl else nil,
				Chips = statChips(item),
				Quantity = quantity,
				OnQuantity = function(value)
					quantities[item.Id] = value
					ShopController:Refresh()
				end,
				Button = priceButton(
					item.Currency,
					total,
					canAfford(data, item.Currency, total),
					function(tile)
						Net.fireServer("Buy", item.Id, quantity)
						flyItem(tile, item.Id, quantity)
					end
				),
			})
		end
	end
	-- Mồi nền không bán: thẻ chỉ đường tới Bàn Chế Tạo
	order += 1
	card({
		Order = order,
		ItemId = "GroundBait_1",
		Name = Locale.T("Common.TypeGroundBait"),
		Badge = "Craft",
		Chips = { { Icon = "Lock", Text = Locale.T("Shop.CraftOnly"), Color = Theme.Warn } },
		Button = {
			Icon = "Craft",
			Text = Locale.T("Help.Craft"),
			Color = Theme.MenuColors.Craft,
			OnClick = function()
				ctx.TeleportController:OpenAt("Craft", "GroundBait")
			end,
		},
	})
end

local function sellCards(data)
	local derived = ctx.StateController:Derived()
	local sellMultiplier = derived and derived.SellMultiplier or 1
	local fishes = table.clone(data.FishBag)
	local prices = {}
	local total = 0
	for _, fish in fishes do
		local species = FishData.ById[fish.Species]
		prices[fish] = species and Formulas.fishPrice(species, fish.Weight, sellMultiplier) or 0
		if not (species and species.Boss) then
			total += prices[fish] -- "Bán cả giỏ" không bán cá Boss Thế Giới
		end
	end
	table.sort(fishes, function(a, b)
		return prices[a] > prices[b]
	end)

	-- Bán cả giỏ
	card({
		Order = -10,
		Tile = badgeTile("Fish"),
		Name = Locale.T("Shop.BasketShort", #fishes, bagCapacity()),
		NameColor = Theme.Accent,
		Stroke = Theme.Accent,
		Chips = {
			{ Icon = "Coin", Text = Util.formatNumber(total), Color = Theme.Coin },
			{ Icon = "CHA", Text = string.format("x%.2f", sellMultiplier) },
		},
		Button = {
			Icon = "Sell",
			Text = Locale.T("Shop.SellEverything"),
			Color = Theme.Good,
			Enabled = #fishes > 0,
			OnClick = function(tile)
				Net.fireServer("SellFish", "ALL")
				flyCoins(tile, total)
			end,
		},
	})

	-- Đồ linh tinh (giày rách...)
	local junkOrder = -9
	for _, item in ItemData.List do
		local have = data.Inventory[item.Id] or 0
		if item.SellPrice and have > 0 then
			junkOrder += 1
			local value = math.floor(item.SellPrice * have * sellMultiplier)
			card({
				Order = junkOrder,
				ItemId = item.Id,
				Count = have,
				Name = Locale.N(item),
				NameColor = Theme.SubText,
				Button = {
					Icon = "Coin",
					Text = Util.formatNumber(value),
					Color = Theme.Good,
					OnClick = function(tile)
						Net.fireServer("SellItem", item.Id, "ALL")
						flyCoins(tile, value)
					end,
				},
			})
		end
	end

	for index, fish in fishes do
		local species = FishData.ById[fish.Species]
		local rarity = Rarities[fish.Tier] or Rarities[1]
		local value = prices[fish]
		card({
			Order = index,
			Tile = function(props)
				return fishTile(fish.Tier, props)
			end,
			Name = species and Locale.N(species) or "?",
			NameColor = rarity.Color,
			Chips = {
				{ Text = Util.formatWeight(fish.Weight, Locale.Current) },
				{ Text = Locale.T("Common.LevelShort", fish.Level) },
			},
			Button = {
				Icon = "Coin",
				Text = Util.formatNumber(value),
				Color = Theme.Good,
				OnClick = function(tile)
					Net.fireServer("SellFish", fish.Uid)
					flyCoins(tile, value)
				end,
			},
		})
	end
end

local function essenceCards(data)
	local essenceCost = Formulas.essenceCost(data.EssenceCount)
	local totals = ctx.StateController.State.Totals or {}
	local essenceCap = Config.EssenceMaxPerStat * Config.EssenceAmount
	for index, stat in Config.StatOrder do
		local info = Config.StatInfo[stat]
		local essence = data.Essence[stat] or 0
		local maxed = essence >= essenceCap
		local affordable = canAfford(data, "Pearls", essenceCost)
		card({
			Order = index,
			Tile = badgeTile(stat),
			Name = Locale.N(info),
			Badge = if maxed then "Check" else nil,
			Chips = {
				{ Icon = stat, Text = Util.formatNumber(totals[stat] or 0) },
				{ Icon = "Up", Text = "+" .. Config.EssenceAmount, Color = Theme.Pearl },
			},
			Bar = {
				Fraction = essence / essenceCap,
				Text = essence .. " / " .. essenceCap,
				Color = Theme.Pearl,
			},
			Button = if maxed
				then { Icon = "Check", Text = Locale.T("Shop.MaxedOut"), Enabled = false }
				else {
					Icon = "Pearl",
					Text = Util.formatNumber(essenceCost),
					TextColor = if affordable then nil else Theme.Bad,
					Color = PEARL_COLOR,
					Enabled = affordable,
					OnClick = function()
						Net.fireServer("BuyEssence", stat)
					end,
				},
		})
	end
end

local function skillCards(data)
	for index, skill in SkillData.List do
		local level = data.SkillLevels[skill.Id] or 1
		local locked = data.Level < skill.UnlockLevel
		local maxed = level >= Config.SkillMaxLevel
		local button
		if locked then
			button =
				{ Icon = "Lock", Text = Locale.T("Common.LevelShort", skill.UnlockLevel), Enabled = false }
		elseif maxed then
			button = { Icon = "Check", Text = Locale.T("Shop.MaxedOut"), Enabled = false }
		else
			local cost = Formulas.skillUpgradeCost(skill.Id, level)
			local affordable = canAfford(data, "Coins", cost)
			button = {
				Icon = "Up",
				Text = Util.formatNumber(cost),
				TextColor = if affordable then nil else Theme.Bad,
				Color = Theme.Good,
				Enabled = affordable,
				OnClick = function()
					Net.fireServer("UpgradeSkill", skill.Id)
				end,
			}
		end
		local bonus = math.floor((Formulas.skillLevelMultiplier(level) - 1) * 100 + 0.5)
		card({
			Order = index,
			Tile = badgeTile("Skill", if locked then Theme.ButtonDisabled else nil),
			Name = Locale.N(skill),
			NameColor = if locked then Theme.SubText else nil,
			Badge = if locked then "Lock" elseif maxed then "Check" else nil,
			Chips = {
				{ Text = tostring(index), Color = Theme.Accent },
				{ Icon = "Up", Text = "+" .. bonus .. "%" },
			},
			Bar = {
				Fraction = level / Config.SkillMaxLevel,
				Text = Locale.T("Shop.LevelOf", level, Config.SkillMaxLevel),
				Color = Theme.XP,
			},
			Button = button,
		})
	end
end

local function ownedButton()
	return { Icon = "Check", Text = Locale.T("Shop.Owned"), Enabled = false }
end

-- Game Pass: biểu tượng + chip quyền lợi
local PASS_LOOK = {
	VIP = function(pass)
		return "Trophy", { Icon = "Coin", Text = "+" .. math.floor(pass.SellBonus * 100 + 0.5) .. "%" }
	end,
	BigBag = function(pass)
		return "Bag",
			{
				Icon = "Fish",
				Text = Config.FishBagCapacity .. "➜" .. Config.FishBagCapacity * pass.BagMultiplier,
			}
	end,
	DoubleXP = function(pass)
		return "Up", { Icon = "Up", Text = "×" .. pass.XpMultiplier .. " XP" }
	end,
	LuckyCharm = function(pass)
		return "LUK", { Icon = "LUK", Text = "+" .. pass.LuckBonus }
	end,
}

local function passId(key)
	return if key == "VIP" then Config.Premium.VipGamePassId else Config.GamePasses[key].Id or 0
end

local function robuxButton(onClick)
	return { Icon = "Robux", Text = Locale.T("Shop.BuyShort"), Color = ROBUX_COLOR, OnClick = onClick }
end

local function robuxCards()
	local order = 0
	for _, product in Config.DeveloperProducts do
		if product.ProductId ~= 0 then
			order += 1
			card({
				Order = order,
				Tile = badgeTile("Pearl"),
				Name = Locale.N(product),
				NameColor = Theme.Pearl,
				Chips = {
					{ Icon = "Pearl", Text = "+" .. Util.formatNumber(product.Pearls), Color = Theme.Pearl },
				},
				Button = robuxButton(function()
					MarketplaceService:PromptProductPurchase(Players.LocalPlayer, product.ProductId)
				end),
			})
		end
	end
	if order == 0 then
		order += 1
		card({
			Order = order,
			Tile = badgeTile("Pearl", Theme.ButtonDisabled),
			Name = Locale.T("Shop.PearlPacks"),
			Badge = "Lock",
			Chips = { { Icon = "Clock", Text = Locale.T("Shop.Soon") } },
			Button = { Icon = "Lock", Text = Locale.T("Shop.Soon"), Enabled = false },
		})
	end

	-- Premium: tăng số buổi tập luyện mỗi ngày
	local state = ctx.StateController.State
	local data = state and state.Data
	local chips = {
		{
			Icon = "Training",
			Text = Locale.T("Shop.PerDay", Config.Training.DailyPremium),
			Color = Theme.Good,
		},
	}
	if state and state.Premium then
		local remaining = (data and data.MonthlyPassUntil or 0) - workspace:GetServerTimeNow()
		if remaining > 0 then
			table.insert(
				chips,
				{ Icon = "Clock", Text = Locale.T("Shop.DaysLeft", math.ceil(remaining / 86400)) }
			)
		end
	end
	card({
		Order = 20,
		Tile = badgeTile("Star"),
		Name = Locale.T("Shop.Premium"),
		NameColor = Theme.Accent,
		Badge = if state and state.Premium then "Check" else nil,
		Stroke = Theme.Accent,
		Chips = chips,
		Button = {
			Icon = if state and state.Premium then "Check" else "Training",
			Text = Locale.T("Shop.PerDay", Config.Training.DailyFree)
				.. " ➜ "
				.. Config.Training.DailyPremium,
			Enabled = false,
		},
	})
	if Config.Premium.MonthlyPassProductId ~= 0 then
		card({
			Order = 21,
			Tile = badgeTile("Clock", Theme.Accent),
			Name = Locale.F(Config.Premium, "MonthlyPassName"),
			NameColor = Theme.Accent,
			Chips = {
				{
					Icon = "Star",
					Text = Locale.T("Shop.DaysPlus", Config.Premium.MonthlyPassDays),
					Color = Theme.Accent,
				},
			},
			Button = robuxButton(function()
				MarketplaceService:PromptProductPurchase(
					Players.LocalPlayer,
					Config.Premium.MonthlyPassProductId
				)
			end),
		})
	end
	-- Gói Khởi Đầu: mỗi người 1 lần
	local starter = Config.StarterPack
	if starter.ProductId ~= 0 then
		local bought = data and data.StarterPackBought
		card({
			Order = 10,
			Tile = badgeTile("Gift", Theme.Accent),
			Name = Locale.N(starter),
			NameColor = Theme.Accent,
			Stroke = if bought then nil else Theme.Accent,
			Badge = if bought then "Check" else nil,
			Chips = {
				{ Icon = "Coin", Text = Util.formatNumber(starter.Coins) },
				{ Icon = "Pearl", Text = "+" .. starter.Pearls, Color = Theme.Pearl },
				{ Icon = "Clock", Text = Locale.T("Shop.StarterPackOnce") },
			},
			Button = if bought
				then ownedButton()
				else robuxButton(function()
					MarketplaceService:PromptProductPurchase(Players.LocalPlayer, starter.ProductId)
				end),
		})
	end

	-- Game Pass (VIP, Túi Cá Lớn, Kinh Nghiệm ×2, Bùa May Mắn)
	local owned = state and state.GamePasses or {}
	for index, key in Config.GamePassOrder do
		local id = passId(key)
		if id ~= 0 then
			local pass = Config.GamePasses[key]
			local icon, perk = PASS_LOOK[key](pass)
			card({
				Order = 30 + index,
				Tile = badgeTile(icon, Theme.Accent),
				Name = Locale.N(pass),
				NameColor = if key == "VIP" then pass.NameColor else Theme.Accent,
				Badge = if owned[key] then "Check" else nil,
				Chips = { { Icon = perk.Icon, Text = perk.Text, Color = Theme.Good } },
				Button = if owned[key]
					then ownedButton()
					else robuxButton(function()
						MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, id)
					end),
			})
		end
	end
end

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
	repairCard(data)
	local tab = tabs.Current
	if tab == "Rod" then
		gearCards(data, { "Rod" })
	elseif tab == "Hook" then
		gearCards(data, { "Hook" })
	elseif tab == "Gear" then
		gearCards(data, { "Armor", "Charm" })
	elseif tab == "Consumables" then
		consumableCards(data)
	elseif tab == "Sell" then
		sellCards(data)
	elseif tab == "Essence" then
		essenceCards(data)
	elseif tab == "Skills" then
		skillCards(data)
	elseif tab == "Robux" then
		robuxCards()
	end
	grid.CanvasPosition = scroll
end

function ShopController:Refresh()
	render()
end

function ShopController:Open(tabName)
	window:Open()
	tabs:Select(tabName or tabs.Current)
end

function ShopController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Shop.WindowTitle", WINDOW_W, WINDOW_H, {
		Icon = "Shop",
		HeaderColor = Theme.Header:Lerp(Theme.MenuColors.Shop, 0.35),
	})
	tabs = UIKit.tabs(window.Content, TAB_ENTRIES, function()
		grid.CanvasPosition = Vector2.zero
		render()
		window:Stagger(grid)
	end, { Vertical = true, Width = TAB_W, Height = 54 })
	grid = UIKit.create("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(TAB_W + 12, 0),
		Size = UDim2.new(1, -(TAB_W + 12), 1, 0),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Accent,
		Parent = window.Content,
	})
	UIKit.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(CARD_W, CARD_H),
		CellPadding = UDim2.fromOffset(10, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		Parent = grid,
	})
	UIKit.padding(grid, 4, 6, 12, 8)
end

-- Nhãn [VIP] có màu trước tên trong khung chat (server đặt attribute "VIP" cho người có Game Pass)
local function setupVipChatTag()
	local color = Config.GamePasses.VIP.NameColor:ToHex()
	TextChatService.OnIncomingMessage = function(message)
		local source = message.TextSource
		local speaker = source and Players:GetPlayerByUserId(source.UserId)
		if not speaker or speaker:GetAttribute("VIP") ~= true then
			return nil
		end
		local properties = Instance.new("TextChatMessageProperties")
		properties.PrefixText = string.format(
			'<font color="#%s">[%s]</font> %s',
			color,
			Config.GamePasses.VIP.Tag,
			message.PrefixText
		)
		return properties
	end
end

function ShopController:Start()
	setupVipChatTag()
	ctx.StateController.Changed:Connect(render)
	Locale.Changed:Connect(render)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("Interaction") == "Shop" then
			self:Open()
		end
	end)
end

return ShopController
