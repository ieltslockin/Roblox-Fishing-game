-- DevService: bảng thử cho chủ game. CHỈ dùng được trong Studio hoặc với UserId trong Config.Dev.Admins.
-- Server kiểm lại quyền ở MỌI lệnh (client chỉ ẩn / hiện nút cho gọn, không phải lớp bảo vệ).
-- Lệnh: Coins, Level, Items, FinishTraining, SkipTutorial, Reset, BossNow (gọi Boss Thế Giới ngay),
-- BossSkip (boss đang có thì cho bỏ đi, chưa có thì bỏ qua lần kế tiếp),
-- Scene <id> (chế độ quay phim: dựng sẵn cảnh trong Shared/FilmScenes).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FilmScenes = require(Shared.FilmScenes)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local NpcFunRules = require(Shared.NpcFunRules)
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

-- ===== Chế độ quay phim: dựng sẵn từng cảnh (Shared/FilmScenes) =====
local DECK = 0.5 -- mặt sàn cầu tàu (World/Harbor.DeckTop)
local PIER_EDGE = 5.2 -- đứng sát mép cầu tàu (nửa bề rộng 7, chừa 1.8)

local function ground(x, z, lookX, lookZ)
	local position = Vector3.new(x, DECK, z)
	return CFrame.lookAt(position, Vector3.new(lookX, DECK, lookZ))
end

-- Chỗ đứng quanh Ông Tám (tính theo Home của NPC: gốc thân cao 3 stud trên sàn, mặt quay vào giữa cầu tàu)
local function tamStands()
	local model = CollectionService:GetTagged(NpcFunRules.Tag)[1]
	local home = model and model:GetAttribute("Home")
	if typeof(home) ~= "CFrame" then
		return nil
	end
	local feet = home.Position - Vector3.new(0, 3, 0)
	local front = feet + home.LookVector * 4.5
	local side = feet - home.RightVector * 6.5
	local water = side - home.LookVector * 20
	return {
		Front = CFrame.lookAt(front, Vector3.new(feet.X, front.Y, feet.Z)),
		Side = CFrame.lookAt(side, Vector3.new(water.X, side.Y, water.Z)),
	}
end

local function bossStand(index)
	local boss = Config.WorldBoss.Position
	local x = boss.X + ((index - 1) % 5 - 2) * 4
	return ground(x, -PIER_EDGE, boss.X, boss.Z)
end

local function giveAll(player, bundle)
	for itemId, count in bundle do
		if ItemData.ById[itemId] then
			services.PlayerService:AddItem(player, itemId, count)
		end
	end
end

-- Chuẩn bị chung: bỏ hướng dẫn, đủ cấp, sửa cần, giỏ còn chỗ, nhà xí / lúa sẵn, bỏ dàn dựng cũ
local function prep(player, data, level)
	if not services.FishingService:CancelForTeleport(player) then
		services.PlayerService:NotifyT(player, "Error", "Teleport.Busy")
		return false
	end
	commands.SkipTutorial(player, data)
	services.PlayerService:DevSetLevel(player, level or 1, true)
	table.clear(data.BrokenRods)
	local capacity = services.PlayerService:GetBagCapacity(player)
	while #data.FishBag > math.max(0, capacity - 5) do
		table.remove(data.FishBag, 1)
	end
	services.CraftingService:DevResetGather(player)
	services.FishingService:SetDevNext(player, nil)
	services.PlayerService:Changed(player, true)
	return true
end

local function noBoss()
	if services.WorldBossService:IsAlive() then
		services.WorldBossService:DevSkip()
	end
end

local function summonBoss()
	if not services.WorldBossService:IsAlive() then
		services.WorldBossService:DevSummon()
	end
end

local FISHING_KIT = { Bait_1 = 10, GroundBait_1 = 10 }

local SETUPS = {}

function SETUPS.GiantFish(player, data)
	noBoss()
	prep(player, data, 60)
	giveAll(player, { Bait_6 = 5, GroundBait_6 = 5 })
	services.TeleportService:DevTeleport(player, "Fishing", 10)
	services.FishingService:SetDevNext(
		player,
		{ Tier = 10, Giant = true, NoFight = true, Easy = true, BiteIn = 2.5, Uses = 3 }
	)
end

local function bossScene(players)
	summonBoss()
	for index, member in players do
		local memberData = services.PlayerService:GetData(member)
		if memberData and prep(member, memberData, 30) then
			giveAll(member, FISHING_KIT)
			services.TeleportService:DevMoveTo(member, bossStand(index))
		end
	end
end

function SETUPS.BossCrowd()
	-- Đưa MỌI người trong server (Studio: Test > Clients and Servers, 3–4 người) tới chỗ boss;
	-- FilmCrowd tăng -> các cửa sổ dev khác tự thả câu vào boss và tự đánh (client AutoDirector.crowd)
	bossScene(Players:GetPlayers())
	workspace:SetAttribute("FilmCrowd", (workspace:GetAttribute("FilmCrowd") or 0) + 1)
end

function SETUPS.BossDodge(player)
	bossScene({ player })
end

function SETUPS.Outhouse(player, data)
	prep(player, data, 5)
	services.TeleportService:DevTeleport(player, "Outhouse")
end

function SETUPS.Wheat(player, data)
	prep(player, data, 5)
	services.TeleportService:DevTeleport(player, "Wheat")
end

function SETUPS.Craft(player, data)
	prep(player, data, 10)
	giveAll(player, { Waste = 12, Wheat = 12, Material_1 = 6, Material_2 = 6 })
	services.TeleportService:DevTeleport(player, "Craft")
end

function SETUPS.TapWater(player, data)
	noBoss()
	prep(player, data, 5)
	giveAll(player, FISHING_KIT)
	services.TeleportService:DevTeleport(player, "Fishing", 1)
	services.FishingService:SetDevNext(player, { Tier = 2, BiteIn = 2, Uses = 3 })
end

function SETUPS.RareFight(player, data)
	noBoss()
	prep(player, data, 30)
	giveAll(player, FISHING_KIT)
	giveAll(player, Config.Dev.ItemBundle)
	services.TeleportService:DevTeleport(player, "Fishing", 3)
	services.FishingService:SetDevNext(player, { Tier = 3, Easy = true, BiteIn = 2, Uses = 3 })
end

function SETUPS.Stats(player, data)
	prep(player, data, 40)
end

function SETUPS.Training(player, data)
	prep(player, data, 10)
	services.PlayerService:Give(player, "Coins", Config.Dev.Coins)
	services.TeleportService:DevTeleport(player, "Training", FilmScenes.TrainingFacility)
end

local function tamScene(player, data, standName)
	noBoss()
	prep(player, data, 5)
	giveAll(player, FISHING_KIT)
	local stands = tamStands()
	if not stands then
		services.PlayerService:NotifyT(player, "Error", "Teleport.NotFound")
		return false
	end
	services.TeleportService:DevMoveTo(player, stands[standName])
	return true
end

function SETUPS.TamMiss(player, data)
	if tamScene(player, data, "Side") then
		services.NpcFunService:DevSet(0)
		services.FishingService:SetDevNext(player, { Tier = 1, BiteIn = 2, Miss = true, Uses = 3 })
	end
end

function SETUPS.TamKick(player, data)
	if tamScene(player, data, "Front") then
		services.NpcFunService:DevSet(0)
	end
end

function SETUPS.TamClimb(player, data)
	if tamScene(player, data, "Front") then
		-- Đấm cho tím mặt sẵn rồi đá: quay ngay cảnh ông bò lên
		services.NpcFunService:DevSet(0.9)
		task.delay(1, function()
			services.NpcFunService:DevKick(player)
		end)
	end
end

function commands.Scene(player, data, id)
	local scene = FilmScenes.ById[tonumber(id) or 0]
	local setup = scene and SETUPS[scene.Setup]
	if not setup then
		return false
	end
	setup(player, data)
	return false -- không hiện thông báo (khung hình sạch); client tự hiện thẻ nhắc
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

local function onCommand(player, name, arg)
	if not DevService:IsAllowed(player) then
		services.PlayerService:NotifyT(player, "Error", "Retention.DevDenied")
		return
	end
	local data = services.PlayerService:GetData(player)
	local command = type(name) == "string" and commands[name]
	if not data or not command then
		return
	end
	if command(player, data, arg) ~= false then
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
