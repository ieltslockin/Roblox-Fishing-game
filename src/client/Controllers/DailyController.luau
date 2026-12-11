-- DailyController: popup quà điểm danh hằng ngày (7 thẻ, ngày 7 thưởng lớn). Tự mở khi vào game nếu hôm nay
-- chưa nhận; nút 🎁 trên HUD mở lại. Server quyết định việc nhận (remote ClaimDaily).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local RetentionData = require(Shared.RetentionData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Motion = require(UI.Motion)
local Icons = require(UI.Icons)

local DailyController = {}

local ctx
local window
local cards = {} -- [ngày] = { Frame, Stroke, Status, Scale }
local claimButton
local note
local status = nil -- RetentionData.dailyStatus mới nhất
local autoOpened = false
local claiming = false
local stopBreathe = nil

local function rewardText(reward)
	local lines = {}
	for _, line in RetentionData.rewardList(reward) do
		if line.Coins then
			table.insert(lines, Locale.T("Retention.RewardCoins", Util.formatNumber(line.Coins)))
		else
			local item = ItemData.ById[line.Item]
			table.insert(
				lines,
				Locale.T("Retention.RewardItem", line.Count, if item then Locale.N(item) else line.Item)
			)
		end
	end
	return table.concat(lines, "\n")
end

local function buildCard(day, parent)
	local big = day == RetentionData.CycleLength
	local frame = UIKit.card({
		Name = "Day" .. day,
		LayoutOrder = day,
		Size = UDim2.fromOffset(if big then 128 else 104, 220),
		Parent = parent,
	})
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	local title = UIKit.label({
		Font = Theme.FontBlack,
		TextSize = 18,
		TextColor3 = if big then Theme.Accent else Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = frame,
	})
	Locale.bind(title, "Retention.DayN", day)
	local icon = Icons.make(if big then "Trophy" else "Gift", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 36),
		Size = UDim2.fromOffset(if big then 56 else 44, if big then 56 else 44),
		Parent = frame,
	})
	local text = UIKit.label({
		Font = Theme.FontBold,
		TextSize = 14,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(4, 98),
		Size = UDim2.new(1, -8, 0, 84),
		Parent = frame,
	})
	Locale.bind(text, function()
		return rewardText(Config.Daily.Rewards[day])
	end)
	local badge = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -12, 0, 24),
		Parent = frame,
	})
	cards[day] = { Frame = frame, Stroke = stroke, Badge = badge, Icon = icon }
end

local function refresh(state)
	local data = state.Data
	local retention = data and data.Retention
	if not retention then
		return
	end
	status = RetentionData.dailyStatus(retention.Daily, Formulas.dayIndex(state.ServerTime or os.time()))
	local pulseTarget = nil
	for day, card in cards do
		local done = if status.Claimable then day < status.Day else day <= status.Day
		local current = status.Claimable and day == status.Day
		card.Frame.BackgroundColor3 = if done
			then Color3.fromRGB(38, 86, 62)
			elseif current then Theme.PanelLight
			else Theme.PanelDark
		card.Stroke.Color = if current then Theme.Accent else Theme.Outline
		card.Stroke.Thickness = if current then 4 else 2
		card.Stroke.Transparency = if current then 0 else 0.35
		if done then
			card.Badge.Text = "✔"
			card.Badge.TextColor3 = Theme.Good
		elseif current then
			Locale.bind(card.Badge, "Retention.DailyToday")
			card.Badge.TextColor3 = Theme.Accent
		else
			card.Badge.Text = ""
		end
		Icons.apply(card.Icon, if day == RetentionData.CycleLength then "Trophy" else "Gift")
		if current then
			pulseTarget = card.Frame
		end
	end
	if stopBreathe then
		stopBreathe()
		stopBreathe = nil
	end
	if pulseTarget and window:IsOpen() then
		stopBreathe = Motion.breathe(pulseTarget, 1.05, 1.4)
	end
	UIKit.setEnabled(claimButton, status.Claimable and not claiming, Theme.Good)
	if status.Claimable then
		Locale.bind(claimButton, "Retention.DailyClaim")
		note.Text = ""
	else
		Locale.bind(claimButton, "Retention.DailyClaimed")
		Locale.bind(note, "Retention.DailyComeBack", status.NextDay)
	end
	local hudButton = ctx.HudController:GetButton("Daily")
	if hudButton then
		local dot = hudButton:FindFirstChild("Dot")
		if dot then
			dot.Visible = status.Claimable
		end
	end

	-- Tự mở một lần mỗi lần vào game (đợi người mới đọc xong bảng chào mừng hướng dẫn)
	local tutorial = data.Tutorial
	local welcomeShowing = tutorial and not tutorial.Done and not tutorial.Started
	if status.Claimable and not autoOpened and not welcomeShowing then
		autoOpened = true
		task.delay(1.2, function()
			if status and status.Claimable and not window:IsOpen() then
				window:Open()
			end
		end)
	end
end

local function onClaim()
	if not status or not status.Claimable or claiming then
		return
	end
	claiming = true
	UIKit.setEnabled(claimButton, false)
	local card = cards[status.Day]
	Net.fireServer("ClaimDaily")
	Motion.sound("Success")
	Motion.pulse(card.Frame, 1.2)
	local coins = ctx.HudController:GetButton("Coins")
	Motion.flyTo(card.Frame, coins, function()
		return Icons.make("Coin")
	end, { Count = 6, Sound = "Coin" })
	task.delay(1.4, function()
		claiming = false
		window:Close()
	end)
end

function DailyController:Open()
	window:Open()
	local state = ctx.StateController.State
	if state then
		refresh(state)
	end
end

function DailyController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Retention.DailyTitle", 880, 450, { Icon = "Gift", Popup = true })
	UIKit.label({
		TextKey = "Retention.DailyDesc",
		TextWrapped = true,
		TextColor3 = Theme.SubText,
		Size = UDim2.new(1, 0, 0, 40),
		Parent = window.Content,
	})
	local row = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 0, 226),
		Parent = window.Content,
	})
	UIKit.list(
		row,
		Enum.FillDirection.Horizontal,
		8,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	)
	for day = 1, RetentionData.CycleLength do
		buildCard(day, row)
	end
	claimButton = UIKit.button({
		Text = "",
		TextSize = 24,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.fromOffset(260, 54),
		BackgroundColor3 = Theme.Good,
		Parent = window.Content,
	}, onClaim)
	note = UIKit.label({
		Text = "",
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -62),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = window.Content,
	})
	window.OnOpen = function()
		local state = ctx.StateController.State
		if state then
			refresh(state)
		end
	end
end

function DailyController:Start()
	ctx.StateController:Observe(refresh)
end

return DailyController
