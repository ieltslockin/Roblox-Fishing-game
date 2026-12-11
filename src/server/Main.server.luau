-- Điểm khởi động phía server: nạp các service, gọi Init (đăng ký) rồi Start (chạy).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
Net.setupServer()

local Services = script.Parent:WaitForChild("Services")
local ORDER = {
	"DataService",
	"PlayerService",
	"WorldService",
	"FishingService",
	"CombatService",
	"WorldBossService",
	"CraftingService",
	"TrainingService",
	"TeleportService",
	"ShopService",
	"TutorialService",
	"QuestService",
	"MonetizationService",
	"MarketService",
	"DailyRewardService",
	"SettingsService",
	"BadgeService",
	"LeaderboardService",
	"NpcFunService",
	"DevService",
}

local services = {}
for _, name in ORDER do
	services[name] = require(Services:WaitForChild(name))
end

for _, name in ORDER do
	local service = services[name]
	if service.Init then
		service:Init(services)
	end
end

-- WorldService dựng map trước khi người chơi vào
if services.WorldService.Start then
	services.WorldService:Start()
end
for _, name in ORDER do
	local service = services[name]
	if name ~= "WorldService" and service.Start then
		task.spawn(service.Start, service)
	end
end

print("[Server] Game câu cá đã khởi động")
