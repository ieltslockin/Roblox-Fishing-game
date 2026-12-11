-- Tất cả vật phẩm trong game.
-- Currency = "Coins" (xu - tiền mềm, tăng sức mạnh nhẹ) hoặc "Pearls" (ngọc trai - tiền cứng, tăng mạnh).
-- Price = nil nghĩa là KHÔNG bán ở cửa hàng (chỉ chế tạo / thu thập).
-- Stats: chỉ số cộng thêm khi trang bị (STR, VIT, DEF, AGI, LUK, INT).
--
-- Bốn dòng đồ câu, mỗi dòng 10 cấp:
--   Cần câu (Rod)      : công khi giao tranh, may mắn, tốc độ kéo
--   Móc câu (Hook)     : giữ cá chắc hơn — cá có độ hiếm cao hơn cấp móc sẽ giãy rất mạnh
--   Mồi câu (Bait)     : gắn lên cần, tăng may mắn & tốc độ cá cắn
--   Mồi nền (GroundBait): rải xuống tạo BỌT NƯỚC; chỉ câu được cá trong bọt nước.
--                         Cấp mồi nền = độ hiếm cao nhất của cá kéo tới.
-- Nguyên liệu (Material) 1-10: mổ cá độ hiếm N được Nguyên liệu cấp N.

local ItemData = {}

ItemData.Slots = { "Rod", "Hook", "Armor", "Charm" }
ItemData.SlotNames = { Rod = "Cần câu", Hook = "Móc câu", Armor = "Áo giáp", Charm = "Bùa" }
ItemData.TypeNames = {
	Rod = "Cần câu",
	Hook = "Móc câu",
	Armor = "Áo giáp",
	Charm = "Bùa",
	Bait = "Mồi câu",
	GroundBait = "Mồi nền",
	Potion = "Bình máu",
	Material = "Nguyên liệu",
	Gathered = "Nguyên liệu thô",
	Junk = "Rác",
}
ItemData.MaxTier = 10

local list = {}
local function add(item)
	table.insert(list, item)
end

-- ===== Cần câu 1-10 =====
local ROD_NAMES = { "Cần Tre", "Cần Trúc Già", "Cần Sợi Thủy Tinh", "Cần Carbon", "Cần Hợp Kim", "Cần Titan", "Cần San Hô Đỏ", "Cần Ngọc Trai", "Cần Thủy Thần", "Cần Long Vương" }
local ROD_PRICES = { 0, 400, 2500, 12000, 50000, 200000, 750000, 400, 1600, 5000 }
local ROD_ATK = { 5, 14, 28, 50, 80, 120, 175, 250, 340, 460 }
local ROD_LUCK = { 0, 3, 7, 12, 18, 26, 36, 50, 70, 100 }
for tier = 1, 10 do
	add({
		Id = "Rod_" .. tier,
		Name = ROD_NAMES[tier],
		Type = "Rod",
		Tier = tier,
		Currency = if tier >= 8 then "Pearls" else "Coins",
		Price = ROD_PRICES[tier],
		ATK = ROD_ATK[tier],
		ReelPower = 1 + (tier - 1) * 0.08,
		TensionResist = (tier - 1) * 0.025,
		RepairCost = math.floor(if tier >= 8 then 20000 * (tier - 7) else ROD_PRICES[tier] * 0.1),
		Stats = { LUK = ROD_LUCK[tier] },
		Desc = if tier == 1 then "Cần câu khởi đầu. Sửa miễn phí." else string.format("Cần câu cấp %d.", tier),
	})
end

-- ===== Móc câu 1-10 =====
local HOOK_NAMES = { "Móc Sắt Gỉ", "Móc Sắt", "Móc Đồng", "Móc Thép", "Móc Thép Không Gỉ", "Móc Bạc", "Móc Vàng", "Móc Ngọc Bích", "Móc Kim Cương", "Móc Thần Hải" }
local HOOK_PRICES = { 0, 250, 1500, 8000, 35000, 140000, 500000, 300, 1200, 4000 }
for tier = 1, 10 do
	add({
		Id = "Hook_" .. tier,
		Name = HOOK_NAMES[tier],
		Type = "Hook",
		Tier = tier,
		Currency = if tier >= 8 then "Pearls" else "Coins",
		Price = HOOK_PRICES[tier],
		TensionResist = (tier - 1) * 0.03,
		Stats = { AGI = (tier - 1) * 2 },
		Desc = string.format("Giữ chắc cá tới độ hiếm %d. Cá hiếm hơn sẽ giãy rất mạnh.", tier),
	})
end

-- ===== Mồi câu 1-10 (mua bằng xu hoặc chế tạo) =====
local BAIT_NAMES = { "Giun Đất", "Dế Mèn", "Tôm Tươi", "Mực Ống", "Cá Mồi Bạc", "Cua Biển", "Sò Huyết", "Bạch Tuộc Con", "Mồi Ngọc Trai", "Mồi Hoàng Kim" }
local BAIT_PRICES = { 2, 6, 15, 35, 80, 180, 400, 900, 2000, 4500 }
local BAIT_LUCK = { 2, 5, 9, 14, 20, 28, 38, 50, 65, 85 }
for tier = 1, 10 do
	add({
		Id = "Bait_" .. tier,
		Name = BAIT_NAMES[tier],
		Type = "Bait",
		Tier = tier,
		Currency = "Coins",
		Price = BAIT_PRICES[tier],
		Luck = BAIT_LUCK[tier],
		BiteSpeed = tier * 0.02,
		Desc = string.format("+%d may mắn, cá cắn nhanh hơn %d%%.", BAIT_LUCK[tier], tier * 2),
	})
end

-- ===== Mồi nền 1-10 (chỉ chế tạo) =====
local GROUND_NAMES = { "Mồi Nền Phân Lúa", "Mồi Nền Cá Vụn", "Mồi Nền Tôm Khô", "Mồi Nền Cá Xay", "Mồi Nền Rong Biển", "Mồi Nền Vảy Bạc", "Mồi Nền San Hô", "Mồi Nền Huyết Cổ", "Mồi Nền Thánh Thủy", "Mồi Nền Vĩnh Hằng" }
local GROUND_LUCK = { 0, 3, 6, 10, 15, 21, 28, 36, 45, 55 }
for tier = 1, 10 do
	add({
		Id = "GroundBait_" .. tier,
		Name = GROUND_NAMES[tier],
		Type = "GroundBait",
		Tier = tier,
		MaxFishTier = tier,
		Luck = GROUND_LUCK[tier],
		BiteSpeed = 0.25 + tier * 0.03,
		Desc = string.format("Tạo bọt nước thu hút cá tới độ hiếm %d. +%d may mắn.", tier, GROUND_LUCK[tier]),
	})
end

-- ===== Nguyên liệu 1-10 (mổ cá) =====
local MATERIAL_NAMES = { "Vảy Cá Thường", "Vây Cá Lục", "Xương Cá Lam", "Mang Cá Ngọc", "Bong Bóng Cá Tím", "Gan Cá Cam", "Răng Cá Đỏ", "Vảy Vàng Cổ", "Ngọc Tâm Cá Thần", "Linh Hồn Biển Cả" }
for tier = 1, 10 do
	add({
		Id = "Material_" .. tier,
		Name = MATERIAL_NAMES[tier],
		Type = "Material",
		Tier = tier,
		Desc = string.format("Mổ cá độ hiếm %d để có. Dùng chế tạo mồi nền cấp %d và mồi câu.", tier, math.min(10, tier + 1)),
	})
end

-- ===== Nguyên liệu thô & rác =====
add({ Id = "Waste", Name = "Phân Thải", Type = "Gathered", Desc = "Thu ở nhà xí. Trộn với lúa mì thành mồi nền cấp 1." })
add({ Id = "Wheat", Name = "Lúa Mì", Type = "Gathered", Desc = "Gặt ở cánh đồng. Dùng cho mọi công thức mồi nền." })
add({ Id = "Junk_Shoe", Name = "Giày Rách", Type = "Junk", Currency = "Coins", SellPrice = 1, Desc = "Câu không có bọt nước thì chỉ được thứ này." })

-- ===== Áo giáp & bùa =====
add({ Id = "Armor_1", Name = "Áo Ngư Dân", Type = "Armor", Currency = "Coins", Price = 0, HP = 0, Stats = { DEF = 2 }, Desc = "Áo vải đơn giản." })
add({ Id = "Armor_2", Name = "Áo Da Cá Mập", Type = "Armor", Currency = "Coins", Price = 8000, HP = 80, Stats = { DEF = 10, VIT = 5 }, Desc = "Chống được vài cú táp." })
add({ Id = "Armor_3", Name = "Giáp San Hô", Type = "Armor", Currency = "Coins", Price = 150000, HP = 300, Stats = { DEF = 30, VIT = 15 }, Desc = "Giáp cứng như rạn san hô." })
add({ Id = "Armor_4", Name = "Giáp Vảy Rồng", Type = "Armor", Currency = "Pearls", Price = 1500, HP = 1200, Stats = { DEF = 90, VIT = 50 }, Desc = "Gần như bất khả xâm phạm." })
add({ Id = "Charm_1", Name = "Bùa Vỏ Ốc", Type = "Charm", Currency = "Coins", Price = 5000, Stats = { LUK = 6 }, Desc = "Mang lại chút may mắn." })
add({ Id = "Charm_2", Name = "Bùa Mỏ Neo", Type = "Charm", Currency = "Coins", Price = 90000, Stats = { STR = 15, AGI = 10 }, Desc = "Vững như mỏ neo." })
add({ Id = "Charm_3", Name = "Bùa Ngọc Bích", Type = "Charm", Currency = "Pearls", Price = 800, Stats = { STR = 20, VIT = 20, DEF = 20, AGI = 20, LUK = 20, INT = 20 }, Desc = "+20 mọi chỉ số." })
add({ Id = "Charm_4", Name = "Bùa Sao Biển Thần", Type = "Charm", Currency = "Pearls", Price = 2500, Stats = { LUK = 80, INT = 50, AGI = 30 }, Desc = "Biển cả ưu ái người mang bùa." })

-- ===== Bình máu =====
add({ Id = "Potion_Small", Name = "Bình Máu Nhỏ", Type = "Potion", Currency = "Coins", Price = 25, HealPercent = 0.25, Desc = "Hồi 25% máu tối đa." })
add({ Id = "Potion_Large", Name = "Bình Máu Lớn", Type = "Potion", Currency = "Coins", Price = 300, HealPercent = 0.6, Desc = "Hồi 60% máu tối đa." })

ItemData.List = list
ItemData.ById = {}
ItemData.ByType = {}

for index, item in list do
	assert(ItemData.ById[item.Id] == nil, "Trùng Id vật phẩm: " .. item.Id)
	item.Order = index
	ItemData.ById[item.Id] = item
	ItemData.ByType[item.Type] = ItemData.ByType[item.Type] or {}
	table.insert(ItemData.ByType[item.Type], item)
end

function ItemData.isGear(item)
	return item.Type == "Rod" or item.Type == "Hook" or item.Type == "Armor" or item.Type == "Charm"
end

function ItemData.isConsumable(item)
	return item.Type == "Bait" or item.Type == "GroundBait" or item.Type == "Potion"
end

function ItemData.isSoldInShop(item)
	return item.Price ~= nil
end

function ItemData.materialFor(tier)
	return "Material_" .. tier
end

return ItemData
