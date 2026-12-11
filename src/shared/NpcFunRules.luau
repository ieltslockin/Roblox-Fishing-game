-- NpcFunRules: luật chung (server + client) cho NPC "Ông Tám Mỏ Hỗn" ở Bến Cảng.
--   * Bấm / chạm vào ông: đấm (bầm thêm PunchBruise). Giữ HoldToKick giây: đá (bầm thêm KickBruise, bay ra hồ).
--   * Bầm (0..1) tự hồi sau RecoverDelay giây không bị đánh, hết cỡ về bình thường trong RecoverSeconds giây.
--   * Bị đá: chuỗi pha Flying -> Splash -> Swimming -> Climbing -> Standing (tính theo giây từ lúc bị đá),
--     server chỉ giữ mốc thời gian (attribute KickAt), mọi client tự tính vị trí nên người vào sau vẫn thấy đúng.

local NpcFunRules = {}

NpcFunRules.Tag = "LoudmouthNPC"
NpcFunRules.PunchBruise = 0.2
NpcFunRules.KickBruise = 0.12
NpcFunRules.RecoverDelay = 3
NpcFunRules.RecoverSeconds = 25
NpcFunRules.Cooldown = 0.35 -- giây giữa 2 cú của cùng một người chơi
NpcFunRules.HoldToKick = 0.55 -- giữ chuột / ngón tay bao lâu thì đá (sau cú đấm lúc vừa bấm)
NpcFunRules.HitRange = 10 -- stud: phải đứng gần thế này mới đánh được (server kiểm)
NpcFunRules.JeerRange = 45 -- người chơi câu hụt trong tầm này thì ông chửi
NpcFunRules.JeerCooldown = 4
NpcFunRules.KickDistance = 12 -- stud bay ra hồ (về phía sau lưng ông)
NpcFunRules.FlyHeight = 9

NpcFunRules.PHASES = {
	{ Name = "Flying", Time = 1.1 },
	{ Name = "Splash", Time = 1.5 },
	{ Name = "Swimming", Time = 3.4 },
	{ Name = "Climbing", Time = 1.4 },
	{ Name = "Standing", Time = 0.7 },
}

function NpcFunRules.kickDuration()
	local total = 0
	for _, phase in NpcFunRules.PHASES do
		total += phase.Time
	end
	return total
end

-- Pha đang diễn ra sau `elapsed` giây kể từ cú đá: tên pha, tiến độ 0..1 trong pha. Hết chuỗi -> "Idle", 1
function NpcFunRules.phaseAt(elapsed)
	if elapsed < 0 then
		return NpcFunRules.PHASES[1].Name, 0
	end
	local t = elapsed
	for _, phase in NpcFunRules.PHASES do
		if t < phase.Time then
			return phase.Name, t / phase.Time
		end
		t -= phase.Time
	end
	return "Idle", 1
end

function NpcFunRules.hit(bruise, kind)
	local amount = if kind == "Kick" then NpcFunRules.KickBruise else NpcFunRules.PunchBruise
	return math.min(1, (bruise or 0) + amount)
end

-- Hồi bầm: sinceHit = giây kể từ cú cuối, dt = bước thời gian
function NpcFunRules.recover(bruise, sinceHit, dt)
	if sinceHit < NpcFunRules.RecoverDelay then
		return bruise
	end
	return math.max(0, bruise - dt / NpcFunRules.RecoverSeconds)
end

return NpcFunRules
