-- Công thức chế tạo (làm ở Bàn Chế Tạo cạnh cầu cảng).
--   Mồi nền cấp 1  = Phân Thải + Lúa Mì   (phân thu ở nhà xí, lúa gặt ở cánh đồng)
--   Mồi nền cấp N  = Nguyên liệu cấp N-1 (mổ cá) + Lúa Mì
--   Mồi câu cấp 1  = Phân Thải (giun đất sống trong phân)
--   Mồi câu cấp N  = Nguyên liệu cấp N-1

local CraftData = {}

local recipes = {}

table.insert(recipes, {
	Id = "GroundBait_1",
	Output = { ItemId = "GroundBait_1", Count = 2 },
	Inputs = { { ItemId = "Waste", Count = 2 }, { ItemId = "Wheat", Count = 2 } },
})
for tier = 2, 10 do
	table.insert(recipes, {
		Id = "GroundBait_" .. tier,
		Output = { ItemId = "GroundBait_" .. tier, Count = 2 },
		Inputs = { { ItemId = "Material_" .. (tier - 1), Count = 2 }, { ItemId = "Wheat", Count = 2 } },
	})
end

table.insert(recipes, {
	Id = "Bait_1",
	Output = { ItemId = "Bait_1", Count = 5 },
	Inputs = { { ItemId = "Waste", Count = 1 } },
})
for tier = 2, 10 do
	table.insert(recipes, {
		Id = "Bait_" .. tier,
		Output = { ItemId = "Bait_" .. tier, Count = 6 },
		Inputs = { { ItemId = "Material_" .. (tier - 1), Count = 1 } },
	})
end

-- Trang bị cấp 10–11 từ nguyên liệu Boss Thế Giới (Material_11) + nguyên liệu cấp 10.
-- Cần / móc cấp 10 vẫn mua được bằng ngọc trai ở tiệm; chế tạo là đường thứ hai.
local GEAR_RECIPES = {
	{ ItemId = "Rod_10", Boss = 1, Tier10 = 12 },
	{ ItemId = "Hook_10", Boss = 1, Tier10 = 10 },
	{ ItemId = "Rod_11", Boss = 4, Tier10 = 25 },
	{ ItemId = "Hook_11", Boss = 3, Tier10 = 20 },
	{ ItemId = "Armor_5", Boss = 4, Tier10 = 25 },
	{ ItemId = "Charm_5", Boss = 3, Tier10 = 20 },
}
for _, gear in GEAR_RECIPES do
	table.insert(recipes, {
		Id = "Gear_" .. gear.ItemId,
		Output = { ItemId = gear.ItemId, Count = 1 },
		Inputs = {
			{ ItemId = "Material_11", Count = gear.Boss },
			{ ItemId = "Material_10", Count = gear.Tier10 },
		},
	})
end

CraftData.List = recipes
CraftData.ById = {}
for index, recipe in recipes do
	recipe.Order = index
	CraftData.ById[recipe.Id] = recipe
end

return CraftData
