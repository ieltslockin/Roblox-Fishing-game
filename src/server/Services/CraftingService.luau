-- CraftingService: thu thập nguyên liệu, mổ cá và chế tạo.
--   - Nhà xí (tag "Outhouse"): thu Phân Thải, hồi lại theo thời gian cho từng người chơi.
--   - Ruộng lúa mì (tag "Wheat"): mỗi cây gặt được Lúa Mì, mọc lại riêng cho từng người chơi.
--   - Bàn chế tạo (tag "CraftStation"):
--       * Mổ cá trong giỏ -> Nguyên liệu cấp = độ hiếm của cá (1-2 cái tùy cân nặng, Sức Hút cho cơ hội +1).
--       * Chế tạo mồi nền / mồi câu theo CraftData. May Mắn tăng tỉ lệ ra đồ chất lượng Tốt / Hoàn Hảo.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local CraftData = require(Shared.CraftData)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)

local CraftingService = {}

local MAX_CRAFT_TIMES = 50

local services
local rng = Random.new()
local outhouseReady = {} -- [player] = os.clock() khi dùng được lại
local wheatReady = {} -- [player] = { [plantModel] = os.clock() khi mọc lại }

local function notify(player, text, kind)
	services.PlayerService:Notify(player, text, kind)
end

local function nearStation(player)
	if services.WorldService:IsNear(player, services.WorldService.Tags.Craft) then
		return true
	end
	notify(player, "Hãy đến Bàn Chế Tạo cạnh bãi biển", "Error")
	return false
end

-- ===== Thu thập =====
local function harvestOuthouse(player, prompt)
	local now = os.clock()
	local readyAt = outhouseReady[player] or 0
	if now < readyAt then
		notify(player, string.format("Nhà xí đang... chờ thêm %d giây nữa", math.ceil(readyAt - now)), "Info")
		return
	end
	local amount = Config.Gathering.OuthouseYield
	outhouseReady[player] = now + Config.Gathering.OuthouseCooldown
	services.PlayerService:AddItem(player, "Waste", amount)
	notify(player, string.format("+%d %s 💩", amount, ItemData.ById.Waste.Name), "Success")
	Net.fireClient("World", player, "Harvested", {
		Kind = "Outhouse",
		Prompt = prompt,
		Cooldown = Config.Gathering.OuthouseCooldown,
	})
	services.PlayerService.Events.ItemGathered:Fire(player, "Waste", amount)
end

local function findTaggedAncestor(instance, tag)
	local current = instance
	while current and current ~= workspace do
		if current:HasTag(tag) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function harvestWheat(player, prompt)
	local plant = findTaggedAncestor(prompt, services.WorldService.Tags.Wheat)
	if not plant then
		return
	end
	local perPlayer = wheatReady[player]
	if not perPlayer then
		perPlayer = {}
		wheatReady[player] = perPlayer
	end
	local now = os.clock()
	local readyAt = perPlayer[plant] or 0
	if now < readyAt then
		notify(player, string.format("Cây lúa này chưa mọc lại (còn %d giây)", math.ceil(readyAt - now)), "Info")
		return
	end
	local amount = Config.Gathering.WheatYield
	perPlayer[plant] = now + Config.Gathering.WheatRegrow
	services.PlayerService:AddItem(player, "Wheat", amount)
	notify(player, string.format("+%d %s 🌾", amount, ItemData.ById.Wheat.Name), "Success")
	Net.fireClient("World", player, "Harvested", {
		Kind = "Wheat",
		Prompt = prompt,
		Target = plant,
		Cooldown = Config.Gathering.WheatRegrow,
	})
	services.PlayerService.Events.ItemGathered:Fire(player, "Wheat", amount)
end

local function onPromptTriggered(prompt, player)
	local interaction = prompt:GetAttribute("Interaction")
	if interaction ~= "Outhouse" and interaction ~= "Wheat" then
		return
	end
	if not services.PlayerService:GetData(player) or services.CombatService:IsFighting(player) then
		return
	end
	if interaction == "Outhouse" then
		harvestOuthouse(player, prompt)
	else
		harvestWheat(player, prompt)
	end
end

-- ===== Mổ cá =====
-- target: Uid của một con cá, "ALL" (mổ cả giỏ) hoặc số độ hiếm (mổ mọi cá thuộc độ hiếm đó)
local function onGutFish(player, target)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or not nearStation(player) then
		return
	end
	if typeof(target) ~= "string" and typeof(target) ~= "number" then
		return
	end
	local derived = playerService:GetDerived(player)
	local bonusChance = derived and derived.GutBonusChance or 0
	local gained = {}
	local guttedCount = 0
	local bonusCount = 0
	local kept = {}
	for _, fish in data.FishBag do
		local match = target == "ALL" or fish.Uid == target or (typeof(target) == "number" and fish.Tier == target)
		local species = FishData.ById[fish.Species]
		if match and species then
			local materialId = ItemData.materialFor(fish.Tier)
			local amount = Formulas.gutYield(species, fish.Weight)
			if rng:NextNumber() < bonusChance then
				amount += 1 -- Sức Hút: người bán cá quen tay, lọc được thêm nguyên liệu
				bonusCount += 1
			end
			gained[materialId] = (gained[materialId] or 0) + amount
			guttedCount += 1
			playerService.Events.FishGutted:Fire(player, fish)
		else
			table.insert(kept, fish)
		end
	end
	if guttedCount == 0 then
		return
	end
	data.FishBag = kept
	local parts = {}
	for tier = 1, 10 do
		local materialId = ItemData.materialFor(tier)
		local amount = gained[materialId]
		if amount then
			playerService:AddItem(player, materialId, amount)
			table.insert(parts, string.format("%d %s", amount, ItemData.ById[materialId].Name))
		end
	end
	playerService:Changed(player)
	local bonusText = if bonusCount > 0 then string.format(" (Sức Hút: +%d)", bonusCount) else ""
	notify(player, string.format("Đã mổ %d con cá: +%s%s", guttedCount, table.concat(parts, ", "), bonusText), "Success")
end

-- ===== Chế tạo =====
local function onCraft(player, recipeId, times)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local recipe = typeof(recipeId) == "string" and CraftData.ById[recipeId]
	if not data or not recipe or not nearStation(player) then
		return
	end
	times = if typeof(times) == "number" and times == times then math.floor(times) else 1
	times = math.clamp(times, 1, MAX_CRAFT_TIMES)

	-- Giảm số lần nếu không đủ nguyên liệu cho tất cả
	local possible = times
	for _, input in recipe.Inputs do
		possible = math.min(possible, math.floor(playerService:GetItemCount(player, input.ItemId) / input.Count))
	end
	if possible <= 0 then
		local missing = {}
		for _, input in recipe.Inputs do
			local have = playerService:GetItemCount(player, input.ItemId)
			if have < input.Count then
				table.insert(missing, string.format("%s (%d/%d)", ItemData.ById[input.ItemId].Name, have, input.Count))
			end
		end
		notify(player, "Thiếu nguyên liệu: " .. table.concat(missing, ", "), "Error")
		return
	end
	for _, input in recipe.Inputs do
		if not playerService:RemoveItem(player, input.ItemId, input.Count * possible) then
			return -- không thể xảy ra vì đã kiểm tra ở trên
		end
	end
	local output = recipe.Output
	local total = output.Count * possible
	local outputItem = ItemData.ById[output.ItemId]
	local derived = playerService:GetDerived(player)
	local luck = derived and derived.Luck or 0
	-- Mỗi vật phẩm tung chất lượng riêng (chỉ mồi câu / mồi nền có chất lượng)
	local byQuality = { 0, 0, 0 }
	for _ = 1, total do
		local quality = if outputItem.Quality then Formulas.rollCraftQuality(luck, function()
			return rng:NextNumber()
		end) else 1
		byQuality[quality] += 1
	end
	local parts = {}
	for quality = 3, 1, -1 do
		local amount = byQuality[quality]
		if amount > 0 then
			local itemId = if quality > 1 then ItemData.qualityVariant(outputItem.BaseId or output.ItemId, quality) else output.ItemId
			playerService:AddItem(player, itemId, amount)
			table.insert(parts, string.format("+%d %s", amount, ItemData.ById[itemId].Name))
		end
	end
	local kind = if byQuality[3] > 0 then "Rare" else "Success"
	notify(player, "Chế tạo thành công: " .. table.concat(parts, ", "), kind)
	playerService.Events.ItemCrafted:Fire(player, output.ItemId, total)
end

function CraftingService:Init(allServices)
	services = allServices
	Net.onServerEvent("GutFish", onGutFish)
	Net.onServerEvent("Craft", onCraft)
end

function CraftingService:Start()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		local ok, err = pcall(onPromptTriggered, prompt, player)
		if not ok then
			warn("[CraftingService] Lỗi khi thu hoạch: " .. tostring(err))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		outhouseReady[player] = nil
		wheatReady[player] = nil
	end)
end

return CraftingService
