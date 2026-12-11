-- Net: khai báo tập trung các RemoteEvent nối client <-> server.
-- Server tạo các RemoteEvent trong ReplicatedStorage.Remotes; client chờ chúng xuất hiện.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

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
}

-- Server -> Client
Net.ServerToClient = {
	"State", -- toàn bộ dữ liệu người chơi + chỉ số phái sinh
	"Notify", -- thông báo ngắn (text, kind)
	"Fishing", -- sự kiện câu cá (eventName, payload)
	"Combat", -- sự kiện giao tranh (eventName, payload)
	"World", -- sự kiện thế giới: thu hoạch phân thải / lúa mì (eventName, payload)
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
local buckets = {} -- [player][name] = { Count, WindowStart }

local function allow(player, name)
	local limit = Net.ClientToServer[name] or 10
	local perPlayer = buckets[player]
	if not perPlayer then
		perPlayer = {}
		buckets[player] = perPlayer
	end
	local now = os.clock()
	local bucket = perPlayer[name]
	if not bucket or now - bucket.WindowStart >= 1 then
		perPlayer[name] = { Count = 1, WindowStart = now }
		return true
	end
	bucket.Count += 1
	return bucket.Count <= limit
end

-- Đăng ký xử lý một sự kiện từ client. Lỗi trong handler được bắt lại để không làm hỏng server.
function Net.onServerEvent(name, handler)
	assert(Net.ClientToServer[name], "Chưa khai báo remote: " .. tostring(name))
	Net.event(name).OnServerEvent:Connect(function(player, ...)
		if not allow(player, name) then
			return
		end
		local ok, err = pcall(handler, player, ...)
		if not ok then
			warn(string.format("[Net] Lỗi khi xử lý %s từ %s: %s", name, player.Name, tostring(err)))
		end
	end)
end

function Net.clearPlayer(player)
	buckets[player] = nil
end

function Net.fireClient(name, player, ...)
	Net.event(name):FireClient(player, ...)
end

-- ===== Phía client =====
function Net.fireServer(name, ...)
	Net.event(name):FireServer(...)
end

function Net.onClientEvent(name, handler)
	return Net.event(name).OnClientEvent:Connect(handler)
end

return Net
