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

local MODULES = { "Config", "Util", "Rarities", "FishData", "ItemData", "CraftData", "SkillData", "FishAttackData", "ZoneData", "QuestData", "Formulas", "ReelSim" }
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
local ReelSim = Loader.shared("ReelSim")

test("10 độ hiếm, mỗi độ hiếm có cá", function()
	check(#Rarities == 10, "cần 10 độ hiếm")
	for tier = 1, 10 do
		check(FishData.ByTier[tier] and #FishData.ByTier[tier] > 0, "độ hiếm " .. tier .. " chưa có cá")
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
			check(ItemData.ById[input.ItemId], recipe.Id .. ": input " .. input.ItemId .. " không tồn tại")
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
	return { Level = 10, Stats = base, Trained = table.clone(zero), Essence = table.clone(zero), Equipped = table.clone(Config.StartingEquipment) }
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
	check(Formulas.dayIndex(midnight - 1) + 1 == Formulas.dayIndex(midnight), "phải sang ngày mới đúng 0h")
	check(Formulas.secondsUntilReset(midnight) == 86400, "vừa qua 0h thì còn 24h")
	check(Formulas.secondsUntilReset(midnight - 1) == 1, "1 giây trước 0h")
	check(Formulas.trainingDailyLimit(false) == Config.Training.DailyFree, "giới hạn thường")
	check(Formulas.trainingDailyLimit(true) == Config.Training.DailyPremium, "giới hạn Premium")
	check(Config.Training.DailyPremium > Config.Training.DailyFree, "Premium phải được tập nhiều hơn")
	check(Formulas.trainingCost(50) > Formulas.trainingCost(1), "giá tập tăng theo cấp")
	for _, id in Config.Training.FacilityOrder do
		check(Config.Training.Facilities[id], "thiếu nơi tập " .. id)
	end
end)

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
	check(result == "Exhausted", "giữ liên tục với độ bền 1 phải ra Exhausted, nhận " .. tostring(result))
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

print(string.format("Kết quả: %d đạt, %d lỗi", passed, failed))
if failed > 0 then
	error("Có kiểm thử thất bại")
end
