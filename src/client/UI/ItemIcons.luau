-- ItemIcons: ảnh 2D riêng cho TỪNG vật phẩm (cần 1–10, móc 1–10, mồi, mồi nền, nguyên liệu, giáp, bùa, bình máu, ...).
--
-- Tất cả nằm trong MỘT ảnh atlas: ui-assets/items_atlas.png (8 x 8 ô, mỗi ô 128 px), thứ tự ô = ItemIcons.Names.
-- Tải ảnh lên Roblox một lần rồi dán ID vào ItemIcons.AtlasId (xem docs/UI_ICONS.md).
-- Chưa có ID thì dùng biểu tượng theo loại (Icons) / emoji nên game vẫn chạy.
-- Hàng chất lượng cao (Bait_3_Q2, GroundBait_5_Q3, ...) dùng chung ảnh với hàng thường, thêm sao ★ ở góc.
--
-- Dùng:
--   ItemIcons.make(itemId, props)  -> ảnh vật phẩm (ImageLabel / nhãn emoji), kèm sao chất lượng
--   ItemIcons.tile(itemId, props)  -> ô vuông bo góc, nền + viền theo độ hiếm (cấp), ảnh ở giữa;
--                                     props.Count = số lượng (hiện "x12" ở góc), props.Equipped = dấu ✔
--   ItemIcons.tierColor(itemId)    -> màu theo cấp / độ hiếm của vật phẩm
-- Ấn giữ để xem thông tin: xem UI/ItemInfo.luau.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ItemData = require(Shared.ItemData)
local Rarities = require(Shared.Rarities)

local Icons = require(script.Parent.Icons)

local ItemIcons = {}

ItemIcons.AtlasId = 0 -- rbxassetid của ui-assets/items_atlas.png sau khi tải lên Roblox
ItemIcons.CellSize = 128
ItemIcons.Columns = 8

-- THỨ TỰ = thứ tự ô trong atlas. Vật phẩm mới thêm vào CUỐI rồi tạo lại atlas.
ItemIcons.Names = {}
for _, prefix in { "Rod_", "Hook_", "Bait_", "GroundBait_", "Material_" } do
	for tier = 1, 10 do
		table.insert(ItemIcons.Names, prefix .. tier)
	end
end
for _, id in
	{
		"Armor_1",
		"Armor_2",
		"Armor_3",
		"Armor_4",
		"Charm_1",
		"Charm_2",
		"Charm_3",
		"Charm_4",
		"Potion_Small",
		"Potion_Large",
		"Waste",
		"Wheat",
		"Junk_Shoe",
	}
do
	table.insert(ItemIcons.Names, id)
end

ItemIcons.Index = {}
for index, id in ItemIcons.Names do
	ItemIcons.Index[id] = index
end

-- Biểu tượng thay thế theo loại (khi chưa có atlas vật phẩm)
local TYPE_ICON = {
	Rod = "Rod",
	Hook = "Hook",
	Bait = "Bait",
	GroundBait = "GroundBait",
	Material = "Scale",
	Armor = "Armor",
	Charm = "Charm",
	Potion = "Potion",
}
local ID_ICON = { Waste = "Waste", Wheat = "Wheat" }
local ID_EMOJI = { Junk_Shoe = "👟" }

local NEUTRAL = Color3.fromRGB(150, 160, 175)

function ItemIcons.baseId(itemId)
	local item = ItemData.ById[itemId]
	return item and (item.BaseId or item.Id) or itemId
end

function ItemIcons.quality(itemId)
	local item = ItemData.ById[itemId]
	return item and item.Quality or 1
end

function ItemIcons.tierColor(itemId)
	local item = ItemData.ById[itemId]
	local rarity = item and item.Tier and Rarities[item.Tier]
	return rarity and rarity.Color or NEUTRAL
end

function ItemIcons.rect(itemId)
	local index = ItemIcons.Index[ItemIcons.baseId(itemId)]
	if not index then
		return nil
	end
	local column = (index - 1) % ItemIcons.Columns
	local row = (index - 1) // ItemIcons.Columns
	return Vector2.new(column * ItemIcons.CellSize, row * ItemIcons.CellSize),
		Vector2.new(ItemIcons.CellSize, ItemIcons.CellSize)
end

local function setProps(instance, props)
	for key, value in props do
		if key ~= "Parent" and key ~= "Count" and key ~= "Equipped" and key ~= "Color" then
			instance[key] = value
		end
	end
	if props.Parent then
		instance.Parent = props.Parent
	end
end

local function addStars(parent, quality)
	if quality <= 1 then
		return
	end
	local info = ItemData.Qualities[quality]
	local stars = Instance.new("TextLabel")
	stars.Name = "Stars"
	stars.BackgroundTransparency = 1
	stars.AnchorPoint = Vector2.new(1, 0)
	stars.Position = UDim2.fromScale(1, 0)
	stars.Size = UDim2.fromScale(0.55, 0.3)
	stars.Font = Enum.Font.GothamBlack
	stars.TextScaled = true
	stars.Text = string.rep("★", quality - 1)
	stars.TextColor3 = info and info.Color or Color3.new(1, 1, 1)
	stars.TextXAlignment = Enum.TextXAlignment.Right
	stars.ZIndex = parent.ZIndex + 1
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = Color3.fromRGB(20, 25, 35)
	stroke.Parent = stars
	stars.Parent = parent
end

-- Ảnh vật phẩm (không nền)
function ItemIcons.make(itemId, props)
	props = props or {}
	local item = ItemData.ById[itemId]
	local label
	local offset, size = ItemIcons.rect(itemId)
	if ItemIcons.AtlasId ~= 0 and offset then
		label = Instance.new("ImageLabel")
		label.BackgroundTransparency = 1
		label.ScaleType = Enum.ScaleType.Fit
		label.Image = "rbxassetid://" .. ItemIcons.AtlasId
		label.ImageRectOffset = offset
		label.ImageRectSize = size
	elseif item and ID_EMOJI[item.Id] then
		label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.Text = ID_EMOJI[item.Id]
	else
		local iconName = item and (ID_ICON[ItemIcons.baseId(itemId)] or TYPE_ICON[item.Type]) or "Info"
		label = Icons.make(iconName)
		-- Ảnh thay thế: số cấp nhỏ ở góc để phân biệt cần 1 với cần 7
		if item and item.Tier then
			local tier = Instance.new("TextLabel")
			tier.Name = "Tier"
			tier.BackgroundTransparency = 1
			tier.AnchorPoint = Vector2.new(0, 1)
			tier.Position = UDim2.fromScale(0, 1)
			tier.Size = UDim2.fromScale(0.45, 0.35)
			tier.Font = Enum.Font.GothamBlack
			tier.TextScaled = true
			tier.Text = tostring(item.Tier)
			tier.TextColor3 = ItemIcons.tierColor(itemId)
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 1.5
			stroke.Color = Color3.fromRGB(20, 25, 35)
			stroke.Parent = tier
			tier.Parent = label
		end
	end
	label.Name = "ItemImage"
	label.Size = UDim2.fromOffset(48, 48)
	label:SetAttribute("ItemId", itemId)
	addStars(label, ItemIcons.quality(itemId))
	setProps(label, props)
	return label
end

-- Ô vật phẩm: nền tối pha màu độ hiếm, viền màu độ hiếm, ảnh ở giữa
function ItemIcons.tile(itemId, props)
	props = props or {}
	local color = props.Color or ItemIcons.tierColor(itemId)
	local frame = Instance.new("Frame")
	frame.Name = "ItemTile"
	frame.Size = UDim2.fromOffset(72, 72)
	frame.BackgroundColor3 = Color3.fromRGB(18, 28, 44):Lerp(color, 0.28)
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.18, 0)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 2.5
	stroke.Parent = frame
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(165, 165, 165))
	gradient.Parent = frame
	ItemIcons.make(itemId, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.8),
		Parent = frame,
	})
	if props.Count and props.Count ~= 1 then
		local count = Instance.new("TextLabel")
		count.Name = "Count"
		count.BackgroundTransparency = 1
		count.AnchorPoint = Vector2.new(1, 1)
		count.Position = UDim2.new(1, -4, 1, -2)
		count.Size = UDim2.fromScale(0.7, 0.3)
		count.Font = Enum.Font.GothamBlack
		count.TextScaled = true
		count.TextXAlignment = Enum.TextXAlignment.Right
		count.TextColor3 = Color3.new(1, 1, 1)
		count.Text = "x" .. tostring(props.Count)
		local countStroke = Instance.new("UIStroke")
		countStroke.Thickness = 1.5
		countStroke.Color = Color3.fromRGB(15, 20, 30)
		countStroke.Parent = count
		count.Parent = frame
	end
	if props.Equipped then
		local check = Icons.badge("Check", {
			AnchorPoint = Vector2.new(0, 0),
			Position = UDim2.fromOffset(-6, -6),
			Size = UDim2.fromScale(0.36, 0.36),
			Parent = frame,
		})
		check.Name = "Equipped"
	end
	frame:SetAttribute("ItemId", itemId)
	setProps(frame, props)
	return frame
end

return ItemIcons
