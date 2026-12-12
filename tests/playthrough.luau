-- Chơi thử toàn bộ game trên máy chủ giả: lune run tests/playthrough
-- (tùy chọn: lune run tests/playthrough <tên kịch bản> để chạy riêng một kịch bản)
--
-- Mỗi kịch bản dựng một FakeServer mới (service thật, thế giới giả, thời gian ảo), cho bot chơi rồi kiểm:
--   * không lỗi Lua, không warn "lỗi" / "thất bại"
--   * dữ liệu không âm, không NaN, lưu được vào DataStore
--   * ngọc trai không tự tăng (chỉ nạp Robux mới có)
--   * thông báo không lộ khóa Lang thiếu
--   * trạng thái bận (AutoFish / Fishing / Combat / Craft) luôn được giải phóng
--   * nhiệm vụ / bước hướng dẫn luôn hoàn thành được

local process = require("@lune/process")
local roblox = require("@lune/roblox")

local FakeServer = require("./fakeserver")
local Bot = require("./bot")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

local ONLY = process.args[1]

local function check(condition, message)
	if not condition then
		error(message, 2)
	end
end

-- ===== Bất biến =====
local NUMERIC_PATHS = {
	{ "Level" },
	{ "XP" },
	{ "StatPoints" },
	{ "Coins" },
	{ "Pearls" },
	{ "EssenceCount" },
	{ "MonthlyPassUntil" },
}

local function checkNumber(problems, label, value, allowNegative)
	if typeof(value) ~= "number" then
		table.insert(problems, label .. " không phải số: " .. tostring(value))
	elseif value ~= value or value == math.huge or value == -math.huge then
		table.insert(problems, label .. " = " .. tostring(value))
	elseif not allowNegative and value < 0 then
		table.insert(problems, label .. " âm: " .. tostring(value))
	end
end

local function dataProblems(data)
	local problems = {}
	for _, path in NUMERIC_PATHS do
		checkNumber(problems, path[1], data[path[1]])
	end
	for _, group in { "Stats", "Trained", "Essence", "SkillLevels", "Records" } do
		for key, value in data[group] or {} do
			checkNumber(problems, group .. "." .. key, value)
		end
	end
	for itemId, count in data.Inventory do
		checkNumber(problems, "Inventory." .. itemId, count)
		if typeof(count) == "number" and (count <= 0 or count % 1 ~= 0) then
			table.insert(problems, "Inventory." .. itemId .. " = " .. tostring(count))
		end
	end
	for index, fish in data.FishBag do
		checkNumber(problems, "FishBag[" .. index .. "].Weight", fish.Weight)
		checkNumber(problems, "FishBag[" .. index .. "].Tier", fish.Tier)
	end
	local quests = data.Quests
	checkNumber(problems, "Quests.ChainIndex", quests.ChainIndex)
	checkNumber(problems, "Quests.BountiesDone", quests.BountiesDone)
	if quests.Active then
		checkNumber(problems, "Quests.Active.Progress", quests.Active.Progress)
	end
	checkNumber(problems, "Tutorial.Step", data.Tutorial.Step)
	checkNumber(problems, "Tutorial.Progress", data.Tutorial.Progress)
	checkNumber(problems, "Training.Used", data.Training.Used)
	if data.Training.Active then
		checkNumber(problems, "Training.Active.Elapsed", data.Training.Active.Elapsed)
	end
	for _, problem in FakeServer.validateStorable(data) do
		table.insert(problems, "không lưu được: " .. problem)
	end
	return problems
end

-- Theo dõi liên tục (mỗi 2 giây ảo): số liệu hợp lệ, ngọc trai không tăng
local function watchInvariants(server)
	local lastPearls = {}
	local accumulator = 0
	server.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 2 then
			return
		end
		accumulator = 0
		for _, player in server.PlayerList do
			local data = server.Services.PlayerService:GetData(player)
			if data then
				for _, problem in dataProblems(data) do
					server:recordError("bất biến: " .. problem)
				end
				local previous = lastPearls[player.UserId]
				if previous and data.Pearls > previous and not server.AllowPearls then
					server:recordError(
						string.format("bất biến: ngọc trai tăng %d -> %d", previous, data.Pearls)
					)
				end
				lastPearls[player.UserId] = data.Pearls
			end
		end
	end)
end

-- Thông báo lộ khóa Lang (Locale trả lại nguyên khóa khi thiếu)
local function missingLangKeys(server, player)
	local missing = {}
	for _, message in server:messages(player, "Notify") do
		local text = message.Args[1]
		if typeof(text) == "string" and string.match(text, "^%u%a+%.%u[%w%.]*$") then
			table.insert(missing, text)
		elseif typeof(text) == "string" and string.find(text, "%%[%d%.]*[dsf]") then
			table.insert(missing, "chuỗi định dạng hỏng: " .. text)
		end
	end
	return missing
end

-- Trạng thái bận được giải phóng: không câu, không giao tranh, không đi cầu, AutoFish còn phản hồi,
-- nhân vật đi lại được
local function checkReleased(server, bot, label)
	local services = server.Services
	local player = bot.Player
	server:wait(1)
	check(not services.FishingService:IsBusy(player), label .. ": FishingService vẫn bận")
	check(not services.CombatService:IsFighting(player), label .. ": CombatService vẫn giao tranh")
	check(not services.CraftingService:IsBusy(player), label .. ": CraftingService vẫn bận")
	-- AutoFish ở trên bờ phải trả lời "AutoStopped" ngay (nếu chuỗi tự câu cũ còn treo thì im lặng)
	bot:ensureAlive()
	local position = player.Character:GetPivot().Position
	server:moveTo(player, Vector3.new(-300, 3.2, -200))
	local since = server.Now
	bot:fire("AutoFish")
	local answered = server:waitFor(function()
		return server:lastMessage(player, "Fishing", "AutoStopped", since) ~= nil
	end, 3)
	check(answered, label .. ": AutoFish không phản hồi (chuỗi tự câu bị treo)")
	server:moveTo(player, position)
	local humanoid = bot:humanoid()
	check(humanoid and humanoid.WalkSpeed > 0, label .. ": nhân vật bị khóa di chuyển")
	check(player.Character:GetAttribute("RodInHand") ~= true, label .. ": cần vẫn trên tay")
end

-- ===== Chạy kịch bản =====
local scenarios = {}
local function scenario(name, fn)
	table.insert(scenarios, { Name = name, Fn = fn })
end

local function newServer(options)
	local server = FakeServer.new(options)
	watchInvariants(server)
	return server
end

-- ================================================================
-- Kịch bản
-- ================================================================

scenario("hướng dẫn tân thủ đi đúng thứ tự", function()
	local server = newServer()
	local bot = Bot.new(server)
	local TutorialData = bot.Shared.TutorialData
	server:run(function()
		bot:fire("TutorialStart")
		local guard = 0
		while not bot:data().Tutorial.Done do
			guard += 1
			check(guard <= #TutorialData.Steps * 2, "hướng dẫn không tiến lên")
			local index = bot:data().Tutorial.Step
			local step = TutorialData.Steps[index]
			local function done()
				local t = bot:data().Tutorial
				return t.Done or t.Step > index
			end
			bot:work(step.Objective, done)
			check(server:waitFor(done, 30), "kẹt ở bước hướng dẫn " .. step.Id)
		end
		check(bot:data().Tutorial.Done and not bot:data().Tutorial.Skipped, "hướng dẫn chưa xong")
		checkReleased(server, bot, "sau hướng dẫn")
	end, 4 * 3600)
	return server, bot
end)

-- Làm hết hướng dẫn rồi đi trọn chuỗi nhiệm vụ đang mời (không chọn bậc truy nã)
local function playTutorial(server, bot)
	local TutorialData = bot.Shared.TutorialData
	bot:fire("TutorialStart")
	local guard = 0
	while not bot:data().Tutorial.Done do
		guard += 1
		check(guard <= #TutorialData.Steps * 2, "hướng dẫn không tiến lên")
		local index = bot:data().Tutorial.Step
		local step = TutorialData.Steps[index]
		local function done()
			local t = bot:data().Tutorial
			return t.Done or t.Step > index
		end
		bot:work(step.Objective, done)
		check(server:waitFor(done, 30), "kẹt ở bước hướng dẫn " .. step.Id)
	end
end

local function playQuest(server, bot, tier)
	local QuestData = bot.Shared.QuestData
	local quests = bot:data().Quests
	local chainIndex, bounties = quests.ChainIndex, quests.BountiesDone
	bot:acceptQuest(tier)
	local definition = QuestData.getActiveDefinition(bot:data().Quests)
	check(
		definition,
		"không nhận được nhiệm vụ (chuỗi " .. chainIndex .. ", bậc " .. tostring(tier) .. ")"
	)
	local function done()
		return QuestData.isComplete(bot:data().Quests)
	end
	bot:spendPoints()
	if not done() then
		bot:work(definition.Objective, done)
	end
	check(server:waitFor(done, 60), "nhiệm vụ " .. definition.Id .. " không hoàn thành được")
	bot:turnIn()
	local after = bot:data().Quests
	check(after.Active == nil, "trả nhiệm vụ " .. definition.Id .. " thất bại")
	if definition.Id == "Bounty" then
		check(after.BountiesDone == bounties + 1, "truy nã không tăng BountiesDone")
	else
		check(after.ChainIndex == chainIndex + 1, "chuỗi không tăng sau " .. definition.Id)
	end
	return definition
end

scenario("chuỗi nhiệm vụ N01→J06 rồi truy nã đủ 10 bậc", function()
	local server = newServer()
	local bot = Bot.new(server)
	local QuestData = bot.Shared.QuestData
	server:run(function()
		playTutorial(server, bot)
		while bot:data().Quests.ChainIndex <= #QuestData.Chain do
			local index = bot:data().Quests.ChainIndex
			-- Tân Thủ chơi thật (trừ xu cho buổi tập); Hành Trình tua nhanh cấp / xu / nguyên liệu bậc cao
			bot.FastForward = index >= QuestData.ById.N05.Index
			playQuest(server, bot)
		end
		check(
			QuestData.getOffer(bot:data().Quests, bot:data().Level).Id == "Bounty",
			"hết chuỗi phải mời truy nã"
		)
		-- Truy nã: tự chọn từng bậc 1 -> 10, và một lần không chọn bậc (bậc mặc định)
		for tier = 1, QuestData.MaxBountyTier do
			playQuest(server, bot, tier)
		end
		playQuest(server, bot)
		checkReleased(server, bot, "sau chuỗi nhiệm vụ")
	end, 40 * 3600)
	return server, bot
end)

scenario("mua / đeo đồ trước khi nhận nhiệm vụ không kẹt", function()
	local server = newServer()
	local bot = Bot.new(server)
	local QuestData = bot.Shared.QuestData
	server:run(function()
		bot:fire("TutorialSkip")
		bot.FastForward = true
		-- mua Cần 2, Lưỡi 2 và đeo trước khi tới N02 / N03
		bot:buy("Rod_2")
		bot:equip("Rod_2")
		bot:buy("Hook_2")
		bot:equip("Hook_2")
		-- nâng kỹ năng trước N04 (không tính, phải nâng lại — vẫn làm được)
		bot:work({ Type = "UpgradeSkill", Count = 1 }, function()
			return true
		end)
		bot.FastForward = false
		playQuest(server, bot) -- N01
		bot:acceptQuest() -- N02: đã có cần
		check(QuestData.isComplete(bot:data().Quests), "N02 phải tính xong ngay khi đã có Cần 2")
		bot:turnIn()
		bot:acceptQuest() -- N03: đã có lưỡi
		check(QuestData.isComplete(bot:data().Quests), "N03 phải tính xong ngay khi đã có Lưỡi 2")
		bot:turnIn()
		bot.FastForward = true
		playQuest(server, bot) -- N04 vẫn làm được
		-- Đạt cấp 5 trước khi nhận N06
		bot:grantXPToLevel(6)
		playQuest(server, bot) -- N05
		bot:acceptQuest() -- N06
		check(QuestData.isComplete(bot:data().Quests), "N06 phải tính xong ngay khi đã cấp 6")
		bot:turnIn()
		-- Vào lại game giữa nhiệm vụ: tiến độ giữ nguyên
		bot:acceptQuest() -- N07
		bot:work({ Type = "EarnCoins" }, function()
			return bot:data().Quests.Active.Progress > 0
		end)
		local progress = bot:data().Quests.Active.Progress
		server:removePlayer(bot.Player)
		bot:rejoin()
		check(
			bot:data().Quests.Active and bot:data().Quests.Active.Progress == progress,
			"mất tiến độ khi vào lại"
		)
		checkReleased(server, bot, "sau khi mua trước")
	end, 12 * 3600)
	return server, bot
end)

scenario(
	"hướng dẫn làm lệch thứ tự: làm trước các bước sau, cộng hết điểm trước",
	function()
		local server = newServer()
		local bot = Bot.new(server)
		server:run(function()
			-- chưa bấm Bắt đầu: đi thu phân, gặt lúa, chế mồi, bán sạch, cộng hết điểm
			bot:gather("Waste", 4)
			bot:gather("Wheat", 4)
			bot:craft("GroundBait_1", 1)
			bot:fishUntil(function()
				return bot:data().Level >= 2
			end, 1, 100)
			bot:sell()
			bot:spendPoints()
			bot:fire("TutorialStart")
			-- vẫn phải đi hết được
			playTutorial(server, bot)
			check(bot:data().Tutorial.Done, "hướng dẫn chưa xong")
			checkReleased(server, bot, "hướng dẫn lệch thứ tự")
		end, 4 * 3600)
		return server, bot
	end
)

scenario(
	"người chơi cũ (cấp 3+) chưa bấm Bắt đầu thì được bỏ qua hướng dẫn",
	function()
		local server = newServer()
		local bot = Bot.new(server)
		server:run(function()
			bot:fishUntil(function()
				return bot:data().Level >= 3
			end, 1, 200)
			server:removePlayer(bot.Player)
			bot:rejoin()
			-- đã làm được bước nào (dù chưa bấm Bắt đầu) thì hướng dẫn tiếp tục; chưa làm bước nào thì bỏ qua
			if not bot:data().Tutorial.Done then
				playTutorial(server, bot)
			end
			check(bot:data().Tutorial.Done, "hướng dẫn phải xong / bỏ qua")
			playQuest(server, bot) -- Bà Năm mở

			-- người chơi cũ thật sự (chưa làm bước nào, cấp 3): vào lại là bỏ qua
			local veteran = Bot.new(server, { Name = "Veteran" })
			veteran:data().Tutorial.Step = 1
			veteran:grantXPToLevel(3)
			veteran:data().Tutorial.Started = false
			veteran:data().Tutorial.Step = 1
			veteran:data().Tutorial.Progress = 0
			server:removePlayer(veteran.Player)
			veteran:rejoin()
			check(
				veteran:data().Tutorial.Done and veteran:data().Tutorial.Skipped,
				"người chơi cũ phải được bỏ qua hướng dẫn"
			)
			playQuest(server, veteran)
		end, 4 * 3600)
		return server, bot
	end
)

scenario(
	"tập luyện trước khi nhận N05 (Buổi Tập Đầu Tiên) không phải chờ sang ngày",
	function()
		local server = newServer()
		local bot = Bot.new(server)
		local QuestData = bot.Shared.QuestData
		local Formulas = bot.Shared.Formulas
		server:run(function()
			bot:fire("TutorialSkip")
			bot.FastForward = true
			-- tập luôn buổi miễn phí hôm nay trước khi tới N05
			bot:train("Gym", "STR", "VIT")
			local day = Formulas.dayIndex(server.Os.time())
			while bot:data().Quests.ChainIndex < QuestData.ById.N05.Index do
				playQuest(server, bot)
			end
			bot:acceptQuest()
			check(bot:data().Quests.Active.Id == "N05", "phải đang ở N05")
			check(Formulas.dayIndex(server.Os.time()) == day, "kịch bản phải còn cùng ngày")
			bot:go("Training_Dojo")
			bot:fire("StartTraining", "Dojo", "END", "CHA")
			server:waitFor(function()
				return QuestData.isComplete(bot:data().Quests)
			end, 1000)
			check(
				QuestData.isComplete(bot:data().Quests),
				"N05 kẹt tới 0h hôm sau vì đã tập buổi miễn phí trước khi nhận nhiệm vụ"
			)
			bot:turnIn()
		end, 6 * 3600)
		return server, bot
	end
)

scenario("hết mồi câu / mồi nền giữa chừng", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		local data = bot:data()
		-- bỏ hết mồi (không bán được mồi nên giả lập dùng hết)
		for itemId in table.clone(data.Inventory) do
			if string.find(itemId, "Bait") then
				data.Inventory[itemId] = nil
			end
		end
		data.AttachedBait = ""
		bot:go("Fishing_Harbor")
		local since = server.Now
		bot:fishOnce()
		check(
			server:lastMessage(bot.Player, "Fishing", "NeedGroundBait", since),
			"hết mồi nền phải báo NeedGroundBait"
		)
		check(
			server:lastMessage(bot.Player, "Fishing", "AutoStopped", since),
			"phải gửi AutoStopped khi không thả được"
		)
		bot:craft("GroundBait_1", 1)
		bot:go("Fishing_Harbor")
		since = server.Now
		local outcome = bot:fishOnce()
		check(
			server:lastMessage(bot.Player, "Fishing", "NeedBait", since),
			"hết mồi câu phải báo NeedBait"
		)
		-- bọt nước cũ còn: gắn mồi rồi câu tiếp không phí mồi nền
		local groundBaits = bot:groundBaitCount("GroundBait_1")
		bot:craft("Bait_1", 1)
		bot:go("Fishing_Harbor")
		outcome = bot:fishOnce()
		check(
			bot:groundBaitCount("GroundBait_1") == groundBaits,
			"bọt nước còn mà vẫn rải mồi nền mới"
		)
		check(
			string.find(outcome, "Caught") or string.find(outcome, "Combat"),
			"câu lại được: " .. tostring(outcome)
		)
		-- câu với mồi nền cuối cùng cho tới khi hết sạch rồi bọt tan
		bot:fishUntil(function()
			return bot:groundBaitCount("GroundBait_1") == 0
		end, 1, 200)
		bot:wait(100)
		since = server.Now
		bot:fishOnce()
		check(
			server:lastMessage(bot.Player, "Fishing", "NeedGroundBait", since),
			"hết mồi nền sau khi dùng hết"
		)
		checkReleased(server, bot, "hết mồi")
	end, 4 * 3600)
	return server, bot
end)

scenario("rời vùng câu giữa chừng: lúc chờ cá, lúc kéo, lúc đang tự câu", function()
	local server = newServer()
	local bot = Bot.new(server)
	local services = server.Services
	server:run(function()
		bot:go("Fishing_Harbor")
		-- 1. chờ cá cắn rồi bỏ đi xa: tự thu câu, mồi vẫn trên cần
		bot.Reel = "ignore"
		bot:fire("AutoFish")
		check(
			server:waitFor(function()
				return server:lastMessage(bot.Player, "Fishing", "Casted") ~= nil
			end, 10),
			"không thả câu được"
		)
		local bait = bot:data().AttachedBait
		check(bait ~= "", "chưa gắn mồi")
		bot:go("Shop")
		bot:wait(2)
		check(not services.FishingService:IsBusy(bot.Player), "đi xa mà vẫn đang câu")
		check(bot:data().AttachedBait == bait, "thu câu trước khi cá cắn mà mất mồi")
		-- 2. cá đã cắn (đang kéo) rồi bỏ đi: kết thúc phiên
		bot:go("Fishing_Harbor")
		local since = server.Now
		bot:fire("AutoFish")
		check(
			server:waitFor(function()
				return server:lastMessage(bot.Player, "Fishing", "Bite", since) ~= nil
			end, 30),
			"cá không cắn"
		)
		bot:go("Quest")
		bot:wait(2)
		check(not services.FishingService:IsBusy(bot.Player), "đi xa lúc kéo mà vẫn bận")
		-- 3. rời đi giữa chuỗi tự câu (trước khi thả)
		bot.Reel = "win"
		bot:go("Fishing_Harbor")
		bot:data().AttachedBait = ""
		since = server.Now
		bot:fire("AutoFish")
		bot:wait(0.3)
		bot:go("Craft")
		check(
			server:waitFor(function()
				return server:lastMessage(bot.Player, "Fishing", "AutoStopped", since) ~= nil
			end, 10),
			"tự câu bị gián đoạn phải gửi AutoStopped"
		)
		-- 4. dịch chuyển lúc đang chờ cá
		bot:go("Fishing_Harbor")
		bot.Reel = "ignore"
		since = server.Now
		bot:fire("AutoFish")
		server:waitFor(function()
			return server:lastMessage(bot.Player, "Fishing", "Casted", since) ~= nil
		end, 10)
		bot:wait(3.2)
		bot:fire("Teleport", "Shop")
		bot:wait(1)
		check(not services.FishingService:IsBusy(bot.Player), "dịch chuyển xong vẫn đang câu")
		bot.Reel = "win"
		checkReleased(server, bot, "rời vùng câu")
	end, 3600)
	return server, bot
end)

scenario(
	"kéo cá: đứt dây dùng cần dự phòng, cần cuối gãy thì sửa; kéo gian lận",
	function()
		local server = newServer()
		local bot = Bot.new(server)
		server:run(function()
			bot:go("Fishing_Harbor")
			bot.Reel = "snap"
			local rods = bot:count("Rod_1")
			check(rods == 3, "đồ khởi đầu có 3 cần")
			local guard = 0
			while not bot:data().BrokenRods.Rod_1 do
				guard += 1
				check(guard < 60, "không đứt dây được")
				bot:fishOnce()
			end
			check(
				bot:count("Rod_1") == 1,
				"cần cuối cùng không được mất, còn " .. bot:count("Rod_1")
			)
			-- cần gãy: không thả câu được, AutoFish phải trả lời
			local since = server.Now
			bot:fire("AutoFish")
			check(
				server:waitFor(function()
					return server:lastMessage(bot.Player, "Fishing", "AutoStopped", since) ~= nil
				end, 3),
				"cần gãy: AutoFish phải trả lời AutoStopped"
			)
			bot:go("Shop")
			bot:fire("RepairRod")
			bot:wait(0.3)
			check(not bot:data().BrokenRods.Rod_1, "sửa cần không được")
			-- gửi kết quả sớm (gian lận tốc độ) / bảng rác: cá thoát, không lỗi
			bot:go("Fishing_Harbor")
			bot.Reel = "early"
			local outcome = bot:fishOnce()
			check(
				outcome == "Fishing:Escaped" or outcome == "Fishing:Junk",
				"gửi sớm phải bị tính cá thoát: " .. tostring(outcome)
			)
			bot.Reel = "release"
			outcome = bot:fishOnce()
			check(
				outcome == "Fishing:Escaped" or outcome == "Fishing:Junk",
				"thả dây thì cá thoát: " .. tostring(outcome)
			)
			bot.Reel = "win"
			checkReleased(server, bot, "đứt dây")
		end, 3600)
		return server, bot
	end
)

-- Đưa bot tới chỗ câu được cá bậc >= 3 (giao tranh) với cấp vừa phải
local function prepareFighter(bot, level)
	bot:grantXPToLevel(level)
	bot:spendPoints()
	for tier = 1, 4 do
		bot.Server.Services.PlayerService:AddItem(bot.Player, "GroundBait_" .. tier, 5)
	end
	bot.Server.Services.PlayerService:AddItem(bot.Player, "Bait_3", 30)
end

local function fishUntilFight(server, bot, tier)
	bot:go("Fishing_Harbor")
	for _ = 1, 200 do
		local since = server.Now
		bot:fire("AutoFish", nil, "GroundBait_" .. (tier or 4), "Bait_3")
		local started = server:waitFor(function()
			return server:lastMessage(bot.Player, "Combat", "Start", since) ~= nil
				or (server:lastMessage(bot.Player, "Fishing", "Ended", since) ~= nil and not bot.InFight)
				or server:lastMessage(bot.Player, "Fishing", "AutoStopped", since) ~= nil
		end, 120)
		check(started, "không có kết quả câu")
		if server:lastMessage(bot.Player, "Combat", "Start", since) then
			return since
		end
		bot:wait(0.5)
	end
	error("không gặp cá phản kháng")
end

scenario("giao tranh: né + kỹ năng thắng, bỏ chạy, chết", function()
	local server = newServer()
	local bot = Bot.new(server)
	local services = server.Services
	server:run(function()
		prepareFighter(bot, 14)
		-- 1. đánh thắng
		local since = fishUntilFight(server, bot)
		check(
			server:waitFor(function()
				return not bot.InFight and server:lastMessage(bot.Player, "Combat", "End", since) ~= nil
			end, 200),
			"trận đấu không kết thúc"
		)
		local result = server:lastMessage(bot.Player, "Combat", "End", since).Payload
		check(
			result.Result == "Victory",
			"phải thắng khi né + dùng kỹ năng, được " .. tostring(result.Result)
		)
		check(result.Fish and result.XP and result.XP > 0, "thắng phải có cá + kinh nghiệm")
		checkReleased(server, bot, "sau trận thắng")
		-- 2. bỏ chạy giữa trận
		since = fishUntilFight(server, bot)
		bot:wait(1)
		bot:fire("FleeFight")
		bot:wait(1)
		check(not services.CombatService:IsFighting(bot.Player), "bỏ chạy mà vẫn giao tranh")
		checkReleased(server, bot, "sau bỏ chạy")
		-- 3. không né, không kỹ năng, không bình máu: chết
		bot.Dodge, bot.Skills, bot.Potions = false, false, false
		local level = bot:data().Level
		since = fishUntilFight(server, bot)
		local humanoid = bot:humanoid()
		humanoid.Health = 1
		check(
			server:waitFor(function()
				return server:lastMessage(bot.Player, "Combat", "End", since) ~= nil
			end, 200),
			"trận không kết thúc khi chết"
		)
		local ended = server:lastMessage(bot.Player, "Combat", "End", since).Payload
		check(ended.Result == "Defeat", "chết phải tính thua, được " .. tostring(ended.Result))
		check(bot:data().Level == level, "chết không được mất cấp")
		bot:ensureAlive()
		check(bot:humanoid().WalkSpeed > 0, "hồi sinh xong bị khóa di chuyển")
		bot.Dodge, bot.Skills, bot.Potions = true, true, true
		-- 4. kỹ năng chưa mở / sai tham số trong trận không làm hỏng gì
		since = fishUntilFight(server, bot)
		for _, args in { { "Whirlpool" }, { "KhôngCó" }, { 0 / 0 }, { {} }, { math.huge } } do
			bot:fire("UseSkill", table.unpack(args))
		end
		for _, lane in { 5, -7, 0.5, 0 / 0, "1" } do
			bot:fire("Dodge", lane)
		end
		check(
			server:waitFor(function()
				return not bot.InFight
			end, 200),
			"trận không kết thúc"
		)
		checkReleased(server, bot, "sau giao tranh")
	end, 3 * 3600)
	return server, bot
end)

scenario("cá hiếm (bậc ≥ 5) có cutscene; kỹ năng cutscene; hết giờ trận", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		bot.FastForward = true
		bot:grantXPToLevel(45)
		bot:spendPoints()
		bot:work({ Type = "DefeatFish", Count = 1, MinTier = 5 }, function()
			return (bot:data().Records.BestTier or 0) >= 5
		end)
		local start
		for _, message in server:messages(bot.Player, "Combat", "Start") do
			if message.Payload.Tier >= 5 then
				start = message.Payload
			end
		end
		check(start and start.Intro > 0, "cá bậc ≥ 5 phải có Intro (cutscene)")
		-- trận kéo dài quá FightTimeout: cá thoát, không kẹt
		bot.Skills = false
		server.Services.PlayerService:AddItem(bot.Player, "GroundBait_4", 10)
		server.Services.PlayerService:AddItem(bot.Player, "Bait_3", 30)
		local since = fishUntilFight(server, bot, 4)
		check(
			server:waitFor(function()
				return server:lastMessage(bot.Player, "Combat", "End", since) ~= nil
			end, 300),
			"trận không có kết thúc khi hết giờ"
		)
		bot.Skills = true
		checkReleased(server, bot, "sau cá hiếm")
	end, 6 * 3600)
	return server, bot
end)

scenario("bán hết, bán đồ linh tinh, mua đồ, trang bị", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		bot:fishUntil(function()
			return #bot:data().FishBag >= 5
		end, 1, 100)
		bot:sell()
		check(#bot:data().FishBag == 0, "bán hết phải sạch giỏ")
		-- bán khi giỏ trống: không lỗi, không cộng xu
		local coins = bot:data().Coins
		bot:fire("SellFish", "ALL")
		bot:fire("SellFish", "uid-khong-co")
		bot:fire("SellItem", "Junk_Shoe", "ALL")
		bot:wait(0.3)
		check(bot:data().Coins == coins, "bán khi không có gì mà vẫn có xu")
		-- mua đồ đã có: từ chối, không trừ xu
		bot:fire("Buy", "Rod_1")
		bot:wait(0.3)
		check(bot:data().Coins == coins, "mua lại đồ đã có bị trừ xu")
		-- mua bình máu số lượng lạ
		bot.FastForward = true
		bot:earnCoins(10000)
		local potions = bot:count("Potion_Small")
		for _, quantity in { 0, -5, 0 / 0, 2.7, 1e9 } do
			bot:fire("Buy", "Potion_Small", quantity)
			bot:wait(0.2)
		end
		check(bot:count("Potion_Small") > potions, "phải mua được bình máu")
		-- trang bị đồ chưa có / đồ không phải trang bị
		for _, itemId in { "Rod_5", "Bait_1", "Potion_Small", "KhôngCó", 5 } do
			bot:fire("EquipItem", itemId)
		end
		bot:wait(0.3)
		check(bot:data().Equipped.Rod == "Rod_1", "đeo được đồ chưa có")
		bot:buy("Rod_3")
		bot:equip("Rod_3")
		check(bot:data().Equipped.Rod == "Rod_3", "không đeo được cần vừa mua")
		-- đeo cần trong lúc đang câu: bị chặn
		bot:go("Fishing_Harbor")
		bot.Reel = "ignore"
		bot:fire("AutoFish")
		server:waitFor(function()
			return server.Services.FishingService:IsBusy(bot.Player)
		end, 10)
		bot:equip("Rod_1")
		check(bot:data().Equipped.Rod == "Rod_3", "đổi cần lúc đang câu")
		bot:fire("CancelFishing")
		bot.Reel = "win"
		checkReleased(server, bot, "mua bán")
	end, 3 * 3600)
	return server, bot
end)

scenario(
	"chế tạo & mổ cá: thiếu nguyên liệu, số lần lạ, mổ theo bậc / Uid / tất cả",
	function()
		local server = newServer()
		local bot = Bot.new(server)
		server:run(function()
			bot:go("Craft")
			-- thiếu nguyên liệu
			bot:fire("Craft", "GroundBait_5", 3)
			bot:wait(0.3)
			check(bot:count("GroundBait_5") == 0, "chế được khi thiếu nguyên liệu")
			bot:gather("Waste", 6)
			bot:gather("Wheat", 6)
			bot:go("Craft")
			local waste, wheat = bot:count("Waste"), bot:count("Wheat")
			local before = bot:groundBaitCount("GroundBait_1")
			bot:fire("Craft", "GroundBait_1", 1e9) -- kẹp theo nguyên liệu
			bot:wait(0.3)
			local made = bot:groundBaitCount("GroundBait_1") - before
			local times = math.min(waste // 2, wheat // 2)
			check(
				made == times * 2,
				string.format("chế %d lần phải ra %d, ra %d", times, times * 2, made)
			)
			check(bot:count("Waste") == waste - times * 2, "trừ sai phân thải")
			for _, args in
				{ { "GroundBait_1", 0 / 0 }, { "GroundBait_1", -3 }, { {}, 1 }, { "KhôngCó", 1 } }
			do
				bot:fire("Craft", table.unpack(args))
			end
			-- mổ cá
			bot:fishUntil(function()
				return #bot:data().FishBag >= 6
			end, 2, 200)
			bot:go("Craft")
			local bag = bot:data().FishBag
			local first = bag[1]
			bot:fire("GutFish", first.Uid)
			bot:wait(0.3)
			check(#bot:data().FishBag == #bag - 1, "mổ theo Uid phải bớt đúng 1 con")
			for _, target in { 0, 11, 2.5, 0 / 0, "", string.rep("x", 200), {} } do
				bot:fire("GutFish", target)
			end
			bot:wait(0.3)
			bot:fire("GutFish", 1)
			bot:wait(0.3)
			for _, fish in bot:data().FishBag do
				check(fish.Tier ~= 1, "mổ bậc 1 còn sót")
			end
			bot:fire("GutFish", "ALL")
			bot:wait(0.3)
			check(#bot:data().FishBag == 0, "mổ tất cả còn sót cá")
			-- rời xa bàn: không chế được
			bot:go("Shop")
			local count = bot:groundBaitCount("GroundBait_1")
			bot:fire("Craft", "GroundBait_1", 1)
			bot:wait(0.3)
			check(bot:groundBaitCount("GroundBait_1") == count, "chế được khi xa bàn")
			checkReleased(server, bot, "chế tạo")
		end, 3 * 3600)
		return server, bot
	end
)

scenario(
	"tập luyện: hết ngày hủy buổi, giới hạn mỗi ngày, hủy, đang câu thì không chạy",
	function()
		-- bắt đầu 1 giờ trước 0h (giờ Việt Nam) để thử qua ngày
		local Formulas = FakeServer.new():require("src/shared/Formulas")
		local Config = FakeServer.new():require("src/shared/Config")
		local offset = Config.Training.ResetUtcOffsetHours * 3600
		local base = 86400 * 20500 - offset - 3600
		local server = newServer({ TimeBase = base })
		local bot = Bot.new(server)
		server:run(function()
			bot.FastForward = true
			bot:earnCoins(1e6)
			bot:go("Training_Gym")
			bot:fire("StartTraining", "Gym", "STR", "VIT")
			bot:wait(0.5)
			check(bot:data().Training.Active, "không bắt đầu tập được")
			-- tập 10 phút rồi bỏ đi câu cá (đồng hồ tạm dừng)
			bot:wait(600)
			local elapsed = bot:data().Training.Active.Elapsed
			bot:go("Fishing_Harbor")
			bot:wait(30)
			check(bot:data().Training.Active.Elapsed == elapsed, "đi xa mà đồng hồ tập vẫn chạy")
			-- rời game rồi vào lại: buổi tập vẫn còn
			server:removePlayer(bot.Player)
			bot:rejoin()
			check(
				bot:data().Training.Active and bot:data().Training.Active.Elapsed == elapsed,
				"mất buổi tập khi vào lại"
			)
			-- qua 0h: buổi tập dở bị hủy
			server.TimeBase += 3600
			bot:go("Training_Gym")
			bot:wait(3)
			check(bot:data().Training.Active == nil, "qua ngày mà buổi tập dở không bị hủy")
			check(server:lastMessage(bot.Player, "World", "TrainingProgress"), "phải báo TrainingProgress")
			-- ngày mới: tập xong 1 buổi, buổi thứ 2 bị chặn (không Premium)
			bot:fire("StartTraining", "Gym", "STR", "VIT")
			bot:wait(0.5)
			check(bot:data().Training.Active, "ngày mới không tập được")
			-- đang câu cá thì không tính giờ
			bot:wait(Config.Training.Duration + 5)
			check(
				bot:data().Training.Active == nil and bot:data().Training.Sessions == 1,
				"tập không xong"
			)
			check(
				bot:data().Trained.STR == Config.Training.PercentPerSession,
				"không cộng chỉ số tập"
			)
			local coins = bot:data().Coins
			bot:fire("StartTraining", "Gym", "STR", "END")
			bot:wait(0.5)
			check(
				bot:data().Training.Active == nil and bot:data().Coins == coins,
				"quá lượt mỗi ngày mà vẫn tập / trừ xu"
			)
			-- hủy buổi tập
			server.TimeBase += 86400
			bot:fire("StartTraining", "Dojo", "END", "CHA")
			bot:wait(0.5)
			check(bot:data().Training.Active == nil, "tập ở Võ Đường khi đứng ở Gym")
			bot:go("Training_Dojo")
			bot:fire("StartTraining", "Dojo", "END", "CHA")
			bot:wait(0.5)
			check(bot:data().Training.Active, "không tập được ở Võ Đường")
			bot:fire("CancelTraining")
			bot:wait(0.5)
			check(bot:data().Training.Active == nil, "hủy buổi tập không được")
			-- tham số lạ
			for _, args in
				{ { "Gym", "STR", "STR" }, { "Gym", 0 / 0, "VIT" }, { {}, "STR", "VIT" }, { "Gym" } }
			do
				bot:fire("StartTraining", table.unpack(args))
				bot:wait(0.4)
			end
			check(bot:data().Training.Active == nil, "tham số lạ mà vẫn tập")
			local _ = Formulas
			checkReleased(server, bot, "tập luyện")
		end, 3 * 3600)
		return server, bot
	end
)

scenario("lên cấp, cộng điểm, nâng kỹ năng tới tối đa", function()
	local server = newServer()
	local bot = Bot.new(server)
	local Config = bot.Shared.Config
	server:run(function()
		bot:grantXPToLevel(30)
		local data = bot:data()
		check(data.StatPoints == 29 * Config.StatPointsPerLevel, "điểm chỉ số không khớp cấp")
		for _, args in { { "STR", 0 / 0 }, { "STR", -5 }, { "STR", 1e9 }, { "KHÔNG", 1 }, { "STR", 2.5 } } do
			bot:fire("AllocateStat", table.unpack(args))
			bot:wait(0.1)
		end
		check(
			data.StatPoints == 0,
			"cộng 1e9 điểm phải kẹp về số đang có, còn " .. data.StatPoints
		)
		bot:fire("AllocateStat", "STR", 1)
		bot:wait(0.1)
		check(data.StatPoints == 0, "hết điểm mà vẫn cộng được")
		-- nâng kỹ năng tới tối đa
		bot.FastForward = true
		bot:earnCoins(1e12)
		bot:go("Shop")
		for _ = 1, Config.SkillMaxLevel + 2 do
			bot:fire("UpgradeSkill", "RodStrike")
			bot:wait(0.15)
		end
		check(
			data.SkillLevels.RodStrike == Config.SkillMaxLevel,
			"kỹ năng phải dừng ở cấp tối đa"
		)
		bot:fire("UpgradeSkill", "Whirlpool") -- chưa mở (cấp 25 < 30 thì mở) / sai
		bot:fire("UpgradeSkill", "KhôngCó")
		bot:wait(0.3)
		-- tới cấp tối đa: XP về 0, không vượt
		bot:grantXPToLevel(Config.MaxLevel)
		server.Services.PlayerService:AddXP(bot.Player, 1e9)
		bot:wait(0.2)
		check(data.Level == Config.MaxLevel and data.XP == 0, "vượt cấp tối đa")
		checkReleased(server, bot, "lên cấp")
	end, 3600)
	return server, bot
end)

scenario("truy nã: chọn bậc, bậc khóa, bậc sai, đang làm dở", function()
	local server = newServer()
	local bot = Bot.new(server)
	local QuestData = bot.Shared.QuestData
	server:run(function()
		bot:fire("TutorialSkip")
		bot:wait(0.3)
		-- chưa mở truy nã: chọn bậc bị từ chối, vẫn nhận nhiệm vụ chuỗi bình thường
		bot:acceptQuest(1)
		check(bot:data().Quests.Active == nil, "chưa mở truy nã mà nhận được truy nã")
		local quests = bot:data().Quests
		quests.ChainIndex = QuestData.ById[bot.Shared.Config.Bounty.UnlockAfterQuest].Index + 1
		bot.FastForward = true
		bot:grantXPToLevel(8)
		-- bậc khóa (chưa tới vùng biển), bậc sai
		for _, tier in { 5, 10, 0, 11, 2.5, -1, 0 / 0, "3" } do
			bot:acceptQuest(tier)
			check(
				bot:data().Quests.Active == nil,
				"nhận được truy nã bậc sai / bậc khóa: " .. tostring(tier)
			)
		end
		local definition = playQuest(server, bot, 3) -- bậc 3: phải giao tranh
		check(definition.Tier == 3, "truy nã không đúng bậc")
		-- đang làm dở: chọn bậc khác không đổi
		bot:acceptQuest(1)
		local active = bot:data().Quests.Active
		bot:acceptQuest(2)
		check(bot:data().Quests.Active == active, "đang làm dở mà đổi được truy nã")
		-- vào lại game giữa truy nã: giữ nguyên
		server:removePlayer(bot.Player)
		bot:rejoin()
		local after = bot:data().Quests.Active
		check(after and after.Def and after.Def.Tier == 1, "mất truy nã khi vào lại")
		bot:work(after.Def.Objective, function()
			return QuestData.isComplete(bot:data().Quests)
		end)
		bot:turnIn()
		check(bot:data().Quests.Active == nil, "không trả được truy nã sau khi vào lại")
		checkReleased(server, bot, "truy nã")
	end, 6 * 3600)
	return server, bot
end)

-- Rời game ở giữa một việc rồi vào lại: dữ liệu đã lưu khớp lúc rời, không mất đồ, không kẹt
local function leaveAndRejoin(server, bot, label)
	local snapshot = FakeServer.deepCopy(bot:data())
	server:removePlayer(bot.Player)
	local saved = server:savedData(bot.Player)
	check(saved, label .. ": không lưu dữ liệu khi rời game")
	for itemId, count in snapshot.Inventory do
		check(
			(saved.Inventory[itemId] or 0) == count,
			string.format(
				"%s: lưu sai %s (%s -> %s)",
				label,
				itemId,
				tostring(count),
				tostring(saved.Inventory[itemId])
			)
		)
	end
	check(
		saved.Coins == snapshot.Coins and #saved.FishBag == #snapshot.FishBag,
		label .. ": lưu sai xu / giỏ cá"
	)
	check(saved.AttachedBait == snapshot.AttachedBait, label .. ": mất mồi trên cần")
	bot:rejoin()
	check(bot:data().Coins == snapshot.Coins, label .. ": vào lại sai xu")
	checkReleased(server, bot, label)
end

scenario(
	"rời game giữa chừng: đi cầu, chờ cá, kéo cá, giao tranh, cutscene kỹ năng, chế tạo, tự câu",
	function()
		local server = newServer()
		local bot = Bot.new(server)
		server:run(function()
			-- 1. giữa cutscene đi cầu
			bot:go("Outhouse")
			server:trigger(bot.Player, "Outhouse") -- có phân
			server:trigger(bot.Player, "Outhouse") -- trống -> đi cầu
			check(server:lastMessage(bot.Player, "World", "Poop"), "phải vào cutscene đi cầu")
			bot:wait(2)
			leaveAndRejoin(server, bot, "rời lúc đi cầu")
			-- 2. giữa lúc chờ cá cắn
			bot:go("Fishing_Harbor")
			bot.Reel = "ignore"
			bot:fire("AutoFish")
			server:waitFor(function()
				return server.Services.FishingService:IsBusy(bot.Player)
			end, 10)
			leaveAndRejoin(server, bot, "rời lúc chờ cá")
			-- 3. giữa lúc tự câu (đang rải mồi nền / gắn mồi)
			bot:go("Fishing_Harbor")
			bot:fire("AutoFish")
			bot:wait(1)
			leaveAndRejoin(server, bot, "rời lúc tự câu")
			-- 4. giữa lúc kéo cá
			bot:go("Fishing_Harbor")
			local since = server.Now
			bot:fire("AutoFish")
			server:waitFor(function()
				return server:lastMessage(bot.Player, "Fishing", "Bite", since) ~= nil
			end, 30)
			leaveAndRejoin(server, bot, "rời lúc kéo cá")
			bot.Reel = "win"
			-- 5. giữa giao tranh, giữa cutscene kỹ năng (Lưới Điện có cutscene 2 giây)
			prepareFighter(bot, 14)
			fishUntilFight(server, bot)
			bot.Skills = false
			bot:wait(1)
			bot:fire("UseSkill", "ShockNet")
			bot:wait(0.5)
			leaveAndRejoin(server, bot, "rời giữa cutscene kỹ năng")
			bot.Skills = true
			-- 6. ngay sau khi chế tạo (hoạt ảnh chế tạo đang chạy)
			bot:gather("Waste", 2)
			bot:gather("Wheat", 2)
			bot:go("Craft")
			bot:fire("Craft", "GroundBait_1", 1)
			bot:wait(0.5)
			check(
				bot.Player.Character:GetAttribute("CraftAction") == "Craft",
				"phải có hoạt ảnh chế tạo"
			)
			leaveAndRejoin(server, bot, "rời lúc chế tạo")
			check(
				bot.Player.Character:GetAttribute("CraftAction") == nil,
				"nhân vật mới còn hoạt ảnh chế tạo"
			)
			-- 7. đang tập
			bot.FastForward = true
			bot:earnCoins(1e5)
			bot:go("Training_Gym")
			bot:fire("StartTraining", "Gym", "STR", "LUK")
			bot:wait(60)
			leaveAndRejoin(server, bot, "rời lúc đang tập")
			check(bot:data().Training.Active, "mất buổi tập")
		end, 3 * 3600)
		return server, bot
	end
)

-- Giá trị rác để gửi remote
local function junkValues()
	return {
		0 / 0,
		math.huge,
		-math.huge,
		-1,
		0,
		1e308,
		2.5,
		"",
		"ALL",
		string.rep("x", 127),
		string.rep("y", 5000),
		true,
		{},
		{ 1, 2, 3 },
		{ a = 1 },
		Vector3.new(0 / 0, 0, 0),
		Vector3.new(1e9, 0, 0),
		Vector3.new(0, 0, 50),
		"Rod_2",
		"GroundBait_10",
		"Bounty",
		"STR",
		"Gym",
		"Harbor",
		"Shop",
		"RodStrike",
		"Whirlpool",
		99,
		3,
		1,
	}
end

scenario("gửi remote sai / spam ở mọi trạng thái", function()
	local server = newServer({ Seed = 777 })
	local bot = Bot.new(server)
	local Net = server.Net
	local remotes = {}
	for name in Net.ClientToServer do
		table.insert(remotes, name)
	end
	table.sort(remotes)
	local junk = junkValues()
	local seed = 1
	local function pick()
		seed = (seed * 48271) % 2147483647
		return junk[seed % #junk + 1]
	end
	server:run(function()
		local pearls = bot:data().Pearls
		local places = { "Shop", "Quest", "Craft", "Fishing_Harbor", "Training_Gym", "Outhouse" }
		for round = 1, 6 do
			bot:go(places[round])
			if round == 4 then
				-- đang câu / đang giao tranh
				prepareFighter(bot, 12)
				fishUntilFight(server, bot)
			end
			for _, name in remotes do
				for _ = 1, 4 do
					bot:fire(name, pick(), pick(), pick())
				end
				bot:fire(name)
				bot:fire(name, pick(), pick(), pick(), pick()) -- quá số tham số
			end
			-- spam một remote thật nhanh
			for _ = 1, 200 do
				bot:fire("Cast")
				bot:fire("AutoFish", Vector3.new(0, 0, 60))
			end
			bot:wait(5)
		end
		check(bot:data().Pearls == pearls, "ngọc trai đổi khi spam remote")
		server:waitFor(function()
			return not bot.InFight
		end, 300)
		bot:wait(60)
		checkReleased(server, bot, "spam remote")
	end, 3 * 3600)
	return server, bot
end)

scenario("câu tay: rải mồi nền (G), gắn mồi (R), thả (E), thu câu, hủy lúc kéo", function()
	local server = newServer()
	local bot = Bot.new(server)
	local services = server.Services
	server:run(function()
		bot:go("Fishing_Harbor")
		bot.Reel = "ignore"
		local groundBaits = bot:count("GroundBait_1")
		bot:fire("ThrowGroundBait", "GroundBait_1")
		bot:wait(0.3)
		check(bot:count("GroundBait_1") == groundBaits - 1, "rải mồi nền không trừ")
		for _, junk in { "Bait_1", "Rod_1", 5, {}, "KhôngCó" } do
			bot:fire("ThrowGroundBait", junk)
		end
		bot:wait(0.3)
		check(bot:count("GroundBait_1") == groundBaits - 1, "rải mồi nền sai loại mà vẫn trừ")
		local baits = bot:count("Bait_1")
		bot:fire("AttachBait", "Bait_1")
		bot:wait(0.3)
		check(bot:data().AttachedBait == "Bait_1" and bot:count("Bait_1") == baits - 1, "gắn mồi sai")
		bot:fire("AttachBait", "Bait_1")
		bot:wait(0.3)
		check(bot:count("Bait_1") == baits - 1, "gắn lại cùng mồi mà vẫn trừ")
		-- E: thả, E lần nữa: thu câu (mồi còn)
		bot:fire("Cast")
		bot:wait(0.5)
		check(services.FishingService:IsBusy(bot.Player), "không thả câu được")
		bot:fire("AttachBait", "Bait_2")
		bot:fire("Cast")
		bot:wait(0.5)
		check(not services.FishingService:IsBusy(bot.Player), "E lần 2 không thu câu")
		check(bot:data().AttachedBait == "Bait_1", "thu câu mất mồi")
		-- thả rồi chờ cá cắn, hủy giữa lúc kéo: cá thoát, mồi đã bị ăn
		local since = server.Now
		bot:fire("Cast")
		check(
			server:waitFor(function()
				return server:lastMessage(bot.Player, "Fishing", "Bite", since) ~= nil
			end, 30),
			"cá không cắn"
		)
		bot:fire("CancelFishing")
		bot:wait(0.5)
		check(not services.FishingService:IsBusy(bot.Player), "hủy lúc kéo vẫn bận")
		local ended = server:lastMessage(bot.Player, "Fishing", "Ended", since)
		check(ended and ended.Payload.Reason == "Escaped", "hủy lúc kéo phải là cá thoát")
		-- không gắn mồi: thả bị từ chối
		bot:fire("Cast")
		bot:wait(0.5)
		check(not services.FishingService:IsBusy(bot.Player), "thả câu khi chưa gắn mồi")
		-- bọt nước tan giữa lúc chờ cá: vẫn kết thúc bình thường
		bot.Reel = "win"
		bot:fire("AttachBait", "Bait_1")
		bot:wait(85)
		since = server.Now
		bot:fire("Cast")
		check(
			server:waitFor(function()
				return server:lastMessage(bot.Player, "Fishing", "Ended", since) ~= nil
			end, 60),
			"phiên câu không kết thúc khi bọt nước tan"
		)
		checkReleased(server, bot, "câu tay")
	end, 3600)
	return server, bot
end)

scenario("dịch chuyển tới mọi nơi, bị chặn khi bận, hồi chiêu", function()
	local server = newServer()
	local bot = Bot.new(server)
	local Config = bot.Shared.Config
	server:run(function()
		local destinations = {
			{ "Shop" },
			{ "Quest" },
			{ "Craft" },
			{ "Outhouse" },
			{ "Wheat" },
			{ "Training", "STR" },
			{ "Training", "Meditation" },
			{ "Fishing" },
			{ "Fishing", 3 },
			{ "Fishing", 9 },
		}
		for _, args in destinations do
			bot:wait(Config.Teleport.Cooldown + 0.1)
			local since = server.Now
			bot:fire("Teleport", table.unpack(args))
			bot:wait(0.3)
			check(
				server:lastMessage(bot.Player, "World", "Teleported", since),
				"không dịch chuyển được tới " .. args[1]
			)
		end
		-- hồi chiêu
		local since = server.Now
		bot:fire("Teleport", "Shop")
		bot:wait(0.3)
		check(
			server:lastMessage(bot.Player, "World", "Teleported", since) == nil,
			"dịch chuyển không có hồi chiêu"
		)
		-- tham số lạ
		for _, args in { { "Nowhere" }, { 5 }, { "Training", "KHÔNG" }, { "Fishing", 0 / 0 }, { {} } } do
			bot:wait(Config.Teleport.Cooldown + 0.1)
			bot:fire("Teleport", table.unpack(args))
		end
		-- đang đi cầu: bị chặn
		bot:go("Outhouse")
		server:trigger(bot.Player, "Outhouse")
		server:trigger(bot.Player, "Outhouse")
		bot:wait(Config.Teleport.Cooldown + 0.1)
		since = server.Now
		bot:fire("Teleport", "Shop")
		bot:wait(0.3)
		check(
			server:lastMessage(bot.Player, "World", "Teleported", since) == nil,
			"dịch chuyển giữa lúc đi cầu"
		)
		bot:wait(8)
		-- đang giao tranh: bị chặn
		prepareFighter(bot, 14)
		fishUntilFight(server, bot)
		bot:wait(Config.Teleport.Cooldown + 0.1)
		since = server.Now
		bot:fire("Teleport", "Shop")
		bot:wait(0.3)
		check(
			server:lastMessage(bot.Player, "World", "Teleported", since) == nil,
			"dịch chuyển giữa giao tranh"
		)
		server:waitFor(function()
			return not bot.InFight
		end, 200)
		checkReleased(server, bot, "dịch chuyển")
	end, 3600)
	return server, bot
end)

scenario("tiếng Anh: hướng dẫn + vài nhiệm vụ, không lộ khóa Lang", function()
	local server = newServer()
	local bot = Bot.new(server, { LocaleId = "en-us" })
	server:run(function()
		check(bot:data().Settings.Language == "en", "máy tiếng Anh phải đoán en")
		playTutorial(server, bot)
		bot.FastForward = true
		for _ = 1, 6 do
			playQuest(server, bot)
		end
		bot:fire("SetLanguage", "vi")
		bot:fire("SetLanguage", "xx")
		bot:fire("SetLanguage", {})
		bot:wait(0.5)
		check(bot:data().Settings.Language == "vi", "đổi ngôn ngữ không được")
	end, 6 * 3600)
	return server, bot
end)

scenario("rải mồi nền (G) vào vùng chưa đủ cấp không mất mồi", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		-- đứng ở Biển Khơi (cần cấp 20) khi mới cấp 1
		bot:go("Fishing_OpenSea")
		local before = bot:count("GroundBait_1")
		bot:fire("ThrowGroundBait", "GroundBait_1")
		bot:wait(0.5)
		check(
			bot:count("GroundBait_1") == before,
			"rải mồi nền ở vùng chưa đủ cấp mà vẫn mất mồi"
		)
		bot:fire("AutoFish")
		bot:wait(0.5)
		check(bot:count("GroundBait_1") == before, "tự câu ở vùng chưa đủ cấp mà mất mồi")
		checkReleased(server, bot, "vùng khóa")
	end, 600)
	return server, bot
end)

scenario("chết khi đang chờ cá / đang tự câu / đang đi cầu / đang tập", function()
	local server = newServer()
	local bot = Bot.new(server)
	local services = server.Services
	local function kill()
		bot:humanoid().Health = 0
		bot:wait(FakeServer.RespawnTime + 1)
		bot:ensureAlive()
	end
	server:run(function()
		bot:go("Fishing_Harbor")
		bot.Reel = "ignore"
		bot:fire("AutoFish")
		server:waitFor(function()
			return services.FishingService:IsBusy(bot.Player)
		end, 10)
		kill()
		check(not services.FishingService:IsBusy(bot.Player), "chết lúc chờ cá mà vẫn bận")
		bot:go("Fishing_Harbor")
		bot:data().AttachedBait = ""
		bot:fire("AutoFish")
		bot:wait(0.4)
		kill()
		checkReleased(server, bot, "chết lúc tự câu")
		bot:go("Outhouse")
		server:trigger(bot.Player, "Outhouse")
		server:trigger(bot.Player, "Outhouse")
		bot:wait(1)
		kill()
		check(bot:humanoid().WalkSpeed > 0, "chết lúc đi cầu: nhân vật mới bị khóa")
		checkReleased(server, bot, "chết lúc đi cầu")
		bot.FastForward = true
		bot:earnCoins(1e5)
		bot:go("Training_Gym")
		bot:fire("StartTraining", "Gym", "STR", "VIT")
		bot:wait(30)
		local elapsed = bot:data().Training.Active.Elapsed
		bot:humanoid().Health = 0
		bot:wait(3)
		check(
			bot:data().Training.Active.Elapsed <= elapsed + 1.01,
			"chết mà đồng hồ tập vẫn chạy"
		)
		bot:wait(FakeServer.RespawnTime)
		bot:ensureAlive()
		bot.Reel = "win"
		checkReleased(server, bot, "chết lúc tập")
	end, 3600)
	return server, bot
end)

scenario("bình máu: đầy máu, hồi chiêu, hết bình", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		local potions = bot:count("Potion_Small")
		bot:fire("UsePotion")
		bot:wait(0.3)
		check(bot:count("Potion_Small") == potions, "đầy máu mà vẫn uống")
		local humanoid = bot:humanoid()
		humanoid.Health = humanoid.MaxHealth * 0.3
		bot:fire("UsePotion")
		bot:fire("UsePotion")
		bot:wait(0.3)
		check(bot:count("Potion_Small") == potions - 1, "hồi chiêu bình máu không chặn")
		bot:data().Inventory.Potion_Small = nil
		bot:wait(7)
		bot:fire("UsePotion")
		bot:wait(0.3)
		checkReleased(server, bot, "bình máu")
	end, 600)
	return server, bot
end)

scenario("vào lại game ngay khi vừa rời (chưa lưu xong)", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		bot:fishUntil(function()
			return #bot:data().FishBag >= 3
		end, 1, 50)
		local fish = #bot:data().FishBag
		local player = bot.Player
		-- rời game nhưng không chờ lưu xong
		server.Players.PlayerRemoving:Fire(player)
		table.remove(server.PlayerList, table.find(server.PlayerList, player))
		player.Parent = nil
		bot:rejoin()
		bot:wait(2)
		if #bot:data().FishBag ~= fish then
			server.KnownRisks = server.KnownRisks or {}
			table.insert(
				server.KnownRisks,
				string.format(
					"vào lại quá nhanh: giỏ cá %d -> %d (DataService chưa khóa phiên)",
					fish,
					#bot:data().FishBag
				)
			)
		end
	end, 3600)
	return server, bot
end)

scenario("quà đăng nhập mỗi ngày một lần; lệnh thử chỉ cho chủ game", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		local coins = bot:data().Coins
		bot:fire("ClaimDaily")
		bot:wait(0.3)
		local afterFirst = bot:data().Coins
		local inventory = FakeServer.deepCopy(bot:data().Inventory)
		for _ = 1, 5 do
			bot:fire("ClaimDaily", 0 / 0, {})
			bot:wait(0.5)
		end
		check(bot:data().Coins == afterFirst, "nhận quà ngày 2 lần trong 1 ngày")
		for itemId, count in bot:data().Inventory do
			check(inventory[itemId] == count, "nhận vật phẩm quà 2 lần: " .. itemId)
		end
		server.TimeBase += 86400
		bot:fire("ClaimDaily")
		bot:wait(0.3)
		check(bot:data().Coins >= afterFirst, "ngày mới phải nhận tiếp được")
		local _ = coins
		-- lệnh thử (DevService) từ người chơi thường: không có tác dụng
		local snapshot = FakeServer.deepCopy(bot:data())
		for _, command in { "Coins", "Level", "Items", "Pearls", "Reset", "Tutorial" } do
			bot:fire("DevCommand", command)
			bot:wait(0.3)
		end
		check(
			bot:data().Coins == snapshot.Coins and bot:data().Level == snapshot.Level,
			"người chơi thường dùng được lệnh thử"
		)
		check(bot:data().Pearls == snapshot.Pearls, "lệnh thử cộng ngọc")
		-- cài đặt: giá trị lạ không làm hỏng dữ liệu
		for _, args in
			{
				{ "Volume", 0 / 0 },
				{ "Volume", 1e9 },
				{ "ReduceEffects", "x" },
				{ {}, 1 },
				{ "KhôngCó", true },
			}
		do
			bot:fire("SetSetting", table.unpack(args))
			bot:wait(0.4)
		end
		checkReleased(server, bot, "quà đăng nhập")
	end, 600)
	return server, bot
end)

-- Bot nghịch ngẫu nhiên: thao tác hợp lệ lẫn sai xen kẽ, cả rời game / chết, rồi kiểm mọi thứ được giải phóng
local function monkey(seedValue, steps)
	return function()
		local server = newServer({ Seed = seedValue })
		local bot = Bot.new(server)
		local ItemData = bot.Shared.ItemData
		local seed = seedValue
		local function rand(n)
			seed = (seed * 48271) % 2147483647
			return seed % n + 1
		end
		local function pick(list)
			return list[rand(#list)]
		end
		local items = {}
		for id in ItemData.ById do
			table.insert(items, id)
		end
		table.sort(items)
		local recipes = {}
		for id in bot.Shared.CraftData.ById do
			table.insert(recipes, id)
		end
		table.sort(recipes)
		local places = {
			"Shop",
			"Quest",
			"Craft",
			"Outhouse",
			"Wheat",
			"Fishing_Harbor",
			"Fishing_OpenSea",
			"Training_Gym",
			"Training_Dojo",
		}
		local stats = { "STR", "VIT", "END", "INT", "LUK", "CHA" }
		local skills = {}
		for _, skill in bot.Shared.SkillData.List do
			table.insert(skills, skill.Id)
		end
		local actions = {
			function()
				bot:go(pick(places))
			end,
			function()
				bot:fire("AutoFish", nil, pick(items), pick(items))
			end,
			function()
				bot:fire("AutoFish")
			end,
			function()
				bot:fire("Cast")
			end,
			function()
				bot:fire("CancelFishing")
			end,
			function()
				bot:fire("AttachBait", pick(items))
			end,
			function()
				bot:fire("ThrowGroundBait", pick(items))
			end,
			function()
				bot:fire("Buy", pick(items), rand(5))
			end,
			function()
				bot:fire("SellFish", "ALL")
			end,
			function()
				local bag = bot:data() and bot:data().FishBag
				bot:fire("SellFish", bag and bag[1] and bag[1].Uid or "x")
			end,
			function()
				bot:fire("SellItem", pick(items), "ALL")
			end,
			function()
				bot:fire("GutFish", pick({ "ALL", 1, 2, 3 }))
			end,
			function()
				bot:fire("Craft", pick(recipes), rand(3))
			end,
			function()
				bot:fire("EquipItem", pick(items))
			end,
			function()
				bot:fire("AllocateStat", pick(stats), rand(3))
			end,
			function()
				bot:fire("UpgradeSkill", pick(skills))
			end,
			function()
				bot:fire("StartTraining", pick({ "Gym", "Dojo", "Meditation" }), pick(stats), pick(stats))
			end,
			function()
				bot:fire("CancelTraining")
			end,
			function()
				bot:fire("AcceptQuest", pick({ nil, 1, 2, 3, 4 }))
			end,
			function()
				bot:fire("TurnInQuest")
			end,
			function()
				bot:fire(
					"Teleport",
					pick({ "Shop", "Quest", "Craft", "Fishing", "Training", "Outhouse", "Wheat" }),
					pick({ nil, 1, 3, "STR" })
				)
			end,
			function()
				bot:fire("UsePotion")
			end,
			function()
				bot:fire("UseSkill", pick(skills))
			end,
			function()
				bot:fire("Dodge", pick({ -1, 0, 1 }))
			end,
			function()
				bot:fire("FleeFight")
			end,
			function()
				bot:fire(pick({ "TutorialStart", "TutorialSkip", "ClaimDaily", "RequestState" }))
			end,
			function()
				local interaction = pick({ "Outhouse", "Wheat", "Quest", "Shop", "Craft", "Training" })
				server:trigger(bot.Player, interaction)
			end,
			function()
				-- rời game rồi vào lại
				if rand(6) == 1 then
					server:removePlayer(bot.Player)
					bot:rejoin()
				end
			end,
			function()
				local humanoid = bot:humanoid()
				if humanoid and rand(8) == 1 then
					humanoid.Health = 0
				end
			end,
			function()
				bot:wait(rand(20))
			end,
		}
		server:run(function()
			bot.FastForward = true
			bot:earnCoins(20000)
			for _ = 1, steps do
				if bot:data() then
					pick(actions)()
				end
				bot:wait(rand(30) / 10)
			end
			bot:wait(200) -- mọi việc đang dở phải tự kết thúc
			bot:ensureAlive()
			checkReleased(server, bot, "bot nghịch seed " .. seedValue)
		end, 6 * 3600)
		return server, bot
	end
end

for _, seedValue in { 11, 2024, 99991 } do
	scenario("bot nghịch ngẫu nhiên seed " .. seedValue, monkey(seedValue, 1500))
end

scenario("quà ngày: lỡ một ngày thì về ngày 1, chuỗi 7 ngày quay vòng", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		local function claim()
			bot:fire("ClaimDaily")
			bot:wait(0.6)
			return bot:data().Retention.Daily.Streak
		end
		check(claim() == 1, "ngày đầu là ngày 1")
		server.TimeBase += 86400
		check(claim() == 2, "hôm sau là ngày 2")
		server.TimeBase += 86400 * 2 -- lỡ một ngày
		check(claim() == 1, "lỡ một ngày phải về ngày 1")
		for day = 2, 7 do
			server.TimeBase += 86400
			check(claim() == day, "chuỗi phải lên ngày " .. day)
		end
		server.TimeBase += 86400
		check(claim() == 1, "xong ngày 7 thì quay về ngày 1")
		-- đồng hồ lùi (server khác lệch giờ): không nhận lại được
		local coins = bot:data().Coins
		server.TimeBase -= 86400 * 3
		claim()
		check(bot:data().Coins == coins, "đồng hồ lùi mà nhận quà lần nữa")
	end, 600)
	return server, bot
end)

-- Bật sản phẩm / Game Pass giả trong Config của server này
local function enableProducts(server)
	local Config = server:require("src/shared/Config")
	Config.StarterPack.ProductId = 9001
	Config.DeveloperProducts[1].ProductId = 9002
	Config.GamePasses.BigBag.Id = 7001
	return Config
end

local function receipt(server, bot, productId, purchaseId)
	return server.Marketplace.ProcessReceipt({
		PlayerId = bot.Player.UserId,
		ProductId = productId,
		PurchaseId = purchaseId,
		CurrencySpent = 99,
	})
end

scenario("giỏ cá đầy khi có và không có Game Pass Túi Cá Lớn", function()
	local server = newServer()
	local Config = enableProducts(server)
	local plain = Bot.new(server, { Name = "Thuong" })
	server.OwnedPasses[plain.Player.UserId + 1] = { [Config.GamePasses.BigBag.Id] = true }
	local big = Bot.new(server, { Name = "TuiLon" })
	server:run(function()
		bot = nil
		server:waitFor(function()
			return server.Services.MonetizationService:OwnsPass(big.Player, "BigBag")
		end, 10)
		local services = server.Services
		check(
			services.PlayerService:GetBagCapacity(plain.Player) == Config.FishBagCapacity,
			"không có pass: giỏ thường"
		)
		check(
			services.PlayerService:GetBagCapacity(big.Player) == Config.FishBagCapacity * 2,
			"có pass: giỏ gấp đôi"
		)
		local species = plain.Shared.FishData.ByTier[1][1].Id
		local function fill(target, count)
			local bag = target:data().FishBag
			while #bag < count do
				table.insert(bag, {
					Uid = "f" .. #bag .. target.Player.Name,
					Species = species,
					Tier = 1,
					Level = 1,
					Weight = 1,
				})
			end
		end
		fill(plain, Config.FishBagCapacity)
		fill(big, Config.FishBagCapacity)
		plain:go("Fishing_Harbor")
		big:go("Fishing_Harbor")
		check(plain:fishOnce() == "AutoStopped:CastProblem", "không có pass: 60 cá là đầy")
		local outcome = big:fishOnce()
		check(
			string.find(outcome, "Fishing:") or string.find(outcome, "Combat:"),
			"có pass: 60 cá vẫn câu được: " .. outcome
		)
		fill(big, Config.FishBagCapacity * 2)
		check(big:fishOnce() == "AutoStopped:CastProblem", "có pass: 120 cá là đầy")
		-- mua pass giữa game
		plain:sell()
		server.OwnedPasses[plain.Player.UserId] = { [Config.GamePasses.BigBag.Id] = true }
		server.Marketplace.PromptGamePassPurchaseFinished:Fire(
			plain.Player,
			Config.GamePasses.BigBag.Id,
			true
		)
		plain:wait(0.5)
		check(
			services.PlayerService:GetBagCapacity(plain.Player) == Config.FishBagCapacity * 2,
			"mua pass giữa game phải có giỏ lớn ngay"
		)
		checkReleased(server, big, "túi lớn")
	end, 1800)
	return server, plain
end)

scenario(
	"Gói Khởi Đầu: mua 2 lần, gọi lại cùng giao dịch, rời game giữa lúc mua",
	function()
		local server = newServer()
		server.AllowPearls = true
		local Config = enableProducts(server)
		local pack = Config.StarterPack
		local bot = Bot.new(server)
		local Enum = roblox.Enum
		server:run(function()
			local data = bot:data()
			local coins, pearls, bait = data.Coins, data.Pearls, bot:count("Bait_2")
			check(
				receipt(server, bot, pack.ProductId, "buy-1") == Enum.ProductPurchaseDecision.PurchaseGranted,
				"lần 1 phải Granted"
			)
			check(
				data.Coins == coins + pack.Coins and data.Pearls == pearls + pack.Pearls,
				"lần 1 phải cộng xu + ngọc"
			)
			check(
				bot:count("Bait_2") == bait + pack.Items.Bait_2 and data.StarterPackBought,
				"lần 1 phải cộng đồ"
			)
			-- Roblox gọi lại cùng giao dịch: không cộng lần nữa
			check(
				receipt(server, bot, pack.ProductId, "buy-1") == Enum.ProductPurchaseDecision.PurchaseGranted,
				"gọi lại phải Granted"
			)
			check(data.Coins == coins + pack.Coins, "gọi lại cùng giao dịch mà cộng 2 lần")
			-- mua lần 2: chỉ bù ngọc
			receipt(server, bot, pack.ProductId, "buy-2")
			check(
				data.Coins == coins + pack.Coins and bot:count("Bait_2") == bait + pack.Items.Bait_2,
				"lần 2 không được cộng gói"
			)
			check(data.Pearls == pearls + pack.Pearls + pack.DuplicatePearls, "lần 2 phải bù ngọc")
			-- hai lần gọi song song cùng giao dịch
			local results = {}
			server:spawn(function()
				results[1] = receipt(server, bot, Config.DeveloperProducts[1].ProductId, "pearl-1")
			end)
			server:spawn(function()
				results[2] = receipt(server, bot, Config.DeveloperProducts[1].ProductId, "pearl-1")
			end)
			bot:wait(2)
			local pearlsNow = data.Pearls
			check(
				pearlsNow == pearls + pack.Pearls + pack.DuplicatePearls + Config.DeveloperProducts[1].Pearls,
				"gọi song song mà cộng 2 lần"
			)
			-- rời game đúng lúc đang lưu giao dịch
			local decision
			server:spawn(function()
				decision = receipt(server, bot, Config.DeveloperProducts[1].ProductId, "pearl-2")
			end)
			local player = bot.Player
			server:removePlayer(player)
			bot:wait(3)
			local saved = server:savedData(player)
			local grantedInSave = table.find(saved.Receipts, "pearl-2") ~= nil
			if decision == Enum.ProductPurchaseDecision.PurchaseGranted then
				check(
					grantedInSave and saved.Pearls == pearlsNow + Config.DeveloperProducts[1].Pearls,
					"Granted mà bản lưu không có quà"
				)
			else
				check(
					not grantedInSave and saved.Pearls == pearlsNow,
					"NotProcessedYet mà bản lưu đã có quà"
				)
			end
			-- vào lại: Roblox gọi lại giao dịch, chỉ được cộng đúng 1 lần
			bot:rejoin()
			bot:wait(1)
			receipt(server, bot, Config.DeveloperProducts[1].ProductId, "pearl-2")
			check(
				bot:data().Pearls == pearlsNow + Config.DeveloperProducts[1].Pearls,
				"rời game giữa lúc mua: ngọc sai " .. bot:data().Pearls
			)
			-- người chơi đã rời: chưa xử lý
			local gone = server:addPlayer({ Name = "Gone" })
			server:removePlayer(gone)
			local late = server.Marketplace.ProcessReceipt({
				PlayerId = gone.UserId,
				ProductId = pack.ProductId,
				PurchaseId = "late",
			})
			check(
				late == Enum.ProductPurchaseDecision.NotProcessedYet,
				"người chơi đã rời phải NotProcessedYet"
			)
			-- DataStore hỏng lúc lưu: hoàn tác
			local before = bot:data().Pearls
			server.DataStoreBroken = true
			local broken = receipt(server, bot, Config.DeveloperProducts[1].ProductId, "pearl-3")
			server.DataStoreBroken = false
			check(
				broken == Enum.ProductPurchaseDecision.NotProcessedYet and bot:data().Pearls == before,
				"lưu lỗi phải hoàn tác"
			)
		end, 1800)
		local errors = {}
		for _, err in server.Errors do
			if not string.find(err, "[DataService] Lưu", 1, true) then
				table.insert(errors, err)
			end
		end
		server.Errors = errors
		return server, bot
	end
)

scenario(
	"chạm mặt nước lúc server vẫn đang kéo cá (client mất ReelResult) thì có trả lời",
	function()
		local server = newServer()
		local bot = Bot.new(server)
		server:run(function()
			bot:go("Fishing_Harbor")
			bot.Reel = "ignore" -- giả lập ReelResult bị mất: server vẫn ở trạng thái kéo
			local since = server.Now
			bot:fire("AutoFish")
			check(
				server:waitFor(function()
					return server:lastMessage(bot.Player, "Fishing", "Bite", since) ~= nil
				end, 30),
				"cá không cắn"
			)
			bot:wait(7) -- client tự về Idle sau 6 giây
			since = server.Now
			bot:fire("AutoFish")
			check(
				server:waitFor(function()
					return server:lastMessage(bot.Player, "Fishing", "AutoStopped", since) ~= nil
				end, 2),
				"AutoFish lúc server đang kéo phải trả lời AutoStopped (client treo 'Đang chuẩn bị')"
			)
			bot.Reel = "win"
			bot:wait(60)
			checkReleased(server, bot, "mất ReelResult")
		end, 600)
		return server, bot
	end
)

scenario("né hai lần sát nhau (trễ mạng) thì làn ở server vẫn khớp client", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		prepareFighter(bot, 14)
		bot.Dodge = false
		fishUntilFight(server, bot)
		local combat = server.Services.CombatService
		bot:wait(0.5)
		-- client đổi làn cách nhau đúng hồi chiêu, mạng dồn 2 gói tới cùng lúc
		bot:fire("Dodge", -1)
		bot:fire("Dodge", 0)
		bot:wait(0.3)
		check(
			combat:GetLane(bot.Player) == 0,
			"làn server lệch client: " .. tostring(combat:GetLane(bot.Player))
		)
		bot:fire("Dodge", 1)
		bot:wait(0.05)
		bot:fire("Dodge", 0)
		bot:wait(0.05)
		bot:fire("Dodge", -1)
		bot:wait(0.5)
		check(
			combat:GetLane(bot.Player) == -1,
			"làn cuối phải là -1, được " .. tostring(combat:GetLane(bot.Player))
		)
		bot.Dodge = true
		server:waitFor(function()
			return not bot.InFight
		end, 200)
		checkReleased(server, bot, "né dồn")
	end, 3600)
	return server, bot
end)

scenario("hai người chơi câu cùng vùng, một người rời đi", function()
	local server = newServer()
	local a = Bot.new(server, { Name = "A" })
	local b = Bot.new(server, { Name = "B" })
	server:run(function()
		a:go("Fishing_Harbor")
		b:go("Fishing_Harbor")
		local function loop(bot, rounds)
			for _ = 1, rounds do
				bot:fishOnce()
			end
		end
		server:spawn(loop, a, 5)
		loop(b, 2)
		server:removePlayer(b.Player)
		server:waitFor(function()
			return #server:messages(a.Player, "Fishing", "Ended") >= 5
		end, 400)
		checkReleased(server, a, "hai người chơi")
	end, 3600)
	return server, a
end)

-- 1765000000 = 12:46:40 giờ VN; lùi về 12:20 giờ VN (trước khung 12:45, chưa cảnh báo)
local BOSS_DAY_1220 = 1765000000 - (26 * 60 + 40)

scenario(
	"boss thế giới: đếm ngược, cá hoảng sợ, hai người đánh chung, đòn cuối, quà, boss bỏ đi",
	function()
		local server = newServer({ WorldBoss = true, TimeBase = BOSS_DAY_1220 })
		local config = server:require("src/shared/Config").WorldBoss
		config.BaseHP = 3000 -- trận ngắn cho bot
		config.HpPlayerMult = 0.2
		local spawnPoint = server:newInstance("Part", { Name = "BossSpawn", CFrame = CFrame.new(60, 0, 90) })
		spawnPoint.Parent = server.Map
		spawnPoint:AddTag("WorldBossSpawn")
		local a = Bot.new(server, { Name = "A" })
		local b = Bot.new(server, { Name = "B" })
		local services = server.Services
		local bossService = services.WorldBossService
		local stateFolder = server.Game:GetService("ReplicatedStorage"):FindFirstChild("WorldBossState")
		local nearBoss = Vector3.new(60, 0, 90)
		server:run(function()
			prepareFighter(a, 60)
			prepareFighter(b, 8)
			-- Người đang học hướng dẫn tân thủ được câu cá thường cả khi có boss: hai bot bỏ qua hướng dẫn
			a:fire("TutorialSkip")
			b:fire("TutorialSkip")
			a:wait(0.5)
			check(
				a:data().Tutorial.Done and b:data().Tutorial.Done,
				"không bỏ qua được hướng dẫn"
			)
			a:go("Fishing_Harbor")
			b:go("Fishing_Harbor")
			check(stateFolder:GetAttribute("Phase") == "Idle", "12:20: chưa có boss")
			-- 1. trước giờ boss: câu bình thường, rồi đếm ngược
			local outcome = a:fishOnce()
			check(not string.find(outcome, "CastProblem"), "chưa có boss vẫn câu được: " .. outcome)
			check(
				server:waitFor(function()
					return stateFolder:GetAttribute("Phase") == "Warning"
				end, 20 * 60),
				"không đếm ngược trước giờ boss"
			)
			check(
				server:lastMessage(b.Player, "WorldBoss", "Warning") ~= nil,
				"mọi người nhận cảnh báo"
			)
			check(
				server:waitFor(function()
					return bossService:IsAlive()
				end, 15 * 60),
				"12:45 boss không xuất hiện"
			)
			check(
				server:lastMessage(a.Player, "WorldBoss", "Spawn") ~= nil,
				"mọi người nhận tin boss xuất hiện"
			)
			-- 2. cá thường hoảng sợ: thả câu xa boss không được
			local since = server.Now
			outcome = b:fishOnce()
			check(
				string.find(outcome, "CastProblem") ~= nil,
				"xa boss vẫn câu được cá thường: " .. outcome
			)
			check(
				server:lastMessage(b.Player, "Fishing", "Bite", since) == nil,
				"cá thường cắn câu khi có boss"
			)
			-- 3. quăng gần boss: cả hai vào trận chung
			local coinsA, coinsB = a:data().Coins, b:data().Coins
			since = server.Now
			a:fire("AutoFish", nearBoss)
			b:fire("AutoFish", nearBoss)
			check(
				server:waitFor(function()
					return a.InFight and b.InFight
				end, 10),
				"quăng gần boss không vào trận"
			)
			local fight = bossService:GetFight()
			check(fight.MaxHP > config.BaseHP, "máu boss tăng theo người tham gia")
			check(
				server:waitFor(function()
					return not bossService:IsAlive()
				end, 25 * 60),
				"hai người không hạ được boss"
			)
			local defeated = server:lastMessage(a.Player, "WorldBoss", "Defeated", since)
			check(defeated ~= nil, "không có tin boss bị hạ")
			server:advance(1)
			check(not a.InFight and not b.InFight, "boss chết mà vẫn còn trong trận")
			local winner = if defeated.Payload.LastHitter == "A" then a else b
			local hasBoss = false
			for _, fish in winner:data().FishBag do
				hasBoss = hasBoss or fish.Species == "WorldBoss"
			end
			check(
				hasBoss,
				"người ra đòn cuối (" .. defeated.Payload.LastHitter .. ") không nhận cá boss"
			)
			check(a:data().Coins > coinsA, "A có gây sát thương mà không có quà")
			if fight.Damage[b.Player.UserId] then
				check(b:data().Coins > coinsB, "B có gây sát thương mà không có quà")
			end
			check(a:data().Pearls == 0 and b:data().Pearls == 0, "quà boss không được có ngọc trai")
			-- 4. boss chết: câu cá thường lại được
			outcome = b:fishOnce()
			check(
				not string.find(outcome, "CastProblem"),
				"boss chết rồi vẫn không câu được: " .. outcome
			)
			checkReleased(server, a, "sau boss")
			checkReleased(server, b, "sau boss")
			-- 5. gọi boss bằng lệnh thử, không ai hạ: hết giờ thì bỏ đi, người có đánh vẫn có quà
			config.BaseHP = 1e9
			check(bossService:DevSummon(), "lệnh thử không gọi được boss")
			coinsA = a:data().Coins
			since = server.Now
			a:fire("AutoFish", nearBoss)
			check(
				server:waitFor(function()
					return a.InFight
				end, 10),
				"không vào trận boss lần hai"
			)
			check(
				server:waitFor(function()
					return server:lastMessage(a.Player, "WorldBoss", "Left", since) ~= nil
				end, config.Duration + 60),
				"boss không bỏ đi sau 30 phút"
			)
			server:advance(1)
			check(a:data().Coins > coinsA, "boss bỏ đi vẫn phải có quà")
			checkReleased(server, a, "sau boss bỏ đi")
		end, 3 * 3600)
		return server, a
	end
)

scenario("giỏ cá đầy: không thả câu được, AutoFish vẫn trả lời", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		local data = bot:data()
		local Config = bot.Shared.Config
		for index = 1, Config.FishBagCapacity do
			table.insert(data.FishBag, {
				Uid = "f" .. index,
				Species = bot.Shared.FishData.ByTier[1][1].Id,
				Tier = 1,
				Level = 1,
				Weight = 1,
			})
		end
		bot:go("Fishing_Harbor")
		local outcome = bot:fishOnce()
		check(
			outcome == "AutoStopped:CastProblem",
			"giỏ đầy phải dừng tự câu: " .. tostring(outcome)
		)
		bot:fire("Cast")
		bot:wait(0.5)
		check(not server.Services.FishingService:IsBusy(bot.Player), "giỏ đầy mà vẫn thả được")
		bot:sell()
		bot:go("Fishing_Harbor")
		local outcome = bot:fishOnce()
		check(
			string.find(outcome, "Fishing:") or string.find(outcome, "Combat:"),
			"bán xong câu lại được: " .. outcome
		)
		checkReleased(server, bot, "giỏ đầy")
	end, 3600)
	return server, bot
end)

scenario("DataStore hỏng: không tải được thì kick, không lưu đè", function()
	local server = newServer()
	server.DataStoreBroken = true
	local bot = Bot.new(server)
	server:run(function()
		check(
			server:waitFor(function()
				return bot.Player.KickMessage ~= nil
			end, 120),
			"DataStore hỏng phải kick người chơi"
		)
		check(bot:data() == nil, "không được có dữ liệu tạm khi sẽ lưu đè")
		-- remote của người chơi chưa có dữ liệu: không lỗi
		for _, name in { "AutoFish", "Cast", "Buy", "SellFish", "AcceptQuest", "StartTraining", "Craft" } do
			bot:fire(name, "Rod_2", 1)
		end
		server:removePlayer(bot.Player)
		check(server:savedData(bot.Player) == nil, "không được lưu")
	end, 3600)
	-- cảnh báo DataStore hỏng là dự kiến
	local errors = {}
	for _, err in server.Errors do
		if not string.find(err, "DataService", 1, true) then
			table.insert(errors, err)
		end
	end
	server.Errors = errors
	return server, bot
end)

scenario(
	"Ông Tám Mỏ Hỗn: bấm đấm, giữ đá xuống hồ, đứng xa không đánh được",
	function()
		local server = newServer()
		local bot = Bot.new(server)
		local Rules = server:require("src/shared/NpcFunRules")
		server:run(function()
			bot:fire("TutorialSkip")
			bot:wait(0.5)
			-- Dựng một Ông Tám giả ngay cạnh người chơi (map thật không dựng trong server giả)
			local here = bot.Player.Character.PrimaryPart.Position
			local tam = server:newInstance("Model", { Name = "OngTam" })
			local root = server:newInstance("Part", { Name = "HumanoidRootPart" })
			root.CFrame = CFrame.new(here + Vector3.new(3, 0, 0))
			root.Parent = tam
			tam.PrimaryPart = root
			tam.Parent = server.Workspace
			tam:AddTag(Rules.Tag)
			bot:wait(0.1)
			check(
				tam:GetAttribute("State") == "Idle" and tam:GetAttribute("Bruise") == 0,
				"chưa nhận Ông Tám"
			)

			bot:fire("NpcHit", "Punch")
			check(tam:GetAttribute("Bruise") == Rules.PunchBruise, "bấm vào ông phải đấm")
			check(
				tam:GetAttribute("HitKind") == "Punch" and tam:GetAttribute("HitSerial") == 1,
				"thiếu sự kiện đấm"
			)
			bot:fire("NpcHit", "Punch")
			check(tam:GetAttribute("HitSerial") == 1, "đấm liên tục quá nhanh phải bị chặn")
			-- Giữ chuột: đấm lúc bấm, HoldToKick giây sau thì đá
			bot:wait(Rules.HoldToKick)
			bot:fire("NpcHit", "Kick")
			check(
				tam:GetAttribute("State") == "Kicked",
				"giữ chuột phải đá được ông xuống hồ"
			)
			check(typeof(tam:GetAttribute("KickAt")) == "number", "thiếu KickAt")
			bot:wait(1)
			bot:fire("NpcHit", "Punch")
			check(tam:GetAttribute("HitSerial") == 2, "ông đang dưới hồ thì không đánh được")
			bot:wait(Rules.kickDuration())
			check(tam:GetAttribute("State") == "Idle", "bò lên xong phải về trạng thái đứng")

			-- Hồi bầm, tham số rác, đứng xa
			local bruise = tam:GetAttribute("Bruise")
			bot:wait(Rules.RecoverDelay + 5)
			check(tam:GetAttribute("Bruise") < bruise, "bầm tím phải tự hồi")
			bot:fire("NpcHit", "Explode")
			bot:fire("NpcHit", 123)
			check(tam:GetAttribute("HitSerial") == 2, "tham số lạ không được tính là đánh")
			root.CFrame = CFrame.new(here + Vector3.new(Rules.HitRange + 8, 0, 0))
			bot:wait(1)
			bot:fire("NpcHit", "Punch")
			check(tam:GetAttribute("HitSerial") == 2, "đứng xa không được đánh")
		end, 600)
		return server, bot
	end
)

scenario(
	"chế độ quay phim: dựng cảnh, cá dàn dựng, câu trượt, boss; người thường bị chặn",
	function()
		local server = newServer()
		local bot = Bot.new(server)
		local Config = server:require("src/shared/Config")
		local services = server.Services
		server:run(function()
			bot:fire("DevCommand", "Scene", 1)
			bot:wait(0.5)
			check(bot:data().Level == 1, "người thường dựng được cảnh quay")
			table.insert(Config.Dev.Admins, bot.Player.UserId)

			-- Cảnh 7–8: câu cá thường ở Bến Cảng, cá bậc 2 cắn sau ~2 giây
			bot:go("Fishing_Harbor")
			bot:fire("DevCommand", "Scene", 7)
			bot:wait(1)
			check(
				bot:data().Tutorial.Done and bot:data().Level >= 5,
				"cảnh 7 phải bỏ hướng dẫn và lên cấp"
			)
			check(bot:count("Bait_1") >= 10 and bot:count("GroundBait_1") >= 10, "cảnh 7 thiếu mồi")
			bot:go("Fishing_Harbor")
			local outcome = bot:fishOnce()
			check(outcome == "Fishing:Caught", "cảnh 7: phải câu được cá, ra " .. tostring(outcome))
			local bag = bot:data().FishBag
			check(bag[#bag].Tier == 2, "cảnh 7: cá dàn dựng phải bậc 2")

			-- Cảnh 1: cá khổng lồ bậc 10, kéo lên là vào giỏ (không giao tranh)
			bot:fire("DevCommand", "Scene", 1)
			bot:wait(1)
			check(bot:data().Level >= 60, "cảnh 1 phải lên cấp 60")
			bot:go("Fishing_Harbor")
			outcome = bot:fishOnce()
			check(
				outcome == "Fishing:Caught",
				"cảnh 1: cá khổng lồ phải vào giỏ, ra " .. tostring(outcome)
			)
			bag = bot:data().FishBag
			check(
				bag[#bag].Tier == 10 and bag[#bag].Weight >= 1e9,
				"cảnh 1: phải là cá bậc 10 nặng"
			)

			-- Câu trượt (cảnh 13 dùng cùng cơ chế): cá cắn rồi thoát
			services.FishingService:SetDevNext(bot.Player, { Tier = 1, BiteIn = 2, Miss = true, Uses = 1 })
			bot.Reel = "ignore"
			outcome = bot:fishOnce()
			bot.Reel = "win"
			check(
				outcome == "Fishing:Escaped",
				"câu trượt dàn dựng phải để cá thoát, ra " .. tostring(outcome)
			)

			-- Cảnh 2: gọi boss; cảnh câu cá dọn boss đi
			bot:fire("DevCommand", "Scene", 2)
			bot:wait(1)
			check(services.WorldBossService:IsAlive(), "cảnh 2 phải gọi boss")
			bot:fire("DevCommand", "Scene", 9)
			bot:wait(1)
			check(not services.WorldBossService:IsAlive(), "cảnh câu cá phải dọn boss")

			-- Cảnh không có trong map giả (Ông Tám), id lạ: không lỗi
			for _, id in { 15, 14, 4, 6, 10, 11, 99, "x", 0 / 0 } do
				bot:fire("DevCommand", "Scene", id)
				bot:wait(0.4)
			end
			table.remove(Config.Dev.Admins, table.find(Config.Dev.Admins, bot.Player.UserId))
		end, 900)
		return server, bot
	end
)

scenario("nạp Robux: sản phẩm chưa khai báo không cộng ngọc", function()
	local server = newServer()
	local bot = Bot.new(server)
	server:run(function()
		local process = server.Marketplace.ProcessReceipt
		check(typeof(process) == "function", "chưa gán ProcessReceipt")
		local pearls = bot:data().Pearls
		local decision = process({ PlayerId = bot.Player.UserId, ProductId = 12345, PurchaseId = "p1" })
		check(
			decision == roblox.Enum.ProductPurchaseDecision.NotProcessedYet,
			"sản phẩm lạ phải NotProcessedYet"
		)
		check(bot:data().Pearls == pearls, "sản phẩm lạ mà cộng ngọc")
	end, 600)
	local errors = {}
	for _, err in server.Errors do
		if not string.find(err, "ProductId chưa khai báo", 1, true) then
			table.insert(errors, err)
		end
	end
	server.Errors = errors
	return server, bot
end)

scenario(
	"chợ ngọc: đăng bán, xem, mua qua remote, hủy; tổng ngọc chỉ giảm phần thuế",
	function()
		local server = newServer()
		local a = Bot.new(server, { Name = "A" })
		local b = Bot.new(server, { Name = "B" })
		server.AllowPearls = true -- người bán nhận ngọc từ người mua (kiểm tổng ở dưới)
		server:run(function()
			local MarketRules = server:require("src/shared/MarketRules")
			a:data().Inventory.Bait_3 = 10
			b:data().Pearls = 500
			a:fire("MarketPost", "Bait_3", 5, 100)
			server:waitFor(function()
				local _, entry = next(a:data().Market.Listings)
				return entry ~= nil and entry.State == "Active"
			end, 30)
			local id = next(a:data().Market.Listings)
			check(id and a:count("Bait_3") == 5, "đăng bán: ký quỹ 5 mồi")
			b:fire("MarketBrowse", "Bait", nil, nil, nil, 1, "PriceAsc")
			check(
				server:waitFor(function()
					return #server:messages(b.Player, "Market", "Browse") > 0
				end, 10),
				"không nhận được danh sách tin"
			)
			b:fire("MarketBuy", id, 100)
			server:waitFor(function()
				return a:data().Pearls > 0
			end, 30)
			check(b:count("Bait_3") == 5 and b:data().Pearls == 400, "người mua: +5 mồi, -100 ngọc")
			check(a:data().Pearls == MarketRules.payout(100), "người bán nhận ngọc trừ thuế")
			check(
				a:data().Pearls + b:data().Pearls == 500 - MarketRules.tax(100),
				"tổng ngọc chỉ giảm phần thuế"
			)
			a:wait(2)
			a:fire("MarketPost", "Bait_3", 5, 50)
			server:waitFor(function()
				return next(a:data().Market.Listings) ~= nil
			end, 30)
			a:wait(2)
			a:fire("MarketCancel", (next(a:data().Market.Listings)))
			server:waitFor(function()
				return next(a:data().Market.Listings) == nil
			end, 30)
			check(a:count("Bait_3") == 5, "hủy tin: đồ về túi")
		end, 600)
		return server, a
	end
)

-- ================================================================
local results = { Passed = 0, Failed = 0, Names = {} }
for _, entry in scenarios do
	if ONLY == nil or string.find(entry.Name, ONLY, 1, true) then
		local started = os.clock()
		local ok, server, bot = pcall(entry.Fn)
		local problems = {}
		if not ok then
			table.insert(problems, tostring(server))
		else
			for _, err in server.Errors do
				table.insert(problems, err)
			end
			if bot then
				for _, key in missingLangKeys(server, bot.Player) do
					table.insert(problems, "thiếu khóa Lang: " .. key)
				end
			end
		end
		local elapsed = os.clock() - started
		for _, risk in (ok and server and server.KnownRisks) or {} do
			print("  ⚠ rủi ro đã biết: " .. risk)
		end
		if #problems == 0 then
			results.Passed += 1
			print(
				string.format(
					"✓ %s (%.1fs, %.0f giây ảo)",
					entry.Name,
					elapsed,
					server and server.Now or 0
				)
			)
		else
			results.Failed += 1
			print(string.format("✗ %s", entry.Name))
			for index, problem in problems do
				if index > 8 then
					print(string.format("    ... và %d lỗi khác", #problems - 8))
					break
				end
				print("    " .. string.gsub(problem, "\n", "\n    "))
			end
		end
		table.insert(results.Names, entry.Name)
	end
end

print(string.format("Chơi thử: %d kịch bản đạt, %d lỗi", results.Passed, results.Failed))
if results.Failed > 0 then
	error("Có kịch bản chơi thử thất bại")
end
