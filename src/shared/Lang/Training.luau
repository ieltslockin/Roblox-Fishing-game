-- Chuỗi song ngữ cho rèn luyện (Gym / Võ Đường / Thiền). Khóa đầy đủ: "Training.<Khóa>" (xem shared/Locale.luau).

return {
	-- Cửa sổ (client)
	WindowTitle = { vi = "🏋 Rèn Luyện", en = "🏋 Training" },
	FacilityTitle = { vi = "%s %s", en = "%s %s" },
	Intro = {
		vi = "%s\nChọn %d chỉ số, trả xu rồi ở gần đây %d phút: mỗi chỉ số +%d%% (tối đa +%d%% mỗi chỉ số).\nRèn luyện tăng theo %%, lên cấp tăng theo điểm.",
		en = "%s\nPick %d stats, pay coins, then stay nearby for %d minutes: each stat +%d%% (up to +%d%% per stat).\nTraining adds a %%, leveling up adds flat points.",
	},
	DailyStatus = {
		vi = "Hôm nay: %d / %d buổi%s • lượt mới sau %dh%02d",
		en = "Today: %d / %d sessions%s • resets in %dh%02d",
	},
	PremiumTag = { vi = " (Premium)", en = " (Premium)" },
	PremiumHint = {
		vi = " — Premium / gói tháng: %d buổi",
		en = " — Premium / monthly pass: %d sessions",
	},
	Active = { vi = "Đang tập: %s", en = "Training: %s" },
	Remaining = { vi = "Còn lại %s / %s", en = "%s / %s left" },
	ElsewhereWarning = {
		vi = "\n⚠ Buổi tập này ở %s — hãy tới đó để tiếp tục.",
		en = "\n⚠ This session is at the %s — go there to continue.",
	},
	GoThere = { vi = "📍 Tới đó", en = "📍 Go there" },
	CancelButton = { vi = "Hủy buổi tập", en = "Cancel session" },
	StatRow = { vi = "%s %s: %d", en = "%s %s: %d" },
	StatTrained = { vi = "%s\nĐã rèn luyện +%d%% / +%d%%", en = "%s\nTrained +%d%% / +%d%%" },
	Maxed = { vi = "Tối đa", en = "Maxed" },
	Selected = { vi = "✓ Đã chọn", en = "✓ Selected" },
	Choose = { vi = "Chọn", en = "Pick" },
	StartTitle = { vi = "Bắt đầu buổi tập", en = "Start session" },
	HintNoSessions = { vi = "Hôm nay đã hết lượt tập.", en = "No sessions left today." },
	HintPickMore = { vi = "Chọn thêm %d chỉ số.", en = "Pick %d more stat(s)." },
	HintReady = { vi = "Tập: %s", en = "Train: %s" },
	StartButton = { vi = "Tập  %s", en = "Train  %s" },
	And = { vi = " & ", en = " & " },

	-- HUD
	HudTraining = { vi = "%s %s: đang tập", en = "%s %s: training" },
	HudPaused = { vi = "%s %s: TẠM DỪNG — quay lại %s", en = "%s %s: PAUSED — return to the %s" },
	HudRemaining = { vi = "còn %s", en = "%s left" },

	-- Thông báo (server)
	AlreadyActive = {
		vi = "Bạn đang có một buổi tập chưa xong",
		en = "You already have a session in progress",
	},
	GoToFacility = { vi = "Hãy tới %s để tập", en = "Go to the %s to train" },
	BusyFishing = {
		vi = "Không thể tập khi đang câu cá hoặc giao tranh",
		en = "Can't train while fishing or fighting",
	},
	StatMaxed = { vi = "%s đã tập tối đa", en = "%s is fully trained" },
	PickTwoDifferent = { vi = "Hãy chọn 2 chỉ số khác nhau", en = "Pick 2 different stats" },
	DailyLimit = {
		vi = "Hôm nay bạn đã tập đủ %d/%d buổi. Quay lại sau khoảng %d giờ.",
		en = "You've used %d/%d sessions today. Come back in about %d hours.",
	},
	DailyLimitPremium = {
		vi = " Premium / gói tháng được tập %d lần/ngày.",
		en = " Premium / monthly pass gets %d sessions a day.",
	},
	NotEnoughCoins = { vi = "Cần %s xu cho một buổi tập", en = "A session costs %s coins" },
	Started = {
		vi = "Bắt đầu tập ở %s: %s & %s. Ở gần đây %d phút nhé!",
		en = "Training started at the %s: %s & %s. Stay nearby for %d minutes!",
	},
	Cancelled = {
		vi = "Đã hủy buổi tập (không hoàn lại xu và lượt tập)",
		en = "Session cancelled (coins and session not refunded)",
	},
	Completed = { vi = "Hoàn thành buổi tập ở %s: %s!", en = "Session complete at the %s: %s!" },
	StatGain = { vi = "%s +%d%%", en = "%s +%d%%" },
	LeftArea = {
		vi = "Bạn đã rời nơi tập — đồng hồ tập tạm dừng",
		en = "You left the training area — the timer is paused",
	},
	TooLate = {
		vi = "Hôm nay không còn đủ %d phút để tập xong (ngày mới sau %d phút). Hãy quay lại sau khi qua ngày mới.",
		en = "Not enough time left today to finish %d minutes of training (new day in %d minutes). Come back after the reset.",
	},
	Expired = {
		vi = "Buổi tập ở %s chưa xong khi qua ngày mới (%d%%) — tiến độ đã bị hủy, chỉ số không tăng",
		en = "Your session at the %s wasn't finished before the daily reset (%d%%) — progress lost, no stat gain",
	},

	-- Giao diện thẻ (ít chữ)
	Near = { vi = "Đang tập", en = "Training" },
	GoShort = { vi = "Tới đó", en = "Go" },
}
