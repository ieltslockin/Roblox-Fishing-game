-- ShopController: cửa sổ tiệm tạp hóa của Ông Tư (mở bằng cách tới gần NPC và nhấn F).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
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
local TAB_ENTRIES = {
	{ Id = "Rod", Key = "Shop.TabRod" },
	{ Id = "Hook", Key = "Shop.TabHook" },
	{ Id = "Gear", Key = "Shop.TabGear" },
	{ Id = "Consumables", Key = "Shop.TabConsumables" },
	{ Id = "Sell", Key = "Shop.TabSell" },
	{ Id = "Essence", Key = "Shop.TabEssence" },
	{ Id = "Skills", Key = "Shop.TabSkills" },
	{ Id = "Robux", Key = "Shop.TabRobux" },
}

local function price(currency, amount)
	return UIKit.priceText(currency, amount, Util.formatNumber)
end

local function canAfford(data, currency, amount)
	return (data[currency] or 0) >= amount
end

local function statsText(item)
	local parts = {}
	if item.ATK then
		table.insert(parts, Locale.T("Shop.StatAtk", item.ATK))
	end
	if item.ReelPower and item.ReelPower ~= 1 then
		table.insert(parts, Locale.T("Shop.StatReel", item.ReelPower))
	end
	if item.TensionResist and item.TensionResist > 0 then
		table.insert(parts, Locale.T("Shop.StatTension", math.floor(item.TensionResist * 100 + 0.5)))
	end
	if item.Type == "Hook" then
		table.insert(parts, Locale.T("Shop.StatHook", Locale.N(Rarities[item.Tier])))
	end
	if item.Luck then
		table.insert(parts, Locale.T("Shop.StatLuck", item.Luck))
	end
	if item.BiteSpeed then
		table.insert(parts, Locale.T("Shop.StatBite", math.floor(item.BiteSpeed * 100 + 0.5)))
	end
	if item.HP and item.HP > 0 then
		table.insert(parts, Locale.T("Shop.StatHP", item.HP))
	end
	for _, stat in Config.StatOrder do
		local value = item.Stats and item.Stats[stat]
		if value then
			table.insert(parts, Locale.T("Shop.StatBonus", Locale.N(Config.StatInfo[stat]), value))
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
	itemRow(-1, Locale.T("Shop.RodBroken", Locale.N(rod)), Theme.Bad, Locale.T("Shop.RodBrokenDesc"), {
		{
			Text = if rod.RepairCost > 0
				then Locale.T("Shop.Repair", price("Coins", rod.RepairCost))
				else Locale.T("Shop.RepairFree"),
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
				button = { Text = Locale.T("Shop.InUse"), Enabled = false }
			elseif owned then
				button = {
					Text = Locale.T("Shop.Equip"),
					Color = Theme.Good,
					OnClick = function()
						Net.fireServer("EquipItem", item.Id)
					end,
				}
			else
				button = {
					Text = if item.Price == 0
						then Locale.T("Shop.GetFree")
						else price(item.Currency, item.Price),
					Enabled = canAfford(data, item.Currency, item.Price),
					Color = if item.Currency == "Pearls" then Color3.fromRGB(120, 80, 190) else nil,
					OnClick = function()
						Net.fireServer("Buy", item.Id, 1)
					end,
				}
			end
			local titleColor = if item.Currency == "Pearls" then Theme.Pearl else Theme.Text
			local title = if item.Tier
				then Locale.T("Shop.TierName", item.Tier, Locale.N(item))
				else Locale.N(item)
			itemRow(order, title, titleColor, Locale.D(item) .. "\n" .. statsText(item), { button })
		end
	end
end

local function consumableRows(data)
	infoRow(0, Locale.T("Shop.GroundBaitNote"), Theme.Warn)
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
						Text = Locale.T(
							"Shop.BuyQuantity",
							quantity,
							price(item.Currency, item.Price * quantity)
						),
						Enabled = canAfford(data, item.Currency, item.Price * quantity),
						Color = if item.Currency == "Pearls" then Color3.fromRGB(120, 80, 190) else nil,
						OnClick = function()
							Net.fireServer("Buy", item.Id, quantity)
						end,
					})
				end
				local title = if item.Tier
					then Locale.T("Shop.TierName", item.Tier, Locale.N(item))
					else Locale.N(item)
				local description = Locale.D(item)
				local stats = statsText(item)
				if stats ~= "" then
					description ..= "\n" .. stats
				end
				itemRow(order, Locale.T("Shop.OwnedTitle", title, have), titleColor, description, buttons)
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
			itemRow(
				junkOrder,
				Locale.T("Shop.ItemCount", Locale.N(item), have),
				Theme.SubText,
				Locale.D(item),
				{
					{
						Text = Locale.T(
							"Shop.SellAll",
							price("Coins", math.floor(item.SellPrice * have * sellMultiplier))
						),
						Width = 170,
						OnClick = function()
							Net.fireServer("SellItem", item.Id, "ALL")
						end,
					},
				}
			)
		end
	end
	itemRow(
		0,
		Locale.T("Shop.BasketTitle", #fishes, Config.FishBagCapacity),
		Theme.Accent,
		Locale.T("Shop.BasketDesc", price("Coins", total), sellMultiplier),
		{
			{
				Text = Locale.T("Shop.SellEverything"),
				Width = 150,
				Color = Theme.Good,
				Enabled = #fishes > 0,
				OnClick = function()
					Net.fireServer("SellFish", "ALL")
				end,
			},
		}
	)
	for index, fish in fishes do
		local species = FishData.ById[fish.Species]
		local rarity = Rarities[fish.Tier]
		itemRow(
			index,
			Locale.T("Shop.FishRowTitle", species and Locale.N(species) or "?", Locale.N(rarity)),
			rarity.Color,
			Locale.T("Shop.FishRowDesc", fish.Level, Util.formatWeight(fish.Weight, Locale.Current)),
			{
				{
					Text = Locale.T("Shop.Sell", price("Coins", fish._Price)),
					Width = 150,
					OnClick = function()
						Net.fireServer("SellFish", fish.Uid)
					end,
				},
			}
		)
	end
end

local function essenceRows(data)
	local essenceCost = Formulas.essenceCost(data.EssenceCount)
	infoRow(0, Locale.T("Shop.EssenceInfo", Config.EssenceAmount), Theme.Pearl)
	local totals = ctx.StateController.State.Totals
	local essenceCap = Config.EssenceMaxPerStat * Config.EssenceAmount
	for index, stat in Config.StatOrder do
		local info = Config.StatInfo[stat]
		local essence = data.Essence[stat] or 0
		local maxed = essence >= essenceCap
		local description = Locale.T("Shop.EssenceStatDesc", Locale.D(info), essence, essenceCap)
		itemRow(
			index,
			Locale.T("Shop.EssenceStatTitle", info.Icon or "", Locale.N(info), totals[stat] or 0),
			Theme.Text,
			description,
			{
				{
					Text = if maxed
						then Locale.T("Shop.MaxedOut")
						else Locale.T(
							"Shop.EssenceBuy",
							Config.EssenceAmount,
							price("Pearls", essenceCost)
						),
					Width = 150,
					Enabled = not maxed and canAfford(data, "Pearls", essenceCost),
					Color = Color3.fromRGB(120, 80, 190),
					OnClick = function()
						Net.fireServer("BuyEssence", stat)
					end,
				},
			}
		)
	end
end

local function skillRows(data)
	for index, skill in SkillData.List do
		local level = data.SkillLevels[skill.Id] or 1
		local locked = data.Level < skill.UnlockLevel
		local button
		if locked then
			button = { Text = Locale.T("Shop.SkillUnlock", skill.UnlockLevel), Enabled = false }
		elseif level >= Config.SkillMaxLevel then
			button = { Text = Locale.T("Shop.MaxedOut"), Enabled = false }
		else
			local cost = Formulas.skillUpgradeCost(skill.Id, level)
			button = {
				Text = Locale.T("Shop.SkillUpgrade", price("Coins", cost)),
				Width = 160,
				Enabled = canAfford(data, "Coins", cost),
				OnClick = function()
					Net.fireServer("UpgradeSkill", skill.Id)
				end,
			}
		end
		local bonus = math.floor((Formulas.skillLevelMultiplier(level) - 1) * 100 + 0.5)
		itemRow(
			index,
			Locale.T("Shop.SkillTitle", index, Locale.N(skill), level, Config.SkillMaxLevel),
			Theme.Text,
			Locale.T("Shop.SkillDesc", Locale.D(skill), bonus),
			{ button }
		)
	end
end

local function pearlRows()
	infoRow(0, Locale.T("Shop.PearlInfo"), Theme.Pearl)
	local any = false
	for index, product in Config.DeveloperProducts do
		if product.ProductId ~= 0 then
			any = true
			itemRow(index, Locale.N(product), Theme.Pearl, Locale.T("Shop.PearlPack", product.Pearls), {
				{
					Text = Locale.T("Shop.BuyRobux"),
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
		infoRow(10, Locale.T("Shop.NoProducts"))
	end

	-- Premium: tăng số buổi tập luyện mỗi ngày
	local state = ctx.StateController.State
	local data = state and state.Data
	local premiumText = Locale.T(
		"Shop.PremiumInfo",
		Config.Training.DailyPremium,
		Config.Training.DailyFree,
		Locale.F(Config.Premium, "VipName"),
		Locale.F(Config.Premium, "MonthlyPassName")
	)
	if state and state.Premium then
		local remaining = (data and data.MonthlyPassUntil or 0) - workspace:GetServerTimeNow()
		premiumText ..= if remaining > 0
			then Locale.T("Shop.PremiumActiveDays", math.ceil(remaining / 86400))
			else Locale.T("Shop.PremiumActive")
	end
	infoRow(20, premiumText, Theme.Accent)
	if Config.Premium.MonthlyPassProductId ~= 0 then
		itemRow(
			21,
			Locale.F(Config.Premium, "MonthlyPassName"),
			Theme.Accent,
			Locale.T("Shop.MonthlyDesc", Config.Premium.MonthlyPassDays),
			{
				{
					Text = Locale.T("Shop.BuyRobux"),
					Width = 160,
					Color = Color3.fromRGB(40, 160, 90),
					OnClick = function()
						MarketplaceService:PromptProductPurchase(
							Players.LocalPlayer,
							Config.Premium.MonthlyPassProductId
						)
					end,
				},
			}
		)
	end
	if Config.Premium.VipGamePassId ~= 0 then
		itemRow(22, Locale.F(Config.Premium, "VipName"), Theme.Accent, Locale.T("Shop.VipDesc"), {
			{
				Text = Locale.T("Shop.BuyRobux"),
				Width = 160,
				Color = Color3.fromRGB(40, 160, 90),
				OnClick = function()
					MarketplaceService:PromptGamePassPurchase(
						Players.LocalPlayer,
						Config.Premium.VipGamePassId
					)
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
	if tab == "Rod" then
		gearRows(data, { "Rod" })
	elseif tab == "Hook" then
		infoRow(0, Locale.T("Shop.HookHint"))
		gearRows(data, { "Hook" })
	elseif tab == "Gear" then
		gearRows(data, { "Armor", "Charm" })
	elseif tab == "Consumables" then
		consumableRows(data)
	elseif tab == "Sell" then
		sellRows(data)
	elseif tab == "Essence" then
		essenceRows(data)
	elseif tab == "Skills" then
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
	window = UIKit.window(ctx.Gui, "Shop.Title", 880, 520)
	tabs = UIKit.tabs(window.Content, TAB_ENTRIES, function()
		list.CanvasPosition = Vector2.zero
		render()
	end)
	list = UIKit.scroll({
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		Parent = window.Content,
	})
end

function ShopController:Start()
	ctx.StateController.Changed:Connect(render)
	Locale.Changed:Connect(render)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("Interaction") == "Shop" then
			self:Open()
		end
	end)
end

return ShopController
