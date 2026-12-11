-- Chuỗi song ngữ cho giao diện thường trực (HUD). Khóa đầy đủ: "Hud.<Khóa>".

return {
	-- Bảng nhân vật
	Level = { vi = "Cấp %d", en = "Lv. %d" },
	XP = { vi = "KN %s / %s", en = "XP %s / %s" },
	StatPoints = { vi = "+%d điểm chỉ số!", en = "+%d stat points!" },
	HP = { vi = "Máu %d / %d", en = "HP %d / %d" },

	-- Nút menu
	MenuCharacter = { vi = "👤 Nhân vật [C]", en = "👤 Character [C]" },
	MenuBasket = { vi = "🧺 Giỏ cá [B]", en = "🧺 Fish basket [B]" },
	MenuInventory = { vi = "🎒 Túi đồ [I]", en = "🎒 Inventory [I]" },

	-- Nhiệm vụ đang làm
	QuestHeader = { vi = "Nhiệm vụ", en = "Quest" },
	QuestNone = {
		vi = "Đến gặp Bà Năm để nhận nhiệm vụ mới.",
		en = "Go see Granny Nam for a new quest.",
	},
	QuestDone = {
		vi = "✔ Hoàn thành! Quay lại gặp Bà Năm.",
		en = "✔ Complete! Return to Granny Nam.",
	},
	QuestProgress = { vi = "%s\nTiến độ: %s / %s", en = "%s\nProgress: %s / %s" },

	-- Thanh thao tác câu cá
	GroundBaitTitle = { vi = "Rải mồi nền", en = "Throw ground bait" },
	AttachTitle = { vi = "Gắn mồi", en = "Attach bait" },
	CastTitle = { vi = "Thả câu", en = "Cast" },
	ReelInTitle = { vi = "Thu câu", en = "Reel in" },
	ItemCount = { vi = "%s x%d", en = "%s x%d" },
	NoBait = { vi = "Hết mồi câu — mua/chế tạo", en = "Out of bait — buy/craft some" },
	NoGroundBait = {
		vi = "Hết mồi nền — chế tạo ở Bàn Chế Tạo",
		en = "Out of ground bait — craft it at the Crafting Table",
	},
	WaitingBite = { vi = "Đang chờ cá cắn...", en = "Waiting for a bite..." },
	RodSnapped = { vi = "Cần đã GÃY! Sửa ở tiệm", en = "Rod SNAPPED! Repair it at the store" },
	NoBaitAttached = { vi = "Chưa gắn mồi (nhấn R)", en = "No bait attached (press R)" },
	BaitAttached = { vi = "Mồi: %s", en = "Bait: %s" },
	GroundBaitTimer = {
		vi = "🫧 Bọt nước còn: %ds — thả câu vào bọt",
		en = "🫧 Bubbles left: %ds — cast into the bubbles",
	},

	LevelUp = { vi = "LÊN CẤP!", en = "LEVEL UP!" },

	-- HUD mới (to, ít chữ)
	MenuHero = { vi = "Nhân vật", en = "Hero" },
	MenuFish = { vi = "Giỏ cá", en = "Fish" },
	MenuItems = { vi = "Kho đồ", en = "Items" },
	MenuCraft = { vi = "Chế tạo", en = "Craft" },
	MenuShop = { vi = "Cửa hàng", en = "Shop" },
	MenuQuest = { vi = "Nhiệm vụ", en = "Quests" },
	MenuMap = { vi = "Bản đồ", en = "Map" },
	CastShort = { vi = "THẢ", en = "CAST" },
	ReelShort = { vi = "THU", en = "REEL" },
	PointsShort = { vi = "+%d", en = "+%d" },
	QuestNoneShort = { vi = "Gặp Bà Năm", en = "See Granny Nam" },
	QuestDoneShort = { vi = "✔ Xong! Về gặp Bà Năm", en = "✔ Done! Back to Granny Nam" },
	TapWater = { vi = "Chạm vào nước để câu", en = "Tap the water to fish" },
	ClickWater = { vi = "Bấm vào nước để câu", en = "Click the water to fish" },
	Busy = { vi = "Đang chuẩn bị...", en = "Getting ready..." },
	Seconds = { vi = "%ds", en = "%ds" },
	HoldToReel = { vi = "GIỮ", en = "HOLD" },
}
