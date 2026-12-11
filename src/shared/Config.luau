-- Config: mọi con số cân bằng game nằm ở đây để dễ chỉnh mà không phải sửa logic.

local Config = {}

Config.DataStoreName = "FishingGame_PlayerData_v1"
Config.AutoSaveInterval = 120

-- Nhân vật
Config.MaxLevel = 100
Config.StatPointsPerLevel = 3
Config.BaseStatValue = 5

-- 6 chỉ số cơ bản (thứ tự hiển thị). Mỗi chỉ số quyết định đúng một mặt của nhân vật.
Config.StatOrder = { "STR", "VIT", "END", "INT", "LUK", "CHA" }
-- Name/Desc: tiếng Việt, NameEn/DescEn: tiếng Anh (xem shared/Locale.luau)
Config.StatInfo = {
	STR = {
		Name = "Sức Mạnh",
		NameEn = "Strength",
		Icon = "⚔",
		Desc = "Sát thương khi đánh cá (+2.5 công mỗi điểm)",
		DescEn = "Damage dealt to fish (+2.5 attack per point)",
	},
	VIT = {
		Name = "Sinh Lực",
		NameEn = "Vitality",
		Icon = "❤",
		Desc = "Máu tối đa (+12 mỗi điểm) — để chịu các đòn diện rộng không né được",
		DescEn = "Max HP (+12 per point) — to tank area attacks that cannot be dodged",
	},
	END = {
		Name = "Bền Bỉ",
		NameEn = "Endurance",
		Icon = "💪",
		Desc = "Độ bền khi kéo cá (+3 mỗi điểm). Hết độ bền nhân vật sẽ buông cần",
		DescEn = "Stamina while reeling (+3 per point). Run out and you drop the rod",
	},
	INT = {
		Name = "Tinh Thần",
		NameEn = "Spirit",
		Icon = "🔮",
		Desc = "Mana tối đa (+3 mỗi điểm) và hồi mana — mana để dùng kỹ năng",
		DescEn = "Max mana (+3 per point) and mana regen — mana powers your skills",
	},
	LUK = {
		Name = "May Mắn",
		NameEn = "Luck",
		Icon = "🍀",
		Desc = "Câu được cá hiếm hơn, chế tạo ra đồ chất lượng cao hơn",
		DescEn = "Rarer fish bite, crafting yields higher quality items",
	},
	CHA = {
		Name = "Sức Hút",
		NameEn = "Charisma",
		Icon = "✨",
		Desc = "Bán cá giá cao hơn, mổ cá được nhiều nguyên liệu hơn",
		DescEn = "Fish sell for more, gutting yields more materials",
	},
}

-- Khởi đầu
Config.StartingCoins = 100
Config.StartingPearls = 0 -- ngọc trai (tiền cứng) chỉ có khi nạp Robux
-- Đồ khởi đầu rộng rãi để người mới câu thoải mái trước khi phải tự thu phân / gặt lúa chế mồi nền.
-- Cần câu có 3 cái: dây đứt làm gãy cần thì tự thay cần dự phòng (cái cuối cùng mới phải sửa).
Config.StartingItems = {
	Rod_1 = 3,
	Hook_1 = 1,
	Armor_1 = 1,
	Bait_1 = 60,
	GroundBait_1 = 15,
	Potion_Small = 5,
}
Config.StartingEquipment = { Rod = "Rod_1", Hook = "Hook_1", Armor = "Armor_1" }
Config.FishBagCapacity = 60 -- sức chứa giỏ cá

-- Câu cá
Config.Fishing = {
	CastDistance = 22, -- khoảng cách quăng phao phía trước mặt (phím E)
	-- Chạm / bấm vào mặt nước (AutoFish): phao rơi đúng chỗ chạm, khoảng cách ngang được kẹp trong [Min, Max]
	MinCastDistance = 6,
	MaxCastDistance = 45,
	AutoStepDelay = 0.6, -- giây tối thiểu giữa các bước tự động (rải mồi nền -> gắn mồi -> thả câu)
	-- Thời lượng hoạt ảnh góc nhìn thứ nhất (CharacterFX) của 2 bước; server chờ đúng chừng này trước bước sau
	GroundBaitActionTime = 1.5,
	AttachBaitActionTime = 1.4,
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
	GroundBaitTierWindow = 3, -- mồi nền cấp N kéo cá độ hiếm từ N-3 tới N (cá quá thường không tới bọt nước xịn)
	-- Cá bậc (độ hiếm) 1–2 không có máu, không phản kháng: kéo lên là vào giỏ ngay và nhận kinh nghiệm câu
	-- (= kinh nghiệm hạ cá * CatchXpMultiplier, tối thiểu 1; hệ số 0 thì không cho). Từ bậc FightMinTier trở lên
	-- phải giao tranh thắng mới câu được.
	FightMinTier = 3,
	-- Cân nặng: vị trí log trong khoảng của loài = u ^ WeightSkew (lớn hơn 1 = cá nặng hiếm hơn)
	WeightSkew = 1.5,
	-- Hệ số giá theo cân nặng: con nhẹ nhất x WeightPriceMin, nặng nhất x WeightPriceMax
	WeightPriceMin = 0.4,
	WeightPriceMax = 1.75,
	CatchXpMultiplier = 0.5, -- CHƯA được chủ game duyệt
	-- cá hiếm hơn cấp móc: mỗi bậc chênh lệch làm cá khỏe thêm 0.5 bậc khi kéo. Nhẹ vừa đủ để người chơi
	-- miễn phí (móc xu tối đa cấp 7) vẫn kéo được cá cấp 8–10 và lên cấp 100; móc ngọc cấp 8–10 thì dễ hơn hẳn.
	HookOvertierPenalty = 0.5,
}

-- Thu thập nguyên liệu thô & chế tạo
Config.Gathering = {
	-- Nhà xí KHÔNG phải lúc nào cũng có phân: thu xong thì trống OuthouseCooldown giây (mỗi người chơi).
	-- Lúc trống mà vẫn vào nhà xí -> cutscene nhân vật tự "đi cầu" (PoopDuration giây) được PoopYield phân thải,
	-- sau đó phải chờ PoopCooldown giây mới "mắc" lại.
	OuthouseCooldown = 45,
	OuthouseYield = 3,
	PoopDuration = 7,
	PoopYield = 2,
	PoopCooldown = 40,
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
	LowLevelXpPenaltyPerLevel = 0.06, -- mỗi cấp chênh thêm thì XP giảm chừng này
	LowLevelXpPenaltyFloor = 0.3, -- XP không giảm dưới mức này
}

-- Cân bằng tiến trình (mục tiêu: ~2000 giờ để max mọi thứ — xem tests/balance.luau)
Config.Balance = {
	XpBase = 46, -- kinh nghiệm cần để lên cấp L = XpBase * L ^ XpExponent (tests/balance: ~2000 giờ lên cấp 100)
	XpExponent = 2.48,
	-- Hệ số nhân kinh nghiệm cần theo cấp: các mốc { cấp, hệ số }, giữa hai mốc nội suy hình học
	-- (Formulas.xpCurveMultiplier). Mục tiêu (tests/balance -- --summary): cấp 20 ~3 giờ, cấp 60 ~50 giờ,
	-- cấp 75 ~300 giờ, cấp 100 ~2000 giờ. xpToNext không bao giờ giảm theo cấp (tests/run kiểm).
	XpCurve = {
		{ 1, 0.11 },
		{ 20, 0.11 },
		{ 60, 0.47 },
		{ 70, 3.35 },
		{ 75, 3.35 },
		{ 100, 4.6 },
	},
	FishXpBase = 8, -- kinh nghiệm khi giết cá cấp F = FishXpBase * F ^ FishXpExponent
	FishXpExponent = 1.3,
	-- Hệ số kinh nghiệm theo BẬC (độ hiếm 1 -> 10) của cá: cùng cấp, bậc càng cao càng nhiều kinh nghiệm.
	-- Áp dụng cho cả kinh nghiệm câu (bậc 1–2) lẫn kinh nghiệm thắng giao tranh (bậc >= 3).
	FishXpTierMult = { 1, 1.15, 1.3, 1.5, 1.75, 2, 2.3, 2.65, 3, 3.5 },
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

-- Chỉ số phái sinh từ 6 chỉ số (xem Formulas.derived)
Config.Derived = {
	HpBase = 100,
	HpPerLevel = 8,
	HpPerVIT = 12,
	AtkBase = 8,
	AtkPerLevel = 2,
	AtkPerSTR = 2.5,
	StaminaBase = 60,
	StaminaPerEND = 3,
	ManaBase = 40,
	ManaPerINT = 3,
	ManaRegenBase = 2, -- mana hồi mỗi giây khi giao tranh
	ManaRegenPerINT = 0.05,
	CritChance = 0.05,
	ArmorScale = 120, -- giảm sát thương = Giáp / (Giáp + ArmorScale)
	SellBonusMax = 1.5, -- Sức Hút: giá bán tối đa +150%
	SellBonusScale = 300, -- tại CHA = 300 giá bán +75%
	GutBonusScale = 250, -- Sức Hút: cơ hội +1 nguyên liệu khi mổ = CHA / (CHA + 250)
}

-- Tập luyện bằng xu: phòng gym / võ đường quyền pháp / ngồi thiền.
-- Treo máy Duration giây ở gần nơi tập -> +PercentPerSession % cho 2 chỉ số tự chọn.
-- Mỗi ngày (theo giờ Việt Nam) được tập DailyFree lần, có Premium / gói tháng được DailyPremium lần.
Config.Training = {
	Duration = 15 * 60,
	Radius = 26, -- phải ở trong bán kính này quanh nơi tập thì thời gian mới chạy
	StatsPerSession = 2,
	-- Rèn luyện tăng theo PHẦN TRĂM (nhân với tổng điểm, tinh hoa và trang bị của chỉ số đó),
	-- còn lên cấp cho điểm cộng thẳng (đơn vị).
	PercentPerSession = 1, -- mỗi buổi: +1% cho mỗi chỉ số đã chọn
	MaxPercent = 50, -- tối đa +50% mỗi chỉ số
	CostBase = 300, -- giá một buổi = CostBase * cấp ^ CostExponent (xu)
	CostExponent = 1.9,
	DailyFree = 1,
	DailyPremium = 2,
	ResetUtcOffsetHours = 7, -- ngày mới bắt đầu lúc 0h giờ Việt Nam
	Facilities = {
		Gym = {
			Name = "Phòng Gym",
			NameEn = "Gym",
			Icon = "🏋",
			Desc = "Nâng tạ, chạy bộ cho cơ bắp cuồn cuộn.",
			DescEn = "Lift weights and run laps for bulging muscles.",
		},
		Dojo = {
			Name = "Võ Đường Quyền Pháp",
			NameEn = "Martial Arts Dojo",
			Icon = "🥋",
			Desc = "Luyện quyền với cọc gỗ, rèn thân và ý chí.",
			DescEn = "Spar with wooden dummies to temper body and will.",
		},
		Meditation = {
			Name = "Chỗ Ngồi Thiền",
			NameEn = "Meditation Spot",
			Icon = "🧘",
			Desc = "Ngồi thiền dưới tán cây, tĩnh tâm dưỡng khí.",
			DescEn = "Meditate under the tree to calm the mind.",
		},
	},
	FacilityOrder = { "Gym", "Dojo", "Meditation" },
	-- Nơi tập gợi ý cho từng chỉ số (nút [+] trong bảng Nhân Vật dịch chuyển tới đây).
	-- Ở nơi nào cũng tập được 2 chỉ số bất kỳ.
	StatFacility = {
		STR = "Gym",
		VIT = "Gym",
		END = "Dojo",
		CHA = "Dojo",
		INT = "Meditation",
		LUK = "Meditation",
	},
}

-- Premium: tăng giới hạn tập luyện mỗi ngày lên Config.Training.DailyPremium.
-- Được tính là Premium nếu: có Roblox Premium (khi RobloxPremiumCounts = true), hoặc sở hữu Game Pass VIP,
-- hoặc gói tháng còn hạn. Id = 0 nghĩa là chưa tạo sản phẩm (ẩn nút mua).
Config.Premium = {
	RobloxPremiumCounts = true,
	VipGamePassId = 0,
	VipName = "Thẻ VIP Ngư Dân",
	VipNameEn = "Angler VIP Card",
	MonthlyPassProductId = 0,
	MonthlyPassDays = 30,
	MonthlyPassName = "Gói Tháng Ngư Dân",
	MonthlyPassNameEn = "Angler Monthly Pass",
}

-- Chế tạo: May Mắn tăng tỉ lệ ra đồ chất lượng cao hơn (xem Formulas.craftQualityChances)
Config.Crafting = {
	ActionTime = 2.2, -- giây hoạt ảnh khuấy mồi (attribute CraftAction = "Craft" trên nhân vật, ai cũng thấy)
	GutActionTime = 1.6, -- giây hoạt ảnh mổ cá (CraftAction = "Gut")
	FineBase = 0.10, -- tỉ lệ "Tốt" khi May Mắn = 0
	FineBonus = 0.45,
	FineScale = 400,
	PerfectBase = 0.02, -- tỉ lệ "Hoàn Hảo" khi May Mắn = 0
	PerfectBonus = 0.25,
	PerfectScale = 600,
}

-- Cửa hàng & NPC
Config.InteractDistance = 22
Config.EssenceBaseCost = 20 -- ngọc trai cho 1 tinh hoa (+5 chỉ số), giá tăng dần
Config.EssenceCostStep = 3
Config.EssenceAmount = 5
-- Nhiệm vụ "Truy Nã" lặp lại (QuestData.makeBounty): NGƯỜI CHƠI tự chọn bậc cá 1–10 (QuestData.bountyOptions),
-- rồi câu Counts[bậc] con cá đúng bậc đó (bậc >= 3 phải thắng giao tranh). Không chọn thì dùng bậc mặc định.
-- Thưởng xu = RewardBase * cấp người chơi ^ RewardLevelExponent * TierMult[bậc].
Config.Bounty = {
	-- Truy nã mở sau khi xong nhiệm vụ này của chuỗi (đầu game có nguồn xu đều), song song với chuỗi:
	-- AcceptQuest() không có bậc = nhận nhiệm vụ chuỗi; AcceptQuest(bậc) = nhận truy nã bậc đó.
	UnlockAfterQuest = "N06",
	Count = 3, -- số cá mặc định (khi Counts không có bậc đó)
	Counts = { 3, 3, 3, 3, 3, 3, 3, 2, 2, 2 }, -- cá bậc cao hiếm: cần ít con hơn
	RewardBase = 50,
	RewardLevelExponent = 1.8,
	-- Bậc cao hiếm và phải đổi mồi nền / giao tranh khó nên thưởng tăng mạnh (tests/balance cân theo công sức)
	TierMult = { 0.3, 0.38, 0.49, 0.64, 0.83, 1.13, 1.5, 2.1, 3, 4.5 },
}

Config.EssenceMaxPerStat = 40 -- tối đa 40 tinh hoa mỗi chỉ số (+200)
Config.SkillMaxLevel = 20
Config.SkillBonusPerLevel = 0.08
Config.SkillUpgradeCostExponent = 3.6 -- giá nâng kỹ năng (xu) = UpgradeBaseCost * cấp hiện tại ^ số mũ

-- Gói ngọc trai mua bằng Robux (Developer Products).
-- Tạo sản phẩm trong Creator Dashboard rồi dán ProductId vào đây. Id = 0 thì gói bị ẩn.
Config.DeveloperProducts = {
	{ ProductId = 0, Pearls = 50, Name = "Túi Ngọc Nhỏ", NameEn = "Small Pearl Pouch" },
	{ ProductId = 0, Pearls = 300, Name = "Rương Ngọc", NameEn = "Pearl Chest" },
	{ ProductId = 0, Pearls = 1000, Name = "Kho Báu Đại Dương", NameEn = "Ocean Treasure" },
	{ ProductId = 0, Pearls = 2500, Name = "Rương Rồng Biển", NameEn = "Sea Dragon Hoard" },
	{ ProductId = 0, Pearls = 6000, Name = "Kho Báu Thủy Cung", NameEn = "Sunken Palace Vault" },
}

-- Gói Khởi Đầu (Developer Product): mỗi người chơi chỉ mua được 1 lần (server giữ cờ StarterPackBought).
-- Nếu lỡ mua lần 2 (ví dụ bấm ở 2 server cùng lúc) thì được bù DuplicatePearls ngọc thay cho gói.
Config.StarterPack = {
	ProductId = 0,
	Name = "Gói Khởi Đầu",
	NameEn = "Starter Pack",
	Coins = 5000,
	Pearls = 30,
	Items = { Bait_2 = 30, GroundBait_2 = 10, Potion_Small = 5 },
	DuplicatePearls = 30,
}

-- Game Pass (mua 1 lần dùng mãi). Id = 0 thì ẩn khỏi cửa hàng.
-- VIP dùng Id ở Config.Premium.VipGamePassId (VIP vẫn tính là Premium: thêm buổi tập).
-- Quyền lợi được cộng trong Formulas.derived (xem Formulas.passPerks) và hiện trong derived stats.
Config.GamePasses = {
	VIP = {
		Name = "Thẻ VIP Ngư Dân",
		NameEn = "VIP Angler Pass",
		SellBonus = 0.10, -- +10% xu khi bán cá
		NameColor = Color3.fromRGB(255, 200, 60), -- màu tên / nhãn [VIP] trong khung chat
		Tag = "VIP",
	},
	BigBag = { Id = 0, Name = "Túi Cá Lớn", NameEn = "Big Fish Bag", BagMultiplier = 2 },
	DoubleXP = { Id = 0, Name = "Kinh Nghiệm ×2", NameEn = "Double XP", XpMultiplier = 2 },
	LuckyCharm = { Id = 0, Name = "Bùa May Mắn", NameEn = "Lucky Charm", LuckBonus = 15 },
}
Config.GamePassOrder = { "VIP", "BigBag", "DoubleXP", "LuckyCharm" }

-- Lưu dữ liệu (DataService): khóa phiên chống nhân đồ khi đổi server, thử lại có backoff
Config.Data = {
	SessionLockMinutes = 10, -- khóa của server khác cũ hơn chừng này (server sập) thì được chiếm
	LoadAttempts = 6, -- số lần thử tải (gồm cả chờ server cũ nhả khóa)
	SaveAttempts = 4,
	BackoffBase = 1.5, -- giây chờ lần thử thứ n = BackoffBase * 2^(n-1), tối đa BackoffMax
	BackoffMax = 12,
}

-- Dịch chuyển nhanh (nút [+] trong bảng Nhân Vật, nút 📍 ở Bàn Chế Tạo)
Config.Teleport = {
	Cooldown = 3, -- giây giữa 2 lần dịch chuyển
	-- Điểm đến ưu tiên: Part gắn tag "TeleportPoint" với attribute Destination (xem TeleportService).
	-- Không có thì tự tìm chỗ đứng cạnh vật thể đích.
}

-- Ngôn ngữ mặc định khi không đoán được từ máy người chơi ("vi" | "en")
Config.DefaultLanguage = "vi"

-- Thế giới: tự dựng map mẫu nếu Workspace chưa có Model tên "Map"
Config.World = {
	BuildPlaceholderMap = true,
	MapName = "Map",
}

-- ===== Giữ chân người chơi (quà đăng nhập, bảng xếp hạng, cài đặt, huy hiệu, bảng thử) =====

-- Quà đăng nhập hằng ngày: chuỗi 7 ngày, ngày 7 thưởng lớn. Lỡ một ngày thì quay về ngày 1.
-- Ngày tính theo Formulas.dayIndex. Quà CHỈ là xu và vật phẩm — KHÔNG cho ngọc trai (có test giữ luật này).
Config.Daily = {
	Rewards = {
		{ Coins = 150 },
		{ Items = { Bait_2 = 10 } },
		{ Coins = 300, Items = { Potion_Small = 3 } },
		{ Items = { GroundBait_2 = 8, Bait_3 = 10 } },
		{ Coins = 600 },
		{ Coins = 400, Items = { Potion_Large = 3, GroundBait_3 = 5 } },
		{ Coins = 2500, Items = { Potion_Large = 5, Bait_4 = 15, GroundBait_4 = 10 } },
	},
}

-- Danh hiệu theo bậc cá cao nhất từng câu được (data.TitleTier). Cá bậc >= Fishing.FightMinTier phải thắng
-- giao tranh mới tính. CHA: Sức Hút cộng thêm (nguồn "Danh hiệu" trong bảng chỉ số).
Config.TitleNpc = {
	RespectMin = 7, -- danh hiệu từ bậc này: NPC kính chào
	ScornMax = 3, -- danh hiệu tới bậc này (kể cả chưa có): NPC khinh bỉ
}
Config.Titles = {
	{ Name = "Tân Thủ Cầm Cần", NameEn = "Rookie Rod-Holder", CHA = 2 },
	{ Name = "Ngư Phủ Làng Chài", NameEn = "Village Fisher", CHA = 4 },
	{ Name = "Tay Câu Lão Luyện", NameEn = "Seasoned Angler", CHA = 7 },
	{ Name = "Cao Thủ Ngàn Cân", NameEn = "Thousand-Catty Ace", CHA = 11 },
	{ Name = "Hiệp Khách Biển Khơi", NameEn = "Knight of the Open Sea", CHA = 16 },
	{ Name = "Đại Sư Câu Cá", NameEn = "Grandmaster Angler", CHA = 22 },
	{ Name = "Tông Sư Đại Dương", NameEn = "Sage of the Ocean", CHA = 30 },
	{ Name = "Ngư Vương", NameEn = "Fisher King", CHA = 40 },
	{ Name = "Ngư Thánh", NameEn = "Saint of the Sea", CHA = 52 },
	{ Name = "Thần Câu Vạn Cân", NameEn = "God of the Ten-Thousand Catty Catch", CHA = 66 },
}

-- Bảng xếp hạng toàn server (OrderedDataStore). Tên kho = StorePrefix .. tên bảng.
Config.Leaderboard = {
	StorePrefix = "FishingGame_LB_v1_",
	Top = 10, -- số dòng mỗi bảng
	SaveInterval = 180, -- giây giữa 2 lần ghi điểm của người đang chơi (còn ghi khi rời game)
	RefreshInterval = 120, -- giây giữa 2 lần đọc lại bảng để vẽ lên bảng gỗ
	MinBudget = 8, -- chừa ít nhất chừng này lượt ngân sách DataStore cho dữ liệu người chơi
}

-- Cài đặt người chơi (lưu trong data.Settings). Âm lượng 0–1.
Config.SettingsDefaults = {
	MusicVolume = 0.7,
	SfxVolume = 1,
	ReduceEffects = false, -- giảm hạt và rung (áp dụng chung với GuiService.ReducedMotionEnabled)
	SkipSkillCutscenes = false, -- chỉ lưu cờ, chưa áp dụng
}

-- Huy hiệu (BadgeService). Tạo huy hiệu trên Creator Dashboard rồi dán ID vào đây (xem docs/BADGES.md).
-- ID = 0 thì bỏ qua.
Config.Badges = {
	FirstCatch = 0, -- lần đầu câu được cá
	WinTier5 = 0, -- thắng cá bậc 5
	WinTier8 = 0, -- thắng cá bậc 8
	WinTier10 = 0, -- thắng cá bậc 10
	Level25 = 0,
	Level50 = 0,
	Level100 = 0,
	QuestChain = 0, -- xong cả chuỗi nhiệm vụ
}

-- Chợ người chơi (MarketService, docs/MARKET.md): người chơi đăng bán vật phẩm lấy NGỌC TRAI của nhau.
-- Chợ chỉ CHUYỂN ngọc giữa người chơi và đốt một phần làm thuế, không bao giờ sinh thêm ngọc.
Config.Market = {
	Enabled = true,
	-- DataStore: <StorePrefix>Listings (tin đăng = sổ giao dịch), <StorePrefix>Mail (hộp thư theo UserId)
	-- MemoryStore SortedMap: <StorePrefix>Index (danh sách tin đang bán, sắp theo giá); MessagingService: MessageTopic
	StorePrefix = "FishingGame_Market_v1_",
	MessageTopic = "FishingGameMarket",
	TaxRate = 0.05, -- thuế (đốt bớt) trừ vào tiền người bán, tối thiểu MinTax
	MinTax = 1,
	MinPrice = 2, -- giá (ngọc) cho CẢ tin đăng
	MaxPrice = 100000,
	MaxCount = 999, -- số lượng tối đa trong một tin
	MaxListings = 8, -- số tin đang bán tối đa mỗi người
	DurationHours = 48, -- tin hết hạn sau chừng này giờ, đồ được trả về
	-- Không được bán: đồ khởi đầu miễn phí (thêm Id vào đây); đồ đang đeo luôn bị chặn; vật phẩm có NoTrade = true
	BlockedItems = { Rod_1 = true, Hook_1 = true, Armor_1 = true },
	BlockedTypes = { Quest = true },
	PageSize = 12, -- số tin mỗi trang ở tab Mua
	IndexRefresh = 15, -- giây giữa 2 lần đọc lại danh sách tin từ MemoryStore (mỗi server)
	IndexPageSize = 200, -- số tin mỗi lần GetRangeAsync (tối đa của Roblox là 200)
	IndexMaxPages = 3, -- đọc tối đa chừng này trang mỗi lần làm mới (600 tin rẻ nhất)
	SweepInterval = 60, -- giây giữa 2 lần quét tin hết hạn / giao dịch dở của người chơi đang online
	HistorySize = 30, -- số dòng lịch sử giữ trong data.Market.History
}

-- Bảng thử cho chủ game: CHỈ hiện trong Studio hoặc với UserId nằm trong Admins. Server kiểm lại ở MỌI lệnh.
Config.Dev = {
	Admins = {}, -- ví dụ { 123456789 }
	Coins = 100000, -- nút +xu
	ItemBundle = { Bait_6 = 20, GroundBait_6 = 10, Potion_Large = 5, Material_5 = 10 }, -- nút +vật phẩm
}

-- ===== Boss thế giới (WorldBossService, xem docs/WORLD_BOSS.md) =====
-- Mọi server tính cùng giờ theo os.time() (UTC) + UtcOffsetHours, nên boss đến cùng lúc ở mọi server.
Config.WorldBoss = {
	Enabled = true,
	UtcOffsetHours = 7, -- giờ Việt Nam
	Schedule = { { 12, 45 }, { 18, 0 }, { 21, 0 } }, -- { giờ, phút } boss xuất hiện mỗi ngày
	Duration = 30 * 60, -- boss ở lại bao lâu (giây); không ai hạ được thì bỏ đi
	WarningSeconds = 10 * 60, -- đếm ngược trên HUD trước khi boss đến
	-- Vị trí: Part gắn tag "WorldBossSpawn" (nếu có), không thì điểm này (mặt nước tự tìm theo vùng câu)
	Position = Vector3.new(85, 0, -70),
	JoinRadius = 45, -- quăng câu cách tâm boss trong bán kính này (ngang) thì vào trận
	MaxFightDistance = 140, -- người chơi đi xa boss quá chừng này thì rời trận
	Level = 100, -- cấp hiển thị của boss
	Length = 46, -- chiều dài mô hình (stud)
	Depth = 9, -- boss nằm dưới mặt nước bao sâu khi giao tranh
	-- Máu chung: BaseHP + mỗi người tham gia cộng HpPlayerMult * máu cá bậc 10 cùng cấp người đó
	BaseHP = 20000,
	HpPlayerMult = 6,
	-- Đòn đánh: mỗi người chịu đòn theo cấp của chính mình (cấp + DamageLevelBonus), nhân DamageMult
	DamageLevelBonus = 5,
	DamageMult = 1.2,
	-- Cân nặng boss: 10^10 .. 10^11 cân (bậc 11 của hệ cân nặng)
	MinWeight = 1e10,
	MaxWeight = 1e11,
	BasePrice = 200, -- giá bán = BasePrice * Rarities[11].PriceMult * hệ số cân nặng (~0.5–2.3 triệu xu)
	GutYield = 3, -- nguyên liệu boss (Material_11) khi mổ (+1 nếu may nhờ Sức Hút)
	-- Quà cho mọi người có gây sát thương (kể cả khi boss bỏ đi). CHỈ xu + vật phẩm, KHÔNG ngọc trai.
	-- xu = RewardBase * cấp ^ RewardLevelExponent * (RewardMin + (1 - RewardMin) * min(1, phần sát thương * số người))
	RewardBase = 120,
	RewardLevelExponent = 1.6,
	RewardMin = 0.35,
	LeftMult = 0.5, -- boss bỏ đi: quà nhân hệ số này
	-- Vật phẩm: "{T}" thay bằng bậc theo cấp người chơi (ceil(cấp / 10), 1..10)
	RewardItems = { Potion_Large = 3, ["Bait_{T}"] = 10, ["GroundBait_{T}"] = 5 },
	TopCount = 5, -- số dòng bảng top sát thương trên HUD
	-- Hiệu ứng: rung camera (FXKit.shake tự giới hạn, giảm khi bật "Giảm hiệu ứng")
	ShakeIntensity = 1.2,
	ShakeSeconds = 2.5,
	SkyFadeSeconds = 8, -- bầu trời chuyển đỏ / trở lại trong chừng này giây
}

return Config
