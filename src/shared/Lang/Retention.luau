-- Chuỗi song ngữ cho phần giữ chân người chơi: quà đăng nhập, cài đặt, bảng xếp hạng, huy hiệu, bảng thử.
-- Khóa đầy đủ: "Retention.<Khóa>".

return {
	-- Quà đăng nhập
	DailyTitle = { vi = "Quà điểm danh", en = "Daily reward" },
	DailyDesc = {
		vi = "Vào game 7 ngày liên tục, ngày 7 thưởng lớn! Lỡ một ngày sẽ quay về ngày 1.",
		en = "Log in 7 days in a row — day 7 pays big! Miss a day and you start over at day 1.",
	},
	DayN = { vi = "Ngày %d", en = "Day %d" },
	DailyClaim = { vi = "Nhận quà", en = "Claim" },
	DailyClaimed = { vi = "Đã nhận hôm nay", en = "Claimed today" },
	DailyComeBack = {
		vi = "Mai quay lại nhận quà ngày %d nhé!",
		en = "Come back tomorrow for day %d!",
	},
	DailyToday = { vi = "Hôm nay", en = "Today" },
	DailyGot = { vi = "Quà ngày %d: %s", en = "Day %d reward: %s" },
	RewardCoins = { vi = "%s xu", en = "%s coins" },
	RewardItem = { vi = "%d %s", en = "%d %s" },
	DailyButton = { vi = "Quà", en = "Gift" },

	-- Cài đặt
	SettingsTitle = { vi = "Cài đặt", en = "Settings" },
	SettingsButton = { vi = "Cài đặt", en = "Settings" },
	Music = { vi = "Âm lượng nhạc", en = "Music volume" },
	Sfx = { vi = "Âm lượng hiệu ứng", en = "Effects volume" },
	Language = { vi = "Ngôn ngữ", en = "Language" },
	ReduceEffects = { vi = "Giảm hiệu ứng", en = "Reduce effects" },
	ReduceEffectsDesc = {
		vi = "Bớt hạt và rung màn hình (tự bật nếu máy đặt giảm chuyển động).",
		en = "Fewer particles and less screen shake (auto-on if your device reduces motion).",
	},
	SkipCutscenes = { vi = "Tắt cutscene kỹ năng", en = "Skip skill cutscenes" },
	SkipCutscenesDesc = {
		vi = "Bỏ qua đoạn phim khi tung kỹ năng.",
		en = "Skip the cinematic when you cast a skill.",
	},
	On = { vi = "BẬT", en = "ON" },
	Off = { vi = "TẮT", en = "OFF" },

	-- Bảng xếp hạng (bảng gỗ ở quảng trường)
	LbLevel = { vi = "CẤP CAO NHẤT", en = "HIGHEST LEVEL" },
	LbWeight = { vi = "CÁ NẶNG NHẤT", en = "HEAVIEST FISH" },
	LbCoins = { vi = "TỔNG XU KIẾM ĐƯỢC", en = "TOTAL COINS EARNED" },
	LbEmpty = { vi = "Chưa có ai lên bảng", en = "Nobody on the board yet" },
	LbLoading = { vi = "Đang tải...", en = "Loading..." },
	LbHeader = { vi = "BẢNG VÀNG THỊ TRẤN", en = "TOWN HALL OF FAME" },

	-- Huy hiệu
	BadgeGot = { vi = "Nhận huy hiệu: %s", en = "Badge earned: %s" },
	BadgeFirstCatch = { vi = "Cần Thủ Tập Sự", en = "Rookie Angler" },
	BadgeWinTier5 = { vi = "Thợ Săn Cá Bậc 5", en = "Tier 5 Hunter" },
	BadgeWinTier8 = { vi = "Thợ Săn Cá Bậc 8", en = "Tier 8 Hunter" },
	BadgeWinTier10 = { vi = "Thợ Săn Cá Bậc 10", en = "Tier 10 Hunter" },
	BadgeLevel25 = { vi = "Cấp 25", en = "Level 25" },
	BadgeLevel50 = { vi = "Cấp 50", en = "Level 50" },
	BadgeLevel100 = { vi = "Cấp 100", en = "Level 100" },
	BadgeQuestChain = { vi = "Hoàn Thành Chuỗi Nhiệm Vụ", en = "Quest Chain Complete" },

	-- Bảng thử (chủ game)
	DevTitle = { vi = "Bảng thử (chủ game)", en = "Dev panel (owner)" },
	DevButton = { vi = "THỬ", en = "DEV" },
	DevCoins = { vi = "+ Xu", en = "+ Coins" },
	DevLevel = { vi = "+ Cấp", en = "+ Level" },
	DevItems = { vi = "+ Vật phẩm", en = "+ Items" },
	DevTraining = { vi = "Xong buổi tập", en = "Finish training" },
	DevTutorial = { vi = "Bỏ qua hướng dẫn", en = "Skip tutorial" },
	DevReset = { vi = "Đặt lại dữ liệu", en = "Reset data" },
	DevResetConfirm = { vi = "Bấm lần nữa để xác nhận", en = "Press again to confirm" },
	DevDone = { vi = "Đã chạy lệnh: %s", en = "Ran command: %s" },
	DevDenied = { vi = "Bạn không có quyền dùng bảng thử.", en = "You can't use the dev panel." },
	DevNoTraining = {
		vi = "Không có buổi tập nào đang chạy.",
		en = "No training session is running.",
	},
}
