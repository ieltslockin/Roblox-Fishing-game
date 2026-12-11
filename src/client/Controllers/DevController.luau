-- DevController: bảng thử cho chủ game. Nút "THỬ" chỉ hiện khi server đặt attribute DevPanel = true trên người chơi
-- (Studio hoặc UserId trong Config.Dev.Admins). Server vẫn kiểm lại quyền ở mọi lệnh DevCommand.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local DevController = {}

local ctx
local window
local openButton
local localPlayer = Players.LocalPlayer

local COMMANDS = {
	{ Name = "Coins", Key = "Retention.DevCoins", Color = Theme.MenuColors.Shop },
	{ Name = "Level", Key = "Retention.DevLevel", Color = Theme.MenuColors.Quest },
	{ Name = "Items", Key = "Retention.DevItems", Color = Theme.MenuColors.Bag },
	{ Name = "FinishTraining", Key = "Retention.DevTraining", Color = Theme.MenuColors.Character },
	{ Name = "SkipTutorial", Key = "Retention.DevTutorial", Color = Theme.MenuColors.Map },
	{ Name = "BossNow", Key = "WorldBoss.DevNow", Color = Theme.Warn },
	{ Name = "BossSkip", Key = "WorldBoss.DevSkip", Color = Theme.ButtonDisabled },
	{ Name = "Reset", Key = "Retention.DevReset", Color = Theme.Bad, Confirm = true },
}

local function refreshVisible()
	openButton.Visible = localPlayer:GetAttribute("DevPanel") == true
	if not openButton.Visible then
		window:Close()
	end
end

function DevController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Retention.DevTitle", 520, 480, { Popup = true })
	local grid = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = window.Content,
	})
	UIKit.create("UIGridLayout", {
		CellSize = UDim2.new(0.5, -8, 0, 64),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	for index, command in COMMANDS do
		local armedAt = 0
		local button
		button = UIKit.button({
			TextKey = command.Key,
			TextSize = 20,
			BackgroundColor3 = command.Color,
			LayoutOrder = index,
			Parent = grid,
		}, function()
			if command.Confirm and os.clock() - armedAt > 3 then
				-- lệnh nguy hiểm: bấm hai lần trong 3 giây
				armedAt = os.clock()
				button.Text = Locale.T("Retention.DevResetConfirm")
				task.delay(3, function()
					if os.clock() - armedAt >= 3 then
						Locale.bind(button, command.Key)
					end
				end)
				return
			end
			armedAt = 0
			Locale.bind(button, command.Key)
			Net.fireServer("DevCommand", command.Name)
		end)
	end
	openButton = UIKit.button({
		Name = "DevButton",
		TextKey = "Retention.DevButton",
		TextSize = 16,
		Position = UDim2.fromOffset(196, 136),
		Size = UDim2.fromOffset(56, 40),
		BackgroundColor3 = Theme.Warn,
		Visible = false,
		Parent = ctx.Gui,
	}, function()
		window:Toggle()
	end)
end

function DevController:Start()
	localPlayer:GetAttributeChangedSignal("DevPanel"):Connect(refreshVisible)
	refreshVisible()
end

return DevController
