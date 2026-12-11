-- Máy chủ giả để chơi thử bằng Lune (tests/playthrough.luau).
--
-- Nạp NGUYÊN các service thật trong src/server/Services (theo đúng thứ tự ORDER của Main.server.luau)
-- và các module thật trong src/shared, chỉ thay phần "thế giới Roblox" bằng đồ giả:
--   * Thời gian ảo: os.clock / os.time / task.wait / task.delay / task.defer / Heartbeat đều chạy theo
--     đồng hồ ảo (FakeServer:step). Một buổi tập 15 phút chạy trong vài giây thật.
--   * Instance giả (Part, Model, Humanoid, ProximityPrompt, RemoteEvent, Folder...), CollectionService (tag),
--     Players, DataStore (lưu bản sao, kiểm dữ liệu lưu được), MarketplaceService, HttpService, TweenService.
--   * Bản đồ giả: 3 vùng câu (Bến Cảng, Biển Khơi, Vực Thẳm), Ông Tư, Bà Năm, Bàn Chế Tạo, nhà xí, lúa mì,
--     3 nơi tập. Mỗi nơi có TeleportPoint nên TeleportService không cần bắn tia.
--   * Module đồ họa phía server (Visuals/*, World/MapBuilder) được thay bằng bản rỗng.
-- Client không chạy: bài test đóng vai client, gửi remote qua FakeServer:fire (đi qua Net thật: giới hạn tần
-- suất + Guard + pcall) và nhận sự kiện server gửi xuống (Net.fireClient) trong hộp thư của người chơi.
--
-- Mọi lỗi Lua trong coroutine, mọi warn có chữ "Lỗi"/"lỗi"/"thất bại" đều được ghi vào server.Errors.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

local FakeServer = {}
FakeServer.__index = FakeServer

FakeServer.RespawnTime = 5
FakeServer.Latency = 0.05 -- độ trễ mạng giả (server -> client)
FakeServer.DataStoreLatency = 0.2

-- ===== Hàng đợi ưu tiên theo thời gian (min-heap) =====
local Heap = {}
Heap.__index = Heap

local function heapLess(a, b)
	if a.At ~= b.At then
		return a.At < b.At
	end
	return a.Seq < b.Seq
end

function Heap.new()
	return setmetatable({ Items = {}, Seq = 0 }, Heap)
end

function Heap:push(entry)
	self.Seq += 1
	entry.Seq = self.Seq
	local items = self.Items
	table.insert(items, entry)
	local index = #items
	while index > 1 do
		local parent = index // 2
		if heapLess(items[index], items[parent]) then
			items[index], items[parent] = items[parent], items[index]
			index = parent
		else
			break
		end
	end
end

function Heap:peek()
	return self.Items[1]
end

function Heap:pop()
	local items = self.Items
	local top = items[1]
	local last = table.remove(items)
	if #items > 0 then
		items[1] = last
		local index = 1
		while true do
			local left, right = index * 2, index * 2 + 1
			local smallest = index
			if items[left] and heapLess(items[left], items[smallest]) then
				smallest = left
			end
			if items[right] and heapLess(items[right], items[smallest]) then
				smallest = right
			end
			if smallest == index then
				break
			end
			items[index], items[smallest] = items[smallest], items[index]
			index = smallest
		end
	end
	return top
end

-- ===== Tín hiệu giả (mỗi handler chạy trong coroutine riêng như Roblox) =====
local function newSignal(server)
	local signal = { Handlers = {} }
	function signal:Connect(handler)
		local handlers = self.Handlers
		local connection = { Connected = true }
		local entry = { Fn = handler, Connection = connection }
		table.insert(handlers, entry)
		function connection.Disconnect()
			connection.Connected = false
			local index = table.find(handlers, entry)
			if index then
				table.remove(handlers, index)
			end
		end
		return connection
	end
	signal.Once = function(self, handler)
		local connection
		connection = self:Connect(function(...)
			connection.Disconnect()
			handler(...)
		end)
		return connection
	end
	function signal:Fire(...)
		for _, entry in table.clone(self.Handlers) do
			server:spawn(entry.Fn, ...)
		end
	end
	return signal
end

-- ===== Instance giả =====
local CLASS_PARENTS = {
	Part = "BasePart",
	MeshPart = "BasePart",
	WedgePart = "BasePart",
	BasePart = "PVInstance",
	Model = "PVInstance",
	Workspace = "Model",
	PVInstance = "Instance",
}

local function classIsA(className, target)
	local current = className
	while current do
		if current == target then
			return true
		end
		current = CLASS_PARENTS[current]
	end
	return target == "Instance"
end

local Methods = {}

local function hidden(instance)
	return rawget(instance, "__p")
end

function Methods:FindFirstChild(name, recursive)
	for _, child in hidden(self).Children do
		if child.Name == name then
			return child
		end
	end
	if recursive then
		for _, child in hidden(self).Children do
			local found = child:FindFirstChild(name, true)
			if found then
				return found
			end
		end
	end
	return nil
end

function Methods:WaitForChild(name)
	return self:FindFirstChild(name)
end

function Methods:FindFirstChildOfClass(className)
	for _, child in hidden(self).Children do
		if child.ClassName == className then
			return child
		end
	end
	return nil
end

function Methods:FindFirstChildWhichIsA(className, recursive)
	for _, child in hidden(self).Children do
		if classIsA(child.ClassName, className) then
			return child
		end
	end
	if recursive then
		for _, child in hidden(self).Children do
			local found = child:FindFirstChildWhichIsA(className, true)
			if found then
				return found
			end
		end
	end
	return nil
end

function Methods:FindFirstAncestorOfClass(className)
	local current = self.Parent
	while current do
		if current.ClassName == className then
			return current
		end
		current = current.Parent
	end
	return nil
end

function Methods:GetChildren()
	return table.clone(hidden(self).Children)
end

function Methods:GetDescendants()
	local result = {}
	local function walk(instance)
		for _, child in hidden(instance).Children do
			table.insert(result, child)
			walk(child)
		end
	end
	walk(self)
	return result
end

function Methods:IsA(className)
	return classIsA(self.ClassName, className)
end

function Methods:IsDescendantOf(ancestor)
	local current = self.Parent
	while current do
		if current == ancestor then
			return true
		end
		current = current.Parent
	end
	return false
end

function Methods:SetAttribute(name, value)
	hidden(self).Attributes[name] = value
end

function Methods:GetAttribute(name)
	return hidden(self).Attributes[name]
end

function Methods:GetAttributes()
	return table.clone(hidden(self).Attributes)
end

function Methods:GetAttributeChangedSignal(name)
	local p = hidden(self)
	p.AttributeSignals[name] = p.AttributeSignals[name] or newSignal(p.Server)
	return p.AttributeSignals[name]
end

function Methods:GetPropertyChangedSignal(name)
	return self:GetAttributeChangedSignal("\0" .. name)
end

function Methods:HasTag(tag)
	return hidden(self).Tags[tag] == true
end

function Methods:AddTag(tag)
	local p = hidden(self)
	if not p.Tags[tag] then
		p.Tags[tag] = true
		p.Server:_tagAdded(self, tag)
	end
end

function Methods:RemoveTag(tag)
	hidden(self).Tags[tag] = nil
end

function Methods:Destroy()
	self.Parent = nil
	hidden(self).Destroyed = true
end

function Methods:ClearAllChildren()
	for _, child in self:GetChildren() do
		child:Destroy()
	end
end

function Methods:GetPivot()
	if self:IsA("BasePart") then
		return self.CFrame
	end
	local primary = self.PrimaryPart or self:FindFirstChildWhichIsA("BasePart", true)
	return if primary then primary.CFrame else CFrame.new()
end

function Methods:PivotTo(target)
	if self:IsA("BasePart") then
		self.CFrame = target
		return
	end
	local primary = self.PrimaryPart or self:FindFirstChildWhichIsA("BasePart", true)
	if primary then
		local delta = target * self:GetPivot():Inverse()
		for _, part in self:GetDescendants() do
			if part:IsA("BasePart") then
				part.CFrame = delta * part.CFrame
			end
		end
	end
end

function Methods:GetBoundingBox()
	local pivot = self:GetPivot()
	local primary = self.PrimaryPart or self:FindFirstChildWhichIsA("BasePart", true)
	return pivot, if primary then primary.Size else Vector3.new(4, 4, 4)
end

function Methods:TakeDamage(amount)
	if self.ClassName == "Humanoid" then
		self.Health = self.Health - amount
	end
end

function Methods:GetFullName()
	local parts = {}
	local current = self
	while current do
		table.insert(parts, 1, current.Name)
		current = current.Parent
	end
	return table.concat(parts, ".")
end

local InstanceMeta = {}

InstanceMeta.__index = function(self, key)
	local p = hidden(self)
	if key == "Parent" then
		return p.Parent
	elseif key == "CFrame" and p.CFrame then
		return p.CFrame
	elseif key == "Position" and p.CFrame then
		return p.CFrame.Position
	elseif key == "Health" and p.Humanoid then
		return p.Health
	elseif key == "MaxHealth" and p.Humanoid then
		return p.MaxHealth
	end
	local method = Methods[key]
	if method then
		return method
	end
	for _, child in p.Children do
		if child.Name == key then
			return child
		end
	end
	return nil
end

local function fireChanged(instance, property)
	local signal = hidden(instance).AttributeSignals["\0" .. property]
	if signal then
		signal:Fire()
	end
end

InstanceMeta.__newindex = function(self, key, value)
	local p = hidden(self)
	if key == "Parent" then
		local old = p.Parent
		if old == value then
			return
		end
		if old then
			local siblings = hidden(old).Children
			local index = table.find(siblings, self)
			if index then
				table.remove(siblings, index)
			end
		end
		p.Parent = value
		if value then
			table.insert(hidden(value).Children, self)
		end
		fireChanged(self, "Parent")
	elseif key == "CFrame" and p.CFrame then
		p.CFrame = value
	elseif key == "Position" and p.CFrame then
		p.CFrame = CFrame.new(value) * p.CFrame.Rotation
	elseif key == "Health" and p.Humanoid then
		local before = p.Health
		p.Health = math.clamp(value, 0, p.MaxHealth)
		if before > 0 and p.Health <= 0 then
			p.Server:_humanoidDied(self)
		end
	elseif key == "MaxHealth" and p.Humanoid then
		p.MaxHealth = value
		if p.Health > value then
			p.Health = value
		end
	else
		rawset(self, key, value)
	end
end

InstanceMeta.__tostring = function(self)
	return "Instance<" .. tostring(rawget(self, "ClassName")) .. " " .. tostring(rawget(self, "Name")) .. ">"
end

function FakeServer:newInstance(className, props)
	local instance = setmetatable({
		__p = {
			Server = self,
			Children = {},
			Attributes = {},
			AttributeSignals = {},
			Tags = {},
			CFrame = if CLASS_PARENTS[className] == "BasePart" or className == "BasePart"
				then CFrame.new()
				else nil,
			Humanoid = className == "Humanoid",
			Health = 100,
			MaxHealth = 100,
		},
		ClassName = className,
		Name = className,
	}, InstanceMeta)
	if className == "RemoteEvent" then
		rawset(instance, "OnServerEvent", newSignal(self))
		rawset(instance, "OnClientEvent", newSignal(self))
		local server = self
		rawset(instance, "FireClient", function(remote, player, ...)
			server:_deliver(player, remote.Name, ...)
		end)
		rawset(instance, "FireAllClients", function(remote, ...)
			for _, player in server.PlayerList do
				server:_deliver(player, remote.Name, ...)
			end
		end)
	elseif className == "Humanoid" then
		instance.WalkSpeed = 16
		instance.JumpPower = 50
		instance.JumpHeight = 7.2
		instance.HipHeight = 2
		instance.DisplayName = ""
	elseif CLASS_PARENTS[className] == "BasePart" then
		instance.Size = Vector3.new(4, 1, 2)
		instance.Anchored = true
		instance.CanCollide = true
		instance.Transparency = 0
	end
	for key, value in props or {} do
		instance[key] = value
	end
	return instance
end

-- ===== Lỗi & cảnh báo =====
local ERROR_PATTERNS = { "Lỗi", "lỗi", "thất bại", "error", "Error" }

function FakeServer:recordError(message)
	table.insert(self.Errors, string.format("[t=%.2f] %s", self.Now, tostring(message)))
end

function FakeServer:_warn(...)
	local parts = {}
	for index = 1, select("#", ...) do
		table.insert(parts, tostring((select(index, ...))))
	end
	local message = table.concat(parts, " ")
	table.insert(self.Warnings, message)
	for _, pattern in ERROR_PATTERNS do
		if string.find(message, pattern, 1, true) then
			self:recordError("warn: " .. message)
			return
		end
	end
end

-- ===== Lịch chạy (thời gian ảo) =====
function FakeServer:_resume(co, ...)
	if coroutine.status(co) == "dead" then
		return
	end
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		self:recordError(debug.traceback(co, tostring(err)))
	end
end

function FakeServer:spawn(fn, ...)
	local co = if type(fn) == "thread" then fn else coroutine.create(fn)
	self:_resume(co, ...)
	return co
end

function FakeServer:schedule(delay, fn, ...)
	local co = if type(fn) == "thread" then fn else coroutine.create(fn)
	self.Queue:push({ At = self.Now + math.max(0, delay or 0), Co = co, Args = table.pack(...) })
	return co
end

-- Chờ trong coroutine hiện tại (task.wait)
function FakeServer:wait(seconds)
	local co = coroutine.running()
	local start = self.Now
	self.Queue:push({ At = self.Now + math.max(seconds or 0, 1 / 60), Co = co, Args = table.pack() })
	self.Waiting[co] = true
	coroutine.yield()
	self.Waiting[co] = nil
	return self.Now - start
end

-- Chạy mọi việc đến hạn <= thời điểm `limit`
function FakeServer:_runDue(limit)
	local guard = 0
	while true do
		local top = self.Queue:peek()
		if not top or top.At > limit then
			break
		end
		self.Queue:pop()
		if top.At > self.Now then
			self.Now = top.At
		end
		if not self.Cancelled[top.Co] then
			if top.Args.n > 0 then
				self:_resume(top.Co, table.unpack(top.Args, 1, top.Args.n))
			elseif self.Waiting[top.Co] then
				self:_resume(top.Co, self.Now)
			else
				self:_resume(top.Co)
			end
		end
		guard += 1
		if guard > 200000 then
			error("FakeServer: vòng lặp task vô hạn")
		end
	end
end

-- Chạy các việc task.defer / task.delay(0) đến hạn ngay lúc này
function FakeServer:flush()
	self:_runDue(self.Now)
end

-- Tiến thời gian ảo một bước dt: chạy task đến hạn rồi phát Heartbeat
function FakeServer:step(dt)
	dt = dt or self.Dt
	local target = self.Now + dt
	self:_runDue(target)
	self.Now = target
	self.Heartbeat:Fire(dt)
	self:flush()
end

function FakeServer:advance(seconds, dt)
	local target = self.Now + seconds
	while self.Now < target - 1e-9 do
		self:step(math.min(dt or self.Dt, target - self.Now))
	end
end

-- Chạy một kịch bản (hàm được phép gọi server:wait) tới khi xong; quá maxSeconds ảo thì báo lỗi
function FakeServer:run(fn, maxSeconds)
	local done, failure = false, nil
	local co = coroutine.create(function()
		local ok, err = xpcall(fn, debug.traceback)
		if not ok then
			failure = err
		end
		done = true
	end)
	self:_resume(co)
	local deadline = self.Now + (maxSeconds or 3600)
	while not done do
		if self.Now > deadline then
			error(string.format("kịch bản chạy quá %d giây ảo", maxSeconds or 3600), 2)
		end
		self:step()
	end
	if failure then
		error(failure, 0)
	end
end

-- Chờ tới khi predicate() đúng (kiểm mỗi bước), trả về true / false nếu hết giờ
function FakeServer:waitFor(predicate, timeout)
	local deadline = self.Now + (timeout or 60)
	while not predicate() do
		if self.Now >= deadline then
			return false
		end
		self:wait(self.Dt)
	end
	return true
end

-- ===== Môi trường nạp module =====
local function pathNode(path)
	return setmetatable({ __path = path }, {
		__index = function(_, key)
			if key == "Parent" then
				return pathNode(string.match(path, "^(.*)/[^/]+$") or "")
			elseif key == "Name" then
				return string.match(path, "([^/]+)$")
			elseif key == "WaitForChild" or key == "FindFirstChild" then
				return function(_, child)
					return pathNode(path .. "/" .. child)
				end
			end
			return pathNode(path .. "/" .. key)
		end,
	})
end
FakeServer.pathNode = pathNode

-- Module rỗng: mọi hàm đều không làm gì, trả về đối tượng rỗng (thay cho đồ họa phía server)
local function dummyObject()
	local dummy
	dummy = setmetatable({}, {
		__index = function()
			return function()
				return dummy
			end
		end,
		__call = function()
			return dummy
		end,
	})
	return dummy
end
local DUMMY = dummyObject()
local function stubModule()
	return setmetatable({}, {
		__index = function()
			return function()
				return DUMMY, DUMMY
			end
		end,
	})
end

function FakeServer:_makeEnv(path)
	local server = self
	local env = {
		game = self.Game,
		workspace = self.Workspace,
		script = pathNode(path),
		require = function(target)
			if type(target) == "table" and rawget(target, "__path") then
				return server:require(rawget(target, "__path"))
			end
			error("FakeServer: không hỗ trợ require " .. tostring(target))
		end,
		task = self.Task,
		os = self.Os,
		Random = self.RandomLib,
		Instance = {
			new = function(className, parent)
				local instance = server:newInstance(className)
				if parent then
					instance.Parent = parent
				end
				return instance
			end,
		},
		TweenInfo = {
			new = function(...)
				return table.pack(...)
			end,
		},
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		OverlapParams = {
			new = function()
				return {}
			end,
		},
		warn = function(...)
			server:_warn(...)
		end,
		print = function(...)
			if server.Verbose then
				print(...)
			end
		end,
		tick = function()
			return server.Os.time()
		end,
		time = function()
			return server.Now
		end,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		NumberRange = roblox.NumberRange,
		BrickColor = roblox.BrickColor,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
	}
	return env
end

function FakeServer:require(path)
	local override = self.Overrides[path]
	if override ~= nil then
		return override
	end
	local cached = self.Modules[path]
	if cached ~= nil then
		return cached
	end
	local file = path .. ".luau"
	local source = fs.readFile(file)
	local bytecode = luau.compile(source, { debugName = file })
	local chunk = luau.load(bytecode, { debugName = file, environment = self:_makeEnv(path) })
	local result = chunk()
	self.Modules[path] = result
	return result
end

-- ===== Kiểm dữ liệu lưu được vào DataStore =====
local function validateStorable(value, path, problems, seen)
	local kind = typeof(value)
	if kind == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			table.insert(problems, path .. " = " .. tostring(value))
		end
	elseif kind == "string" then
		if utf8.len(value) == nil then
			table.insert(problems, path .. ": chuỗi không phải UTF-8")
		end
	elseif kind == "boolean" then
		return
	elseif kind == "table" then
		if seen[value] then
			table.insert(problems, path .. ": bảng tham chiếu vòng")
			return
		end
		seen[value] = true
		local stringKeys, numberKeys, maxIndex = 0, 0, 0
		for key, item in value do
			if typeof(key) == "string" then
				stringKeys += 1
			elseif typeof(key) == "number" and key % 1 == 0 and key >= 1 then
				numberKeys += 1
				maxIndex = math.max(maxIndex, key)
			else
				table.insert(problems, path .. ": khóa lạ " .. tostring(key))
			end
			validateStorable(item, path .. "." .. tostring(key), problems, seen)
		end
		if stringKeys > 0 and numberKeys > 0 then
			table.insert(problems, path .. ": bảng trộn khóa chuỗi và khóa số")
		elseif numberKeys > 0 and maxIndex ~= numberKeys then
			table.insert(problems, path .. ": mảng có lỗ")
		end
		seen[value] = nil
	else
		table.insert(problems, path .. ": kiểu " .. kind .. " không lưu được")
	end
end
FakeServer.validateStorable = function(value)
	local problems = {}
	validateStorable(value, "Data", problems, {})
	return problems
end

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end
FakeServer.deepCopy = deepCopy

-- ===== Dịch vụ Roblox giả =====
function FakeServer:_buildServices()
	local server = self

	self.Heartbeat = newSignal(self)
	local runService = {
		Heartbeat = self.Heartbeat,
		Stepped = newSignal(self),
		RenderStepped = newSignal(self),
		IsServer = function()
			return true
		end,
		IsClient = function()
			return false
		end,
		IsStudio = function()
			return false
		end,
	}

	local players = self:newInstance("Players", { Name = "Players" })
	rawset(players, "PlayerAdded", newSignal(self))
	rawset(players, "PlayerRemoving", newSignal(self))
	rawset(players, "PlayerMembershipChanged", newSignal(self))
	rawset(players, "RespawnTime", FakeServer.RespawnTime)
	rawset(players, "GetPlayers", function()
		return table.clone(server.PlayerList)
	end)
	rawset(players, "GetPlayerByUserId", function(_, userId)
		for _, player in server.PlayerList do
			if player.UserId == userId then
				return player
			end
		end
		return nil
	end)
	self.Players = players

	local replicatedStorage = self:newInstance("ReplicatedStorage", { Name = "ReplicatedStorage" })
	rawset(replicatedStorage, "WaitForChild", function(instance, name)
		if name == "Shared" then
			return pathNode("src/shared")
		end
		return Methods.FindFirstChild(instance, name)
	end)
	self.ReplicatedStorage = replicatedStorage

	local stores = self.DataStores
	local dataStoreService = {
		GetDataStore = function(_, name)
			if server.DataStoreBroken then
				error("DataStore giả đang hỏng")
			end
			stores[name] = stores[name] or { Data = {}, Writes = 0 }
			local backing = stores[name]
			return {
				GetAsync = function(_, key)
					server:wait(FakeServer.DataStoreLatency)
					if server.DataStoreBroken then
						error("DataStore giả đang hỏng")
					end
					return deepCopy(backing.Data[key])
				end,
				UpdateAsync = function(_, key, transform)
					server:wait(FakeServer.DataStoreLatency)
					if server.DataStoreBroken then
						error("DataStore giả đang hỏng")
					end
					local value = transform(deepCopy(backing.Data[key]))
					if value ~= nil then
						local problems = FakeServer.validateStorable(value)
						if #problems > 0 then
							server:recordError(
								"DataStore từ chối dữ liệu: " .. table.concat(problems, "; ")
							)
							error("dữ liệu không lưu được")
						end
						backing.Data[key] = deepCopy(value)
						backing.Writes += 1
					end
					return value
				end,
				SetAsync = function(_, key, value)
					backing.Data[key] = deepCopy(value)
				end,
				IncrementAsync = function(_, key, delta)
					backing.Data[key] = (backing.Data[key] or 0) + (delta or 1)
					return backing.Data[key]
				end,
				RemoveAsync = function(_, key)
					local old = backing.Data[key]
					backing.Data[key] = nil
					return old
				end,
			}
		end,
		GetOrderedDataStore = function(service, name)
			local store = service:GetDataStore("\0ordered:" .. name)
			function store.GetSortedAsync(_, ascending, pageSize)
				local backing = stores["\0ordered:" .. name]
				local entries = {}
				for key, value in backing.Data do
					table.insert(entries, { key = key, value = value })
				end
				table.sort(entries, function(a, b)
					if ascending then
						return a.value < b.value
					end
					return a.value > b.value
				end)
				local page = {}
				for index = 1, math.min(pageSize or 50, #entries) do
					page[index] = entries[index]
				end
				return {
					GetCurrentPage = function()
						return page
					end,
					IsFinished = true,
					AdvanceToNextPageAsync = function() end,
				}
			end
			return store
		end,
		GetRequestBudgetForRequestType = function()
			return 100
		end,
	}

	local guid = 0
	local httpService = {
		GenerateGUID = function()
			guid += 1
			return string.format("guid-%06d", guid)
		end,
		JSONEncode = function(_, value)
			return tostring(value)
		end,
	}

	local tweenService = {
		Create = function()
			return {
				Play = function() end,
				Cancel = function() end,
				Completed = newSignal(server),
			}
		end,
	}

	local collectionService = {
		GetTagged = function(_, tag)
			local result = {}
			for _, instance in server.Tagged[tag] or {} do
				if instance.Parent ~= nil and instance:HasTag(tag) then
					table.insert(result, instance)
				end
			end
			return result
		end,
		HasTag = function(_, instance, tag)
			return instance:HasTag(tag)
		end,
		AddTag = function(_, instance, tag)
			instance:AddTag(tag)
		end,
		GetInstanceAddedSignal = function(_, tag)
			server.TagSignals[tag] = server.TagSignals[tag] or newSignal(server)
			return server.TagSignals[tag]
		end,
		GetInstanceRemovedSignal = function(_, tag)
			return newSignal(server)
		end,
	}

	self.PromptTriggered = newSignal(self)
	local proximityPromptService = {
		PromptTriggered = self.PromptTriggered,
		PromptShown = newSignal(self),
	}

	local marketplaceService = {
		PromptGamePassPurchaseFinished = newSignal(self),
		PromptProductPurchaseFinished = newSignal(self),
		UserOwnsGamePassAsync = function(_, userId, passId)
			server:wait(0.1)
			local owned = server.OwnedPasses[userId]
			return owned ~= nil and owned[passId] == true
		end,
	}
	self.Marketplace = marketplaceService

	local badgeService = {
		Awarded = {},
		AwardBadge = function(service, userId, badgeId)
			server:wait(0.1)
			table.insert(service.Awarded, { UserId = userId, BadgeId = badgeId })
			return true
		end,
		UserHasBadgeAsync = function()
			return false
		end,
		GetBadgeInfoAsync = function()
			return { IsEnabled = true }
		end,
	}

	self.ServicesByName = {
		RunService = runService,
		BadgeService = badgeService,
		TextChatService = self:newInstance("Folder", { Name = "TextChatService" }),
		Chat = self:newInstance("Folder", { Name = "Chat" }),
		StarterGui = self:newInstance("Folder", { Name = "StarterGui" }),
		StarterPlayer = self:newInstance("Folder", { Name = "StarterPlayer" }),
		MessagingService = {
			PublishAsync = function() end,
			SubscribeAsync = function()
				return { Disconnect = function() end }
			end,
		},
		-- MemoryStore giả tối giản (chợ người chơi dùng SortedMap làm chỉ mục tin đăng)
		MemoryStoreService = {
			GetSortedMap = function(_, name)
				server.SortedMaps = server.SortedMaps or {}
				local map = server.SortedMaps[name]
				if map then
					return map
				end
				map = { Items = {} }
				function map:SetAsync(key, value, _, sortKey)
					self.Items[key] = { key = key, value = value, sortKey = sortKey or 0 }
					return true
				end
				function map:RemoveAsync(key)
					self.Items[key] = nil
				end
				function map:GetAsync(key)
					local item = self.Items[key]
					return item and item.value
				end
				function map:GetRangeAsync(_, count, lower)
					local list = {}
					for _, item in self.Items do
						table.insert(list, item)
					end
					table.sort(list, function(a, b)
						if a.sortKey ~= b.sortKey then
							return a.sortKey < b.sortKey
						end
						return a.key < b.key
					end)
					local out = {}
					for _, item in list do
						if
							not lower
							or item.sortKey > lower.sortKey
							or (item.sortKey == lower.sortKey and item.key > lower.key)
						then
							table.insert(out, { key = item.key, value = item.value, sortKey = item.sortKey })
							if #out >= count then
								break
							end
						end
					end
					return out
				end
				server.SortedMaps[name] = map
				return map
			end,
		},
		Players = players,
		ReplicatedStorage = replicatedStorage,
		DataStoreService = dataStoreService,
		HttpService = httpService,
		TweenService = tweenService,
		CollectionService = collectionService,
		ProximityPromptService = proximityPromptService,
		MarketplaceService = marketplaceService,
		Workspace = self.Workspace,
		ServerStorage = self:newInstance("Folder", { Name = "ServerStorage" }),
		Lighting = self:newInstance("Folder", { Name = "Lighting" }),
		SoundService = self:newInstance("Folder", { Name = "SoundService" }),
		Debris = {
			AddItem = function(_, instance, lifetime)
				server:schedule(lifetime or 10, function()
					instance:Destroy()
				end)
			end,
		},
	}

	self.Game = {
		GetService = function(_, name)
			local service = server.ServicesByName[name]
			if service then
				return service
			end
			error("FakeServer: chưa có dịch vụ giả " .. tostring(name), 2)
		end,
		BindToClose = function(_, fn)
			table.insert(server.CloseHandlers, fn)
		end,
		PlaceId = 0,
		JobId = "fake",
	}

	-- task / os / Random theo đồng hồ ảo
	self.Task = {
		wait = function(seconds)
			return server:wait(seconds)
		end,
		spawn = function(fn, ...)
			return server:spawn(fn, ...)
		end,
		defer = function(fn, ...)
			return server:schedule(0, fn, ...)
		end,
		delay = function(seconds, fn, ...)
			return server:schedule(seconds, fn, ...)
		end,
		cancel = function(co)
			server.Cancelled[co] = true
		end,
	}
	self.Os = setmetatable({
		clock = function()
			return server.Now
		end,
		time = function(t)
			if t then
				return os.time(t)
			end
			return math.floor(server.TimeBase + server.Now)
		end,
	}, { __index = os })

	local seedCounter = self.Seed
	self.RandomLib = {
		new = function(seed)
			seedCounter = (seedCounter * 69621 + 12345) % 2147483647
			local state = math.floor(seed or seedCounter) % 2147483647
			if state <= 0 then
				state = 1
			end
			local function nextUnit()
				state = (state * 48271) % 2147483647
				return (state - 1) / 2147483646
			end
			return {
				NextNumber = function(_, min, max)
					local x = nextUnit()
					if min then
						return min + (max - min) * x
					end
					return x
				end,
				NextInteger = function(_, a, b)
					return a + math.min(b - a, math.floor(nextUnit() * (b - a + 1)))
				end,
			}
		end,
	}
end

-- ===== Bản đồ giả =====
FakeServer.Stands = {} -- [destination] = CFrame chỗ đứng (mặt đất)

local ZONES = {
	{ Id = "Harbor", Center = Vector3.new(0, -10, 100) },
	{ Id = "OpenSea", Center = Vector3.new(1000, -10, 100) },
	{ Id = "Abyss", Center = Vector3.new(2000, -10, 100) },
}

local OBJECTS = {
	{ Tag = "ShopNPC", Destination = "Shop", Interaction = "Shop", Position = Vector3.new(-300, 3, 0) },
	{ Tag = "QuestNPC", Destination = "Quest", Interaction = "Quest", Position = Vector3.new(-300, 3, 80) },
	{
		Tag = "CraftStation",
		Destination = "Craft",
		Interaction = "Craft",
		Position = Vector3.new(-300, 3, -80),
	},
	{
		Tag = "Outhouse",
		Destination = "Outhouse",
		Interaction = "Outhouse",
		Position = Vector3.new(-400, 3, 0),
	},
	{ Tag = "Wheat", Destination = "Wheat", Interaction = "Wheat", Position = Vector3.new(-400, 3, 80) },
	{ Tag = "Wheat", Interaction = "Wheat", Position = Vector3.new(-406, 3, 80), Name = "Wheat2" },
	{ Tag = "Wheat", Interaction = "Wheat", Position = Vector3.new(-412, 3, 80), Name = "Wheat3" },
	{
		Tag = "TrainingFacility",
		Destination = "Training_Gym",
		Interaction = "Training",
		Position = Vector3.new(-500, 3, 0),
		FacilityId = "Gym",
	},
	{
		Tag = "TrainingFacility",
		Destination = "Training_Dojo",
		Interaction = "Training",
		Position = Vector3.new(-500, 3, 80),
		FacilityId = "Dojo",
	},
	{
		Tag = "TrainingFacility",
		Destination = "Training_Meditation",
		Interaction = "Training",
		Position = Vector3.new(-500, 3, -80),
		FacilityId = "Meditation",
	},
}

FakeServer.SpawnPosition = Vector3.new(-300, 3.2, -160)

function FakeServer:_tagAdded(instance, tag)
	self.Tagged[tag] = self.Tagged[tag] or {}
	table.insert(self.Tagged[tag], instance)
	local signal = self.TagSignals[tag]
	if signal then
		signal:Fire(instance)
	end
end

function FakeServer:_buildWorld()
	local map = self:newInstance("Model", { Name = "Map" })
	map.Parent = self.Workspace
	self.Map = map
	self.Prompts = {} -- [Interaction] = { prompt, ... }
	local stands = {}
	self.Stands = stands

	local function teleportPoint(destination, cframe)
		local point = self:newInstance("Part", { Name = "TP_" .. destination, CFrame = cframe })
		point:SetAttribute("Destination", destination)
		point.Parent = map
		point:AddTag("TeleportPoint")
		stands[destination] = cframe
	end

	for _, zone in ZONES do
		local part = self:newInstance("Part", {
			Name = "Zone_" .. zone.Id,
			CFrame = CFrame.new(zone.Center),
			Size = Vector3.new(200, 20, 120),
			CanCollide = false,
		})
		part:SetAttribute("ZoneId", zone.Id)
		part.Parent = map
		part:AddTag("FishingZone")
		-- Đứng trên cầu cảng ở mép nam, quay mặt ra biển (+Z)
		local stand = Vector3.new(zone.Center.X, 0, 30)
		teleportPoint("Fishing_" .. zone.Id, CFrame.lookAt(stand, stand + Vector3.new(0, 0, 1)))
	end

	for _, object in OBJECTS do
		local model = self:newInstance("Model", { Name = object.Name or object.Tag })
		local root = self:newInstance("Part", {
			Name = "Root",
			CFrame = CFrame.new(object.Position),
			Size = Vector3.new(4, 6, 4),
		})
		root.Parent = model
		model.PrimaryPart = root
		if object.FacilityId then
			model:SetAttribute("FacilityId", object.FacilityId)
		end
		local prompt = self:newInstance("ProximityPrompt", { Name = "Prompt" })
		prompt:SetAttribute("Interaction", object.Interaction)
		if object.FacilityId then
			prompt:SetAttribute("FacilityId", object.FacilityId)
		end
		prompt.Parent = root
		model.Parent = map
		model:AddTag(object.Tag)
		self.Prompts[object.Interaction] = self.Prompts[object.Interaction] or {}
		table.insert(self.Prompts[object.Interaction], prompt)
		if object.Destination then
			local ground = Vector3.new(object.Position.X, 0, object.Position.Z - 8)
			teleportPoint(
				object.Destination,
				CFrame.lookAt(ground, Vector3.new(object.Position.X, 0, object.Position.Z))
			)
		end
	end
end

-- ===== Người chơi =====
function FakeServer:_spawnCharacter(player)
	local character = self:newInstance("Model", { Name = player.Name })
	local humanoid = self:newInstance("Humanoid", { Name = "Humanoid" })
	humanoid.Parent = character
	local root = self:newInstance("Part", {
		Name = "HumanoidRootPart",
		Size = Vector3.new(2, 2, 1),
		CFrame = CFrame.new(FakeServer.SpawnPosition),
	})
	root.Parent = character
	character.PrimaryPart = root
	character.Parent = self.Workspace
	rawset(player, "Character", character)
	player.CharacterAdded:Fire(character)
	return character
end

function FakeServer:_humanoidDied(humanoid)
	local character = humanoid.Parent
	for _, player in self.PlayerList do
		if player.Character == character then
			table.insert(self.Deaths, { Player = player, At = self.Now })
			self:schedule(FakeServer.RespawnTime, function()
				if player.Parent and player.Character == character then
					character:Destroy()
					self:_spawnCharacter(player)
				end
			end)
		end
	end
end

-- Thêm một người chơi (giống Roblox: PlayerAdded rồi nhân vật xuất hiện). Trả về player.
function FakeServer:addPlayer(options)
	options = options or {}
	self.NextUserId += 1
	local userId = options.UserId or self.NextUserId
	local player = self:newInstance("Player", { Name = options.Name or ("Bot" .. userId) })
	rawset(player, "UserId", userId)
	rawset(player, "DisplayName", player.Name)
	rawset(player, "LocaleId", options.LocaleId or "vi-vn")
	rawset(player, "MembershipType", roblox.Enum.MembershipType.None)
	rawset(player, "CharacterAdded", newSignal(self))
	rawset(player, "CharacterRemoving", newSignal(self))
	rawset(player, "Kick", function(_, message)
		rawset(player, "KickMessage", message or "")
	end)
	player.Parent = self.Players
	table.insert(self.PlayerList, player)
	self.Inbox[player] = {}
	self.Players.PlayerAdded:Fire(player)
	self:_spawnCharacter(player)
	self:flush()
	-- chờ tải dữ liệu (DataStore giả có độ trễ)
	self:advance(FakeServer.DataStoreLatency * 2 + 0.1)
	return player
end

-- Người chơi rời game (PlayerRemoving -> gỡ khỏi Players, nhân vật bị xóa)
function FakeServer:removePlayer(player)
	self.Players.PlayerRemoving:Fire(player)
	local index = table.find(self.PlayerList, player)
	if index then
		table.remove(self.PlayerList, index)
	end
	local character = player.Character
	player.Parent = nil
	if character then
		character:Destroy()
	end
	self:flush()
	-- chờ lưu xong
	self:advance(FakeServer.DataStoreLatency * 2 + 0.1)
end

-- Dữ liệu đã lưu trong DataStore giả của người chơi (bản sao)
function FakeServer:savedData(player)
	local Config = self:require("src/shared/Config")
	local store = self.DataStores[Config.DataStoreName]
	return store and store.Data["Player_" .. player.UserId]
end

-- Giá trị gửi qua RemoteEvent được (Roblox làm rơi khóa của bảng trộn, cắt mảng ở lỗ đầu tiên,
-- không gửi được hàm / thread / bảng có metatable)
local SENDABLE = {
	["nil"] = true,
	boolean = true,
	number = true,
	string = true,
	Vector3 = true,
	Vector2 = true,
	CFrame = true,
	Color3 = true,
	EnumItem = true,
	UDim2 = true,
}
local function remoteProblems(value, path, problems, depth)
	local kind = typeof(value)
	if SENDABLE[kind] then
		return
	end
	if kind ~= "table" then
		table.insert(problems, path .. ": kiểu " .. kind)
		return
	end
	if rawget(value, "__p") then
		return -- Instance giả
	end
	if getmetatable(value) ~= nil then
		table.insert(problems, path .. ": bảng có metatable")
		return
	end
	if depth > 30 then
		table.insert(problems, path .. ": lồng quá sâu")
		return
	end
	local stringKeys, numberKeys, maxIndex = 0, 0, 0
	for key, item in value do
		if typeof(key) == "string" then
			stringKeys += 1
		elseif typeof(key) == "number" and key % 1 == 0 and key >= 1 then
			numberKeys += 1
			maxIndex = math.max(maxIndex, key)
		else
			table.insert(problems, path .. ": khóa " .. typeof(key))
		end
		remoteProblems(item, path .. "." .. tostring(key), problems, depth + 1)
	end
	if stringKeys > 0 and numberKeys > 0 then
		table.insert(problems, path .. ": bảng trộn khóa chuỗi và số")
	elseif numberKeys > 0 and maxIndex ~= numberKeys then
		table.insert(problems, path .. ": mảng có lỗ")
	end
end

-- ===== Client <-> server =====
function FakeServer:_deliver(player, remoteName, ...)
	local inbox = self.Inbox[player]
	if not inbox then
		return
	end
	local problems = {}
	for index = 1, select("#", ...) do
		remoteProblems((select(index, ...)), remoteName .. "[" .. index .. "]", problems, 0)
	end
	if #problems > 0 then
		self:recordError("gửi xuống client không được: " .. table.concat(problems, "; "))
	end
	local message = { Remote = remoteName, Args = table.pack(...), At = self.Now }
	message.Event = message.Args[1]
	message.Payload = message.Args[2]
	table.insert(inbox, message)
	local listener = self.Listeners[player]
	if listener then
		self:schedule(FakeServer.Latency, function()
			local ok, err = xpcall(listener, debug.traceback, message)
			if not ok then
				self:recordError("bot: " .. tostring(err))
			end
		end)
	end
end

-- Client gửi remote lên server (đi qua Net.onServerEvent thật)
function FakeServer:fire(player, remoteName, ...)
	local folder = self.ReplicatedStorage:FindFirstChild("Remotes")
	local remote = folder and folder:FindFirstChild(remoteName)
	if not remote then
		error("FakeServer: không có remote " .. tostring(remoteName), 2)
	end
	remote.OnServerEvent:Fire(player, ...)
	self:flush()
end

-- Bấm ProximityPrompt (tương tác) gần nhất có Interaction này
function FakeServer:trigger(player, interaction, index)
	local prompts = self.Prompts[interaction]
	assert(prompts, "không có prompt " .. tostring(interaction))
	local prompt = prompts[index or 1]
	self.PromptTriggered:Fire(prompt, player)
	self:flush()
	return prompt
end

-- Đặt nhân vật tới một chỗ (giả lập người chơi tự đi bộ). destination: tên trong Stands hoặc Vector3 / CFrame
function FakeServer:moveTo(player, destination, facing)
	local character = player.Character
	if not character then
		return false
	end
	local cframe
	if typeof(destination) == "string" then
		cframe = self.Stands[destination]
		assert(cframe, "không có chỗ đứng " .. destination)
	elseif typeof(destination) == "Vector3" then
		cframe = CFrame.lookAt(destination, facing or (destination + Vector3.new(0, 0, 1)))
		cframe = cframe - Vector3.new(0, 3.2, 0)
	else
		cframe = destination
	end
	character:PivotTo(cframe + Vector3.new(0, 3.2, 0))
	return true
end

function FakeServer:messages(player, remoteName, eventName, since)
	local result = {}
	for _, message in self.Inbox[player] or {} do
		if
			(remoteName == nil or message.Remote == remoteName)
			and (eventName == nil or message.Event == eventName)
			and (since == nil or message.At >= since)
		then
			table.insert(result, message)
		end
	end
	return result
end

function FakeServer:lastMessage(player, remoteName, eventName, since)
	local list = self:messages(player, remoteName, eventName, since)
	return list[#list]
end

-- Đóng server: gọi BindToClose
function FakeServer:shutdown()
	for _, handler in self.CloseHandlers do
		self:spawn(handler)
	end
	self:advance(2)
end

-- ===== Khởi động =====
local function readOrder()
	local source = fs.readFile("src/server/Main.server.luau")
	local block = string.match(source, "local ORDER = (%b{})")
	assert(block, "không đọc được ORDER trong Main.server.luau")
	local order = {}
	for name in string.gmatch(block, '"([%w_]+)"') do
		table.insert(order, name)
	end
	return order
end
FakeServer.readOrder = readOrder

function FakeServer.new(options)
	options = options or {}
	local self = setmetatable({
		Now = 0,
		Dt = options.Dt or 0.1,
		TimeBase = options.TimeBase or 1764964800, -- 03:00 giờ VN: cách xa khung Boss Thế Giới (12:45)
		Seed = options.Seed or 12345,
		Queue = Heap.new(),
		Waiting = {},
		Cancelled = {},
		Errors = {},
		Warnings = {},
		Modules = {},
		Overrides = {},
		Tagged = {},
		TagSignals = {},
		PlayerList = {},
		Inbox = {},
		Listeners = {},
		Deaths = {},
		DataStores = options.DataStores or {},
		OwnedPasses = {}, -- [UserId] = { [passId] = true } (Game Pass giả)
		CloseHandlers = {},
		NextUserId = options.FirstUserId or 1000,
		Verbose = options.Verbose,
	}, FakeServer)
	self.Workspace = self:newInstance("Workspace", { Name = "Workspace" })
	local server = self
	rawset(self.Workspace, "GetServerTimeNow", function()
		return server.TimeBase + server.Now -- giờ server (giây, có phần lẻ) theo thời gian ảo
	end)
	self:_buildServices()
	self:_buildWorld()

	-- Đồ họa / dựng map phía server: thay bằng module rỗng
	for _, path in
		{
			"src/server/Visuals/FishingVisuals",
			"src/server/Visuals/FishVisuals",
			"src/server/Visuals/FishBuilder",
			"src/server/World/MapBuilder",
			"src/server/World/Environment", -- trời đỏ / sóng lớn khi có Boss Thế Giới
		}
	do
		self.Overrides[path] = stubModule()
	end
	-- Boss Thế Giới chạy theo giờ thật (TimeBase rơi vào khung giờ boss thì cá thường không cắn câu):
	-- tắt mặc định, kịch bản boss bật bằng FakeServer.new({ WorldBoss = true })
	self:require("src/shared/Config").WorldBoss.Enabled = options.WorldBoss == true
	for path, module in options.Overrides or {} do
		self.Overrides[path] = module
	end

	local Net = self:require("src/shared/Net")
	Net.setupServer()
	self.Net = Net

	local order = readOrder()
	local services = {}
	for _, name in order do
		services[name] = self:require("src/server/Services/" .. name)
	end
	self.Services = services
	self.Order = order
	for _, name in order do
		local service = services[name]
		if service.Init then
			service:Init(services)
		end
	end
	if services.WorldService and services.WorldService.Start then
		services.WorldService:Start()
	end
	for _, name in order do
		local service = services[name]
		if name ~= "WorldService" and service.Start then
			self:spawn(service.Start, service)
		end
	end
	self:flush()
	return self
end

return FakeServer
