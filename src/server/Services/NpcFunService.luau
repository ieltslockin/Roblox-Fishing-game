-- NpcFunService: Ông Tám Mỏ Hỗn (NPC gắn tag NpcFunRules.Tag, dựng trong World/Harbor).
--   * Người chơi bấm / chạm vào ông (client Visuals/NpcFun gửi remote "NpcHit" kèm "Punch" | "Kick") -> tăng Bruise,
--     bị đá thì đặt KickAt (bay ra hồ rồi bò về). Server tự tìm Ông Tám gần người chơi nhất và kiểm khoảng cách.
--   * Người chơi gần đó câu hụt (cá thoát / đứt dây) -> JeerSerial tăng, mọi client hiện câu chửi.
--   * Server KHÔNG di chuyển model: client tự vẽ đường bay / bơi / bò theo KickAt (mượt, ít băng thông).
-- Attribute trên model: Bruise (0..1), State ("Idle" | "Kicked"), KickAt (giờ server), HitSerial, HitKind, HitBy,
--   JeerSerial, JeerBy.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Net)
local Rules = require(Shared.NpcFunRules)

local NpcFunService = {}

local npcs = {} -- [Model] = { LastHit = os.clock(), LastJeer = os.clock() }
local lastHitBy = {} -- [Player] = os.clock()

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function rootOf(model)
	return model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
end

local function register(model)
	if npcs[model] or not model:IsA("Model") then
		return
	end
	npcs[model] = { LastHit = -math.huge, LastJeer = -math.huge }
	model:SetAttribute("Bruise", 0)
	model:SetAttribute("State", "Idle")
	model:SetAttribute("HitSerial", 0)
	model:SetAttribute("JeerSerial", 0)
end

-- Ông Tám gần người chơi nhất trong tầm đánh (nil nếu không có)
local function npcInReach(player)
	local character = player.Character
	local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
	if not playerRoot then
		return nil
	end
	local best, bestDistance = nil, Rules.HitRange + 2 -- +2: bù trễ mạng khi người chơi đang bước
	for model in npcs do
		local root = rootOf(model)
		local distance = root and (root.Position - playerRoot.Position).Magnitude
		if distance and distance <= bestDistance then
			best, bestDistance = model, distance
		end
	end
	return best
end

function NpcFunService:Hit(player, model, kind)
	local entry = npcs[model]
	if not entry or (kind ~= "Punch" and kind ~= "Kick") then
		return false
	end
	local now = os.clock()
	if (lastHitBy[player] or -math.huge) + Rules.Cooldown > now then
		return false
	end
	if model:GetAttribute("State") ~= "Idle" then
		return false
	end
	lastHitBy[player] = now
	entry.LastHit = now
	model:SetAttribute("Bruise", Rules.hit(model:GetAttribute("Bruise") or 0, kind))
	model:SetAttribute("HitKind", kind)
	model:SetAttribute("HitBy", player.UserId)
	model:SetAttribute("HitSerial", (model:GetAttribute("HitSerial") or 0) + 1)
	if kind == "Kick" then
		model:SetAttribute("KickAt", serverNow())
		model:SetAttribute("State", "Kicked")
		task.delay(Rules.kickDuration(), function()
			if model.Parent then
				model:SetAttribute("State", "Idle")
			end
		end)
	end
	return true
end

-- FishingService gọi khi người chơi câu hụt (cá thoát / đứt dây)
function NpcFunService:OnMiss(player)
	local character = player.Character
	local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
	if not playerRoot then
		return
	end
	local now = os.clock()
	for model, entry in npcs do
		local root = rootOf(model)
		if
			root
			and model:GetAttribute("State") == "Idle"
			and entry.LastJeer + Rules.JeerCooldown <= now
			and (root.Position - playerRoot.Position).Magnitude <= Rules.JeerRange
		then
			entry.LastJeer = now
			model:SetAttribute("JeerBy", player.UserId)
			model:SetAttribute("JeerSerial", (model:GetAttribute("JeerSerial") or 0) + 1)
		end
	end
end

-- Chế độ quay phim: đặt độ bầm cho mọi Ông Tám (về đứng chỗ cũ)
function NpcFunService:DevSet(bruise)
	for model, entry in npcs do
		entry.LastHit = os.clock()
		model:SetAttribute("Bruise", math.clamp(bruise, 0, 1))
	end
end

-- Chế độ quay phim: người chơi đá Ông Tám gần nhất (bỏ qua tầm đánh / hồi chiêu)
function NpcFunService:DevKick(player)
	local best, bestDistance = nil, math.huge
	local character = player.Character
	local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
	for model in npcs do
		local root = rootOf(model)
		local distance = if root and playerRoot then (root.Position - playerRoot.Position).Magnitude else 0
		if model:GetAttribute("State") == "Idle" and distance < bestDistance then
			best, bestDistance = model, distance
		end
	end
	if not best then
		return false
	end
	lastHitBy[player] = nil
	return self:Hit(player, best, "Kick")
end

function NpcFunService:Init(_services) end

function NpcFunService:Start()
	for _, model in CollectionService:GetTagged(Rules.Tag) do
		register(model)
	end
	CollectionService:GetInstanceAddedSignal(Rules.Tag):Connect(register)
	CollectionService:GetInstanceRemovedSignal(Rules.Tag):Connect(function(model)
		npcs[model] = nil
	end)

	Net.onServerEvent("NpcHit", function(player, kind)
		if kind ~= "Punch" and kind ~= "Kick" then
			return
		end
		local model = npcInReach(player)
		if model then
			NpcFunService:Hit(player, model, kind)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastHitBy[player] = nil
	end)

	-- Hồi bầm tím (cập nhật attribute mỗi 0.5 giây, làm tròn để đỡ gửi mạng)
	task.spawn(function()
		local step = 0.5
		while true do
			task.wait(step)
			local now = os.clock()
			for model, entry in npcs do
				local bruise = model:GetAttribute("Bruise") or 0
				if bruise > 0 then
					local nextValue = Rules.recover(bruise, now - entry.LastHit, step)
					nextValue = math.floor(nextValue * 100 + 0.5) / 100
					if nextValue ~= bruise then
						model:SetAttribute("Bruise", nextValue)
					end
				end
			end
		end
	end)
end

return NpcFunService
