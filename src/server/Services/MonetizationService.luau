-- MonetizationService: bán ngọc trai (tiền cứng) bằng Robux qua Developer Products.
-- Cách bật: tạo Developer Product trong Creator Dashboard -> dán ProductId vào Config.DeveloperProducts.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local MonetizationService = {}

local services
local MAX_RECEIPTS = 50

local function findProduct(productId)
	for _, product in Config.DeveloperProducts do
		if product.ProductId ~= 0 and product.ProductId == productId then
			return product
		end
	end
	return nil
end

local function processReceipt(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local product = findProduct(receiptInfo.ProductId)
	if not product then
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

	data.Pearls += product.Pearls
	table.insert(data.Receipts, receiptInfo.PurchaseId)
	while #data.Receipts > MAX_RECEIPTS do
		table.remove(data.Receipts, 1)
	end

	local profile = services.DataService:GetProfile(player)
	if profile and profile.CanSave and not services.DataService:SaveProfile(player) then
		-- Lưu thất bại: hoàn tác để Roblox gọi lại sau, tránh mất tiền của người chơi
		data.Pearls -= product.Pearls
		local index = table.find(data.Receipts, receiptInfo.PurchaseId)
		if index then
			table.remove(data.Receipts, index)
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	playerService:Changed(player)
	playerService:Notify(player, string.format("Cảm ơn bạn! +%d ngọc trai", product.Pearls), "Rare")
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService:Init(allServices)
	services = allServices
end

function MonetizationService:Start()
	MarketplaceService.ProcessReceipt = processReceipt
end

return MonetizationService
