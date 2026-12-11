-- Chuỗi song ngữ của CombatController. Khóa đầy đủ: "Combat.<Khóa>" (xem shared/Locale.luau).

return {
	-- Kỹ năng
	SkillLocked = { vi = "%s mở khóa ở cấp %d", en = "%s unlocks at Lv. %d" },
	SkillLock = { vi = "🔒 Lv.%d", en = "🔒 Lv.%d" },
	NoManaHint = {
		vi = "Không đủ mana (cần %d) — tăng Tinh Thần để có nhiều mana hơn",
		en = "Not enough mana (need %d) — raise Spirit for more mana",
	},
	NoMana = { vi = "Không đủ mana (cần %d)", en = "Not enough mana (need %d)" },
	ManaBar = { vi = "Mana %d / %d", en = "Mana %d / %d" },
	PotionButton = { vi = "🧪 Bình máu [H]", en = "🧪 Potion [H]" },
	PotionCooldown = { vi = "🧪 %.0fs", en = "🧪 %.0fs" },
	PotionUsed = { vi = "🧪 Đã uống bình máu", en = "🧪 Potion used" },

	-- Nút
	DodgeLeft = { vi = "◀\nNÉ TRÁI [A]", en = "◀\nDODGE LEFT [A]" },
	DodgeRight = { vi = "▶\nNÉ PHẢI [D]", en = "▶\nDODGE RIGHT [D]" },
	Flee = { vi = "🏃 Bỏ chạy", en = "🏃 Flee" },

	-- Bắt đầu giao tranh
	FishHeader = { vi = "%s  •  %s  •  Lv.%d", en = "%s  •  %s  •  Lv.%d" },
	HpBar = { vi = "%s / %s", en = "%s / %s" },
	FightFlash = { vi = "GIAO TRANH!", en = "FIGHT!" },
	FightHintIntro = {
		vi = "Dùng kỹ năng 1-6 để đánh, A/D để né đòn!",
		en = "Use skills 1-6 to attack, A/D to dodge!",
	},
	FightHint = {
		vi = "Cá ở dưới nước sẽ bắn đòn lên — né khỏi ô đỏ! Kỹ năng 1-6 để đánh.",
		en = "The fish strikes from underwater — dodge out of the red zone! Skills 1-6 to attack.",
	},

	-- Kết thúc giao tranh
	VictoryFlash = { vi = "CHIẾN THẮNG!", en = "VICTORY!" },
	VictoryToast = { vi = "Hạ gục %s! +%s kinh nghiệm", en = "Defeated %s! +%s XP" },
	DefeatFlash = { vi = "GỤC NGÃ...", en = "KNOCKED OUT..." },
	DefeatToast = {
		vi = "%s đã đánh bại bạn và bơi đi mất.",
		en = "%s defeated you and swam away.",
	},
	FledToast = { vi = "Bạn đã bỏ chạy, %s bơi đi mất.", en = "You fled, and %s swam away." },
	EscapedToast = { vi = "%s đã bỏ trốn...", en = "%s escaped..." },

	-- Kỹ năng trúng đích
	Crit = { vi = "CHÍ MẠNG %s", en = "CRIT %s" },
	Heal = { vi = "+%s máu", en = "+%s HP" },
	Buff = { vi = "CUỒNG NỘ! Tăng sát thương trong %s giây", en = "FRENZY! Bonus damage for %s sec" },
	Stun = { vi = "Cá bị choáng %s giây!", en = "Fish stunned for %s sec!" },

	-- Đòn của cá
	AttackUnknown = { vi = "CÁ SẮP TẤN CÔNG", en = "FISH ABOUT TO ATTACK" },
	WindupUnavoidable = {
		vi = "☠ %s — ĐÒN DIỆN RỘNG, KHÔNG THỂ NÉ! Chịu đòn hoặc hồi máu!",
		en = "☠ %s — AREA ATTACK, CAN'T DODGE! Brace or heal!",
	},
	Windup = { vi = "⚠ %s! NÉ KHỎI Ô ĐỎ!", en = "⚠ %s! DODGE OUT OF THE RED ZONE!" },
	AttackCancelled = { vi = "Đòn của cá bị hủy!", en = "The fish's attack was cancelled!" },
	HitUnavoidable = { vi = "Chịu đòn diện rộng! -%d máu", en = "Took an area attack! -%d HP" },
	Hit = { vi = "Trúng đòn! -%d máu", en = "Hit! -%d HP" },
	Dodged = { vi = "Né thành công!", en = "Dodged!" },
}
