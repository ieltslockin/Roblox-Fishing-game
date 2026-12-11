-- NpcFunService: Ông Tám Mỏ Hỗn (NPC gắn tag NpcFunRules.Tag, dựng trong World/Harbor).
--   * Người chơi bấm prompt Đấm (E) / Đá (R) -> tăng Bruise, bị đá thì đặt KickAt (bay ra hồ rồi bò về).
--   * Người chơi gần đó câu hụt (cá thoát / đứt dây) -> JeerSerial tăng, mọi client hiện câu chửi.
--   * Server KHÔNG di chuyển model: client tự vẽ đường bay / bơi / bò theo KickAt (mượt, ít băng thông).
-- Attribute trên model: Bruise (0..1), State ("Idle" | "Kicked"), KickAt (giờ server), HitSerial, HitKind, HitBy,
--   JeerSerial, JeerBy. Không cần remote mới (ProximityPromptService chạy sẵn trên server).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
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

local function setPromptsEnabled(model, enabled)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then
			descendant.Enabled = enabled
		end
	end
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

local function npcOfPrompt(prompt)
	local model = prompt:FindFirstAncestorWhichIsA("Model")
	while model and not npcs[model] do
		model = model.Parent and model.Parent:FindFirstAncestorWhichIsA("Model")
	end
	return model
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
		setPromptsEnabled(model, false)
		task.delay(Rules.kickDuration(), function()
			if model.Parent then
				model:SetAttribute("State", "Idle")
				setPromptsEnabled(model, true)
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

function NpcFunService:Init(_services) end

function NpcFunService:Start()
	for _, model in CollectionService:GetTagged(Rules.Tag) do
		register(model)
	end
	CollectionService:GetInstanceAddedSignal(Rules.Tag):Connect(register)
	CollectionService:GetInstanceRemovedSignal(Rules.Tag):Connect(function(model)
		npcs[model] = nil
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		local interaction = prompt:GetAttribute("Interaction")
		if interaction ~= "NpcPunch" and interaction ~= "NpcKick" then
			return
		end
		local model = npcOfPrompt(prompt)
		if model then
			NpcFunService:Hit(player, model, if interaction == "NpcKick" then "Kick" else "Punch")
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
