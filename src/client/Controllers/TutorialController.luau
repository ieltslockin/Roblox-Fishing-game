-- TutorialController: Hướng Dẫn Khởi Đầu phía client (dữ liệu: shared/TutorialData, server: TutorialService).
--   * Popup chào mừng lần đầu (sau bảng chọn ngôn ngữ): [Bắt đầu] -> Net "TutorialStart", [Bỏ qua] -> "TutorialSkip"
--   * Thẻ theo dõi bước ở góc trên phải (thế chỗ thẻ nhiệm vụ): biểu tượng, Bước x/y, tên, một dòng gợi ý,
--     thanh tiến độ, nút 📍 dịch chuyển tới nơi cần đến
--   * Chùm chỉ đường 3D dạng nét đứt từ chân nhân vật tới mục tiêu (chỉ người chơi này thấy) + ghim nổi trên mục tiêu
--   * Xong một bước (World "TutorialStep"): chữ lớn ✔ + nảy thẻ

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Objectives = require(Shared.Objectives)
local TutorialData = require(Shared.TutorialData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Motion = require(UI.Motion)
local Icons = require(UI.Icons)

local TutorialController = {}

local ctx
local welcome
local card = {}
local guide = { Segments = {}, Target = nil }
local welcomedThisSession = false
local stopHighlight = nil
local lastStepId = nil

-- Tag của vật thể ở từng điểm đến (giống WorldService.Tags phía server)
local WAYPOINT_TAGS = {
	Fishing = "FishingZone",
	Shop = "ShopNPC",
	Quest = "QuestNPC",
	Craft = "CraftStation",
	Outhouse = "Outhouse",
	Wheat = "Wheat",
	Training = "TrainingFacility",
}

-- Bước có thao tác trên HUD thì nút đó nhấp nháy
local STEP_HIGHLIGHT = {
	Stat = "Character",
	Craft = "Craft",
	Sell = "Shop",
}

local SEGMENT_COUNT = 28
local SEGMENT_SPACING = 3.2
local SEGMENT_LENGTH = 1.6
local NEAR_DISTANCE = 14

local function tutorialOf()
	local data = ctx.StateController:Data()
	return data and data.Tutorial, data
end

local function activeStep()
	local tutorial = tutorialOf()
	if not tutorial or not tutorial.Started or tutorial.Done then
		return nil
	end
	return TutorialData.current(tutorial), tutorial
end

-- ===== Mục tiêu trong thế giới =====
local function positionOf(instance)
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	end
	return nil
end

local function waypointPosition(waypoint, root)
	local tag = WAYPOINT_TAGS[waypoint or ""]
	if not tag or not root then
		return nil
	end
	local best, bestDistance = nil, math.huge
	for _, instance in CollectionService:GetTagged(tag) do
		-- Bãi câu cho người mới: Bến Cảng
		if waypoint ~= "Fishing" or instance:GetAttribute("ZoneId") == "Harbor" then
			local position = positionOf(instance)
			if position then
				local distance = (position - root.Position).Magnitude
				if distance < bestDistance then
					best, bestDistance = position, distance
				end
			end
		end
	end
	return best
end

-- ===== Chùm chỉ đường nét đứt =====
local function buildGuide()
	local folder = Instance.new("Folder")
	folder.Name = "TutorialGuide"
	folder.Parent = workspace.CurrentCamera
	for index = 1, SEGMENT_COUNT do
		local segment = Instance.new("Part")
		segment.Name = "Dash" .. index
		segment.Anchored = true
		segment.CanCollide = false
		segment.CanQuery = false
		segment.CanTouch = false
		segment.CastShadow = false
		segment.Material = Enum.Material.Neon
		segment.Color = Theme.Accent
		segment.Size = Vector3.new(0.45, 0.12, SEGMENT_LENGTH)
		segment.Transparency = 1
		segment.Parent = folder
		guide.Segments[index] = segment
	end
	-- Ghim nổi trên mục tiêu
	local anchor = Instance.new("Part")
	anchor.Name = "PinAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Parent = folder
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(72, 72)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	billboard.AlwaysOnTop = true
	billboard.Enabled = false
	billboard.Parent = anchor
	local pin = Icons.badge("Pin", { Size = UDim2.fromScale(1, 1), Parent = billboard })
	Motion.breathe(pin, 1.15, 0.9)
	guide.Folder = folder
	guide.Anchor = anchor
	guide.Billboard = billboard
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.IgnoreWater = false

local function updateGuide()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local target = guide.Target
	local hidden = not root or not target or not card.Frame.Visible
	if not hidden then
		local flat = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
		hidden = flat.Magnitude < NEAR_DISTANCE
	end
	guide.Billboard.Enabled = target ~= nil and card.Frame.Visible
	if target then
		guide.Anchor.Position = target
	end
	if hidden then
		for _, segment in guide.Segments do
			segment.Transparency = 1
		end
		return
	end
	groundParams.FilterDescendantsInstances = { character, guide.Folder }
	local start = root.Position - Vector3.new(0, 2.6, 0)
	local offset = Vector3.new(target.X - start.X, 0, target.Z - start.Z)
	local direction = offset.Unit
	local total = offset.Magnitude
	-- Nét đứt chạy dần về phía mục tiêu
	local shift = (os.clock() * 4) % SEGMENT_SPACING
	for index, segment in guide.Segments do
		local distance = 2 + (index - 1) * SEGMENT_SPACING + shift
		if distance > total - 2 then
			segment.Transparency = 1
		else
			local point = start + direction * distance
			local hit = workspace:Raycast(point + Vector3.new(0, 6, 0), Vector3.new(0, -14, 0), groundParams)
			local y = if hit then hit.Position.Y + 0.15 else point.Y
			local position = Vector3.new(point.X, y, point.Z)
			segment.CFrame = CFrame.lookAt(position, position + direction)
			-- mờ dần ở hai đầu
			local fadeEnd = math.clamp((total - distance) / 10, 0, 1)
			local fadeStart = math.clamp(distance / 6, 0, 1)
			segment.Transparency = 1 - 0.85 * math.min(fadeEnd, fadeStart)
		end
	end
end

-- ===== Thẻ theo dõi bước =====
local function buildCard(root)
	local frame = UIKit.panel({
		Name = "TutorialCard",
		-- Cùng chỗ thẻ nhiệm vụ của HUD: bên trái, dưới hàng nút nhỏ
		Position = UDim2.fromOffset(14, 192),
		Size = UDim2.fromOffset(340, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Panel,
		Visible = false,
		Parent = root,
	})
	UIKit.stroke(frame, Theme.Accent, 3, 0)
	UIKit.padding(frame, 10, 10, 12, 12)
	-- Huy hiệu bên trái, cột chữ bên phải (huy hiệu không nằm trong UIListLayout)
	card.Badge = Icons.badge("Fish", {
		Size = UDim2.fromOffset(62, 62),
		Parent = frame,
	})
	local body = UIKit.create("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(72, 0),
		Size = UDim2.new(1, -72, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = frame,
	})
	UIKit.list(body, Enum.FillDirection.Vertical, 4)
	card.Step = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 14,
		TextColor3 = Theme.Accent,
		Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 1,
		Parent = body,
	})
	card.Title = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 20,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		LayoutOrder = 2,
		Parent = body,
	})
	UIKit.textStroke(card.Title, 1.5)
	card.Hint = UIKit.label({
		Text = "",
		TextSize = 15,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		LayoutOrder = 3,
		Parent = body,
	})
	local bottom = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = 4,
		Parent = body,
	})
	card.Bar = UIKit.bar({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, -100, 0, 20),
		Color = Theme.Progress,
		TextSize = 13,
		Parent = bottom,
	})
	local go, goIcon, goCaption = UIKit.iconButton("Pin", {
		Caption = "",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(90, 40),
		BackgroundColor3 = Theme.Accent,
		Parent = bottom,
	}, function()
		local step = activeStep()
		if step and step.Waypoint then
			ctx.TeleportController:Go(step.Waypoint)
		end
	end)
	goIcon.Position = UDim2.new(0, 20, 0.5, 0)
	goIcon.Size = UDim2.fromOffset(28, 28)
	goCaption.AnchorPoint = Vector2.new(0, 0.5)
	goCaption.Position = UDim2.new(0, 38, 0.5, 0)
	goCaption.Size = UDim2.new(1, -44, 0, 24)
	goCaption.TextColor3 = Theme.Dark
	Locale.bind(goCaption, "Tutorial.Go")
	card.Go = go
	card.Frame = frame
end

local function setHighlight(buttonName)
	if stopHighlight then
		stopHighlight()
		stopHighlight = nil
	end
	local button = buttonName and ctx.HudController:GetButton(buttonName)
	if button then
		stopHighlight = Motion.breathe(button, 1.12, 0.8)
	end
end

local function refreshCard()
	local step, tutorial = activeStep()
	local root = Players.LocalPlayer.Character
		and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if not step then
		if card.Frame.Visible then
			Motion.fade(card.Frame, false)
		end
		guide.Target = nil
		setHighlight(nil)
		lastStepId = nil
		return
	end
	if not card.Frame.Visible then
		Motion.fade(card.Frame, true)
	end
	local target = Objectives.targetOf(step.Objective)
	Icons.apply(card.Badge:FindFirstChild("Icon"), step.Icon)
	card.Badge.BackgroundColor3 = Icons.color(step.Icon)
	card.Step.Text = Locale.T("Tutorial.StepOf", step.Index, #TutorialData.Steps)
	card.Title.Text = Locale.F(step, "Title")
	card.Hint.Text = Locale.F(step, "Hint")
	card.Bar:Set(
		tutorial.Progress / math.max(1, target),
		Util.formatNumber(math.min(tutorial.Progress, target)) .. " / " .. Util.formatNumber(target)
	)
	card.Go.Visible = step.Waypoint ~= nil
	guide.Target = waypointPosition(step.Waypoint, root)
	if lastStepId ~= step.Id then
		lastStepId = step.Id
		setHighlight(STEP_HIGHLIGHT[step.Id])
		if step.Action == "OpenCharacter" then
			task.delay(0.6, function()
				ctx.CharacterController:Toggle("Stats")
			end)
		end
	end
end

-- ===== Popup chào mừng =====
local function buildWelcome()
	welcome = UIKit.window(ctx.Gui, "Tutorial.WelcomeTitle", 620, 430, { Icon = "Fish", Popup = true })
	local body = welcome.Content
	UIKit.list(body, Enum.FillDirection.Vertical, 14, Enum.HorizontalAlignment.Center)
	UIKit.label({
		TextKey = "Tutorial.WelcomeText",
		TextSize = 20,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 52),
		LayoutOrder = 1,
		Parent = body,
	})
	-- 3 bước tóm tắt bằng hình: câu cá -> bán -> mạnh lên
	local strip = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 130),
		LayoutOrder = 2,
		Parent = body,
	})
	UIKit.list(
		strip,
		Enum.FillDirection.Horizontal,
		10,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	)
	local steps = {
		{ Icon = "Fish", Key = "Tutorial.PreviewFish" },
		{ Icon = "Coin", Key = "Tutorial.PreviewSell" },
		{ Icon = "STR", Key = "Tutorial.PreviewGrow" },
	}
	for index, entry in steps do
		if index > 1 then
			local arrow = UIKit.label({
				Text = "➜",
				Font = Theme.FontBlack,
				TextSize = 36,
				TextColor3 = Theme.Accent,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.fromOffset(40, 100),
				LayoutOrder = index * 2 - 1,
				Parent = strip,
			})
			UIKit.textStroke(arrow, 2)
		end
		local column = UIKit.create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(130, 130),
			LayoutOrder = index * 2,
			Parent = strip,
		})
		Icons.badge(entry.Icon, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(92, 92),
			Parent = column,
		})
		local caption = UIKit.label({
			TextKey = entry.Key,
			Font = Theme.FontBlack,
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 100),
			Size = UDim2.new(1, 0, 0, 26),
			Parent = column,
		})
		UIKit.textStroke(caption, 1.5)
	end
	local buttons = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 70),
		LayoutOrder = 3,
		Parent = body,
	})
	UIKit.list(
		buttons,
		Enum.FillDirection.Horizontal,
		16,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	)
	local start = UIKit.button({
		TextKey = "Tutorial.Start",
		Font = Theme.FontBlack,
		TextSize = 26,
		Size = UDim2.fromOffset(260, 66),
		BackgroundColor3 = Theme.Good,
		LayoutOrder = 1,
		Parent = buttons,
	}, function()
		Net.fireServer("TutorialStart")
		welcome.OnClose = nil
		welcome:Close()
	end)
	Motion.breathe(start, 1.05, 1.2)
	UIKit.button({
		TextKey = "Tutorial.Skip",
		TextSize = 17,
		Size = UDim2.fromOffset(130, 46),
		BackgroundColor3 = Theme.PanelLight,
		LayoutOrder = 2,
		Parent = buttons,
	}, function()
		Net.fireServer("TutorialSkip")
		welcome.OnClose = nil
		welcome:Close()
	end)
end

local function maybeWelcome()
	local tutorial, data = tutorialOf()
	if welcomedThisSession or not tutorial or tutorial.Started or tutorial.Done then
		return
	end
	-- Chờ người chơi chọn xong ngôn ngữ
	if data.Settings and not data.Settings.LanguageChosen then
		return
	end
	welcomedThisSession = true
	task.delay(0.8, function()
		welcome:Open()
		-- Đóng bằng ✕ / bấm ra ngoài = bắt đầu luôn (người mới không bị kẹt)
		welcome.OnClose = function()
			welcome.OnClose = nil
			Net.fireServer("TutorialStart")
		end
	end)
end

local function onWorldEvent(eventName, payload)
	if eventName ~= "TutorialStep" then
		return
	end
	if payload.Completed then
		ctx.HudController:Flash(Locale.T("Tutorial.StepDone"), Theme.Good)
		Motion.sound("Success")
		Motion.pulse(card.Frame, 1.12)
	end
	if payload.Done then
		ctx.HudController:Flash(Locale.T("Tutorial.AllDone"), Theme.Accent)
	end
end

function TutorialController:Init(context)
	ctx = context
	buildCard(ctx.Gui)
	buildWelcome()
	buildGuide()
	Net.onClientEvent("World", onWorldEvent)
end

function TutorialController:Start()
	ctx.StateController:Observe(function()
		refreshCard()
		maybeWelcome()
	end)
	Locale.Changed:Connect(refreshCard)
	-- Mục tiêu (NPC, bãi câu) có thể tải chậm: thỉnh thoảng tìm lại
	task.spawn(function()
		while true do
			task.wait(2)
			if activeStep() then
				refreshCard()
			end
		end
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 1 / 20 then
			accumulator = 0
			updateGuide()
		end
	end)
end

return TutorialController
