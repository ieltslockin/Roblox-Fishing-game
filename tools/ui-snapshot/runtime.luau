-- Môi trường Roblox giả lập (chạy bằng Lune) cho công cụ chụp giao diện.
--   * Instance giả: thuộc tính, con, attribute, sự kiện (Signal), GetPropertyChangedSignal...
--     Giá trị mặc định của thuộc tính lấy từ cơ sở dữ liệu phản chiếu của Lune (@lune/roblox).
--   * Dịch vụ giả: Players, TweenService (đặt ngay giá trị cuối), RunService, UserInputService, GuiService...
--   * task.* chạy trên đồng hồ ảo: Runtime.step(giây) chạy các việc đã hẹn + Heartbeat / RenderStepped.
--   * require(ModuleScript) nạp file .luau thật trong src/ (cây thư mục dựng theo default.project.json).
-- Không cần hoàn hảo: chỉ đủ để các controller dựng giao diện và mở cửa sổ.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Runtime = {}
Runtime.Log = {} -- lỗi / cảnh báo gom lại để in cuối
Runtime.Fired = {} -- các lần client gọi server: { Name, Args }

local function log(kind, text)
	table.insert(Runtime.Log, kind .. ": " .. text)
end
Runtime.log = log

-- ===== Kiểu dữ liệu =====
local datatypes = {
	Color3 = roblox.Color3,
	Vector2 = roblox.Vector2,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	ColorSequence = roblox.ColorSequence,
	ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
	NumberSequence = roblox.NumberSequence,
	NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
	NumberRange = roblox.NumberRange,
	Rect = roblox.Rect,
	Font = roblox.Font,
	BrickColor = roblox.BrickColor,
	Ray = roblox.Ray,
	Region3 = roblox.Region3,
	PhysicalProperties = roblox.PhysicalProperties,
}

-- Enum bọc lại: tên lạ (API mới hơn cơ sở dữ liệu của Lune) không làm sập
local fakeEnumItems = {}
local function fakeEnumType(typeName)
	return setmetatable({}, {
		__index = function(_, itemName)
			local key = typeName .. "." .. itemName
			if not fakeEnumItems[key] then
				fakeEnumItems[key] = { Name = itemName, Value = 0, EnumType = typeName, __fakeEnum = key }
			end
			return fakeEnumItems[key]
		end,
	})
end
local enumCache = {}
local Enum = setmetatable({}, {
	__index = function(_, typeName)
		if enumCache[typeName] then
			return enumCache[typeName]
		end
		local ok, real = pcall(function()
			return roblox.Enum[typeName]
		end)
		local wrapped
		if ok and real then
			local fallback = fakeEnumType(typeName)
			wrapped = setmetatable({}, {
				__index = function(_, itemName)
					local okItem, item = pcall(function()
						return real[itemName]
					end)
					if okItem and item then
						return item
					end
					return fallback[itemName]
				end,
			})
			rawset(wrapped, "GetEnumItems", function()
				return real:GetEnumItems()
			end)
		else
			wrapped = fakeEnumType(typeName)
		end
		enumCache[typeName] = wrapped
		return wrapped
	end,
})
Runtime.Enum = Enum

-- TweenInfo không có trong Lune
local TweenInfo = {}
function TweenInfo.new(time, style, direction, repeatCount, reverses, delayTime)
	return {
		Time = time or 1,
		EasingStyle = style,
		EasingDirection = direction,
		RepeatCount = repeatCount or 0,
		Reverses = reverses or false,
		DelayTime = delayTime or 0,
		__tweenInfo = true,
	}
end

-- ===== Lịch task trên đồng hồ ảo =====
local clock = 0
local queue = {} -- { At, Thread, Args }
local seq = 0

function Runtime.now()
	return clock
end

local function report(thread, err)
	log("LỖI", tostring(err) .. "\n" .. debug.traceback(thread))
end

local function resume(thread, ...)
	if coroutine.status(thread) ~= "suspended" then
		return
	end
	local ok, err = coroutine.resume(thread, ...)
	if not ok then
		report(thread, err)
	end
end

local function schedule(at, thread, args)
	seq += 1
	table.insert(queue, { At = at, Thread = thread, Args = args, Seq = seq })
end

local task = {}
function task.spawn(fnOrThread, ...)
	local thread = if type(fnOrThread) == "thread" then fnOrThread else coroutine.create(fnOrThread)
	resume(thread, ...)
	return thread
end
function task.defer(fnOrThread, ...)
	local thread = if type(fnOrThread) == "thread" then fnOrThread else coroutine.create(fnOrThread)
	schedule(clock, thread, table.pack(...))
	return thread
end
function task.delay(seconds, fnOrThread, ...)
	local thread = if type(fnOrThread) == "thread" then fnOrThread else coroutine.create(fnOrThread)
	schedule(clock + (seconds or 0), thread, table.pack(...))
	return thread
end
function task.wait(seconds)
	seconds = math.max(seconds or 0, 1 / 30)
	local thread = coroutine.running()
	schedule(clock + seconds, thread, table.pack(seconds))
	return coroutine.yield()
end
function task.cancel(thread)
	for index = #queue, 1, -1 do
		if queue[index].Thread == thread then
			table.remove(queue, index)
		end
	end
	pcall(coroutine.close, thread)
end
function task.synchronize() end
function task.desynchronize() end
Runtime.task = task

-- ===== Signal (RBXScriptSignal giả) =====
local Signal = {}
Signal.__index = Signal
function Signal.new()
	return setmetatable({ _handlers = {}, _waiting = {} }, Signal)
end
function Signal:Connect(handler)
	local entry = { Fn = handler, Connected = true }
	table.insert(self._handlers, entry)
	local handlers = self._handlers
	local connection = { Connected = true }
	function connection.Disconnect()
		entry.Connected = false
		connection.Connected = false
		local index = table.find(handlers, entry)
		if index then
			table.remove(handlers, index)
		end
	end
	return connection
end
Signal.ConnectParallel = Signal.Connect
function Signal:Once(handler)
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		handler(...)
	end)
	return connection
end
function Signal:Wait()
	local thread = coroutine.running()
	table.insert(self._waiting, thread)
	return coroutine.yield()
end
function Signal:Fire(...)
	for _, entry in table.clone(self._handlers) do
		if entry.Connected then
			task.spawn(entry.Fn, ...)
		end
	end
	local waiting = self._waiting
	self._waiting = {}
	for _, thread in waiting do
		resume(thread, ...)
	end
end
Runtime.Signal = Signal

-- ===== Instance giả =====
local state = setmetatable({}, { __mode = "k" }) -- [proxy] = trạng thái bên trong
Runtime.State = state
local NIL = {}

-- Cây kế thừa lớp (đủ cho IsA)
local SUPER = {
	Frame = "GuiObject",
	ScrollingFrame = "GuiObject",
	CanvasGroup = "GuiObject",
	TextLabel = "GuiObject",
	TextButton = "GuiButton",
	TextBox = "GuiObject",
	ImageLabel = "GuiObject",
	ImageButton = "GuiButton",
	ViewportFrame = "GuiObject",
	VideoFrame = "GuiObject",
	GuiButton = "GuiObject",
	GuiObject = "GuiBase2d",
	ScreenGui = "LayerCollector",
	BillboardGui = "LayerCollector",
	SurfaceGui = "LayerCollector",
	LayerCollector = "GuiBase2d",
	GuiBase2d = "Instance",
	UIListLayout = "UIGridStyleLayout",
	UIGridLayout = "UIGridStyleLayout",
	UIPageLayout = "UIGridStyleLayout",
	UITableLayout = "UIGridStyleLayout",
	UIGridStyleLayout = "UILayout",
	UILayout = "UIComponent",
	UICorner = "UIComponent",
	UIStroke = "UIComponent",
	UIGradient = "UIComponent",
	UIPadding = "UIComponent",
	UIScale = "UIComponent",
	UIAspectRatioConstraint = "UIConstraint",
	UISizeConstraint = "UIConstraint",
	UITextSizeConstraint = "UIConstraint",
	UIConstraint = "UIComponent",
	UIFlexItem = "UIComponent",
	UIComponent = "Instance",
	Part = "BasePart",
	WedgePart = "BasePart",
	MeshPart = "BasePart",
	BasePart = "PVInstance",
	Model = "PVInstance",
	PVInstance = "Instance",
	ModuleScript = "LuaSourceContainer",
	LocalScript = "LuaSourceContainer",
	Script = "LuaSourceContainer",
	LuaSourceContainer = "Instance",
}

local function isA(className, target)
	local current = className
	while current do
		if current == target then
			return true
		end
		current = SUPER[current]
	end
	return target == "Instance"
end

local EVENTS = {}
for _, name in
	{
		"Activated",
		"MouseButton1Click",
		"MouseButton1Down",
		"MouseButton1Up",
		"MouseButton2Click",
		"MouseButton2Down",
		"MouseButton2Up",
		"MouseEnter",
		"MouseLeave",
		"MouseMoved",
		"MouseWheelForward",
		"MouseWheelBackward",
		"InputBegan",
		"InputEnded",
		"InputChanged",
		"TouchTap",
		"TouchLongPress",
		"TouchPan",
		"TouchPinch",
		"TouchSwipe",
		"TouchStarted",
		"TouchEnded",
		"TouchMoved",
		"SelectionGained",
		"SelectionLost",
		"Changed",
		"ChildAdded",
		"ChildRemoved",
		"DescendantAdded",
		"DescendantRemoving",
		"AncestryChanged",
		"AttributeChanged",
		"Destroying",
		"FocusLost",
		"Focused",
		"ReturnPressedFromOnScreenKeyboard",
		"Touched",
		"TouchEnded",
		"Died",
		"HealthChanged",
		"StateChanged",
		"Running",
		"Jumping",
		"MoveToFinished",
		"AnimationPlayed",
		"CharacterAdded",
		"CharacterRemoving",
		"CharacterAppearanceLoaded",
		"Idled",
		"Chatted",
		"OnClientEvent",
		"OnServerEvent",
		"OnClientInvoke",
		"Event",
		"Triggered",
		"TriggerEnded",
		"PromptShown",
		"PromptHidden",
		"PromptButtonHoldBegan",
		"PromptButtonHoldEnded",
		"PromptTriggered",
		"PromptTriggerEnded",
		"Completed",
		"Ended",
		"Played",
		"Stopped",
		"DidLoop",
		"KeyframeReached",
		"Heartbeat",
		"RenderStepped",
		"Stepped",
		"PreRender",
		"PreSimulation",
		"PostSimulation",
		"PreAnimation",
		"PlayerAdded",
		"PlayerRemoving",
		"LastInputTypeChanged",
		"TextBoxFocused",
		"TextBoxFocusReleased",
		"WindowFocused",
		"WindowFocusReleased",
		"JumpRequest",
		"MenuOpened",
		"MenuClosed",
		"PromptProductPurchaseFinished",
		"PromptGamePassPurchaseFinished",
		"PromptPurchaseFinished",
		"ProcessReceipt",
		"FocusedTextBoxChanged",
		"GamepadConnected",
		"GamepadDisconnected",
		"TouchTapInWorld",
		"PointerAction",
		"TouchRotate",
		"DeviceRotationChanged",
		"DeviceGravityChanged",
	}
do
	EVENTS[name] = true
end

local defaultSources = {} -- [className] = Instance Lune (lấy giá trị mặc định) hoặc false
local defaultCache = {} -- [className][key] = giá trị | NIL

local function defaultOf(className, key)
	local classCache = defaultCache[className]
	if not classCache then
		classCache = {}
		defaultCache[className] = classCache
	end
	local cached = classCache[key]
	if cached ~= nil then
		return if cached == NIL then nil else cached, cached ~= NIL
	end
	if defaultSources[className] == nil then
		local ok, inst = pcall(roblox.Instance.new, className)
		defaultSources[className] = if ok then inst else false
	end
	local source = defaultSources[className]
	local found = false
	local value = nil
	if source then
		local ok, result = pcall(function()
			return source[key]
		end)
		if ok and typeof(result) ~= "function" and typeof(result) ~= "Instance" then
			found = true
			value = result
		end
	end
	classCache[key] = if found and value ~= nil then value else NIL
	return value, found
end

-- Một số mặc định mà Lune không có / khác Roblox hiện nay
local OVERRIDE_DEFAULTS = {
	Font = { TextLabel = Enum.Font.Legacy, TextButton = Enum.Font.Legacy, TextBox = Enum.Font.Legacy },
}

-- Thuộc tính có thật nhưng Lune không đọc được mặc định
local KNOWN_PROPS = { Font = true, PlaceholderColor3 = true, CurrentCamera = true }

local methods = {}
local Instance = {}
local InstanceMT = {}

local function newInstance(className, name)
	local proxy = setmetatable({}, InstanceMT)
	state[proxy] = {
		ClassName = className,
		Name = name or className,
		Props = {},
		Children = {},
		Parent = nil,
		Attributes = {},
		Events = {},
		PropSignals = {},
		AttrSignals = {},
		Destroyed = false,
		Order = 0,
	}
	return proxy
end
Runtime.newInstance = newInstance

local orderCounter = 0

local function setParent(self, parent)
	local s = state[self]
	if s.Parent == parent then
		return
	end
	if s.Destroyed then
		error("The Parent property of " .. s.Name .. " is locked", 3)
	end
	local old = s.Parent
	if old then
		local os_ = state[old]
		local index = table.find(os_.Children, self)
		if index then
			table.remove(os_.Children, index)
		end
		if os_.Events.ChildRemoved then
			os_.Events.ChildRemoved:Fire(self)
		end
	end
	s.Parent = parent
	if parent then
		orderCounter += 1
		s.Order = orderCounter
		local ps = state[parent]
		table.insert(ps.Children, self)
		if ps.Events.ChildAdded then
			ps.Events.ChildAdded:Fire(self)
		end
		-- DescendantAdded cho các tổ tiên
		local ancestor = parent
		while ancestor do
			local as = state[ancestor]
			if as.Events.DescendantAdded then
				as.Events.DescendantAdded:Fire(self)
			end
			ancestor = as.Parent
		end
	end
	if s.Events.AncestryChanged then
		s.Events.AncestryChanged:Fire(self, parent)
	end
	if s.PropSignals.Parent then
		s.PropSignals.Parent:Fire()
	end
end

function Runtime.absolute(self)
	-- Kích thước / vị trí ước lượng (bỏ qua layout) cho code đọc AbsoluteSize / AbsolutePosition
	local s = state[self]
	local parent = s.Parent
	local pSize, pPos
	if not parent or not isA(state[parent].ClassName, "GuiBase2d") or isA(state[parent].ClassName, "LayerCollector") then
		local vp = Runtime.Viewport or roblox.Vector2.new(1280, 760)
		pSize = roblox.Vector2.new(vp.X, vp.Y - (Runtime.Inset or 0))
		pPos = roblox.Vector2.new(0, 0)
	else
		pPos, pSize = Runtime.absolute(parent)
	end
	local size = s.Props.Size or roblox.UDim2.new()
	local pos = s.Props.Position or roblox.UDim2.new()
	local anchor = s.Props.AnchorPoint or roblox.Vector2.new()
	local w = pSize.X * size.X.Scale + size.X.Offset
	local h = pSize.Y * size.Y.Scale + size.Y.Offset
	local x = pPos.X + pSize.X * pos.X.Scale + pos.X.Offset - anchor.X * w
	local y = pPos.Y + pSize.Y * pos.Y.Scale + pos.Y.Offset - anchor.Y * h
	return roblox.Vector2.new(x, y), roblox.Vector2.new(math.max(w, 0), math.max(h, 0))
end

local function estimateTextBounds(self)
	local s = state[self]
	local text = tostring(s.Props.Text or "")
	local size = s.Props.TextSize or 14
	local lines = 1
	local longest = 0
	for line in string.gmatch(text .. "\n", "([^\n]*)\n") do
		longest = math.max(longest, utf8.len(line) or #line)
	end
	for _ in string.gmatch(text, "\n") do
		lines += 1
	end
	return roblox.Vector2.new(longest * size * 0.56, lines * size)
end

InstanceMT.__index = function(self, key)
	local s = state[self]
	if key == "Parent" then
		return s.Parent
	elseif key == "Name" then
		return s.Name
	elseif key == "ClassName" then
		return s.ClassName
	end
	if s.Extra and s.Extra[key] ~= nil then
		return s.Extra[key]
	end
	local method = methods[key]
	if method then
		return method
	end
	local value = s.Props[key]
	if value ~= nil then
		return if value == NIL then nil else value
	end
	if EVENTS[key] then
		local signal = s.Events[key]
		if not signal then
			signal = Signal.new()
			s.Events[key] = signal
		end
		return signal
	end
	if key == "AbsoluteSize" then
		local _, size = Runtime.absolute(self)
		return size
	elseif key == "AbsolutePosition" then
		local pos = Runtime.absolute(self)
		return pos
	elseif key == "AbsoluteRotation" then
		return s.Props.Rotation or 0
	elseif key == "TextBounds" then
		return estimateTextBounds(self)
	elseif key == "TextFits" then
		return true
	elseif key == "AbsoluteContentSize" then
		return roblox.Vector2.new(0, 0)
	elseif key == "AbsoluteCanvasSize" or key == "AbsoluteWindowSize" then
		local _, size = Runtime.absolute(self)
		return size
	end
	for _, child in s.Children do
		if state[child].Name == key then
			return child
		end
	end
	local override = OVERRIDE_DEFAULTS[key]
	if override and override[s.ClassName] then
		return override[s.ClassName]
	end
	local default, found = defaultOf(s.ClassName, key)
	if found then
		return default
	end
	return nil
end

InstanceMT.__newindex = function(self, key, value)
	local s = state[self]
	if key == "Parent" then
		setParent(self, value)
		return
	elseif key == "Name" then
		s.Name = tostring(value)
		if s.PropSignals.Name then
			s.PropSignals.Name:Fire()
		end
		return
	end
	local old = s.Props[key]
	if old == nil then
		local found
		old, found = defaultOf(s.ClassName, key)
		-- Roblox báo lỗi khi gán thuộc tính không có (vd. ImageTransparency cho TextLabel): báo lại ở đây
		if
			not found
			and not KNOWN_PROPS[key]
			and defaultSources[s.ClassName]
			and (isA(s.ClassName, "GuiBase2d") or isA(s.ClassName, "UIComponent"))
			and not (s.Extra and s.Extra[key] ~= nil)
		then
			log("LỖI", key .. " is not a valid member of " .. s.ClassName .. " (" .. methods.GetFullName(self) .. ")\n" .. debug.traceback())
		end
	end
	s.Props[key] = if value == nil then NIL else value
	if old ~= value then
		local signal = s.PropSignals[key]
		if signal then
			signal:Fire()
		end
		if s.Events.Changed then
			s.Events.Changed:Fire(key)
		end
	end
end

InstanceMT.__tostring = function(self)
	return state[self].Name
end
InstanceMT.__type = "Instance"

function methods.IsA(self, className)
	return isA(state[self].ClassName, className)
end
function methods.FindFirstChild(self, name, recursive)
	for _, child in state[self].Children do
		if state[child].Name == name then
			return child
		end
	end
	if recursive then
		for _, child in state[self].Children do
			local found = methods.FindFirstChild(child, name, true)
			if found then
				return found
			end
		end
	end
	return nil
end
function methods.FindFirstChildOfClass(self, className)
	for _, child in state[self].Children do
		if state[child].ClassName == className then
			return child
		end
	end
	return nil
end
function methods.FindFirstChildWhichIsA(self, className, recursive)
	for _, child in state[self].Children do
		if isA(state[child].ClassName, className) then
			return child
		end
	end
	if recursive then
		for _, child in state[self].Children do
			local found = methods.FindFirstChildWhichIsA(child, className, true)
			if found then
				return found
			end
		end
	end
	return nil
end
function methods.FindFirstAncestor(self, name)
	local current = state[self].Parent
	while current do
		if state[current].Name == name then
			return current
		end
		current = state[current].Parent
	end
	return nil
end
function methods.FindFirstAncestorOfClass(self, className)
	local current = state[self].Parent
	while current do
		if state[current].ClassName == className then
			return current
		end
		current = state[current].Parent
	end
	return nil
end
function methods.FindFirstAncestorWhichIsA(self, className)
	local current = state[self].Parent
	while current do
		if isA(state[current].ClassName, className) then
			return current
		end
		current = state[current].Parent
	end
	return nil
end
function methods.FindFirstDescendant(self, name)
	return methods.FindFirstChild(self, name, true)
end
function methods.WaitForChild(self, name, timeout)
	local found = methods.FindFirstChild(self, name)
	if found then
		return found
	end
	if not coroutine.isyieldable() then
		log("CẢNH BÁO", "WaitForChild ngoài coroutine: " .. state[self].Name .. "." .. name)
		return nil
	end
	local limit = clock + (timeout or 5)
	while clock < limit do
		task.wait(0.1)
		found = methods.FindFirstChild(self, name)
		if found then
			return found
		end
	end
	log("CẢNH BÁO", "WaitForChild hết giờ: " .. methods.GetFullName(self) .. "." .. name)
	return nil
end
function methods.GetChildren(self)
	return table.clone(state[self].Children)
end
function methods.GetDescendants(self)
	local result = {}
	local function walk(node)
		for _, child in state[node].Children do
			table.insert(result, child)
			walk(child)
		end
	end
	walk(self)
	return result
end
function methods.IsDescendantOf(self, other)
	local current = state[self].Parent
	while current do
		if current == other then
			return true
		end
		current = state[current].Parent
	end
	return false
end
function methods.IsAncestorOf(self, other)
	return methods.IsDescendantOf(other, self)
end
function methods.GetFullName(self)
	local parts = {}
	local current = self
	while current do
		table.insert(parts, 1, state[current].Name)
		current = state[current].Parent
	end
	return table.concat(parts, ".")
end
function methods.Destroy(self)
	local s = state[self]
	if s.Destroyed then
		return
	end
	if s.Events.Destroying then
		s.Events.Destroying:Fire()
	end
	for _, child in table.clone(s.Children) do
		methods.Destroy(child)
	end
	setParent(self, nil)
	s.Destroyed = true
end
Runtime.methodsRemove = methods.Destroy
function methods.Remove(self)
	setParent(self, nil)
end
function methods.ClearAllChildren(self)
	for _, child in table.clone(state[self].Children) do
		methods.Destroy(child)
	end
end
function methods.Clone(self)
	local s = state[self]
	local copy = newInstance(s.ClassName, s.Name)
	local cs = state[copy]
	for key, value in s.Props do
		cs.Props[key] = value
	end
	for key, value in s.Attributes do
		cs.Attributes[key] = value
	end
	for _, child in s.Children do
		local childCopy = methods.Clone(child)
		setParent(childCopy, copy)
	end
	return copy
end
function methods.SetAttribute(self, name, value)
	local s = state[self]
	local old = s.Attributes[name]
	s.Attributes[name] = value
	if old ~= value then
		if s.AttrSignals[name] then
			s.AttrSignals[name]:Fire()
		end
		if s.Events.AttributeChanged then
			s.Events.AttributeChanged:Fire(name)
		end
	end
end
function methods.GetAttribute(self, name)
	return state[self].Attributes[name]
end
function methods.GetAttributes(self)
	return table.clone(state[self].Attributes)
end
function methods.GetAttributeChangedSignal(self, name)
	local s = state[self]
	if not s.AttrSignals[name] then
		s.AttrSignals[name] = Signal.new()
	end
	return s.AttrSignals[name]
end
function methods.GetPropertyChangedSignal(self, name)
	local s = state[self]
	if not s.PropSignals[name] then
		s.PropSignals[name] = Signal.new()
	end
	return s.PropSignals[name]
end
function methods.HasTag()
	return false
end
function methods.AddTag() end
function methods.RemoveTag() end
function methods.GetTags()
	return {}
end
-- Âm thanh / hoạt ảnh / tween / vật lý: không làm gì
function methods.Play() end
function methods.Stop() end
function methods.Pause() end
function methods.Resume() end
function methods.Emit() end
function methods.Clear() end
function methods.TweenSize() end
function methods.TweenPosition() end
function methods.TweenSizeAndPosition() end
function methods.CaptureFocus() end
function methods.ReleaseFocus() end
function methods.IsFocused()
	return false
end
function methods.GetPivot()
	return roblox.CFrame.new()
end
function methods.PivotTo() end
function methods.SetPrimaryPartCFrame() end
function methods.GetBoundingBox()
	return roblox.CFrame.new(), roblox.Vector3.new(4, 4, 4)
end
function methods.GetExtentsSize()
	return roblox.Vector3.new(4, 4, 4)
end
function methods.LoadAnimation()
	local track = newInstance("AnimationTrack")
	return track
end
function methods.GetPlayingAnimationTracks()
	return {}
end
function methods.ScaleTo() end
function methods.GetScale()
	return 1
end
function methods.ApplyDescription() end
function methods.FireServer(self, ...)
	table.insert(Runtime.Fired, { Name = state[self].Name, Args = table.pack(...) })
	if Runtime.OnFireServer then
		Runtime.OnFireServer(state[self].Name, ...)
	end
end
function methods.InvokeServer(self, ...)
	table.insert(Runtime.Fired, { Name = state[self].Name, Args = table.pack(...) })
	if Runtime.OnInvokeServer then
		return Runtime.OnInvokeServer(state[self].Name, ...)
	end
	return nil
end
function methods.Fire(self, ...)
	local s = state[self]
	if s.Events.Event then
		s.Events.Event:Fire(...)
	end
end
-- Dịch vụ
function methods.GetService(_, name)
	return Runtime.getService(name)
end
Runtime.methods = methods

function Instance.new(className, parent)
	local inst = newInstance(className)
	if parent then
		inst.Parent = parent
	end
	return inst
end
function Instance.fromExisting(other)
	return methods.Clone(other)
end
Runtime.Instance = Instance

-- typeof nhận ra Instance giả
local nativeTypeof = typeof
local function fakeTypeof(value)
	if type(value) == "table" and state[value] then
		return "Instance"
	end
	if type(value) == "table" and value.__tweenInfo then
		return "TweenInfo"
	end
	if type(value) == "table" and value.__fakeEnum then
		return "EnumItem"
	end
	return nativeTypeof(value)
end
Runtime.typeof = fakeTypeof

-- ===== Cây dự án (default.project.json) =====
local services = {}
Runtime.Services = services

local function buildTree(path, name, parent)
	if fs.isDir(path) then
		local folder
		if fs.isFile(path .. "/init.luau") then
			folder = newInstance("ModuleScript", name)
			state[folder].Path = path .. "/init.luau"
		else
			folder = newInstance("Folder", name)
		end
		for _, entry in fs.readDir(path) do
			if entry ~= "init.luau" then
				local full = path .. "/" .. entry
				local childName = string.gsub(entry, "%.server%.luau$", "")
				childName = string.gsub(childName, "%.client%.luau$", "")
				childName = string.gsub(childName, "%.luau$", "")
				buildTree(full, childName, folder)
			end
		end
		setParent(folder, parent)
		return folder
	elseif string.find(path, "%.luau$") then
		local className = if string.find(path, "%.server%.luau$")
			then "Script"
			elseif string.find(path, "%.client%.luau$") then "LocalScript"
			else "ModuleScript"
		local module = newInstance(className, name)
		state[module].Path = path
		setParent(module, parent)
		return module
	end
	return nil
end

-- ===== require =====
local moduleCache = {}
-- Nguồn .luau đọc trước ở luồng chính: fs.readFile của Lune là hàm bất đồng bộ, gọi trong coroutine của
-- lịch task giả sẽ làm coroutine bị treo.
local sources = {}
local function preload(dir)
	for _, entry in fs.readDir(dir) do
		local full = dir .. "/" .. entry
		if fs.isDir(full) then
			preload(full)
		elseif string.find(entry, "%.luau$") then
			sources[full] = fs.readFile(full)
		end
	end
end
Runtime.preload = preload
function Runtime.source(path)
	local source = sources[path]
	if not source then
		error("chưa đọc trước file " .. path)
	end
	return source
end
Runtime.Stubs = {} -- [đường dẫn file] = bảng thay thế (vd. Visuals/*)

-- Bảng "hố đen": mọi trường là hàm không làm gì, trả về chính nó
local blackhole
blackhole = setmetatable({}, {
	__index = function()
		return blackhole
	end,
	__call = function()
		return nil
	end,
})
Runtime.Blackhole = blackhole

function Runtime.nopModule()
	return setmetatable({}, {
		__index = function(t, key)
			local fn = function()
				return nil
			end
			rawset(t, key, fn)
			return fn
		end,
	})
end

local env

local function requireModule(target)
	if type(target) ~= "table" or not state[target] then
		error("require: không phải ModuleScript: " .. tostring(target), 2)
	end
	local path = state[target].Path
	if not path then
		error("require: Instance không có file: " .. methods.GetFullName(target), 2)
	end
	if moduleCache[path] ~= nil then
		return moduleCache[path]
	end
	for pattern, stub in Runtime.Stubs do
		if string.find(path, pattern) then
			local value = if type(stub) == "function" then stub() else stub
			moduleCache[path] = value
			return value
		end
	end
	local source = Runtime.source(path)
	local moduleEnv = table.clone(env)
	moduleEnv.script = target
	local bytecode = luau.compile(source, { debugName = path })
	local chunk = luau.load(bytecode, { debugName = path, environment = moduleEnv })
	local result = chunk()
	moduleCache[path] = result
	return result
end
Runtime.require = requireModule

-- ===== Dịch vụ giả =====
local function service(name, className)
	local inst = newInstance(className or name, name)
	services[name] = inst
	return inst
end

local function extra(inst, fields)
	local s = state[inst]
	s.Extra = s.Extra or {}
	for key, value in fields do
		s.Extra[key] = value
	end
	return inst
end
Runtime.extra = extra

function Runtime.getService(name)
	local found = services[name]
	if found then
		return found
	end
	log("CẢNH BÁO", "dịch vụ chưa giả lập: " .. name .. " (dùng Instance trống)")
	return service(name)
end

function Runtime.setup(options)
	options = options or {}
	local viewport = options.Viewport or roblox.Vector2.new(1280, 760)
	Runtime.Viewport = viewport
	Runtime.Inset = options.Inset or 58

	local game = newInstance("DataModel", "Game")
	Runtime.Game = game
	local workspace = service("Workspace")
	setParent(workspace, game)
	local camera = newInstance("Camera", "Camera")
	camera.ViewportSize = viewport
	camera.CFrame = roblox.CFrame.new(0, 10, 20)
	camera.FieldOfView = 70
	setParent(camera, workspace)
	workspace.CurrentCamera = camera
	extra(workspace, {
		GetServerTimeNow = function()
			return Runtime.EpochStart + clock
		end,
		Raycast = function()
			return nil
		end,
		Blockcast = function()
			return nil
		end,
		Spherecast = function()
			return nil
		end,
		GetPartBoundsInRadius = function()
			return {}
		end,
		GetPartBoundsInBox = function()
			return {}
		end,
		GetPartsInPart = function()
			return {}
		end,
		Gravity = 196.2,
	})
	extra(camera, {
		ViewportPointToRay = function(_, x, y)
			return roblox.Ray.new(roblox.Vector3.new(x, y, 0), roblox.Vector3.new(0, 0, -1))
		end,
		ScreenPointToRay = function(_, x, y)
			return roblox.Ray.new(roblox.Vector3.new(x, y, 0), roblox.Vector3.new(0, 0, -1))
		end,
		WorldToViewportPoint = function()
			return roblox.Vector3.new(-1000, -1000, -1), false
		end,
		WorldToScreenPoint = function()
			return roblox.Vector3.new(-1000, -1000, -1), false
		end,
	})

	preload("src")
	local replicated = service("ReplicatedStorage")
	setParent(replicated, game)
	buildTree("src/shared", "Shared", replicated)
	local remotes = newInstance("Folder", "Remotes")
	setParent(remotes, replicated)
	Runtime.Remotes = remotes

	local players = service("Players")
	setParent(players, game)
	local player = newInstance("Player", options.PlayerName or "NguoiChoi")
	player.DisplayName = options.DisplayName or "Cá Mập Con"
	player.UserId = 1
	player.LocaleId = options.LocaleId or "vi-vn"
	player.AccountAge = 100
	player.MembershipType = Enum.MembershipType.None
	setParent(player, players)
	local playerGui = newInstance("PlayerGui", "PlayerGui")
	setParent(playerGui, player)
	local backpack = newInstance("Backpack", "Backpack")
	setParent(backpack, player)
	local playerScripts = newInstance("PlayerScripts", "PlayerScripts")
	setParent(playerScripts, player)
	Runtime.PlayerGui = playerGui
	Runtime.Player = player
	extra(player, {
		GetMouse = function()
			local mouse = newInstance("Mouse", "Mouse")
			mouse.X = 0
			mouse.Y = 0
			mouse.Hit = roblox.CFrame.new()
			return mouse
		end,
		IsInGroup = function()
			return false
		end,
		GetRankInGroup = function()
			return 0
		end,
		Kick = function() end,
		GetNetworkPing = function()
			return 0.05
		end,
		RequestStreamAroundAsync = function() end,
		HasAppearanceLoaded = function()
			return true
		end,
	})
	extra(players, {
		LocalPlayer = player,
		GetPlayers = function()
			return { player }
		end,
		GetUserThumbnailAsync = function()
			return "rbxthumb://type=AvatarHeadShot&id=1&w=150&h=150", true
		end,
		GetPlayerFromCharacter = function()
			return nil
		end,
		GetNameFromUserIdAsync = function()
			return "NguoiChoi"
		end,
		GetHumanoidDescriptionFromUserId = function()
			return newInstance("HumanoidDescription")
		end,
		CreateHumanoidModelFromUserId = function()
			local model = newInstance("Model", "Avatar")
			return model
		end,
		CreateHumanoidModelFromDescription = function()
			local model = newInstance("Model", "Avatar")
			return model
		end,
	})

	local starterPlayer = service("StarterPlayer")
	local sps = newInstance("StarterPlayerScripts", "StarterPlayerScripts")
	setParent(sps, starterPlayer)
	Runtime.ClientFolder = buildTree("src/client", "Client", sps)

	local tweenService = service("TweenService")
	extra(tweenService, {
		Create = function(_, instance, info, props)
			local tween = newInstance("Tween", "Tween")
			tween.PlaybackState = Enum.PlaybackState.Begin
			tween.Instance = instance
			extra(tween, {
				Play = function()
					for key, value in props do
						instance[key] = value
					end
					tween.PlaybackState = Enum.PlaybackState.Completed
					local duration = (info and info.Time or 0) + (info and info.DelayTime or 0)
					if not (info and info.RepeatCount and info.RepeatCount < 0) then
						task.delay(duration, function()
							tween.Completed:Fire(Enum.PlaybackState.Completed)
						end)
					end
				end,
				Cancel = function()
					tween.PlaybackState = Enum.PlaybackState.Cancelled
				end,
				Pause = function() end,
				Destroy = function() end,
			})
			return tween
		end,
		GetValue = function(_, alpha)
			return alpha
		end,
	})

	local runService = service("RunService")
	extra(runService, {
		IsStudio = function()
			return true
		end,
		IsClient = function()
			return true
		end,
		IsServer = function()
			return false
		end,
		IsRunning = function()
			return true
		end,
		IsRunMode = function()
			return false
		end,
		BindToRenderStep = function(_, _, _, fn)
			runService.RenderStepped:Connect(fn)
		end,
		UnbindFromRenderStep = function() end,
	})

	local uis = service("UserInputService")
	uis.TouchEnabled = options.Touch == true
	uis.KeyboardEnabled = options.Touch ~= true
	uis.MouseEnabled = options.Touch ~= true
	uis.GamepadEnabled = false
	uis.MouseBehavior = Enum.MouseBehavior.Default
	uis.MouseIconEnabled = true
	extra(uis, {
		GetMouseLocation = function()
			return roblox.Vector2.new(viewport.X / 2, viewport.Y / 2)
		end,
		IsKeyDown = function()
			return false
		end,
		IsMouseButtonPressed = function()
			return false
		end,
		GetLastInputType = function()
			return if options.Touch then Enum.UserInputType.Touch else Enum.UserInputType.MouseMovement
		end,
		GetFocusedTextBox = function()
			return nil
		end,
		GetConnectedGamepads = function()
			return {}
		end,
		GetGamepadConnected = function()
			return false
		end,
		GetKeysPressed = function()
			return {}
		end,
		GetMouseDelta = function()
			return roblox.Vector2.new()
		end,
		GetStringForKeyCode = function(_, keyCode)
			return keyCode.Name
		end,
	})

	local guiService = service("GuiService")
	guiService.ReducedMotionEnabled = options.ReducedMotion ~= false
	guiService.MenuIsOpen = false
	guiService.TouchControlsEnabled = true
	extra(guiService, {
		GetGuiInset = function()
			return roblox.Vector2.new(0, Runtime.Inset), roblox.Vector2.new(0, 0)
		end,
		IsTenFootInterface = function()
			return false
		end,
		TopbarInset = roblox.Rect.new(0, 0, viewport.X, Runtime.Inset),
		CloseInspectMenu = function() end,
		InspectPlayerFromUserId = function() end,
	})

	local soundService = service("SoundService")
	extra(soundService, {
		PlayLocalSound = function() end,
	})
	local haptic = service("HapticService")
	extra(haptic, {
		IsVibrationSupported = function()
			return false
		end,
		IsMotorSupported = function()
			return false
		end,
		SetMotor = function() end,
	})
	local collection = service("CollectionService")
	extra(collection, {
		GetTagged = function()
			return {}
		end,
		GetInstanceAddedSignal = function()
			return Signal.new()
		end,
		GetInstanceRemovedSignal = function()
			return Signal.new()
		end,
		HasTag = function()
			return false
		end,
		AddTag = function() end,
		RemoveTag = function() end,
		GetTags = function()
			return {}
		end,
	})
	service("ProximityPromptService")
	local marketplace = service("MarketplaceService")
	extra(marketplace, {
		PromptProductPurchase = function() end,
		PromptGamePassPurchase = function() end,
		PromptPurchase = function() end,
		PromptPremiumPurchase = function() end,
		UserOwnsGamePassAsync = function()
			return false
		end,
		GetProductInfo = function()
			return { PriceInRobux = 99, Name = "Gói" }
		end,
	})
	local starterGui = service("StarterGui")
	extra(starterGui, {
		SetCoreGuiEnabled = function() end,
		GetCoreGuiEnabled = function()
			return true
		end,
		SetCore = function() end,
		GetCore = function()
			return nil
		end,
	})
	local lighting = service("Lighting")
	lighting.ClockTime = 16.6
	local debris = service("Debris")
	extra(debris, {
		AddItem = function(_, item, lifetime)
			task.delay(lifetime or 10, function()
				if state[item] and not state[item].Destroyed then
					methods.Destroy(item)
				end
			end)
		end,
	})
	local textService = service("TextService")
	extra(textService, {
		GetTextSize = function(_, text, size)
			local len = utf8.len(text) or #text
			return roblox.Vector2.new(len * size * 0.56, size)
		end,
	})
	local contextAction = service("ContextActionService")
	extra(contextAction, {
		BindAction = function() end,
		UnbindAction = function() end,
		BindActionAtPriority = function() end,
		SetTitle = function() end,
		SetImage = function() end,
		SetPosition = function() end,
		GetButton = function()
			return nil
		end,
	})
	local localization = service("LocalizationService")
	localization.RobloxLocaleId = options.LocaleId or "vi-vn"
	extra(localization, {
		GetTranslatorForPlayerAsync = function()
			return nil
		end,
	})
	service("SocialService")
	service("PolicyService")
	service("TeleportService")
	service("HttpService")
	service("Teams")
	service("ServerStorage")
	service("ServerScriptService")
	service("PhysicsService")
	service("PathfindingService")
	service("VRService")
	service("TextChatService")

	Runtime.EpochStart = options.Epoch or 1765400000

	-- Biến toàn cục cho các module
	local fakeOs = setmetatable({
		clock = function()
			return clock
		end,
		time = function(t)
			if t then
				return os.time(t)
			end
			return math.floor(Runtime.EpochStart + clock)
		end,
	}, { __index = os })
	env = {
		game = game,
		workspace = workspace,
		Workspace = workspace,
		Instance = Instance,
		Enum = Enum,
		TweenInfo = TweenInfo,
		task = task,
		typeof = fakeTypeof,
		os = fakeOs,
		tick = function()
			return Runtime.EpochStart + clock
		end,
		time = function()
			return clock
		end,
		elapsedTime = function()
			return clock
		end,
		wait = task.wait,
		delay = task.delay,
		spawn = task.spawn,
		warn = function(...)
			local parts = {}
			for i = 1, select("#", ...) do
				table.insert(parts, tostring((select(i, ...))))
			end
			log("warn", table.concat(parts, " "))
		end,
		print = function() end,
		require = requireModule,
		Random = Random,
		DateTime = {
			now = function()
				return { UnixTimestamp = Runtime.EpochStart + clock, UnixTimestampMillis = (Runtime.EpochStart + clock) * 1000 }
			end,
		},
		RaycastParams = {
			new = function()
				return { FilterDescendantsInstances = {}, FilterType = Enum.RaycastFilterType.Exclude }
			end,
		},
		OverlapParams = {
			new = function()
				return { FilterDescendantsInstances = {} }
			end,
		},
		shared = {},
		_G = {},
		utf8 = utf8,
		bit32 = bit32,
		buffer = buffer,
	}
	for key, value in datatypes do
		env[key] = value
	end
	Runtime.Env = env

	-- Mỗi tên trong Net có một RemoteEvent
	return game
end

function Runtime.addRemote(name)
	if not methods.FindFirstChild(Runtime.Remotes, name) then
		local remote = newInstance("RemoteEvent", name)
		setParent(remote, Runtime.Remotes)
	end
	return methods.FindFirstChild(Runtime.Remotes, name)
end

function Runtime.fireClient(name, ...)
	local remote = Runtime.addRemote(name)
	remote.OnClientEvent:Fire(...)
end

-- Chạy đồng hồ ảo thêm `seconds` giây (khung hình 1/30 giây)
local FRAME = 1 / 30
function Runtime.step(seconds)
	local target = clock + seconds
	local runService = services.RunService
	local guard = 0
	while clock < target do
		local nextFrame = math.min(target, clock + FRAME)
		-- chạy các việc đến hạn theo thứ tự thời gian
		while true do
			guard += 1
			if guard > 400000 then
				log("LỖI", "lịch task chạy quá nhiều bước (vòng lặp vô hạn?)")
				return
			end
			local best, bestIndex = nil, nil
			for index, item in queue do
				if item.At <= nextFrame and (not best or item.At < best.At or (item.At == best.At and item.Seq < best.Seq)) then
					best, bestIndex = item, index
				end
			end
			if not best then
				break
			end
			table.remove(queue, bestIndex)
			clock = math.max(clock, best.At)
			if type(best.Thread) == "thread" then
				resume(best.Thread, table.unpack(best.Args or {}, 1, best.Args and best.Args.n or 0))
			end
		end
		clock = nextFrame
		local heartbeat = state[runService].Events
		for _, eventName in { "RenderStepped", "PreRender", "Stepped", "PreSimulation", "Heartbeat", "PostSimulation" } do
			local signal = heartbeat[eventName]
			if signal then
				if eventName == "Stepped" or eventName == "PreSimulation" or eventName == "PostSimulation" then
					signal:Fire(clock, FRAME)
				else
					signal:Fire(FRAME)
				end
			end
		end
	end
end

-- Chạy một hàm trong coroutine (để task.wait / WaitForChild dùng được)
function Runtime.run(fn, ...)
	local thread = coroutine.create(fn)
	resume(thread, ...)
	return thread
end

return Runtime
