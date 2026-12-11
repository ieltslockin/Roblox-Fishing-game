-- FishingService: 3 thao tác câu cá + mini-game kéo cá.
--   1. Rải mồi nền (G): tạo BỌT NƯỚC trên mặt biển trong một thời gian. Chỉ câu được cá trong bọt nước;
--      cấp mồi nền quyết định độ hiếm cao nhất của cá kéo tới.
--   2. Gắn mồi (R): gắn 1 mồi câu lên cần (mồi tăng may mắn / tốc độ cá cắn).
--   3. Thả câu (E): quăng phao về phía trước.
--        - Phao rơi trong bọt nước  -> chờ cá cắn -> mini-game nhấp nhả.
--        - Không có bọt nước        -> chỉ câu được giày rách + nhắc rải mồi nền.
-- Kéo lên thành công: cá yếu vào giỏ ngay; cá từ cấp FightLevelThreshold trở lên -> chuyển sang giao tranh.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local ReelSim = require(Shared.ReelSim)
local Util = require(Shared.Util)

local FishingVisuals = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("FishingVisuals"))

local FishingService = {}

local services
local sessions = {} -- [player] = phiên câu hiện tại
local chums = {} -- [player] = vùng bọt nước (mồi nền) đang có hiệu lực
local rng = Random.new()
local nextSessionId = 0

local function random01()
	return rng:NextNumber()
end

local function getRoot(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return root, humanoid, character
	end
	return nil
end

local function flatLook(root)
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return Vector3.new(0, 0, -1)
	end
	return flat.Unit
end

local function notify(player, text, kind)
	services.PlayerService:Notify(player, text, kind)
end

-- ===== Mồi nền & bọt nước =====
local function activeChum(player, position)
	local chum = chums[player]
	if not chum or os.clock() > chum.ExpiresAt then
		return nil
	end
	local offset = Vector3.new(position.X - chum.Position.X, 0, position.Z - chum.Position.Z)
	if offset.Magnitude > Config.Fishing.GroundBaitRadius then
		return nil
	end
	return chum
end

local function clearChum(player)
	local chum = chums[player]
	if chum then
		chums[player] = nil
		if chum.Part then
			chum.Part:Destroy()
		end
	end
end

local function onThrowGroundBait(player, itemId)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local item = typeof(itemId) == "string" and ItemData.ById[itemId]
	if not data or not item or item.Type ~= "GroundBait" then
		return
	end
	if services.CombatService:IsFighting(player) then
		return
	end
	local root = getRoot(player)
	if not root then
		return
	end
	local L = playerService:Lang(player)
	if playerService:GetItemCount(player, itemId) <= 0 then
		notify(player, L.t("Server.OutOfGroundBait", L.name(item)), "Error")
		return
	end
	local target = root.Position + flatLook(root) * Config.Fishing.GroundBaitThrowDistance
	local _, zone, waterY = services.WorldService:FindZoneAt(target)
	if not zone then
		notify(player, L.t("Server.FaceSeaGroundBait"), "Error")
		return
	end
	if not playerService:RemoveItem(player, itemId, 1) then
		return
	end

	clearChum(player)
	local position = Vector3.new(target.X, waterY + 0.05, target.Z)
	chums[player] = {
		Position = position,
		ExpiresAt = os.clock() + (item.Duration or Config.Fishing.GroundBaitDuration),
		Item = item,
		Part = FishingVisuals.createBubbles(position, item, player.Name),
	}
	local minTier, maxTier = Formulas.catchTierRange(zone.MaxTier, item.MaxFishTier)
	local tierText = L.name(Rarities[maxTier])
	if minTier ~= maxTier then
		tierText = L.name(Rarities[minTier]) .. " – " .. tierText
	end
	notify(player, L.t("Server.GroundBaitThrown", L.name(item), tierText), "Success")
	if item.MaxFishTier > zone.MaxTier then
		notify(player, L.t("Server.ZoneTierCap", L.name(zone), L.name(Rarities[zone.MaxTier])), "Info")
	end
	Net.fireClient("Fishing", player, "GroundBait", {
		ItemId = itemId,
		Duration = item.Duration or Config.Fishing.GroundBaitDuration,
		Radius = Config.Fishing.GroundBaitRadius,
		Position = position,
	})
	playerService.Events.GroundBaitUsed:Fire(player)
end

-- ===== Gắn mồi =====
local function onAttachBait(player, baitId)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local item = typeof(baitId) == "string" and ItemData.ById[baitId]
	if not data or not item or item.Type ~= "Bait" then
		return
	end
	local L = playerService:Lang(player)
	if sessions[player] or services.CombatService:IsFighting(player) then
		notify(player, L.t("Server.CantSwapBait"), "Error")
		return
	end
	if data.AttachedBait == baitId then
		notify(player, L.t("Server.BaitAlreadyAttached", L.name(item)), "Info")
		return
	end
	if playerService:GetItemCount(player, baitId) <= 0 then
		notify(player, L.t("Server.OutOfBait", L.name(item)), "Error")
		return
	end
	-- Trả mồi cũ về túi
	if ItemData.ById[data.AttachedBait] then
		playerService:AddItem(player, data.AttachedBait, 1)
	end
	playerService:RemoveItem(player, baitId, 1)
	data.AttachedBait = baitId
	playerService:Changed(player)
	notify(player, L.t("Server.BaitAttached", L.name(item)), "Success")
end

-- ===== Thả câu =====
function FishingService:IsBusy(player)
	return sessions[player] ~= nil or services.CombatService:IsFighting(player)
end

-- Dịch chuyển: hủy phiên câu đang chờ cá cắn. Trả về false nếu đang kéo cá hoặc đang giao tranh.
function FishingService:CancelForTeleport(player)
	if services.CombatService:IsFighting(player) then
		return false
	end
	local session = sessions[player]
	if session then
		if session.State ~= "Waiting" then
			return false
		end
		self:EndSession(player, "Cancelled")
	end
	return true
end

function FishingService:EndSession(player, reason, fishEntry)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	FishingVisuals.destroyVisuals(session.Visuals)
	if player.Parent then
		Net.fireClient("Fishing", player, "Ended", { Reason = reason, Fish = fishEntry })
	end
end

-- Thêm cá vào giỏ, cập nhật thành tích và thưởng ngọc trai cho cá rất hiếm
function FishingService:GiveFish(player, fish, defeated)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local species = FishData.ById[fish.Species]
	if not data or not species then
		return nil
	end
	local entry = {
		Uid = HttpService:GenerateGUID(false),
		Species = fish.Species,
		Tier = fish.Tier,
		Level = fish.Level,
		Weight = fish.Weight,
	}
	table.insert(data.FishBag, entry)
	data.Records.TotalCaught += 1
	data.Records.BestTier = math.max(data.Records.BestTier, fish.Tier)
	data.Codex[species.Id] = math.max(data.Codex[species.Id] or 0, fish.Weight)

	local rarity = Rarities[fish.Tier]
	if rarity.PearlBonus > 0 then
		data.Pearls += rarity.PearlBonus
		local L = playerService:Lang(player)
		notify(player, L.t("Server.RarityPearlBonus", L.name(rarity), rarity.PearlBonus), "Rare")
	end
	playerService:Changed(player)
	playerService.Events.FishCaught:Fire(player, entry, defeated)
	return entry
end

local function onCast(player)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data then
		return
	end
	local L = playerService:Lang(player)
	-- Nhấn E khi đang chờ cá = thu câu lại (mồi vẫn còn trên cần)
	local current = sessions[player]
	if current then
		if current.State == "Waiting" then
			FishingService:EndSession(player, "Cancelled")
		end
		return
	end
	if services.CombatService:IsFighting(player) then
		return
	end
	local root, _, character = getRoot(player)
	if not root then
		return
	end

	local rodId = data.Equipped.Rod
	if not rodId or not ItemData.ById[rodId] then
		notify(player, L.t("Server.NoRodEquipped"), "Error")
		return
	end
	if data.BrokenRods[rodId] then
		notify(player, L.t("Server.RodBroken"), "Error")
		return
	end
	if data.AttachedBait == "" or not ItemData.ById[data.AttachedBait] then
		notify(player, L.t("Server.NoBaitAttached"), "Error")
		return
	end
	if #data.FishBag >= Config.FishBagCapacity then
		notify(player, L.t("Server.FishBagFull"), "Error")
		return
	end

	local castTarget = root.Position + flatLook(root) * Config.Fishing.CastDistance
	local _, zone, waterY = services.WorldService:FindZoneAt(castTarget)
	if not zone then
		notify(player, L.t("Server.FaceSeaToCast"), "Error")
		return
	end
	if math.abs(root.Position.Y - waterY) > Config.Fishing.MaxWaterHeightDiff then
		notify(player, L.t("Server.BadWaterHeight"), "Error")
		return
	end
	if data.Level < zone.RequiredLevel then
		notify(player, L.t("Server.ZoneNeedLevel", zone.RequiredLevel, L.name(zone)), "Error")
		return
	end

	nextSessionId += 1
	local bobberPosition = Vector3.new(castTarget.X, waterY + 0.2, castTarget.Z)
	local chum = activeChum(player, bobberPosition)
	local session = {
		Id = nextSessionId,
		State = "Waiting",
		Zone = zone,
		Origin = root.Position,
		BobberPosition = bobberPosition,
		WaterY = waterY,
		Bait = data.AttachedBait,
		Chum = chum,
		Visuals = FishingVisuals.createVisuals(character, bobberPosition, rodId),
	}
	sessions[player] = session

	Net.fireClient("Fishing", player, "Casted", {
		SessionId = session.Id,
		ZoneName = zone.Name,
		ZoneId = zone.Id,
		BobberPosition = bobberPosition,
		InBubbles = chum ~= nil,
	})

	if not chum then
		-- Không có bọt nước: chỉ câu được rác
		local waitTime = Config.Fishing.JunkTimeMin
			+ (Config.Fishing.JunkTimeMax - Config.Fishing.JunkTimeMin) * rng:NextNumber()
		task.delay(waitTime, function()
			if sessions[player] == session and session.State == "Waiting" then
				playerService:AddItem(player, "Junk_Shoe", 1)
				notify(player, L.t("Server.JunkOnly"), "Error")
				FishingService:EndSession(player, "Junk")
			end
		end)
		return
	end

	local bait = ItemData.ById[session.Bait]
	local biteSpeed = (bait.BiteSpeed or 0) + chum.Item.BiteSpeed
	local waitTime = Formulas.biteTime(biteSpeed, random01)
	task.delay(waitTime, function()
		if sessions[player] == session and session.State == "Waiting" then
			FishingService:Bite(player, session)
		end
	end)
end

function FishingService:Bite(player, session)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local derived = playerService:GetDerived(player)
	if not data or not derived then
		self:EndSession(player, "Interrupted")
		return
	end
	local zone = session.Zone
	local bait = ItemData.ById[session.Bait]
	local groundBait = session.Chum.Item
	local luck = derived.Luck + (bait and bait.Luck or 0) + groundBait.Luck
	local minTier, maxTier = Formulas.catchTierRange(zone.MaxTier, groundBait.MaxFishTier)

	local tier = Formulas.rollTier(luck, minTier, maxTier, random01)
	local pool = FishData.ByTier[tier]
	local species = pool[rng:NextInteger(1, #pool)]
	local minLevel, maxLevel = Formulas.fishLevelRange(tier)
	local weight = species.MinWeight + (species.MaxWeight - species.MinWeight) * rng:NextNumber() ^ 1.6
	session.Fish = {
		Species = species.Id,
		Tier = tier,
		Level = rng:NextInteger(minLevel, maxLevel),
		Weight = Util.round(weight, 2),
	}

	-- Cá đã cắn: mồi bị ăn mất
	data.AttachedBait = ""
	playerService:Changed(player)

	local difficulty = Formulas.reelDifficulty(tier, derived.HookTier)
	session.State = "Reeling"
	session.Seed = rng:NextInteger(1, 2147483646)
	session.Params =
		ReelSim.makeParams(difficulty, derived.ReelPower, derived.TensionResist, derived.MaxStamina)
	session.BiteAt = os.clock()

	Net.fireClient("Fishing", player, "Bite", {
		SessionId = session.Id,
		Seed = session.Seed,
		Params = session.Params,
		Tier = tier,
		Fights = Formulas.fishFights(session.Fish.Level),
		HookTooWeak = tier > derived.HookTier,
	})

	local bobber = session.Visuals and session.Visuals.Bobber
	if bobber then
		TweenService
			:Create(
				bobber,
				TweenInfo.new(0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{
					Position = session.BobberPosition - Vector3.new(0, 0.6, 0),
				}
			)
			:Play()
	end

	local timeout = Config.Fishing.ReelIntroDelay + session.Params.MaxSeconds + 8
	task.delay(timeout, function()
		if sessions[player] == session and session.State == "Reeling" then
			FishingService:EndSession(player, "Escaped")
		end
	end)
end

local function onReelResult(player, sessionId, toggles)
	local session = sessions[player]
	if not session or session.State ~= "Reeling" or session.Id ~= sessionId then
		return
	end
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data then
		return
	end
	session.State = "Resolving"

	local result = "Escaped"
	if ReelSim.validateToggles(toggles) then
		local steps
		result, steps = ReelSim.replay(session.Params, session.Seed, toggles)
		-- Chống gian lận tốc độ: kết quả không thể đến sớm hơn thời gian mô phỏng
		local elapsed = os.clock() - session.BiteAt
		local simulated = steps * ReelSim.DT + Config.Fishing.ReelIntroDelay
		if elapsed + Config.Fishing.ReelTimingSlack < simulated then
			warn(
				string.format(
					"[FishingService] %s gửi kết quả kéo cá quá sớm (%.2fs < %.2fs)",
					player.Name,
					elapsed,
					simulated
				)
			)
			result = "Escaped"
		end
	end

	if result == "Caught" then
		local fish = session.Fish
		if Formulas.fishFights(fish.Level) then
			sessions[player] = nil
			FishingVisuals.destroyVisuals(session.Visuals)
			Net.fireClient("Fishing", player, "Ended", { Reason = "Fight" })
			services.CombatService:StartFight(player, fish, session.BobberPosition, session.WaterY)
		else
			local entry = FishingService:GiveFish(player, fish, false)
			FishingService:EndSession(player, "Caught", entry)
		end
	elseif result == "Exhausted" then
		notify(player, playerService:Lang(player).t("Server.Exhausted"), "Error")
		FishingService:EndSession(player, "Exhausted")
	elseif result == "Snapped" then
		data.BrokenRods[data.Equipped.Rod] = true
		playerService:Changed(player)
		FishingService:EndSession(player, "Snapped")
	else
		FishingService:EndSession(player, "Escaped")
	end
end

local function onCancel(player)
	local session = sessions[player]
	if not session then
		return
	end
	if session.State == "Waiting" then
		FishingService:EndSession(player, "Cancelled")
	elseif session.State == "Reeling" then
		FishingService:EndSession(player, "Escaped")
	end
end

function FishingService:Init(allServices)
	services = allServices
	Net.onServerEvent("AttachBait", onAttachBait)
	Net.onServerEvent("ThrowGroundBait", onThrowGroundBait)
	Net.onServerEvent("Cast", onCast)
	Net.onServerEvent("CancelFishing", onCancel)
	Net.onServerEvent("ReelResult", onReelResult)
end

function FishingService:Start()
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			sessions[player] = nil
			FishingVisuals.destroyVisuals(session.Visuals)
		end
		clearChum(player)
	end)

	-- Kiểm tra định kỳ: chết, đi quá xa phao, bọt nước hết hạn
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 0.5 then
			return
		end
		accumulator = 0
		for player, session in sessions do
			if session.State == "Waiting" or session.State == "Reeling" then
				local root = getRoot(player)
				if
					not root
					or (root.Position - session.Origin).Magnitude > Config.Fishing.MaxDistanceFromCast
				then
					self:EndSession(player, "Interrupted")
				end
			end
		end
		local now = os.clock()
		for player, chum in chums do
			if now > chum.ExpiresAt then
				clearChum(player)
				if player.Parent then
					notify(player, services.PlayerService:Lang(player).t("Server.BubblesFaded"), "Info")
					Net.fireClient("Fishing", player, "GroundBaitExpired", {})
				end
			end
		end
	end)
end

return FishingService
