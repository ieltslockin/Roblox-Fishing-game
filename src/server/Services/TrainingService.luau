-- TrainingService: tập luyện bằng xu ở phòng gym, võ đường quyền pháp hoặc chỗ ngồi thiền.
--   * Tới nơi tập (tag "TrainingFacility"), chọn 2 chỉ số bất kỳ trong 6, trả xu.
--   * Treo máy Config.Training.Duration giây (15 phút) ở gần nơi tập -> mỗi chỉ số đã chọn +PercentPerSession %
--     (rèn luyện tăng theo PHẦN TRĂM, lên cấp tăng theo ĐƠN VỊ). data.Trained[stat] lưu số % đã tập.
--     Đi ra xa (hoặc đang câu cá / giao tranh) thì đồng hồ tạm dừng; thoát game thì tiến độ được lưu và tập tiếp
--     khi quay lại đúng chỗ đó — NHƯNG phải xong trong cùng ngày: qua 0h (giờ Việt Nam) buổi tập dở dang bị hủy
--     (expire), mất tiến độ và mất xu, chỉ số không tăng. Vì vậy không cho bắt đầu khi trong ngày còn ít hơn
--     Duration giây (Formulas.trainingFitsToday).
--   * Mỗi ngày (giờ Việt Nam) được bắt đầu DailyFree buổi; Premium / gói tháng / VIP được DailyPremium buổi.
--   * Mỗi chỉ số nhận tối đa Config.Training.MaxPercent % từ tập luyện.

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

local function notifyT(player, kind, key, ...)
	services.PlayerService:NotifyT(player, kind, key, ...)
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
	local _, distance = services.WorldService:FindNearest(
		player,
		services.WorldService.Tags.Training,
		function(instance)
			return instance:GetAttribute("FacilityId") == facilityId
		end
	)
	return distance ~= nil and distance <= Config.Training.Radius
end

function TrainingService:IsTraining(player)
	local data = services.PlayerService:GetData(player)
	return data ~= nil and data.Training.Active ~= nil
end

-- Attribute TrainingFacility trên nhân vật = nơi đang tập (chỉ khi đang ở gần), nil khi không.
-- Mọi client (Visuals/CharacterActivities) dựng hoạt ảnh tập theo attribute này.
local function setFacility(player, facilityId)
	local character = player.Character
	if character and character:GetAttribute("TrainingFacility") ~= facilityId then
		character:SetAttribute("TrainingFacility", facilityId)
	end
end

-- Hủy buổi tập đã sang ngày khác: mất tiến độ, KHÔNG hoàn xu (chủ game chưa duyệt việc hoàn xu).
-- Trả về true nếu đã hủy.
local function expire(player, data, now)
	local active = data.Training.Active
	if not active then
		return false
	end
	if active.Day == nil then
		-- Dữ liệu cũ (trước khi có reset theo ngày): tính là buổi tập của hôm nay
		active.Day = Formulas.dayIndex(now)
		return false
	end
	if not Formulas.trainingExpired(active.Day, now) then
		return false
	end
	local percent = math.floor(100 * math.clamp(active.Elapsed / Config.Training.Duration, 0, 1))
	data.Training.Active = nil
	nearState[player] = nil
	setFacility(player, nil)
	services.PlayerService:Changed(player)
	Net.fireClient("World", player, "TrainingProgress", {
		Active = false,
		Expired = true,
		Facility = active.Facility,
		Percent = percent,
	})
	local facility = Config.Training.Facilities[active.Facility]
	local L = services.PlayerService:Lang(player)
	notifyT(player, "Error", "Training.Expired", if facility then L.name(facility) else "?", percent)
	return true
end
TrainingService._expire = expire

local function onStart(player, facilityId, statA, statB)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data then
		return
	end
	local now = os.time()
	expire(player, data, now)
	local facility = facilityInfo(facilityId)
	if not facility then
		return
	end
	local L = playerService:Lang(player)
	if data.Training.Active then
		notifyT(player, "Error", "Training.AlreadyActive")
		return
	end
	if not isNearFacility(player, facilityId) then
		notifyT(player, "Error", "Training.GoToFacility", L.name(facility))
		return
	end
	if services.FishingService:IsBusy(player) then
		notifyT(player, "Error", "Training.BusyFishing")
		return
	end
	local stats = { statA, statB }
	for _, stat in stats do
		if typeof(stat) ~= "string" or not Config.StatInfo[stat] then
			return
		end
		if (data.Trained[stat] or 0) >= Config.Training.MaxPercent then
			notifyT(player, "Error", "Training.StatMaxed", L.name(Config.StatInfo[stat]))
			return
		end
	end
	if statA == statB then
		notifyT(player, "Error", "Training.PickTwoDifferent")
		return
	end

	if not Formulas.trainingFitsToday(now) then
		notifyT(
			player,
			"Error",
			"Training.TooLate",
			Config.Training.Duration // 60,
			math.ceil(Formulas.secondsUntilReset(now) / 60)
		)
		return
	end

	refreshDay(data)
	local used, limit = TrainingService:GetDailyStatus(player)
	if used >= limit then
		local hours = math.ceil(Formulas.secondsUntilReset(os.time()) / 3600)
		local extra = if limit < Config.Training.DailyPremium
			then L.t("Training.DailyLimitPremium", Config.Training.DailyPremium)
			else ""
		playerService:Notify(player, L.t("Training.DailyLimit", used, limit, hours) .. extra, "Error")
		return
	end
	local cost = Formulas.trainingCost(data.Level)
	if not playerService:Spend(player, "Coins", cost) then
		notifyT(player, "Error", "Training.NotEnoughCoins", Util.formatNumber(cost))
		return
	end

	data.Training.Used += 1
	data.Training.Active = { Facility = facilityId, Stats = stats, Elapsed = 0, Day = Formulas.dayIndex(now) }
	nearState[player] = nil
	playerService:Changed(player)
	notifyT(
		player,
		"Success",
		"Training.Started",
		L.name(facility),
		L.name(Config.StatInfo[statA]),
		L.name(Config.StatInfo[statB]),
		Config.Training.Duration // 60
	)
end

local function onCancel(player)
	local data = services.PlayerService:GetData(player)
	if not data or not data.Training.Active then
		return
	end
	data.Training.Active = nil
	nearState[player] = nil
	setFacility(player, nil)
	services.PlayerService:Changed(player)
	Net.fireClient("World", player, "TrainingProgress", { Active = false })
	notifyT(player, "Info", "Training.Cancelled")
end

local function complete(player, data)
	local active = data.Training.Active
	data.Training.Active = nil
	data.Training.Sessions += 1
	local L = services.PlayerService:Lang(player)
	local parts = {}
	for _, stat in active.Stats do
		local before = data.Trained[stat] or 0
		data.Trained[stat] = math.min(Config.Training.MaxPercent, before + Config.Training.PercentPerSession)
		table.insert(
			parts,
			L.t("Training.StatGain", L.name(Config.StatInfo[stat]), data.Trained[stat] - before)
		)
	end
	nearState[player] = nil
	setFacility(player, nil)
	services.PlayerService:Changed(player, true)
	Net.fireClient("World", player, "TrainingProgress", { Active = false, Completed = true })
	local facility = Config.Training.Facilities[active.Facility]
	notifyT(
		player,
		"LevelUp",
		"Training.Completed",
		if facility then L.name(facility) else "?",
		table.concat(parts, ", ")
	)
	services.PlayerService.Events.TrainingCompleted:Fire(player, active.Facility)
end

local function tick(dt)
	local now = os.time()
	for _, player in Players:GetPlayers() do
		local data = services.PlayerService:GetData(player)
		if data and data.Training.Active then
			expire(player, data, now)
		end
		local active = data and data.Training.Active
		if active then
			local alive = services.PlayerService:GetHumanoid(player) ~= nil
			-- Không cộng tiến độ khi đang câu cá hoặc đang giao tranh
			local near = alive
				and not services.CombatService:IsFighting(player)
				and not services.FishingService:IsBusy(player)
				and isNearFacility(player, active.Facility)
			if near then
				active.Elapsed = math.min(Config.Training.Duration, active.Elapsed + dt)
			end
			setFacility(player, if near then active.Facility else nil)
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
					ResetIn = Formulas.secondsUntilReset(now), -- (tùy chọn) số giây tới lúc buổi tập dở bị hủy
				})
				if near ~= nearState[player] and nearState[player] ~= nil and not near then
					notifyT(player, "Info", "Training.LeftArea")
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
