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
			local xp = Formulas.catchXpReward(level, playerLevel)
			local full = Formulas.xpReward(level, playerLevel)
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
	local xp = Formulas.catchXpReward(minLevel, 1)
	check(xp > 0, "cá bậc 1 phải cho kinh nghiệm câu")
	check(math.ceil(Formulas.xpToNext(1) / xp) <= 5, "lên cấp 2 không được cần quá 5 con cá")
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
		if file ~= "MonetizationService.luau" and file ~= "PlayerService.luau" then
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

print(string.format("Kết quả: %d đạt, %d lỗi", passed, failed))
if failed > 0 then
	error("Có kiểm thử thất bại")
end
