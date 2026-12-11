-- Locale: song ngữ Tiếng Việt / English cho toàn bộ game.
--
-- 1) Chữ giao diện & thông báo: mỗi file trong shared/Lang trả về bảng { Khóa = { vi = "...", en = "..." } }.
--    Khóa đầy đủ = "<TênFile>.<Khóa>", ví dụ Locale.T("Shop.Title"). Có thể dùng mẫu string.format:
--    Locale.T("Shop.Bought", 3, "Giun Đất") với vi = "Đã mua %d %s".
--    Khóa không tồn tại -> trả lại nguyên chuỗi khóa (nên truyền thẳng một câu chữ cũng vẫn hiển thị được).
-- 2) Dữ liệu (vật phẩm, cá, kỹ năng, nhiệm vụ, ...): trường gốc là tiếng Việt (Name, Desc, Title, ...),
--    bản tiếng Anh đặt ở trường cùng tên + "En" (NameEn, DescEn, TitleEn, ...). Dùng Locale.N(entry), Locale.D(entry),
--    Locale.F(entry, "Title").
-- 3) Server KHÔNG dùng ngôn ngữ "hiện tại" (mỗi người chơi một ngôn ngữ): dùng PlayerService:Lang(player),
--    trả về bộ dịch { t, name, desc, field } của Locale.translator(lang).
-- 4) Client: Locale.Current do StateController đặt theo data.Settings.Language. Chữ tĩnh tạo một lần
--    (nút HUD, tiêu đề cửa sổ, tên tab) dùng Locale.bind(instance, key) để tự đổi khi người chơi đổi ngôn ngữ.
--    Chữ trong thế giới 3D: TextLabel/TextButton có attribute "LocKey" (và tùy chọn "LocArg1".."LocArg3"),
--    Humanoid có attribute "LocKey" (đổi DisplayName) — LanguageController tự dịch phía client.

local Signal = require(script.Parent.Signal)

local Locale = {}

Locale.Default = "vi"
Locale.Languages = { "vi", "en" }
Locale.LanguageNames = { vi = "Tiếng Việt", en = "English" }
Locale.FieldSuffix = { vi = "", en = "En" }

-- Các file chuỗi trong shared/Lang (thêm file mới thì thêm tên vào đây)
Locale.Modules = {
	"Common",
	"Stats",
	"Character",
	"Crafting",
	"Training",
	"Teleport",
	"Gather",
	"Shop",
	"Hud",
	"Quest",
	"Combat",
	"Fishing",
	"Server",
	"World",
	"Help",
	"Tutorial",
	"Retention",
	"Market",
	"WorldBoss",
}

local strings = {}
for _, moduleName in Locale.Modules do
	local entries = require(script.Parent.Lang[moduleName])
	for key, entry in entries do
		strings[moduleName .. "." .. key] = entry
	end
end
Locale.Strings = strings

-- "vi-vn" / "VI" / "en_us" -> "vi" | "en" | nil
function Locale.normalize(lang)
	if type(lang) ~= "string" then
		return nil
	end
	local code = string.lower(string.sub(lang, 1, 2))
	return if Locale.FieldSuffix[code] then code else nil
end

-- Đoán ngôn ngữ từ LocaleId của Roblox: tiếng Việt nếu máy đặt tiếng Việt, còn lại tiếng Anh
function Locale.guess(localeId)
	return if type(localeId) == "string" and string.lower(string.sub(localeId, 1, 2)) == "vi"
		then "vi"
		else "en"
end

function Locale.has(key)
	return strings[key] ~= nil
end

function Locale.get(lang, key)
	local entry = strings[key]
	if not entry then
		return key
	end
	return entry[lang] or entry[Locale.Default] or key
end

function Locale.format(lang, key, ...)
	local template = Locale.get(lang, key)
	if select("#", ...) == 0 then
		return template
	end
	local ok, text = pcall(string.format, template, ...)
	return if ok then text else template
end

-- Trường dữ liệu đã dịch: field(lang, item, "Name") -> item.NameEn (tiếng Anh) hoặc item.Name
function Locale.field(lang, entry, field)
	if type(entry) ~= "table" then
		return ""
	end
	local suffix = Locale.FieldSuffix[lang]
	if suffix and suffix ~= "" then
		local translated = entry[field .. suffix]
		if translated ~= nil then
			return translated
		end
	end
	return entry[field] or ""
end

function Locale.name(lang, entry)
	return Locale.field(lang, entry, "Name")
end

function Locale.desc(lang, entry)
	return Locale.field(lang, entry, "Desc")
end

-- Bộ dịch cho một ngôn ngữ cố định
local translators = {}
function Locale.translator(lang)
	lang = Locale.normalize(lang) or Locale.Default
	if not translators[lang] then
		translators[lang] = {
			Lang = lang,
			t = function(key, ...)
				return Locale.format(lang, key, ...)
			end,
			name = function(entry)
				return Locale.name(lang, entry)
			end,
			desc = function(entry)
				return Locale.desc(lang, entry)
			end,
			field = function(entry, field)
				return Locale.field(lang, entry, field)
			end,
		}
	end
	return translators[lang]
end

-- ===== Client: ngôn ngữ hiện tại =====
Locale.Current = Locale.Default
Locale.Changed = Signal.new()

function Locale.setCurrent(lang)
	lang = Locale.normalize(lang)
	if lang and lang ~= Locale.Current then
		Locale.Current = lang
		Locale.Changed:Fire(lang)
	end
end

function Locale.T(key, ...)
	return Locale.format(Locale.Current, key, ...)
end

function Locale.N(entry)
	return Locale.name(Locale.Current, entry)
end

function Locale.D(entry)
	return Locale.desc(Locale.Current, entry)
end

function Locale.F(entry, field)
	return Locale.field(Locale.Current, entry, field)
end

-- Gắn chữ tĩnh cho một TextLabel/TextButton: cập nhật ngay và mỗi khi đổi ngôn ngữ.
-- textOrFn: khóa (kèm tham số ...) hoặc hàm trả về chữ.
local bound = setmetatable({}, { __mode = "k" })

function Locale.bind(instance, textOrFn, ...)
	local apply
	if type(textOrFn) == "function" then
		apply = function()
			instance.Text = textOrFn()
		end
	else
		local args = table.pack(...)
		apply = function()
			instance.Text = Locale.T(textOrFn, table.unpack(args, 1, args.n))
		end
	end
	bound[instance] = apply
	apply()
	return instance
end

function Locale.unbind(instance)
	bound[instance] = nil
end

Locale.Changed:Connect(function()
	local alive = {}
	for instance, apply in bound do
		if instance.Parent then
			table.insert(alive, apply)
		else
			bound[instance] = nil
		end
	end
	for _, apply in alive do
		apply()
	end
end)

return Locale
