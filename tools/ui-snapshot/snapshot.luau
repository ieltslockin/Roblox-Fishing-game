-- Chụp giao diện bước 1 (Lune): dựng toàn bộ giao diện client trong môi trường Roblox giả,
-- mở lần lượt từng cửa sổ và ghi cây GUI ra JSON (bước 2 trong shoot.js vẽ JSON thành ảnh).
--
--   lune run tools/ui-snapshot/snapshot <rộng> <cao> <touch:0|1> <thư mục ra> [hồ sơ: rich|new] [lọc tên cảnh]
--
-- Chạy từ thư mục gốc của repo.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Runtime = require("./runtime")
local Fixtures = require("./fixtures")
local Serialize = require("./serialize")
local Scenes = require("./scenes")

local width = tonumber(process.args[1]) or 1920
local height = tonumber(process.args[2]) or 1080
local touch = process.args[3] == "1"
local outDir = process.args[4] or "tools/ui-snapshot/out/json"
local profile = process.args[5] or "rich"
local filter = process.args[6]

Runtime.setup({
	Viewport = roblox.Vector2.new(width, height),
	Touch = touch,
	Inset = 58,
	ReducedMotion = true, -- ảnh tĩnh: tắt nảy / lắc, cửa sổ hiện ngay trạng thái cuối
})

-- Hình ảnh 3D & cutscene không phải việc của phiên này: thay bằng module rỗng
Runtime.Stubs["src/client/Visuals/"] = Runtime.nopModule
Runtime.Stubs["CutsceneController"] = function()
	local stub = Runtime.nopModule()
	rawset(stub, "Init", nil)
	rawset(stub, "Start", nil)
	rawset(stub, "IsPlaying", function()
		return false
	end)
	return stub
end

local Shared = Runtime.Services.ReplicatedStorage.Shared
local Net = Runtime.require(Shared.Net)
for name in Net.ClientToServer do
	Runtime.addRemote(name)
end
for _, name in Net.ServerToClient do
	Runtime.addRemote(name)
end

-- Server giả: trả State khi client xin
local payload = Fixtures.build(Runtime, profile)
Runtime.Payload = payload
Runtime.OnFireServer = function(name)
	if name == "RequestState" then
		Runtime.task.defer(function()
			Runtime.fireClient("State", payload)
		end)
	end
end

-- Nhân vật giả (để thanh máu có số): Model + Humanoid + HumanoidRootPart
do
	local character = Runtime.newInstance("Model", Runtime.Player.Name)
	local humanoid = Runtime.newInstance("Humanoid", "Humanoid")
	local maxHp = payload.Derived and payload.Derived.MaxHP or 100
	humanoid.MaxHealth = maxHp
	humanoid.Health = math.floor(maxHp * 0.82)
	humanoid.Parent = character
	local root = Runtime.newInstance("Part", "HumanoidRootPart")
	root.Position = roblox.Vector3.new(0, 5, 0)
	root.CFrame = roblox.CFrame.new(0, 5, 0)
	root.Parent = character
	character.PrimaryPart = root
	character.Parent = Runtime.Services.Workspace
	Runtime.Player.Character = character
end

-- Khởi động giống Main.client.luau (chạy chính file đó)
local client = Runtime.ClientFolder
local mainScript = client:FindFirstChild("Main")
local luau = require("@lune/luau")
local mainEnv = table.clone(Runtime.Env)
mainEnv.script = mainScript
local chunk = luau.load(
	luau.compile(fs.readFile("src/client/Main.client.luau"), { debugName = "Main.client" }),
	{ debugName = "Main.client", environment = mainEnv }
)
local mainThread = Runtime.run(chunk)
Runtime.step(6)
if coroutine.status(mainThread) ~= "dead" then
	Runtime.log("LỖI", "Main.client chưa chạy xong:\n" .. debug.traceback(mainThread))
end

local function controllers()
	local result = {}
	for _, module in client.Controllers:GetChildren() do
		result[module.Name] = Runtime.require(module)
	end
	return result
end

local ctx = {
	Runtime = Runtime,
	Controllers = controllers(),
	UIKit = Runtime.require(client.UI.UIKit),
	ItemInfo = Runtime.require(client.UI.ItemInfo),
	Payload = payload,
	Profile = profile,
	Touch = touch,
}

fs.writeDir(outDir)
local index = {}
for _, scene in Scenes.list(profile) do
	if not filter or string.find(scene.Name, filter, 1, true) then
		local before = #Runtime.Log
		if not scene.KeepOpen then
			ctx.UIKit.closeAllWindows()
			Runtime.step(4) -- đóng cửa sổ cũ, toast cũ hết hạn
		end
		if scene.Reset then
			scene.Reset(ctx)
		end
		local ok, err = pcall(scene.Open, ctx)
		if not ok then
			Runtime.log("LỖI", "cảnh " .. scene.Name .. ": " .. tostring(err))
		end
		Runtime.step(scene.Wait or 1)
		local tree = Serialize.playerGui(Runtime, {
			Viewport = { width, height },
			Inset = 58,
			Touch = touch,
			Scene = scene.Name,
			Title = scene.Title,
		})
		fs.writeFile(outDir .. "/" .. scene.Name .. ".json", serde.encode("json", tree))
		table.insert(index, { Name = scene.Name, Title = scene.Title })
		if scene.Cleanup then
			pcall(scene.Cleanup, ctx)
		end
		for i = before + 1, #Runtime.Log do
			Runtime.Log[i] = "[" .. scene.Name .. "] " .. Runtime.Log[i]
		end
	end
end
fs.writeFile(outDir .. "/index.json", serde.encode("json", index))

local errors = 0
for _, line in Runtime.Log do
	if string.find(line, "LỖI") then
		errors += 1
	end
	stdio.ewrite(line .. "\n")
end
print(string.format("%dx%d %s: %d cảnh, %d lỗi", width, height, profile, #index, errors))
