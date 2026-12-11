-- RetentionData: logic thuần (server + client dùng chung, test được bằng Lune) cho quà đăng nhập,
-- cài đặt và dữ liệu giữ chân người chơi. Dữ liệu nằm ở data.Retention (tự bổ sung khi thiếu).

local Config = require(script.Parent.Config)
local Formulas = require(script.Parent.Formulas)
local Util = require(script.Parent.Util)

local RetentionData = {}

RetentionData.CycleLength = #Config.Daily.Rewards

-- Khối dữ liệu mặc định: Daily = { Last = ngày nhận gần nhất, Streak = ngày thứ mấy của chuỗi đã nhận },
-- Badges = { [tênHuyHiệu] = true }, BestWeight = cá nặng nhất (cân, số nguyên)
function RetentionData.template()
	return { Daily = { Last = 0, Streak = 0 }, Badges = {}, BestWeight = 0 }
end

-- Lấy (và bổ sung nếu thiếu) data.Retention
function RetentionData.ensure(data)
	if type(data.Retention) ~= "table" then
		data.Retention = RetentionData.template()
	else
		Util.reconcile(data.Retention, RetentionData.template())
	end
	return data.Retention
end

-- Trạng thái quà hôm nay. today = Formulas.dayIndex(thời gian).
-- Trả về { Day = ngày (1..7) của quà đang chờ / vừa nhận, Claimable, NextDay = ngày của lần nhận kế tiếp }
function RetentionData.dailyStatus(daily, today)
	local length = RetentionData.CycleLength
	local last = math.floor(tonumber(daily and daily.Last) or 0)
	local streak = math.clamp(math.floor(tonumber(daily and daily.Streak) or 0), 0, length)
	if last >= today and streak >= 1 then
		return { Day = streak, Claimable = false, NextDay = streak % length + 1 }
	end
	-- nhận hôm qua thì nối chuỗi (xong ngày 7 thì sang vòng mới), lỡ một ngày trở lên thì về ngày 1
	local day = if last == today - 1 and streak >= 1 then streak % length + 1 else 1
	return { Day = day, Claimable = true, NextDay = day % length + 1 }
end

function RetentionData.dailyStatusAt(daily, unixTime)
	return RetentionData.dailyStatus(daily, Formulas.dayIndex(unixTime))
end

-- Ghi nhận đã nhận quà hôm nay; trả về quà (bảng Coins / Items) hoặc nil nếu chưa được nhận
function RetentionData.claim(daily, today)
	local status = RetentionData.dailyStatus(daily, today)
	if not status.Claimable then
		return nil
	end
	daily.Last = today
	daily.Streak = status.Day
	return Config.Daily.Rewards[status.Day], status.Day
end

-- Quà thành danh sách có thứ tự để hiển thị: { { Coins = n } | { Item = id, Count = n } }
function RetentionData.rewardList(reward)
	local list = {}
	if reward.Coins then
		table.insert(list, { Coins = reward.Coins })
	end
	local ids = {}
	for itemId in reward.Items or {} do
		table.insert(ids, itemId)
	end
	table.sort(ids)
	for _, itemId in ids do
		table.insert(list, { Item = itemId, Count = reward.Items[itemId] })
	end
	return list
end

-- Chuẩn hóa một giá trị cài đặt do client gửi; trả về giá trị hợp lệ hoặc nil
function RetentionData.cleanSetting(key, value)
	local default = Config.SettingsDefaults[key]
	if default == nil then
		return nil
	end
	if type(default) == "boolean" then
		return if type(value) == "boolean" then value else nil
	end
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	return math.floor(math.clamp(value, 0, 1) * 100 + 0.5) / 100
end

-- Bổ sung các cài đặt còn thiếu / sửa giá trị hỏng trong data.Settings
function RetentionData.ensureSettings(settings)
	for key, default in Config.SettingsDefaults do
		local clean = RetentionData.cleanSetting(key, settings[key])
		if clean == nil then
			clean = default
		end
		settings[key] = clean
	end
	return settings
end

-- Bảng xếp hạng: tên các bảng (cũng là hậu tố tên OrderedDataStore) và hàm lấy điểm từ dữ liệu người chơi
RetentionData.Boards = { "Level", "Weight", "Coins" }

function RetentionData.boardScore(board, data)
	if board == "Level" then
		return math.floor(tonumber(data.Level) or 1)
	elseif board == "Weight" then
		return math.floor(tonumber(data.Retention and data.Retention.BestWeight) or 0)
	elseif board == "Coins" then
		return math.floor(tonumber(data.Records and data.Records.CoinsEarned) or 0)
	end
	return 0
end

-- Quyền bảng thử: Studio hoặc UserId nằm trong Config.Dev.Admins
function RetentionData.isDevAllowed(userId, isStudio)
	if isStudio then
		return true
	end
	return table.find(Config.Dev.Admins, userId) ~= nil
end

return RetentionData
