-- HelpController: bảng "cách lấy" khi hết mồi nền / mồi câu (ít chữ, nhiều hình).
--   ctx.HelpController:Show("GroundBait" | "Bait")
-- Hiện công thức bằng ô vật phẩm:  [Phân x2] + [Lúa mì x2]  ➜  [Mồi nền x2]
-- Dưới mỗi nguyên liệu có nút 📍 dịch chuyển tới nơi lấy; nút lớn "Chế tạo" (tới Bàn Chế Tạo và mở luôn),
-- nút "Mua" nếu cửa hàng có bán. Server báo "NeedGroundBait" / "NeedBait" thì FishingController gọi Show.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local CraftData = require(Shared.CraftData)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Rarities = require(Shared.Rarities)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Icons = require(UI.Icons)
local ItemIcons = require(UI.ItemIcons)
local ItemInfo = require(UI.ItemInfo)

local HelpController = {}

local ctx
local window
local body
local current -- "GroundBait" | "Bait"

local KINDS = {
	GroundBait = {
		Recipe = "GroundBait_1",
		Icon = "GroundBait",
		Title = "Help.TitleGroundBait",
		Hint = "Help.HintGroundBait",
	},
	Bait = { Recipe = "Bait_1", Icon = "Bait", Title = "Help.TitleBait", Hint = "Help.HintBait" },
}

-- Nơi lấy một nguyên liệu: (điểm đến, tham số) hoặc nil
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

local function tileColumn(parent, order, itemId, amount, withSource)
	local column = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(120, 200),
		LayoutOrder = order,
		Parent = parent,
	})
	local tile = ItemIcons.tile(itemId, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(104, 104),
		Count = amount,
		Parent = column,
	})
	ItemInfo.bind(tile, itemId)
	local item = ItemData.ById[itemId]
	local name = UIKit.label({
		Text = item and Locale.N(item) or itemId,
		Font = Theme.FontBold,
		TextSize = 16,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 108),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = column,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 16, Parent = name })
	local have = ctx.StateController:ItemCount(itemId)
	UIKit.label({
		Text = Locale.T("Help.Have", Util.formatNumber(have)),
		TextSize = 15,
		TextColor3 = if have >= amount then Theme.Good else Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 130),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = column,
	})
	if withSource then
		local destination, arg = sourceOf(itemId)
		if destination then
			local _, goIcon, caption = UIKit.iconButton("Pin", {
				Caption = Locale.T("Help.Get"),
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 1),
				Size = UDim2.fromOffset(104, 46),
				BackgroundColor3 = Theme.Accent,
				Parent = column,
			}, function()
				window:Close()
				ctx.TeleportController:Go(destination, arg)
			end)
			-- Nút ngang: biểu tượng bên trái, chữ bên phải
			goIcon.Position = UDim2.new(0, 22, 0.5, 0)
			goIcon.Size = UDim2.fromOffset(32, 32)
			caption.AnchorPoint = Vector2.new(0, 0.5)
			caption.Position = UDim2.new(0, 42, 0.5, 0)
			caption.Size = UDim2.new(1, -48, 0, 26)
			caption.TextColor3 = Theme.Dark
		end
	end
	return column
end

local function symbol(parent, order, text)
	local label = UIKit.label({
		Text = text,
		Font = Theme.FontBlack,
		TextSize = 44,
		TextColor3 = Theme.Accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(44, 104),
		LayoutOrder = order,
		Parent = parent,
	})
	UIKit.textStroke(label, 2.5)
end

local function render()
	if not window or not window:IsOpen() or not current then
		return
	end
	local kind = KINDS[current]
	local recipe = CraftData.ById[kind.Recipe]
	window:SetTitle(kind.Title)
	window:SetIcon(kind.Icon)
	UIKit.clear(body)

	UIKit.label({
		TextKey = kind.Hint,
		TextSize = 18,
		TextWrapped = true,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 1,
		Parent = body,
	})

	-- Công thức: nguyên liệu + nguyên liệu -> thành phẩm
	local recipeRow = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 200),
		LayoutOrder = 2,
		Parent = body,
	})
	UIKit.list(recipeRow, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center)
	local order = 0
	for index, input in recipe.Inputs do
		if index > 1 then
			order += 1
			symbol(recipeRow, order, "+")
		end
		order += 1
		tileColumn(recipeRow, order, input.ItemId, input.Count, true)
	end
	order += 1
	symbol(recipeRow, order, "➜")
	order += 1
	tileColumn(recipeRow, order, recipe.Output.ItemId, recipe.Output.Count, false)

	-- Nút lớn: Chế tạo / Mua
	local actions = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 64),
		LayoutOrder = 3,
		Parent = body,
	})
	UIKit.list(
		actions,
		Enum.FillDirection.Horizontal,
		16,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	)
	local function bigButton(orderIndex, iconName, key, color, onClick)
		local button = UIKit.button({
			Text = "",
			Size = UDim2.fromOffset(220, 60),
			BackgroundColor3 = color,
			LayoutOrder = orderIndex,
			Parent = actions,
		}, onClick)
		Icons.make(iconName, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 14, 0.5, 0),
			Size = UDim2.fromOffset(40, 40),
			Parent = button,
		})
		local label = UIKit.label({
			TextKey = key,
			Font = Theme.FontBlack,
			TextSize = 22,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(56, 0),
			Size = UDim2.new(1, -66, 1, 0),
			Parent = button,
		})
		UIKit.textStroke(label, 2)
		return button
	end
	bigButton(1, "Craft", "Help.Craft", Theme.MenuColors.Craft, function()
		window:Close()
		ctx.TeleportController:OpenAt("Craft", current)
	end)
	local output = ItemData.ById[recipe.Output.ItemId]
	if output and ItemData.isSoldInShop(output) then
		bigButton(2, "Shop", "Help.Buy", Theme.MenuColors.Shop, function()
			window:Close()
			ctx.TeleportController:OpenAt("Shop", "Consumables")
		end)
	end
	-- Màu độ hiếm của thành phẩm làm điểm nhấn tiêu đề
	local rarity = output and output.Tier and Rarities[output.Tier]
	window.Header.BackgroundColor3 = if rarity then Theme.Header:Lerp(rarity.Color, 0.25) else Theme.Header
end

-- kind: "GroundBait" | "Bait"
function HelpController:Show(kind)
	if not KINDS[kind] then
		return
	end
	if window:IsOpen() and current == kind then
		return
	end
	current = kind
	window:Open()
	render()
	window:Stagger(body)
end

function HelpController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Help.TitleGroundBait", 640, 440, { Icon = "GroundBait" })
	body = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = window.Content,
	})
	UIKit.list(body, Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Center)
end

function HelpController:Start()
	ctx.StateController.Changed:Connect(render)
	Locale.Changed:Connect(render)
end

return HelpController
