-- CombatService: giao tranh với cá phản kháng (kiểu cutscene).
--   * Cá nằm DƯỚI NƯỚC và bắn đòn lên làn của người chơi (trái / giữa / phải).
--     Trước mỗi đòn có báo hiệu (Windup) để người chơi bấm trái/phải né.
--   * Cá hiếm (từ Config.Combat.RareCutsceneTier) có cutscene xuất hiện riêng: nhảy vọt khỏi mặt nước.
--   * Người chơi dùng bảng kỹ năng (1-6). Kỹ năng yếu đánh ngay; kỹ năng mạnh chuyển sang cutscene,
--     cá ngừng tấn công trong lúc đó và chỉ mất máu SAU khi cutscene kết thúc.
--   * Đánh chết cá -> nhận cá + kinh nghiệm (cách DUY NHẤT để lên cấp).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishAttackData = require(Shared.FishAttackData)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local SkillData = require(Shared.SkillData)

local FishVisuals = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("FishVisuals"))

local CombatService = {}

local services
local fights = {} -- [player] = trận đấu hiện tại
local cooldowns = {} -- [player][skillId] = thời điểm hết hồi chiêu
local rng = Random.new()
local LANES = { -1, 0, 1 }

local function random01()
	return rng:NextNumber()
end

local function getRoot(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil
end

-- ===== Trận đấu =====
function CombatService:IsFighting(player)
	return fights[player] ~= nil
end

-- Làn hiện tại ở server (cho kiểm thử)
function CombatService:GetLane(player)
	local fight = fights[player]
	return fight and fight.Lane
end

function CombatService:StartFight(player, fish, spawnPosition, waterY)
	local root, humanoid = getRoot(player)
	local species = FishData.ById[fish.Species]
	if not root or not species then
		services.PlayerService:NotifyT(player, "Error", "Server.FishEscaped")
		if player.Parent then
			Net.fireClient(
				"Combat",
				player,
				"End",
				{ Result = "Escaped", FishName = species and species.Name or "?", SpeciesId = fish.Species }
			)
		end
		return
	end
	local stats = Formulas.fishCombatStats(fish.Level, fish.Tier)
	local depth = Config.Combat.FishDepth + species.Length * 0.12
	local fishPosition = Vector3.new(spawnPosition.X, waterY - depth, spawnPosition.Z)
	local facing = Vector3.new(root.Position.X, fishPosition.Y, root.Position.Z)
	if (facing - fishPosition).Magnitude < 0.1 then
		facing = fishPosition + Vector3.new(-1, 0, 0)
	end
	local baseCFrame = CFrame.lookAt(fishPosition, facing)
	local model, healthFill =
		FishVisuals.buildFishModel(species, fish.Tier, fish.Level, baseCFrame, depth + 4)
	local rarity = Rarities[fish.Tier]

	local derived = services.PlayerService:GetDerived(player)
	local now = os.clock()
	local isRare = fish.Tier >= Config.Combat.RareCutsceneTier
	local introDuration = if isRare then Config.Combat.IntroDuration else 0
	local fight = {
		Fish = fish,
		Species = species,
		Stats = stats,
		HP = stats.MaxHP,
		MaxHP = stats.MaxHP,
		Model = model,
		HealthFill = healthFill,
		Ripple = FishVisuals.buildRipple(
			Vector3.new(fishPosition.X, waterY + 0.05, fishPosition.Z),
			species.Length * 1.2,
			rarity.Color
		),
		BaseCFrame = baseCFrame,
		Depth = depth,
		LeapHeight = depth + species.Length * 0.6 + 4,
		Phase = rng:NextNumber() * math.pi * 2,
		Lane = 0,
		LastLaneChange = 0,
		StunUntil = 0,
		BuffUntil = 0,
		Mana = derived and derived.MaxMana or 0, -- mana đầy khi vào trận
		MaxMana = derived and derived.MaxMana or 0,
		ManaRegen = derived and derived.ManaRegen or 0,
		LastManaTick = now,
		PausedUntil = now + introDuration, -- cá không tấn công trong cutscene
		IntroStart = now,
		IntroDuration = introDuration,
		StartedAt = now,
		NextAttackAt = now + introDuration + 2,
		Pending = nil,
		ShotStart = nil,
		SavedWalkSpeed = humanoid.WalkSpeed,
		SavedJumpPower = humanoid.JumpPower,
		SavedJumpHeight = humanoid.JumpHeight,
	}
	fights[player] = fight
	services.PlayerService:SetRodInHand(player, true)
	cooldowns[player] = cooldowns[player] or {}

	-- Khóa di chuyển tự do: trong giao tranh chỉ né theo làn
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0

	Net.fireClient("Combat", player, "Start", {
		SpeciesId = species.Id,
		FishName = species.Name,
		Tier = fish.Tier,
		Level = fish.Level,
		MaxHP = fight.MaxHP,
		FishPosition = fishPosition,
		WaterY = waterY,
		LaneSpacing = Config.Combat.LaneSpacing,
		Intro = introDuration,
		LeapHeight = fight.LeapHeight,
		Mana = fight.Mana,
		MaxMana = fight.MaxMana,
		ManaRegen = fight.ManaRegen,
	})
end

-- ===== Trận Boss Thế Giới (WorldBossService) =====
-- Mỗi người có trận riêng (làn, mana, hồi chiêu, đòn telegraph như thường) nhưng KHÔNG có mô hình cá riêng
-- và máu boss là số chung ở WorldBossService. boss = { Species, Level, Stats, Position, WaterY,
-- MaxFightDistance, HP, MaxHP }. Trả về true nếu đã vào trận.
function CombatService:StartBossFight(player, boss)
	local root, humanoid = getRoot(player)
	if not root or fights[player] then
		return false
	end
	local species = boss.Species
	local derived = services.PlayerService:GetDerived(player)
	local now = os.clock()
	local fishPosition = boss.Position
	local facing = Vector3.new(root.Position.X, fishPosition.Y, root.Position.Z)
	if (facing - fishPosition).Magnitude < 0.1 then
		facing = fishPosition + Vector3.new(-1, 0, 0)
	end
	local fight = {
		Boss = boss,
		Fish = { Species = species.Id, Tier = species.Tier, Level = boss.Level, Weight = species.MinWeight },
		Species = species,
		Stats = boss.Stats,
		HP = boss.HP,
		MaxHP = boss.MaxHP,
		BaseCFrame = CFrame.lookAt(fishPosition, facing),
		Lane = 0,
		LastLaneChange = 0,
		StunUntil = 0,
		BuffUntil = 0,
		Mana = derived and derived.MaxMana or 0,
		MaxMana = derived and derived.MaxMana or 0,
		ManaRegen = derived and derived.ManaRegen or 0,
		LastManaTick = now,
		PausedUntil = now,
		StartedAt = now,
		NextAttackAt = now + 2,
		Pending = nil,
		SavedWalkSpeed = humanoid.WalkSpeed,
		SavedJumpPower = humanoid.JumpPower,
		SavedJumpHeight = humanoid.JumpHeight,
	}
	fights[player] = fight
	services.PlayerService:SetRodInHand(player, true)
	cooldowns[player] = cooldowns[player] or {}
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	Net.fireClient("Combat", player, "Start", {
		SpeciesId = species.Id,
		FishName = species.Name,
		Tier = species.Tier,
		Level = boss.Level,
		MaxHP = boss.MaxHP,
		HP = boss.HP,
		Boss = true,
		FishPosition = fishPosition,
		WaterY = boss.WaterY,
		LaneSpacing = Config.Combat.LaneSpacing,
		Intro = 0,
		LeapHeight = 8,
		Mana = fight.Mana,
		MaxMana = fight.MaxMana,
		ManaRegen = fight.ManaRegen,
	})
	return true
end

-- Boss bị hạ / bỏ đi: kết thúc trận boss của mọi người (Combat "End" Result = "BossOver")
function CombatService:EndBossFights()
	for player, fight in fights do
		if fight.Boss then
			self:EndFight(player, "BossOver")
		end
	end
end

-- Máu boss đổi do người khác đánh: cập nhật thanh máu trong bảng giao tranh của mọi người đang đánh boss
function CombatService:BroadcastBossHP(hp, maxHP)
	for player, fight in fights do
		if fight.Boss then
			fight.HP = hp
			fight.MaxHP = maxHP
			Net.fireClient("Combat", player, "FishHP", { FishHP = hp, FishMaxHP = maxHP })
		end
	end
end

function CombatService:EndFight(player, result)
	local fight = fights[player]
	if not fight then
		return
	end
	fights[player] = nil
	services.PlayerService:SetRodInHand(player, false)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = fight.SavedWalkSpeed
		humanoid.JumpPower = fight.SavedJumpPower
		humanoid.JumpHeight = fight.SavedJumpHeight
	end

	local payload = { Result = result, FishName = fight.Species.Name, SpeciesId = fight.Species.Id }
	if fight.Boss then
		-- Trận boss: không có mô hình riêng, quà do WorldBossService phát
		if player.Parent then
			Net.fireClient("Combat", player, "End", payload)
		end
		return
	end
	if result == "Victory" and player.Parent then
		local playerService = services.PlayerService
		local data = playerService:GetData(player)
		if data then
			local xp = Formulas.xpReward(fight.Fish.Level, data.Level, fight.Fish.Tier)
			data.Records.TotalDefeated += 1
			payload.Fish = services.FishingService:GiveFish(player, fight.Fish, true)
			playerService:AddXP(player, xp)
			payload.XP = xp
		end
	end
	FishVisuals.despawnFish(fight, result == "Victory")
	if player.Parent then
		Net.fireClient("Combat", player, "End", payload)
	end
end

local function cancelPendingAttack(player, fight)
	if fight.Pending then
		fight.Pending = nil
		Net.fireClient("Combat", player, "AttackCancelled", {})
	end
end

local function beginAttack(player, fight, now)
	local attack = FishAttackData.pick(fight.Fish.Tier, random01)
	local lanes = { fight.Lane }
	if attack.Lanes >= 3 then
		lanes = table.clone(LANES) -- đòn diện rộng: cả 3 làn
	elseif attack.Lanes >= 2 then
		local others = {}
		for _, lane in LANES do
			if lane ~= fight.Lane then
				table.insert(others, lane)
			end
		end
		table.insert(lanes, others[rng:NextInteger(1, #others)])
	end
	local windup = fight.Stats.Windup * attack.WindupMult
	fight.Pending = { Lanes = lanes, ImpactAt = now + windup, Attack = attack }
	if fight.Boss then
		services.WorldBossService:OnAttack(fight.Pending, now)
	end
	Net.fireClient("Combat", player, "Windup", {
		Lanes = lanes,
		Duration = windup,
		AttackId = attack.Id,
		Unavoidable = attack.Unavoidable == true,
	})
end

local function resolveImpact(player, fight, humanoid, now)
	local pending = fight.Pending
	fight.Pending = nil
	fight.ShotStart = now
	if fight.Boss then
		services.WorldBossService:OnAttack(nil, now)
	end

	local unavoidable = pending.Attack.Unavoidable == true
	local result = { Hit = false, Damage = 0, Lanes = pending.Lanes, Unavoidable = unavoidable }
	-- Đòn diện rộng luôn trúng (phải chịu đòn); đòn thường trúng nếu người chơi đứng trong làn bị đánh
	if unavoidable or table.find(pending.Lanes, fight.Lane) then
		local derived = services.PlayerService:GetDerived(player)
		local raw = fight.Stats.Damage * pending.Attack.DamageMult
		local damage = Formulas.damageTaken(raw, derived or { DamageReduction = 0 })
		humanoid:TakeDamage(damage)
		result.Hit = true
		result.Damage = damage
	end

	if rng:NextNumber() < fight.Stats.DoubleStrikeChance then
		fight.NextAttackAt = now + 0.35 -- đòn liên hoàn
	else
		fight.NextAttackAt = now + fight.Stats.AttackInterval
	end
	Net.fireClient("Combat", player, "Impact", result)
end

local function stepFights()
	local now = os.clock()
	for player, fight in fights do
		local root, humanoid = getRoot(player)
		if not root then
			CombatService:EndFight(player, "Defeat")
			continue
		end
		local boss = fight.Boss
		if not boss and now - fight.StartedAt > Config.Combat.FightTimeout then
			CombatService:EndFight(player, "Escaped")
			continue
		end
		local maxDistance = if boss then boss.MaxFightDistance else Config.Combat.MaxFightDistance
		if (root.Position - fight.BaseCFrame.Position).Magnitude > maxDistance then
			CombatService:EndFight(player, "Escaped")
			continue
		end

		if not boss then
			FishVisuals.animateFish(fight, now) -- boss: WorldBossService diễn mô hình chung
		end

		-- Hồi mana
		fight.Mana = math.min(fight.MaxMana, fight.Mana + fight.ManaRegen * (now - fight.LastManaTick))
		fight.LastManaTick = now

		local paused = now < fight.PausedUntil
		local stunned = now < fight.StunUntil
		if fight.Pending then
			if stunned or paused then
				cancelPendingAttack(player, fight)
				fight.NextAttackAt = math.max(fight.StunUntil, fight.PausedUntil) + 0.8
			elseif now >= fight.Pending.ImpactAt then
				resolveImpact(player, fight, humanoid, now)
			end
		elseif not stunned and not paused and now >= fight.NextAttackAt then
			beginAttack(player, fight, now)
		end
	end
end

-- ===== Kỹ năng của người chơi =====
local castSerial = 0 -- tăng mỗi lần dùng kỹ năng, để attribute SkillCast luôn đổi

-- Áp dụng hiệu quả kỹ năng (ngay lập tức, hoặc sau khi cutscene kết thúc)
local function applySkill(player, fight, skill, skillLevel)
	if fights[player] ~= fight then
		return -- trận đấu đã kết thúc trong lúc chiếu cutscene
	end
	local derived = services.PlayerService:GetDerived(player)
	local _, humanoid = getRoot(player)
	if not derived or not humanoid then
		return
	end
	local now = os.clock()
	local _, form = SkillData.formFor(skill, skillLevel)
	local payload = { SkillId = skill.Id, Form = form }
	if skill.Kind == "Damage" or skill.Kind == "Stun" then
		local damage = Formulas.skillDamage(skill, skillLevel, derived, now < fight.BuffUntil)
		local crit = rng:NextNumber() < derived.CritChance
		if crit then
			damage *= Config.Combat.CritMultiplier
		end
		damage = math.max(1, math.floor(damage))
		if fight.Boss then
			-- Máu chung: WorldBossService trừ máu, ghi sát thương, xét đòn cuối
			fight.HP, fight.MaxHP = services.WorldBossService:Damage(player, damage)
		else
			fight.HP = math.max(0, fight.HP - damage)
		end
		payload.Damage = damage
		payload.Crit = crit
		if skill.Kind == "Stun" then
			fight.StunUntil = now + skill.StunDuration
			payload.Stun = skill.StunDuration
		end
	elseif skill.Kind == "Heal" then
		local amount =
			math.floor(humanoid.MaxHealth * skill.HealPercent * Formulas.skillLevelMultiplier(skillLevel))
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
		payload.Heal = amount
	elseif skill.Kind == "Buff" then
		fight.BuffUntil = now + skill.Duration
		payload.Buff = skill.Duration
	end
	payload.FishHP = fight.HP
	payload.FishMaxHP = fight.MaxHP
	if not fight.Boss then
		FishVisuals.updateHealthBar(fight)
	end
	Net.fireClient("Combat", player, "SkillHit", payload)

	if fight.HP <= 0 and not fight.Boss then
		CombatService:EndFight(player, "Victory")
	end
end

local function onUseSkill(player, skillId)
	local fight = fights[player]
	local skill = typeof(skillId) == "string" and SkillData.ById[skillId]
	if not fight or not skill then
		return
	end
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local derived = playerService:GetDerived(player)
	if not data or not derived or not getRoot(player) then
		return
	end
	if data.Level < skill.UnlockLevel then
		local L = playerService:Lang(player)
		playerService:Notify(player, L.t("Server.SkillUnlockAt", L.name(skill), skill.UnlockLevel), "Error")
		return
	end
	local now = os.clock()
	if now < fight.PausedUntil then
		return -- đang chiếu cutscene
	end
	local playerCooldowns = cooldowns[player]
	if playerCooldowns[skillId] and now < playerCooldowns[skillId] - 0.05 then
		return
	end
	local manaCost = skill.ManaCost or 0
	-- cộng phần mana hồi được từ lần cập nhật trước (vòng lặp chạy mỗi khung hình nên chênh lệch rất nhỏ)
	local mana = math.min(fight.MaxMana, fight.Mana + fight.ManaRegen * (now - fight.LastManaTick))
	if mana + 0.01 < manaCost then
		Net.fireClient("Combat", player, "NoMana", { SkillId = skillId, Mana = mana, Cost = manaCost })
		return
	end
	fight.Mana = mana - manaCost
	fight.LastManaTick = now
	local cooldown = Formulas.skillCooldown(skill, derived)
	playerCooldowns[skillId] = now + cooldown
	local skillLevel = data.SkillLevels[skillId] or 1
	local cutscene = skill.Cutscene or 0
	local _, form = SkillData.formFor(skill, skillLevel)

	-- Người chơi khác nhìn thấy chiêu qua attribute (đổi mỗi lần dùng): "<SkillId>:<thức>:<serial>"
	local character = player.Character
	if character then
		castSerial += 1
		character:SetAttribute("SkillCast", string.format("%s:%d:%d", skillId, form, castSerial))
	end
	Net.fireClient("Combat", player, "Skill", {
		SkillId = skillId,
		Form = form,
		Level = skillLevel,
		Cooldown = cooldown,
		Cutscene = cutscene,
		Mana = fight.Mana,
		MaxMana = fight.MaxMana,
	})
	if cutscene > 0 then
		-- Kỹ năng mạnh: cá dừng tấn công, sát thương tính sau cutscene
		fight.PausedUntil = now + cutscene + Config.Combat.CutsceneBuffer
		cancelPendingAttack(player, fight)
		fight.NextAttackAt = math.max(fight.NextAttackAt, fight.PausedUntil + 1)
		task.delay(cutscene, applySkill, player, fight, skill, skillLevel)
	else
		applySkill(player, fight, skill, skillLevel)
	end
end

local function onDodge(player, lane)
	local fight = fights[player]
	if not fight or typeof(lane) ~= "number" or not table.find(LANES, lane) then
		return
	end
	local now = os.clock()
	local remaining = fight.LastLaneChange + Config.Combat.LaneSwitchCooldown - now
	if remaining > 0 then
		-- Hai lần né tới sát nhau do trễ mạng: client đã chuyển làn rồi, nên không bỏ mà áp dụng
		-- khi hết hồi chiêu (bỏ đi thì làn ở server lệch làn trên màn hình, né rồi vẫn trúng đòn)
		fight.QueuedLane = lane
		if not fight.LaneQueued then
			fight.LaneQueued = true
			task.delay(remaining, function()
				fight.LaneQueued = false
				if fights[player] == fight and fight.QueuedLane then
					fight.LastLaneChange = os.clock()
					fight.Lane = fight.QueuedLane
					fight.QueuedLane = nil
				end
			end)
		end
		return
	end
	fight.QueuedLane = nil
	fight.LastLaneChange = now
	fight.Lane = lane
end

local function onFlee(player)
	if fights[player] then
		CombatService:EndFight(player, "Fled")
	end
end

function CombatService:Init(allServices)
	services = allServices
	Net.onServerEvent("UseSkill", onUseSkill)
	Net.onServerEvent("Dodge", onDodge)
	Net.onServerEvent("FleeFight", onFlee)
end

function CombatService:Start()
	RunService.Heartbeat:Connect(stepFights)
	Players.PlayerRemoving:Connect(function(player)
		self:EndFight(player, "Fled")
		cooldowns[player] = nil
	end)
end

return CombatService
