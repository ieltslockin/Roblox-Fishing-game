-- Chuỗi song ngữ cho chợ người chơi. Khóa đầy đủ: "Market.<Khóa>".

return {
	Title = { vi = "Chợ Ngọc", en = "Pearl Market" },
	HudButton = { vi = "Chợ", en = "Market" },
	PromptAction = { vi = "Vào chợ", en = "Open market" },
	PromptObject = { vi = "Quầy Chợ Ngọc", en = "Pearl Market Stall" },

	-- Tab
	TabBuy = { vi = "Mua", en = "Buy" },
	TabSell = { vi = "Bán", en = "Sell" },
	TabMine = { vi = "Tin của tôi", en = "My listings" },
	TopUp = { vi = "Nạp ngọc", en = "Get pearls" },

	-- Bộ lọc
	FilterAll = { vi = "Tất cả", en = "All" },
	FilterTier = { vi = "Bậc %d", en = "Tier %d" },
	AnyTier = { vi = "Mọi bậc", en = "Any tier" },
	SortCheap = { vi = "Rẻ trước", en = "Cheapest" },
	SortDear = { vi = "Đắt trước", en = "Priciest" },
	SortNew = { vi = "Mới nhất", en = "Newest" },
	PriceMin = { vi = "Từ", en = "Min" },
	PriceMax = { vi = "Đến", en = "Max" },
	Page = { vi = "%d / %d", en = "%d / %d" },
	Empty = { vi = "Chưa có tin nào", en = "No listings yet" },
	Loading = { vi = "Đang tải...", en = "Loading..." },
	Seller = { vi = "Người bán: %s", en = "Seller: %s" },
	Mine = { vi = "Của bạn", en = "Yours" },
	Buy = { vi = "Mua", en = "Buy" },
	Unavailable = {
		vi = "Chợ cần lưu dữ liệu (API Services) mới mở được",
		en = "The market needs saved data (API Services) to open",
	},

	-- Bán
	PickItem = { vi = "Chọn đồ trong túi để bán", en = "Pick an item from your bag" },
	NothingToSell = { vi = "Không có đồ nào bán được", en = "Nothing tradable" },
	Count = { vi = "Số lượng", en = "Quantity" },
	Price = { vi = "Giá (ngọc)", en = "Price (pearls)" },
	Fee = { vi = "Thuế %d%%: -%s", en = "Tax %d%%: -%s" },
	YouGet = { vi = "Bạn nhận: %s", en = "You get: %s" },
	Post = { vi = "Đăng bán", en = "List" },
	Slots = { vi = "Tin: %d / %d", en = "Listings: %d / %d" },
	PerUnit = { vi = "%s / cái", en = "%s each" },

	-- Tin của tôi
	Active = { vi = "Đang bán", en = "On sale" },
	Pending = { vi = "Đang ghi...", en = "Saving..." },
	ExpiresIn = { vi = "Còn %s", en = "%s left" },
	Expired = { vi = "Hết hạn", en = "Expired" },
	Cancel = { vi = "Hủy", en = "Cancel" },
	Claim = { vi = "Nhận lại", en = "Take back" },
	Refresh = { vi = "Làm mới", en = "Refresh" },
	History = { vi = "Lịch sử", en = "History" },
	HistSold = { vi = "Đã bán", en = "Sold" },
	HistBought = { vi = "Đã mua", en = "Bought" },
	HistExpired = { vi = "Hết hạn, đã trả đồ", en = "Expired, returned" },
	HistCancelled = { vi = "Đã hủy, đã trả đồ", en = "Cancelled, returned" },
	Hours = { vi = "%d giờ", en = "%dh" },
	Minutes = { vi = "%d phút", en = "%dm" },

	-- Thông báo từ server
	Posted = { vi = "Đã đăng bán %d %s giá %s ngọc", en = "Listed %d %s for %s pearls" },
	Bought = { vi = "Đã mua %d %s (-%s ngọc)", en = "Bought %d %s (-%s pearls)" },
	SoldNotice = {
		vi = "%s đã bán: +%s ngọc (thuế %s)",
		en = "%s sold: +%s pearls (tax %s)",
	},
	Returned = { vi = "Đã trả lại %d %s vào túi", en = "Returned %d %s to your bag" },
	Refunded = {
		vi = "Tin đã bán cho người khác hoặc đã đóng. Hoàn %s ngọc.",
		en = "That listing is gone or already sold. Refunded %s pearls.",
	},
	Busy = { vi = "Đang xử lý giao dịch trước...", en = "Still processing your last trade..." },
	ErrBadItem = { vi = "Vật phẩm không hợp lệ", en = "Invalid item" },
	ErrNoTrade = { vi = "Vật phẩm này không được bán ở chợ", en = "This item can't be traded" },
	ErrPrice = { vi = "Giá phải từ %s đến %s ngọc", en = "Price must be %s to %s pearls" },
	ErrCount = { vi = "Số lượng không hợp lệ", en = "Invalid quantity" },
	ErrNotEnough = { vi = "Không đủ vật phẩm", en = "Not enough items" },
	ErrEquipped = {
		vi = "Đồ đang đeo: phải giữ lại 1 cái",
		en = "Equipped item: you must keep one",
	},
	ErrTooMany = { vi = "Đã đủ %d tin đang bán", en = "You already have %d listings" },
	ErrPearls = { vi = "Không đủ ngọc trai (cần %s)", en = "Not enough pearls (need %s)" },
	ErrOwn = { vi = "Không mua được tin của chính mình", en = "You can't buy your own listing" },
	ErrPriceChanged = { vi = "Giá đã đổi, hãy tải lại", en = "Price changed, please refresh" },
	ErrSave = {
		vi = "Không lưu được dữ liệu, thử lại sau",
		en = "Couldn't save your data, try again later",
	},
	ErrStore = {
		vi = "Chợ đang bận, giao dịch sẽ được xử lý lại sau",
		en = "Market is busy, the trade will be retried later",
	},
	ErrDisabled = { vi = "Chợ đang đóng", en = "The market is closed" },
}
