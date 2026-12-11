-- 10 độ hiếm của cá. Độ hiếm càng cao: càng khó ra, càng mạnh, bán càng nhiều xu.
-- Weight: trọng số gốc khi quay độ hiếm (chưa tính may mắn)
-- PriceMult: hệ số giá bán
-- PearlBonus: ngọc trai thưởng thêm khi bắt được (tiền cứng)

local Rarities = {
	{ Tier = 1, Id = "Common", Name = "Phổ Thông", Color = Color3.fromRGB(190, 190, 190), Weight = 1000, PriceMult = 1, PearlBonus = 0 },
	{ Tier = 2, Id = "Uncommon", Name = "Khá", Color = Color3.fromRGB(110, 210, 110), Weight = 420, PriceMult = 2.4, PearlBonus = 0 },
	{ Tier = 3, Id = "Rare", Name = "Hiếm", Color = Color3.fromRGB(80, 160, 255), Weight = 180, PriceMult = 5.8, PearlBonus = 0 },
	{ Tier = 4, Id = "Elite", Name = "Tinh Anh", Color = Color3.fromRGB(60, 220, 220), Weight = 75, PriceMult = 14, PearlBonus = 0 },
	{ Tier = 5, Id = "Epic", Name = "Sử Thi", Color = Color3.fromRGB(180, 90, 255), Weight = 30, PriceMult = 33, PearlBonus = 0 },
	{ Tier = 6, Id = "Legendary", Name = "Truyền Thuyết", Color = Color3.fromRGB(255, 160, 40), Weight = 12, PriceMult = 80, PearlBonus = 1 },
	{ Tier = 7, Id = "Mythic", Name = "Thần Thoại", Color = Color3.fromRGB(255, 70, 70), Weight = 5, PriceMult = 190, PearlBonus = 2 },
	{ Tier = 8, Id = "Ancient", Name = "Cổ Đại", Color = Color3.fromRGB(255, 215, 0), Weight = 2, PriceMult = 460, PearlBonus = 5 },
	{ Tier = 9, Id = "Divine", Name = "Thần Thánh", Color = Color3.fromRGB(255, 130, 220), Weight = 0.8, PriceMult = 1100, PearlBonus = 10 },
	{ Tier = 10, Id = "Eternal", Name = "Vĩnh Hằng", Color = Color3.fromRGB(255, 255, 255), Weight = 0.3, PriceMult = 2650, PearlBonus = 25 },
}

return Rarities
