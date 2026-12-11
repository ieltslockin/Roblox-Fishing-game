-- Bảng kỹ năng dùng trong giao tranh với cá (phím 1-6).
-- Kind:
--   "Damage"  : gây Multiplier x Công lên cá
--   "Stun"    : gây sát thương và làm cá choáng (huỷ đòn đang gồng)
--   "Heal"    : hồi HealPercent máu tối đa
--   "Buff"    : tăng DamageBonus sát thương trong Duration giây
-- Kỹ năng mặc định "Quất Cần" chỉ dựa vào Sức Mạnh; các kỹ năng khác được Trí Tuệ khuếch đại.
-- ManaCost: mana tiêu hao (mana tối đa & tốc độ hồi do chỉ số Tinh Thần quyết định). Quất Cần không tốn mana.
-- Cutscene: số giây cutscene khi dùng kỹ năng. 0 = kỹ năng yếu, đánh ngay không cutscene.
--   Kỹ năng có cutscene: camera chuyển cảnh, cá tạm dừng tấn công, cá mất máu SAU khi cutscene kết thúc.

local SkillData = {}

local list = {
	{
		Id = "RodStrike",
		Name = "Quất Cần",
		NameEn = "Rod Strike",
		Key = "One",
		Kind = "Damage",
		UnlockLevel = 1,
		Multiplier = 1.0,
		ManaCost = 0,
		Cooldown = 0.9,
		Cutscene = 0,
		Default = true,
		UpgradeBaseCost = 100,
		Desc = "Dùng cần câu quất thẳng vào cá.",
		DescEn = "Lash the fish straight with your rod.",
	},
	{
		Id = "Harpoon",
		Name = "Phóng Lao Móc",
		NameEn = "Harpoon Throw",
		Key = "Two",
		Kind = "Damage",
		UnlockLevel = 3,
		Multiplier = 2.4,
		ManaCost = 12,
		Cooldown = 6,
		Cutscene = 0,
		UpgradeBaseCost = 300,
		Desc = "Phóng lao móc gây 240% công.",
		DescEn = "Hurl a harpoon for 240% ATK.",
	},
	{
		Id = "ShockNet",
		Name = "Lưới Điện",
		NameEn = "Shock Net",
		Key = "Three",
		Kind = "Stun",
		UnlockLevel = 8,
		Multiplier = 1.3,
		StunDuration = 2.5,
		ManaCost = 25,
		Cooldown = 15,
		Cutscene = 2.0,
		UpgradeBaseCost = 500,
		Desc = "130% công và làm cá choáng 2.5 giây.",
		DescEn = "130% ATK and stuns the fish for 2.5s.",
	},
	{
		Id = "SecondWind",
		Name = "Hồi Sức",
		NameEn = "Second Wind",
		Key = "Four",
		Kind = "Heal",
		UnlockLevel = 12,
		HealPercent = 0.3,
		ManaCost = 30,
		Cooldown = 22,
		Cutscene = 0,
		UpgradeBaseCost = 700,
		Desc = "Hồi 30% máu tối đa.",
		DescEn = "Restore 30% of max HP.",
	},
	{
		Id = "SeaFury",
		Name = "Cuồng Nộ Biển Cả",
		NameEn = "Fury of the Sea",
		Key = "Five",
		Kind = "Buff",
		UnlockLevel = 18,
		DamageBonus = 0.5,
		Duration = 8,
		ManaCost = 35,
		Cooldown = 32,
		Cutscene = 2.2,
		UpgradeBaseCost = 1000,
		Desc = "+50% sát thương trong 8 giây.",
		DescEn = "+50% damage for 8s.",
	},
	{
		Id = "Whirlpool",
		Name = "Xoáy Nước Thần",
		NameEn = "Divine Whirlpool",
		Key = "Six",
		Kind = "Damage",
		UnlockLevel = 25,
		Multiplier = 6.0,
		ManaCost = 50,
		Cooldown = 45,
		Cutscene = 3.6,
		UpgradeBaseCost = 1500,
		Desc = "Tuyệt kỹ gây 600% công.",
		DescEn = "Ultimate move dealing 600% ATK.",
	},
}

-- ===== Ba "thức" của mỗi kỹ năng =====
-- Mở khi kỹ năng đạt cấp FormUnlock[i]. Chỉ khác HÌNH ẢNH (tư thế, hiệu ứng, cutscene); chỉ số giữ nguyên.
-- Look / LookEn: mô tả hình ảnh một dòng (bản tóm tắt cho phần đồ họa và cho bảng kỹ năng).
SkillData.FormUnlock = { 1, 10, 20 }

local FORMS = {
	RodStrike = {
		{
			Name = "Quất Cần",
			NameEn = "Rod Lash",
			Look = "Một roi quất thẳng, nước bắn tung.",
			LookEn = "One straight lash, a burst of spray.",
		},
		{
			Name = "Quất Cần Liên Hoàn",
			NameEn = "Chain Lash",
			Look = "Ba roi liên tiếp, ba vệt cung trắng.",
			LookEn = "Three rapid lashes, three white arcs.",
		},
		{
			Name = "Bàn Thạch Phá Lãng",
			NameEn = "Bedrock Wave Splitter",
			Look = "Chân bám đất, đất nứt quanh chân; một roi xẻ đôi mặt nước thành một đường.",
			LookEn = "Feet root, the ground cracks; one lash splits the water in a line.",
		},
	},
	Harpoon = {
		{
			Name = "Phóng Lao Móc",
			NameEn = "Hook Spear",
			Look = "Lưỡi móc bay như ngọn giáo, kéo theo vệt sáng.",
			LookEn = "The hook flies like a spear, trailing light.",
		},
		{
			Name = "Hàn Băng Liên Tiễn",
			NameEn = "Frost Volley",
			Look = "Năm móc băng xòe hình quạt, nổ sương giá.",
			LookEn = "Five ice hooks fan out, a frost burst.",
		},
		{
			Name = "Bạch Hổ Xuyên Lãng",
			NameEn = "White Tiger Wave Pierce",
			Look = "Hồn bạch hổ trong suốt phóng dọc dây câu, vồ xuyên qua con cá.",
			LookEn = "A translucent white-tiger spirit leaps down the line and pounces through the fish.",
		},
	},
	ShockNet = {
		{
			Name = "Lưới Điện",
			NameEn = "Shock Net",
			Look = "Lưới sét trùm lấy con cá.",
			LookEn = "A lightning net wraps the fish.",
		},
		{
			Name = "Bát Quái Khóa Ngư",
			NameEn = "Eight Trigram Fish Lock",
			Look = "Bát quái sáng mở dưới con cá, tám cột sáng quẻ ghim chặt nó.",
			LookEn = "A glowing bagua opens under the fish; eight trigram pillars pin it.",
		},
		{
			Name = "Âm Dương Định Hải",
			NameEn = "Yin-Yang Sea Seal",
			Look = "Đĩa âm dương khổng lồ xoay trên biển, trời tối lại, cá đông cứng trong ánh đen trắng.",
			LookEn = "A giant yin-yang disc spins on the sea, the sky dims, the fish freezes in black and white.",
		},
	},
	SecondWind = {
		{
			Name = "Hồi Sức",
			NameEn = "Second Wind",
			Look = "Hít sâu, lá xanh xoáy quanh người.",
			LookEn = "A deep breath, green leaves swirling.",
		},
		{
			Name = "Liên Hoa Tĩnh Tọa",
			NameEn = "Lotus Stillness",
			Look = "Ngồi kiết già chốc lát trên đài sen sáng, cánh sen bay.",
			LookEn = "A brief cross-legged sit on a glowing lotus, petals drifting.",
		},
		{
			Name = "Kim Thân Hộ Thể",
			NameEn = "Golden Body Guard",
			Look = "Pháp tướng vàng nhiều tay hiện sau lưng, ánh vàng hồi máu.",
			LookEn = "A translucent many-armed golden guardian rises behind you; golden healing light.",
		},
	},
	SeaFury = {
		{
			Name = "Cuồng Nộ Biển Cả",
			NameEn = "Fury of the Sea",
			Look = "Gồng cơ, hào quang đỏ, đất nứt.",
			LookEn = "Muscles bulge, a red aura, the ground cracks.",
		},
		{
			Name = "Hỏa Long Nhập Thể",
			NameEn = "Fire Dragon Within",
			Look = "Rồng lửa quấn quanh người rồi nhập vào; hào quang lửa suốt thời gian tăng lực.",
			LookEn = "A fire dragon coils around you and sinks in; a flame aura while the buff lasts.",
		},
		{
			Name = "Tứ Linh Hộ Thể",
			NameEn = "Four Sacred Guardians",
			Look = "Long, lân, quy, phụng lượn quanh người rồi hòa thành hào quang vàng.",
			LookEn = "Dragon, qilin, turtle and phoenix circle you and merge into a gold aura.",
		},
	},
	Whirlpool = {
		{
			Name = "Xoáy Nước Thần",
			NameEn = "Divine Whirlpool",
			Look = "Xoáy nước kéo cá xuống rồi hất tung lên.",
			LookEn = "A whirlpool drags the fish down, then flings it up.",
		},
		{
			Name = "Long Quyển Hải",
			NameEn = "Sea Dragon Spout",
			Look = "Vòi rồng nước hình rồng trồi lên rồi giáng xuống con cá.",
			LookEn = "A waterspout shaped like a water dragon rises and slams the fish.",
		},
		{
			Name = "Khai Hải Phá Thiên",
			NameEn = "Sea-Splitting Sky Breaker",
			Look = "Giơ cần, biển rẽ đôi, cột sáng xé mây, một nhát giáng xuống với sóng xung kích lớn.",
			LookEn = "Raise the rod, the sea parts, a pillar of light tears the clouds; one huge slam.",
		},
	},
}

for _, skill in list do
	local forms = FORMS[skill.Id]
	if forms then
		for index, form in forms do
			form.Index = index
			form.UnlockSkillLevel = SkillData.FormUnlock[index]
		end
		skill.Forms = forms
	end
end

-- Thức đang dùng theo cấp kỹ năng: trả về (form, index)
function SkillData.formFor(skill, skillLevel)
	local forms = skill and skill.Forms
	if not forms then
		return nil, 1
	end
	local index = 1
	for i, unlock in SkillData.FormUnlock do
		if (skillLevel or 1) >= unlock and forms[i] then
			index = i
		end
	end
	return forms[index], index
end

SkillData.List = list
SkillData.ById = {}
for index, skill in list do
	skill.Order = index
	SkillData.ById[skill.Id] = skill
end

return SkillData
