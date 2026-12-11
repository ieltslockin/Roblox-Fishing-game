-- TeleportController: dịch chuyển nhanh phía client.
--   ctx.TeleportController:Go("Fishing" [, độ hiếm]) / Go("Training", chỉ số) / Go("Outhouse" | "Wheat" | "Shop" | "Quest" | "Craft")
-- Màn hình mờ đen ngắn (UI đơn giản), server dịch chuyển nhân vật rồi báo World "Teleported".
-- Tới nơi tập: mở luôn cửa sổ Rèn Luyện với chỉ số đã chọn sẵn.
-- Hiệu ứng nhân vật (phiên đồ họa): CharacterFX.onTeleport(destination) nếu có.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Net)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local CharacterFX = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("CharacterFX"))

local TeleportController = {}

local ctx
local fade, fadeLabel
local pending -- { Destination, Arg, Started }

local FADE_IN = 0.18
local FADE_OUT = 0.35
local TIMEOUT = 2

local function tweenFade(transparency, duration)
	TweenService
		:Create(
			fade,
			TweenInfo.new(duration, Enum.EasingStyle.Quad),
			{ BackgroundTransparency = transparency }
		)
		:Play()
	TweenService
		:Create(
			fadeLabel,
			TweenInfo.new(duration, Enum.EasingStyle.Quad),
			{ TextTransparency = transparency }
		)
		:Play()
end

local function finish()
	if not pending then
		return
	end
	pending = nil
	tweenFade(1, FADE_OUT)
	task.delay(FADE_OUT, function()
		if not pending then
			fade.Visible = false
		end
	end)
end

function TeleportController:Go(destination, arg)
	if pending then
		return
	end
	UIKit.closeAllWindows()
	local token = {}
	pending = { Destination = destination, Arg = arg, Token = token }
	fade.Visible = true
	tweenFade(0, FADE_IN)
	task.delay(FADE_IN, function()
		if pending and pending.Token == token then
			Net.fireServer("Teleport", destination, arg)
		end
	end)
	-- Server từ chối (đang kéo cá, hồi chiêu...) thì không có "Teleported": tự mở lại màn hình
	task.delay(FADE_IN + TIMEOUT, function()
		if pending and pending.Token == token then
			finish()
		end
	end)
end

local function onWorldEvent(eventName, payload)
	if eventName ~= "Teleported" then
		return
	end
	if CharacterFX.onTeleport then
		task.spawn(CharacterFX.onTeleport, payload.Destination)
	end
	finish()
	if payload.Destination == "Training" and payload.FacilityId then
		task.delay(FADE_OUT * 0.5, function()
			ctx.TrainingController:Open(payload.FacilityId, payload.Stat)
		end)
	end
end

function TeleportController:Init(context)
	ctx = context
	local screen = UIKit.create("ScreenGui", {
		Name = "TeleportFade",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 20,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	fade = UIKit.create("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = screen,
	})
	fadeLabel = UIKit.label({
		TextKey = "Teleport.Fading",
		Font = Theme.FontBold,
		TextSize = 22,
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(400, 40),
		Parent = fade,
	})
	Net.onClientEvent("World", onWorldEvent)
end

return TeleportController
