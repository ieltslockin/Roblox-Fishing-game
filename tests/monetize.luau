-- Kiểm thử kiếm tiền (ProcessReceipt, Game Pass) và lưu dữ liệu (khóa phiên, backoff, migrate)
-- bằng DataStore giả. Gọi từ tests/run.luau: require("./monetize")(test, check, Loader)

local roblox = require("@lune/roblox")
local Decision = roblox.Enum.ProductPurchaseDecision
local Loader -- nhận từ tests/run.luau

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

-- DataStore giả: UpdateAsync chép sâu như DataStore thật; FailUpdates = số lần tới sẽ ném lỗi
local function fakeStore()
	local store = { Data = {}, FailUpdates = 0, Calls = 0 }
	function store:UpdateAsync(key, transform)
		self.Calls += 1
		if self.FailUpdates > 0 then
			self.FailUpdates -= 1
			error("DataStore giả: lỗi mạng")
		end
		local new = transform(deepCopy(self.Data[key]))
		if new ~= nil then
			self.Data[key] = deepCopy(new)
		end
		return new
	end
	return store
end

local function fakePlayer(userId)
	local player = {
		Name = "NgưDân" .. userId,
		DisplayName = "NgưDân" .. userId,
		UserId = userId,
		LocaleId = "vi-vn",
		Parent = {},
		MembershipType = roblox.Enum.MembershipType.None,
	}
	function player:Kick(message)
		self.Kicked = message
		self.Parent = nil
	end
	return player
end

-- Một "server": DataService với JobId riêng, dùng chung DataStore giả
local function makeServer(store, jobId, opts)
	opts = opts or {}
	local server = { Waits = {}, Close = {} }
	local spawned = setmetatable({}, { __mode = "k" })
	local DataService = Loader.load("src/server/Services/DataService.luau", {
		Services = {
			DataStoreService = {
				GetDataStore = function()
					return store
				end,
			},
			RunService = {
				IsStudio = function()
					return opts.Studio == true
				end,
			},
		},
		Game = {
			JobId = jobId,
			BindToClose = function(_, callback)
				table.insert(server.Close, callback)
			end,
		},
		Globals = {
			warn = function() end,
			-- task giả: luồng do task.spawn tạo sẽ dừng ở task.wait (vòng tự lưu không chạy mãi),
			-- còn luồng chính chỉ ghi lại thời gian chờ
			task = {
				wait = function(seconds)
					table.insert(server.Waits, seconds or 0)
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
			},
		},
	})
	DataService:Init()
	server.DataService = DataService
	return server
end

return function(test, check, Loader_)
	Loader = Loader_
	local Config = Loader.shared("Config")
	local Formulas = Loader.shared("Formulas")
	local ItemData = Loader.shared("ItemData")
	local KEY = "Player_101"

	test("dữ liệu: người mới được tạo bản lưu có khóa phiên + phiên bản", function()
		local store = fakeStore()
		local server = makeServer(store, "job-A")
		local player = fakePlayer(101)
		local profile = server.DataService:LoadProfile(player)
		check(profile and profile.CanSave, "phải tải được")
		check(profile.Data.SessionLock == nil, "khóa không nằm trong dữ liệu chơi")
		local record = store.Data[KEY]
		check(record.SessionLock.JobId == "job-A", "bản lưu phải ghi JobId: ")
		check(record.Version == server.DataService.CURRENT_VERSION, "ghi số phiên bản")
		check(record.StarterPackBought == false, "cờ Gói Khởi Đầu mặc định false")
	end)

	test("dữ liệu: migrate bản lưu cũ lên phiên bản mới", function()
		local DataService = makeServer(fakeStore(), "job-A").DataService
		local old = { Level = 7, Coins = 1234, Inventory = { Rod_2 = 1 }, Equipped = { Rod = "Rod_2" } }
		local data = DataService.migrate(old)
		check(data.Version == DataService.CURRENT_VERSION, "phải lên phiên bản hiện tại")
		check(data.Level == 7 and data.Coins == 1234, "giữ dữ liệu cũ")
		check(data.Inventory.Rod_1 == nil, "không tặng lại đồ khởi đầu")
		check(type(data.Receipts) == "table" and data.StarterPackBought == false, "bổ sung trường mới")
		check(data.Settings and data.Tutorial, "reconcile trường lồng nhau")
		local kept = DataService.migrate({
			Version = 2,
			Retention = { Daily = { Streak = 4 }, Badges = { FirstFish = true } },
			Settings = { Language = "en", LanguageChosen = true, Music = false },
		})
		check(kept.Retention.Daily.Streak == 4 and kept.Retention.Badges.FirstFish, "giữ data.Retention")
		check(kept.Settings.Language == "en" and kept.Settings.Music == false, "giữ data.Settings")
		for version = 1, DataService.CURRENT_VERSION - 1 do
			check(DataService.Migrations[version], "thiếu bước migrate từ v" .. version)
		end
	end)

	test("dữ liệu: v3 -> v4 cân nặng theo bậc + danh hiệu", function()
		local DataService = makeServer(fakeStore(), "job-A").DataService
		local FishData = Loader.shared("FishData")
		local data = DataService.migrate({
			Version = 3,
			Codex = { Tuna = 42.5, Anchovy = 0.1, Gone = 3 },
			FishBag = { { Species = "Tuna", Tier = 4, Weight = 30 } },
			Records = { TotalCaught = 9, TotalDefeated = 2, BestTier = 4, CoinsEarned = 0 },
			Retention = { Daily = { Last = 0, Streak = 1 }, Badges = {}, BestWeight = 60000 },
		})
		local tuna = FishData.ById.Tuna
		check(
			data.Codex.Tuna == tuna.MinWeight and data.Codex.Gone == nil,
			"sổ cá về mức nhẹ nhất, bỏ loài lạ"
		)
		local fish = data.FishBag[1]
		check(
			fish.Weight >= tuna.MinWeight and fish.Weight <= tuna.MaxWeight,
			"cá trong giỏ vào khoảng mới"
		)
		check(
			data.Retention.BestWeight == tuna.MinWeight,
			"kỷ lục bảng xếp hạng tính lại (cân)"
		)
		check(data.TitleTier == 4, "danh hiệu từ bậc cá cao nhất")
		check(DataService.migrate({ Level = 1 }).TitleTier == 0, "bản lưu mới: chưa có danh hiệu")
	end)

	test("dữ liệu: server khác đang giữ khóa thì chờ rồi kick, không ghi đè", function()
		local store = fakeStore()
		store.Data[KEY] =
			{ Version = 3, Level = 50, Coins = 999, SessionLock = { JobId = "job-B", Time = os.time() } }
		local server = makeServer(store, "job-A")
		local player = fakePlayer(101)
		check(server.DataService:LoadProfile(player) == nil, "không được tải khi bị khóa")
		check(player.Kicked ~= nil, "phải kick kèm thông báo")
		check(store.Data[KEY].Level == 50 and store.Data[KEY].SessionLock.JobId == "job-B", "không ghi đè")
		check(#server.Waits >= 2, "phải thử lại")
		for i = 2, #server.Waits do
			check(server.Waits[i] >= server.Waits[i - 1], "backoff phải tăng dần")
		end
		check(server.Waits[#server.Waits] <= Config.Data.BackoffMax, "backoff có trần")
	end)

	test("dữ liệu: khóa cũ (server sập) thì được chiếm", function()
		local store = fakeStore()
		local stale = os.time() - (Config.Data.SessionLockMinutes + 1) * 60
		store.Data[KEY] =
			{ Version = 3, Level = 50, Coins = 999, SessionLock = { JobId = "job-B", Time = stale } }
		local server = makeServer(store, "job-A")
		local profile = server.DataService:LoadProfile(fakePlayer(101))
		check(profile and profile.Data.Level == 50, "phải tải dữ liệu cũ")
		check(store.Data[KEY].SessionLock.JobId == "job-A", "đã chiếm khóa")
	end)

	test("dữ liệu: tải lỗi thì kick, không ghi đè bằng dữ liệu mặc định", function()
		for _, case in { "error", "corrupt", "newer" } do
			local store = fakeStore()
			store.Data[KEY] = { Version = 3, Level = 42, Coins = 5 }
			if case == "error" then
				store.FailUpdates = 1000
			elseif case == "corrupt" then
				store.Data[KEY] = "hỏng"
			else
				store.Data[KEY].Version = 999
			end
			local before = deepCopy(store.Data[KEY])
			local server = makeServer(store, "job-A")
			local player = fakePlayer(101)
			check(server.DataService:LoadProfile(player) == nil, case .. ": không được có profile")
			check(player.Kicked ~= nil, case .. ": phải kick")
			if type(before) == "table" then
				check(
					store.Data[KEY].Level == 42 and store.Data[KEY].Version == before.Version,
					case .. ": ghi đè"
				)
			else
				check(store.Data[KEY] == before, case .. ": ghi đè")
			end
		end
		-- Studio chưa bật API: chơi bằng dữ liệu tạm, không lưu
		local store = fakeStore()
		store.FailUpdates = 1000
		local profile = makeServer(store, "", { Studio = true }).DataService:LoadProfile(fakePlayer(101))
		check(profile and not profile.CanSave, "Studio: dữ liệu tạm không lưu")
	end)

	test("dữ liệu: lưu thử lại có backoff, rời game thì nhả khóa", function()
		local store = fakeStore()
		local server = makeServer(store, "job-A")
		local player = fakePlayer(101)
		local profile = server.DataService:LoadProfile(player)
		profile.Data.Coins = 777
		store.FailUpdates = Config.Data.SaveAttempts - 1
		check(server.DataService:SaveProfile(player), "lần cuối thành công thì trả true")
		check(store.Data[KEY].Coins == 777, "đã lưu")
		store.FailUpdates = Config.Data.SaveAttempts
		check(not server.DataService:SaveProfile(player), "hết lượt thử thì trả false")
		server.DataService:ReleaseProfile(player)
		check(store.Data[KEY].SessionLock == nil, "rời game phải nhả khóa")
		check(server.DataService:GetProfile(player) == nil, "xóa profile")
		-- Server khác vào ngay được
		local other = makeServer(store, "job-B")
		check(other.DataService:LoadProfile(fakePlayer(101)), "server mới tải được ngay")
	end)

	test("dữ liệu: mất khóa (server khác đã chiếm) thì ngừng lưu", function()
		local store = fakeStore()
		local server = makeServer(store, "job-A")
		local player = fakePlayer(101)
		local profile = server.DataService:LoadProfile(player)
		store.Data[KEY].SessionLock = { JobId = "job-B", Time = os.time() }
		store.Data[KEY].Coins = 4242
		profile.Data.Coins = 1
		check(not server.DataService:SaveProfile(player), "không được lưu")
		check(store.Data[KEY].Coins == 4242, "không ghi đè dữ liệu server mới")
		check(not profile.CanSave and player.Kicked, "ngừng lưu và kick")
	end)

	test("dữ liệu: BindToClose lưu + nhả khóa mọi người chơi", function()
		local store = fakeStore()
		local server = makeServer(store, "job-A")
		server.DataService:Start()
		check(#server.Close == 1, "phải đăng ký BindToClose")
		local a, b = fakePlayer(101), fakePlayer(102)
		server.DataService:LoadProfile(a).Data.Coins = 11
		server.DataService:LoadProfile(b).Data.Coins = 22
		server.Close[1]()
		check(store.Data.Player_101.Coins == 11 and store.Data.Player_102.Coins == 22, "đã lưu")
		check(
			store.Data.Player_101.SessionLock == nil and store.Data.Player_102.SessionLock == nil,
			"nhả khóa"
		)
	end)

	-- ===== ProcessReceipt =====
	local function makeShop(store)
		local server = makeServer(store or fakeStore(), "job-A")
		local players = {}
		local notes = {}
		local Monetization = Loader.load("src/server/Services/MonetizationService.luau", {
			Services = {
				MarketplaceService = {},
				Players = {
					GetPlayerByUserId = function(_, userId)
						return players[userId]
					end,
				},
			},
			Globals = { warn = function() end },
		})
		local Locale = Loader.shared("Locale")
		Monetization:Init({
			DataService = server.DataService,
			PlayerService = {
				GetData = function(_, player)
					local profile = server.DataService:GetProfile(player)
					return profile and profile.Data
				end,
				Changed = function() end,
				Lang = function()
					return Locale.translator("vi")
				end,
				Notify = function(_, _, text)
					table.insert(notes, text)
				end,
				NotifyT = function(_, _, _, key)
					table.insert(notes, key)
				end,
			},
		})
		return Monetization, server, players, notes
	end

	local PEARL_ID, STARTER_ID = 9001, 9002
	local function withIds(fn)
		local pearlPack = Config.DeveloperProducts[1]
		local oldPearl, oldStarter = pearlPack.ProductId, Config.StarterPack.ProductId
		pearlPack.ProductId, Config.StarterPack.ProductId = PEARL_ID, STARTER_ID
		local ok, err = pcall(fn, pearlPack)
		pearlPack.ProductId, Config.StarterPack.ProductId = oldPearl, oldStarter
		if not ok then
			error(err, 0)
		end
	end

	test("ProcessReceipt: chỉ Granted sau khi đã cộng VÀ lưu được", function()
		withIds(function(pearlPack)
			local store = fakeStore()
			local Monetization, server, players = makeShop(store)
			local player = fakePlayer(101)
			players[101] = player
			local data = server.DataService:LoadProfile(player).Data
			local receipt = { PlayerId = 101, ProductId = PEARL_ID, PurchaseId = "p1" }

			-- Lưu lỗi -> NotProcessedYet, hoàn tác
			store.FailUpdates = 1000
			check(
				Monetization.ProcessReceipt(receipt) == Decision.NotProcessedYet,
				"lưu lỗi phải NotProcessedYet"
			)
			check(data.Pearls == 0 and #data.Receipts == 0, "phải hoàn tác khi lưu lỗi")

			-- Lưu được -> Granted, đã nằm trong DataStore
			store.FailUpdates = 0
			check(Monetization.ProcessReceipt(receipt) == Decision.PurchaseGranted, "phải Granted")
			check(data.Pearls == pearlPack.Pearls, "cộng ngọc")
			check(store.Data[KEY].Pearls == pearlPack.Pearls, "đã lưu ngay vào DataStore")
			check(table.find(store.Data[KEY].Receipts, "p1"), "receipt đã lưu")

			-- Gọi lại cùng PurchaseId -> không cộng trùng
			check(
				Monetization.ProcessReceipt(receipt) == Decision.PurchaseGranted,
				"gọi lại vẫn Granted"
			)
			check(data.Pearls == pearlPack.Pearls, "không cộng trùng")

			-- Sản phẩm lạ / người chơi đã rời game
			local unknown = { PlayerId = 101, ProductId = 123, PurchaseId = "p2" }
			check(Monetization.ProcessReceipt(unknown) == Decision.NotProcessedYet, "sản phẩm lạ")
			players[101] = nil
			local left = { PlayerId = 101, ProductId = PEARL_ID, PurchaseId = "p3" }
			check(
				Monetization.ProcessReceipt(left) == Decision.NotProcessedYet,
				"rời game -> NotProcessedYet"
			)
			players[101] = player
			player.Parent = nil
			check(
				Monetization.ProcessReceipt(left) == Decision.NotProcessedYet,
				"đang rời -> NotProcessedYet"
			)
		end)
	end)

	test("ProcessReceipt: Gói Khởi Đầu chỉ 1 lần, lần sau bù ngọc", function()
		withIds(function()
			local Monetization, server, players = makeShop()
			local player = fakePlayer(101)
			players[101] = player
			local data = server.DataService:LoadProfile(player).Data
			local pack = Config.StarterPack
			local coins = data.Coins
			local first = { PlayerId = 101, ProductId = STARTER_ID, PurchaseId = "s1" }
			check(Monetization.ProcessReceipt(first) == Decision.PurchaseGranted, "lần đầu Granted")
			check(data.StarterPackBought and data.Coins == coins + pack.Coins, "cộng xu + cờ")
			check(data.Pearls == pack.Pearls, "cộng ít ngọc")
			for itemId, count in pack.Items do
				check((data.Inventory[itemId] or 0) >= count, "thiếu " .. itemId)
			end
			local second = { PlayerId = 101, ProductId = STARTER_ID, PurchaseId = "s2" }
			check(Monetization.ProcessReceipt(second) == Decision.PurchaseGranted, "lần 2 vẫn Granted")
			check(data.Coins == coins + pack.Coins, "lần 2 không cộng xu")
			check(data.Pearls == pack.Pearls + pack.DuplicatePearls, "lần 2 bù ngọc")
		end)
	end)

	test("Robux: mọi Id mặc định = 0 (ẩn), gói hợp lệ", function()
		for _, product in Config.DeveloperProducts do
			check(product.ProductId == 0 and product.Pearls > 0, product.Name)
		end
		check(#Config.DeveloperProducts >= 5, "cần 5 gói ngọc")
		check(Config.StarterPack.ProductId == 0, "Gói Khởi Đầu Id = 0")
		check(
			Config.StarterPack.Pearls > 0 and Config.StarterPack.Coins > 0,
			"Gói Khởi Đầu có xu + ngọc"
		)
		local hasBait, hasGroundBait = false, false
		for itemId in Config.StarterPack.Items do
			local item = ItemData.ById[itemId]
			check(item, "Gói Khởi Đầu: vật phẩm lạ " .. itemId)
			hasBait = hasBait or item.Type == "Bait"
			hasGroundBait = hasGroundBait or item.Type == "GroundBait"
		end
		check(hasBait and hasGroundBait, "Gói Khởi Đầu phải có mồi + mồi nền")
		check(Config.Premium.VipGamePassId == 0, "VIP Id = 0")
		for _, key in Config.GamePassOrder do
			local pass = Config.GamePasses[key]
			check(pass and pass.Name and pass.NameEn, "Game Pass thiếu " .. key)
			check(key == "VIP" or pass.Id == 0, key .. ": Id = 0")
		end
	end)

	test("Game Pass: quyền lợi hiện trong derived stats", function()
		local data = {
			Level = 10,
			Stats = { STR = 5, VIT = 5, END = 5, INT = 5, LUK = 5, CHA = 50 },
			Trained = { STR = 0, VIT = 0, END = 0, INT = 0, LUK = 0, CHA = 0 },
			Essence = { STR = 0, VIT = 0, END = 0, INT = 0, LUK = 0, CHA = 0 },
			Equipped = Config.StartingEquipment,
		}
		local base = Formulas.derived(data)
		check(base.FishBagCapacity == Config.FishBagCapacity and base.XpMultiplier == 1, "mặc định")
		check(not base.Vip, "mặc định không VIP")
		local all = Formulas.derived(
			data,
			nil,
			Formulas.passPerks({ VIP = true, BigBag = true, DoubleXP = true, LuckyCharm = true })
		)
		local passes = Config.GamePasses
		check(
			math.abs(all.SellMultiplier / base.SellMultiplier - (1 + passes.VIP.SellBonus)) < 1e-9,
			"VIP +10% xu"
		)
		check(all.Vip, "VIP")
		check(all.FishBagCapacity == Config.FishBagCapacity * 2, "Túi Cá Lớn ×2")
		check(all.XpMultiplier == 2, "Kinh Nghiệm ×2")
		check(all.Luck == base.Luck + passes.LuckyCharm.LuckBonus, "Bùa May Mắn")
		check(passes.LuckyCharm.LuckBonus <= 30, "may mắn chỉ vừa phải")
	end)
end
