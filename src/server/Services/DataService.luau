-- DataService: tải / lưu dữ liệu người chơi bằng DataStore.
-- Nếu DataStore không dùng được (ví dụ Studio chưa bật "Enable Studio Access to API Services")
-- người chơi vẫn chơi được với dữ liệu mới nhưng tiến trình sẽ KHÔNG được lưu.
--
-- Ghi chú nâng cấp: khi game có nhiều người chơi, nên thay bằng ProfileStore (có khóa phiên)
-- để tránh mất dữ liệu khi người chơi chuyển server quá nhanh.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local SkillData = require(Shared.SkillData)
local Util = require(Shared.Util)

local DataService = {}
DataService.Profiles = {} -- [Player] = { Data = table, CanSave = boolean }

local store = nil
local MAX_RETRIES = 3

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
		Version = 2,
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
		Receipts = {}, -- id giao dịch Robux đã xử lý
		-- Language = "vi" | "en" ("" = chưa đặt, server đoán theo máy), LanguageChosen = người chơi đã tự chọn
		Settings = { Language = "", LanguageChosen = false },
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

local function keyFor(player)
	return "Player_" .. player.UserId
end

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

function DataService:LoadProfile(player)
	local data, canSave = nil, false
	if store then
		for attempt = 1, MAX_RETRIES do
			local ok, result = pcall(store.GetAsync, store, keyFor(player))
			if ok then
				data = type(result) == "table" and reconcile(result) or DataService.makeTemplate()
				canSave = true
				break
			end
			warn(
				string.format(
					"[DataService] Tải dữ liệu %s thất bại (lần %d): %s",
					player.Name,
					attempt,
					tostring(result)
				)
			)
			task.wait(attempt * 1.5)
		end
	end
	if not data then
		data = DataService.makeTemplate()
		if store then
			warn(
				"[DataService] Dùng dữ liệu tạm cho "
					.. player.Name
					.. " (sẽ không lưu để tránh ghi đè)."
			)
		end
	end
	local profile = { Data = data, CanSave = canSave }
	if player.Parent then
		self.Profiles[player] = profile
	end
	return profile
end

function DataService:GetProfile(player)
	return self.Profiles[player]
end

function DataService:SaveProfile(player)
	local profile = self.Profiles[player]
	if not profile or not profile.CanSave or not store then
		return false
	end
	for attempt = 1, MAX_RETRIES do
		local ok, err = pcall(store.UpdateAsync, store, keyFor(player), function()
			return profile.Data
		end)
		if ok then
			return true
		end
		warn(
			string.format(
				"[DataService] Lưu dữ liệu %s thất bại (lần %d): %s",
				player.Name,
				attempt,
				tostring(err)
			)
		)
		task.wait(attempt)
	end
	return false
end

function DataService:ReleaseProfile(player)
	if self.Profiles[player] then
		self:SaveProfile(player)
		self.Profiles[player] = nil
	end
end

function DataService:Start()
	-- Tự động lưu định kỳ
	task.spawn(function()
		while true do
			task.wait(Config.AutoSaveInterval)
			for _, player in Players:GetPlayers() do
				task.spawn(self.SaveProfile, self, player)
			end
		end
	end)

	-- Lưu tất cả khi server tắt
	game:BindToClose(function()
		if RunService:IsStudio() and not store then
			return
		end
		local pending = 0
		for player in self.Profiles do
			pending += 1
			task.spawn(function()
				self:SaveProfile(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return DataService
