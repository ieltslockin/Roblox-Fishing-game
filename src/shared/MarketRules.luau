-- MarketRules: luật chung của chợ người chơi (server kiểm, client dùng để hiện phí / tắt nút).
-- Không phụ thuộc Roblox (tests chạy bằng Lune). Lý do từ chối là khóa chuỗi "Market.<Khóa>".

local Config = require(script.Parent.Config)
local ItemData = require(script.Parent.ItemData)

local MarketRules = {}

-- Thuế (ngọc bị đốt) của một tin giá `price`: TaxRate làm tròn lên, ít nhất MinTax, không quá giá
function MarketRules.tax(price)
	local market = Config.Market
	return math.min(price, math.max(market.MinTax, math.ceil(price * market.TaxRate)))
end

-- Ngọc người bán nhận được
function MarketRules.payout(price)
	return price - MarketRules.tax(price)
end

function MarketRules.isTradable(item)
	local market = Config.Market
	return item ~= nil
		and item.NoTrade ~= true
		and not market.BlockedItems[item.Id]
		and not market.BlockedTypes[item.Type]
end

-- Số tin đang mở (đang bán / đang chờ ghi) của người chơi
function MarketRules.activeCount(data)
	local count = 0
	for _ in (data.Market and data.Market.Listings or {}) do
		count += 1
	end
	return count
end

local function isEquipped(data, itemId)
	for _, equipped in data.Equipped or {} do
		if equipped == itemId then
			return true
		end
	end
	return false
end

-- Số lượng tối đa được đăng bán: đồ đang đeo giữ lại 1 cái, cần câu gãy không bán được
function MarketRules.sellableCount(data, itemId)
	local item = ItemData.ById[itemId]
	if not MarketRules.isTradable(item) then
		return 0
	end
	if data.BrokenRods and data.BrokenRods[itemId] then
		return 0
	end
	local have = (data.Inventory and data.Inventory[itemId]) or 0
	if isEquipped(data, itemId) then
		have -= 1
	end
	return math.clamp(have, 0, Config.Market.MaxCount)
end

-- Kiểm một yêu cầu đăng bán (đã qua Guard: count, price là số nguyên). Trả về true hoặc false, khóa lý do.
function MarketRules.checkListing(data, itemId, count, price)
	local market = Config.Market
	local item = ItemData.ById[itemId]
	if not item then
		return false, "Market.ErrBadItem"
	end
	if not MarketRules.isTradable(item) then
		return false, "Market.ErrNoTrade"
	end
	if price < market.MinPrice or price > market.MaxPrice then
		return false, "Market.ErrPrice"
	end
	if count < 1 or count > market.MaxCount then
		return false, "Market.ErrCount"
	end
	if count > MarketRules.sellableCount(data, itemId) then
		local have = (data.Inventory and data.Inventory[itemId]) or 0
		return false, if have >= count then "Market.ErrEquipped" else "Market.ErrNotEnough"
	end
	if MarketRules.activeCount(data) >= market.MaxListings then
		return false, "Market.ErrTooMany"
	end
	return true
end

return MarketRules
