-- MarketController: cửa sổ Chợ Ngọc (chợ người chơi, MarketService). Mở từ nút Chợ trên HUD hoặc quầy chợ (phím F).
-- Cùng kiểu cửa sổ tiệm Ông Tư: cột tab biểu tượng bên trái, lưới thẻ lớn bên phải (ShopController.card).
--   Mua: lọc theo loại / bậc / giá, phân trang (server lọc trên chỉ mục MemoryStore)
--   Bán: chọn đồ trong túi -> bảng nhỏ nhập số lượng + giá, xem thuế
--   Tin của tôi: đang bán / hết hạn (nhận lại) + lịch sử
-- Nút "Nạp ngọc" mở tab Robux của ShopController.
--   MarketController:Open(tab?)  -- tab: Buy | Sell | Mine

local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local MarketRules = require(Shared.MarketRules)
local Net = require(Shared.Net)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Icons = require(UI.Icons)
local ItemIcons = require(UI.ItemIcons)

local MarketController = {}

local ctx
local window, tabs, bar, grid, pearlLabel
local sellWindow
local results = nil -- trang tin gần nhất server gửi { Items, Page, Pages, Total }
local filter = { Type = nil, Tier = nil, Min = nil, Max = nil, Page = 1, Sort = "PriceAsc" }
local confirming = nil -- id tin đang chờ bấm lần 2 để mua

local TAB_ENTRIES = {
	{ Id = "Buy", Key = "Market.TabBuy", Icon = "Pearl" },
	{ Id = "Sell", Key = "Market.TabSell", Icon = "Sell" },
	{ Id = "Mine", Key = "Market.TabMine", Icon = "Bag" },
}
local TYPES = { "Rod", "Hook", "Armor", "Charm", "Bait", "GroundBait", "Potion", "Material" }
local TYPE_ICONS = { Material = "Knife" }
local SORTS = { "PriceAsc", "PriceDesc", "New" }
local SORT_KEYS = { PriceAsc = "Market.SortCheap", PriceDesc = "Market.SortDear", New = "Market.SortNew" }

local WINDOW_W, WINDOW_H = 940, 600
local TAB_W = 156
local BAR_H = 52
local PEARL_COLOR = Color3.fromRGB(120, 80, 190)
local ROBUX_COLOR = Color3.fromRGB(40, 160, 90)

local function pearls(n)
	return Util.formatNumber(n)
end

local function timeLeft(seconds)
	seconds = math.max(0, seconds)
	if seconds >= 3600 then
		return Locale.T("Market.Hours", math.floor(seconds / 3600))
	end
	return Locale.T("Market.Minutes", math.ceil(seconds / 60))
end

local function card(spec)
	spec.Parent = grid
	return ctx.ShopController.card(spec)
end

local function emptyNote(key)
	local label = UIKit.label({
		Text = Locale.T(key),
		Font = Theme.FontBold,
		TextSize = 22,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(ctx.ShopController.CardSize.X * 3, 60),
		Parent = grid,
	})
	return label
end

-- Nút nhỏ trên thanh công cụ (biểu tượng + chữ ngắn)
local function barButton(order, iconName, text, color, onClick, width)
	local button = UIKit.button({
		Text = "",
		Size = UDim2.fromOffset(width or 120, 44),
		BackgroundColor3 = color or Theme.PanelLight,
		LayoutOrder = order,
		Parent = bar,
	}, onClick)
	if iconName then
		Icons.make(iconName, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 6, 0.5, 0),
			Size = UDim2.fromOffset(30, 30),
			Parent = button,
		})
	end
	local label = UIKit.label({
		Text = text,
		Font = Theme.FontBlack,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(if iconName then 38 else 6, 0),
		Size = UDim2.new(1, if iconName then -44 else -12, 1, 0),
		Parent = button,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 18, Parent = label })
	UIKit.textStroke(label, 1.5)
	return button
end

local function numberBox(order, placeholder, value, width, onChanged)
	local box = UIKit.create("TextBox", {
		Text = if value then tostring(value) else "",
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.SubText,
		Font = Theme.FontBold,
		TextSize = 20,
		TextColor3 = Theme.Text,
		BackgroundColor3 = Theme.PanelDark,
		ClearTextOnFocus = false,
		Size = UDim2.fromOffset(width or 90, 44),
		LayoutOrder = order,
		Parent = bar,
	})
	UIKit.corner(box, 12)
	UIKit.stroke(box, Theme.Stroke, 2, 0.3)
	box.FocusLost:Connect(function()
		local number = tonumber(box.Text)
		onChanged(if number then math.max(0, math.floor(number)) else nil)
	end)
	return box
end

local function cycle(list, current)
	local index = table.find(list, current)
	if index == nil then
		return list[1]
	end
	return list[index + 1]
end

local function requestBrowse()
	Net.fireServer("MarketBrowse", filter.Type, filter.Tier, filter.Min, filter.Max, filter.Page, filter.Sort)
end

-- ===== Các tab =====
local render

local function buyBar()
	local typeName = Locale.T(if filter.Type then "Market.Type" .. filter.Type else "Market.FilterAll")
	local typeIcon = if filter.Type then TYPE_ICONS[filter.Type] or filter.Type else "Bag"
	barButton(1, typeIcon, typeName, nil, function()
		filter.Type = cycle(TYPES, filter.Type)
		filter.Page = 1
		requestBrowse()
		render()
	end, 130)
	barButton(
		2,
		"Star",
		if filter.Tier then Locale.T("Market.FilterTier", filter.Tier) else Locale.T("Market.AnyTier"),
		nil,
		function()
			filter.Tier = if (filter.Tier or 0) >= ItemData.MaxTier then nil else (filter.Tier or 0) + 1
			filter.Page = 1
			requestBrowse()
			render()
		end,
		110
	)
	barButton(3, "Up", Locale.T(SORT_KEYS[filter.Sort]), nil, function()
		filter.Sort = cycle(SORTS, filter.Sort) or SORTS[1]
		filter.Page = 1
		requestBrowse()
		render()
	end, 120)
	numberBox(4, Locale.T("Market.PriceMin"), filter.Min, 76, function(value)
		filter.Min, filter.Page = value, 1
		requestBrowse()
	end)
	numberBox(5, Locale.T("Market.PriceMax"), filter.Max, 76, function(value)
		filter.Max, filter.Page = value, 1
		requestBrowse()
	end)
	local page, pages = results and results.Page or 1, results and results.Pages or 1
	local prev = barButton(6, "Left", "", nil, function()
		filter.Page = math.max(1, page - 1)
		requestBrowse()
	end, 44)
	UIKit.setEnabled(prev, page > 1, Theme.PanelLight)
	local label = UIKit.label({
		Text = Locale.T("Market.Page", page, pages),
		Font = Theme.FontBlack,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(60, 44),
		LayoutOrder = 7,
		Parent = bar,
	})
	UIKit.textStroke(label, 1.5)
	local nextButton = barButton(8, "Right", "", nil, function()
		filter.Page = math.min(pages, page + 1)
		requestBrowse()
	end, 44)
	UIKit.setEnabled(nextButton, page < pages, Theme.PanelLight)
end

local function buyCards(data)
	if not results then
		emptyNote("Market.Loading")
		return
	end
	if results.Unavailable then
		emptyNote("Market.Unavailable")
		return
	end
	if #results.Items == 0 then
		emptyNote("Market.Empty")
		return
	end
	local mine = data.Market and data.Market.Listings or {}
	for index, entry in results.Items do
		local item = ItemData.ById[entry.ItemId]
		if item then
			local own = mine[entry.Id] ~= nil
			local affordable = (data.Pearls or 0) >= entry.Price
			local chips = { { Icon = "Character", Text = entry.SellerName or "?", Color = Theme.SubText } }
			if entry.Count > 1 then
				table.insert(chips, {
					Text = Locale.T("Market.PerUnit", pearls(math.ceil(entry.Price / entry.Count))),
					Color = Theme.Pearl,
				})
			end
			local isConfirming = confirming == entry.Id
			card({
				Order = index,
				ItemId = entry.ItemId,
				Count = entry.Count,
				Name = Locale.N(item),
				Stroke = if own then Theme.Accent else nil,
				Chips = chips,
				Button = if own
					then { Icon = "Check", Text = Locale.T("Market.Mine"), Enabled = false }
					else {
						Icon = "Pearl",
						Text = if isConfirming then Locale.T("Market.Confirm") else pearls(entry.Price),
						TextColor = if affordable then nil else Theme.Bad,
						Color = if isConfirming then Theme.Good else PEARL_COLOR,
						Enabled = affordable,
						OnClick = function()
							if confirming == entry.Id then
								confirming = nil
								Net.fireServer("MarketBuy", entry.Id, entry.Price)
								task.delay(1.5, requestBrowse)
							else
								confirming = entry.Id
								task.delay(3, function()
									if confirming == entry.Id then
										confirming = nil
										render()
									end
								end)
							end
							render()
						end,
					},
			})
		end
	end
end

-- Bảng nhỏ đăng bán một món
local function openSell(itemId)
	local data = ctx.StateController:Data()
	local item = ItemData.ById[itemId]
	if not data or not item then
		return
	end
	local maxCount = MarketRules.sellableCount(data, itemId)
	if maxCount <= 0 then
		return
	end
	local state = { Count = 1, Price = math.max(Config.Market.MinPrice, 10) }
	local content = sellWindow.Content
	UIKit.clear(content)
	UIKit.list(content, Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center)

	ItemIcons.tile(itemId, { Size = UDim2.fromOffset(96, 96), LayoutOrder = 1, Parent = content })
	UIKit.label({
		Text = Locale.N(item),
		Font = Theme.FontBlack,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 2,
		Parent = content,
	})

	local function row(order)
		local frame = UIKit.create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 46),
			LayoutOrder = order,
			Parent = content,
		})
		UIKit.list(
			frame,
			Enum.FillDirection.Horizontal,
			8,
			Enum.HorizontalAlignment.Center,
			Enum.VerticalAlignment.Center
		)
		return frame
	end

	local feeLabel, getLabel, countBox, priceBox
	local function refresh()
		local tax = MarketRules.tax(state.Price)
		countBox.Text = tostring(state.Count)
		priceBox.Text = tostring(state.Price)
		feeLabel.Text = Locale.T("Market.Fee", math.floor(Config.Market.TaxRate * 100 + 0.5), pearls(tax))
		getLabel.Text = Locale.T("Market.YouGet", pearls(MarketRules.payout(state.Price)))
	end
	local function small(parent, order, text, onClick)
		return UIKit.button({
			Text = text,
			Font = Theme.FontBlack,
			TextSize = 20,
			Size = UDim2.fromOffset(52, 44),
			BackgroundColor3 = Theme.PanelLight,
			LayoutOrder = order,
			Parent = parent,
		}, onClick)
	end
	local function box(parent, order, onChanged)
		local input = UIKit.create("TextBox", {
			Font = Theme.FontBlack,
			TextSize = 22,
			TextColor3 = Theme.Text,
			BackgroundColor3 = Theme.PanelDark,
			ClearTextOnFocus = false,
			Size = UDim2.fromOffset(110, 44),
			LayoutOrder = order,
			Parent = parent,
		})
		UIKit.corner(input, 12)
		UIKit.stroke(input, Theme.Stroke, 2, 0.3)
		input.FocusLost:Connect(function()
			onChanged(tonumber(input.Text))
			refresh()
		end)
		return input
	end

	local counts = row(3)
	Icons.make("Bag", { Size = UDim2.fromOffset(32, 32), LayoutOrder = 0, Parent = counts })
	small(counts, 1, "-", function()
		state.Count = math.max(1, state.Count - 1)
		refresh()
	end)
	countBox = box(counts, 2, function(value)
		state.Count = math.clamp(math.floor(value or state.Count), 1, maxCount)
	end)
	small(counts, 3, "+", function()
		state.Count = math.min(maxCount, state.Count + 1)
		refresh()
	end)
	small(counts, 4, "↑", function()
		state.Count = maxCount
		refresh()
	end)

	local prices = row(4)
	Icons.make("Pearl", { Size = UDim2.fromOffset(32, 32), LayoutOrder = 0, Parent = prices })
	small(prices, 1, "-", function()
		state.Price =
			math.max(Config.Market.MinPrice, state.Price - math.max(1, math.floor(state.Price / 10)))
		refresh()
	end)
	priceBox = box(prices, 2, function(value)
		state.Price =
			math.clamp(math.floor(value or state.Price), Config.Market.MinPrice, Config.Market.MaxPrice)
	end)
	small(prices, 3, "+", function()
		state.Price =
			math.min(Config.Market.MaxPrice, state.Price + math.max(1, math.floor(state.Price / 10)))
		refresh()
	end)

	feeLabel = UIKit.label({
		Font = Theme.FontBold,
		TextSize = 18,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = 5,
		Parent = content,
	})
	getLabel = UIKit.label({
		Font = Theme.FontBlack,
		TextSize = 22,
		TextColor3 = Theme.Pearl,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 6,
		Parent = content,
	})
	local post = UIKit.button({
		Text = "",
		Size = UDim2.fromOffset(240, 54),
		BackgroundColor3 = Theme.Good,
		LayoutOrder = 7,
		Parent = content,
	}, function()
		Net.fireServer("MarketPost", itemId, state.Count, state.Price)
		sellWindow:Close()
	end)
	Icons.make("Sell", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(34, 34),
		Parent = post,
	})
	local postLabel = UIKit.label({
		Text = Locale.T("Market.Post"),
		Font = Theme.FontBlack,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = post,
	})
	UIKit.textStroke(postLabel, 2)
	refresh()
	sellWindow:Open()
end

local function slotsLabel(data)
	local label = UIKit.label({
		Text = Locale.T("Market.Slots", MarketRules.activeCount(data), Config.Market.MaxListings),
		Font = Theme.FontBlack,
		TextSize = 20,
		Size = UDim2.fromOffset(170, 44),
		LayoutOrder = 1,
		Parent = bar,
	})
	UIKit.textStroke(label, 1.5)
end

local function sellCards(data)
	slotsLabel(data)
	UIKit.label({
		Text = Locale.T("Market.PickItem"),
		Font = Theme.FontBold,
		TextSize = 18,
		TextColor3 = Theme.SubText,
		Size = UDim2.fromOffset(360, 44),
		LayoutOrder = 2,
		Parent = bar,
	})
	local ids = {}
	for itemId in data.Inventory or {} do
		if ItemData.ById[itemId] and MarketRules.sellableCount(data, itemId) > 0 then
			table.insert(ids, itemId)
		end
	end
	table.sort(ids, function(a, b)
		return ItemData.ById[a].Order < ItemData.ById[b].Order
	end)
	if #ids == 0 then
		emptyNote("Market.NothingToSell")
		return
	end
	local full = MarketRules.activeCount(data) >= Config.Market.MaxListings
	for index, itemId in ids do
		local item = ItemData.ById[itemId]
		card({
			Order = index,
			ItemId = itemId,
			Count = data.Inventory[itemId],
			Name = Locale.N(item),
			Chips = ctx.ShopController.statChips(item),
			Button = {
				Icon = "Sell",
				Text = Locale.T("Market.TabSell"),
				Color = Theme.Good,
				Enabled = not full,
				OnClick = function()
					openSell(itemId)
				end,
			},
		})
	end
end

local HISTORY_KEYS = {
	Sold = "Market.HistSold",
	Bought = "Market.HistBought",
	Expired = "Market.HistExpired",
	Cancelled = "Market.HistCancelled",
}

local function mineCards(data)
	slotsLabel(data)
	barButton(2, "Clock", Locale.T("Market.Refresh"), nil, function()
		Net.fireServer("MarketClaim", "ALL")
	end, 150)
	local market = data.Market or { Listings = {}, History = {} }
	local entries = {}
	for _, entry in market.Listings do
		table.insert(entries, entry)
	end
	table.sort(entries, function(a, b)
		return (a.Created or 0) > (b.Created or 0)
	end)
	local order = 0
	local now = workspace:GetServerTimeNow()
	for _, entry in entries do
		local item = ItemData.ById[entry.ItemId]
		if item then
			order += 1
			local expired = entry.Expires <= now
			local pending = entry.State == "Pending"
			card({
				Order = order,
				ItemId = entry.ItemId,
				Count = entry.Count,
				Name = Locale.N(item),
				Stroke = if expired then Theme.Warn else Theme.Accent,
				Chips = {
					{ Icon = "Pearl", Text = pearls(entry.Price), Color = Theme.Pearl },
					{
						Icon = "Clock",
						Text = if pending
							then Locale.T("Market.Pending")
							elseif expired then Locale.T("Market.Expired")
							else timeLeft(entry.Expires - now),
						Color = if expired then Theme.Warn else Theme.SubText,
					},
				},
				Button = if expired
					then {
						Icon = "Down",
						Text = Locale.T("Market.Claim"),
						Color = Theme.Good,
						OnClick = function()
							Net.fireServer("MarketClaim", entry.Id)
						end,
					}
					else {
						Icon = "Close",
						Text = Locale.T("Market.Cancel"),
						Color = Theme.Bad,
						Enabled = not pending,
						OnClick = function()
							Net.fireServer("MarketCancel", entry.Id)
						end,
					},
			})
		end
	end
	for _, entry in market.History or {} do
		local item = ItemData.ById[entry.ItemId]
		if item then
			order += 1
			local gain = entry.Kind == "Sold"
			card({
				Order = order,
				ItemId = entry.ItemId,
				Count = entry.Count,
				Name = Locale.N(item),
				Chips = {
					{
						Icon = "Pearl",
						Text = if entry.Pearls
							then (if gain then "+" else "-") .. pearls(entry.Pearls)
							else pearls(entry.Price or 0),
						Color = if gain then Theme.Good elseif entry.Pearls then Theme.Bad else Theme.SubText,
					},
				},
				Button = {
					Icon = "Check",
					Text = Locale.T(HISTORY_KEYS[entry.Kind] or "Market.History"),
					Enabled = false,
				},
			})
		end
	end
	if order == 0 then
		emptyNote("Market.Empty")
	end
end

render = function()
	if not window or not window:IsOpen() then
		return
	end
	local data = ctx.StateController:Data()
	if not data then
		return
	end
	pearlLabel.Text = pearls(data.Pearls or 0)
	local scroll = grid.CanvasPosition
	UIKit.clear(grid)
	for _, child in bar:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	if tabs.Current == "Buy" then
		buyBar()
		buyCards(data)
	elseif tabs.Current == "Sell" then
		sellCards(data)
	else
		mineCards(data)
	end
	grid.CanvasPosition = scroll
end

-- Mở thẳng bảng đăng bán một món (vd. từ túi đồ)
function MarketController:OpenSell(itemId)
	openSell(itemId)
end

function MarketController:Open(tabName)
	window:Open()
	tabs:Select(tabName or tabs.Current)
end

function MarketController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Market.Title", WINDOW_W, WINDOW_H, {
		Icon = "Pearl",
		HeaderColor = Theme.Header:Lerp(PEARL_COLOR, 0.45),
	})
	sellWindow = UIKit.window(ctx.Gui, "Market.TabSell", 440, 470, { Popup = true, Icon = "Sell" })
	tabs = UIKit.tabs(window.Content, TAB_ENTRIES, function(id)
		grid.CanvasPosition = Vector2.zero
		confirming = nil
		if id == "Buy" then
			requestBrowse()
		elseif id == "Mine" then
			Net.fireServer("MarketClaim", "ALL")
		end
		render()
		window:Stagger(grid)
	end, { Vertical = true, Width = TAB_W, Height = 54 })

	-- Cột trái phía dưới: số ngọc đang có + nút Nạp ngọc (mở tab Robux của tiệm)
	local wallet = UIKit.create("Frame", {
		Name = "Wallet",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(TAB_W, 110),
		Parent = window.Content,
	})
	Icons.make(
		"Pearl",
		{ Position = UDim2.fromOffset(4, 6), Size = UDim2.fromOffset(34, 34), Parent = wallet }
	)
	pearlLabel = UIKit.label({
		Font = Theme.FontBlack,
		TextSize = 24,
		TextColor3 = Theme.Pearl,
		Position = UDim2.fromOffset(44, 6),
		Size = UDim2.new(1, -44, 0, 34),
		Parent = wallet,
	})
	UIKit.textStroke(pearlLabel, 1.5)
	local topUp = UIKit.button({
		Text = "",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundColor3 = ROBUX_COLOR,
		Parent = wallet,
	}, function()
		ctx.ShopController:Open("Robux")
	end)
	Icons.make("Robux", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(34, 34),
		Parent = topUp,
	})
	local topUpLabel = UIKit.label({
		TextKey = "Market.TopUp",
		Font = Theme.FontBlack,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(46, 0),
		Size = UDim2.new(1, -52, 1, 0),
		Parent = topUp,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 20, Parent = topUpLabel })
	UIKit.textStroke(topUpLabel, 2)

	local right = TAB_W + 12
	bar = UIKit.create("Frame", {
		Name = "Bar",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(right, 0),
		Size = UDim2.new(1, -right, 0, BAR_H),
		Parent = window.Content,
	})
	UIKit.list(
		bar,
		Enum.FillDirection.Horizontal,
		8,
		Enum.HorizontalAlignment.Left,
		Enum.VerticalAlignment.Center
	)
	grid = UIKit.create("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(right, BAR_H + 6),
		Size = UDim2.new(1, -right, 1, -(BAR_H + 6)),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Accent,
		Parent = window.Content,
	})
	local size = ctx.ShopController.CardSize
	UIKit.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(size.X, size.Y),
		CellPadding = UDim2.fromOffset(10, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		Parent = grid,
	})
	UIKit.padding(grid, 4, 6, 12, 8)
end

function MarketController:Start()
	ctx.StateController.Changed:Connect(render)
	Locale.Changed:Connect(render)
	Net.onClientEvent("Market", function(event, payload)
		if event == "Browse" and type(payload) == "table" then
			results = payload
			filter.Page = payload.Page or filter.Page
			render()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("Interaction") == "Market" then
			self:Open()
		end
	end)
end

return MarketController
