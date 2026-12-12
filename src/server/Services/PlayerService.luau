-- PlayerService: quản lý nhân vật chính — cấp độ, kinh nghiệm, 6 chỉ số, tiền tệ, túi đồ, trang bị, máu.
-- Mọi thay đổi dữ liệu đi qua đây rồi được đẩy xuống client bằng sự kiện "State".

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local ItemData = require(Shared.ItemData)
local Formulas = require(Shared.Formulas)
local Guard = require(Shared.Guard)
local Locale = require(Shared.Locale)
local QuestData = require(Shared.QuestData)
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)

local PlayerService = {}

-- Sự kiện trong game để các service khác (ví dụ QuestService) lắng nghe
PlayerService.Events = {
	Loaded = Signal.new(), -- (player)
	LevelChanged = Signal.new(), -- (player, newLevel)
	FishCaught = Signal.new(), -- (player, fishEntry, defeated: boolean)
	GroundBaitUsed = Signal.new(), -- (player)
	CoinsEarnedFromSales = Signal.new(), -- (player, amount)
	FishGutted = Signal.new(), -- (player, fishEntry)
	ItemCrafted = Signal.new(), -- (player, itemId, count)
	ItemGathered = Signal.new(), -- (player, itemId, count)
	TrainingCompleted = Signal.new(), -- (player, facilityId)
	BaitAttached = Signal.new(), -- (player, baitId)
	FishSold = Signal.new(), -- (player, count)
	ItemBought = Signal.new(), -- (player, itemId, count)
	SkillUpgraded = Signal.new(), -- (player, skillId, newLevel)
	StatAllocated = Signal.new(), -- (player, stat, amount)
	ItemEquipped = Signal.new(), -- (player, itemId)
	Teleported = Signal.new(), -- (player, destination)
	Interacted = Signal.new(), -- (player, interaction)
}

-- Bảng xếp hạng dùng chung cho mọi người chơi nên đặt tên trung lập, hiểu được ở cả 2 ngôn ngữ
local LEADERSTAT_LEVEL = "Lv"
local LEADERSTAT_COINS = "🪙"

local services
local pendingPush = {}
local derivedCache = {}
local potionCooldowns = {}

local function getProfile(player)
	return services.DataService:GetProfile(player)
end

function PlayerService:GetData(player)
	local profile = getProfile(player)
	return profile and profile.Data
end

function PlayerService:GetDerived(player)
	local cached = derivedCache[player]
	if cached then
		return cached.Derived, cached.Totals
	end
	local data = self:GetData(player)
	if not data then
		return nil
	end
	local totals = Formulas.statTotals(data)
	local derived = Formulas.derived(data, totals, services.MonetizationService:GetPerks(player))
	derivedCache[player] = { Derived = derived, Totals = totals }
	return derived, totals
end

-- Sức chứa giỏ cá (Game Pass Túi Cá Lớn nhân đôi)
function PlayerService:GetBagCapacity(player)
	local derived = self:GetDerived(player)
	return derived and derived.FishBagCapacity or Config.FishBagCapacity
end

-- Bộ dịch theo ngôn ngữ người chơi đã chọn: local L = PlayerService:Lang(player); L.t("Server.Key", ...), L.name(item)
function PlayerService:Lang(player)
	local data = self:GetData(player)
	return Locale.translator(data and data.Settings and data.Settings.Language or Config.DefaultLanguage)
end

-- Thông báo theo khóa chuỗi (đã dịch sang ngôn ngữ của người chơi)
function PlayerService:NotifyT(player, kind, key, ...)
	self:Notify(player, self:Lang(player).t(key, ...), kind)
end

function PlayerService:Notify(player, text, kind)
	Net.fireClient("Notify", player, text, kind or "Info")
end

function PlayerService:GetHumanoid(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return humanoid, character
	end
	return nil
end

local function applyMaxHealth(player, derived, fillUp)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local ratio = humanoid.MaxHealth > 0 and humanoid.Health / humanoid.MaxHealth or 1
	humanoid.MaxHealth = derived.MaxHP
	humanoid.Health = if fillUp then derived.MaxHP else math.max(1, derived.MaxHP * ratio)
end

local function updateLeaderstats(player, data)
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		return
	end
	local level = leaderstats:FindFirstChild(LEADERSTAT_LEVEL)
	local coins = leaderstats:FindFirstChild(LEADERSTAT_COINS)
	if level then
		level.Value = data.Level
	end
	if coins then
		coins.Value = data.Coins
	end
end

local function buildPayload(player)
	local data = PlayerService:GetData(player)
	if not data then
		return nil
	end
	local derived, totals = PlayerService:GetDerived(player)
	local publicData = {}
	for key, value in data do
		if key ~= "Receipts" and key ~= "SessionLock" then
			publicData[key] = value
		end
	end
	local premium = services.MonetizationService:IsPremium(player)
	return {
		Data = publicData,
		Derived = derived,
		Totals = totals,
		XPToNext = Formulas.xpToNext(data.Level),
		Premium = premium,
		GamePasses = services.MonetizationService:GetOwnedPasses(player), -- [key] = true
		ServerTime = os.time(),
		-- (tùy chọn) 10 lựa chọn truy nã khi đã mở truy nã và không làm dở nhiệm vụ nào
		BountyOptions = if QuestData.bountyUnlocked(data.Quests) and not data.Quests.Active
			then QuestData.bountyOptions(data.Level)
			else nil,
	}
end

-- Gọi sau mỗi lần thay đổi dữ liệu. Gom nhiều thay đổi trong cùng khung hình thành 1 lần gửi.
function PlayerService:Changed(player, statsChanged)
	if statsChanged then
		derivedCache[player] = nil
		local derived = self:GetDerived(player)
		if derived then
			applyMaxHealth(player, derived, false)
		end
	end
	if pendingPush[player] then
		return
	end
	pendingPush[player] = true
	task.defer(function()
		pendingPush[player] = nil
		if player.Parent then
			local data = self:GetData(player)
			if data then
				updateLeaderstats(player, data)
			end
			local payload = buildPayload(player)
			if payload then
				Net.fireClient("State", player, payload)
			end
		end
	end)
end

-- ===== Tiền tệ =====
-- currency: "Coins" (xu - tiền mềm) hoặc "Pearls" (ngọc trai - tiền cứng)
function PlayerService:CanAfford(player, currency, amount)
	local data = self:GetData(player)
	return data ~= nil and (data[currency] or 0) >= amount
end

function PlayerService:Spend(player, currency, amount)
	local data = self:GetData(player)
	if not data or amount < 0 or (data[currency] or 0) < amount then
		return false
	end
	data[currency] -= amount
	self:Changed(player)
	return true
end

function PlayerService:Give(player, currency, amount)
	local data = self:GetData(player)
	if not data or amount <= 0 then
		return
	end
	data[currency] = (data[currency] or 0) + math.floor(amount)
	self:Changed(player)
end

-- ===== Túi đồ =====
function PlayerService:GetItemCount(player, itemId)
	local data = self:GetData(player)
	return data and data.Inventory[itemId] or 0
end

function PlayerService:AddItem(player, itemId, count)
	local data = self:GetData(player)
	if not data or not ItemData.ById[itemId] or count <= 0 then
		return
	end
	data.Inventory[itemId] = (data.Inventory[itemId] or 0) + count
	self:Changed(player)
end

function PlayerService:RemoveItem(player, itemId, count)
	local data = self:GetData(player)
	local have = data and data.Inventory[itemId] or 0
	if have < count then
		return false
	end
	data.Inventory[itemId] = if have - count > 0 then have - count else nil
	self:Changed(player)
	return true
end

function PlayerService:GiveRewards(player, reward)
	if reward.Coins then
		self:Give(player, "Coins", reward.Coins)
	end
	if reward.Pearls then
		self:Give(player, "Pearls", reward.Pearls)
	end
	if reward.Items then
		for itemId, count in reward.Items do
			self:AddItem(player, itemId, count)
		end
	end
end

-- ===== Kinh nghiệm & cấp độ =====
function PlayerService:AddXP(player, amount)
	local data = self:GetData(player)
	if not data or amount <= 0 then
		return
	end
	if data.Level >= Config.MaxLevel then
		return
	end
	local derived = self:GetDerived(player)
	data.XP += math.floor(amount * (derived and derived.XpMultiplier or 1)) -- Game Pass Kinh Nghiệm ×2
	local leveled = false
	while data.Level < Config.MaxLevel and data.XP >= Formulas.xpToNext(data.Level) do
		data.XP -= Formulas.xpToNext(data.Level)
		data.Level += 1
		data.StatPoints += Config.StatPointsPerLevel
		leveled = true
		self:NotifyT(player, "LevelUp", "Server.LevelUp", data.Level, Config.StatPointsPerLevel)
	end
	if data.Level >= Config.MaxLevel then
		data.XP = 0
	end
	if leveled then
		derivedCache[player] = nil
		local derived = self:GetDerived(player)
		applyMaxHealth(player, derived, true)
		self.Events.LevelChanged:Fire(player, data.Level)
	end
	self:Changed(player, leveled)
end

-- Bảng thử / quay phim: lên thẳng cấp `level` (cộng điểm tiềm năng như lên cấp thường, chỉ một thông báo;
-- silent = true: không thông báo — khung hình quay phim sạch)
function PlayerService:DevSetLevel(player, level, silent)
	local data = self:GetData(player)
	level = math.clamp(math.floor(level), 1, Config.MaxLevel)
	if not data or data.Level >= level then
		return
	end
	local points = (level - data.Level) * Config.StatPointsPerLevel
	data.StatPoints += points
	data.Level = level
	data.XP = 0
	if not silent then
		self:NotifyT(player, "LevelUp", "Server.LevelUp", data.Level, points)
	end
	self:Changed(player, true)
	self.Events.LevelChanged:Fire(player, data.Level)
end

-- Cần câu trên người nhân vật (phiên đồ họa vẽ theo attribute của Model nhân vật, mọi người chơi đều thấy):
--   EquippedRod = id cần đang trang bị -> đeo chéo sau lưng khi đi lại bình thường
--   RodInHand   = true khi đang câu / đang giao tranh (cần ở trên tay, không vẽ ở lưng)
local function syncRod(player, character)
	local data = PlayerService:GetData(player)
	character = character or player.Character
	if data and character then
		character:SetAttribute("EquippedRod", data.Equipped.Rod or "")
		if character:GetAttribute("RodInHand") == nil then
			character:SetAttribute("RodInHand", false)
		end
	end
end

function PlayerService:SetRodInHand(player, inHand)
	local character = player.Character
	if character then
		character:SetAttribute("RodInHand", inHand == true)
	end
end

-- ===== Xử lý yêu cầu từ client =====
local function onAllocateStat(player, stat, amount)
	local data = PlayerService:GetData(player)
	if not data or typeof(stat) ~= "string" or not Config.StatInfo[stat] then
		return
	end
	if data.StatPoints <= 0 then
		return
	end
	amount = Guard.quantity(amount, 1, data.StatPoints, 1)
	data.StatPoints -= amount
	data.Stats[stat] += amount
	PlayerService:Changed(player, true)
	PlayerService.Events.StatAllocated:Fire(player, stat, amount)
end

local function onEquipItem(player, itemId)
	local data = PlayerService:GetData(player)
	local item = typeof(itemId) == "string" and ItemData.ById[itemId]
	if not data or not item or not ItemData.isGear(item) then
		return
	end
	if (data.Inventory[itemId] or 0) <= 0 then
		PlayerService:NotifyT(player, "Error", "Server.NotOwned", PlayerService:Lang(player).name(item))
		return
	end
	if item.Type == "Rod" and services.FishingService:IsBusy(player) then
		PlayerService:NotifyT(player, "Error", "Server.CantSwapRod")
		return
	end
	data.Equipped[item.Type] = itemId
	if item.Type == "Rod" then
		syncRod(player)
	end
	PlayerService:NotifyT(player, "Success", "Server.Equipped", PlayerService:Lang(player).name(item))
	PlayerService:Changed(player, true)
	PlayerService.Events.ItemEquipped:Fire(player, itemId)
end

local function onUsePotion(player)
	local data = PlayerService:GetData(player)
	local humanoid = PlayerService:GetHumanoid(player)
	if not data or not humanoid then
		return
	end
	local now = os.clock()
	if potionCooldowns[player] and now < potionCooldowns[player] then
		return
	end
	if humanoid.Health >= humanoid.MaxHealth then
		PlayerService:NotifyT(player, "Info", "Server.HealthFull")
		return
	end
	-- Ưu tiên bình lớn nếu máu thấp, bình nhỏ nếu chỉ mất ít máu
	local missing = 1 - humanoid.Health / humanoid.MaxHealth
	local order = if missing > 0.4
		then { "Potion_Large", "Potion_Small" }
		else { "Potion_Small", "Potion_Large" }
	for _, potionId in order do
		if PlayerService:RemoveItem(player, potionId, 1) then
			local potion = ItemData.ById[potionId]
			humanoid.Health =
				math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * potion.HealPercent)
			potionCooldowns[player] = now + Config.Combat.PotionCooldown
			Net.fireClient("Combat", player, "PotionUsed", { Cooldown = Config.Combat.PotionCooldown })
			return
		end
	end
	PlayerService:NotifyT(player, "Error", "Server.NoPotions")
end

-- ===== Vòng đời người chơi =====
local function setupCharacter(player, character)
	syncRod(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	local derived = PlayerService:GetDerived(player)
	if derived then
		humanoid.MaxHealth = derived.MaxHP
		humanoid.Health = derived.MaxHP
	end
end

local function onPlayerAdded(player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local level = Instance.new("IntValue")
	level.Name = LEADERSTAT_LEVEL
	level.Parent = leaderstats
	local coins = Instance.new("IntValue")
	coins.Name = LEADERSTAT_COINS
	coins.Parent = leaderstats
	leaderstats.Parent = player

	services.DataService:LoadProfile(player)
	if not player.Parent or not PlayerService:GetData(player) then
		return
	end
	-- Lần đầu vào game: đoán ngôn ngữ theo máy người chơi (client sẽ hỏi lại để người chơi chọn)
	local settings = PlayerService:GetData(player).Settings
	if not Locale.normalize(settings.Language) then
		settings.Language = Locale.guess(player.LocaleId)
	end

	player.CharacterAdded:Connect(function(character)
		setupCharacter(player, character)
	end)
	if player.Character then
		task.spawn(setupCharacter, player, player.Character)
	end

	PlayerService:Changed(player, true)
	PlayerService.Events.Loaded:Fire(player)
end

local function onPlayerRemoving(player)
	services.DataService:ReleaseProfile(player)
	derivedCache[player] = nil
	pendingPush[player] = nil
	potionCooldowns[player] = nil
	Net.clearPlayer(player)
end

function PlayerService:Init(allServices)
	services = allServices

	Net.onServerEvent("RequestState", function(player)
		if self:GetData(player) then
			self:Changed(player)
		end
	end)
	Net.onServerEvent("AllocateStat", onAllocateStat)
	Net.onServerEvent("SetLanguage", function(player, language)
		local data = self:GetData(player)
		local lang = Locale.normalize(language)
		if data and lang then
			data.Settings.Language = lang
			data.Settings.LanguageChosen = true
			self:Changed(player)
		end
	end)
	Net.onServerEvent("EquipItem", onEquipItem)
	Net.onServerEvent("UsePotion", onUsePotion)
end

function PlayerService:Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return PlayerService
