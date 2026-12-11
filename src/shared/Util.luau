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

-- Số có tối đa `decimals` chữ số lẻ, bỏ số 0 thừa, nhóm hàng nghìn.
-- vi: "3.250,5" ; en: "3,250.5"
local function groupDecimal(n, decimals, lang)
	local text = string.format("%." .. decimals .. "f", n)
	local whole, frac = text:match("^(%d+)%.?(%d*)$")
	frac = (frac or ""):gsub("0+$", "")
	local thousands, point = if lang == "en" then "," else ".", if lang == "en" then "." else ","
	local grouped = (whole:reverse():gsub("(%d%d%d)", "%1" .. thousands)):reverse()
	if grouped:sub(1, 1) == thousands then
		grouped = grouped:sub(2)
	end
	return if frac ~= "" then grouped .. point .. frac else grouped
end

local WEIGHT_UNITS = {
	{ 1e9, " tỷ", "B" },
	{ 1e6, " triệu", "M" },
	{ 1e4, " nghìn", "K", 1e3 },
}

-- Cân nặng dễ đọc (1 cân ≈ 1 kg). lang: "vi" (mặc định) hoặc "en".
-- vi: "8,4 cân", "3.250 cân", "12,5 nghìn cân", "3,2 triệu cân", "1,5 tỷ cân"
-- en: "8.4 kg", "3,250 kg", "12.5K kg", "3.2M kg", "1.5B kg"
function Util.formatWeight(weight, lang)
	weight = math.max(tonumber(weight) or 0, 0)
	local en = lang == "en"
	local unit = if en then " kg" else " cân"
	for _, step in WEIGHT_UNITS do
		if weight >= step[1] then
			local value = weight / (step[4] or step[1])
			local suffix = if en then step[3] else step[2]
			return groupDecimal(value, if value < 100 then 1 else 0, lang) .. suffix .. unit
		end
	end
	return groupDecimal(weight, if weight < 100 then 1 else 0, lang) .. unit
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
