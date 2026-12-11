-- QuestService: Bà Năm — NPC giao nhiệm vụ.
-- Chuỗi nhiệm vụ chính (QuestData.Chain) rồi tới nhiệm vụ "Truy Nã" lặp lại.
-- Chỉ một nhiệm vụ hoạt động tại một thời điểm; tiến trình được đếm sau khi nhận nhiệm vụ.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Net)
local QuestData = require(Shared.QuestData)

local QuestService = {}

local services

local function notify(player, text, kind)
	services.PlayerService:Notify(player, text, kind)
end

local function isComplete(data)
	return QuestData.isComplete(data.Quests)
end

local function addProgress(player, amount, matches)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data then
		return
	end
	local definition = QuestData.getActiveDefinition(data.Quests)
	if not definition or not matches(definition.Objective) then
		return
	end
	local wasComplete = isComplete(data)
	local active = data.Quests.Active
	local target = QuestData.targetOf(definition.Objective)
	if definition.Objective.Type == "ReachLevel" then
		active.Progress = math.min(target, amount)
	else
		active.Progress = math.min(target, active.Progress + amount)
	end
	playerService:Changed(player)
	if not wasComplete and isComplete(data) then
		local L = playerService:Lang(player)
		notify(player, L.t("Server.QuestComplete", L.field(definition, "Title")), "Quest")
	end
end

local function onAccept(player)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or not services.WorldService:IsNear(player, services.WorldService.Tags.Quest) then
		return
	end
	local offer = QuestData.getOffer(data.Quests, data.Level)
	if not offer then
		return
	end
	data.Quests.Active = {
		Id = offer.Id,
		Progress = 0,
		Def = if offer.Id == "Bounty" then offer else nil,
	}
	if offer.Objective.Type == "ReachLevel" then
		data.Quests.Active.Progress = math.min(data.Level, offer.Objective.Level)
	end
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
	notify(
		player,
		playerService
			:Lang(player)
			.t("Server.QuestTurnedIn", playerService:Lang(player).field(definition, "Title")),
		"Quest"
	)
end

function QuestService:Init(allServices)
	services = allServices
	Net.onServerEvent("AcceptQuest", onAccept)
	Net.onServerEvent("TurnInQuest", onTurnIn)

	local events = services.PlayerService.Events
	events.FishCaught:Connect(function(player, fish, defeated)
		addProgress(player, 1, function(objective)
			if objective.Type == "CatchFish" then
				return fish.Tier >= (objective.MinTier or 1)
			elseif objective.Type == "DefeatFish" then
				return defeated
					and fish.Tier >= (objective.MinTier or 1)
					and fish.Level >= (objective.MinLevel or 0)
			end
			return false
		end)
	end)
	events.ItemGathered:Connect(function(player, itemId, amount)
		addProgress(player, amount, function(objective)
			return objective.Type == "Gather" and objective.ItemId == itemId
		end)
	end)
	events.ItemCrafted:Connect(function(player, itemId, amount)
		addProgress(player, amount, function(objective)
			return objective.Type == "Craft" and objective.ItemId == itemId
		end)
	end)
	events.FishGutted:Connect(function(player, fish)
		addProgress(player, 1, function(objective)
			return objective.Type == "GutFish" and fish.Tier >= (objective.MinTier or 1)
		end)
	end)
	events.TrainingCompleted:Connect(function(player)
		addProgress(player, 1, function(objective)
			return objective.Type == "Train"
		end)
	end)
	events.GroundBaitUsed:Connect(function(player)
		addProgress(player, 1, function(objective)
			return objective.Type == "UseGroundBait"
		end)
	end)
	events.CoinsEarnedFromSales:Connect(function(player, amount)
		addProgress(player, amount, function(objective)
			return objective.Type == "EarnCoins"
		end)
	end)
	events.LevelChanged:Connect(function(player, level)
		addProgress(player, level, function(objective)
			return objective.Type == "ReachLevel"
		end)
	end)
end

return QuestService
