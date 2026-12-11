-- Hàm tiện ích nhỏ dùng chung.

local Util = {}

function Util.deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = Util.deepCopy(inner)
	end
	return copy
end

-- Bổ sung các khóa còn thiếu từ template (dùng khi dữ liệu cũ thiếu trường mới)
function Util.reconcile(target, template)
	for key, value in template do
		if target[key] == nil then
			target[key] = Util.deepCopy(value)
		elseif type(value) == "table" and type(target[key]) == "table" then
			Util.reconcile(target[key], value)
		end
	end
	return target
end

-- 1234 -> "1.234", 1234567 -> "1,23Tr"
function Util.formatNumber(n)
	n = math.floor(n or 0)
	local abs = math.abs(n)
	if abs >= 1e9 then
		return (string.format("%.2fT", n / 1e9):gsub("%.", ","))
	elseif abs >= 1e6 then
		return (string.format("%.2fTr", n / 1e6):gsub("%.", ","))
	end
	local text = tostring(abs)
	local formatted = (text:reverse():gsub("(%d%d%d)", "%1.")):reverse()
	if formatted:sub(1, 1) == "." then
		formatted = formatted:sub(2)
	end
	return (n < 0 and "-" or "") .. formatted
end

-- lang: "vi" (mặc định) hoặc "en" — chỉ khác đơn vị tấn
function Util.formatWeight(kg, lang)
	if kg >= 1000 then
		return string.format(if lang == "en" then "%.2f t" else "%.2f tấn", kg / 1000)
	elseif kg >= 1 then
		return string.format("%.2f kg", kg)
	end
	return string.format("%d g", math.floor(kg * 1000 + 0.5))
end

function Util.round(n, decimals)
	local m = 10 ^ (decimals or 0)
	return math.floor(n * m + 0.5) / m
end

function Util.count(dictionary)
	local total = 0
	for _ in dictionary do
		total += 1
	end
	return total
end

return Util
