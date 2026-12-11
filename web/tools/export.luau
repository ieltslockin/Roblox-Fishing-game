-- Xuất dữ liệu game Roblox sang bản web.
-- Chạy từ thư mục gốc repo:   lune run web/tools/export
--   -> web/game/data.js      (window.GAME_DATA: Config, độ hiếm, cá, vật phẩm, chế tạo, kỹ năng, nhiệm vụ, chữ vi/en)
--   -> web/tests/golden.json (kết quả các hàm Formulas / ReelSim / ... cho nhiều đầu vào, để node web/tests/check.js
--                             kiểm tra bản JS tính giống hệt bản Luau)
-- Không sửa gì trong src/: chỉ đọc src/shared bằng bộ nạp của tests/loader.luau.

local fs = require("@lune/fs")
local Loader = require("../../tests/loader")

local Config = Loader.shared("Config")
local Rarities = Loader.shared("Rarities")
local FishData = Loader.shared("FishData")
local ItemData = Loader.shared("ItemData")
local CraftData = Loader.shared("CraftData")
local SkillData = Loader.shared("SkillData")
local FishAttackData = Loader.shared("FishAttackData")
local ZoneData = Loader.shared("ZoneData")
local QuestData = Loader.shared("QuestData")
local TutorialData = Loader.shared("TutorialData")
local Objectives = Loader.shared("Objectives")
local Locale = Loader.shared("Locale")
local Formulas = Loader.shared("Formulas")
local ReelSim = Loader.shared("ReelSim")
local Util = Loader.shared("Util")

-- ===== JSON có thứ tự khóa cố định (để diff git gọn) =====
local function isArray(t)
	local n = #t
	local count = 0
	for _ in t do
		count += 1
	end
	return count == n and (n > 0 or next(t) == nil)
end

local function hex2(v)
	return string.format("%02x", math.clamp(math.floor(v * 255 + 0.5), 0, 255))
end

local encode
local function encodeString(s)
	s = string.gsub(s, '[%c"\\]', function(c)
		if c == '"' then
			return '\\"'
		elseif c == "\\" then
			return "\\\\"
		elseif c == "\n" then
			return "\\n"
		elseif c == "\t" then
			return "\\t"
		elseif c == "\r" then
			return "\\r"
		end
		return string.format("\\u%04x", string.byte(c))
	end)
	return '"' .. s .. '"'
end

local function encodeNumber(n)
	if n ~= n or n == math.huge or n == -math.huge then
		error("số không hợp lệ trong dữ liệu xuất")
	end
	if n == math.floor(n) and math.abs(n) < 1e15 then
		return string.format("%d", n)
	end
	-- dạng ngắn nhất mà vẫn đọc lại đúng giá trị
	for digits = 15, 17 do
		local text = string.format("%." .. digits .. "g", n)
		if tonumber(text) == n then
			return text
		end
	end
	return string.format("%.17g", n)
end

function encode(value, indent, depth)
	local kind = typeof(value)
	if kind == "nil" then
		return "null"
	elseif kind == "boolean" then
		return tostring(value)
	elseif kind == "number" then
		return encodeNumber(value)
	elseif kind == "string" then
		return encodeString(value)
	elseif kind == "Color3" then
		return encodeString("#" .. hex2(value.R) .. hex2(value.G) .. hex2(value.B))
	elseif kind == "table" then
		depth = depth or 0
		local pad = if indent then "\n" .. string.rep("  ", depth + 1) else ""
		local close = if indent then "\n" .. string.rep("  ", depth) else ""
		local parts = {}
		if isArray(value) then
			if #value == 0 then
				return "[]"
			end
			for _, v in ipairs(value) do
				if typeof(v) ~= "function" then
					table.insert(parts, pad .. encode(v, indent, depth + 1))
				end
			end
			return "[" .. table.concat(parts, ",") .. close .. "]"
		end
		local keys = {}
		for k, v in value do
			if typeof(v) ~= "function" then
				table.insert(keys, tostring(k))
			end
		end
		table.sort(keys)
		if #keys == 0 then
			return "{}"
		end
		for _, k in keys do
			local v = value[k]
			if v == nil then
				v = value[tonumber(k)]
			end
			table.insert(parts, pad .. encodeString(k) .. ":" .. (if indent then " " else "") .. encode(v, indent, depth + 1))
		end
		return "{" .. table.concat(parts, ",") .. close .. "}"
	end
	error("không xuất được kiểu " .. kind)
end

-- Bỏ các bảng tra cứu dựng lại được ở JS (ById, ByType, ...) và hàm
local function pick(module, fields)
	local out = {}
	for _, field in fields do
		out[field] = module[field]
	end
	return out
end

-- ===== data.js =====
local lang = { vi = {}, en = {} }
for key, entry in Locale.Strings do
	lang.vi[key] = entry.vi
	lang.en[key] = entry.en or entry.vi
end

local data = {
	Config = Config,
	Rarities = Rarities,
	Fish = FishData.List,
	Items = pick(ItemData, { "List", "Slots", "SlotNames", "TypeNames", "Qualities", "MaxTier" }),
	Recipes = CraftData.List,
	Skills = pick(SkillData, { "List", "FormUnlock" }),
	FishAttacks = FishAttackData.List,
	Zones = ZoneData,
	Quests = pick(QuestData, { "Chain", "Chapters" }),
	Tutorial = TutorialData.Steps,
	Objectives = pick(Objectives, { "Events", "Types" }),
	Lang = lang,
	ReelSim = { DT = ReelSim.DT, MaxToggles = ReelSim.MaxToggles },
}

local header = "// TỰ ĐỘNG TẠO bởi web/tools/export.luau từ src/shared — ĐỪNG SỬA TAY.\n"
	.. "// Tạo lại: lune run web/tools/export\n"
fs.writeFile("web/game/data.js", header .. "window.GAME_DATA = " .. encode(data, false) .. ";\n")

-- ===== golden.json =====
-- Bộ số ngẫu nhiên "giả" lặp theo danh sách cho trước, để JS và Luau dùng cùng dãy
local function seq(values)
	local i = 0
	return function()
		i += 1
		return values[(i - 1) % #values + 1]
	end
end

local cases = {}
local function add(fn, args, result)
	table.insert(cases, { fn = fn, args = args, out = result })
end

local function fishRef(species)
	return species.Id
end

-- Dữ liệu người chơi mẫu (Equipped, Stats, Essence, Trained, Level)
local players = {
	{ Level = 1, Stats = { STR = 5, VIT = 5, END = 5, INT = 5, LUK = 5, CHA = 5 }, Equipped = Config.StartingEquipment },
	{
		Level = 12,
		Stats = { STR = 20, VIT = 10, END = 14, INT = 9, LUK = 7, CHA = 12 },
		Essence = { STR = 5, VIT = 0, END = 0, INT = 0, LUK = 10, CHA = 0 },
		Trained = { STR = 3, VIT = 0, END = 1, INT = 0, LUK = 2, CHA = 7 },
		Equipped = { Rod = "Rod_3", Hook = "Hook_2", Armor = "Armor_2", Charm = "Charm_1" },
	},
	{
		Level = 55,
		Stats = { STR = 80, VIT = 60, END = 40, INT = 50, LUK = 45, CHA = 30 },
		Essence = { STR = 50, VIT = 20, END = 0, INT = 15, LUK = 100, CHA = 5 },
		Trained = { STR = 50, VIT = 20, END = 11, INT = 9, LUK = 33, CHA = 50 },
		Equipped = { Rod = "Rod_9", Hook = "Hook_10", Armor = "Armor_4", Charm = "Charm_4" },
	},
	{ Level = 100, Stats = { STR = 302, VIT = 5, END = 5, INT = 5, LUK = 5, CHA = 5 }, Equipped = {} },
}
for _, p in players do
	add("statBreakdown", { p }, Formulas.statBreakdown(p))
	add("statTotals", { p }, Formulas.statTotals(p))
	add("derived", { p }, Formulas.derived(p))
end

for level = 1, 100 do
	add("xpToNext", { level }, Formulas.xpToNext(level))
end
for _, fl in { 1, 5, 6, 10, 15, 30, 60, 100 } do
	for _, pl in { 1, 8, 12, 20, 40, 80, 100 } do
		add("xpReward", { fl, pl }, Formulas.xpReward(fl, pl))
	end
end
for tier = 1, 10 do
	local a, b = Formulas.fishLevelRange(tier)
	add("fishLevelRange", { tier }, { a, b })
	for _, level in { 1, 5, 6, 20, 50, 100 } do
		add("fishCombatStats", { level, tier }, Formulas.fishCombatStats(level, tier))
	end
end
for _, level in { 1, 5, 6, 7 } do
	add("fishFights", { level }, Formulas.fishFights(level))
end
for _, luck in { -5, 0, 10, 57, 300 } do
	add("tierWeights", { luck, 1, 10 }, Formulas.tierWeights(luck, 1, 10))
	add("tierWeights", { luck, 3, 6 }, Formulas.tierWeights(luck, 3, 6))
end
for _, zoneMax in { 4, 7, 10 } do
	for gb = 1, 10 do
		local a, b = Formulas.catchTierRange(zoneMax, gb)
		add("catchTierRange", { zoneMax, gb }, { a, b })
	end
end
local rolls = { 0, 0.1, 0.5, 0.62, 0.9, 0.999, 0.75, 0.33 }
for _, luck in { 0, 40, 200 } do
	for _, r in rolls do
		add("rollTier", { luck, 1, 7, r }, Formulas.rollTier(luck, 1, 7, function()
			return r
		end))
	end
end
for _, species in FishData.List do
	for _, w in { species.MinWeight, (species.MinWeight + species.MaxWeight) / 2, species.MaxWeight } do
		add("fishPrice", { fishRef(species), w, 1 }, Formulas.fishPrice(species, w, 1))
		add("fishPrice", { fishRef(species), w, 1.37 }, Formulas.fishPrice(species, w, 1.37))
		add("gutYield", { fishRef(species), w }, Formulas.gutYield(species, w))
	end
end
for _, luck in { 0, 15, 100, 500 } do
	local f, p = Formulas.craftQualityChances(luck)
	add("craftQualityChances", { luck }, { f, p })
	for _, r in { 0.01, 0.05, 0.2, 0.5 } do
		add("rollCraftQuality", { luck, r }, Formulas.rollCraftQuality(luck, function()
			return r
		end))
	end
end
for tier = 1, 10 do
	for _, hook in { 1, 4, 10 } do
		add("reelDifficulty", { tier, hook }, Formulas.reelDifficulty(tier, hook))
	end
end
for _, speed in { 0, 0.3, 0.7, 1 } do
	for _, r in { 0, 0.5, 0.99 } do
		add("biteTime", { speed, r }, Formulas.biteTime(speed, function()
			return r
		end))
	end
end
for _, level in { 0, 1, 2, 10, 50, 100 } do
	add("trainingCost", { level }, Formulas.trainingCost(level))
end
for _, t in { 0, 1700000000, 1765432100, 1765497599, 1765497600 } do
	add("dayIndex", { t }, Formulas.dayIndex(t))
	add("secondsUntilReset", { t }, Formulas.secondsUntilReset(t))
end
add("trainingDailyLimit", { false }, Formulas.trainingDailyLimit(false))
add("trainingDailyLimit", { true }, Formulas.trainingDailyLimit(true))
for _, n in { 0, 1, 10, 39 } do
	add("essenceCost", { n }, Formulas.essenceCost(n))
end
for _, skill in SkillData.List do
	for _, lvl in { 1, 2, 9, 10, 19, 20 } do
		add("skillUpgradeCost", { skill.Id, lvl }, Formulas.skillUpgradeCost(skill.Id, lvl))
		local _, form = SkillData.formFor(skill, lvl)
		add("formFor", { skill.Id, lvl }, form)
	end
	for pi, p in players do
		local d = Formulas.derived(p)
		add("skillDamage", { skill.Id, 7, pi, false }, Formulas.skillDamage(skill, 7, d, false))
		add("skillDamage", { skill.Id, 7, pi, true }, Formulas.skillDamage(skill, 7, d, true))
		add("damageTaken", { 137.5, pi }, Formulas.damageTaken(137.5, d))
	end
end
for _, lvl in { 0, 1, 5, 20 } do
	add("skillLevelMultiplier", { lvl }, Formulas.skillLevelMultiplier(lvl))
end
for tier = 1, 10 do
	for _, r in { 0, 0.3, 0.6, 0.95 } do
		add("pickAttack", { tier, r }, FishAttackData.pick(tier, function()
			return r
		end).Id)
	end
end
for _, level in { 1, 9, 10, 30, 100 } do
	local bounty = QuestData.makeBounty(level)
	add("makeBounty", { level }, bounty)
end
for _, n in { 0, 7, 999, 1000, 1234567, 12345678901, -4500 } do
	add("formatNumber", { n }, Util.formatNumber(n))
end
for _, kg in { 0.05, 0.4, 1, 12.345, 1500 } do
	add("formatWeight", { kg, "vi" }, Util.formatWeight(kg, "vi"))
	add("formatWeight", { kg, "en" }, Util.formatWeight(kg, "en"))
end

-- Mục tiêu nhiệm vụ: vài sự kiện mẫu
local objectiveCases = {
	{ { Type = "CatchFish", Count = 2, MinTier = 3 }, 0, "FishCaught", { Tier = 3, Level = 10 }, false },
	{ { Type = "CatchFish", Count = 2, MinTier = 3 }, 1, "FishCaught", { Tier = 2, Level = 10 }, false },
	{ { Type = "DefeatFish", Count = 5, MinLevel = 15 }, 2, "FishCaught", { Tier = 3, Level = 15 }, true },
	{ { Type = "DefeatFish", Count = 5, MinLevel = 15 }, 2, "FishCaught", { Tier = 3, Level = 15 }, false },
	{ { Type = "ReachLevel", Level = 5 }, 2, "LevelChanged", 7 },
	{ { Type = "EarnCoins", Count = 3000 }, 2900, "CoinsEarnedFromSales", 500 },
	{ { Type = "Buy", ItemId = "Rod_2", Count = 1 }, 0, "ItemBought", "Rod_2", 1 },
	{ { Type = "Buy", ItemId = "Rod_2", Count = 1 }, 0, "ItemBought", "Hook_2", 1 },
	{ { Type = "Craft", ItemId = "GroundBait_2", Count = 1 }, 0, "ItemCrafted", "GroundBait_2", 1 },
	{ { Type = "Gather", ItemId = "Waste", Count = 2 }, 0, "ItemGathered", "Waste", 3 },
	{ { Type = "Interact", Interaction = "Quest" }, 0, "Interacted", "Quest" },
	{ { Type = "AllocateStat", Count = 1 }, 0, "StatAllocated", "STR", 3 },
}
for _, c in objectiveCases do
	add("objectiveApply", { c[1], c[2], c[3], c[4], c[5] }, Objectives.apply(c[1], c[2], c[3], c[4], c[5]) or false)
end

-- ReelSim: phát lại mini-game với nhiều kiểu bấm
local reelCases = {}
local patterns = {
	{},
	{ 1 },
	{ 1, 40, 70, 120, 160, 220, 260, 330 },
	{ 1, 20, 35, 50, 65, 80, 95, 110, 125, 140, 155, 170, 185, 200, 215, 230, 245, 260, 275, 290, 305, 320 },
}
for _, tier in { 1, 3, 5.5, 8, 12 } do
	for _, rod in { 1, 1.4 } do
		local params = ReelSim.makeParams(tier, rod, 0.1, 75)
		for pi, toggles in patterns do
			for _, seed in { 1, 12345, 2147483646 } do
				local result, steps = ReelSim.replay(params, seed, toggles)
				table.insert(reelCases, { tier = tier, rod = rod, resist = 0.1, stamina = 75, seed = seed, pattern = pi, result = result, steps = steps })
			end
		end
		add("makeParams", { tier, rod, 0.1, 75 }, params)
	end
end

local golden = {
	note = "TỰ ĐỘNG TẠO bởi web/tools/export.luau. Kết quả tham chiếu từ Formulas.luau / ReelSim.luau.",
	players = players,
	cases = cases,
	reel = { patterns = patterns, cases = reelCases },
}
fs.writeFile("web/tests/golden.json", encode(golden, true) .. "\n")

local items = #ItemData.List
print(string.format("Đã xuất web/game/data.js (%d cá, %d vật phẩm, %d chuỗi chữ) và web/tests/golden.json (%d mẫu, %d ván kéo cá)", #FishData.List, items, (function()
	local n = 0
	for _ in Locale.Strings do
		n += 1
	end
	return n
end)(), #cases, #reelCases))
