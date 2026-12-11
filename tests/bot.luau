-- Bot chơi thử: đóng vai client của một người chơi trên FakeServer (tests/fakeserver.luau).
-- Chỉ dùng remote như client thật (server:fire) + tự đi bộ (server:moveTo). Đọc dữ liệu của chính mình
-- qua PlayerService:GetData (client thật nhận bản sao qua sự kiện "State").
--
-- Phản xạ tự động (bật / tắt qua các trường):
--   bot.Reel   = "win" | "snap" | "release" | "early" | "ignore"   cách kéo cá khi cá cắn
--   bot.Dodge  = true/false   né đòn theo báo hiệu Windup
--   bot.Skills = true/false   dùng kỹ năng trong giao tranh
--   bot.Potions = true/false  uống bình máu khi máu thấp
-- Hành động cấp cao (gọi trong server:run): fishOnce, fishUntil, gather, craft, gut, sell, buy, train,
-- acceptQuest, turnIn, work(objective) — tự tìm cách hoàn thành một mục tiêu nhiệm vụ / hướng dẫn.

local Bot = {}
Bot.__index = Bot

function Bot.new(server, options)
	options = options or {}
	local self = setmetatable({
		Server = server,
		Reel = options.Reel or "win",
		Dodge = options.Dodge ~= false,
		Skills = options.Skills ~= false,
		Potions = options.Potions ~= false,
		Outcomes = 0, -- đếm số lần một lượt câu kết thúc (để fishOnce chờ)
		LastOutcome = nil,
		InFight = false,
		Log = {},
		Shared = {},
	}, Bot)
	for _, name in
		{
			"Config",
			"ItemData",
			"CraftData",
			"Formulas",
			"ReelSim",
			"SkillData",
			"QuestData",
			"Objectives",
			"TutorialData",
			"ZoneData",
			"Rarities",
			"FishData",
		}
	do
		self.Shared[name] = server:require("src/shared/" .. name)
	end
	if options.Player then
		self.Player = options.Player
	else
		self.Player = server:addPlayer(options)
	end
	server.Listeners[self.Player] = function(message)
		self:onMessage(message)
	end
	return self
end

-- Gắn lại bot vào người chơi mới (sau khi vào lại game)
function Bot:rejoin(options)
	options = options or {}
	options.UserId = self.Player.UserId
	options.Name = self.Player.Name
	self.Player = self.Server:addPlayer(options)
	self.Server.Listeners[self.Player] = function(message)
		self:onMessage(message)
	end
	self.InFight = false
	return self.Player
end

function Bot:data()
	return self.Server.Services.PlayerService:GetData(self.Player)
end

function Bot:log(text)
	table.insert(self.Log, string.format("[%.1f] %s", self.Server.Now, text))
end

function Bot:fire(remote, ...)
	self.Server:fire(self.Player, remote, ...)
end

function Bot:wait(seconds)
	return self.Server:wait(seconds)
end

function Bot:count(itemId)
	local data = self:data()
	return data and data.Inventory[itemId] or 0
end

function Bot:humanoid()
	local character = self.Player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- ===== Kéo cá =====
-- Lập kế hoạch nhấp nhả bằng chính ReelSim (client biết seed nên mô phỏng trước được)
function Bot:planReel(params, seed, mode)
	local ReelSim = self.Shared.ReelSim
	local function run(policy)
		local state = ReelSim.new(params, seed)
		local toggles, holding = {}, false
		while not state.Result do
			local want = policy(state)
			if want ~= holding then
				holding = want
				table.insert(toggles, state.Step + 1)
			end
			ReelSim.step(state, holding)
		end
		return state.Result, state.Step, toggles
	end
	if mode == "snap" then
		return run(function()
			return true
		end)
	elseif mode == "release" then
		return run(function()
			return false
		end)
	end
	local best
	for _, tension in { 0.75, 0.6, 0.85, 0.5, 0.92, 0.4, 0.3 } do
		for _, stamina in { 0.12, 0.3, 0.5, 0.05 } do
			local result, steps, toggles = run(function(state)
				return not state.Thrashing
					and state.Tension < tension
					and state.Stamina > params.StaminaMax * stamina
			end)
			if result == "Caught" then
				return result, steps, toggles
			end
			best = best or { result, steps, toggles }
		end
	end
	return best[1], best[2], best[3]
end

-- ===== Giao tranh =====
function Bot:fightLoop()
	local server = self.Server
	local SkillData = self.Shared.SkillData
	local cooldownUntil = {}
	local potionAt = 0
	while self.InFight do
		local humanoid = self:humanoid()
		local data = self:data()
		if humanoid and data and humanoid.Health > 0 then
			local ratio = humanoid.Health / math.max(1, humanoid.MaxHealth)
			if self.Potions and ratio < 0.4 and server.Now >= potionAt then
				potionAt = server.Now + 6.5
				self:fire("UsePotion")
			end
			if self.Skills then
				-- kỹ năng mạnh nhất đang dùng được (Hồi Sức khi máu thấp), không thì Quất Cần
				local chosen
				for index = #SkillData.List, 1, -1 do
					local skill = SkillData.List[index]
					if
						data.Level >= skill.UnlockLevel
						and server.Now >= (cooldownUntil[skill.Id] or 0)
						and (skill.Kind ~= "Heal" or ratio < 0.5)
						and (skill.Kind ~= "Buff" or index == #SkillData.List)
					then
						chosen = skill
						break
					end
				end
				if chosen then
					cooldownUntil[chosen.Id] = server.Now + chosen.Cooldown + 0.05
					self:fire("UseSkill", chosen.Id)
				end
			end
		end
		self:wait(0.3)
	end
end

function Bot:onMessage(message)
	local server = self.Server
	local remote, event, payload = message.Remote, message.Event, message.Payload
	if remote == "Fishing" then
		if event == "Bite" then
			if self.Reel == "ignore" then
				return
			end
			local result, steps, toggles = self:planReel(payload.Params, payload.Seed, self.Reel)
			self.LastPlan = result
			local Config = self.Shared.Config
			local delay = if self.Reel == "early"
				then 0
				else steps * self.Shared.ReelSim.DT + Config.Fishing.ReelIntroDelay + 0.05 - server.Latency
			local sessionId = payload.SessionId
			local player = self.Player
			server:schedule(math.max(0, delay), function()
				server:fire(player, "ReelResult", sessionId, toggles)
			end)
		elseif event == "Ended" then
			if payload.Reason ~= "Fight" then
				self.Outcomes += 1
				self.LastOutcome = "Fishing:" .. tostring(payload.Reason)
			end
		elseif event == "AutoStopped" or event == "NeedGroundBait" or event == "NeedBait" then
			self.Outcomes += 1
			self.LastOutcome = event .. ":" .. tostring(payload and payload.Reason)
		end
	elseif remote == "Combat" then
		if event == "Start" then
			self.InFight = true
			self.FightLanes = 0
			server:spawn(function()
				self:fightLoop()
			end)
		elseif event == "Windup" then
			if self.Dodge and not payload.Unavoidable then
				for _, lane in { 0, -1, 1 } do
					if not table.find(payload.Lanes, lane) then
						self:fire("Dodge", lane)
						break
					end
				end
			end
		elseif event == "End" then
			self.InFight = false
			self.Outcomes += 1
			self.LastOutcome = "Combat:" .. tostring(payload.Result)
		end
	end
end

-- ===== Hành động cấp cao =====
function Bot:go(destination)
	self.Server:moveTo(self.Player, destination)
	self:wait(0.2)
end

-- Chờ nhân vật hồi sinh nếu vừa chết
function Bot:ensureAlive()
	self.Server:waitFor(function()
		local humanoid = self:humanoid()
		return humanoid ~= nil and humanoid.Health > 0
	end, 30)
end

-- Một lượt câu bằng AutoFish ở chỗ đang đứng. Trả về kết quả ("Fishing:Caught", "Combat:Victory", ...)
function Bot:fishOnce(groundBaitId, baitId, target)
	local before = self.Outcomes
	self:fire("AutoFish", target, groundBaitId, baitId)
	local ok = self.Server:waitFor(function()
		return self.Outcomes ~= before
	end, 200)
	if not ok then
		error("fishOnce: không có kết quả sau 200 giây (kẹt?) — " .. tostring(self.LastOutcome))
	end
	self:wait(0.3)
	return self.LastOutcome
end

function Bot:zoneForTier(tier)
	local ZoneData = self.Shared.ZoneData
	local data = self:data()
	local best = "Harbor"
	for _, zoneId in { "Harbor", "OpenSea", "Abyss" } do
		local zone = ZoneData[zoneId]
		if data.Level >= zone.RequiredLevel then
			best = zoneId
			if zone.MaxTier >= tier then
				return zoneId
			end
		end
	end
	return best
end

-- Mồi nền phù hợp để câu cá bậc `tier` (đúng bậc hoặc cao hơn khi cần bậc tối thiểu)
function Bot:bestGroundBaitFor(tier)
	return "GroundBait_" .. tier
end

-- Có đủ mồi nền id (cả bản chất lượng cao); thiếu thì tự chế
function Bot:groundBaitCount(baseId)
	local ItemData = self.Shared.ItemData
	local total = 0
	for quality = 1, 3 do
		total += self:count(ItemData.qualityVariant(baseId, quality))
	end
	return total
end

function Bot:bestOwnedVariant(baseId)
	local ItemData = self.Shared.ItemData
	for quality = 1, 3 do
		local id = ItemData.qualityVariant(baseId, quality)
		if self:count(id) > 0 then
			return id
		end
	end
	return nil
end

function Bot:anyBait()
	local ItemData = self.Shared.ItemData
	for tier = 10, 1, -1 do
		local id = self:bestOwnedVariant("Bait_" .. tier)
		if id then
			return id
		end
	end
	return nil
end

-- Câu cho tới khi predicate() đúng. tier = bậc cá muốn kéo tới (quyết định mồi nền + vùng)
function Bot:fishUntil(predicate, tier, maxCasts)
	tier = tier or 1
	maxCasts = maxCasts or 400
	for _ = 1, maxCasts do
		if predicate() then
			return true
		end
		self:ensureAlive()
		self:prepareForFishing(tier)
		local zoneId = self:zoneForTier(tier)
		self:go("Fishing_" .. zoneId)
		local groundBait = self:bestOwnedVariant("GroundBait_" .. tier)
		self:fishOnce(groundBait, self:anyBait())
	end
	return predicate()
end

-- Chuẩn bị trước khi câu: giỏ cá không đầy, cần không gãy, có mồi câu + mồi nền đúng bậc
function Bot:prepareForFishing(tier)
	local data = self:data()
	local Config = self.Shared.Config
	if #data.FishBag >= Config.FishBagCapacity - 1 then
		self:sell()
	end
	if data.BrokenRods[data.Equipped.Rod] then
		self:earnCoins(self.Shared.ItemData.ById[data.Equipped.Rod].RepairCost + 10)
		self:go("Shop")
		self:fire("RepairRod")
	end
	if not self:anyBait() then
		self:gather("Waste", 2)
		self:craft("Bait_1", 2)
	end
	if self:groundBaitCount("GroundBait_" .. tier) <= 0 then
		self:craftGroundBait(tier, 2)
	end
end

-- Thu nguyên liệu thô cho tới khi có ít nhất `amount`
function Bot:gather(itemId, amount)
	local server = self.Server
	local tries = 0
	while self:count(itemId) < amount do
		tries += 1
		if tries > 200 then
			error("gather: không thu được " .. itemId)
		end
		if itemId == "Waste" then
			self:go("Outhouse")
			server:trigger(self.Player, "Outhouse")
			self:wait(8) -- có thể đang đi cầu (7 giây)
		else
			self:go("Wheat")
			for index = 1, 3 do
				server:trigger(self.Player, "Wheat", index)
			end
			if self:count(itemId) < amount then
				self:wait(10)
			end
		end
	end
end

-- Nguyên liệu cấp tier từ mổ cá bậc tier
function Bot:getMaterial(tier, amount)
	local materialId = "Material_" .. tier
	if self.FastForward and tier >= 5 and self:count(materialId) < amount then
		-- tua nhanh: nguyên liệu bậc cao (mổ cá đã được thử ở bậc thấp)
		self:log("tua nhanh " .. materialId .. " x" .. (amount - self:count(materialId)))
		self.Server.Services.PlayerService:AddItem(self.Player, materialId, amount - self:count(materialId))
		return
	end
	local guard = 0
	while self:count(materialId) < amount do
		guard += 1
		if guard > 60 then
			error("getMaterial: không lấy được " .. materialId)
		end
		local have = 0
		for _, fish in self:data().FishBag do
			if fish.Tier == tier then
				have += 1
			end
		end
		if have > 0 then
			self:go("Craft")
			self:fire("GutFish", tier)
			self:wait(0.5)
		else
			self:fishUntil(function()
				for _, fish in self:data().FishBag do
					if fish.Tier == tier then
						return true
					end
				end
				return false
			end, tier, 120)
		end
	end
end

function Bot:craft(recipeId, times)
	local CraftData = self.Shared.CraftData
	local recipe = CraftData.ById[recipeId]
	for _, input in recipe.Inputs do
		local need = input.Count * (times or 1)
		if input.ItemId == "Waste" or input.ItemId == "Wheat" then
			self:gather(input.ItemId, need)
		else
			local tier = tonumber(string.match(input.ItemId, "Material_(%d+)"))
			self:getMaterial(tier, need)
		end
	end
	self:go("Craft")
	self:fire("Craft", recipeId, times or 1)
	self:wait(0.5)
end

function Bot:craftGroundBait(tier, times)
	self:craft("GroundBait_" .. tier, times or 1)
end

function Bot:sell()
	self:go("Shop")
	if #self:data().FishBag > 0 then
		self:fire("SellFish", "ALL")
	end
	if self:count("Junk_Shoe") > 0 then
		self:fire("SellItem", "Junk_Shoe", "ALL")
	end
	self:wait(0.3)
end

function Bot:earnCoins(target, legit)
	if self.FastForward and not legit and self:data().Coins < target then
		-- tua nhanh: thay cho hàng giờ câu cá kiếm xu (chỉ dùng khi kịch bản bật FastForward)
		self:log("tua nhanh xu: " .. (target - self:data().Coins))
		self.Server.Services.PlayerService:Give(self.Player, "Coins", target - self:data().Coins)
		self:wait(0.1)
		return
	end
	while self:data().Coins < target do
		self:fishUntil(function()
			return #self:data().FishBag >= 12
		end, math.min(self.Shared.QuestData.reachableTier(self:data().Level), 2), 40)
		self:sell()
	end
end

function Bot:buy(itemId, quantity)
	local item = self.Shared.ItemData.ById[itemId]
	local cost = item.Price * (quantity or 1)
	if item.Currency == "Coins" then
		self:earnCoins(cost)
	end
	self:go("Shop")
	self:fire("Buy", itemId, quantity or 1)
	self:wait(0.3)
end

function Bot:equip(itemId)
	self:fire("EquipItem", itemId)
	self:wait(0.3)
end

-- Tập một buổi tới khi xong (15 phút ảo). Hết lượt hôm nay thì "chờ" sang ngày mới.
function Bot:train(facilityId, statA, statB)
	local server = self.Server
	local Formulas = self.Shared.Formulas
	local data = self:data()
	-- giá theo cấp: câu cá kiếm xu có thể lên cấp nên tính lại tới khi đủ
	while data.Coins < Formulas.trainingCost(data.Level) do
		self:earnCoins(Formulas.trainingCost(data.Level))
	end
	local now = server.Os.time()
	local service = server.Services.TrainingService
	local used, limit = service:GetDailyStatus(self.Player)
	if used >= limit or not Formulas.trainingFitsToday(now) then
		server.TimeBase += Formulas.secondsUntilReset(now) + 60 -- nhảy sang sáng hôm sau
	end
	self:go("Training_" .. facilityId)
	local sessions = data.Training.Sessions
	self:fire("StartTraining", facilityId, statA, statB)
	local ok = server:waitFor(function()
		return self:data().Training.Sessions > sessions
	end, 1000)
	if not ok then
		error("train: buổi tập không xong sau 1000 giây")
	end
end

function Bot:acceptQuest(tier)
	self:go("Quest")
	self.Server:trigger(self.Player, "Quest")
	self:fire("AcceptQuest", tier)
	self:wait(0.3)
end

function Bot:turnIn()
	self:go("Quest")
	self:fire("TurnInQuest")
	self:wait(0.3)
end

-- Tua nhanh kinh nghiệm (thay cho hàng giờ câu cá) — chỉ dùng cho mốc cấp lớn ở chương Hành Trình
function Bot:grantXPToLevel(level)
	local playerService = self.Server.Services.PlayerService
	local Formulas = self.Shared.Formulas
	local data = self:data()
	while data.Level < level do
		playerService:AddXP(self.Player, Formulas.xpToNext(data.Level) - data.XP)
	end
	self:wait(0.2)
end

-- Cộng hết điểm chỉ số (bot ưu tiên Sức Mạnh / Sinh Lực / Bền Bỉ để thắng giao tranh)
function Bot:spendPoints()
	local data = self:data()
	local order = { "STR", "VIT", "END" }
	local index = 0
	local guard = 0
	while data.StatPoints > 0 and guard < 400 do
		guard += 1
		index = index % #order + 1
		self:fire("AllocateStat", order[index], 1)
		if guard % 15 == 0 then
			self:wait(1) -- giới hạn tần suất AllocateStat
		end
	end
end

-- ===== Tự làm một mục tiêu (Objectives) =====
-- progress(): tiến độ hiện tại; target: cần đạt
function Bot:work(objective, isDone)
	local kind = objective.Type
	local data = self:data()
	if kind == "CatchFish" or kind == "DefeatFish" then
		local tier = objective.Tier or objective.MinTier or 1
		if objective.MinLevel then
			-- cá cấp >= MinLevel: chọn bậc có khoảng cấp phủ MinLevel
			for candidate = 1, 10 do
				local _, maxLevel = self.Shared.Formulas.fishLevelRange(candidate)
				if maxLevel >= objective.MinLevel then
					tier = math.max(tier, candidate)
					break
				end
			end
		end
		if kind == "DefeatFish" then
			tier = math.max(tier, self.Shared.Config.Fishing.FightMinTier)
		end
		if self.FastForward then
			-- tua nhanh: đủ cấp để vào vùng biển + đánh được cá bậc này
			local _, maxLevel = self.Shared.Formulas.fishLevelRange(tier)
			local zoneLevel = self.Shared.QuestData.tierRequiredLevel(tier)
			local wanted = math.min(self.Shared.Config.MaxLevel, math.max(zoneLevel, maxLevel))
			if data.Level < wanted then
				self:grantXPToLevel(wanted)
				self:spendPoints()
			end
			-- đồ tốt nhất mua bằng xu (cần / móc cấp 7)
			local gearTier = math.min(7, tier)
			for _, prefix in { "Rod_", "Hook_" } do
				local itemId = prefix .. gearTier
				if self:count(itemId) == 0 then
					self:buy(itemId)
				end
				if data.Equipped[prefix == "Rod_" and "Rod" or "Hook"] ~= itemId then
					self:equip(itemId)
				end
			end
		end
		if not objective.Tier and (objective.MinTier or objective.MinLevel or kind == "DefeatFish") then
			-- mồi nền cao hơn để kéo cá bậc >= tier nhiều hơn (bị chặn bởi vùng biển)
			local zoneMax = self.Shared.ZoneData[self:zoneForTier(tier)].MaxTier
			tier = math.min(zoneMax, tier + 1)
		end
		self:fishUntil(isDone, tier, 600)
	elseif kind == "Gather" then
		self:gather(objective.ItemId, self:count(objective.ItemId) + objective.Count)
	elseif kind == "Craft" then
		local recipeId = objective.ItemId or "Bait_1"
		self:craft(
			recipeId,
			math.max(1, math.ceil(objective.Count / self.Shared.CraftData.ById[recipeId].Output.Count))
		)
	elseif kind == "UseGroundBait" or kind == "AttachBait" then
		self:fishUntil(isDone, 1, 50)
	elseif kind == "SellFish" then
		if #data.FishBag == 0 then
			self:fishUntil(function()
				return #self:data().FishBag > 0
			end, 1, 50)
		end
		self:sell()
	elseif kind == "EarnCoins" then
		while not isDone() do
			self:earnCoins(self:data().Coins + 500, true)
		end
	elseif kind == "Buy" then
		local itemId = objective.ItemId or "Potion_Small"
		self:buy(itemId, objective.Count or 1)
		if self.Shared.ItemData.isGear(self.Shared.ItemData.ById[itemId]) then
			self:equip(itemId)
		end
	elseif kind == "Equip" then
		self:equip(data.Equipped[objective.ItemType or "Rod"])
	elseif kind == "UpgradeSkill" then
		local cost = self.Shared.Formulas.skillUpgradeCost("RodStrike", data.SkillLevels.RodStrike or 1)
		self:earnCoins(cost)
		self:go("Shop")
		self:fire("UpgradeSkill", "RodStrike")
		self:wait(0.3)
	elseif kind == "AllocateStat" then
		if data.StatPoints <= 0 then
			self:fishUntil(function()
				return self:data().StatPoints > 0
			end, 1, 300)
		end
		self:fire("AllocateStat", "STR", 1)
		self:wait(0.3)
	elseif kind == "Train" then
		self:train("Gym", "STR", "VIT")
	elseif kind == "Teleport" then
		self:wait(3.1)
		self:fire("Teleport", objective.Destination or "Shop")
		self:wait(0.3)
	elseif kind == "Interact" then
		self:go(objective.Interaction)
		self.Server:trigger(self.Player, objective.Interaction)
		self:wait(0.3)
	elseif kind == "ReachLevel" then
		if self.FastForward and objective.Level > 10 then
			self:grantXPToLevel(objective.Level)
			self:spendPoints()
			return
		end
		local tier = math.min(self.Shared.QuestData.reachableTier(data.Level), 2)
		self:fishUntil(isDone, tier, 2000)
	else
		error("work: chưa biết làm mục tiêu " .. tostring(kind))
	end
end

return Bot
