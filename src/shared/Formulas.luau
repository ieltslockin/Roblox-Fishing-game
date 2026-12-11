-- Formulas: các công thức tính toán thuần (không đụng tới Instance) để server và client dùng chung,
-- và có thể kiểm thử bằng Lune (xem thư mục tests/).

local Config = require(script.Parent.Config)
local Rarities = require(script.Parent.Rarities)
local ItemData = require(script.Parent.ItemData)
local SkillData = require(script.Parent.SkillData)

local Formulas = {}

local function sumInto(target, source, multiplier)
	if not source then
		return
	end
	for stat, value in source do
		if target[stat] ~= nil then
			target[stat] += value * (multiplier or 1)
		end
	end
end

-- Tổng 6 chỉ số = điểm cộng + rèn luyện (xu) + tinh hoa (ngọc trai) + trang bị
function Formulas.statTotals(data)
	local totals = {}
	for _, stat in Config.StatOrder do
		totals[stat] = 0
	end
	sumInto(totals, data.Stats)
	sumInto(totals, data.Trained)
	sumInto(totals, data.Essence)
	for _, slot in ItemData.Slots do
		local itemId = data.Equipped and data.Equipped[slot]
		local item = itemId and ItemData.ById[itemId]
		if item then
			sumInto(totals, item.Stats)
		end
	end
	return totals
end

-- Chỉ số phái sinh dùng trong giao tranh và câu cá
function Formulas.derived(data, totals)
	totals = totals or Formulas.statTotals(data)
	local rod = ItemData.ById[data.Equipped and data.Equipped.Rod or ""]
	local hook = ItemData.ById[data.Equipped and data.Equipped.Hook or ""]
	local armor = ItemData.ById[data.Equipped and data.Equipped.Armor or ""]
	local level = data.Level or 1

	return {
		MaxHP = math.floor(100 + level * 8 + totals.VIT * 12 + (armor and armor.HP or 0)),
		ATK = math.floor(8 + level * 2 + totals.STR * 2 + (rod and rod.ATK or 0)),
		DamageReduction = totals.DEF / (totals.DEF + 80),
		CritChance = math.min(0.6, 0.03 + totals.LUK / (totals.LUK + 300)),
		DodgeChance = math.min(0.25, totals.AGI / (totals.AGI + 300)),
		CooldownReduction = math.min(0.4, totals.AGI / (totals.AGI + 400)),
		SkillPower = 1 + totals.INT * 0.015,
		Luck = totals.LUK,
		ReelPower = rod and rod.ReelPower or 1,
		TensionResist = (rod and rod.TensionResist or 0) + (hook and hook.TensionResist or 0),
		RodTier = rod and rod.Tier or 1,
		HookTier = hook and hook.Tier or 1,
	}
end

-- ===== Cấp độ & kinh nghiệm =====
local Balance = Config.Balance

function Formulas.xpToNext(level)
	return math.floor(Balance.XpBase * level ^ Balance.XpExponent)
end

-- Kinh nghiệm khi đánh chết cá. Cá quá yếu so với người chơi cho rất ít kinh nghiệm.
function Formulas.xpReward(fishLevel, playerLevel)
	local base = Balance.FishXpBase * fishLevel ^ Balance.FishXpExponent
	local diff = playerLevel - fishLevel
	local penaltyStart = Config.Combat.LowLevelXpPenaltyStart
	if diff > penaltyStart then
		base *= math.max(0.1, 1 - (diff - penaltyStart) * 0.15)
	end
	return math.max(1, math.floor(base))
end

-- ===== Cá =====
function Formulas.fishLevelRange(tier)
	local range = Balance.TierLevels[tier]
	return range[1], range[2]
end

function Formulas.fishFights(fishLevel)
	return fishLevel >= Config.Fishing.FightLevelThreshold
end

function Formulas.fishCombatStats(level, tier)
	return {
		MaxHP = math.floor(Balance.FishHpBase * level ^ Balance.FishHpExponent),
		Damage = math.floor(Balance.FishDamageBase + level * Balance.FishDamagePerLevel),
		AttackInterval = math.max(1.4, 3.2 - tier * 0.16),
		Windup = math.max(0.55, 1.25 - tier * 0.06),
		DoubleStrikeChance = tier >= 4 and math.min(0.5, (tier - 3) * 0.07) or 0,
	}
end

-- Trọng số độ hiếm sau khi tính may mắn. May mắn tăng trọng số các độ hiếm cao theo lũy thừa.
function Formulas.tierWeights(luck, minTier, maxTier)
	local factor = 1 + math.max(0, luck) / 120
	local weights = {}
	for tier = minTier, maxTier do
		local rarity = Rarities[tier]
		table.insert(weights, { Tier = tier, Weight = rarity.Weight * factor ^ ((tier - 1) * 0.6) })
	end
	return weights
end

-- rng: hàm trả về số ngẫu nhiên trong [0, 1)
function Formulas.rollTier(luck, minTier, maxTier, rng)
	local weights = Formulas.tierWeights(luck, minTier, maxTier)
	local total = 0
	for _, entry in weights do
		total += entry.Weight
	end
	local roll = rng() * total
	for _, entry in weights do
		roll -= entry.Weight
		if roll <= 0 then
			return entry.Tier
		end
	end
	return weights[#weights].Tier
end

function Formulas.fishPrice(species, weight)
	local rarity = Rarities[species.Tier]
	local averageWeight = (species.MinWeight + species.MaxWeight) / 2
	local weightFactor = 0.6 + 0.4 * (weight / averageWeight)
	return math.max(1, math.floor(species.BasePrice * rarity.PriceMult * weightFactor))
end

-- Số nguyên liệu nhận được khi mổ cá (1-2, cá to hơn trung bình được 2)
function Formulas.gutYield(species, weight)
	local averageWeight = (species.MinWeight + species.MaxWeight) / 2
	return if weight >= averageWeight then 2 else 1
end

-- Độ khó khi kéo: cá hiếm hơn cấp móc câu sẽ giãy mạnh hơn
function Formulas.reelDifficulty(fishTier, hookTier)
	return fishTier + math.max(0, fishTier - hookTier) * Config.Fishing.HookOvertierPenalty
end

function Formulas.biteTime(biteSpeed, rng)
	local base = Config.Fishing.BiteTimeMin + (Config.Fishing.BiteTimeMax - Config.Fishing.BiteTimeMin) * rng()
	return base * (1 - math.clamp(biteSpeed, 0, Config.Fishing.MaxBiteSpeed))
end

-- ===== Chi phí nâng cấp =====
function Formulas.trainCost(trainCount)
	return math.floor(Config.TrainBaseCost * Config.TrainCostGrowth ^ trainCount)
end

function Formulas.essenceCost(essenceCount)
	return Config.EssenceBaseCost + Config.EssenceCostStep * essenceCount
end

-- Chi phí nâng kỹ năng từ cấp hiện tại lên cấp kế tiếp (xu)
function Formulas.skillUpgradeCost(skillId, currentLevel)
	local skill = SkillData.ById[skillId]
	return math.floor(skill.UpgradeBaseCost * currentLevel ^ 1.6)
end

function Formulas.skillLevelMultiplier(skillLevel)
	return 1 + (math.max(1, skillLevel) - 1) * Config.SkillBonusPerLevel
end

-- Sát thương của một kỹ năng (chưa tính chí mạng)
function Formulas.skillDamage(skill, skillLevel, derived, buffActive)
	local damage = derived.ATK * (skill.Multiplier or 1) * Formulas.skillLevelMultiplier(skillLevel)
	if not skill.Default then
		damage *= derived.SkillPower
	end
	if buffActive then
		damage *= 1 + SkillData.ById.SeaFury.DamageBonus
	end
	return damage
end

function Formulas.skillCooldown(skill, derived)
	return skill.Cooldown * (1 - derived.CooldownReduction)
end

function Formulas.damageTaken(rawDamage, derived)
	return math.max(1, math.floor(rawDamage * (1 - derived.DamageReduction)))
end

return Formulas
