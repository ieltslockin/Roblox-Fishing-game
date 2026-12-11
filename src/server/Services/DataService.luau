-- DataService: tải / lưu dữ liệu người chơi bằng DataStore.
--   * Khóa phiên: bản lưu có SessionLock = { JobId, Time }. Server khác đang giữ khóa thì chờ (backoff)
--     tới khi nó nhả; khóa cũ hơn Config.Data.SessionLockMinutes (server sập) thì được chiếm.
--     Mất khóa giữa chừng (server khác đã chiếm) thì ngừng lưu và kick để tránh nhân đồ.
--   * Mọi lệnh DataStore được thử lại có backoff (Config.Data).
--   * Dữ liệu có số phiên bản (Version) + DataService.migrate nâng cấp bản lưu cũ.
--   * Tải lỗi thì KHÔNG dùng dữ liệu mặc định để ghi đè: kick kèm thông báo (trong Studio chưa bật
--     "Enable Studio Access to API Services" thì chơi bằng dữ liệu tạm, không lưu).
--   * Lưu định kỳ, khi rời game (nhả khóa) và khi server tắt (BindToClose chờ mọi lần lưu xong).

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local SkillData = require(Shared.SkillData)
local Util = require(Shared.Util)
local Locale = require(Shared.Locale)

local DataService = {}
DataService.Profiles = {} -- [Player] = { Data = table, CanSave = boolean }

local store = nil
local pendingSaves = 0 -- số lần lưu đang chạy (BindToClose chờ về 0)

-- Phiên bản dữ liệu hiện tại. Đổi cấu trúc bản lưu thì tăng số này và thêm bước vào Migrations.
DataService.CURRENT_VERSION = 4

local function zeroStats()
	local stats = {}
	for _, stat in Config.StatOrder do
		stats[stat] = 0
	end
	return stats
end

function DataService.makeTemplate()
	local baseStats = {}
	for _, stat in Config.StatOrder do
		baseStats[stat] = Config.BaseStatValue
	end
	local skillLevels = {}
	for _, skill in SkillData.List do
		skillLevels[skill.Id] = 1
	end
	return {
		Version = DataService.CURRENT_VERSION,
		Level = 1,
		XP = 0,
		StatPoints = 0,
		Stats = baseStats, -- chỉ số gốc + điểm đã cộng
		Trained = zeroStats(), -- % cộng thêm từ rèn luyện (phòng gym / võ đường / ngồi thiền)
		Essence = zeroStats(), -- cộng thêm từ tinh hoa bằng ngọc trai
		EssenceCount = 0,
		-- Tập luyện: Day = ngày của lần đếm gần nhất, Used = số buổi đã bắt đầu hôm đó,
		-- Sessions = tổng buổi đã xong, Active = { Facility, Stats = { a, b }, Elapsed } khi đang tập
		Training = { Day = 0, Used = 0, Sessions = 0 },
		MonthlyPassUntil = 0, -- os.time() hết hạn gói tháng
		Coins = Config.StartingCoins,
		Pearls = Config.StartingPearls,
		Inventory = Util.deepCopy(Config.StartingItems), -- [itemId] = số lượng
		Equipped = Util.deepCopy(Config.StartingEquipment), -- { Rod, Armor, Charm }
		BrokenRods = {}, -- [rodId] = true khi cần bị gãy
		AttachedBait = "", -- mồi đang gắn trên cần ("" = chưa gắn)
		-- Hướng dẫn khởi đầu (TutorialData): Started = đã bấm Bắt đầu ở bảng chào mừng,
		-- Step = bước đang làm, Progress = tiến độ của bước, Done = xong (hoặc bỏ qua: Skipped)
		Tutorial = { Started = false, Step = 1, Progress = 0, Done = false, Skipped = false },
		FishBag = {}, -- danh sách cá đã bắt
		SkillLevels = skillLevels,
		Quests = { ChainIndex = 1, BountiesDone = 0 }, -- Active = { Id, Progress, Def? }
		Records = { TotalCaught = 0, TotalDefeated = 0, BestTier = 0, CoinsEarned = 0 },
		Codex = {}, -- [speciesId] = cân nặng lớn nhất
		TitleTier = 0, -- danh hiệu = bậc cá cao nhất từng câu được (Config.Titles)
		Receipts = {}, -- id giao dịch Robux đã xử lý
		StarterPackBought = false, -- đã mua Gói Khởi Đầu (chỉ 1 lần)
		-- Language = "vi" | "en" ("" = chưa đặt, server đoán theo máy), LanguageChosen = người chơi đã tự chọn
		Settings = { Language = "", LanguageChosen = false },
		-- Chợ người chơi (MarketService): Listings[id] = tin của mình (đồ đang ký quỹ),
		-- Buying[txId] = lần mua đã trừ ngọc nhưng chưa chốt, History = lịch sử ngắn
		Market = { Listings = {}, Buying = {}, History = {} },
	}
end

-- Chỉ bổ sung các trường có cấu trúc cố định; KHÔNG bổ sung túi đồ để tránh tặng lại đồ khởi đầu.
local RECONCILE_NESTED = {
	"Stats",
	"Trained",
	"Essence",
	"SkillLevels",
	"Quests",
	"Records",
	"Training",
	"Settings",
	"Tutorial",
	"Market",
}

local function reconcile(data)
	local template = DataService.makeTemplate()
	for key, value in template do
		if data[key] == nil then
			data[key] = value
		end
	end
	for _, key in RECONCILE_NESTED do
		if type(data[key]) == "table" then
			Util.reconcile(data[key], template[key])
		else
			data[key] = template[key]
		end
	end
	return data
end

-- Migrations[v] nâng bản lưu từ phiên bản v lên v + 1. Trường mới có cấu trúc cố định thì reconcile tự bổ sung,
-- chỉ cần bước migrate khi phải đổi tên / đổi kiểu / tính lại dữ liệu cũ.
DataService.Migrations = {
	[1] = function(data)
		-- v1 -> v2: Receipts từng có thể là bảng rỗng kiểu từ điển
		if type(data.Receipts) ~= "table" then
			data.Receipts = {}
		end
	end,
	[2] = function(data)
		-- v2 -> v3: cờ Gói Khởi Đầu
		data.StarterPackBought = data.StarterPackBought == true
	end,
	[3] = function(data)
		-- v3 -> v4: cân nặng theo bậc (bậc t nặng 10^(t-1)..10^t cân), danh hiệu.
		-- Cân nặng thang cũ không quy đổi được: kỷ lục sổ cá về mức nhẹ nhất của loài (vẫn tính đã gặp),
		-- cá trong giỏ lấy cân nặng trung vị của loài (bán / mổ không thiệt), kỷ lục bảng xếp hạng tính lại.
		local best = 0
		if type(data.Codex) == "table" then
			for speciesId in data.Codex do
				local species = FishData.ById[speciesId]
				data.Codex[speciesId] = species and species.MinWeight or nil
				best = math.max(best, species and species.MinWeight or 0)
			end
		end
		if type(data.FishBag) == "table" then
			for _, fish in data.FishBag do
				local species = type(fish) == "table" and FishData.ById[fish.Species]
				if species then
					fish.Weight = Util.round(Formulas.rollWeight(species, 0.5), 2)
				end
			end
		end
		if type(data.Retention) == "table" then
			data.Retention.BestWeight = math.floor(best + 0.5)
		end
		local records = type(data.Records) == "table" and data.Records or {}
		data.TitleTier = math.clamp(math.floor(tonumber(records.BestTier) or 0), 0, #Config.Titles)
	end,
}

function DataService.migrate(data)
	local version = tonumber(data.Version) or 1
	while version < DataService.CURRENT_VERSION do
		local step = DataService.Migrations[version]
		if step then
			step(data)
		end
		version += 1
	end
	data.Version = version
	return reconcile(data)
end

local function keyFor(player)
	return "Player_" .. player.UserId
end

local function backoff(attempt)
	return math.min(Config.Data.BackoffMax, Config.Data.BackoffBase * 2 ^ (attempt - 1))
end

-- Khóa của server khác còn hiệu lực?
function DataService.isLockedByOther(record, jobId, now)
	local lock = type(record) == "table" and record.SessionLock
	if type(lock) ~= "table" or lock.JobId == jobId then
		return false
	end
	return now - (tonumber(lock.Time) or 0) < Config.Data.SessionLockMinutes * 60
end

local function kick(player, key)
	local L = Locale.translator(Locale.guess(player.LocaleId))
	pcall(player.Kick, player, L.t(key))
end

-- Trả về (bản lưu đã gắn khóa của server này) hoặc (nil, lý do: "Locked" | "Newer" | "Corrupt" | "Error")
local function claim(player)
	local key = keyFor(player)
	local lastReason = "Error"
	for attempt = 1, Config.Data.LoadAttempts do
		local loaded, reason = nil, nil
		local ok, err = pcall(store.UpdateAsync, store, key, function(old)
			loaded, reason = nil, nil
			if old ~= nil and type(old) ~= "table" then
				reason = "Corrupt"
				return nil
			end
			if DataService.isLockedByOther(old, game.JobId, os.time()) then
				reason = "Locked"
				return nil
			end
			if old and (tonumber(old.Version) or 1) > DataService.CURRENT_VERSION then
				reason = "Newer" -- bản lưu do phiên bản game mới hơn ghi, không được hạ cấp
				return nil
			end
			local record = old or DataService.makeTemplate()
			record.SessionLock = { JobId = game.JobId, Time = os.time() }
			loaded = record
			return record
		end)
		if ok and loaded then
			return loaded
		end
		lastReason = if ok then reason or "Error" else "Error"
		if lastReason == "Corrupt" or lastReason == "Newer" then
			return nil, lastReason
		end
		if not ok then
			warn(
				string.format(
					"[DataService] Tải %s lỗi (lần %d): %s",
					player.Name,
					attempt,
					tostring(err)
				)
			)
		end
		if attempt < Config.Data.LoadAttempts and player.Parent then
			task.wait(backoff(attempt))
		end
		if not player.Parent then
			return nil, "Left"
		end
	end
	return nil, lastReason
end

local KICK_KEYS = {
	Locked = "Server.DataLocked",
	Newer = "Server.DataNewer",
}

function DataService:Init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn(
			"[DataService] Không mở được DataStore, dữ liệu sẽ không được lưu: "
				.. tostring(result)
		)
	end
end

-- Trả về profile, hoặc nil nếu không tải được (người chơi đã bị kick kèm thông báo)
function DataService:LoadProfile(player)
	local data, canSave = nil, false
	if store then
		local record, reason = claim(player)
		if record then
			record.SessionLock = nil
			data = DataService.migrate(record)
			canSave = true
		elseif reason == "Left" then
			return nil
		elseif RunService:IsStudio() and reason == "Error" then
			warn(
				"[DataService] Studio không truy cập được DataStore: dùng dữ liệu tạm, KHÔNG lưu."
			)
		else
			warn(
				string.format(
					"[DataService] Không tải được dữ liệu %s (%s), kick để tránh ghi đè.",
					player.Name,
					reason
				)
			)
			kick(player, KICK_KEYS[reason] or "Server.DataLoadFailed")
			return nil
		end
	end
	if not data then
		data = DataService.makeTemplate()
	end
	local profile = { Data = data, CanSave = canSave, Released = false }
	if not player.Parent then
		-- Rời game trong lúc tải: nhả khóa ngay
		if canSave then
			self.Profiles[player] = profile
			self:ReleaseProfile(player)
		end
		return nil
	end
	self.Profiles[player] = profile
	return profile
end

function DataService:GetProfile(player)
	return self.Profiles[player]
end

-- Ghi bản lưu. Trả về true nếu đã lưu thành công.
-- Profile đã Released thì ghi kèm nhả khóa (SessionLock = nil).
function DataService:SaveProfile(player)
	local profile = self.Profiles[player]
	if not profile or not profile.CanSave or not store then
		return false
	end
	pendingSaves += 1
	local saved = false
	for attempt = 1, Config.Data.SaveAttempts do
		local lost = false
		local ok, err = pcall(store.UpdateAsync, store, keyFor(player), function(old)
			lost = false
			local lock = type(old) == "table" and old.SessionLock
			if type(lock) == "table" and lock.JobId ~= game.JobId then
				lost = true -- server khác đã chiếm khóa: không ghi đè dữ liệu của nó
				return nil
			end
			local record = table.clone(profile.Data)
			record.SessionLock = if profile.Released then nil else { JobId = game.JobId, Time = os.time() }
			return record
		end)
		if ok and lost then
			warn("[DataService] Mất khóa phiên của " .. player.Name .. ", ngừng lưu.")
			profile.CanSave = false
			if not profile.Released then
				kick(player, "Server.DataSessionLost")
			end
			break
		elseif ok then
			saved = true
			break
		end
		warn(string.format("[DataService] Lưu %s lỗi (lần %d): %s", player.Name, attempt, tostring(err)))
		if attempt < Config.Data.SaveAttempts then
			task.wait(backoff(attempt))
		end
	end
	pendingSaves -= 1
	return saved
end

-- Lưu lần cuối + nhả khóa (khi rời game / server tắt)
function DataService:ReleaseProfile(player)
	local profile = self.Profiles[player]
	if not profile or profile.Released then
		return
	end
	profile.Released = true
	self:SaveProfile(player)
	if self.Profiles[player] == profile then
		self.Profiles[player] = nil
	end
end

function DataService:Start()
	-- Tự động lưu định kỳ (đồng thời làm mới thời gian của khóa phiên)
	task.spawn(function()
		while true do
			task.wait(Config.AutoSaveInterval)
			for player, profile in self.Profiles do
				if not profile.Released then
					task.spawn(self.SaveProfile, self, player)
				end
			end
		end
	end)

	-- Server tắt: lưu + nhả khóa mọi người chơi, chờ cả các lần lưu đang chạy (ví dụ từ PlayerRemoving)
	game:BindToClose(function()
		if not store then
			return
		end
		for player in self.Profiles do
			task.spawn(self.ReleaseProfile, self, player)
		end
		task.wait()
		local deadline = os.clock() + 25
		while pendingSaves > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return DataService
