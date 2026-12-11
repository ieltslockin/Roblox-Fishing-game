-- UIKit: các hàm dựng giao diện bằng code (không cần kéo thả trong Studio).

local Theme = require(script.Parent.Theme)
local Locale = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Locale"))

local UIKit = {}
UIKit.Theme = Theme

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

local function withDefaults(props, defaults)
	for key, value in defaults do
		if props[key] == nil then
			props[key] = value
		end
	end
	return props
end

function UIKit.corner(parent, radius)
	return UIKit.create("UICorner", { CornerRadius = UDim.new(0, radius or 8), Parent = parent })
end

function UIKit.stroke(parent, color, thickness, transparency)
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
		{ BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, BackgroundTransparency = 0.08 }
	)
	local frame = UIKit.create("Frame", props)
	UIKit.corner(frame, 10)
	UIKit.stroke(frame, Theme.Stroke, 1.5, 0.35)
	return frame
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
	return UIKit.create("TextLabel", props)
end

-- Nút bấm. Đặt attribute "Disabled" = true để chặn bấm (UIKit.setEnabled).
function UIKit.button(props, onClick)
	withDefaults(props, {
		BackgroundColor3 = Theme.Button,
		BorderSizePixel = 0,
		Font = Theme.FontBold,
		TextColor3 = Theme.Text,
		TextSize = 16,
		AutoButtonColor = true,
		Size = UDim2.fromOffset(120, 34),
	})
	local button = UIKit.create("TextButton", props)
	UIKit.corner(button, 8)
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
	button.AutoButtonColor = enabled
	button.BackgroundColor3 = if enabled then (enabledColor or Theme.Button) else Theme.ButtonDisabled
	button.TextTransparency = if enabled then 0 else 0.35
end

-- Thanh tiến trình có chữ ở giữa. Trả về object có hàm :Set(tỉ lệ, chữ)
function UIKit.bar(props)
	local frame = UIKit.create("Frame", {
		Name = props.Name or "Bar",
		Size = props.Size,
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		BackgroundColor3 = props.Background or Color3.fromRGB(12, 18, 28),
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	})
	UIKit.corner(frame, 6)
	local fill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = props.Color,
		BorderSizePixel = 0,
		Parent = frame,
	})
	UIKit.corner(fill, 6)
	local text = UIKit.label({
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = Theme.FontBold,
		TextSize = props.TextSize or 13,
		TextStrokeTransparency = 0.4,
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
		ScrollBarThickness = 6,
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
	UIKit.corner(frame, 8)
	return frame
end

-- Dòng có tiêu đề, mô tả và các nút bên phải.
-- buttons: { { Text, OnClick, Enabled?, Color?, Width? } }
function UIKit.itemRow(list, order, title, titleColor, description, buttons)
	local row = UIKit.row(list, 66, order)
	UIKit.label({
		Text = title,
		Font = Theme.FontBold,
		TextSize = 17,
		TextColor3 = titleColor or Theme.Text,
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -290, 0, 22),
		Parent = row,
	})
	UIKit.label({
		Text = description,
		TextSize = 13,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(12, 30),
		Size = UDim2.new(1, -290, 0, 32),
		Parent = row,
	})
	local holder = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(270, 40),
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
			TextSize = 14,
			Size = UDim2.fromOffset(info.Width or 128, 36),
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
		TextSize = 14,
		TextWrapped = true,
		TextColor3 = color or Theme.SubText,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		Parent = row,
	})
	return row
end

-- Hàng tab. entries: danh sách { Id = "Stats", Key = "Character.TabStats" } (hoặc chuỗi: vừa là Id vừa là chữ).
-- tabs.Current = Id đang chọn. onSelect(id) được gọi khi đổi tab.
function UIKit.tabs(parent, entries, onSelect)
	local row = UIKit.create(
		"Frame",
		{ Name = "Tabs", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 32), Parent = parent }
	)
	UIKit.list(row, Enum.FillDirection.Horizontal, 6)
	local buttons = {}
	local function idOf(entry)
		return if type(entry) == "table" then entry.Id else entry
	end
	local tabs = { Current = idOf(entries[1]) }
	function tabs:Select(id)
		self.Current = id
		for tabId, button in buttons do
			local active = tabId == id
			button.BackgroundColor3 = if active then Theme.Accent else Theme.Button
			button.TextColor3 = if active then Theme.Dark else Theme.Text
		end
		onSelect(id)
	end
	for index, entry in entries do
		local id = idOf(entry)
		local button = UIKit.button({
			TextKey = if type(entry) == "table" then entry.Key else entry,
			TextSize = 14,
			Size = UDim2.fromOffset(0, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = index,
			Parent = row,
		}, function()
			tabs:Select(id)
		end)
		UIKit.padding(button, 10, 0)
		buttons[id] = button
	end
	return tabs
end

-- Cửa sổ giữa màn hình (chỉ mở một cửa sổ tại một thời điểm, popup thì nổi lên trên cửa sổ đang mở).
-- Mọi cửa sổ có nút ✕; bấm ra ngoài cửa sổ (vào lớp nền mờ) cũng đóng — người chơi không bao giờ bị kẹt.
local windows = {}
local backdrops = {} -- [parent] = lớp nền mờ phía sau cửa sổ

local function anyOpen(predicate)
	for _, window in windows do
		if window:IsOpen() and (not predicate or predicate(window)) then
			return true
		end
	end
	return false
end

local function refreshBackdrops()
	for parent, backdrop in backdrops do
		local open = false
		for _, window in windows do
			if window.Parent == parent and window:IsOpen() then
				open = true
			end
		end
		backdrop.Visible = open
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
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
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
function UIKit.window(parent, title, width, height, options)
	options = options or {}
	ensureBackdrop(parent)
	local frame = UIKit.panel({
		Name = "Window_" .. title,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
		Visible = false,
		ZIndex = if options.Popup then 8 else 5,
		Parent = parent,
	})
	local header = UIKit.label({
		TextKey = title,
		Font = Theme.FontBold,
		TextSize = 22,
		TextColor3 = Theme.Accent,
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -70, 0, 32),
		Parent = frame,
	})
	local content = UIKit.create("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -28, 1, -58),
		Parent = frame,
	})
	local window = {
		Frame = frame,
		Content = content,
		Title = header,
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
		frame.Visible = true
		refreshBackdrops()
		if self.OnOpen then
			self.OnOpen()
		end
	end
	function window:Close()
		if frame.Visible then
			frame.Visible = false
			refreshBackdrops()
			if self.OnClose then
				self.OnClose()
			end
		end
	end
	-- Đổi tiêu đề (khóa chuỗi hoặc chữ, kèm tham số)
	function window:SetTitle(key, ...)
		Locale.bind(header, key, ...)
	end
	function window:IsOpen()
		return frame.Visible
	end
	function window:Toggle()
		if frame.Visible then
			self:Close()
		else
			self:Open()
		end
	end
	UIKit.button({
		Text = "✕",
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(32, 32),
		BackgroundColor3 = Theme.Bad,
		Parent = frame,
	}, function()
		window:Close()
	end)
	table.insert(windows, window)
	return window
end

function UIKit.closeAllWindows()
	for _, window in windows do
		window:Close()
	end
end

-- Khung gốc tự co giãn theo kích thước màn hình (điện thoại / máy tính)
function UIKit.scaledRoot(screenGui)
	local root = UIKit.create("Frame", {
		Name = "Root",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = screenGui,
	})
	local scale = UIKit.create("UIScale", { Parent = root })
	local camera = workspace.CurrentCamera
	local function update()
		local viewport = camera.ViewportSize
		local value = math.clamp(math.min(viewport.X / 1280, viewport.Y / 760), 0.5, 1.25)
		scale.Scale = value
		root.Size = UDim2.fromScale(1 / value, 1 / value)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	update()
	return root
end

-- Định dạng tiền
function UIKit.priceText(currency, amount, formatNumber)
	if currency == "Pearls" then
		return "💎 " .. formatNumber(amount)
	end
	return "🪙 " .. formatNumber(amount)
end

return UIKit
