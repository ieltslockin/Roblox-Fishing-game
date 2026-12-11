-- RateLimit: giới hạn tần suất gọi remote theo kiểu "xô token" (token bucket), dùng chung cho mọi remote.
--   * Mỗi người chơi có một xô cho TỪNG remote (sức chứa = giới hạn/giây, hồi lại đúng chừng đó mỗi giây)
--   * và một xô CHUNG cho mọi remote (Global/giây) để chặn spam xoay vòng nhiều remote.
-- Không phụ thuộc Roblox: đồng hồ truyền vào được (tests/run.luau dùng đồng hồ giả).
--
--   local limiter = RateLimit.new({ Limits = { Cast = 5 }, Default = 10, Global = 60 })
--   if limiter:allow(player, "Cast") then ... end
--   limiter:clear(player) -- khi người chơi rời game

local RateLimit = {}
RateLimit.__index = RateLimit

function RateLimit.new(options)
	options = options or {}
	return setmetatable({
		Limits = options.Limits or {},
		Default = options.Default or 10,
		Global = options.Global, -- nil = không giới hạn chung
		Clock = options.Clock or os.clock,
		Buckets = {}, -- [key] = { [name] = { Tokens, Time } }
		Rejected = {}, -- [key] = số lần bị chặn (để ghi log / theo dõi)
	}, RateLimit)
end

local function take(bucket, capacity, now)
	-- Hồi token theo thời gian đã trôi (không vượt sức chứa); đồng hồ lùi thì coi như không trôi
	local elapsed = math.max(0, now - bucket.Time)
	bucket.Tokens = math.min(capacity, bucket.Tokens + elapsed * capacity)
	bucket.Time = now
	if bucket.Tokens >= 1 then
		bucket.Tokens -= 1
		return true
	end
	return false
end

local function bucketFor(perKey, name, capacity, now)
	local bucket = perKey[name]
	if not bucket then
		bucket = { Tokens = capacity, Time = now }
		perKey[name] = bucket
	end
	return bucket
end

function RateLimit:limitOf(name)
	return self.Limits[name] or self.Default
end

-- true nếu được phép gọi `name` lúc này (đồng thời trừ token)
function RateLimit:allow(key, name)
	local now = self.Clock()
	local perKey = self.Buckets[key]
	if not perKey then
		perKey = {}
		self.Buckets[key] = perKey
	end
	local limit = self:limitOf(name)
	if limit <= 0 then
		self.Rejected[key] = (self.Rejected[key] or 0) + 1
		return false
	end
	local bucket = bucketFor(perKey, name, limit, now)
	-- Xô chung kiểm trước nhưng chỉ trừ khi xô riêng cũng còn token
	local globalBucket
	if self.Global then
		globalBucket = bucketFor(perKey, "\0global", self.Global, now)
		local elapsed = math.max(0, now - globalBucket.Time)
		globalBucket.Tokens = math.min(self.Global, globalBucket.Tokens + elapsed * self.Global)
		globalBucket.Time = now
		if globalBucket.Tokens < 1 then
			self.Rejected[key] = (self.Rejected[key] or 0) + 1
			return false
		end
	end
	if not take(bucket, limit, now) then
		self.Rejected[key] = (self.Rejected[key] or 0) + 1
		return false
	end
	if globalBucket then
		globalBucket.Tokens -= 1
	end
	return true
end

function RateLimit:rejectedCount(key)
	return self.Rejected[key] or 0
end

function RateLimit:clear(key)
	self.Buckets[key] = nil
	self.Rejected[key] = nil
end

return RateLimit
