-- TrainingController: cửa sổ Rèn Luyện ở Phòng Gym / Võ Đường Quyền Pháp / Chỗ Ngồi Thiền
-- (tới gần nơi tập và nhấn F), cùng thanh tiến độ treo máy trên HUD.
-- Chọn 2 chỉ số bất kỳ, trả xu, ở gần nơi tập 15 phút -> mỗi chỉ số +Config.Training.PercentPerSession %.
-- Mở bằng prompt F ở nơi tập, hoặc tự mở sau khi dịch chuyển từ nút [+] trong bảng Nhân Vật (chọn sẵn chỉ số).
-- Giao diện to, ít chữ: 6 thẻ chỉ số lớn (bấm để chọn), 2 ô đã chọn, nút Bắt đầu lớn có giá xu.
-- Đang tập: thanh tiến độ lớn + đồng hồ đếm ngược (cập nhật mỗi giây, không vẽ lại cả cửa sổ).

local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Motion = require(UI.Motion)
local Icons = require(UI.Icons)
local CharacterFX = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("CharacterFX"))

local TrainingController = {}

local ctx
local window, body
local hudPanel, hudLabel, hudBar
local facilityId = "Gym" -- nơi tập đang mở cửa sổ
local selected = {} -- tối đa 2 chỉ số đã chọn
local progress -- payload "TrainingProgress" gần nhất
local progressAt = 0 -- os.clock() lúc nhận progress
local expiredNotice -- payload hết hạn gần nhất (Expired = true), hiện cho tới khi bắt đầu buổi mới
local fxFacility -- facility đang báo cho CharacterFX
local activeView -- { Key, Bar, Clock, Reset } khi đang hiện bảng "đang tập"
local justToggled -- chỉ số vừa bấm (nảy thẻ sau khi vẽ lại)

local WINDOW_W, WINDOW_H = 920, 600
local STAT_CELL = UDim2.fromOffset(284, 132)

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function formatClock(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
end

local function formatHours(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%dh%02d", seconds // 3600, (seconds % 3600) // 60)
end

local function statNames(stats)
	local names = {}
	for _, stat in stats or {} do
		local info = Config.StatInfo[stat]
		table.insert(names, if info then Locale.N(info) else stat)
	end
	return table.concat(names, Locale.T("Training.And"))
end

-- Số buổi đã dùng hôm nay và giới hạn (Premium được nhiều hơn)
local function dailyStatus(state)
	local training = state.Data.Training or {}
	local used = if training.Day == Formulas.dayIndex(serverNow()) then training.Used or 0 else 0
	return used, Formulas.trainingDailyLimit(state.Premium)
end

local function toggleStat(stat)
	local index = table.find(selected, stat)
	if index then
		table.remove(selected, index)
	else
		table.insert(selected, stat)
		while #selected > Config.Training.StatsPerSession do
			table.remove(selected, 1)
		end
	end
end

local function activeSession()
	local state = ctx.StateController.State
	return state and state.Data.Training and state.Data.Training.Active
end

local function elapsedOf(active)
	return if progress and progress.Active then progress.Elapsed else active.Elapsed or 0
end

local function isNear()
	return progress ~= nil and progress.Active == true and progress.Near == true
end

-- Số giây tới lúc buổi tập dở bị hủy (server gửi ResetIn; không có thì tự tính)
local function resetIn()
	if progress and progress.Active and type(progress.ResetIn) == "number" then
		return progress.ResetIn - (os.clock() - progressAt)
	end
	return Formulas.secondsUntilReset(serverNow())
end

-- ===== Mảnh giao diện nhỏ =====
local function fitLabel(props, maxSize)
	props.TextScaled = true
	local label = UIKit.label(props)
	UIKit.create("UITextSizeConstraint", { MaxTextSize = maxSize or 18, Parent = label })
	return label
end

local function decorate(button, iconName, text, textColor, iconSize)
	iconSize = iconSize or 34
	if iconName then
		Icons.make(iconName, {
			AnchorPoint = Vector2.new(if text then 0 else 0.5, 0.5),
			Position = if text then UDim2.new(0, 12, 0.5, 0) else UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(iconSize, iconSize),
			Parent = button,
		})
	end
	if text then
		local label = fitLabel({
			Name = "Caption",
			Text = text,
			Font = Theme.FontBlack,
			TextColor3 = textColor or Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(if iconName then iconSize + 16 else 6, 0),
			Size = UDim2.new(1, if iconName then -(iconSize + 24) else -12, 1, 0),
			Parent = button,
		}, 26)
		UIKit.textStroke(label, 2)
	end
end

local function bigButton(props, iconName, text, enabled, onClick, textColor)
	props.Text = ""
	local button = UIKit.button(props, onClick)
	decorate(button, iconName, text, textColor)
	UIKit.setEnabled(button, enabled ~= false, props.BackgroundColor3)
	local caption = button:FindFirstChild("Caption")
	if caption then
		caption.TextTransparency = if enabled ~= false then 0 else 0.3
	end
	return button
end

local function chip(parent, order, iconName, text, color)
	local frame = UIKit.create("Frame", {
		Name = "Chip",
		BackgroundColor3 = Theme.PanelDark,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Parent = parent,
	})
	UIKit.corner(frame, 18)
	UIKit.padding(frame, if iconName then 6 else 12, 0, 12, 0)
	UIKit.list(
		frame,
		Enum.FillDirection.Horizontal,
		6,
		Enum.HorizontalAlignment.Left,
		Enum.VerticalAlignment.Center
	)
	if iconName then
		Icons.make(iconName, { Size = UDim2.fromOffset(28, 28), LayoutOrder = 1, Parent = frame })
	end
	local label = UIKit.label({
		Text = text,
		Font = Theme.FontBlack,
		TextSize = 19,
		TextColor3 = color or Theme.Text,
		Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Parent = frame,
	})
	return frame, label
end

local function row(parent, position, size, alignment, spacing)
	local frame = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = position,
		Size = size,
		Parent = parent,
	})
	UIKit.list(
		frame,
		Enum.FillDirection.Horizontal,
		spacing or 8,
		alignment or Enum.HorizontalAlignment.Left,
		Enum.VerticalAlignment.Center
	)
	return frame
end

-- Dòng cảnh báo ngắn (hết hạn / quá muộn trong ngày)
local function notice(text, color)
	local label = fitLabel({
		Text = text,
		Font = Theme.FontBold,
		TextColor3 = color or Theme.Warn,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(1, 0, 0, 34),
		Parent = body,
	}, 18)
	UIKit.textStroke(label, 1.5)
	return label
end

-- ===== Thanh trên: lượt hôm nay, Premium, giờ đặt lại, thời lượng, mức tăng =====
local function topBar(state, used, limit)
	local training = Config.Training
	local bar = row(body, UDim2.new(), UDim2.new(1, 0, 0, 44))
	chip(bar, 1, "Training", used .. "/" .. limit, if used >= limit then Theme.Bad else Theme.Good)
	if state.Premium then
		chip(bar, 2, "Star", "x" .. training.DailyPremium, Theme.Accent)
	else
		-- Chưa có Premium: nút ngôi sao mở tab Robux của tiệm
		local button = UIKit.button({
			Text = "",
			Size = UDim2.fromOffset(84, 40),
			BackgroundColor3 = Theme.Accent,
			LayoutOrder = 2,
			Parent = bar,
		}, function()
			if ctx.ShopController then
				ctx.ShopController:Open("Robux")
			end
		end)
		decorate(button, "Star", "x" .. training.DailyPremium, Theme.Dark, 26)
	end
	chip(bar, 3, "Hourglass", formatHours(Formulas.secondsUntilReset(serverNow())))
	chip(bar, 4, "Clock", formatClock(training.Duration))
	chip(bar, 5, "Up", "+" .. training.PercentPerSession .. "%", Theme.Good)
end

-- ===== Chọn chỉ số =====
local function statCard(grid, order, stat, state)
	local data = state.Data
	local training = Config.Training
	local info = Config.StatInfo[stat]
	local trained = data.Trained[stat] or 0
	local maxed = trained >= training.MaxPercent
	local pick = table.find(selected, stat)
	local card = UIKit.button({
		Text = "",
		BackgroundColor3 = if pick then Theme.Good:Lerp(Theme.PanelLight, 0.35) else Theme.PanelLight,
		LayoutOrder = order,
		Parent = grid,
	}, function()
		toggleStat(stat)
		justToggled = stat
		TrainingController:Refresh()
	end)
	card:SetAttribute("Sound", "Tab")
	if maxed then
		card:SetAttribute("Disabled", true)
		card.BackgroundColor3 = Theme.ButtonDisabled
	end
	local stroke = card:FindFirstChildOfClass("UIStroke")
	if pick and stroke then
		stroke.Color = Theme.Accent
		stroke.Thickness = 4
	end
	Icons.badge(stat, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(84, 84),
		Parent = card,
	})
	local name = fitLabel({
		Text = Locale.N(info),
		Font = Theme.FontBlack,
		Position = UDim2.fromOffset(108, 14),
		Size = UDim2.new(1, -150, 0, 28),
		Parent = card,
	}, 22)
	UIKit.textStroke(name, 2)
	local total = UIKit.label({
		Text = Util.formatNumber(state.Totals and state.Totals[stat] or 0),
		Font = Theme.FontBlack,
		TextSize = 30,
		TextColor3 = Theme.Accent,
		Position = UDim2.fromOffset(108, 44),
		Size = UDim2.new(1, -120, 0, 34),
		Parent = card,
	})
	UIKit.textStroke(total, 2)
	local bar = UIKit.bar({
		Position = UDim2.fromOffset(108, 88),
		Size = UDim2.new(1, -122, 0, 22),
		Color = if maxed then Theme.Accent else Theme.Progress,
		TextSize = 14,
		Parent = card,
	})
	bar:Set(trained / training.MaxPercent, "+" .. trained .. "% / " .. training.MaxPercent .. "%")
	if pick then
		local badge = Icons.badge("Check", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 8),
			Size = UDim2.fromOffset(38, 38),
			Color = Theme.Good,
			Parent = card,
		})
		local number = UIKit.label({
			Text = tostring(pick),
			Font = Theme.FontBlack,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 2, 1, -2),
			Size = UDim2.fromOffset(18, 18),
			BackgroundTransparency = 0,
			BackgroundColor3 = Theme.Dark,
			Parent = badge,
		})
		UIKit.corner(number, 9)
	elseif maxed then
		Icons.badge("Trophy", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 8),
			Size = UDim2.fromOffset(38, 38),
			Parent = card,
		})
	end
	if justToggled == stat then
		Motion.pulse(card, 1.06)
	end
	return card
end

-- Ô tròn chỉ số đã chọn (hoặc "?" khi còn trống); bấm để bỏ chọn
local function slot(parent, order, stat)
	local button = UIKit.button({
		Text = if stat then "" else "?",
		TextSize = 40,
		Font = Theme.FontBlack,
		TextColor3 = Theme.SubText,
		Size = UDim2.fromOffset(96, 96),
		BackgroundColor3 = if stat then Icons.color(stat) else Theme.PanelDark,
		LayoutOrder = order,
		Parent = parent,
	}, function()
		if stat then
			toggleStat(stat)
			TrainingController:Refresh()
		end
	end)
	local corner = button:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0.5, 0)
	end
	if stat then
		Icons.make(stat, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(60, 60),
			Parent = button,
		})
	end
	return button
end

local function pickView(state, used, limit)
	local data = state.Data
	local training = Config.Training
	local cost = Formulas.trainingCost(data.Level)
	local fits = Formulas.trainingFitsToday(serverNow())

	if expiredNotice then
		local facility = training.Facilities[expiredNotice.Facility]
		notice(
			Locale.T(
				"Training.Expired",
				if facility then Locale.N(facility) else "?",
				expiredNotice.Percent or 0
			),
			Theme.Bad
		)
	elseif not fits then
		notice(
			Locale.T(
				"Training.TooLate",
				training.Duration // 60,
				math.ceil(Formulas.secondsUntilReset(serverNow()) / 60)
			),
			Theme.Warn
		)
	end

	local grid = UIKit.create("Frame", {
		Name = "Stats",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 90),
		Size = UDim2.new(1, 0, 0, 280),
		Parent = body,
	})
	UIKit.create("UIGridLayout", {
		CellSize = STAT_CELL,
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = grid,
	})
	for index, stat in Config.StatOrder do
		statCard(grid, index, stat, state)
	end
	justToggled = nil

	-- Hàng dưới: 2 ô đã chọn + nút Bắt đầu
	local bottom =
		row(body, UDim2.new(0, 0, 1, -110), UDim2.new(1, 0, 0, 110), Enum.HorizontalAlignment.Center, 16)
	for index = 1, training.StatsPerSession do
		if index > 1 then
			local plus = UIKit.label({
				Text = "+",
				Font = Theme.FontBlack,
				TextSize = 40,
				TextColor3 = Theme.Accent,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.fromOffset(30, 96),
				LayoutOrder = index * 2 - 1,
				Parent = bottom,
			})
			UIKit.textStroke(plus, 2)
		end
		slot(bottom, index * 2, selected[index])
	end
	local spacer = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(20, 10),
		LayoutOrder = 50,
		Parent = bottom,
	})
	spacer.Name = "Spacer"
	local ready = #selected == training.StatsPerSession
	local affordable = (data.Coins or 0) >= cost
	local noSessions = used >= limit
	local start = bigButton(
		{
			Size = UDim2.fromOffset(320, 84),
			BackgroundColor3 = Theme.Good,
			LayoutOrder = 51,
			Parent = bottom,
		},
		if noSessions then "Lock" elseif not fits then "Hourglass" else "Play",
		Util.formatNumber(cost),
		ready and not noSessions and fits and affordable,
		function()
			Net.fireServer("StartTraining", facilityId, selected[1], selected[2])
			table.clear(selected)
			expiredNotice = nil
		end,
		if affordable then nil else Theme.Bad
	)
	-- Biểu tượng xu nhỏ cạnh giá
	Icons.make("Coin", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		Parent = start,
	})
	if ready and not noSessions and fits and affordable then
		local stop = Motion.breathe(start, 1.04, 1.4)
		start.Destroying:Connect(stop)
	end
end

-- ===== Đang tập =====
local function activeKey(active)
	return table.concat({
		active.Facility or "",
		table.concat(active.Stats or {}, ","),
		tostring(isNear()),
		facilityId,
	}, "|")
end

local function updateActive()
	local active = activeSession()
	if not activeView or not active then
		return
	end
	local duration = Config.Training.Duration
	local elapsed = elapsedOf(active)
	local remaining = duration - elapsed
	activeView.Bar:Set(elapsed / duration, formatClock(remaining))
	local left = resetIn()
	activeView.Reset.Text = formatHours(left)
	activeView.Reset.TextColor3 = if left < remaining then Theme.Bad else Theme.Text
end

local function activeViewBuild(active)
	local training = Config.Training
	local activeFacility = training.Facilities[active.Facility]
	local elsewhere = active.Facility ~= facilityId
	local near = isNear()

	-- Hai chỉ số đang tập
	local stats =
		row(body, UDim2.fromOffset(0, 70), UDim2.new(1, 0, 0, 130), Enum.HorizontalAlignment.Center, 18)
	for index, stat in active.Stats or {} do
		if index > 1 then
			local plus = UIKit.label({
				Text = "+",
				Font = Theme.FontBlack,
				TextSize = 48,
				TextColor3 = Theme.Accent,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.fromOffset(36, 120),
				LayoutOrder = index * 2 - 1,
				Parent = stats,
			})
			UIKit.textStroke(plus, 2)
		end
		local badge = Icons.badge(stat, {
			Size = UDim2.fromOffset(120, 120),
			LayoutOrder = index * 2,
			Parent = stats,
		})
		if near then
			local stop = Motion.breathe(badge, 1.06, 1.2 + index * 0.2)
			badge.Destroying:Connect(stop)
		end
	end
	local gain = chip(stats, 10, "Up", "+" .. training.PercentPerSession .. "%", Theme.Good)
	gain.Name = "Gain"

	-- Thanh tiến độ lớn
	local bar = UIKit.bar({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 220),
		Size = UDim2.new(0.86, 0, 0, 48),
		Color = if near then Theme.Progress else Theme.Warn,
		TextSize = 28,
		Parent = body,
	})
	bar.Label.Font = Theme.FontBlack

	-- Trạng thái + giờ đặt lại
	local status =
		row(body, UDim2.fromOffset(0, 284), UDim2.new(1, 0, 0, 44), Enum.HorizontalAlignment.Center, 12)
	if near then
		chip(status, 1, "Play", Locale.T("Training.Near"), Theme.Good)
	else
		chip(status, 1, "Pin", if activeFacility then Locale.N(activeFacility) else "?", Theme.Warn)
	end
	local _, reset = chip(status, 2, "Hourglass", "")

	-- Nút: tới nơi tập (khi ở chỗ khác) + hủy
	local buttons =
		row(body, UDim2.new(0, 0, 1, -96), UDim2.new(1, 0, 0, 90), Enum.HorizontalAlignment.Center, 20)
	if elsewhere or not near then
		bigButton(
			{
				Size = UDim2.fromOffset(240, 74),
				BackgroundColor3 = Theme.Accent,
				LayoutOrder = 1,
				Parent = buttons,
			},
			"Pin",
			Locale.T("Training.GoShort"),
			elsewhere,
			function()
				ctx.TeleportController:Go("Training", active.Facility)
			end,
			Theme.Dark
		)
	end
	bigButton(
		{
			Size = UDim2.fromOffset(200, 74),
			BackgroundColor3 = Theme.Bad,
			LayoutOrder = 2,
			Parent = buttons,
		},
		"Close",
		Locale.T("Common.Cancel"),
		true,
		function()
			Net.fireServer("CancelTraining")
		end
	)

	activeView = { Key = activeKey(active), Bar = bar, Reset = reset }
	updateActive()
end

local function render()
	if not window or not window:IsOpen() then
		return
	end
	local state = ctx.StateController.State
	if not state then
		return
	end
	local facility = Config.Training.Facilities[facilityId]
	window:SetTitle(function()
		return Locale.N(facility)
	end)
	window:SetIcon(facilityId)
	UIKit.clear(body)
	activeView = nil
	local used, limit = dailyStatus(state)
	topBar(state, used, limit)
	local active = state.Data.Training and state.Data.Training.Active
	if active then
		expiredNotice = nil
		activeViewBuild(active)
	else
		pickView(state, used, limit)
	end
end

function TrainingController:Refresh()
	render()
end

-- ===== Thanh tiến độ trên HUD =====
local function setFx(facility)
	if facility ~= fxFacility then
		fxFacility = facility
		CharacterFX.setTraining(facility)
	end
end

local function refreshHud()
	local active = activeSession()
	if not active then
		hudPanel.Visible = false
		setFx(nil)
		return
	end
	local facility = Config.Training.Facilities[active.Facility]
	local elapsed = elapsedOf(active)
	local near = isNear()
	hudPanel.Visible = true
	local icon = if facility then facility.Icon else ""
	hudLabel.Text = if near
		then Locale.T("Training.HudTraining", icon, statNames(active.Stats))
		else Locale.T(
			"Training.HudPaused",
			icon,
			statNames(active.Stats),
			if facility then Locale.N(facility) else "?"
		)
	hudLabel.TextColor3 = if near then Theme.Text else Theme.Warn
	hudBar:Set(
		elapsed / Config.Training.Duration,
		Locale.T("Training.HudRemaining", formatClock(Config.Training.Duration - elapsed))
	)
	setFx(if near then active.Facility else nil)
end

local function onWorldEvent(eventName, payload)
	if eventName ~= "TrainingProgress" then
		return
	end
	progress = payload
	progressAt = os.clock()
	if payload.Expired then
		expiredNotice = payload
	end
	refreshHud()
	-- Cùng bố cục: chỉ cập nhật thanh & đồng hồ (giữ hiệu ứng rê chuột / nảy); khác thì vẽ lại
	local active = activeSession()
	if activeView and active and payload.Active and activeView.Key == activeKey(active) then
		updateActive()
	else
		render()
	end
end

-- id: FacilityId; preselectStat: chỉ số chọn sẵn (khi tới từ nút [+] trong bảng Nhân Vật)
function TrainingController:Open(id, preselectStat)
	if Config.Training.Facilities[id] then
		if id ~= facilityId then
			table.clear(selected)
		end
		facilityId = id
	end
	if Config.StatInfo[preselectStat] and not table.find(selected, preselectStat) then
		toggleStat(preselectStat)
	end
	local wasOpen = window:IsOpen()
	window:Open()
	render()
	if not wasOpen then
		window:Stagger(body)
	end
end

function TrainingController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Training.WindowTitle", WINDOW_W, WINDOW_H, {
		Icon = facilityId,
		HeaderColor = Theme.Header:Lerp(Icons.color("Training"), 0.35),
	})
	body = UIKit.create("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = window.Content,
	})

	hudPanel = UIKit.panel({
		Name = "TrainingPanel",
		Position = UDim2.fromOffset(12, 290),
		Size = UDim2.fromOffset(280, 58),
		Visible = false,
		Parent = ctx.Gui,
	})
	hudLabel = UIKit.label({
		Text = "",
		TextSize = 14,
		Font = Theme.FontBold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.new(1, -20, 0, 20),
		Parent = hudPanel,
	})
	hudBar = UIKit.bar({
		Position = UDim2.fromOffset(10, 30),
		Size = UDim2.new(1, -20, 0, 18),
		Color = Theme.Progress,
		Parent = hudPanel,
	})

	Net.onClientEvent("World", onWorldEvent)
end

function TrainingController:Start()
	ctx.StateController.Changed:Connect(function()
		if not activeSession() then
			progress = nil
		end
		refreshHud()
		render()
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("Interaction") == "Training" then
			self:Open(prompt:GetAttribute("FacilityId"))
		end
	end)
	Locale.Changed:Connect(function()
		refreshHud()
		render()
	end)
	refreshHud()
end

return TrainingController
