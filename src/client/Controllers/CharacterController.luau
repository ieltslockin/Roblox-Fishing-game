-- CharacterController: bảng Nhân Vật (cửa sổ lớn, thanh tab bên trái, ít chữ, nhiều hình).
--   Tab Chỉ số   : avatar 3D (kéo để xoay, lăn chuột / chụm 2 ngón để zoom) + 4 ô trang bị + 6 thẻ chỉ số.
--                  Nút ＋ trên thẻ: bấm = cộng 1 điểm, GIỮ = cộng nhanh liên tục. Hết điểm thì mở hộp "cách tăng".
--                  Bấm vào thẻ = hộp 2 cách tăng chỉ số: LÊN CẤP (+điểm) hoặc RÈN LUYỆN (+%).
--   Tab Trang bị : avatar + 4 ô; bấm ô để lọc, bấm đồ để mặc. Ấn giữ (chuột phải) vào ô = thông tin.
--   Tab Kỹ năng  : 6 kỹ năng, mỗi kỹ năng 3 THỨC (mở ở cấp kỹ năng 1 / 10 / 20) với tên và mô tả hình ảnh.
--   Tab Giỏ cá / Túi đồ / Bộ sưu tập: lưới ô vuông.
-- API: CharacterController:Toggle(tabId), :OpenStatPopup(stat), :Init(ctx), :Start()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local SkillData = require(Shared.SkillData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Motion = require(UI.Motion)
local Icons = require(UI.Icons)
local ItemIcons = require(UI.ItemIcons)
local ItemInfo = require(UI.ItemInfo)

local CharacterController = {}

local ctx
local window, tabs
local pages = {} -- [tabId] = Frame
local hero = {} -- avatar 3D + ô trang bị
local popup, popupBody
local popupStat -- chỉ số đang mở trong hộp
local gearFilter = "Rod"
local pendingPoints = 0 -- điểm đã gửi cộng nhưng server chưa xác nhận (giữ nút ＋)

local TABS = {
	{ Id = "Stats", Key = "Character.TabStats", Icon = "Character" },
	{ Id = "Gear", Key = "Character.TabGear", Icon = "Armor" },
	{ Id = "Skills", Key = "Character.TabSkills", Icon = "Skill" },
	{ Id = "Bag", Key = "Character.TabBag", Icon = "Fish" },
	{ Id = "Items", Key = "Character.TabItems", Icon = "Bag" },
	{ Id = "Codex", Key = "Character.TabCodex", Icon = "Book" },
}
-- Tên tab cũ (tiếng Việt) vẫn dùng được với Toggle
local LEGACY_TABS = {
	["Chỉ số"] = "Stats",
	["Trang bị"] = "Gear",
	["Kỹ năng"] = "Skills",
	["Giỏ cá"] = "Bag",
	["Túi đồ"] = "Items",
	["Bộ sưu tập"] = "Codex",
}

local SLOT_ICONS = { Rod = "Rod", Hook = "Hook", Armor = "Armor", Charm = "Charm" }
local SKILL_ICONS = { Damage = "Sword", Stun = "Skill", Heal = "Heart", Buff = "STR" }

local function percent(value)
	return string.format("%.1f%%", value * 100)
end

local function state()
	return ctx.StateController.State
end

local function trainingToday(current)
	local training = current.Data.Training or {}
	local used = if training.Day == Formulas.dayIndex(workspace:GetServerTimeNow())
		then training.Used or 0
		else 0
	return used, Formulas.trainingDailyLimit(current.Premium)
end

-- Con số tác dụng chính của chỉ số (ngắn gọn, kèm biểu tượng)
local function statEffect(stat, derived)
	if stat == "STR" then
		return "Sword", Util.formatNumber(derived.ATK)
	elseif stat == "VIT" then
		return "Heart", Util.formatNumber(derived.MaxHP)
	elseif stat == "END" then
		return "END", Util.formatNumber(derived.MaxStamina)
	elseif stat == "INT" then
		return "Mana", Util.formatNumber(derived.MaxMana)
	elseif stat == "LUK" then
		return "LUK", tostring(derived.Luck)
	elseif stat == "CHA" then
		return "Sell", string.format("x%.2f", derived.SellMultiplier)
	end
	return "Info", ""
end

-- Dòng chữ tác dụng đầy đủ (hiện trong hộp chi tiết)
local function statEffectText(stat, derived)
	if stat == "STR" then
		return Locale.T("Character.EffectSTR", Util.formatNumber(derived.ATK))
	elseif stat == "VIT" then
		return Locale.T("Character.EffectVIT", Util.formatNumber(derived.MaxHP))
	elseif stat == "END" then
		return Locale.T("Character.EffectEND", Util.formatNumber(derived.MaxStamina))
	elseif stat == "INT" then
		return Locale.T("Character.EffectINT", Util.formatNumber(derived.MaxMana), derived.ManaRegen)
	elseif stat == "LUK" then
		local fine, perfect = Formulas.craftQualityChances(derived.Luck)
		return Locale.T("Character.EffectLUK", derived.Luck, percent(fine), percent(perfect))
	elseif stat == "CHA" then
		return Locale.T("Character.EffectCHA", derived.SellMultiplier, percent(derived.GutBonusChance))
	end
	return ""
end

local function smallLabel(props)
	props.Font = props.Font or Theme.FontBold
	props.TextSize = props.TextSize or 16
	return UIKit.label(props)
end

local function grid(parent, cellSize, padding)
	local scroll = UIKit.create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Accent,
		Parent = parent,
	})
	UIKit.create("UIGridLayout", {
		CellSize = cellSize,
		CellPadding = UDim2.fromOffset(padding or 10, padding or 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = scroll,
	})
	UIKit.padding(scroll, 6, 6, 14, 6)
	return scroll
end

-- ===== Avatar 3D =====
local function stripClone(character)
	local archivable = character.Archivable
	character.Archivable = true
	local clone = character:Clone()
	character.Archivable = archivable
	if not clone then
		return nil
	end
	for _, descendant in clone:GetDescendants() do
		if
			descendant:IsA("Script")
			or descendant:IsA("LocalScript")
			or descendant:IsA("ModuleScript")
			or descendant:IsA("Sound")
			or descendant:IsA("ParticleEmitter")
			or descendant:IsA("BillboardGui")
			or descendant:IsA("ProximityPrompt")
		then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
		end
	end
	local humanoid = clone:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	return clone
end

local function updateCamera()
	if not hero.Model then
		return
	end
	local pivot = hero.Model:GetPivot()
	local center = pivot.Position + Vector3.new(0, 0.6, 0)
	local rotation = CFrame.Angles(0, math.rad(hero.Yaw), 0) * CFrame.Angles(math.rad(hero.Pitch), 0, 0)
	local offset = (pivot.Rotation * rotation):VectorToWorldSpace(Vector3.new(0, 0, -hero.Distance))
	hero.Camera.CFrame = CFrame.lookAt(center + offset, center)
end

local function refreshAvatar()
	local character = Players.LocalPlayer.Character
	if hero.Model then
		hero.Model:Destroy()
		hero.Model = nil
	end
	if not character then
		return
	end
	local clone = stripClone(character)
	if not clone then
		return
	end
	clone:PivotTo(CFrame.new(0, 0, 0))
	clone.Parent = hero.World
	hero.Model = clone
	updateCamera()
end

local function buildHero(parent)
	local frame = UIKit.card({
		Name = "Hero",
		Size = UDim2.new(0, 330, 1, 0),
		BackgroundColor3 = Theme.PanelDark,
		ClipsDescendants = true,
		Parent = parent,
	})
	UIKit.create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(70, 120, 170), Color3.fromRGB(20, 34, 54)),
		Parent = frame,
	})
	local viewport = UIKit.create("ViewportFrame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.new(1, -120, 1, -60),
		Ambient = Color3.fromRGB(170, 170, 185),
		LightColor = Color3.fromRGB(255, 245, 230),
		LightDirection = Vector3.new(-0.4, -1, -0.6),
		Parent = frame,
	})
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	hero.Viewport = viewport
	hero.World = world
	hero.Camera = camera
	hero.Yaw = 180
	hero.Pitch = -8
	hero.Distance = 11

	-- Kéo để xoay, lăn chuột / chụm 2 ngón để zoom
	local dragging, lastPosition = nil, nil
	viewport.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = input
			lastPosition = input.Position
		end
	end)
	viewport.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			hero.Distance = math.clamp(hero.Distance - input.Position.Z * 1.2, 5, 18)
			updateCamera()
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not dragging or not lastPosition then
			return
		end
		if input == dragging or input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - lastPosition
			lastPosition = input.Position
			hero.Yaw = (hero.Yaw - delta.X * 0.6) % 360
			hero.Pitch = math.clamp(hero.Pitch - delta.Y * 0.3, -40, 25)
			updateCamera()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == dragging or input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = nil
		end
	end)
	UserInputService.TouchPinch:Connect(function(_, scale, _, inputState)
		if window:IsOpen() and inputState == Enum.UserInputState.Change and hero.Frame.Visible then
			hero.Distance = math.clamp(hero.Distance / math.max(scale, 0.01) ^ 0.05, 5, 18)
			updateCamera()
		end
	end)
	-- Tự xoay chậm khi không kéo
	RunService.RenderStepped:Connect(function(dt)
		if hero.Model and not dragging and window:IsOpen() and hero.Frame.Visible then
			hero.Yaw = (hero.Yaw + dt * 12) % 360
			updateCamera()
		end
	end)

	-- 4 ô trang bị: 2 bên trái, 2 bên phải
	hero.Slots = {}
	for index, slot in ItemData.Slots do
		local left = index <= 2
		local row = if left then index - 1 else index - 3
		local holder = UIKit.button({
			Text = "",
			AnchorPoint = Vector2.new(if left then 0 else 1, 0),
			Position = UDim2.new(if left then 0 else 1, if left then 8 else -8, 0, 20 + row * 110),
			Size = UDim2.fromOffset(84, 84),
			BackgroundColor3 = Theme.PanelLight,
			Parent = frame,
		}, function()
			gearFilter = slot
			tabs:Select("Gear")
		end)
		ItemInfo.bind(holder, function()
			local current = state()
			return current and current.Data.Equipped[slot]
		end)
		hero.Slots[slot] = holder
	end

	-- Cấp + tên dưới chân
	hero.Name = UIKit.label({
		Text = Players.LocalPlayer.DisplayName,
		Font = Theme.FontBlack,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -20, 0, 40),
		Parent = frame,
	})
	UIKit.textStroke(hero.Name, 2)
	hero.Frame = frame
	return frame
end

local function refreshSlots(data)
	for slot, holder in hero.Slots do
		for _, child in holder:GetChildren() do
			if child.Name == "ItemTile" or child.Name == "Empty" then
				child:Destroy()
			end
		end
		local itemId = data.Equipped[slot]
		if itemId and ItemData.ById[itemId] then
			local tile = ItemIcons.tile(itemId, {
				Size = UDim2.fromScale(1, 1),
				Parent = holder,
			})
			tile.Active = false
			if slot == "Rod" and data.BrokenRods[itemId] then
				Icons.make("Close", {
					AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.fromScale(1, 1),
					Size = UDim2.fromOffset(30, 30),
					Parent = tile,
				})
			end
		else
			local empty = Icons.make(SLOT_ICONS[slot], {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.6, 0.6),
				Parent = holder,
			})
			empty.Name = "Empty"
			if empty:IsA("TextLabel") then
				empty.TextTransparency = 0.6
			else
				empty.ImageTransparency = 0.6
			end
		end
		holder.BackgroundColor3 = if gearFilter == slot and tabs.Current == "Gear"
			then Theme.Accent
			else Theme.PanelLight
	end
	-- Danh hiệu (màu độ hiếm của bậc) trước tên
	local title = Config.Titles[data.TitleTier or 0]
	hero.Name.RichText = true
	hero.Name.Text = (
		if title
			then string.format(
				'<font color="#%s">[%s]</font> ',
				Rarities[data.TitleTier].Color:ToHex(),
				Locale.N(title)
			)
			else ""
	)
		.. Players.LocalPlayer.DisplayName
		.. "  •  "
		.. Locale.T("Hud.Level", data.Level)
end

-- ===== Hộp: 2 cách tăng chỉ số =====
local function optionCard(order, iconName, title, color)
	local cardFrame = UIKit.card({
		Size = UDim2.new(0.5, -8, 1, 0),
		LayoutOrder = order,
		Parent = popupBody,
	})
	Icons.badge(iconName, {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(60, 60),
		Color = color,
		Parent = cardFrame,
	})
	local label = UIKit.label({
		Text = title,
		Font = Theme.FontBlack,
		TextSize = 20,
		TextWrapped = true,
		Position = UDim2.fromOffset(82, 12),
		Size = UDim2.new(1, -94, 0, 60),
		Parent = cardFrame,
	})
	UIKit.textStroke(label, 1.5)
	return cardFrame
end

local function renderPopup()
	if not popup or not popup:IsOpen() or not popupStat then
		return
	end
	local current = state()
	if not current then
		return
	end
	local data, derived = current.Data, current.Derived
	local stat = popupStat
	local info = Config.StatInfo[stat]
	local entry = Formulas.statBreakdown(data)[stat]
	local training = Config.Training
	local facilityId = training.StatFacility[stat]
	local facility = training.Facilities[facilityId]
	local used, limit = trainingToday(current)
	UIKit.clear(popupBody)
	popup:SetTitle(function()
		return Locale.N(info) .. "  " .. entry.Total
	end)
	popup:SetIcon(stat)
	popup.Effect.Text = statEffectText(stat, derived)
		.. if entry.Title > 0 then "  " .. Locale.T("Character.TitleBonus", entry.Title) else ""

	-- Cách 1: lên cấp (đơn vị)
	local levelCard = optionCard(1, "Star", Locale.T("Character.OptionLevel"), Theme.Accent)
	local points = UIKit.label({
		Text = Locale.T("Character.PointsLeft", data.StatPoints),
		Font = Theme.FontBlack,
		TextSize = 26,
		TextColor3 = if data.StatPoints > 0 then Theme.Good else Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 84),
		Size = UDim2.new(1, 0, 0, 34),
		Parent = levelCard,
	})
	UIKit.textStroke(points, 2)
	local buttons = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -20, 0, 56),
		Parent = levelCard,
	})
	UIKit.list(buttons, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	for index, amount in { 1, 5 } do
		local button = UIKit.button({
			Text = "+" .. amount,
			Font = Theme.FontBlack,
			TextSize = 22,
			Size = UDim2.fromOffset(70, 56),
			BackgroundColor3 = Theme.Good,
			LayoutOrder = index,
			Parent = buttons,
		}, function()
			Net.fireServer("AllocateStat", stat, amount)
		end)
		UIKit.setEnabled(button, data.StatPoints >= amount, Theme.Good)
	end
	local fishButton = UIKit.iconButton("Fish", {
		Size = UDim2.fromOffset(56, 56),
		BackgroundColor3 = Theme.MenuColors.Map,
		LayoutOrder = 3,
		Parent = buttons,
	}, function()
		popup:Close()
		ctx.TeleportController:Go("Fishing")
	end)
	fishButton.Name = "GoFishing"

	-- Cách 2: rèn luyện (phần trăm)
	local maxed = entry.Percent >= training.MaxPercent
	local trainCard = optionCard(2, facilityId, Locale.T("Character.OptionTrain"), Icons.color("Training"))
	local bar = UIKit.bar({
		Position = UDim2.fromOffset(14, 88),
		Size = UDim2.new(1, -28, 0, 24),
		Color = Icons.color("Training"),
		TextSize = 14,
		Parent = trainCard,
	})
	bar:Set(
		entry.Percent / training.MaxPercent,
		"+" .. entry.Percent .. "% / +" .. training.MaxPercent .. "%"
	)
	smallLabel({
		Text = Locale.T("Character.TodayShort", used, limit),
		TextColor3 = if used < limit then Theme.Text else Theme.Warn,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 116),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = trainCard,
	})
	local go = UIKit.button({
		Text = if maxed then Locale.T("Character.TrainMaxed") else "📍 " .. Locale.N(facility),
		Font = Theme.FontBlack,
		TextSize = 18,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -24, 0, 56),
		BackgroundColor3 = Icons.color("Training"),
		Parent = trainCard,
	}, function()
		popup:Close()
		ctx.TeleportController:Go("Training", stat)
	end)
	UIKit.setEnabled(go, not maxed, Icons.color("Training"))
end

function CharacterController:OpenStatPopup(stat)
	if not Config.StatInfo[stat] then
		return
	end
	popupStat = stat
	popup:Open()
	renderPopup()
	popup:Stagger(popupBody)
end

-- ===== Tab Chỉ số =====
-- Nút ＋: bấm = +1, giữ = cộng nhanh (tăng tốc dần)
local function bindPlus(button, stat)
	local holding = nil
	local function available()
		local current = state()
		return current and current.Data.StatPoints - pendingPoints or 0
	end
	local function addOne()
		if available() <= 0 then
			return false
		end
		pendingPoints += 1
		Net.fireServer("AllocateStat", stat, 1)
		Motion.pulse(button, 1.15)
		Motion.sound("Click")
		return true
	end
	button.InputBegan:Connect(function(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		if available() <= 0 then
			CharacterController:OpenStatPopup(stat)
			return
		end
		local token = {}
		holding = token
		addOne()
		task.spawn(function()
			task.wait(0.35)
			local delay = 0.14
			while holding == token do
				if not addOne() then
					break
				end
				task.wait(delay)
				delay = math.max(0.07, delay * 0.85)
			end
		end)
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			holding = nil
		end
	end)
end

local function statsPage(page)
	buildHero(page)
	local right = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(344, 0),
		Size = UDim2.new(1, -344, 1, 0),
		Parent = page,
	})
	-- Đầu trang: điểm chưa cộng + lượt rèn luyện hôm nay
	local top = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 50),
		Parent = right,
	})
	local pointsPill = UIKit.card({
		Size = UDim2.fromOffset(210, 46),
		BackgroundColor3 = Theme.Good,
		Parent = top,
	})
	Icons.make("Plus", {
		Position = UDim2.fromOffset(8, 5),
		Size = UDim2.fromOffset(36, 36),
		Parent = pointsPill,
	})
	local pointsLabel = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 20,
		Position = UDim2.fromOffset(50, 0),
		Size = UDim2.new(1, -56, 1, 0),
		Parent = pointsPill,
	})
	UIKit.textStroke(pointsLabel, 1.5)
	local trainingPill = UIKit.card({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(150, 46),
		Parent = top,
	})
	Icons.make("Training", {
		Position = UDim2.fromOffset(8, 5),
		Size = UDim2.fromOffset(36, 36),
		Parent = trainingPill,
	})
	local trainingLabel = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 20,
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, -58, 1, 0),
		Parent = trainingPill,
	})

	local statGrid = UIKit.create("Frame", {
		Name = "StatGrid",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -58),
		Parent = right,
	})
	UIKit.create("UIGridLayout", {
		CellSize = UDim2.new(0.5, -6, 0.333, -8),
		CellPadding = UDim2.fromOffset(12, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = statGrid,
	})
	local cards = {}
	for index, stat in Config.StatOrder do
		local info = Config.StatInfo[stat]
		local cardButton = UIKit.button({
			Text = "",
			BackgroundColor3 = Theme.PanelLight,
			LayoutOrder = index,
			Parent = statGrid,
		}, function()
			CharacterController:OpenStatPopup(stat)
		end)
		Icons.badge(stat, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			Size = UDim2.fromOffset(62, 62),
			Parent = cardButton,
		})
		UIKit.label({
			TextKey = function()
				return Locale.N(info)
			end,
			Font = Theme.FontBold,
			TextSize = 16,
			TextColor3 = Theme.SubText,
			Position = UDim2.fromOffset(82, 10),
			Size = UDim2.new(1, -150, 0, 20),
			Parent = cardButton,
		})
		local value = UIKit.label({
			Text = "0",
			Font = Theme.FontBlack,
			TextSize = 32,
			Position = UDim2.fromOffset(82, 30),
			Size = UDim2.new(1, -150, 0, 36),
			Parent = cardButton,
		})
		UIKit.textStroke(value, 2)
		local effectIcon = Icons.make("Info", {
			Position = UDim2.fromOffset(82, 70),
			Size = UDim2.fromOffset(22, 22),
			Parent = cardButton,
		})
		local effect = UIKit.label({
			Text = "",
			Font = Theme.FontBold,
			TextSize = 15,
			TextColor3 = Theme.Accent,
			Position = UDim2.fromOffset(108, 70),
			Size = UDim2.new(1, -176, 0, 22),
			Parent = cardButton,
		})
		local plus = UIKit.iconButton("Plus", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(58, 58),
			BackgroundColor3 = Theme.Good,
			Parent = cardButton,
		})
		UIKit.corner(plus, 29)
		bindPlus(plus, stat)
		cards[stat] = { Value = value, Effect = effect, EffectIcon = effectIcon, Plus = plus, Shown = nil }
	end

	return function(current)
		local data, derived = current.Data, current.Derived
		local available = math.max(0, data.StatPoints - pendingPoints)
		pointsLabel.Text = Locale.T("Character.PointsLeft", available)
		pointsPill.BackgroundColor3 = if available > 0 then Theme.Good else Theme.ButtonDisabled
		local used, limit = trainingToday(current)
		trainingLabel.Text = used .. " / " .. limit
		local breakdown = Formulas.statBreakdown(data)
		for stat, entry in cards do
			local total = breakdown[stat].Total
			if entry.Shown and entry.Shown ~= total then
				Motion.countTo(entry.Value, entry.Shown, total)
				Motion.pulse(entry.Value, 1.2)
			else
				entry.Value.Text = tostring(total)
			end
			entry.Shown = total
			local iconName, text = statEffect(stat, derived)
			Icons.apply(entry.EffectIcon, iconName)
			entry.Effect.Text = text
			entry.Plus.BackgroundColor3 = if available > 0 then Theme.Good else Theme.ButtonDisabled
		end
		refreshSlots(data)
	end
end

-- ===== Tab Trang bị =====
local function gearPage(page)
	local heroHolder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 330, 1, 0),
		Parent = page,
	})
	local right = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(344, 0),
		Size = UDim2.new(1, -344, 1, 0),
		Parent = page,
	})
	local filterRow = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 56),
		Parent = right,
	})
	UIKit.list(filterRow, Enum.FillDirection.Horizontal, 8)
	local filterButtons = {}
	for index, slot in ItemData.Slots do
		local button = UIKit.iconButton(SLOT_ICONS[slot], {
			Size = UDim2.fromOffset(56, 56),
			BackgroundColor3 = Theme.PanelLight,
			LayoutOrder = index,
			Parent = filterRow,
		}, function()
			gearFilter = slot
			CharacterController:Refresh()
		end)
		filterButtons[slot] = button
	end
	local shopButton = UIKit.iconButton("Shop", {
		Size = UDim2.fromOffset(56, 56),
		BackgroundColor3 = Theme.MenuColors.Shop,
		LayoutOrder = 10,
		Parent = filterRow,
	}, function()
		ctx.TeleportController:OpenAt("Shop", gearFilter)
	end)
	shopButton.Name = "Shop"
	local listHolder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 66),
		Size = UDim2.new(1, 0, 1, -66),
		Parent = right,
	})
	local itemGrid = grid(listHolder, UDim2.fromOffset(112, 140), 12)

	return function(current)
		-- avatar dùng chung: chuyển khung hero sang trang này
		hero.Frame.Parent = heroHolder
		local data = current.Data
		for slot, button in filterButtons do
			button.BackgroundColor3 = if slot == gearFilter then Theme.Accent else Theme.PanelLight
		end
		UIKit.clear(itemGrid)
		local order = 0
		for _, item in ItemData.ByType[gearFilter] do
			if (data.Inventory[item.Id] or 0) > 0 then
				order += 1
				local equipped = data.Equipped[gearFilter] == item.Id
				local broken = gearFilter == "Rod" and data.BrokenRods[item.Id]
				local cell = UIKit.button({
					Text = "",
					BackgroundColor3 = if equipped then Theme.Good else Theme.PanelLight,
					LayoutOrder = -(item.Tier or 0) * 10 + order,
					Parent = itemGrid,
				}, function()
					if not equipped then
						Net.fireServer("EquipItem", item.Id)
						Motion.pulse(hero.Slots[gearFilter], 1.2)
					end
				end)
				ItemIcons.tile(item.Id, {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 8),
					Size = UDim2.fromOffset(92, 92),
					Equipped = equipped,
					Parent = cell,
				}).Active =
					false
				ItemInfo.bind(cell, item.Id)
				local name = smallLabel({
					Text = Locale.N(item),
					TextScaled = true,
					TextXAlignment = Enum.TextXAlignment.Center,
					TextColor3 = if broken then Theme.Bad else Theme.Text,
					Position = UDim2.fromOffset(4, 104),
					Size = UDim2.new(1, -8, 0, 28),
					Parent = cell,
				})
				UIKit.create("UITextSizeConstraint", { MaxTextSize = 15, Parent = name })
			end
		end
		if order == 0 then
			smallLabel({
				TextKey = "Character.GearEmpty",
				TextColor3 = Theme.SubText,
				Size = UDim2.fromOffset(300, 30),
				Parent = itemGrid,
			})
		end
		refreshSlots(data)
	end
end

-- ===== Tab Kỹ năng: 3 thức mỗi kỹ năng =====
local function skillsPage(page)
	local list = UIKit.scroll({ Size = UDim2.fromScale(1, 1), Spacing = 12, Parent = page })
	return function(current)
		local data, derived = current.Data, current.Derived
		UIKit.clear(list)
		for index, skill in SkillData.List do
			local skillLevel = data.SkillLevels[skill.Id] or 1
			local locked = data.Level < skill.UnlockLevel
			local _, currentForm = SkillData.formFor(skill, skillLevel)
			local row = UIKit.card({
				Size = UDim2.new(1, 0, 0, 176),
				LayoutOrder = index,
				Parent = list,
			})
			-- Cột trái: biểu tượng, tên, cấp, mana, hồi chiêu
			local badge = Icons.badge(SKILL_ICONS[skill.Kind] or "Skill", {
				Position = UDim2.fromOffset(14, 14),
				Size = UDim2.fromOffset(70, 70),
				Parent = row,
			})
			UIKit.label({
				Text = tostring(index),
				Font = Theme.FontBlack,
				TextSize = 16,
				TextColor3 = Theme.Dark,
				TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundTransparency = 0,
				BackgroundColor3 = Theme.Accent,
				Position = UDim2.fromOffset(-4, -4),
				Size = UDim2.fromOffset(24, 24),
				ZIndex = 3,
				Parent = badge,
			})
			local name = UIKit.label({
				Text = Locale.N(skill),
				Font = Theme.FontBlack,
				TextSize = 19,
				-- Tên dài ("Cuồng Nộ Biển Cả") tự thu nhỏ trên một dòng thay vì tràn xuống mô tả
				TextScaled = true,
				Position = UDim2.fromOffset(14, 88),
				Size = UDim2.fromOffset(176, 26),
				Parent = row,
			})
			UIKit.create("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 12, Parent = name })
			UIKit.textStroke(name, 1.5)
			smallLabel({
				Text = if locked
					then "🔒 " .. Locale.T("Hud.Level", skill.UnlockLevel)
					else Locale.T("Character.SkillLevelShort", skillLevel),
				TextColor3 = if locked then Theme.Bad else Theme.Accent,
				Position = UDim2.fromOffset(92, 18),
				Size = UDim2.fromOffset(96, 22),
				Parent = row,
			})
			smallLabel({
				Text = "💧 " .. (skill.ManaCost or 0) .. "  ⏱ " .. string.format(
					"%.1fs",
					Formulas.skillCooldown(skill, derived)
				),
				TextSize = 14,
				TextColor3 = Theme.SubText,
				Position = UDim2.fromOffset(92, 44),
				Size = UDim2.fromOffset(100, 22),
				TextScaled = true,
				Parent = row,
			})
			smallLabel({
				Text = Locale.D(skill),
				Font = Theme.Font,
				TextSize = 14,
				TextColor3 = Theme.SubText,
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
				Position = UDim2.fromOffset(14, 116),
				Size = UDim2.fromOffset(176, 54),
				Parent = row,
			})
			-- 3 thức
			local forms = UIKit.create("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(200, 10),
				Size = UDim2.new(1, -212, 1, -20),
				Parent = row,
			})
			UIKit.create("UIGridLayout", {
				CellSize = UDim2.new(0.333, -8, 1, 0),
				CellPadding = UDim2.fromOffset(10, 0),
				SortOrder = Enum.SortOrder.LayoutOrder,
				Parent = forms,
			})
			for formIndex, form in skill.Forms or {} do
				local unlocked = not locked and skillLevel >= form.UnlockSkillLevel
				local active = unlocked and formIndex == currentForm
				local formCard = UIKit.create("Frame", {
					BackgroundColor3 = if active
						then Theme.PanelLight
						elseif unlocked then Theme.Panel
						else Theme.PanelDark,
					BorderSizePixel = 0,
					LayoutOrder = formIndex,
					Parent = forms,
				})
				UIKit.corner(formCard, 12)
				UIKit.stroke(
					formCard,
					if active then Theme.Accent else Theme.Outline,
					if active then 3 else 2,
					if active then 0 else 0.3
				)
				smallLabel({
					Text = string.rep("★", formIndex),
					Font = Theme.FontBlack,
					TextColor3 = if unlocked then Theme.Accent else Theme.SubText,
					Position = UDim2.fromOffset(10, 6),
					Size = UDim2.fromOffset(60, 20),
					Parent = formCard,
				})
				smallLabel({
					Text = if unlocked
						then (if active then Locale.T("Character.FormActive") else "✔")
						else "🔒 " .. Locale.T("Character.FormUnlock", form.UnlockSkillLevel),
					TextSize = 13,
					TextColor3 = if active then Theme.Accent elseif unlocked then Theme.Good else Theme.Warn,
					TextXAlignment = Enum.TextXAlignment.Right,
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -8, 0, 7),
					Size = UDim2.new(1, -70, 0, 18),
					Parent = formCard,
				})
				local formName = UIKit.label({
					Text = Locale.N(form),
					Font = Theme.FontBlack,
					TextSize = 17,
					TextWrapped = true,
					TextColor3 = if unlocked then Theme.Text else Theme.SubText,
					Position = UDim2.fromOffset(10, 28),
					Size = UDim2.new(1, -20, 0, 42),
					TextYAlignment = Enum.TextYAlignment.Top,
					Parent = formCard,
				})
				UIKit.textStroke(formName, 1.5)
				smallLabel({
					Text = Locale.F(form, "Look"),
					Font = Theme.Font,
					TextSize = 13,
					TextWrapped = true,
					TextColor3 = Theme.SubText,
					TextTransparency = if unlocked then 0 else 0.35,
					TextYAlignment = Enum.TextYAlignment.Top,
					Position = UDim2.fromOffset(10, 72),
					Size = UDim2.new(1, -20, 1, -78),
					Parent = formCard,
				})
			end
		end
		local upgrade = UIKit.button({
			Text = "",
			Size = UDim2.new(1, 0, 0, 60),
			BackgroundColor3 = Theme.MenuColors.Shop,
			LayoutOrder = 100,
			Parent = list,
		}, function()
			ctx.TeleportController:OpenAt("Shop", "Skills")
		end)
		Icons.make("Up", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 16, 0.5, 0),
			Size = UDim2.fromOffset(40, 40),
			Parent = upgrade,
		})
		local upgradeLabel = UIKit.label({
			TextKey = "Character.UpgradeSkills",
			Font = Theme.FontBlack,
			TextSize = 20,
			Position = UDim2.fromOffset(66, 0),
			Size = UDim2.new(1, -80, 1, 0),
			Parent = upgrade,
		})
		UIKit.textStroke(upgradeLabel, 1.5)
	end
end

-- ===== Tab Giỏ cá =====
local function bagPage(page)
	local header =
		UIKit.create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), Parent = page })
	local count = UIKit.card({ Size = UDim2.fromOffset(170, 46), Parent = header })
	Icons.make("Fish", { Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(36, 36), Parent = count })
	local countLabel = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 20,
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, -58, 1, 0),
		Parent = count,
	})
	local actions = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(300, 46),
		Parent = header,
	})
	UIKit.list(actions, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right)
	local sell = UIKit.iconButton("Sell", {
		Size = UDim2.fromOffset(140, 46),
		CaptionKey = "Character.SellShort",
		BackgroundColor3 = Theme.MenuColors.Shop,
		LayoutOrder = 1,
		Parent = actions,
	}, function()
		ctx.TeleportController:OpenAt("Shop", "Sell")
	end)
	sell.Name = "Sell"
	local gut = UIKit.iconButton("Knife", {
		Size = UDim2.fromOffset(140, 46),
		CaptionKey = "Character.GutShort",
		BackgroundColor3 = Theme.MenuColors.Craft,
		LayoutOrder = 2,
		Parent = actions,
	}, function()
		ctx.TeleportController:OpenAt("Craft", "Gut")
	end)
	gut.Name = "Gut"
	for _, button in { sell, gut } do
		local icon = button:FindFirstChild("Icon")
		icon.Position = UDim2.new(0, 24, 0.5, 0)
		icon.Size = UDim2.fromOffset(32, 32)
		local caption = button:FindFirstChild("Caption")
		caption.AnchorPoint = Vector2.new(0, 0.5)
		caption.Position = UDim2.new(0, 46, 0.5, 0)
		caption.Size = UDim2.new(1, -52, 0, 26)
	end
	local holder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -58),
		Parent = page,
	})
	local fishGrid = grid(holder, UDim2.fromOffset(126, 150), 10)
	local empty = UIKit.emptyState(holder, "Fish", "Character.BagEmpty")
	return function(current)
		local data = current.Data
		-- Sức chứa thật (đã tính Game Pass Túi Cá Lớn); thiếu thì dùng Config
		local capacity = current.Derived and current.Derived.FishBagCapacity or Config.FishBagCapacity
		countLabel.Text = #data.FishBag .. " / " .. capacity
		countLabel.TextColor3 = if #data.FishBag >= capacity then Theme.Bad else Theme.Text
		empty.Visible = #data.FishBag == 0
		UIKit.clear(fishGrid)
		local fishes = table.clone(data.FishBag)
		table.sort(fishes, function(a, b)
			if a.Tier ~= b.Tier then
				return a.Tier > b.Tier
			end
			return a.Weight > b.Weight
		end)
		for index, fish in fishes do
			if index > 120 then
				break
			end
			local species = FishData.ById[fish.Species]
			local rarity = Rarities[fish.Tier]
			local value = if species
				then Formulas.fishPrice(species, fish.Weight, current.Derived.SellMultiplier)
				else 0
			local cell = UIKit.create("Frame", {
				BackgroundColor3 = Theme.PanelDark:Lerp(rarity.Color, 0.3),
				BorderSizePixel = 0,
				LayoutOrder = index,
				Parent = fishGrid,
			})
			UIKit.corner(cell, 14)
			UIKit.stroke(cell, rarity.Color, 2.5, 0)
			Icons.make("Fish", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 6),
				Size = UDim2.fromOffset(64, 64),
				Parent = cell,
			})
			smallLabel({
				Text = "Lv." .. fish.Level,
				TextSize = 13,
				TextColor3 = rarity.Color,
				Position = UDim2.fromOffset(8, 4),
				Size = UDim2.fromOffset(60, 16),
				Parent = cell,
			})
			local name = smallLabel({
				Text = if species then Locale.N(species) else "?",
				TextScaled = true,
				TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.fromOffset(4, 72),
				Size = UDim2.new(1, -8, 0, 24),
				Parent = cell,
			})
			UIKit.create("UITextSizeConstraint", { MaxTextSize = 15, Parent = name })
			smallLabel({
				Text = Util.formatWeight(fish.Weight, Locale.Current),
				TextSize = 13,
				TextColor3 = Theme.SubText,
				TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.fromOffset(0, 96),
				Size = UDim2.new(1, 0, 0, 18),
				Parent = cell,
			})
			smallLabel({
				Text = "🪙 " .. Util.formatNumber(value),
				Font = Theme.FontBlack,
				TextSize = 15,
				TextColor3 = Theme.Coin,
				TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.fromOffset(0, 118),
				Size = UDim2.new(1, 0, 0, 22),
				Parent = cell,
			})
		end
	end
end

-- ===== Tab Túi đồ =====
local ITEM_ORDER = { Gathered = 1, Material = 2, GroundBait = 3, Bait = 4, Potion = 5, Junk = 6 }

local function itemsPage(page)
	local header =
		UIKit.create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), Parent = page })
	local attached = UIKit.card({ Size = UDim2.fromOffset(330, 46), Parent = header })
	Icons.make(
		"Hook",
		{ Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(36, 36), Parent = attached }
	)
	local attachedLabel = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 17,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, -58, 1, 0),
		Parent = attached,
	})
	local holder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -58),
		Parent = page,
	})
	local itemGrid = grid(holder, UDim2.fromOffset(104, 128), 10)
	return function(current)
		local data = current.Data
		local bait = ItemData.ById[data.AttachedBait or ""]
		attachedLabel.Text = if bait then Locale.N(bait) else Locale.T("Character.NoBait")
		attachedLabel.TextColor3 = if bait then Theme.Text else Theme.SubText
		UIKit.clear(itemGrid)
		local any = false
		for index, item in ItemData.List do
			local amount = data.Inventory[item.Id] or 0
			local group = ITEM_ORDER[item.Type]
			if amount > 0 and group then
				any = true
				local cell = UIKit.create("Frame", {
					BackgroundTransparency = 1,
					LayoutOrder = group * 10000 + index,
					Parent = itemGrid,
				})
				local tile = ItemIcons.tile(item.Id, {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.fromScale(0.5, 0),
					Size = UDim2.fromOffset(96, 96),
					Count = amount,
					Equipped = data.AttachedBait == item.Id,
					Parent = cell,
				})
				ItemInfo.bind(tile, item.Id)
				local name = smallLabel({
					Text = Locale.N(item),
					TextScaled = true,
					TextXAlignment = Enum.TextXAlignment.Center,
					Position = UDim2.fromOffset(0, 100),
					Size = UDim2.new(1, 0, 0, 24),
					Parent = cell,
				})
				UIKit.create("UITextSizeConstraint", { MaxTextSize = 14, Parent = name })
			end
		end
		if not any then
			smallLabel({
				TextKey = "Character.ItemsEmptyShort",
				TextColor3 = Theme.SubText,
				Size = UDim2.fromOffset(300, 30),
				Parent = itemGrid,
			})
		end
	end
end

-- ===== Tab Bộ sưu tập =====
local function codexPage(page)
	local header =
		UIKit.create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), Parent = page })
	local found = UIKit.card({ Size = UDim2.fromOffset(200, 46), Parent = header })
	Icons.make(
		"Trophy",
		{ Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(36, 36), Parent = found }
	)
	local foundLabel = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 20,
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, -58, 1, 0),
		Parent = found,
	})
	local holder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -58),
		Parent = page,
	})
	local codexGrid = grid(holder, UDim2.fromOffset(126, 132), 10)
	return function(current)
		local codex = current.Data.Codex
		foundLabel.Text = Util.count(codex) .. " / " .. #FishData.List
		UIKit.clear(codexGrid)
		for index, species in FishData.List do
			local rarity = Rarities[species.Tier]
			local best = codex[species.Id]
			local cell = UIKit.create("Frame", {
				BackgroundColor3 = if best then Theme.PanelDark:Lerp(rarity.Color, 0.3) else Theme.PanelDark,
				BorderSizePixel = 0,
				LayoutOrder = index,
				Parent = codexGrid,
			})
			UIKit.corner(cell, 14)
			UIKit.stroke(cell, rarity.Color, 2.5, if best then 0 else 0.6)
			local icon = Icons.make(if best then "Fish" else "Lock", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 8),
				Size = UDim2.fromOffset(60, 60),
				Parent = cell,
			})
			if not best then
				if icon:IsA("TextLabel") then
					icon.TextTransparency = 0.5
				else
					icon.ImageTransparency = 0.5
				end
			end
			local name = smallLabel({
				Text = if best then Locale.N(species) else "???",
				TextScaled = true,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextColor3 = if best then Theme.Text else Theme.SubText,
				Position = UDim2.fromOffset(4, 72),
				Size = UDim2.new(1, -8, 0, 24),
				Parent = cell,
			})
			UIKit.create("UITextSizeConstraint", { MaxTextSize = 15, Parent = name })
			smallLabel({
				Text = if best then "🏆 " .. Util.formatWeight(best, Locale.Current) else Locale.N(rarity),
				TextSize = 13,
				TextColor3 = if best then Theme.Accent else rarity.Color,
				TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.fromOffset(0, 100),
				Size = UDim2.new(1, 0, 0, 22),
				Parent = cell,
			})
		end
	end
end

local BUILDERS = {
	Stats = statsPage,
	Gear = gearPage,
	Skills = skillsPage,
	Bag = bagPage,
	Items = itemsPage,
	Codex = codexPage,
}
local renderers = {}

local function render()
	renderPopup()
	if not window or not window:IsOpen() then
		return
	end
	local current = state()
	if not current then
		return
	end
	local renderer = renderers[tabs.Current]
	if renderer then
		renderer(current)
	end
end

function CharacterController:Refresh()
	render()
end

-- tabId: "Stats" | "Gear" | "Skills" | "Bag" | "Items" | "Codex" (tên tab tiếng Việt cũ cũng được)
function CharacterController:Toggle(tabId)
	tabId = LEGACY_TABS[tabId] or tabId
	if not BUILDERS[tabId] then
		tabId = nil
	end
	if window:IsOpen() and (tabId == nil or tabs.Current == tabId) then
		window:Close()
		return
	end
	local wasOpen = window:IsOpen()
	window:Open()
	if not wasOpen then
		refreshAvatar()
	end
	tabs:Select(tabId or tabs.Current)
end

function CharacterController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Character.WindowTitle", 1040, 640, { Icon = "Character", Plain = true })
	local body = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(180, 0),
		Size = UDim2.new(1, -180, 1, 0),
		Parent = window.Content,
	})
	for id, builder in BUILDERS do
		local page = UIKit.create("Frame", {
			Name = id,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Visible = false,
			Parent = body,
		})
		pages[id] = page
		renderers[id] = builder(page)
	end
	tabs = UIKit.tabs(window.Content, TABS, function(id)
		for pageId, page in pages do
			page.Visible = pageId == id
		end
		-- Avatar dùng chung cho tab Chỉ số và Trang bị
		if id == "Stats" and hero.Frame then
			hero.Frame.Parent = pages.Stats
		end
		render()
		window:Stagger(pages[id])
	end, { Vertical = true, Width = 166 })

	popup = UIKit.window(ctx.Gui, "Character.WindowTitle", 680, 420, { Popup = true, Icon = "STR" })
	popup.Effect = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 18,
		TextColor3 = Theme.Accent,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 30),
		Parent = popup.Content,
	})
	popupBody = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		Parent = popup.Content,
	})
	UIKit.list(popupBody, Enum.FillDirection.Horizontal, 16)
end

function CharacterController:Start()
	ctx.StateController.Changed:Connect(function()
		pendingPoints = 0
		render()
	end)
	Locale.Changed:Connect(render)
	Players.LocalPlayer.CharacterAppearanceLoaded:Connect(function()
		if window:IsOpen() then
			refreshAvatar()
		end
	end)
end

return CharacterController
