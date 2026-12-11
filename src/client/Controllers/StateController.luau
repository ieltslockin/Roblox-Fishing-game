-- StateController: giữ bản sao dữ liệu người chơi mới nhất do server gửi xuống.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)

local StateController = {}
StateController.State = nil
StateController.Changed = Signal.new()

function StateController:Init()
	-- Trước khi có dữ liệu: đoán ngôn ngữ theo máy
	local Players = game:GetService("Players")
	Locale.setCurrent(Locale.guess(Players.LocalPlayer.LocaleId))
	Net.onClientEvent("State", function(payload)
		self.State = payload
		local settings = payload.Data and payload.Data.Settings
		if settings then
			Locale.setCurrent(settings.Language)
		end
		self.Changed:Fire(payload)
	end)
end

function StateController:Start()
	Net.fireServer("RequestState")
end

function StateController:Data()
	return self.State and self.State.Data
end

function StateController:Derived()
	return self.State and self.State.Derived
end

function StateController:ItemCount(itemId)
	local data = self:Data()
	return data and data.Inventory[itemId] or 0
end

-- Gọi callback ngay nếu đã có dữ liệu, và mỗi khi dữ liệu thay đổi
function StateController:Observe(callback)
	if self.State then
		task.spawn(callback, self.State)
	end
	return self.Changed:Connect(callback)
end

return StateController
