-- Mô phỏng cân bằng tiến trình: lune run tests/balance
--
-- Mô phỏng một người chơi "điển hình" bằng giá trị kỳ vọng (không ngẫu nhiên), dùng ĐÚNG công thức
-- và dữ liệu của game (Formulas, ItemData, SkillData, FishAttackData, ...). In ra số giờ chơi cần để:
--   * lên cấp 100            * mua đủ trang bị bán bằng xu  * nâng 6 kỹ năng lên cấp 20
--   * đầy rèn luyện (Gym / Võ đường / Thiền — bị giới hạn theo NGÀY)
-- Ngọc trai (tiền cứng) chỉ có khi nạp Robux: người chơi miễn phí không có ngọc, nên tinh hoa và đồ ngọc
-- (cấp 8–10, bùa 3–4, giáp 4) KHÔNG nằm trong mốc "max mọi thứ"; báo cáo in tổng số ngọc cần nạp để mua hết.
-- Thử người chơi có nạp: --set StartingPearls=5000
--
-- Đây là ước lượng: tay người chơi (né đòn, kéo cá) được mô hình bằng các hệ số trong ASSUME bên dưới.
-- Mục tiêu thiết kế: khoảng 2000 giờ để max mọi thứ (không nạp tiền).

local Loader = require("./loader")

local Config = Loader.shared("Config")
local Formulas = Loader.shared("Formulas")
local ItemData = Loader.shared("ItemData")
local SkillData = Loader.shared("SkillData")
local FishData = Loader.shared("FishData")
local Rarities = Loader.shared("Rarities")
local CraftData = Loader.shared("CraftData")
local ZoneData = Loader.shared("ZoneData")
local FishAttackData = Loader.shared("FishAttackData")
local QuestData = Loader.shared("QuestData")

local process = require("@lune/process")
local quiet = table.find(process.args, "--quiet") ~= nil
local summary = table.find(process.args, "--summary") ~= nil

-- Thử nhanh một thông số mà không sửa Config:
--   lune run tests/balance -- --summary --set Balance.XpExponent=2.6 --set EssenceCostStep=2
for index, arg in process.args do
	if arg == "--set" then
		local path, value = string.match(process.args[index + 1] or "", "^([%w_%.]+)=(.+)$")
		assert(path, "--set cần dạng Khóa=GiáTrị")
		-- Gốc mặc định là Config; "Rarities.10.PriceMult=50" để sửa bảng Rarities
		local keys = string.split(path, ".")
		local roots = { Rarities = Rarities, ZoneData = ZoneData }
		local container = Config
		if roots[keys[1]] then
			container = roots[table.remove(keys, 1)]
		end
		local function key(k)
			return tonumber(k) or k
		end
		for i = 1, #keys - 1 do
			container = container[key(keys[i])]
			assert(type(container) == "table", "không có " .. path)
		end
		assert(container[key(keys[#keys])] ~= nil, "không có " .. path)
		container[key(keys[#keys])] = tonumber(value) or value
	end
end

-- ===== Giả định về người chơi =====
local ASSUME = {
	StatSplit = { STR = 0.34, VIT = 0.24, END = 0.08, INT = 0.16, LUK = 0.12, CHA = 0.06 }, -- cách cộng điểm
	DodgeRate = 0.8, -- tỉ lệ né được đòn 1 làn khi có báo hiệu
	DodgeRateTwoLanes = 0.7, -- đòn 2 làn (chỉ còn 1 làn an toàn)
	ReelBaseSeconds = 9, -- thời gian kéo cá ~ ReelBaseSeconds + độ khó * ReelSecondsPerTier
	ReelSecondsPerTier = 1.1,
	ReelSuccess = 0.9, -- tỉ lệ kéo thành công khi móc đủ cấp
	-- mỗi bậc cá vượt cấp móc: nhân tỉ lệ thành công với số này (0.5 khi phạt 1.5 bậc, theo Config)
	HookOvertierSuccess = 0.5 ^ (Config.Fishing.HookOvertierPenalty / 1.5),
	CastOverhead = 3, -- quăng câu, gắn mồi
	FightOverhead = 4, -- cá nhảy lên, kết thúc trận
	SellOverheadPerFish = 0.7, -- đi bán cá / mổ cá, chia đều cho mỗi con
	GroundBaitOverhead = 12, -- gặt lúa, chế mồi nền, rải mồi (mỗi lần rải)
	BountyOverhead = 40, -- đi trả nhiệm vụ truy nã
	RespawnSeconds = 15,
	MinWinRate = 0.85, -- chỉ chọn cấp mồi nền mà thắng được >= 85% trận
	HumanFactor = 1.2, -- AFK, đi lại, thao tác chậm
	HoursPerDay = 3, -- để quy đổi giờ chơi -> số ngày (lượt rèn luyện mỗi ngày)
	Premium = false,
}

-- ===== Trạng thái người chơi =====
local state = {
	Level = 1,
	XP = 0,
	Coins = Config.StartingCoins,
	Pearls = Config.StartingPearls,
	Stats = {},
	Trained = {},
	Essence = {},
	EssenceCount = 0,
	Owned = {},
	Equipped = table.clone(Config.StartingEquipment),
	SkillLevels = {},
	Seconds = 0,
	PointsCarry = {},
	TrainingSessions = 0,
	ChainIndex = 1,
}
for _, stat in Config.StatOrder do
	state.Stats[stat] = Config.BaseStatValue
	state.Trained[stat] = 0
	state.Essence[stat] = 0
	state.PointsCarry[stat] = 0
end
for itemId in Config.StartingItems do
	state.Owned[itemId] = true
end
for _, skill in SkillData.List do
	state.SkillLevels[skill.Id] = 1
end

local totals = {
	Coins = 0,
	Pearls = 0,
	Kills = 0,
	Casts = 0,
	PearlsFromFish = 0,
	PearlsFromBounty = 0,
	CoinsFromFish = 0,
	CoinsFromBounty = 0,
}
local milestones = {}
local timeline = {}

local function hours()
	return state.Seconds * ASSUME.HumanFactor / 3600
end

local function mark(name)
	if not milestones[name] then
		milestones[name] = hours()
	end
end

-- ===== Chỉ số phái sinh =====
local function derived()
	return Formulas.derived({
		Level = state.Level,
		Stats = state.Stats,
		Trained = state.Trained,
		Essence = state.Essence,
		Equipped = state.Equipped,
	})
end

-- ===== Dòng thời gian sát thương của một trận (không phụ thuộc cá) =====
-- Trả về danh sách {Time, Damage, Paused} cộng dồn, theo thứ tự ưu tiên kỹ năng.
local SKILL_PRIORITY = { "Whirlpool", "SeaFury", "Harpoon", "ShockNet", "RodStrike" }
local function damageTimeline(d)
	local points = {}
	local mana = d.MaxMana
	local t, total, paused = 0, 0, 0
	local ready = {}
	local buffUntil = -1
	local critFactor = 1 + d.CritChance * (Config.Combat.CritMultiplier - 1)
	while t < Config.Combat.FightTimeout do
		local chosen
		for _, id in SKILL_PRIORITY do
			local skill = SkillData.ById[id]
			if
				state.Level >= skill.UnlockLevel
				and (ready[id] or 0) <= t
				and mana >= (skill.ManaCost or 0)
			then
				if not (skill.Kind == "Buff" and buffUntil > t) then
					chosen = skill
					break
				end
			end
		end
		local action = math.max(0.9, chosen.Cutscene or 0)
		mana = math.min(d.MaxMana, mana - (chosen.ManaCost or 0) + d.ManaRegen * action)
		ready[chosen.Id] = t + chosen.Cooldown
		if (chosen.Cutscene or 0) > 0 then
			paused += chosen.Cutscene + Config.Combat.CutsceneBuffer
		end
		if chosen.Kind == "Stun" then
			paused += chosen.StunDuration or 0
		end
		if chosen.Kind == "Buff" then
			buffUntil = t + action + chosen.Duration
		else
			local damage = Formulas.skillDamage(chosen, state.SkillLevels[chosen.Id], d, buffUntil > t)
				* critFactor
			total += damage
		end
		t += action
		table.insert(points, { Time = t, Damage = total, Paused = math.min(paused, t) })
	end
	return points
end

-- Thời gian để gây đủ hp sát thương (nil nếu quá FightTimeout)
local function timeToKill(points, hp)
	local lo, hi = 1, #points
	if points[hi].Damage < hp then
		return nil
	end
	while lo < hi do
		local mid = (lo + hi) // 2
		if points[mid].Damage >= hp then
			hi = mid
		else
			lo = mid + 1
		end
	end
	return points[lo].Time, points[lo].Paused
end

-- Sát thương kỳ vọng mỗi đòn của cá độ hiếm `tier` (đã tính né đòn, chưa tính giáp)
local attackHitCache = {}
local function expectedHitMultiplier(tier)
	if attackHitCache[tier] then
		return attackHitCache[tier]
	end
	local total, weighted = 0, 0
	for _, attack in FishAttackData.List do
		if tier >= attack.MinTier then
			local hitChance = if attack.Unavoidable
				then 1
				elseif attack.Lanes >= 2 then 1 - ASSUME.DodgeRateTwoLanes
				else 1 - ASSUME.DodgeRate
			total += attack.Weight
			weighted += attack.Weight * attack.DamageMult * hitChance
		end
	end
	attackHitCache[tier] = weighted / total
	return attackHitCache[tier]
end

-- Kết quả một trận với cá cấp `level` độ hiếm `tier`
local function fight(d, points, level, tier)
	local fish = Formulas.fishCombatStats(level, tier)
	local killTime, paused = timeToKill(points, fish.MaxHP)
	if not killTime then
		return { Win = false, Time = Config.Combat.FightTimeout, Potions = 0 }
	end
	local activeTime = math.max(0, killTime - paused)
	local attacks = activeTime / (fish.AttackInterval + fish.Windup * 0.5)
	local damage = attacks
		* fish.Damage
		* expectedHitMultiplier(tier)
		* (1 + fish.DoubleStrikeChance)
		* (1 - d.DamageReduction)
	-- Hồi máu: Hồi Sức (nếu đã mở) + tối đa 3 bình máu
	local healing = 0
	if state.Level >= SkillData.ById.SecondWind.UnlockLevel then
		healing += d.MaxHP * SkillData.ById.SecondWind.HealPercent * (1 + killTime // SkillData.ById.SecondWind.Cooldown)
	end
	local potion = if state.Level >= 30 then ItemData.ById.Potion_Large else ItemData.ById.Potion_Small
	local potions = 0
	local remaining = damage - d.MaxHP * 0.7 - healing
	while remaining > 0 and potions < 3 do
		potions += 1
		remaining -= d.MaxHP * potion.HealPercent
	end
	local intro = if tier >= Config.Combat.RareCutsceneTier then Config.Combat.IntroDuration else 0
	return {
		Win = remaining <= 0,
		Time = killTime + intro + ASSUME.FightOverhead,
		Potions = potions,
		PotionCost = potions * potion.Price,
	}
end

-- Giá trung bình của một con cá độ hiếm `tier`
local avgPriceCache = {}
local function averageFishPrice(tier)
	if not avgPriceCache[tier] then
		local sum = 0
		for _, species in FishData.ByTier[tier] do
			-- kỳ vọng giá theo phân bố cân nặng thật (Formulas.rollWeight), lấy mẫu đều 200 điểm
			for i = 1, 200 do
				sum += Formulas.fishPrice(species, Formulas.rollWeight(species, (i - 0.5) / 200), 1) / 200
			end
		end
		avgPriceCache[tier] = sum / #FishData.ByTier[tier]
	end
	return avgPriceCache[tier]
end

local function bestZone()
	local best
	for _, zone in ZoneData do
		if state.Level >= zone.RequiredLevel and (not best or zone.MaxTier > best.MaxTier) then
			best = zone
		end
	end
	return best
end

-- Giá trị kỳ vọng của MỘT lần quăng câu với mồi nền cấp g
local function evaluate(d, points, zone, g)
	local minTier, maxTier = Formulas.catchTierRange(zone.MaxTier, g)
	local groundBait = ItemData.ById["GroundBait_" .. g]
	local bait = ItemData.ById["Bait_" .. g]
	local luck = d.Luck + bait.Luck + groundBait.Luck
	local weights = Formulas.tierWeights(luck, minTier, maxTier)
	local weightTotal = 0
	for _, entry in weights do
		weightTotal += entry.Weight
	end
	local biteSpeed = math.min(Config.Fishing.MaxBiteSpeed, bait.BiteSpeed + groundBait.BiteSpeed)
	local bite = (Config.Fishing.BiteTimeMin + Config.Fishing.BiteTimeMax) / 2 * (1 - biteSpeed)

	local result = {
		Time = bite + ASSUME.CastOverhead,
		XP = 0,
		Coins = 0,
		Pearls = 0,
		Fights = 0,
		Wins = 0,
		TierCatch = {}, -- [bậc] = xác suất câu được (đã thắng nếu phải giao tranh) cá bậc đó mỗi lần quăng
	}
	for _, entry in weights do
		local tier = entry.Tier
		local p = entry.Weight / weightTotal
		local difficulty = Formulas.reelDifficulty(tier, d.HookTier)
		local reelTime = ASSUME.ReelBaseSeconds + difficulty * ASSUME.ReelSecondsPerTier
		local success = ASSUME.ReelSuccess * ASSUME.HookOvertierSuccess ^ math.max(0, tier - d.HookTier)
		-- Độ bền: giữ ~60% thời gian kéo, thả ~40% (hồi độ bền)
		local params = { StaminaDrain = 6 + difficulty * 1.6 }
		local need = params.StaminaDrain * reelTime * 0.6 - 10 * reelTime * 0.4
		if need > d.MaxStamina then
			success *= d.MaxStamina / need
		end
		result.Time += p * reelTime
		local minLevel, maxLevel = Formulas.fishLevelRange(tier)
		local levels = maxLevel - minLevel + 1
		local price = averageFishPrice(tier) * d.SellMultiplier
		for level = minLevel, maxLevel do
			local q = p * success / levels
			if Formulas.fishFights(tier) then
				local outcome = fight(d, points, level, tier)
				result.Fights += q
				result.Time += q * outcome.Time
				result.Coins -= q * (outcome.PotionCost or 0)
				if outcome.Win then
					result.Wins += q
					result.XP += q * Formulas.xpReward(level, state.Level, tier)
					result.Coins += q * price
					result.Time += q * ASSUME.SellOverheadPerFish
					result.TierCatch[tier] = (result.TierCatch[tier] or 0) + q
				else
					result.Time += q * ASSUME.RespawnSeconds
				end
			else
				-- Cá bậc thấp không phản kháng: vào giỏ ngay + kinh nghiệm câu
				result.XP += q * Formulas.catchXpReward(level, state.Level, tier)
				result.TierCatch[tier] = (result.TierCatch[tier] or 0) + q
				result.Coins += q * price
				result.Time += q * ASSUME.SellOverheadPerFish
			end
		end
	end
	-- Mồi câu và mồi nền chế từ nguyên liệu g-1 (công thức trong CraftData): giá trị nguyên liệu = giá bán
	-- con cá đã mổ để lấy nó (mổ được trung bình 1.5 nguyên liệu, cộng cơ hội +1 nhờ Sức Hút)
	local materialValue = if g >= 2
		then averageFishPrice(g - 1) * d.SellMultiplier / (1.5 + d.GutBonusChance)
		else 0
	local function recipeCost(itemId)
		local recipe = CraftData.ById[itemId]
		local materials = 0
		for _, input in recipe.Inputs do
			if string.find(input.ItemId, "^Material_") then
				materials += input.Count
			end
		end
		return materials * materialValue / recipe.Output.Count
	end
	result.Coins -= recipeCost("Bait_" .. g)
	local groundBaitShare = result.Time / groundBait.Duration
	result.Coins -= groundBaitShare * recipeCost("GroundBait_" .. g)
	result.Time += groundBaitShare * ASSUME.GroundBaitOverhead
	result.BountyCoins = 0
	result.BountyPearls = 0
	result.WinRate = if result.Fights > 0 then result.Wins / result.Fights else 1
	return result
end

-- Nhiệm vụ truy nã: luôn có một truy nã đang làm; NGƯỜI CHƠI TỰ CHỌN bậc 1–10 (QuestData.bountyOptions).
-- Giả định người chơi chọn bậc có lợi nhất (xu/giờ) mà họ câu được ở vùng hiện tại.
--   * Bậc có trong cách câu chính (xác suất >= BOUNTY_MAIN_SHARE): câu như thường, truy nã xong "tiện tay".
--   * Bậc khác: đi đường vòng — đổi sang mồi nền g trong [bậc, bậc+3] nhanh nhất để câu đủ, rồi quay lại.
-- Gộp thành một "đơn vị" kết quả trung bình (thời gian, XP, xu) để vòng lặp chính dùng như một lần câu.
-- "--debug-level 20": in XP/h và xu/h của từng cấp mồi nền khi tới cấp đó
DEBUG_LEVELS = {}
for index, arg in process.args do
	if arg == "--debug-level" then
		DEBUG_LEVELS[tonumber(process.args[index + 1])] = true
	end
end

local BOUNTY_MAIN_SHARE = 0.03
-- Mặc định như game thật: truy nã mở sau nhiệm vụ Config.Bounty.UnlockAfterQuest của chuỗi.
-- "--early-bounty": giả định cũ (truy nã có từ đầu game) để so sánh với số liệu trước đây.
local earlyBounty = table.find(process.args, "--early-bounty") ~= nil
local function bountyActive(_zone)
	return earlyBounty or QuestData.bountyUnlocked({ ChainIndex = state.ChainIndex })
end

local function bountyCycle(main, byGroundBait, zone, tier)
	local count = QuestData.bountyCount(tier)
	local mainCasts, extra = 0, { Time = 0, XP = 0, Coins = 0, Wins = 0, Fights = 0 }
	local q = main.TierCatch[tier] or 0
	if q >= BOUNTY_MAIN_SHARE then
		mainCasts = count / q
	else
		local best, bestCasts
		for g = tier, math.min(tier + Config.Fishing.GroundBaitTierWindow, zone.MaxTier) do
			local r = byGroundBait[g]
			local qg = r and r.TierCatch[tier] or 0
			if qg > 0 and (not best or count / qg * r.Time < bestCasts * best.Time) then
				best, bestCasts = r, count / qg
			end
		end
		if not best then
			return nil
		end
		for key in extra do
			extra[key] = bestCasts * best[key]
		end
	end
	local unit = math.max(1, mainCasts)
	local combined = table.clone(main)
	combined.Time = (mainCasts * main.Time + extra.Time + ASSUME.BountyOverhead) / unit
	combined.XP = (mainCasts * main.XP + extra.XP) / unit
	combined.Coins = (mainCasts * main.Coins + extra.Coins) / unit
	combined.Wins = (mainCasts * main.Wins + extra.Wins) / unit
	combined.Fights = (mainCasts * main.Fights + extra.Fights) / unit
	combined.BountyCoins = QuestData.bountyReward(state.Level, tier) / unit
	combined.BountyTier = tier
	return combined
end

-- Điểm của một cách chơi: chưa max cấp -> ưu tiên kinh nghiệm/giờ (không lỗ xu); max cấp -> xu/giờ
-- coinWeight: một xu đáng bao nhiêu kinh nghiệm khi chọn bậc truy nã (người chơi nhận truy nã để kiếm xu)
local BOUNTY_COIN_WEIGHT = 1
local function setupScore(r, coinWeight)
	local perHour = 3600 / r.Time
	local coins = (r.Coins + r.BountyCoins) * perHour
	if state.Level < Config.MaxLevel then
		return r.XP * perHour + coins * (coinWeight or 1e-6) - (if coins < 0 then 1e12 else 0)
	end
	return (r.Pearls + r.BountyPearls) * perHour * 1e6 + coins
end

-- Người chơi chọn bậc truy nã hợp nhất với cách chơi của họ (cùng tiêu chí chọn mồi nền)
local function withBounty(main, byGroundBait, zone)
	local best, bestScore
	for tier = 1, math.min(zone.MaxTier, QuestData.MaxBountyTier) do
		local r = bountyCycle(main, byGroundBait, zone, tier)
		if r then
			local score = setupScore(r, BOUNTY_COIN_WEIGHT)
			if not best or score > bestScore then
				best, bestScore = r, score
			end
		end
	end
	return best or main
end

-- Chọn cấp mồi nền tốt nhất: chưa max cấp -> tối đa kinh nghiệm/giờ; max cấp -> tối đa xu/giờ
local function chooseSetup()
	local d = derived()
	local points = damageTimeline(d)
	local zone = bestZone()
	local best, bestScore
	local byGroundBait = {}
	for g = 1, zone.MaxTier do
		byGroundBait[g] = evaluate(d, points, zone, g)
	end
	local bounty = bountyActive(zone)
	if DEBUG_LEVELS[state.Level] then
		DEBUG_LEVELS[state.Level] = nil
		for g = 1, zone.MaxTier do
			local r = byGroundBait[g]
			print(
				string.format(
					"  [cấp %d] mồi nền %d: XP/h %.0f  xu/h %.0f",
					state.Level,
					g,
					r.XP * 3600 / r.Time,
					r.Coins * 3600 / r.Time
				)
			)
		end
	end
	for g = 1, zone.MaxTier do
		local r = byGroundBait[g]
		if bounty then
			r = withBounty(r, byGroundBait, zone)
		end
		-- Người chơi thật không câu lỗ xu kéo dài (không có ngọc trai để bù): bỏ cách câu lỗ xu
		local coinPositive = r.Coins + r.BountyCoins >= 0
		if (r.WinRate >= ASSUME.MinWinRate and coinPositive) or g == 1 then
			local perHour = 3600 / r.Time
			local score
			if state.Level < Config.MaxLevel then
				score = r.XP * perHour + (r.Coins + r.BountyCoins) * perHour * 1e-6
			else
				score = (r.Pearls + r.BountyPearls) * perHour * 1e6 + (r.Coins + r.BountyCoins) * perHour
			end
			if not bestScore or score > bestScore then
				best, bestScore = r, score
				best.GroundBait = g
				best.Zone = zone.Id
			end
		end
	end
	return best
end

-- ===== Mua sắm =====
local function nextGear(slot, currency)
	for _, item in ItemData.ByType[slot] do
		if not state.Owned[item.Id] and item.Price and item.Currency == currency then
			return item
		end
	end
	return nil
end

local function equipBest()
	for _, slot in ItemData.Slots do
		local best
		for _, item in ItemData.ByType[slot] do
			if state.Owned[item.Id] then
				best = item
			end
		end
		if best then
			state.Equipped[slot] = best.Id
		end
	end
end

-- currency: chỉ xét đồ bán bằng loại tiền này (nil = mọi trang bị)
local function allGearOwned(currency)
	for _, slot in ItemData.Slots do
		for _, item in ItemData.ByType[slot] do
			if not state.Owned[item.Id] and (currency == nil or item.Currency == currency) then
				return false
			end
		end
	end
	return true
end

local function allSkillsMaxed()
	for _, skill in SkillData.List do
		if state.SkillLevels[skill.Id] < Config.SkillMaxLevel then
			return false
		end
	end
	return true
end

local essenceCap = Config.EssenceMaxPerStat * Config.EssenceAmount
local function essenceMaxed()
	for _, stat in Config.StatOrder do
		if state.Essence[stat] < essenceCap then
			return false
		end
	end
	return true
end

local function trainingMaxed()
	for _, stat in Config.StatOrder do
		if state.Trained[stat] < Config.Training.MaxPercent then
			return false
		end
	end
	return true
end

-- Chỉ số tinh hoa / rèn luyện ưu tiên kế tiếp (theo tỉ lệ cộng điểm, bỏ qua chỉ số đã đầy)
local function pickStat(source, cap, exclude)
	local best, bestRatio
	for _, stat in Config.StatOrder do
		if source[stat] < cap and stat ~= exclude then
			local ratio = source[stat] / (ASSUME.StatSplit[stat] + 0.05)
			if not bestRatio or ratio < bestRatio then
				best, bestRatio = stat, ratio
			end
		end
	end
	return best
end

local function shop()
	local changed = false
	repeat
		local bought = false
		-- Xu: trang bị kế tiếp hoặc nâng kỹ năng, mua món rẻ nhất trước
		local options = {}
		for _, slot in ItemData.Slots do
			local item = nextGear(slot, "Coins")
			if item then
				table.insert(options, {
					Cost = item.Price,
					Apply = function()
						state.Owned[item.Id] = true
					end,
				})
			end
		end
		for _, skill in SkillData.List do
			local level = state.SkillLevels[skill.Id]
			if state.Level >= skill.UnlockLevel and level < Config.SkillMaxLevel then
				table.insert(options, {
					Cost = Formulas.skillUpgradeCost(skill.Id, level),
					Apply = function()
						state.SkillLevels[skill.Id] += 1
					end,
				})
			end
		end
		table.sort(options, function(a, b)
			return a.Cost < b.Cost
		end)
		if options[1] and state.Coins >= options[1].Cost then
			state.Coins -= options[1].Cost
			options[1].Apply()
			bought = true
		end
		-- Ngọc trai: trang bị ngọc trai trước, sau đó tinh hoa
		local pearlItem
		for _, slot in ItemData.Slots do
			local item = nextGear(slot, "Pearls")
			if item and (not pearlItem or item.Price < pearlItem.Price) then
				pearlItem = item
			end
		end
		if pearlItem then
			if state.Pearls >= pearlItem.Price then
				state.Pearls -= pearlItem.Price
				state.Owned[pearlItem.Id] = true
				bought = true
			end
		else
			local stat = pickStat(state.Essence, essenceCap)
			local cost = Formulas.essenceCost(state.EssenceCount)
			if stat and state.Pearls >= cost then
				state.Pearls -= cost
				state.Essence[stat] += Config.EssenceAmount
				state.EssenceCount += 1
				bought = true
			end
		end
		changed = changed or bought
	until not bought
	if changed then
		equipBest()
	end
	return changed
end

-- ===== Lên cấp & nhiệm vụ chính =====
local function allocatePoints(points)
	for _, stat in Config.StatOrder do
		state.PointsCarry[stat] += points * ASSUME.StatSplit[stat]
		local whole = math.floor(state.PointsCarry[stat])
		state.Stats[stat] += whole
		state.PointsCarry[stat] -= whole
	end
end

local function addXP(amount)
	local leveled = false
	state.XP += amount
	while state.Level < Config.MaxLevel and state.XP >= Formulas.xpToNext(state.Level) do
		state.XP -= Formulas.xpToNext(state.Level)
		state.Level += 1
		leveled = true
		allocatePoints(Config.StatPointsPerLevel)
		if state.Level % 5 == 0 then
			table.insert(timeline, { Level = state.Level, Hours = hours(), Pending = true })
		end
	end
	if state.Level >= Config.MaxLevel then
		state.XP = 0
	end
	return leveled
end

local function advanceQuestChain()
	local quest = QuestData.Chain[state.ChainIndex]
	while quest do
		local objective = quest.Objective
		if objective.Type == "ReachLevel" and state.Level < objective.Level then
			return
		end
		if objective.MinLevel and state.Level < objective.MinLevel then
			return
		end
		state.Coins += quest.Reward.Coins or 0
		state.ChainIndex += 1
		quest = QuestData.Chain[state.ChainIndex]
	end
end

-- ===== Rèn luyện hằng ngày =====
local function daysPlayed()
	return hours() / ASSUME.HoursPerDay
end

local function train()
	local limit = Formulas.trainingDailyLimit(ASSUME.Premium)
	local allowed = math.floor(daysPlayed() * limit) + limit
	local changed = false
	while state.TrainingSessions < allowed and not trainingMaxed() do
		local cost = Formulas.trainingCost(state.Level)
		if state.Coins < cost then
			break
		end
		state.Coins -= cost
		local first = pickStat(state.Trained, Config.Training.MaxPercent)
		local second = pickStat(state.Trained, Config.Training.MaxPercent, first)
		for _, stat in { first, second } do
			if stat then
				state.Trained[stat] = math.min(
					Config.Training.MaxPercent,
					state.Trained[stat] + Config.Training.PercentPerSession
				)
			end
		end
		state.TrainingSessions += 1
		state.Seconds += Config.Training.Duration / ASSUME.HumanFactor
		changed = true
	end
	return changed
end

local function fmtShort(n)
	if n >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.2fM", n / 1e6)
	elseif n >= 1e3 then
		return string.format("%.1fK", n / 1e3)
	end
	return string.format("%.0f", n)
end

-- ===== Vòng lặp chính =====
local MAX_HOURS = 20000
local setup = chooseSetup()
local stuckCounter = 0
while hours() < MAX_HOURS do
	-- quăng một "lô" nhỏ để chạy nhanh; trạng thái được cập nhật sau mỗi lô
	local batch = if state.Level < 20 then 1 else 5
	state.Seconds += setup.Time * batch
	totals.Casts += batch
	totals.Kills += setup.Wins * batch
	local coins = (setup.Coins + setup.BountyCoins) * batch
	local pearls = (setup.Pearls + setup.BountyPearls) * batch
	state.Coins += coins
	state.Pearls += pearls
	totals.CoinsFromFish += setup.Coins * batch
	totals.CoinsFromBounty += setup.BountyCoins * batch
	totals.PearlsFromFish += setup.Pearls * batch
	totals.PearlsFromBounty += setup.BountyPearls * batch

	local dirty = addXP(setup.XP * batch)
	advanceQuestChain()
	dirty = shop() or dirty
	dirty = train() or dirty

	if state.Level >= Config.MaxLevel then
		mark("Cấp 100")
	end
	if allGearOwned("Coins") then
		mark("Đủ trang bị xu")
	end
	if allSkillsMaxed() then
		mark("6 kỹ năng cấp 20")
	end
	if essenceMaxed() then
		mark("Đầy tinh hoa")
	end
	if trainingMaxed() then
		mark("Đầy rèn luyện")
	end
	if
		milestones["Cấp 100"]
		and milestones["Đủ trang bị xu"]
		and milestones["6 kỹ năng cấp 20"]
		and milestones["Đầy rèn luyện"]
	then
		mark("MAX MỌI THỨ")
		break
	end
	if dirty then
		setup = chooseSetup()
		local last = timeline[#timeline]
		if last and last.Pending then
			last.Pending = nil
			local perHour = 3600 / setup.Time
			last.Info = string.format(
				"mồi nền %2d @%-7s truy nã bậc %2s XP/h %8s  xu/h %8s  thắng %3.0f%%  1 lần câu %4.1fs  ATK %s HP %s",
				setup.GroundBait,
				setup.Zone,
				tostring(setup.BountyTier or "-"),
				fmtShort(setup.XP * perHour),
				fmtShort((setup.Coins + setup.BountyCoins) * perHour),
				setup.WinRate * 100,
				setup.Time,
				fmtShort(derived().ATK),
				fmtShort(derived().MaxHP)
			)
		end
		stuckCounter = 0
	else
		stuckCounter += 1
		if stuckCounter % 200 == 0 then
			setup = chooseSetup()
		end
	end
end

-- ===== Ngọc trai cần nạp để mua hết đồ ngọc + tinh hoa =====
local pearlGear = 0
for _, slot in ItemData.Slots do
	for _, item in ItemData.ByType[slot] do
		if item.Currency == "Pearls" and item.Price then
			pearlGear += item.Price
		end
	end
end
local pearlEssence = 0
for count = 0, Config.EssenceMaxPerStat * #Config.StatOrder - 1 do
	pearlEssence += Formulas.essenceCost(count)
end

-- ===== Báo cáo =====
local function fmt(n)
	if n >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.2fM", n / 1e6)
	elseif n >= 1e3 then
		return string.format("%.1fK", n / 1e3)
	end
	return string.format("%.0f", n)
end

if summary then
	local parts = {}
	for _, entry in timeline do
		if
			entry.Level % 10 == 0
			or entry.Level == 5
			or entry.Level == 25
			or entry.Level == 55
			or entry.Level == 75
		then
			table.insert(parts, string.format("L%d=%.0f", entry.Level, entry.Hours))
		end
	end
	print(table.concat(parts, " "))
	local marks = {}
	for _, name in
		{
			"Cấp 100",
			"Đủ trang bị xu",
			"6 kỹ năng cấp 20",
			"Đầy tinh hoa",
			"Đầy rèn luyện",
			"MAX MỌI THỨ",
		}
	do
		table.insert(
			marks,
			string.format(
				"%s=%s",
				name,
				if milestones[name] then string.format("%.0f", milestones[name]) else "—"
			)
		)
	end
	print(table.concat(marks, " | "))
	print(
		string.format(
			"Xu %s (cá) + %s (truy nã); Ngọc cần nạp: đồ %s + tinh hoa %s",
			fmt(totals.CoinsFromFish),
			fmt(totals.CoinsFromBounty),
			fmt(pearlGear),
			fmt(pearlEssence)
		)
	)
elseif not quiet then
	print("=== Tiến trình theo cấp (giờ chơi) ===")
	for _, entry in timeline do
		print(string.format("  Cấp %3d: %7.1f giờ  %s", entry.Level, entry.Hours, entry.Info or ""))
	end
	print("=== Mốc ===")
	for _, name in
		{
			"Cấp 100",
			"Đủ trang bị xu",
			"6 kỹ năng cấp 20",
			"Đầy tinh hoa",
			"Đầy rèn luyện",
			"MAX MỌI THỨ",
		}
	do
		local h = milestones[name]
		print(
			string.format(
				"  %-20s %s",
				name,
				if h
					then string.format(
						"%7.1f giờ (~%d ngày nếu chơi %dh/ngày)",
						h,
						math.ceil(h / ASSUME.HoursPerDay),
						ASSUME.HoursPerDay
					)
					else "chưa đạt"
			)
		)
	end
	print(
		string.format(
			"=== Tổng: %s lần câu, %s trận thắng ===",
			fmt(totals.Casts),
			fmt(totals.Kills)
		)
	)
	print(string.format("  Xu: cá %s + truy nã %s", fmt(totals.CoinsFromFish), fmt(totals.CoinsFromBounty)))
	print(
		string.format(
			"  Ngọc trai cần nạp để mua hết: đồ ngọc %s + tinh hoa %s",
			fmt(pearlGear),
			fmt(pearlEssence)
		)
	)
	print(string.format("  Lượt rèn luyện: %d", state.TrainingSessions))
end

return milestones
