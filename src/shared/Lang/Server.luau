-- Chuỗi song ngữ cho phần Server. Khóa đầy đủ: "Server.<Khóa>" (xem shared/Locale.luau).

return {
	GoToShop = {
		vi = "Hãy đến gặp Ông Tư ở tiệm tạp hóa",
		en = "Go see Old Tu at the general store",
	},
	CurrencyCoins = { vi = "xu", en = "coins" },
	CurrencyPearls = { vi = "ngọc trai", en = "pearls" },
	NotSoldCraft = {
		vi = "%s không bán ở tiệm — hãy tự chế tạo ở Bàn Chế Tạo",
		en = "%s isn't sold in the shop - craft it at the Crafting Bench",
	},
	NotSold = { vi = "Ông Tư không bán %s", en = "Old Tu doesn't sell %s" },
	AlreadyOwned = { vi = "Bạn đã sở hữu %s", en = "You already own %s" },
	NotEnoughCurrency = { vi = "Không đủ %s (cần %s)", en = "Not enough %s (need %s)" },
	BoughtGear = {
		vi = "Đã mua %s! Mở Nhân Vật để trang bị.",
		en = "Bought %s! Open Character to equip it.",
	},
	Bought = { vi = "Đã mua %d %s", en = "Bought %d %s" },
	NoFishToSell = { vi = "Không có cá để bán", en = "No fish to sell" },
	SoldFish = { vi = "Bán %d con cá được %s xu", en = "Sold %d fish for %s coins" },
	SoldItem = { vi = "Bán %d %s được %s xu", en = "Sold %d %s for %s coins" },
	EssenceCap = {
		vi = "%s đã đạt giới hạn tinh hoa (+%d)",
		en = "%s has reached the essence limit (+%d)",
	},
	EssenceNeedPearls = {
		vi = "Cần %d ngọc trai để mua tinh hoa",
		en = "You need %d pearls to buy essence",
	},
	EssenceBought = { vi = "Tinh hoa đại dương: %s +%d!", en = "Ocean essence: %s +%d!" },
	SkillUnlockAt = { vi = "%s mở khóa ở cấp %d", en = "%s unlocks at level %d" },
	SkillMaxed = { vi = "%s đã đạt cấp tối đa", en = "%s is already at max level" },
	SkillNeedCoins = { vi = "Cần %s xu để nâng cấp", en = "You need %s coins to upgrade" },
	SkillLevelUp = { vi = "%s lên cấp %d", en = "%s reached level %d" },
	RodNotBroken = { vi = "Cần câu của bạn vẫn còn tốt", en = "Your rod is still in good shape" },
	RepairNeedCoins = { vi = "Cần %s xu để sửa %s", en = "You need %s coins to repair %s" },
	RodRepaired = { vi = "%s đã được sửa xong!", en = "%s has been repaired!" },
	NeedGroundBait = { vi = "Hết mồi nền!", en = "Out of ground bait!" },
	NeedBait = { vi = "Hết mồi câu!", en = "Out of bait!" },
	RodSpareUsed = {
		vi = "Cần gãy! Đã thay %s dự phòng (còn %d)",
		en = "Rod snapped! Swapped in a spare %s (%d left)",
	},
	FaceSeaGroundBait = {
		vi = "Hãy quay mặt ra biển để rải mồi nền",
		en = "Face the sea to scatter ground bait",
	},
	GroundBaitThrown = {
		vi = "Đã rải %s — bọt nước nổi lên! Cá độ hiếm %s kéo đến.",
		en = "Scattered %s - bubbles rise up! %s fish are drawn in.",
	},
	ZoneTierCap = {
		vi = "%s chỉ có cá tới độ hiếm %s. Ra xa hơn để gặp cá hiếm hơn.",
		en = "%s only holds fish up to %s rarity. Go farther out to find rarer fish.",
	},
	CantSwapBait = { vi = "Không thể thay mồi lúc này", en = "You can't change bait right now" },
	BaitAlreadyAttached = {
		vi = "%s đã được gắn trên cần",
		en = "%s is already attached to your rod",
	},
	OutOfBait = {
		vi = "Hết %s. Mua ở tiệm Ông Tư hoặc chế tạo.",
		en = "Out of %s. Buy it from Old Tu's shop or craft it.",
	},
	BaitAttached = { vi = "Đã gắn %s vào cần", en = "Attached %s to your rod" },
	NoRodEquipped = { vi = "Bạn chưa trang bị cần câu", en = "You haven't equipped a fishing rod" },
	RodBroken = {
		vi = "Cần câu đã GÃY! Về tiệm Ông Tư để sửa.",
		en = "Your rod is SNAPPED! Head back to Old Tu's shop to repair it.",
	},
	NoBaitAttached = {
		vi = "Chưa gắn mồi! Nhấn R để gắn mồi vào cần.",
		en = "No bait attached! Press R to attach bait to your rod.",
	},
	FishBagFull = {
		vi = "Giỏ cá đã đầy! Hãy bán hoặc mổ bớt cá.",
		en = "Your fish basket is full! Sell or gut some fish.",
	},
	FaceSeaToCast = {
		vi = "Hãy ra mép nước và quay mặt ra biển để thả câu",
		en = "Go to the water's edge and face the sea to cast",
	},
	BadWaterHeight = {
		vi = "Bạn đứng quá cao hoặc quá thấp so với mặt nước",
		en = "You're standing too high or too low above the water",
	},
	ZoneNeedLevel = { vi = "Cần đạt cấp %d để câu ở %s", en = "Reach level %d to fish at %s" },
	JunkOnly = {
		vi = "Chỉ câu được GIÀY RÁCH! Thiếu mồi nền — nhấn G rải mồi nền tạo bọt nước rồi thả câu vào bọt.",
		en = "You only reeled in an OLD BOOT! No ground bait - press G to scatter ground bait and make bubbles, then cast into them.",
	},
	Exhausted = {
		vi = "Hết độ bền — nhân vật buông cần, cá thoát mất! Tăng Bền Bỉ hoặc nhả tay sớm hơn để hồi sức.",
		en = "Out of stamina - your character let go of the rod and the fish got away! Raise Endurance or ease off earlier to recover.",
	},
	BubblesFaded = {
		vi = "Bọt nước đã tan. Rải mồi nền mới để tiếp tục câu cá.",
		en = "The bubbles have faded. Scatter fresh ground bait to keep fishing.",
	},
	QuestComplete = {
		vi = 'Hoàn thành "%s"! Quay lại gặp Bà Năm để nhận thưởng.',
		en = 'Completed "%s"! Return to Granny Nam to claim your reward.',
	},
	QuestAccepted = { vi = "Nhận nhiệm vụ: %s", en = "Quest accepted: %s" },
	QuestNotDone = { vi = "Nhiệm vụ chưa hoàn thành", en = "Quest not yet completed" },
	QuestNeedTutorial = {
		vi = "Xong hướng dẫn trước đã nhé!",
		en = "Finish the tutorial first!",
	},
	TutorialStepDone = { vi = "✔ %s", en = "✔ %s" },
	TutorialDone = {
		vi = "Xong hướng dẫn! Bà Năm có nhiệm vụ cho bạn.",
		en = "Tutorial complete! Granny Nam has quests for you.",
	},
	QuestTurnedIn = { vi = "Đã trả nhiệm vụ: %s", en = "Quest turned in: %s" },
	FishEscaped = { vi = "Con cá đã thoát mất...", en = "The fish got away..." },
	ThanksPearls = { vi = "Cảm ơn bạn! +%d ngọc trai", en = "Thank you! +%d pearls" },
	MonthlyPassActivated = {
		vi = "Đã kích hoạt %s! Premium còn %d ngày — tập luyện %d lần/ngày.",
		en = "%s activated! Premium has %d days left - train %d times per day.",
	},
	VipUnlocked = {
		vi = "Đã mở %s! Tập luyện %d lần/ngày.",
		en = "%s unlocked! Train %d times per day.",
	},
	LevelUp = { vi = "LÊN CẤP %d! +%d điểm chỉ số", en = "LEVEL UP %d! +%d stat points" },
	TitleUnlocked = {
		vi = "Danh hiệu mới: %s! +%d Sức Hút",
		en = "New title: %s! +%d Charisma",
	},
	NotOwned = { vi = "Bạn chưa sở hữu %s", en = "You don't own %s yet" },
	CantSwapRod = {
		vi = "Không thể đổi cần khi đang câu hoặc giao tranh",
		en = "You can't swap rods while fishing or fighting",
	},
	Equipped = { vi = "Đã trang bị %s", en = "Equipped %s" },
	HealthFull = { vi = "Máu đang đầy", en = "Health is already full" },
	NoPotions = {
		vi = "Hết bình máu! Mua thêm ở cửa hàng.",
		en = "Out of potions! Buy more at the shop.",
	},

	-- Kiếm tiền & dữ liệu (MonetizationService / DataService)
	StarterPackThanks = {
		vi = "Cảm ơn bạn! Đã nhận %s: xu, mồi, mồi nền và ngọc trai.",
		en = "Thank you! %s received: coins, bait, ground bait and pearls.",
	},
	StarterPackDuplicate = {
		vi = "Bạn đã có Gói Khởi Đầu rồi, được bù +%d ngọc trai.",
		en = "You already had the Starter Pack, so you got +%d pearls instead.",
	},
	PassUnlocked = {
		vi = "Đã mở %s! Cảm ơn bạn đã ủng hộ.",
		en = "%s unlocked! Thanks for your support.",
	},
	DataLocked = {
		vi = "Dữ liệu của bạn vẫn đang được lưu ở server cũ. Hãy chờ khoảng 1 phút rồi vào lại.",
		en = "Your data is still being saved on your previous server. Please wait about a minute and rejoin.",
	},
	DataNewer = {
		vi = "Server này đang chạy phiên bản cũ của game. Hãy vào lại để sang server mới.",
		en = "This server runs an older version of the game. Please rejoin to get a newer server.",
	},
	DataLoadFailed = {
		vi = "Không tải được dữ liệu (Roblox đang lỗi). Dữ liệu của bạn vẫn an toàn — hãy vào lại sau ít phút.",
		en = "Couldn't load your data (Roblox is having issues). Your data is safe - please rejoin in a few minutes.",
	},
	DataSessionLost = {
		vi = "Bạn vừa vào game ở server khác. Server này đã ngừng lưu để bảo vệ dữ liệu của bạn.",
		en = "You joined the game on another server. This server stopped saving to protect your data.",
	},
}
