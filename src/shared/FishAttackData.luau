-- Các đòn tấn công của cá. Cá ở dưới nước bắn đòn lên làn của người chơi.
-- Trước mỗi đòn có báo hiệu (ô đỏ dưới chân) để người chơi né sang làn khác.
-- Lanes: số làn bị đánh (1 hoặc 2, luôn chừa ít nhất 1 làn an toàn)
-- MinTier: độ hiếm tối thiểu của cá để dùng được đòn này

local FishAttackData = {}

FishAttackData.List = {
	{ Id = "WaterJet", Name = "Tia Nước", Lanes = 1, DamageMult = 1.0, WindupMult = 1.0, MinTier = 1, Weight = 10, Color = Color3.fromRGB(90, 190, 255) },
	{ Id = "BubbleBomb", Name = "Bom Bong Bóng", Lanes = 2, DamageMult = 0.8, WindupMult = 1.15, MinTier = 2, Weight = 6, Color = Color3.fromRGB(170, 230, 255) },
	{ Id = "VenomSpike", Name = "Gai Độc", Lanes = 1, DamageMult = 1.35, WindupMult = 0.8, MinTier = 4, Weight = 5, Color = Color3.fromRGB(150, 255, 110) },
	{ Id = "TidalWave", Name = "Sóng Dữ", Lanes = 2, DamageMult = 1.5, WindupMult = 1.25, MinTier = 6, Weight = 4, Color = Color3.fromRGB(40, 120, 255) },
	{ Id = "Maelstrom", Name = "Lốc Xoáy Biển", Lanes = 2, DamageMult = 2.0, WindupMult = 1.4, MinTier = 8, Weight = 3, Color = Color3.fromRGB(190, 90, 255) },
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
