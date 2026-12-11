-- Danh sách loài cá theo độ hiếm (Tier 1 -> 10).
-- BasePrice: giá gốc (xu) cho một con nặng trung bình; giá thật = BasePrice * PriceMult của độ hiếm * (cân nặng / cân nặng trung bình)
-- Length: chiều dài mô hình 3D khi cá ngoi lên giao tranh

local FishData = {}

local list = {
	-- Tier 1: Phổ Thông
	{ Id = "Anchovy", Name = "Cá Cơm", Tier = 1, BasePrice = 6, MinWeight = 0.05, MaxWeight = 0.2, Color = Color3.fromRGB(170, 185, 200), Length = 2.5 },
	{ Id = "Scad", Name = "Cá Nục", Tier = 1, BasePrice = 8, MinWeight = 0.1, MaxWeight = 0.4, Color = Color3.fromRGB(120, 150, 180), Length = 3 },
	{ Id = "Goby", Name = "Cá Bống", Tier = 1, BasePrice = 7, MinWeight = 0.05, MaxWeight = 0.3, Color = Color3.fromRGB(150, 120, 90), Length = 2.5 },
	-- Tier 2: Khá
	{ Id = "Mackerel", Name = "Cá Thu", Tier = 2, BasePrice = 10, MinWeight = 0.5, MaxWeight = 3, Color = Color3.fromRGB(80, 120, 160), Length = 4 },
	{ Id = "Snapper", Name = "Cá Hồng", Tier = 2, BasePrice = 11, MinWeight = 0.5, MaxWeight = 2.5, Color = Color3.fromRGB(220, 90, 90), Length = 4 },
	{ Id = "Mullet", Name = "Cá Đối", Tier = 2, BasePrice = 9, MinWeight = 0.3, MaxWeight = 2, Color = Color3.fromRGB(160, 170, 170), Length = 3.5 },
	-- Tier 3: Hiếm
	{ Id = "Grouper", Name = "Cá Mú", Tier = 3, BasePrice = 12, MinWeight = 1, MaxWeight = 8, Color = Color3.fromRGB(130, 100, 70), Length = 5 },
	{ Id = "Pomfret", Name = "Cá Chim", Tier = 3, BasePrice = 12, MinWeight = 0.5, MaxWeight = 3, Color = Color3.fromRGB(200, 200, 215), Length = 4 },
	{ Id = "Needlefish", Name = "Cá Nhái", Tier = 3, BasePrice = 11, MinWeight = 0.5, MaxWeight = 2, Color = Color3.fromRGB(90, 170, 150), Length = 5 },
	-- Tier 4: Tinh Anh
	{ Id = "Tuna", Name = "Cá Ngừ Vây Vàng", Tier = 4, BasePrice = 13, MinWeight = 10, MaxWeight = 60, Color = Color3.fromRGB(60, 80, 140), Length = 7 },
	{ Id = "Stingray", Name = "Cá Đuối Gai", Tier = 4, BasePrice = 13, MinWeight = 5, MaxWeight = 40, Color = Color3.fromRGB(100, 90, 80), Length = 7 },
	{ Id = "Pufferfish", Name = "Cá Nóc Gai", Tier = 4, BasePrice = 14, MinWeight = 0.5, MaxWeight = 4, Color = Color3.fromRGB(220, 200, 100), Length = 4 },
	-- Tier 5: Sử Thi
	{ Id = "Swordfish", Name = "Cá Kiếm", Tier = 5, BasePrice = 14, MinWeight = 50, MaxWeight = 200, Color = Color3.fromRGB(70, 90, 130), Length = 9 },
	{ Id = "Sailfish", Name = "Cá Cờ", Tier = 5, BasePrice = 14, MinWeight = 30, MaxWeight = 100, Color = Color3.fromRGB(50, 110, 200), Length = 9 },
	{ Id = "Hammerhead", Name = "Cá Mập Đầu Búa", Tier = 5, BasePrice = 15, MinWeight = 80, MaxWeight = 250, Color = Color3.fromRGB(120, 130, 140), Length = 10 },
	-- Tier 6: Truyền Thuyết
	{ Id = "GreatWhite", Name = "Cá Mập Trắng", Tier = 6, BasePrice = 15, MinWeight = 300, MaxWeight = 1100, Color = Color3.fromRGB(150, 160, 170), Length = 12 },
	{ Id = "GiantSquid", Name = "Mực Khổng Lồ", Tier = 6, BasePrice = 16, MinWeight = 150, MaxWeight = 500, Color = Color3.fromRGB(200, 80, 90), Length = 12 },
	-- Tier 7: Thần Thoại
	{ Id = "SeaSerpent", Name = "Hải Xà Khổng Lồ", Tier = 7, BasePrice = 16, MinWeight = 400, MaxWeight = 1500, Color = Color3.fromRGB(40, 150, 90), Length = 14 },
	{ Id = "MoonFish", Name = "Cá Mặt Trăng Ánh Bạc", Tier = 7, BasePrice = 17, MinWeight = 200, MaxWeight = 900, Color = Color3.fromRGB(220, 225, 240), Length = 11 },
	-- Tier 8: Cổ Đại
	{ Id = "Coelacanth", Name = "Cá Vây Tay Cổ Đại", Tier = 8, BasePrice = 17, MinWeight = 50, MaxWeight = 200, Color = Color3.fromRGB(60, 70, 120), Length = 10 },
	{ Id = "Megalodon", Name = "Cá Mập Răng Cưa Cổ Đại", Tier = 8, BasePrice = 18, MinWeight = 3000, MaxWeight = 9000, Color = Color3.fromRGB(80, 85, 95), Length = 16 },
	-- Tier 9: Thần Thánh
	{ Id = "DragonCarp", Name = "Cá Chép Hóa Rồng", Tier = 9, BasePrice = 18, MinWeight = 100, MaxWeight = 600, Color = Color3.fromRGB(255, 120, 40), Length = 13 },
	{ Id = "WhaleGod", Name = "Kình Ngư Thần", Tier = 9, BasePrice = 19, MinWeight = 5000, MaxWeight = 15000, Color = Color3.fromRGB(70, 110, 170), Length = 18 },
	-- Tier 10: Vĩnh Hằng
	{ Id = "SeaDragonKing", Name = "Long Vương Biển Cả", Tier = 10, BasePrice = 20, MinWeight = 2000, MaxWeight = 8000, Color = Color3.fromRGB(30, 200, 200), Length = 20 },
	{ Id = "StarWhale", Name = "Cá Voi Tinh Tú", Tier = 10, BasePrice = 20, MinWeight = 10000, MaxWeight = 30000, Color = Color3.fromRGB(120, 90, 220), Length = 22 },
}

FishData.List = list
FishData.ById = {}
FishData.ByTier = {}

for _, fish in list do
	assert(FishData.ById[fish.Id] == nil, "Trùng Id cá: " .. fish.Id)
	FishData.ById[fish.Id] = fish
	FishData.ByTier[fish.Tier] = FishData.ByTier[fish.Tier] or {}
	table.insert(FishData.ByTier[fish.Tier], fish)
end

return FishData
