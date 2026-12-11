-- Điểm khởi động phía client: tạo giao diện gốc, nạp các controller, gọi Init rồi Start.

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local UIKit = require(script.Parent:WaitForChild("UI"):WaitForChild("UIKit"))

-- Ẩn thanh công cụ mặc định (game không dùng Tool)
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "FishingGameUI"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = player:WaitForChild("PlayerGui")

local context = {
	ScreenGui = screenGui,
	Gui = UIKit.scaledRoot(screenGui),
}

local Controllers = script.Parent:WaitForChild("Controllers")
local ORDER = {
	"StateController",
	"LanguageController",
	"HudController",
	"HelpController",
	"TutorialController",
	"FishingController",
	"CutsceneController",
	"CombatController",
	"WorldBossController",
	"ShopController",
	"MarketController",
	"QuestController",
	"CharacterController",
	"CraftingController",
	"TrainingController",
	"TeleportController",
	"SettingsController",
	"DailyController",
	"DevController",
}

for _, name in ORDER do
	context[name] = require(Controllers:WaitForChild(name))
end

for _, name in ORDER do
	local controller = context[name]
	if controller.Init then
		controller:Init(context)
	end
end

for _, name in ORDER do
	local controller = context[name]
	if controller.Start then
		task.spawn(controller.Start, controller)
	end
end
