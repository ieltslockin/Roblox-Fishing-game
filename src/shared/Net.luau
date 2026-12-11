-- Net: khai báo tập trung các RemoteEvent nối client <-> server.
-- Server tạo các RemoteEvent trong ReplicatedStorage.Remotes; client chờ chúng xuất hiện.
--
-- BẢO MẬT (xem docs/GAME_DESIGN.md mục "Bảo mật"): mọi luật chơi chạy ở server, client chỉ gửi "ý định".
-- Net.onServerEvent bọc mọi handler bằng 3 lớp trước khi gọi:
--   1. Giới hạn tần suất (RateLimit): theo từng remote (số trong ClientToServer = lần/giây) + giới hạn chung.
--   2. Lọc tham số (Guard.safeArgs): số tham số tối đa, NaN / ±vô cực, chuỗi quá dài, Instance, bảng lạ...
--   3. pcall: lỗi trong handler không làm hỏng server.
-- Handler vẫn phải tự kiểm giá trị cụ thể (id có tồn tại, đứng đúng chỗ, đúng trạng thái, đủ tiền...).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Guard = require(script.Parent.Guard)
local RateLimit = require(script.Parent.RateLimit)

local Net = {}

local FOLDER_NAME = "Remotes"

-- Client -> Server (kèm giới hạn số lần gọi mỗi giây để chống spam)
Net.ClientToServer = {
	RequestState = 2,
	AttachBait = 5,
	ThrowGroundBait = 3,
	Cast = 5,
	CancelFishing = 5,
	ReelResult = 3,
	UseSkill = 20,
	Dodge = 20,
	UsePotion = 5,
	FleeFight = 3,
	AllocateStat = 20,
	EquipItem = 5,
	Buy = 8,
	SellFish = 10,
	SellItem = 10,
	GutFish = 10,
	Craft = 10,
	StartTraining = 3,
	CancelTraining = 3,
	BuyEssence = 10,
	UpgradeSkill = 10,
	RepairRod = 3,
	AcceptQuest = 3,
	TurnInQuest = 3,
	SetLanguage = 3,
	Teleport = 2,
	AutoFish = 4, -- chạm / bấm vào mặt nước: tự rải mồi nền, gắn mồi, thả câu
	TutorialStart = 2,
	TutorialSkip = 2,
	ClaimDaily = 2, -- nhận quà điểm danh hôm nay
	SetSetting = 10, -- (khóa, giá trị) đổi một cài đặt (kéo thanh âm lượng gửi khá dày)
	DevCommand = 5, -- bảng thử của chủ game (server kiểm quyền ở mọi lệnh)
	NpcHit = 5, -- ("Punch" | "Kick") đánh Ông Tám Mỏ Hỗn đứng gần (NpcFunService)
	-- Chợ người chơi (MarketService)
	MarketBrowse = 3, -- (loại, bậc, giá từ, giá đến, trang, cách xếp)
	MarketPost = 1, -- (itemId, số lượng, giá ngọc)
	MarketBuy = 2, -- (listingId, giá ngọc đã thấy)
	MarketCancel = 2, -- (listingId)
	MarketClaim = 1, -- (listingId | "ALL"): nhận lại đồ hết hạn / làm mới tin của tôi
}

-- Giới hạn chung: tổng số lần gọi mọi remote của một người chơi mỗi giây
Net.GlobalRateLimit = 60

-- Remote được nhận bảng (các remote khác gửi bảng sẽ bị từ chối)
Net.AllowTables = {
	ReelResult = true, -- danh sách bước nhấp nhả (ReelSim.validateToggles kiểm chi tiết)
}

-- Số tham số tối đa của mỗi remote (mặc định Net.DefaultMaxArgs)
Net.DefaultMaxArgs = 3
Net.MaxArgs = {
	MarketBrowse = 6,
}

-- Server -> Client
Net.ServerToClient = {
	"State", -- toàn bộ dữ liệu người chơi + chỉ số phái sinh
	"Notify", -- thông báo ngắn (text, kind)
	"Fishing", -- sự kiện câu cá (eventName, payload)
	"Combat", -- sự kiện giao tranh (eventName, payload)
	"World", -- sự kiện thế giới: thu hoạch phân thải / lúa mì (eventName, payload)
	"WorldBoss", -- Boss Thế Giới: phát cho MỌI client (eventName, payload) — xem WorldBossService
	"Market", -- chợ người chơi (eventName, payload): "Browse" | "Done"
}

local folder

local function getFolder()
	if folder then
		return folder
	end
	if RunService:IsServer() then
		folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end
	else
		folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	end
	return folder
end

function Net.setupServer()
	local remotes = getFolder()
	local function ensure(name)
		if not remotes:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = remotes
		end
	end
	for name in Net.ClientToServer do
		ensure(name)
	end
	for _, name in Net.ServerToClient do
		ensure(name)
	end
end

function Net.event(name)
	return getFolder():WaitForChild(name)
end

-- ===== Phía server =====
Net.Limiter = RateLimit.new({
	Limits = Net.ClientToServer,
	Default = 10,
	Global = Net.GlobalRateLimit,
})

local lastWarn = {} -- [player] = os.clock() lần ghi cảnh báo gần nhất (tránh spam log)

local function reject(player, name, reason)
	local now = os.clock()
	if not lastWarn[player] or now - lastWarn[player] >= 10 then
		lastWarn[player] = now
		warn(string.format("[Net] Bỏ qua %s từ %s: %s", name, player.Name, reason))
	end
end

-- Kiểm tra một lần gọi remote (tách riêng để test được): trả về true nếu được chuyển cho handler
function Net.screen(player, name, args)
	if not Net.Limiter:allow(player, name) then
		reject(player, name, "gọi quá nhanh")
		return false
	end
	if not Guard.safeArgs(args, Net.MaxArgs[name] or Net.DefaultMaxArgs, Net.AllowTables[name] == true) then
		reject(player, name, "tham số không hợp lệ")
		return false
	end
	return true
end

-- Đăng ký xử lý một sự kiện từ client. Lỗi trong handler được bắt lại để không làm hỏng server.
function Net.onServerEvent(name, handler)
	assert(Net.ClientToServer[name], "Chưa khai báo remote: " .. tostring(name))
	Net.event(name).OnServerEvent:Connect(function(player, ...)
		local args = table.pack(...)
		if not Net.screen(player, name, args) then
			return
		end
		local ok, err = pcall(handler, player, table.unpack(args, 1, args.n))
		if not ok then
			warn(string.format("[Net] Lỗi khi xử lý %s từ %s: %s", name, player.Name, tostring(err)))
		end
	end)
end

function Net.clearPlayer(player)
	Net.Limiter:clear(player)
	lastWarn[player] = nil
end

function Net.fireClient(name, player, ...)
	Net.event(name):FireClient(player, ...)
end

function Net.fireAllClients(name, ...)
	Net.event(name):FireAllClients(...)
end

-- ===== Phía client =====
function Net.fireServer(name, ...)
	Net.event(name):FireServer(...)
end

function Net.onClientEvent(name, handler)
	return Net.event(name).OnClientEvent:Connect(handler)
end

return Net
