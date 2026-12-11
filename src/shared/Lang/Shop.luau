-- Chuỗi song ngữ cho tiệm tạp hóa Ông Tư. Khóa đầy đủ: "Shop.<Khóa>".

return {
	Title = { vi = "🏪 Tiệm Tạp Hóa Ông Tư", en = "🏪 Old Tu's General Store" },

	-- Tab
	TabRod = { vi = "Cần câu", en = "Rods" },
	TabHook = { vi = "Móc câu", en = "Hooks" },
	TabGear = { vi = "Trang bị", en = "Gear" },
	TabConsumables = { vi = "Mồi & Thuốc", en = "Bait & Potions" },
	TabSell = { vi = "Bán", en = "Sell" },
	TabEssence = { vi = "Tinh hoa", en = "Essence" },
	TabSkills = { vi = "Kỹ năng", en = "Skills" },
	TabRobux = { vi = "Robux", en = "Robux" },

	-- Chỉ số vật phẩm
	StatAtk = { vi = "Công +%d", en = "ATK +%d" },
	StatReel = { vi = "Kéo x%.2f", en = "Reel x%.2f" },
	StatTension = { vi = "Chống căng %d%%", en = "Tension resist %d%%" },
	StatHook = { vi = "Kéo dễ cá tới độ hiếm %s", en = "Easier reeling up to %s fish" },
	StatLuck = { vi = "May mắn +%d", en = "Luck +%d" },
	StatBite = { vi = "Cắn nhanh +%d%%", en = "Faster bites +%d%%" },
	StatHP = { vi = "Máu +%d", en = "HP +%d" },
	StatBonus = { vi = "%s +%d", en = "%s +%d" },

	-- Sửa cần
	RodBroken = { vi = "⚠ %s đã GÃY", en = "⚠ %s is BROKEN" },
	RodBrokenDesc = {
		vi = "Sửa cần để tiếp tục câu cá.",
		en = "Repair the rod to keep fishing.",
	},
	Repair = { vi = "Sửa %s", en = "Repair %s" },
	RepairFree = { vi = "Sửa miễn phí", en = "Repair (free)" },

	-- Trang bị
	InUse = { vi = "Đang dùng", en = "Equipped" },
	Equip = { vi = "Trang bị", en = "Equip" },
	GetFree = { vi = "Nhận miễn phí", en = "Get for free" },
	TierName = { vi = "[Cấp %d] %s", en = "[Tier %d] %s" },
	HookHint = {
		vi = "Móc câu yếu hơn độ hiếm của cá thì cá giãy mạnh hơn nhiều khi kéo. Móc tốt còn giúp dây chịu căng hơn.",
		en = "A hook weaker than the fish's rarity makes the fish thrash much harder when reeling. A good hook also lets the line take more tension.",
	},

	-- Mồi & thuốc
	GroundBaitNote = {
		vi = "Mồi nền KHÔNG bán ở tiệm — tự chế tạo ở Bàn Chế Tạo cạnh bãi biển\n(cấp 1: phân thải ở nhà xí + lúa mì ngoài ruộng; cấp 2+: nguyên liệu mổ cá + lúa mì).",
		en = "Ground bait is NOT sold here — craft it at the Crafting Table by the beach\n(tier 1: waste from the outhouse + wheat from the field; tier 2+: materials from gutted fish + wheat).",
	},
	OwnedTitle = { vi = "%s  (đang có %d)", en = "%s  (owned: %d)" },
	BuyQuantity = { vi = "x%d  %s", en = "x%d  %s" },

	-- Bán
	SellAll = { vi = "Bán hết %s", en = "Sell all %s" },
	ItemCount = { vi = "%s  x%d", en = "%s  x%d" },
	BasketTitle = { vi = "Giỏ cá: %d / %d con", en = "Fish basket: %d / %d fish" },
	BasketDesc = {
		vi = "Tổng giá trị: %s  (Sức Hút: giá x%.2f)\nMuốn lấy nguyên liệu thì mổ cá ở Bàn Chế Tạo thay vì bán",
		en = "Total value: %s  (Charisma: price x%.2f)\nTo get materials, gut fish at the Crafting Table instead of selling",
	},
	SellEverything = { vi = "Bán tất cả", en = "Sell all" },
	FishRowTitle = { vi = "%s  [%s]", en = "%s  [%s]" },
	FishRowDesc = { vi = "Lv.%d • %s", en = "Lv.%d • %s" },
	Sell = { vi = "Bán %s", en = "Sell %s" },

	-- Tinh hoa
	EssenceInfo = {
		vi = "Tinh hoa đại dương (NGỌC TRAI): +%d chỉ số mỗi lần — tăng sức mạnh mạnh, giá tăng dần.\nMuốn tăng chỉ số bằng XU: tới Phòng Gym, Võ Đường Quyền Pháp hoặc Chỗ Ngồi Thiền trong thị trấn.",
		en = "Ocean essence (PEARLS): +%d stat each time — a big power boost, price rises as you buy.\nTo raise stats with COINS: visit the Gym, the Martial Arts Dojo or the Meditation Spot in town.",
	},
	EssenceStatTitle = { vi = "%s %s: %d", en = "%s %s: %d" },
	EssenceStatDesc = { vi = "%s\nTinh hoa %d/%d", en = "%s\nEssence %d/%d" },
	MaxedOut = { vi = "Tối đa", en = "Max" },
	EssenceBuy = { vi = "+%d  %s", en = "+%d  %s" },

	-- Kỹ năng
	SkillUnlock = { vi = "Mở ở cấp %d", en = "Unlocks at Lv. %d" },
	SkillUpgrade = { vi = "Nâng cấp %s", en = "Upgrade %s" },
	SkillTitle = { vi = "[%d] %s — cấp %d/%d", en = "[%d] %s — Lv. %d/%d" },
	SkillDesc = { vi = "%s (hiệu quả +%d%%)", en = "%s (effect +%d%%)" },

	-- Robux
	PearlInfo = {
		vi = "Ngọc trai là tiền cứng (tăng sức mạnh mạnh): cần & móc cấp 8-10, giáp/bùa cao cấp, Tinh hoa (+5 chỉ số).\nNhận miễn phí qua nhiệm vụ, mỗi 5 cấp, hoặc khi câu được cá từ độ hiếm Truyền Thuyết trở lên.",
		en = "Pearls are premium currency (a big power boost): tier 8-10 rods & hooks, high-end armor/charms, Essence (+5 stats).\nEarn them free from quests, every 5 levels, or by catching Legendary or rarer fish.",
	},
	PearlPack = { vi = "+%d ngọc trai", en = "+%d pearls" },
	BuyRobux = { vi = "Mua bằng Robux", en = "Buy with Robux" },
	NoProducts = {
		vi = "Gói ngọc trai bằng Robux chưa mở bán (chủ game cần điền ProductId trong Config.DeveloperProducts).",
		en = "Robux pearl packs are not on sale yet (the game owner needs to fill in ProductId in Config.DeveloperProducts).",
	},
	PremiumInfo = {
		vi = "PREMIUM: tập luyện %d lần/ngày thay vì %d. Có Premium nếu: có Roblox Premium, sở hữu %s, hoặc %s còn hạn.",
		en = "PREMIUM: %d training sessions/day instead of %d. You have Premium if you: have Roblox Premium, own %s, or have an active %s.",
	},
	PremiumActiveDays = {
		vi = "\n✅ Bạn đang có Premium (gói tháng còn %d ngày).",
		en = "\n✅ You have Premium (monthly pass: %d days left).",
	},
	PremiumActive = { vi = "\n✅ Bạn đang có Premium.", en = "\n✅ You have Premium." },
	MonthlyDesc = {
		vi = "+%d ngày Premium (mua thêm để cộng dồn)",
		en = "+%d days of Premium (buy more to stack)",
	},
	VipDesc = { vi = "Premium vĩnh viễn (Game Pass)", en = "Permanent Premium (Game Pass)" },

	-- Giao diện thẻ (ít chữ)
	WindowTitle = { vi = "Tiệm Ông Tư", en = "Old Tu's Store" },
	Broken = { vi = "Gãy", en = "Broken" },
	Free = { vi = "Miễn phí", en = "Free" },
	CraftOnly = { vi = "Tự chế", en = "Craft" },
	BasketShort = { vi = "Giỏ %d/%d", en = "Basket %d/%d" },
	LevelOf = { vi = "Cấp %d/%d", en = "Lv %d/%d" },
	BuyShort = { vi = "Mua", en = "Buy" },
	PearlPacks = { vi = "Gói ngọc", en = "Pearl packs" },
	Soon = { vi = "Sắp có", en = "Soon" },
	PerDay = { vi = "%d/ngày", en = "%d/day" },
	DaysLeft = { vi = "%d ngày", en = "%dd" },
	DaysPlus = { vi = "+%d ngày", en = "+%d days" },
	Premium = { vi = "Premium", en = "Premium" },

	-- Robux: Game Pass & Gói Khởi Đầu
	Owned = { vi = "Đã có", en = "Owned" },
	GamePasses = { vi = "Game Pass", en = "Game Passes" },
	VipPerks = { vi = "+%d%% xu bán cá, tên VIP", en = "+%d%% fish coins, VIP name" },
	BigBagPerk = { vi = "Giỏ %d ➜ %d", en = "Basket %d ➜ %d" },
	DoubleXpPerk = { vi = "×%d kinh nghiệm", en = "×%d XP" },
	LuckyCharmPerk = { vi = "+%d may mắn", en = "+%d luck" },
	StarterPackOnce = { vi = "Chỉ 1 lần", en = "One time" },
}
