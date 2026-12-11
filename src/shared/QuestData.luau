-- Nhiệm vụ của Bà Năm (NPC giao nhiệm vụ).
-- Mở khóa sau khi xong (hoặc bỏ qua) Hướng Dẫn Khởi Đầu (TutorialData).
-- Chuỗi nhiệm vụ chạy theo thứ tự, chia 2 chương:
--   "Newbie"  Tân Thủ   — 10 nhiệm vụ dạy các hệ thống sau hướng dẫn: mồi nền cấp 2, mua đồ, nâng kỹ năng,
--                         rèn luyện, lên cấp, buôn bán, cá hiếm, đánh cá mạnh
--   "Journey" Hành Trình — mốc lớn: Biển Khơi, Sử Thi, Truyền Thuyết, Vực Thẳm, Cổ Đại, Vĩnh Hằng
-- Làm xong hết thì Bà Năm giao nhiệm vụ "Truy Nã" lặp lại.
-- Mục tiêu (Objective) dùng chung định dạng với hướng dẫn: xem Objectives.luau.
-- Phần thưởng CHỈ có xu (tiền mềm) và vật phẩm — ngọc trai (tiền cứng) chỉ có khi nạp Robux.
-- Nhiệm vụ KHÔNG thưởng kinh nghiệm — muốn lên cấp phải câu cá và hạ cá phản kháng.

local Config = require(script.Parent.Config)
local Objectives = require(script.Parent.Objectives)
local Rarities = require(script.Parent.Rarities)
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

-- Bậc cá của lần truy nã kế tiếp: "ngẫu nhiên" 1–10 nhưng TẤT ĐỊNH theo (BountySeed, BountiesDone),
-- để client (bảng của Bà Năm) và server luôn ra cùng một bậc, mở bảng bao nhiêu lần cũng không đổi.
-- BountySeed: số ngẫu nhiên riêng của mỗi người chơi, server đặt một lần (QuestService); thiếu thì là 0.
function QuestData.bountyTier(quests)
	local function int(value)
		value = tonumber(value) or 0
		if value ~= value or value == math.huge or value == -math.huge then
			return 0
		end
		return math.floor(value) % 2147483647
	end
	local seed = int(quests and quests.BountySeed)
	local done = int(quests and quests.BountiesDone)
	-- Trộn số nguyên (LCG 2 vòng, giữ trong 2^31 để không mất chính xác của số thực)
	local x = (seed * 48271 + done * 69621 + 12345) % 2147483647
	x = (x * 48271 + 11) % 2147483647
	x = (x * 48271 + 7) % 2147483647
	return x % #Rarities + 1
end

-- Phần thưởng xu của truy nã: tăng theo cấp người chơi và theo bậc cá
function QuestData.bountyReward(playerLevel, tier)
	local bounty = Config.Bounty
	local mult = bounty.TierMult[math.clamp(tier, 1, #bounty.TierMult)]
	return math.floor(bounty.RewardBase * math.max(1, playerLevel) ^ bounty.RewardLevelExponent * mult)
end

-- Số cá cần câu cho truy nã bậc `tier`
function QuestData.bountyCount(tier)
	local counts = Config.Bounty.Counts
	return counts and counts[tier] or Config.Bounty.Count
end

-- Nhiệm vụ lặp lại sau khi xong chuỗi chính: câu N con cá đúng bậc `tier` (1–10), người chơi tự chọn bậc.
-- Cá bậc 1–2 lên bờ luôn, cá bậc >= 3 phải thắng giao tranh mới tính là câu được.
-- tier bỏ trống (client cũ) = bậc mặc định theo `quests` (QuestData.bountyTier, tất định).
function QuestData.makeBounty(playerLevel, tier, quests)
	if typeof(tier) ~= "number" or tier ~= tier or tier % 1 ~= 0 or tier < 1 or tier > #Rarities then
		tier = QuestData.bountyTier(quests)
	end
	local count = QuestData.bountyCount(tier)
	local rarity = Rarities[tier]
	return {
		Id = "Bounty",
		Chapter = "Bounty",
		Title = "Truy Nã Cá Dữ",
		TitleEn = "Wanted: Fierce Fish",
		Desc = string.format("Câu %d con cá bậc %d (%s).", count, tier, rarity.Name),
		DescEn = string.format("Catch %d tier %d fish (%s).", count, tier, rarity.NameEn),
		Objective = { Type = "CatchFish", Count = count, Tier = tier },
		Reward = { Coins = QuestData.bountyReward(playerLevel, tier) },
		Tier = tier,
	}
end

QuestData.MaxBountyTier = #Rarities

-- Bậc cá cao nhất câu được ở các vùng biển đã mở với cấp này (truy nã bậc cao hơn bị khóa)
function QuestData.reachableTier(playerLevel)
	local best = 1
	for _, zone in ZoneData do
		if type(zone) == "table" and zone.MaxTier and (playerLevel or 1) >= zone.RequiredLevel then
			best = math.max(best, zone.MaxTier)
		end
	end
	return best
end

-- Cấp cần để mở vùng biển có bậc cá này
function QuestData.tierRequiredLevel(tier)
	local best
	for _, zone in ZoneData do
		if type(zone) == "table" and zone.MaxTier and zone.MaxTier >= tier then
			best = math.min(best or math.huge, zone.RequiredLevel)
		end
	end
	return best or 1
end

-- 10 lựa chọn truy nã (bậc 1 -> 10) để người chơi chọn ở bảng của Bà Năm.
-- Bậc chưa câu được ở vùng biển đã mở: Locked = true, RequiredLevel = cấp mở vùng đó (server từ chối nhận).
function QuestData.bountyOptions(playerLevel)
	local options = {}
	local reachable = QuestData.reachableTier(playerLevel)
	for tier = 1, #Rarities do
		local option = QuestData.makeBounty(playerLevel, tier)
		option.Locked = tier > reachable
		option.RequiredLevel = QuestData.tierRequiredLevel(tier)
		options[tier] = option
	end
	return options
end

-- Truy nã đã mở chưa: xong nhiệm vụ Config.Bounty.UnlockAfterQuest của chuỗi (hoặc xong cả chuỗi)
function QuestData.bountyUnlocked(quests)
	if quests == nil then
		return false
	end
	local chainIndex = tonumber(quests.ChainIndex) or 1
	local unlockQuest = QuestData.ById[Config.Bounty.UnlockAfterQuest]
	local unlockIndex = if unlockQuest then unlockQuest.Index else #QuestData.Chain
	return chainIndex > unlockIndex or QuestData.Chain[chainIndex] == nil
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

-- Nhiệm vụ NPC đang mời nhận (nil nếu đang làm dở một nhiệm vụ).
-- tier (tùy chọn): bậc truy nã người chơi chọn. Có tier và truy nã đã mở -> truy nã bậc đó;
-- không có tier -> nhiệm vụ chuỗi kế tiếp, hết chuỗi thì truy nã bậc mặc định.
function QuestData.getOffer(quests, playerLevel, tier)
	if quests.Active then
		return nil
	end
	if tier ~= nil and QuestData.bountyUnlocked(quests) then
		return QuestData.makeBounty(playerLevel, tier, quests)
	end
	return QuestData.Chain[quests.ChainIndex] or QuestData.makeBounty(playerLevel, tier, quests)
end

function QuestData.isComplete(quests)
	local definition = QuestData.getActiveDefinition(quests)
	if not definition then
		return false
	end
	return quests.Active.Progress >= QuestData.targetOf(definition.Objective)
end

return QuestData
