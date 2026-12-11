-- Màu sắc, phông chữ, kích thước & âm thanh giao diện (tông biển xanh + vàng, nét viền đậm kiểu game indie).

return {
	Panel = Color3.fromRGB(26, 42, 66),
	PanelLight = Color3.fromRGB(40, 62, 94),
	PanelDark = Color3.fromRGB(15, 25, 40),
	Header = Color3.fromRGB(36, 92, 150),
	Stroke = Color3.fromRGB(90, 140, 190),
	Outline = Color3.fromRGB(12, 18, 30),
	Button = Color3.fromRGB(52, 120, 196),
	ButtonDisabled = Color3.fromRGB(70, 76, 88),
	Accent = Color3.fromRGB(255, 196, 60),
	Dark = Color3.fromRGB(20, 20, 25),
	Text = Color3.fromRGB(245, 248, 252),
	SubText = Color3.fromRGB(170, 190, 212),
	Good = Color3.fromRGB(78, 196, 108),
	Bad = Color3.fromRGB(226, 76, 76),
	Warn = Color3.fromRGB(255, 160, 50),
	HP = Color3.fromRGB(230, 64, 76),
	XP = Color3.fromRGB(110, 190, 255),
	Mana = Color3.fromRGB(80, 140, 255),
	Coin = Color3.fromRGB(255, 205, 70),
	Pearl = Color3.fromRGB(200, 170, 255),
	Robux = Color3.fromRGB(0, 176, 111),
	Tension = Color3.fromRGB(235, 80, 60),
	Progress = Color3.fromRGB(80, 210, 130),
	Water = Color3.fromRGB(120, 210, 255),

	Font = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,
	FontBlack = Enum.Font.GothamBlack,

	-- Kích thước chuẩn (giao diện to, dễ bấm trên điện thoại)
	Radius = 18,
	ButtonRadius = 14,
	OutlineThickness = 3,
	TitleSize = 30,
	BodySize = 20,
	SmallSize = 16,
	MenuButtonSize = 78,

	-- Màu nút cột phải (theo chức năng)
	MenuColors = {
		Character = Color3.fromRGB(40, 160, 170),
		Bag = Color3.fromRGB(176, 120, 64),
		Items = Color3.fromRGB(120, 96, 200),
		Craft = Color3.fromRGB(196, 120, 50),
		Shop = Color3.fromRGB(230, 166, 40),
		Quest = Color3.fromRGB(64, 170, 96),
		Map = Color3.fromRGB(60, 132, 210),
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
