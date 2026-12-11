-- ShopController: cửa sổ tiệm tạp hóa của Ông Tư (mở bằng cách tới gần NPC và nhấn F).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local SkillData = require(Shared.SkillData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local ShopController = {}

local ctx
local window, tabs, list
local TAB_NAMES = { "Cần câu", "Móc câu", "Trang bị", "Mồi & Thuốc", "Bán", "Tinh hoa", "Kỹ năng", "Robux" }

local function price(currency, amount)
	return UIKit.priceText(currency, amount, Util.formatNumber)
end

local function canAfford(data, currency, amount)
	return (data[currency] or 0) >= amount
end

local function statsText(item)
	local parts = {}
	if item.ATK then
		table.insert(parts, "Công +" .. item.ATK)
	end
	if item.ReelPower and item.ReelPower ~= 1 then
		table.insert(parts, string.format("Kéo x%.2f", item.ReelPower))
	end
	if item.TensionResist and item.TensionResist > 0 then
		table.insert(parts, string.format("Chống căng %d%%", math.floor(item.TensionResist * 100 + 0.5)))
	end
	if item.Type == "Hook" then
		table.insert(parts, "Kéo dễ cá tới độ hiếm " .. Rarities[item.Tier].Name)
	end
	if item.Luck then
		table.insert(parts, "May mắn +" .. item.Luck)
	end
	if item.BiteSpeed then
		table.insert(parts, string.format("Cắn nhanh +%d%%", math.floor(item.BiteSpeed * 100 + 0.5)))
	end
	if item.HP and item.HP > 0 then
		table.insert(parts, "Máu +" .. item.HP)
	end
	for _, stat in Config.StatOrder do
		local value = item.Stats and item.Stats[stat]
		if value then
			table.insert(parts, string.format("%s +%d", Config.StatInfo[stat].Name, value))
		end
	end
	return table.concat(parts, " • ")
end

local function itemRow(order, title, titleColor, description, buttons)
	return UIKit.itemRow(list, order, title, titleColor, description, buttons)
end

local function infoRow(order, text, color)
	return UIKit.infoRow(list, order, text, color)
end

local function repairBanner(data)
	local rodId = data.Equipped.Rod
	local rod = rodId and ItemData.ById[rodId]
	if not rod or not data.BrokenRods[rodId] then
		return
	end
	itemRow(-1, "⚠ " .. rod.Name .. " đã GÃY", Theme.Bad, "Sửa cần để tiếp tục câu cá.", {
		{
			Text = if rod.RepairCost > 0 then "Sửa " .. price("Coins", rod.RepairCost) else "Sửa miễn phí",
			Width = 150,
			Color = Theme.Warn,
			Enabled = canAfford(data, "Coins", rod.RepairCost),
			OnClick = function()
				Net.fireServer("RepairRod")
			end,
		},
	})
end

local function gearRows(data, types)
	local order = 0
	for _, item in ItemData.List do
		if table.find(types, item.Type) and ItemData.isSoldInShop(item) then
			order += 1
			local owned = (data.Inventory[item.Id] or 0) > 0
			local equipped = data.Equipped[item.Type] == item.Id
			local button
			if equipped then
				button = { Text = "Đang dùng", Enabled = false }
			elseif owned then
				button = {
					Text = "Trang bị",
					Color = Theme.Good,
					OnClick = function()
						Net.fireServer("EquipItem", item.Id)
					end,
				}
			else
				button = {
					Text = if item.Price == 0 then "Nhận miễn phí" else price(item.Currency, item.Price),
					Enabled = canAfford(data, item.Currency, item.Price),
					Color = if item.Currency == "Pearls" then Color3.fromRGB(120, 80, 190) else nil,
					OnClick = function()
						Net.fireServer("Buy", item.Id, 1)
					end,
				}
			end
			local titleColor = if item.Currency == "Pearls" then Theme.Pearl else Theme.Text
			local title = if item.Tier then string.format("[Cấp %d] %s", item.Tier, item.Name) else item.Name
			itemRow(order, title, titleColor, item.Desc .. "\n" .. statsText(item), { button })
		end
	end
end

local function consumableRows(data)
	infoRow(0, "Mồi nền KHÔNG bán ở tiệm — tự chế tạo ở Bàn Chế Tạo cạnh bãi biển\n(cấp 1: phân thải ở nhà xí + lúa mì ngoài ruộng; cấp 2+: nguyên liệu mổ cá + lúa mì).", Theme.Warn)
	local order = 0
	for _, item in ItemData.List do
		if ItemData.isConsumable(item) and ItemData.isSoldInShop(item) then
			order += 1
			local titleColor = if item.Currency == "Pearls" then Theme.Pearl else Theme.Text
			do
				local have = data.Inventory[item.Id] or 0
				local buttons = {}
				for _, quantity in { 1, 10 } do
					table.insert(buttons, {
						Text = string.format("x%d  %s", quantity, price(item.Currency, item.Price * quantity)),
						Enabled = canAfford(data, item.Currency, item.Price * quantity),
						Color = if item.Currency == "Pearls" then Color3.fromRGB(120, 80, 190) else nil,
						OnClick = function()
							Net.fireServer("Buy", item.Id, quantity)
						end,
					})
				end
				local title = if item.Tier then string.format("[Cấp %d] %s", item.Tier, item.Name) else item.Name
				local description = item.Desc
				local stats = statsText(item)
				if stats ~= "" then
					description ..= "\n" .. stats
				end
				itemRow(order, string.format("%s  (đang có %d)", title, have), titleColor, description, buttons)
			end
		end
	end
end

local function sellRows(data)
	local derived = ctx.StateController:Derived()
	local sellMultiplier = derived and derived.SellMultiplier or 1
	local fishes = table.clone(data.FishBag)
	local total = 0
	for _, fish in fishes do
		local species = FishData.ById[fish.Species]
		fish._Price = species and Formulas.fishPrice(species, fish.Weight, sellMultiplier) or 0
		total += fish._Price
	end
	table.sort(fishes, function(a, b)
		return a._Price > b._Price
	end)
	-- Đồ linh tinh (giày rách...)
	local junkOrder = -2
	for _, item in ItemData.List do
		local have = data.Inventory[item.Id] or 0
		if item.SellPrice and have > 0 then
			itemRow(junkOrder, string.format("%s  x%d", item.Name, have), Theme.SubText, item.Desc, {
				{
					Text = "Bán hết " .. price("Coins", math.floor(item.SellPrice * have * sellMultiplier)),
					Width = 170,
					OnClick = function()
						Net.fireServer("SellItem", item.Id, "ALL")
					end,
				},
			})
		end
	end
	itemRow(0, string.format("Giỏ cá: %d / %d con", #fishes, Config.FishBagCapacity), Theme.Accent, string.format("Tổng giá trị: %s  (Sức Hút: giá x%.2f)\nMuốn lấy nguyên liệu thì mổ cá ở Bàn Chế Tạo thay vì bán", price("Coins", total), sellMultiplier), {
		{
			Text = "Bán tất cả",
			Width = 150,
			Color = Theme.Good,
			Enabled = #fishes > 0,
			OnClick = function()
				Net.fireServer("SellFish", "ALL")
			end,
		},
	})
	for index, fish in fishes do
		local species = FishData.ById[fish.Species]
		local rarity = Rarities[fish.Tier]
		itemRow(index, string.format("%s  [%s]", species and species.Name or "?", rarity.Name), rarity.Color, string.format("Lv.%d • %s", fish.Level, Util.formatWeight(fish.Weight)), {
			{
				Text = "Bán " .. price("Coins", fish._Price),
				Width = 150,
				OnClick = function()
					Net.fireServer("SellFish", fish.Uid)
				end,
			},
		})
	end
end

local function essenceRows(data)
	local essenceCost = Formulas.essenceCost(data.EssenceCount)
	infoRow(0, string.format(
		"Tinh hoa đại dương (NGỌC TRAI): +%d chỉ số mỗi lần — tăng sức mạnh mạnh, giá tăng dần.\nMuốn tăng chỉ số bằng XU: tới Phòng Gym, Võ Đường Quyền Pháp hoặc Chỗ Ngồi Thiền trong thị trấn.",
		Config.EssenceAmount
	), Theme.Pearl)
	local totals = ctx.StateController.State.Totals
	local essenceCap = Config.EssenceMaxPerStat * Config.EssenceAmount
	for index, stat in Config.StatOrder do
		local info = Config.StatInfo[stat]
		local essence = data.Essence[stat] or 0
		local maxed = essence >= essenceCap
		local description = string.format("%s\nTinh hoa %d/%d", info.Desc, essence, essenceCap)
		itemRow(index, string.format("%s %s: %d", info.Icon or "", info.Name, totals[stat] or 0), Theme.Text, description, {
			{
				Text = if maxed then "Tối đa" else "+" .. Config.EssenceAmount .. "  " .. price("Pearls", essenceCost),
				Width = 150,
				Enabled = not maxed and canAfford(data, "Pearls", essenceCost),
				Color = Color3.fromRGB(120, 80, 190),
				OnClick = function()
					Net.fireServer("BuyEssence", stat)
				end,
			},
		})
	end
end

local function skillRows(data)
	for index, skill in SkillData.List do
		local level = data.SkillLevels[skill.Id] or 1
		local locked = data.Level < skill.UnlockLevel
		local button
		if locked then
			button = { Text = "Mở ở cấp " .. skill.UnlockLevel, Enabled = false }
		elseif level >= Config.SkillMaxLevel then
			button = { Text = "Tối đa", Enabled = false }
		else
			local cost = Formulas.skillUpgradeCost(skill.Id, level)
			button = {
				Text = "Nâng cấp " .. price("Coins", cost),
				Width = 160,
				Enabled = canAfford(data, "Coins", cost),
				OnClick = function()
					Net.fireServer("UpgradeSkill", skill.Id)
				end,
			}
		end
		local bonus = math.floor((Formulas.skillLevelMultiplier(level) - 1) * 100 + 0.5)
		itemRow(index, string.format("[%d] %s — cấp %d/%d", index, skill.Name, level, Config.SkillMaxLevel), Theme.Text, string.format("%s (hiệu quả +%d%%)", skill.Desc, bonus), { button })
	end
end

local function pearlRows()
	infoRow(0, "Ngọc trai là tiền cứng (tăng sức mạnh mạnh): cần & móc cấp 8-10, giáp/bùa cao cấp, Tinh hoa (+5 chỉ số).\nNhận miễn phí qua nhiệm vụ, mỗi 5 cấp, hoặc khi câu được cá từ độ hiếm Truyền Thuyết trở lên.", Theme.Pearl)
	local any = false
	for index, product in Config.DeveloperProducts do
		if product.ProductId ~= 0 then
			any = true
			itemRow(index, product.Name, Theme.Pearl, string.format("+%d ngọc trai", product.Pearls), {
				{
					Text = "Mua bằng Robux",
					Width = 160,
					Color = Color3.fromRGB(40, 160, 90),
					OnClick = function()
						MarketplaceService:PromptProductPurchase(Players.LocalPlayer, product.ProductId)
					end,
				},
			})
		end
	end
	if not any then
		infoRow(10, "Gói ngọc trai bằng Robux chưa mở bán (chủ game cần điền ProductId trong Config.DeveloperProducts).")
	end

	-- Premium: tăng số buổi tập luyện mỗi ngày
	local state = ctx.StateController.State
	local data = state and state.Data
	local premiumText = string.format(
		"PREMIUM: tập luyện %d lần/ngày thay vì %d. Có Premium nếu: có Roblox Premium, sở hữu %s, hoặc %s còn hạn.",
		Config.Training.DailyPremium,
		Config.Training.DailyFree,
		Config.Premium.VipName,
		Config.Premium.MonthlyPassName
	)
	if state and state.Premium then
		local remaining = (data and data.MonthlyPassUntil or 0) - workspace:GetServerTimeNow()
		premiumText ..= if remaining > 0 then string.format("\n✅ Bạn đang có Premium (gói tháng còn %d ngày).", math.ceil(remaining / 86400)) else "\n✅ Bạn đang có Premium."
	end
	infoRow(20, premiumText, Theme.Accent)
	if Config.Premium.MonthlyPassProductId ~= 0 then
		itemRow(21, Config.Premium.MonthlyPassName, Theme.Accent, string.format("+%d ngày Premium (mua thêm để cộng dồn)", Config.Premium.MonthlyPassDays), {
			{
				Text = "Mua bằng Robux",
				Width = 160,
				Color = Color3.fromRGB(40, 160, 90),
				OnClick = function()
					MarketplaceService:PromptProductPurchase(Players.LocalPlayer, Config.Premium.MonthlyPassProductId)
				end,
			},
		})
	end
	if Config.Premium.VipGamePassId ~= 0 then
		itemRow(22, Config.Premium.VipName, Theme.Accent, "Premium vĩnh viễn (Game Pass)", {
			{
				Text = "Mua bằng Robux",
				Width = 160,
				Color = Color3.fromRGB(40, 160, 90),
				OnClick = function()
					MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, Config.Premium.VipGamePassId)
				end,
			},
		})
	end
end

local function render()
	if not window or not window:IsOpen() then
		return
	end
	local data = ctx.StateController:Data()
	if not data then
		return
	end
	local scroll = list.CanvasPosition
	UIKit.clear(list)
	repairBanner(data)
	local tab = tabs.Current
	if tab == "Cần câu" then
		gearRows(data, { "Rod" })
	elseif tab == "Móc câu" then
		infoRow(0, "Móc câu yếu hơn độ hiếm của cá thì cá giãy mạnh hơn nhiều khi kéo. Móc tốt còn giúp dây chịu căng hơn.")
		gearRows(data, { "Hook" })
	elseif tab == "Trang bị" then
		gearRows(data, { "Armor", "Charm" })
	elseif tab == "Mồi & Thuốc" then
		consumableRows(data)
	elseif tab == "Bán" then
		sellRows(data)
	elseif tab == "Tinh hoa" then
		essenceRows(data)
	elseif tab == "Kỹ năng" then
		skillRows(data)
	elseif tab == "Robux" then
		pearlRows()
	end
	list.CanvasPosition = scroll
end

function ShopController:Open(tabName)
	window:Open()
	tabs:Select(tabName or tabs.Current)
end

function ShopController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "🏪 Tiệm Tạp Hóa Ông Tư", 880, 520)
	tabs = UIKit.tabs(window.Content, TAB_NAMES, function()
		list.CanvasPosition = Vector2.zero
		render()
	end)
	list = UIKit.scroll({ Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 1, -40), Parent = window.Content })
end

function ShopController:Start()
	ctx.StateController.Changed:Connect(render)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("Interaction") == "Shop" then
			self:Open()
		end
	end)
end

return ShopController
