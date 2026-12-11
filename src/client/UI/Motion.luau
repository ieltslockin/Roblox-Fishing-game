-- Motion: hiệu ứng chuyển động của giao diện (kiểu game indie: nảy nhẹ, gọn, không lòe loẹt).
-- Xem docs/UI_MOTION.md.
--
--   Motion.press(button)                 -- ấn: co còn 0.92; nhả: bật lại Back-Out; rê chuột: phóng 1.05
--   Motion.windowOpen(frame, content)    -- mở cửa sổ 200–260 ms Back-Out, phần tử con hiện lần lượt
--   Motion.windowClose(frame, done)      -- đóng 120–180 ms rồi gọi done()
--   Motion.fade(guiObject, visible)      -- hiện / ẩn mờ dần (CanvasGroup hoặc chữ / nền)
--   Motion.countTo(label, from, to, format?, duration?)  -- đếm số chạy
--   Motion.flyTo(fromGui|Vector2, toGui, makeIcon)       -- vật phẩm bay vào túi / xu bay vào ví
--   Motion.shake(guiObject, strength?)   -- lắc (báo lỗi)
--   Motion.pulse(guiObject, scale?)      -- phập phồng một nhịp (báo thay đổi)
--   Motion.toast(container, text, color) -- thông báo trượt xuống rồi mờ đi
--   Motion.sound(name)                   -- âm thanh trong Theme.Sounds (ID trống thì im lặng)
--   Motion.haptic(strength?)             -- rung nhẹ trên điện thoại / tay cầm
--
-- Khi người chơi bật "Giảm chuyển động" (GuiService.ReducedMotionEnabled): chỉ mờ dần, không nảy, không rung.

local GuiService = game:GetService("GuiService")
local HapticService = game:GetService("HapticService")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)

local Motion = {}

Motion.PressScale = 0.92
Motion.HoverScale = 1.05
Motion.OpenTime = 0.24
Motion.CloseTime = 0.15
Motion.StaggerStep = 0.035
Motion.StaggerMax = 10

local SCALE_NAME = "MotionScale"

-- ===== Tiện ích =====
function Motion.reduced()
	local ok, value = pcall(function()
		return GuiService.ReducedMotionEnabled
	end)
	return ok and value == true
end

function Motion.tween(instance, duration, props, style, direction)
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		props
	)
	tween:Play()
	return tween
end

-- UIScale riêng của hiệu ứng (không đụng UIScale khác của nút)
function Motion.scaleOf(guiObject)
	local scale = guiObject:FindFirstChild(SCALE_NAME)
	if not scale then
		scale = Instance.new("UIScale")
		scale.Name = SCALE_NAME
		scale.Parent = guiObject
	end
	return scale
end

-- ===== Âm thanh & rung =====
local soundCache = {}

function Motion.sound(name)
	local id = Theme.Sounds and Theme.Sounds[name]
	if not id or id == "" or id == 0 then
		return
	end
	local sound = soundCache[name]
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "UISound_" .. name
		sound.SoundId = if type(id) == "number" then "rbxassetid://" .. id else id
		sound.Volume = 0.5
		sound.Parent = SoundService
		soundCache[name] = sound
	end
	pcall(function()
		SoundService:PlayLocalSound(sound)
	end)
end

local hapticEffect
function Motion.haptic(strength)
	if Motion.reduced() or not UserInputService.TouchEnabled and not UserInputService.GamepadEnabled then
		return
	end
	strength = strength or 0.35
	-- API mới (HapticEffect) nếu có; không thì motor tay cầm / điện thoại
	local ok = pcall(function()
		if not hapticEffect then
			hapticEffect = Instance.new("HapticEffect")
			hapticEffect.Type = Enum.HapticEffectType.UIClick
			hapticEffect.Parent = SoundService
		end
		hapticEffect:Play()
	end)
	if ok then
		return
	end
	pcall(function()
		local input = Enum.UserInputType.Gamepad1
		if
			HapticService:IsVibrationSupported(input)
			and HapticService:IsMotorSupported(input, Enum.VibrationMotor.Small)
		then
			HapticService:SetMotor(input, Enum.VibrationMotor.Small, strength)
			task.delay(0.06, function()
				HapticService:SetMotor(input, Enum.VibrationMotor.Small, 0)
			end)
		end
	end)
end

-- ===== Nút bấm =====
local function isPointer(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

function Motion.press(button)
	if button:GetAttribute("MotionPress") then
		return
	end
	button:SetAttribute("MotionPress", true)
	local scale = Motion.scaleOf(button)
	local pressed, hovered = false, false
	local function settle()
		if Motion.reduced() then
			scale.Scale = 1
			return
		end
		local target = if hovered then Motion.HoverScale else 1
		Motion.tween(scale, 0.28, { Scale = target }, Enum.EasingStyle.Back)
	end
	button.InputBegan:Connect(function(input)
		if isPointer(input) then
			if button:GetAttribute("Disabled") then
				Motion.shake(button, 4)
				return
			end
			pressed = true
			if not Motion.reduced() then
				Motion.tween(scale, 0.08, { Scale = Motion.PressScale })
			end
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			hovered = true
			if not pressed and not button:GetAttribute("Disabled") then
				settle()
			end
		end
	end)
	button.InputEnded:Connect(function(input)
		if isPointer(input) and pressed then
			pressed = false
			settle()
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			hovered = false
			if not pressed then
				settle()
			end
		end
	end)
	button.Activated:Connect(function()
		if not button:GetAttribute("Disabled") then
			Motion.sound(button:GetAttribute("Sound") or "Click")
			Motion.haptic(0.25)
		end
	end)
end

-- ===== Cửa sổ =====
local tokens = setmetatable({}, { __mode = "k" })

function Motion.stagger(content)
	if not content or Motion.reduced() then
		return
	end
	local children = {}
	for _, child in content:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			table.insert(children, child)
		end
	end
	table.sort(children, function(a, b)
		if a.LayoutOrder ~= b.LayoutOrder then
			return a.LayoutOrder < b.LayoutOrder
		end
		return a.AbsolutePosition.Y + a.AbsolutePosition.X * 0.01
			< b.AbsolutePosition.Y + b.AbsolutePosition.X * 0.01
	end)
	for index, child in children do
		if index > Motion.StaggerMax then
			break
		end
		local scale = Motion.scaleOf(child)
		scale.Scale = 0.6
		task.delay(0.05 + (index - 1) * Motion.StaggerStep, function()
			Motion.tween(scale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
	end
end

function Motion.windowOpen(frame, content)
	local token = {}
	tokens[frame] = token
	frame.Visible = true
	local scale = Motion.scaleOf(frame)
	local isGroup = frame:IsA("CanvasGroup")
	if isGroup then
		frame.GroupTransparency = 1
		Motion.tween(frame, Motion.OpenTime * 0.8, { GroupTransparency = 0 })
	end
	-- FitScale: cửa sổ đã được thu nhỏ cho vừa màn hình nhỏ (UIKit.window)
	local target = frame:GetAttribute("FitScale") or 1
	if Motion.reduced() then
		scale.Scale = target
	else
		scale.Scale = 0.82 * target
		Motion.tween(scale, Motion.OpenTime, { Scale = target }, Enum.EasingStyle.Back)
		Motion.stagger(content)
	end
	Motion.sound("Open")
end

function Motion.windowClose(frame, done)
	local token = {}
	tokens[frame] = token
	local scale = Motion.scaleOf(frame)
	if frame:IsA("CanvasGroup") then
		Motion.tween(
			frame,
			Motion.CloseTime,
			{ GroupTransparency = 1 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
	end
	if not Motion.reduced() then
		Motion.tween(
			scale,
			Motion.CloseTime,
			{ Scale = 0.88 * (frame:GetAttribute("FitScale") or 1) },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
	end
	Motion.sound("Close")
	task.delay(Motion.CloseTime, function()
		if tokens[frame] == token then
			frame.Visible = false
			scale.Scale = frame:GetAttribute("FitScale") or 1
			if done then
				done()
			end
		end
	end)
end

-- Hiện / ẩn mờ dần một phần tử nhỏ (popup, huy hiệu)
function Motion.fade(guiObject, visible, duration)
	duration = duration or 0.18
	local token = {}
	tokens[guiObject] = token
	if guiObject:IsA("CanvasGroup") then
		if visible then
			guiObject.Visible = true
			guiObject.GroupTransparency = 1
		end
		Motion.tween(guiObject, duration, { GroupTransparency = if visible then 0 else 1 })
	elseif visible then
		guiObject.Visible = true
	end
	local scale = Motion.scaleOf(guiObject)
	if not Motion.reduced() then
		if visible then
			scale.Scale = 0.7
			Motion.tween(scale, duration + 0.08, { Scale = 1 }, Enum.EasingStyle.Back)
		else
			Motion.tween(scale, duration, { Scale = 0.8 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end
	end
	if not visible then
		task.delay(duration, function()
			if tokens[guiObject] == token then
				guiObject.Visible = false
				scale.Scale = 1
			end
		end)
	end
end

-- ===== Số chạy =====
function Motion.countTo(label, from, to, format, duration)
	format = format or tostring
	local token = {}
	tokens[label] = token
	if Motion.reduced() or from == to or from == nil then
		label.Text = format(to)
		return
	end
	duration = duration or math.clamp(math.abs(to - from) / 200, 0.25, 0.8)
	local started = os.clock()
	task.spawn(function()
		while tokens[label] == token do
			local alpha = math.min(1, (os.clock() - started) / duration)
			local eased = 1 - (1 - alpha) ^ 3
			label.Text = format(math.floor(from + (to - from) * eased + 0.5))
			if alpha >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
	end)
end

-- ===== Rung lắc, phập phồng =====
function Motion.shake(guiObject, strength)
	if Motion.reduced() then
		return
	end
	strength = strength or 8
	if guiObject:GetAttribute("Shaking") then
		return
	end
	guiObject:SetAttribute("Shaking", true)
	local parent = guiObject.Parent
	local useRotation = parent and parent:FindFirstChildWhichIsA("UIGridStyleLayout") ~= nil
	local origin = guiObject.Position
	local rotation = guiObject.Rotation
	task.spawn(function()
		for step = 1, 6 do
			local sign = if step % 2 == 0 then -1 else 1
			local amount = strength * (1 - (step - 1) / 6) * sign
			if useRotation then
				guiObject.Rotation = rotation + amount * 0.6
			else
				guiObject.Position = origin + UDim2.fromOffset(amount, 0)
			end
			task.wait(0.035)
		end
		guiObject.Rotation = rotation
		if not useRotation then
			guiObject.Position = origin
		end
		guiObject:SetAttribute("Shaking", nil)
	end)
	Motion.haptic(0.5)
end

function Motion.pulse(guiObject, peak)
	if Motion.reduced() then
		return
	end
	local scale = Motion.scaleOf(guiObject)
	scale.Scale = peak or 1.18
	Motion.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- Phập phồng liên tục (nút cần chú ý). Trả về hàm dừng.
function Motion.breathe(guiObject, peak, period)
	local scale = Motion.scaleOf(guiObject)
	if Motion.reduced() then
		return function() end
	end
	local tween = TweenService:Create(
		scale,
		TweenInfo.new((period or 1.2) / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = peak or 1.08 }
	)
	tween:Play()
	return function()
		tween:Cancel()
		scale.Scale = 1
	end
end

-- ===== Bay tới đích =====
-- fromGui: GuiObject hoặc Vector2 (tọa độ màn hình); toGui: GuiObject đích; makeIcon(): trả về GuiObject để bay
local flyLayer
local function layer()
	if flyLayer and flyLayer.Parent then
		return flyLayer
	end
	local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	flyLayer = Instance.new("ScreenGui")
	flyLayer.Name = "MotionLayer"
	flyLayer.ResetOnSpawn = false
	flyLayer.DisplayOrder = 15
	flyLayer.IgnoreGuiInset = true
	flyLayer.Parent = playerGui
	return flyLayer
end

local function centerOf(target)
	if typeof(target) == "Vector2" then
		return target
	end
	local inset = GuiService:GetGuiInset()
	return target.AbsolutePosition + target.AbsoluteSize / 2 + inset
end

function Motion.flyTo(fromGui, toGui, makeIcon, options)
	options = options or {}
	if not toGui or not toGui.Parent then
		return
	end
	local count = math.clamp(options.Count or 1, 1, 8)
	for index = 1, count do
		task.delay((index - 1) * 0.06, function()
			local icon = makeIcon()
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Size = options.Size or UDim2.fromOffset(44, 44)
			icon.ZIndex = 50
			local start = centerOf(fromGui)
			local finish = centerOf(toGui)
			if count > 1 then
				start += Vector2.new(math.random(-24, 24), math.random(-24, 24))
			end
			icon.Position = UDim2.fromOffset(start.X, start.Y)
			icon.Parent = layer()
			if Motion.reduced() then
				task.delay(0.25, function()
					icon:Destroy()
				end)
				return
			end
			local control = (start + finish) / 2 + Vector2.new(math.random(-60, 60), -140)
			local duration = 0.55
			local started = os.clock()
			local scale = Motion.scaleOf(icon)
			while true do
				local alpha = math.min(1, (os.clock() - started) / duration)
				local t = alpha * alpha * (3 - 2 * alpha)
				local point = (1 - t) ^ 2 * start + 2 * (1 - t) * t * control + t * t * finish
				icon.Position = UDim2.fromOffset(point.X, point.Y)
				scale.Scale = 1.2 - 0.6 * t
				if alpha >= 1 then
					break
				end
				RunService.RenderStepped:Wait()
			end
			icon:Destroy()
			Motion.pulse(toGui, 1.2)
			if index == 1 then
				Motion.sound(options.Sound or "Pop")
			end
		end)
	end
end

-- ===== Thông báo =====
-- container: khung có UIListLayout dọc; trả về khung toast
function Motion.toast(container, text, color, options)
	options = options or {}
	local toast = Instance.new("CanvasGroup")
	toast.Name = "Toast"
	toast.Size = UDim2.fromOffset(0, 44)
	toast.AutomaticSize = Enum.AutomaticSize.X
	toast.BackgroundColor3 = color
	toast.BorderSizePixel = 0
	toast.LayoutOrder = -math.floor(os.clock() * 100)
	toast.GroupTransparency = 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = toast
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Outline
	stroke.Thickness = 2.5
	stroke.Transparency = 0.2
	stroke.Parent = toast
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 18)
	padding.PaddingRight = UDim.new(0, 18)
	padding.Parent = toast
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Theme.FontBold
	label.TextSize = 20
	label.TextColor3 = Theme.Text
	label.Text = text
	label.Size = UDim2.fromOffset(0, 44)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.TextStrokeTransparency = 0.6
	label.Parent = toast
	toast.Parent = container
	Motion.tween(toast, 0.18, { GroupTransparency = 0 })
	if not Motion.reduced() then
		local scale = Motion.scaleOf(toast)
		scale.Scale = 0.6
		Motion.tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	Motion.sound(options.Sound or "Pop")
	task.delay(options.Duration or 3.2, function()
		if toast.Parent then
			Motion.tween(toast, 0.3, { GroupTransparency = 1 })
			task.delay(0.3, function()
				toast:Destroy()
			end)
		end
	end)
	return toast
end

return Motion
