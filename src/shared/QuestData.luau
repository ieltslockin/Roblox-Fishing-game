-- Nhiệm vụ của Bà Năm (NPC giao nhiệm vụ).
-- Mở khóa sau khi xong (hoặc bỏ qua) Hướng Dẫn Khởi Đầu (TutorialData).
-- Chuỗi nhiệm vụ chạy theo thứ tự, chia 2 chương:
--   "Newbie"  Tân Thủ   — 10 nhiệm vụ dạy các hệ thống sau hướng dẫn: mồi nền cấp 2, mua đồ, nâng kỹ năng,
--                         rèn luyện, lên cấp, buôn bán, cá hiếm, đánh cá mạnh
--   "Journey" Hành Trình — mốc lớn: Biển Khơi, Sử Thi, Truyền Thuyết, Vực Thẳm, Cổ Đại, Vĩnh Hằng
-- Làm xong hết thì Bà Năm giao nhiệm vụ "Truy Nã" lặp lại.
-- Mục tiêu (Objective) dùng chung định dạng với hướng dẫn: xem Objectives.luau.
-- Phần thưởng CHỈ có xu (tiền mềm) và vật phẩm — ngọc trai (tiền cứng) chỉ có khi nạp Robux.
-- Nhiệm vụ KHÔNG thưởng kinh nghiệm — muốn lên cấp phải đánh chết cá mạnh.

local Objectives = require(script.Parent.Objectives)
local ZoneData = require(script.Parent.ZoneData)

local QuestData = {}

-- Chương của chuỗi nhiệm vụ (khóa chuỗi Lang: Quest.Chapter<Id>)
QuestData.Chapters = { "Newbie", "Journey" }

QuestData.Chain = {
	-- ===== Chương Tân Thủ =====
	{
		Id = "N01",
		Chapter = "Newbie",
		Title = "Mồi Nền Cấp 2",
		TitleEn = "Tier 2 Ground Bait",
		Desc = "Mổ cá ở Bàn Chế Tạo lấy Vảy Cá Thường, rồi chế 1 Mồi Nền cấp 2 (Vảy Cá Thường + Lúa Mì) để gọi cá Khá.",
		DescEn = "Gut fish at the Crafting Bench for Common Scales, then craft 1 Tier 2 Ground Bait (Common Scale + Wheat) to lure Uncommon fish.",
		Objective = { Type = "Craft", ItemId = "GroundBait_2", Count = 1 },
		Reward = { Coins = 150, Items = { Bait_2 = 10 } },
	},
	{
		Id = "N02",
		Chapter = "Newbie",
		Title = "Cần Câu Mới",
		TitleEn = "A New Rod",
		Desc = "Tới tiệm Ông Tư mua Cần Câu cấp 2 rồi trang bị. Cần tốt kéo cá nhanh hơn.",
		DescEn = "Visit Old Tu's shop, buy a Tier 2 Rod and equip it. A better rod reels fish in faster.",
		Objective = { Type = "Buy", ItemId = "Rod_2", Count = 1 },
		Reward = { Coins = 200, Items = { GroundBait_1 = 3 } },
	},
	{
		Id = "N03",
		Chapter = "Newbie",
		Title = "Lưỡi Câu Sắc Bén",
		TitleEn = "A Sharper Hook",
		Desc = "Mua Lưỡi Câu cấp 2 ở tiệm Ông Tư. Lưỡi tốt giữ cá chắc hơn khi kéo.",
		DescEn = "Buy a Tier 2 Hook at Old Tu's shop. A better hook holds fish tighter while reeling.",
		Objective = { Type = "Buy", ItemId = "Hook_2", Count = 1 },
		Reward = { Coins = 200, Items = { Potion_Small = 3 } },
	},
	{
		Id = "N04",
		Chapter = "Newbie",
		Title = "Chiêu Thức Sắc Hơn",
		TitleEn = "Sharper Moves",
		Desc = "Nâng cấp 1 kỹ năng chiến đấu ở tiệm Ông Tư (thẻ Kỹ Năng). Kỹ năng mạnh giúp hạ cá nhanh.",
		DescEn = "Upgrade 1 combat skill at Old Tu's shop (Skills tab). Stronger skills take fish down faster.",
		Objective = { Type = "UpgradeSkill", Count = 1 },
		Reward = { Coins = 300 },
	},
	{
		Id = "N05",
		Chapter = "Newbie",
		Title = "Buổi Tập Đầu Tiên",
		TitleEn = "The First Workout",
		Desc = "Tới Phòng Gym, Võ Đường hoặc Chỗ Ngồi Thiền (nhấn F), chọn chỉ số rồi treo máy hết một buổi tập.",
		DescEn = "Go to the Gym, the Dojo or the Meditation Spot (press F), pick your stats and idle through one session.",
		Objective = { Type = "Train", Count = 1 },
		Reward = { Coins = 400, Items = { Potion_Small = 3 } },
	},
	{
		Id = "N06",
		Chapter = "Newbie",
		Title = "Rèn Luyện Thân Thể",
		TitleEn = "Body Training",
		Desc = "Câu cá nào cũng cho kinh nghiệm; hạ gục cá phản kháng (từ Hiếm trở lên) cho nhiều hơn. Đạt cấp 5.",
		DescEn = "Every catch gives experience; defeating fish that fight back (Rare and up) gives more. Reach level 5.",
		Objective = { Type = "ReachLevel", Level = 5 },
		Reward = { Coins = 500, Items = { Bait_2 = 15 } },
	},
	{
		Id = "N07",
		Chapter = "Newbie",
		Title = "Thương Lái Tập Sự",
		TitleEn = "Apprentice Trader",
		Desc = "Bán cá cho Ông Tư để kiếm tổng cộng 3.000 xu.",
		DescEn = "Sell fish to Old Tu to earn a total of 3,000 coins.",
		Objective = { Type = "EarnCoins", Count = 3000 },
		Reward = { Coins = 800, Items = { Potion_Small = 5 } },
	},
	{
		Id = "N08",
		Chapter = "Newbie",
		Title = "Săn Cá Hiếm",
		TitleEn = "Rare Fish Hunt",
		Desc = "Bắt 2 con cá có độ hiếm từ Hiếm trở lên (cần mồi nền cấp 3+). Cá bậc cao mới phản kháng: phải giao tranh thắng mới bắt được.",
		DescEn = "Catch 2 fish of Rare tier or higher (needs Tier 3+ ground bait). Only higher-tier fish fight back: win the fight to land them.",
		Objective = { Type = "CatchFish", Count = 2, MinTier = 3 },
		Reward = { Coins = 1500, Items = { Bait_3 = 15 } },
	},
	{
		Id = "N09",
		Chapter = "Newbie",
		Title = "Ngư Dân Thực Thụ",
		TitleEn = "A True Fisher",
		Desc = "Tiếp tục câu cá và hạ gục cá phản kháng để đạt cấp 10.",
		DescEn = "Keep fishing and defeating fish that fight back to reach level 10.",
		Objective = { Type = "ReachLevel", Level = 10 },
		Reward = { Coins = 2500, Items = { Potion_Large = 2 } },
	},
	{
		Id = "N10",
		Chapter = "Newbie",
		Title = "Chiến Binh Bến Cảng",
		TitleEn = "Harbor Warrior",
		Desc = "Tốt nghiệp tân thủ: hạ gục 5 con cá từ cấp 15 trở lên.",
		DescEn = "Graduate from newbie: defeat 5 fish of level 15 or higher.",
		Objective = { Type = "DefeatFish", Count = 5, MinLevel = 15 },
		Reward = { Coins = 5000, Items = { Potion_Large = 3 } },
	},

	-- ===== Chương Hành Trình =====
	{
		Id = "J01",
		Chapter = "Journey",
		Title = "Ra Khơi",
		TitleEn = "Setting Sail",
		Desc = string.format(
			"Đạt cấp %d để được câu ở vùng Biển Khơi.",
			ZoneData.OpenSea.RequiredLevel
		),
		DescEn = string.format("Reach level %d to fish in the Open Sea.", ZoneData.OpenSea.RequiredLevel),
		Objective = { Type = "ReachLevel", Level = ZoneData.OpenSea.RequiredLevel },
		Reward = { Coins = 12000, Items = { Potion_Large = 5 } },
	},
	{
		Id = "J02",
		Chapter = "Journey",
		Title = "Thợ Săn Sử Thi",
		TitleEn = "Epic Hunter",
		Desc = "Bắt 1 con cá có độ hiếm Sử Thi trở lên.",
		DescEn = "Catch 1 fish of Epic tier or higher.",
		Objective = { Type = "CatchFish", Count = 1, MinTier = 5 },
		Reward = { Coins = 30000, Items = { Bait_5 = 20 } },
	},
	{
		Id = "J03",
		Chapter = "Journey",
		Title = "Thợ Săn Truyền Thuyết",
		TitleEn = "Legend Hunter",
		Desc = "Hạ gục 1 con cá Truyền Thuyết trở lên.",
		DescEn = "Defeat 1 fish of Legendary tier or higher.",
		Objective = { Type = "DefeatFish", Count = 1, MinTier = 6 },
		Reward = { Coins = 75000, Items = { Potion_Large = 10 } },
	},
	{
		Id = "J04",
		Chapter = "Journey",
		Title = "Xuống Vực Thẳm",
		TitleEn = "Into the Abyss",
		Desc = string.format(
			"Đạt cấp %d để được câu ở Vực Thẳm.",
			ZoneData.Abyss.RequiredLevel
		),
		DescEn = string.format("Reach level %d to fish in the Abyss.", ZoneData.Abyss.RequiredLevel),
		Objective = { Type = "ReachLevel", Level = ZoneData.Abyss.RequiredLevel },
		Reward = { Coins = 250000, Items = { Bait_7 = 20 } },
	},
	{
		Id = "J05",
		Chapter = "Journey",
		Title = "Kẻ Chinh Phục Đại Dương",
		TitleEn = "Conqueror of the Ocean",
		Desc = "Hạ gục 1 con cá độ hiếm Cổ Đại trở lên.",
		DescEn = "Defeat 1 fish of Ancient tier or higher.",
		Objective = { Type = "DefeatFish", Count = 1, MinTier = 8 },
		Reward = { Coins = 1200000, Items = { Potion_Large = 20 } },
	},
	{
		Id = "J06",
		Chapter = "Journey",
		Title = "Huyền Thoại Biển Cả",
		TitleEn = "Legend of the Sea",
		Desc = "Hạ gục 1 con cá độ hiếm Vĩnh Hằng.",
		DescEn = "Defeat 1 fish of Eternal tier.",
		Objective = { Type = "DefeatFish", Count = 1, MinTier = 10 },
		Reward = { Coins = 6000000 },
	},
}

QuestData.ById = {}
for index, quest in QuestData.Chain do
	quest.Index = index
	QuestData.ById[quest.Id] = quest
end

-- Nhiệm vụ lặp lại sau khi xong chuỗi chính, độ khó theo cấp người chơi
function QuestData.makeBounty(playerLevel)
	local minLevel = math.max(6, playerLevel - 3)
	return {
		Id = "Bounty",
		Chapter = "Bounty",
		Title = "Truy Nã Cá Dữ",
		TitleEn = "Wanted: Fierce Fish",
		Desc = string.format("Hạ gục 3 con cá từ cấp %d trở lên.", minLevel),
		DescEn = string.format("Defeat 3 fish of level %d or higher.", minLevel),
		Objective = { Type = "DefeatFish", Count = 3, MinLevel = minLevel },
		Reward = { Coins = math.floor(50 * playerLevel ^ 1.8) },
	}
end

-- Số lượng cần đạt của một mục tiêu
QuestData.targetOf = Objectives.targetOf

-- Định nghĩa của nhiệm vụ đang làm (quests = data.Quests)
function QuestData.getActiveDefinition(quests)
	local active = quests.Active
	if not active then
		return nil
	end
	if active.Id == "Bounty" then
		return active.Def
	end
	return QuestData.ById[active.Id]
end

-- Nhiệm vụ NPC đang mời nhận (nil nếu đang làm dở một nhiệm vụ)
function QuestData.getOffer(quests, playerLevel)
	if quests.Active then
		return nil
	end
	return QuestData.Chain[quests.ChainIndex] or QuestData.makeBounty(playerLevel)
end

function QuestData.isComplete(quests)
	local definition = QuestData.getActiveDefinition(quests)
	if not definition then
		return false
	end
	return quests.Active.Progress >= QuestData.targetOf(definition.Objective)
end

return QuestData
