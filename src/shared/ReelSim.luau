-- ReelSim: mô phỏng mini-game "nhấp nhả" kéo cá.
--   * Giữ nút  -> tiến trình tăng, độ căng dây tăng.
--   * Thả nút  -> độ căng giảm, cá kéo tuột tiến trình một chút.
--   * Cá giãy  -> nếu đang giữ, độ căng tăng vọt (phải thả ra!).
--   * Giữ nút tốn ĐỘ BỀN (nhiều hơn khi cá giãy); thả ra thì độ bền hồi lại. Độ bền tối đa do chỉ số Bền Bỉ.
--   * Độ căng chạm 100% -> GÃY CẦN. Tiến trình đầy -> kéo được cá.
--   * Hết độ bền -> nhân vật BUÔNG CẦN (cá thoát). Tiến trình về 0 / hết giờ -> cá thoát.
--
-- Mô phỏng chạy theo bước cố định và dùng bộ sinh số ngẫu nhiên riêng có seed, nên client và server
-- cho ra cùng một kết quả. Client chỉ gửi lên các bước bấm/thả; server chạy lại để xác minh (chống gian lận).

local ReelSim = {}

ReelSim.DT = 1 / 30
ReelSim.MaxToggles = 4000
local MODULUS = 2147483647

local function nextRandom(state)
	-- Park–Miller (tất cả phép tính nằm trong phạm vi số nguyên chính xác của double)
	state.Rng = (state.Rng * 48271) % MODULUS
	return state.Rng / MODULUS
end

function ReelSim.normalizeSeed(seed)
	seed = math.floor(seed) % MODULUS
	if seed <= 0 then
		seed = 1
	end
	return seed
end

-- Thông số mini-game theo độ khó (độ hiếm cá, đã tính móc câu), cần câu và độ bền tối đa của nhân vật
function ReelSim.makeParams(tier, reelPower, tensionResist, maxStamina)
	local resist = 1 - math.clamp(tensionResist or 0, 0, 0.8)
	local maxSeconds = 35
	return {
		StaminaMax = math.max(1, maxStamina or 100),
		StaminaDrain = 6 + tier * 1.6, -- mỗi giây khi đang giữ
		StaminaThrashMult = 1.8, -- giữ lúc cá giãy tốn bền gấp bội
		StaminaRegen = 10, -- mỗi giây khi thả
		ReelRate = 0.17 * (reelPower or 1),
		SlipRate = 0.04 + tier * 0.006,
		TensionRise = 0.42 * resist,
		TensionFall = 0.6,
		ThrashMin = math.max(0.5, 1.7 - tier * 0.1),
		ThrashMax = math.max(1.0, 2.9 - tier * 0.13),
		ThrashDuration = 0.55,
		ThrashRise = (0.9 + tier * 0.13) * resist,
		StartProgress = 0.2,
		MaxSeconds = maxSeconds,
		MaxSteps = math.ceil(maxSeconds / ReelSim.DT),
	}
end

function ReelSim.new(params, seed)
	local state = {
		Params = params,
		Rng = ReelSim.normalizeSeed(seed),
		Step = 0,
		Time = 0,
		Progress = params.StartProgress,
		Tension = 0,
		Stamina = params.StaminaMax,
		ThrashLeft = 0,
		NextThrash = 0,
		Thrashing = false,
		Result = nil,
	}
	state.NextThrash = params.ThrashMin + (params.ThrashMax - params.ThrashMin) * nextRandom(state)
	return state
end

function ReelSim.step(state, holding)
	if state.Result then
		return state.Result
	end
	local p = state.Params
	local dt = ReelSim.DT
	state.Step += 1
	state.Time += dt

	if state.ThrashLeft > 0 then
		state.ThrashLeft -= dt
	else
		state.NextThrash -= dt
		if state.NextThrash <= 0 then
			state.ThrashLeft = p.ThrashDuration
			state.NextThrash = p.ThrashMin + (p.ThrashMax - p.ThrashMin) * nextRandom(state)
		end
	end
	local thrashing = state.ThrashLeft > 0
	state.Thrashing = thrashing

	if holding then
		state.Progress += p.ReelRate * dt * (if thrashing then 0.4 else 1)
		state.Tension += (p.TensionRise + (if thrashing then p.ThrashRise else 0)) * dt
		state.Stamina -= p.StaminaDrain * dt * (if thrashing then p.StaminaThrashMult else 1)
	else
		state.Progress -= p.SlipRate * dt * (if thrashing then 2 else 1)
		state.Tension -= p.TensionFall * dt * (if thrashing then 0.4 else 1)
		state.Stamina = math.min(p.StaminaMax, state.Stamina + p.StaminaRegen * dt)
	end
	if state.Tension < 0 then
		state.Tension = 0
	end

	if state.Tension >= 1 then
		state.Result = "Snapped"
	elseif state.Progress >= 1 then
		state.Result = "Caught"
	elseif state.Stamina <= 0 then
		state.Result = "Exhausted" -- hết độ bền, nhân vật buông cần
	elseif state.Progress <= 0 or state.Step >= p.MaxSteps then
		state.Result = "Escaped"
	end
	return state.Result
end

-- Chạy lại toàn bộ mini-game từ danh sách bước đổi trạng thái giữ/thả.
-- toggles: mảng số bước tăng dần; tại mỗi bước đó trạng thái giữ bị đảo (bắt đầu là "không giữ").
function ReelSim.replay(params, seed, toggles)
	local state = ReelSim.new(params, seed)
	local holding = false
	local toggleIndex = 1
	while not state.Result do
		local nextStep = state.Step + 1
		while toggles[toggleIndex] ~= nil and toggles[toggleIndex] <= nextStep do
			holding = not holding
			toggleIndex += 1
		end
		ReelSim.step(state, holding)
	end
	return state.Result, state.Step
end

-- Kiểm tra định dạng dữ liệu client gửi lên
function ReelSim.validateToggles(toggles)
	if typeof(toggles) ~= "table" or #toggles > ReelSim.MaxToggles then
		return false
	end
	local previous = 0
	for index, value in toggles do
		if typeof(index) ~= "number" or typeof(value) ~= "number" or value ~= value then
			return false
		end
		if value % 1 ~= 0 or value <= previous then
			return false
		end
		previous = value
	end
	return true
end

return ReelSim
