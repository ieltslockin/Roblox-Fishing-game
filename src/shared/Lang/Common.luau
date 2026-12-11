-- Chuỗi song ngữ dùng chung. Khóa đầy đủ: "Common.<Khóa>" (xem shared/Locale.luau).

return {
	-- Ngôn ngữ
	LanguageButton = { vi = "🌐 VI", en = "🌐 EN" },
	LanguagePickTitle = {
		vi = "🌐 Chọn ngôn ngữ / Choose language",
		en = "🌐 Choose language / Chọn ngôn ngữ",
	},
	LanguagePickDesc = {
		vi = "Bạn có thể đổi lại bất cứ lúc nào bằng nút 🌐 ở góc trên.",
		en = "You can switch any time with the 🌐 button at the top.",
	},
	LanguageVietnamese = { vi = "🇻🇳 Tiếng Việt", en = "🇻🇳 Tiếng Việt" },
	LanguageEnglish = { vi = "🇬🇧 English", en = "🇬🇧 English" },
	LanguageSwitched = { vi = "Đã chuyển sang Tiếng Việt", en = "Switched to English" },

	-- Chung
	Close = { vi = "Đóng", en = "Close" },
	Cancel = { vi = "Hủy", en = "Cancel" },
	Max = { vi = "Tối đa", en = "Max" },
	Coins = { vi = "xu", en = "coins" },
	Pearls = { vi = "ngọc trai", en = "pearls" },
	LevelShort = { vi = "Cấp %d", en = "Lv. %d" },
	Seconds = { vi = "%d giây", en = "%ds" },

	-- Ô trang bị & loại vật phẩm: Locale.T("Common.Slot" .. slot), Locale.T("Common.Type" .. item.Type)
	SlotRod = { vi = "Cần câu", en = "Rod" },
	SlotHook = { vi = "Móc câu", en = "Hook" },
	SlotArmor = { vi = "Áo giáp", en = "Armor" },
	SlotCharm = { vi = "Bùa", en = "Charm" },
	TypeRod = { vi = "Cần câu", en = "Rod" },
	TypeHook = { vi = "Móc câu", en = "Hook" },
	TypeArmor = { vi = "Áo giáp", en = "Armor" },
	TypeCharm = { vi = "Bùa", en = "Charm" },
	TypeBait = { vi = "Mồi câu", en = "Bait" },
	TypeGroundBait = { vi = "Mồi nền", en = "Ground bait" },
	TypePotion = { vi = "Bình máu", en = "Potion" },
	TypeMaterial = { vi = "Nguyên liệu", en = "Material" },
	TypeGathered = { vi = "Nguyên liệu thô", en = "Raw material" },
	-- Bảng thông tin vật phẩm (ấn giữ vào vật phẩm): UI/ItemInfo.luau
	ItemEquipped = { vi = "Đang đeo", en = "Equipped" },
	ItemCraftOnly = { vi = "Chỉ chế tạo", en = "Craft only" },
	TypeJunk = { vi = "Rác", en = "Junk" },

	-- Chữ trên ProximityPrompt (phím F) — dịch phía client
	PromptShopAction = { vi = "Mua bán", en = "Trade" },
	PromptQuestAction = { vi = "Nhận nhiệm vụ", en = "Quests" },
	PromptCraftAction = { vi = "Chế tạo / Mổ cá", en = "Craft / Gut fish" },
	PromptCraftObject = { vi = "Bàn Chế Tạo", en = "Crafting Bench" },
	PromptOuthouseAction = { vi = "Thu phân thải", en = "Collect waste" },
	PromptOuthouseObject = { vi = "Nhà Xí", en = "Outhouse" },
	PromptWheatAction = { vi = "Gặt lúa mì", en = "Harvest wheat" },
	PromptWheatObject = { vi = "Lúa Mì", en = "Wheat" },
	PromptTrainingAction = { vi = "Tập luyện", en = "Train" },
	PromptTrainingObject = { vi = "Nơi tập luyện", en = "Training spot" },
}
