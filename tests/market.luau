-- Kiểm thử chợ người chơi (MarketService) bằng DataStore / MemoryStore / MessagingService giả.
-- Mỗi "server" có DataService thật (khóa phiên) + MarketService riêng, dùng chung các kho giả.
-- Gọi từ tests/run.luau: require("./market")(test, check, Loader)

local Loader

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = deepCopy(inner)
	end
	return copy
end

-- DataStore giả.
--   Fail = số lần UpdateAsync tới ném lỗi (không ghi); CommitThenFail = số lần ghi xong rồi mới ném lỗi
--   (mất phản hồi); GetFail = số lần GetAsync ném lỗi; Hold = true: lần UpdateAsync tới nhường luồng
--   (coroutine.yield) TRƯỚC khi đọc, để test chen một giao dịch khác vào giữa.
local function fakeStore()
	local store = { Data = {}, Fail = 0, CommitThenFail = 0, GetFail = 0, Hold = false }
	function store:UpdateAsync(key, transform)
		if self.Hold then
			self.Hold = false
			coroutine.yield("hold")
		end
		if self.Fail > 0 then
			self.Fail -= 1
			error("DataStore giả: lỗi mạng")
		end
		local new = transform(deepCopy(self.Data[key]))
		if new ~= nil then
			self.Data[key] = deepCopy(new)
		end
		if self.CommitThenFail > 0 then
			self.CommitThenFail -= 1
			error("DataStore giả: mất phản hồi")
		end
		return new
	end
	function store:GetAsync(key)
		if self.GetFail > 0 then
			self.GetFail -= 1
			error("DataStore giả: lỗi đọc")
		end
		return deepCopy(self.Data[key])
	end
	return store
end

-- MemoryStore SortedMap giả: sắp theo (sortKey, key) như Roblox
local function fakeSortedMap()
	local map = { Items = {} }
	function map:SetAsync(key, value, _, sortKey)
		self.Items[key] = { key = key, value = deepCopy(value), sortKey = sortKey }
		return true
	end
	function map:RemoveAsync(key)
		self.Items[key] = nil
	end
	function map:GetRangeAsync(_, count, lower)
		local list = {}
		for _, item in self.Items do
			table.insert(list, item)
		end
		table.sort(list, function(a, b)
			if a.sortKey ~= b.sortKey then
				return a.sortKey < b.sortKey
			end
			return a.key < b.key
		end)
		local out = {}
		for _, item in list do
			if
				not lower
				or item.sortKey > lower.sortKey
				or (item.sortKey == lower.sortKey and item.key > lower.key)
			then
				table.insert(out, { key = item.key, value = deepCopy(item.value), sortKey = item.sortKey })
				if #out >= count then
					break
				end
			end
		end
		return out
	end
	return map
end

local function fakeSignal()
	local signal = { Handlers = {} }
	function signal:Connect(handler)
		table.insert(self.Handlers, handler)
	end
	function signal:Fire(...)
		for _, handler in self.Handlers do
			handler(...)
		end
	end
	return signal
end

local function fakePlayer(userId)
	local player = { Name = "P" .. userId, DisplayName = "NgưDân" .. userId, UserId = userId, Parent = {} }
	player.LocaleId = "vi-vn"
	function player:Kick(message)
		self.Kicked = message
		self.Parent = nil
	end
	return player
end

-- "Thế giới": các kho dùng chung giữa mọi server
local function makeWorld()
	return {
		Players = fakeStore(),
		Listings = fakeStore(),
		Mail = fakeStore(),
		Index = fakeSortedMap(),
		Subscribers = {},
		Guid = 0,
		Clock = 1000000,
	}
end

local function makeServer(world, jobId)
	local server = { Online = {}, Notes = {}, Sent = {} }
	local spawned = setmetatable({}, { __mode = "k" })
	-- task giả: luồng do task.spawn tạo dừng hẳn ở task.wait (vòng quét không chạy mãi); luồng chính bỏ qua chờ
	local fakeTask = {
		wait = function()
			if spawned[coroutine.running()] then
				coroutine.yield()
			end
		end,
		spawn = function(fn, ...)
			local thread = coroutine.create(fn)
			spawned[thread] = true
			local ok, err = coroutine.resume(thread, ...)
			if not ok then
				error(err, 0)
			end
		end,
		defer = function(fn, ...)
			fn(...)
		end,
	}
	local noop = function() end
	local DataService = Loader.load("src/server/Services/DataService.luau", {
		Services = {
			DataStoreService = {
				GetDataStore = function()
					return world.Players
				end,
			},
			RunService = {
				IsStudio = function()
					return false
				end,
			},
		},
		Game = { JobId = jobId, BindToClose = noop },
		Globals = { warn = noop, task = fakeTask },
	})
	DataService:Init()
	local Locale = Loader.shared("Locale")
	local PlayerService = { Events = { Loaded = fakeSignal() } }
	function PlayerService:GetData(player)
		local profile = DataService:GetProfile(player)
		return profile and profile.Data
	end
	function PlayerService:Changed() end
	function PlayerService:NotifyT(player, kind, key)
		table.insert(server.Notes, { UserId = player.UserId, Kind = kind, Key = key })
	end
	function PlayerService:Lang()
		return Locale.translator("vi")
	end
	local net = { Handlers = {} }
	function net.onServerEvent(name, handler)
		net.Handlers[name] = handler
	end
	function net.fireClient(remote, player, event, payload)
		table.insert(
			server.Sent,
			{ Remote = remote, UserId = player.UserId, Event = event, Payload = payload }
		)
	end
	local players = { PlayerRemoving = fakeSignal() }
	function players:GetPlayerByUserId(userId)
		return server.Online[userId]
	end
	function players:GetPlayers()
		local list = {}
		for _, player in server.Online do
			table.insert(list, player)
		end
		return list
	end
	local Market = Loader.load("src/server/Services/MarketService.luau", {
		Services = {
			DataStoreService = {
				GetDataStore = function(_, name)
					return if string.find(name, "Listings") then world.Listings else world.Mail
				end,
			},
			MemoryStoreService = {
				GetSortedMap = function()
					return world.Index
				end,
			},
			MessagingService = {
				PublishAsync = function(_, _, data)
					for _, callback in world.Subscribers do
						callback({ Data = deepCopy(data) })
					end
				end,
				SubscribeAsync = function(_, _, callback)
					table.insert(world.Subscribers, callback)
				end,
			},
			HttpService = {
				GenerateGUID = function()
					world.Guid += 1
					return "guid-" .. world.Guid
				end,
			},
			Players = players,
		},
		Shared = { Net = net },
		Globals = { warn = noop, print = noop, task = fakeTask },
	})
	Market.Now = function()
		return world.Clock
	end
	Market:Init({ DataService = DataService, PlayerService = PlayerService })
	Market:Start()
	server.DataService = DataService
	server.PlayerService = PlayerService
	server.Market = Market
	server.Net = net
	server.Players = players

	function server:Join(player, setup)
		local profile = DataService:LoadProfile(player)
		assert(profile, "không tải được " .. player.Name)
		if setup then
			setup(profile.Data)
			DataService:SaveProfile(player)
		end
		self.Online[player.UserId] = player
		PlayerService.Events.Loaded:Fire(player)
		return profile.Data
	end
	function server:Leave(player)
		self.Online[player.UserId] = nil
		DataService:ReleaseProfile(player)
		players.PlayerRemoving:Fire(player)
	end
	function server:Data(player)
		return PlayerService:GetData(player)
	end
	function server:Noted(userId, key)
		for _, note in self.Notes do
			if note.UserId == userId and note.Key == key then
				return true
			end
		end
		return false
	end
	return server
end

-- Tổng ngọc / vật phẩm trong toàn thế giới (bản lưu + đang ký quỹ) để kiểm không nhân / không mất
local function savedRecord(world, player)
	return world.Players.Data["Player_" .. player.UserId]
end

local function totals(world, players, itemId)
	local pearls, items = 0, 0
	for _, player in players do
		local record = savedRecord(world, player)
		pearls += record.Pearls
		items += record.Inventory[itemId] or 0
		for _, entry in record.Market.Listings do
			if entry.ItemId == itemId then
				items += entry.Count
			end
		end
		for _, pending in record.Market.Buying do
			pearls += pending.Price
		end
	end
	return pearls, items
end

return function(test, check, Loader_)
	Loader = Loader_
	local Config = Loader.shared("Config")
	local MarketRules = Loader.shared("MarketRules")
	local Market = Config.Market
	local ITEM = "Bait_3"

	local function seller(data)
		data.Inventory[ITEM] = 20
		data.Inventory.Rod_2 = 1
		data.Equipped.Rod = "Rod_2"
	end
	local function rich(data)
		data.Pearls = 1000
	end

	-- Thế giới có người bán A (server 1) và người mua B (server 2)
	local function setup()
		local world = makeWorld()
		local s1, s2 = makeServer(world, "job-1"), makeServer(world, "job-2")
		local a, b = fakePlayer(1), fakePlayer(2)
		s1:Join(a, seller)
		s2:Join(b, rich)
		return world, s1, s2, a, b
	end

	local function onlyListing(world)
		for key, record in world.Listings.Data do
			return string.sub(key, 3), record
		end
		return nil
	end

	test("chợ: thuế ~5% làm tròn lên, ít nhất 1, người bán nhận phần còn lại", function()
		check(MarketRules.tax(100) == 5 and MarketRules.payout(100) == 95, "100 -> thuế 5")
		check(MarketRules.tax(2) == 1 and MarketRules.payout(2) == 1, "giá nhỏ nhất vẫn có thuế 1")
		check(MarketRules.tax(30) == 2, "làm tròn lên")
		for _, price in { Market.MinPrice, 7, 999, Market.MaxPrice } do
			check(MarketRules.payout(price) + MarketRules.tax(price) == price, "thuế + nhận = giá")
			check(MarketRules.payout(price) >= 0 and MarketRules.payout(price) < price, "luôn đốt bớt")
		end
	end)

	test("chợ: đăng bán ký quỹ đồ, ghi sổ + chỉ mục, bản lưu đã trừ đồ", function()
		local world, s1, _, a = setup()
		check(s1.Market:Post(a, ITEM, 5, 100), "đăng được")
		local id, record = onlyListing(world)
		check(
			record and record.State == "Active" and record.Seller == 1 and record.Count == 5,
			"sổ có tin Active"
		)
		check(record.Expires == world.Clock + Market.DurationHours * 3600, "hết hạn sau N giờ")
		check(world.Index.Items[id] and world.Index.Items[id].sortKey == 100, "chỉ mục sắp theo giá")
		check(s1:Data(a).Inventory[ITEM] == 15, "trừ đồ khỏi túi")
		local saved = savedRecord(world, a)
		check(saved.Inventory[ITEM] == 15 and saved.Market.Listings[id], "bản lưu đã ghi ký quỹ")
		check(s1:Data(a).Market.Listings[id].State == "Active", "tin của tôi: đang bán")
	end)

	test("chợ: tab Mua lọc theo loại / bậc / giá, phân trang", function()
		local world, s1, s2, a, b = setup()
		s1:Data(a).Inventory.Potion_Small = 50
		for i = 1, 6 do
			s1.Market:Post(a, ITEM, 1, 10 * i)
		end
		s1.Market:Post(a, "Potion_Small", 2, 15)
		s2.Market:Browse(b, nil, nil, nil, nil, 1, "PriceAsc")
		local sent = s2.Sent[#s2.Sent]
		check(sent.Event == "Browse" and sent.Payload.Total == 7, "thấy cả 7 tin từ server khác")
		check(sent.Payload.Items[1].Price == 10, "rẻ trước")
		s2.Market._cache.Time = -math.huge
		s2.Market:Browse(b, "Potion", nil, nil, nil, 1, "PriceDesc")
		sent = s2.Sent[#s2.Sent]
		check(sent.Payload.Total == 1 and sent.Payload.Items[1].ItemId == "Potion_Small", "lọc theo loại")
		s2.Market:Browse(b, nil, 3, 20, 40, 1, "PriceDesc")
		sent = s2.Sent[#s2.Sent]
		check(sent.Payload.Total == 3 and sent.Payload.Items[1].Price == 40, "lọc bậc + khoảng giá")
		s2.Market:Browse(b, nil, nil, nil, nil, 99, "Lạ")
		sent = s2.Sent[#s2.Sent]
		check(sent.Payload.Page == sent.Payload.Pages, "trang quá lớn thì kẹp về trang cuối")
	end)

	test(
		"chợ: mua -> người mua có đồ, người bán online server khác nhận ngọc (trừ thuế)",
		function()
			local world, s1, s2, a, b = setup()
			local pearls0, items0 = totals(world, { a, b }, ITEM)
			s1.Market:Post(a, ITEM, 5, 100)
			local id = onlyListing(world)
			check(s2.Market:Buy(b, id, 100), "mua được")
			check(
				s2:Data(b).Pearls == 900 and s2:Data(b).Inventory[ITEM] == 5,
				"người mua: -100 ngọc, +5 đồ"
			)
			check(s1:Data(a).Pearls == 95, "người bán nhận 95 qua MessagingService")
			check(next(s1:Data(a).Market.Listings) == nil, "tin đã chốt khỏi bản lưu")
			check(
				world.Listings.Data["L_" .. id].State == "Sold" and world.Listings.Data["L_" .. id].Buyer == 2,
				"sổ ghi Sold"
			)
			check(world.Index.Items[id] == nil, "gỡ khỏi chỉ mục")
			local pearls1, items1 = totals(world, { a, b }, ITEM)
			check(
				pearls1 == pearls0 - MarketRules.tax(100),
				"tổng ngọc chỉ giảm đúng phần thuế"
			)
			check(items1 == items0, "tổng vật phẩm không đổi")
			check(s1:Data(a).Market.History[1].Kind == "Sold", "lịch sử người bán")
			check(s2:Data(b).Market.History[1].Kind == "Bought", "lịch sử người mua")
		end
	)

	test("chợ: người bán offline -> ngọc vào hộp thư, nhận khi vào lại", function()
		local world, s1, s2, a, b = setup()
		s1.Market:Post(a, ITEM, 3, 50)
		local id = onlyListing(world)
		s1:Leave(a)
		check(s2.Market:Buy(b, id, 50), "mua khi người bán offline")
		local box = world.Mail.Data.M_1
		check(box and box[id] == MarketRules.payout(50), "hộp thư có tiền bán")
		check(savedRecord(world, a).Pearls == 0, "chưa cộng khi offline")
		local s3 = makeServer(world, "job-3")
		local data = s3:Join(a)
		check(data.Pearls == MarketRules.payout(50), "vào lại thì nhận ngọc")
		check(next(world.Mail.Data.M_1) == nil, "hộp thư đã dọn")
		check(savedRecord(world, a).Pearls == MarketRules.payout(50), "đã lưu")
		-- Vào lại lần nữa không nhận thêm
		s3:Leave(a)
		local again = makeServer(world, "job-4"):Join(a)
		check(again.Pearls == MarketRules.payout(50), "không nhận hai lần")
	end)

	test(
		"chợ: hai người mua cùng lúc -> một người thành công, người kia được hoàn ngọc",
		function()
			local world, s1, s2, a, b = setup()
			local s3 = makeServer(world, "job-3")
			local c = fakePlayer(3)
			s3:Join(c, rich)
			local pearls0, items0 = totals(world, { a, b, c }, ITEM)
			s1.Market:Post(a, ITEM, 4, 200)
			local id = onlyListing(world)
			-- B tới trước nhưng bị chậm ngay trước khi đọc sổ; C chen vào mua xong
			world.Listings.Hold = true
			local thread = coroutine.create(function()
				return s2.Market:Buy(b, id, 200)
			end)
			local _, state = coroutine.resume(thread)
			check(state == "hold", "B đang chờ sổ")
			check(s2:Data(b).Pearls == 800, "B đã bị trừ ngọc ký quỹ")
			check(s3.Market:Buy(c, id, 200), "C mua được")
			local _, bResult = coroutine.resume(thread)
			check(bResult == false, "B thất bại")
			check(
				s2:Data(b).Pearls == 1000 and (s2:Data(b).Inventory[ITEM] or 0) == 0,
				"B được hoàn đủ ngọc"
			)
			check(s2:Noted(2, "Market.Refunded"), "B được báo hoàn ngọc")
			check(s3:Data(c).Inventory[ITEM] == 4 and s3:Data(c).Pearls == 800, "C có đồ")
			check(s1:Data(a).Pearls == MarketRules.payout(200), "người bán nhận đúng một lần")
			local pearls1, items1 = totals(world, { a, b, c }, ITEM)
			check(
				pearls1 == pearls0 - MarketRules.tax(200) and items1 == items0,
				"không nhân ngọc / đồ"
			)
		end
	)

	test("chợ: hủy tin trả đồ, sau đó không ai mua được", function()
		local world, s1, s2, a, b = setup()
		s1.Market:Post(a, ITEM, 6, 30)
		local id = onlyListing(world)
		check(s1.Market:Cancel(a, id), "hủy được")
		check(s1:Data(a).Inventory[ITEM] == 20 and next(s1:Data(a).Market.Listings) == nil, "đồ về túi")
		check(world.Listings.Data["L_" .. id].State == "Cancelled", "sổ ghi Cancelled")
		check(not s2.Market:Buy(b, id, 30), "mua tin đã hủy thất bại")
		check(s2:Data(b).Pearls == 1000, "hoàn ngọc")
		check(not s2.Market:Cancel(b, id), "người khác không hủy được")
	end)

	test("chợ: tin hết hạn trả đồ về, mua sau hạn bị từ chối", function()
		local world, s1, s2, a, b = setup()
		s1.Market:Post(a, ITEM, 2, 40)
		local id = onlyListing(world)
		world.Clock += Market.DurationHours * 3600 + 1
		check(not s2.Market:Buy(b, id, 40), "hết hạn thì không mua được")
		check(s2:Data(b).Pearls == 1000, "hoàn ngọc")
		s1.Market._sweepPlayer(a, false)
		check(s1:Data(a).Inventory[ITEM] == 20, "trả đồ khi quét")
		check(world.Listings.Data["L_" .. id].State == "Expired", "sổ ghi Expired")
		check(s1:Data(a).Market.History[1].Kind == "Expired", "lịch sử")
	end)

	test("chợ: chốt nhiều lần (tin nhắn + quét + hộp thư) chỉ cộng một lần", function()
		local world, s1, s2, a, b = setup()
		s1.Market:Post(a, ITEM, 1, 80)
		local id = onlyListing(world)
		s2.Market:Buy(b, id, 80)
		local after = s1:Data(a).Pearls
		s1.Market._settle(a, id)
		s1.Market._sweepPlayer(a, true)
		s1.Market._onLoaded(a)
		world.Subscribers[1]({ Data = { U = 1, L = id } })
		check(s1:Data(a).Pearls == after and after == MarketRules.payout(80), "không cộng lại")
	end)

	test(
		"chợ: sổ ghi xong nhưng mất phản hồi -> thử lại vẫn tính là đã mua, không hoàn",
		function()
			local world, s1, s2, a, b = setup()
			s1.Market:Post(a, ITEM, 2, 60)
			local id = onlyListing(world)
			world.Listings.CommitThenFail = 1
			check(s2.Market:Buy(b, id, 60), "mua thành công")
			check(
				s2:Data(b).Pearls == 940 and s2:Data(b).Inventory[ITEM] == 2,
				"trừ đúng một lần, có đồ"
			)
			check(next(s2:Data(b).Market.Buying) == nil, "không còn lần mua dở")
		end
	)

	test(
		"chợ: không rõ kết quả -> giữ lần mua dở, đối chiếu sau (đã ghi: giao đồ; chưa ghi: hoàn ngọc)",
		function()
			local world, s1, s2, a, b = setup()
			s1.Market:Post(a, ITEM, 2, 60)
			s1.Market:Post(a, ITEM, 3, 70)
			local ids = {}
			for key in world.Listings.Data do
				table.insert(ids, string.sub(key, 3))
			end
			table.sort(ids)
			-- Lần 1: ghi xong nhưng mọi phản hồi đều mất, đọc lại cũng lỗi
			world.Listings.CommitThenFail, world.Listings.GetFail = 3, 3
			check(not s2.Market:Buy(b, ids[1], 60), "chưa xác nhận được")
			check(
				s2:Data(b).Pearls == 940 and (s2:Data(b).Inventory[ITEM] or 0) == 0,
				"ngọc vẫn ký quỹ"
			)
			-- Lần 2: không ghi được, đọc lại cũng lỗi
			world.Listings.Fail, world.Listings.GetFail = 3, 3
			check(not s2.Market:Buy(b, ids[2], 70), "lỗi mạng")
			check(s2:Data(b).Pearls == 870, "ngọc vẫn ký quỹ")
			-- Server sập: bản lưu còn 2 lần mua dở; vào server khác sau thời gian chờ thì đối chiếu
			local s3 = makeServer(world, "job-3")
			s2.Online[2] = nil
			world.Players.Data.Player_2.SessionLock = nil
			world.Clock += 300
			local data = s3:Join(b)
			check(data.Inventory[ITEM] == 2, "lần đã ghi: nhận đồ")
			check(data.Pearls == 870 + 70, "lần chưa ghi: hoàn ngọc")
			check(next(data.Market.Buying) == nil, "hết lần mua dở")
			check(world.Listings.Data["L_" .. ids[2]].State == "Active", "tin chưa bán vẫn mở")
		end
	)

	test(
		"chợ: đăng lỗi giữa chừng -> tin Pending, quét sau thì hủy (Void) và trả đồ",
		function()
			local world, s1, _, a = setup()
			world.Listings.Fail = 3
			check(not s1.Market:Post(a, ITEM, 4, 25), "đăng lỗi")
			check(s1:Data(a).Inventory[ITEM] == 16, "đồ vẫn ký quỹ")
			local id = next(s1:Data(a).Market.Listings)
			s1.Market._sweepPlayer(a, false)
			check(s1:Data(a).Market.Listings[id], "chưa quá thời gian chờ thì giữ")
			world.Clock += 300
			s1.Market._sweepPlayer(a, false)
			check(s1:Data(a).Inventory[ITEM] == 20, "trả đồ")
			check(world.Listings.Data["L_" .. id].State == "Void", "sổ khóa tin bằng Void")
		end
	)

	test(
		"chợ: luật đăng bán (đồ đeo, đồ khởi đầu, giá, số tin) và Guard chặn dữ liệu sai",
		function()
			local world, s1, s2, a, b = setup()
			local data = s1:Data(a)
			data.Inventory.Rod_1 = 2
			check(not s1.Market:Post(a, "Rod_2", 1, 50), "đồ đang đeo (chỉ có 1)")
			check(s1:Noted(1, "Market.ErrEquipped"), "báo lý do đồ đeo")
			check(not s1.Market:Post(a, "Rod_1", 1, 50), "đồ khởi đầu miễn phí")
			check(not s1.Market:Post(a, ITEM, 1, Market.MinPrice - 1), "giá dưới tối thiểu")
			check(not s1.Market:Post(a, ITEM, 1, Market.MaxPrice + 1), "giá trên tối đa")
			check(not s1.Market:Post(a, ITEM, 21, 50), "không đủ đồ")
			local bad = { 0 / 0, math.huge, -5, 1.5, "10", {}, true }
			for _, value in bad do
				check(not s1.Market:Post(a, ITEM, value, 50), "số lượng sai: " .. tostring(value))
				check(not s1.Market:Post(a, ITEM, 1, value), "giá sai: " .. tostring(value))
				check(not s2.Market:Buy(b, "guid-1", value), "giá mua sai: " .. tostring(value))
			end
			check(not s1.Market:Post(a, string.rep("x", 500), 1, 50), "id dài")
			check(not s1.Market:Post(a, "__index", 1, 50), "id lạ")
			check(not s2.Market:Buy(b, { "guid-1" }, 50), "id mua là bảng")
			-- Handler remote không lỗi với dữ liệu bậy
			for _, name in { "MarketBrowse", "MarketPost", "MarketBuy", "MarketCancel", "MarketClaim" } do
				local handler = s1.Net.Handlers[name]
				check(handler, "đã đăng ký " .. name)
				handler(a, 0 / 0, {}, -1, math.huge, "x", nil)
				handler(a)
			end
			check(data.Inventory[ITEM] == 20 and next(data.Market.Listings) == nil, "không gì thay đổi")
			check(s2:Data(b).Pearls == 1000, "ngọc người mua không đổi")
			for i = 1, Market.MaxListings do
				check(s1.Market:Post(a, ITEM, 1, 10 + i), "tin " .. i)
			end
			check(not s1.Market:Post(a, ITEM, 1, 10), "quá số tin tối đa")
			check(not s1.Market:Buy(a, next(data.Market.Listings), 11), "không mua tin của mình")
		end
	)

	test("chợ: không đủ ngọc thì không trừ gì; Net khai báo đủ remote chợ", function()
		local world, s1, s2, a, b = setup()
		s1.Market:Post(a, ITEM, 1, 5000)
		local id = onlyListing(world)
		check(not s2.Market:Buy(b, id, 5000), "thiếu ngọc")
		check(s2:Data(b).Pearls == 1000 and next(s2:Data(b).Market.Buying) == nil, "không ký quỹ")
		local Net = Loader.load("src/shared/Net.luau", {
			Globals = { warn = function() end },
			Services = {
				RunService = {
					IsServer = function()
						return true
					end,
				},
			},
		})
		for _, name in { "MarketBrowse", "MarketPost", "MarketBuy", "MarketCancel", "MarketClaim" } do
			check(
				Net.ClientToServer[name] and Net.ClientToServer[name] <= 3,
				name .. " có giới hạn tần suất"
			)
		end
		local player = { Name = "Thử" }
		check(
			Net.screen(player, "MarketBrowse", table.pack("Bait", 2, 0, 100, 1, "New")),
			"6 tham số hợp lệ"
		)
		check(not Net.screen(player, "MarketBuy", table.pack({ "x" }, 5)), "bảng bị chặn")
		check(not Net.screen(player, "MarketPost", table.pack("Bait_3", 1, 0 / 0)), "NaN bị chặn")
	end)
end
