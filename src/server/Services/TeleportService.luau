-- TeleportService: dịch chuyển nhanh (nút [+] trong bảng Nhân Vật, nút 📍 ở Bàn Chế Tạo).
--
-- Client gửi Net "Teleport"(destination, arg):
--   "Fishing"  arg = độ hiếm cá muốn câu (tùy chọn) -> vùng câu phù hợp với cấp người chơi
--   "Training" arg = chỉ số (STR..CHA) hoặc FacilityId -> nơi tập gợi ý (Config.Training.StatFacility)
--   "Outhouse" | "Wheat" | "Shop" | "Quest" | "Craft"
-- Server trả World "Teleported" { Destination, ZoneId?, FacilityId?, Stat?, Tier? }.
--
-- Điểm đến: ưu tiên Part gắn tag "TeleportPoint" có attribute Destination =
--   "Fishing_<ZoneId>", "Training_<FacilityId>", "Outhouse", "Wheat", "Shop", "Quest", "Craft"
--   (nhân vật đứng tại Part, quay mặt theo LookVector). Không có thì tự tìm chỗ đứng:
--   - vùng câu: mặt đất (cầu cảng / bờ) trong vùng, gần giữa vùng, phía trước có mặt nước để thả câu;
--   - vật thể (NPC, nhà xí, nơi tập, ...): chỗ trống trước mặt vật thể.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Guard = require(Shared.Guard)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local ZoneData = require(Shared.ZoneData)

local TeleportService = {}

TeleportService.Tag = "TeleportPoint"

local services
local lastTeleport = {} -- [player] = os.clock()
local standCache = {} -- [khóa] = CFrame (map tĩnh nên chỉ tính một lần)

local OBJECT_DESTINATIONS = {
	Outhouse = "Outhouse",
	Wheat = "Wheat",
	Shop = "Shop",
	Quest = "Quest",
	Craft = "Craft",
}

local function notifyT(player, kind, key, ...)
	services.PlayerService:NotifyT(player, kind, key, ...)
end

-- ===== Tìm chỗ đứng =====
local function taggedPoint(destination)
	for _, point in CollectionService:GetTagged(TeleportService.Tag) do
		if point:IsA("BasePart") and point:GetAttribute("Destination") == destination then
			return point.CFrame
		end
	end
	return nil
end

local function rayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	params.RespectCanCollide = true
	return params
end

-- Mặt đất đứng được tại (x, z): bắn tia từ fromY xuống tới minY
local function groundAt(params, x, z, fromY, minY)
	local result = workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, minY - fromY - 1, 0), params)
	if result and result.Position.Y >= minY then
		return result.Position
	end
	return nil
end

-- Chỗ có đủ khoảng trống cho nhân vật không
local function isClear(position)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	overlap.FilterDescendantsInstances = exclude
	overlap.RespectCanCollide = true
	local parts = workspace:GetPartBoundsInBox(
		CFrame.new(position + Vector3.new(0, 3, 0)),
		Vector3.new(2.5, 4.5, 2.5),
		overlap
	)
	return #parts == 0
end

local function findZonePart(zoneId)
	for _, zonePart in CollectionService:GetTagged(services.WorldService.Tags.Zone) do
		if zonePart:IsA("BasePart") and zonePart:GetAttribute("ZoneId") == zoneId then
			return zonePart
		end
	end
	return nil
end

-- Chỗ đứng câu cá trong một vùng: đất trong vùng, phía trước CastDistance là mặt nước
local function fishingStand(zoneId)
	local cached = taggedPoint("Fishing_" .. zoneId) or standCache["Fishing_" .. zoneId]
	if cached then
		return cached
	end
	local zonePart = findZonePart(zoneId)
	if not zonePart then
		return nil
	end
	local params = rayParams()
	local size, frame = zonePart.Size, zonePart.CFrame
	local waterY = (frame * CFrame.new(0, size.Y / 2, 0)).Position.Y
	local center = frame.Position
	local samples = {}
	local steps = 12
	for ix = -steps, steps do
		for iz = -steps, steps do
			local world = frame
				* CFrame.new(ix / steps * size.X * 0.45, size.Y / 2, iz / steps * size.Z * 0.45)
			table.insert(samples, world.Position)
		end
	end
	table.sort(samples, function(a, b)
		return (Vector2.new(a.X - center.X, a.Z - center.Z)).Magnitude
			< (Vector2.new(b.X - center.X, b.Z - center.Z)).Magnitude
	end)
	local castDistance = Config.Fishing.CastDistance
	for _, sample in samples do
		local ground = groundAt(params, sample.X, sample.Z, waterY + 40, waterY + 0.2)
		if ground and isClear(ground) then
			-- Hướng quay mặt: hướng nào phía trước là mặt nước thì thả câu được
			for step = 0, 7 do
				local angle = step * math.pi / 4
				local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local target = ground + direction * castDistance
				local inside = services.WorldService:FindZoneAt(target) == zonePart
				if inside and not groundAt(params, target.X, target.Z, waterY + 40, waterY + 0.2) then
					local stand = CFrame.lookAt(ground, ground + direction)
					standCache["Fishing_" .. zoneId] = stand
					return stand
				end
			end
		end
	end
	return nil
end

local function instancePivot(instance)
	if instance:IsA("Model") then
		local cframe, size = instance:GetBoundingBox()
		return instance:GetPivot(), cframe, size
	elseif instance:IsA("BasePart") then
		return instance.CFrame, instance.CFrame, instance.Size
	end
	return nil
end

-- Chỗ trống trước mặt một vật thể (NPC, nhà xí, nơi tập, ...), quay mặt về phía vật thể
local function standNear(instance)
	local pivot, box, size = instancePivot(instance)
	if not pivot then
		return nil
	end
	local params = rayParams()
	local baseY = box.Position.Y - size.Y / 2
	local radius = math.max(size.X, size.Z) / 2
	local directions = { pivot.LookVector, -pivot.LookVector, pivot.RightVector, -pivot.RightVector }
	for step = 0, 7 do
		local angle = step * math.pi / 4
		table.insert(directions, Vector3.new(math.cos(angle), 0, math.sin(angle)))
	end
	for _, extra in { 3, 6, 10 } do
		for _, direction in directions do
			local flat = Vector3.new(direction.X, 0, direction.Z)
			if flat.Magnitude > 0.01 then
				local position = box.Position + flat.Unit * (radius + extra)
				local ground = groundAt(params, position.X, position.Z, baseY + 25, baseY - 6)
				if ground and math.abs(ground.Y - baseY) <= 3 and isClear(ground) then
					return CFrame.lookAt(ground, Vector3.new(box.Position.X, ground.Y, box.Position.Z))
				end
			end
		end
	end
	return CFrame.new(box.Position + Vector3.new(0, size.Y / 2 + 2, 0))
end

local function objectStand(destination, tag, predicate)
	local point = taggedPoint(destination)
	if point then
		return point
	end
	local candidates = {}
	for _, instance in CollectionService:GetTagged(tag) do
		if not predicate or predicate(instance) then
			table.insert(candidates, instance)
		end
	end
	if #candidates == 0 then
		return nil
	end
	-- Nhiều vật thể (ví dụ các khóm lúa): chọn cái gần tâm của cả nhóm
	local target = candidates[1]
	if #candidates > 1 then
		local sum = Vector3.zero
		for _, instance in candidates do
			sum += instance:GetPivot().Position
		end
		local centroid = sum / #candidates
		table.sort(candidates, function(a, b)
			return (a:GetPivot().Position - centroid).Magnitude < (b:GetPivot().Position - centroid).Magnitude
		end)
		target = candidates[1]
	end
	return standNear(target)
end

-- Vùng câu cho cấp người chơi; tier: độ hiếm muốn câu (tùy chọn). Trả về zone, đủ cấp để câu tier đó không.
local function chooseZone(level, tier)
	local allowed = {}
	for _, zone in ZoneData do
		if level >= zone.RequiredLevel then
			table.insert(allowed, zone)
		end
	end
	table.sort(allowed, function(a, b)
		return a.MaxTier < b.MaxTier
	end)
	local best = allowed[#allowed]
	if tier then
		for _, zone in allowed do
			if zone.MaxTier >= tier then
				return zone, true
			end
		end
		return best, false
	end
	return best, true
end

local function lockedZoneFor(tier)
	local result
	for _, zone in ZoneData do
		if zone.MaxTier >= tier and (not result or zone.RequiredLevel < result.RequiredLevel) then
			result = zone
		end
	end
	return result
end

-- ===== Xử lý yêu cầu =====
local function moveCharacter(player, stand)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then
		return false
	end
	local lift = humanoid.HipHeight + root.Size.Y / 2 + 0.2
	character:PivotTo(stand + Vector3.new(0, lift, 0))
	return true
end

-- force = true: lệnh dev (bỏ qua thời gian chờ). Trả về true nếu đã dịch chuyển.
local function onTeleport(player, destination, arg, force)
	local data = services.PlayerService:GetData(player)
	if not data or typeof(destination) ~= "string" then
		return false
	end
	local now = os.clock()
	local last = lastTeleport[player] or -math.huge
	if force ~= true and now - last < Config.Teleport.Cooldown then
		notifyT(player, "Info", "Teleport.Cooldown", math.ceil(Config.Teleport.Cooldown - (now - last)))
		return false
	end
	if services.CraftingService:IsBusy(player) then
		notifyT(player, "Info", "Gather.PoopBusy")
		return false
	end
	if not services.FishingService:CancelForTeleport(player) then
		notifyT(player, "Error", "Teleport.Busy")
		return false
	end

	local L = services.PlayerService:Lang(player)
	local tags = services.WorldService.Tags
	local stand
	local payload = { Destination = destination }
	local messages = {}

	if destination == "Fishing" then
		local tier = Guard.quantity(arg, 1, #Rarities, nil)
		local zone, reachable = chooseZone(data.Level, tier)
		if not zone then
			return false
		end
		stand = fishingStand(zone.Id)
		payload.ZoneId = zone.Id
		payload.Tier = tier
		table.insert(messages, { "Success", L.t("Teleport.ArrivedFishing", L.name(zone)) })
		if tier then
			if not reachable then
				local locked = lockedZoneFor(tier)
				if locked then
					table.insert(messages, {
						"Info",
						L.t(
							"Teleport.TierLocked",
							L.name(Rarities[tier]),
							L.name(locked),
							locked.RequiredLevel
						),
					})
				end
			end
			table.insert(
				messages,
				{ "Info", L.t("Teleport.MaterialHint", tier, L.name(Rarities[tier]), tier) }
			)
		end
	elseif destination == "Training" then
		local facilityId = if typeof(arg) == "string" then (Config.Training.StatFacility[arg] or arg) else nil
		local facility = facilityId and Config.Training.Facilities[facilityId]
		if not facility then
			return false
		end
		stand = objectStand("Training_" .. facilityId, tags.Training, function(instance)
			return instance:GetAttribute("FacilityId") == facilityId
		end)
		payload.FacilityId = facilityId
		payload.Stat = if typeof(arg) == "string" and Config.StatInfo[arg] then arg else nil
		table.insert(
			messages,
			{ "Success", L.t("Teleport.ArrivedTraining", facility.Icon, L.name(facility)) }
		)
	elseif OBJECT_DESTINATIONS[destination] then
		local tag = ({
			Outhouse = tags.Outhouse,
			Wheat = tags.Wheat,
			Shop = tags.Shop,
			Quest = tags.Quest,
			Craft = tags.Craft,
		})[destination]
		stand = objectStand(destination, tag)
		table.insert(messages, { "Success", L.t("Teleport.Arrived" .. destination) })
	else
		return false
	end

	if not stand then
		notifyT(player, "Error", "Teleport.NotFound")
		return false
	end
	if not moveCharacter(player, stand) then
		return false
	end
	lastTeleport[player] = now
	Net.fireClient("World", player, "Teleported", payload)
	if force ~= true then -- quay phim (dev): không hiện thông báo lên khung hình
		for _, message in messages do
			services.PlayerService:Notify(player, message[2], message[1])
		end
	end
	services.PlayerService.Events.Teleported:Fire(player, destination)
	return true
end

-- Bảng thử / chế độ quay phim (DevService): dịch chuyển ngay, không chờ
function TeleportService:DevTeleport(player, destination, arg)
	return onTeleport(player, destination, arg, true)
end

-- Bảng thử: đặt nhân vật đứng tại stand (CFrame mặt đất, nhìn theo LookVector)
function TeleportService:DevMoveTo(player, stand)
	if not services.FishingService:CancelForTeleport(player) then
		return false
	end
	if not moveCharacter(player, stand) then
		return false
	end
	Net.fireClient("World", player, "Teleported", { Destination = "Dev" })
	return true
end

function TeleportService:Init(allServices)
	services = allServices
	Net.onServerEvent("Teleport", function(player, destination, arg)
		onTeleport(player, destination, arg) -- không cho client gửi tham số force
	end)
end

function TeleportService:Start()
	Players.PlayerRemoving:Connect(function(player)
		lastTeleport[player] = nil
	end)
	-- Map thay đổi (điểm dịch chuyển mới) -> tính lại chỗ đứng
	CollectionService:GetInstanceAddedSignal(TeleportService.Tag):Connect(function()
		table.clear(standCache)
	end)
end

return TeleportService
