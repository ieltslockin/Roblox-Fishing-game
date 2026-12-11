-- TrainingController: cửa sổ Rèn Luyện ở Phòng Gym / Võ Đường Quyền Pháp / Chỗ Ngồi Thiền
-- (tới gần nơi tập và nhấn F), cùng thanh tiến độ treo máy trên HUD.
-- Chọn 2 chỉ số bất kỳ, trả xu, ở gần nơi tập 15 phút -> mỗi chỉ số +Config.Training.PercentPerSession %.
-- Mở bằng prompt F ở nơi tập, hoặc tự mở sau khi dịch chuyển từ nút [+] trong bảng Nhân Vật (chọn sẵn chỉ số).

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
local CharacterFX = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("CharacterFX"))

local TrainingController = {}

local ctx
local window, list
local hudPanel, hudLabel, hudBar
local facilityId = "Gym" -- nơi tập đang mở cửa sổ
local selected = {} -- tối đa 2 chỉ số đã chọn
local progress -- payload "TrainingProgress" gần nhất
local fxFacility -- facility đang báo cho CharacterFX

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function formatClock(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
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

local function render()
	if not window or not window:IsOpen() then
		return
	end
	local state = ctx.StateController.State
	if not state then
		return
	end
	local data = state.Data
	local training = Config.Training
	local facility = training.Facilities[facilityId]
	local used, limit = dailyStatus(state)
	local cost = Formulas.trainingCost(data.Level)
	local scroll = list.CanvasPosition
	UIKit.clear(list)
	window:SetTitle("Training.FacilityTitle", facility.Icon, Locale.N(facility))

	local resetIn = Formulas.secondsUntilReset(serverNow())
	local premiumText = if state.Premium
		then Locale.T("Training.PremiumTag")
		else Locale.T("Training.PremiumHint", training.DailyPremium)
	UIKit.infoRow(
		list,
		0,
		Locale.T(
			"Training.Intro",
			Locale.D(facility),
			training.StatsPerSession,
			training.Duration // 60,
			training.PercentPerSession,
			training.MaxPercent
		)
			.. "\n"
			.. Locale.T(
				"Training.DailyStatus",
				used,
				limit,
				premiumText,
				resetIn // 3600,
				(resetIn % 3600) // 60
			),
		Theme.SubText
	)

	local active = data.Training and data.Training.Active
	if active then
		local elapsed = if progress and progress.Active then progress.Elapsed else active.Elapsed or 0
		local activeFacility = training.Facilities[active.Facility]
		local elsewhere = active.Facility ~= facilityId
		local where = if elsewhere
			then Locale.T(
				"Training.ElsewhereWarning",
				if activeFacility then Locale.N(activeFacility) else "?"
			)
			else ""
		local buttons = {}
		if elsewhere then
			table.insert(buttons, {
				Text = Locale.T("Training.GoThere"),
				Width = 110,
				OnClick = function()
					ctx.TeleportController:Go("Training", active.Facility)
				end,
			})
		end
		table.insert(buttons, {
			Text = Locale.T("Training.CancelButton"),
			Width = 150,
			Color = Theme.Bad,
			OnClick = function()
				Net.fireServer("CancelTraining")
			end,
		})
		UIKit.itemRow(
			list,
			1,
			Locale.T("Training.Active", statNames(active.Stats)),
			Theme.Accent,
			Locale.T(
				"Training.Remaining",
				formatClock(training.Duration - elapsed),
				formatClock(training.Duration)
			) .. where,
			buttons
		)
		list.CanvasPosition = scroll
		return
	end

	for index, stat in Config.StatOrder do
		local info = Config.StatInfo[stat]
		local trained = data.Trained[stat] or 0
		local maxed = trained >= training.MaxPercent
		local isSelected = table.find(selected, stat) ~= nil
		UIKit.itemRow(
			list,
			index,
			Locale.T("Training.StatRow", info.Icon or "", Locale.N(info), state.Totals[stat] or 0),
			if isSelected then Theme.Good else Theme.Text,
			Locale.T("Training.StatTrained", Locale.D(info), trained, training.MaxPercent),
			{
				{
					Text = if maxed
						then Locale.T("Training.Maxed")
						elseif isSelected then Locale.T("Training.Selected")
						else Locale.T("Training.Choose"),
					Width = 120,
					Enabled = not maxed,
					Color = if isSelected then Theme.Good else Theme.Button,
					OnClick = function()
						toggleStat(stat)
						render()
					end,
				},
			}
		)
	end

	local ready = #selected == training.StatsPerSession
	local hint = if used >= limit
		then Locale.T("Training.HintNoSessions")
		elseif not ready then Locale.T("Training.HintPickMore", training.StatsPerSession - #selected)
		else Locale.T("Training.HintReady", statNames(selected))
	UIKit.itemRow(list, 20, Locale.T("Training.StartTitle"), Theme.Accent, hint, {
		{
			Text = Locale.T("Training.StartButton", UIKit.priceText("Coins", cost, Util.formatNumber)),
			Width = 200,
			Enabled = ready and used < limit and (data.Coins or 0) >= cost,
			Color = Theme.Good,
			OnClick = function()
				Net.fireServer("StartTraining", facilityId, selected[1], selected[2])
				table.clear(selected)
			end,
		},
	})
	list.CanvasPosition = scroll
end

-- ===== Thanh tiến độ trên HUD =====
local function setFx(facility)
	if facility ~= fxFacility then
		fxFacility = facility
		CharacterFX.setTraining(facility)
	end
end

local function refreshHud()
	local state = ctx.StateController.State
	local active = state and state.Data.Training and state.Data.Training.Active
	if not active then
		hudPanel.Visible = false
		setFx(nil)
		return
	end
	local facility = Config.Training.Facilities[active.Facility]
	local elapsed = if progress and progress.Active then progress.Elapsed else active.Elapsed or 0
	local near = progress ~= nil and progress.Active and progress.Near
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
	refreshHud()
	render()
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
	window:Open()
	render()
end

function TrainingController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Training.WindowTitle", 700, 520)
	list = UIKit.scroll({ Size = UDim2.fromScale(1, 1), Parent = window.Content })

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
		local state = ctx.StateController.State
		if not (state and state.Data.Training and state.Data.Training.Active) then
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
