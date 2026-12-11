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

print(string.format("Kết quả: %d đạt, %d lỗi", passed, failed))
if failed > 0 then
	error("Có kiểm thử thất bại")
end
