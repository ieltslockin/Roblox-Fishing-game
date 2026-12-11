-- Tất cả vật phẩm trong game.
-- Currency = "Coins" (xu - tiền mềm, tăng sức mạnh nhẹ) hoặc "Pearls" (ngọc trai - tiền cứng, tăng mạnh).
-- Price = nil nghĩa là KHÔNG bán ở cửa hàng (chỉ chế tạo / thu thập).
-- Stats: chỉ số cộng thêm khi trang bị (STR, VIT, END, INT, LUK, CHA).
-- Defense (áo giáp): giảm sát thương nhận vào = Defense / (Defense + Config.Derived.ArmorScale).
--
-- Bốn dòng đồ câu, mỗi dòng 10 cấp:
--   Cần câu (Rod)      : công khi giao tranh, may mắn, tốc độ kéo
--   Móc câu (Hook)     : giữ cá chắc hơn — cá có độ hiếm cao hơn cấp móc sẽ giãy rất mạnh
--   Mồi câu (Bait)     : gắn lên cần, tăng may mắn & tốc độ cá cắn
--   Mồi nền (GroundBait): rải xuống tạo BỌT NƯỚC; chỉ câu được cá trong bọt nước.
--                         Cấp mồi nền = độ hiếm cao nhất của cá kéo tới.
-- Nguyên liệu (Material) 1-10: mổ cá độ hiếm N được Nguyên liệu cấp N.

local Config = require(script.Parent.Config)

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
local ROD_NAMES = {
	"Cần Tre",
	"Cần Trúc Già",
	"Cần Sợi Thủy Tinh",
	"Cần Carbon",
	"Cần Hợp Kim",
	"Cần Titan",
	"Cần San Hô Đỏ",
	"Cần Ngọc Trai",
	"Cần Thủy Thần",
	"Cần Long Vương",
}
local ROD_NAMES_EN = {
	"Bamboo Rod",
	"Old Cane Rod",
	"Fiberglass Rod",
	"Carbon Rod",
	"Alloy Rod",
	"Titanium Rod",
	"Red Coral Rod",
	"Pearl Rod",
	"Sea God's Rod",
	"Dragon King's Rod",
}
local ROD_PRICES = { 0, 400, 2500, 12000, 50000, 200000, 750000, 400, 1600, 5000 }
local ROD_ATK = { 5, 14, 28, 50, 80, 120, 175, 250, 340, 460 }
local ROD_LUCK = { 1, 3, 7, 12, 18, 26, 36, 50, 70, 100 }
-- Mọi trang bị đang đeo đều cộng chỉ số (kể cả đồ khởi đầu cấp 1): cần cộng Sức Mạnh + May Mắn
local ROD_STR = { 2, 4, 7, 11, 16, 22, 30, 40, 52, 66 }
for tier = 1, 10 do
	add({
		Id = "Rod_" .. tier,
		Name = ROD_NAMES[tier],
		NameEn = ROD_NAMES_EN[tier],
		Type = "Rod",
		Tier = tier,
		Currency = if tier >= 8 then "Pearls" else "Coins",
		Price = ROD_PRICES[tier],
		ATK = ROD_ATK[tier],
		ReelPower = 1 + (tier - 1) * 0.08,
		TensionResist = (tier - 1) * 0.025,
		RepairCost = math.floor(if tier >= 8 then 20000 * (tier - 7) else ROD_PRICES[tier] * 0.1),
		Stats = { STR = ROD_STR[tier], LUK = ROD_LUCK[tier] },
		Desc = if tier == 1
			then "Cần câu khởi đầu. Sửa miễn phí."
			else string.format("Cần câu cấp %d.", tier),
		DescEn = if tier == 1 then "Your starter rod. Free repairs." else string.format("Tier %d rod.", tier),
	})
end

-- ===== Móc câu 1-10 =====
local HOOK_NAMES = {
	"Móc Sắt Gỉ",
	"Móc Sắt",
	"Móc Đồng",
	"Móc Thép",
	"Móc Thép Không Gỉ",
	"Móc Bạc",
	"Móc Vàng",
	"Móc Ngọc Bích",
	"Móc Kim Cương",
	"Móc Thần Hải",
}
local HOOK_NAMES_EN = {
	"Rusty Iron Hook",
	"Iron Hook",
	"Copper Hook",
	"Steel Hook",
	"Stainless Steel Hook",
	"Silver Hook",
	"Gold Hook",
	"Jade Hook",
	"Diamond Hook",
	"Sea God's Hook",
}
local HOOK_PRICES = { 0, 250, 1500, 8000, 35000, 140000, 500000, 300, 1200, 4000 }
local HOOK_END = { 2, 4, 7, 10, 13, 16, 19, 25, 31, 38 } -- móc cộng Bền Bỉ
for tier = 1, 10 do
	add({
		Id = "Hook_" .. tier,
		Name = HOOK_NAMES[tier],
		NameEn = HOOK_NAMES_EN[tier],
		Type = "Hook",
		Tier = tier,
		Currency = if tier >= 8 then "Pearls" else "Coins",
		Price = HOOK_PRICES[tier],
		TensionResist = (tier - 1) * 0.03,
		Stats = { END = HOOK_END[tier] },
		Desc = string.format(
			"Giữ chắc cá tới độ hiếm %d. Cá hiếm hơn sẽ giãy rất mạnh.",
			tier
		),
		DescEn = string.format("Holds fish up to rarity %d. Rarer fish thrash wildly.", tier),
	})
end

-- ===== Chất lượng đồ chế tạo =====
-- Mồi câu và mồi nền chế tạo ra có thể đạt chất lượng cao hơn (May Mắn càng cao tỉ lệ càng lớn).
-- Id: "Bait_3" (Thường), "Bait_3_Q2" (Tốt), "Bait_3_Q3" (Hoàn Hảo).
ItemData.Qualities = {
	{ Name = "Thường", NameEn = "Normal", Suffix = "", Mult = 1, Color = Color3.fromRGB(220, 220, 220) },
	{ Name = "Tốt", NameEn = "Fine", Suffix = " ★", Mult = 1.3, Color = Color3.fromRGB(110, 220, 255) },
	{
		Name = "Hoàn Hảo",
		NameEn = "Perfect",
		Suffix = " ★★",
		Mult = 1.7,
		Color = Color3.fromRGB(255, 200, 60),
	},
}

local function qualityId(baseId, quality)
	return if quality <= 1 then baseId else baseId .. "_Q" .. quality
end

-- ===== Mồi câu 1-10 (mua bằng xu hoặc chế tạo) =====
local BAIT_NAMES = {
	"Giun Đất",
	"Dế Mèn",
	"Tôm Tươi",
	"Mực Ống",
	"Cá Mồi Bạc",
	"Cua Biển",
	"Sò Huyết",
	"Bạch Tuộc Con",
	"Mồi Ngọc Trai",
	"Mồi Hoàng Kim",
}
local BAIT_NAMES_EN = {
	"Earthworm",
	"Cricket",
	"Fresh Shrimp",
	"Squid",
	"Silver Baitfish",
	"Sea Crab",
	"Blood Clam",
	"Baby Octopus",
	"Pearl Bait",
	"Golden Bait",
}
local BAIT_PRICES = { 2, 6, 15, 35, 80, 180, 400, 900, 2000, 4500 }
local BAIT_LUCK = { 2, 5, 9, 14, 20, 28, 38, 50, 65, 85 }
for tier = 1, 10 do
	for quality, info in ItemData.Qualities do
		local luck = math.floor(BAIT_LUCK[tier] * info.Mult + 0.5)
		local biteSpeed = tier * 0.02 + (quality - 1) * 0.03
		add({
			Id = qualityId("Bait_" .. tier, quality),
			BaseId = "Bait_" .. tier,
			Name = BAIT_NAMES[tier] .. info.Suffix,
			NameEn = BAIT_NAMES_EN[tier] .. info.Suffix,
			Type = "Bait",
			Tier = tier,
			Quality = quality,
			Currency = "Coins",
			Price = if quality == 1 then BAIT_PRICES[tier] else nil, -- chất lượng cao chỉ có từ chế tạo
			Luck = luck,
			BiteSpeed = biteSpeed,
			Desc = string.format(
				"%s: +%d may mắn, cá cắn nhanh hơn %d%%.",
				info.Name,
				luck,
				math.floor(biteSpeed * 100 + 0.5)
			),
			DescEn = string.format(
				"%s: +%d luck, fish bite %d%% faster.",
				info.NameEn,
				luck,
				math.floor(biteSpeed * 100 + 0.5)
			),
		})
	end
end

-- ===== Mồi nền 1-10 (chỉ chế tạo) =====
local GROUND_NAMES = {
	"Mồi Nền Phân Lúa",
	"Mồi Nền Cá Vụn",
	"Mồi Nền Tôm Khô",
	"Mồi Nền Cá Xay",
	"Mồi Nền Rong Biển",
	"Mồi Nền Vảy Bạc",
	"Mồi Nền San Hô",
	"Mồi Nền Huyết Cổ",
	"Mồi Nền Thánh Thủy",
	"Mồi Nền Vĩnh Hằng",
}
local GROUND_NAMES_EN = {
	"Waste & Wheat Ground Bait",
	"Fish Scrap Ground Bait",
	"Dried Shrimp Ground Bait",
	"Minced Fish Ground Bait",
	"Seaweed Ground Bait",
	"Silver Scale Ground Bait",
	"Coral Ground Bait",
	"Ancient Blood Ground Bait",
	"Holy Water Ground Bait",
	"Eternal Ground Bait",
}
local GROUND_LUCK = { 0, 3, 6, 10, 15, 21, 28, 36, 45, 55 }
for tier = 1, 10 do
	for quality, info in ItemData.Qualities do
		local luck = math.floor(GROUND_LUCK[tier] * info.Mult + 0.5) + (quality - 1) * 2
		local duration = math.floor(Config.Fishing.GroundBaitDuration * (1 + 0.25 * (quality - 1)))
		add({
			Id = qualityId("GroundBait_" .. tier, quality),
			BaseId = "GroundBait_" .. tier,
			Name = GROUND_NAMES[tier] .. info.Suffix,
			NameEn = GROUND_NAMES_EN[tier] .. info.Suffix,
			Type = "GroundBait",
			Tier = tier,
			Quality = quality,
			MaxFishTier = tier,
			Luck = luck,
			BiteSpeed = 0.25 + tier * 0.03 + (quality - 1) * 0.03,
			Duration = duration,
			Desc = string.format(
				"%s: bọt nước %ds, kéo cá độ hiếm %d-%d. +%d may mắn.",
				info.Name,
				duration,
				math.max(1, tier - Config.Fishing.GroundBaitTierWindow),
				tier,
				luck
			),
			DescEn = string.format(
				"%s: bubbles for %ds, lures fish of rarity %d-%d. +%d luck.",
				info.NameEn,
				duration,
				math.max(1, tier - Config.Fishing.GroundBaitTierWindow),
				tier,
				luck
			),
		})
	end
end

-- ===== Nguyên liệu 1-10 (mổ cá) =====
local MATERIAL_NAMES = {
	"Vảy Cá Thường",
	"Vây Cá Lục",
	"Xương Cá Lam",
	"Mang Cá Ngọc",
	"Bong Bóng Cá Tím",
	"Gan Cá Cam",
	"Răng Cá Đỏ",
	"Vảy Vàng Cổ",
	"Ngọc Tâm Cá Thần",
	"Linh Hồn Biển Cả",
}
local MATERIAL_NAMES_EN = {
	"Common Fish Scale",
	"Green Fish Fin",
	"Blue Fish Bone",
	"Jade Fish Gill",
	"Purple Swim Bladder",
	"Orange Fish Liver",
	"Red Fish Tooth",
	"Ancient Golden Scale",
	"Heart Pearl of the Sea God",
	"Soul of the Sea",
}
for tier = 1, 10 do
	add({
		Id = "Material_" .. tier,
		Name = MATERIAL_NAMES[tier],
		NameEn = MATERIAL_NAMES_EN[tier],
		Type = "Material",
		Tier = tier,
		Desc = string.format(
			"Mổ cá độ hiếm %d để có. Dùng chế tạo mồi nền cấp %d và mồi câu.",
			tier,
			math.min(10, tier + 1)
		),
		DescEn = string.format(
			"Gut a rarity %d fish to get it. Used to craft tier %d ground bait and bait.",
			tier,
			math.min(10, tier + 1)
		),
	})
end

-- ===== Nguyên liệu thô & rác =====
add({
	Id = "Waste",
	Name = "Phân Thải",
	NameEn = "Waste",
	Type = "Gathered",
	Desc = "Thu ở nhà xí. Trộn với lúa mì thành mồi nền cấp 1.",
	DescEn = "Collected at the outhouse. Mix with wheat for tier 1 ground bait.",
})
add({
	Id = "Wheat",
	Name = "Lúa Mì",
	NameEn = "Wheat",
	Type = "Gathered",
	Desc = "Gặt ở cánh đồng. Dùng cho mọi công thức mồi nền.",
	DescEn = "Harvested in the field. Used in every ground bait recipe.",
})
add({
	Id = "Junk_Shoe",
	Name = "Giày Rách",
	NameEn = "Torn Shoe",
	Type = "Junk",
	Currency = "Coins",
	SellPrice = 1,
	Desc = "Câu không có bọt nước thì chỉ được thứ này.",
	DescEn = "Fishing outside the bubbles gets you only this.",
})

-- ===== Áo giáp & bùa =====
add({
	Id = "Armor_1",
	Name = "Áo Ngư Dân",
	NameEn = "Fisher's Shirt",
	Type = "Armor",
	Currency = "Coins",
	Price = 0,
	HP = 0,
	Defense = 2,
	Stats = { VIT = 2 },
	Desc = "Áo vải đơn giản.",
	DescEn = "A plain cloth shirt.",
})
add({
	Id = "Armor_2",
	Name = "Áo Da Cá Mập",
	NameEn = "Sharkskin Vest",
	Type = "Armor",
	Currency = "Coins",
	Price = 8000,
	HP = 80,
	Defense = 12,
	Stats = { VIT = 5 },
	Desc = "Chống được vài cú táp.",
	DescEn = "Withstands a few bites.",
})
add({
	Id = "Armor_3",
	Name = "Giáp San Hô",
	NameEn = "Coral Armor",
	Type = "Armor",
	Currency = "Coins",
	Price = 150000,
	HP = 300,
	Defense = 35,
	Stats = { VIT = 15 },
	Desc = "Giáp cứng như rạn san hô.",
	DescEn = "Hard as a coral reef.",
})
add({
	Id = "Armor_4",
	Name = "Giáp Vảy Rồng",
	NameEn = "Dragon Scale Armor",
	Type = "Armor",
	Currency = "Pearls",
	Price = 1500,
	HP = 1200,
	Defense = 100,
	Stats = { VIT = 50 },
	Desc = "Gần như bất khả xâm phạm.",
	DescEn = "Nearly impenetrable.",
})
add({
	Id = "Charm_1",
	Name = "Bùa Vỏ Ốc",
	NameEn = "Seashell Charm",
	Type = "Charm",
	Currency = "Coins",
	Price = 5000,
	Stats = { LUK = 6, CHA = 4 },
	Desc = "Mang lại chút may mắn.",
	DescEn = "Brings a little luck.",
})
add({
	Id = "Charm_2",
	Name = "Bùa Mỏ Neo",
	NameEn = "Anchor Charm",
	Type = "Charm",
	Currency = "Coins",
	Price = 90000,
	Stats = { STR = 15, END = 10 },
	Desc = "Vững như mỏ neo.",
	DescEn = "Steady as an anchor.",
})
add({
	Id = "Charm_3",
	Name = "Bùa Ngọc Bích",
	NameEn = "Jade Charm",
	Type = "Charm",
	Currency = "Pearls",
	Price = 800,
	Stats = { STR = 20, VIT = 20, END = 20, INT = 20, LUK = 20, CHA = 20 },
	Desc = "+20 mọi chỉ số.",
	DescEn = "+20 to all stats.",
})
add({
	Id = "Charm_4",
	Name = "Bùa Sao Biển Thần",
	NameEn = "Divine Starfish Charm",
	Type = "Charm",
	Currency = "Pearls",
	Price = 2500,
	Stats = { LUK = 80, INT = 50, CHA = 30 },
	Desc = "Biển cả ưu ái người mang bùa.",
	DescEn = "The sea favors whoever wears it.",
})

-- ===== Bậc 11: đồ từ BOSS THẾ GIỚI (chỉ chế tạo, không bán ở tiệm) =====
-- ItemData.MaxTier vẫn là 10 cho mọi vòng lặp cũ; bậc 11 là khối riêng, Rarities[11] đọc qua metatable.
ItemData.BossTier = 11
add({
	Id = "Material_11",
	Name = "Huyết Lân Long Vương",
	NameEn = "Leviathan Blood Scale",
	Type = "Material",
	Tier = 11,
	Desc = "Mổ Boss Thế Giới để có. Dùng chế trang bị cấp 10–11 ở Bàn Chế Tạo.",
	DescEn = "Gut the World Boss to get it. Crafts tier 10–11 gear at the Crafting Bench.",
})
add({
	Id = "Rod_11",
	Name = "Cần Huyết Long",
	NameEn = "Crimson Leviathan Rod",
	Type = "Rod",
	Tier = 11,
	ATK = 620,
	ReelPower = 1.85,
	TensionResist = 0.28,
	RepairCost = 120000,
	Stats = { STR = 85, LUK = 130 },
	Desc = "Cần câu bậc 11 rèn từ vảy Boss Thế Giới.",
	DescEn = "A tier 11 rod forged from World Boss scales.",
})
add({
	Id = "Hook_11",
	Name = "Móc Nanh Long Vương",
	NameEn = "Leviathan Fang Hook",
	Type = "Hook",
	Tier = 11,
	TensionResist = 0.34,
	Stats = { END = 48 },
	Desc = "Móc bậc 11: giữ chắc mọi loài cá.",
	DescEn = "Tier 11 hook: holds any fish.",
})
add({
	Id = "Armor_5",
	Name = "Giáp Huyết Lân",
	NameEn = "Blood Scale Armor",
	Type = "Armor",
	Tier = 11,
	HP = 2000,
	Defense = 150,
	Stats = { VIT = 75 },
	Desc = "Giáp bậc 11 ghép từ vảy Boss Thế Giới.",
	DescEn = "Tier 11 armor pieced from World Boss scales.",
})
add({
	Id = "Charm_5",
	Name = "Bùa Mắt Long Vương",
	NameEn = "Leviathan Eye Charm",
	Type = "Charm",
	Tier = 11,
	Stats = { STR = 40, VIT = 40, END = 40, INT = 40, LUK = 40, CHA = 40 },
	Desc = "+40 mọi chỉ số.",
	DescEn = "+40 to all stats.",
})

-- ===== Bình máu =====
add({
	Id = "Potion_Small",
	Name = "Bình Máu Nhỏ",
	NameEn = "Small Potion",
	Type = "Potion",
	Currency = "Coins",
	Price = 25,
	HealPercent = 0.25,
	Desc = "Hồi 25% máu tối đa.",
	DescEn = "Restores 25% of max HP.",
})
add({
	Id = "Potion_Large",
	Name = "Bình Máu Lớn",
	NameEn = "Large Potion",
	Type = "Potion",
	Currency = "Coins",
	Price = 300,
	HealPercent = 0.6,
	Desc = "Hồi 60% máu tối đa.",
	DescEn = "Restores 60% of max HP.",
})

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

-- Id của biến thể chất lượng (1 Thường, 2 Tốt, 3 Hoàn Hảo) của một mồi câu / mồi nền
function ItemData.qualityVariant(baseId, quality)
	return qualityId(baseId, quality)
end

function ItemData.materialFor(tier)
	return "Material_" .. tier
end

return ItemData
