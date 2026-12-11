-- Chuỗi song ngữ cho Boss Thế Giới (WorldBossService / WorldBossController). Khóa đầy đủ: "WorldBoss.<Khóa>".

return {
	-- HUD
	Countdown = { vi = "⚠ BOSS THẾ GIỚI đến sau %s", en = "⚠ WORLD BOSS arrives in %s" },
	Remaining = { vi = "🐉 %s  •  rời đi sau %s", en = "🐉 %s  •  leaves in %s" },
	HpText = { vi = "%s / %s", en = "%s / %s" },
	TopTitle = { vi = "TOP SÁT THƯƠNG", en = "TOP DAMAGE" },
	TopRow = { vi = "%d. %s  %s", en = "%d. %s  %s" },
	JoinHint = {
		vi = "Quăng câu GẦN BOSS để vào trận! Cá thường đang hoảng sợ, không cắn câu.",
		en = "Cast NEAR THE BOSS to join the fight! Regular fish are too scared to bite.",
	},
	Appeared = { vi = "⚠ BOSS THẾ GIỚI XUẤT HIỆN!", en = "⚠ THE WORLD BOSS HAS APPEARED!" },
	AppearedSub = {
		vi = "%s trồi lên từ biển sâu — mọi người cùng câu!",
		en = "%s rises from the deep — everyone, cast your lines!",
	},
	LastHit = {
		vi = "🏆 %s ra đòn cuối và câu được %s!",
		en = "🏆 %s landed the final blow and caught %s!",
	},
	Left = {
		vi = "🌊 Boss đã lặn mất... Hẹn lần sau!",
		en = "🌊 The boss dove back into the deep... Next time!",
	},
	Reward = { vi = "🎁 Quà boss: +%s xu  %s", en = "🎁 Boss reward: +%s coins  %s" },

	-- Thông báo từ server
	FishScared = {
		vi = "Cá hoảng sợ vì Boss Thế Giới, không cắn câu! Hãy quăng câu gần boss.",
		en = "Fish are terrified of the World Boss and won't bite! Cast near the boss.",
	},
	Joined = {
		vi = "⚔ Bạn đã vào trận Boss Thế Giới!",
		en = "⚔ You joined the World Boss fight!",
	},
	BossCaught = {
		vi = "🏆 Bạn ra đòn cuối! %s (%s) đã vào giỏ cá.",
		en = "🏆 Final blow! %s (%s) is in your fish basket.",
	},
	NoReward = {
		vi = "Bạn chưa gây sát thương nên không có quà boss lần này.",
		en = "You dealt no damage, so no boss reward this time.",
	},

	-- Bảng thử
	DevNow = { vi = "🐉 Gọi boss", en = "🐉 Summon boss" },
	DevSkip = { vi = "⏭ Bỏ qua boss", en = "⏭ Skip boss" },
	DevNotActive = { vi = "Không có boss để bỏ qua.", en = "No boss to skip." },

	-- Bàn chế tạo
	TabGear = { vi = "Trang bị", en = "Gear" },
}
