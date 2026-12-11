-- HudController: giao diện thường trực (to, ít chữ, nhiều biểu tượng).
--   Góc trên trái : thẻ người chơi (ảnh đại diện, cấp, máu, kinh nghiệm, điểm chỉ số chưa cộng)
--   Góc trên phải : xu / ngọc trai + nút nạp Robux, bên dưới là thẻ nhiệm vụ / hướng dẫn
--   Cột phải      : Nhân vật, Giỏ cá, Kho đồ, Chế tạo, Cửa hàng, Nhiệm vụ, Bản đồ
--   Giữa dưới     : khay câu cá (mồi nền, nút thả / thu câu lớn, mồi câu) + gợi ý "chạm vào nước"
--   Giữa màn hình : dòng trạng thái, chữ lớn, thông báo (toast)

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local QuestData = require(Shared.QuestData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Motion = require(UI.Motion)
local Icons = require(UI.Icons)
local ItemIcons = require(UI.ItemIcons)
local ItemInfo = require(UI.ItemInfo)

local HudController = {}

local ctx
local el = {}
local groundBaitExpiresAt = 0
local updateHealth -- cập nhật chữ thanh máu (gán khi nhân vật xuất hiện)
local shown = { Coins = nil, Pearls = nil, Inventory = nil, FishCount = nil }
local stopStatBreathe = nil
local busyToken = 0

-- ===== Thông báo =====
function HudController:Toast(text, kind)
	local color = Theme.NotifyColors[kind or "Info"] or Theme.NotifyColors.Info
	local sound = if kind == "Error" then "Error" elseif kind == "Success" then "Success" else "Pop"
	Motion.toast(el.Toasts, text, color, { Sound = sound })
	local toasts = {}
	for _, child in el.Toasts:GetChildren() do
		if child:IsA("GuiObject") then
			table.insert(toasts, child)
		end
	end
	if #toasts > 4 then
		table.sort(toasts, function(a, b)
			return a.LayoutOrder > b.LayoutOrder
		end)
		toasts[1]:Destroy()
	end
end

-- Dòng trạng thái ở giữa màn hình (giữ nguyên tới khi đổi)
function HudController:SetStatus(text, color)
	local visible = text ~= nil and text ~= ""
	el.Status.Text = text or ""
	el.Status.TextColor3 = color or Theme.Text
	if visible and not el.Status.Visible then
		Motion.fade(el.Status, true)
	elseif not visible then
		el.Status.Visible = false
	end
end

function HudController:ClearStatus()
	self:SetStatus(nil)
end

-- Chữ lớn nhấp nháy giữa màn hình
function HudController:Flash(text, color)
	local label = el.Flash
	label.Text = text
	label.TextColor3 = color or Theme.Accent
	label.TextTransparency = 0
	label.Visible = true
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = 0
	end
	Motion.pulse(label, 1.5)
	local token = os.clock()
	label:SetAttribute("Token", token)
	task.delay(1.6, function()
		if label:GetAttribute("Token") == token then
			Motion.tween(label, 0.4, { TextTransparency = 1 })
			if stroke then
				Motion.tween(stroke, 0.4, { Transparency = 1 })
			end
		end
	end)
end

function HudController:SetFishingBarVisible(visible)
	el.FishingBar.Visible = visible
	el.TapHint.Visible = visible and el.TapHint:GetAttribute("Wanted") == true
	el.SideMenu.Visible = visible
	-- Giao tranh: ẩn luôn hàng xu / ngọc và thẻ nhiệm vụ (bảng máu cá ở giữa trên, chữ hướng dẫn dài)
	el.TopRight.Visible = visible
	if el.QuestCard:GetAttribute("Wanted") ~= false then
		el.QuestCard.Visible = visible
	end
end

function HudController:SetGroundBaitTimer(expiresAt)
	groundBaitExpiresAt = expiresAt
end

-- Huy hiệu đồng hồ "đang chuẩn bị" trong lúc server tự rải mồi nền / gắn mồi / thả câu
function HudController:SetBusy(busy)
	busyToken += 1
	if busy then
		Motion.fade(el.Busy, true)
		local token = busyToken
		task.delay(8, function()
			if busyToken == token then
				self:SetBusy(false)
			end
		end)
	elseif el.Busy.Visible then
		Motion.fade(el.Busy, false)
	end
end

-- Nút trên HUD để chỗ khác (hướng dẫn, hiệu ứng bay) trỏ tới: "Character" | "Bag" | "Items" | "Craft" | "Shop"
-- | "Quest" | "Map" | "Cast" | "GroundBait" | "Bait" | "Coins" | "Pearls"
function HudController:GetButton(name)
	return el.Buttons[name]
end

-- ===== Khay câu cá =====
local function trayItemButton(order, iconName, keyLabel, onClick, onCycle)
	local holder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(96, 110),
		LayoutOrder = order,
		Parent = el.FishingBar,
	})
	local button = UIKit.button({
		Text = "",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(92, 92),
		BackgroundColor3 = Icons.color(iconName),
		Parent = holder,
	}, onClick)
	UIKit.corner(button, 46)
	local image = Icons.make(iconName, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromScale(0.66, 0.66),
		Parent = button,
	})
	local count = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 4),
		Size = UDim2.fromOffset(60, 24),
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.Outline,
		ZIndex = 3,
		Parent = button,
	})
	UIKit.corner(count, 12)
	local keyBadge = UIKit.label({
		Text = keyLabel,
		Font = Theme.FontBlack,
		TextSize = 15,
		TextColor3 = Theme.Dark,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.Accent,
		Position = UDim2.fromOffset(-2, -2),
		Size = UDim2.fromOffset(24, 24),
		ZIndex = 3,
		Visible = UserInputService.KeyboardEnabled,
		Parent = button,
	})
	UIKit.corner(keyBadge, 12)
	local cycle = UIKit.iconButton("Right", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 6, 0, -4),
		Size = UDim2.fromOffset(36, 36),
		BackgroundColor3 = Theme.PanelLight,
		ZIndex = 3,
		Parent = button,
	}, onCycle)
	UIKit.corner(cycle, 18)
	return { Button = button, Image = image, Count = count, Cycle = cycle, ItemId = nil }
end

-- Đổi ảnh của nút mồi theo vật phẩm đang chọn
local function setTrayItem(entry, itemId, fallbackIcon)
	if entry.ItemId == itemId then
		return
	end
	entry.ItemId = itemId
	entry.Image:Destroy()
	if itemId then
		entry.Image = ItemIcons.make(itemId, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.46),
			Size = UDim2.fromScale(0.7, 0.7),
			Parent = entry.Button,
		})
	else
		entry.Image = Icons.make(fallbackIcon, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromScale(0.66, 0.66),
			ImageTransparency = 0.5,
			Parent = entry.Button,
		})
		if entry.Image:IsA("TextLabel") then
			entry.Image.TextTransparency = 0.5
		end
	end
end

function HudController:RefreshFishingBar()
	local data = ctx.StateController:Data()
	if not data then
		return
	end
	local fishing = ctx.FishingController

	local groundBait = fishing:GetSelectedGroundBait()
	setTrayItem(el.GroundBaitButton, groundBait, "GroundBait")
	el.GroundBaitButton.Count.Text = if groundBait
		then "x" .. Util.formatNumber(ctx.StateController:ItemCount(groundBait))
		else "0"
	el.GroundBaitButton.Count.TextColor3 = if groundBait then Theme.Text else Theme.Bad

	local bait = fishing:GetSelectedBait()
	setTrayItem(el.AttachButton, bait, "Bait")
	el.AttachButton.Count.Text = if bait
		then "x" .. Util.formatNumber(ctx.StateController:ItemCount(bait))
		else "0"
	el.AttachButton.Count.TextColor3 = if bait then Theme.Text else Theme.Bad

	local cast = el.CastButton
	local rodId = data.Equipped.Rod
	local waiting = fishing.Phase == "Waiting"
	local idle = fishing.Phase == "Idle"
	Icons.apply(cast.Icon, if waiting then "Up" else "Rod")
	cast.Caption.Text = if waiting then Locale.T("Hud.ReelShort") else Locale.T("Hud.CastShort")
	cast.Button.BackgroundColor3 = if waiting then Theme.Warn else Theme.Good
	local warning = nil
	if not waiting and rodId and data.BrokenRods[rodId] then
		warning = Locale.T("Hud.RodSnapped")
	end
	cast.Warning.Text = warning or ""
	cast.Warning.Visible = warning ~= nil

	-- Gợi ý chạm nước: khi đang rảnh và có thể câu
	local wanted = idle and warning == nil
	el.TapHint:SetAttribute("Wanted", wanted)
	el.TapHint.Visible = wanted and el.FishingBar.Visible
end

-- ===== Cập nhật theo dữ liệu =====
local function flyFromCenter(target, makeIcon, count)
	if not target then
		return
	end
	local camera = workspace.CurrentCamera
	local center = camera.ViewportSize / 2
	Motion.flyTo(center, target, makeIcon, { Count = count })
end

local function inventoryChanged(data)
	local previous = shown.Inventory
	shown.Inventory = table.clone(data.Inventory)
	if not previous then
		return
	end
	local flown = 0
	for itemId, amount in data.Inventory do
		local gained = amount - (previous[itemId] or 0)
		if gained > 0 and flown < 3 and ItemData.ById[itemId] then
			flown += 1
			flyFromCenter(el.Buttons.Items, function()
				return ItemIcons.make(itemId)
			end, math.min(gained, 4))
		end
	end
	local fishCount = #data.FishBag
	if shown.FishCount and fishCount > shown.FishCount then
		flyFromCenter(el.Buttons.Bag, function()
			return Icons.make("Fish")
		end, 1)
	end
	shown.FishCount = fishCount
end

local function currencyChanged(data)
	local function update(key, label)
		local value = data[key] or 0
		local before = shown[key]
		shown[key] = value
		Motion.countTo(label, before, value, Util.formatNumber)
		if before and value > before then
			Motion.pulse(label.Parent, 1.12)
			Motion.sound("Coin")
		end
	end
	update("Coins", el.Coins)
	update("Pearls", el.Pearls)
end

local function refreshPlayerPanel(state)
	local data = state.Data
	el.Level.Text = tostring(data.Level)
	el.XP:Set(
		data.XP / math.max(1, state.XPToNext),
		Locale.T("Hud.XP", Util.formatNumber(data.XP), Util.formatNumber(state.XPToNext))
	)
	local points = data.StatPoints
	el.Points.Visible = points > 0
	el.Points.Text = Locale.T("Hud.PointsShort", points)
	el.CharacterDot.Visible = points > 0
	el.CharacterDot.Text = tostring(points)
	if points > 0 and not stopStatBreathe then
		stopStatBreathe = Motion.breathe(el.Points, 1.1, 1)
	elseif points <= 0 and stopStatBreathe then
		stopStatBreathe()
		stopStatBreathe = nil
	end
end

local function refreshQuestTracker(state)
	local data = state.Data
	local tutorialActive = data.Tutorial and not data.Tutorial.Done
	el.QuestCard:SetAttribute("Wanted", not tutorialActive)
	el.QuestCard.Visible = not tutorialActive and el.FishingBar.Visible
	if tutorialActive then
		return
	end
	local definition = QuestData.getActiveDefinition(data.Quests)
	if not definition then
		el.QuestTitle.Text = Locale.T("Hud.QuestHeader")
		el.QuestText.Text = Locale.T("Hud.QuestNoneShort")
		el.QuestText.TextColor3 = Theme.SubText
		el.QuestBar:Set(0, "")
		return
	end
	local target = QuestData.targetOf(definition.Objective)
	local progress = data.Quests.Active.Progress
	el.QuestTitle.Text = Locale.F(definition, "Title")
	if progress >= target then
		el.QuestText.Text = Locale.T("Hud.QuestDoneShort")
		el.QuestText.TextColor3 = Theme.Good
	else
		el.QuestText.Text = Locale.D(definition)
		el.QuestText.TextColor3 = Theme.Text
	end
	el.QuestBar:Set(
		progress / math.max(1, target),
		Util.formatNumber(math.min(progress, target)) .. " / " .. Util.formatNumber(target)
	)
end

local function bindHumanoid(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	local function update()
		el.HP:Set(
			humanoid.Health / math.max(1, humanoid.MaxHealth),
			math.ceil(humanoid.Health) .. " / " .. math.floor(humanoid.MaxHealth)
		)
	end
	updateHealth = update
	humanoid.HealthChanged:Connect(update)
	humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(update)
	update()
end

-- ===== Dựng giao diện =====
local function iconBar(parent, iconName, color, position, size)
	local holder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = position,
		Size = size,
		Parent = parent,
	})
	local bar = UIKit.bar({
		Position = UDim2.fromOffset(size.Y.Offset * 0.5, 0),
		Size = UDim2.new(1, -size.Y.Offset * 0.5, 1, 0),
		Color = color,
		TextSize = 14,
		Parent = holder,
	})
	UIKit.stroke(bar.Frame, Theme.Outline, 2, 0)
	UIKit.corner(bar.Frame, 10)
	UIKit.corner(bar.Fill, 10)
	UIKit.padding(bar.Label, size.Y.Offset * 0.5, 0, 0, 0)
	Icons.badge(iconName, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -2, 0.5, 0),
		Size = UDim2.fromOffset(size.Y.Offset + 10, size.Y.Offset + 10),
		ZIndex = 3,
		Parent = holder,
	})
	return bar
end

local function buildPlayerCard(root)
	local card = UIKit.panel({
		Name = "PlayerCard",
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(340, 112),
		Parent = root,
	})
	-- Ảnh đại diện tròn (bấm = mở Nhân vật)
	local avatar = UIKit.button({
		Text = "",
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(92, 92),
		BackgroundColor3 = Theme.PanelLight,
		Parent = card,
	}, function()
		ctx.CharacterController:Toggle("Stats")
	end)
	UIKit.corner(avatar, 46)
	local portrait = UIKit.create("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = "",
		Parent = avatar,
	})
	UIKit.corner(portrait, 46)
	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(
				Players.LocalPlayer.UserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size150x150
			)
		end)
		if ok then
			portrait.Image = image
		end
	end)
	local levelBadge = UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.fromOffset(44, 30),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = avatar,
	})
	UIKit.corner(levelBadge, 15)
	UIKit.stroke(levelBadge, Theme.Outline, 2.5, 0)
	el.Level = UIKit.label({
		Text = "1",
		Font = Theme.FontBlack,
		TextSize = 20,
		TextColor3 = Theme.Dark,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = levelBadge,
	})
	el.Avatar = avatar

	local name = UIKit.label({
		Text = Players.LocalPlayer.DisplayName,
		Font = Theme.FontBlack,
		TextSize = 20,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(116, 8),
		Size = UDim2.fromOffset(150, 26),
		Parent = card,
	})
	UIKit.textStroke(name, 1.5)
	el.HP = iconBar(card, "Heart", Theme.HP, UDim2.fromOffset(116, 40), UDim2.fromOffset(212, 26))
	el.XP = iconBar(card, "Star", Theme.XP, UDim2.fromOffset(116, 76), UDim2.fromOffset(212, 22))
	el.XP.Label.TextSize = 12

	-- Điểm chỉ số chưa cộng: nút xanh nhấp nháy
	el.Points = UIKit.button({
		Text = "",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 6),
		Size = UDim2.fromOffset(62, 30),
		TextSize = 16,
		Font = Theme.FontBlack,
		BackgroundColor3 = Theme.Good,
		Visible = false,
		Parent = card,
	}, function()
		ctx.CharacterController:Toggle("Stats")
	end)
	UIKit.textStroke(el.Points, 1.5)
end

local function currencyPill(parent, order, iconName, color, onPlus)
	local pill = UIKit.panel({
		Size = UDim2.fromOffset(190, 52),
		LayoutOrder = order,
		Parent = parent,
	})
	Icons.badge(iconName, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -8, 0.5, 0),
		Size = UDim2.fromOffset(58, 58),
		Parent = pill,
	})
	local label = UIKit.label({
		Text = "0",
		Font = Theme.FontBlack,
		TextSize = 24,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, if onPlus then -100 else -64, 1, 0),
		Parent = pill,
	})
	UIKit.textStroke(label, 2)
	if onPlus then
		local plus = UIKit.iconButton("Plus", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -6, 0.5, 0),
			Size = UDim2.fromOffset(40, 40),
			BackgroundColor3 = Theme.Robux,
			Parent = pill,
		}, onPlus)
		UIKit.corner(plus, 20)
	end
	return label, pill
end

-- Xu / ngọc trai nằm ngay bên phải thẻ người chơi (góc trên phải để trống cho bảng người chơi của Roblox,
-- trên máy tính bảng đó hiện sẵn ở góc phải và từng che mất số xu).
-- Thẻ nhiệm vụ nằm dưới hàng nút nhỏ bên trái, không còn đè lên cột nút bên phải.
local function buildTopRight(root)
	local column = UIKit.create("Frame", {
		Name = "TopRight",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(372, 14 + 112 / 2 - 30),
		Size = UDim2.fromOffset(420, 60),
		Parent = root,
	})
	UIKit.list(
		column,
		Enum.FillDirection.Horizontal,
		22,
		Enum.HorizontalAlignment.Left,
		Enum.VerticalAlignment.Center
	)
	local coinPill, pearlPill
	el.TopRight = column
	el.Coins, coinPill = currencyPill(column, 1, "Coin", Theme.Coin, nil)
	el.Pearls, pearlPill = currencyPill(column, 2, "Pearl", Theme.Pearl, function()
		ctx.ShopController:Open("Robux")
	end)
	el.Buttons.Coins = coinPill
	el.Buttons.Pearls = pearlPill

	-- Thẻ nhiệm vụ (ẩn khi đang làm hướng dẫn — thẻ hướng dẫn của TutorialController thế chỗ)
	local quest = UIKit.button({
		Name = "QuestCard",
		Text = "",
		Position = UDim2.fromOffset(14, 192),
		Size = UDim2.fromOffset(340, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Panel,
		Parent = root,
	}, function()
		ctx.QuestController:Open()
	end)
	UIKit.padding(quest, 10, 10, 12, 10)
	-- Huy hiệu bên trái; cột chữ bên phải (trước đây huy hiệu nằm trong UIListLayout nên bị đẩy lên dòng riêng)
	Icons.badge("Quest", {
		Size = UDim2.fromOffset(46, 46),
		Parent = quest,
	})
	local questBody = UIKit.create("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(56, 0),
		Size = UDim2.new(1, -56, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = quest,
	})
	UIKit.list(questBody, Enum.FillDirection.Vertical, 4)
	el.QuestTitle = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextColor3 = Theme.Accent,
		TextSize = 18,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = 1,
		Parent = questBody,
	})
	el.QuestText = UIKit.label({
		Text = "",
		TextSize = 15,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		LayoutOrder = 2,
		-- Điện thoại: chỉ tên nhiệm vụ + thanh tiến độ (thẻ gọn, không che cần điều khiển)
		Visible = not UIKit.Compact,
		Parent = questBody,
	})
	el.QuestBar = UIKit.bar({
		Size = UDim2.new(1, 0, 0, 18),
		Color = Theme.Progress,
		TextSize = 12,
		LayoutOrder = 3,
		Parent = questBody,
	})
	el.QuestCard = quest
end

local MENU = {
	{ Id = "Character", Icon = "Character", Key = "Hud.MenuHero", Hotkey = "C" },
	{ Id = "Bag", Icon = "Fish", Key = "Hud.MenuFish", Hotkey = "B" },
	{ Id = "Items", Icon = "Bag", Key = "Hud.MenuItems", Hotkey = "I" },
	{ Id = "Craft", Icon = "Craft", Key = "Hud.MenuCraft" },
	{ Id = "Shop", Icon = "Shop", Key = "Hud.MenuShop" },
	{ Id = "Quest", Icon = "Quest", Key = "Hud.MenuQuest" },
	{ Id = "Map", Icon = "Map", Key = "Hud.MenuMap", Hotkey = "M" },
}

local function openMenu(id)
	if id == "Character" then
		ctx.CharacterController:Toggle("Stats")
	elseif id == "Bag" then
		ctx.CharacterController:Toggle("Bag")
	elseif id == "Items" then
		ctx.CharacterController:Toggle("Items")
	elseif id == "Craft" then
		ctx.TeleportController:OpenAt("Craft")
	elseif id == "Shop" then
		ctx.TeleportController:OpenAt("Shop")
	elseif id == "Quest" then
		ctx.TeleportController:OpenAt("Quest")
	elseif id == "Map" then
		ctx.TeleportController:ToggleMap()
	end
end

local function buildSideMenu(root)
	local size = 70
	local column
	if UIKit.Compact then
		-- Điện thoại ngang: 2 cột sát góc trên phải, tránh nút nhảy của Roblox ở góc dưới phải
		local rows = math.ceil(#MENU / 2)
		column = UIKit.create("Frame", {
			Name = "SideMenu",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -14, 0, 14),
			Size = UDim2.fromOffset(size * 2 + 10, rows * (size + 10)),
			Parent = root,
		})
		UIKit.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(size, size),
			CellPadding = UDim2.fromOffset(10, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Parent = column,
		})
	else
		column = UIKit.create("Frame", {
			Name = "SideMenu",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.54, 0),
			Size = UDim2.fromOffset(size, #MENU * (size + 8)),
			Parent = root,
		})
		UIKit.list(column, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Right)
	end
	for index, entry in MENU do
		local button = UIKit.iconButton(entry.Icon, {
			Name = entry.Id,
			CaptionKey = entry.Key,
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = Theme.MenuColors[entry.Id] or Icons.color(entry.Icon),
			LayoutOrder = index,
			Parent = column,
		}, function()
			openMenu(entry.Id)
		end)
		if entry.Hotkey and UserInputService.KeyboardEnabled then
			local key = UIKit.label({
				Text = entry.Hotkey,
				Font = Theme.FontBlack,
				TextSize = 13,
				TextColor3 = Theme.Dark,
				TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundTransparency = 0,
				BackgroundColor3 = Theme.Accent,
				Position = UDim2.fromOffset(-6, -6),
				Size = UDim2.fromOffset(20, 20),
				ZIndex = 3,
				Parent = button,
			})
			UIKit.corner(key, 10)
		end
		el.Buttons[entry.Id] = button
	end
	el.CharacterDot = UIKit.dot(el.Buttons.Character)
	el.SideMenu = column
end

local function buildFishingTray(root)
	el.FishingBar = UIKit.create("Frame", {
		Name = "FishingBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(420, 140),
		Parent = root,
	})
	UIKit.list(
		el.FishingBar,
		Enum.FillDirection.Horizontal,
		18,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Bottom
	)
	el.GroundBaitButton = trayItemButton(1, "GroundBait", "G", function()
		ctx.FishingController:ThrowGroundBait()
	end, function()
		ctx.FishingController:CycleGroundBait()
	end)
	ItemInfo.bind(el.GroundBaitButton.Button, function()
		return el.GroundBaitButton.ItemId
	end)

	-- Nút lớn ở giữa: thả câu / thu câu
	local castHolder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(132, 136),
		LayoutOrder = 2,
		Parent = el.FishingBar,
	})
	local castButton, castIcon, castCaption = UIKit.iconButton("Rod", {
		CaptionKey = "Hud.CastShort",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(128, 128),
		BackgroundColor3 = Theme.Good,
		Parent = castHolder,
	}, function()
		ctx.FishingController:CastOrCancel()
	end)
	UIKit.corner(castButton, 64)
	castCaption.TextSize = 20
	local castKey = UIKit.label({
		Text = "E",
		Font = Theme.FontBlack,
		TextSize = 16,
		TextColor3 = Theme.Dark,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.Accent,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.fromOffset(28, 28),
		ZIndex = 3,
		Visible = UserInputService.KeyboardEnabled,
		Parent = castButton,
	})
	UIKit.corner(castKey, 14)
	local warning = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 15,
		TextColor3 = Theme.Bad,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -6),
		Size = UDim2.fromOffset(260, 22),
		Visible = false,
		Parent = castHolder,
	})
	UIKit.textStroke(warning, 2)
	el.CastButton = { Button = castButton, Icon = castIcon, Caption = castCaption, Warning = warning }

	el.AttachButton = trayItemButton(3, "Bait", "R", function()
		ctx.FishingController:AttachBait()
	end, function()
		ctx.FishingController:CycleBait()
	end)
	ItemInfo.bind(el.AttachButton.Button, function()
		return el.AttachButton.ItemId
	end)

	el.Buttons.Cast = castButton
	el.Buttons.GroundBait = el.GroundBaitButton.Button
	el.Buttons.Bait = el.AttachButton.Button

	-- Gợi ý: chạm / bấm vào nước
	local hint = UIKit.panel({
		Name = "TapHint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -160),
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Parent = root,
	})
	UIKit.padding(hint, 54, 0, 16, 0)
	Icons.make("Hand", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -46, 0.5, 0),
		Size = UDim2.fromOffset(38, 38),
		Parent = hint,
	})
	local hintLabel = UIKit.label({
		TextKey = function()
			return if UserInputService.TouchEnabled and not UserInputService.MouseEnabled
				then Locale.T("Hud.TapWater")
				else Locale.T("Hud.ClickWater")
		end,
		Font = Theme.FontBlack,
		TextSize = 20,
		TextColor3 = Theme.Water,
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = hint,
	})
	UIKit.textStroke(hintLabel, 1.5)
	Motion.breathe(hint, 1.05, 1.6)
	el.TapHint = hint

	-- Đồng hồ "đang chuẩn bị" (tự rải mồi nền, gắn mồi)
	local busy = UIKit.panel({
		Name = "Busy",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -160),
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Header,
		Visible = false,
		ZIndex = 2,
		Parent = root,
	})
	UIKit.padding(busy, 54, 0, 16, 0)
	local clock = Icons.make("Clock", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -46, 0.5, 0),
		Size = UDim2.fromOffset(36, 36),
		ZIndex = 3,
		Parent = busy,
	})
	UIKit.label({
		TextKey = "Hud.Busy",
		Font = Theme.FontBlack,
		TextSize = 20,
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 3,
		Parent = busy,
	})
	el.Busy = busy
	task.spawn(function()
		while clock.Parent do
			if busy.Visible then
				clock.Rotation = (clock.Rotation + 6) % 360
			end
			task.wait(1 / 30)
		end
	end)

	-- Bọt nước còn bao lâu
	local timer = UIKit.panel({
		Name = "GroundBaitTimer",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, -230, 1, -24),
		Size = UDim2.fromOffset(110, 44),
		Visible = false,
		Parent = root,
	})
	Icons.make("Bubbles", {
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.fromOffset(36, 36),
		Parent = timer,
	})
	el.GroundBaitTimer = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 20,
		TextColor3 = Theme.Water,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(42, 0),
		Size = UDim2.new(1, -46, 1, 0),
		Parent = timer,
	})
	el.GroundBaitTimerFrame = timer
end

-- Nút nhỏ dưới thẻ người chơi: ⚙ Cài đặt, 🎁 Quà điểm danh (chấm đỏ khi chưa nhận)
local function buildCornerButtons(root)
	local function corner(id, iconName, x, onClick)
		local button = UIKit.iconButton(iconName, {
			Name = id .. "Button",
			Position = UDim2.fromOffset(x, 134),
			Size = UDim2.fromOffset(44, 44),
			Parent = root,
		}, onClick)
		UIKit.dot(button)
		el.Buttons[id] = button
	end
	corner("Settings", "Settings", 96, function()
		ctx.SettingsController:Toggle()
	end)
	corner("Daily", "Gift", 146, function()
		ctx.DailyController:Open()
	end)
	corner("Market", "Pearl", 196, function()
		ctx.MarketController:Open()
	end)
end

function HudController:Init(context)
	ctx = context
	local root = ctx.Gui
	el.Buttons = {}

	buildPlayerCard(root)
	buildTopRight(root)
	buildSideMenu(root)
	buildCornerButtons(root)
	buildFishingTray(root)

	-- Trạng thái, chữ lớn, thông báo
	el.Status = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, if UIKit.Compact then 0.38 else 0.28),
		Size = UDim2.fromOffset(760, 36),
		-- Câu dài (hướng dẫn giao tranh) xuống dòng thay vì tràn ra hai bên
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Parent = root,
	})
	UIKit.textStroke(el.Status, 2.5)
	el.Flash = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 54,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, if UIKit.Compact then 0.52 else 0.4),
		Size = UDim2.fromOffset(820, 70),
		Visible = false,
		ZIndex = 4,
		Parent = root,
	})
	UIKit.textStroke(el.Flash, 3.5)
	el.Toasts = UIKit.create("Frame", {
		Name = "Toasts",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(600, 240),
		ZIndex = 10,
		Parent = root,
	})
	UIKit.list(el.Toasts, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center)

	Net.onClientEvent("Notify", function(text, kind)
		self:Toast(text, kind)
		if kind == "LevelUp" then
			self:Flash(Locale.T("Hud.LevelUp"), Theme.Accent)
			Motion.sound("LevelUp")
			Motion.pulse(el.Avatar, 1.25)
		end
	end)
end

function HudController:Start()
	ctx.StateController:Observe(function(state)
		refreshPlayerPanel(state)
		refreshQuestTracker(state)
		currencyChanged(state.Data)
		inventoryChanged(state.Data)
		self:RefreshFishingBar()
	end)
	-- Đổi ngôn ngữ: vẽ lại các chữ động
	Locale.Changed:Connect(function()
		local state = ctx.StateController.State
		if state and state.Data then
			refreshPlayerPanel(state)
			refreshQuestTracker(state)
			self:RefreshFishingBar()
		end
		if updateHealth then
			updateHealth()
		end
	end)

	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(bindHumanoid)
	if player.Character then
		task.spawn(bindHumanoid, player.Character)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		for _, entry in MENU do
			if entry.Hotkey and input.KeyCode == Enum.KeyCode[entry.Hotkey] then
				openMenu(entry.Id)
			end
		end
	end)

	task.spawn(function()
		while true do
			local remaining = (groundBaitExpiresAt or 0) - os.clock()
			local visible = remaining > 0 and el.FishingBar.Visible
			if visible ~= el.GroundBaitTimerFrame.Visible then
				if visible then
					Motion.fade(el.GroundBaitTimerFrame, true)
				else
					el.GroundBaitTimerFrame.Visible = false
				end
			end
			if remaining > 0 then
				el.GroundBaitTimer.Text = Locale.T("Hud.Seconds", math.ceil(remaining))
				el.GroundBaitTimer.TextColor3 = if remaining < 10 then Theme.Warn else Theme.Water
			end
			task.wait(0.25)
		end
	end)
end

return HudController
