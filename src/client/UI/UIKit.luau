-- UIKit: các hàm dựng giao diện bằng code (không cần kéo thả trong Studio).

local Theme = require(script.Parent.Theme)
local Motion = require(script.Parent.Motion)
local Icons = require(script.Parent.Icons)
local Locale = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Locale"))

local UIKit = {}
UIKit.Theme = Theme
UIKit.Motion = Motion

-- props đặc biệt:
--   TextKey  = khóa chuỗi (xem shared/Locale.luau) hoặc hàm trả về chữ -> tự dịch lại khi đổi ngôn ngữ
--   TextArgs = bảng tham số cho TextKey
function UIKit.create(className, props, children)
	local instance = Instance.new(className)
	local parent = nil
	local textKey, textArgs
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		elseif key == "TextKey" then
			textKey = value
		elseif key == "TextArgs" then
			textArgs = value
		else
			instance[key] = value
		end
	end
	if textKey then
		Locale.bind(instance, textKey, table.unpack(textArgs or {}))
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

-- Gradient "nổi" dùng chung: sáng ở trên, có một dải tối ở đáy làm chân nút / thẻ (kiểu 3D hoạt hình).
-- UIGradient nhân với màu nền nên dùng được cho mọi màu nút.
local function liftGradient(lip)
	lip = lip or 0.82
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(lip - 0.02, Color3.fromRGB(232, 236, 244)),
		ColorSequenceKeypoint.new(lip, Color3.fromRGB(176, 184, 204)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(162, 170, 192)),
	})
end
UIKit.liftGradient = liftGradient

-- Bỏ biểu tượng / emoji ở đầu chữ (vd. tiêu đề "👤 Nhân Vật" khi cửa sổ đã có biểu tượng riêng)
function UIKit.stripIcon(text)
	if type(text) ~= "string" then
		return text
	end
	local start = 1
	for position, code in utf8.codes(text) do
		-- emoji, ký hiệu, khoảng trắng, ký tự nối / biến thể; chữ tiếng Việt đều < U+2000
		if code >= 0x2000 or code == 0x20 or code == 0xA0 then
			start = position + #utf8.char(code)
		else
			break
		end
	end
	return string.sub(text, start)
end

local function withDefaults(props, defaults)
	for key, value in defaults do
		if props[key] == nil then
			props[key] = value
		end
	end
	return props
end

-- Bo góc. Gọi lại trên cùng một phần tử thì đổi bán kính của UICorner đã có (Roblox chỉ dùng một UICorner;
-- trước đây nút tròn bị tạo 2 UICorner nên có máy hiện vuông).
function UIKit.corner(parent, radius)
	local existing = parent:FindFirstChildOfClass("UICorner")
	if existing then
		existing.CornerRadius = UDim.new(0, radius or 8)
		return existing
	end
	return UIKit.create("UICorner", { CornerRadius = UDim.new(0, radius or 8), Parent = parent })
end

-- Viền khung. Gọi lại trên cùng phần tử thì đổi viền đã có (Roblox chỉ vẽ một UIStroke viền khung).
function UIKit.stroke(parent, color, thickness, transparency)
	for _, child in parent:GetChildren() do
		if child:IsA("UIStroke") and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Border then
			child.Color = color or Theme.Stroke
			child.Thickness = thickness or 1.5
			child.Transparency = transparency or 0
			return child
		end
	end
	return UIKit.create("UIStroke", {
		Color = color or Theme.Stroke,
		Thickness = thickness or 1.5,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

function UIKit.padding(parent, left, top, right, bottom)
	top = top or left
	right = right or left
	bottom = bottom or top
	return UIKit.create("UIPadding", {
		PaddingLeft = UDim.new(0, left),
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right),
		PaddingBottom = UDim.new(0, bottom),
		Parent = parent,
	})
end

function UIKit.list(parent, direction, spacing, horizontal, vertical)
	return UIKit.create("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, spacing or 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = horizontal or Enum.HorizontalAlignment.Left,
		VerticalAlignment = vertical or Enum.VerticalAlignment.Top,
		Parent = parent,
	})
end

function UIKit.panel(props)
	withDefaults(
		props,
		{ BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, BackgroundTransparency = 0.04 }
	)
	local frame = UIKit.create("Frame", props)
	UIKit.corner(frame, Theme.Radius)
	UIKit.stroke(frame, Theme.Outline, Theme.OutlineThickness, 0.05)
	UIKit.create("UIGradient", {
		Name = "Shade",
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(214, 222, 236)),
		Parent = frame,
	})
	return frame
end

-- Thẻ sáng hơn nền cửa sổ (nhóm nội dung)
function UIKit.card(props)
	withDefaults(props, {
		BackgroundColor3 = Theme.PanelLight,
		BorderSizePixel = 0,
		BackgroundTransparency = 0,
	})
	local frame = UIKit.create("Frame", props)
	UIKit.corner(frame, 14)
	UIKit.stroke(frame, Theme.Outline, 2, 0.25)
	UIKit.create("UIGradient", {
		Name = "Shade",
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(222, 230, 242)),
		Parent = frame,
	})
	return frame
end

-- Viền chữ tối cho chữ nổi trên nền sáng / thế giới 3D
function UIKit.textStroke(label, thickness)
	for _, child in label:GetChildren() do
		if child:IsA("UIStroke") and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
			child.Color = Theme.Outline
			child.Thickness = thickness or 2
			child.Transparency = 0
			return child
		end
	end
	return UIKit.create("UIStroke", {
		Color = Theme.Outline,
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = label,
	})
end

function UIKit.label(props)
	withDefaults(props, {
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextColor3 = Theme.Text,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 20),
	})
	local label = UIKit.create("TextLabel", props)
	-- Viền chữ mảnh mặc định cho chữ sáng: chữ màu (vàng, xanh lá...) vẫn đọc rõ trên nền xanh biển.
	-- Chữ tối (trên huy hiệu vàng, nhãn phím) thì không viền.
	local color = label.TextColor3
	if 0.299 * color.R + 0.587 * color.G + 0.114 * color.B < 0.5 then
		return label
	end
	UIKit.create("UIStroke", {
		Name = "TextOutline",
		Color = Theme.Outline,
		Thickness = 1,
		Transparency = 0.45,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = label,
	})
	return label
end

-- Nút bấm. Đặt attribute "Disabled" = true để chặn bấm (UIKit.setEnabled).
-- Mọi nút có hiệu ứng ấn / nhả / rê chuột (Motion.press), viền đậm và bóng đổ dưới chân.
function UIKit.button(props, onClick)
	withDefaults(props, {
		BackgroundColor3 = Theme.Button,
		BorderSizePixel = 0,
		Font = Theme.FontBold,
		TextColor3 = Theme.Text,
		TextSize = 18,
		AutoButtonColor = false,
		Size = UDim2.fromOffset(140, 44),
	})
	local button = UIKit.create("TextButton", props)
	UIKit.corner(button, Theme.ButtonRadius)
	UIKit.stroke(button, Theme.Outline, 2.5, 0)
	UIKit.create("UIGradient", {
		Name = "Shade",
		Rotation = 90,
		Color = liftGradient(),
		Parent = button,
	})
	local textColor = button.TextColor3
	local lightText = 0.299 * textColor.R + 0.587 * textColor.G + 0.114 * textColor.B >= 0.5
	if button.Text ~= "" or props.TextKey then
		-- Viền chữ đậm cho chữ sáng; chữ tối (trên nút vàng) thì không viền để khỏi nhòe
		if lightText then
			UIKit.create("UIStroke", {
				Color = Theme.Outline,
				Thickness = 2,
				Transparency = 0.15,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
				Parent = button,
			})
		end
		-- Chữ nút không bao giờ tràn: tự thu nhỏ khi chữ dài (vd. "Đang dùng", "Bán tất cả")
		if props.AutomaticSize == nil and not props.TextScaled then
			local maxSize = button.TextSize
			button.TextScaled = true
			button.TextWrapped = true
			UIKit.create("UITextSizeConstraint", { MaxTextSize = maxSize, MinTextSize = 9, Parent = button })
		end
	end
	Motion.press(button)
	if onClick then
		button.Activated:Connect(function()
			if not button:GetAttribute("Disabled") then
				onClick()
			end
		end)
	end
	return button
end

function UIKit.setEnabled(button, enabled, enabledColor)
	button:SetAttribute("Disabled", not enabled)
	button.BackgroundColor3 = if enabled then (enabledColor or Theme.Button) else Theme.ButtonDisabled
	button.TextTransparency = if enabled then 0 else 0.25
	button.AutoButtonColor = false
end

-- Nút vuông lớn có biểu tượng (và chữ ngắn bên dưới nếu có captionKey).
-- Trả về button; button.Icon = nhãn biểu tượng, button.Caption = nhãn chữ.
function UIKit.iconButton(iconName, props, onClick)
	local captionKey = props.CaptionKey
	local caption = props.Caption
	props.CaptionKey = nil
	props.Caption = nil
	withDefaults(props, {
		Text = "",
		Size = UDim2.fromOffset(Theme.MenuButtonSize, Theme.MenuButtonSize),
		BackgroundColor3 = Icons.color(iconName),
	})
	local button = UIKit.button(props, onClick)
	local hasCaption = captionKey ~= nil or caption ~= nil
	local icon = Icons.make(iconName, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = if hasCaption then UDim2.fromScale(0.5, 0.4) else UDim2.fromScale(0.5, 0.5),
		Size = if hasCaption then UDim2.fromScale(0.58, 0.58) else UDim2.fromScale(0.7, 0.7),
		Parent = button,
	})
	button:SetAttribute("Icon", iconName)
	local captionLabel
	if hasCaption then
		captionLabel = UIKit.label({
			Name = "Caption",
			TextKey = captionKey,
			Text = caption or "",
			Font = Theme.FontBlack,
			TextSize = 14,
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			Size = UDim2.new(1, -8, 0.24, 0),
			Parent = button,
		})
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 16, Parent = captionLabel })
		UIKit.textStroke(captionLabel, 1.5)
	end
	return button, icon, captionLabel
end

-- Chấm đỏ có số (thông báo chưa xem) ở góc trên phải. Trả về label; đặt .Text và .Visible.
function UIKit.dot(parent)
	local dot = UIKit.label({
		Name = "Dot",
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.Bad,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(26, 26),
		Visible = false,
		ZIndex = (parent.ZIndex or 1) + 3,
		Parent = parent,
	})
	UIKit.corner(dot, 13)
	UIKit.stroke(dot, Theme.Outline, 2, 0)
	return dot
end

-- Thanh tiến trình có chữ ở giữa. Trả về object có hàm :Set(tỉ lệ, chữ)
function UIKit.bar(props)
	local frame = UIKit.create("Frame", {
		Name = props.Name or "Bar",
		Size = props.Size,
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		BackgroundColor3 = props.Background or Color3.fromRGB(12, 32, 64),
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	})
	UIKit.corner(frame, 8)
	local fill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = props.Color,
		BorderSizePixel = 0,
		Parent = frame,
	})
	UIKit.corner(fill, 8)
	-- Vệt sáng trên thanh đầy (trông bóng, tươi hơn)
	UIKit.create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(245, 245, 245)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 205, 215)),
		}),
		Parent = fill,
	})
	local text = UIKit.label({
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = Theme.FontBold,
		TextSize = props.TextSize or 13,
		TextStrokeTransparency = 0.25,
		ZIndex = 2,
		Text = "",
		Parent = frame,
	})
	local bar = { Frame = frame, Fill = fill, Label = text }
	function bar:Set(fraction, labelText)
		fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
		if labelText then
			text.Text = labelText
		end
	end
	return bar
end

function UIKit.scroll(props)
	local frame = UIKit.create("ScrollingFrame", {
		Name = props.Name or "Scroll",
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position or UDim2.new(),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Accent,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = props.Parent,
	})
	UIKit.list(frame, Enum.FillDirection.Vertical, props.Spacing or 6)
	UIKit.padding(frame, 2, 2, 10, 2)
	return frame
end

function UIKit.clear(container)
	for _, child in container:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") and not child:IsA("UIGridLayout") then
			child:Destroy()
		end
	end
end

-- Trạng thái rỗng: biểu tượng to mờ + một câu ngắn ở giữa vùng (vd. giỏ cá trống).
-- Trả về khung; controller bật / tắt .Visible. text: khóa chuỗi hoặc chữ.
function UIKit.emptyState(parent, iconName, text)
	local frame = UIKit.create("Frame", {
		Name = "EmptyState",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(420, 190),
		Visible = false,
		Parent = parent,
	})
	Icons.badge(iconName, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(104, 104),
		Color = Theme.PanelLight,
		Parent = frame,
	})
	UIKit.label({
		TextKey = text,
		Font = Theme.FontBold,
		TextSize = 20,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, 56),
		Parent = frame,
	})
	return frame
end

-- Một dòng trong danh sách
function UIKit.row(parent, height, order)
	local frame = UIKit.create("Frame", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = Theme.PanelLight,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		LayoutOrder = order or 0,
		Parent = parent,
	})
	UIKit.corner(frame, 12)
	return frame
end

-- Dòng có tiêu đề, mô tả và các nút bên phải.
-- buttons: { { Text, OnClick, Enabled?, Color?, Width? } }
function UIKit.itemRow(list, order, title, titleColor, description, buttons)
	local row = UIKit.row(list, 78, order)
	UIKit.label({
		Text = title,
		Font = Theme.FontBold,
		TextSize = 20,
		TextColor3 = titleColor or Theme.Text,
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -300, 0, 26),
		Parent = row,
	})
	UIKit.label({
		Text = description,
		TextSize = 15,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(14, 36),
		Size = UDim2.new(1, -300, 0, 38),
		Parent = row,
	})
	local holder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(280, 50),
		Parent = row,
	})
	UIKit.list(
		holder,
		Enum.FillDirection.Horizontal,
		6,
		Enum.HorizontalAlignment.Right,
		Enum.VerticalAlignment.Center
	)
	for index, info in buttons or {} do
		local button = UIKit.button({
			Text = info.Text,
			TextSize = 16,
			Size = UDim2.fromOffset(info.Width or 128, 46),
			LayoutOrder = index,
			Parent = holder,
		}, info.OnClick)
		UIKit.setEnabled(button, info.Enabled ~= false, info.Color)
	end
	return row
end

-- Ô chữ thông tin tự giãn chiều cao
function UIKit.infoRow(list, order, text, color)
	local row = UIKit.row(list, 0, order)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundColor3 = Theme.PanelDark
	UIKit.padding(row, 12, 8)
	UIKit.label({
		Text = text,
		TextSize = 17,
		TextWrapped = true,
		TextColor3 = color or Theme.SubText,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		Parent = row,
	})
	return row
end

-- Hàng tab. entries: danh sách { Id = "Stats", Key = "Character.TabStats", Icon = "STR"? } (hoặc chuỗi: vừa là Id vừa là chữ).
-- tabs.Current = Id đang chọn. onSelect(id) được gọi khi đổi tab.
-- options.Vertical = true: cột tab bên trái (rộng options.Width, mặc định 170), mỗi tab có biểu tượng to + chữ ngắn.
function UIKit.tabs(parent, entries, onSelect, options)
	options = options or {}
	local vertical = options.Vertical == true
	local row = UIKit.create("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = if vertical then UDim2.new(0, options.Width or 170, 1, 0) else UDim2.new(1, 0, 0, 46),
		Parent = parent,
	})
	UIKit.list(
		row,
		if vertical then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
		if vertical then 8 else 8
	)
	local buttons = {}
	local function idOf(entry)
		return if type(entry) == "table" then entry.Id else entry
	end
	local tabs = { Current = idOf(entries[1]), Frame = row, Buttons = buttons }
	function tabs:Select(id)
		local changed = self.Current ~= id
		self.Current = id
		for tabId, button in buttons do
			local active = tabId == id
			button.BackgroundColor3 = if active then Theme.Accent else Theme.PanelLight
			button.TextColor3 = if active then Theme.Dark else Theme.Text
			local caption = button:FindFirstChild("Caption")
			if caption then
				caption.TextColor3 = if active then Theme.Dark else Theme.Text
			end
			if active and changed then
				Motion.pulse(button, 1.08)
			end
		end
		if changed then
			Motion.sound("Tab")
		end
		onSelect(id)
	end
	for index, entry in entries do
		local id = idOf(entry)
		local key = if type(entry) == "table" then entry.Key else entry
		local icon = type(entry) == "table" and entry.Icon
		local button
		if vertical then
			button = UIKit.button({
				Text = "",
				Size = UDim2.new(1, 0, 0, options.Height or 62),
				LayoutOrder = index,
				BackgroundColor3 = Theme.PanelLight,
				Parent = row,
			}, function()
				tabs:Select(id)
			end)
			if icon then
				Icons.make(icon, {
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, 10, 0.5, 0),
					Size = UDim2.fromOffset(40, 40),
					Parent = button,
				})
			end
			UIKit.label({
				Name = "Caption",
				TextKey = key,
				Font = Theme.FontBold,
				TextSize = 18,
				TextScaled = true,
				Position = UDim2.fromOffset(if icon then 58 else 12, 0),
				Size = UDim2.new(1, if icon then -64 else -20, 1, 0),
				Parent = button,
			})
			UIKit.create(
				"UITextSizeConstraint",
				{ MaxTextSize = 19, Parent = button:FindFirstChild("Caption") }
			)
		else
			button = UIKit.button({
				TextKey = key,
				TextSize = 17,
				Size = UDim2.fromOffset(0, 42),
				AutomaticSize = Enum.AutomaticSize.X,
				LayoutOrder = index,
				BackgroundColor3 = Theme.PanelLight,
				Parent = row,
			}, function()
				tabs:Select(id)
			end)
			UIKit.padding(button, if icon then 46 else 14, 0, 14, 0)
			if icon then
				Icons.make(icon, {
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, -38, 0.5, 0),
					Size = UDim2.fromOffset(32, 32),
					Parent = button,
				})
			end
		end
		buttons[id] = button
	end
	return tabs
end

-- Cửa sổ giữa màn hình (chỉ mở một cửa sổ tại một thời điểm, popup thì nổi lên trên cửa sổ đang mở).
-- Mọi cửa sổ có nút ✕; bấm ra ngoài cửa sổ (vào lớp nền mờ) cũng đóng — người chơi không bao giờ bị kẹt.
-- Mở: nảy Back-Out ~240 ms, các phần tử con hiện lần lượt; đóng: thu nhỏ + mờ ~150 ms (Motion).
local windows = {}
local resizeHandlers = {} -- gọi lại khi kích thước vùng giao diện đổi (UIKit.scaledRoot)
local backdrops = {} -- [parent] = lớp nền mờ phía sau cửa sổ

local function anyOpen(predicate)
	for _, window in windows do
		if window:IsOpen() and (not predicate or predicate(window)) then
			return true
		end
	end
	return false
end

local BACKDROP_TRANSPARENCY = 0.45

local function refreshBackdrops()
	for parent, backdrop in backdrops do
		local open = false
		for _, window in windows do
			if window.Parent == parent and window:IsOpen() then
				open = true
			end
		end
		if open and not backdrop.Visible then
			backdrop.Visible = true
			backdrop.BackgroundTransparency = 1
			Motion.tween(backdrop, 0.2, { BackgroundTransparency = BACKDROP_TRANSPARENCY })
		elseif not open and backdrop.Visible then
			Motion.tween(backdrop, Motion.CloseTime, { BackgroundTransparency = 1 })
			task.delay(Motion.CloseTime, function()
				if not anyOpen(function(window)
					return window.Parent == parent
				end) then
					backdrop.Visible = false
				end
			end)
		end
	end
end

local function ensureBackdrop(parent)
	if backdrops[parent] then
		return
	end
	local backdrop = UIKit.create("TextButton", {
		Name = "WindowBackdrop",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromRGB(5, 10, 20),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(3, 3),
		Visible = false,
		ZIndex = 4,
		Parent = parent,
	})
	backdrop.Activated:Connect(function()
		-- Bấm ra ngoài: đóng popup trên cùng trước, không có popup thì đóng mọi cửa sổ
		if anyOpen(function(window)
			return window.Popup
		end) then
			for _, window in windows do
				if window.Popup then
					window:Close()
				end
			end
		else
			UIKit.closeAllWindows()
		end
	end)
	backdrops[parent] = backdrop
end

-- title: khóa chuỗi hoặc chữ. options.Popup = true: nổi trên cửa sổ khác, không đóng chúng khi mở.
-- options.Icon = tên biểu tượng ở đầu tiêu đề. options.HeaderColor = màu dải tiêu đề.
-- options.Plain = true: dùng Frame thay vì CanvasGroup.
function UIKit.window(parent, title, width, height, options)
	options = options or {}
	ensureBackdrop(parent)
	local zIndex = if options.Popup then 8 else 5
	-- CanvasGroup để cả cửa sổ mờ dần khi mở / đóng. options.Plain = true: Frame thường (vd. cửa sổ có
	-- ViewportFrame — để chắc chắn avatar 3D hiển thị trên mọi máy), chỉ có hiệu ứng phóng to / thu nhỏ.
	local frame = UIKit.create(if options.Plain then "Frame" else "CanvasGroup", {
		Name = "Window_" .. title,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = Theme.Panel,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = zIndex,
		Parent = parent,
	})
	UIKit.corner(frame, Theme.Radius + 4)
	UIKit.stroke(frame, Theme.Outline, Theme.OutlineThickness + 1, 0)
	if options.Plain then
		-- Frame thường: gradient chỉ tô nền (với CanvasGroup gradient sẽ nhuộm cả nội dung nên không dùng)
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(222, 230, 242)),
			Parent = frame,
		})
	end
	-- Dải tiêu đề gỗ ấm: góc trên bo theo cửa sổ, đáy phẳng, có vệt sáng và gờ tối ở đáy
	local headerColor = options.HeaderColor or Theme.Header
	local headerBand = UIKit.create("Frame", {
		Name = "Header",
		BackgroundColor3 = headerColor,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 60),
		Parent = frame,
	})
	UIKit.corner(headerBand, Theme.Radius + 4)
	local headerFill = UIKit.create("Frame", {
		Name = "HeaderFill",
		BackgroundColor3 = headerColor,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, Theme.Radius + 6),
		Parent = headerBand,
	})
	-- Controller đổi màu dải tiêu đề (vd. theo độ hiếm) thì phần lấp góc đổi theo
	headerBand:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		headerFill.BackgroundColor3 = headerBand.BackgroundColor3
	end)
	UIKit.create("Frame", {
		Name = "HeaderShine",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.86,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.new(1, -20, 0, 16),
		ZIndex = 2,
		Parent = headerBand,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	UIKit.create("Frame", {
		Name = "HeaderEdge",
		BackgroundColor3 = Theme.Outline,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 4),
		ZIndex = 2,
		Parent = headerBand,
	})
	local titleX = 20
	local headerIcon
	if options.Icon then
		headerIcon = Icons.make(options.Icon, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, -1),
			Size = UDim2.fromOffset(46, 46),
			ZIndex = 3,
			Parent = headerBand,
		})
		titleX = 66
	end
	-- Tiêu đề: chữ to có viền, tự thu nhỏ (không cắt "…") khi dài; bỏ emoji ở đầu chuỗi (đã có biểu tượng)
	local header = UIKit.label({
		TextKey = title,
		Font = Theme.FontBlack,
		TextSize = Theme.TitleSize,
		TextScaled = true,
		TextColor3 = Theme.Text,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, titleX, 0.5, -1),
		Size = UDim2.new(1, -titleX - 76, 0, 38),
		ZIndex = 3,
		Parent = headerBand,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = Theme.TitleSize, MinTextSize = 16, Parent = header })
	UIKit.textStroke(header, 3)
	local function cleanTitle()
		local clean = UIKit.stripIcon(header.Text)
		if clean ~= header.Text then
			header.Text = clean
		end
	end
	header:GetPropertyChangedSignal("Text"):Connect(cleanTitle)
	cleanTitle()
	local content = UIKit.create("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(18, 74),
		Size = UDim2.new(1, -36, 1, -90),
		Parent = frame,
	})
	local isOpen = false
	local window = {
		Frame = frame,
		Content = content,
		Title = header,
		HeaderIcon = headerIcon,
		Header = headerBand,
		Parent = parent,
		Popup = options.Popup == true,
		OnOpen = nil,
		OnClose = nil,
	}
	function window:Open()
		for _, other in windows do
			if other ~= self and other:IsOpen() and (not self.Popup or other.Popup) then
				other:Close()
			end
		end
		local wasOpen = isOpen
		isOpen = true
		refreshBackdrops()
		if not wasOpen then
			Motion.windowOpen(frame, content)
		end
		if self.OnOpen then
			self.OnOpen()
		end
	end
	function window:Close()
		if isOpen then
			isOpen = false
			refreshBackdrops()
			Motion.windowClose(frame)
			if self.OnClose then
				self.OnClose()
			end
		end
	end
	-- Đổi tiêu đề (khóa chuỗi hoặc chữ, kèm tham số)
	function window:SetTitle(key, ...)
		Locale.bind(header, key, ...)
	end
	function window:SetIcon(name)
		if headerIcon then
			Icons.apply(headerIcon, name)
		end
	end
	function window:IsOpen()
		return isOpen
	end
	function window:Toggle()
		if isOpen then
			self:Close()
		else
			self:Open()
		end
	end
	-- Cho phần tử con hiện lần lượt lại (sau khi vẽ lại nội dung lúc vừa mở)
	function window:Stagger(container)
		if isOpen then
			Motion.stagger(container or content)
		end
	end
	local closeButton = UIKit.iconButton("Close", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0, 30),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = Theme.Bad,
		ZIndex = 4,
		Parent = frame,
	}, function()
		window:Close()
	end)
	UIKit.corner(closeButton, 23)
	-- Vừa màn hình: cửa sổ lớn hơn vùng hiển thị (điện thoại) thì thu nhỏ cả cửa sổ (Motion dùng FitScale)
	local function refit()
		local logical = UIKit.LogicalSize
		local fit = 1
		if logical then
			local size = frame.Size
			fit = math.min(
				1,
				(logical.X - 24) / math.max(1, size.X.Offset),
				(logical.Y - 20) / math.max(1, size.Y.Offset)
			)
		end
		frame:SetAttribute("FitScale", fit)
		if isOpen then
			Motion.scaleOf(frame).Scale = fit
		end
	end
	table.insert(resizeHandlers, refit)
	frame:GetPropertyChangedSignal("Size"):Connect(refit)
	refit()
	closeButton.Name = "CloseButton"
	closeButton:SetAttribute("Sound", "None")
	window.CloseButton = closeButton
	table.insert(windows, window)
	return window
end

function UIKit.closeAllWindows()
	for _, window in windows do
		window:Close()
	end
end

function UIKit.anyWindowOpen()
	return anyOpen()
end

-- Khung gốc tự co giãn theo kích thước màn hình (điện thoại / máy tính).
-- Thiết kế cho 1280 x 760. Màn hình thấp (điện thoại ngang, cao < 500 điểm) phóng to thêm để chữ đọc được;
-- cửa sổ to hơn vùng còn lại thì tự thu nhỏ (UIKit.window -> FitScale).
-- UIKit.Scale = tỉ lệ hiện tại, UIKit.LogicalSize = kích thước vùng giao diện tính theo đơn vị thiết kế,
-- UIKit.Compact = true khi màn hình thấp (controller dùng để xếp HUD gọn hơn).
UIKit.Scale = 1
UIKit.Compact = false
function UIKit.scaledRoot(screenGui)
	local root = UIKit.create("Frame", {
		Name = "Root",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = screenGui,
	})
	local scale = UIKit.create("UIScale", { Parent = root })
	local camera = workspace.CurrentCamera
	local GuiService = game:GetService("GuiService")
	local function update()
		local viewport = camera.ViewportSize
		local inset = if screenGui.IgnoreGuiInset then 0 else GuiService:GetGuiInset().Y
		local usable = Vector2.new(viewport.X, math.max(1, viewport.Y - inset))
		local value = math.min(viewport.X / 1280, viewport.Y / 760)
		local compact = viewport.Y < 500
		if compact then
			value *= 1.3
		end
		value = math.clamp(value, 0.55, 1.25)
		scale.Scale = value
		root.Size = UDim2.fromScale(1 / value, 1 / value)
		UIKit.Scale = value
		UIKit.Compact = compact
		UIKit.LogicalSize = usable / value
		for _, handler in resizeHandlers do
			task.spawn(handler)
		end
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	update()
	return root
end

-- Gọi handler mỗi khi vùng giao diện đổi kích thước (xoay máy, đổi cửa sổ). Gọi ngay một lần.
function UIKit.onResize(handler)
	table.insert(resizeHandlers, handler)
	task.spawn(handler)
end

-- Định dạng tiền
function UIKit.priceText(currency, amount, formatNumber)
	if currency == "Pearls" then
		return "💎 " .. formatNumber(amount)
	end
	return "🪙 " .. formatNumber(amount)
end

return UIKit
