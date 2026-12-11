-- BadgeService: trao huy hiệu Roblox (xem docs/BADGES.md). ID trong Config.Badges = 0 thì bỏ qua.
-- Điều kiện được kiểm lại khi vào game nên người chơi cũ nhận huy hiệu ngay khi chủ game dán ID.
-- Đã trao thì ghi data.Retention.Badges[tên] = true để không gọi lại.

local RobloxBadges = game:GetService("BadgeService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local QuestData = require(Shared.QuestData)
local RetentionData = require(Shared.RetentionData)

local BadgeService = {}

local services
local inFlight = {} -- [player] = { [tên] = true } đang gọi AwardBadge

local WIN_TIERS = { { 5, "WinTier5" }, { 8, "WinTier8" }, { 10, "WinTier10" } }
local LEVELS = { { 25, "Level25" }, { 50, "Level50" }, { 100, "Level100" } }

function BadgeService:Award(player, key)
	local badgeId = Config.Badges[key]
	local data = services.PlayerService:GetData(player)
	if not data or type(badgeId) ~= "number" or badgeId <= 0 then
		return
	end
	local owned = RetentionData.ensure(data).Badges
	local pending = inFlight[player]
	if owned[key] or (pending and pending[key]) then
		return
	end
	if not pending then
		pending = {}
		inFlight[player] = pending
	end
	pending[key] = true
	task.spawn(function()
		local ok, result = pcall(RobloxBadges.AwardBadge, RobloxBadges, player.UserId, badgeId)
		pending[key] = nil
		if not ok then
			warn(
				string.format(
					"[BadgeService] Trao huy hiệu %s cho %s thất bại: %s",
					key,
					player.Name,
					tostring(result)
				)
			)
			return
		end
		if result and player.Parent then
			owned[key] = true
			local L = services.PlayerService:Lang(player)
			services.PlayerService:Notify(
				player,
				L.t("Retention.BadgeGot", Locale.get(L.Lang, "Retention.Badge" .. key)),
				"Rare"
			)
		end
	end)
end

-- Kiểm mọi điều kiện theo dữ liệu hiện có
function BadgeService:Check(player)
	local data = services.PlayerService:GetData(player)
	if not data then
		return
	end
	if data.Records.TotalCaught >= 1 then
		self:Award(player, "FirstCatch")
	end
	for _, entry in LEVELS do
		if data.Level >= entry[1] then
			self:Award(player, entry[2])
		end
	end
	if data.Quests.ChainIndex > #QuestData.Chain then
		self:Award(player, "QuestChain")
	end
end

function BadgeService:Init(allServices)
	services = allServices
	local events = services.PlayerService.Events
	events.Loaded:Connect(function(player)
		self:Check(player)
	end)
	events.LevelChanged:Connect(function(player)
		self:Check(player)
	end)
	events.FishCaught:Connect(function(player, entry, defeated)
		self:Award(player, "FirstCatch")
		-- "thắng cá bậc N": phải thắng giao tranh (cá bậc thấp không có giao tranh thì không tính)
		if defeated then
			for _, tierEntry in WIN_TIERS do
				if entry.Tier >= tierEntry[1] then
					self:Award(player, tierEntry[2])
				end
			end
		end
	end)
end

function BadgeService:Start()
	-- Xong chuỗi nhiệm vụ không có sự kiện riêng: kiểm định kỳ (rẻ, chỉ đọc dữ liệu trong bộ nhớ)
	task.spawn(function()
		while true do
			task.wait(15)
			for _, player in Players:GetPlayers() do
				local data = services.PlayerService:GetData(player)
				if data and data.Quests.ChainIndex > #QuestData.Chain then
					self:Award(player, "QuestChain")
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		inFlight[player] = nil
	end)
end

return BadgeService
