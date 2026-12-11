-- Chuỗi song ngữ cho chữ trên map (biển hiệu, bảng tên). Khóa đầy đủ: "World.<Khóa>" (xem shared/Locale.luau).
-- Phần đồ họa gắn attribute "LocKey" = "World.<Khóa>" lên TextLabel; LanguageController tự dịch phía client.

return {
	Outhouse = { vi = "🚽 NHÀ XÍ (thu phân thải)", en = "🚽 OUTHOUSE (collect waste)" },
	WheatField = { vi = "🌾 RUỘNG LÚA MÌ", en = "🌾 WHEAT FIELD" },
	CraftSign = { vi = "BÀN CHẾ TẠO & THỚT MỔ CÁ", en = "CRAFTING BENCH & GUTTING BOARD" },
	QuestBoard = { vi = "📜 BẢNG NHIỆM VỤ", en = "📜 QUEST BOARD" },
	GuideBoard = {
		vi = "THỊ TRẤN VEN BIỂN\nG: rải mồi nền (tạo BỌT NƯỚC) • R: gắn mồi • E: thả câu vào bọt\nKhông có bọt nước = chỉ câu được giày!\nNhà xí + ruộng lúa → mồi nền cấp 1 (Bàn Chế Tạo)\nMổ cá → nguyên liệu mồi cấp cao • Giữ/nhả để kéo cá\nA/D né đòn • 1-6 dùng kỹ năng",
		en = "SEASIDE TOWN\nG: ground bait (makes BUBBLES) • R: attach bait • E: cast into the bubbles\nNo bubbles = you only catch shoes!\nOuthouse + wheat field → tier 1 ground bait (Crafting Bench)\nGut fish → materials for better bait • Hold/release to reel\nA/D dodge • 1-6 skills",
	},
	ServicePond = { vi = "HỒ CÂU DỊCH VỤ ANH PHÁT", en = "ANH PHAT'S FISHING POND" },
}
