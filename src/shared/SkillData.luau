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

SkillData.List = list
SkillData.ById = {}
for index, skill in list do
	skill.Order = index
	SkillData.ById[skill.Id] = skill
end

return SkillData
