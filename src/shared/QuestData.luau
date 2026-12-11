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

local QuestData = {}

QuestData.Chain = {
	{
		Id = "Q01",
		Title = "Mùi Của Nghề Câu",
		Desc = "Mồi nền cấp 1 làm từ phân thải. Vào NHÀ XÍ cuối làng (nhấn F) để thu 2 Phân Thải.",
		Objective = { Type = "Gather", ItemId = "Waste", Count = 2 },
		Reward = { Coins = 50, Items = { Wheat = 2 } },
	},
	{
		Id = "Q02",
		Title = "Ruộng Lúa Mì",
		Desc = "Ra RUỘNG LÚA MÌ cạnh nhà xí gặt 6 Lúa Mì.",
		Objective = { Type = "Gather", ItemId = "Wheat", Count = 6 },
		Reward = { Coins = 50, Items = { Waste = 2 } },
	},
	{
		Id = "Q03",
		Title = "Nồi Mồi Đầu Tiên",
		Desc = "Tới Bàn Chế Tạo cạnh bãi biển, chế 2 Mồi Nền cấp 1 (Phân Thải + Lúa Mì).",
		Objective = { Type = "Craft", ItemId = "GroundBait_1", Count = 2 },
		Reward = { Coins = 80, Items = { Bait_1 = 10 } },
	},
	{
		Id = "Q04",
		Title = "Bọt Nước Gọi Cá",
		Desc = "Ra bến cảng, nhấn G rải mồi nền để tạo bọt nước.",
		Objective = { Type = "UseGroundBait", Count = 1 },
		Reward = { Coins = 80, Items = { GroundBait_1 = 2 } },
	},
	{
		Id = "Q05",
		Title = "Bước Đầu Làm Ngư Dân",
		Desc = "Gắn mồi (R), thả câu (E) VÀO BỌT NƯỚC rồi nhấp nhả để kéo. Bắt 3 con cá.",
		Objective = { Type = "CatchFish", Count = 3 },
		Reward = { Coins = 150, Items = { Potion_Small = 3 } },
	},
	{
		Id = "Q06",
		Title = "Con Cá Biết Cắn Trả",
		Desc = "Cá từ cấp 6 trở lên sẽ phản kháng. Né đòn (A/D) và dùng kỹ năng hạ gục 1 con.",
		Objective = { Type = "DefeatFish", Count = 1 },
		Reward = { Coins = 250, Pearls = 3, Items = { Potion_Small = 3 } },
	},
	{
		Id = "Q07",
		Title = "Dao Thớt Ngư Dân",
		Desc = "Mổ 3 con cá ở Bàn Chế Tạo để lấy nguyên liệu chế mồi nền cấp cao.",
		Objective = { Type = "GutFish", Count = 3 },
		Reward = { Coins = 200, Items = { Wheat = 4 } },
	},
	{
		Id = "Q08",
		Title = "Mồi Nền Cấp 2",
		Desc = "Chế 1 Mồi Nền cấp 2 (Vảy Cá Thường + Lúa Mì) để gọi cá Khá.",
		Objective = { Type = "Craft", ItemId = "GroundBait_2", Count = 1 },
		Reward = { Coins = 300, Pearls = 3 },
	},
	{
		Id = "Q09",
		Title = "Rèn Luyện Thân Thể",
		Desc = "Đánh bại cá mạnh để tích kinh nghiệm. Đạt cấp 8.",
		Objective = { Type = "ReachLevel", Level = 8 },
		Reward = { Coins = 600, Pearls = 5 },
	},
	{
		Id = "Q10",
		Title = "Buổi Tập Đầu Tiên",
		Desc = "Tới Phòng Gym, Võ Đường hoặc Chỗ Ngồi Thiền (nhấn F), chọn 2 chỉ số rồi treo máy 15 phút.",
		Objective = { Type = "Train", Count = 1 },
		Reward = { Coins = 400, Pearls = 5 },
	},
	{
		Id = "Q11",
		Title = "Thương Lái Tập Sự",
		Desc = "Bán cá cho Ông Tư để kiếm tổng cộng 3.000 xu.",
		Objective = { Type = "EarnCoins", Count = 3000 },
		Reward = { Coins = 500, Items = { Potion_Small = 5 } },
	},
	{
		Id = "Q12",
		Title = "Săn Cá Hiếm",
		Desc = "Bắt 2 con cá có độ hiếm từ Hiếm trở lên (cần mồi nền cấp 3+).",
		Objective = { Type = "CatchFish", Count = 2, MinTier = 3 },
		Reward = { Coins = 1500, Pearls = 5 },
	},
	{
		Id = "Q13",
		Title = "Chiến Binh Bến Cảng",
		Desc = "Hạ gục 5 con cá từ cấp 15 trở lên.",
		Objective = { Type = "DefeatFish", Count = 5, MinLevel = 15 },
		Reward = { Coins = 4000, Pearls = 10, Items = { Potion_Large = 3 } },
	},
	{
		Id = "Q14",
		Title = "Ra Khơi",
		Desc = "Đạt cấp 25 để được câu ở vùng Biển Khơi.",
		Objective = { Type = "ReachLevel", Level = 25 },
		Reward = { Coins = 10000, Pearls = 15 },
	},
	{
		Id = "Q15",
		Title = "Thợ Săn Sử Thi",
		Desc = "Bắt 1 con cá có độ hiếm Sử Thi trở lên.",
		Objective = { Type = "CatchFish", Count = 1, MinTier = 5 },
		Reward = { Coins = 25000, Pearls = 20 },
	},
	{
		Id = "Q16",
		Title = "Thợ Săn Truyền Thuyết",
		Desc = "Hạ gục 1 con cá Truyền Thuyết trở lên.",
		Objective = { Type = "DefeatFish", Count = 1, MinTier = 6 },
		Reward = { Coins = 60000, Pearls = 30 },
	},
	{
		Id = "Q17",
		Title = "Xuống Vực Thẳm",
		Desc = "Đạt cấp 55 để được câu ở Vực Thẳm.",
		Objective = { Type = "ReachLevel", Level = 55 },
		Reward = { Coins = 200000, Pearls = 50 },
	},
	{
		Id = "Q18",
		Title = "Kẻ Chinh Phục Đại Dương",
		Desc = "Hạ gục 1 con cá độ hiếm Cổ Đại trở lên.",
		Objective = { Type = "DefeatFish", Count = 1, MinTier = 8 },
		Reward = { Coins = 1000000, Pearls = 100 },
	},
	{
		Id = "Q19",
		Title = "Huyền Thoại Biển Cả",
		Desc = "Hạ gục 1 con cá độ hiếm Vĩnh Hằng.",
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
		Desc = string.format("Hạ gục 3 con cá từ cấp %d trở lên.", minLevel),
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
