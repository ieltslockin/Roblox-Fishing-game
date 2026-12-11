-- MarketService: chợ người chơi DÙNG CHUNG mọi server, trao đổi vật phẩm bằng NGỌC TRAI (xem docs/MARKET.md).
-- Chợ chỉ CHUYỂN ngọc giữa người chơi và đốt thuế (Config.Market.TaxRate); ngọc chỉ sinh ra từ Robux.
--
-- Lưu trữ:
--   * DataStore <prefix>Listings, khóa "L_<id>": bản ghi tin đăng = SỔ GIAO DỊCH (nguồn sự thật).
--     State: Active -> Sold | Cancelled | Expired (không bao giờ quay lại Active); "Void" = tin chưa từng được ghi.
--     Mọi lần đổi State đi qua UpdateAsync (DataStore tự chạy lại hàm biến đổi khi có ghi chen ngang),
--     nên hai người mua cùng lúc chỉ MỘT người thấy Active.
--   * MemoryStore SortedMap <prefix>Index: danh sách tin đang bán (khóa = id, sortKey = giá) để duyệt nhanh.
--     Chỉ là chỉ mục: mất / cũ cũng không sao, mua luôn kiểm lại ở DataStore.
--   * DataStore <prefix>Mail, khóa "M_<UserId>": hộp thư của người bán ({ [id] = ngọc nhận }), đọc khi vào game;
--     MessagingService báo cho server đang có người bán để nhận ngay.
--   * Bản lưu người chơi (DataService, có khóa phiên): data.Market.Listings (đồ đang ký quỹ),
--     data.Market.Buying (ngọc đã trừ, chưa chốt). Bản lưu được ghi TRƯỚC khi chạm vào sổ chợ, nên server sập
--     giữa chừng thì lần vào sau tự đối chiếu với sổ (không mất, không nhân đồ / ngọc).
-- Một tin chỉ nằm trong bản lưu của đúng người bán (khóa phiên: chỉ một server sửa) — xóa tin khỏi bản lưu
-- cùng lúc với cộng ngọc / trả đồ nên không thể nhận hai lần.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Guard = require(Shared.Guard)
local ItemData = require(Shared.ItemData)
local MarketRules = require(Shared.MarketRules)
local Net = require(Shared.Net)
local Util = require(Shared.Util)

local MarketService = {}
MarketService.Now = os.time -- đồng hồ (test thay được)

-- Lần mua quá TX_LIMIT giây thì sổ chợ từ chối; lần mua dở quá TX_GRACE giây mới được đối chiếu và hoàn ngọc
-- (để một lần ghi còn đang chạy ở server cũ không thể "rơi xuống" sau khi đã hoàn ngọc).
local TX_LIMIT = 60
local TX_GRACE = 120
local MAIL_MAX = 50
local SCAN_COOLDOWN = 10

local services
local listings, mail, index
local getOptions -- DataStoreGetOptions (UseCache = false) khi có
local cache = { Entries = {}, Time = -math.huge, Loading = false }
local busy = {} -- [player] = true khi đang đăng / mua / hủy
local settling = {} -- [listingId] = true khi đang chốt
local inflight = {} -- [txId] = true khi lần mua đang chạy trên server này
local lastScan = {} -- [player] = thời điểm quét toàn bộ tin gần nhất

local function now()
	return MarketService.Now()
end

local function listingKey(id)
	return "L_" .. id
end

local function mailKey(userId)
	return "M_" .. tostring(userId)
end

-- Gọi API Roblox có thử lại. Trả về (true, kết quả) hoặc (false, lỗi)
local function call(fn, ...)
	local args = table.pack(...)
	local lastError
	for attempt = 1, 3 do
		local ok, result = pcall(fn, table.unpack(args, 1, args.n))
		if ok then
			return true, result
		end
		lastError = result
		if attempt < 3 then
			task.wait(attempt)
		end
	end
	warn("[Market] Lỗi API: " .. tostring(lastError))
	return false, lastError
end

local function log(kind, record, extra)
	print(
		string.format(
			"[Market] %s %s %s x%d giá %d bán=%s mua=%s %s",
			kind,
			tostring(record.Id),
			tostring(record.ItemId),
			record.Count or 0,
			record.Price or 0,
			tostring(record.Seller),
			tostring(record.Buyer),
			extra or ""
		)
	)
end

-- Profile còn do server này giữ khóa (và còn là profile `expected` nếu truyền vào)
local function live(player, expected)
	local profile = services.DataService:GetProfile(player)
	if not profile or not profile.CanSave or profile.Released then
		return nil
	end
	if expected and profile ~= expected then
		return nil
	end
	return profile
end

local function notify(player, kind, key, ...)
	if player.Parent then
		services.PlayerService:NotifyT(player, kind, key, ...)
	end
end

local function itemName(player, itemId)
	local item = ItemData.ById[itemId]
	return if item then services.PlayerService:Lang(player).name(item) else tostring(itemId)
end

local function giveItems(data, itemId, count)
	data.Inventory[itemId] = (data.Inventory[itemId] or 0) + count
end

local function takeItems(data, itemId, count)
	local left = (data.Inventory[itemId] or 0) - count
	data.Inventory[itemId] = if left > 0 then left else nil
end

local function addHistory(data, entry)
	local history = data.Market.History
	entry.Time = entry.Time or now()
	table.insert(history, 1, entry)
	while #history > Config.Market.HistorySize do
		table.remove(history)
	end
end

local function save(player)
	return services.DataService:SaveProfile(player)
end

local function changed(player)
	services.PlayerService:Changed(player)
end

-- Đọc bản ghi mới nhất (không dùng bộ nhớ đệm 4 giây của GetAsync). Trả về (ok, bản ghi | nil)
local function readListing(id)
	return call(listings.GetAsync, listings, listingKey(id), getOptions)
end

-- ===== Chỉ mục MemoryStore =====
local function summary(record)
	return {
		Id = record.Id,
		ItemId = record.ItemId,
		Count = record.Count,
		Price = record.Price,
		Seller = record.Seller,
		SellerName = record.SellerName,
		Created = record.Created,
		Expires = record.Expires,
	}
end

local function indexAdd(record)
	if not index then
		return
	end
	local ttl = math.max(60, math.floor(record.Expires - now()))
	if call(index.SetAsync, index, record.Id, summary(record), ttl, record.Price) then
		for _, entry in cache.Entries do
			if entry.Id == record.Id then
				return
			end
		end
		table.insert(cache.Entries, summary(record))
	end
end

local function indexRemove(id)
	for i = #cache.Entries, 1, -1 do
		if cache.Entries[i].Id == id then
			table.remove(cache.Entries, i)
		end
	end
	if index then
		call(index.RemoveAsync, index, id)
	end
end

local function refreshCache()
	if not index or cache.Loading or now() - cache.Time < Config.Market.IndexRefresh then
		return
	end
	cache.Loading = true
	local entries, lower = {}, nil
	for _ = 1, Config.Market.IndexMaxPages do
		local ok, items =
			call(index.GetRangeAsync, index, Enum.SortDirection.Ascending, Config.Market.IndexPageSize, lower)
		if not ok or type(items) ~= "table" then
			break
		end
		for _, item in items do
			if type(item.value) == "table" then
				table.insert(entries, item.value)
			end
		end
		if #items < Config.Market.IndexPageSize then
			break
		end
		local last = items[#items]
		lower = { key = last.key, sortKey = last.sortKey }
	end
	cache.Entries = entries
	cache.Time = now()
	cache.Loading = false
end

-- ===== Hộp thư + báo người bán =====
local function sellerPlayer(userId)
	local player = Players:GetPlayerByUserId(userId)
	return if player and live(player) then player else nil
end

local settle -- khai báo trước (notifySeller gọi)

local function notifySeller(record)
	local seller = sellerPlayer(record.Seller)
	if seller then
		task.spawn(settle, seller, record.Id)
		return
	end
	call(mail.UpdateAsync, mail, mailKey(record.Seller), function(old)
		old = if type(old) == "table" then old else {}
		if Util.count(old) >= MAIL_MAX then
			return nil -- hộp thư đầy: người bán vẫn nhận khi quét tin của mình
		end
		old[record.Id] = record.Payout
		return old
	end)
	pcall(MessagingService.PublishAsync, MessagingService, Config.Market.MessageTopic, {
		U = record.Seller,
		L = record.Id,
	})
end

-- ===== Chốt tin của người bán =====
-- Tin Pending (đã ký quỹ, chưa chắc đã ghi lên sổ): ghi "Void" nếu sổ chưa có, để lần ghi muộn không thể lọt.
local function resolvePending(player, entry)
	local state, record
	local ok = call(listings.UpdateAsync, listings, listingKey(entry.Id), function(old)
		if old == nil then
			state = "Void"
			return { Id = entry.Id, State = "Void", Seller = player.UserId, ClosedAt = now() }
		end
		state = if type(old) == "table" then old.State else "Void"
		record = old
		return nil
	end)
	if ok and state == "Active" and type(record) == "table" then
		indexAdd(record) -- tin đã lên sổ nhưng lần đăng trước chưa kịp ghi chỉ mục
	end
	return if ok then state else nil
end

-- Đọc sổ và chốt một tin của `player`: đã bán -> cộng ngọc; hủy / hết hạn / Void -> trả đồ.
settle = function(player, id)
	local profile = live(player)
	local data = profile and profile.Data
	local entry = data and data.Market.Listings[id]
	if not entry or settling[id] then
		return false
	end
	settling[id] = true
	local record, ok = nil, false
	if entry.State == "Pending" then
		if now() - (entry.Created or 0) < TX_GRACE then
			settling[id] = nil
			return false
		end
		local state = resolvePending(player, entry)
		if state == "Void" then
			ok, record = true, { State = "Void" }
		elseif state then
			entry.State = "Active"
		end
	end
	if not record then
		if entry.Expires <= now() then
			-- Hết hạn: đổi Active -> Expired nguyên tử (người mua chen ngang thì thấy Sold)
			ok = call(listings.UpdateAsync, listings, listingKey(id), function(old)
				record = old
				if type(old) == "table" and old.State == "Active" then
					old.State = "Expired"
					old.ClosedAt = now()
					return old
				end
				return nil
			end)
		else
			ok, record = readListing(id)
		end
	end
	if not ok or not live(player, profile) or data.Market.Listings[id] ~= entry then
		settling[id] = nil
		return false
	end
	local done = false
	if type(record) ~= "table" then
		-- Sổ không có tin này (không thể xảy ra sau resolvePending) -> để lần quét sau
		done = false
	elseif record.State == "Sold" then
		data.Market.Listings[id] = nil
		data.Pearls += record.Payout -- chuyển từ người mua (đã trừ), thuế đã đốt
		addHistory(data, {
			Kind = "Sold",
			ItemId = entry.ItemId,
			Count = entry.Count,
			Price = record.Price,
			Pearls = record.Payout,
		})
		notify(
			player,
			"Rare",
			"Market.SoldNotice",
			itemName(player, entry.ItemId),
			Util.formatNumber(record.Payout),
			Util.formatNumber(record.Tax or 0)
		)
		done = true
	elseif record.State == "Cancelled" or record.State == "Expired" or record.State == "Void" then
		data.Market.Listings[id] = nil
		giveItems(data, entry.ItemId, entry.Count)
		addHistory(data, {
			Kind = if record.State == "Cancelled" then "Cancelled" else "Expired",
			ItemId = entry.ItemId,
			Count = entry.Count,
			Price = entry.Price,
		})
		notify(player, "Info", "Market.Returned", entry.Count, itemName(player, entry.ItemId))
		done = true
	elseif record.State == "Active" then
		entry.State = "Active"
	end
	settling[id] = nil
	if done then
		if record.State ~= "Sold" then
			indexRemove(id)
		end
		changed(player)
		save(player)
	end
	return done
end

-- ===== Mua: chốt lần mua dở =====
local function finishBuy(player, profile, txId, outcome, record)
	if not live(player, profile) then
		return -- rời game: bản lưu còn Buying[txId], lần vào sau đối chiếu
	end
	local data = profile.Data
	local pending = data.Market.Buying[txId]
	if not pending then
		return
	end
	if outcome == "Bought" then
		data.Market.Buying[txId] = nil
		giveItems(data, record.ItemId, record.Count)
		addHistory(data, {
			Kind = "Bought",
			ItemId = record.ItemId,
			Count = record.Count,
			Price = record.Price,
			Pearls = record.Price,
		})
		notify(
			player,
			"Success",
			"Market.Bought",
			record.Count,
			itemName(player, record.ItemId),
			Util.formatNumber(record.Price)
		)
	elseif outcome then
		data.Market.Buying[txId] = nil
		data.Pearls += pending.Price -- hoàn lại đúng số ngọc đã trừ của chính người này
		if outcome == "Own" then
			notify(player, "Error", "Market.ErrOwn")
		elseif outcome == "Price" then
			notify(player, "Error", "Market.ErrPriceChanged")
		else
			notify(player, "Info", "Market.Refunded", Util.formatNumber(pending.Price))
		end
	else
		notify(player, "Error", "Market.ErrStore")
		return
	end
	changed(player)
	save(player)
end

-- Lần mua dở (server sập / rời game giữa chừng): đối chiếu với sổ sau TX_GRACE giây
local function resolveBuying(player, txId)
	local profile = live(player)
	local pending = profile and profile.Data.Market.Buying[txId]
	if not pending or inflight[txId] or now() - (pending.Time or 0) < TX_GRACE then
		return
	end
	inflight[txId] = true
	local ok, record = readListing(pending.Listing)
	inflight[txId] = nil
	if not ok then
		return
	end
	if type(record) == "table" and record.State == "Sold" and record.Tx == txId then
		finishBuy(player, profile, txId, "Bought", record)
	else
		finishBuy(player, profile, txId, "Gone", record)
	end
end

-- Quét tin / lần mua dở của một người chơi (hết hạn theo giờ thì không cần đọc sổ)
local function sweepPlayer(player, full)
	local profile = live(player)
	if not profile then
		return
	end
	local market = profile.Data.Market
	for txId in market.Buying do
		resolveBuying(player, txId)
	end
	local ids = {}
	for id, entry in market.Listings do
		if full or entry.State == "Pending" or entry.Expires <= now() then
			table.insert(ids, id)
		end
	end
	for _, id in ids do
		settle(player, id)
	end
end

-- Hộp thư: chốt các tin đã bán khi người bán vắng mặt, rồi xóa những dòng đã chốt
local function readMail(player)
	local ok, box = call(mail.GetAsync, mail, mailKey(player.UserId), getOptions)
	if not ok or type(box) ~= "table" or next(box) == nil then
		return
	end
	for id in box do
		settle(player, id)
	end
	local profile = live(player)
	if not profile then
		return
	end
	local listingsNow = profile.Data.Market.Listings
	call(mail.UpdateAsync, mail, mailKey(player.UserId), function(old)
		if type(old) ~= "table" then
			return nil
		end
		for id in old do
			if not listingsNow[id] then
				old[id] = nil
			end
		end
		return old
	end)
end

-- ===== Yêu cầu từ client =====
local function ready(player)
	if not Config.Market.Enabled or not listings then
		notify(player, "Error", "Market.ErrDisabled")
		return nil
	end
	local profile = live(player)
	if not profile then
		notify(player, "Error", "Market.Unavailable")
		return nil
	end
	if busy[player] then
		notify(player, "Info", "Market.Busy")
		return nil
	end
	return profile
end

local function reasonArgs(reason)
	if reason == "Market.ErrPrice" then
		return Util.formatNumber(Config.Market.MinPrice), Util.formatNumber(Config.Market.MaxPrice)
	elseif reason == "Market.ErrTooMany" then
		return Config.Market.MaxListings
	end
	return nil
end

function MarketService:Post(player, itemId, count, price)
	local profile = ready(player)
	if not profile then
		return false
	end
	local item = Guard.lookup(ItemData.ById, itemId)
	count = Guard.integer(count, 1, Config.Market.MaxCount)
	price = Guard.integer(price, Config.Market.MinPrice, Config.Market.MaxPrice)
	local data = profile.Data
	local okRule, reason
	if not item then
		reason = "Market.ErrBadItem"
	elseif not count then
		reason = "Market.ErrCount"
	elseif not price then
		reason = "Market.ErrPrice"
	else
		okRule, reason = MarketRules.checkListing(data, item.Id, count, price)
	end
	if not okRule then
		notify(player, "Error", reason, reasonArgs(reason))
		return false
	end

	busy[player] = true
	local id = HttpService:GenerateGUID(false)
	local created = now()
	local entry = {
		Id = id,
		ItemId = item.Id,
		Count = count,
		Price = price,
		Created = created,
		Expires = created + Config.Market.DurationHours * 3600,
		State = "Pending",
	}
	-- Ký quỹ: trừ đồ + ghi tin vào bản lưu TRƯỚC khi đăng lên sổ chợ
	takeItems(data, item.Id, count)
	data.Market.Listings[id] = entry
	changed(player)
	if not save(player) then
		if live(player, profile) and data.Market.Listings[id] == entry then
			data.Market.Listings[id] = nil
			giveItems(data, item.Id, count)
			changed(player)
		end
		notify(player, "Error", "Market.ErrSave")
		busy[player] = nil
		return false
	end

	local record = {
		Id = id,
		Seller = player.UserId,
		SellerName = player.DisplayName,
		ItemId = item.Id,
		Count = count,
		Price = price,
		Created = created,
		Expires = entry.Expires,
		State = "Active",
	}
	local outcome
	local ok = call(listings.UpdateAsync, listings, listingKey(id), function(old)
		if old == nil then
			outcome = "Created"
			return record
		end
		outcome = if type(old) == "table" and old.State == "Void" then "Void" else "Created"
		return nil
	end)
	busy[player] = nil
	if ok and outcome == "Created" then
		entry.State = "Active"
		log("POST", record)
		indexAdd(record)
		changed(player)
		notify(player, "Success", "Market.Posted", count, itemName(player, item.Id), Util.formatNumber(price))
		return true
	end
	if ok and outcome == "Void" then
		entry.Created = 0 -- cho phép chốt ngay
		settle(player, id)
	else
		notify(player, "Error", "Market.ErrStore") -- tin còn Pending, lần quét sau tự xử lý
	end
	return false
end

function MarketService:Buy(player, listingId, expectedPrice)
	local profile = ready(player)
	if not profile then
		return false
	end
	local price = Guard.integer(expectedPrice, Config.Market.MinPrice, Config.Market.MaxPrice)
	if not Guard.isShortString(listingId, 64) or not price then
		return false
	end
	local data = profile.Data
	if data.Market.Listings[listingId] then
		notify(player, "Error", "Market.ErrOwn")
		return false
	end
	if (data.Pearls or 0) < price then
		notify(player, "Error", "Market.ErrPearls", Util.formatNumber(price))
		return false
	end

	busy[player] = true
	local txId = HttpService:GenerateGUID(false)
	local started = now()
	-- Ký quỹ ngọc: trừ + ghi lần mua dở vào bản lưu TRƯỚC khi chạm sổ chợ
	data.Pearls -= price
	data.Market.Buying[txId] = { Listing = listingId, Price = price, Time = started }
	inflight[txId] = true
	changed(player)
	if not save(player) then
		if live(player, profile) and data.Market.Buying[txId] then
			data.Market.Buying[txId] = nil
			data.Pearls += price -- hoàn lại ngọc vừa trừ (chưa rời bản lưu)
			changed(player)
		end
		inflight[txId] = nil
		busy[player] = nil
		notify(player, "Error", "Market.ErrSave")
		return false
	end

	local tax = MarketRules.tax(price)
	local outcome, result
	local ok = call(listings.UpdateAsync, listings, listingKey(listingId), function(old)
		result = old
		if type(old) == "table" and old.Tx == txId then
			outcome = "Bought" -- lần thử trước đã ghi xong (chỉ mất phản hồi)
		elseif type(old) ~= "table" or old.State == "Void" then
			outcome = "Gone"
		elseif now() - started > TX_LIMIT then
			outcome = "Timeout"
		elseif old.State ~= "Active" then
			outcome = "Sold"
		elseif old.Expires <= now() then
			outcome = "Expired"
		elseif old.Seller == player.UserId then
			outcome = "Own"
		elseif old.Price ~= price then
			outcome = "Price"
		else
			outcome = "Bought"
			old.State = "Sold"
			old.Buyer = player.UserId
			old.BuyerName = player.DisplayName
			old.SoldAt = now()
			old.Tx = txId
			old.Tax = tax
			old.Payout = price - tax
			return old
		end
		return nil
	end)
	if not ok then
		-- Không rõ đã ghi chưa: đọc lại sổ, không chắc thì giữ lần mua dở cho lần quét sau
		local readOk, record = readListing(listingId)
		if readOk and type(record) == "table" and record.Tx == txId then
			ok, outcome, result = true, "Bought", record
		elseif readOk then
			ok, outcome = true, "Gone"
		end
	end
	inflight[txId] = nil
	busy[player] = nil
	if not ok then
		finishBuy(player, profile, txId, nil)
		return false
	end
	if outcome == "Bought" then
		log("SOLD", result, "thuế=" .. tax)
		indexRemove(listingId)
		finishBuy(player, profile, txId, outcome, result)
		notifySeller(result)
		return true
	end
	if outcome ~= "Own" and outcome ~= "Price" then
		indexRemove(listingId)
	end
	finishBuy(player, profile, txId, outcome, result)
	return false
end

function MarketService:Cancel(player, listingId)
	local profile = ready(player)
	if not profile then
		return false
	end
	local entry = Guard.lookup(profile.Data.Market.Listings, listingId)
	if not entry then
		return false
	end
	busy[player] = true
	if entry.State ~= "Pending" then
		call(listings.UpdateAsync, listings, listingKey(entry.Id), function(old)
			if type(old) == "table" and old.State == "Active" and old.Seller == player.UserId then
				old.State = "Cancelled"
				old.ClosedAt = now()
				return old
			end
			return nil
		end)
	end
	busy[player] = nil
	return settle(player, entry.Id)
end

-- "ALL": quét mọi tin của mình (giới hạn mỗi SCAN_COOLDOWN giây); id: nhận lại một tin
function MarketService:Claim(player, target)
	if not live(player) or not listings then
		return
	end
	if target == "ALL" then
		local t = now()
		if lastScan[player] and t - lastScan[player] < SCAN_COOLDOWN then
			return
		end
		lastScan[player] = t
		sweepPlayer(player, true)
		readMail(player)
	elseif Guard.lookup(live(player).Data.Market.Listings, target) then
		settle(player, target)
	end
end

local SORTS = { PriceAsc = true, PriceDesc = true, New = true }

-- Trả về trang tin đang bán theo bộ lọc (đọc từ bộ nhớ đệm của chỉ mục MemoryStore)
function MarketService:Browse(player, typeFilter, tier, minPrice, maxPrice, page, sort)
	if not live(player) then
		Net.fireClient("Market", player, "Browse", { Items = {}, Page = 1, Pages = 1, Unavailable = true })
		return
	end
	local market = Config.Market
	typeFilter = if Guard.lookup(ItemData.ByType, typeFilter) then typeFilter else nil
	tier = Guard.integer(tier, 1, ItemData.MaxTier)
	minPrice = Guard.integer(minPrice, 0, market.MaxPrice) or 0
	maxPrice = Guard.integer(maxPrice, 0, market.MaxPrice) or market.MaxPrice
	page = Guard.integer(page, 1, 10000) or 1
	sort = if typeof(sort) == "string" and SORTS[sort] then sort else "PriceAsc"
	refreshCache()

	local t = now()
	local found = {}
	for _, entry in cache.Entries do
		local item = ItemData.ById[entry.ItemId]
		if
			item
			and (entry.Expires or 0) > t
			and (not typeFilter or item.Type == typeFilter)
			and (not tier or item.Tier == tier)
			and entry.Price >= minPrice
			and entry.Price <= maxPrice
		then
			table.insert(found, entry)
		end
	end
	table.sort(found, function(a, b)
		if sort == "PriceDesc" then
			return a.Price > b.Price
		elseif sort == "New" then
			return (a.Created or 0) > (b.Created or 0)
		end
		return a.Price < b.Price
	end)
	local size = market.PageSize
	local pages = math.max(1, math.ceil(#found / size))
	page = math.min(page, pages)
	local items = {}
	for i = (page - 1) * size + 1, math.min(#found, page * size) do
		table.insert(items, found[i])
	end
	Net.fireClient("Market", player, "Browse", { Items = items, Page = page, Pages = pages, Total = #found })
end

-- ===== Vòng đời =====
local function onLoaded(player)
	if not listings or not live(player) then
		return
	end
	sweepPlayer(player, false)
	readMail(player)
end

function MarketService:Init(allServices)
	services = allServices
	local prefix = Config.Market.StorePrefix
	local ok, err = pcall(function()
		listings = DataStoreService:GetDataStore(prefix .. "Listings")
		mail = DataStoreService:GetDataStore(prefix .. "Mail")
	end)
	if not ok then
		listings, mail = nil, nil
		warn("[Market] Không mở được DataStore, chợ tạm đóng: " .. tostring(err))
	end
	local okIndex, map = pcall(function()
		return MemoryStoreService:GetSortedMap(prefix .. "Index")
	end)
	index = if okIndex then map else nil
	pcall(function()
		local options = Instance.new("DataStoreGetOptions")
		options.UseCache = false
		getOptions = options
	end)

	Net.onServerEvent("MarketBrowse", function(player, ...)
		self:Browse(player, ...)
	end)
	Net.onServerEvent("MarketPost", function(player, itemId, count, price)
		self:Post(player, itemId, count, price)
	end)
	Net.onServerEvent("MarketBuy", function(player, listingId, price)
		self:Buy(player, listingId, price)
	end)
	Net.onServerEvent("MarketCancel", function(player, listingId)
		self:Cancel(player, listingId)
	end)
	Net.onServerEvent("MarketClaim", function(player, target)
		self:Claim(player, target)
	end)
end

function MarketService:Start()
	if not listings then
		return
	end
	services.PlayerService.Events.Loaded:Connect(function(player)
		task.spawn(onLoaded, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		lastScan[player] = nil
	end)
	task.spawn(function()
		local ok, err = pcall(
			MessagingService.SubscribeAsync,
			MessagingService,
			Config.Market.MessageTopic,
			function(message)
				local payload = message.Data
				if type(payload) ~= "table" or type(payload.L) ~= "string" then
					return
				end
				local player = sellerPlayer(payload.U)
				if player then
					settle(player, payload.L)
				end
			end
		)
		if not ok then
			warn("[Market] Không đăng ký được MessagingService: " .. tostring(err))
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.Market.SweepInterval)
			for _, player in Players:GetPlayers() do
				task.spawn(sweepPlayer, player, false)
			end
		end
	end)
end

-- Để kiểm thử
MarketService._sweepPlayer = sweepPlayer
MarketService._settle = function(player, id)
	return settle(player, id)
end
MarketService._onLoaded = onLoaded
MarketService._cache = cache

return MarketService
