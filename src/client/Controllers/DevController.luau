-- DevController: bảng thử cho chủ game + CHẾ ĐỘ QUAY PHIM. Nút "THỬ" và "🎬" chỉ hiện khi server đặt attribute
-- DevPanel = true trên người chơi (Studio hoặc UserId trong Config.Dev.Admins). Server vẫn kiểm lại quyền ở mọi lệnh.
--
-- Quay phim (Shared/FilmScenes): bấm 🎬 hoặc phím F2 / ` -> bảng chọn chế độ:
--   * TỰ ĐỘNG: Controllers/AutoDirector chạy hết các cảnh, nhân vật tự lái, quay video từng cảnh (CaptureService)
--     rồi mời lưu vào thư viện Captures. Bấm F2 / ` lần nữa để dừng.
--   * THỦ CÔNG: chọn từng cảnh -> server dựng cảnh (DevCommand "Scene"), client ẩn 2 nút dev cho khung hình sạch,
--     mở sẵn bảng cần quay và hiện thẻ nhắc (tự ẩn, bấm để tắt).
-- Cảnh boss đông người: mọi cửa sổ dev khác tự vào trận (attribute FilmCrowd trên workspace).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local FilmScenes = require(Shared.FilmScenes)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)

local AutoDirector = require(script.Parent:WaitForChild("AutoDirector"))

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local DevController = {}

local ctx
local window
local director
local chooser
local recordButton
local recordVideo = true
local crowdIgnoreUntil = 0
local openButton
local filmButton
local cueCard
local cueToken = 0
local filming = false
local localPlayer = Players.LocalPlayer

local COMMANDS = {
	{ Name = "Coins", Key = "Retention.DevCoins", Color = Theme.MenuColors.Shop },
	{ Name = "Level", Key = "Retention.DevLevel", Color = Theme.MenuColors.Quest },
	{ Name = "Items", Key = "Retention.DevItems", Color = Theme.MenuColors.Bag },
	{ Name = "FinishTraining", Key = "Retention.DevTraining", Color = Theme.MenuColors.Character },
	{ Name = "SkipTutorial", Key = "Retention.DevTutorial", Color = Theme.MenuColors.Map },
	{ Name = "BossNow", Key = "WorldBoss.DevNow", Color = Theme.Warn },
	{ Name = "BossSkip", Key = "WorldBoss.DevSkip", Color = Theme.ButtonDisabled },
	{ Name = "Reset", Key = "Retention.DevReset", Color = Theme.Bad, Confirm = true },
}

local HOTKEYS = { [Enum.KeyCode.Backquote] = true, [Enum.KeyCode.F2] = true }
local CUE_SECONDS = 7

local function allowed()
	return localPlayer:GetAttribute("DevPanel") == true
end

local function refreshVisible()
	local show = allowed() and not filming
	openButton.Visible = show
	filmButton.Visible = show
	if not allowed() then
		window:Close()
		director:Close()
		chooser:Close()
	end
end

-- ===== Thẻ nhắc việc cần làm của cảnh vừa chọn =====
local function hideCue()
	cueToken += 1
	cueCard.Visible = false
end

local function showCard(title, body, seconds)
	cueToken += 1
	local token = cueToken
	cueCard.Title.Text = title
	cueCard.Body.Text = body
	cueCard.Visible = true
	task.delay(seconds, function()
		if cueToken == token then
			cueCard.Visible = false
		end
	end)
end

local function showCue(scene)
	showCard(
		Locale.T("Retention.FilmCueTitle", scene.Id, Locale.T("Retention.FilmScene" .. scene.Id)),
		Locale.T("Retention.FilmCue" .. scene.Id),
		CUE_SECONDS
	)
end

local function buildCue()
	local card = UIKit.create("TextButton", {
		Name = "FilmCue",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromOffset(560, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.PanelDark,
		BackgroundTransparency = 0.08,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = 20,
		Parent = ctx.Gui,
	})
	UIKit.corner(card, 14)
	UIKit.stroke(card, Theme.Warn, 3, 0)
	UIKit.padding(card, 14, 10, 14, 12)
	UIKit.list(card, Enum.FillDirection.Vertical, 4)
	local title = UIKit.label({
		Name = "Title",
		Font = Theme.FontBold,
		TextSize = 20,
		TextColor3 = Theme.Warn,
		LayoutOrder = 1,
		ZIndex = 21,
		Parent = card,
	})
	local body = UIKit.label({
		Name = "Body",
		TextSize = 16,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		LayoutOrder = 2,
		ZIndex = 21,
		Parent = card,
	})
	card.Activated:Connect(hideCue)
	return { Frame = card, Title = title, Body = body }
end

-- ===== Chọn cảnh =====
local function openPanel(kind)
	if kind == "Craft" and ctx.CraftingController then
		ctx.CraftingController:Open("GroundBait")
	elseif kind == "Stats" and ctx.CharacterController then
		ctx.CharacterController:Toggle("Stats")
	elseif kind == "Training" and ctx.TrainingController then
		ctx.TrainingController:Open(FilmScenes.TrainingFacility)
	end
end

local function playScene(scene)
	director:Close()
	window:Close()
	filming = true
	refreshVisible()
	if scene.Setup == "BossCrowd" then
		crowdIgnoreUntil = os.clock() + 5 -- thủ công: cửa sổ này do bạn điều khiển, chỉ cửa sổ khác tự vào trận
	end
	Net.fireServer("DevCommand", "Scene", scene.Id)
	showCue(scene)
	if scene.Open then
		task.delay(0.9, function()
			openPanel(scene.Open)
		end)
	end
end

local function buildDirector()
	director = UIKit.window(ctx.Gui, "Retention.FilmPickTitle", 700, 600, { Popup = true })
	local hint = UIKit.label({
		Text = Locale.T("Retention.FilmHint"),
		TextSize = 15,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 40),
		Parent = director.Content,
	})
	Locale.bind(hint, "Retention.FilmHint")
	local list = UIKit.scroll({
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 1, -46),
		Parent = director.Content,
	})
	local order = 0
	for _, section in FilmScenes.Sections do
		order += 1
		local header = UIKit.label({
			Text = Locale.T(section.Key),
			Font = Theme.FontBold,
			TextSize = 20,
			TextColor3 = Theme.Warn,
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = order,
			Parent = list,
		})
		Locale.bind(header, section.Key)
		for _, id in section.Scenes do
			local scene = FilmScenes.ById[id]
			order += 1
			UIKit.itemRow(
				list,
				order,
				string.format("%d. %s", id, Locale.T("Retention.FilmScene" .. id)),
				nil,
				Locale.T("Retention.FilmCue" .. id),
				{
					{
						Text = Locale.T("Retention.FilmPlay"),
						Width = 110,
						Color = Theme.Warn,
						OnClick = function()
							playScene(scene)
						end,
					},
				}
			)
		end
	end
end

-- ===== Tự động =====
local function autoReport(report)
	filming = false
	refreshVisible()
	local lines = {}
	if report.Stopped then
		table.insert(lines, Locale.T("Retention.FilmStopped"))
	end
	table.insert(lines, Locale.T("Retention.FilmDone", report.Done, report.Clips))
	if report.Skipped > 0 then
		table.insert(lines, Locale.T("Retention.FilmSkipped", report.Skipped))
	end
	if report.Saved then
		table.insert(lines, Locale.T("Retention.FilmSaved"))
	elseif report.RecordError then
		table.insert(lines, Locale.T("Retention.FilmNoRecord", report.RecordError))
	end
	if report.Error then
		table.insert(lines, Locale.T("Retention.FilmError", report.Error))
	end
	showCard(Locale.T("Retention.FilmDoneTitle"), table.concat(lines, "\n"), 30)
end

local function startAuto()
	chooser:Close()
	director:Close()
	window:Close()
	filming = true
	refreshVisible()
	AutoDirector.start(ctx, {
		Record = recordVideo,
		OnStatus = function(index, total, scene)
			if not index then
				hideCue()
				return
			end
			showCard(
				Locale.T(
					"Retention.FilmAutoStatus",
					index,
					total,
					Locale.T("Retention.FilmScene" .. scene.Id)
				),
				Locale.T("Retention.FilmCue" .. scene.Id),
				10
			)
		end,
		OnDone = autoReport,
	})
end

local function refreshRecordButton()
	Locale.bind(recordButton, if recordVideo then "Retention.FilmRecordOn" else "Retention.FilmRecordOff")
end

local function buildChooser()
	chooser = UIKit.window(ctx.Gui, "Retention.FilmTitle", 560, 400, { Popup = true })
	local hint = UIKit.label({
		Text = Locale.T("Retention.FilmModeHint"),
		TextSize = 15,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 44),
		Parent = chooser.Content,
	})
	Locale.bind(hint, "Retention.FilmModeHint")
	local modes = {
		{
			Key = "Retention.FilmAuto",
			Desc = "Retention.FilmAutoDesc",
			Color = Theme.Good,
			OnClick = startAuto,
		},
		{
			Key = "Retention.FilmManual",
			Desc = "Retention.FilmManualDesc",
			Color = Theme.MenuColors.Map,
			OnClick = function()
				chooser:Close()
				director:Open()
			end,
		},
	}
	for index, mode in modes do
		local y = 52 + (index - 1) * 104
		UIKit.button({
			TextKey = mode.Key,
			TextSize = 24,
			BackgroundColor3 = mode.Color,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, 58),
			Parent = chooser.Content,
		}, mode.OnClick)
		local desc = UIKit.label({
			Text = Locale.T(mode.Desc),
			TextSize = 14,
			TextColor3 = Theme.SubText,
			Position = UDim2.fromOffset(4, y + 62),
			Size = UDim2.new(1, -8, 0, 32),
			TextWrapped = true,
			Parent = chooser.Content,
		})
		Locale.bind(desc, mode.Desc)
	end
	recordButton = UIKit.button({
		TextKey = "Retention.FilmRecordOn",
		TextSize = 16,
		BackgroundColor3 = Theme.PanelDark,
		Position = UDim2.fromOffset(0, 262),
		Size = UDim2.new(1, 0, 0, 40),
		Parent = chooser.Content,
	}, function()
		recordVideo = not recordVideo
		refreshRecordButton()
	end)
end

local function toggleDirector()
	if not allowed() then
		return
	end
	if AutoDirector.isRunning() then
		AutoDirector.stop() -- đang quay tự động: F2 / ` = dừng (OnDone hiện báo cáo)
		return
	end
	filming = false
	refreshVisible()
	hideCue()
	if director:IsOpen() then
		director:Close()
		return
	end
	chooser:Toggle()
end

function DevController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Retention.DevTitle", 520, 480, { Popup = true })
	local grid = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = window.Content,
	})
	UIKit.create("UIGridLayout", {
		CellSize = UDim2.new(0.5, -8, 0, 64),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	for index, command in COMMANDS do
		local armedAt = 0
		local button
		button = UIKit.button({
			TextKey = command.Key,
			TextSize = 20,
			BackgroundColor3 = command.Color,
			LayoutOrder = index,
			Parent = grid,
		}, function()
			if command.Confirm and os.clock() - armedAt > 3 then
				-- lệnh nguy hiểm: bấm hai lần trong 3 giây
				armedAt = os.clock()
				button.Text = Locale.T("Retention.DevResetConfirm")
				task.delay(3, function()
					if os.clock() - armedAt >= 3 then
						Locale.bind(button, command.Key)
					end
				end)
				return
			end
			armedAt = 0
			Locale.bind(button, command.Key)
			Net.fireServer("DevCommand", command.Name)
		end)
	end
	openButton = UIKit.button({
		Name = "DevButton",
		TextKey = "Retention.DevButton",
		TextSize = 16,
		Position = UDim2.fromOffset(196, 136),
		Size = UDim2.fromOffset(56, 40),
		BackgroundColor3 = Theme.Warn,
		Visible = false,
		Parent = ctx.Gui,
	}, function()
		window:Toggle()
	end)
	filmButton = UIKit.button({
		Name = "FilmButton",
		TextKey = "Retention.FilmButton",
		TextSize = 20,
		Position = UDim2.fromOffset(258, 136),
		Size = UDim2.fromOffset(48, 40),
		BackgroundColor3 = Theme.Bad,
		Visible = false,
		Parent = ctx.Gui,
	}, toggleDirector)
	buildDirector()
	buildChooser()
	cueCard = buildCue()
end

function DevController:Start()
	localPlayer:GetAttributeChangedSignal("DevPanel"):Connect(refreshVisible)
	refreshVisible()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and HOTKEYS[input.KeyCode] then
			toggleDirector()
		end
	end)
	-- Cảnh boss đông người: cửa sổ dev này tự thả câu vào boss và tự đánh
	workspace:GetAttributeChangedSignal("FilmCrowd"):Connect(function()
		if allowed() and os.clock() >= crowdIgnoreUntil and not AutoDirector.isRunning() then
			AutoDirector.crowd(ctx)
		end
	end)
end

return DevController
