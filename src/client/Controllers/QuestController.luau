-- QuestController: hội thoại nhận / trả nhiệm vụ với Bà Năm (tới gần NPC và nhấn F).

local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local QuestData = require(Shared.QuestData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local QuestController = {}

local ctx
local window
local el = {}

local function rewardText(reward)
	local parts = {}
	if reward.Coins then
		table.insert(parts, Locale.T("Quest.RewardCoins", Util.formatNumber(reward.Coins)))
	end
	if reward.Pearls then
		table.insert(parts, Locale.T("Quest.RewardPearls", reward.Pearls))
	end
	for itemId, count in reward.Items or {} do
		local item = ItemData.ById[itemId]
		table.insert(parts, Locale.T("Quest.RewardItem", item and Locale.N(item) or itemId, count))
	end
	return Locale.T("Quest.Reward", table.concat(parts, ", "))
end

local function render()
	if not window or not window:IsOpen() then
		return
	end
	local data = ctx.StateController:Data()
	if not data then
		return
	end
	local quests = data.Quests
	local chainTotal = #QuestData.Chain
	local chainDone = math.min(quests.ChainIndex - 1, chainTotal)
	el.Chain.Text = Locale.T("Quest.Chain", chainDone, chainTotal, quests.BountiesDone)

	local definition = QuestData.getActiveDefinition(quests)
	local offer = QuestData.getOffer(quests, data.Level)
	local shown = definition or offer
	if not shown then
		return
	end
	el.Title.Text = Locale.F(shown, "Title")
	el.Desc.Text = Locale.D(shown)
	el.Reward.Text = rewardText(shown.Reward)

	local button = el.Action
	if definition then
		local target = QuestData.targetOf(definition.Objective)
		local progress = quests.Active.Progress
		el.Progress.Text = Locale.T("Quest.Progress", Util.formatNumber(progress), Util.formatNumber(target))
		if QuestData.isComplete(quests) then
			el.Greeting.Text = Locale.T("Quest.GreetingDone")
			button.Text = Locale.T("Quest.TurnIn")
			UIKit.setEnabled(button, true, Theme.Good)
		else
			el.Greeting.Text = Locale.T("Quest.GreetingBusy")
			button.Text = Locale.T("Quest.InProgress")
			UIKit.setEnabled(button, false)
		end
	else
		el.Progress.Text = ""
		el.Greeting.Text = if offer.Id == "Bounty"
			then Locale.T("Quest.GreetingBounty")
			else Locale.T("Quest.GreetingOffer")
		button.Text = Locale.T("Quest.Accept")
		UIKit.setEnabled(button, true, Theme.Button)
	end
end

function QuestController:Open()
	window:Open()
	render()
end

function QuestController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Quest.Title", 540, 400)
	local content = window.Content
	UIKit.list(content, Enum.FillDirection.Vertical, 8)
	el.Greeting = UIKit.label({
		Text = "",
		TextSize = 15,
		TextColor3 = Theme.SubText,
		Font = Theme.Font,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = 1,
		Parent = content,
	})
	el.Title = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 22,
		TextColor3 = Theme.Accent,
		Size = UDim2.new(1, 0, 0, 28),
		LayoutOrder = 2,
		Parent = content,
	})
	el.Desc = UIKit.label({
		Text = "",
		TextSize = 16,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 60),
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = 3,
		Parent = content,
	})
	el.Progress = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 16,
		TextColor3 = Theme.XP,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = 4,
		Parent = content,
	})
	el.Reward = UIKit.label({
		Text = "",
		TextSize = 15,
		TextColor3 = Theme.Coin,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = 5,
		Parent = content,
	})
	el.Action = UIKit.button(
		{ Text = "", Size = UDim2.fromOffset(220, 44), TextSize = 18, LayoutOrder = 6, Parent = content },
		function()
			local data = ctx.StateController:Data()
			if not data then
				return
			end
			if data.Quests.Active then
				Net.fireServer("TurnInQuest")
			else
				Net.fireServer("AcceptQuest")
			end
		end
	)
	el.Chain = UIKit.label({
		Text = "",
		TextSize = 13,
		TextColor3 = Theme.SubText,
		Size = UDim2.new(1, 0, 0, 20),
		LayoutOrder = 7,
		Parent = content,
	})
end

function QuestController:Start()
	ctx.StateController.Changed:Connect(render)
	Locale.Changed:Connect(render)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("Interaction") == "Quest" then
			self:Open()
		end
	end)
end

return QuestController
