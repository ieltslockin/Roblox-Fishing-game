-- CraftingController: cửa sổ Bàn Chế Tạo & Thớt Mổ Cá (tới gần bàn và nhấn F),
-- cùng hiệu ứng phía client khi thu hoạch ở nhà xí / ruộng lúa mì và cutscene "đi cầu".
-- Thiếu nguyên liệu? Mỗi hàng có nút 📍 dịch chuyển thẳng tới nơi lấy:
--   Phân Thải -> nhà xí, Lúa Mì -> ruộng lúa, Nguyên liệu cấp N -> bãi câu có cá độ hiếm N.

local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local CraftData = require(Shared.CraftData)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local CraftingController = {}

local ctx
local window, tabs, list
local TABS = {
	{ Id = "GroundBait", Key = "Crafting.TabGroundBait" },
	{ Id = "Bait", Key = "Crafting.TabBait" },
	{ Id = "Gut", Key = "Crafting.TabGut" },
	{ Id = "Materials", Key = "Crafting.TabMaterials" },
}
-- Tên tab cũ (tiếng Việt) vẫn mở được
local LEGACY_TABS = {
	["Mồi nền"] = "GroundBait",
	["Mồi câu"] = "Bait",
	["Mổ cá"] = "Gut",
	["Nguyên liệu"] = "Materials",
}

local function count(itemId)
	return ctx.StateController:ItemCount(itemId)
end

local function itemName(itemId)
	local item = ItemData.ById[itemId]
	return item and Locale.N(item) or itemId
end

-- ===== Đi lấy nguyên liệu =====
-- Trả về nút 📍 cho một nguyên liệu (nil nếu không có nơi lấy, vd. đồ mua ở tiệm)
local function sourceButton(itemId, width)
	local item = ItemData.ById[itemId]
	if not item then
		return nil
	end
	local text, destination, arg
	if itemId == "Waste" then
		text, destination = Locale.T("Teleport.GoGetWaste"), "Outhouse"
	elseif itemId == "Wheat" then
		text, destination = Locale.T("Teleport.GoGetWheat"), "Wheat"
	elseif item.Type == "Material" and item.Tier then
		text, destination, arg =
			Locale.T("Teleport.GoGetMaterial", Locale.N(Rarities[item.Tier])), "Fishing", item.Tier
	else
		return nil
	end
	return {
		Text = text,
		Width = width or 170,
		Color = Theme.Accent,
		OnClick = function()
			ctx.TeleportController:Go(destination, arg)
		end,
	}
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
	UIKit.infoRow(
		list,
		order,
		Locale.T("Crafting.QualityInfo", percent(fine), percent(perfect)),
		Theme.SubText
	)
end

local function recipeRows(outputType)
	qualityInfoRow(1)
	local order = 1
	for _, recipe in CraftData.List do
		local output = ItemData.ById[recipe.Output.ItemId]
		if output and output.Type == outputType then
			order += 1
			local inputs = {}
			local firstMissing
			for _, input in recipe.Inputs do
				local have = count(input.ItemId)
				table.insert(
					inputs,
					Locale.T(
						"Crafting.RecipeInput",
						input.Count,
						itemName(input.ItemId),
						Util.formatNumber(have)
					)
				)
				if have < input.Count and not firstMissing and sourceButton(input.ItemId) then
					firstMissing = input.ItemId
				end
			end
			local possible = maxCraftable(recipe)
			local details = {}
			if output.Luck then
				table.insert(details, Locale.T("Crafting.DetailLuck", output.Luck))
			end
			if output.MaxFishTier then
				local minTier = Formulas.catchTierRange(10, output.MaxFishTier)
				table.insert(
					details,
					Locale.T(
						"Crafting.DetailTierRange",
						Locale.N(Rarities[minTier]),
						Locale.N(Rarities[output.MaxFishTier])
					)
				)
			end
			local description = Locale.T(
				"Crafting.RecipeDesc",
				table.concat(inputs, " + "),
				recipe.Output.Count,
				table.concat(details, " • ")
			)
			local buttons = {}
			if possible < 1 and firstMissing then
				-- Thiếu nguyên liệu: nút 📍 tới nơi lấy món còn thiếu đầu tiên
				table.insert(buttons, sourceButton(firstMissing, 170))
				table.insert(
					buttons,
					{ Text = Locale.T("Crafting.CraftTimes", 1), Width = 90, Enabled = false }
				)
			else
				for _, times in { 1, 5 } do
					table.insert(buttons, {
						Text = Locale.T("Crafting.CraftTimes", times),
						Width = 85,
						Enabled = possible >= times,
						Color = Theme.Good,
						OnClick = function()
							Net.fireServer("Craft", recipe.Id, times)
						end,
					})
				end
				table.insert(buttons, {
					Text = Locale.T("Common.Max"),
					Width = 85,
					Enabled = possible >= 1,
					OnClick = function()
						Net.fireServer("Craft", recipe.Id, possible)
					end,
				})
			end
			local title = Locale.T(
				"Crafting.RecipeTitle",
				output.Tier or 1,
				Locale.N(output),
				qualityCountText(output.BaseId or output.Id)
			)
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
	UIKit.infoRow(
		list,
		0,
		Locale.T("Crafting.GutInfo", percent(derived().GutBonusChance or 0)),
		Theme.SubText
	)
	UIKit.itemRow(
		list,
		1,
		Locale.T("Crafting.BagRow", #fishes, Config.FishBagCapacity),
		Theme.Accent,
		Locale.T("Crafting.BagRowDesc"),
		{
			{
				Text = Locale.T("Crafting.GutAll"),
				Width = 150,
				Color = Theme.Warn,
				Enabled = #fishes > 0,
				OnClick = function()
					Net.fireServer("GutFish", "ALL")
				end,
			},
		}
	)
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
			UIKit.itemRow(
				list,
				order,
				Locale.T("Crafting.TierRow", Locale.N(rarity), byTier[tier]),
				rarity.Color,
				"→ " .. itemName(ItemData.materialFor(tier)),
				{
					{
						Text = Locale.T("Crafting.GutTier"),
						Width = 110,
						OnClick = function()
							Net.fireServer("GutFish", tier)
						end,
					},
				}
			)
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
			Locale.T("Crafting.FishRow", species and Locale.N(species) or "?", Locale.N(rarity)),
			rarity.Color,
			Locale.T(
				"Crafting.FishDesc",
				fish.Level,
				Util.formatWeight(fish.Weight, Locale.Current),
				Util.formatNumber(price)
			),
			{
				{
					Text = Locale.T("Crafting.GutOne", yield, itemName(ItemData.materialFor(fish.Tier))),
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
	UIKit.infoRow(list, 0, Locale.T("Crafting.MaterialsInfo"), Theme.SubText)
	local order = 0
	for _, itemId in { "Waste", "Wheat" } do
		order += 1
		local item = ItemData.ById[itemId]
		UIKit.itemRow(
			list,
			order,
			Locale.T("Crafting.MaterialRow", Locale.N(item), Util.formatNumber(count(itemId))),
			Theme.Text,
			Locale.D(item),
			{ sourceButton(itemId, 170) }
		)
	end
	for tier = 1, 10 do
		order += 1
		local item = ItemData.ById[ItemData.materialFor(tier)]
		UIKit.itemRow(
			list,
			order,
			Locale.T("Crafting.MaterialTierRow", tier, Locale.N(item), Util.formatNumber(count(item.Id))),
			Rarities[tier].Color,
			Locale.D(item),
			{ sourceButton(item.Id, 230) }
		)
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
	if tab == "GroundBait" then
		UIKit.infoRow(list, 0, Locale.T("Crafting.GroundBaitIntro"), Theme.Accent)
		recipeRows("GroundBait")
	elseif tab == "Bait" then
		UIKit.infoRow(list, 0, Locale.T("Crafting.BaitIntro"), Theme.Accent)
		recipeRows("Bait")
	elseif tab == "Gut" then
		gutRows(data)
	elseif tab == "Materials" then
		materialRows()
	end
	list.CanvasPosition = scroll
end

function CraftingController:Open(tabId)
	window:Open()
	tabs:Select(LEGACY_TABS[tabId or ""] or tabId or tabs.Current)
end

-- ===== Nhà xí: lúc trống, prompt đổi thành "Đi cầu" cho tới khi có phân lại =====
local outhouseToken = 0

local function setPromptAction(prompt, key)
	if not prompt or not prompt:IsA("ProximityPrompt") then
		return
	end
	prompt:SetAttribute("ActionKey", key)
	prompt.ActionText = Locale.T(key or "Common.PromptOuthouseAction")
end

local function markOuthouseEmpty(prompt, seconds)
	outhouseToken += 1
	local token = outhouseToken
	setPromptAction(prompt, "Gather.PromptPoopAction")
	task.delay(seconds, function()
		if token == outhouseToken and prompt.Parent then
			setPromptAction(prompt, nil)
		end
	end)
end

local function onPoop(payload)
	local prompt = payload.Prompt
	local duration = payload.Duration or Config.Gathering.PoopDuration
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = false
		task.delay(duration, function()
			if prompt.Parent then
				prompt.Enabled = true
			end
		end)
	end
	UIKit.closeAllWindows()
	local played = ctx.CutsceneController
		and ctx.CutsceneController:Play("Poop", {
			Duration = duration,
			Outhouse = payload.Outhouse,
			Position = payload.Position,
		})
	if not played then
		-- Chưa có cutscene (bên đồ họa chưa làm) -> chỉ báo bằng chữ
		ctx.HudController:Toast(Locale.T("Gather.PoopFallback", duration), "Info")
	end
end

-- ===== Thu hoạch: ẩn prompt / cây lúa phía client trong lúc chờ hồi =====
local function onWorldEvent(eventName, payload)
	if eventName == "Poop" then
		onPoop(payload)
		return
	end
	if eventName ~= "Harvested" then
		return
	end
	local prompt = payload.Prompt
	if payload.Kind == "Outhouse" then
		-- Nhà xí vẫn bấm được khi trống (để đi cầu), chỉ đổi chữ hành động
		if prompt and prompt:IsA("ProximityPrompt") then
			markOuthouseEmpty(prompt, payload.Cooldown)
		end
		return
	end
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
	window = UIKit.window(ctx.Gui, "Crafting.WindowTitle", 820, 500)
	tabs = UIKit.tabs(window.Content, TABS, function()
		list.CanvasPosition = Vector2.zero
		render()
	end)
	list = UIKit.scroll({
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		Parent = window.Content,
	})
	Net.onClientEvent("World", onWorldEvent)
end

function CraftingController:Start()
	ctx.StateController.Changed:Connect(render)
	Locale.Changed:Connect(render)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt:GetAttribute("Interaction") == "Craft" then
			self:Open()
		end
	end)
end

return CraftingController
