-- Chuỗi song ngữ của FishingController. Khóa đầy đủ: "Fishing.<Khóa>" (xem shared/Locale.luau).

return {
	-- Chọn mồi
	NoBait = {
		vi = "Hết mồi câu! Mua ở tiệm Ông Tư hoặc chế tạo Giun Đất từ phân thải.",
		en = "Out of bait! Buy some at Old Tu's shop or craft Earthworms from waste.",
	},
	NoGroundBait = {
		vi = "Hết mồi nền! Thu phân thải ở nhà xí + gặt lúa mì rồi chế tạo ở Bàn Chế Tạo.",
		en = "Out of ground bait! Collect waste at the outhouse + harvest wheat, then craft it at the Crafting Table.",
	},

	-- Bảng kéo cá
	ReelTitle = { vi = "Đang kéo cá %s!", en = "Reeling in a %s fish!" },
	Progress = { vi = "Tiến trình", en = "Progress" },
	Tension = { vi = "Độ căng dây", en = "Line tension" },
	Stamina = { vi = "Độ bền (Bền Bỉ)", en = "Stamina (Endurance)" },
	HoldButton = { vi = "KÉO\n(giữ)", en = "REEL\n(hold)" },
	HintThrash = { vi = "🐟 CÁ ĐANG GIÃY! THẢ RA!", en = "🐟 FISH IS THRASHING! LET GO!" },
	HintDanger = { vi = "⚠ Dây sắp đứt — thả ra!", en = "⚠ Line about to snap — let go!" },
	HintTired = {
		vi = "😮‍💨 Sắp hết sức — nhả tay để hồi độ bền!",
		en = "😮‍💨 Almost exhausted — release to recover stamina!",
	},
	HintHold = {
		vi = "Giữ chuột trái / E / nút KÉO để kéo — nhả ra cho dây chùng",
		en = "Hold left click / E / REEL to pull — release to slack the line",
	},

	-- Kết quả kéo
	StatusCaught = { vi = "Kéo lên được rồi!", en = "Got it!" },
	FlashSnapped = { vi = "GÃY CẦN!", en = "ROD SNAPPED!" },
	FlashExhausted = { vi = "HẾT SỨC — BUÔNG CẦN!", en = "EXHAUSTED — DROPPED THE ROD!" },

	-- Sự kiện server
	FishDesc = { vi = "%s [%s] Lv.%d — %s", en = "%s [%s] Lv.%d — %s" },
	CastedBubbles = {
		vi = "🫧 Phao trong bọt nước — chờ cá cắn câu... (%s)",
		en = "🫧 Bobber is in the bubbles — waiting for a bite... (%s)",
	},
	CastedNoBubbles = {
		vi = "Không có bọt nước ở đây... chắc chỉ câu được rác (nhấn G rải mồi nền)",
		en = "No bubbles here... you'll probably only catch junk (press G to throw ground bait)",
	},
	BiteFlash = { vi = "CÁ CẮN CÂU!", en = "BITE!" },
	BiteFights = {
		vi = "⚠ Con cá này sẽ phản kháng! Kéo lên để giao tranh.",
		en = "⚠ This fish will fight back! Reel it in to start the fight.",
	},
	BiteReady = { vi = "Chuẩn bị kéo!", en = "Get ready to reel!" },
	HookTooWeak = {
		vi = " (Móc câu yếu hơn cá — cá giãy mạnh hơn!)",
		en = " (Your hook is weaker than the fish — it thrashes harder!)",
	},
	FightStatus = {
		vi = "Con cá phản kháng! Vào trạng thái giao tranh!",
		en = "The fish fights back! Fight started!",
	},
	ToastCaught = { vi = "🎣 Bắt được %s", en = "🎣 Caught %s" },
	ToastSnapped = {
		vi = "Gãy cần! Về tiệm Ông Tư để sửa cần câu.",
		en = "Rod snapped! Take it to Old Tu's shop to repair it.",
	},
	ToastEscaped = { vi = "Cá đã thoát mất...", en = "The fish got away..." },
	ToastCancelled = {
		vi = "Đã thu câu (mồi vẫn còn trên cần)",
		en = "Reeled in (bait is still on the hook)",
	},
	ToastInterrupted = {
		vi = "Đã thu câu vì bạn rời khỏi chỗ câu",
		en = "Reeled in because you left the fishing spot",
	},
}
