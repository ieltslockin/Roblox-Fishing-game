-- Objectives: mục tiêu dùng chung cho nhiệm vụ của Bà Năm (QuestData) và hướng dẫn tân thủ (TutorialData).
--
-- Mỗi mục tiêu là bảng { Type = "...", ... }. Các loại:
--   Gather        { ItemId, Count }              thu phân thải / gặt lúa mì
--   Craft         { ItemId?, Count }             chế tạo ở Bàn Chế Tạo
--   UseGroundBait { Count }                      rải mồi nền (G)
--   AttachBait    { Count }                      gắn mồi câu (R)
--   CatchFish     { Count, MinTier?, Tier? }     bắt cá (kể cả cá phải đánh thắng); Tier = đúng bậc đó
--   DefeatFish    { Count, MinLevel?, MinTier? } hạ gục cá phản kháng
--   GutFish       { Count, MinTier? }            mổ cá lấy nguyên liệu
--   SellFish      { Count }                      bán cá cho Ông Tư
--   EarnCoins     { Count }                      kiếm xu từ bán cá / đồ
--   Buy           { ItemId?, ItemType?, Count }  mua đồ ở tiệm
--   Equip         { ItemType? }                  trang bị một món
--   UpgradeSkill  { Count }                      nâng kỹ năng ở tiệm
--   AllocateStat  { Count }                      cộng điểm chỉ số (bảng nhân vật)
--   Train         { Count }                      hoàn thành buổi tập
--   Teleport      { Destination?, Count }        dịch chuyển nhanh (nút ＋ / 📍)
--   Interact      { Interaction }                nói chuyện / dùng một chỗ (Quest, Shop, Craft, ...)
--   ReachLevel    { Level }                      đạt cấp
--
-- Server phát các sự kiện trong PlayerService.Events; Objectives.progress đổi sự kiện thành tiến độ.

local ItemData = require(script.Parent.ItemData)

local Objectives = {}

-- Tên các sự kiện của PlayerService.Events có thể làm tăng tiến độ
Objectives.Events = {
	"FishCaught", -- (fish, defeated)
	"ItemGathered", -- (itemId, count)
	"ItemCrafted", -- (itemId, count)
	"FishGutted", -- (fish)
	"TrainingCompleted", -- (facilityId)
	"GroundBaitUsed", -- ()
	"CoinsEarnedFromSales", -- (amount)
	"LevelChanged", -- (level)
	"BaitAttached", -- (baitId)
	"FishSold", -- (count)
	"ItemBought", -- (itemId, count)
	"SkillUpgraded", -- (skillId, newLevel)
	"StatAllocated", -- (stat, amount)
	"ItemEquipped", -- (itemId)
	"Teleported", -- (destination)
	"Interacted", -- (interaction)
}

Objectives.Types = {
	Gather = true,
	Craft = true,
	UseGroundBait = true,
	AttachBait = true,
	CatchFish = true,
	DefeatFish = true,
	GutFish = true,
	SellFish = true,
	EarnCoins = true,
	Buy = true,
	Equip = true,
	UpgradeSkill = true,
	AllocateStat = true,
	Train = true,
	Teleport = true,
	Interact = true,
	ReachLevel = true,
}

-- Tiến độ đã đạt sẵn lúc nhận mục tiêu, tính từ dữ liệu người chơi (data: Level, Inventory, Equipped, Training).
-- Tránh kẹt nhiệm vụ: ví dụ "mua Cần 2" khi đã mua cần đó từ trước (tiệm không cho mua lại đồ đã có).
function Objectives.initialProgress(objective, data)
	local target = objective.Type == "ReachLevel" and objective.Level or (objective.Count or 1)
	if not data then
		return 0
	end
	if objective.Type == "ReachLevel" then
		return math.min(tonumber(data.Level) or 1, target)
	end
	-- Buổi tập đã xong từ trước: mỗi ngày chỉ có DailyFree buổi, bắt tập lại thì phải chờ sang ngày mới
	if objective.Type == "Train" then
		local sessions = type(data.Training) == "table" and tonumber(data.Training.Sessions) or 0
		if sessions ~= sessions then
			return 0
		end
		return math.clamp(math.floor(sessions), 0, target)
	end
	local itemId = objective.ItemId
	local item = itemId and ItemData.ById[itemId]
	if not item or not ItemData.isGear(item) then
		return 0
	end
	local equipped = type(data.Equipped) == "table" and data.Equipped[item.Type] == itemId
	if objective.Type == "Equip" and equipped then
		return target
	end
	if objective.Type == "Buy" then
		local owned = type(data.Inventory) == "table" and (tonumber(data.Inventory[itemId]) or 0) > 0
		if owned or equipped then
			return target
		end
	end
	return 0
end

-- Số lượng cần đạt
function Objectives.targetOf(objective)
	if objective.Type == "ReachLevel" then
		return objective.Level
	end
	return objective.Count or 1
end

local function typeMatches(objective, itemId)
	if objective.ItemId and objective.ItemId ~= itemId then
		return false
	end
	if objective.ItemType then
		local item = ItemData.ById[itemId]
		return item ~= nil and item.Type == objective.ItemType
	end
	return true
end

-- Tiến độ mà một sự kiện đóng góp cho mục tiêu.
-- Trả về (số lượng, tuyệt đối?) hoặc nil nếu sự kiện không liên quan.
-- "tuyệt đối" = đặt thẳng tiến độ bằng số này (dùng cho ReachLevel), không cộng dồn.
function Objectives.progress(objective, event, a, b)
	local kind = objective.Type
	if event == "FishCaught" then
		local fish, defeated = a, b
		if
			kind == "CatchFish"
			and fish.Tier >= (objective.MinTier or 1)
			and (objective.Tier == nil or fish.Tier == objective.Tier)
		then
			return 1
		elseif
			kind == "DefeatFish"
			and defeated
			and fish.Tier >= (objective.MinTier or 1)
			and fish.Level >= (objective.MinLevel or 0)
		then
			return 1
		end
	elseif event == "ItemGathered" then
		if kind == "Gather" and objective.ItemId == a then
			return b
		end
	elseif event == "ItemCrafted" then
		if kind == "Craft" and typeMatches(objective, a) then
			return b
		end
	elseif event == "FishGutted" then
		if kind == "GutFish" and a.Tier >= (objective.MinTier or 1) then
			return 1
		end
	elseif event == "TrainingCompleted" then
		if kind == "Train" then
			return 1
		end
	elseif event == "GroundBaitUsed" then
		if kind == "UseGroundBait" then
			return 1
		end
	elseif event == "CoinsEarnedFromSales" then
		if kind == "EarnCoins" then
			return a
		end
	elseif event == "LevelChanged" then
		if kind == "ReachLevel" then
			return a, true
		end
	elseif event == "BaitAttached" then
		if kind == "AttachBait" then
			return 1
		end
	elseif event == "FishSold" then
		if kind == "SellFish" then
			return a
		end
	elseif event == "ItemBought" then
		if kind == "Buy" and typeMatches(objective, a) then
			return b or 1
		end
	elseif event == "ItemEquipped" then
		if kind == "Equip" and typeMatches(objective, a) then
			return 1
		end
	elseif event == "SkillUpgraded" then
		if kind == "UpgradeSkill" then
			return 1
		end
	elseif event == "StatAllocated" then
		if kind == "AllocateStat" then
			return b or 1
		end
	elseif event == "Teleported" then
		if kind == "Teleport" and (objective.Destination == nil or objective.Destination == a) then
			return 1
		end
	elseif event == "Interacted" then
		if kind == "Interact" and objective.Interaction == a then
			return 1
		end
	end
	return nil
end

-- Áp dụng một sự kiện lên tiến độ hiện tại; trả về tiến độ mới (đã chặn ở mức cần đạt) hoặc nil nếu không đổi
function Objectives.apply(objective, current, event, a, b)
	local amount, absolute = Objectives.progress(objective, event, a, b)
	if not amount then
		return nil
	end
	local target = Objectives.targetOf(objective)
	local nextValue = if absolute then amount else current + amount
	return math.min(target, nextValue)
end

return Objectives
