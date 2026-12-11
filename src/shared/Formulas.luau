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

-- Chi tiết từng chỉ số: Base (gốc + điểm lên cấp), Essence (tinh hoa), Gear (trang bị),
-- Percent (% từ rèn luyện) và Total = floor((Base + Essence + Gear) * (1 + Percent / 100)).
-- Lên cấp cộng theo ĐƠN VỊ, rèn luyện cộng theo PHẦN TRĂM.
function Formulas.statBreakdown(data)
	local gear = {}
	for _, stat in Config.StatOrder do
		gear[stat] = 0
	end
	for _, slot in ItemData.Slots do
		local itemId = data.Equipped and data.Equipped[slot]
		local item = itemId and ItemData.ById[itemId]
		if item then
			sumInto(gear, item.Stats)
		end
	end
	local title = Config.Titles[tonumber(data.TitleTier) or 0]
	local breakdown = {}
	for _, stat in Config.StatOrder do
		local base = data.Stats and data.Stats[stat] or 0
		local essence = data.Essence and data.Essence[stat] or 0
		local percent = data.Trained and data.Trained[stat] or 0
		local fromTitle = title and title[stat] or 0
		local flat = base + essence + gear[stat] + fromTitle
		breakdown[stat] = {
			Base = base,
			Essence = essence,
			Gear = gear[stat],
			Title = fromTitle,
			Percent = percent,
			Flat = flat,
			Total = math.floor(flat * (1 + percent / 100)),
		}
	end
	return breakdown
end

-- Tổng 6 chỉ số
function Formulas.statTotals(data)
	local totals = {}
	for stat, entry in Formulas.statBreakdown(data) do
		totals[stat] = entry.Total
	end
	return totals
end

-- Bậc danh hiệu mới sau khi câu được cá bậc `fishTier` (defeated = đã thắng giao tranh).
-- Chỉ tăng; cá bậc >= FightMinTier không thắng giao tranh thì không tính.
function Formulas.nextTitleTier(current, fishTier, defeated)
	current = tonumber(current) or 0
	fishTier = math.clamp(math.floor(tonumber(fishTier) or 0), 0, #Config.Titles)
	if fishTier >= Config.Fishing.FightMinTier and not defeated then
		return current
	end
	return math.max(current, fishTier)
end

-- Chỉ số phái sinh. Mỗi chỉ số cơ bản quyết định một mặt:
--   STR -> sát thương (ATK)          VIT -> máu (MaxHP)            END -> độ bền khi kéo cá (MaxStamina)
--   INT -> mana & hồi mana           LUK -> độ hiếm cá, chất lượng đồ chế tạo
--   CHA -> giá bán cá, nguyên liệu khi mổ cá
-- perks (tùy chọn) = Formulas.passPerks(...) — quyền lợi Game Pass.
function Formulas.derived(data, totals, perks)
	totals = totals or Formulas.statTotals(data)
	perks = perks or Formulas.passPerks(nil)
	local d = Config.Derived
	local rod = ItemData.ById[data.Equipped and data.Equipped.Rod or ""]
	local hook = ItemData.ById[data.Equipped and data.Equipped.Hook or ""]
	local armor = ItemData.ById[data.Equipped and data.Equipped.Armor or ""]
	local level = data.Level or 1
	local defense = armor and armor.Defense or 0

	return {
		MaxHP = math.floor(
			d.HpBase + level * d.HpPerLevel + totals.VIT * d.HpPerVIT + (armor and armor.HP or 0)
		),
		ATK = math.floor(
			d.AtkBase + level * d.AtkPerLevel + totals.STR * d.AtkPerSTR + (rod and rod.ATK or 0)
		),
		MaxStamina = math.floor(d.StaminaBase + totals.END * d.StaminaPerEND),
		MaxMana = math.floor(d.ManaBase + totals.INT * d.ManaPerINT),
		ManaRegen = d.ManaRegenBase + totals.INT * d.ManaRegenPerINT,
		Luck = totals.LUK + perks.LuckBonus,
		SellMultiplier = (1 + d.SellBonusMax * totals.CHA / (totals.CHA + d.SellBonusScale))
			* (1 + perks.SellBonus),
		XpMultiplier = perks.XpMultiplier,
		FishBagCapacity = perks.FishBagCapacity,
		Vip = perks.Vip,
		GutBonusChance = totals.CHA / (totals.CHA + d.GutBonusScale),
		Defense = defense,
		DamageReduction = defense / (defense + d.ArmorScale),
		CritChance = d.CritChance,
		ReelPower = rod and rod.ReelPower or 1,
		TensionResist = (rod and rod.TensionResist or 0) + (hook and hook.TensionResist or 0),
		RodTier = rod and rod.Tier or 1,
		HookTier = hook and hook.Tier or 1,
	}
end

-- Quyền lợi Game Pass. owned = { [key trong Config.GamePasses] = true } (nil = không có gì).
function Formulas.passPerks(owned)
	owned = owned or {}
	local passes = Config.GamePasses
	return {
		Vip = owned.VIP == true,
		SellBonus = if owned.VIP then passes.VIP.SellBonus else 0,
		FishBagCapacity = Config.FishBagCapacity * (if owned.BigBag then passes.BigBag.BagMultiplier else 1),
		XpMultiplier = if owned.DoubleXP then passes.DoubleXP.XpMultiplier else 1,
		LuckBonus = if owned.LuckyCharm then passes.LuckyCharm.LuckBonus else 0,
	}
end

-- ===== Cấp độ & kinh nghiệm =====
local Balance = Config.Balance

-- Hệ số nhân theo Config.Balance.XpCurve: nội suy hình học giữa các mốc, ngoài khoảng thì giữ mốc đầu/cuối
function Formulas.xpCurveMultiplier(level)
	local curve = Balance.XpCurve
	if not curve or #curve == 0 then
		return 1
	end
	if level <= curve[1][1] then
		return curve[1][2]
	end
	for index = 2, #curve do
		local upper = curve[index]
		if level <= upper[1] then
			local lower = curve[index - 1]
			local t = (level - lower[1]) / (upper[1] - lower[1])
			return lower[2] * (upper[2] / lower[2]) ^ t
		end
	end
	return curve[#curve][2]
end

function Formulas.xpToNext(level)
	return math.max(
		1,
		math.floor(Balance.XpBase * level ^ Balance.XpExponent * Formulas.xpCurveMultiplier(level))
	)
end

-- Kinh nghiệm khi đánh chết cá. Cá quá yếu so với người chơi cho rất ít kinh nghiệm.
function Formulas.fishXpTierMultiplier(tier)
	local mults = Balance.FishXpTierMult
	if not mults or #mults == 0 then
		return 1
	end
	local index = math.clamp(math.floor(tonumber(tier) or 1), 1, #mults)
	return mults[index]
end

-- tier: bậc (độ hiếm) của cá — bậc càng cao càng nhiều kinh nghiệm (Config.Balance.FishXpTierMult)
function Formulas.xpReward(fishLevel, playerLevel, tier)
	local base = Balance.FishXpBase * fishLevel ^ Balance.FishXpExponent * Formulas.fishXpTierMultiplier(tier)
	local diff = playerLevel - fishLevel
	local penaltyStart = Config.Combat.LowLevelXpPenaltyStart
	if diff > penaltyStart then
		base *= math.max(
			Config.Combat.LowLevelXpPenaltyFloor,
			1 - (diff - penaltyStart) * Config.Combat.LowLevelXpPenaltyPerLevel
		)
	end
	return math.max(1, math.floor(base))
end

-- ===== Cá =====
function Formulas.fishLevelRange(tier)
	local range = Balance.TierLevels[tier]
	return range[1], range[2]
end

-- Cá có phản kháng (phải giao tranh) không — xét theo BẬC độ hiếm, không theo cấp
function Formulas.fishFights(tier)
	return tier >= Config.Fishing.FightMinTier
end

-- Kinh nghiệm khi câu được cá KHÔNG phản kháng (vào giỏ ngay)
function Formulas.catchXpReward(fishLevel, playerLevel, tier)
	local multiplier = Config.Fishing.CatchXpMultiplier or 0
	if multiplier <= 0 then
		return 0
	end
	return math.max(1, math.floor(Formulas.xpReward(fishLevel, playerLevel, tier) * multiplier))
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

-- Khoảng độ hiếm cá cắn câu: mồi nền cấp N kéo cá độ hiếm N-3..N, bị chặn trên bởi vùng biển
function Formulas.catchTierRange(zoneMaxTier, groundBaitTier)
	local maxTier = math.min(zoneMaxTier, groundBaitTier)
	local minTier = math.max(1, math.min(maxTier, groundBaitTier - Config.Fishing.GroundBaitTierWindow))
	return minTier, maxTier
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

-- Cân nặng (1 cân ≈ 1 kg): bậc t nặng từ 10^(t-1) đến 10^t cân, mỗi loài một khoảng con trong đó.
-- Vị trí của cân nặng trong khoảng của loài theo thang log: 0 = nhẹ nhất, 1 = nặng nhất.
function Formulas.weightPosition(species, weight)
	local lo, hi = species.MinWeight, species.MaxWeight
	if not weight or weight <= lo then
		return 0
	elseif weight >= hi then
		return 1
	end
	return math.log(weight / lo) / math.log(hi / lo)
end

-- Tung cân nặng phân bố log, lệch về phía nhẹ (cá nặng hiếm hơn). u = số ngẫu nhiên 0..1.
function Formulas.rollWeight(species, u)
	local r = math.clamp(u, 0, 1) ^ Config.Fishing.WeightSkew
	return species.MinWeight * (species.MaxWeight / species.MinWeight) ^ r
end

-- Giá bán cá. sellMultiplier = derived.SellMultiplier (từ Sức Hút), mặc định 1.
-- Cá càng nặng (trong khoảng của loài) càng đắt: hệ số WeightPriceMin..WeightPriceMax theo vị trí log.
function Formulas.fishPrice(species, weight, sellMultiplier)
	local rarity = Rarities[species.Tier]
	local fishing = Config.Fishing
	local weightFactor = fishing.WeightPriceMin
		+ (fishing.WeightPriceMax - fishing.WeightPriceMin) * Formulas.weightPosition(species, weight)
	return math.max(
		1,
		math.floor(species.BasePrice * rarity.PriceMult * weightFactor * (sellMultiplier or 1))
	)
end

-- Số nguyên liệu cơ bản khi mổ cá (1-2, cá nặng hơn trung bình — nửa trên khoảng log — được 2).
-- Sức Hút cho thêm cơ hội +1 (derived.GutBonusChance), tung riêng ở server.
-- Boss thế giới (species.GutYield) cho số cố định.
function Formulas.gutYield(species, weight)
	if species.GutYield then
		return species.GutYield
	end
	return if Formulas.weightPosition(species, weight) >= 0.5 then 2 else 1
end

-- ===== Chế tạo =====
-- Tỉ lệ ra chất lượng Tốt / Hoàn Hảo theo May Mắn
function Formulas.craftQualityChances(luck)
	local c = Config.Crafting
	luck = math.max(0, luck)
	local fine = c.FineBase + c.FineBonus * luck / (luck + c.FineScale)
	local perfect = c.PerfectBase + c.PerfectBonus * luck / (luck + c.PerfectScale)
	return fine, perfect
end

-- Trả về chất lượng 1 (Thường), 2 (Tốt) hoặc 3 (Hoàn Hảo). rng: hàm trả về số trong [0, 1)
function Formulas.rollCraftQuality(luck, rng)
	local fine, perfect = Formulas.craftQualityChances(luck)
	local roll = rng()
	if roll < perfect then
		return 3
	elseif roll < perfect + fine then
		return 2
	end
	return 1
end

-- Độ khó khi kéo: cá hiếm hơn cấp móc câu sẽ giãy mạnh hơn
function Formulas.reelDifficulty(fishTier, hookTier)
	return fishTier + math.max(0, fishTier - hookTier) * Config.Fishing.HookOvertierPenalty
end

function Formulas.biteTime(biteSpeed, rng)
	local base = Config.Fishing.BiteTimeMin
		+ (Config.Fishing.BiteTimeMax - Config.Fishing.BiteTimeMin) * rng()
	return base * (1 - math.clamp(biteSpeed, 0, Config.Fishing.MaxBiteSpeed))
end

-- ===== Tập luyện (phòng gym / võ đường / ngồi thiền) =====
function Formulas.trainingCost(level)
	return math.floor(Config.Training.CostBase * math.max(1, level) ^ Config.Training.CostExponent)
end

-- Số thứ tự ngày (đổi ngày lúc 0h theo múi giờ Config.Training.ResetUtcOffsetHours)
function Formulas.dayIndex(unixTime)
	return math.floor((unixTime + Config.Training.ResetUtcOffsetHours * 3600) / 86400)
end

function Formulas.trainingDailyLimit(isPremium)
	return if isPremium then Config.Training.DailyPremium else Config.Training.DailyFree
end

-- Số giây tới lần đổi ngày kế tiếp
function Formulas.secondsUntilReset(unixTime)
	local shifted = unixTime + Config.Training.ResetUtcOffsetHours * 3600
	return 86400 - shifted % 86400
end

-- Còn đủ thời gian trong ngày để tập xong một buổi không (buổi tập dở dang hết ngày sẽ bị hủy)
function Formulas.trainingFitsToday(unixTime)
	return Formulas.secondsUntilReset(unixTime) >= Config.Training.Duration
end

-- Buổi tập bắt đầu ở ngày `sessionDay` đã hết hạn chưa (sang ngày mới là mất tiến độ)
function Formulas.trainingExpired(sessionDay, unixTime)
	return sessionDay ~= nil and sessionDay ~= Formulas.dayIndex(unixTime)
end

-- ===== Chi phí nâng cấp =====
function Formulas.essenceCost(essenceCount)
	return Config.EssenceBaseCost + Config.EssenceCostStep * essenceCount
end

-- Chi phí nâng kỹ năng từ cấp hiện tại lên cấp kế tiếp (xu)
function Formulas.skillUpgradeCost(skillId, currentLevel)
	local skill = SkillData.ById[skillId]
	return math.floor(skill.UpgradeBaseCost * currentLevel ^ Config.SkillUpgradeCostExponent)
end

function Formulas.skillLevelMultiplier(skillLevel)
	return 1 + (math.max(1, skillLevel) - 1) * Config.SkillBonusPerLevel
end

-- Sát thương của một kỹ năng (chưa tính chí mạng)
function Formulas.skillDamage(skill, skillLevel, derived, buffActive)
	local damage = derived.ATK * (skill.Multiplier or 1) * Formulas.skillLevelMultiplier(skillLevel)
	if buffActive then
		damage *= 1 + SkillData.ById.SeaFury.DamageBonus
	end
	return damage
end

function Formulas.skillCooldown(skill, _derived)
	return skill.Cooldown
end

function Formulas.damageTaken(rawDamage, derived)
	return math.max(1, math.floor(rawDamage * (1 - derived.DamageReduction)))
end

return Formulas
