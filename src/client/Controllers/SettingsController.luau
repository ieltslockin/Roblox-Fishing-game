-- SettingsController: cửa sổ Cài đặt (nút ⚙ trên HUD), lưu theo người chơi qua remote SetSetting / SetLanguage.
--   * Âm lượng nhạc / hiệu ứng: SoundGroup "Music" và "Sfx" trong SoundService (nhạc nền nên gán SoundGroup này),
--     đồng thời nhân âm lượng cho các âm thanh giao diện "UISound_*" của Motion.
--   * Ngôn ngữ: dùng LanguageController (hệ Locale sẵn có).
--   * Giảm hiệu ứng: attribute "ReduceEffects" trên Players.LocalPlayer = cài đặt của game HOẶC
--     GuiService.ReducedMotionEnabled. Các file Visuals đọc: Players.LocalPlayer:GetAttribute("ReduceEffects") == true.
--   * Tắt cutscene kỹ năng: chỉ lưu cờ; attribute "SkipSkillCutscenes" trên LocalPlayer để chỗ khác đọc sau này.
-- Attribute "MusicVolume" / "SfxVolume" (0–1) cũng được đặt trên LocalPlayer.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local RetentionData = require(Shared.RetentionData)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local SettingsController = {}

local ctx
local window
local localPlayer = Players.LocalPlayer
local values = {} -- giá trị đang áp dụng trên máy này
local sliders = {} -- [khóa] = { Set = hàm vẽ lại }
local toggles = {} -- [khóa] = hàm vẽ lại
local dragging = nil

local UI_SOUND_BASE = 0.5 -- âm lượng gốc của Motion.sound

local function group(name)
	local found = SoundService:FindFirstChild(name)
	if not found then
		found = Instance.new("SoundGroup")
		found.Name = name
		found.Parent = SoundService
	end
	return found
end

local function applySounds()
	group("Music").Volume = values.MusicVolume
	group("Sfx").Volume = values.SfxVolume
	for _, child in SoundService:GetChildren() do
		if child:IsA("Sound") and string.sub(child.Name, 1, 8) == "UISound_" then
			child.Volume = UI_SOUND_BASE * values.SfxVolume
		end
	end
end

local function reducedByDevice()
	local ok, value = pcall(function()
		return GuiService.ReducedMotionEnabled
	end)
	return ok and value == true
end

local function applyAll()
	applySounds()
	localPlayer:SetAttribute("MusicVolume", values.MusicVolume)
	localPlayer:SetAttribute("SfxVolume", values.SfxVolume)
	localPlayer:SetAttribute("ReduceEffects", values.ReduceEffects == true or reducedByDevice())
	localPlayer:SetAttribute("SkipSkillCutscenes", values.SkipSkillCutscenes == true)
end

local function setValue(key, value, send)
	values[key] = value
	applyAll()
	if send then
		Net.fireServer("SetSetting", key, value)
	end
end

-- ===== Thành phần giao diện =====
local function rowFrame(order, height)
	return UIKit.create("Frame", {
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, height),
		Parent = window.Content,
	})
end

local function slider(order, key, titleKey)
	local row = rowFrame(order, 60)
	UIKit.label({
		TextKey = titleKey,
		Font = Theme.FontBold,
		TextSize = Theme.BodySize,
		Size = UDim2.new(0.5, 0, 0, 24),
		Parent = row,
	})
	local percent = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = Theme.BodySize,
		TextColor3 = Theme.Accent,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 0, 24),
		Parent = row,
	})
	local track = UIKit.create("Frame", {
		BackgroundColor3 = Theme.PanelDark,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 16),
		Parent = row,
	})
	UIKit.corner(track, 8)
	UIKit.stroke(track, Theme.Outline, 2, 0.2)
	local fill = UIKit.create("Frame", {
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = track,
	})
	UIKit.corner(fill, 8)
	local knob = UIKit.create("Frame", {
		BackgroundColor3 = Theme.Text,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(28, 28),
		ZIndex = 3,
		Parent = track,
	})
	UIKit.corner(knob, 14)
	UIKit.stroke(knob, Theme.Outline, 2.5, 0)
	-- vùng bấm rộng hơn thanh để dễ kéo trên điện thoại
	local hit = UIKit.create("TextButton", {
		Text = "",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-10, 24),
		Size = UDim2.new(1, 20, 0, 40),
		ZIndex = 4,
		Parent = row,
	})
	local function draw(value)
		fill.Size = UDim2.fromScale(value, 1)
		knob.Position = UDim2.fromScale(value, 0.5)
		percent.Text = math.floor(value * 100 + 0.5) .. "%"
	end
	local lastSent = 0
	local function fromInput(position, send)
		local value =
			math.clamp((position.X - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
		value = RetentionData.cleanSetting(key, value) or values[key]
		draw(value)
		local now = os.clock()
		if send or now - lastSent > 0.2 then
			lastSent = now
			setValue(key, value, true)
		else
			setValue(key, value, false)
		end
	end
	hit.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = { Key = key, Move = fromInput }
			fromInput(input.Position, false)
		end
	end)
	sliders[key] = { Draw = draw }
end

local function toggle(order, key, titleKey, descKey)
	local row = rowFrame(order, 72)
	UIKit.label({
		TextKey = titleKey,
		Font = Theme.FontBold,
		TextSize = Theme.BodySize,
		Size = UDim2.new(1, -120, 0, 26),
		Parent = row,
	})
	UIKit.label({
		TextKey = descKey,
		TextSize = Theme.SmallSize,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, -120, 0, 44),
		Parent = row,
	})
	local button = UIKit.button({
		Text = "",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(104, 46),
		Parent = row,
	}, function()
		setValue(key, not values[key], true)
		toggles[key]()
	end)
	toggles[key] = function()
		local on = values[key] == true
		button.BackgroundColor3 = if on then Theme.Good else Theme.ButtonDisabled
		Locale.bind(button, if on then "Retention.On" else "Retention.Off")
	end
end

local function languageRow(order)
	local row = rowFrame(order, 56)
	UIKit.label({
		TextKey = "Retention.Language",
		Font = Theme.FontBold,
		TextSize = Theme.BodySize,
		Size = UDim2.fromScale(0.4, 1),
		Parent = row,
	})
	local holder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromScale(0.6, 1),
		Parent = row,
	})
	UIKit.list(
		holder,
		Enum.FillDirection.Horizontal,
		10,
		Enum.HorizontalAlignment.Right,
		Enum.VerticalAlignment.Center
	)
	local buttons = {}
	local function refresh()
		for lang, button in buttons do
			button.BackgroundColor3 = if lang == Locale.Current then Theme.Good else Theme.PanelLight
		end
	end
	for index, lang in Locale.Languages do
		buttons[lang] = UIKit.button({
			Text = Locale.LanguageNames[lang],
			TextSize = 18,
			Size = UDim2.fromOffset(140, 44),
			LayoutOrder = index,
			Parent = holder,
		}, function()
			ctx.LanguageController:Set(lang)
			refresh()
		end)
	end
	Locale.Changed:Connect(refresh)
	refresh()
end

local function redraw()
	for key, entry in sliders do
		if not dragging or dragging.Key ~= key then
			entry.Draw(values[key])
		end
	end
	for _, draw in toggles do
		draw()
	end
end

local function readState(state)
	local settings = state.Data and state.Data.Settings
	if not settings then
		return
	end
	for key, default in Config.SettingsDefaults do
		local clean = RetentionData.cleanSetting(key, settings[key])
		if dragging and dragging.Key == key then
			continue -- đang kéo: giữ giá trị trên máy
		end
		values[key] = if clean == nil then default else clean
	end
	applyAll()
	redraw()
end

function SettingsController:Open()
	window:Open()
end

function SettingsController:Toggle()
	window:Toggle()
end

function SettingsController:Init(context)
	ctx = context
	for key, default in Config.SettingsDefaults do
		values[key] = default
	end

	window = UIKit.window(ctx.Gui, "Retention.SettingsTitle", 580, 560, { Icon = "Settings" })
	UIKit.list(window.Content, Enum.FillDirection.Vertical, 8)
	slider(1, "MusicVolume", "Retention.Music")
	slider(2, "SfxVolume", "Retention.Sfx")
	languageRow(3)
	toggle(4, "ReduceEffects", "Retention.ReduceEffects", "Retention.ReduceEffectsDesc")
	toggle(5, "SkipSkillCutscenes", "Retention.SkipCutscenes", "Retention.SkipCutscenesDesc")

	-- kéo thanh trượt: theo dõi chuột / ngón tay trên toàn màn hình
	UserInputService.InputChanged:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			dragging.Move(input.Position, false)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			local finished = dragging
			dragging = nil
			finished.Move(input.Position, true) -- gửi giá trị cuối
		end
	end)

	-- Máy đặt "giảm chuyển động" cũng tính là giảm hiệu ứng
	pcall(function()
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(applyAll)
	end)
	-- Âm thanh giao diện tạo sau (Motion.sound tạo khi dùng lần đầu) cũng theo âm lượng
	SoundService.ChildAdded:Connect(function(child)
		if child:IsA("Sound") and string.sub(child.Name, 1, 8) == "UISound_" then
			task.defer(applySounds)
		end
	end)
	applyAll()
end

function SettingsController:Start()
	ctx.StateController:Observe(readState)
end

return SettingsController
