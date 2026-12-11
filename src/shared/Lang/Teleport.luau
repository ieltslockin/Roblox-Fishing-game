-- Chuỗi song ngữ cho dịch chuyển nhanh. Khóa đầy đủ: "Teleport.<Khóa>" (xem shared/Locale.luau).

return {
	Cooldown = {
		vi = "Chờ %d giây để dịch chuyển tiếp",
		en = "Wait %ds before teleporting again",
	},
	Busy = {
		vi = "Không thể dịch chuyển khi đang kéo cá hoặc giao tranh",
		en = "Can't teleport while reeling or fighting",
	},
	NotFound = { vi = "Không tìm thấy nơi này trên bản đồ", en = "That place isn't on the map" },

	ArrivedFishing = {
		vi = "📍 %s — rải mồi nền (G), gắn mồi (R), thả câu (E). Hạ cá phản kháng để lên cấp!",
		en = "📍 %s — ground bait (G), bait (R), cast (E). Defeat fighting fish to level up!",
	},
	TierLocked = {
		vi = "Cá %s sống ở %s (cần cấp %d). Tạm đưa bạn tới vùng tốt nhất hiện có.",
		en = "%s fish live in %s (requires Lv. %d). Sent you to the best zone you can reach.",
	},
	MaterialHint = {
		vi = "Nguyên liệu cấp %d: câu cá %s rồi mổ ở Bàn Chế Tạo (cần mồi nền cấp %d trở lên).",
		en = "Tier %d material: catch %s fish, then gut them at the Crafting Bench (needs ground bait tier %d+).",
	},
	ArrivedTraining = {
		vi = "📍 %s %s — nhấn F gặp huấn luyện viên để bắt đầu buổi tập.",
		en = "📍 %s %s — press F to talk to the trainer and start a session.",
	},
	ArrivedOuthouse = {
		vi = "📍 Nhà xí — giữ F để thu phân thải 💩",
		en = "📍 Outhouse — hold F to collect waste 💩",
	},
	ArrivedWheat = {
		vi = "📍 Ruộng lúa mì — giữ F ở từng khóm lúa để gặt 🌾",
		en = "📍 Wheat field — hold F at each plant to harvest 🌾",
	},
	ArrivedShop = {
		vi = "📍 Tiệm của Ông Tư — nhấn F để mua bán",
		en = "📍 Old Tu's store — press F to trade",
	},
	ArrivedQuest = {
		vi = "📍 Bà Năm — nhấn F để nhận nhiệm vụ",
		en = "📍 Granny Nam — press F for quests",
	},
	ArrivedCraft = {
		vi = "📍 Bàn Chế Tạo — nhấn F để chế tạo / mổ cá",
		en = "📍 Crafting Bench — press F to craft / gut fish",
	},

	-- Client
	Fading = { vi = "Đang dịch chuyển...", en = "Teleporting..." },
	GoFishing = { vi = "🎣 Đi câu cá", en = "🎣 Go fishing" },
	GoTo = { vi = "📍 Tới %s", en = "📍 Go to %s" },
	GoGetWaste = { vi = "📍 Phân", en = "📍 Waste" },
	GoGetWheat = { vi = "📍 Lúa", en = "📍 Wheat" },
	GoGetMaterial = { vi = "📍 Câu cá %s", en = "📍 Fish %s" },
	GoGetShort = { vi = "📍 Đi lấy", en = "📍 Go get" },

	-- Bản đồ
	MapTitle = { vi = "Bản đồ", en = "Map" },
	NeedLevel = { vi = "Cần cấp %d", en = "Needs Lv. %d" },
	MaxRarity = { vi = "Cá tới hạng %d", en = "Fish up to tier %d" },
	PlaceShop = { vi = "Cửa hàng", en = "Shop" },
	PlaceCraft = { vi = "Bàn chế tạo", en = "Crafting" },
	PlaceQuest = { vi = "Bà Năm", en = "Granny Nam" },
	PlaceOuthouse = { vi = "Nhà xí", en = "Outhouse" },
	PlaceWheat = { vi = "Ruộng lúa", en = "Wheat field" },
}
