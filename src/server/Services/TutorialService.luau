-- TutorialService: Hướng Dẫn Khởi Đầu cho lần đầu vào game (các bước trong TutorialData).
--   data.Tutorial = { Started, Step, Progress, Done, Skipped }
--   Net "TutorialStart": người chơi bấm Bắt đầu ở bảng chào mừng
--   Net "TutorialSkip":  bỏ qua hướng dẫn (mở luôn nhiệm vụ của Bà Năm, không nhận thưởng các bước còn lại)
--   Xong mỗi bước: thưởng nhỏ (xu / vật phẩm, không có ngọc trai) + World "TutorialStep" cho client làm hiệu ứng.
-- Tiến độ đếm bằng Objectives từ các sự kiện của PlayerService (giống nhiệm vụ).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Net)
local Objectives = require(Shared.Objectives)
local TutorialData = require(Shared.TutorialData)

local TutorialService = {}

local services

-- Người chơi cũ (đã chơi trước khi có hướng dẫn) thì coi như đã xong
local VETERAN_LEVEL = 3
local VETERAN_CAUGHT = 10

local function tutorialOf(player)
	local data = services.PlayerService:GetData(player)
	return data and data.Tutorial, data
end

local function finish(tutorial, skipped)
	tutorial.Done = true
	tutorial.Skipped = skipped == true
	tutorial.Started = true
	tutorial.Progress = 0
	tutorial.Step = #TutorialData.Steps + 1
end

-- Bước không thể làm được lúc này thì coi như đã biết, cho qua luôn
-- (ví dụ "cộng điểm" khi người chơi đã tự cộng hết điểm từ trước, phải chờ lên cấp mới có điểm mới),
-- hoặc đã đạt sẵn (ví dụ "lên cấp 2" khi đã ở cấp 2 trở lên)
local function alreadySatisfied(step, data)
	local objective = step.Objective
	if Objectives.initialProgress(objective, data) >= Objectives.targetOf(objective) then
		return true -- đã đủ cấp / đã có món đồ cần mua / đang đeo món cần trang bị
	end
	return objective.Type == "AllocateStat" and data.StatPoints <= 0 and data.Level > 1
end

local advance

local function skipSatisfied(player, tutorial)
	local data = services.PlayerService:GetData(player)
	local step = TutorialData.current(tutorial)
	if data and step and alreadySatisfied(step, data) then
		advance(player, tutorial, step)
	end
end

function advance(player, tutorial, step)
	local playerService = services.PlayerService
	local L = playerService:Lang(player)
	if step.Reward then
		playerService:GiveRewards(player, step.Reward)
	end
	tutorial.Started = true
	tutorial.Step += 1
	tutorial.Progress = 0
	local done = tutorial.Step > #TutorialData.Steps
	if done then
		finish(tutorial, false)
	end
	playerService:Changed(player)
	playerService:Notify(player, L.t("Server.TutorialStepDone", L.field(step, "Title")), "Quest")
	if done then
		playerService:Notify(player, L.t("Server.TutorialDone"), "Quest")
	end
	Net.fireClient("World", player, "TutorialStep", {
		Step = tutorial.Step,
		Done = tutorial.Done,
		Completed = step.Id,
	})
	skipSatisfied(player, tutorial)
end

local function onEvent(player, event, a, b)
	local tutorial = tutorialOf(player)
	local step = TutorialData.current(tutorial)
	if not step then
		return
	end
	local nextProgress = Objectives.apply(step.Objective, tutorial.Progress, event, a, b)
	if nextProgress == nil or nextProgress == tutorial.Progress then
		return
	end
	tutorial.Progress = nextProgress
	if nextProgress >= Objectives.targetOf(step.Objective) then
		advance(player, tutorial, step)
	else
		services.PlayerService:Changed(player)
	end
end

local function onLoaded(player)
	local tutorial, data = tutorialOf(player)
	if not tutorial then
		return
	end
	-- Dữ liệu hỏng / phiên bản cũ: kẹp lại bước
	tutorial.Step = math.clamp(math.floor(tonumber(tutorial.Step) or 1), 1, #TutorialData.Steps + 1)
	if tutorial.Step > #TutorialData.Steps then
		tutorial.Done = true
	end
	if
		not tutorial.Done
		and not tutorial.Started
		and (data.Level >= VETERAN_LEVEL or data.Records.TotalCaught >= VETERAN_CAUGHT)
	then
		finish(tutorial, true)
	end
	services.PlayerService:Changed(player)
	if tutorial.Started then
		skipSatisfied(player, tutorial)
	end
end

local function onStart(player)
	local tutorial = tutorialOf(player)
	if tutorial and not tutorial.Done and not tutorial.Started then
		tutorial.Started = true
		services.PlayerService:Changed(player)
	end
end

local function onSkip(player)
	local tutorial = tutorialOf(player)
	if not tutorial or tutorial.Done then
		return
	end
	finish(tutorial, true)
	local playerService = services.PlayerService
	playerService:Changed(player)
	playerService:Notify(player, playerService:Lang(player).t("Server.TutorialDone"), "Quest")
	Net.fireClient("World", player, "TutorialStep", { Step = tutorial.Step, Done = true })
end

function TutorialService:IsDone(player)
	local tutorial = tutorialOf(player)
	return tutorial ~= nil and tutorial.Done == true
end

function TutorialService:Init(allServices)
	services = allServices
	Net.onServerEvent("TutorialStart", onStart)
	Net.onServerEvent("TutorialSkip", onSkip)

	local events = services.PlayerService.Events
	events.Loaded:Connect(onLoaded)
	for _, event in Objectives.Events do
		events[event]:Connect(function(player, a, b)
			onEvent(player, event, a, b)
		end)
	end
end

return TutorialService
