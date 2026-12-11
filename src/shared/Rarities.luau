-- 10 độ hiếm của cá. Độ hiếm càng cao: càng khó ra, càng mạnh, bán càng nhiều xu.
-- Weight: trọng số gốc khi quay độ hiếm (chưa tính may mắn)
-- PriceMult: hệ số giá bán
-- Ngọc trai (tiền cứng) KHÔNG rơi từ cá: chỉ có được khi nạp Robux (MonetizationService).

local Rarities = {
	{
		Tier = 1,
		Id = "Common",
		Name = "Phổ Thông",
		NameEn = "Common",
		Color = Color3.fromRGB(190, 190, 190),
		Weight = 1000,
		PriceMult = 1,
	},
	{
		Tier = 2,
		Id = "Uncommon",
		Name = "Khá",
		NameEn = "Uncommon",
		Color = Color3.fromRGB(110, 210, 110),
		Weight = 420,
		PriceMult = 2.4,
	},
	{
		Tier = 3,
		Id = "Rare",
		Name = "Hiếm",
		NameEn = "Rare",
		Color = Color3.fromRGB(80, 160, 255),
		Weight = 180,
		PriceMult = 5.8,
	},
	{
		Tier = 4,
		Id = "Elite",
		Name = "Tinh Anh",
		NameEn = "Elite",
		Color = Color3.fromRGB(60, 220, 220),
		Weight = 75,
		PriceMult = 14,
	},
	{
		Tier = 5,
		Id = "Epic",
		Name = "Sử Thi",
		NameEn = "Epic",
		Color = Color3.fromRGB(180, 90, 255),
		Weight = 30,
		PriceMult = 33,
	},
	{
		Tier = 6,
		Id = "Legendary",
		Name = "Truyền Thuyết",
		NameEn = "Legendary",
		Color = Color3.fromRGB(255, 160, 40),
		Weight = 12,
		PriceMult = 80,
	},
	{
		Tier = 7,
		Id = "Mythic",
		Name = "Thần Thoại",
		NameEn = "Mythic",
		Color = Color3.fromRGB(255, 70, 70),
		Weight = 5,
		PriceMult = 190,
	},
	{
		Tier = 8,
		Id = "Ancient",
		Name = "Cổ Đại",
		NameEn = "Ancient",
		Color = Color3.fromRGB(255, 215, 0),
		Weight = 2,
		PriceMult = 460,
	},
	{
		Tier = 9,
		Id = "Divine",
		Name = "Thần Thánh",
		NameEn = "Divine",
		Color = Color3.fromRGB(255, 130, 220),
		Weight = 0.8,
		PriceMult = 1100,
	},
	{
		Tier = 10,
		Id = "Eternal",
		Name = "Vĩnh Hằng",
		NameEn = "Eternal",
		Color = Color3.fromRGB(255, 255, 255),
		Weight = 0.3,
		PriceMult = 2650,
	},
}

-- ===== Bậc 11: BOSS THẾ GIỚI (WorldBossService) =====
-- Không thêm vào mảng (#Rarities vẫn = 10, mọi vòng lặp 1..10 giữ nguyên): Rarities[11] và Rarities.Boss
-- đọc qua metatable, nên mã sẵn có tra Rarities[tier] với cá / đồ bậc 11 vẫn ra màu, tên, giá đúng.
local BOSS = {
	Tier = 11,
	Id = "WorldBoss",
	Name = "Boss Thế Giới",
	NameEn = "World Boss",
	Color = Color3.fromRGB(255, 40, 40),
	Weight = 0, -- không bao giờ cắn câu bình thường
	PriceMult = 6500,
}
setmetatable(Rarities, { __index = { [11] = BOSS, Boss = BOSS } })

return Rarities
