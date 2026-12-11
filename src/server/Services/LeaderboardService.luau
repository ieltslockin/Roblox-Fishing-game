-- LeaderboardService: bảng xếp hạng toàn server bằng OrderedDataStore — Cấp cao nhất, Cá nặng nhất, Tổng xu kiếm được.
--   * Ghi điểm khi người chơi rời game và định kỳ (Config.Leaderboard.SaveInterval), chỉ ghi khi điểm đổi
--     và còn ngân sách DataStore. Không ghi nếu dữ liệu người chơi là dữ liệu tạm (không lưu được).
--   * Đọc top N định kỳ (Config.Leaderboard.RefreshInterval) rồi vẽ lên bảng gỗ (World/Leaderboards).
--   * Không có DataStore (Studio chưa bật API): bảng hiện người đang chơi trong server.
-- Điểm "Cá nặng nhất" lưu bằng gram (OrderedDataStore chỉ nhận số nguyên).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local RetentionData = require(Shared.RetentionData)
local Util = require(Shared.Util)

local Leaderboards = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("Leaderboards"))

local LeaderboardService = {}

local services
local stores = {} -- [bảng] = OrderedDataStore | false
local lastWritten = {} -- [player] = { [bảng] = điểm đã ghi }
local names = {} -- [userId] = tên
local warned = false

-- Tên OrderedDataStore riêng khi đổi đơn vị điểm (Weight: gram thang cũ -> cân thang mới)
local STORE_NAMES = { Weight = "WeightCan" }

local function getStore(board)
	if stores[board] == nil then
		local ok, store = pcall(
			DataStoreService.GetOrderedDataStore,
			DataStoreService,
			Config.Leaderboard.StorePrefix .. (STORE_NAMES[board] or board)
		)
		stores[board] = if ok then store else false
	end
	return stores[board] or nil
end

local function hasBudget()
	local ok, budget = pcall(
		DataStoreService.GetRequestBudgetForRequestType,
		DataStoreService,
		Enum.DataStoreRequestType.SetIncrementSortedAsync
	)
	return not ok or budget >= Config.Leaderboard.MinBudget
end

local function warnOnce(message)
	if not warned then
		warned = true
		warn("[LeaderboardService] " .. message)
	end
end

-- Giá trị hiển thị trên bảng (không phụ thuộc ngôn ngữ)
local function formatValue(board, score)
	if board == "Level" then
		return "Lv." .. score
	elseif board == "Weight" then
		return Util.formatWeight(score, "vi")
	end
	return Util.formatNumber(score)
end

-- Ghi điểm của một người chơi (chỉ bảng có điểm đổi)
function LeaderboardService:Save(player)
	local profile = services.DataService:GetProfile(player)
	if not profile or not profile.CanSave then
		return
	end
	local written = lastWritten[player]
	if not written then
		written = {}
		lastWritten[player] = written
	end
	for _, board in RetentionData.Boards do
		local score = RetentionData.boardScore(board, profile.Data)
		local store = getStore(board)
		if store and score > 0 and written[board] ~= score and hasBudget() then
			local ok, err = pcall(store.SetAsync, store, tostring(player.UserId), score)
			if ok then
				written[board] = score
			else
				warnOnce("Ghi bảng xếp hạng thất bại: " .. tostring(err))
			end
		end
	end
end

local function nameOf(userId)
	local online = Players:GetPlayerByUserId(userId)
	if online then
		return online.DisplayName
	end
	if not names[userId] then
		local ok, result = pcall(Players.GetNameFromUserIdAsync, Players, userId)
		names[userId] = if ok then result else "?"
	end
	return names[userId]
end

-- Bảng của những người đang chơi trong server (dự phòng khi không đọc được DataStore)
local function localRows(board)
	local list = {}
	for _, player in Players:GetPlayers() do
		local data = services.PlayerService:GetData(player)
		if data then
			local score = RetentionData.boardScore(board, data)
			if score > 0 then
				table.insert(list, { Name = player.DisplayName, Score = score })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.Score > b.Score
	end)
	local rows = {}
	for index = 1, math.min(#list, Config.Leaderboard.Top) do
		rows[index] = { Name = list[index].Name, Value = formatValue(board, list[index].Score) }
	end
	return rows
end

function LeaderboardService:Refresh()
	for _, board in RetentionData.Boards do
		local rows
		local store = getStore(board)
		if store then
			local ok, result = pcall(function()
				return store:GetSortedAsync(false, Config.Leaderboard.Top):GetCurrentPage()
			end)
			if ok then
				rows = {}
				for _, entry in result do
					local userId = tonumber(entry.key)
					if userId then
						table.insert(rows, {
							Name = nameOf(userId),
							Value = formatValue(board, entry.value),
						})
					end
				end
			else
				warnOnce("Đọc bảng xếp hạng thất bại: " .. tostring(result))
			end
		end
		Leaderboards.update(board, rows or localRows(board))
	end
end

function LeaderboardService:Init(allServices)
	services = allServices
	-- Cá nặng nhất (cân, làm tròn, tối thiểu 1) tính ở đây để mọi nguồn cá đều được tính
	services.PlayerService.Events.FishCaught:Connect(function(player, entry)
		local data = services.PlayerService:GetData(player)
		if data and type(entry.Weight) == "number" then
			local retention = RetentionData.ensure(data)
			retention.BestWeight = math.max(retention.BestWeight, math.max(1, math.floor(entry.Weight + 0.5)))
		end
	end)
end

function LeaderboardService:Start()
	Players.PlayerRemoving:Connect(function(player)
		task.spawn(self.Save, self, player)
		task.delay(1, function()
			lastWritten[player] = nil
		end)
	end)

	task.spawn(function()
		while true do
			self:Refresh()
			task.wait(Config.Leaderboard.RefreshInterval)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.Leaderboard.SaveInterval)
			for _, player in Players:GetPlayers() do
				self:Save(player)
				task.wait(0.5) -- dàn trải để không dồn ngân sách
			end
		end
	end)

	game:BindToClose(function()
		if RunService:IsStudio() then
			return
		end
		local pending = 0
		for _, player in Players:GetPlayers() do
			pending += 1
			task.spawn(function()
				self:Save(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 20
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return LeaderboardService
