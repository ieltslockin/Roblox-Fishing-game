-- ItemInfo: ẤN VÀ GIỮ (hoặc chuột phải) vào một vật phẩm để hiện bảng thông tin của nó.
--
--   ItemInfo.bind(guiObject, itemIdOrGetter)  -- gắn cho nút / ô vật phẩm; itemIdOrGetter: "Rod_3" hoặc function() return id end
--   ItemInfo.show(itemId)                     -- mở bảng ngay
--   ItemInfo.consumed(guiObject)              -- true nếu lần bấm vừa rồi là ấn giữ (để handler Activated tự viết bỏ qua)
--
-- Ấn giữ 0.4 giây (chuột trái hoặc ngón tay), không kéo đi quá 12 px (kéo = cuộn danh sách, không tính).
-- Sau khi bảng hiện, cú nhả tay KHÔNG kích hoạt nút (nút tạo bằng UIKit.button được chặn tự động qua
-- attribute "Disabled"; handler tự viết thì kiểm tra ItemInfo.consumed).
-- Bảng: ảnh to, độ hiếm / cấp, chỉ số cộng thêm khi đeo, thông số riêng theo loại, giá, số đang có, mô tả ngắn.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Rarities = require(Shared.Rarities)
local Util = require(Shared.Util)

local UIKit = require(script.Parent.UIKit)
local Theme = require(script.Parent.Theme)
local Icons = require(script.Parent.Icons)
local ItemIcons = require(script.Parent.ItemIcons)

local ItemInfo = {}

local HOLD_TIME = 0.4
local MOVE_TOLERANCE = 12

local window
local consumedAt = setmetatable({}, { __mode = "k" }) -- [guiObject] = os.clock() lúc ấn giữ

local function stateController()
	local controllers = script.Parent.Parent:FindFirstChild("Controllers")
	local module = controllers and controllers:FindFirstChild("StateController")
	if not module then
		return nil
	end
	local ok, result = pcall(require, module)
	return ok and result or nil
end

local function root()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local screen = playerGui:WaitForChild("FishingGameUI")
	return screen:WaitForChild("Root")
end

-- ===== Nội dung bảng =====
local function statLine(list, order, iconName, valueText, caption, color)
	local row = UIKit.create("Frame", {
		Name = "Line" .. order,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 34),
		Parent = list,
	})
	Icons.badge(iconName, {
		Position = UDim2.fromOffset(0, 1),
		Size = UDim2.fromOffset(32, 32),
		Parent = row,
	})
	UIKit.label({
		Text = valueText,
		Font = Theme.FontBold,
		TextSize = 22,
		TextColor3 = color or Theme.Text,
		Position = UDim2.fromOffset(40, 0),
		Size = UDim2.new(0, 96, 1, 0),
		Parent = row,
	})
	if caption and caption ~= "" then
		UIKit.label({
			Text = caption,
			TextSize = 15,
			TextColor3 = Theme.SubText,
			Position = UDim2.fromOffset(136, 0),
			Size = UDim2.new(1, -136, 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
	end
end

local function percent(value)
	return string.format("%d%%", math.floor(value * 100 + 0.5))
end

local function rarityName(tier)
	local rarity = Rarities[math.clamp(tier or 1, 1, #Rarities)]
	return Locale.N(rarity), rarity.Color
end

local function fill(item)
	local content = window.Content
	UIKit.clear(content)
	local color = ItemIcons.tierColor(item.Id)
	window:SetTitle(Locale.N(item))
	window.Title.TextColor3 = color

	-- Cột trái: ảnh to + độ hiếm / cấp + giá + số đang có
	local state = stateController()
	local data = state and state:Data()
	local owned = data and data.Inventory and data.Inventory[item.Id] or 0
	local equipped = data and data.Equipped and data.Equipped[item.Type] == item.Id
	ItemIcons.tile(item.Id, {
		Size = UDim2.fromOffset(132, 132),
		Equipped = equipped,
		Parent = content,
	})
	local tierText = Locale.T("Common.Type" .. item.Type)
	if item.Tier then
		local name = rarityName(item.Tier)
		tierText = tierText .. " · " .. name
	end
	UIKit.label({
		Text = tierText,
		Font = Theme.FontBold,
		TextSize = 15,
		TextColor3 = color,
		TextWrapped = true,
		Position = UDim2.fromOffset(0, 138),
		Size = UDim2.fromOffset(132, 38),
		Parent = content,
	})
	local footer = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 178),
		Size = UDim2.fromOffset(132, 70),
		Parent = content,
	})
	UIKit.list(footer, Enum.FillDirection.Vertical, 4)
	local function chip(iconName, text, order, textColor)
		local row = UIKit.create("Frame", {
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 30),
			Parent = footer,
		})
		Icons.make(
			iconName,
			{ Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(0, 2), Parent = row }
		)
		UIKit.label({
			Text = text,
			Font = Theme.FontBold,
			TextSize = 18,
			TextColor3 = textColor or Theme.Text,
			Position = UDim2.fromOffset(32, 0),
			Size = UDim2.new(1, -32, 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
	end
	if item.Price and item.Price > 0 then
		chip(
			if item.Currency == "Pearls" then "Pearl" else "Coin",
			Util.formatNumber(item.Price),
			1,
			if item.Currency == "Pearls" then Theme.Pearl else Theme.Coin
		)
	elseif item.Type == "GroundBait" or item.Quality and item.Quality > 1 then
		chip("Craft", Locale.T("Common.ItemCraftOnly"), 1, Theme.SubText)
	end
	if equipped then
		chip("Check", Locale.T("Common.ItemEquipped"), 2, Theme.Good)
	elseif owned > 0 then
		chip("Bag", "x" .. Util.formatNumber(owned), 2)
	end

	-- Cột phải: chỉ số + thông số + mô tả
	local right = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(148, 0),
		Size = UDim2.new(1, -148, 1, 0),
		Parent = content,
	})
	local list = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -64),
		Parent = right,
	})
	UIKit.list(list, Enum.FillDirection.Vertical, 4)
	local order = 0
	local function add(iconName, valueText, caption, textColor)
		order += 1
		statLine(list, order, iconName, valueText, caption, textColor)
	end

	-- Chỉ số cộng thêm khi đeo (trang bị)
	if item.Stats then
		for _, stat in Config.StatOrder do
			local value = item.Stats[stat]
			if value and value ~= 0 then
				add(stat, "+" .. value, Locale.N(Config.StatInfo[stat]), Theme.Good)
			end
		end
	end
	if item.Type == "Rod" then
		add("Sword", tostring(item.ATK or 0), "ATK")
		add("Fish", string.format("x%.2f", item.ReelPower or 1), "")
	elseif item.Type == "Hook" then
		local name, rarityColor = rarityName(item.Tier)
		add("Fish", "≤ " .. name, "", rarityColor)
	elseif item.Type == "Armor" then
		if (item.HP or 0) > 0 then
			add("Heart", "+" .. item.HP, "HP")
		end
		add("Shield", "+" .. (item.Defense or 0), "DEF")
	elseif item.Type == "Bait" then
		add("LUK", "+" .. (item.Luck or 0), Locale.N(Config.StatInfo.LUK))
		add("Clock", "-" .. percent(item.BiteSpeed or 0), "")
	elseif item.Type == "GroundBait" then
		local name, rarityColor = rarityName(item.MaxFishTier)
		add("Fish", "≤ " .. name, "", rarityColor)
		if (item.Luck or 0) > 0 then
			add("LUK", "+" .. item.Luck, Locale.N(Config.StatInfo.LUK))
		end
		add("Clock", Locale.T("Common.Seconds", item.Duration or Config.Fishing.GroundBaitDuration), "")
	elseif item.Type == "Potion" then
		add("Heart", "+" .. percent(item.HealPercent or 0), "HP")
	elseif item.Type == "Material" then
		local name, rarityColor = rarityName(item.Tier)
		add("Knife", name, "", rarityColor)
	end
	if order == 0 then
		add("Info", "—", "")
	end

	UIKit.label({
		Text = Locale.D(item),
		TextSize = 15,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 60),
		Parent = right,
	})
end

function ItemInfo.show(itemId)
	local item = typeof(itemId) == "string" and ItemData.ById[itemId]
	if not item then
		return
	end
	if not window then
		window = UIKit.window(root(), "", 520, 320, { Popup = true })
		window.Frame.Name = "ItemInfo"
	end
	fill(item)
	window:Open()
end

function ItemInfo.consumed(guiObject)
	local at = consumedAt[guiObject]
	if at and os.clock() - at < 0.6 then
		consumedAt[guiObject] = nil
		return true
	end
	return false
end

-- Chặn cú nhả tay ngay sau khi ấn giữ (nút UIKit.button bỏ qua khi có attribute "Disabled")
local function suppressRelease(guiObject, input)
	consumedAt[guiObject] = os.clock()
	local previous = guiObject:GetAttribute("Disabled")
	guiObject:SetAttribute("Disabled", true)
	task.spawn(function()
		-- Chờ tới khi nhả chuột / nhấc ngón tay (tối đa 5 giây), rồi mở lại nút
		local waited = 0
		while waited < 5 and input.UserInputState ~= Enum.UserInputState.End do
			waited += task.wait(0.05)
		end
		task.wait(0.15)
		consumedAt[guiObject] = os.clock()
		if guiObject:GetAttribute("Disabled") == true then
			guiObject:SetAttribute("Disabled", previous)
		end
	end)
end

local function pointerPosition(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		return Vector2.new(input.Position.X, input.Position.Y)
	end
	return UserInputService:GetMouseLocation()
end

function ItemInfo.bind(guiObject, itemIdOrGetter)
	local function resolve()
		if type(itemIdOrGetter) == "function" then
			return itemIdOrGetter()
		end
		return itemIdOrGetter
	end
	local pressing
	guiObject.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			ItemInfo.show(resolve())
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local token = {}
		pressing = { Token = token, Input = input, Start = pointerPosition(input) }
		task.delay(HOLD_TIME, function()
			local current = pressing
			if not current or current.Token ~= token then
				return
			end
			pressing = nil
			local stillDown = input.UserInputState ~= Enum.UserInputState.End
			if not stillDown or (pointerPosition(input) - current.Start).Magnitude > MOVE_TOLERANCE then
				return
			end
			suppressRelease(guiObject, input)
			ItemInfo.show(resolve())
		end)
	end)
	guiObject.InputEnded:Connect(function(input)
		if
			pressing and (input == pressing.Input or input.UserInputType == Enum.UserInputType.MouseButton1)
		then
			pressing = nil
		end
	end)
end

return ItemInfo
