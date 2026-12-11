-- SettingsService: cài đặt theo người chơi (data.Settings): âm lượng nhạc / hiệu ứng, giảm hiệu ứng,
-- tắt cutscene kỹ năng. Ngôn ngữ do PlayerService xử lý (remote SetLanguage). Client tự áp dụng.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Net)
local RetentionData = require(Shared.RetentionData)

local SettingsService = {}

local services

local function onLoaded(player)
	local data = services.PlayerService:GetData(player)
	if data then
		RetentionData.ensureSettings(data.Settings)
		services.PlayerService:Changed(player)
	end
end

local function onSetSetting(player, key, value)
	local data = services.PlayerService:GetData(player)
	if not data or type(key) ~= "string" then
		return
	end
	local clean = RetentionData.cleanSetting(key, value)
	if clean == nil or data.Settings[key] == clean then
		return
	end
	data.Settings[key] = clean
	services.PlayerService:Changed(player)
end

function SettingsService:Init(allServices)
	services = allServices
	Net.onServerEvent("SetSetting", onSetSetting)
	services.PlayerService.Events.Loaded:Connect(onLoaded)
end

return SettingsService
