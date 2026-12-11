-- HudController: giao diện thường trực — cấp/máu/kinh nghiệm/tiền, nhiệm vụ đang làm,
-- thanh thao tác câu cá (R / G / E), dòng trạng thái và thông báo.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local QuestData = require(Shared.QuestData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local HudController = {}

local ctx
local el = {}
local groundBaitExpiresAt = 0

-- ===== Thông báo =====
function HudController:Toast(text, kind)
	local color = Theme.NotifyColors[kind or "Info"] or Theme.NotifyColors.Info
	local toast = UIKit.create("Frame", {
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = color,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		LayoutOrder = -math.floor(os.clock() * 100),
		Parent = el.Toasts,
	})
	UIKit.corner(toast, 8)
	UIKit.padding(toast, 14, 0)
	UIKit.label({
		Text = text,
		Font = Theme.FontBold,
		TextSize = 16,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = toast,
	})
	local toasts = {}
	for _, child in el.Toasts:GetChildren() do
		if child:IsA("Frame") then
			table.insert(toasts, child)
		end
	end
	if #toasts > 4 then
		table.sort(toasts, function(a, b)
			return a.LayoutOrder > b.LayoutOrder
		end)
		toasts[1]:Destroy()
	end
	task.delay(3.5, function()
		if toast.Parent then
			toast:Destroy()
		end
	end)
end

-- Dòng trạng thái ở giữa màn hình (giữ nguyên tới khi đổi)
function HudController:SetStatus(text, color)
	el.Status.Text = text or ""
	el.Status.TextColor3 = color or Theme.Text
	el.Status.Visible = text ~= nil and text ~= ""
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
	label.TextStrokeTransparency = 0.2
	label.Visible = true
	local scale = label:FindFirstChildOfClass("UIScale")
	scale.Scale = 1.4
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	local token = os.clock()
	label:SetAttribute("Token", token)
	task.delay(1.6, function()
		if label:GetAttribute("Token") == token then
			TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

function HudController:SetFishingBarVisible(visible)
	el.FishingBar.Visible = visible
end

function HudController:SetGroundBaitTimer(expiresAt)
	groundBaitExpiresAt = expiresAt
end

-- ===== Thanh thao tác câu cá =====
local function actionButton(order, key, title, onClick, onCycle)
	local button = UIKit.button({
		Text = "",
		Size = UDim2.fromOffset(190, 78),
		LayoutOrder = order,
		BackgroundColor3 = Theme.Panel,
		Parent = el.FishingBar,
	}, onClick)
	UIKit.stroke(button, Theme.Stroke, 1.5, 0.2)
	local badge = UIKit.label({
		Text = key,
		Font = Theme.FontBold,
		TextSize = 18,
		TextColor3 = Theme.Dark,
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.Accent,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(28, 28),
		Parent = button,
	})
	UIKit.corner(badge, 6)
	local titleLabel = UIKit.label({
		Text = title,
		Font = Theme.FontBold,
		TextSize = 17,
		Position = UDim2.fromOffset(44, 10),
		Size = UDim2.new(1, -84, 0, 24),
		Parent = button,
	})
	local sub = UIKit.label({
		Text = "",
		TextSize = 13,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(10, 42),
		Size = UDim2.new(1, -20, 0, 30),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = button,
	})
	if onCycle then
		UIKit.button({
			Text = "⇄",
			TextSize = 18,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 6),
			Size = UDim2.fromOffset(34, 30),
			BackgroundColor3 = Theme.Button,
			Parent = button,
		}, onCycle)
	end
	return { Button = button, Title = titleLabel, Sub = sub }
end

local function itemLabel(itemId)
	local item = ItemData.ById[itemId]
	if not item then
		return "—"
	end
	return string.format("%s x%d", item.Name, ctx.StateController:ItemCount(itemId))
end

function HudController:RefreshFishingBar()
	local data = ctx.StateController:Data()
	if not data then
		return
	end
	local fishing = ctx.FishingController
	local bait = fishing:GetSelectedBait()
	el.AttachButton.Sub.Text = if bait then itemLabel(bait) else "Hết mồi câu — mua/chế tạo"
	el.AttachButton.Sub.TextColor3 = if bait then Theme.SubText else Theme.Bad

	local groundBait = fishing:GetSelectedGroundBait()
	el.GroundBaitButton.Sub.Text = if groundBait then itemLabel(groundBait) else "Hết mồi nền — chế tạo ở Bàn Chế Tạo"
	el.GroundBaitButton.Sub.TextColor3 = if groundBait then Theme.SubText else Theme.Bad

	local cast = el.CastButton
	local rodId = data.Equipped.Rod
	if fishing.Phase == "Waiting" then
		cast.Title.Text = "Thu câu"
		cast.Sub.Text = "Đang chờ cá cắn..."
		cast.Sub.TextColor3 = Theme.SubText
	elseif rodId and data.BrokenRods[rodId] then
		cast.Title.Text = "Thả câu"
		cast.Sub.Text = "Cần đã GÃY! Sửa ở tiệm"
		cast.Sub.TextColor3 = Theme.Bad
	elseif data.AttachedBait == "" or not ItemData.ById[data.AttachedBait] then
		cast.Title.Text = "Thả câu"
		cast.Sub.Text = "Chưa gắn mồi (nhấn R)"
		cast.Sub.TextColor3 = Theme.Warn
	else
		local bait = ItemData.ById[data.AttachedBait]
		cast.Title.Text = "Thả câu"
		cast.Sub.Text = "Mồi: " .. (bait and bait.Name or "?")
		cast.Sub.TextColor3 = Theme.Good
	end
end

-- ===== Cập nhật theo dữ liệu =====
local function refreshPlayerPanel(state)
	local data = state.Data
	el.Level.Text = "Cấp " .. data.Level
	el.XP:Set(data.XP / math.max(1, state.XPToNext), string.format("KN %s / %s", Util.formatNumber(data.XP), Util.formatNumber(state.XPToNext)))
	el.Coins.Text = "🪙 " .. Util.formatNumber(data.Coins)
	el.Pearls.Text = "💎 " .. Util.formatNumber(data.Pearls)
	el.Points.Text = if data.StatPoints > 0 then string.format("+%d điểm chỉ số!", data.StatPoints) else ""
end

local function refreshQuestTracker(state)
	local data = state.Data
	local definition = QuestData.getActiveDefinition(data.Quests)
	if not definition then
		el.QuestTitle.Text = "Nhiệm vụ"
		el.QuestText.Text = "Đến gặp Bà Năm để nhận nhiệm vụ mới."
		el.QuestText.TextColor3 = Theme.SubText
		return
	end
	local target = QuestData.targetOf(definition.Objective)
	local progress = data.Quests.Active.Progress
	el.QuestTitle.Text = definition.Title
	if progress >= target then
		el.QuestText.Text = "✔ Hoàn thành! Quay lại gặp Bà Năm."
		el.QuestText.TextColor3 = Theme.Good
	else
		el.QuestText.Text = string.format("%s\nTiến độ: %s / %s", definition.Desc, Util.formatNumber(progress), Util.formatNumber(target))
		el.QuestText.TextColor3 = Theme.Text
	end
end

local function bindHumanoid(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	local function update()
		el.HP:Set(humanoid.Health / math.max(1, humanoid.MaxHealth), string.format("Máu %d / %d", math.ceil(humanoid.Health), humanoid.MaxHealth))
	end
	humanoid.HealthChanged:Connect(update)
	humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(update)
	update()
end

function HudController:Init(context)
	ctx = context
	local root = ctx.Gui

	-- Bảng nhân vật (góc trái trên)
	local panel = UIKit.panel({ Name = "PlayerPanel", Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(280, 120), Parent = root })
	el.Level = UIKit.label({ Text = "Cấp 1", Font = Theme.FontBold, TextSize = 24, TextColor3 = Theme.Accent, Position = UDim2.fromOffset(12, 8), Size = UDim2.fromOffset(120, 28), Parent = panel })
	el.Points = UIKit.label({ Text = "", TextSize = 14, Font = Theme.FontBold, TextColor3 = Theme.Good, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromOffset(120, 12), Size = UDim2.fromOffset(148, 22), Parent = panel })
	el.XP = UIKit.bar({ Position = UDim2.fromOffset(12, 40), Size = UDim2.fromOffset(256, 16), Color = Theme.XP, Parent = panel })
	el.HP = UIKit.bar({ Position = UDim2.fromOffset(12, 62), Size = UDim2.fromOffset(256, 20), Color = Theme.HP, TextSize = 14, Parent = panel })
	el.Coins = UIKit.label({ Text = "🪙 0", Font = Theme.FontBold, TextSize = 18, TextColor3 = Theme.Coin, Position = UDim2.fromOffset(12, 88), Size = UDim2.fromOffset(130, 24), Parent = panel })
	el.Pearls = UIKit.label({ Text = "💎 0", Font = Theme.FontBold, TextSize = 18, TextColor3 = Theme.Pearl, Position = UDim2.fromOffset(150, 88), Size = UDim2.fromOffset(120, 24), Parent = panel })

	-- Nút menu
	local menu = UIKit.create("Frame", { Name = "Menu", BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 142), Size = UDim2.fromOffset(170, 140), Parent = root })
	UIKit.list(menu, Enum.FillDirection.Vertical, 8)
	UIKit.button({ Text = "👤 Nhân vật [C]", Size = UDim2.fromOffset(170, 38), LayoutOrder = 1, Parent = menu }, function()
		ctx.CharacterController:Toggle("Chỉ số")
	end)
	UIKit.button({ Text = "🧺 Giỏ cá [B]", Size = UDim2.fromOffset(170, 38), LayoutOrder = 2, Parent = menu }, function()
		ctx.CharacterController:Toggle("Giỏ cá")
	end)
	UIKit.button({ Text = "🎒 Túi đồ [I]", Size = UDim2.fromOffset(170, 38), LayoutOrder = 3, Parent = menu }, function()
		ctx.CharacterController:Toggle("Túi đồ")
	end)

	-- Nhiệm vụ đang làm (góc phải trên)
	local quest = UIKit.panel({ Name = "QuestTracker", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(300, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = root })
	UIKit.padding(quest, 12, 8)
	UIKit.list(quest, Enum.FillDirection.Vertical, 4)
	el.QuestTitle = UIKit.label({ Text = "Nhiệm vụ", Font = Theme.FontBold, TextColor3 = Theme.Accent, TextSize = 17, LayoutOrder = 1, Parent = quest })
	el.QuestText = UIKit.label({ Text = "", TextSize = 14, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.fromScale(1, 0), LayoutOrder = 2, Parent = quest })

	-- Thanh thao tác câu cá (giữa dưới)
	el.FishingBar = UIKit.create("Frame", { Name = "FishingBar", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.fromOffset(600, 80), Parent = root })
	UIKit.list(el.FishingBar, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
	el.GroundBaitButton = actionButton(1, "G", "Rải mồi nền", function()
		ctx.FishingController:ThrowGroundBait()
	end, function()
		ctx.FishingController:CycleGroundBait()
	end)
	el.AttachButton = actionButton(2, "R", "Gắn mồi", function()
		ctx.FishingController:AttachBait()
	end, function()
		ctx.FishingController:CycleBait()
	end)
	el.CastButton = actionButton(3, "E", "Thả câu", function()
		ctx.FishingController:CastOrCancel()
	end)

	el.GroundBaitTimer = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(230, 190, 120),
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -100),
		Size = UDim2.fromOffset(400, 20),
		TextStrokeTransparency = 0.4,
		Parent = root,
	})

	-- Trạng thái, chữ lớn, thông báo
	el.Status = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(700, 34),
		Visible = false,
		Parent = root,
	})
	el.Flash = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 46,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(800, 60),
		Visible = false,
		ZIndex = 4,
		Parent = root,
	})
	UIKit.create("UIScale", { Parent = el.Flash })
	el.Toasts = UIKit.create("Frame", { Name = "Toasts", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(600, 200), Parent = root })
	UIKit.list(el.Toasts, Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center)

	Net.onClientEvent("Notify", function(text, kind)
		self:Toast(text, kind)
		if kind == "LevelUp" then
			self:Flash("LÊN CẤP!", Theme.Accent)
		end
	end)
end

function HudController:Start()
	ctx.StateController:Observe(function(state)
		refreshPlayerPanel(state)
		refreshQuestTracker(state)
		self:RefreshFishingBar()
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
		if input.KeyCode == Enum.KeyCode.C then
			ctx.CharacterController:Toggle("Chỉ số")
		elseif input.KeyCode == Enum.KeyCode.B then
			ctx.CharacterController:Toggle("Giỏ cá")
		elseif input.KeyCode == Enum.KeyCode.I then
			ctx.CharacterController:Toggle("Túi đồ")
		end
	end)

	task.spawn(function()
		while true do
			local remaining = (groundBaitExpiresAt or 0) - os.clock()
			el.GroundBaitTimer.Text = if remaining > 0 then string.format("🫧 Bọt nước còn: %ds — thả câu vào bọt", math.ceil(remaining)) else ""
			task.wait(0.25)
		end
	end)
end

return HudController
