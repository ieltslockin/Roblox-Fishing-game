-- Chuỗi song ngữ cho bảng Nhân Vật. Khóa đầy đủ: "Character.<Khóa>" (xem shared/Locale.luau).

return {
	WindowTitle = { vi = "👤 Nhân Vật", en = "👤 Character" },
	TabStats = { vi = "Chỉ số", en = "Stats" },
	TabGear = { vi = "Trang bị", en = "Gear" },
	TabSkills = { vi = "Kỹ năng", en = "Skills" },
	TabBag = { vi = "Giỏ cá", en = "Fish basket" },
	TabItems = { vi = "Túi đồ", en = "Items" },
	TabCodex = { vi = "Bộ sưu tập", en = "Collection" },
	BagEmpty = {
		vi = "Giỏ còn trống — ra bến thả câu nào!",
		en = "Your basket is empty — go cast a line!",
	},

	-- Tab Chỉ số
	Header = {
		vi = "Cấp %d  •  Kinh nghiệm %s / %s  •  Điểm chưa cộng: %d\nNhấn [+] ở mỗi chỉ số để tăng: LÊN CẤP (+điểm) hoặc RÈN LUYỆN (+%%).",
		en = "Lv. %d  •  XP %s / %s  •  Unspent points: %d\nPress [+] on a stat to raise it: LEVEL UP (+points) or TRAINING (+%%).",
	},
	StatTitle = { vi = "%s %s: %d", en = "%s %s: %d" },
	StatBreakdown = {
		vi = "Điểm %d • Tinh hoa %d • Trang bị %d • Rèn luyện +%d%%",
		en = "Points %d • Essence %d • Gear %d • Training +%d%%",
	},
	TitleBonus = { vi = "(+%d từ danh hiệu)", en = "(+%d from title)" },
	EffectSTR = { vi = "→ Sát thương %s", en = "→ Attack %s" },
	EffectVIT = { vi = "→ Máu tối đa %s", en = "→ Max HP %s" },
	EffectEND = { vi = "→ Độ bền kéo cá %s", en = "→ Reeling stamina %s" },
	EffectINT = { vi = "→ Mana %s (hồi %.1f/giây)", en = "→ Mana %s (%.1f/s regen)" },
	EffectLUK = {
		vi = "→ May mắn %d • Chế tạo ★ %s, ★★ %s",
		en = "→ Luck %d • Crafting ★ %s, ★★ %s",
	},
	EffectCHA = {
		vi = "→ Giá bán cá x%.2f • %s cơ hội +1 nguyên liệu",
		en = "→ Fish price x%.2f • %s chance of +1 material",
	},
	PlusButton = { vi = "＋", en = "＋" },
	PlusButtonPoints = { vi = "＋ (%d)", en = "＋ (%d)" },
	Summary = {
		vi = "⚔ Sát thương %s • Chí mạng %s\n❤ Máu %s • 🛡 Giáp %d → giảm %s sát thương\n💪 Độ bền %s • 💧 Mana %s (hồi %.1f/giây)\n🍀 May mắn %d (chưa tính mồi) • 💰 Giá bán x%.2f",
		en = "⚔ Attack %s • Crit %s\n❤ HP %s • 🛡 Armor %d → %s damage reduction\n💪 Stamina %s • 💧 Mana %s (%.1f/s regen)\n🍀 Luck %d (before bait) • 💰 Sell price x%.2f",
	},
	TrainingToday = {
		vi = "🏋 Rèn luyện hôm nay: %d / %d buổi%s",
		en = "🏋 Training today: %d / %d sessions%s",
	},

	-- Hộp chọn cách tăng chỉ số
	PopupTitle = { vi = "%s Tăng %s", en = "%s Raise %s" },
	PopupCurrent = { vi = "%s: %d\n%s", en = "%s: %d\n%s" },
	LevelOptionTitle = {
		vi = "📈 Lên cấp: +%d điểm mỗi cấp (tăng theo đơn vị)",
		en = "📈 Level up: +%d points per level (flat)",
	},
	LevelOptionDesc = {
		vi = "Câu cá và hạ cá phản kháng là cách DUY NHẤT để lên cấp.\nĐiểm chưa cộng: %d",
		en = "Catching and defeating fighting fish is the ONLY way to level up.\nUnspent points: %d",
	},
	TrainOptionTitle = {
		vi = "🏋 Rèn luyện: +%d%% mỗi buổi (tăng theo %%)",
		en = "🏋 Training: +%d%% per session (percent)",
	},
	TrainOptionDesc = {
		vi = "Đang +%d%% / +%d%% • Hôm nay %d / %d buổi\nNơi tập: %s %s",
		en = "Now +%d%% / +%d%% • Today %d / %d sessions\nWhere: %s %s",
	},
	TrainMaxed = { vi = "Đã tối đa", en = "Maxed" },

	-- Tab Trang bị
	SlotEquipped = { vi = "%s đang dùng: %s", en = "%s equipped: %s" },
	Empty = { vi = "(trống)", en = "(empty)" },
	Broken = { vi = "  (GÃY)", en = "  (BROKEN)" },
	InUse = { vi = "Đang dùng", en = "Equipped" },
	Equip = { vi = "Trang bị", en = "Equip" },
	BuyMore = { vi = "Mua thêm trang bị ở tiệm Ông Tư.", en = "Buy more gear at Old Tu's store." },
	GoShop = { vi = "📍 Tới tiệm", en = "📍 Go to store" },

	-- Tab Kỹ năng
	SkillsInfo = {
		vi = "Dùng kỹ năng bằng phím 1-6 khi giao tranh. Nâng cấp kỹ năng ở tiệm Ông Tư.",
		en = "Use skills with keys 1-6 during fights. Upgrade them at Old Tu's store.",
	},
	SkillLocked = { vi = "[%d] %s 🔒 cấp %d", en = "[%d] %s 🔒 Lv. %d" },
	SkillLevel = { vi = "[%d] %s — cấp %d", en = "[%d] %s — Lv. %d" },
	SkillDesc = { vi = "%s\nTốn %d mana • Hồi chiêu %.1fs%s", en = "%s\n%d mana • %.1fs cooldown%s" },
	SkillCutscene = { vi = "  •  🎬 Cutscene", en = "  •  🎬 Cutscene" },

	-- Tab Giỏ cá
	BagInfo = {
		vi = "Giỏ cá: %d / %d con.\nBán cá ở tiệm Ông Tư để lấy xu, hoặc mổ cá ở Bàn Chế Tạo để lấy nguyên liệu (cấp nguyên liệu = độ hiếm của cá).",
		en = "Fish basket: %d / %d.\nSell fish at Old Tu's store for coins, or gut them at the Crafting Bench for materials (material tier = fish rarity).",
	},
	FishTitle = { vi = "%s  [%s]", en = "%s  [%s]" },
	FishDesc = { vi = "Lv.%d • %s • giá %s xu", en = "Lv.%d • %s • worth %s coins" },

	-- Tab Túi đồ
	GroupGathered = { vi = "Nguyên liệu thô", en = "Raw materials" },
	GroupMaterial = { vi = "Nguyên liệu mổ cá", en = "Fish materials" },
	GroupGroundBait = { vi = "Mồi nền", en = "Ground bait" },
	GroupBait = { vi = "Mồi câu", en = "Bait" },
	GroupPotion = { vi = "Bình máu", en = "Potions" },
	GroupJunk = { vi = "Linh tinh", en = "Junk" },
	ItemCount = { vi = "%s x%s", en = "%s x%s" },
	AttachedBait = { vi = "Mồi đang gắn trên cần: %s", en = "Bait on the hook: %s" },
	NoBait = { vi = "chưa có", en = "none" },
	ItemsEmpty = {
		vi = "Túi đồ trống. Thu phân thải ở nhà xí, gặt lúa mì ngoài ruộng hoặc mổ cá để có nguyên liệu.",
		en = "Your bag is empty. Collect waste at the outhouse, harvest wheat in the field, or gut fish for materials.",
	},

	-- Tab Bộ sưu tập
	CodexInfo = { vi = "Đã khám phá %d / %d loài cá.", en = "Discovered %d / %d fish species." },
	CodexBest = { vi = "Con nặng nhất: %s", en = "Heaviest: %s" },
	CodexUnknown = { vi = "Chưa câu được loài này.", en = "Not caught yet." },

	-- Bảng nhân vật mới (to, ít chữ)
	OptionLevel = { vi = "Lên cấp", en = "Level up" },
	OptionTrain = { vi = "Rèn luyện", en = "Training" },
	PointsLeft = { vi = "%d điểm", en = "%d points" },
	TodayShort = { vi = "Hôm nay: %d / %d", en = "Today: %d / %d" },
	GearEmpty = { vi = "Chưa có. Mua ở cửa hàng!", en = "None yet. Buy at the shop!" },
	SkillLevelShort = { vi = "Cấp %d", en = "Lv. %d" },
	FormActive = { vi = "Đang dùng", en = "Active" },
	FormUnlock = { vi = "cấp %d", en = "Lv. %d" },
	UpgradeSkills = { vi = "Nâng cấp kỹ năng ở cửa hàng", en = "Upgrade skills at the shop" },
	SellShort = { vi = "Bán", en = "Sell" },
	GutShort = { vi = "Mổ", en = "Gut" },
	ItemsEmptyShort = { vi = "Túi trống.", en = "Bag is empty." },
}
