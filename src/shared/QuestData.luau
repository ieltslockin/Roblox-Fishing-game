-- Nhiệm vụ của NPC giao nhiệm vụ.
-- Chuỗi nhiệm vụ chính chạy theo thứ tự; làm xong hết thì NPC giao nhiệm vụ "Truy Nã" lặp lại.
-- Objective.Type:
--   Gather        { ItemId, Count }              thu phân thải / gặt lúa mì
--   Craft         { ItemId, Count }              chế tạo vật phẩm ở Bàn Chế Tạo
--   UseGroundBait { Count }                      rải mồi nền
--   CatchFish     { Count, MinTier? }            bắt cá (kể cả cá phải đánh)
--   GutFish       { Count, MinTier? }            mổ cá lấy nguyên liệu
--   DefeatFish    { Count, MinLevel?, MinTier? } hạ gục cá phản kháng
--   ReachLevel    { Level }                      đạt cấp
--   EarnCoins     { Count }                      kiếm xu từ bán cá / đồ
--   Train         { Count }                      hoàn thành buổi tập (gym / võ đường / ngồi thiền)
-- Lưu ý: nhiệm vụ KHÔNG thưởng kinh nghiệm — muốn lên cấp phải đánh chết cá mạnh.

local ZoneData = require(script.Parent.ZoneData)

local QuestData = {}

QuestData.Chain = {
	{
		Id = "Q01",
		Title = "Mùi Của Nghề Câu",
		TitleEn = "The Smell of the Trade",
		Desc = "Mồi nền cấp 1 làm từ phân thải. Vào NHÀ XÍ cuối làng (nhấn F) để thu 2 Phân Thải.",
		DescEn = "Tier 1 ground bait is made from waste. Visit the OUTHOUSE at the edge of the village (press F) to collect 2 Waste.",
		Objective = { Type = "Gather", ItemId = "Waste", Count = 2 },
		Reward = { Coins = 50, Items = { Wheat = 2 } },
	},
	{
		Id = "Q02",
		Title = "Ruộng Lúa Mì",
		TitleEn = "The Wheat Field",
		Desc = "Ra RUỘNG LÚA MÌ cạnh nhà xí gặt 6 Lúa Mì.",
		DescEn = "Head to the WHEAT FIELD next to the outhouse and harvest 6 Wheat.",
		Objective = { Type = "Gather", ItemId = "Wheat", Count = 6 },
		Reward = { Coins = 50, Items = { Waste = 2 } },
	},
	{
		Id = "Q03",
		Title = "Nồi Mồi Đầu Tiên",
		TitleEn = "The First Batch",
		Desc = "Tới Bàn Chế Tạo cạnh bãi biển, chế 2 Mồi Nền cấp 1 (Phân Thải + Lúa Mì).",
		DescEn = "Go to the Crafting Bench by the beach and craft 2 Tier 1 Ground Bait (Waste + Wheat).",
		Objective = { Type = "Craft", ItemId = "GroundBait_1", Count = 2 },
		Reward = { Coins = 80, Items = { Bait_1 = 10 } },
	},
	{
		Id = "Q04",
		Title = "Bọt Nước Gọi Cá",
		TitleEn = "Bubbles Call the Fish",
		Desc = "Ra bến cảng, nhấn G rải mồi nền để tạo bọt nước.",
		DescEn = "Head to the harbor and press G to scatter ground bait and make bubbles.",
		Objective = { Type = "UseGroundBait", Count = 1 },
		Reward = { Coins = 80, Items = { GroundBait_1 = 2 } },
	},
	{
		Id = "Q05",
		Title = "Bước Đầu Làm Ngư Dân",
		TitleEn = "First Steps as a Fisher",
		Desc = "Gắn mồi (R), thả câu (E) VÀO BỌT NƯỚC rồi nhấp nhả để kéo. Bắt 3 con cá.",
		DescEn = "Equip bait (R), cast (E) INTO THE BUBBLES, then tap rapidly to reel. Catch 3 fish.",
		Objective = { Type = "CatchFish", Count = 3 },
		Reward = { Coins = 150, Items = { Potion_Small = 3 } },
	},
	{
		Id = "Q06",
		Title = "Con Cá Biết Cắn Trả",
		TitleEn = "The Fish That Bites Back",
		Desc = "Cá từ cấp 6 trở lên sẽ phản kháng. Né đòn (A/D) và dùng kỹ năng hạ gục 1 con.",
		DescEn = "Fish of level 6 and up fight back. Dodge attacks (A/D) and use skills to defeat 1.",
		Objective = { Type = "DefeatFish", Count = 1 },
		Reward = { Coins = 250, Pearls = 3, Items = { Potion_Small = 3 } },
	},
	{
		Id = "Q07",
		Title = "Dao Thớt Ngư Dân",
		TitleEn = "A Fisher's Cutting Board",
		Desc = "Mổ 3 con cá ở Bàn Chế Tạo để lấy nguyên liệu chế mồi nền cấp cao.",
		DescEn = "Gut 3 fish at the Crafting Bench to get materials for high-tier ground bait.",
		Objective = { Type = "GutFish", Count = 3 },
		Reward = { Coins = 200, Items = { Wheat = 4 } },
	},
	{
		Id = "Q08",
		Title = "Mồi Nền Cấp 2",
		TitleEn = "Tier 2 Ground Bait",
		Desc = "Chế 1 Mồi Nền cấp 2 (Vảy Cá Thường + Lúa Mì) để gọi cá Khá.",
		DescEn = "Craft 1 Tier 2 Ground Bait (Common Scale + Wheat) to lure Uncommon fish.",
		Objective = { Type = "Craft", ItemId = "GroundBait_2", Count = 1 },
		Reward = { Coins = 300, Pearls = 3 },
	},
	{
		Id = "Q09",
		Title = "Rèn Luyện Thân Thể",
		TitleEn = "Body Training",
		Desc = "Đánh bại cá mạnh để tích kinh nghiệm. Đạt cấp 8.",
		DescEn = "Defeat strong fish to earn experience. Reach level 8.",
		Objective = { Type = "ReachLevel", Level = 8 },
		Reward = { Coins = 600, Pearls = 5 },
	},
	{
		Id = "Q10",
		Title = "Buổi Tập Đầu Tiên",
		TitleEn = "The First Workout",
		Desc = "Tới Phòng Gym, Võ Đường hoặc Chỗ Ngồi Thiền (nhấn F), chọn 2 chỉ số rồi treo máy 15 phút.",
		DescEn = "Go to the Gym, the Dojo or the Meditation Spot (press F), pick 2 stats and idle for 15 minutes.",
		Objective = { Type = "Train", Count = 1 },
		Reward = { Coins = 400, Pearls = 5 },
	},
	{
		Id = "Q11",
		Title = "Thương Lái Tập Sự",
		TitleEn = "Apprentice Trader",
		Desc = "Bán cá cho Ông Tư để kiếm tổng cộng 3.000 xu.",
		DescEn = "Sell fish to Old Tu to earn a total of 3,000 coins.",
		Objective = { Type = "EarnCoins", Count = 3000 },
		Reward = { Coins = 500, Items = { Potion_Small = 5 } },
	},
	{
		Id = "Q12",
		Title = "Săn Cá Hiếm",
		TitleEn = "Rare Fish Hunt",
		Desc = "Bắt 2 con cá có độ hiếm từ Hiếm trở lên (cần mồi nền cấp 3+).",
		DescEn = "Catch 2 fish of Rare tier or higher (needs Tier 3+ ground bait).",
		Objective = { Type = "CatchFish", Count = 2, MinTier = 3 },
		Reward = { Coins = 1500, Pearls = 5 },
	},
	{
		Id = "Q13",
		Title = "Chiến Binh Bến Cảng",
		TitleEn = "Harbor Warrior",
		Desc = "Hạ gục 5 con cá từ cấp 15 trở lên.",
		DescEn = "Defeat 5 fish of level 15 or higher.",
		Objective = { Type = "DefeatFish", Count = 5, MinLevel = 15 },
		Reward = { Coins = 4000, Pearls = 10, Items = { Potion_Large = 3 } },
	},
	{
		Id = "Q14",
		Title = "Ra Khơi",
		TitleEn = "Setting Sail",
		Desc = string.format(
			"Đạt cấp %d để được câu ở vùng Biển Khơi.",
			ZoneData.OpenSea.RequiredLevel
		),
		DescEn = string.format("Reach level %d to fish in the Open Sea.", ZoneData.OpenSea.RequiredLevel),
		Objective = { Type = "ReachLevel", Level = ZoneData.OpenSea.RequiredLevel },
		Reward = { Coins = 10000, Pearls = 15 },
	},
	{
		Id = "Q15",
		Title = "Thợ Săn Sử Thi",
		TitleEn = "Epic Hunter",
		Desc = "Bắt 1 con cá có độ hiếm Sử Thi trở lên.",
		DescEn = "Catch 1 fish of Epic tier or higher.",
		Objective = { Type = "CatchFish", Count = 1, MinTier = 5 },
		Reward = { Coins = 25000, Pearls = 20 },
	},
	{
		Id = "Q16",
		Title = "Thợ Săn Truyền Thuyết",
		TitleEn = "Legend Hunter",
		Desc = "Hạ gục 1 con cá Truyền Thuyết trở lên.",
		DescEn = "Defeat 1 fish of Legendary tier or higher.",
		Objective = { Type = "DefeatFish", Count = 1, MinTier = 6 },
		Reward = { Coins = 60000, Pearls = 30 },
	},
	{
		Id = "Q17",
		Title = "Xuống Vực Thẳm",
		TitleEn = "Into the Abyss",
		Desc = string.format(
			"Đạt cấp %d để được câu ở Vực Thẳm.",
			ZoneData.Abyss.RequiredLevel
		),
		DescEn = string.format("Reach level %d to fish in the Abyss.", ZoneData.Abyss.RequiredLevel),
		Objective = { Type = "ReachLevel", Level = ZoneData.Abyss.RequiredLevel },
		Reward = { Coins = 200000, Pearls = 50 },
	},
	{
		Id = "Q18",
		Title = "Kẻ Chinh Phục Đại Dương",
		TitleEn = "Conqueror of the Ocean",
		Desc = "Hạ gục 1 con cá độ hiếm Cổ Đại trở lên.",
		DescEn = "Defeat 1 fish of Ancient tier or higher.",
		Objective = { Type = "DefeatFish", Count = 1, MinTier = 8 },
		Reward = { Coins = 1000000, Pearls = 100 },
	},
	{
		Id = "Q19",
		Title = "Huyền Thoại Biển Cả",
		TitleEn = "Legend of the Sea",
		Desc = "Hạ gục 1 con cá độ hiếm Vĩnh Hằng.",
		DescEn = "Defeat 1 fish of Eternal tier.",
		Objective = { Type = "DefeatFish", Count = 1, MinTier = 10 },
		Reward = { Coins = 5000000, Pearls = 300 },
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
		Title = "Truy Nã Cá Dữ",
		TitleEn = "Wanted: Fierce Fish",
		Desc = string.format("Hạ gục 3 con cá từ cấp %d trở lên.", minLevel),
		DescEn = string.format("Defeat 3 fish of level %d or higher.", minLevel),
		Objective = { Type = "DefeatFish", Count = 3, MinLevel = minLevel },
		Reward = { Coins = math.floor(40 * playerLevel ^ 1.8), Pearls = 2 },
	}
end

-- Số lượng cần đạt của một mục tiêu
function QuestData.targetOf(objective)
	if objective.Type == "ReachLevel" then
		return objective.Level
	end
	return objective.Count
end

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
