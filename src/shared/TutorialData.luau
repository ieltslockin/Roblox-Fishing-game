-- Hướng Dẫn Khởi Đầu cho lần đầu vào game.
-- Ít chữ, mỗi bước một việc, có nút 📍 dịch chuyển tới đúng chỗ và phần thưởng nhỏ (chỉ xu / vật phẩm).
-- Bước 1 cho câu cá ngay (vui trước), sau đó mới dạy bán cá, thu phân, gặt lúa, chế mồi nền, cộng điểm.
-- Xong bước cuối (gặp Bà Năm) thì mở chuỗi nhiệm vụ Tân Thủ (QuestData).
--
-- Mỗi bước:
--   Id           khóa duy nhất
--   Icon         tên biểu tượng trong client UI/Icons
--   Title/En     tiêu đề rất ngắn
--   Hint/En      một dòng hướng dẫn thao tác (chuột / chạm)
--   Objective    mục tiêu (xem Objectives.luau)
--   Waypoint     điểm đến cho nút 📍 (TeleportController:Go) và mũi tên chỉ đường:
--                "Fishing" | "Shop" | "Outhouse" | "Wheat" | "Craft" | "Quest" | "Training"
--                (điểm TeleportPoint tương ứng: "Fishing_Harbor", "Shop", ...); nil = không cần đi đâu
--   Action       việc client tự làm khi tới bước này (tùy chọn): "OpenCharacter"
--   Reward       { Coins?, Items? } — KHÔNG có ngọc trai

local TutorialData = {}

TutorialData.Steps = {
	{
		Id = "Fish",
		Icon = "Fish",
		Title = "Câu con cá đầu tiên",
		TitleEn = "Catch your first fish",
		Hint = "Chạm vào mặt nước. Giữ để kéo, thả khi dây đỏ.",
		HintEn = "Tap the water. Hold to reel, let go when the line turns red.",
		Objective = { Type = "CatchFish", Count = 1 },
		Waypoint = "Fishing",
		Reward = { Coins = 50, Items = { Bait_1 = 10 } },
	},
	{
		-- Cá đầu tiên (bậc 1–2) không giao tranh, nên bước 2 là lên cấp bằng kinh nghiệm câu.
		-- Đạt sẵn cấp 2 thì TutorialService tự cho qua.
		Id = "Level",
		Icon = "Star",
		Title = "Lên cấp 2",
		TitleEn = "Reach level 2",
		Hint = "Câu thêm cá. Mỗi con cá cho kinh nghiệm; cá Hiếm trở lên sẽ đánh trả.",
		HintEn = "Keep fishing. Every fish gives XP; Rare and higher fish fight back.",
		Objective = { Type = "ReachLevel", Level = 2 },
		Waypoint = "Fishing",
		Reward = { Coins = 100, Items = { Potion_Small = 2 } },
	},
	{
		Id = "Sell",
		Icon = "Coin",
		Title = "Bán cá",
		TitleEn = "Sell fish",
		Hint = "Gặp Ông Tư, bấm Bán.",
		HintEn = "Talk to Old Tu, tap Sell.",
		Objective = { Type = "SellFish", Count = 1 },
		Waypoint = "Shop",
		Reward = { Coins = 100 },
	},
	{
		Id = "Waste",
		Icon = "Waste",
		Title = "Thu phân",
		TitleEn = "Collect waste",
		Hint = "Bấm vào nhà xí để lấy 2 phân.",
		HintEn = "Tap the outhouse to get 2 waste.",
		Objective = { Type = "Gather", ItemId = "Waste", Count = 2 },
		Waypoint = "Outhouse",
		Reward = { Coins = 50 },
	},
	{
		Id = "Wheat",
		Icon = "Wheat",
		Title = "Gặt lúa",
		TitleEn = "Harvest wheat",
		Hint = "Bấm vào khóm lúa để gặt 2 lúa.",
		HintEn = "Tap the wheat to harvest 2.",
		Objective = { Type = "Gather", ItemId = "Wheat", Count = 2 },
		Waypoint = "Wheat",
		Reward = { Coins = 50 },
	},
	{
		Id = "Craft",
		Icon = "GroundBait",
		Title = "Chế mồi nền",
		TitleEn = "Craft ground bait",
		Hint = "Ở Bàn Chế Tạo: 2 phân + 2 lúa = 2 mồi nền.",
		HintEn = "At the Crafting Bench: 2 waste + 2 wheat = 2 ground bait.",
		Objective = { Type = "Craft", ItemId = "GroundBait_1", Count = 1 },
		Waypoint = "Craft",
		Reward = { Items = { GroundBait_1 = 3 } },
	},
	{
		Id = "Stat",
		Icon = "Character",
		Title = "Cộng điểm",
		TitleEn = "Spend a point",
		Hint = "Mở Nhân Vật, bấm ＋ ở một chỉ số.",
		HintEn = "Open Character, tap ＋ on a stat.",
		Objective = { Type = "AllocateStat", Count = 1 },
		Action = "OpenCharacter",
		Reward = { Coins = 100 },
	},
	{
		Id = "Quest",
		Icon = "Quest",
		Title = "Gặp Bà Năm",
		TitleEn = "Meet Granny Nam",
		Hint = "Bà Năm có nhiệm vụ thưởng xu.",
		HintEn = "Granny Nam has quests that pay coins.",
		Objective = { Type = "Interact", Interaction = "Quest" },
		Waypoint = "Quest",
		Reward = { Coins = 300, Items = { Potion_Small = 3 } },
	},
}

TutorialData.ById = {}
for index, step in TutorialData.Steps do
	step.Index = index
	TutorialData.ById[step.Id] = step
end

-- Bước đang làm (tutorial = data.Tutorial), nil nếu đã xong
function TutorialData.current(tutorial)
	if not tutorial or tutorial.Done then
		return nil
	end
	return TutorialData.Steps[tutorial.Step]
end

return TutorialData
