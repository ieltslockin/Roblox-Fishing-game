-- Màu sắc, phông chữ, kích thước & âm thanh giao diện.
-- Phong cách: game câu cá vui tươi kiểu chibi — nền xanh biển SÁNG, dải tiêu đề gỗ ấm, điểm nhấn vàng,
-- viền xanh đậm (không đen tuyền), chữ trắng to có viền. Mọi cửa sổ / nút dùng chung bảng màu này.

return {
	-- Nền cửa sổ & thẻ (xanh biển tươi, đậm dần từ thẻ -> cửa sổ -> ô lõm)
	Panel = Color3.fromRGB(30, 92, 164),
	PanelLight = Color3.fromRGB(46, 120, 196),
	PanelDark = Color3.fromRGB(18, 58, 112),
	-- Dải tiêu đề cửa sổ: gỗ ấm
	Header = Color3.fromRGB(214, 136, 58),
	HeaderDark = Color3.fromRGB(160, 92, 40),
	Stroke = Color3.fromRGB(150, 205, 255),
	Outline = Color3.fromRGB(16, 40, 76),
	Shadow = Color3.fromRGB(8, 24, 52),
	Highlight = Color3.fromRGB(255, 255, 255),
	Button = Color3.fromRGB(50, 150, 236),
	ButtonDisabled = Color3.fromRGB(112, 132, 158),
	Accent = Color3.fromRGB(255, 200, 56),
	Dark = Color3.fromRGB(30, 30, 40),
	Text = Color3.fromRGB(255, 255, 255),
	SubText = Color3.fromRGB(206, 230, 255),
	Good = Color3.fromRGB(72, 196, 92),
	Bad = Color3.fromRGB(238, 80, 80),
	Warn = Color3.fromRGB(255, 160, 40),
	HP = Color3.fromRGB(240, 74, 86),
	XP = Color3.fromRGB(120, 210, 255),
	Mana = Color3.fromRGB(90, 150, 255),
	Coin = Color3.fromRGB(255, 208, 64),
	Pearl = Color3.fromRGB(214, 186, 255),
	Robux = Color3.fromRGB(0, 176, 111),
	Tension = Color3.fromRGB(240, 84, 60),
	Progress = Color3.fromRGB(96, 214, 120),
	Water = Color3.fromRGB(140, 222, 255),
	Wood = Color3.fromRGB(196, 128, 64),
	Sand = Color3.fromRGB(255, 230, 170),

	Font = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,
	FontBlack = Enum.Font.GothamBlack,

	-- Kích thước chuẩn (giao diện to, dễ bấm trên điện thoại)
	Radius = 20,
	ButtonRadius = 14,
	OutlineThickness = 3,
	ShadowDepth = 4, -- độ dày "chân" nổi dưới nút / thẻ (kiểu 3D hoạt hình)
	TitleSize = 30,
	BodySize = 20,
	SmallSize = 16,
	MenuButtonSize = 78,

	-- Màu nút cột phải (theo chức năng)
	MenuColors = {
		Character = Color3.fromRGB(34, 182, 186),
		Bag = Color3.fromRGB(214, 140, 70),
		Items = Color3.fromRGB(146, 108, 232),
		Craft = Color3.fromRGB(236, 128, 52),
		Shop = Color3.fromRGB(246, 180, 36),
		Quest = Color3.fromRGB(70, 190, 100),
		Map = Color3.fromRGB(64, 150, 236),
	},

	NotifyColors = {
		Info = Color3.fromRGB(52, 102, 162),
		Success = Color3.fromRGB(46, 146, 86),
		Error = Color3.fromRGB(184, 58, 58),
		LevelUp = Color3.fromRGB(220, 160, 30),
		Rare = Color3.fromRGB(150, 80, 220),
		Quest = Color3.fromRGB(36, 136, 166),
		Coins = Color3.fromRGB(190, 140, 30),
	},

	-- Âm thanh giao diện: dán rbxassetid (số) vào đây. Để trống "" = im lặng.
	Sounds = {
		Click = "",
		Open = "",
		Close = "",
		Pop = "",
		Coin = "",
		Success = "",
		Error = "",
		Tab = "",
		LevelUp = "",
	},
}
