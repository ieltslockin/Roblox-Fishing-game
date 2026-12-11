-- WorldBossService: Boss Thế Giới (xem docs/WORLD_BOSS.md).
-- Vòng đời theo lịch Config.WorldBoss (giờ Việt Nam, tính từ os.time() UTC nên mọi server cùng giờ):
--   Idle -> Warning (đếm ngược WarningSeconds) -> Active (boss trên biển, tối đa Duration giây)
--        -> Defeated (có người ra đòn cuối) | Left (hết giờ, boss bỏ đi) -> Idle
-- Trong lúc boss còn sống: cá thường hoảng sợ không cắn câu; quăng câu gần boss = vào trận chung
-- (FishingService gọi CastOutcome / TryJoin). Mỗi người có trận riêng trong CombatService (làn, mana, đòn
-- telegraph như thường) nhưng máu boss là MỘT số chung ở đây (WorldBossData.Fight).
-- Ai ra đòn cuối nhận con cá boss vào giỏ; mọi người có gây sát thương nhận xu + vật phẩm (không ngọc trai).
--
-- Client đọc trạng thái qua:
--   * ReplicatedStorage.WorldBossState (Folder, luôn có): Phase, NextAt, EndsAt, HP, MaxHP, LastHitter, Top (JSON)
--   * Model "WorldBoss" trong workspace (khi boss trên biển): WorldBoss = true, HP, MaxHP, EndsAt, LastHitter
--   * Net "WorldBoss" (FireAllClients): "Warning", "Spawn", "Defeated", "Left", "Reward" (riêng từng người)

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local Util = require(Shared.Util)
local WorldBossData = require(Shared.WorldBossData)

local ServerRoot = script.Parent.Parent
local FishVisuals = require(ServerRoot:WaitForChild("Visuals"):WaitForChild("FishVisuals"))
local Environment = require(ServerRoot:WaitForChild("World"):WaitForChild("Environment"))

local WorldBossService = {}

WorldBossService.Clock = os.time -- đồng hồ (unix UTC); có thể thay khi thử
WorldBossService.SpawnTag = "WorldBossSpawn"

local services
local rng = Random.new()
local stateFolder
local state = {
	Phase = "Idle", -- "Idle" | "Warning" | "Active"
	NextAt = 0,
	EndsAt = 0,
	HandledWindow = nil, -- khung giờ đã xử lý (đã gọi boss hoặc đã bỏ qua) để không gọi lại
	Fight = nil, -- WorldBossData.Fight
	Visual = nil, -- bảng kiểu "fight" cho FishVisuals (Model, BaseCFrame, Depth, ...)
	Position = nil,
	WaterY = 0,
	Names = {}, -- [UserId] = tên hiển thị (để bảng top còn tên khi người chơi đã rời)
	Players = {}, -- [UserId] = Player
}

local function config()
	return Config.WorldBoss
end

-- ===== Trạng thái cho client =====
local function topRows()
	local fight = state.Fight
	if not fight then
		return {}
	end
	local rows = {}
	for _, row in fight:top(config().TopCount) do
		table.insert(rows, { Name = state.Names[row.Id] or "?", Damage = row.Damage })
	end
	return rows
end

local function publish()
	if not stateFolder then
		return
	end
	local fight = state.Fight
	stateFolder:SetAttribute("Phase", state.Phase)
	stateFolder:SetAttribute("NextAt", state.NextAt)
	stateFolder:SetAttribute("EndsAt", state.EndsAt)
	stateFolder:SetAttribute("HP", fight and fight.HP or 0)
	stateFolder:SetAttribute("MaxHP", fight and fight.MaxHP or 0)
	stateFolder:SetAttribute("Top", HttpService:JSONEncode(topRows()))
	local model = state.Visual and state.Visual.Model
	if model and model.Parent then
		model:SetAttribute("HP", fight and fight.HP or 0)
		model:SetAttribute("MaxHP", fight and fight.MaxHP or 0)
		model:SetAttribute("EndsAt", state.EndsAt)
	end
end

-- Cập nhật HP thường xuyên (mỗi đòn) nhưng gom bảng top / JSON lại tối đa vài lần mỗi giây
local publishQueued = false
local function queuePublish()
	if publishQueued then
		return
	end
	publishQueued = true
	task.delay(0.25, function()
		publishQueued = false
		publish()
		local fight = state.Fight
		if fight and services then
			services.CombatService:BroadcastBossHP(fight.HP, fight.MaxHP)
		end
	end)
end

-- ===== Tra cứu =====
function WorldBossService:IsAlive()
	return state.Fight ~= nil and not state.Fight.Defeated and state.Visual ~= nil
end

function WorldBossService:GetPhase()
	return state.Phase
end

function WorldBossService:GetFight()
	return state.Fight
end

-- Kết quả khi quăng câu vào castTarget: "Join" | "Scared" | "Normal" (WorldBossData.castOutcome)
function WorldBossService:CastOutcome(castTarget)
	local alive = self:IsAlive()
	local distance = nil
	if alive and state.Position and typeof(castTarget) == "Vector3" then
		distance = Vector3.new(castTarget.X - state.Position.X, 0, castTarget.Z - state.Position.Z).Magnitude
	end
	return WorldBossData.castOutcome(alive, distance)
end

-- ===== Vào trận =====
-- Trả về true nếu người chơi đã vào trận boss (FishingService dừng phiên câu thường)
function WorldBossService:TryJoin(player, castTarget)
	if self:CastOutcome(castTarget) ~= "Join" then
		return false
	end
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or services.CombatService:IsFighting(player) then
		return false
	end
	local fight = state.Fight
	state.Names[player.UserId] = player.DisplayName
	state.Players[player.UserId] = player
	if fight:join(player.UserId, data.Level) then
		queuePublish()
	end
	local stats = WorldBossData.statsForPlayer(data.Level)
	local started = services.CombatService:StartBossFight(player, {
		Species = FishData.Boss,
		Level = config().Level,
		Stats = stats,
		Position = state.Visual.BaseCFrame.Position,
		WaterY = state.WaterY,
		MaxFightDistance = config().MaxFightDistance,
		HP = fight.HP,
		MaxHP = fight.MaxHP,
	})
	if started then
		playerService:NotifyT(player, "Success", "WorldBoss.Joined")
	end
	return started
end

-- ===== Đòn của người chơi (CombatService gọi) =====
-- Trả về HP, MaxHP sau đòn đánh
function WorldBossService:Damage(player, amount)
	local fight = state.Fight
	if not fight or fight.Defeated then
		return 0, fight and fight.MaxHP or 1
	end
	state.Names[player.UserId] = player.DisplayName
	state.Players[player.UserId] = player
	local _, killed = fight:damage(player.UserId, amount)
	if state.Visual then
		state.Visual.HP = fight.HP
		state.Visual.MaxHP = fight.MaxHP
		FishVisuals.updateHealthBar(state.Visual)
	end
	if stateFolder then
		stateFolder:SetAttribute("HP", fight.HP)
	end
	queuePublish()
	if killed then
		-- Kết thúc ở nhịp sau để CombatService gửi xong gói SkillHit của đòn cuối
		task.defer(function()
			self:Finish(true)
		end)
	end
	return fight.HP, fight.MaxHP
end

-- Boss gồng / tung đòn lên một người (chỉ để mô hình boss diễn hoạt ảnh)
function WorldBossService:OnAttack(pending, now)
	local visual = state.Visual
	if not visual then
		return
	end
	if pending then
		visual.Pending = pending
	else
		visual.Pending = nil
		visual.ShotStart = now
	end
end

-- ===== Xuất hiện / kết thúc =====
local function findSpawn()
	local position = config().Position
	for _, part in CollectionService:GetTagged(WorldBossService.SpawnTag) do
		if part:IsA("BasePart") then
			position = part.Position
			break
		end
	end
	local _, _, waterY = services.WorldService:FindZoneAt(position)
	return Vector3.new(position.X, waterY or position.Y, position.Z), waterY or position.Y
end

function WorldBossService:Spawn(startAt, endsAt)
	if state.Visual then
		return false
	end
	local settings = config()
	local position, waterY = findSpawn()
	local species = FishData.Boss
	local depth = settings.Depth
	local center = Vector3.new(position.X, waterY - depth, position.Z)
	-- Quay mặt về phía đất liền (gốc tọa độ), nơi người chơi đứng câu
	local facing = Vector3.new(0, center.Y, 0)
	if (facing - center).Magnitude < 1 then
		facing = center + Vector3.new(0, 0, 1)
	end
	local baseCFrame = CFrame.lookAt(center, facing)
	local model, healthFill = FishVisuals.buildBossModel(
		species,
		species.Tier,
		settings.Level,
		baseCFrame,
		depth + species.Length * 0.35
	)
	model:SetAttribute("WorldBoss", true)
	local now = os.clock()
	state.Fight = WorldBossData.Fight.new(settings.BaseHP)
	state.Names = {}
	state.Players = {}
	state.Position = position
	state.WaterY = waterY
	state.Phase = "Active"
	state.EndsAt = endsAt
	state.NextAt = startAt
	state.Visual = {
		Model = model,
		HealthFill = healthFill,
		HP = state.Fight.HP,
		MaxHP = state.Fight.MaxHP,
		Ripple = FishVisuals.buildRipple(
			Vector3.new(position.X, waterY + 0.05, position.Z),
			species.Length * 1.6,
			Rarities[species.Tier].Color
		),
		BaseCFrame = baseCFrame,
		Depth = depth,
		LeapHeight = depth + species.Length * 0.45,
		Phase = rng:NextNumber() * math.pi * 2,
		IntroStart = now,
		IntroDuration = 6, -- trồi lên: nhảy vọt khỏi mặt nước rồi lặn về chỗ
		StunUntil = 0,
		Pending = nil,
		ShotStart = nil,
	}
	model:SetAttribute("LastHitter", "")
	Environment.setBossMode(true, settings.SkyFadeSeconds)
	publish()
	Net.fireAllClients("WorldBoss", "Spawn", {
		Position = position,
		EndsAt = endsAt,
		SpeciesId = species.Id,
		Shake = settings.ShakeIntensity,
		ShakeSeconds = settings.ShakeSeconds,
	})
	return true
end

-- Phát quà cho mọi người đã gây sát thương (kể cả boss bỏ đi). Không bao giờ có ngọc trai.
local function giveRewards(fight, defeated)
	local playerService = services.PlayerService
	local levels = {}
	for id in fight.Damage do
		local player = state.Players[id]
		local data = player and player.Parent and playerService:GetData(player)
		if data then
			levels[id] = data.Level
		end
	end
	for id, reward in fight:rewards(levels, defeated) do
		local player = state.Players[id]
		if player and player.Parent and playerService:GetData(player) then
			playerService:Give(player, "Coins", reward.Coins)
			local L = playerService:Lang(player)
			local parts = {}
			for itemId, count in reward.Items do
				playerService:AddItem(player, itemId, count)
				table.insert(parts, string.format("+%d %s", count, L.name(ItemData.ById[itemId])))
			end
			table.sort(parts)
			playerService:Notify(
				player,
				L.t("WorldBoss.Reward", Util.formatNumber(reward.Coins), table.concat(parts, ", ")),
				"Rare"
			)
			Net.fireClient("WorldBoss", player, "Reward", { Coins = reward.Coins, Items = reward.Items })
		end
	end
end

-- Trao con cá boss cho người ra đòn cuối. Trả về entry trong giỏ (hoặc nil)
local function giveBossFish(player)
	local species = FishData.Boss
	local fish = {
		Species = species.Id,
		Tier = species.Tier,
		Level = config().Level,
		Weight = Util.round(WorldBossData.rollWeight(species, rng:NextNumber()), 2),
	}
	local entry = services.FishingService:GiveFish(player, fish, true)
	if entry then
		local L = services.PlayerService:Lang(player)
		services.PlayerService:Notify(
			player,
			L.t("WorldBoss.BossCaught", L.name(species), Util.formatWeight(entry.Weight, L.Lang)),
			"Rare"
		)
	end
	return entry
end

-- defeated = true: có người ra đòn cuối; false: hết giờ, boss bỏ đi
function WorldBossService:Finish(defeated)
	local fight, visual = state.Fight, state.Visual
	if not fight or not visual then
		return
	end
	state.Visual = nil
	local lastName = ""
	local lastPlayer = defeated and fight.LastHitter and state.Players[fight.LastHitter]
	if defeated and fight.LastHitter then
		lastName = state.Names[fight.LastHitter] or "?"
	end
	if lastPlayer and lastPlayer.Parent then
		giveBossFish(lastPlayer)
	end
	services.CombatService:EndBossFights()
	giveRewards(fight, defeated)
	if visual.Model and visual.Model.Parent then
		visual.Model:SetAttribute("LastHitter", lastName)
	end
	FishVisuals.despawnFish(visual, defeated)
	Environment.setBossMode(false, config().SkyFadeSeconds)

	local top = topRows()
	state.Phase = "Idle"
	state.EndsAt = 0
	state.NextAt = if config().Enabled then WorldBossData.nextStart(self.Clock()) or 0 else 0
	if stateFolder then
		stateFolder:SetAttribute("LastHitter", lastName)
	end
	publish()
	state.Fight = nil
	Net.fireAllClients(
		"WorldBoss",
		if defeated then "Defeated" else "Left",
		{ LastHitter = lastName, SpeciesId = FishData.Boss.Id, Top = top }
	)
end

-- ===== Lịch =====
function WorldBossService:Tick()
	local now = self.Clock()
	if state.Visual then
		if now >= state.EndsAt then
			self:Finish(false)
		end
		return
	end
	local phase, a, b = WorldBossData.phaseAt(now)
	if phase == "Active" and a ~= state.HandledWindow then
		state.HandledWindow = a
		self:Spawn(a, b)
		return
	end
	local previous = state.Phase
	if phase == "Warning" and a ~= state.HandledWindow then
		state.Phase = "Warning"
		state.NextAt = a
		if previous ~= "Warning" then
			Net.fireAllClients("WorldBoss", "Warning", { NextAt = a })
		end
	else
		state.Phase = "Idle"
		local nextAt = if config().Enabled then WorldBossData.nextStart(now) else nil
		if nextAt and nextAt == state.HandledWindow then
			nextAt = WorldBossData.nextStart(nextAt)
		end
		state.NextAt = nextAt or 0
	end
	if previous ~= state.Phase or stateFolder:GetAttribute("NextAt") ~= state.NextAt then
		publish()
	end
end

-- ===== Bảng thử (DevService) =====
function WorldBossService:DevSummon()
	if state.Visual then
		return false
	end
	local now = self.Clock()
	-- Khung giờ thật đang diễn ra (nếu có) coi như đã xử lý, tránh gọi boss lần hai sau khi xong
	state.HandledWindow = WorldBossData.activeWindow(now) or state.HandledWindow
	return self:Spawn(now, now + config().Duration)
end

function WorldBossService:DevSkip()
	if state.Visual then
		self:Finish(false)
		return true
	end
	local nextAt = WorldBossData.nextStart(self.Clock())
	if not nextAt then
		return false
	end
	state.HandledWindow = nextAt -- bỏ qua lần kế tiếp
	state.Phase = "Idle"
	state.NextAt = WorldBossData.nextStart(nextAt) or 0
	publish()
	return true
end

function WorldBossService:Init(allServices)
	services = allServices
	stateFolder = ReplicatedStorage:FindFirstChild("WorldBossState")
	if not stateFolder then
		stateFolder = Instance.new("Folder")
		stateFolder.Name = "WorldBossState"
		stateFolder.Parent = ReplicatedStorage
	end
	stateFolder:SetAttribute("LastHitter", "")
	publish()
end

function WorldBossService:Start()
	local accumulator = 1
	RunService.Heartbeat:Connect(function(dt)
		local visual = state.Visual
		if visual then
			FishVisuals.animateFish(visual, os.clock())
		end
		accumulator += dt
		if accumulator >= 1 then
			accumulator = 0
			local ok, err = pcall(self.Tick, self)
			if not ok then
				warn("[WorldBossService] Lỗi:", err)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		-- Giữ tên trong bảng top, bỏ tham chiếu Player (quà chỉ phát cho người còn trong server)
		state.Players[player.UserId] = nil
	end)
end

return WorldBossService
