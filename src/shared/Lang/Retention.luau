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
	-- Chế độ quay phim (DevController / DevService "Scene", danh sách Shared/FilmScenes)
	FilmButton = { vi = "🎬", en = "🎬" },
	FilmTitle = { vi = "🎬 Chọn cảnh quay", en = "🎬 Pick a shot" },
	FilmHint = {
		vi = "Chọn cảnh là nhảy tới ngay. Nút dev tự ẩn cho khung hình sạch — bấm phím ` hoặc F2 để mở lại.",
		en = "Pick a shot to jump straight in. Dev buttons hide for a clean frame — press ` or F2 to reopen.",
	},
	FilmPlay = { vi = "Quay", en = "Go" },
	FilmModeHint = {
		vi = "F2 hoặc ` để mở / dừng. Tự động: nhân vật tự chạy hết các cảnh, game tự quay từng cảnh rồi mời lưu vào Captures.",
		en = "F2 or ` to open / stop. Auto: the character plays every shot by itself and the game records each one, then offers to save them to Captures.",
	},
	FilmAuto = { vi = "▶ TỰ ĐỘNG", en = "▶ AUTO" },
	FilmAutoDesc = {
		vi = "Chạy lần lượt các cảnh (~4 phút), nhân vật tự lái, tự đặt góc máy.",
		en = "Plays every shot in order (~4 min) with autopilot and camera angles.",
	},
	FilmManual = { vi = "☰ THỦ CÔNG", en = "☰ MANUAL" },
	FilmManualDesc = {
		vi = "Chọn từng cảnh và tự điều khiển như bình thường.",
		en = "Pick each shot and play it yourself.",
	},
	FilmRecordOn = { vi = "🔴 Quay video: BẬT", en = "🔴 Record video: ON" },
	FilmRecordOff = { vi = "⚪ Quay video: TẮT", en = "⚪ Record video: OFF" },
	FilmPickTitle = { vi = "🎬 Chọn cảnh (thủ công)", en = "🎬 Pick a shot (manual)" },
	FilmAutoStatus = { vi = "🎬 Tự động %d/%d · %s", en = "🎬 Auto %d/%d · %s" },
	FilmStopped = {
		vi = "⏹ Đã dừng quay tự động giữa chừng.",
		en = "⏹ Auto shoot stopped midway.",
	},
	FilmDoneTitle = { vi = "🎬 Quay xong", en = "🎬 Shoot finished" },
	FilmDone = { vi = "Xong %d cảnh, %d đoạn video.", en = "%d shots done, %d video clips." },
	FilmSaved = {
		vi = "Roblox đã mời lưu video vào thư viện Captures (menu Roblox → Captures).",
		en = "Roblox offered to save the videos to your Captures gallery (Roblox menu → Captures).",
	},
	FilmNoRecord = {
		vi = "Không quay được bằng Roblox (%s). Có thể Studio chưa hỗ trợ: chạy trong Roblox thật, hoặc bấm Win+Alt+R (Xbox Game Bar) để Windows quay ra file MP4.",
		en = "Roblox could not record (%s). Studio may not support it: run in the real Roblox app, or press Win+Alt+R (Xbox Game Bar) to record an MP4.",
	},
	FilmSkipped = {
		vi = "Bỏ qua %d cảnh (boss đông người cần từ 2 người chơi).",
		en = "Skipped %d shot(s) (crowded boss needs 2+ players).",
	},
	FilmError = { vi = "Lỗi: %s", en = "Error: %s" },
	FilmCueTitle = { vi = "🎬 Cảnh %d · %s", en = "🎬 Shot %d · %s" },
	FilmSection1 = { vi = "Mục 1 · Mở đầu", en = "Part 1 · Opening" },
	FilmSection4 = { vi = "Mục 4 · Game của tôi", en = "Part 4 · My game" },
	FilmSection5 = { vi = "Mục 5 · Ông Tám", en = "Part 5 · Old Man Tam" },
	FilmScene1 = { vi = "Kéo cá khổng lồ", en = "Reel in a giant fish" },
	FilmCue1 = {
		vi = "Vực Thẳm, cấp 60. Chạm vào mặt nước: ~2 giây sau cá bậc 10 khổng lồ cắn, giữ để kéo lên (không giao tranh).",
		en = "Abyss, level 60. Tap the water: a giant tier-10 fish bites in ~2s, hold to reel it in (no fight).",
	},
	FilmScene2 = { vi = "Boss thế giới đông người", en = "Crowded world boss" },
	FilmCue2 = {
		vi = "Studio: Test → Clients and Servers, 3–4 người. Cả nhóm được đưa tới mép cầu tàu trước boss: chạm nước về phía boss để vào trận.",
		en = "Studio: Test → Clients and Servers, 3–4 players. Everyone is moved to the pier facing the boss: tap the water toward it to join.",
	},
	FilmScene3 = { vi = "Ông Tám bay xuống hồ", en = "Old Man Tam flies into the lake" },
	FilmCue3 = {
		vi = "Đứng trước mặt Ông Tám. Bấm vào ông để đấm, giữ chuột để đá bay xuống hồ.",
		en = "Standing in front of Old Man Tam. Click him to punch, hold to kick him into the lake.",
	},
	FilmScene4 = { vi = "Thu phân ở nhà xí", en = "Collect waste at the outhouse" },
	FilmCue4 = {
		vi = "Đứng trước nhà xí, đã có phân sẵn. Bấm nút tương tác ở cửa để thu.",
		en = "At the outhouse, waste is ready. Press the prompt at the door to collect.",
	},
	FilmScene5 = { vi = "Gặt lúa ngoài ruộng", en = "Harvest wheat in the field" },
	FilmCue5 = {
		vi = "Đứng ở ruộng, lúa chín sẵn. Bấm nút tương tác ở cây lúa để gặt.",
		en = "In the field, wheat is ripe. Press the prompt on a plant to harvest.",
	},
	FilmScene6 = { vi = "Chế mồi nền ở Bàn Chế Tạo", en = "Craft ground bait" },
	FilmCue6 = {
		vi = "Bàn Chế Tạo, đã có phân + lúa. Bảng chế tạo mở sẵn tab Mồi nền: bấm Chế tạo.",
		en = "At the crafting table with waste + wheat. The Ground Bait tab is open: press Craft.",
	},
	FilmScene7 = {
		vi = "Chạm nước: tự rải mồi, gắn mồi, thả câu",
		en = "Tap the water: auto chum, bait, cast",
	},
	FilmCue7 = {
		vi = "Bến Cảng, có sẵn mồi. Chạm / bấm vào mặt nước rồi để nhân vật tự làm.",
		en = "Harbor, bait in the bag. Tap the water and let the character do the rest.",
	},
	FilmScene8 = { vi = "Giữ để kéo cá thường", en = "Hold to reel a normal fish" },
	FilmCue8 = {
		vi = "Chạm nước thả câu: cá cắn sau ~2 giây, giữ chuột / nút để kéo lên bờ.",
		en = "Tap the water to cast: a fish bites in ~2s, hold the mouse / button to reel it in.",
	},
	FilmScene9 = { vi = "Cá Hiếm đánh lại", en = "A Rare fish fights back" },
	FilmCue9 = {
		vi = "Cấp 30, đồ tốt. Chạm nước: cá Hiếm cắn sau ~2 giây, kéo lên là vào giao tranh và bảng hệ thống hiện lên.",
		en = "Level 30, good gear. Tap the water: a Rare fish bites in ~2s, reel it in and the fight panel appears.",
	},
	FilmScene10 = { vi = "Bảng 6 chỉ số", en = "The 6-stat panel" },
	FilmCue10 = {
		vi = "Bảng chỉ số mở sẵn (phím C). Giữ yên 3 giây cho người xem đọc.",
		en = "The stat panel is open (key C). Hold still for 3 seconds so viewers can read it.",
	},
	FilmScene11 = { vi = "Buổi tập ở Phòng Gym", en = "A Gym session" },
	FilmCue11 = {
		vi = "Đứng ở Phòng Gym, đủ xu. Bảng tập mở sẵn: bấm bắt đầu tập.",
		en = "At the Gym with plenty of coins. The training panel is open: start a session.",
	},
	FilmScene12 = { vi = "Né đòn boss ◀ ▶", en = "Dodge the boss ◀ ▶" },
	FilmCue12 = {
		vi = "Boss đã xuất hiện, bạn đứng trước boss. Chạm nước về phía boss để vào trận; khi boss ra đòn bấm ◀ ▶ (hoặc A / D).",
		en = "The boss is up and you face it. Tap the water toward it to join; when it attacks press ◀ ▶ (or A / D).",
	},
	FilmScene13 = { vi = "Câu trượt cạnh Ông Tám", en = "Miss a catch next to Old Man Tam" },
	FilmCue13 = {
		vi = "Đứng cạnh Ông Tám, có mồi. Chạm nước: cá cắn ~2 giây rồi thoát, ông chê, cá nhảy lên trêu.",
		en = "Next to Old Man Tam with bait. Tap the water: a fish bites then escapes, he heckles, the fish taunts you.",
	},
	FilmScene14 = { vi = "Đấm / đá Ông Tám", en = "Punch / kick Old Man Tam" },
	FilmCue14 = {
		vi = "Đứng trước mặt ông. Bấm = đấm (4–5 lần cho tím mặt), giữ = đá bay xuống hồ.",
		en = "In front of him. Click = punch (4–5 times to bruise him), hold = kick into the lake.",
	},
	FilmScene15 = { vi = "Ông Tám lóp ngóp bò lên bờ", en = "Old Man Tam crawls back out" },
	FilmCue15 = {
		vi = "Ông đã tím mặt sẵn và tự bị đá sau 1 giây. Quay ông ngụp lặn, bơi vào, bò lên với mắt gấu trúc.",
		en = "He is already bruised and gets kicked after 1 second. Film him splash, swim and crawl out with panda eyes.",
	},
}
