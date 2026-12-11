-- MonetizationService: các món mua bằng Robux.
--   * Gói ngọc trai (tiền cứng): Developer Products trong Config.DeveloperProducts
--   * Gói tháng: Developer Product Config.Premium.MonthlyPassProductId, mỗi lần mua +30 ngày Premium
--   * Thẻ VIP: Game Pass Config.Premium.VipGamePassId, Premium vĩnh viễn
--   * Roblox Premium (nếu Config.Premium.RobloxPremiumCounts) cũng được tính là Premium
-- Premium hiện tăng số buổi tập luyện mỗi ngày (Config.Training.DailyPremium).
-- Cách bật: tạo sản phẩm trong Creator Dashboard rồi dán Id vào Config.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local MonetizationService = {}

local services
local MAX_RECEIPTS = 50
local DAY = 86400
local vipOwners = {} -- [player] = true khi sở hữu Game Pass VIP

local function findPearlProduct(productId)
	for _, product in Config.DeveloperProducts do
		if product.ProductId ~= 0 and product.ProductId == productId then
			return product
		end
	end
	return nil
end

local function isMonthlyPass(productId)
	local id = Config.Premium.MonthlyPassProductId
	return id ~= 0 and id == productId
end

function MonetizationService:IsPremium(player)
	if Config.Premium.RobloxPremiumCounts and player.MembershipType == Enum.MembershipType.Premium then
		return true
	end
	if vipOwners[player] then
		return true
	end
	local data = services.PlayerService:GetData(player)
	return data ~= nil and (data.MonthlyPassUntil or 0) > os.time()
end

local function processReceipt(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local pearlProduct = findPearlProduct(receiptInfo.ProductId)
	local monthly = isMonthlyPass(receiptInfo.ProductId)
	if not pearlProduct and not monthly then
		warn("[Monetization] ProductId chưa khai báo trong Config: " .. tostring(receiptInfo.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if table.find(data.Receipts, receiptInfo.PurchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	-- Ghi nhận phần thưởng, nhớ giá trị cũ để hoàn tác nếu lưu thất bại
	local previousPearls, previousPass = data.Pearls, data.MonthlyPassUntil or 0
	if pearlProduct then
		data.Pearls += pearlProduct.Pearls
	else
		data.MonthlyPassUntil = math.max(os.time(), previousPass) + Config.Premium.MonthlyPassDays * DAY
	end
	table.insert(data.Receipts, receiptInfo.PurchaseId)
	while #data.Receipts > MAX_RECEIPTS do
		table.remove(data.Receipts, 1)
	end

	local profile = services.DataService:GetProfile(player)
	if profile and profile.CanSave and not services.DataService:SaveProfile(player) then
		-- Lưu thất bại: hoàn tác để Roblox gọi lại sau, tránh mất tiền của người chơi
		data.Pearls = previousPearls
		data.MonthlyPassUntil = previousPass
		local index = table.find(data.Receipts, receiptInfo.PurchaseId)
		if index then
			table.remove(data.Receipts, index)
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	playerService:Changed(player)
	if pearlProduct then
		playerService:NotifyT(player, "Rare", "Server.ThanksPearls", pearlProduct.Pearls)
	else
		local days = math.ceil((data.MonthlyPassUntil - os.time()) / DAY)
		local L = playerService:Lang(player)
		playerService:Notify(
			player,
			L.t(
				"Server.MonthlyPassActivated",
				L.field(Config.Premium, "MonthlyPassName"),
				days,
				Config.Training.DailyPremium
			),
			"Rare"
		)
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function refreshVip(player)
	local passId = Config.Premium.VipGamePassId
	if passId == 0 then
		return
	end
	local ok, owns =
		pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId)
	if ok and owns then
		vipOwners[player] = true
		services.PlayerService:Changed(player)
	end
end

function MonetizationService:Init(allServices)
	services = allServices
end

function MonetizationService:Start()
	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if purchased and passId == Config.Premium.VipGamePassId and passId ~= 0 then
			vipOwners[player] = true
			services.PlayerService:Changed(player)
			local L = services.PlayerService:Lang(player)
			services.PlayerService:Notify(
				player,
				L.t("Server.VipUnlocked", L.field(Config.Premium, "VipName"), Config.Training.DailyPremium),
				"Rare"
			)
		end
	end)
	Players.PlayerMembershipChanged:Connect(function(player)
		services.PlayerService:Changed(player)
	end)
	Players.PlayerAdded:Connect(refreshVip)
	for _, player in Players:GetPlayers() do
		task.spawn(refreshVip, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		vipOwners[player] = nil
	end)
end

return MonetizationService
