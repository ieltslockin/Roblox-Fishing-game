-- Chuỗi song ngữ cho Bàn Chế Tạo & Thớt Mổ Cá. Khóa đầy đủ: "Crafting.<Khóa>" (xem shared/Locale.luau).

return {
	-- Cửa sổ
	WindowTitle = {
		vi = "🔨 Bàn Chế Tạo & Thớt Mổ Cá",
		en = "🔨 Crafting Bench & Gutting Board",
	},
	TabGroundBait = { vi = "Mồi nền", en = "Ground bait" },
	TabBait = { vi = "Mồi câu", en = "Bait" },
	TabGut = { vi = "Mổ cá", en = "Gut fish" },
	GutEmpty = {
		vi = "Chưa có cá để mổ. Câu thêm rồi quay lại nhé!",
		en = "No fish to gut yet. Catch some and come back!",
	},
	TabMaterials = { vi = "Nguyên liệu", en = "Materials" },

	GroundBaitIntro = {
		vi = "Rải mồi nền (G) tạo BỌT NƯỚC; chỉ thả câu vào bọt nước mới câu được cá. Mồi nền cấp càng cao kéo được cá càng hiếm. Thiếu gì bấm 📍 để tới nơi lấy.",
		en = "Ground bait (G) makes BUBBLES; only casts into bubbles catch fish. Higher tier ground bait attracts rarer fish. Missing something? Press 📍 to go get it.",
	},
	BaitIntro = {
		vi = "Mồi câu gắn lên cần (R). Mồi xịn tăng may mắn và giúp cá cắn nhanh hơn. Mồi câu cũng mua được ở tiệm Ông Tư.",
		en = "Bait goes on your rod (R). Better bait adds luck and makes fish bite faster. You can also buy bait at Old Tu's store.",
	},
	QualityInfo = {
		vi = "Mỗi món chế tạo có cơ hội ra chất lượng cao (nhờ MAY MẮN): ★ Tốt %s  •  ★★ Hoàn Hảo %s. Hàng ★ có may mắn, tốc độ cắn câu (và thời gian bọt nước) cao hơn.",
		en = "Every crafted item may roll a higher quality (thanks to LUCK): ★ Fine %s  •  ★★ Perfect %s. Starred items give more luck, faster bites (and longer bubbles).",
	},
	RecipeTitle = { vi = "[Cấp %d] %s  (có %s)", en = "[Tier %d] %s  (have %s)" },
	RecipeInput = { vi = "%d %s (có %s)", en = "%d %s (have %s)" },
	RecipeDesc = { vi = "Cần: %s → được %d\n%s", en = "Needs: %s → makes %d\n%s" },
	DetailLuck = { vi = "May mắn +%d", en = "Luck +%d" },
	DetailTierRange = { vi = "Kéo cá %s – %s", en = "Attracts %s – %s fish" },
	CraftTimes = { vi = "Chế x%d", en = "Craft x%d" },

	-- Mổ cá
	GutInfo = {
		vi = "Mổ cá biến cá trong giỏ thành NGUYÊN LIỆU cùng cấp với độ hiếm của cá (cá to hơn trung bình cho 2 nguyên liệu).\nSỨC HÚT: %s cơ hội được thêm 1 nguyên liệu mỗi con. Nguyên liệu cấp N dùng chế mồi nền và mồi câu cấp N+1.",
		en = "Gutting turns basket fish into MATERIALS of the same tier as the fish's rarity (bigger-than-average fish give 2).\nCHARISMA: %s chance of 1 extra material per fish. Tier N materials craft tier N+1 ground bait and bait.",
	},
	BagRow = { vi = "Giỏ cá: %d / %d con", en = "Fish basket: %d / %d" },
	BagRowDesc = { vi = "Mổ toàn bộ giỏ cá một lần.", en = "Gut the whole basket at once." },
	GutAll = { vi = "🔪 Mổ tất cả", en = "🔪 Gut all" },
	TierRow = { vi = "Tất cả cá %s (%d con)", en = "All %s fish (%d)" },
	GutTier = { vi = "Mổ hết", en = "Gut these" },
	FishRow = { vi = "%s  [%s]", en = "%s  [%s]" },
	FishDesc = { vi = "Lv.%d • %s • bán được %s xu", en = "Lv.%d • %s • sells for %s coins" },
	GutOne = { vi = "Mổ → %d %s", en = "Gut → %d %s" },

	-- Nguyên liệu
	MaterialsInfo = {
		vi = "Phân Thải: thu ở NHÀ XÍ cuối làng (hết phân thì... tự đi cầu 🚽).  Lúa Mì: gặt ở RUỘNG LÚA MÌ cạnh nhà xí.\nNguyên liệu cấp 1-10: câu cá có độ hiếm tương ứng rồi mổ. Bấm 📍 để dịch chuyển tới nơi lấy.",
		en = "Waste: collect at the OUTHOUSE at the end of the village (if it's empty... do it yourself 🚽).  Wheat: harvest in the WHEAT FIELD next to it.\nTier 1-10 materials: catch fish of that rarity, then gut them. Press 📍 to teleport there.",
	},
	MaterialRow = { vi = "%s  x%s", en = "%s  x%s" },
	MaterialTierRow = { vi = "[Cấp %d] %s  x%s", en = "[Tier %d] %s  x%s" },

	-- Server
	GoToStation = {
		vi = "Hãy đến Bàn Chế Tạo cạnh bãi biển",
		en = "Go to the Crafting Bench by the beach",
	},
	GutDone = { vi = "Đã mổ %d con cá: +%s%s", en = "Gutted %d fish: +%s%s" },
	GutBonus = { vi = " (Sức Hút: +%d)", en = " (Charisma: +%d)" },
	Missing = { vi = "Thiếu nguyên liệu: %s", en = "Missing materials: %s" },
	MissingItem = { vi = "%s (%d/%d)", en = "%s (%d/%d)" },
	CraftDone = { vi = "Chế tạo thành công: %s", en = "Crafted: %s" },

	-- Giao diện thẻ (ít chữ)
	TitleShort = { vi = "Bàn Chế Tạo", en = "Crafting Bench" },
	MakesBubbles = { vi = "Tạo bọt nước", en = "Makes bubbles" },
	GutShort = { vi = "Mổ", en = "Gut" },
	GutAllShort = { vi = "Mổ hết", en = "Gut all" },
	TapPin = { vi = "Bấm 📍 để tới nơi lấy", en = "Tap 📍 to go get it" },
}
