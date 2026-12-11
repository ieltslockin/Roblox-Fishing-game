-- Icons: bộ biểu tượng 2D của giao diện.
--
-- Toàn bộ biểu tượng nằm trong MỘT ảnh atlas: ui-assets/icons_atlas.png (8 cột x 8 hàng, mỗi ô 128 px).
-- Chỉ cần tải 1 ảnh này lên Roblox rồi dán ID vào Icons.AtlasId (xem docs/UI_ICONS.md).
-- Khi AtlasId = 0 (chưa tải lên, ví dụ đang thử trong Studio) thì vẽ biểu tượng bằng Frame (UI/IconShapes):
-- hình khối trắng / màu tươi có viền đậm, cùng phong cách với atlas — không dùng emoji nữa.
--
-- Dùng:
--   Icons.make("Fish", { Size = UDim2.fromOffset(48, 48), Parent = frame })   -> ImageLabel (hoặc TextLabel emoji)
--   Icons.badge("Coin", { Size = UDim2.fromOffset(64, 64), Parent = frame })  -> vòng tròn màu + biểu tượng ở giữa
--   Icons.apply(imageOrTextLabel, "Fish")                                    -> đổi biểu tượng của một nhãn có sẵn
--   Icons.color("Coin")                                                      -> màu nền gợi ý của biểu tượng
--
-- THỨ TỰ trong Icons.Names = thứ tự ô trong atlas (trái -> phải, trên -> dưới). Thêm biểu tượng mới thì thêm
-- vào CUỐI danh sách rồi tạo lại atlas (ui-assets/generate_icons.py).

local IconShapes = require(script.Parent.IconShapes)

local Icons = {}

Icons.AtlasId = 0 -- rbxassetid của ui-assets/icons_atlas.png sau khi tải lên Roblox
Icons.CellSize = 128
Icons.Columns = 8

Icons.Names = {
	-- Hàng 1: nút chính
	"Fish",
	"Bag",
	"Character",
	"Shop",
	"Quest",
	"Craft",
	"Map",
	"Settings",
	-- Hàng 2: tiện ích, tiền tệ, đồ câu
	"Close",
	"Plus",
	"Coin",
	"Pearl",
	"Bait",
	"GroundBait",
	"Rod",
	"Hook",
	-- Hàng 3: trang bị, chiến đấu
	"Armor",
	"Charm",
	"Potion",
	"Sword",
	"Shield",
	"Heart",
	"Mana",
	"Star",
	-- Hàng 4: nguyên liệu, rèn luyện, trạng thái
	"Waste",
	"Wheat",
	"Training",
	"Gym",
	"Dojo",
	"Meditation",
	"Lock",
	"Check",
	-- Hàng 5: chỉ đường, chỉ số
	"Arrow",
	"Pin",
	"Sell",
	"Language",
	"STR",
	"VIT",
	"END",
	"INT",
	-- Hàng 6
	"LUK",
	"CHA",
	"Left",
	"Right",
	"Flee",
	"Clock",
	"Scale",
	"Info",
	-- Hàng 7
	"Skip",
	"Play",
	"Knife",
	"Bubbles",
	"Trophy",
	"Book",
	"Gift",
	"Skill",
	-- Hàng 8
	"Wrench",
	"Teleport",
	"Robux",
	"Hand",
	"Water",
	"Sound",
	"Home",
	"Eye",
	-- Hàng 9 (ô 65+ nằm ngoài atlas 8x8 -> luôn dùng emoji cho tới khi mở rộng atlas)
	"Hourglass",
	"Sparkle",
	"Up",
	"Down",
}

-- Emoji cũ (chỉ còn dùng khi một tên không có hình vẽ trong IconShapes)
Icons.Emoji = {
	Fish = "🐟",
	Bag = "🎒",
	Character = "👤",
	Shop = "🏪",
	Quest = "📜",
	Craft = "🔨",
	Map = "🗺",
	Settings = "⚙",
	Close = "✕",
	Plus = "＋",
	Coin = "🪙",
	Pearl = "💎",
	Bait = "🪱",
	GroundBait = "🥣",
	Rod = "🎣",
	Hook = "🪝",
	Armor = "🦺",
	Charm = "🧿",
	Potion = "🧪",
	Sword = "⚔",
	Shield = "🛡",
	Heart = "❤",
	Mana = "💧",
	Star = "⭐",
	Waste = "💩",
	Wheat = "🌾",
	Training = "🏋",
	Gym = "🏋",
	Dojo = "🥋",
	Meditation = "🧘",
	Lock = "🔒",
	Check = "✔",
	Arrow = "➜",
	Pin = "📍",
	Sell = "💰",
	Language = "🌐",
	STR = "⚔",
	VIT = "❤",
	END = "💪",
	INT = "🔮",
	LUK = "🍀",
	CHA = "✨",
	Left = "◀",
	Right = "▶",
	Flee = "🏃",
	Clock = "⏱",
	Scale = "🐚",
	Info = "ℹ",
	Skip = "⏭",
	Play = "▶",
	Knife = "🔪",
	Bubbles = "💦",
	Trophy = "🏆",
	Book = "📖",
	Gift = "🎁",
	Skill = "✨",
	Wrench = "🔧",
	Teleport = "🌀",
	Robux = "💵",
	Hand = "👆",
	Water = "🌊",
	Sound = "🔊",
	Home = "🏠",
	Eye = "👁",
	Hourglass = "⏳",
	Sparkle = "✨",
	Up = "⬆",
	Down = "⬇",
}

-- Màu nền gợi ý cho huy hiệu tròn (nhóm theo chức năng để dễ nhận ra)
local GROUP_COLORS = {
	Blue = Color3.fromRGB(45, 120, 200),
	Gold = Color3.fromRGB(235, 170, 40),
	Green = Color3.fromRGB(60, 170, 95),
	Red = Color3.fromRGB(210, 70, 70),
	Purple = Color3.fromRGB(140, 90, 210),
	Brown = Color3.fromRGB(150, 105, 60),
	Teal = Color3.fromRGB(35, 160, 170),
	Gray = Color3.fromRGB(95, 105, 120),
}

local ICON_GROUP = {
	Fish = "Blue",
	Rod = "Blue",
	Hook = "Blue",
	Bait = "Brown",
	GroundBait = "Brown",
	Bubbles = "Teal",
	Bag = "Brown",
	Character = "Teal",
	Shop = "Gold",
	Coin = "Gold",
	Sell = "Gold",
	Pearl = "Purple",
	Quest = "Green",
	Gift = "Green",
	Trophy = "Gold",
	Craft = "Brown",
	Knife = "Gray",
	Wrench = "Gray",
	Waste = "Brown",
	Wheat = "Gold",
	Map = "Teal",
	Pin = "Red",
	Teleport = "Purple",
	Arrow = "Green",
	Settings = "Gray",
	Language = "Teal",
	Close = "Red",
	Plus = "Green",
	Check = "Green",
	Lock = "Gray",
	Armor = "Gray",
	Charm = "Purple",
	Potion = "Red",
	Heart = "Red",
	Mana = "Blue",
	Star = "Gold",
	Sword = "Red",
	Shield = "Gray",
	Skill = "Purple",
	Left = "Blue",
	Right = "Blue",
	Flee = "Gray",
	Training = "Green",
	Gym = "Red",
	Dojo = "Brown",
	Meditation = "Purple",
	STR = "Red",
	VIT = "Red",
	END = "Green",
	INT = "Purple",
	LUK = "Green",
	CHA = "Gold",
	Clock = "Gray",
	Scale = "Teal",
	Info = "Blue",
	Skip = "Gray",
	Play = "Green",
	Book = "Brown",
	Robux = "Green",
	Hand = "Teal",
	Water = "Blue",
	Sound = "Gray",
	Home = "Brown",
	Eye = "Teal",
	Hourglass = "Gold",
	Sparkle = "Purple",
	Up = "Green",
	Down = "Red",
}

Icons.Index = {}
for index, name in Icons.Names do
	Icons.Index[name] = index
end

function Icons.color(name)
	return GROUP_COLORS[ICON_GROUP[name] or "Gray"]
end

function Icons.hasAtlas()
	return Icons.AtlasId ~= 0
end

-- Biểu tượng có ô trong atlas (atlas chỉ có 64 ô)
function Icons.inAtlas(name)
	local index = Icons.Index[name]
	return Icons.hasAtlas() and index ~= nil and index <= Icons.Columns * Icons.Columns
end

-- Vị trí ô của biểu tượng trong atlas
function Icons.rect(name)
	local index = Icons.Index[name]
	if not index then
		return nil
	end
	local column = (index - 1) % Icons.Columns
	local row = (index - 1) // Icons.Columns
	return Vector2.new(column * Icons.CellSize, row * Icons.CellSize),
		Vector2.new(Icons.CellSize, Icons.CellSize)
end

local function setProps(instance, props)
	for key, value in props do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	if props.Parent then
		instance.Parent = props.Parent
	end
end

-- Đổi biểu tượng của một nhãn đã tạo bằng Icons.make
function Icons.apply(label, name)
	local fallback = label:FindFirstChild("EmojiFallback")
	if fallback then
		fallback:Destroy()
	end
	if label:IsA("ImageLabel") or label:IsA("ImageButton") then
		if Icons.inAtlas(name) then
			local offset, size = Icons.rect(name)
			label.Image = "rbxassetid://" .. Icons.AtlasId
			label.ImageRectOffset = offset or Vector2.zero
			label.ImageRectSize = size or Vector2.zero
			local shapes = label:FindFirstChild("IconShapes")
			if shapes then
				shapes:Destroy()
			end
		else
			-- Nhãn ảnh nhưng biểu tượng không có trong atlas: ẩn ảnh, vẽ bằng Frame
			label.Image = ""
			IconShapes.draw(label, name)
		end
	elseif label:IsA("TextLabel") or label:IsA("TextButton") then
		if IconShapes.has(name) or not Icons.Emoji[name] then
			label.Text = ""
			IconShapes.draw(label, name)
		else
			label.Text = Icons.Emoji[name]
		end
	end
	label:SetAttribute("Icon", name)
end

-- Biểu tượng: ImageLabel cắt từ atlas, hoặc nhãn trong suốt chứa hình vẽ bằng Frame khi chưa có atlas.
-- (Vẫn là TextLabel như trước để code cũ đặt TextTransparency / kiểm IsA("TextLabel") không lỗi.)
function Icons.make(name, props)
	props = props or {}
	local label
	if Icons.inAtlas(name) then
		label = Instance.new("ImageLabel")
		label.BackgroundTransparency = 1
		label.ScaleType = Enum.ScaleType.Fit
	else
		label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = Color3.new(1, 1, 1)
	end
	label.Name = "Icon"
	label.Size = UDim2.fromOffset(40, 40)
	Icons.apply(label, name)
	setProps(label, props)
	return label
end

-- Huy hiệu tròn có màu nền + viền đậm + vệt sáng phía trên + biểu tượng ở giữa (nút lớn, ô vật phẩm)
function Icons.badge(name, props)
	props = props or {}
	local frame = Instance.new("Frame")
	frame.Name = "Badge"
	frame.Size = UDim2.fromOffset(56, 56)
	frame.BackgroundColor3 = props.Color or Icons.color(name)
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = IconShapes.Outline
	stroke.Transparency = 0.15
	stroke.Thickness = 2
	stroke.Parent = frame
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(240, 240, 240)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(205, 205, 205)),
	})
	gradient.Parent = frame
	-- Vệt sáng phía trên (kiểu kẹo bóng)
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.AnchorPoint = Vector2.new(0.5, 0)
	shine.Position = UDim2.fromScale(0.5, 0.08)
	shine.Size = UDim2.fromScale(0.62, 0.3)
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.82
	shine.BorderSizePixel = 0
	local shineCorner = Instance.new("UICorner")
	shineCorner.CornerRadius = UDim.new(0.5, 0)
	shineCorner.Parent = shine
	shine.Parent = frame
	local icon = Icons.make(name, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.7, 0.7),
		Parent = frame,
	})
	icon.Name = "Icon"
	local extra = table.clone(props)
	extra.Color = nil
	setProps(frame, extra)
	return frame
end

return Icons
