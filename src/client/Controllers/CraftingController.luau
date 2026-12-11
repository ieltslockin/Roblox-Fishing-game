-- CraftingController: cửa sổ Bàn Chế Tạo & Thớt Mổ Cá (tới gần bàn và nhấn F),
-- cùng hiệu ứng phía client khi thu hoạch ở nhà xí / ruộng lúa mì.

local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local CraftData = require(Shared.CraftData)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local CraftingController = {}

local ctx
local window, tabs, list
local TAB_NAMES = { "Mồi nền", "Mồi câu", "Mổ cá", "Nguyên liệu" }

local function count(itemId)
	return ctx.StateController:ItemCount(itemId)
end

local function itemName(itemId)
	local item = ItemData.ById[itemId]
	return item and item.Name or itemId
end

-- ===== Chế tạo =====
local function maxCraftable(recipe)
	local possible = math.huge
	for _, input in recipe.Inputs do
		possible = math.min(possible, math.floor(count(input.ItemId) / input.Count))
	end
	return possible
end

-- Số lượng đang có của một món, tách theo chất lượng: "12 (★3, ★★1)"
local function qualityCountText(baseId)
	local parts = {}
	local total = 0
	for quality in ItemData.Qualities do
		local have = count(ItemData.qualityVariant(baseId, quality))
		total += have
		if quality > 1 and have > 0 then
			table.insert(parts, string.format("%s%d", string.rep("★", quality - 1), have))
		end
	end
	if #parts == 0 then
		return Util.formatNumber(total)
	end
	return string.format("%s (%s)", Util.formatNumber(total), table.concat(parts, ", "))
end

local function derived()
	return ctx.StateController:Derived() or {}
end

local function percent(value)
	return string.format("%.1f%%", value * 100)
end

local function qualityInfoRow(order)
	local fine, perfect = Formulas.craftQualityChances(derived().Luck or 0)
	UIKit.infoRow(list, order, string.format(
		"Mỗi món chế tạo có cơ hội ra chất lượng cao (nhờ MAY MẮN): ★ Tốt %s  •  ★★ Hoàn Hảo %s. Hàng ★ có may mắn, tốc độ cắn câu (và thời gian bọt nước) cao hơn.",
		percent(fine),
		percent(perfect)
	), Theme.SubText)
end

local function recipeRows(outputType)
	qualityInfoRow(1)
	local order = 1
	for _, recipe in CraftData.List do
		local output = ItemData.ById[recipe.Output.ItemId]
		if output and output.Type == outputType then
			order += 1
			local inputs = {}
			for _, input in recipe.Inputs do
				local have = count(input.ItemId)
				table.insert(inputs, string.format("%d %s (có %s)", input.Count, itemName(input.ItemId), Util.formatNumber(have)))
			end
			local possible = maxCraftable(recipe)
			local details = {}
			if output.Luck then
				table.insert(details, "May mắn +" .. output.Luck)
			end
			if output.MaxFishTier then
				table.insert(details, "Kéo cá tới " .. Rarities[output.MaxFishTier].Name)
			end
			local description = string.format("Cần: %s → được %d\n%s", table.concat(inputs, " + "), recipe.Output.Count, table.concat(details, " • "))
			local buttons = {}
			for _, times in { 1, 5 } do
				table.insert(buttons, {
					Text = string.format("Chế x%d", times),
					Width = 90,
					Enabled = possible >= times,
					Color = Theme.Good,
					OnClick = function()
						Net.fireServer("Craft", recipe.Id, times)
					end,
				})
			end
			table.insert(buttons, {
				Text = "Tối đa",
				Width = 80,
				Enabled = possible >= 1,
				OnClick = function()
					Net.fireServer("Craft", recipe.Id, possible)
				end,
			})
			local title = string.format("[Cấp %d] %s  (có %s)", output.Tier or 1, output.Name, qualityCountText(output.BaseId or output.Id))
			UIKit.itemRow(list, order, title, Rarities[output.Tier or 1].Color, description, buttons)
		end
	end
end

-- ===== Mổ cá =====
local function gutRows(data)
	local sellMultiplier = derived().SellMultiplier or 1
	local fishes = table.clone(data.FishBag)
	table.sort(fishes, function(a, b)
		if a.Tier ~= b.Tier then
			return a.Tier > b.Tier
		end
		return a.Weight > b.Weight
	end)
	UIKit.infoRow(list, 0, string.format(
		"Mổ cá biến cá trong giỏ thành NGUYÊN LIỆU cùng cấp với độ hiếm của cá (cá to hơn trung bình cho 2 nguyên liệu).\nSỨC HÚT: %s cơ hội được thêm 1 nguyên liệu mỗi con. Nguyên liệu cấp N dùng chế mồi nền và mồi câu cấp N+1.",
		percent(derived().GutBonusChance or 0)
	), Theme.SubText)
	UIKit.itemRow(list, 1, string.format("Giỏ cá: %d / %d con", #fishes, Config.FishBagCapacity), Theme.Accent, "Mổ toàn bộ giỏ cá một lần.", {
		{
			Text = "🔪 Mổ tất cả",
			Width = 150,
			Color = Theme.Warn,
			Enabled = #fishes > 0,
			OnClick = function()
				Net.fireServer("GutFish", "ALL")
			end,
		},
	})
	-- Mổ nhanh theo độ hiếm
	local byTier = {}
	for _, fish in fishes do
		byTier[fish.Tier] = (byTier[fish.Tier] or 0) + 1
	end
	local order = 2
	for tier = 10, 1, -1 do
		if byTier[tier] then
			order += 1
			local rarity = Rarities[tier]
			UIKit.itemRow(list, order, string.format("Tất cả cá %s (%d con)", rarity.Name, byTier[tier]), rarity.Color, "→ " .. itemName(ItemData.materialFor(tier)), {
				{
					Text = "Mổ hết",
					Width = 110,
					OnClick = function()
						Net.fireServer("GutFish", tier)
					end,
				},
			})
		end
	end
	for index, fish in fishes do
		local species = FishData.ById[fish.Species]
		local rarity = Rarities[fish.Tier]
		local yield = species and Formulas.gutYield(species, fish.Weight) or 1
		local price = species and Formulas.fishPrice(species, fish.Weight, sellMultiplier) or 0
		UIKit.itemRow(
			list,
			100 + index,
			string.format("%s  [%s]", species and species.Name or "?", rarity.Name),
			rarity.Color,
			string.format("Lv.%d • %s • bán được %s xu", fish.Level, Util.formatWeight(fish.Weight), Util.formatNumber(price)),
			{
				{
					Text = string.format("Mổ → %d %s", yield, itemName(ItemData.materialFor(fish.Tier))),
					Width = 250,
					OnClick = function()
						Net.fireServer("GutFish", fish.Uid)
					end,
				},
			}
		)
	end
end

local function materialRows()
	UIKit.infoRow(list, 0, "Phân Thải: thu ở NHÀ XÍ cuối làng.  Lúa Mì: gặt ở RUỘNG LÚA MÌ cạnh nhà xí.\nNguyên liệu cấp 1-10: mổ cá có độ hiếm tương ứng.", Theme.SubText)
	local order = 0
	for _, itemId in { "Waste", "Wheat" } do
		order += 1
		local item = ItemData.ById[itemId]
		UIKit.itemRow(list, order, string.format("%s  x%s", item.Name, Util.formatNumber(count(itemId))), Theme.Text, item.Desc, {})
	end
	for tier = 1, 10 do
		order += 1
		local item = ItemData.ById[ItemData.materialFor(tier)]
		UIKit.itemRow(list, order, string.format("[Cấp %d] %s  x%s", tier, item.Name, Util.formatNumber(count(item.Id))), Rarities[tier].Color, item.Desc or "", {})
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
	local tab = tabs.Current
	if tab == "Mồi nền" then
		UIKit.infoRow(list, 0, "Rải mồi nền (G) tạo BỌT NƯỚC; chỉ thả câu vào bọt nước mới câu được cá. Mồi nền cấp càng cao kéo được cá càng hiếm.", Theme.Accent)
		recipeRows("GroundBait")
	elseif tab == "Mồi câu" then
		UIKit.infoRow(list, 0, "Mồi câu gắn lên cần (R). Mồi xịn tăng may mắn và giúp cá cắn nhanh hơn. Mồi câu cũng mua được ở tiệm Ông Tư.", Theme.Accent)
		recipeRows("Bait")
	elseif tab == "Mổ cá" then
		gutRows(data)
	elseif tab == "Nguyên liệu" then
		materialRows()
	end
	list.CanvasPosition = scroll
end

function CraftingController:Open(tabName)
	window:Open()
	tabs:Select(tabName or tabs.Current)
end

-- ===== Thu hoạch: ẩn prompt / cây lúa phía client trong lúc chờ hồi =====
local function onWorldEvent(eventName, payload)
	if eventName ~= "Harvested" then
		return
	end
	local prompt = payload.Prompt
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = false
		task.delay(payload.Cooldown, function()
			if prompt.Parent then
				prompt.Enabled = true
			end
		end)
	end
	local target = payload.Target
	if target and target:IsA("Model") then
		local hidden = {}
		for _, part in target:GetDescendants() do
			if part:IsA("BasePart") and part.Name == "Ear" then
				hidden[part] = part.Transparency
				part.Transparency = 1
			end
		end
		task.delay(payload.Cooldown, function()
			for part, transparency in hidden do
				if part.Parent then
					part.Transparency = transparency
				end
			end
		end)
	end
end

function CraftingController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "🔨 Bàn Chế Tạo & Thớt Mổ Cá", 820, 500)
	tabs = UIKit.tabs(window.Content, TAB_NAMES, function()
		list.CanvasPosition = Vector2.zero
		render()
	end)
	list = UIKit.scroll({ Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 1, -40), Parent = window.Content })
	Net.onClientEvent("World", onWorldEvent)
end

function CraftingController:Start()
	ctx.StateController.Changed:Connect(render)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("Interaction") == "Craft" then
			self:Open()
		end
	end)
end

return CraftingController
