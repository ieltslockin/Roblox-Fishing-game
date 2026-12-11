-- MonetizationService: các món mua bằng Robux.
--   * Gói ngọc trai (tiền cứng): Developer Products trong Config.DeveloperProducts
--   * Gói Khởi Đầu: Developer Product Config.StarterPack, mỗi người 1 lần (cờ data.StarterPackBought)
--   * Gói tháng: Developer Product Config.Premium.MonthlyPassProductId, mỗi lần mua +30 ngày Premium
--   * Game Pass (Config.GamePasses): VIP (Id ở Config.Premium.VipGamePassId), Túi Cá Lớn, Kinh Nghiệm ×2,
--     Bùa May Mắn. Quyền sở hữu kiểm bằng UserOwnsGamePassAsync (cache theo người chơi), cập nhật khi mua
--     giữa game (PromptGamePassPurchaseFinished). Quyền lợi tính trong Formulas.passPerks -> derived stats.
--   * Roblox Premium (nếu Config.Premium.RobloxPremiumCounts) cũng được tính là Premium
-- ProcessReceipt chỉ trả PurchaseGranted sau khi đã cộng quà VÀ lưu DataStore thành công.
-- Cách bật: tạo sản phẩm trong Creator Dashboard rồi dán Id vào Config (xem docs/MONETIZATION.md).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Formulas = require(Shared.Formulas)

local MonetizationService = {}

local services
local MAX_RECEIPTS = 50
local DAY = 86400
local passOwned = {} -- [player] = { [passKey] = true } (cache UserOwnsGamePassAsync)
local processing = {} -- [PurchaseId] = true khi đang xử lý (Roblox có thể gọi lại song song)

-- Id Game Pass theo key trong Config.GamePasses (0 = chưa tạo)
function MonetizationService.passId(key)
	if key == "VIP" then
		return Config.Premium.VipGamePassId
	end
	local pass = Config.GamePasses[key]
	return pass and pass.Id or 0
end

local function passKeyFromId(passId)
	if passId == 0 then
		return nil
	end
	for _, key in Config.GamePassOrder do
		if MonetizationService.passId(key) == passId then
			return key
		end
	end
	return nil
end

-- Trả về (loại, định nghĩa): "Pearls" | "Monthly" | "Starter"
function MonetizationService.findProduct(productId)
	if productId == 0 then
		return nil
	end
	for _, product in Config.DeveloperProducts do
		if product.ProductId == productId then
			return "Pearls", product
		end
	end
	if Config.Premium.MonthlyPassProductId == productId then
		return "Monthly", Config.Premium
	end
	if Config.StarterPack.ProductId == productId then
		return "Starter", Config.StarterPack
	end
	return nil
end

function MonetizationService:OwnsPass(player, key)
	local owned = passOwned[player]
	return owned ~= nil and owned[key] == true
end

function MonetizationService:GetOwnedPasses(player)
	return passOwned[player] or {}
end

function MonetizationService:GetPerks(player)
	return Formulas.passPerks(passOwned[player])
end

function MonetizationService:IsPremium(player)
	if Config.Premium.RobloxPremiumCounts and player.MembershipType == Enum.MembershipType.Premium then
		return true
	end
	if self:OwnsPass(player, "VIP") then
		return true
	end
	local data = services.PlayerService:GetData(player)
	return data ~= nil and (data.MonthlyPassUntil or 0) > os.time()
end

-- Cộng quà vào data. Trả về hàm hoàn tác (dùng khi lưu thất bại).
local function applyGrant(data, kind, def)
	if kind == "Pearls" then
		data.Pearls += def.Pearls
		return function()
			data.Pearls -= def.Pearls
		end, "Pearls"
	elseif kind == "Monthly" then
		local previous = data.MonthlyPassUntil or 0
		data.MonthlyPassUntil = math.max(os.time(), previous) + def.MonthlyPassDays * DAY
		return function()
			data.MonthlyPassUntil = previous
		end, "Monthly"
	end
	-- Gói Khởi Đầu: lần 2 trở đi chỉ bù ngọc
	if data.StarterPackBought then
		data.Pearls += def.DuplicatePearls
		return function()
			data.Pearls -= def.DuplicatePearls
		end, "StarterDuplicate"
	end
	data.StarterPackBought = true
	data.Coins += def.Coins
	data.Pearls += def.Pearls
	for itemId, count in def.Items do
		data.Inventory[itemId] = (data.Inventory[itemId] or 0) + count
	end
	return function()
		data.StarterPackBought = false
		data.Coins -= def.Coins
		data.Pearls -= def.Pearls
		for itemId, count in def.Items do
			local left = (data.Inventory[itemId] or 0) - count
			data.Inventory[itemId] = if left > 0 then left else nil
		end
	end,
		"Starter"
end

local function thank(player, result, def)
	local playerService = services.PlayerService
	local L = playerService:Lang(player)
	if result == "Pearls" then
		playerService:NotifyT(player, "Rare", "Server.ThanksPearls", def.Pearls)
	elseif result == "Monthly" then
		local data = playerService:GetData(player)
		local days = math.ceil(((data and data.MonthlyPassUntil or 0) - os.time()) / DAY)
		playerService:Notify(
			player,
			L.t(
				"Server.MonthlyPassActivated",
				L.field(def, "MonthlyPassName"),
				days,
				Config.Training.DailyPremium
			),
			"Rare"
		)
	elseif result == "Starter" then
		playerService:Notify(player, L.t("Server.StarterPackThanks", L.name(def)), "Rare")
	else
		playerService:NotifyT(player, "Rare", "Server.StarterPackDuplicate", def.DuplicatePearls)
	end
end

local function grantAndSave(player, receiptInfo, kind, def)
	local dataService = services.DataService
	local profile = dataService:GetProfile(player)
	if not profile or not profile.CanSave or profile.Released then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = profile.Data
	if table.find(data.Receipts, receiptInfo.PurchaseId) then
		-- Đã cộng và đã lưu ở lần gọi trước (lưu lỗi thì receipt đã bị gỡ ra)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local undo, result = applyGrant(data, kind, def)
	table.insert(data.Receipts, receiptInfo.PurchaseId)
	local trimmed = {}
	while #data.Receipts > MAX_RECEIPTS do
		table.insert(trimmed, table.remove(data.Receipts, 1))
	end

	local savedOk, saved = pcall(dataService.SaveProfile, dataService, player)
	if not savedOk or not saved then
		-- Lưu thất bại: hoàn tác để Roblox gọi lại sau, tránh cộng mà không lưu
		undo()
		local index = table.find(data.Receipts, receiptInfo.PurchaseId)
		if index then
			table.remove(data.Receipts, index)
		end
		for i = #trimmed, 1, -1 do
			table.insert(data.Receipts, 1, trimmed[i])
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	services.PlayerService:Changed(player)
	thank(player, result, def)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- Gán cho MarketplaceService.ProcessReceipt (để công khai cho kiểm thử)
function MonetizationService.ProcessReceipt(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player or not player.Parent then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local kind, def = MonetizationService.findProduct(receiptInfo.ProductId)
	if not kind then
		warn("[Monetization] ProductId chưa khai báo trong Config: " .. tostring(receiptInfo.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = receiptInfo.PurchaseId
	if processing[purchaseId] then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	processing[purchaseId] = true
	local ok, decision = pcall(grantAndSave, player, receiptInfo, kind, def)
	processing[purchaseId] = nil
	if not ok then
		warn(
			"[Monetization] Lỗi xử lý giao dịch " .. tostring(purchaseId) .. ": " .. tostring(decision)
		)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return decision
end

-- Tên có nhãn VIP: attribute "VIP" (client tô màu khung chat) + tiền tố trên đầu nhân vật
local function applyVipLook(player, character)
	local isVip = MonetizationService:OwnsPass(player, "VIP")
	player:SetAttribute("VIP", isVip)
	character = character or player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local prefix = "[" .. Config.GamePasses.VIP.Tag .. "] "
		humanoid.DisplayName = if isVip then prefix .. player.DisplayName else player.DisplayName
	end
end

local function setOwned(player, key, owns)
	local owned = passOwned[player]
	if not owned or owned[key] == owns then
		return false
	end
	owned[key] = owns or nil
	services.PlayerService:Changed(player, true)
	if key == "VIP" then
		applyVipLook(player)
	end
	return true
end

local function refreshPasses(player)
	passOwned[player] = passOwned[player] or {}
	for _, key in Config.GamePassOrder do
		local passId = MonetizationService.passId(key)
		if passId ~= 0 then
			for attempt = 1, 3 do
				local ok, owns =
					pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId)
				if ok then
					setOwned(player, key, owns == true)
					break
				end
				task.wait(attempt)
			end
		end
	end
end

function MonetizationService:Init(allServices)
	services = allServices
end

function MonetizationService:Start()
	MarketplaceService.ProcessReceipt = MonetizationService.ProcessReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		local key = passKeyFromId(passId)
		if not purchased or not key or not passOwned[player] then
			return
		end
		if setOwned(player, key, true) then
			local pass = Config.GamePasses[key]
			local L = services.PlayerService:Lang(player)
			local text = if key == "VIP"
				then L.t(
					"Server.VipUnlocked",
					L.field(Config.Premium, "VipName"),
					Config.Training.DailyPremium
				)
				else L.t("Server.PassUnlocked", L.name(pass))
			services.PlayerService:Notify(player, text, "Rare")
		end
	end)
	Players.PlayerMembershipChanged:Connect(function(player)
		services.PlayerService:Changed(player)
	end)
	local function onPlayerAdded(player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid", 10)
			applyVipLook(player, character)
		end)
		refreshPasses(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		passOwned[player] = nil
	end)
end

return MonetizationService
