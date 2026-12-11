-- Các đòn tấn công của cá. Cá ở dưới nước bắn đòn lên làn của người chơi.
-- Trước mỗi đòn có báo hiệu (ô đỏ dưới chân) để người chơi né sang làn khác.
-- Lanes: số làn bị đánh (1 hoặc 2 thì luôn chừa ít nhất 1 làn an toàn; 3 = cả 3 làn)
-- Unavoidable: đòn DIỆN RỘNG phủ cả 3 làn, KHÔNG THỂ NÉ — phải chịu đòn (máu từ Sinh Lực, giáp giảm sát thương)
-- MinTier: độ hiếm tối thiểu của cá để dùng được đòn này

local FishAttackData = {}

FishAttackData.List = {
	{
		Id = "WaterJet",
		Name = "Tia Nước",
		NameEn = "Water Jet",
		Lanes = 1,
		DamageMult = 1.0,
		WindupMult = 1.0,
		MinTier = 1,
		Weight = 10,
		Color = Color3.fromRGB(90, 190, 255),
	},
	{
		Id = "BubbleBomb",
		Name = "Bom Bong Bóng",
		NameEn = "Bubble Bomb",
		Lanes = 2,
		DamageMult = 0.8,
		WindupMult = 1.15,
		MinTier = 2,
		Weight = 6,
		Color = Color3.fromRGB(170, 230, 255),
	},
	{
		Id = "VenomSpike",
		Name = "Gai Độc",
		NameEn = "Venom Spike",
		Lanes = 1,
		DamageMult = 1.35,
		WindupMult = 0.8,
		MinTier = 4,
		Weight = 5,
		Color = Color3.fromRGB(150, 255, 110),
	},
	{
		Id = "TidalWave",
		Name = "Sóng Dữ",
		NameEn = "Raging Wave",
		Lanes = 2,
		DamageMult = 1.5,
		WindupMult = 1.25,
		MinTier = 6,
		Weight = 4,
		Color = Color3.fromRGB(40, 120, 255),
	},
	{
		Id = "Maelstrom",
		Name = "Lốc Xoáy Biển",
		NameEn = "Sea Maelstrom",
		Lanes = 2,
		DamageMult = 2.0,
		WindupMult = 1.4,
		MinTier = 8,
		Weight = 3,
		Color = Color3.fromRGB(190, 90, 255),
	},
	{
		Id = "Tsunami",
		Name = "Sóng Thần",
		NameEn = "Tsunami",
		Lanes = 3,
		Unavoidable = true,
		DamageMult = 0.7,
		WindupMult = 1.6,
		MinTier = 3,
		Weight = 2,
		Color = Color3.fromRGB(60, 160, 255),
	},
	{
		Id = "AbyssRoar",
		Name = "Tiếng Gầm Vực Sâu",
		NameEn = "Abyssal Roar",
		Lanes = 3,
		Unavoidable = true,
		DamageMult = 1.0,
		WindupMult = 1.7,
		MinTier = 7,
		Weight = 2.5,
		Color = Color3.fromRGB(150, 40, 220),
	},
}

FishAttackData.ById = {}
for _, attack in FishAttackData.List do
	FishAttackData.ById[attack.Id] = attack
end

-- Chọn ngẫu nhiên một đòn phù hợp với độ hiếm cá. rng: hàm trả về số trong [0, 1)
function FishAttackData.pick(tier, rng)
	local available, total = {}, 0
	for _, attack in FishAttackData.List do
		if tier >= attack.MinTier then
			table.insert(available, attack)
			total += attack.Weight
		end
	end
	local roll = rng() * total
	for _, attack in available do
		roll -= attack.Weight
		if roll <= 0 then
			return attack
		end
	end
	return available[#available]
end

return FishAttackData
