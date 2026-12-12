-- FishingService: 3 thao tác câu cá + mini-game kéo cá.
--   1. Rải mồi nền (G): tạo BỌT NƯỚC trên mặt biển trong một thời gian. Chỉ câu được cá trong bọt nước;
--      cấp mồi nền quyết định độ hiếm cao nhất của cá kéo tới.
--   2. Gắn mồi (R): gắn 1 mồi câu lên cần (mồi tăng may mắn / tốc độ cá cắn).
--   3. Thả câu (E): quăng phao về phía trước.
--        - Phao rơi trong bọt nước  -> chờ cá cắn -> mini-game nhấp nhả.
--        - Không có bọt nước        -> chỉ câu được giày rách + nhắc rải mồi nền.
-- Kéo lên thành công: cá bậc < FightMinTier (1–2) vào giỏ ngay + kinh nghiệm câu (catchXpReward);
--   cá từ bậc FightMinTier trở lên -> chuyển sang giao tranh.
-- Chạm / bấm vào mặt nước (Net "AutoFish"): server tự làm lần lượt 1 -> 2 -> 3 tại đúng chỗ chạm,
--   thiếu mồi nền / mồi câu thì báo client mở bảng hướng dẫn cách kiếm ("NeedGroundBait" / "NeedBait").
-- Dây đứt làm gãy cần: còn cần dự phòng cùng loại thì tự thay (mất 1 cần), cái cuối cùng mới phải sửa.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local Guard = require(Shared.Guard)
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
local autoTokens = {} -- [player] = chuỗi tự động (AutoFish) đang chạy
local rng = Random.new()
local nextSessionId = 0

-- Đang trong hướng dẫn tân thủ (chưa xong và chưa bỏ qua)
-- Chế độ quay phim (DevService): con cá của vài lượt cắn kế tiếp được dàn dựng sẵn.
-- { Tier, Giant (nặng gần tối đa), NoFight (kéo lên là vào giỏ), Easy (kéo dễ như cá bậc 1),
--   BiteIn (giây chờ cắn), Miss (cắn rồi thoát ngay), Uses (số lượt còn hiệu lực) }
local devNext = {}

function FishingService:SetDevNext(player, options)
	devNext[player] = options
end

local function inTutorial(data)
	return data ~= nil and type(data.Tutorial) == "table" and data.Tutorial.Done ~= true
end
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

-- Rải mồi nền, bọt nước nổi lên quanh target. Trả về true nếu thành công.
local function throwGroundBaitAt(player, item, target)
	local playerService = services.PlayerService
	local L = playerService:Lang(player)
	local _, zone, waterY = services.WorldService:FindZoneAt(target)
	if not zone then
		notify(player, L.t("Server.FaceSeaGroundBait"), "Error")
		return false
	end
	-- Vùng chưa đủ cấp: không câu được ở đây nên không trừ mồi nền
	local data = playerService:GetData(player)
	if data and data.Level < zone.RequiredLevel then
		notify(player, L.t("Server.ZoneNeedLevel", zone.RequiredLevel, L.name(zone)), "Error")
		return false
	end
	if not playerService:RemoveItem(player, item.Id, 1) then
		return false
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
		ItemId = item.Id,
		Duration = item.Duration or Config.Fishing.GroundBaitDuration,
		Radius = Config.Fishing.GroundBaitRadius,
		Position = position,
	})
	playerService.Events.GroundBaitUsed:Fire(player)
	return true
end

local function needGroundBait(player)
	notify(player, services.PlayerService:Lang(player).t("Server.NeedGroundBait"), "Error")
	Net.fireClient("Fishing", player, "NeedGroundBait", {})
end

local function onThrowGroundBait(player, itemId)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local item = typeof(itemId) == "string" and ItemData.ById[itemId]
	if not data or not item or item.Type ~= "GroundBait" then
		return
	end
	if services.CombatService:IsFighting(player) or services.CraftingService:IsBusy(player) then
		return
	end
	local root = getRoot(player)
	if not root then
		return
	end
	if playerService:GetItemCount(player, itemId) <= 0 then
		needGroundBait(player)
		return
	end
	throwGroundBaitAt(player, item, root.Position + flatLook(root) * Config.Fishing.GroundBaitThrowDistance)
end

-- Món đang có trong túi để dùng tự động: ưu tiên món người chơi đã chọn, không thì món tốt nhất.
-- Mồi nền: món tốt nhất mà vùng câu còn tận dụng được (cấp cá tối đa <= cấp vùng), tránh phí mồi xịn.
local function pickOwned(player, itemType, preferredId, zone)
	local playerService = services.PlayerService
	if typeof(preferredId) == "string" then
		local item = ItemData.ById[preferredId]
		if item and item.Type == itemType and playerService:GetItemCount(player, preferredId) > 0 then
			return item
		end
	end
	local best, fallback
	for _, item in ItemData.ByType[itemType] or {} do
		if playerService:GetItemCount(player, item.Id) > 0 then
			fallback = fallback or item
			if not zone or (item.MaxFishTier or 0) <= zone.MaxTier then
				best = item
			end
		end
	end
	return best or fallback
end

-- ===== Gắn mồi =====
local function attachBait(player, item)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	-- Trả mồi cũ về túi
	if ItemData.ById[data.AttachedBait] then
		playerService:AddItem(player, data.AttachedBait, 1)
	end
	playerService:RemoveItem(player, item.Id, 1)
	data.AttachedBait = item.Id
	playerService:Changed(player)
	notify(
		player,
		playerService:Lang(player).t("Server.BaitAttached", playerService:Lang(player).name(item)),
		"Success"
	)
	Net.fireClient("Fishing", player, "BaitAttached", { BaitId = item.Id })
	playerService.Events.BaitAttached:Fire(player, item.Id)
end

local function onAttachBait(player, baitId)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local item = typeof(baitId) == "string" and ItemData.ById[baitId]
	if not data or not item or item.Type ~= "Bait" then
		return
	end
	local L = playerService:Lang(player)
	if sessions[player] or autoTokens[player] or services.CombatService:IsFighting(player) then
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
	attachBait(player, item)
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

-- xp (tùy chọn): kinh nghiệm câu được, gửi kèm payload "Ended" (trường XP)
function FishingService:EndSession(player, reason, fishEntry, xp)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	FishingVisuals.destroyVisuals(session.Visuals)
	if (reason == "Escaped" or reason == "Snapped") and services.NpcFunService then
		services.NpcFunService:OnMiss(player) -- Ông Tám Mỏ Hỗn chửi người câu hụt
	end
	services.PlayerService:SetRodInHand(player, false)
	if player.Parent then
		Net.fireClient("Fishing", player, "Ended", { Reason = reason, Fish = fishEntry, XP = xp })
	end
end

-- Thêm cá vào giỏ, cập nhật thành tích (cá không cho ngọc trai: ngọc chỉ có khi nạp Robux)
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
	-- Danh hiệu: bậc cá cao nhất (cá phản kháng phải thắng giao tranh mới tính)
	local titleTier = Formulas.nextTitleTier(data.TitleTier, fish.Tier, defeated)
	local newTitle = titleTier > (data.TitleTier or 0)
	data.TitleTier = titleTier
	player:SetAttribute("TitleTier", titleTier)

	playerService:Changed(player, newTitle)
	if newTitle then
		local L = playerService:Lang(player)
		notify(
			player,
			L.t("Server.TitleUnlocked", L.name(Config.Titles[titleTier]), Config.Titles[titleTier].CHA),
			"Rare"
		)
	end
	playerService.Events.FishCaught:Fire(player, entry, defeated)
	return entry
end

-- Lý do không thả câu được ở chỗ này (khóa chuỗi Server.* kèm tham số), nil nếu được
-- castTarget (tùy chọn): chỗ phao rơi — khi Boss Thế Giới còn trên biển, cá thường hoảng sợ không cắn câu
local function castProblem(player, data, root, zone, waterY, castTarget)
	local rodId = data.Equipped.Rod
	if not rodId or not ItemData.ById[rodId] then
		return "Server.NoRodEquipped"
	end
	if data.BrokenRods[rodId] then
		return "Server.RodBroken"
	end
	if #data.FishBag >= services.PlayerService:GetBagCapacity(player) then
		return "Server.FishBagFull"
	end
	if not zone then
		return "Server.FaceSeaToCast"
	end
	if math.abs(root.Position.Y - waterY) > Config.Fishing.MaxWaterHeightDiff then
		return "Server.BadWaterHeight"
	end
	if data.Level < zone.RequiredLevel then
		local L = services.PlayerService:Lang(player)
		return "Server.ZoneNeedLevel", zone.RequiredLevel, L.name(zone)
	end
	-- Người chưa xong hướng dẫn tân thủ vẫn câu cá thường khi có Boss Thế Giới (khỏi kẹt hướng dẫn)
	if not inTutorial(data) and services.WorldBossService:CastOutcome(castTarget) == "Scared" then
		return "WorldBoss.FishScared"
	end
	return nil
end

-- Boss Thế Giới: quăng câu gần boss = vào trận chung (không cần mồi, không tạo phiên câu thường)
local function tryJoinBoss(player, castTarget)
	if not services.WorldBossService:TryJoin(player, castTarget) then
		return false
	end
	Net.fireClient("Fishing", player, "Ended", { Reason = "Fight" })
	return true
end

-- Thả phao xuống castTarget (đã kiểm tra mồi câu). Trả về true nếu bắt đầu phiên câu.
local function startCast(player, castTarget)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local root, _, character = getRoot(player)
	if not data or not root or sessions[player] or services.CombatService:IsFighting(player) then
		return false
	end
	local L = playerService:Lang(player)
	local flat = Vector3.new(castTarget.X - root.Position.X, 0, castTarget.Z - root.Position.Z)
	if flat.Magnitude > Config.Fishing.MaxCastDistance + 4 then
		notify(player, L.t("Server.FaceSeaToCast"), "Error")
		return false
	end
	if tryJoinBoss(player, castTarget) then
		return true
	end
	if data.AttachedBait == "" or not ItemData.ById[data.AttachedBait] then
		notify(player, L.t("Server.NoBaitAttached"), "Error")
		return false
	end
	local _, zone, waterY = services.WorldService:FindZoneAt(castTarget)
	local problem, a, b = castProblem(player, data, root, zone, waterY, castTarget)
	if problem then
		notify(player, L.t(problem, a, b), "Error")
		return false
	end
	local rodId = data.Equipped.Rod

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
	playerService:SetRodInHand(player, true)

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
		return true
	end

	local bait = ItemData.ById[session.Bait]
	local biteSpeed = (bait.BiteSpeed or 0) + chum.Item.BiteSpeed
	local waitTime = Formulas.biteTime(biteSpeed, random01)
	local dev = devNext[player]
	if dev and dev.BiteIn then
		waitTime = dev.BiteIn
	end
	task.delay(waitTime, function()
		if sessions[player] == session and session.State == "Waiting" then
			FishingService:Bite(player, session)
		end
	end)
	return true
end

local function onCast(player)
	local data = services.PlayerService:GetData(player)
	if not data then
		return
	end
	-- Nhấn E khi đang chờ cá = thu câu lại (mồi vẫn còn trên cần)
	local current = sessions[player]
	if current then
		if current.State == "Waiting" then
			FishingService:EndSession(player, "Cancelled")
		end
		return
	end
	if
		autoTokens[player]
		or services.CombatService:IsFighting(player)
		or services.CraftingService:IsBusy(player)
	then
		return
	end
	local root = getRoot(player)
	if not root then
		return
	end
	startCast(player, root.Position + flatLook(root) * Config.Fishing.CastDistance)
end

-- ===== Chạm vào mặt nước: tự rải mồi nền -> gắn mồi -> thả câu =====
local isFiniteVector = Guard.isFiniteVector

-- Điểm thả câu: điểm người chơi chạm (kẹp khoảng cách ngang), không có thì phía trước mặt
local function resolveTarget(root, target)
	local forward = root.Position + flatLook(root) * Config.Fishing.CastDistance
	if not isFiniteVector(target) then
		return forward
	end
	local offset = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
	if offset.Magnitude < 0.01 then
		return forward
	end
	local distance =
		math.clamp(offset.Magnitude, Config.Fishing.MinCastDistance, Config.Fishing.MaxCastDistance)
	return root.Position + offset.Unit * distance
end

local function runAutoFish(player, token, castTarget, groundBaitId, baitId, zone)
	local playerService = services.PlayerService
	local function stillValid()
		return autoTokens[player] == token
			and player.Parent ~= nil
			and sessions[player] == nil
			and not services.CombatService:IsFighting(player)
			and getRoot(player) ~= nil
	end
	-- Chờ hoạt ảnh (góc nhìn thứ nhất) của từng bước diễn xong rồi mới làm bước sau
	local groundBaitDelay = math.max(Config.Fishing.AutoStepDelay, Config.Fishing.GroundBaitActionTime)
	local attachDelay = math.max(Config.Fishing.AutoStepDelay, Config.Fishing.AttachBaitActionTime)

	-- 1. Bọt nước: chưa có quanh chỗ chạm thì rải mồi nền
	if not activeChum(player, castTarget) then
		local item = pickOwned(player, "GroundBait", groundBaitId, zone)
		local chum = chums[player]
		local root = getRoot(player)
		if item then
			if not throwGroundBaitAt(player, item, castTarget) then
				return
			end
			task.wait(groundBaitDelay)
			if not stillValid() then
				return
			end
		elseif
			chum
			and root
			and os.clock() <= chum.ExpiresAt
			and Vector3.new(chum.Position.X - root.Position.X, 0, chum.Position.Z - root.Position.Z).Magnitude
				<= Config.Fishing.MaxCastDistance
		then
			-- Hết mồi nền nhưng bọt nước cũ còn trong tầm: thả câu vào bọt nước đó
			castTarget = Vector3.new(chum.Position.X, castTarget.Y, chum.Position.Z)
		else
			needGroundBait(player)
			return
		end
	end

	-- 2. Mồi câu: chưa gắn thì gắn
	local data = playerService:GetData(player)
	if not data then
		return
	end
	if data.AttachedBait == "" or not ItemData.ById[data.AttachedBait] then
		local bait = pickOwned(player, "Bait", baitId)
		if not bait then
			notify(player, playerService:Lang(player).t("Server.NeedBait"), "Error")
			Net.fireClient("Fishing", player, "NeedBait", {})
			return
		end
		attachBait(player, bait)
		task.wait(attachDelay)
		if not stillValid() then
			return
		end
	end

	-- 3. Thả câu đúng chỗ chạm
	startCast(player, castTarget)
end

local function onAutoFish(player, target, groundBaitId, baitId)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data then
		return
	end
	-- Fishing "AutoStopped" { Reason }: báo client tắt đồng hồ "Đang chuẩn bị..." khi tự câu dừng
	-- giữa chừng mà không có sự kiện Fishing nào khác (docs/REQUESTS_FROM_UI.md mục 1)
	-- Reason: "Busy" (giao tranh / đi cầu / đang kéo cá), "NoCharacter", "CastProblem", "Interrupted"
	local function stopped(reason)
		if player.Parent then
			Net.fireClient("Fishing", player, "AutoStopped", { Reason = reason })
		end
	end
	-- Đang chờ cá cắn: chạm lần nữa = thu câu
	local current = sessions[player]
	if current then
		if current.State == "Waiting" then
			FishingService:EndSession(player, "Cancelled")
		else
			-- Đang kéo / đang chấm kết quả (client có thể đã về Idle vì mất ReelResult): trả lời để
			-- client không treo đồng hồ "Đang chuẩn bị..."
			stopped("Busy")
		end
		return
	end
	if autoTokens[player] then
		return -- đang tự câu: client vẫn chờ lần đó
	end
	if services.CombatService:IsFighting(player) or services.CraftingService:IsBusy(player) then
		stopped("Busy")
		return
	end
	local root = getRoot(player)
	if not root then
		stopped("NoCharacter")
		return
	end
	local castTarget = resolveTarget(root, target)
	if tryJoinBoss(player, castTarget) then
		return
	end
	-- Kiểm tra trước để không phí mồi nền khi đằng nào cũng không thả câu được
	local _, zone, waterY = services.WorldService:FindZoneAt(castTarget)
	local problem, a, b = castProblem(player, data, root, zone, waterY, castTarget)
	if problem then
		notify(player, playerService:Lang(player).t(problem, a, b), "Error")
		stopped("CastProblem")
		return
	end
	local token = {}
	autoTokens[player] = token
	task.spawn(function()
		local ok, err = pcall(runAutoFish, player, token, castTarget, groundBaitId, baitId, zone)
		if autoTokens[player] == token then
			autoTokens[player] = nil
			-- Không thả câu được (đi xa, bị giao tranh, hết mồi...): báo client dừng chờ
			if sessions[player] == nil then
				stopped("Interrupted")
			end
		end
		if not ok then
			warn("[FishingService] AutoFish lỗi:", err)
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
	if services.WorldBossService:IsAlive() and not inTutorial(data) then
		-- Boss Thế Giới xuất hiện trong lúc chờ: cá thường hoảng sợ bỏ đi
		notify(player, playerService:Lang(player).t("WorldBoss.FishScared"), "Error")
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
	local weight = Formulas.rollWeight(species, rng:NextNumber())
	local dev = devNext[player]
	if dev then
		dev.Uses = (dev.Uses or 1) - 1
		if dev.Uses <= 0 then
			devNext[player] = nil
		end
		if dev.Tier and FishData.ByTier[dev.Tier] then
			tier = dev.Tier
			pool = FishData.ByTier[tier]
			species = pool[rng:NextInteger(1, #pool)]
			minLevel, maxLevel = Formulas.fishLevelRange(tier)
			weight = Formulas.rollWeight(species, if dev.Giant then 0.98 else rng:NextNumber())
		end
		session.NoFight = dev.NoFight == true
	end
	session.Fish = {
		Species = species.Id,
		Tier = tier,
		Level = rng:NextInteger(minLevel, maxLevel),
		Weight = Util.round(weight, 2),
	}

	-- Cá đã cắn: mồi bị ăn mất
	data.AttachedBait = ""
	playerService:Changed(player)

	local easy = dev ~= nil and dev.Easy == true
	local difficulty = Formulas.reelDifficulty(if easy then 1 else tier, derived.HookTier)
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
		Fights = Formulas.fishFights(session.Fish.Tier) and not session.NoFight,
		HookTooWeak = tier > derived.HookTier and not easy,
	})
	if dev and dev.Miss then
		-- Cảnh câu trượt: cá giật phao rồi thoát
		task.delay(Config.Fishing.ReelIntroDelay + 1.2, function()
			if sessions[player] == session and session.State == "Reeling" then
				FishingService:EndSession(player, "Escaped")
			end
		end)
	end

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
		if Formulas.fishFights(fish.Tier) and not session.NoFight then
			sessions[player] = nil
			FishingVisuals.destroyVisuals(session.Visuals)
			Net.fireClient("Fishing", player, "Ended", { Reason = "Fight" })
			services.CombatService:StartFight(player, fish, session.BobberPosition, session.WaterY)
		else
			local entry = FishingService:GiveFish(player, fish, false)
			local xp = Formulas.catchXpReward(fish.Level, data.Level, fish.Tier)
			if entry and xp > 0 then
				playerService:AddXP(player, xp)
			end
			FishingService:EndSession(player, "Caught", entry, if entry then xp else nil)
		end
	elseif result == "Exhausted" then
		notify(player, playerService:Lang(player).t("Server.Exhausted"), "Error")
		FishingService:EndSession(player, "Exhausted")
	elseif result == "Snapped" then
		-- Còn cần dự phòng cùng loại: bỏ cần gãy, câu tiếp ngay. Cái cuối cùng thì gãy, phải sửa ở tiệm.
		local rodId = data.Equipped.Rod
		local rod = ItemData.ById[rodId]
		if rod and playerService:GetItemCount(player, rodId) > 1 then
			playerService:RemoveItem(player, rodId, 1)
			local L = playerService:Lang(player)
			notify(
				player,
				L.t("Server.RodSpareUsed", L.name(rod), playerService:GetItemCount(player, rodId)),
				"Info"
			)
		else
			data.BrokenRods[rodId] = true
		end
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
	Net.onServerEvent("AutoFish", onAutoFish)
	Net.onServerEvent("CancelFishing", onCancel)
	Net.onServerEvent("ReelResult", onReelResult)
	-- Danh hiệu hiện cho mọi client (tên trên đầu, NPC phản ứng)
	services.PlayerService.Events.Loaded:Connect(function(player)
		local data = services.PlayerService:GetData(player)
		player:SetAttribute("TitleTier", data and data.TitleTier or 0)
	end)
end

function FishingService:Start()
	Players.PlayerRemoving:Connect(function(player)
		autoTokens[player] = nil
		devNext[player] = nil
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
