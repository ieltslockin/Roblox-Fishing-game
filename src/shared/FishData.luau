-- Danh sách loài cá theo độ hiếm (Tier 1 -> 10).
-- BasePrice: giá gốc (xu); giá thật = BasePrice * PriceMult của độ hiếm * hệ số cân nặng (Formulas.fishPrice)
-- MinWeight/MaxWeight: cân (≈ kg), bậc t nằm trong 10^(t-1)..10^t
-- Length: chiều dài mô hình 3D khi cá ngoi lên giao tranh
--
-- PHẦN HÌNH ẢNH (phiên đồ họa): bảng VISUALS ở cuối file thêm các trường dưới đây cho từng loài.
-- Server/Visuals/FishBuilder dựng mô hình cá giao tranh từ các trường này (không ảnh hưởng luật chơi):
--   Body     dáng thân: "Slim" (thon) | "Torpedo" (thoi) | "Deep" (thân cao) | "Bottom" (cá đáy, đầu bẹt)
--            | "Disc" (dẹt tròn) | "Needle" (mỏ kim) | "Carp" (chép) | "Round" (đầu to tròn) | "Sword" (mỏ kiếm)
--            | "Shark" | "Whale" | "Armored" (giáp xương) | "Ray" (đuối) | "Squid" (mực) | "Puffer" (nóc)
--            | "Serpent" (rắn biển / lươn) | "Dragon" (rồng)
--   Belly    màu bụng (Color3)          Accent  màu vây / hoa văn (Color3)
--   Pattern  hoa văn: "None" | "Stripe" (sọc dọc thân) | "Bands" (khoang ngang) | "Spots" (đốm) | "Patches" (mảng
--            kiểu koi) | "Scales" (vảy óng) | "Grooves" (rãnh bụng cá voi) | "Stars" (chấm sao phát sáng)
--   Tail     đuôi: "Fork" | "Round" | "Lunate" (lưỡi liềm) | "Fan" | "Veil" (đuôi lụa dài) | "Shark" | "Fluke"
--            (đuôi ngang cá voi) | "Flame" (đuôi lửa) | "Whip" (roi, cá đuối) | "Point" (nhọn, rắn biển) | "None"
--   Dorsal   vây lưng: "None" | "Fan" | "Spiky" (gai) | "Sail" (buồm) | "Shark" | "Long" (chạy dọc lưng) | "Flame"
--   Features bảng chi tiết: Whiskers = số cặp râu, Spikes = số gai, Fangs, Plates (giáp), Horns, Mane (bờm),
--            Beak (mỏ xương), Barnacles (hà bám), Hammer (đầu búa), LobeFins (vây tay), Finlets (vây phụ),
--            Gills (khe mang), Lure (đèn mồi), Legs (chân rồng), BigEyes, BigMouth
--   Glow     0..1 độ phát sáng (vây/hoa văn Neon, hạt sáng); độ hiếm >= 5 luôn phát sáng ít nhiều
--   EyeColor màu mắt (độ hiếm >= 5 thì mắt phát sáng)      Skin  tên Enum.Material của da (mặc định SmoothPlastic)

local Config = require(script.Parent.Config)

local FishData = {}

-- stylua: ignore start
local list = {
	-- Tier 1: Phổ Thông
	{
		Id = "Anchovy",
		Name = "Cá Cơm",
		NameEn = "Anchovy",
		Tier = 1,
		BasePrice = 6,
		MinWeight = 1,
		MaxWeight = 4,
		Color = Color3.fromRGB(170, 185, 200),
		Length = 2.5,
	},
	{
		Id = "Scad",
		Name = "Cá Nục",
		NameEn = "Scad",
		Tier = 1,
		BasePrice = 8,
		MinWeight = 2,
		MaxWeight = 8,
		Color = Color3.fromRGB(120, 150, 180),
		Length = 3,
	},
	{
		Id = "Goby",
		Name = "Cá Bống",
		NameEn = "Goby",
		Tier = 1,
		BasePrice = 7,
		MinWeight = 1,
		MaxWeight = 5,
		Color = Color3.fromRGB(150, 120, 90),
		Length = 2.5,
	},
	-- Tier 2: Khá
	{
		Id = "Mackerel",
		Name = "Cá Thu",
		NameEn = "Mackerel",
		Tier = 2,
		BasePrice = 10,
		MinWeight = 15,
		MaxWeight = 80,
		Color = Color3.fromRGB(80, 120, 160),
		Length = 4,
	},
	{
		Id = "Snapper",
		Name = "Cá Hồng",
		NameEn = "Red Snapper",
		Tier = 2,
		BasePrice = 11,
		MinWeight = 12,
		MaxWeight = 60,
		Color = Color3.fromRGB(220, 90, 90),
		Length = 4,
	},
	{
		Id = "Mullet",
		Name = "Cá Đối",
		NameEn = "Grey Mullet",
		Tier = 2,
		BasePrice = 9,
		MinWeight = 10,
		MaxWeight = 45,
		Color = Color3.fromRGB(160, 170, 170),
		Length = 3.5,
	},
	-- Tier 3: Hiếm
	{
		Id = "Grouper",
		Name = "Cá Mú",
		NameEn = "Grouper",
		Tier = 3,
		BasePrice = 12,
		MinWeight = 200,
		MaxWeight = 1000,
		Color = Color3.fromRGB(130, 100, 70),
		Length = 5,
	},
	{
		Id = "Pomfret",
		Name = "Cá Chim",
		NameEn = "Pomfret",
		Tier = 3,
		BasePrice = 12,
		MinWeight = 120,
		MaxWeight = 600,
		Color = Color3.fromRGB(200, 200, 215),
		Length = 4,
	},
	{
		Id = "Needlefish",
		Name = "Cá Nhái",
		NameEn = "Needlefish",
		Tier = 3,
		BasePrice = 11,
		MinWeight = 100,
		MaxWeight = 450,
		Color = Color3.fromRGB(90, 170, 150),
		Length = 5,
	},
	-- Tier 4: Tinh Anh
	{
		Id = "Tuna",
		Name = "Cá Ngừ Vây Vàng",
		NameEn = "Yellowfin Tuna",
		Tier = 4,
		BasePrice = 13,
		MinWeight = 3000,
		MaxWeight = 10000,
		Color = Color3.fromRGB(60, 80, 140),
		Length = 7,
	},
	{
		Id = "Stingray",
		Name = "Cá Đuối Gai",
		NameEn = "Spiny Stingray",
		Tier = 4,
		BasePrice = 13,
		MinWeight = 2000,
		MaxWeight = 8000,
		Color = Color3.fromRGB(100, 90, 80),
		Length = 7,
	},
	{
		Id = "Pufferfish",
		Name = "Cá Nóc Gai",
		NameEn = "Spiny Pufferfish",
		Tier = 4,
		BasePrice = 14,
		MinWeight = 1000,
		MaxWeight = 4000,
		Color = Color3.fromRGB(220, 200, 100),
		Length = 4,
	},
	-- Tier 5: Sử Thi
	{
		Id = "Swordfish",
		Name = "Cá Kiếm",
		NameEn = "Swordfish",
		Tier = 5,
		BasePrice = 14,
		MinWeight = 25000,
		MaxWeight = 80000,
		Color = Color3.fromRGB(70, 90, 130),
		Length = 9,
	},
	{
		Id = "Sailfish",
		Name = "Cá Cờ",
		NameEn = "Sailfish",
		Tier = 5,
		BasePrice = 14,
		MinWeight = 15000,
		MaxWeight = 60000,
		Color = Color3.fromRGB(50, 110, 200),
		Length = 9,
	},
	{
		Id = "Hammerhead",
		Name = "Cá Mập Đầu Búa",
		NameEn = "Hammerhead Shark",
		Tier = 5,
		BasePrice = 15,
		MinWeight = 30000,
		MaxWeight = 100000,
		Color = Color3.fromRGB(120, 130, 140),
		Length = 10,
	},
	-- Tier 6: Truyền Thuyết
	{
		Id = "GreatWhite",
		Name = "Cá Mập Trắng",
		NameEn = "Great White Shark",
		Tier = 6,
		BasePrice = 15,
		MinWeight = 300000,
		MaxWeight = 1e6,
		Color = Color3.fromRGB(150, 160, 170),
		Length = 12,
	},
	{
		Id = "GiantSquid",
		Name = "Mực Khổng Lồ",
		NameEn = "Giant Squid",
		Tier = 6,
		BasePrice = 16,
		MinWeight = 150000,
		MaxWeight = 600000,
		Color = Color3.fromRGB(200, 80, 90),
		Length = 12,
	},
	-- Tier 7: Thần Thoại
	{
		Id = "SeaSerpent",
		Name = "Hải Xà Khổng Lồ",
		NameEn = "Colossal Sea Serpent",
		Tier = 7,
		BasePrice = 16,
		MinWeight = 3e6,
		MaxWeight = 1e7,
		Color = Color3.fromRGB(40, 150, 90),
		Length = 14,
	},
	{
		Id = "MoonFish",
		Name = "Cá Mặt Trăng Ánh Bạc",
		NameEn = "Silver Moonfish",
		Tier = 7,
		BasePrice = 17,
		MinWeight = 1500000,
		MaxWeight = 7e6,
		Color = Color3.fromRGB(220, 225, 240),
		Length = 11,
	},
	-- Tier 8: Cổ Đại
	{
		Id = "Coelacanth",
		Name = "Cá Vây Tay Cổ Đại",
		NameEn = "Ancient Coelacanth",
		Tier = 8,
		BasePrice = 17,
		MinWeight = 1e7,
		MaxWeight = 4e7,
		Color = Color3.fromRGB(60, 70, 120),
		Length = 10,
	},
	{
		Id = "Megalodon",
		Name = "Cá Mập Răng Cưa Cổ Đại",
		NameEn = "Ancient Megalodon",
		Tier = 8,
		BasePrice = 18,
		MinWeight = 3e7,
		MaxWeight = 1e8,
		Color = Color3.fromRGB(80, 85, 95),
		Length = 16,
	},
	-- Tier 9: Thần Thánh
	{
		Id = "DragonCarp",
		Name = "Cá Chép Hóa Rồng",
		NameEn = "Dragon Carp",
		Tier = 9,
		BasePrice = 18,
		MinWeight = 1e8,
		MaxWeight = 5e8,
		Color = Color3.fromRGB(255, 120, 40),
		Length = 13,
	},
	{
		Id = "WhaleGod",
		Name = "Kình Ngư Thần",
		NameEn = "Divine Leviathan",
		Tier = 9,
		BasePrice = 19,
		MinWeight = 4e8,
		MaxWeight = 1e9,
		Color = Color3.fromRGB(70, 110, 170),
		Length = 18,
	},
	-- Tier 10: Vĩnh Hằng
	{
		Id = "SeaDragonKing",
		Name = "Long Vương Biển Cả",
		NameEn = "Dragon King of the Seas",
		Tier = 10,
		BasePrice = 20,
		MinWeight = 1e9,
		MaxWeight = 5e9,
		Color = Color3.fromRGB(30, 200, 200),
		Length = 20,
	},
	{
		Id = "StarWhale",
		Name = "Cá Voi Tinh Tú",
		NameEn = "Starwhale",
		Tier = 10,
		BasePrice = 20,
		MinWeight = 3e9,
		MaxWeight = 1e10,
		Color = Color3.fromRGB(120, 90, 220),
		Length = 22,
	},
}
-- stylua: ignore end

-- ===== Loài bổ sung (phiên đồ họa) — giá / cân nặng cùng tầm với loài cùng độ hiếm =====
-- stylua: ignore start
local EXTRA = {
	-- Tier 1
	{ Id = "AshBand", Name = "Cá Sọc Tro", NameEn = "Ash-Banded Fish", Tier = 1, BasePrice = 7, MinWeight = 1.5, MaxWeight = 6, Color = Color3.fromRGB(130, 135, 125), Length = 2.8 },
	-- Tier 2
	{ Id = "MudWhisker", Name = "Cá Râu Bùn", NameEn = "Mud Whiskerfish", Tier = 2, BasePrice = 10, MinWeight = 10, MaxWeight = 55, Color = Color3.fromRGB(48, 46, 52), Length = 4 },
	-- Tier 3
	{ Id = "FangKoi", Name = "Cá Chép Nanh Gấm", NameEn = "Fanged Brocade Koi", Tier = 3, BasePrice = 12, MinWeight = 150, MaxWeight = 800, Color = Color3.fromRGB(245, 240, 232), Length = 4.5 },
	-- Tier 4
	{ Id = "VeilGold", Name = "Cá Vàng Đuôi Lụa", NameEn = "Silk-Veil Goldfish", Tier = 4, BasePrice = 13, MinWeight = 1200, MaxWeight = 5000, Color = Color3.fromRGB(255, 150, 40), Length = 5 },
	-- Tier 5
	{ Id = "ThornShark", Name = "Cá Mập Gai Lam", NameEn = "Blue Thorn Shark", Tier = 5, BasePrice = 15, MinWeight = 20000, MaxWeight = 90000, Color = Color3.fromRGB(90, 120, 140), Length = 9.5 },
	-- Tier 6
	{ Id = "EmberCarp", Name = "Cá Chép Hỏa Vân", NameEn = "Ember Cloud Carp", Tier = 6, BasePrice = 16, MinWeight = 200000, MaxWeight = 750000, Color = Color3.fromRGB(230, 70, 30), Length = 12 },
	{ Id = "InkLantern", Name = "Cá Đèn Lồng Mực", NameEn = "Ink Lanternfish", Tier = 6, BasePrice = 15, MinWeight = 250000, MaxWeight = 900000, Color = Color3.fromRGB(30, 32, 40), Length = 12 },
	-- Tier 7
	{ Id = "CrimsonBlade", Name = "Kiếm Ngư Huyết Nguyệt", NameEn = "Blood Moon Blade", Tier = 7, BasePrice = 17, MinWeight = 2e6, MaxWeight = 9e6, Color = Color3.fromRGB(190, 30, 40), Length = 13 },
	-- Tier 8
	{ Id = "BoneBeak", Name = "Giáp Ngư Mỏ Xương", NameEn = "Bone-Beak Armorfish", Tier = 8, BasePrice = 18, MinWeight = 2e7, MaxWeight = 8e7, Color = Color3.fromRGB(110, 105, 90), Length = 15 },
	-- Tier 9
	{ Id = "StoneMaw", Name = "Thạch Quỷ Ngư", NameEn = "Stone Demon Fish", Tier = 9, BasePrice = 19, MinWeight = 2e8, MaxWeight = 8e8, Color = Color3.fromRGB(85, 85, 92), Length = 16 },
	-- Tier 10
	{ Id = "SilverPrimal", Name = "Ngân Giáp Hồng Hoang Ngư", NameEn = "Primeval Silver Armorfish", Tier = 10, BasePrice = 20, MinWeight = 2e9, MaxWeight = 8e9, Color = Color3.fromRGB(195, 200, 212), Length = 21 },
}
-- stylua: ignore end

-- Ghép loài bổ sung vào sau các loài cùng độ hiếm (giữ nguyên thứ tự các loài sẵn có)
do
	local merged, maxTier = {}, 0
	for _, source in { list, EXTRA } do
		for _, fish in source do
			maxTier = math.max(maxTier, fish.Tier)
		end
	end
	for tier = 1, maxTier do
		for _, source in { list, EXTRA } do
			for _, fish in source do
				if fish.Tier == tier then
					table.insert(merged, fish)
				end
			end
		end
	end
	list = merged
end

-- ===== Trường hình ảnh của từng loài (phiên đồ họa) =====
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local VISUALS = {
	-- Tier 1: Phổ Thông
	Anchovy = {
		Body = "Slim",
		Belly = rgb(230, 236, 242),
		Accent = rgb(110, 150, 195),
		Pattern = "Stripe",
		Tail = "Fork",
		Dorsal = "Fan",
		Features = {},
		Glow = 0,
		EyeColor = rgb(20, 20, 25),
	},
	Scad = {
		Body = "Torpedo",
		Belly = rgb(222, 228, 234),
		Accent = rgb(240, 200, 70),
		Pattern = "Stripe",
		Tail = "Fork",
		Dorsal = "Fan",
		Features = { Finlets = true },
		Glow = 0,
		EyeColor = rgb(20, 20, 25),
	},
	Goby = {
		Body = "Bottom",
		Belly = rgb(205, 185, 150),
		Accent = rgb(85, 65, 45),
		Pattern = "Spots",
		Tail = "Round",
		Dorsal = "Fan",
		Features = { BigEyes = true },
		Glow = 0,
		EyeColor = rgb(30, 25, 20),
	},
	AshBand = {
		Body = "Deep",
		Belly = rgb(212, 212, 198),
		Accent = rgb(58, 62, 58),
		Pattern = "Bands",
		Tail = "Fork",
		Dorsal = "Spiky",
		Features = { Spikes = 5 },
		Glow = 0,
		EyeColor = rgb(25, 20, 15),
	},
	-- Tier 2: Khá
	Mackerel = {
		Body = "Torpedo",
		Belly = rgb(226, 232, 238),
		Accent = rgb(30, 62, 92),
		Pattern = "Bands",
		Tail = "Fork",
		Dorsal = "Fan",
		Features = { Finlets = true },
		Glow = 0,
		EyeColor = rgb(20, 20, 25),
	},
	Snapper = {
		Body = "Deep",
		Belly = rgb(250, 192, 182),
		Accent = rgb(185, 45, 58),
		Pattern = "None",
		Tail = "Fork",
		Dorsal = "Spiky",
		Features = { Spikes = 6 },
		Glow = 0,
		EyeColor = rgb(200, 40, 40),
	},
	Mullet = {
		Body = "Slim",
		Belly = rgb(236, 236, 236),
		Accent = rgb(90, 100, 112),
		Pattern = "Stripe",
		Tail = "Fork",
		Dorsal = "Fan",
		Features = {},
		Glow = 0,
		EyeColor = rgb(20, 20, 25),
	},
	MudWhisker = {
		Body = "Bottom",
		Belly = rgb(118, 112, 108),
		Accent = rgb(28, 28, 33),
		Pattern = "None",
		Tail = "Round",
		Dorsal = "Long",
		Features = { Whiskers = 4 },
		Glow = 0,
		EyeColor = rgb(230, 220, 160),
	},
	-- Tier 3: Hiếm
	Grouper = {
		Body = "Deep",
		Belly = rgb(195, 172, 140),
		Accent = rgb(78, 58, 38),
		Pattern = "Spots",
		Tail = "Round",
		Dorsal = "Spiky",
		Features = { Spikes = 7, BigMouth = true },
		Glow = 0.05,
		EyeColor = rgb(40, 30, 20),
	},
	Pomfret = {
		Body = "Disc",
		Belly = rgb(242, 242, 250),
		Accent = rgb(160, 165, 192),
		Pattern = "Scales",
		Tail = "Lunate",
		Dorsal = "Long",
		Features = {},
		Glow = 0.05,
		EyeColor = rgb(25, 25, 35),
	},
	Needlefish = {
		Body = "Needle",
		Belly = rgb(220, 240, 235),
		Accent = rgb(40, 120, 110),
		Pattern = "Stripe",
		Tail = "Fork",
		Dorsal = "Fan",
		Features = {},
		Glow = 0.05,
		EyeColor = rgb(20, 30, 30),
	},
	FangKoi = {
		Body = "Carp",
		Belly = rgb(252, 248, 242),
		Accent = rgb(222, 58, 40),
		Pattern = "Patches",
		Tail = "Fan",
		Dorsal = "Long",
		Features = { Whiskers = 1, Fangs = true },
		Glow = 0.05,
		EyeColor = rgb(20, 20, 20),
	},
	-- Tier 4: Tinh Anh
	Tuna = {
		Body = "Torpedo",
		Belly = rgb(222, 228, 238),
		Accent = rgb(250, 210, 40),
		Pattern = "None",
		Tail = "Lunate",
		Dorsal = "Fan",
		Features = { Finlets = true },
		Glow = 0.1,
		EyeColor = rgb(20, 20, 30),
	},
	Stingray = {
		Body = "Ray",
		Belly = rgb(232, 222, 210),
		Accent = rgb(62, 56, 50),
		Pattern = "Spots",
		Tail = "Whip",
		Dorsal = "None",
		Features = { Spikes = 1 },
		Glow = 0.1,
		EyeColor = rgb(30, 30, 30),
	},
	Pufferfish = {
		Body = "Puffer",
		Belly = rgb(250, 246, 222),
		Accent = rgb(120, 100, 40),
		Pattern = "Spots",
		Tail = "Round",
		Dorsal = "Fan",
		Features = { Spikes = 18, BigEyes = true },
		Glow = 0.1,
		EyeColor = rgb(20, 60, 40),
	},
	VeilGold = {
		Body = "Carp",
		Belly = rgb(255, 222, 150),
		Accent = rgb(255, 92, 30),
		Pattern = "Scales",
		Tail = "Veil",
		Dorsal = "Long",
		Features = { Fangs = true, BigEyes = true },
		Glow = 0.15,
		EyeColor = rgb(20, 20, 20),
	},
	-- Tier 5: Sử Thi
	Swordfish = {
		Body = "Sword",
		Belly = rgb(200, 210, 226),
		Accent = rgb(40, 50, 82),
		Pattern = "None",
		Tail = "Lunate",
		Dorsal = "Shark",
		Features = {},
		Glow = 0.3,
		EyeColor = rgb(170, 120, 255),
	},
	Sailfish = {
		Body = "Sword",
		Belly = rgb(210, 222, 242),
		Accent = rgb(30, 82, 205),
		Pattern = "Bands",
		Tail = "Lunate",
		Dorsal = "Sail",
		Features = {},
		Glow = 0.35,
		EyeColor = rgb(120, 200, 255),
	},
	Hammerhead = {
		Body = "Shark",
		Belly = rgb(222, 226, 232),
		Accent = rgb(88, 98, 110),
		Pattern = "None",
		Tail = "Shark",
		Dorsal = "Shark",
		Features = { Hammer = true, Gills = true },
		Glow = 0.3,
		EyeColor = rgb(200, 130, 255),
	},
	ThornShark = {
		Body = "Shark",
		Belly = rgb(200, 210, 216),
		Accent = rgb(40, 60, 82),
		Pattern = "Spots",
		Tail = "Shark",
		Dorsal = "Spiky",
		Features = { Spikes = 8, Gills = true, Fangs = true },
		Glow = 0.35,
		EyeColor = rgb(120, 230, 255),
	},
	-- Tier 6: Truyền Thuyết
	GreatWhite = {
		Body = "Shark",
		Belly = rgb(242, 242, 242),
		Accent = rgb(108, 118, 128),
		Pattern = "None",
		Tail = "Shark",
		Dorsal = "Shark",
		Features = { Gills = true, Fangs = true },
		Glow = 0.4,
		EyeColor = rgb(255, 170, 60),
	},
	GiantSquid = {
		Body = "Squid",
		Belly = rgb(242, 162, 172),
		Accent = rgb(150, 40, 62),
		Pattern = "Spots",
		Tail = "None",
		Dorsal = "None",
		Features = {},
		Glow = 0.45,
		EyeColor = rgb(255, 210, 80),
	},
	EmberCarp = {
		Body = "Carp",
		Belly = rgb(255, 202, 92),
		Accent = rgb(255, 172, 40),
		Pattern = "Scales",
		Tail = "Flame",
		Dorsal = "Flame",
		Features = { Whiskers = 2 },
		Glow = 0.6,
		EyeColor = rgb(255, 230, 120),
	},
	InkLantern = {
		Body = "Round",
		Belly = rgb(58, 58, 70),
		Accent = rgb(255, 140, 40),
		Pattern = "None",
		Tail = "Round",
		Dorsal = "Fan",
		Features = { Whiskers = 3, Lure = true, BigMouth = true },
		Glow = 0.5,
		EyeColor = rgb(255, 150, 50),
	},
	-- Tier 7: Thần Thoại
	SeaSerpent = {
		Body = "Serpent",
		Belly = rgb(200, 232, 180),
		Accent = rgb(20, 92, 62),
		Pattern = "Bands",
		Tail = "Point",
		Dorsal = "Long",
		Features = { Fangs = true, Spikes = 6 },
		Glow = 0.5,
		EyeColor = rgb(255, 230, 60),
	},
	MoonFish = {
		Body = "Disc",
		Belly = rgb(242, 246, 255),
		Accent = rgb(180, 202, 255),
		Pattern = "Spots",
		Tail = "Lunate",
		Dorsal = "Long",
		Features = {},
		Glow = 0.7,
		EyeColor = rgb(200, 230, 255),
		Skin = "Foil",
	},
	CrimsonBlade = {
		Body = "Sword",
		Belly = rgb(250, 172, 160),
		Accent = rgb(255, 82, 60),
		Pattern = "Bands",
		Tail = "Lunate",
		Dorsal = "Sail",
		Features = {},
		Glow = 0.6,
		EyeColor = rgb(255, 230, 200),
	},
	-- Tier 8: Cổ Đại
	Coelacanth = {
		Body = "Deep",
		Belly = rgb(92, 102, 152),
		Accent = rgb(222, 232, 255),
		Pattern = "Spots",
		Tail = "Fan",
		Dorsal = "Fan",
		Features = { LobeFins = true },
		Glow = 0.6,
		EyeColor = rgb(255, 222, 90),
	},
	Megalodon = {
		Body = "Shark",
		Belly = rgb(200, 200, 206),
		Accent = rgb(50, 55, 62),
		Pattern = "None",
		Tail = "Shark",
		Dorsal = "Shark",
		Features = { Gills = true, Fangs = true, BigMouth = true },
		Glow = 0.6,
		EyeColor = rgb(255, 200, 60),
	},
	BoneBeak = {
		Body = "Armored",
		Belly = rgb(150, 140, 120),
		Accent = rgb(202, 192, 162),
		Pattern = "None",
		Tail = "Shark",
		Dorsal = "Spiky",
		Features = { Plates = true, Beak = true, Barnacles = true, Spikes = 5 },
		Glow = 0.6,
		EyeColor = rgb(170, 255, 200),
		Skin = "Slate",
	},
	-- Tier 9: Thần Thánh
	DragonCarp = {
		Body = "Carp",
		Belly = rgb(255, 222, 122),
		Accent = rgb(255, 215, 0),
		Pattern = "Scales",
		Tail = "Flame",
		Dorsal = "Flame",
		Features = { Whiskers = 2, Horns = true, Mane = true },
		Glow = 0.8,
		EyeColor = rgb(255, 240, 150),
	},
	WhaleGod = {
		Body = "Whale",
		Belly = rgb(202, 216, 236),
		Accent = rgb(150, 190, 255),
		Pattern = "Grooves",
		Tail = "Fluke",
		Dorsal = "Fan",
		Features = { Barnacles = true },
		Glow = 0.8,
		EyeColor = rgb(160, 220, 255),
	},
	StoneMaw = {
		Body = "Round",
		Belly = rgb(118, 112, 108),
		Accent = rgb(150, 140, 128),
		Pattern = "None",
		Tail = "Round",
		Dorsal = "Spiky",
		Features = { Fangs = true, Plates = true, BigMouth = true, Spikes = 6 },
		Glow = 0.7,
		EyeColor = rgb(255, 70, 40),
		Skin = "Slate",
	},
	-- Tier 10: Vĩnh Hằng
	SeaDragonKing = {
		Body = "Dragon",
		Belly = rgb(222, 255, 242),
		Accent = rgb(255, 215, 80),
		Pattern = "Scales",
		Tail = "Flame",
		Dorsal = "Spiky",
		Features = { Horns = true, Mane = true, Whiskers = 2, Legs = true, Fangs = true, Spikes = 10 },
		Glow = 1,
		EyeColor = rgb(255, 240, 120),
	},
	StarWhale = {
		Body = "Whale",
		Belly = rgb(58, 40, 118),
		Accent = rgb(255, 255, 222),
		Pattern = "Stars",
		Tail = "Fluke",
		Dorsal = "None",
		Features = {},
		Glow = 1,
		EyeColor = rgb(200, 240, 255),
	},
	SilverPrimal = {
		Body = "Armored",
		Belly = rgb(232, 234, 242),
		Accent = rgb(120, 126, 142),
		Pattern = "None",
		Tail = "Shark",
		Dorsal = "Spiky",
		Features = { Plates = true, Spikes = 9, Whiskers = 2, Fangs = true },
		Glow = 1,
		EyeColor = rgb(255, 212, 80),
		Skin = "Foil",
	},
}

-- Loài không có trong VISUALS (ví dụ phiên hệ thống thêm loài mới) dùng hình mặc định
local DEFAULT_VISUAL = { Body = "Slim", Pattern = "None", Tail = "Fork", Dorsal = "Fan", Glow = 0 }

for _, fish in list do
	local visual = VISUALS[fish.Id] or DEFAULT_VISUAL
	for key, value in visual do
		if fish[key] == nil then
			fish[key] = value
		end
	end
	fish.Features = fish.Features or {}
	fish.Belly = fish.Belly or fish.Color:Lerp(Color3.new(1, 1, 1), 0.55)
	fish.Accent = fish.Accent or fish.Color:Lerp(Color3.new(0, 0, 0), 0.35)
	fish.EyeColor = fish.EyeColor or Color3.fromRGB(20, 20, 25)
end

FishData.List = list
FishData.ById = {}
FishData.ByTier = {}

for _, fish in list do
	assert(FishData.ById[fish.Id] == nil, "Trùng Id cá: " .. fish.Id)
	FishData.ById[fish.Id] = fish
	FishData.ByTier[fish.Tier] = FishData.ByTier[fish.Tier] or {}
	table.insert(FishData.ByTier[fish.Tier], fish)
end

-- ===== Boss thế giới (bậc 11) =====
-- KHÔNG nằm trong List / ByTier (không bao giờ cắn câu thường, vòng lặp theo bậc 1..10 giữ nguyên);
-- chỉ có trong ById để giỏ cá, bán, mổ, sổ cá nhận ra. Chỉ WorldBossService tạo ra con cá này.
local bossConfig = Config.WorldBoss
local BOSS = {
	Id = "WorldBoss",
	Name = "Huyết Long Ngư Vương",
	NameEn = "Crimson Leviathan King",
	Tier = 11,
	Boss = true,
	BasePrice = bossConfig.BasePrice,
	MinWeight = bossConfig.MinWeight,
	MaxWeight = bossConfig.MaxWeight,
	GutYield = bossConfig.GutYield,
	Color = rgb(120, 12, 18),
	Length = bossConfig.Length,
	-- Hình ảnh: thân lớn đỏ đen, mắt đỏ phát sáng
	Body = "Shark",
	Belly = rgb(28, 10, 12),
	Accent = rgb(12, 8, 10),
	Pattern = "Bands",
	Tail = "Flame",
	Dorsal = "Spiky",
	Features = { Fangs = true, Horns = true, Plates = true, Spikes = 9, Gills = true, BigMouth = true },
	Glow = 1,
	EyeColor = rgb(255, 30, 20),
	Skin = "Slate",
}
FishData.Boss = BOSS
FishData.ById[BOSS.Id] = BOSS

return FishData
