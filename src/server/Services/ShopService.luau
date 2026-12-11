-- ShopService: Ông Tư — người bán hàng DUY NHẤT, bán mọi thứ.
--   * Mua cần câu, móc câu, giáp, bùa, mồi câu, bình máu (xu hoặc ngọc trai)
--     (mồi nền KHÔNG bán — phải tự chế tạo ở Bàn Chế Tạo)
--   * Bán cá lấy xu (độ hiếm càng cao càng nhiều xu), bán đồ linh tinh (giày rách...)
--   * Tinh hoa bằng ngọc trai (+5 chỉ số, tăng mạnh). Tăng chỉ số bằng xu nằm ở các nơi tập luyện (TrainingService).
--   * Sức Hút (CHA) của người chơi làm giá bán cao hơn
--   * Nâng cấp kỹ năng, sửa cần câu bị gãy
-- Mọi giao dịch phải đứng gần NPC mang tag "ShopNPC". Giá luôn lấy từ ItemData / Formulas ở server,
-- client chỉ gửi id món và số lượng (được kẹp lại bằng Guard).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Guard = require(Shared.Guard)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local SkillData = require(Shared.SkillData)
local Util = require(Shared.Util)

local ShopService = {}

local services

local function nearShop(player)
	if services.WorldService:IsNear(player, services.WorldService.Tags.Shop) then
		return true
	end
	services.PlayerService:NotifyT(player, "Error", "Server.GoToShop")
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
	local L = playerService:Lang(player)
	if not ItemData.isSoldInShop(item) then
		if item.Type == "GroundBait" then
			notify(player, L.t("Server.NotSoldCraft", L.name(item)), "Info")
		else
			notify(player, L.t("Server.NotSold", L.name(item)), "Info")
		end
		return
	end
	if ItemData.isGear(item) then
		quantity = 1
		if (data.Inventory[itemId] or 0) > 0 then
			notify(player, L.t("Server.AlreadyOwned", L.name(item)), "Info")
			return
		end
	else
		quantity = Guard.quantity(quantity, 1, 99, 1)
	end

	local cost = item.Price * quantity
	if not playerService:Spend(player, item.Currency, cost) then
		notify(
			player,
			L.t("Server.NotEnoughCurrency", L.t("Server.Currency" .. item.Currency), Util.formatNumber(cost)),
			"Error"
		)
		return
	end
	playerService:AddItem(player, itemId, quantity)
	if ItemData.isGear(item) then
		notify(player, L.t("Server.BoughtGear", L.name(item)), "Success")
	else
		notify(player, L.t("Server.Bought", quantity, L.name(item)), "Success")
	end
	playerService.Events.ItemBought:Fire(player, itemId, quantity)
end

local function onSellFish(player, target)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or not nearShop(player) then
		return
	end
	local L = playerService:Lang(player)
	local derived = playerService:GetDerived(player)
	local sellMultiplier = derived and derived.SellMultiplier or 1
	local total, count = 0, 0
	local keep = {}
	for _, fish in data.FishBag do
		local species = FishData.ById[fish.Species]
		-- "ALL" không bán nhầm cá Boss Thế Giới (phải chọn đúng con)
		local sell = (target == "ALL" and not (species and species.Boss))
			or (typeof(target) == "string" and fish.Uid == target)
		if sell and species then
			total += Formulas.fishPrice(species, fish.Weight, sellMultiplier)
			count += 1
		else
			table.insert(keep, fish)
		end
	end
	if count == 0 then
		notify(player, L.t("Server.NoFishToSell"), "Info")
		return
	end
	data.FishBag = keep
	data.Records.CoinsEarned += total
	playerService:Give(player, "Coins", total)
	notify(player, L.t("Server.SoldFish", count, Util.formatNumber(total)), "Coins")
	playerService.Events.FishSold:Fire(player, count)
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
		quantity = Guard.quantity(quantity, 1, have, 1)
	end
	if not playerService:RemoveItem(player, itemId, quantity) then
		return
	end
	local L = playerService:Lang(player)
	local derived = playerService:GetDerived(player)
	local total = math.floor(item.SellPrice * quantity * (derived and derived.SellMultiplier or 1))
	data.Records.CoinsEarned += total
	playerService:Give(player, item.Currency or "Coins", total)
	notify(player, L.t("Server.SoldItem", quantity, L.name(item), Util.formatNumber(total)), "Coins")
	playerService.Events.CoinsEarnedFromSales:Fire(player, total)
end

local function onBuyEssence(player, stat)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or typeof(stat) ~= "string" or not Config.StatInfo[stat] or not nearShop(player) then
		return
	end
	local L = playerService:Lang(player)
	local statName = L.name(Config.StatInfo[stat])
	local essenceCap = Config.EssenceMaxPerStat * Config.EssenceAmount
	if data.Essence[stat] >= essenceCap then
		notify(player, L.t("Server.EssenceCap", statName, essenceCap), "Info")
		return
	end
	local cost = Formulas.essenceCost(data.EssenceCount)
	if not playerService:Spend(player, "Pearls", cost) then
		notify(player, L.t("Server.EssenceNeedPearls", cost), "Error")
		return
	end
	data.Essence[stat] += Config.EssenceAmount
	data.EssenceCount += 1
	playerService:Changed(player, true)
	notify(player, L.t("Server.EssenceBought", statName, Config.EssenceAmount), "Rare")
end

local function onUpgradeSkill(player, skillId)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local skill = typeof(skillId) == "string" and SkillData.ById[skillId]
	if not data or not skill or not nearShop(player) then
		return
	end
	local L = playerService:Lang(player)
	if data.Level < skill.UnlockLevel then
		notify(player, L.t("Server.SkillUnlockAt", L.name(skill), skill.UnlockLevel), "Error")
		return
	end
	local current = data.SkillLevels[skillId] or 1
	if current >= Config.SkillMaxLevel then
		notify(player, L.t("Server.SkillMaxed", L.name(skill)), "Info")
		return
	end
	local cost = Formulas.skillUpgradeCost(skillId, current)
	if not playerService:Spend(player, "Coins", cost) then
		notify(player, L.t("Server.SkillNeedCoins", Util.formatNumber(cost)), "Error")
		return
	end
	data.SkillLevels[skillId] = current + 1
	playerService:Changed(player)
	notify(player, L.t("Server.SkillLevelUp", L.name(skill), current + 1), "Success")
	playerService.Events.SkillUpgraded:Fire(player, skillId, current + 1)
end

local function onRepairRod(player)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or not nearShop(player) then
		return
	end
	local L = playerService:Lang(player)
	local rodId = data.Equipped.Rod
	local rod = rodId and ItemData.ById[rodId]
	if not rod or not data.BrokenRods[rodId] then
		notify(player, L.t("Server.RodNotBroken"), "Info")
		return
	end
	if not playerService:Spend(player, "Coins", rod.RepairCost) then
		notify(player, L.t("Server.RepairNeedCoins", Util.formatNumber(rod.RepairCost), L.name(rod)), "Error")
		return
	end
	data.BrokenRods[rodId] = nil
	playerService:Changed(player)
	notify(player, L.t("Server.RodRepaired", L.name(rod)), "Success")
end

function ShopService:Init(allServices)
	services = allServices
	Net.onServerEvent("Buy", onBuy)
	Net.onServerEvent("SellFish", onSellFish)
	Net.onServerEvent("SellItem", onSellItem)
	Net.onServerEvent("BuyEssence", onBuyEssence)
	Net.onServerEvent("UpgradeSkill", onUpgradeSkill)
	Net.onServerEvent("RepairRod", onRepairRod)
end

return ShopService
