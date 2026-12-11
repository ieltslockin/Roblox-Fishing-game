-- WorldBossData: phần thuần (không đụng Instance) của Boss Thế Giới, dùng chung server / client / tests.
--   * Lịch: tính theo giờ UTC (os.time()) + Config.WorldBoss.UtcOffsetHours, mọi server ra cùng kết quả.
--   * Trận chung: một HP chung, ai tham gia thì máu boss tăng, ghi sát thương từng người, đòn cuối (last hit).
--   * Quà: xu theo cấp + phần sát thương, vật phẩm tiêu hao. KHÔNG có ngọc trai.
-- Server (WorldBossService) chỉ gọi các hàm dưới đây và lo phần Instance / mạng.

local Config = require(script.Parent.Config)
local Formulas = require(script.Parent.Formulas)
local ItemData = require(script.Parent.ItemData)

local WorldBossData = {}

local DAY = 86400

local function settings()
	return Config.WorldBoss
end

-- ===== Lịch =====
-- Các mốc xuất hiện trong ngày (giây kể từ 0h giờ địa phương), đã sắp xếp
function WorldBossData.dailySeconds()
	local list = {}
	for _, entry in settings().Schedule do
		table.insert(list, (entry[1] % 24) * 3600 + (entry[2] % 60) * 60)
	end
	table.sort(list)
	return list
end

-- Lần xuất hiện gần nhất bắt đầu <= now (unix UTC)
function WorldBossData.previousStart(now)
	local offset = settings().UtcOffsetHours * 3600
	local localNow = now + offset
	local dayStart = localNow - localNow % DAY
	local best = nil
	for dayShift = 0, 1 do
		for _, seconds in WorldBossData.dailySeconds() do
			local start = dayStart - dayShift * DAY + seconds
			if start <= localNow and (best == nil or start > best) then
				best = start
			end
		end
		if best then
			break
		end
	end
	return best and best - offset or nil
end

-- Lần xuất hiện kế tiếp bắt đầu > now
function WorldBossData.nextStart(now)
	local offset = settings().UtcOffsetHours * 3600
	local localNow = now + offset
	local dayStart = localNow - localNow % DAY
	for dayShift = 0, 1 do
		for _, seconds in WorldBossData.dailySeconds() do
			local start = dayStart + dayShift * DAY + seconds
			if start > localNow then
				return start - offset
			end
		end
	end
	return nil
end

-- Đang trong khung giờ boss? Trả về thời điểm bắt đầu khung đó (unix UTC) hoặc nil
function WorldBossData.activeWindow(now)
	local start = WorldBossData.previousStart(now)
	if start and now < start + settings().Duration then
		return start
	end
	return nil
end

-- Pha theo lịch: "Active" (trong khung giờ), "Warning" (sắp tới), "Idle". Kèm mốc thời gian liên quan:
--   Active  -> start, endsAt        Warning -> nextStart        Idle -> nextStart
function WorldBossData.phaseAt(now)
	local config = settings()
	if not config.Enabled then
		return "Idle", nil
	end
	local window = WorldBossData.activeWindow(now)
	if window then
		return "Active", window, window + config.Duration
	end
	local nextAt = WorldBossData.nextStart(now)
	if nextAt and nextAt - now <= config.WarningSeconds then
		return "Warning", nextAt
	end
	return "Idle", nextAt
end

-- Đồng hồ đếm ngược "mm:ss" (hoặc "h:mm:ss" khi >= 1 giờ)
function WorldBossData.formatClock(seconds)
	seconds = math.max(0, math.floor(tonumber(seconds) or 0))
	local hours = seconds // 3600
	local minutes = (seconds % 3600) // 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, seconds % 60)
	end
	return string.format("%02d:%02d", minutes, seconds % 60)
end

-- ===== Câu cá khi có boss =====
-- bossAlive: boss đang ở trên biển; distance: khoảng cách ngang từ chỗ quăng câu tới tâm boss (nil = không rõ)
-- -> "Join" (vào trận boss), "Scared" (cá thường hoảng sợ, không cắn câu) hoặc "Normal"
function WorldBossData.castOutcome(bossAlive, distance)
	if not bossAlive then
		return "Normal"
	end
	if distance and distance <= settings().JoinRadius then
		return "Join"
	end
	return "Scared"
end

-- ===== Máu & sát thương =====
-- Máu boss cộng thêm khi một người cấp `level` tham gia
function WorldBossData.hpForPlayer(level)
	local tierLevels = Config.Balance.TierLevels
	local level10 = math.clamp(math.floor(tonumber(level) or 1), 1, tierLevels[#tierLevels][2])
	return math.floor(settings().HpPlayerMult * Formulas.fishCombatStats(level10, 10).MaxHP)
end

-- Chỉ số đòn đánh của boss lên MỘT người chơi (theo cấp người đó, để ai cũng tham gia được)
function WorldBossData.statsForPlayer(level)
	local config = settings()
	local effective = math.clamp(math.floor(tonumber(level) or 1) + config.DamageLevelBonus, 1, config.Level)
	local stats = Formulas.fishCombatStats(effective, ItemData.BossTier)
	stats.Damage = math.max(1, math.floor(stats.Damage * config.DamageMult))
	return stats
end

-- Trận chung: Fight.new() -> :join(id, level) / :damage(id, amount) / :top(n) / :rewards(levels, defeated)
local Fight = {}
Fight.__index = Fight
WorldBossData.Fight = Fight

function Fight.new(baseHp)
	baseHp = math.max(1, math.floor(baseHp or settings().BaseHP))
	return setmetatable({
		HP = baseHp,
		MaxHP = baseHp,
		Joined = {}, -- [id] = cấp khi tham gia (chỉ cộng máu lần đầu)
		Damage = {}, -- [id] = tổng sát thương
		Order = {}, -- thứ tự gây sát thương lần đầu (để xếp hạng ổn định)
		LastHitter = nil,
		Defeated = false,
	}, Fight)
end

-- Người chơi vào trận (lần đầu thì máu boss tăng). Trả về true nếu là lần đầu.
function Fight:join(id, level)
	if self.Joined[id] ~= nil or self.Defeated then
		return false
	end
	self.Joined[id] = level
	local extra = WorldBossData.hpForPlayer(level)
	self.MaxHP += extra
	self.HP += extra
	return true
end

-- Gây sát thương. Trả về (sát thương thực, true nếu đòn này hạ boss). Boss đã chết thì không nhận thêm.
function Fight:damage(id, amount)
	amount = math.floor(tonumber(amount) or 0)
	if self.Defeated or amount <= 0 or amount ~= amount then
		return 0, false
	end
	local dealt = math.min(amount, self.HP)
	self.HP -= dealt
	if self.Damage[id] == nil then
		self.Damage[id] = 0
		table.insert(self.Order, id)
	end
	self.Damage[id] += dealt
	if self.HP <= 0 then
		self.HP = 0
		self.Defeated = true
		self.LastHitter = id
		return dealt, true
	end
	return dealt, false
end

-- Bảng top sát thương: { { Id, Damage }, ... } giảm dần, tối đa n dòng
function Fight:top(n)
	local rows = {}
	for index, id in self.Order do
		table.insert(rows, { Id = id, Damage = self.Damage[id], Index = index })
	end
	table.sort(rows, function(a, b)
		if a.Damage ~= b.Damage then
			return a.Damage > b.Damage
		end
		return a.Index < b.Index
	end)
	local result = {}
	for i = 1, math.min(n or #rows, #rows) do
		table.insert(result, { Id = rows[i].Id, Damage = rows[i].Damage })
	end
	return result
end

-- Quà của MỘT người: { Coins = số, Items = { [itemId] = số } }. KHÔNG bao giờ có ngọc trai.
--   level: cấp người chơi, damage: sát thương người đó, totalDamage / participants: của cả trận
function WorldBossData.reward(level, damage, totalDamage, participants, defeated)
	local config = settings()
	if (damage or 0) <= 0 then
		return nil
	end
	level = math.clamp(math.floor(tonumber(level) or 1), 1, Config.MaxLevel)
	local share = damage / math.max(1, totalDamage) * math.max(1, participants)
	local factor = config.RewardMin + (1 - config.RewardMin) * math.clamp(share, 0, 1)
	local mult = if defeated then 1 else config.LeftMult
	local coins =
		math.max(1, math.floor(config.RewardBase * level ^ config.RewardLevelExponent * factor * mult))
	local tier = math.clamp(math.ceil(level / 10), 1, ItemData.MaxTier)
	local items = {}
	for template, count in config.RewardItems do
		local itemId = string.gsub(template, "{T}", tostring(tier))
		local amount = math.max(1, math.floor(count * mult))
		if ItemData.ById[itemId] then
			items[itemId] = (items[itemId] or 0) + amount
		end
	end
	return { Coins = coins, Items = items }
end

-- Quà cho mọi người đã gây sát thương. levels: [id] = cấp hiện tại -> [id] = quà
function Fight:rewards(levels, defeated)
	local total, count = 0, 0
	for _, amount in self.Damage do
		if amount > 0 then
			total += amount
			count += 1
		end
	end
	local result = {}
	for id, amount in self.Damage do
		local reward =
			WorldBossData.reward(levels[id] or self.Joined[id] or 1, amount, total, count, defeated)
		if reward then
			result[id] = reward
		end
	end
	return result
end

-- Cân nặng con cá boss (dùng hệ cân nặng chung). u = số ngẫu nhiên 0..1
function WorldBossData.rollWeight(species, u)
	return Formulas.rollWeight(species, u)
end

return WorldBossData
