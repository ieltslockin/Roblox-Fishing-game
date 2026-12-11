-- Dữ liệu người chơi mẫu cho công cụ chụp giao diện.
--   "rich": người chơi giữa game — nhiều đồ, nhiều cá, đang làm nhiệm vụ (thử chữ dài, lưới đầy, cuộn).
--   "new" : người chơi mới vào — chưa chọn ngôn ngữ, chưa bắt đầu hướng dẫn (bảng chào mừng).
-- Dựng từ DataService.makeTemplate() thật rồi chỉnh thêm, chỉ số phái sinh tính bằng Formulas thật.

local Fixtures = {}

local function serverModule(Runtime, path, name)
	local module = Runtime.newInstance("ModuleScript", name)
	Runtime.State[module].Path = path
	module.Parent = Runtime.Services.ServerScriptService
	return Runtime.require(module)
end

function Fixtures.build(Runtime, profile)
	local Shared = Runtime.Services.ReplicatedStorage.Shared
	local Formulas = Runtime.require(Shared.Formulas)
	local ItemData = Runtime.require(Shared.ItemData)
	local FishData = Runtime.require(Shared.FishData)
	local QuestData = Runtime.require(Shared.QuestData)
	local SkillData = Runtime.require(Shared.SkillData)
	local DataService = serverModule(Runtime, "src/server/Services/DataService.luau", "DataService")

	local data = DataService.makeTemplate()
	local now = Runtime.EpochStart

	if profile == "new" then
		data.Settings = { Language = "", LanguageChosen = false }
	else
		data.Settings = { Language = "vi", LanguageChosen = true }
		data.Level = 24
		data.XP = 0
		data.StatPoints = 3
		data.Coins = 128450
		data.Pearls = 85
		data.Stats.STR += 12
		data.Stats.VIT += 8
		data.Stats.LUK += 15
		data.Stats.END += 4
		data.Trained.STR = 6
		data.Trained.LUK = 9
		data.Essence.CHA = 2
		data.EssenceCount = 3
		data.Tutorial = { Started = true, Step = 99, Progress = 0, Done = true, Skipped = false }
		local inventory = {
			Rod_1 = 1,
			Rod_3 = 1,
			Rod_5 = 1,
			Rod_7 = 1,
			Hook_2 = 1,
			Hook_4 = 1,
			Hook_6 = 1,
			Armor_1 = 1,
			Armor_3 = 1,
			Charm_2 = 1,
			Bait_1 = 42,
			Bait_3 = 18,
			Bait_3_Q2 = 6,
			Bait_5_Q3 = 2,
			GroundBait_1 = 12,
			GroundBait_2 = 7,
			GroundBait_4 = 3,
			GroundBait_4_Q2 = 1,
			Material_1 = 34,
			Material_2 = 21,
			Material_3 = 9,
			Material_5 = 2,
			Potion_Small = 5,
			Potion_Large = 2,
			Waste = 14,
			Wheat = 9,
			Junk_Shoe = 3,
		}
		data.Inventory = {}
		for id, count in inventory do
			if ItemData.ById[id] then
				data.Inventory[id] = count
			else
				Runtime.log("CẢNH BÁO", "fixtures: không có vật phẩm " .. id)
			end
		end
		data.Equipped = { Rod = "Rod_5", Hook = "Hook_4", Armor = "Armor_3", Charm = "Charm_2" }
		data.AttachedBait = "Bait_3"
		-- Giỏ cá: 26 con đủ độ hiếm
		local uid = 0
		local tiers = { 1, 1, 1, 2, 2, 2, 3, 3, 4, 1, 2, 5, 3, 1, 6, 2, 4, 7, 1, 3, 2, 8, 1, 2, 3, 9 }
		for index, tier in tiers do
			local species = FishData.ByTier[tier]
			if species and #species > 0 then
				local fish = species[(index % #species) + 1]
				uid += 1
				table.insert(data.FishBag, {
					Uid = "fish-" .. uid,
					Species = fish.Id,
					Tier = tier,
					Level = math.max(1, tier * 3 + index % 4),
					Weight = math.floor(((fish.MinWeight + fish.MaxWeight) / 2 * (0.6 + (index % 5) * 0.2)) * 100) / 100,
				})
				data.Codex[fish.Id] = fish.MaxWeight * 0.8
			end
		end
		for tier = 1, 4 do
			for _, fish in FishData.ByTier[tier] or {} do
				data.Codex[fish.Id] = data.Codex[fish.Id] or fish.MinWeight * 1.5
			end
		end
		data.Records = { TotalCaught = 812, TotalDefeated = 64, BestTier = 9, CoinsEarned = 402000 }
		for index, skill in SkillData.List do
			data.SkillLevels[skill.Id] = ({ 12, 7, 3, 1, 1, 1 })[index] or 1
		end
		-- Nhiệm vụ chuỗi đang làm dở
		data.Quests = { ChainIndex = 4, BountiesDone = 0 }
		local chainQuest = QuestData.Chain[4]
		if chainQuest then
			data.Quests.Active = { Id = chainQuest.Id, Progress = 0 }
		end
		data.Training = { Day = Formulas.dayIndex(now), Used = 1, Sessions = 6 }
		-- Quà ngày: đã nhận 3 ngày liên tiếp, hôm nay chưa nhận
		data.Retention = { Daily = { Last = Formulas.dayIndex(now) - 1, Streak = 3 }, Badges = {}, BestWeight = 0 }
	end

	local totals = Formulas.statTotals(data)
	local derived = Formulas.derived(data, totals)
	local payload = {
		Data = data,
		Derived = derived,
		Totals = totals,
		XPToNext = Formulas.xpToNext(data.Level),
		Premium = false,
		GamePasses = if profile == "new" then {} else { BigBag = true },
		ServerTime = now,
		BountyOptions = if QuestData.bountyUnlocked(data.Quests) and not data.Quests.Active
			then QuestData.bountyOptions(data.Level)
			else nil,
	}
	if profile ~= "new" then
		data.XP = math.floor(payload.XPToNext * 0.62)
	end
	return payload
end

return Fixtures
