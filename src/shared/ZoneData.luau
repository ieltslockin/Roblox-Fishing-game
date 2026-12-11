-- Các vùng biển. Trong map, mỗi vùng là một Part trong suốt được gắn tag "FishingZone"
-- và attribute "ZoneId" trùng với Id dưới đây. Mặt trên của Part = mặt nước (nơi phao nổi).
-- MaxTier: độ hiếm cao nhất có thể xuất hiện ở vùng này (còn bị giới hạn bởi cấp mồi nền).

local ZoneData = {
	Harbor = { Id = "Harbor", Name = "Bến Cảng", NameEn = "Harbor", MaxTier = 4, RequiredLevel = 1 },
	OpenSea = { Id = "OpenSea", Name = "Biển Khơi", NameEn = "Open Sea", MaxTier = 7, RequiredLevel = 25 },
	Abyss = { Id = "Abyss", Name = "Vực Thẳm", NameEn = "The Abyss", MaxTier = 10, RequiredLevel = 55 },
}

return ZoneData
