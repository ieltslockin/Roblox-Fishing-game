-- Guard: kiểm tra dữ liệu client gửi lên server. Client có thể gửi BẤT CỨ THỨ GÌ (kẻ gian sửa LocalScript),
-- nên mọi handler Net.onServerEvent phải coi đầu vào là không đáng tin:
--   * sai kiểu, NaN, ±vô cực, số âm, số thập phân, chuỗi rất dài, Instance / bảng lạ...
-- Net.onServerEvent đã chặn sẵn những thứ không bao giờ hợp lệ (Guard.safeArgs); các hàm còn lại để handler
-- kiểm giá trị cụ thể. Không phụ thuộc Roblox ngoài `typeof` (tests/run.luau chạy được bằng Lune).

local Guard = {}

Guard.MaxStringLength = 128 -- id vật phẩm / Uid cá / mã ngôn ngữ đều ngắn hơn nhiều
Guard.MaxTableSize = 4096 -- bảng duy nhất client gửi là danh sách nhấp nhả khi kéo cá (ReelSim.MaxToggles = 4000)
Guard.MaxCoordinate = 1e6

-- Số thật hữu hạn (không phải NaN / ±vô cực)
function Guard.isFiniteNumber(value)
	return typeof(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Số nguyên trong [min, max], ngược lại nil (không tự làm tròn / kẹp: dữ liệu sai thì từ chối)
function Guard.integer(value, min, max)
	if not Guard.isFiniteNumber(value) or value % 1 ~= 0 then
		return nil
	end
	if (min and value < min) or (max and value > max) then
		return nil
	end
	return value
end

-- Số lượng: làm tròn xuống rồi kẹp vào [min, max]; không phải số hữu hạn thì dùng `default`
function Guard.quantity(value, min, max, default)
	if not Guard.isFiniteNumber(value) then
		return default
	end
	return math.clamp(math.floor(value), min, max)
end

-- Chuỗi ngắn (khóa / id)
function Guard.isShortString(value, maxLength)
	return typeof(value) == "string" and #value > 0 and #value <= (maxLength or Guard.MaxStringLength)
end

-- Tra khóa trong bảng dữ liệu (ItemData.ById, Config.StatInfo, ...) an toàn: chỉ chuỗi ngắn, bỏ qua metatable
function Guard.lookup(map, key)
	if not Guard.isShortString(key) then
		return nil
	end
	return rawget(map, key)
end

-- Vector3 hữu hạn, không quá xa gốc tọa độ
function Guard.isFiniteVector(value)
	return typeof(value) == "Vector3"
		and Guard.isFiniteNumber(value.X)
		and Guard.isFiniteNumber(value.Y)
		and Guard.isFiniteNumber(value.Z)
		and math.abs(value.X) < Guard.MaxCoordinate
		and math.abs(value.Y) < Guard.MaxCoordinate
		and math.abs(value.Z) < Guard.MaxCoordinate
end

local function safeValue(value, allowTables)
	local kind = typeof(value)
	if kind == "nil" or kind == "boolean" then
		return true
	elseif kind == "number" then
		return Guard.isFiniteNumber(value)
	elseif kind == "string" then
		return #value <= Guard.MaxStringLength
	elseif kind == "Vector3" then
		return Guard.isFiniteVector(value)
	elseif kind == "table" and allowTables then
		-- Chỉ bảng phẳng chứa số / chuỗi ngắn, không metatable, không quá lớn
		if getmetatable(value) ~= nil then
			return false
		end
		local count = 0
		for key, item in value do
			count += 1
			if count > Guard.MaxTableSize then
				return false
			end
			local keyKind = typeof(key)
			if keyKind ~= "number" and keyKind ~= "string" then
				return false
			end
			if keyKind == "string" and #key > Guard.MaxStringLength then
				return false
			end
			local itemKind = typeof(item)
			if itemKind == "number" then
				if not Guard.isFiniteNumber(item) then
					return false
				end
			elseif itemKind == "string" then
				if #item > Guard.MaxStringLength then
					return false
				end
			elseif itemKind ~= "boolean" then
				return false
			end
		end
		return true
	end
	-- Instance, hàm, EnumItem, CFrame, bảng ở remote không nhận bảng... đều từ chối
	return false
end

-- Kiểm tra chung cho mọi remote: số tham số, kiểu và kích thước từng tham số.
-- `args` là bảng đã pack (table.pack(...)), `allowTables` = remote này có nhận bảng không.
function Guard.safeArgs(args, maxArgs, allowTables)
	local count = args.n or #args
	if count > (maxArgs or 4) then
		return false
	end
	for index = 1, count do
		if not safeValue(args[index], allowTables) then
			return false
		end
	end
	return true
end

return Guard
