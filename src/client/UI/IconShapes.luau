-- IconShapes: biểu tượng vẽ bằng Frame (dùng khi CHƯA có ảnh atlas, Icons.AtlasId = 0).
-- Thay cho emoji (mỗi máy một kiểu, trông rẻ): mỗi biểu tượng là vài hình khối đơn giản (tròn, chữ nhật bo góc,
-- xoay được) tô trắng / màu tươi, có VIỀN ĐẬM hợp nhất kiểu chibi — giống phong cách ảnh atlas.
--
-- Cách vẽ viền không bị vệt nối: vẽ 2 lớp. Lớp dưới = các hình phóng to thêm OUTLINE, tô màu viền;
-- lớp trên = các hình thật. Chỗ hai hình chồng nhau không có đường viền thừa.
-- Toạ độ trong ô vuông 0..1 (tâm hình, rộng, cao), nên biểu tượng tự co giãn theo kích thước nhãn.
--
--   IconShapes.draw(label, name)  -- xoá hình cũ (nếu có) và vẽ biểu tượng `name` vào trong label
--   IconShapes.has(name)          -- có hình vẽ cho tên này không

local IconShapes = {}

IconShapes.Outline = Color3.fromRGB(22, 36, 62)
local OUTLINE = 0.055 -- độ dày viền (theo cạnh ô)

-- Bảng màu (tươi, ấm)
local W = Color3.fromRGB(255, 255, 255)
local INK = Color3.fromRGB(22, 36, 62)
local GOLD = Color3.fromRGB(255, 201, 60)
local GOLD_D = Color3.fromRGB(226, 150, 34)
local GOLD_L = Color3.fromRGB(255, 232, 140)
local RED = Color3.fromRGB(240, 84, 84)
local BLUE = Color3.fromRGB(84, 168, 255)
local BLUE_D = Color3.fromRGB(52, 120, 214)
local BLUE_L = Color3.fromRGB(170, 222, 255)
local GREEN = Color3.fromRGB(96, 204, 110)
local GREEN_D = Color3.fromRGB(56, 152, 82)
local BROWN = Color3.fromRGB(178, 116, 62)
local BROWN_L = Color3.fromRGB(222, 166, 104)
local PINK = Color3.fromRGB(255, 152, 178)
local PURPLE = Color3.fromRGB(178, 124, 246)
local STEEL = Color3.fromRGB(208, 220, 236)
local SKIN = Color3.fromRGB(255, 216, 182)
local CREAM = Color3.fromRGB(255, 240, 200)
local ORANGE = Color3.fromRGB(255, 160, 58)

-- ===== Hình khối =====
-- R: chữ nhật tâm (x, y), rộng w, cao h, xoay rot độ (chiều kim đồng hồ), bo góc rad (0..0.5 theo cạnh ngắn)
local function R(x, y, w, h, rot, rad, color, flat)
	return { X = x, Y = y, W = w, H = h, Rot = rot or 0, Rad = rad or 0, Color = color or W, Flat = flat }
end
-- C: hình tròn tâm (x, y) bán kính r
local function C(x, y, r, color, flat)
	return R(x, y, r * 2, r * 2, 0, 0.5, color, flat)
end
-- F: hình phẳng (không viền) — chi tiết vẽ đè lên trên
local function F(shape)
	shape.Flat = true
	return shape
end
-- T: ký tự đơn (không viền), dùng cho chi tiết nhỏ như "$"
local function T(text, x, y, size, color)
	return { Text = text, X = x, Y = y, W = size, H = size, Rot = 0, Color = color or INK, Flat = true }
end

-- Mũi tên kiểu chữ V (dấu >) quay theo hướng: 0 = phải, 90 = xuống, 180 = trái, 270 = lên
local function chevron(cx, cy, size, direction, color, thickness)
	local t = thickness or 0.17
	local half = size / 2
	local angle = math.rad(direction)
	-- hai thanh gặp nhau ở mũi (cx + half*0.5 theo hướng)
	local tipX = cx + math.cos(angle) * half * 0.45
	local tipY = cy + math.sin(angle) * half * 0.45
	local result = {}
	for _, side in { -1, 1 } do
		local armAngle = angle + math.rad(135) * side
		local length = size * 0.62
		local mx = tipX + math.cos(armAngle) * length / 2
		local my = tipY + math.sin(armAngle) * length / 2
		-- thanh dọc (rot 0) có hướng (0, -1); xoay rot độ -> hướng (sin, -cos)
		local rot = math.deg(math.atan2(math.cos(armAngle), -math.sin(armAngle)))
		table.insert(result, R(mx, my, t, length + t, rot, 0.5, color))
	end
	return result
end

local function join(...)
	local result = {}
	for _, part in { ... } do
		if part.X then
			table.insert(result, part)
		else
			for _, shape in part do
				table.insert(result, shape)
			end
		end
	end
	return result
end

local function star(cx, cy, size, color)
	-- ★ bằng ký tự: lớp tối to hơn làm viền
	return {
		{
			Text = "★",
			X = cx,
			Y = cy + size * 0.02,
			W = size * 1.18,
			H = size * 1.18,
			Rot = 0,
			Color = INK,
			Flat = true,
		},
		{ Text = "★", X = cx, Y = cy, W = size, H = size, Rot = 0, Color = color or GOLD, Flat = true },
	}
end

local function drop(cx, cy, size, color, highlight)
	local r = size * 0.32
	return {
		C(cx, cy + size * 0.12, r, color),
		R(cx, cy - size * 0.08, r * 1.04, r * 1.04, 45, 0.08, color),
		F(C(cx - r * 0.38, cy + size * 0.06, r * 0.24, highlight or BLUE_L)),
	}
end

local function sword(color)
	return {
		R(0.57, 0.43, 0.13, 0.64, 45, 0.25, color or STEEL),
		R(0.33, 0.67, 0.38, 0.09, 45, 0.5, GOLD),
		R(0.24, 0.76, 0.09, 0.22, 45, 0.4, BROWN),
		C(0.17, 0.83, 0.055, GOLD),
		F(R(0.6, 0.4, 0.035, 0.44, 45, 0.5, W)),
	}
end

local function heart(color)
	return {
		C(0.35, 0.41, 0.17, color),
		C(0.65, 0.41, 0.17, color),
		R(0.5, 0.56, 0.34, 0.34, 45, 0.1, color),
		F(C(0.32, 0.37, 0.055, W)),
	}
end

local function coin()
	return {
		C(0.5, 0.5, 0.38, GOLD),
		F(C(0.5, 0.5, 0.29, GOLD_D)),
		F(C(0.5, 0.5, 0.24, GOLD)),
		F(R(0.5, 0.5, 0.08, 0.26, 0, 0.5, GOLD_L)),
		F(C(0.37, 0.35, 0.05, W)),
	}
end

local function sparkle(color)
	return {
		R(0.46, 0.5, 0.2, 0.76, 0, 0.5, color),
		R(0.46, 0.5, 0.62, 0.2, 0, 0.5, color),
		R(0.46, 0.5, 0.34, 0.34, 45, 0.15, color),
		R(0.78, 0.24, 0.1, 0.26, 0, 0.5, color),
		R(0.78, 0.24, 0.26, 0.1, 0, 0.5, color),
	}
end

local function fish(color, belly)
	return {
		R(0.8, 0.5, 0.26, 0.26, 45, 0.18, color),
		R(0.44, 0.5, 0.64, 0.44, 0, 0.5, color),
		R(0.46, 0.3, 0.2, 0.12, 20, 0.5, color),
		F(R(0.42, 0.6, 0.4, 0.14, 0, 0.5, belly or BLUE_L)),
		F(C(0.27, 0.44, 0.055, INK)),
		F(C(0.255, 0.425, 0.02, W)),
		F(R(0.56, 0.5, 0.04, 0.24, 0, 0.5, BLUE_L)),
	}
end

local SHAPES = {
	Fish = fish(BLUE, BLUE_L),
	Bag = {
		R(0.5, 0.25, 0.3, 0.2, 0, 0.5, BROWN),
		F(R(0.5, 0.27, 0.14, 0.1, 0, 0.5, INK)),
		R(0.5, 0.58, 0.64, 0.58, 0, 0.22, ORANGE),
		R(0.5, 0.68, 0.4, 0.22, 0, 0.25, GOLD_L),
		F(R(0.5, 0.6, 0.12, 0.05, 0, 0.5, BROWN)),
	},
	Character = {
		R(0.5, 0.8, 0.64, 0.44, 0, 0.45, W),
		C(0.5, 0.36, 0.18, SKIN),
		F(R(0.5, 0.69, 0.14, 0.12, 45, 0.1, BLUE)),
	},
	Shop = {
		R(0.5, 0.64, 0.66, 0.46, 0, 0.08, W),
		R(0.5, 0.31, 0.8, 0.2, 0, 0.18, RED),
		F(R(0.37, 0.31, 0.12, 0.17, 0, 0, W)),
		F(R(0.63, 0.31, 0.12, 0.17, 0, 0, W)),
		R(0.5, 0.74, 0.2, 0.28, 0, 0.15, BLUE),
		F(R(0.28, 0.6, 0.14, 0.12, 0, 0.2, BLUE_L)),
		F(R(0.72, 0.6, 0.14, 0.12, 0, 0.2, BLUE_L)),
	},
	Quest = {
		R(0.5, 0.5, 0.54, 0.6, 0, 0.06, CREAM),
		R(0.5, 0.21, 0.68, 0.13, 0, 0.5, BROWN_L),
		R(0.5, 0.79, 0.68, 0.13, 0, 0.5, BROWN_L),
		F(R(0.5, 0.4, 0.32, 0.05, 0, 0.5, BROWN)),
		F(R(0.5, 0.5, 0.32, 0.05, 0, 0.5, BROWN)),
		F(R(0.46, 0.6, 0.24, 0.05, 0, 0.5, BROWN)),
	},
	Craft = {
		R(0.42, 0.6, 0.13, 0.6, 45, 0.45, BROWN_L),
		R(0.63, 0.38, 0.46, 0.22, 45, 0.12, STEEL),
		F(R(0.66, 0.35, 0.3, 0.06, 45, 0.5, W)),
	},
	Map = {
		R(0.5, 0.52, 0.74, 0.6, 0, 0.06, CREAM),
		F(R(0.36, 0.52, 0.035, 0.6, 0, 0, BROWN_L)),
		F(R(0.64, 0.52, 0.035, 0.6, 0, 0, BROWN_L)),
		F(C(0.26, 0.66, 0.035, BLUE)),
		F(C(0.38, 0.6, 0.035, BLUE)),
		F(C(0.5, 0.56, 0.035, BLUE)),
		F(R(0.67, 0.42, 0.05, 0.2, 45, 0.5, RED)),
		F(R(0.67, 0.42, 0.05, 0.2, -45, 0.5, RED)),
	},
	Settings = {
		R(0.5, 0.5, 0.2, 0.84, 0, 0.3, STEEL),
		R(0.5, 0.5, 0.2, 0.84, 45, 0.3, STEEL),
		R(0.5, 0.5, 0.2, 0.84, 90, 0.3, STEEL),
		R(0.5, 0.5, 0.2, 0.84, 135, 0.3, STEEL),
		C(0.5, 0.5, 0.29, STEEL),
		C(0.5, 0.5, 0.11, BLUE_D),
	},
	Close = {
		R(0.5, 0.5, 0.2, 0.76, 45, 0.5, W),
		R(0.5, 0.5, 0.2, 0.76, -45, 0.5, W),
	},
	Plus = {
		R(0.5, 0.5, 0.22, 0.74, 0, 0.5, W),
		R(0.5, 0.5, 0.74, 0.22, 0, 0.5, W),
	},
	Coin = coin(),
	Pearl = {
		C(0.48, 0.54, 0.34, Color3.fromRGB(246, 236, 255)),
		F(C(0.56, 0.62, 0.2, Color3.fromRGB(222, 206, 250))),
		F(C(0.38, 0.42, 0.09, W)),
		R(0.79, 0.22, 0.08, 0.24, 0, 0.5, W),
		R(0.79, 0.22, 0.24, 0.08, 0, 0.5, W),
	},
	Bait = {
		R(0.36, 0.62, 0.44, 0.2, -32, 0.5, PINK),
		R(0.63, 0.47, 0.42, 0.2, 32, 0.5, PINK),
		F(R(0.47, 0.55, 0.035, 0.16, -32, 0.5, Color3.fromRGB(230, 110, 140))),
		F(C(0.76, 0.43, 0.035, INK)),
	},
	GroundBait = {
		C(0.5, 0.47, 0.22, BROWN),
		F(C(0.42, 0.42, 0.04, BROWN_L)),
		F(C(0.56, 0.38, 0.035, BROWN_L)),
		R(0.5, 0.65, 0.72, 0.36, 0, 0.5, BLUE),
		R(0.5, 0.53, 0.82, 0.12, 0, 0.5, BLUE_L),
		F(R(0.36, 0.68, 0.14, 0.06, -20, 0.5, BLUE_L)),
	},
	Rod = {
		F(R(0.705, 0.42, 0.025, 0.56, 0, 0, W)),
		R(0.44, 0.52, 0.08, 0.92, 30, 0.5, BROWN_L),
		R(0.29, 0.79, 0.08, 0.3, 30, 0.5, BROWN),
		C(0.38, 0.68, 0.1, STEEL),
		C(0.705, 0.72, 0.085, RED),
		F(R(0.705, 0.68, 0.17, 0.06, 0, 0.5, W)),
	},
	Hook = {
		C(0.6, 0.14, 0.07, STEEL),
		R(0.6, 0.42, 0.11, 0.58, 0, 0.5, STEEL),
		R(0.47, 0.73, 0.36, 0.11, 0, 0.5, STEEL),
		R(0.3, 0.62, 0.11, 0.3, -15, 0.5, STEEL),
		R(0.33, 0.47, 0.14, 0.11, 45, 0.3, STEEL),
	},
	Armor = {
		R(0.27, 0.36, 0.26, 0.2, -25, 0.3, STEEL),
		R(0.73, 0.36, 0.26, 0.2, 25, 0.3, STEEL),
		R(0.5, 0.56, 0.5, 0.6, 0, 0.14, STEEL),
		F(C(0.5, 0.26, 0.09, BLUE_D)),
		R(0.5, 0.72, 0.5, 0.09, 0, 0.2, GOLD),
		F(R(0.5, 0.48, 0.04, 0.3, 0, 0.5, W)),
	},
	Charm = {
		R(0.36, 0.28, 0.07, 0.28, -35, 0.5, GOLD),
		R(0.64, 0.28, 0.07, 0.28, 35, 0.5, GOLD),
		C(0.5, 0.62, 0.25, PURPLE),
		F(C(0.5, 0.62, 0.13, Color3.fromRGB(214, 180, 255))),
		F(C(0.43, 0.55, 0.06, W)),
	},
	Potion = {
		R(0.5, 0.3, 0.17, 0.26, 0, 0.15, W),
		R(0.5, 0.15, 0.22, 0.1, 0, 0.3, BROWN),
		C(0.5, 0.63, 0.27, W),
		F(C(0.5, 0.67, 0.21, RED)),
		F(R(0.5, 0.56, 0.4, 0.08, 0, 0.5, W)),
		F(C(0.41, 0.6, 0.05, Color3.fromRGB(255, 190, 190))),
	},
	Sword = sword(),
	Shield = {
		R(0.5, 0.6, 0.42, 0.42, 45, 0.12, BLUE),
		R(0.5, 0.42, 0.6, 0.46, 0, 0.14, BLUE),
		F(R(0.5, 0.52, 0.36, 0.36, 45, 0.12, BLUE_D)),
		F(R(0.5, 0.4, 0.44, 0.32, 0, 0.12, BLUE_D)),
		F(C(0.5, 0.48, 0.09, GOLD)),
	},
	Heart = heart(RED),
	Mana = drop(0.5, 0.5, 0.9, BLUE),
	Star = star(0.5, 0.5, 0.86, GOLD),
	Waste = {
		R(0.5, 0.73, 0.68, 0.2, 0, 0.5, BROWN),
		R(0.5, 0.57, 0.52, 0.19, 0, 0.5, BROWN),
		R(0.5, 0.42, 0.34, 0.17, 0, 0.5, BROWN),
		R(0.54, 0.3, 0.12, 0.12, 30, 0.5, BROWN),
		F(C(0.42, 0.57, 0.045, W)),
		F(C(0.58, 0.57, 0.045, W)),
		F(C(0.42, 0.575, 0.02, INK)),
		F(C(0.58, 0.575, 0.02, INK)),
	},
	Wheat = {
		R(0.5, 0.62, 0.06, 0.66, 0, 0.5, GOLD_D),
		R(0.41, 0.34, 0.14, 0.24, -30, 0.5, GOLD),
		R(0.59, 0.34, 0.14, 0.24, 30, 0.5, GOLD),
		R(0.41, 0.52, 0.14, 0.24, -30, 0.5, GOLD),
		R(0.59, 0.52, 0.14, 0.24, 30, 0.5, GOLD),
		R(0.5, 0.18, 0.13, 0.22, 0, 0.5, GOLD),
	},
	Training = {
		C(0.5, 0.5, 0.38, W),
		F(C(0.5, 0.5, 0.29, RED)),
		F(C(0.5, 0.5, 0.2, W)),
		F(C(0.5, 0.5, 0.11, RED)),
	},
	Gym = {
		R(0.5, 0.5, 0.62, 0.1, 0, 0.5, STEEL),
		R(0.26, 0.5, 0.14, 0.52, 0, 0.3, BLUE_D),
		R(0.74, 0.5, 0.14, 0.52, 0, 0.3, BLUE_D),
		R(0.14, 0.5, 0.09, 0.32, 0, 0.3, BLUE_D),
		R(0.86, 0.5, 0.09, 0.32, 0, 0.3, BLUE_D),
	},
	Dojo = {
		R(0.31, 0.62, 0.09, 0.56, 0, 0.2, RED),
		R(0.69, 0.62, 0.09, 0.56, 0, 0.2, RED),
		R(0.5, 0.38, 0.66, 0.08, 0, 0.1, RED),
		R(0.5, 0.23, 0.86, 0.11, 0, 0.4, RED),
		F(R(0.5, 0.21, 0.78, 0.03, 0, 0.5, INK)),
	},
	Meditation = {
		R(0.33, 0.58, 0.2, 0.4, -40, 0.5, PINK),
		R(0.67, 0.58, 0.2, 0.4, 40, 0.5, PINK),
		R(0.5, 0.5, 0.22, 0.48, 0, 0.5, Color3.fromRGB(255, 196, 212)),
		R(0.5, 0.77, 0.7, 0.12, 0, 0.5, GREEN),
	},
	Lock = {
		R(0.33, 0.37, 0.1, 0.3, 0, 0.5, STEEL),
		R(0.67, 0.37, 0.1, 0.3, 0, 0.5, STEEL),
		R(0.5, 0.25, 0.44, 0.12, 0, 0.5, STEEL),
		R(0.5, 0.64, 0.6, 0.42, 0, 0.16, GOLD),
		F(C(0.5, 0.6, 0.06, INK)),
		F(R(0.5, 0.68, 0.045, 0.12, 0, 0.5, INK)),
	},
	Check = {
		R(0.31, 0.61, 0.2, 0.34, -45, 0.5, W),
		R(0.6, 0.5, 0.2, 0.62, 42, 0.5, W),
	},
	Arrow = join(R(0.42, 0.5, 0.52, 0.17, 0, 0.5, W), chevron(0.55, 0.5, 0.56, 0, W)),
	Pin = {
		R(0.5, 0.6, 0.27, 0.27, 45, 0.08, RED),
		C(0.5, 0.4, 0.26, RED),
		F(C(0.5, 0.4, 0.1, W)),
	},
	Sell = {
		C(0.5, 0.62, 0.3, GOLD),
		R(0.5, 0.29, 0.26, 0.16, 0, 0.35, GOLD),
		R(0.5, 0.37, 0.34, 0.07, 0, 0.5, BROWN),
		T("$", 0.5, 0.63, 0.36, BROWN),
	},
	Language = {
		C(0.5, 0.5, 0.38, BLUE),
		F(R(0.5, 0.5, 0.74, 0.05, 0, 0.5, BLUE_L)),
		F(R(0.5, 0.33, 0.6, 0.04, 0, 0.5, BLUE_L)),
		F(R(0.5, 0.67, 0.6, 0.04, 0, 0.5, BLUE_L)),
		F(R(0.5, 0.5, 0.05, 0.74, 0, 0.5, BLUE_L)),
		F(R(0.37, 0.5, 0.05, 0.66, 8, 0.5, BLUE_L)),
		F(R(0.63, 0.5, 0.05, 0.66, -8, 0.5, BLUE_L)),
	},
	STR = sword(),
	VIT = heart(RED),
	END = {
		R(0.58, 0.3, 0.16, 0.4, 25, 0.05, GOLD),
		R(0.5, 0.5, 0.42, 0.13, -12, 0.1, GOLD),
		R(0.43, 0.7, 0.16, 0.4, 25, 0.05, GOLD),
	},
	INT = {
		C(0.5, 0.42, 0.28, GOLD_L),
		R(0.5, 0.76, 0.26, 0.18, 0, 0.25, STEEL),
		F(R(0.5, 0.72, 0.26, 0.04, 0, 0.5, INK)),
		F(C(0.41, 0.34, 0.07, W)),
	},
	LUK = {
		R(0.66, 0.77, 0.07, 0.28, -30, 0.5, GREEN_D),
		C(0.37, 0.37, 0.15, GREEN),
		C(0.63, 0.37, 0.15, GREEN),
		C(0.37, 0.61, 0.15, GREEN),
		C(0.63, 0.61, 0.15, GREEN),
		F(C(0.5, 0.49, 0.06, GREEN_D)),
	},
	CHA = {
		R(0.23, 0.44, 0.17, 0.17, 45, 0.1, GOLD),
		R(0.5, 0.36, 0.2, 0.2, 45, 0.1, GOLD),
		R(0.77, 0.44, 0.17, 0.17, 45, 0.1, GOLD),
		R(0.5, 0.64, 0.66, 0.26, 0, 0.12, GOLD),
		F(C(0.5, 0.64, 0.05, RED)),
		F(C(0.3, 0.64, 0.04, BLUE)),
		F(C(0.7, 0.64, 0.04, BLUE)),
	},
	Left = chevron(0.5, 0.5, 0.7, 180, W, 0.2),
	Right = chevron(0.5, 0.5, 0.7, 0, W, 0.2),
	Up = chevron(0.5, 0.5, 0.7, 270, W, 0.2),
	Down = chevron(0.5, 0.5, 0.7, 90, W, 0.2),
	Flee = join(R(0.34, 0.5, 0.36, 0.66, 0, 0.08, BROWN_L), {
		F(C(0.44, 0.52, 0.035, INK)),
		R(0.6, 0.5, 0.36, 0.14, 0, 0.5, W),
	}, chevron(0.7, 0.5, 0.36, 0, W, 0.14)),
	Clock = {
		C(0.5, 0.5, 0.38, W),
		F(R(0.5, 0.39, 0.06, 0.24, 0, 0.5, INK)),
		F(R(0.58, 0.54, 0.06, 0.2, 120, 0.5, INK)),
		F(C(0.5, 0.5, 0.05, RED)),
	},
	Scale = {
		R(0.5, 0.82, 0.24, 0.1, 0, 0.3, Color3.fromRGB(255, 176, 150)),
		C(0.5, 0.52, 0.32, Color3.fromRGB(255, 206, 182)),
		F(R(0.5, 0.56, 0.04, 0.52, 0, 0.5, Color3.fromRGB(232, 150, 130))),
		F(R(0.36, 0.58, 0.04, 0.46, -28, 0.5, Color3.fromRGB(232, 150, 130))),
		F(R(0.64, 0.58, 0.04, 0.46, 28, 0.5, Color3.fromRGB(232, 150, 130))),
	},
	Info = {
		C(0.5, 0.5, 0.38, BLUE),
		F(C(0.5, 0.3, 0.06, W)),
		F(R(0.5, 0.58, 0.1, 0.3, 0, 0.4, W)),
	},
	Skip = join(chevron(0.36, 0.5, 0.56, 0, W, 0.17), chevron(0.62, 0.5, 0.56, 0, W, 0.17)),
	Play = join(C(0.5, 0.5, 0.38, GREEN), chevron(0.48, 0.5, 0.46, 0, W, 0.14)),
	Knife = {
		R(0.6, 0.4, 0.2, 0.56, 40, 0.45, STEEL),
		F(R(0.64, 0.36, 0.05, 0.4, 40, 0.5, W)),
		R(0.31, 0.74, 0.13, 0.32, 40, 0.35, BROWN),
	},
	Bubbles = {
		C(0.38, 0.6, 0.23, BLUE_L),
		C(0.68, 0.34, 0.15, BLUE_L),
		C(0.72, 0.72, 0.1, BLUE_L),
		F(C(0.31, 0.53, 0.06, W)),
		F(C(0.64, 0.3, 0.04, W)),
	},
	Trophy = {
		R(0.24, 0.36, 0.14, 0.24, 0, 0.5, GOLD),
		R(0.76, 0.36, 0.14, 0.24, 0, 0.5, GOLD),
		R(0.5, 0.36, 0.52, 0.44, 0, 0.35, GOLD),
		R(0.5, 0.65, 0.11, 0.2, 0, 0.2, GOLD_D),
		R(0.5, 0.8, 0.42, 0.11, 0, 0.3, BROWN),
		F(R(0.42, 0.32, 0.06, 0.2, 0, 0.5, GOLD_L)),
	},
	Book = {
		R(0.5, 0.5, 0.62, 0.72, 0, 0.08, BLUE),
		F(R(0.56, 0.5, 0.44, 0.6, 0, 0.06, W)),
		F(R(0.56, 0.36, 0.28, 0.05, 0, 0.5, BLUE_L)),
		F(R(0.56, 0.46, 0.28, 0.05, 0, 0.5, BLUE_L)),
	},
	Gift = {
		R(0.4, 0.25, 0.22, 0.15, -30, 0.5, GOLD),
		R(0.6, 0.25, 0.22, 0.15, 30, 0.5, GOLD),
		R(0.5, 0.65, 0.64, 0.44, 0, 0.08, RED),
		R(0.5, 0.4, 0.76, 0.17, 0, 0.12, RED),
		F(R(0.5, 0.58, 0.13, 0.6, 0, 0, GOLD)),
	},
	Skill = sparkle(GOLD),
	Wrench = {
		R(0.43, 0.6, 0.14, 0.58, 45, 0.5, STEEL),
		C(0.68, 0.32, 0.17, STEEL),
		F(R(0.74, 0.26, 0.12, 0.16, 45, 0.2, BLUE_D)),
	},
	Teleport = {
		R(0.5, 0.66, 0.78, 0.3, 0, 0.5, PURPLE),
		F(R(0.5, 0.66, 0.56, 0.17, 0, 0.5, Color3.fromRGB(110, 60, 190))),
		R(0.36, 0.3, 0.07, 0.2, 0, 0.5, W),
		R(0.36, 0.3, 0.2, 0.07, 0, 0.5, W),
		R(0.64, 0.2, 0.06, 0.16, 0, 0.5, W),
		R(0.64, 0.2, 0.16, 0.06, 0, 0.5, W),
	},
	Robux = {
		R(0.5, 0.5, 0.64, 0.64, 0, 0.22, GREEN),
		F(R(0.5, 0.5, 0.42, 0.42, 0, 0.16, Color3.fromRGB(40, 140, 80))),
		F(R(0.5, 0.5, 0.2, 0.2, 0, 0.08, W)),
	},
	Hand = {
		R(0.44, 0.33, 0.16, 0.42, 0, 0.5, SKIN),
		R(0.54, 0.66, 0.46, 0.4, 0, 0.35, SKIN),
		R(0.3, 0.62, 0.13, 0.28, -35, 0.5, SKIN),
		F(R(0.6, 0.52, 0.03, 0.12, 0, 0.5, Color3.fromRGB(230, 170, 140))),
	},
	Water = join(drop(0.5, 0.47, 0.86, BLUE), { F(R(0.5, 0.86, 0.6, 0.05, 0, 0.5, BLUE_L)) }),
	Sound = {
		R(0.3, 0.5, 0.18, 0.28, 0, 0.15, W),
		R(0.42, 0.5, 0.3, 0.3, 45, 0.1, W),
		R(0.7, 0.5, 0.08, 0.3, 0, 0.5, W),
		R(0.83, 0.5, 0.08, 0.48, 0, 0.5, W),
	},
	Home = {
		R(0.5, 0.42, 0.5, 0.5, 45, 0.08, RED),
		R(0.5, 0.65, 0.54, 0.42, 0, 0.06, W),
		R(0.5, 0.74, 0.16, 0.24, 0, 0.15, BROWN_L),
	},
	Eye = {
		R(0.5, 0.5, 0.8, 0.46, 0, 0.5, W),
		F(C(0.5, 0.5, 0.17, BLUE)),
		F(C(0.5, 0.5, 0.08, INK)),
		F(C(0.46, 0.46, 0.03, W)),
	},
	Hourglass = {
		R(0.5, 0.35, 0.32, 0.32, 45, 0.15, BLUE_L),
		R(0.5, 0.65, 0.32, 0.32, 45, 0.15, BLUE_L),
		F(R(0.5, 0.7, 0.2, 0.2, 45, 0.1, GOLD)),
		R(0.5, 0.16, 0.6, 0.09, 0, 0.4, BROWN),
		R(0.5, 0.84, 0.6, 0.09, 0, 0.4, BROWN),
	},
	Sparkle = sparkle(Color3.fromRGB(214, 190, 255)),
	-- Riêng cho vật phẩm
	Shoe = {
		R(0.36, 0.48, 0.32, 0.32, 0, 0.3, BLUE),
		R(0.5, 0.62, 0.72, 0.26, 0, 0.45, BLUE),
		R(0.5, 0.76, 0.76, 0.09, 0, 0.5, W),
		F(R(0.34, 0.46, 0.18, 0.04, 0, 0.5, W)),
		F(R(0.36, 0.54, 0.18, 0.04, 0, 0.5, W)),
	},
}
IconShapes.Shapes = SHAPES

function IconShapes.has(name)
	return SHAPES[name] ~= nil
end

local function makeFrame(shape, outline, zIndex)
	local grow = if outline then OUTLINE * 2 else 0
	local w = shape.W + grow
	local h = shape.H + grow
	local frame
	if shape.Text then
		frame = Instance.new("TextLabel")
		frame.BackgroundTransparency = 1
		frame.Text = shape.Text
		frame.TextScaled = true
		frame.Font = Enum.Font.GothamBlack
		frame.TextColor3 = shape.Color
	else
		frame = Instance.new("Frame")
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = if outline then IconShapes.Outline else shape.Color
		if shape.Rad > 0 then
			local minSide = math.min(shape.W, shape.H)
			local radius = shape.Rad * minSide + (if outline then OUTLINE else 0)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(math.clamp(radius / math.min(w, h), 0, 0.5), 0)
			corner.Parent = frame
		end
	end
	frame.Name = if outline then "O" elseif shape.Flat then "D" else "S"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(shape.X, shape.Y)
	frame.Size = UDim2.fromScale(w, h)
	frame.Rotation = shape.Rot
	frame.ZIndex = zIndex
	return frame
end

-- Độ trong suốt chung (nhãn gốc đặt TextTransparency / ImageTransparency để làm mờ biểu tượng)
local function applyTransparency(holder, value)
	for _, child in holder:GetChildren() do
		if child:IsA("TextLabel") then
			child.TextTransparency = value
		elseif child:IsA("Frame") then
			child.BackgroundTransparency = value
		end
	end
end

-- Vẽ biểu tượng vào trong label (TextLabel / ImageLabel / Frame). Trả về khung chứa các hình.
function IconShapes.draw(label, name)
	local old = label:FindFirstChild("IconShapes")
	if old then
		old:Destroy()
	end
	local shapes = SHAPES[name] or SHAPES.Info
	local holder = Instance.new("Frame")
	holder.Name = "IconShapes"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.ZIndex = label.ZIndex
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = holder
	for _, shape in shapes do
		if not shape.Flat then
			makeFrame(shape, true, label.ZIndex).Parent = holder
		end
	end
	for _, shape in shapes do
		makeFrame(shape, false, label.ZIndex + (if shape.Flat then 2 else 1)).Parent = holder
	end
	holder.Parent = label
	-- Giữ ZIndex / độ mờ theo nhãn gốc (chỉ nối sự kiện một lần cho mỗi nhãn)
	if not label:GetAttribute("IconShapesBound") then
		label:SetAttribute("IconShapesBound", true)
		label:GetPropertyChangedSignal("ZIndex"):Connect(function()
			local current = label:FindFirstChild("IconShapes")
			if current then
				current.ZIndex = label.ZIndex
				for _, child in current:GetChildren() do
					if child:IsA("GuiObject") then
						child.ZIndex = label.ZIndex
							+ (if child.Name == "O" then 0 elseif child.Name == "S" then 1 else 2)
					end
				end
			end
		end)
		local transparencyProp = if label:IsA("TextLabel") or label:IsA("TextButton")
			then "TextTransparency"
			elseif label:IsA("ImageLabel") or label:IsA("ImageButton") then "ImageTransparency"
			else nil
		if transparencyProp then
			label:GetPropertyChangedSignal(transparencyProp):Connect(function()
				local current = label:FindFirstChild("IconShapes")
				if current then
					applyTransparency(current, label[transparencyProp])
				end
			end)
		end
	end
	return holder
end

return IconShapes
