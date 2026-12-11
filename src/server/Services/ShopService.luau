-- ShopService: Ông Tư — người bán hàng DUY NHẤT, bán mọi thứ.
--   * Mua cần câu, móc câu, giáp, bùa, mồi câu, bình máu (xu hoặc ngọc trai)
--     (mồi nền KHÔNG bán — phải tự chế tạo ở Bàn Chế Tạo)
--   * Bán cá lấy xu (độ hiếm càng cao càng nhiều xu), bán đồ linh tinh (giày rách...)
--   * Rèn luyện chỉ số bằng xu (+1, tăng nhẹ) / Tinh hoa bằng ngọc trai (+5, tăng mạnh)
--   * Nâng cấp kỹ năng, sửa cần câu bị gãy
-- Mọi giao dịch phải đứng gần NPC mang tag "ShopNPC".

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local SkillData = require(Shared.SkillData)
local Util = require(Shared.Util)

local ShopService = {}

local services

local CURRENCY_NAMES = { Coins = "xu", Pearls = "ngọc trai" }

local function nearShop(player)
	if services.WorldService:IsNear(player, services.WorldService.Tags.Shop) then
		return true
	end
	services.PlayerService:Notify(player, "Hãy đến gặp Ông Tư ở tiệm tạp hóa", "Error")
	return false
end

local function notify(player, text, kind)
	services.PlayerService:Notify(player, text, kind)
end

local function onBuy(player, itemId, quantity)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local item = typeof(itemId) == "string" and ItemData.ById[itemId]
	if not data or not item or not nearShop(player) then
		return
	end
	if not ItemData.isSoldInShop(item) then
		if item.Type == "GroundBait" then
			notify(player, item.Name .. " không bán ở tiệm — hãy tự chế tạo ở Bàn Chế Tạo", "Info")
		else
			notify(player, "Ông Tư không bán " .. item.Name, "Info")
		end
		return
	end
	if ItemData.isGear(item) then
		quantity = 1
		if (data.Inventory[itemId] or 0) > 0 then
			notify(player, "Bạn đã sở hữu " .. item.Name, "Info")
			return
		end
	else
		quantity = if typeof(quantity) == "number" and quantity == quantity then math.clamp(math.floor(quantity), 1, 99) else 1
	end

	local cost = item.Price * quantity
	if not playerService:Spend(player, item.Currency, cost) then
		notify(player, string.format("Không đủ %s (cần %s)", CURRENCY_NAMES[item.Currency], Util.formatNumber(cost)), "Error")
		return
	end
	playerService:AddItem(player, itemId, quantity)
	if ItemData.isGear(item) then
		notify(player, "Đã mua " .. item.Name .. "! Mở bảng Nhân Vật (C) để trang bị.", "Success")
	else
		notify(player, string.format("Đã mua %d %s", quantity, item.Name), "Success")
	end
end

local function onSellFish(player, target)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or not nearShop(player) then
		return
	end
	local total, count = 0, 0
	local keep = {}
	for _, fish in data.FishBag do
		local sell = target == "ALL" or (typeof(target) == "string" and fish.Uid == target)
		local species = FishData.ById[fish.Species]
		if sell and species then
			total += Formulas.fishPrice(species, fish.Weight)
			count += 1
		else
			table.insert(keep, fish)
		end
	end
	if count == 0 then
		notify(player, "Không có cá để bán", "Info")
		return
	end
	data.FishBag = keep
	data.Records.CoinsEarned += total
	playerService:Give(player, "Coins", total)
	notify(player, string.format("Bán %d con cá được %s xu", count, Util.formatNumber(total)), "Coins")
	playerService.Events.CoinsEarnedFromSales:Fire(player, total)
end

-- Bán đồ linh tinh có giá bán (ví dụ giày rách câu được khi không có bọt nước)
local function onSellItem(player, itemId, quantity)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local item = typeof(itemId) == "string" and ItemData.ById[itemId]
	if not data or not item or not item.SellPrice or not nearShop(player) then
		return
	end
	local have = playerService:GetItemCount(player, itemId)
	if have <= 0 then
		return
	end
	if quantity == "ALL" then
		quantity = have
	else
		quantity = if typeof(quantity) == "number" and quantity == quantity then math.clamp(math.floor(quantity), 1, have) else 1
	end
	if not playerService:RemoveItem(player, itemId, quantity) then
		return
	end
	local total = item.SellPrice * quantity
	data.Records.CoinsEarned += total
	playerService:Give(player, item.Currency or "Coins", total)
	notify(player, string.format("Bán %d %s được %s xu", quantity, item.Name, Util.formatNumber(total)), "Coins")
	playerService.Events.CoinsEarnedFromSales:Fire(player, total)
end

local function onTrain(player, stat)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or typeof(stat) ~= "string" or not Config.StatInfo[stat] or not nearShop(player) then
		return
	end
	if data.Trained[stat] >= Config.TrainMaxPerStat then
		notify(player, string.format("%s đã rèn luyện tối đa (+%d)", Config.StatInfo[stat].Name, Config.TrainMaxPerStat), "Info")
		return
	end
	local cost = Formulas.trainCost(data.TrainCount)
	if not playerService:Spend(player, "Coins", cost) then
		notify(player, string.format("Cần %s xu để rèn luyện", Util.formatNumber(cost)), "Error")
		return
	end
	data.Trained[stat] += Config.TrainAmount
	data.TrainCount += 1
	playerService:Changed(player, true)
	notify(player, string.format("Rèn luyện thành công: %s +%d", Config.StatInfo[stat].Name, Config.TrainAmount), "Success")
end

local function onBuyEssence(player, stat)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or typeof(stat) ~= "string" or not Config.StatInfo[stat] or not nearShop(player) then
		return
	end
	local essenceCap = Config.EssenceMaxPerStat * Config.EssenceAmount
	if data.Essence[stat] >= essenceCap then
		notify(player, string.format("%s đã đạt giới hạn tinh hoa (+%d)", Config.StatInfo[stat].Name, essenceCap), "Info")
		return
	end
	local cost = Formulas.essenceCost(data.EssenceCount)
	if not playerService:Spend(player, "Pearls", cost) then
		notify(player, string.format("Cần %d ngọc trai để mua tinh hoa", cost), "Error")
		return
	end
	data.Essence[stat] += Config.EssenceAmount
	data.EssenceCount += 1
	playerService:Changed(player, true)
	notify(player, string.format("Tinh hoa đại dương: %s +%d!", Config.StatInfo[stat].Name, Config.EssenceAmount), "Rare")
end

local function onUpgradeSkill(player, skillId)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local skill = typeof(skillId) == "string" and SkillData.ById[skillId]
	if not data or not skill or not nearShop(player) then
		return
	end
	if data.Level < skill.UnlockLevel then
		notify(player, string.format("%s mở khóa ở cấp %d", skill.Name, skill.UnlockLevel), "Error")
		return
	end
	local current = data.SkillLevels[skillId] or 1
	if current >= Config.SkillMaxLevel then
		notify(player, skill.Name .. " đã đạt cấp tối đa", "Info")
		return
	end
	local cost = Formulas.skillUpgradeCost(skillId, current)
	if not playerService:Spend(player, "Coins", cost) then
		notify(player, string.format("Cần %s xu để nâng cấp", Util.formatNumber(cost)), "Error")
		return
	end
	data.SkillLevels[skillId] = current + 1
	playerService:Changed(player)
	notify(player, string.format("%s lên cấp %d", skill.Name, current + 1), "Success")
end

local function onRepairRod(player)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or not nearShop(player) then
		return
	end
	local rodId = data.Equipped.Rod
	local rod = rodId and ItemData.ById[rodId]
	if not rod or not data.BrokenRods[rodId] then
		notify(player, "Cần câu của bạn vẫn còn tốt", "Info")
		return
	end
	if not playerService:Spend(player, "Coins", rod.RepairCost) then
		notify(player, string.format("Cần %s xu để sửa %s", Util.formatNumber(rod.RepairCost), rod.Name), "Error")
		return
	end
	data.BrokenRods[rodId] = nil
	playerService:Changed(player)
	notify(player, rod.Name .. " đã được sửa xong!", "Success")
end

function ShopService:Init(allServices)
	services = allServices
	Net.onServerEvent("Buy", onBuy)
	Net.onServerEvent("SellFish", onSellFish)
	Net.onServerEvent("SellItem", onSellItem)
	Net.onServerEvent("Train", onTrain)
	Net.onServerEvent("BuyEssence", onBuyEssence)
	Net.onServerEvent("UpgradeSkill", onUpgradeSkill)
	Net.onServerEvent("RepairRod", onRepairRod)
end

return ShopService
