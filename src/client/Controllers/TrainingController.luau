-- TrainingController: cửa sổ Rèn Luyện ở Phòng Gym / Võ Đường Quyền Pháp / Chỗ Ngồi Thiền
-- (tới gần nơi tập và nhấn F), cùng thanh tiến độ treo máy trên HUD.
-- Chọn 2 chỉ số bất kỳ, trả xu, ở gần nơi tập 15 phút -> mỗi chỉ số +Config.Training.StatGain.

local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)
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
		table.insert(names, info and info.Name or stat)
	end
	return table.concat(names, " & ")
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
	local facility = Config.Training.Facilities[facilityId]
	local used, limit = dailyStatus(state)
	local cost = Formulas.trainingCost(data.Level)
	local scroll = list.CanvasPosition
	UIKit.clear(list)
	window.Title.Text = string.format("%s %s", facility.Icon, facility.Name)

	local resetIn = Formulas.secondsUntilReset(serverNow())
	UIKit.infoRow(list, 0, string.format(
		"%s\nChọn %d chỉ số, trả xu rồi ở gần đây %d phút: mỗi chỉ số +%d (tối đa +%d mỗi chỉ số).\nHôm nay: %d / %d buổi%s • lượt mới sau %dh%02d",
		facility.Desc,
		Config.Training.StatsPerSession,
		Config.Training.Duration // 60,
		Config.Training.StatGain,
		Config.Training.MaxPerStat,
		used,
		limit,
		if state.Premium then " (Premium)" else string.format(" — Premium / gói tháng: %d buổi", Config.Training.DailyPremium),
		resetIn // 3600,
		(resetIn % 3600) // 60
	), Theme.SubText)

	local active = data.Training and data.Training.Active
	if active then
		local elapsed = if progress and progress.Active then progress.Elapsed else active.Elapsed or 0
		local activeFacility = Config.Training.Facilities[active.Facility]
		local where = if active.Facility == facilityId then "" else string.format("\n⚠ Buổi tập này ở %s — hãy tới đó để tiếp tục.", activeFacility and activeFacility.Name or "?")
		UIKit.itemRow(list, 1, "Đang tập: " .. statNames(active.Stats), Theme.Accent, string.format("Còn lại %s / %s%s", formatClock(Config.Training.Duration - elapsed), formatClock(Config.Training.Duration), where), {
			{
				Text = "Hủy buổi tập",
				Width = 150,
				Color = Theme.Bad,
				OnClick = function()
					Net.fireServer("CancelTraining")
				end,
			},
		})
		list.CanvasPosition = scroll
		return
	end

	for index, stat in Config.StatOrder do
		local info = Config.StatInfo[stat]
		local trained = data.Trained[stat] or 0
		local maxed = trained >= Config.Training.MaxPerStat
		local isSelected = table.find(selected, stat) ~= nil
		UIKit.itemRow(list, index, string.format("%s %s: %d", info.Icon or "", info.Name, state.Totals[stat] or 0), if isSelected then Theme.Good else Theme.Text, string.format("%s\nĐã rèn luyện %d / %d", info.Desc, trained, Config.Training.MaxPerStat), {
			{
				Text = if maxed then "Tối đa" elseif isSelected then "✓ Đã chọn" else "Chọn",
				Width = 120,
				Enabled = not maxed,
				Color = if isSelected then Theme.Good else Theme.Button,
				OnClick = function()
					toggleStat(stat)
					render()
				end,
			},
		})
	end

	local ready = #selected == Config.Training.StatsPerSession
	local hint = if used >= limit
		then "Hôm nay đã hết lượt tập."
		elseif not ready then string.format("Chọn thêm %d chỉ số.", Config.Training.StatsPerSession - #selected)
		else "Tập: " .. statNames(selected)
	UIKit.itemRow(list, 20, "Bắt đầu buổi tập", Theme.Accent, hint, {
		{
			Text = "Tập  " .. UIKit.priceText("Coins", cost, Util.formatNumber),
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
	hudLabel.Text = string.format("%s %s: %s", facility and facility.Icon or "", statNames(active.Stats), if near then "đang tập" else "TẠM DỪNG — quay lại " .. (facility and facility.Name or "nơi tập"))
	hudLabel.TextColor3 = if near then Theme.Text else Theme.Warn
	hudBar:Set(elapsed / Config.Training.Duration, "còn " .. formatClock(Config.Training.Duration - elapsed))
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

function TrainingController:Open(id)
	if Config.Training.Facilities[id] then
		if id ~= facilityId then
			table.clear(selected)
		end
		facilityId = id
	end
	window:Open()
	render()
end

function TrainingController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Rèn Luyện", 700, 520)
	list = UIKit.scroll({ Size = UDim2.fromScale(1, 1), Parent = window.Content })

	hudPanel = UIKit.panel({ Name = "TrainingPanel", Position = UDim2.fromOffset(12, 290), Size = UDim2.fromOffset(280, 58), Visible = false, Parent = ctx.Gui })
	hudLabel = UIKit.label({ Text = "", TextSize = 14, Font = Theme.FontBold, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 20), Parent = hudPanel })
	hudBar = UIKit.bar({ Position = UDim2.fromOffset(10, 30), Size = UDim2.new(1, -20, 0, 18), Color = Theme.Progress, Parent = hudPanel })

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
	refreshHud()
end

return TrainingController
