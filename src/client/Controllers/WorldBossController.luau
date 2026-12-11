-- WorldBossController: HUD Boss Thế Giới (đếm ngược trước khi đến, thời gian còn ở lại, thanh máu chung,
-- bảng top sát thương, thông báo người ra đòn cuối) và hiệu ứng chấn động khi boss xuất hiện.
-- Đọc trạng thái từ ReplicatedStorage.WorldBossState (attribute do WorldBossService đặt) và Net "WorldBoss".

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local Util = require(Shared.Util)
local WorldBossData = require(Shared.WorldBossData)

local Client = script.Parent.Parent
local UIKit = require(Client:WaitForChild("UI"):WaitForChild("UIKit"))
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))
local FXKit = require(Client:WaitForChild("Visuals"):WaitForChild("FXKit"))

local WorldBossController = {}

local ctx
local stateFolder
local ui = {}
local RED = Rarities[11].Color

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function bossName()
	return Locale.N(FishData.Boss)
end

-- ===== Giao diện =====
local function build(parent)
	ui.Panel = UIKit.create("Frame", {
		Name = "WorldBossPanel",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 96),
		Size = UDim2.fromOffset(460, 64),
		BackgroundColor3 = Color3.fromRGB(24, 6, 8),
		BackgroundTransparency = 0.15,
		Visible = false,
		Parent = parent,
	})
	UIKit.corner(ui.Panel, 10)
	UIKit.stroke(ui.Panel, RED, 2, 0.1)
	ui.Title = UIKit.label({
		Position = UDim2.fromOffset(12, 4),
		Size = UDim2.new(1, -24, 0, 24),
		Font = Theme.FontBold,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Color3.fromRGB(255, 210, 200),
		TextStrokeTransparency = 0.5,
		Parent = ui.Panel,
	})
	ui.HP = UIKit.bar({
		Position = UDim2.fromOffset(12, 32),
		Size = UDim2.new(1, -24, 0, 18),
		Color = RED,
		TextSize = 13,
		Parent = ui.Panel,
	})
	ui.Hint = UIKit.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 4),
		Size = UDim2.new(1, 40, 0, 18),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Color3.fromRGB(255, 190, 120),
		TextStrokeTransparency = 0.4,
		TextWrapped = true,
		Parent = ui.Panel,
	})

	ui.Top = UIKit.create("Frame", {
		Name = "WorldBossTop",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 200),
		Size = UDim2.fromOffset(230, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(24, 6, 8),
		BackgroundTransparency = 0.25,
		Visible = false,
		Parent = parent,
	})
	UIKit.corner(ui.Top, 8)
	UIKit.padding(ui.Top, 8, 6)
	UIKit.list(ui.Top, Enum.FillDirection.Vertical, 2)
	UIKit.label({
		TextKey = "WorldBoss.TopTitle",
		Font = Theme.FontBold,
		TextSize = 14,
		TextColor3 = RED:Lerp(Color3.new(1, 1, 1), 0.4),
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 0,
		Parent = ui.Top,
	})
	ui.TopRows = {}
	for i = 1, Config.WorldBoss.TopCount do
		ui.TopRows[i] = UIKit.label({
			TextSize = 13,
			Size = UDim2.new(1, 0, 0, 16),
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = i,
			Visible = false,
			Parent = ui.Top,
		})
	end
end

local function attr(name, default)
	local value = stateFolder and stateFolder:GetAttribute(name)
	if value == nil then
		return default
	end
	return value
end

local function refreshTop()
	local ok, rows = pcall(HttpService.JSONDecode, HttpService, attr("Top", "[]"))
	if not ok or type(rows) ~= "table" then
		rows = {}
	end
	for i, label in ui.TopRows do
		local row = rows[i]
		label.Visible = row ~= nil
		if row then
			label.Text =
				Locale.T("WorldBoss.TopRow", i, tostring(row.Name), Util.formatNumber(row.Damage or 0))
		end
	end
	ui.Top.Visible = attr("Phase", "Idle") == "Active" and #rows > 0
end

local function refresh()
	local phase = attr("Phase", "Idle")
	local now = serverNow()
	local nextAt = attr("NextAt", 0)
	local warning = nextAt > now and nextAt - now <= Config.WorldBoss.WarningSeconds
	if phase == "Active" then
		local hp, maxHP = attr("HP", 0), math.max(1, attr("MaxHP", 1))
		ui.Panel.Visible = true
		ui.HP.Frame.Visible = true
		ui.Title.Text =
			Locale.T("WorldBoss.Remaining", bossName(), WorldBossData.formatClock(attr("EndsAt", now) - now))
		ui.HP:Set(hp / maxHP, Locale.T("WorldBoss.HpText", Util.formatNumber(hp), Util.formatNumber(maxHP)))
		ui.Hint.Text = Locale.T("WorldBoss.JoinHint")
		ui.Hint.Visible = not ctx.CombatController:IsFighting()
	elseif phase == "Warning" or warning then
		ui.Panel.Visible = true
		ui.HP.Frame.Visible = false
		ui.Hint.Visible = false
		ui.Title.Text = Locale.T("WorldBoss.Countdown", WorldBossData.formatClock(nextAt - now))
	else
		ui.Panel.Visible = false
	end
	ui.Panel.Size = UDim2.fromOffset(460, if ui.HP.Frame.Visible then 58 else 32)
end

-- ===== Sự kiện =====
local function hud()
	return ctx.HudController
end

local function onSpawn(payload)
	hud():Flash(Locale.T("WorldBoss.Appeared"), RED)
	hud():Toast(Locale.T("WorldBoss.AppearedSub", bossName()), "Rare")
	-- Chấn động cả map: rung camera (FXKit tự giới hạn và giảm khi bật "Giảm hiệu ứng")
	local intensity = payload.Shake or Config.WorldBoss.ShakeIntensity
	local seconds = payload.ShakeSeconds or Config.WorldBoss.ShakeSeconds
	FXKit.shake(intensity, seconds)
	task.delay(seconds * 0.6, FXKit.shake, intensity * 0.6, seconds)
	-- Sóng lớn lan ra từ chỗ boss trồi lên
	local position = payload.Position
	if typeof(position) == "Vector3" then
		local surface = position + Vector3.new(0, 0.3, 0)
		local waves = if FXKit.reducedMotion() then 1 else 4
		for i = 1, waves do
			task.delay((i - 1) * 0.7, function()
				FXKit.ring(
					surface,
					10,
					180 + i * 40,
					RED:Lerp(Color3.new(1, 1, 1), 0.5),
					3.2,
					Enum.Material.Neon,
					0.35
				)
				FXKit.ring(surface, 6, 120 + i * 30, Color3.fromRGB(200, 230, 255), 2.6, nil, 0.3)
			end)
		end
		if ctx.CutsceneController and ctx.CutsceneController.splash then
			ctx.CutsceneController.splash(surface, RED, 46)
		end
	end
	refresh()
end

local function onEvent(eventName, payload)
	payload = payload or {}
	if eventName == "Warning" then
		hud():Toast(
			Locale.T("WorldBoss.Countdown", WorldBossData.formatClock((payload.NextAt or 0) - serverNow())),
			"Rare"
		)
	elseif eventName == "Spawn" then
		onSpawn(payload)
	elseif eventName == "Defeated" then
		local name = if payload.LastHitter and payload.LastHitter ~= "" then payload.LastHitter else "?"
		local text = Locale.T("WorldBoss.LastHit", name, bossName())
		hud():Flash(text, Theme.Good)
		hud():Toast(text, "Rare")
		FXKit.shake(Config.WorldBoss.ShakeIntensity * 0.5, 1)
	elseif eventName == "Left" then
		hud():Toast(Locale.T("WorldBoss.Left"), "Info")
	end
	refresh()
	refreshTop()
end

function WorldBossController:Init(context)
	ctx = context
	build(ctx.Gui)
end

function WorldBossController:Start()
	stateFolder = ReplicatedStorage:WaitForChild("WorldBossState")
	stateFolder:GetAttributeChangedSignal("Top"):Connect(refreshTop)
	stateFolder:GetAttributeChangedSignal("Phase"):Connect(function()
		refresh()
		refreshTop()
	end)
	Net.onClientEvent("WorldBoss", onEvent)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.25 then
			accumulator = 0
			refresh()
		end
	end)
	refresh()
	refreshTop()
end

return WorldBossController
