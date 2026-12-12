-- Chạy toàn bộ kiểm thử: lune run tests/run
local Loader = require("./loader")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print("✗ " .. name .. ": " .. tostring(err))
	end
end

local function check(condition, message)
	if not condition then
		error(message, 2)
	end
end

local MODULES = {
	"Config",
	"Util",
	"Rarities",
	"FishData",
	"ItemData",
	"CraftData",
	"SkillData",
	"FishAttackData",
	"ZoneData",
	"Objectives",
	"QuestData",
	"TutorialData",
	"Formulas",
	"ReelSim",
	"Locale",
	"Guard",
	"RateLimit",
	"RetentionData",
	"MarketRules",
	"NpcFunRules",
	"FilmScenes",
}
for _, name in MODULES do
	test("nạp module " .. name, function()
		Loader.shared(name)
	end)
end

local Config = Loader.shared("Config")
local Rarities = Loader.shared("Rarities")
local FishData = Loader.shared("FishData")
local ItemData = Loader.shared("ItemData")
local CraftData = Loader.shared("CraftData")
local QuestData = Loader.shared("QuestData")
local Objectives = Loader.shared("Objectives")
local TutorialData = Loader.shared("TutorialData")
local ReelSim = Loader.shared("ReelSim")

test("10 độ hiếm, mỗi độ hiếm có cá", function()
	check(#Rarities == 10, "cần 10 độ hiếm")
	for tier = 1, 10 do
		check(
			FishData.ByTier[tier] and #FishData.ByTier[tier] > 0,
			"độ hiếm " .. tier .. " chưa có cá"
		)
	end
	for _, species in FishData.List do
		check(species.MinWeight < species.MaxWeight, species.Id .. ": MinWeight phải < MaxWeight")
		check(species.BasePrice > 0 and species.Length > 0, species.Id .. ": thiếu BasePrice/Length")
	end
end)

test("10 cấp cho cần, móc, mồi, mồi nền, nguyên liệu", function()
	for _, prefix in { "Rod_", "Hook_", "Bait_", "GroundBait_", "Material_" } do
		for tier = 1, 10 do
			local item = ItemData.ById[prefix .. tier]
			check(item ~= nil, "thiếu " .. prefix .. tier)
			check(item.Tier == tier, prefix .. tier .. " sai Tier")
		end
	end
end)

test("công thức chế tạo tham chiếu vật phẩm hợp lệ", function()
	for _, recipe in CraftData.List do
		check(ItemData.ById[recipe.Output.ItemId], recipe.Id .. ": output không tồn tại")
		for _, input in recipe.Inputs do
			check(
				ItemData.ById[input.ItemId],
				recipe.Id .. ": input " .. input.ItemId .. " không tồn tại"
			)
		end
	end
	check(CraftData.ById.GroundBait_1, "thiếu công thức mồi nền cấp 1")
end)

test("vật phẩm khởi đầu & phần thưởng nhiệm vụ hợp lệ", function()
	for itemId in Config.StartingItems do
		check(ItemData.ById[itemId], "StartingItems: " .. itemId)
	end
	for slot, itemId in Config.StartingEquipment do
		check(ItemData.ById[itemId] and ItemData.ById[itemId].Type == slot, "StartingEquipment: " .. slot)
	end
	for _, quest in QuestData.Chain do
		for itemId in (quest.Reward.Items or {}) do
			check(ItemData.ById[itemId], quest.Id .. ": phần thưởng " .. itemId)
		end
		local objective = quest.Objective
		if objective.ItemId then
			check(ItemData.ById[objective.ItemId], quest.Id .. ": mục tiêu " .. objective.ItemId)
		end
	end
end)

test("ReelSim tất định (server phát lại ra cùng kết quả)", function()
	local params = ReelSim.makeParams(5, 1.3, 0.2)
	local toggles = { 1, 40, 70, 120, 160, 220, 260, 330 }
	local a, stepsA = ReelSim.replay(params, 12345, toggles)
	local b, stepsB = ReelSim.replay(params, 12345, toggles)
	check(a == b and stepsA == stepsB, "kết quả phát lại khác nhau")
end)

local Formulas = Loader.shared("Formulas")
local SkillData = Loader.shared("SkillData")
local FishAttackData = Loader.shared("FishAttackData")

local function sampleData(stats)
	local zero = {}
	for _, stat in Config.StatOrder do
		zero[stat] = 0
	end
	local base = table.clone(zero)
	for stat, value in stats or {} do
		base[stat] = value
	end
	return {
		Level = 10,
		Stats = base,
		Trained = table.clone(zero),
		Essence = table.clone(zero),
		Equipped = table.clone(Config.StartingEquipment),
	}
end

test("mồi câu & mồi nền có 3 chất lượng, hàng ★ chỉ có từ chế tạo", function()
	for _, prefix in { "Bait_", "GroundBait_" } do
		for tier = 1, 10 do
			local baseId = prefix .. tier
			local previousLuck = -1
			for quality = 1, #ItemData.Qualities do
				local id = ItemData.qualityVariant(baseId, quality)
				local item = ItemData.ById[id]
				check(item ~= nil, "thiếu " .. id)
				check(item.BaseId == baseId and item.Quality == quality, id .. ": sai BaseId/Quality")
				check(item.Luck >= previousLuck, id .. ": may mắn phải tăng theo chất lượng")
				previousLuck = item.Luck
				if quality > 1 then
					check(item.Price == nil, id .. ": hàng chất lượng cao không bán ở tiệm")
				end
				if item.Type == "GroundBait" then
					check((item.Duration or 0) > 0, id .. ": mồi nền thiếu Duration")
				end
			end
		end
	end
end)

test("May Mắn tăng tỉ lệ chế tạo chất lượng cao", function()
	local previousFine, previousPerfect = -1, -1
	for _, luck in { 0, 50, 200, 1000, 10000 } do
		local fine, perfect = Formulas.craftQualityChances(luck)
		check(fine >= previousFine and perfect >= previousPerfect, "tỉ lệ phải tăng theo may mắn")
		check(fine + perfect < 1, "tổng tỉ lệ phải < 100%")
		previousFine, previousPerfect = fine, perfect
	end
	local seed = 7
	local function rng()
		seed = (seed * 48271) % 2147483647
		return seed / 2147483647
	end
	for _ = 1, 200 do
		local quality = Formulas.rollCraftQuality(300, rng)
		check(quality >= 1 and quality <= 3, "chất lượng ngoài khoảng 1-3")
	end
end)

test("6 chỉ số quyết định đúng chỉ số phái sinh", function()
	local base = Formulas.derived(sampleData())
	local checks = {
		STR = "ATK",
		VIT = "MaxHP",
		END = "MaxStamina",
		INT = "MaxMana",
		CHA = "SellMultiplier",
	}
	for stat, field in checks do
		local boosted = Formulas.derived(sampleData({ [stat] = 50 }))
		check(boosted[field] > base[field], stat .. " phải tăng " .. field)
	end
	local lucky = Formulas.derived(sampleData({ LUK = 50 }))
	check(lucky.Luck == base.Luck + 50, "LUK phải cộng vào Luck")
	local charming = Formulas.derived(sampleData({ CHA = 100000 }))
	check(charming.SellMultiplier < 1 + Config.Derived.SellBonusMax + 1e-9, "giá bán phải có trần")
	check(charming.GutBonusChance < 1, "cơ hội thêm nguyên liệu phải < 100%")
end)

test("rèn luyện: đổi ngày lúc 0h giờ Việt Nam, giới hạn theo Premium", function()
	local offset = Config.Training.ResetUtcOffsetHours * 3600
	local midnight = 86400 * 20000 - offset -- 0h giờ VN của một ngày bất kỳ
	check(
		Formulas.dayIndex(midnight - 1) + 1 == Formulas.dayIndex(midnight),
		"phải sang ngày mới đúng 0h"
	)
	check(Formulas.secondsUntilReset(midnight) == 86400, "vừa qua 0h thì còn 24h")
	check(Formulas.secondsUntilReset(midnight - 1) == 1, "1 giây trước 0h")
	check(Formulas.trainingDailyLimit(false) == Config.Training.DailyFree, "giới hạn thường")
	check(Formulas.trainingDailyLimit(true) == Config.Training.DailyPremium, "giới hạn Premium")
	check(
		Config.Training.DailyPremium > Config.Training.DailyFree,
		"Premium phải được tập nhiều hơn"
	)
	check(Formulas.trainingCost(50) > Formulas.trainingCost(1), "giá tập tăng theo cấp")
	for _, id in Config.Training.FacilityOrder do
		check(Config.Training.Facilities[id], "thiếu nơi tập " .. id)
	end
end)

test(
	"rèn luyện: buổi tập dở dang hết ngày thì bị hủy, không cho bắt đầu khi không kịp",
	function()
		local offset = Config.Training.ResetUtcOffsetHours * 3600
		local midnight = 86400 * 20000 - offset
		local duration = Config.Training.Duration
		check(Formulas.trainingFitsToday(midnight), "đầu ngày phải tập được")
		check(Formulas.trainingFitsToday(midnight - duration), "còn đúng Duration giây vẫn kịp")
		check(not Formulas.trainingFitsToday(midnight - duration + 1), "thiếu 1 giây thì không kịp")
		check(not Formulas.trainingFitsToday(midnight - 1), "1 giây trước 0h không kịp")
		local startDay = Formulas.dayIndex(midnight - duration - 60)
		check(not Formulas.trainingExpired(startDay, midnight - 1), "cùng ngày thì chưa hết hạn")
		check(Formulas.trainingExpired(startDay, midnight), "qua 0h thì hết hạn")
		check(Formulas.trainingExpired(startDay, midnight + 3 * 86400), "nhiều ngày sau vẫn hết hạn")
		check(
			not Formulas.trainingExpired(nil, midnight),
			"dữ liệu cũ (chưa có Day) không bị hủy ngay"
		)
		-- Mọi lúc bắt đầu hợp lệ đều xong kịp trong ngày nếu treo máy liên tục
		for t = midnight - 86400, midnight - 1, 97 do
			if Formulas.trainingFitsToday(t) then
				check(
					Formulas.dayIndex(t + duration - 1) == Formulas.dayIndex(t),
					"bắt đầu lúc " .. t .. " không kịp"
				)
			end
		end
	end
)

test("cá bậc 1–2 không phản kháng, từ bậc 3 phải giao tranh; kinh nghiệm câu", function()
	check(Config.Fishing.FightMinTier == 3, "cá từ bậc 3 mới phản kháng")
	check(not Formulas.fishFights(1) and not Formulas.fishFights(2), "bậc 1–2 không phản kháng")
	for tier = 3, 10 do
		check(Formulas.fishFights(tier), "bậc " .. tier .. " phải phản kháng")
	end
	-- Theo bậc, không theo cấp: cá bậc 2 cấp 16 vẫn không phản kháng
	local _, maxLevel2 = Formulas.fishLevelRange(2)
	check(maxLevel2 >= 6 and not Formulas.fishFights(2), "bậc 2 cấp cao vẫn không phản kháng")
	local multiplier = Config.Fishing.CatchXpMultiplier
	for level = 1, 16 do
		for playerLevel = 1, 40, 13 do
			local tier = if level <= 8 then 1 else 2
			local xp = Formulas.catchXpReward(level, playerLevel, tier)
			local full = Formulas.xpReward(level, playerLevel, tier)
			if multiplier > 0 then
				check(xp == math.max(1, math.floor(full * multiplier)), "catchXpReward sai công thức")
				check(
					xp >= 1 and xp <= math.max(1, full),
					"kinh nghiệm câu phải trong [1, kinh nghiệm hạ cá]"
				)
			else
				check(xp == 0, "hệ số 0 thì không có kinh nghiệm câu")
			end
		end
	end
	local old = Config.Fishing.CatchXpMultiplier
	Config.Fishing.CatchXpMultiplier = 0
	check(Formulas.catchXpReward(10, 1) == 0, "hệ số 0 -> 0 XP")
	Config.Fishing.CatchXpMultiplier = old
end)

test("kinh nghiệm cá tăng nghiêm ngặt theo bậc khi cùng cấp", function()
	local mults = Config.Balance.FishXpTierMult
	check(#mults == 10, "cần hệ số cho đủ 10 bậc")
	for tier = 2, 10 do
		check(
			mults[tier] > mults[tier - 1],
			"hệ số bậc " .. tier .. " phải lớn hơn bậc trước"
		)
	end
	check(mults[10] >= 3 * mults[1], "bậc 10 phải nhiều hơn hẳn bậc 1")
	for level = 1, Config.MaxLevel do
		for tier = 2, 10 do
			local lower = Formulas.xpReward(level, level, tier - 1)
			local higher = Formulas.xpReward(level, level, tier)
			check(
				higher > lower,
				string.format(
					"cấp %d: bậc %d (%d) phải > bậc %d (%d)",
					level,
					tier,
					higher,
					tier - 1,
					lower
				)
			)
			check(
				Formulas.catchXpReward(level, level, tier) >= Formulas.catchXpReward(level, level, tier - 1),
				"kinh nghiệm câu không được giảm theo bậc"
			)
		end
	end
end)

test("đường kinh nghiệm: mốc hợp lệ, xpToNext không bao giờ giảm theo cấp", function()
	local curve = Config.Balance.XpCurve
	check(curve and #curve >= 2, "thiếu Config.Balance.XpCurve")
	check(
		curve[1][1] == 1 and curve[#curve][1] == Config.MaxLevel,
		"mốc phải từ cấp 1 tới cấp tối đa"
	)
	for index, point in curve do
		check(point[2] > 0, "hệ số phải dương")
		check(
			math.abs(Formulas.xpCurveMultiplier(point[1]) - point[2]) < 1e-9,
			"đúng hệ số tại mốc " .. point[1]
		)
		if index > 1 then
			check(point[1] > curve[index - 1][1], "mốc phải tăng dần")
		end
	end
	local previous = 0
	for level = 1, Config.MaxLevel do
		local need = Formulas.xpToNext(level)
		check(need >= 1, "cấp " .. level .. ": xpToNext phải >= 1")
		check(need >= previous, string.format("cấp %d cần %d < cấp trước %d", level, need, previous))
		previous = need
	end
	-- Nội suy hình học: điểm giữa hai mốc = trung bình nhân
	local a, b = curve[2], curve[3]
	local mid = (a[1] + b[1]) / 2
	check(
		math.abs(Formulas.xpCurveMultiplier(mid) - math.sqrt(a[2] * b[2])) < 1e-9,
		"phải nội suy hình học"
	)
end)

test("hướng dẫn: bước 2 là lên cấp 2, cá đầu tiên không giao tranh", function()
	local step = TutorialData.Steps[2]
	check(step.Id == "Level", "bước 2 phải là Level")
	check(step.Objective.Type == "ReachLevel" and step.Objective.Level == 2, "bước 2: ReachLevel 2")
	check(not Formulas.fishFights(1), "cá bậc 1 (cá đầu tiên) không được phản kháng")
	-- Vài con cá bậc 1 đủ để lên cấp 2
	local minLevel = Formulas.fishLevelRange(1)
	local xp = Formulas.catchXpReward(minLevel, 1, 1)
	check(xp > 0, "cá bậc 1 phải cho kinh nghiệm câu")
	check(math.ceil(Formulas.xpToNext(1) / xp) <= 5, "lên cấp 2 không được cần quá 5 con cá")
end)

test(
	"truy nã: 10 lựa chọn bậc 1–10, bậc mặc định ổn định, câu đúng bậc, thưởng tăng theo bậc",
	function()
		for _, level in { 1, 50, 100 } do
			local options = QuestData.bountyOptions(level)
			check(#options == 10 and QuestData.MaxBountyTier == 10, "phải có 10 lựa chọn")
			for tier, option in options do
				check(option.Id == "Bounty" and option.Tier == tier, "lựa chọn " .. tier .. " sai bậc")
				check(
					option.Objective.Type == "CatchFish" and option.Objective.Tier == tier,
					"mục tiêu câu đúng bậc"
				)
				check(
					option.Title and option.TitleEn and option.Desc and option.DescEn,
					"thiếu chữ vi/en"
				)
				check(option.Objective.Count >= 1, "số cá")
				if tier > 1 then
					check(
						option.Reward.Coins > options[tier - 1].Reward.Coins,
						"thưởng phải tăng theo bậc"
					)
				end
			end
		end
		local done = { ChainIndex = #QuestData.Chain + 1, BountiesDone = 3, BountySeed = 99 }
		check(
			QuestData.bountyUnlocked(done) and not QuestData.bountyUnlocked({ ChainIndex = 1 }),
			"bountyUnlocked"
		)
		check(QuestData.getOffer(done, 40, 7).Tier == 7, "getOffer theo bậc đã chọn")
		check(
			QuestData.getOffer(done, 40, 0 / 0).Tier == QuestData.bountyTier(done),
			"bậc lạ -> mặc định"
		)
		check(
			QuestData.getOffer({ ChainIndex = 1 }, 40, 7).Id == QuestData.Chain[1].Id,
			"chưa mở truy nã thì ra nhiệm vụ chuỗi"
		)
		local unlockIndex = QuestData.ById[Config.Bounty.UnlockAfterQuest].Index
		local early = { ChainIndex = unlockIndex + 1, BountiesDone = 0 }
		check(QuestData.bountyUnlocked(early), "truy nã mở sau " .. Config.Bounty.UnlockAfterQuest)
		check(
			not QuestData.bountyUnlocked({ ChainIndex = unlockIndex }),
			"chưa xong nhiệm vụ mở khóa"
		)
		check(QuestData.getOffer(early, 10, 2).Tier == 2, "mở sớm: có bậc -> truy nã")
		check(
			QuestData.getOffer(early, 10).Id == QuestData.Chain[unlockIndex + 1].Id,
			"mở sớm: không bậc -> chuỗi"
		)
		local lowOptions = QuestData.bountyOptions(5)
		check(not lowOptions[1].Locked and lowOptions[10].Locked, "cấp thấp: bậc cao bị khóa")
		check(
			lowOptions[10].RequiredLevel > 5 and not QuestData.bountyOptions(100)[10].Locked,
			"mở khóa theo vùng biển"
		)
		local seen = {}
		for seed = 0, 40 do
			for done = 0, 60 do
				local quests =
					{ ChainIndex = #QuestData.Chain + 1, BountiesDone = done, BountySeed = seed * 7919 }
				local tier = QuestData.bountyTier(quests)
				check(tier >= 1 and tier <= 10 and tier % 1 == 0, "bậc ngoài 1–10: " .. tostring(tier))
				seen[tier] = (seen[tier] or 0) + 1
				-- Def ổn định: mở bảng nhiều lần vẫn cùng một nhiệm vụ
				local a = QuestData.getOffer(quests, 50)
				local b = QuestData.getOffer(quests, 50)
				check(a.Id == "Bounty" and a.Tier == tier and b.Tier == tier, "getOffer phải ổn định")
				check(
					a.Desc == b.Desc and a.Reward.Coins == b.Reward.Coins,
					"getOffer phải ổn định (chữ, thưởng)"
				)
			end
		end
		for tier = 1, 10 do
			check((seen[tier] or 0) > 100, "bậc " .. tier .. " gần như không bao giờ ra")
		end
		-- Dữ liệu lạ không làm hỏng
		check(QuestData.bountyTier({}) >= 1, "thiếu seed vẫn chạy")
		check(
			QuestData.bountyTier({ BountySeed = 0 / 0, BountiesDone = -5 }) >= 1,
			"seed NaN vẫn ra bậc hợp lệ"
		)
		for _, level in { 1, 20, 60, 100 } do
			for tier = 1, 10 do
				local bounty = QuestData.makeBounty(level, tier)
				check(
					bounty.Objective.Type == "CatchFish" and bounty.Objective.Tier == tier,
					"mục tiêu: câu đúng bậc"
				)
				check(bounty.Objective.Count == QuestData.bountyCount(tier), "số cá")
				check(string.find(bounty.Desc, Rarities[tier].Name, 1, true), "Desc có tên bậc")
				check(string.find(bounty.DescEn, Rarities[tier].NameEn, 1, true), "DescEn có tên bậc")
				if tier > 1 then
					check(
						bounty.Reward.Coins > QuestData.makeBounty(level, tier - 1).Reward.Coins,
						"thưởng phải tăng theo bậc"
					)
				end
				if level > 1 then
					check(
						bounty.Reward.Coins > QuestData.makeBounty(1, tier).Reward.Coins,
						"thưởng tăng theo cấp"
					)
				end
			end
		end
		-- Câu đúng bậc mới tính, cá bậc thấp không giao tranh vẫn tính
		local objective = QuestData.makeBounty(30, 2).Objective
		check(
			Objectives.apply(objective, 0, "FishCaught", { Tier = 2, Level = 10 }, false) == 1,
			"cá bậc 2 tính"
		)
		check(
			Objectives.apply(objective, 0, "FishCaught", { Tier = 3, Level = 20 }, true) == nil,
			"sai bậc không tính"
		)
		local high = QuestData.makeBounty(30, 7).Objective
		check(
			Objectives.apply(high, 0, "FishCaught", { Tier = 7, Level = 70 }, true) == 1,
			"cá bậc 7 thắng giao tranh tính"
		)
	end
)

test("ReelSim: hết độ bền thì buông cần", function()
	local params = ReelSim.makeParams(3, 1, 0, 1)
	local state = ReelSim.new(params, 99)
	local result
	for _ = 1, params.MaxSteps do
		result = ReelSim.step(state, true)
		if result then
			break
		end
	end
	check(
		result == "Exhausted",
		"giữ liên tục với độ bền 1 phải ra Exhausted, nhận " .. tostring(result)
	)
	-- Độ bền cao: cùng thao tác thì không bị buông cần
	local strong = ReelSim.new(ReelSim.makeParams(3, 1, 0, 100000), 99)
	for _ = 1, params.MaxSteps do
		result = ReelSim.step(strong, true)
		if result then
			break
		end
	end
	check(result ~= "Exhausted", "độ bền cao không được ra Exhausted")
end)

test("kỹ năng tốn mana, đòn diện rộng không né được", function()
	check((SkillData.ById.RodStrike.ManaCost or 0) == 0, "đánh bằng cần phải miễn phí mana")
	for _, skill in SkillData.List do
		check(type(skill.ManaCost) == "number" and skill.ManaCost >= 0, skill.Id .. ": thiếu ManaCost")
	end
	local unavoidable = 0
	for _, attack in FishAttackData.List do
		if attack.Lanes >= 3 then
			unavoidable += 1
		end
	end
	check(unavoidable >= 2, "cần ít nhất 2 đòn diện rộng phải tank")
end)

test("mỗi kỹ năng có 3 thức (tên song ngữ, mô tả hình ảnh), formFor theo cấp", function()
	for _, skill in SkillData.List do
		check(type(skill.Forms) == "table" and #skill.Forms == 3, skill.Id .. ": cần đúng 3 thức")
		for index, form in skill.Forms or {} do
			for _, field in { "Name", "NameEn", "Look", "LookEn" } do
				check(
					type(form[field]) == "string" and form[field] ~= "",
					skill.Id .. " thức " .. index .. ": thiếu " .. field
				)
			end
		end
		local _, first = SkillData.formFor(skill, 1)
		local _, second = SkillData.formFor(skill, 10)
		local _, third = SkillData.formFor(skill, 20)
		local _, nine = SkillData.formFor(skill, 9)
		check(
			first == 1 and nine == 1 and second == 2 and third == 3,
			skill.Id .. ": formFor sai mốc cấp"
		)
	end
end)

test("nhiệm vụ mua / đeo đồ không kẹt khi đã có món đó từ trước", function()
	local Objectives = Loader.shared("Objectives")
	local buyRod = { Type = "Buy", ItemId = "Rod_2", Count = 1 }
	local fresh = { Level = 3, Inventory = { Rod_1 = 1 }, Equipped = { Rod = "Rod_1" } }
	local owned = { Level = 3, Inventory = { Rod_1 = 1, Rod_2 = 1 }, Equipped = { Rod = "Rod_1" } }
	local wearing = { Level = 3, Inventory = { Rod_1 = 1 }, Equipped = { Rod = "Rod_2" } }
	check(Objectives.initialProgress(buyRod, fresh) == 0, "chưa có Rod_2 thì tiến độ 0")
	check(Objectives.initialProgress(buyRod, owned) == 1, "đã có Rod_2 thì xong ngay")
	check(Objectives.initialProgress(buyRod, wearing) == 1, "đang đeo Rod_2 thì xong ngay")
	check(
		Objectives.initialProgress({ Type = "Equip", ItemId = "Rod_2" }, wearing) == 1,
		"đang đeo đúng món thì nhiệm vụ đeo xong ngay"
	)
	check(
		Objectives.initialProgress({ Type = "ReachLevel", Level = 5 }, fresh) == 3,
		"ReachLevel tính theo cấp"
	)
	check(
		Objectives.initialProgress({ Type = "Buy", ItemId = "Bait_1", Count = 10 }, owned) == 0,
		"đồ tiêu hao vẫn phải mua mới tính"
	)
	-- đã tập xong buổi trước khi nhận "Buổi Tập Đầu Tiên": không bắt chờ lượt tập ngày mai
	local train = { Type = "Train", Count = 1 }
	check(
		Objectives.initialProgress(train, { Training = { Sessions = 0 } }) == 0,
		"chưa tập thì tiến độ 0"
	)
	check(
		Objectives.initialProgress(train, { Training = { Sessions = 4 } }) == 1,
		"đã tập thì xong ngay"
	)
	check(
		Objectives.initialProgress(train, { Training = { Sessions = 0 / 0 } }) == 0,
		"dữ liệu hỏng thì 0"
	)
end)

local Locale = Loader.shared("Locale")
local SkillDataAll = Loader.shared("SkillData")
local ZoneData = Loader.shared("ZoneData")
local Formulas = Loader.shared("Formulas")

-- Chuỗi các ký hiệu định dạng (%d, %s, %.1f ...) của một mẫu, bỏ qua %%
local function placeholders(text)
	local found = {}
	for spec in string.gmatch((string.gsub(text, "%%%%", "")), "%%[%-%+ #0]*%d*%.?%d*([sdifgxXq])") do
		table.insert(found, spec)
	end
	return table.concat(found)
end

test("song ngữ: mọi khóa có vi + en, cùng ký hiệu định dạng", function()
	local problems = {}
	for _, moduleName in Locale.Modules do
		local entries = Loader.shared("Lang/" .. moduleName)
		for key, entry in entries do
			local full = moduleName .. "." .. key
			if type(entry) ~= "table" or type(entry.vi) ~= "string" or type(entry.en) ~= "string" then
				table.insert(problems, full .. ": thiếu vi/en")
			elseif placeholders(entry.vi) ~= placeholders(entry.en) then
				table.insert(
					problems,
					string.format(
						"%s: vi '%s' ≠ en '%s'",
						full,
						placeholders(entry.vi),
						placeholders(entry.en)
					)
				)
			else
				local ok = pcall(string.format, entry.vi, 1, 2, 3, 4, 5, 6, 7, 8)
				if placeholders(entry.vi) == "" and not ok then
					table.insert(problems, full .. ": mẫu lỗi")
				end
			end
		end
	end
	check(#problems == 0, table.concat(problems, "\n"))
end)

test("song ngữ: mọi khóa dùng trong mã nguồn đều tồn tại", function()
	local fs = require("@lune/fs")
	local modules = {}
	for _, moduleName in Locale.Modules do
		modules[moduleName] = true
	end
	local missing = {}
	local function scan(dir)
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				scan(path)
			elseif string.sub(name, -5) == ".luau" and not string.find(path, "/Lang/", 1, true) then
				for line in string.gmatch(fs.readFile(path), "[^\n]+") do
					-- bỏ dòng chú thích và khóa ghép động ("Common.Slot" .. slot — kiểm tra riêng bên dưới)
					if not string.match(line, "^%s*%-%-") then
						for moduleName, key, after in string.gmatch(line, '"(%u%a+)%.(%u[%w_]*)"()') do
							local dynamic = string.sub(line, after, after + 2) == " .."
							if
								modules[moduleName]
								and not dynamic
								and not Locale.has(moduleName .. "." .. key)
							then
								table.insert(missing, string.format("%s: %s.%s", path, moduleName, key))
							end
						end
					end
				end
			end
		end
	end
	scan("src")
	-- Các khóa ghép động
	for _, slot in { "Rod", "Hook", "Armor", "Charm" } do
		table.insert(missing, if Locale.has("Common.Slot" .. slot) then nil else "Common.Slot" .. slot)
	end
	for _, currency in { "Coins", "Pearls" } do
		table.insert(
			missing,
			if Locale.has("Server.Currency" .. currency) then nil else "Server.Currency" .. currency
		)
	end
	for _, destination in { "Outhouse", "Wheat", "Shop", "Quest", "Craft" } do
		table.insert(
			missing,
			if Locale.has("Teleport.Arrived" .. destination) then nil else "Teleport.Arrived" .. destination
		)
	end
	for _, item in ItemData.List do
		table.insert(
			missing,
			if Locale.has("Common.Type" .. item.Type) then nil else "Common.Type" .. item.Type
		)
	end
	-- Chữ trong thế giới 3D và huy hiệu (thiếu thì hiện nguyên khóa / tiếng Việt cho người chơi tiếng Anh)
	local dynamicKeys = {}
	for zoneId, zone in Loader.shared("ZoneData") do
		if type(zone) == "table" then
			table.insert(dynamicKeys, "World.Gate" .. zoneId)
		end
	end
	for _, species in FishData.List do
		table.insert(dynamicKeys, "World.Fish_" .. species.Id)
	end
	for tier = 1, #Rarities do
		table.insert(dynamicKeys, "World.Rarity_" .. tier)
	end
	for badge in Config.Badges or {} do
		table.insert(dynamicKeys, "Retention.Badge" .. badge)
	end
	for _, key in dynamicKeys do
		if not Locale.has(key) then
			table.insert(missing, key)
		end
	end
	check(#missing == 0, "Khóa chưa khai báo:\n" .. table.concat(missing, "\n"))
end)

test("song ngữ: dữ liệu có tên tiếng Anh", function()
	local missing = {}
	local function need(entry, label, fields)
		for _, field in fields do
			if entry[field] ~= nil and entry[field .. "En"] == nil then
				table.insert(missing, label .. "." .. field .. "En")
			end
		end
	end
	for _, item in ItemData.List do
		need(item, item.Id, { "Name", "Desc" })
	end
	for _, fish in FishData.List do
		need(fish, fish.Id, { "Name" })
	end
	for _, skill in SkillDataAll.List do
		need(skill, skill.Id, { "Name" })
	end
	for tier = 1, 10 do
		need(Rarities[tier], "Rarity" .. tier, { "Name" })
	end
	for id, zone in ZoneData do
		if type(zone) == "table" then
			need(zone, "Zone." .. tostring(id), { "Name" })
		end
	end
	for _, quest in QuestData.Chain do
		need(quest, quest.Id or "?", { "Title", "Desc" })
	end
	for stat, info in Config.StatInfo do
		need(info, stat, { "Name", "Desc" })
	end
	check(#missing == 0, "Thiếu bản tiếng Anh: " .. table.concat(missing, ", "))
	-- Đổi ngôn ngữ thật sự đổi chữ
	check(Locale.get("vi", "Common.Close") ~= Locale.get("en", "Training.WindowTitle"), "Locale.get lỗi")
	check(
		Locale.name("en", ItemData.ById.Waste) == "Waste"
			and Locale.name("vi", ItemData.ById.Waste) == "Phân Thải",
		"Locale.name lỗi"
	)
end)

test("rèn luyện tăng theo %, cộng điểm tăng theo đơn vị", function()
	local data = {
		Stats = { STR = 20, VIT = 10, END = 10, INT = 10, LUK = 10, CHA = 10 },
		Essence = {},
		Trained = { STR = 10 },
		Equipped = {},
		Inventory = {},
	}
	local ok, breakdown = pcall(Formulas.statBreakdown, data)
	check(ok, "statBreakdown lỗi: " .. tostring(breakdown))
	local str = breakdown.STR
	check(str.Percent == 10, "phần trăm rèn luyện phải là 10")
	check(
		str.Total == math.floor((str.Base + str.Essence + str.Gear) * 1.1),
		"tổng = (gốc + tinh hoa + trang bị) × (1 + %)"
	)
	check(
		breakdown.VIT.Total == breakdown.VIT.Base + breakdown.VIT.Essence + breakdown.VIT.Gear,
		"không rèn luyện thì không nhân"
	)
end)

test("mồi nền cấp N kéo cá N-3..N, bị giới hạn bởi vùng biển", function()
	local window = Config.Fishing.GroundBaitTierWindow
	for gb = 1, 10 do
		local minTier, maxTier = Formulas.catchTierRange(10, gb)
		check(
			maxTier == gb and minTier == math.max(1, gb - window),
			"sai khoảng cấp cho mồi nền " .. gb
		)
	end
	local minTier, maxTier = Formulas.catchTierRange(4, 9)
	check(maxTier == 4 and minTier <= maxTier, "vùng biển cấp 4 phải chặn trên ở 4")
end)

test("ngọc trai chỉ có khi nạp Robux", function()
	check(Config.StartingPearls == 0, "người mới không có sẵn ngọc trai")
	check(Config.PearlMilestoneEvery == nil, "lên cấp không được thưởng ngọc trai")
	for tier = 1, 10 do
		check(
			Rarities[tier].PearlBonus == nil,
			"cá độ hiếm " .. tier .. " không được thưởng ngọc trai"
		)
	end
	for _, quest in QuestData.Chain do
		check(quest.Reward.Pearls == nil, quest.Id .. ": nhiệm vụ không thưởng ngọc trai")
		check(quest.Reward.Coins or quest.Reward.Items, quest.Id .. ": thiếu phần thưởng")
	end
	for _, level in { 1, 10, 50, 100 } do
		local bounty = QuestData.makeBounty(level)
		check(bounty.Reward.Pearls == nil and bounty.Reward.Coins > 0, "truy nã cấp " .. level)
	end
	for _, step in TutorialData.Steps do
		check(
			step.Reward == nil or step.Reward.Pearls == nil,
			step.Id .. ": hướng dẫn không thưởng ngọc"
		)
	end
	-- Nguồn ngọc duy nhất trên server là MonetizationService
	local fs = require("@lune/fs")
	for _, file in fs.readDir("src/server/Services") do
		local source = fs.readFile("src/server/Services/" .. file)
		-- MarketService chỉ CHUYỂN ngọc giữa người chơi (tests/market.luau kiểm tổng ngọc không tăng)
		if
			file ~= "MonetizationService.luau"
			and file ~= "PlayerService.luau"
			and file ~= "MarketService.luau"
		then
			check(
				not string.find(source, "Pearls%s*%+=") and not string.find(source, 'Give%(player, "Pearls"'),
				file .. " không được cộng ngọc trai"
			)
		end
	end
end)

test("chuỗi nhiệm vụ: chương Tân Thủ rồi Hành Trình, mục tiêu hợp lệ", function()
	local seenJourney = false
	local ids = {}
	for index, quest in QuestData.Chain do
		check(not ids[quest.Id], "trùng Id " .. quest.Id)
		ids[quest.Id] = true
		check(quest.Index == index, quest.Id .. ": Index sai")
		check(quest.Chapter == "Newbie" or quest.Chapter == "Journey", quest.Id .. ": Chapter sai")
		if quest.Chapter == "Journey" then
			seenJourney = true
		else
			check(
				not seenJourney,
				quest.Id .. ": nhiệm vụ Tân Thủ phải đứng trước Hành Trình"
			)
		end
		check(
			Objectives.Types[quest.Objective.Type],
			quest.Id .. ": loại mục tiêu lạ " .. quest.Objective.Type
		)
		check(
			Objectives.targetOf(quest.Objective) >= 1,
			quest.Id .. ": số lượng cần đạt phải >= 1"
		)
	end
	check(QuestData.makeBounty(30).Chapter == "Bounty", "truy nã thuộc chương Bounty")
end)

test("hướng dẫn khởi đầu hợp lệ", function()
	local fs = require("@lune/fs")
	local icons = fs.readFile("src/client/UI/Icons.luau")
	local destinations = {
		Fishing = true,
		Shop = true,
		Outhouse = true,
		Wheat = true,
		Craft = true,
		Quest = true,
		Training = true,
	}
	check(#TutorialData.Steps >= 5, "hướng dẫn quá ngắn")
	for index, step in TutorialData.Steps do
		check(TutorialData.ById[step.Id] == step and step.Index == index, step.Id .. ": Id/Index sai")
		check(Objectives.Types[step.Objective.Type], step.Id .. ": loại mục tiêu lạ")
		check(
			step.Objective.Type ~= "ReachLevel" or step.Objective.Level <= 2,
			step.Id
				.. ": hướng dẫn không được chờ lên cấp cao (tối đa cấp 2, đạt nhanh bằng câu cá)"
		)
		check(step.Title and step.TitleEn and step.Hint and step.HintEn, step.Id .. ": thiếu chữ vi/en")
		check(
			utf8.len(step.Hint) <= 80 and #step.HintEn <= 90,
			step.Id .. ": gợi ý quá dài (giao diện ít chữ)"
		)
		check(step.Waypoint == nil or destinations[step.Waypoint], step.Id .. ": Waypoint lạ")
		check(
			string.find(icons, '"' .. step.Icon .. '",', 1, true),
			step.Id .. ": không có biểu tượng " .. step.Icon
		)
		for itemId in (step.Reward and step.Reward.Items or {}) do
			check(ItemData.ById[itemId], step.Id .. ": phần thưởng " .. itemId)
		end
		if step.Objective.ItemId then
			check(ItemData.ById[step.Objective.ItemId], step.Id .. ": mục tiêu " .. step.Objective.ItemId)
		end
	end
	check(TutorialData.current({ Step = 1, Done = false }) == TutorialData.Steps[1], "current sai")
	check(TutorialData.current({ Step = 1, Done = true }) == nil, "xong rồi thì không còn bước")
	-- Bước cuối là gặp Bà Năm để mở nhiệm vụ
	local last = TutorialData.Steps[#TutorialData.Steps]
	check(
		last.Objective.Type == "Interact" and last.Objective.Interaction == "Quest",
		"bước cuối phải gặp Bà Năm"
	)
end)

test("Objectives: sự kiện -> tiến độ", function()
	local fish = { Tier = 3, Level = 12 }
	local function apply(objective, current, event, a, b)
		return Objectives.apply(objective, current, event, a, b)
	end
	check(apply({ Type = "CatchFish", Count = 2 }, 0, "FishCaught", fish, false) == 1, "bắt cá")
	check(
		apply({ Type = "CatchFish", Count = 2, MinTier = 4 }, 0, "FishCaught", fish, false) == nil,
		"MinTier"
	)
	check(apply({ Type = "DefeatFish", Count = 1 }, 0, "FishCaught", fish, false) == nil, "chưa hạ gục")
	check(
		apply({ Type = "DefeatFish", Count = 1, MinLevel = 10 }, 0, "FishCaught", fish, true) == 1,
		"hạ gục"
	)
	check(
		apply({ Type = "DefeatFish", Count = 1, MinLevel = 15 }, 0, "FishCaught", fish, true) == nil,
		"MinLevel"
	)
	check(
		apply({ Type = "Gather", ItemId = "Waste", Count = 2 }, 1, "ItemGathered", "Waste", 3) == 2,
		"chặn ở mức cần đạt"
	)
	check(
		apply({ Type = "Gather", ItemId = "Waste", Count = 2 }, 0, "ItemGathered", "Wheat", 3) == nil,
		"sai vật phẩm"
	)
	check(
		apply({ Type = "Craft", ItemId = "GroundBait_1" }, 0, "ItemCrafted", "GroundBait_1", 2) == 1,
		"Count mặc định 1"
	)
	check(
		apply({ Type = "Buy", ItemType = "Rod", Count = 1 }, 0, "ItemBought", "Rod_2", 1) == 1,
		"mua theo loại"
	)
	check(
		apply({ Type = "Buy", ItemType = "Rod", Count = 1 }, 0, "ItemBought", "Bait_1", 10) == nil,
		"sai loại"
	)
	check(
		apply({ Type = "ReachLevel", Level = 5 }, 2, "LevelChanged", 4) == 4,
		"cấp: đặt tuyệt đối"
	)
	check(
		apply({ Type = "ReachLevel", Level = 5 }, 2, "LevelChanged", 9) == 5,
		"cấp: chặn ở mức cần"
	)
	check(apply({ Type = "EarnCoins", Count = 3000 }, 100, "CoinsEarnedFromSales", 250) == 350, "kiếm xu")
	check(apply({ Type = "SellFish", Count = 1 }, 0, "FishSold", 4) == 1, "bán cá")
	check(apply({ Type = "AllocateStat", Count = 3 }, 0, "StatAllocated", "STR", 2) == 2, "cộng điểm")
	check(
		apply({ Type = "Teleport", Destination = "Shop" }, 0, "Teleported", "Quest") == nil,
		"sai điểm đến"
	)
	check(
		apply({ Type = "Interact", Interaction = "Quest" }, 0, "Interacted", "Quest") == 1,
		"gặp Bà Năm"
	)
	check(
		apply({ Type = "Interact", Interaction = "Quest" }, 0, "Interacted", "Shop") == nil,
		"gặp nhầm người"
	)
	for objectiveType in Objectives.Types do
		check(type(objectiveType) == "string", "Types phải là tập tên")
	end
end)

test("mọi sự kiện mục tiêu đều có trong PlayerService.Events", function()
	local fs = require("@lune/fs")
	local source = fs.readFile("src/server/Services/PlayerService.luau")
	for _, event in Objectives.Events do
		check(
			string.find(source, "\t" .. event .. " = Signal.new()", 1, true),
			"thiếu PlayerService.Events." .. event
		)
	end
	-- Mỗi sự kiện phải được phát ở đâu đó trên server
	local all = ""
	for _, file in fs.readDir("src/server/Services") do
		all ..= fs.readFile("src/server/Services/" .. file)
	end
	for _, event in Objectives.Events do
		check(string.find(all, "Events." .. event .. ":Fire", 1, true), "không nơi nào phát " .. event)
	end
end)

test("đồ khởi đầu đủ để câu thoải mái", function()
	check((Config.StartingItems.Rod_1 or 0) >= 2, "cần ít nhất 1 cần dự phòng")
	check((Config.StartingItems.Bait_1 or 0) >= 40, "mồi câu khởi đầu quá ít")
	check((Config.StartingItems.GroundBait_1 or 0) >= 10, "mồi nền khởi đầu quá ít")
	check(
		Config.Fishing.MinCastDistance < Config.Fishing.MaxCastDistance,
		"khoảng thả câu khi chạm nước sai"
	)
end)

test("mọi trang bị đang đeo đều cộng chỉ số", function()
	for _, slot in ItemData.Slots do
		for _, item in ItemData.ByType[slot] do
			local total = 0
			for _, value in item.Stats or {} do
				total += value
			end
			check(total > 0, item.Id .. ": trang bị phải cộng ít nhất 1 chỉ số")
		end
	end
end)

-- ===== Bảo mật: giới hạn tần suất, lọc tham số, handler server =====
local roblox = require("@lune/roblox")
local Guard = Loader.shared("Guard")
local RateLimit = Loader.shared("RateLimit")

local function fakeClock()
	local clock = { Now = 1000 }
	function clock.read()
		return clock.Now
	end
	return clock
end

test("RateLimit: giới hạn theo từng remote, hồi dần theo thời gian", function()
	local clock = fakeClock()
	local limiter = RateLimit.new({ Limits = { Cast = 5 }, Default = 10, Clock = clock.read })
	local allowed = 0
	for _ = 1, 50 do
		if limiter:allow("A", "Cast") then
			allowed += 1
		end
	end
	check(allowed == 5, "trong cùng một lúc chỉ được 5 lần, được " .. allowed)
	check(limiter:rejectedCount("A") == 45, "đếm số lần bị chặn")
	check(limiter:allow("B", "Cast"), "người chơi khác không bị ảnh hưởng")
	check(limiter:allow("A", "Buy"), "remote khác dùng xô riêng (mặc định 10)")
	clock.Now += 0.2 -- hồi 1 token (5/giây)
	check(limiter:allow("A", "Cast"), "sau 0.2s hồi được 1 lần")
	check(not limiter:allow("A", "Cast"), "chỉ 1 lần")
	clock.Now += 100
	allowed = 0
	for _ = 1, 50 do
		if limiter:allow("A", "Cast") then
			allowed += 1
		end
	end
	check(allowed == 5, "nghỉ lâu cũng không tích quá sức chứa")
	clock.Now -= 50 -- đồng hồ lùi: không được hồi thêm
	check(not limiter:allow("A", "Cast"), "đồng hồ lùi không tạo token")
	limiter:clear("A")
	check(limiter:allow("A", "Cast") and limiter:rejectedCount("A") == 0, "clear xóa trạng thái")
end)

test("RateLimit: giới hạn chung chặn spam xoay vòng nhiều remote", function()
	local clock = fakeClock()
	local limiter = RateLimit.new({ Default = 10, Global = 12, Clock = clock.read })
	local allowed = 0
	for round = 1, 10 do
		for _, name in { "A", "B", "C", "D" } do
			if limiter:allow("P", name .. round) then
				allowed += 1
			end
		end
	end
	check(allowed == 12, "tổng mọi remote không vượt 12, được " .. allowed)
	-- Bị chặn bởi xô riêng thì không tốn token chung
	local limiter2 = RateLimit.new({ Limits = { X = 1 }, Global = 3, Clock = clock.read })
	check(limiter2:allow("P", "X"), "lần đầu được")
	for _ = 1, 10 do
		limiter2:allow("P", "X")
	end
	check(limiter2:allow("P", "Y") and limiter2:allow("P", "Z"), "token chung còn 2")
	local zero = RateLimit.new({ Limits = { Off = 0 }, Clock = clock.read })
	check(not zero:allow("P", "Off"), "giới hạn 0 = khóa remote")
end)

test("Guard: số hữu hạn, số nguyên, số lượng, chuỗi, Vector3", function()
	local nan = 0 / 0
	check(Guard.isFiniteNumber(3.5) and not Guard.isFiniteNumber(nan), "NaN")
	check(not Guard.isFiniteNumber(math.huge) and not Guard.isFiniteNumber(-math.huge), "vô cực")
	check(not Guard.isFiniteNumber("5"), "chuỗi số không phải số")
	check(Guard.integer(3, 1, 10) == 3, "nguyên hợp lệ")
	check(
		Guard.integer(3.5, 1, 10) == nil and Guard.integer(0, 1, 10) == nil,
		"thập phân / ngoài khoảng"
	)
	check(Guard.integer(-1, 1) == nil and Guard.integer(nan) == nil, "âm / NaN")
	check(Guard.quantity(nan, 1, 99, 1) == 1, "NaN -> mặc định")
	check(Guard.quantity(math.huge, 1, 99, 1) == 1, "vô cực -> mặc định")
	check(Guard.quantity(-5, 1, 99, 1) == 1 and Guard.quantity(1e9, 1, 99, 1) == 99, "kẹp khoảng")
	check(Guard.quantity(7.9, 1, 99, 1) == 7, "làm tròn xuống")
	check(Guard.quantity("7", 1, 99, nil) == nil, "chuỗi -> mặc định")
	check(Guard.isShortString("Rod_1") and not Guard.isShortString(""), "chuỗi rỗng")
	check(not Guard.isShortString(string.rep("a", 1000)), "chuỗi quá dài")
	local map = setmetatable({ A = 1 }, {
		__index = function()
			return "giả"
		end,
	})
	check(Guard.lookup(map, "A") == 1 and Guard.lookup(map, "B") == nil, "lookup bỏ qua metatable")
	check(Guard.lookup(map, 5) == nil, "lookup chỉ nhận chuỗi")
	check(Guard.isFiniteVector(roblox.Vector3.new(1, 2, 3)), "Vector3 hợp lệ")
	check(not Guard.isFiniteVector(roblox.Vector3.new(nan, 0, 0)), "Vector3 NaN")
	check(not Guard.isFiniteVector(roblox.Vector3.new(1e7, 0, 0)), "Vector3 quá xa")
	check(not Guard.isFiniteVector({ X = 1, Y = 2, Z = 3 }), "bảng giả Vector3")
end)

test("Guard.safeArgs: chặn NaN, Instance, bảng lạ, chuỗi dài, quá nhiều tham số", function()
	local function ok(allowTables, ...)
		return Guard.safeArgs(table.pack(...), 3, allowTables)
	end
	check(ok(false, "Rod_1", 5), "tham số bình thường")
	check(ok(false), "không tham số")
	check(ok(false, nil, "x"), "nil ở giữa")
	check(ok(false, roblox.Vector3.new(1, 2, 3)), "Vector3")
	check(not ok(false, 0 / 0), "NaN")
	check(not ok(false, -math.huge), "vô cực")
	check(not ok(false, string.rep("x", 5000)), "chuỗi quá dài")
	check(not ok(false, roblox.Instance.new("Part")), "Instance")
	check(not ok(false, function() end), "hàm")
	check(not ok(false, { 1, 2, 3 }), "bảng ở remote không nhận bảng")
	check(not ok(false, 1, 2, 3, 4), "quá nhiều tham số")
	check(ok(true, 7, { 1, 5, 9 }), "bảng số phẳng ở remote được phép")
	check(not ok(true, { { 1 } }), "bảng lồng nhau")
	check(not ok(true, { 0 / 0 }), "bảng chứa NaN")
	check(not ok(true, setmetatable({}, {})), "bảng có metatable")
	local big = {}
	for index = 1, Guard.MaxTableSize + 1 do
		big[index] = index
	end
	check(not ok(true, big), "bảng quá lớn")
	check(Guard.MaxTableSize >= ReelSim.MaxToggles, "phải nhận đủ danh sách nhấp nhả hợp lệ")
end)

-- Net và handler server được nạp với `game` giả (tests/loader.luau: Loader.load)
local function fakeSignal()
	local signal = { Fired = {}, Handlers = {} }
	function signal:Fire(...)
		table.insert(self.Fired, table.pack(...))
		for _, handler in self.Handlers do
			handler(...)
		end
	end
	function signal:Connect(handler)
		table.insert(self.Handlers, handler)
	end
	return signal
end

test("Net.screen: mọi remote đi qua giới hạn tần suất + lọc tham số", function()
	local warnings = 0
	local Net = Loader.load("src/shared/Net.luau", {
		Globals = {
			warn = function()
				warnings += 1
			end,
		},
	})
	local player = { Name = "Kẻ Gian" }
	check(Net.Limiter.Global == Net.GlobalRateLimit, "dùng giới hạn chung")
	for name, limit in Net.ClientToServer do
		check(typeof(limit) == "number" and limit > 0 and limit <= 30, name .. ": giới hạn lạ")
		check(Net.Limiter:limitOf(name) == limit, name .. ": RateLimit dùng đúng giới hạn")
	end
	for name in Net.AllowTables do
		check(Net.ClientToServer[name], "AllowTables có remote lạ " .. name)
	end
	check(Net.screen(player, "Buy", table.pack("Rod_2", 1)), "gọi hợp lệ")
	check(not Net.screen(player, "Buy", table.pack("Rod_2", 0 / 0)), "NaN bị chặn")
	check(not Net.screen(player, "Buy", table.pack({ "Rod_2" })), "bảng bị chặn")
	check(Net.screen(player, "ReelResult", table.pack(1, { 3, 8, 20 })), "ReelResult được gửi bảng")
	local passed = 0
	for _ = 1, 100 do
		if Net.screen(player, "Cast", table.pack()) then
			passed += 1
		end
	end
	check(passed == Net.ClientToServer.Cast, "spam Cast chỉ lọt đúng giới hạn, lọt " .. passed)
	check(warnings >= 1, "phải ghi cảnh báo")
	Net.clearPlayer(player)
	check(Net.Limiter:rejectedCount(player) == 0, "rời game thì xóa trạng thái")
end)

-- Dịch vụ giả tối thiểu cho handler
local function fakePlayerService(data)
	local ItemDataModule = Loader.shared("ItemData")
	local ps = {
		Notes = {},
		Events = setmetatable({}, {
			__index = function(events, key)
				local signal = fakeSignal()
				rawset(events, key, signal)
				return signal
			end,
		}),
	}
	local L = {
		t = function(key)
			return key
		end,
		name = function(item)
			return if type(item) == "table" then (item.Name or item.Id or "?") else tostring(item)
		end,
		field = function(item, key)
			return item[key]
		end,
	}
	function ps:GetData()
		return data
	end
	function ps:Lang()
		return L
	end
	function ps:Notify(_, text, kind)
		table.insert(self.Notes, { Kind = kind, Text = text })
	end
	function ps:NotifyT(_, kind, key)
		table.insert(self.Notes, { Kind = kind, Text = key })
	end
	function ps:Changed() end
	function ps:GetDerived()
		return { SellMultiplier = 1 }
	end
	function ps:GetHumanoid()
		return {}
	end
	function ps:Spend(_, currency, amount)
		check(amount >= 0 and amount == amount, "Spend số lạ: " .. tostring(amount))
		if data[currency] < amount then
			return false
		end
		data[currency] -= amount
		return true
	end
	function ps:Give(_, currency, amount)
		data[currency] += amount
	end
	function ps:GetItemCount(_, itemId)
		return data.Inventory[itemId] or 0
	end
	function ps:AddItem(_, itemId, count)
		check(ItemDataModule.ById[itemId], "thêm vật phẩm lạ")
		data.Inventory[itemId] = (data.Inventory[itemId] or 0) + count
	end
	function ps:RemoveItem(_, itemId, count)
		if (data.Inventory[itemId] or 0) < count then
			return false
		end
		data.Inventory[itemId] -= count
		return true
	end
	return ps
end

local function captureNet()
	local fake = { Handlers = {}, Sent = {} }
	function fake.onServerEvent(name, handler)
		fake.Handlers[name] = handler
	end
	function fake.fireClient(remote, _, event, payload)
		table.insert(fake.Sent, { Remote = remote, Event = event, Payload = payload })
	end
	return fake
end

test("ShopService: kẹp số lượng, đúng chỗ, giá lấy từ server", function()
	local ItemDataModule = Loader.shared("ItemData")
	local net = captureNet()
	local Shop = Loader.load("src/server/Services/ShopService.luau", { Shared = { Net = net } })
	local data = { Coins = 1e6, Pearls = 0, Inventory = {}, FishBag = {}, Records = { CoinsEarned = 0 } }
	local near = true
	local playerService = fakePlayerService(data)
	Shop:Init({
		PlayerService = playerService,
		WorldService = {
			Tags = { Shop = "ShopNPC" },
			IsNear = function()
				return near
			end,
		},
	})
	local buy = net.Handlers.Buy
	local bait
	for _, item in ItemDataModule.List or {} do
		if item.Type == "Bait" and ItemDataModule.isSoldInShop(item) and item.Currency == "Coins" then
			bait = item
			break
		end
	end
	if not bait then
		for id, item in ItemDataModule.ById do
			if item.Type == "Bait" and ItemDataModule.isSoldInShop(item) and item.Currency == "Coins" then
				bait = ItemDataModule.ById[id]
				break
			end
		end
	end
	check(bait, "cần một loại mồi bán bằng xu")
	local player = {}
	buy(player, bait.Id, 0 / 0)
	check(data.Inventory[bait.Id] == 1 and data.Coins == 1e6 - bait.Price, "NaN -> mua 1")
	buy(player, bait.Id, -50)
	check(data.Inventory[bait.Id] == 2, "số âm -> mua 1")
	buy(player, bait.Id, 1e12)
	check(data.Inventory[bait.Id] == 101, "số khổng lồ -> tối đa 99")
	local coins = data.Coins
	buy(player, { Id = bait.Id }, 1)
	buy(player, "KhôngCó", 1)
	buy(player, string.rep("x", 100), 1)
	check(data.Coins == coins, "id lạ không được mua")
	near = false
	buy(player, bait.Id, 1)
	check(data.Inventory[bait.Id] == 101 and data.Coins == coins, "xa tiệm thì không mua được")
	near = true

	-- Bán đồ: số lượng không vượt số đang có, NaN -> 1
	local sell = net.Handlers.SellItem
	local junk
	for id, item in ItemDataModule.ById do
		if item.SellPrice then
			junk = ItemDataModule.ById[id]
			break
		end
	end
	if junk then
		data.Inventory[junk.Id] = 3
		sell(player, junk.Id, 0 / 0)
		check(data.Inventory[junk.Id] == 2, "NaN -> bán 1")
		sell(player, junk.Id, 1e9)
		check(data.Inventory[junk.Id] == 0, "không bán quá số đang có")
		local before = data.Coins
		sell(player, junk.Id, 5)
		check(data.Coins == before, "hết đồ thì không bán được")
	end
end)

test(
	"TrainingService: hết ngày thì hủy buổi tập (không hoàn xu), không cho bắt đầu khi không kịp",
	function()
		local net = captureNet()
		local fakeTime = { Now = 0 }
		local fakeOs = setmetatable({
			time = function()
				return fakeTime.Now
			end,
		}, { __index = os })
		local Training = Loader.load("src/server/Services/TrainingService.luau", {
			Shared = { Net = net },
			Services = {
				Players = {
					GetPlayers = function()
						return {}
					end,
				},
				RunService = {},
			},
			Globals = { os = fakeOs },
		})
		local data = {
			Level = 1,
			Coins = 1e6,
			Trained = {},
			Training = { Day = -1, Used = 0, Sessions = 0 },
		}
		local playerService = fakePlayerService(data)
		playerService.Events = { TrainingCompleted = fakeSignal() }
		Training:Init({
			PlayerService = playerService,
			FishingService = {
				IsBusy = function()
					return false
				end,
			},
			CombatService = {
				IsFighting = function()
					return false
				end,
			},
			MonetizationService = {
				IsPremium = function()
					return false
				end,
			},
			WorldService = {
				Tags = { Training = "TrainingFacility" },
				FindNearest = function()
					return {}, 0
				end,
			},
		})
		local start = net.Handlers.StartTraining
		local facilityId = Config.Training.FacilityOrder[1]
		local stats = Config.StatOrder
		local offset = Config.Training.ResetUtcOffsetHours * 3600
		local midnight = 86400 * 20000 - offset
		local player = { Character = nil }

		-- Sát 0h: không đủ thời gian -> từ chối, không trừ xu, không mất lượt
		fakeTime.Now = midnight - Config.Training.Duration + 10
		start(player, facilityId, stats[1], stats[2])
		check(
			data.Training.Active == nil and data.Coins == 1e6,
			"không được bắt đầu khi không kịp"
		)
		check(playerService.Notes[#playerService.Notes].Text == "Training.TooLate", "báo Training.TooLate")

		-- Đầu ngày: bắt đầu bình thường, lưu Day
		fakeTime.Now = midnight - 86400 + 3600
		start(player, facilityId, stats[1], stats[2])
		local active = data.Training.Active
		check(active and active.Day == Formulas.dayIndex(fakeTime.Now), "lưu Day vào buổi tập")
		local paid = 1e6 - data.Coins
		check(paid == Formulas.trainingCost(1), "trừ đúng giá")
		active.Elapsed = Config.Training.Duration * 0.6

		-- Tham số lạ không làm hỏng gì
		start(player, facilityId, 0 / 0, { "STR" })
		start(player, { facilityId }, stats[1], stats[2])

		-- Qua 0h: bắt đầu buổi mới -> buổi cũ bị hủy (60%), không hoàn xu
		fakeTime.Now = midnight + 60
		start(player, "NơiKhôngCó", stats[1], stats[2])
		check(data.Training.Active == nil, "buổi tập cũ phải bị hủy")
		check(data.Coins == 1e6 - paid, "không hoàn xu khi hết hạn")
		local expired
		for _, sent in net.Sent do
			if sent.Event == "TrainingProgress" and sent.Payload.Expired then
				expired = sent.Payload
			end
		end
		check(expired and expired.Active == false, "gửi TrainingProgress Expired")
		check(expired.Facility == facilityId and expired.Percent == 60, "payload có Facility, Percent")
		for _, stat in stats do
			check((data.Trained[stat] or 0) == 0, "hết hạn thì chỉ số không tăng")
		end
	end
)

test("QuestService: AcceptQuest có / không có bậc truy nã, chặn bậc sai", function()
	local net = captureNet()
	local Quest = Loader.load("src/server/Services/QuestService.luau", {
		Shared = { Net = net },
		Globals = {
			Random = {
				new = function()
					return {
						NextInteger = function(_, a)
							return a + 41
						end,
					}
				end,
			},
		},
	})
	local data = {
		Level = 60,
		Coins = 0,
		Tutorial = { Done = true },
		Quests = { ChainIndex = #QuestData.Chain + 1, BountiesDone = 0 },
	}
	local playerService = fakePlayerService(data)
	function playerService:GiveRewards() end
	local near = true
	Quest:Init({
		PlayerService = playerService,
		WorldService = {
			Tags = { Quest = "QuestNPC" },
			IsNear = function()
				return near
			end,
		},
	})
	local player = {}
	playerService.Events.Loaded:Fire(player)
	check(typeof(data.Quests.BountySeed) == "number", "đặt BountySeed khi vào game")
	local accept = net.Handlers.AcceptQuest
	for _, bad in { 0, 11, 2.5, -1, 0 / 0, math.huge, "7", { 7 } } do
		accept(player, bad)
		check(data.Quests.Active == nil, "bậc sai phải bị từ chối: " .. tostring(bad))
	end
	near = false
	accept(player, 5)
	check(data.Quests.Active == nil, "xa Bà Năm thì không nhận được")
	near = true
	accept(player, 8)
	local active = data.Quests.Active
	check(
		active and active.Id == "Bounty" and active.Def.Tier == 8,
		"nhận truy nã đúng bậc đã chọn"
	)
	check(active.Def.Objective.Tier == 8, "Def đúng bậc")
	accept(player, 3)
	check(data.Quests.Active.Def.Tier == 8, "đang làm dở thì không đổi")
	playerService.Events.FishCaught:Fire(player, { Tier = 8, Level = 85 }, true)
	playerService.Events.FishCaught:Fire(player, { Tier = 7, Level = 75 }, true)
	check(data.Quests.Active.Progress == 1, "chỉ cá đúng bậc mới tính")
	data.Quests.Active = nil
	accept(player)
	check(
		data.Quests.Active.Def.Tier == QuestData.bountyTier(data.Quests),
		"không gửi bậc -> bậc mặc định"
	)
	-- Cấp thấp: bậc chưa câu được bị từ chối; chưa mở truy nã thì từ chối
	data.Quests.Active = nil
	data.Level = 5
	accept(player, 9)
	check(data.Quests.Active == nil, "bậc chưa mở vùng biển phải bị từ chối")
	accept(player, 2)
	check(data.Quests.Active and data.Quests.Active.Def.Tier == 2, "bậc thấp nhận được")
	data.Quests.Active = nil
	data.Quests.ChainIndex = 1
	accept(player, 2)
	check(data.Quests.Active == nil, "chưa mở truy nã thì không nhận truy nã")
end)

-- ===== Giữ chân người chơi: quà đăng nhập, huy hiệu, bảng thử, bảng xếp hạng =====
local Formulas = Loader.shared("Formulas")
local RetentionData = Loader.shared("RetentionData")

test(
	"quà đăng nhập: 7 ngày, chỉ xu và vật phẩm, KHÔNG có ngọc trai, ngày 7 thưởng lớn",
	function()
		local rewards = Config.Daily.Rewards
		check(#rewards == 7 and RetentionData.CycleLength == 7, "chuỗi phải đúng 7 ngày")
		local function value(reward)
			local total = reward.Coins or 0
			for itemId, count in reward.Items or {} do
				check(ItemData.ById[itemId] ~= nil, "vật phẩm lạ: " .. itemId)
				check(count > 0, "số lượng phải dương")
				check(
					not string.find(string.lower(itemId), "pearl", 1, true),
					"quà không được cho ngọc trai"
				)
				total += count * (ItemData.ById[itemId].Price or 10)
			end
			return total
		end
		for day, reward in rewards do
			check(reward.Pearls == nil, "ngày " .. day .. " có Pearls")
			for key in reward do
				check(key == "Coins" or key == "Items", "ngày " .. day .. ": khóa lạ " .. key)
			end
			check((reward.Coins or 0) > 0 or reward.Items ~= nil, "ngày " .. day .. " trống")
			if day < 7 then
				check(value(rewards[7]) > value(reward), "ngày 7 phải lớn hơn ngày " .. day)
			end
		end
	end
)

test("quà đăng nhập: nối chuỗi, lỡ ngày về ngày 1, xong ngày 7 sang vòng mới", function()
	local daily = RetentionData.template().Daily
	local day = 20000
	local status = RetentionData.dailyStatus(daily, day)
	check(status.Claimable and status.Day == 1, "lần đầu: ngày 1")
	local reward, claimedDay = RetentionData.claim(daily, day)
	check(reward == Config.Daily.Rewards[1] and claimedDay == 1, "nhận quà ngày 1")
	check(RetentionData.claim(daily, day) == nil, "trong ngày không nhận lần hai")
	check(not RetentionData.dailyStatus(daily, day).Claimable, "đã nhận thì không Claimable")
	for expected = 2, 7 do
		day += 1
		local _, got = RetentionData.claim(daily, day)
		check(
			got == expected,
			"ngày liên tiếp phải là " .. expected .. " nhưng được " .. tostring(got)
		)
	end
	day += 1
	local _, wrapped = RetentionData.claim(daily, day)
	check(wrapped == 1, "xong ngày 7 sang vòng mới ở ngày 1")
	day += 1
	RetentionData.claim(daily, day) -- ngày 2
	day += 2 -- lỡ một ngày
	local missed = RetentionData.dailyStatus(daily, day)
	check(missed.Claimable and missed.Day == 1, "lỡ một ngày thì quay về ngày 1")
	check(
		not RetentionData.dailyStatus({ Last = day + 5, Streak = 3 }, day).Claimable,
		"đồng hồ lùi không nhận lại"
	)
	check(
		RetentionData.dailyStatus({ Last = "x", Streak = 0 / 0 }, day).Day == 1,
		"dữ liệu hỏng -> ngày 1"
	)
end)

test(
	"quà đăng nhập: ngày tính theo Formulas.dayIndex (đổi ngày lúc 0h giờ Việt Nam)",
	function()
		local daily = RetentionData.template().Daily
		local noon = 1700000000
		local sameDay = Formulas.dayIndex(noon) == Formulas.dayIndex(noon + 60)
		local midnight = noon + Formulas.secondsUntilReset(noon)
		check(Formulas.dayIndex(midnight) == Formulas.dayIndex(noon) + 1, "qua 0h là ngày mới")
		check(sameDay, "cùng ngày")
		RetentionData.claim(daily, Formulas.dayIndex(noon))
		check(RetentionData.dailyStatusAt(daily, midnight).Day == 2, "ngay sau 0h tới ngày 2")
		check(
			not RetentionData.dailyStatusAt(daily, midnight - 1).Claimable,
			"trước 0h vẫn là hôm nay"
		)
	end
)

test("cài đặt: kẹp âm lượng, chỉ nhận đúng kiểu, bỏ khóa lạ", function()
	check(RetentionData.cleanSetting("MusicVolume", 5) == 1, "kẹp trên")
	check(RetentionData.cleanSetting("SfxVolume", -3) == 0, "kẹp dưới")
	check(RetentionData.cleanSetting("MusicVolume", 0 / 0) == nil, "NaN")
	check(RetentionData.cleanSetting("MusicVolume", "x") == nil, "sai kiểu")
	check(RetentionData.cleanSetting("ReduceEffects", true) == true, "cờ bool")
	check(RetentionData.cleanSetting("ReduceEffects", 1) == nil, "cờ phải là bool")
	check(RetentionData.cleanSetting("Hack", 1) == nil, "khóa lạ")
	local settings = RetentionData.ensureSettings({ Language = "vi", MusicVolume = "hỏng" })
	check(
		settings.MusicVolume == Config.SettingsDefaults.MusicVolume and settings.SfxVolume == 1,
		"bổ sung mặc định"
	)
end)

test("huy hiệu: mọi ID mặc định là 0 và có tên song ngữ", function()
	for key, id in Config.Badges do
		check(id == 0, "ID huy hiệu " .. key .. " phải để 0 trong mã nguồn")
		check(Locale.has("Retention.Badge" .. key), "thiếu tên huy hiệu " .. key)
	end
	check(
		Config.Badges.FirstCatch and Config.Badges.WinTier5 and Config.Badges.WinTier8,
		"đủ huy hiệu cá"
	)
	check(Config.Badges.WinTier10 and Config.Badges.Level25 and Config.Badges.Level50, "đủ huy hiệu")
	check(Config.Badges.Level100 and Config.Badges.QuestChain, "đủ huy hiệu cấp / nhiệm vụ")
end)

test("bảng xếp hạng: điểm lấy từ dữ liệu người chơi, giá trị nguyên", function()
	local data = { Level = 12, Records = { CoinsEarned = 5000.7 }, Retention = { BestWeight = 1234 } }
	check(RetentionData.boardScore("Level", data) == 12, "Level")
	check(RetentionData.boardScore("Weight", data) == 1234, "Weight")
	check(RetentionData.boardScore("Coins", data) == 5000, "Coins")
	check(RetentionData.boardScore("Weight", { Level = 1 }) == 0, "thiếu dữ liệu -> 0")
	check(#RetentionData.Boards == 3 and Config.Leaderboard.Top == 10, "3 bảng, top 10")
end)

test("bảng thử: mặc định rỗng, Studio hoặc UserId trong Admins mới được", function()
	check(#Config.Dev.Admins == 0, "Admins mặc định phải rỗng")
	check(RetentionData.isDevAllowed(1, true), "Studio được")
	check(not RetentionData.isDevAllowed(1, false), "ngoài Studio, chưa có trong Admins thì không")
	table.insert(Config.Dev.Admins, 77)
	check(RetentionData.isDevAllowed(77, false) and not RetentionData.isDevAllowed(78, false), "Admins")
	table.remove(Config.Dev.Admins)
end)

local function retentionHarness(serviceName, isStudio)
	local net = captureNet()
	local data = {
		Coins = 0,
		Pearls = 0,
		Level = 1,
		XP = 0,
		Inventory = {},
		Training = { Active = { Facility = "Gym", Stats = {}, Elapsed = 0 } },
		Tutorial = { Started = false, Step = 1, Progress = 0, Done = false, Skipped = false },
		Settings = {},
		Records = {},
	}
	local playerService = fakePlayerService(data)
	function playerService:Give(_, currency, amount)
		data[currency] += amount
	end
	function playerService:GiveRewards(_, reward)
		data.Coins += reward.Coins or 0
		for itemId, count in reward.Items or {} do
			data.Inventory[itemId] = (data.Inventory[itemId] or 0) + count
		end
	end
	function playerService:AddXP(_, amount)
		data.XP += amount
		data.Level += 1
	end
	local service = Loader.load("src/server/Services/" .. serviceName .. ".luau", {
		Shared = { Net = net },
		Services = { RunService = {
			IsStudio = function()
				return isStudio
			end,
		} },
	})
	service:Init({ PlayerService = playerService })
	return service, net, data, playerService
end

test("DevService: server kiểm quyền ở MỌI lệnh", function()
	local commands = { "Coins", "Level", "Items", "FinishTraining", "SkipTutorial", "Reset" }
	local _, net, data = retentionHarness("DevService", false)
	local stranger = { UserId = 999 }
	for _, command in commands do
		net.Handlers.DevCommand(stranger, command)
	end
	check(
		data.Coins == 0 and data.Level == 1 and next(data.Inventory) == nil,
		"người lạ không đổi được dữ liệu"
	)
	check(
		data.Training.Active.Elapsed == 0 and not data.Tutorial.Done,
		"người lạ không đụng buổi tập / hướng dẫn"
	)

	table.insert(Config.Dev.Admins, 999)
	net.Handlers.DevCommand(stranger, "Coins")
	check(data.Coins == Config.Dev.Coins, "admin được +xu")
	net.Handlers.DevCommand(stranger, "Level")
	check(data.Level == 2, "admin được +cấp")
	net.Handlers.DevCommand(stranger, "Items")
	check(next(data.Inventory) ~= nil, "admin được +vật phẩm")
	net.Handlers.DevCommand(stranger, "FinishTraining")
	check(data.Training.Active.Elapsed == Config.Training.Duration, "admin xong buổi tập")
	net.Handlers.DevCommand(stranger, "SkipTutorial")
	check(data.Tutorial.Done and data.Tutorial.Skipped, "admin bỏ qua hướng dẫn")
	net.Handlers.DevCommand(stranger, "Hack")
	net.Handlers.DevCommand(stranger, 5)
	table.remove(Config.Dev.Admins)
	data.Coins = 0
	net.Handlers.DevCommand(stranger, "Coins")
	check(data.Coins == 0, "bị gỡ khỏi Admins thì hết quyền ngay")
end)

test("DevService: trong Studio ai cũng dùng được", function()
	local _, net, data = retentionHarness("DevService", true)
	net.Handlers.DevCommand({ UserId = 1 }, "Coins")
	check(data.Coins == Config.Dev.Coins, "Studio được +xu")
end)

test("DailyRewardService: nhận một lần mỗi ngày, quà không có ngọc trai", function()
	local _, net, data = retentionHarness("DailyRewardService", false)
	RetentionData.ensure(data)
	local player = { UserId = 1 }
	net.Handlers.ClaimDaily(player)
	check(data.Coins == Config.Daily.Rewards[1].Coins and data.Retention.Daily.Streak == 1, "nhận ngày 1")
	net.Handlers.ClaimDaily(player)
	check(data.Coins == Config.Daily.Rewards[1].Coins, "lần hai trong ngày bị từ chối")
	check(data.Pearls == 0, "không có ngọc trai")
	data.Retention.Daily.Last -= 1 -- như thể đã nhận hôm qua
	net.Handlers.ClaimDaily(player)
	check(data.Retention.Daily.Streak == 2 and data.Pearls == 0, "hôm sau nhận ngày 2")
end)

test("SettingsService: chỉ nhận khóa hợp lệ, kẹp giá trị", function()
	local _, net, data = retentionHarness("SettingsService", false)
	RetentionData.ensureSettings(data.Settings)
	local player = {}
	net.Handlers.SetSetting(player, "MusicVolume", 9)
	check(data.Settings.MusicVolume == 1, "kẹp âm lượng")
	net.Handlers.SetSetting(player, "ReduceEffects", true)
	check(data.Settings.ReduceEffects == true, "bật giảm hiệu ứng")
	net.Handlers.SetSetting(player, "ReduceEffects", "yes")
	net.Handlers.SetSetting(player, "Language", "xx")
	net.Handlers.SetSetting(player, "SkipSkillCutscenes", true)
	check(
		data.Settings.ReduceEffects == true and data.Settings.Language == nil,
		"sai kiểu / khóa lạ bị bỏ"
	)
	check(data.Settings.SkipSkillCutscenes == true, "cờ cutscene được lưu")
end)

-- ===== Cân nặng theo bậc & danh hiệu =====
do
	local Util = Loader.shared("Util")
	local Formulas = Loader.shared("Formulas")
	local Config = Loader.shared("Config")

	test("cân nặng: mọi loài nằm trong khoảng của bậc (10^(t-1)..10^t)", function()
		for _, species in FishData.List do
			local lo, hi = 10 ^ (species.Tier - 1), 10 ^ species.Tier
			check(
				species.MinWeight >= lo and species.MaxWeight <= hi and species.MinWeight < species.MaxWeight,
				species.Id .. ": cân nặng lệch bậc"
			)
			for _, u in { 0, 0.3, 0.7, 1 } do
				local w = Formulas.rollWeight(species, u)
				check(
					w >= species.MinWeight - 1e-6 and w <= species.MaxWeight + 1e-6,
					species.Id .. ": tung lệch khoảng"
				)
			end
			check(
				Formulas.rollWeight(species, 0.5) < math.sqrt(species.MinWeight * species.MaxWeight),
				"lệch về phía nhẹ"
			)
		end
	end)

	test("giá tăng theo cân nặng trong cùng loài, gutYield", function()
		for _, species in FishData.List do
			local light = Formulas.fishPrice(species, species.MinWeight, 1)
			local mid = Formulas.fishPrice(species, Formulas.rollWeight(species, 0.6), 1)
			local heavy = Formulas.fishPrice(species, species.MaxWeight, 1)
			check(
				light <= mid and mid <= heavy and light < heavy,
				species.Id .. ": giá không tăng theo cân"
			)
			check(Formulas.gutYield(species, species.MinWeight) == 1, "cá nhẹ được 1")
			check(Formulas.gutYield(species, species.MaxWeight) == 2, "cá nặng được 2")
		end
	end)

	test("Util.formatWeight song ngữ", function()
		local cases = {
			{ 8.42, "8,4 cân", "8.4 kg" },
			{ 3250, "3.250 cân", "3,250 kg" },
			{ 12500, "12,5 nghìn cân", "12.5K kg" },
			{ 3.2e6, "3,2 triệu cân", "3.2M kg" },
			{ 1.5e9, "1,5 tỷ cân", "1.5B kg" },
			{ 250000, "250 nghìn cân", "250K kg" },
			{ 5, "5 cân", "5 kg" },
		}
		for _, case in cases do
			local vi, en = Util.formatWeight(case[1], "vi"), Util.formatWeight(case[1], "en")
			check(vi == case[2], "vi " .. case[1] .. " -> " .. vi)
			check(en == case[3], "en " .. case[1] .. " -> " .. en)
		end
	end)

	test("danh hiệu: chỉ tăng, cá phản kháng phải thắng", function()
		check(#Config.Titles == 10, "cần 10 danh hiệu")
		local last = 0
		for tier, title in Config.Titles do
			check(title.Name and title.NameEn and title.CHA > last, "danh hiệu " .. tier .. " sai")
			last = title.CHA
		end
		check(Formulas.nextTitleTier(0, 2, false) == 2, "cá bậc 2 không cần giao tranh")
		check(Formulas.nextTitleTier(2, 5, false) == 2, "cá bậc 5 chưa thắng thì không tính")
		check(Formulas.nextTitleTier(2, 5, true) == 5, "thắng thì lên ngay")
		check(Formulas.nextTitleTier(5, 1, false) == 5, "không bao giờ giảm")
		check(Formulas.nextTitleTier(nil, 1, false) == 1, "bản lưu thiếu trường")
	end)

	test("danh hiệu cộng CHA vào bảng chỉ số", function()
		local data = { Stats = { STR = 5, VIT = 5, END = 5, INT = 5, LUK = 5, CHA = 5 }, Equipped = {} }
		local plain = Formulas.statBreakdown(data).CHA
		data.TitleTier = 7
		local titled = Formulas.statBreakdown(data)
		check(titled.CHA.Title == Config.Titles[7].CHA, "nguồn Danh hiệu riêng")
		check(titled.CHA.Total == plain.Total + Config.Titles[7].CHA, "cộng vào tổng CHA")
		check(titled.STR.Title == 0, "chỉ cộng CHA")
		local before = Formulas.derived({ Stats = data.Stats, Equipped = {} }).SellMultiplier
		check(Formulas.derived(data).SellMultiplier > before, "CHA danh hiệu tăng giá bán")
	end)
end

-- ===== Boss Thế Giới (WorldBossData, ShopService, DevService) =====
do
	local WorldBossData = Loader.shared("WorldBossData")
	local Formulas = Loader.shared("Formulas")
	local Util = Loader.shared("Util")
	local DAY0 = 1796947200 -- 2026-12-11 00:00 UTC = 07:00 giờ Việt Nam
	local function utc(hour, minute, second)
		return DAY0 + hour * 3600 + (minute or 0) * 60 + (second or 0)
	end

	test(
		"boss: lịch theo giờ Việt Nam (12:45, 18:00, 21:00), cảnh báo 10 phút, ở lại 30 phút",
		function()
			local boss = Config.WorldBoss
			check(boss.UtcOffsetHours == 7 and boss.Duration == 30 * 60, "giờ VN, 30 phút")
			-- 12:30 VN = 05:30 UTC: chưa tới, chưa cảnh báo
			local phase, nextAt = WorldBossData.phaseAt(utc(5, 30))
			check(phase == "Idle" and nextAt == utc(5, 45), "12:30 VN: chờ boss 12:45")
			phase, nextAt = WorldBossData.phaseAt(utc(5, 40))
			check(phase == "Warning" and nextAt == utc(5, 45), "12:40 VN: đếm ngược")
			local start, ends
			phase, start, ends = WorldBossData.phaseAt(utc(5, 45))
			check(phase == "Active" and start == utc(5, 45) and ends == utc(6, 15), "12:45 VN: boss tới")
			check(WorldBossData.phaseAt(utc(6, 14, 59)) == "Active", "còn 1 giây")
			phase, nextAt = WorldBossData.phaseAt(utc(6, 15))
			check(phase == "Idle" and nextAt == utc(11, 0), "13:15 VN: boss bỏ đi, lần sau 18:00")
			phase, start = WorldBossData.phaseAt(utc(14, 29))
			check(phase == "Active" and start == utc(14, 0), "21:29 VN: boss 21:00 đang ở")
			phase, nextAt = WorldBossData.phaseAt(utc(16, 0))
			check(phase == "Idle" and nextAt == utc(5, 45) + 86400, "23:00 VN: hẹn 12:45 hôm sau")
			check(WorldBossData.phaseAt(utc(17, 10)) == "Idle", "0:10 VN hôm sau: khung 21:00 đã qua")

			-- Giả thời gian: đi từng phút cả ngày, máy trạng thái như WorldBossService:Tick
			local spawns, lefts, warnings = 0, 0, 0
			local handled, active, previous = nil, nil, "Idle"
			for minute = 0, 24 * 60 - 1 do
				local now = DAY0 + minute * 60
				if active and now >= active then
					active = nil
					lefts += 1
				end
				if not active then
					local p, a, b = WorldBossData.phaseAt(now)
					if p == "Active" and a ~= handled then
						handled = a
						active = b
						spawns += 1
					elseif p == "Warning" and previous ~= "Warning" then
						warnings += 1
					end
					previous = p
				end
			end
			check(
				spawns == 3 and lefts == 3 and warnings == 3,
				"mỗi ngày 3 lần boss, mỗi lần có cảnh báo và bỏ đi"
			)
			check(
				WorldBossData.formatClock(605) == "10:05" and WorldBossData.formatClock(3725) == "1:02:05",
				"đồng hồ"
			)
		end
	)

	test("boss: cá thường không cắn câu khi có boss, quăng gần boss thì vào trận", function()
		local radius = Config.WorldBoss.JoinRadius
		check(WorldBossData.castOutcome(false, 1) == "Normal", "không có boss: câu bình thường")
		check(WorldBossData.castOutcome(false, nil) == "Normal", "không có boss")
		check(WorldBossData.castOutcome(true, radius + 1) == "Scared", "xa boss: cá hoảng sợ")
		check(WorldBossData.castOutcome(true, nil) == "Scared", "không rõ chỗ: cá hoảng sợ")
		check(WorldBossData.castOutcome(true, radius) == "Join", "gần boss: vào trận")
	end)

	test(
		"boss: nhiều người đánh chung, máu tăng theo người tham gia, đòn cuối đúng người",
		function()
			local fight = WorldBossData.Fight.new(1000)
			check(fight.MaxHP == 1000 and fight.HP == 1000, "máu gốc")
			check(fight:join(1, 50) and fight:join(2, 10) and fight:join(3, 90), "3 người vào trận")
			check(not fight:join(1, 50), "vào lại không cộng máu lần hai")
			local expected = 1000
				+ WorldBossData.hpForPlayer(50)
				+ WorldBossData.hpForPlayer(10)
				+ WorldBossData.hpForPlayer(90)
			check(fight.MaxHP == expected and fight.HP == expected, "máu tăng theo người tham gia")
			check(
				WorldBossData.hpForPlayer(90) > WorldBossData.hpForPlayer(10),
				"người cấp cao cộng nhiều máu hơn"
			)
			local remaining = fight.HP
			local dealt, killed = fight:damage(1, remaining - 100)
			check(dealt == remaining - 100 and not killed, "người 1 đánh gần chết")
			check(select(1, fight:damage(2, 0 / 0)) == 0, "NaN không tính")
			dealt, killed = fight:damage(2, 60)
			check(dealt == 60 and not killed, "người 2 đánh")
			dealt, killed = fight:damage(3, 5000)
			check(dealt == 40 and killed, "người 3 ra đòn cuối (chỉ tính phần máu còn lại)")
			check(
				fight.LastHitter == 3 and fight.Defeated and fight.HP == 0,
				"đòn cuối thuộc người 3"
			)
			dealt, killed = fight:damage(1, 999)
			check(
				dealt == 0 and not killed and fight.LastHitter == 3,
				"đánh sau khi chết không đổi người ra đòn cuối"
			)
			check(not fight:join(4, 10), "boss chết thì không vào trận nữa")
			local top = fight:top(2)
			check(#top == 2 and top[1].Id == 1 and top[2].Id == 2, "bảng top sát thương giảm dần")
		end
	)

	test(
		"boss: quà cho mọi người gây sát thương (kể cả boss bỏ đi), KHÔNG có ngọc trai",
		function()
			local function noPearls(reward)
				check(reward.Pearls == nil, "quà không có ngọc trai")
				for itemId in reward.Items do
					check(
						not string.find(string.lower(itemId), "pearl"),
						"vật phẩm không phải ngọc: " .. itemId
					)
					check(ItemData.ById[itemId] ~= nil, "vật phẩm tồn tại: " .. itemId)
				end
			end
			for key in Config.WorldBoss do
				check(
					not string.find(string.lower(key), "pearl"),
					"Config.WorldBoss không có ngọc: " .. key
				)
			end
			for _, defeated in { true, false } do
				local fight = WorldBossData.Fight.new(100000)
				fight:join(1, 80)
				fight:join(2, 5)
				fight:join(3, 40) -- vào trận nhưng không đánh
				fight:damage(1, 30000)
				fight:damage(2, 50)
				if defeated then
					fight:damage(2, fight.HP)
				end
				local rewards = fight:rewards({ [1] = 80, [2] = 5, [3] = 40 }, defeated)
				check(rewards[1] and rewards[2], "ai gây sát thương cũng có quà")
				check(rewards[3] == nil, "không gây sát thương thì không có quà")
				for _, reward in rewards do
					check(reward.Coins > 0 and next(reward.Items) ~= nil, "có xu và vật phẩm")
					noPearls(reward)
				end
				check(
					rewards[1].Coins > rewards[2].Coins,
					"cấp cao + nhiều sát thương thì nhiều xu hơn"
				)
			end
			local won = WorldBossData.reward(50, 100, 200, 2, true)
			local left = WorldBossData.reward(50, 100, 200, 2, false)
			check(left.Coins < won.Coins and left.Coins > 0, "boss bỏ đi vẫn có quà, ít hơn")
			check(
				WorldBossData.reward(50, 10, 1000, 2, true).Coins
					< WorldBossData.reward(50, 500, 1000, 2, true).Coins,
				"nhiều sát thương hơn thì nhiều xu hơn"
			)
			check(
				WorldBossData.statsForPlayer(80).Damage > WorldBossData.statsForPlayer(5).Damage,
				"đòn theo cấp"
			)
		end
	)

	test("boss: cá bậc 11 nặng 10^10–10^11 cân, không vỡ các vòng lặp 10 bậc", function()
		local boss = FishData.Boss
		check(
			#Rarities == 10 and Rarities[11] ~= nil and Rarities[11] == Rarities.Boss,
			"Rarities[11] riêng"
		)
		local count = 0
		for _ in Rarities do
			count += 1
		end
		check(count == 10, "duyệt Rarities vẫn 10 bậc")
		check(FishData.ById.WorldBoss == boss and boss.Tier == 11, "cá boss tra được theo Id")
		check(
			FishData.ByTier[11] == nil and not table.find(FishData.List, boss),
			"không cắn câu thường"
		)
		check(boss.MinWeight == 1e10 and boss.MaxWeight == 1e11, "cân nặng 10^10–10^11")
		for _, u in { 0, 0.5, 1 } do
			local weight = WorldBossData.rollWeight(boss, u)
			check(weight >= 1e10 and weight <= 1e11, "cân nặng nằm trong khoảng")
		end
		check(Util.formatWeight(1e10) == "10 tỷ cân", "formatWeight bậc 11: " .. Util.formatWeight(1e10))
		local price = Formulas.fishPrice(boss, 1e10, 1)
		check(price >= 500000, "bán được rất nhiều xu: " .. price)
		check(Formulas.gutYield(boss, 1e10) == Config.WorldBoss.GutYield, "mổ ra nguyên liệu boss")
		check(
			ItemData.materialFor(boss.Tier) == "Material_11" and ItemData.ById.Material_11,
			"nguyên liệu boss"
		)
		check(ItemData.MaxTier == 10 and ItemData.BossTier == 11, "MaxTier giữ 10")
		for _, id in { "Rod_11", "Hook_11", "Armor_5", "Charm_5" } do
			local item = ItemData.ById[id]
			check(
				item and item.Tier == 11 and not ItemData.isSoldInShop(item),
				id .. ": đồ bậc 11 chỉ chế tạo"
			)
		end
		check(
			ItemData.ById.Rod_10.Currency == "Pearls" and ItemData.ById.Rod_10.Price,
			"cần 10 vẫn bán bằng ngọc"
		)
		for _, output in { "Rod_10", "Hook_10", "Rod_11", "Hook_11", "Armor_5", "Charm_5" } do
			local recipe = CraftData.ById["Gear_" .. output]
			check(recipe and recipe.Output.ItemId == output, "công thức " .. output)
			local inputs = {}
			for _, input in recipe.Inputs do
				inputs[input.ItemId] = input.Count
			end
			check(
				inputs.Material_11 and inputs.Material_10,
				output .. ": nguyên liệu boss + nguyên liệu cấp 10"
			)
		end
	end)

	test(
		"ShopService: 'Bán cả giỏ' không bán cá boss, chọn đúng con thì bán được rất nhiều xu",
		function()
			local net = captureNet()
			local Shop = Loader.load("src/server/Services/ShopService.luau", { Shared = { Net = net } })
			local data = {
				Coins = 0,
				Pearls = 0,
				Inventory = {},
				FishBag = {
					{ Uid = "boss", Species = "WorldBoss", Tier = 11, Level = 100, Weight = 2e10 },
					{
						Uid = "tuna",
						Species = "Tuna",
						Tier = FishData.ById.Tuna.Tier,
						Level = 20,
						Weight = FishData.ById.Tuna.MinWeight,
					},
				},
				Records = { CoinsEarned = 0 },
			}
			Shop:Init({
				PlayerService = fakePlayerService(data),
				WorldService = {
					Tags = { Shop = "ShopNPC" },
					IsNear = function()
						return true
					end,
				},
			})
			net.Handlers.SellFish({}, "ALL")
			check(#data.FishBag == 1 and data.FishBag[1].Uid == "boss", "cá boss còn trong giỏ")
			local before = data.Coins
			net.Handlers.SellFish({}, "boss")
			check(#data.FishBag == 0 and data.Coins - before >= 500000, "bán cá boss")
			check(data.Pearls == 0, "không có ngọc trai")
		end
	)

	test("DevService: gọi boss / bỏ qua boss chỉ cho admin", function()
		local service, net, _, playerService = retentionHarness("DevService", false)
		local calls = {}
		service:Init({
			PlayerService = playerService,
			WorldBossService = {
				DevSummon = function()
					table.insert(calls, "Summon")
					return true
				end,
				DevSkip = function()
					table.insert(calls, "Skip")
					return true
				end,
			},
		})
		net.Handlers.DevCommand({ UserId = 999 }, "BossNow")
		net.Handlers.DevCommand({ UserId = 999 }, "BossSkip")
		check(#calls == 0, "người lạ không gọi được boss")
		table.insert(Config.Dev.Admins, 999)
		net.Handlers.DevCommand({ UserId = 999 }, "BossNow")
		net.Handlers.DevCommand({ UserId = 999 }, "BossSkip")
		table.remove(Config.Dev.Admins)
		check(calls[1] == "Summon" and calls[2] == "Skip", "admin gọi / bỏ qua boss")
	end)
end

-- Ông Tám Mỏ Hỗn: bầm tím, hồi phục, chuỗi pha bị đá
test("Ông Tám: đấm / đá / hồi bầm / pha bị đá", function()
	local Rules = Loader.shared("NpcFunRules")
	local bruise = 0
	for _ = 1, 10 do
		bruise = Rules.hit(bruise, "Punch")
	end
	check(bruise == 1, "bầm tối đa 1")
	check(
		Rules.hit(0, "Kick") > 0 and Rules.hit(0, "Kick") < Rules.hit(0, "Punch"),
		"đá bầm ít hơn đấm"
	)
	check(Rules.recover(0.5, 1, 1) == 0.5, "vừa bị đánh thì chưa hồi")
	check(
		Rules.HoldToKick >= Rules.Cooldown + 0.15,
		"giữ để đá phải lâu hơn hồi chiêu (cú đá sau cú đấm không bị chặn)"
	)
	local value, waited = 1, 0
	while value > 0 and waited < 120 do
		value = Rules.recover(value, Rules.RecoverDelay + waited, 0.5)
		waited += 0.5
	end
	check(waited >= 20 and waited <= 30, "hồi hết bầm trong 20–30 giây, đo được " .. waited)
	check(Rules.phaseAt(0) == "Flying", "vừa đá: đang bay")
	check(Rules.phaseAt(Rules.kickDuration() - 0.01) == "Standing", "cuối chuỗi: đứng dậy")
	check(Rules.phaseAt(Rules.kickDuration() + 0.01) == "Idle", "hết chuỗi: về chỗ")
	local seen = {}
	for t = 0, Rules.kickDuration(), 0.05 do
		seen[(Rules.phaseAt(t))] = true
	end
	for _, phase in Rules.PHASES do
		check(seen[phase.Name], "thiếu pha " .. phase.Name)
	end
end)

test("chế độ quay phim: cảnh tự động hợp lệ, đủ lời vi/en", function()
	local FilmScenes = Loader.shared("FilmScenes")
	local Locale = Loader.shared("Locale")
	local seen = {}
	for _, id in FilmScenes.AutoOrder do
		local scene = FilmScenes.ById[id]
		check(scene ~= nil, "AutoOrder có cảnh lạ " .. tostring(id))
		check(not seen[id], "AutoOrder lặp cảnh " .. id)
		seen[id] = true
		check(scene.Camera and scene.Camera.Distance > 0, "cảnh " .. id .. " thiếu góc máy")
	end
	for _, scene in FilmScenes.List do
		for _, prefix in { "Retention.FilmScene", "Retention.FilmCue" } do
			local entry = Locale.Strings[prefix .. scene.Id]
			check(entry and entry.vi and entry.en, "thiếu lời " .. prefix .. scene.Id)
		end
	end
end)

-- Kiếm tiền (Robux) & lưu dữ liệu: tests/monetize.luau
require("./monetize")(test, check, Loader)

-- Chợ người chơi (MemoryStore / DataStore / MessagingService giả): tests/market.luau
require("./market")(test, check, Loader)

print(string.format("Kết quả: %d đạt, %d lỗi", passed, failed))
if failed > 0 then
	error("Có kiểm thử thất bại")
end
