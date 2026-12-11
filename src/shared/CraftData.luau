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
		Output = { ItemId = "GroundBait_" .. tier, Count = 1 },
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
		Output = { ItemId = "Bait_" .. tier, Count = 3 },
		Inputs = { { ItemId = "Material_" .. (tier - 1), Count = 1 } },
	})
end

CraftData.List = recipes
CraftData.ById = {}
for index, recipe in recipes do
	recipe.Order = index
	CraftData.ById[recipe.Id] = recipe
end

return CraftData
