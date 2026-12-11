-- QuestController: hội thoại nhận / trả nhiệm vụ với Bà Năm (tới gần NPC và nhấn F).
-- Hết chuỗi nhiệm vụ chính: lưới 10 thẻ TRUY NÃ (người chơi tự chọn bậc cá 1–10).
--   Danh sách thẻ lấy từ state BountyOptions (nếu server gửi) hoặc QuestData.bountyOptions(cấp) (nếu có);
--   bấm thẻ -> Net.fireServer("AcceptQuest", tier). Chưa có cả hai thì nhận truy nã mặc định như cũ.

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
local Icons = require(UI.Icons)
local Rarities = require(Shared.Rarities)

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

-- Danh sách lựa chọn truy nã (nil nếu server chưa hỗ trợ)
local function bountyOptions(data)
	local current = ctx.StateController.State
	local options = (current and current.BountyOptions) or data.Quests.BountyOptions
	if type(options) ~= "table" then
		local builder = rawget(QuestData, "bountyOptions")
		if type(builder) == "function" then
			local ok, result = pcall(builder, data.Level)
			options = if ok then result else nil
		end
	end
	if type(options) ~= "table" or #options == 0 then
		return nil
	end
	return options
end

local function bountyCard(order, option)
	local tier = option.Tier or order
	local rarity = Rarities[tier] or Rarities[1]
	local locked = option.Locked == true
	local objective = option.Objective or (option.Def and option.Def.Objective)
	local reward = option.Reward or (option.Def and option.Def.Reward) or {}
	local target = if objective then QuestData.targetOf(objective) else (option.Count or 0)
	local card = UIKit.button({
		Text = "",
		BackgroundColor3 = if locked then Theme.ButtonDisabled else Theme.PanelDark:Lerp(rarity.Color, 0.45),
		LayoutOrder = order,
		Parent = el.BountyGrid,
	}, function()
		Net.fireServer("AcceptQuest", tier)
	end)
	card:SetAttribute("Disabled", locked)
	UIKit.stroke(card, rarity.Color, 3, 0)
	Icons.badge(if locked then "Lock" else "Fish", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(56, 56),
		Color = rarity.Color,
		Parent = card,
	})
	local name = UIKit.label({
		Text = Locale.N(rarity),
		Font = Theme.FontBlack,
		TextSize = 16,
		TextScaled = true,
		TextColor3 = rarity.Color,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(4, 66),
		Size = UDim2.new(1, -8, 0, 22),
		Parent = card,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 17, Parent = name })
	UIKit.textStroke(name, 1.5)
	UIKit.label({
		Text = "🎣 x" .. tostring(target),
		Font = Theme.FontBlack,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 90),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = card,
	})
	local coins = UIKit.label({
		Text = "🪙 " .. Util.formatNumber(reward.Coins or 0),
		Font = Theme.FontBlack,
		TextSize = 17,
		TextColor3 = Theme.Coin,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 114),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = card,
	})
	UIKit.textStroke(coins, 1.5)
end

local function renderBounties(options)
	UIKit.clear(el.BountyGrid)
	for index, option in options do
		bountyCard(index, option)
	end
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
	-- Chọn bậc truy nã
	local options = not definition and offer.Id == "Bounty" and bountyOptions(data)
	el.Main.Visible = not options
	el.BountyPanel.Visible = options ~= nil and options ~= false
	if options then
		renderBounties(options)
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
	window = UIKit.window(ctx.Gui, "Quest.Title", 860, 560, { Icon = "Quest" })
	el.BountyPanel = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = window.Content,
	})
	UIKit.label({
		TextKey = "Quest.PickBounty",
		Font = Theme.FontBlack,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 30),
		Parent = el.BountyPanel,
	})
	el.BountyGrid = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		Parent = el.BountyPanel,
	})
	UIKit.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(148, 144),
		CellPadding = UDim2.fromOffset(12, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = el.BountyGrid,
	})
	local content = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = window.Content,
	})
	el.Main = content
	UIKit.list(content, Enum.FillDirection.Vertical, 10)
	el.Greeting = UIKit.label({
		Text = "",
		TextSize = 19,
		TextColor3 = Theme.SubText,
		Font = Theme.Font,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 50),
		LayoutOrder = 1,
		Parent = content,
	})
	el.Title = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 30,
		TextColor3 = Theme.Accent,
		Size = UDim2.new(1, 0, 0, 38),
		LayoutOrder = 2,
		Parent = content,
	})
	el.Desc = UIKit.label({
		Text = "",
		TextSize = 20,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 90),
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = 3,
		Parent = content,
	})
	el.Progress = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 22,
		TextColor3 = Theme.XP,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = 4,
		Parent = content,
	})
	el.Reward = UIKit.label({
		Text = "",
		TextSize = 20,
		TextColor3 = Theme.Coin,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 50),
		LayoutOrder = 5,
		Parent = content,
	})
	el.Action = UIKit.button({
		Text = "",
		Font = Theme.FontBlack,
		Size = UDim2.fromOffset(300, 64),
		TextSize = 24,
		LayoutOrder = 6,
		Parent = content,
	}, function()
		local data = ctx.StateController:Data()
		if not data then
			return
		end
		if data.Quests.Active then
			Net.fireServer("TurnInQuest")
		else
			Net.fireServer("AcceptQuest")
		end
	end)
	el.Chain = UIKit.label({
		Text = "",
		TextSize = 15,
		TextColor3 = Theme.SubText,
		Size = UDim2.new(1, 0, 0, 22),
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
