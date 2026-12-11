-- TeleportController: dịch chuyển nhanh phía client + cửa sổ Bản Đồ.
--   ctx.TeleportController:Go("Fishing" [, độ hiếm]) / Go("Training", chỉ số) / Go("Outhouse" | "Wheat" | "Shop" | "Quest" | "Craft")
--   ctx.TeleportController:OpenAt("Shop" | "Craft" | "Quest", tab?)  -- đang đứng gần thì mở luôn, xa thì dịch chuyển tới rồi mở
--   ctx.TeleportController:ToggleMap()                               -- cửa sổ Bản Đồ: thẻ lớn cho từng nơi
-- Màn hình mờ đen ngắn, server dịch chuyển nhân vật rồi báo World "Teleported".
-- Tới nơi tập: mở luôn cửa sổ Rèn Luyện với chỉ số đã chọn sẵn.
-- Hiệu ứng nhân vật (phiên đồ họa): CharacterFX.onTeleport(destination) nếu có.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local ZoneData = require(Shared.ZoneData)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Motion = require(UI.Motion)
local Icons = require(UI.Icons)
local CharacterFX = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("CharacterFX"))

local TeleportController = {}

local ctx
local fade, fadeLabel
local pending -- { Destination, Arg, Token }
local openAfter -- { Destination, Tab } mở cửa sổ khi tới nơi
local mapWindow, mapGrid

local FADE_IN = 0.18
local FADE_OUT = 0.35
local TIMEOUT = 2

-- Tag CollectionService của vật thể ở từng điểm đến (giống WorldService.Tags phía server)
local DESTINATION_TAGS = {
	Shop = "ShopNPC",
	Quest = "QuestNPC",
	Craft = "CraftStation",
	Outhouse = "Outhouse",
	Wheat = "Wheat",
}

local function tweenFade(transparency, duration)
	Motion.tween(fade, duration, { BackgroundTransparency = transparency })
	Motion.tween(fadeLabel, duration, { TextTransparency = transparency })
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
			openAfter = nil
		end
	end)
end

-- Đang đứng gần điểm đến? (kiểm tra phía client, server vẫn tự kiểm tra lại khi mua / chế tạo)
function TeleportController:IsNear(destination)
	local tag = DESTINATION_TAGS[destination]
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not tag or not root then
		return false
	end
	for _, instance in CollectionService:GetTagged(tag) do
		local position
		if instance:IsA("BasePart") then
			position = instance.Position
		elseif instance:IsA("Model") then
			position = instance:GetPivot().Position
		elseif instance:IsA("Attachment") then
			position = instance.WorldPosition
		end
		if position and (position - root.Position).Magnitude <= Config.InteractDistance - 2 then
			return true
		end
	end
	return false
end

local function openWindow(destination, tab)
	if destination == "Shop" then
		ctx.ShopController:Open(tab)
	elseif destination == "Craft" then
		ctx.CraftingController:Open(tab)
	elseif destination == "Quest" then
		ctx.QuestController:Open()
	end
end

function TeleportController:OpenAt(destination, tab)
	if self:IsNear(destination) then
		openWindow(destination, tab)
		return
	end
	openAfter = { Destination = destination, Tab = tab }
	self:Go(destination)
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
	local after = openAfter
	openAfter = nil
	if after and after.Destination == payload.Destination then
		task.delay(FADE_OUT, function()
			openWindow(after.Destination, after.Tab)
		end)
	end
end

-- ===== Bản đồ =====
local function mapCard(order, iconName, title, subtitle, color, locked, onClick)
	local card = UIKit.button({
		Text = "",
		Size = UDim2.fromOffset(196, 150),
		BackgroundColor3 = if locked then Theme.ButtonDisabled else color,
		LayoutOrder = order,
		Parent = mapGrid,
	}, onClick)
	card:SetAttribute("Disabled", locked)
	Icons.badge(iconName, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(74, 74),
		Color = color:Lerp(Color3.new(1, 1, 1), 0.15),
		Parent = card,
	})
	local titleLabel = UIKit.label({
		Text = title,
		Font = Theme.FontBlack,
		TextSize = 19,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(8, 90),
		Size = UDim2.new(1, -16, 0, 26),
		Parent = card,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 20, Parent = titleLabel })
	UIKit.textStroke(titleLabel, 2)
	if subtitle then
		UIKit.label({
			Text = subtitle,
			Font = Theme.FontBold,
			TextSize = 15,
			TextColor3 = if locked then Theme.Bad else Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(8, 118),
			Size = UDim2.new(1, -16, 0, 22),
			Parent = card,
		})
	end
	if locked then
		Icons.make("Lock", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 8),
			Size = UDim2.fromOffset(30, 30),
			Parent = card,
		})
	end
	return card
end

local ZONE_ORDER = { "Harbor", "OpenSea", "Abyss" }
local PLACES = {
	{ Id = "Shop", Icon = "Shop", Key = "Teleport.PlaceShop" },
	{ Id = "Craft", Icon = "Craft", Key = "Teleport.PlaceCraft" },
	{ Id = "Quest", Icon = "Quest", Key = "Teleport.PlaceQuest" },
	{ Id = "Outhouse", Icon = "Waste", Key = "Teleport.PlaceOuthouse" },
	{ Id = "Wheat", Icon = "Wheat", Key = "Teleport.PlaceWheat" },
}

local function renderMap()
	if not mapWindow or not mapWindow:IsOpen() then
		return
	end
	local data = ctx.StateController:Data()
	local level = data and data.Level or 1
	UIKit.clear(mapGrid)
	local order = 0
	for _, zoneId in ZONE_ORDER do
		local zone = ZoneData[zoneId]
		order += 1
		local locked = level < zone.RequiredLevel
		mapCard(
			order,
			"Fish",
			Locale.N(zone),
			if locked
				then Locale.T("Teleport.NeedLevel", zone.RequiredLevel)
				else Locale.T("Teleport.MaxRarity", zone.MaxTier),
			Theme.MenuColors.Map,
			locked,
			function()
				TeleportController:Go("Fishing", zone.MaxTier)
			end
		)
	end
	for _, place in PLACES do
		order += 1
		local placeColor = Theme.MenuColors[place.Id] or Icons.color(place.Icon)
		mapCard(order, place.Icon, Locale.T(place.Key), nil, placeColor, false, function()
			if place.Id == "Shop" or place.Id == "Craft" or place.Id == "Quest" then
				TeleportController:OpenAt(place.Id)
			else
				TeleportController:Go(place.Id)
			end
		end)
	end
	for _, facilityId in Config.Training.FacilityOrder do
		local facility = Config.Training.Facilities[facilityId]
		order += 1
		mapCard(order, facilityId, Locale.N(facility), nil, Icons.color("Training"), false, function()
			TeleportController:Go("Training", facilityId)
		end)
	end
end

function TeleportController:ToggleMap()
	if mapWindow:IsOpen() then
		mapWindow:Close()
		return
	end
	mapWindow:Open()
	renderMap()
	mapWindow:Stagger(mapGrid)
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
		BackgroundColor3 = Color3.fromRGB(6, 12, 24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = screen,
	})
	fadeLabel = UIKit.label({
		TextKey = "Teleport.Fading",
		Font = Theme.FontBlack,
		TextSize = 26,
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(400, 40),
		Parent = fade,
	})

	mapWindow = UIKit.window(ctx.Gui, "Teleport.MapTitle", 900, 600, { Icon = "Map" })
	mapGrid = UIKit.create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Accent,
		Parent = mapWindow.Content,
	})
	UIKit.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(196, 150),
		CellPadding = UDim2.fromOffset(14, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = mapGrid,
	})
	UIKit.padding(mapGrid, 6, 6, 6, 6)
	Net.onClientEvent("World", onWorldEvent)
end

function TeleportController:Start()
	ctx.StateController.Changed:Connect(renderMap)
	Locale.Changed:Connect(renderMap)
end

return TeleportController
