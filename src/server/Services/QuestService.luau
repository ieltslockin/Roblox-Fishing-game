-- QuestService: Bà Năm — NPC giao nhiệm vụ.
-- Mở sau khi xong (hoặc bỏ qua) Hướng Dẫn Khởi Đầu (TutorialService).
-- Chuỗi nhiệm vụ (QuestData.Chain: chương Tân Thủ rồi Hành Trình) rồi tới nhiệm vụ "Truy Nã" lặp lại.
-- Chỉ một nhiệm vụ hoạt động tại một thời điểm; tiến trình được đếm sau khi nhận nhiệm vụ.
-- Tiến độ tính chung bằng Objectives (cùng định dạng mục tiêu với hướng dẫn).
-- Phần thưởng chỉ có xu và vật phẩm (ngọc trai chỉ có khi nạp Robux).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Guard = require(Shared.Guard)
local Net = require(Shared.Net)
local Objectives = require(Shared.Objectives)
local QuestData = require(Shared.QuestData)

local QuestService = {}

local services
local rng = Random.new()

local function notify(player, text, kind)
	services.PlayerService:Notify(player, text, kind)
end

local function isComplete(data)
	return QuestData.isComplete(data.Quests)
end

local function tutorialDone(data)
	return data.Tutorial == nil or data.Tutorial.Done == true
end

local function onEvent(player, event, a, b)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data then
		return
	end
	local definition = QuestData.getActiveDefinition(data.Quests)
	if not definition then
		return
	end
	local active = data.Quests.Active
	local nextProgress = Objectives.apply(definition.Objective, active.Progress, event, a, b)
	if nextProgress == nil or nextProgress == active.Progress then
		return
	end
	local wasComplete = isComplete(data)
	active.Progress = nextProgress
	playerService:Changed(player)
	if not wasComplete and isComplete(data) then
		local L = playerService:Lang(player)
		notify(player, L.t("Server.QuestComplete", L.field(definition, "Title")), "Quest")
	end
end

-- tier (tùy chọn, số nguyên 1–10): bậc truy nã người chơi chọn (QuestData.bountyOptions).
-- Không gửi tier = bậc mặc định; tier sai kiểu / ngoài khoảng thì từ chối.
local function onAccept(player, tier)
	if tier ~= nil then
		tier = Guard.integer(tier, 1, QuestData.MaxBountyTier)
		if not tier then
			return
		end
	end
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or not services.WorldService:IsNear(player, services.WorldService.Tags.Quest) then
		return
	end
	if not tutorialDone(data) then
		notify(player, playerService:Lang(player).t("Server.QuestNeedTutorial"), "Info")
		return
	end
	if tier ~= nil and not QuestData.bountyUnlocked(data.Quests) then
		return -- chưa mở truy nã
	end
	if tier ~= nil and tier > QuestData.reachableTier(data.Level) then
		return -- chưa mở vùng biển có cá bậc này
	end
	local offer = QuestData.getOffer(data.Quests, data.Level, tier)
	if not offer then
		return
	end
	data.Quests.Active = {
		Id = offer.Id,
		Progress = 0,
		Def = if offer.Id == "Bounty" then offer else nil,
	}
	-- Đạt sẵn (đã đủ cấp, đã có món đồ cần mua / đang đeo món cần trang bị) thì tính luôn
	data.Quests.Active.Progress = Objectives.initialProgress(offer.Objective, data)
	playerService:Changed(player)
	local L = playerService:Lang(player)
	notify(player, L.t("Server.QuestAccepted", L.field(offer, "Title")), "Quest")
end

local function onTurnIn(player)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or not services.WorldService:IsNear(player, services.WorldService.Tags.Quest) then
		return
	end
	local definition = QuestData.getActiveDefinition(data.Quests)
	if not definition then
		return
	end
	if not isComplete(data) then
		notify(player, playerService:Lang(player).t("Server.QuestNotDone"), "Error")
		return
	end
	data.Quests.Active = nil
	if definition.Id == "Bounty" then
		data.Quests.BountiesDone += 1
	else
		data.Quests.ChainIndex += 1
	end
	playerService:GiveRewards(player, definition.Reward)
	playerService:Changed(player)
	local L = playerService:Lang(player)
	notify(player, L.t("Server.QuestTurnedIn", L.field(definition, "Title")), "Quest")
end

-- Dữ liệu cũ: nhiệm vụ đang làm không còn trong chuỗi (đã đổi nội dung) thì bỏ để người chơi không bị kẹt
local function sanitize(player)
	local data = services.PlayerService:GetData(player)
	if not data then
		return
	end
	local quests = data.Quests
	if quests.Active and not QuestData.getActiveDefinition(quests) then
		quests.Active = nil
	end
	quests.ChainIndex = math.clamp(math.floor(tonumber(quests.ChainIndex) or 1), 1, #QuestData.Chain + 1)
	-- Gỡ kẹt cho bản lưu cũ: nhiệm vụ đang làm mà mục tiêu đã đạt sẵn (vd. đã mua đồ từ trước)
	local definition = QuestData.getActiveDefinition(quests)
	if definition then
		local ready = Objectives.initialProgress(definition.Objective, data)
		if ready > (tonumber(quests.Active.Progress) or 0) then
			quests.Active.Progress = ready
		end
	end
	-- Seed riêng cho bậc cá truy nã (QuestData.bountyTier), đặt một lần ở server, client đọc qua State
	if typeof(quests.BountySeed) ~= "number" or quests.BountySeed ~= quests.BountySeed then
		quests.BountySeed = rng:NextInteger(1, 2147483646)
	end
	services.PlayerService:Changed(player)
end

function QuestService:Init(allServices)
	services = allServices
	Net.onServerEvent("AcceptQuest", onAccept)
	Net.onServerEvent("TurnInQuest", onTurnIn)

	local events = services.PlayerService.Events
	events.Loaded:Connect(sanitize)
	for _, event in Objectives.Events do
		events[event]:Connect(function(player, a, b)
			onEvent(player, event, a, b)
		end)
	end
end

return QuestService
