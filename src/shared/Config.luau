-- Config: mọi con số cân bằng game nằm ở đây để dễ chỉnh mà không phải sửa logic.

local Config = {}

Config.DataStoreName = "FishingGame_PlayerData_v1"
Config.AutoSaveInterval = 120

-- Nhân vật
Config.MaxLevel = 100
Config.StatPointsPerLevel = 3
Config.BaseStatValue = 5
Config.PearlMilestoneEvery = 5 -- mỗi 5 cấp được thưởng ngọc trai
Config.PearlMilestoneAmount = 5

-- 6 chỉ số cơ bản (thứ tự hiển thị)
Config.StatOrder = { "STR", "VIT", "DEF", "AGI", "LUK", "INT" }
Config.StatInfo = {
	STR = { Name = "Sức Mạnh", Desc = "+2 công mỗi điểm" },
	VIT = { Name = "Thể Lực", Desc = "+12 máu tối đa mỗi điểm" },
	DEF = { Name = "Phòng Thủ", Desc = "Giảm sát thương nhận vào" },
	AGI = { Name = "Nhanh Nhẹn", Desc = "Giảm hồi chiêu, tự né đòn" },
	LUK = { Name = "May Mắn", Desc = "Câu được cá hiếm hơn, tăng chí mạng" },
	INT = { Name = "Trí Tuệ", Desc = "Tăng sức mạnh kỹ năng" },
}

-- Khởi đầu
Config.StartingCoins = 100
Config.StartingPearls = 5
Config.StartingItems = {
	Rod_1 = 1,
	Hook_1 = 1,
	Armor_1 = 1,
	Bait_1 = 15,
	GroundBait_1 = 4,
	Potion_Small = 3,
}
Config.StartingEquipment = { Rod = "Rod_1", Hook = "Hook_1", Armor = "Armor_1" }
Config.FishBagCapacity = 60 -- sức chứa giỏ cá

-- Câu cá
Config.Fishing = {
	CastDistance = 22, -- khoảng cách quăng phao phía trước mặt
	MaxWaterHeightDiff = 30, -- nhân vật phải đứng gần mặt nước (theo chiều cao)
	MaxDistanceFromCast = 40, -- đi xa quá thì tự thu câu
	BiteTimeMin = 4,
	BiteTimeMax = 11,
	MaxBiteSpeed = 0.7, -- tổng giảm thời gian chờ tối đa (70%)
	JunkTimeMin = 2, -- không có bọt nước: chờ ngắn rồi câu được giày rách
	JunkTimeMax = 4,
	ReelIntroDelay = 0.6, -- thời gian hiện chữ "Cá cắn câu!" trước khi kéo
	ReelTimingSlack = 1.5, -- dung sai mạng khi kiểm tra kết quả kéo cá
	GroundBaitDuration = 90, -- bọt nước tồn tại bao lâu (giây)
	GroundBaitRadius = 18, -- phao phải rơi trong bán kính này quanh bọt nước
	GroundBaitThrowDistance = 18,
	FightLevelThreshold = 6, -- cá từ cấp này trở lên sẽ phản kháng
	HookOvertierPenalty = 1.5, -- cá hiếm hơn cấp móc: mỗi bậc chênh lệch làm cá khỏe thêm 1.5 bậc khi kéo
}

-- Thu thập nguyên liệu thô & chế tạo
Config.Gathering = {
	OuthouseCooldown = 20, -- giây giữa 2 lần thu phân (mỗi người chơi)
	OuthouseYield = 3,
	WheatRegrow = 30, -- giây để một khóm lúa mọc lại (mỗi người chơi)
	WheatYield = 3,
}

-- Giao tranh
Config.Combat = {
	LaneSpacing = 5,
	LaneSwitchCooldown = 0.15,
	FightTimeout = 150,
	MaxFightDistance = 80,
	CritMultiplier = 1.6,
	PotionCooldown = 6,
	FishDepth = 3, -- cá nằm dưới mặt nước bao nhiêu stud khi giao tranh
	RareCutsceneTier = 5, -- cá từ độ hiếm này (Sử Thi) trở lên có cutscene xuất hiện riêng
	IntroDuration = 3.2, -- độ dài cutscene xuất hiện của cá hiếm
	CutsceneBuffer = 0.4, -- thời gian đệm sau cutscene kỹ năng trước khi cá tấn công lại
	LowLevelXpPenaltyStart = 5, -- cá thấp hơn cấp người chơi quá 5 cấp thì XP giảm dần
}

-- Cân bằng tiến trình (mục tiêu: ~2000 giờ để max mọi thứ — xem tests/balance.luau)
Config.Balance = {
	XpBase = 30, -- kinh nghiệm cần để lên cấp L = XpBase * L ^ XpExponent
	XpExponent = 3.2,
	FishXpBase = 8, -- kinh nghiệm khi giết cá cấp F = FishXpBase * F ^ FishXpExponent
	FishXpExponent = 1.3,
	FishHpBase = 40, -- máu cá = FishHpBase * cấp ^ FishHpExponent
	FishHpExponent = 1.45,
	FishDamageBase = 4,
	FishDamagePerLevel = 2.4,
	-- Khoảng cấp độ của cá theo độ hiếm (độ hiếm 1 -> 10)
	TierLevels = {
		{ 1, 8 },
		{ 6, 16 },
		{ 14, 26 },
		{ 24, 36 },
		{ 34, 48 },
		{ 46, 60 },
		{ 58, 72 },
		{ 70, 84 },
		{ 82, 94 },
		{ 92, 100 },
	},
}

-- Cửa hàng & NPC
Config.InteractDistance = 22
Config.TrainBaseCost = 500 -- xu cho 1 lần rèn luyện (+1 chỉ số), giá tăng dần
Config.TrainCostGrowth = 1.02
Config.TrainAmount = 1
Config.TrainMaxPerStat = 100 -- tối đa +100 mỗi chỉ số từ rèn luyện
Config.EssenceBaseCost = 20 -- ngọc trai cho 1 tinh hoa (+5 chỉ số), giá tăng dần
Config.EssenceCostStep = 3
Config.EssenceAmount = 5
Config.EssenceMaxPerStat = 40 -- tối đa 40 tinh hoa mỗi chỉ số (+200)
Config.SkillMaxLevel = 20
Config.SkillBonusPerLevel = 0.08

-- Gói ngọc trai mua bằng Robux (Developer Products).
-- Tạo sản phẩm trong Creator Dashboard rồi dán ProductId vào đây. Id = 0 thì gói bị ẩn.
Config.DeveloperProducts = {
	{ ProductId = 0, Pearls = 50, Name = "Túi Ngọc Nhỏ" },
	{ ProductId = 0, Pearls = 300, Name = "Rương Ngọc" },
	{ ProductId = 0, Pearls = 1000, Name = "Kho Báu Đại Dương" },
}

-- Thế giới: tự dựng map mẫu nếu Workspace chưa có Model tên "Map"
Config.World = {
	BuildPlaceholderMap = true,
	MapName = "Map",
}

return Config
