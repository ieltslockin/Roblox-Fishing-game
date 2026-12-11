-- DevService: bảng thử cho chủ game. CHỈ dùng được trong Studio hoặc với UserId trong Config.Dev.Admins.
-- Server kiểm lại quyền ở MỌI lệnh (client chỉ ẩn / hiện nút cho gọn, không phải lớp bảo vệ).
-- Lệnh: Coins, Level, Items, FinishTraining, SkipTutorial, Reset, BossNow (gọi Boss Thế Giới ngay),
-- BossSkip (boss đang có thì cho bỏ đi, chưa có thì bỏ qua lần kế tiếp).

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local RetentionData = require(Shared.RetentionData)
local TutorialData = require(Shared.TutorialData)

local DevService = {}

local services

function DevService:IsAllowed(player)
	return RetentionData.isDevAllowed(player.UserId, RunService:IsStudio())
end

local commands = {}

function commands.Coins(player)
	services.PlayerService:Give(player, "Coins", Config.Dev.Coins)
end

function commands.Level(player, data)
	if data.Level < Config.MaxLevel then
		services.PlayerService:AddXP(player, Formulas.xpToNext(data.Level) - data.XP)
	end
end

function commands.Items(player)
	for itemId, count in Config.Dev.ItemBundle do
		if ItemData.ById[itemId] then
			services.PlayerService:AddItem(player, itemId, count)
		end
	end
end

function commands.FinishTraining(player, data)
	local active = data.Training.Active
	if not active then
		services.PlayerService:NotifyT(player, "Error", "Retention.DevNoTraining")
		return false
	end
	-- TrainingService hoàn tất buổi tập ở nhịp kế tiếp (không cần đứng gần nơi tập)
	active.Elapsed = Config.Training.Duration
	services.PlayerService:Changed(player)
end

function commands.SkipTutorial(player, data)
	local tutorial = data.Tutorial
	if tutorial.Done then
		return
	end
	tutorial.Done = true
	tutorial.Skipped = true
	tutorial.Started = true
	tutorial.Progress = 0
	tutorial.Step = #TutorialData.Steps + 1
	services.PlayerService:Changed(player)
	Net.fireClient("World", player, "TutorialStep", { Step = tutorial.Step, Done = true })
end

function commands.BossNow(player)
	if not services.WorldBossService:DevSummon() then
		services.PlayerService:NotifyT(player, "Info", "WorldBoss.Appeared")
		return false
	end
end

function commands.BossSkip(player)
	if not services.WorldBossService:DevSkip() then
		services.PlayerService:NotifyT(player, "Error", "WorldBoss.DevNotActive")
		return false
	end
end

-- Đặt lại dữ liệu về như người mới (giữ lịch sử giao dịch Robux và cài đặt)
function commands.Reset(player, data)
	local fresh = services.DataService.makeTemplate()
	fresh.Receipts = data.Receipts or fresh.Receipts
	fresh.Settings = data.Settings or fresh.Settings
	for key in data do
		data[key] = nil
	end
	for key, value in fresh do
		data[key] = value
	end
	services.PlayerService:Changed(player, true)
	-- cho mọi service chạy lại bước "vừa tải xong" (dựng lại hướng dẫn, nhiệm vụ, huy hiệu...)
	services.PlayerService.Events.Loaded:Fire(player)
end

local function onCommand(player, name)
	if not DevService:IsAllowed(player) then
		services.PlayerService:NotifyT(player, "Error", "Retention.DevDenied")
		return
	end
	local data = services.PlayerService:GetData(player)
	local command = type(name) == "string" and commands[name]
	if not data or not command then
		return
	end
	if command(player, data) ~= false then
		services.PlayerService:NotifyT(player, "Info", "Retention.DevDone", name)
	end
end

function DevService:Init(allServices)
	services = allServices
	Net.onServerEvent("DevCommand", onCommand)
	-- Chỉ để client biết có nên hiện nút hay không
	services.PlayerService.Events.Loaded:Connect(function(player)
		player:SetAttribute("DevPanel", self:IsAllowed(player))
	end)
end

return DevService
