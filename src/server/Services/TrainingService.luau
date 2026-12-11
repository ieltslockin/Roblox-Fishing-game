-- TrainingService: tập luyện bằng xu ở phòng gym, võ đường quyền pháp hoặc chỗ ngồi thiền.
--   * Tới nơi tập (tag "TrainingFacility"), chọn 2 chỉ số bất kỳ trong 6, trả xu.
--   * Treo máy Config.Training.Duration giây (15 phút) ở gần nơi tập -> mỗi chỉ số đã chọn +StatGain.
--     Đi ra xa thì đồng hồ tạm dừng; thoát game thì tiến độ được lưu và tập tiếp khi quay lại đúng chỗ đó.
--   * Mỗi ngày (giờ Việt Nam) được bắt đầu DailyFree buổi; Premium / gói tháng / VIP được DailyPremium buổi.
--   * Mỗi chỉ số nhận tối đa Config.Training.MaxPerStat từ tập luyện.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)
local Net = require(Shared.Net)
local Util = require(Shared.Util)

local TrainingService = {}

local services
local nearState = {} -- [player] = true/false lần báo gần nhất

local function notify(player, text, kind)
	services.PlayerService:Notify(player, text, kind)
end

local function facilityInfo(facilityId)
	return typeof(facilityId) == "string" and Config.Training.Facilities[facilityId] or nil
end

-- Cập nhật bộ đếm theo ngày
local function refreshDay(data)
	local today = Formulas.dayIndex(os.time())
	if data.Training.Day ~= today then
		data.Training.Day = today
		data.Training.Used = 0
	end
end

function TrainingService:GetDailyStatus(player)
	local data = services.PlayerService:GetData(player)
	if not data then
		return 0, 0
	end
	refreshDay(data)
	local limit = Formulas.trainingDailyLimit(services.MonetizationService:IsPremium(player))
	return data.Training.Used, limit
end

-- Người chơi có đang ở gần đúng nơi tập không
local function isNearFacility(player, facilityId)
	local _, distance = services.WorldService:FindNearest(player, services.WorldService.Tags.Training, function(instance)
		return instance:GetAttribute("FacilityId") == facilityId
	end)
	return distance ~= nil and distance <= Config.Training.Radius
end

function TrainingService:IsTraining(player)
	local data = services.PlayerService:GetData(player)
	return data ~= nil and data.Training.Active ~= nil
end

local function onStart(player, facilityId, statA, statB)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local facility = facilityInfo(facilityId)
	if not data or not facility then
		return
	end
	if data.Training.Active then
		notify(player, "Bạn đang có một buổi tập chưa xong", "Error")
		return
	end
	if not isNearFacility(player, facilityId) then
		notify(player, "Hãy tới " .. facility.Name .. " để tập", "Error")
		return
	end
	if services.FishingService:IsBusy(player) then
		notify(player, "Không thể tập khi đang câu cá hoặc giao tranh", "Error")
		return
	end
	local stats = { statA, statB }
	for _, stat in stats do
		if typeof(stat) ~= "string" or not Config.StatInfo[stat] then
			return
		end
		if (data.Trained[stat] or 0) >= Config.Training.MaxPerStat then
			notify(player, Config.StatInfo[stat].Name .. " đã tập tối đa", "Error")
			return
		end
	end
	if statA == statB then
		notify(player, "Hãy chọn 2 chỉ số khác nhau", "Error")
		return
	end

	refreshDay(data)
	local used, limit = TrainingService:GetDailyStatus(player)
	if used >= limit then
		local hours = math.ceil(Formulas.secondsUntilReset(os.time()) / 3600)
		local extra = if limit < Config.Training.DailyPremium then " Premium / gói tháng được tập " .. Config.Training.DailyPremium .. " lần/ngày." else ""
		notify(player, string.format("Hôm nay bạn đã tập đủ %d/%d buổi. Quay lại sau khoảng %d giờ.%s", used, limit, hours, extra), "Error")
		return
	end
	local cost = Formulas.trainingCost(data.Level)
	if not playerService:Spend(player, "Coins", cost) then
		notify(player, string.format("Cần %s xu cho một buổi tập", Util.formatNumber(cost)), "Error")
		return
	end

	data.Training.Used += 1
	data.Training.Active = { Facility = facilityId, Stats = stats, Elapsed = 0 }
	nearState[player] = nil
	playerService:Changed(player)
	notify(
		player,
		string.format("Bắt đầu tập ở %s: %s & %s. Ở gần đây %d phút nhé!", facility.Name, Config.StatInfo[statA].Name, Config.StatInfo[statB].Name, Config.Training.Duration // 60),
		"Success"
	)
end

local function onCancel(player)
	local data = services.PlayerService:GetData(player)
	if not data or not data.Training.Active then
		return
	end
	data.Training.Active = nil
	nearState[player] = nil
	services.PlayerService:Changed(player)
	Net.fireClient("World", player, "TrainingProgress", { Active = false })
	notify(player, "Đã hủy buổi tập (không hoàn lại xu và lượt tập)", "Info")
end

local function complete(player, data)
	local active = data.Training.Active
	data.Training.Active = nil
	data.Training.Sessions += 1
	local parts = {}
	for _, stat in active.Stats do
		local before = data.Trained[stat] or 0
		data.Trained[stat] = math.min(Config.Training.MaxPerStat, before + Config.Training.StatGain)
		table.insert(parts, string.format("%s +%d", Config.StatInfo[stat].Name, data.Trained[stat] - before))
	end
	nearState[player] = nil
	services.PlayerService:Changed(player, true)
	Net.fireClient("World", player, "TrainingProgress", { Active = false, Completed = true })
	local facility = Config.Training.Facilities[active.Facility]
	notify(player, string.format("Hoàn thành buổi tập ở %s: %s!", facility and facility.Name or "?", table.concat(parts, ", ")), "LevelUp")
	services.PlayerService.Events.TrainingCompleted:Fire(player, active.Facility)
end

local function tick(dt)
	for _, player in Players:GetPlayers() do
		local data = services.PlayerService:GetData(player)
		local active = data and data.Training.Active
		if active then
			local alive = services.PlayerService:GetHumanoid(player) ~= nil
			local near = alive and not services.FishingService:IsBusy(player) and isNearFacility(player, active.Facility)
			if near then
				active.Elapsed = math.min(Config.Training.Duration, active.Elapsed + dt)
			end
			if active.Elapsed >= Config.Training.Duration then
				complete(player, data)
			else
				Net.fireClient("World", player, "TrainingProgress", {
					Active = true,
					Facility = active.Facility,
					Stats = active.Stats,
					Elapsed = active.Elapsed,
					Duration = Config.Training.Duration,
					Near = near,
				})
				if near ~= nearState[player] and nearState[player] ~= nil and not near then
					notify(player, "Bạn đã rời nơi tập — đồng hồ tập tạm dừng", "Info")
				end
				nearState[player] = near
			end
		end
	end
end

function TrainingService:Init(allServices)
	services = allServices
	Net.onServerEvent("StartTraining", onStart)
	Net.onServerEvent("CancelTraining", onCancel)
end

function TrainingService:Start()
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 1 then
			local step = accumulator
			accumulator = 0
			tick(step)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		nearState[player] = nil
	end)
end

return TrainingService
