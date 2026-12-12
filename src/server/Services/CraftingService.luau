-- CraftingService: thu thập nguyên liệu, mổ cá và chế tạo.
--   - Nhà xí (tag "Outhouse"): KHÔNG phải lúc nào cũng có phân. Có thì thu Phân Thải; trống thì nhân vật
--     tự "đi cầu" (World "Poop" -> client chạy cutscene "Poop") rồi mới được phân. Mỗi người chơi một kho riêng.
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
local Guard = require(Shared.Guard)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)

local CraftingService = {}

local MAX_CRAFT_TIMES = 50

local services
local rng = Random.new()
local outhouseReady = {} -- [player] = os.clock() khi nhà xí có phân lại (mỗi người chơi một "kho" riêng)
local poopReady = {} -- [player] = os.clock() khi nhân vật "mắc" lại
local pooping = {} -- [player] = true trong lúc cutscene đi cầu
local wheatReady = {} -- [player] = { [plantModel] = os.clock() khi mọc lại }

local function notifyT(player, kind, key, ...)
	services.PlayerService:NotifyT(player, kind, key, ...)
end

local function nearStation(player)
	if services.WorldService:IsNear(player, services.WorldService.Tags.Craft) then
		return true
	end
	notifyT(player, "Error", "Crafting.GoToStation")
	return false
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

-- ===== Thu thập =====
-- Nhà xí có phân: thu OuthouseYield, sau đó trống OuthouseCooldown giây.
-- Nhà xí trống: nhân vật tự đi cầu (cutscene PoopDuration giây, đứng yên) -> PoopYield, rồi phải chờ PoopCooldown.
local function startPoop(player, prompt)
	local playerService = services.PlayerService
	local humanoid = playerService:GetHumanoid(player)
	if not humanoid then
		return
	end
	local gathering = Config.Gathering
	local outhouse = findTaggedAncestor(prompt, services.WorldService.Tags.Outhouse)
	local position = if outhouse and outhouse:IsA("Model")
		then outhouse:GetPivot().Position
		elseif outhouse and outhouse:IsA("BasePart") then outhouse.Position
		else nil
	pooping[player] = true
	local saved =
		{ WalkSpeed = humanoid.WalkSpeed, JumpPower = humanoid.JumpPower, JumpHeight = humanoid.JumpHeight }
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	notifyT(player, "Info", "Gather.PoopStart")
	Net.fireClient("World", player, "Poop", {
		Duration = gathering.PoopDuration,
		Outhouse = outhouse,
		Position = position,
		Prompt = prompt,
	})
	task.delay(gathering.PoopDuration, function()
		pooping[player] = nil
		if humanoid.Parent and humanoid.WalkSpeed == 0 then
			humanoid.WalkSpeed = saved.WalkSpeed
			humanoid.JumpPower = saved.JumpPower
			humanoid.JumpHeight = saved.JumpHeight
		end
		if not player.Parent or not playerService:GetData(player) then
			return
		end
		poopReady[player] = os.clock() + gathering.PoopCooldown
		local amount = gathering.PoopYield
		playerService:AddItem(player, "Waste", amount)
		notifyT(
			player,
			"Success",
			"Gather.PoopDone",
			amount,
			playerService:Lang(player).name(ItemData.ById.Waste)
		)
		Net.fireClient("World", player, "PoopDone", { Prompt = prompt, Cooldown = gathering.PoopCooldown })
		playerService.Events.ItemGathered:Fire(player, "Waste", amount)
	end)
end

-- Bảng thử / chế độ quay phim: nhà xí có phân ngay, lúa chín ngay, nhân vật "mắc" ngay
function CraftingService:DevResetGather(player)
	outhouseReady[player] = nil
	poopReady[player] = nil
	wheatReady[player] = nil
end

local function harvestOuthouse(player, prompt)
	if pooping[player] then
		notifyT(player, "Info", "Gather.PoopBusy")
		return
	end
	local gathering = Config.Gathering
	local now = os.clock()
	local readyAt = outhouseReady[player] or 0
	if now >= readyAt then
		-- Còn phân: thu bình thường
		local amount = gathering.OuthouseYield
		outhouseReady[player] = now + gathering.OuthouseCooldown
		services.PlayerService:AddItem(player, "Waste", amount)
		notifyT(
			player,
			"Success",
			"Gather.OuthouseGained",
			amount,
			services.PlayerService:Lang(player).name(ItemData.ById.Waste)
		)
		Net.fireClient("World", player, "Harvested", {
			Kind = "Outhouse",
			Prompt = prompt,
			Empty = true,
			Cooldown = gathering.OuthouseCooldown,
		})
		services.PlayerService.Events.ItemGathered:Fire(player, "Waste", amount)
		return
	end
	-- Hết phân: tự đi cầu nếu đã "mắc"
	local poopAt = poopReady[player] or 0
	if now >= poopAt then
		startPoop(player, prompt)
		return
	end
	notifyT(player, "Info", "Gather.OuthouseEmptyWait", math.ceil(math.min(readyAt, poopAt) - now))
end

-- Đang trong cutscene đi cầu (TeleportService / các dịch vụ khác dùng để chặn thao tác)
function CraftingService:IsBusy(player)
	return pooping[player] == true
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
		notifyT(player, "Info", "Gather.WheatWait", math.ceil(readyAt - now))
		return
	end
	local amount = Config.Gathering.WheatYield
	perPlayer[plant] = now + Config.Gathering.WheatRegrow
	services.PlayerService:AddItem(player, "Wheat", amount)
	notifyT(
		player,
		"Success",
		"Gather.WheatGained",
		amount,
		services.PlayerService:Lang(player).name(ItemData.ById.Wheat)
	)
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

-- ===== Hoạt ảnh chế tạo / mổ cá (thuần hình ảnh) =====
-- Đặt attribute trên nhân vật trong Config.Crafting.ActionTime / GutActionTime giây rồi xóa:
--   CraftAction = "Craft" | "Gut", CraftItem = Id vật phẩm làm ra. Mọi client (Visuals/CharacterActivities)
--   tự dựng hoạt ảnh, vật phẩm bật lên khi CraftAction về nil. Vật phẩm đã được cộng ngay, không chờ hoạt ảnh.
local actionUntil = {} -- [player] = os.clock() lúc hết hoạt ảnh hiện tại

local function showAction(player, kind, itemId)
	local character = player.Character
	if not character then
		return
	end
	local length = if kind == "Gut" then Config.Crafting.GutActionTime else Config.Crafting.ActionTime
	local finish = os.clock() + length
	actionUntil[player] = finish
	character:SetAttribute("CraftItem", itemId)
	character:SetAttribute("CraftAction", kind)
	task.delay(length, function()
		if actionUntil[player] ~= finish then
			return -- có lượt mới nối tiếp, để lượt đó tự xóa
		end
		actionUntil[player] = nil
		if character.Parent then
			character:SetAttribute("CraftAction", nil)
			character:SetAttribute("CraftItem", nil)
		end
	end)
end

-- ===== Mổ cá =====
-- target: Uid của một con cá, "ALL" (mổ cả giỏ) hoặc số độ hiếm (mổ mọi cá thuộc độ hiếm đó)
local function onGutFish(player, target)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	if not data or not nearStation(player) then
		return
	end
	-- "ALL", Uid của một con cá, hoặc độ hiếm (số nguyên 1–10)
	if typeof(target) == "number" then
		target = Guard.integer(target, 1, 10)
		if not target then
			return
		end
	elseif not Guard.isShortString(target) then
		return
	end
	local derived = playerService:GetDerived(player)
	local bonusChance = derived and derived.GutBonusChance or 0
	local gained = {}
	local guttedCount = 0
	local bonusCount = 0
	local kept = {}
	for _, fish in data.FishBag do
		local species = FishData.ById[fish.Species]
		-- "ALL" không mổ nhầm cá Boss Thế Giới (phải chọn đúng con)
		local match = (target == "ALL" and not (species and species.Boss))
			or fish.Uid == target
			or (typeof(target) == "number" and fish.Tier == target)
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
	local L = playerService:Lang(player)
	local parts = {}
	for tier = 1, ItemData.BossTier do
		local materialId = ItemData.materialFor(tier)
		local amount = gained[materialId]
		if amount then
			playerService:AddItem(player, materialId, amount)
			table.insert(parts, string.format("%d %s", amount, L.name(ItemData.ById[materialId])))
		end
	end
	playerService:Changed(player)
	for tier = ItemData.BossTier, 1, -1 do
		local materialId = ItemData.materialFor(tier)
		if gained[materialId] then
			showAction(player, "Gut", materialId)
			break
		end
	end
	local bonusText = if bonusCount > 0 then L.t("Crafting.GutBonus", bonusCount) else ""
	playerService:Notify(
		player,
		L.t("Crafting.GutDone", guttedCount, table.concat(parts, ", "), bonusText),
		"Success"
	)
end

-- ===== Chế tạo =====
local function onCraft(player, recipeId, times)
	local playerService = services.PlayerService
	local data = playerService:GetData(player)
	local recipe = typeof(recipeId) == "string" and CraftData.ById[recipeId]
	if not data or not recipe or not nearStation(player) then
		return
	end
	times = Guard.quantity(times, 1, MAX_CRAFT_TIMES, 1)

	-- Giảm số lần nếu không đủ nguyên liệu cho tất cả
	local possible = times
	for _, input in recipe.Inputs do
		possible =
			math.min(possible, math.floor(playerService:GetItemCount(player, input.ItemId) / input.Count))
	end
	local L = playerService:Lang(player)
	if possible <= 0 then
		local missing = {}
		for _, input in recipe.Inputs do
			local have = playerService:GetItemCount(player, input.ItemId)
			if have < input.Count then
				table.insert(
					missing,
					L.t("Crafting.MissingItem", L.name(ItemData.ById[input.ItemId]), have, input.Count)
				)
			end
		end
		notifyT(player, "Error", "Crafting.Missing", table.concat(missing, ", "))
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
		local quality = if outputItem.Quality
			then Formulas.rollCraftQuality(luck, function()
				return rng:NextNumber()
			end)
			else 1
		byQuality[quality] += 1
	end
	local parts = {}
	for quality = 3, 1, -1 do
		local amount = byQuality[quality]
		if amount > 0 then
			local itemId = if quality > 1
				then ItemData.qualityVariant(outputItem.BaseId or output.ItemId, quality)
				else output.ItemId
			playerService:AddItem(player, itemId, amount)
			table.insert(parts, string.format("+%d %s", amount, L.name(ItemData.ById[itemId])))
		end
	end
	local kind = if byQuality[3] > 0 then "Rare" else "Success"
	notifyT(player, kind, "Crafting.CraftDone", table.concat(parts, ", "))
	-- Vật phẩm bật lên: biến thể chất lượng cao nhất vừa làm được
	local best = output.ItemId
	for quality = 3, 2, -1 do
		if byQuality[quality] > 0 then
			best = ItemData.qualityVariant(outputItem.BaseId or output.ItemId, quality)
			break
		end
	end
	showAction(player, "Craft", best)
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
		poopReady[player] = nil
		pooping[player] = nil
		wheatReady[player] = nil
		actionUntil[player] = nil
	end)
end

return CraftingService
