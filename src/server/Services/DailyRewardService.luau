-- DailyRewardService: quà đăng nhập hằng ngày (chuỗi 7 ngày, lỡ một ngày về ngày 1, ngày tính theo Formulas.dayIndex).
-- Quà chỉ là xu và vật phẩm (Config.Daily.Rewards). Client đọc data.Retention.Daily + State.ServerTime để vẽ popup;
-- server là nơi duy nhất quyết định có nhận được hay không.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local RetentionData = require(Shared.RetentionData)
local Util = require(Shared.Util)

local DailyRewardService = {}

local services

local function onLoaded(player)
	local data = services.PlayerService:GetData(player)
	if data then
		RetentionData.ensure(data)
		services.PlayerService:Changed(player)
	end
end

local function describe(L, reward)
	local parts = {}
	for _, line in RetentionData.rewardList(reward) do
		if line.Coins then
			table.insert(parts, L.t("Retention.RewardCoins", Util.formatNumber(line.Coins)))
		else
			local item = ItemData.ById[line.Item]
			table.insert(
				parts,
				L.t("Retention.RewardItem", line.Count, if item then L.name(item) else line.Item)
			)
		end
	end
	return table.concat(parts, ", ")
end

local function onClaim(player)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data then
		return
	end
	local retention = RetentionData.ensure(data)
	local reward, day = RetentionData.claim(retention.Daily, Formulas.dayIndex(os.time()))
	if not reward then
		return
	end
	playerService:GiveRewards(player, reward)
	playerService:Changed(player)
	local L = playerService:Lang(player)
	playerService:Notify(player, L.t("Retention.DailyGot", day, describe(L, reward)), "Coins")
end

function DailyRewardService:Init(allServices)
	services = allServices
	Net.onServerEvent("ClaimDaily", onClaim)
	services.PlayerService.Events.Loaded:Connect(onLoaded)
end

return DailyRewardService
