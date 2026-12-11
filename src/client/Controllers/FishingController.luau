-- FishingController: điều khiển 3 thao tác câu cá và mini-game "nhấp nhả" kéo cá.
--   G: rải mồi nền đang chọn (tạo bọt nước)  |  R: gắn mồi đang chọn  |  E: thả câu / thu câu
--   Thả câu ngoài bọt nước thì chỉ câu được giày rách.
--   Khi cá cắn: GIỮ chuột trái / E / nút KÉO để kéo, THẢ ra khi dây căng hoặc cá giãy.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local ItemData = require(Shared.ItemData)
local Net = require(Shared.Net)
local Locale = require(Shared.Locale)
local Rarities = require(Shared.Rarities)
local ReelSim = require(Shared.ReelSim)
local ZoneData = require(Shared.ZoneData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local CharacterFX = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("CharacterFX"))

local FishingController = {}
FishingController.Phase = "Idle" -- Idle | Waiting | Intro | Reeling | Resolving | Fighting

local ctx
local selectedBait = nil
local selectedGroundBait = nil
local reel = nil -- { SessionId, Sim, Toggles, LastHolding, Accumulator }
local holdSources = { Key = false, Mouse = false, Button = false }
local panel = {}

local function hud()
	return ctx.HudController
end

local function isHolding()
	return holdSources.Key or holdSources.Mouse or holdSources.Button
end

-- ===== Chọn mồi =====
local function availableBaits()
	local list = {}
	for _, item in ItemData.ByType.Bait do
		if ctx.StateController:ItemCount(item.Id) > 0 then
			table.insert(list, item.Id)
		end
	end
	return list
end

local function availableGroundBaits()
	local list = {}
	for _, item in ItemData.ByType.GroundBait do
		if ctx.StateController:ItemCount(item.Id) > 0 then
			table.insert(list, item.Id)
		end
	end
	return list
end

local function ensureSelection()
	local baits = availableBaits()
	if not selectedBait or not table.find(baits, selectedBait) then
		-- Mặc định chọn mồi tốt nhất đang có
		selectedBait = baits[#baits]
	end
	local groundBaits = availableGroundBaits()
	if not selectedGroundBait or not table.find(groundBaits, selectedGroundBait) then
		selectedGroundBait = groundBaits[#groundBaits]
	end
end

local function cycle(list, current)
	if #list == 0 then
		return nil
	end
	local index = table.find(list, current) or 0
	return list[index % #list + 1]
end

function FishingController:GetSelectedBait()
	ensureSelection()
	return selectedBait
end

function FishingController:GetSelectedGroundBait()
	ensureSelection()
	return selectedGroundBait
end

function FishingController:CycleBait()
	selectedBait = cycle(availableBaits(), selectedBait)
	hud():RefreshFishingBar()
end

function FishingController:CycleGroundBait()
	selectedGroundBait = cycle(availableGroundBaits(), selectedGroundBait)
	hud():RefreshFishingBar()
end

-- ===== Ba thao tác chính =====
function FishingController:AttachBait()
	if self.Phase ~= "Idle" then
		return
	end
	ensureSelection()
	if selectedBait then
		Net.fireServer("AttachBait", selectedBait)
		CharacterFX.onAttachBait(selectedBait)
	else
		hud():Toast(Locale.T("Fishing.NoBait"), "Error")
	end
end

function FishingController:ThrowGroundBait()
	if self.Phase == "Fighting" then
		return
	end
	ensureSelection()
	if not selectedGroundBait then
		hud():Toast(Locale.T("Fishing.NoGroundBait"), "Error")
		return
	end
	Net.fireServer("ThrowGroundBait", selectedGroundBait)
end

function FishingController:CastOrCancel()
	if self.Phase == "Idle" or self.Phase == "Waiting" then
		Net.fireServer("Cast")
	end
end

-- ===== Mini-game kéo cá =====
local function buildReelPanel(root)
	local frame = UIKit.panel({
		Name = "ReelPanel",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -110),
		Size = UDim2.fromOffset(520, 214),
		Visible = false,
		Parent = root,
	})
	panel.Frame = frame
	panel.Title = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = frame,
	})
	UIKit.label({
		TextKey = "Fishing.Progress",
		TextSize = 14,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(16, 40),
		Size = UDim2.fromOffset(100, 18),
		Parent = frame,
	})
	panel.Progress = UIKit.bar({
		Position = UDim2.fromOffset(16, 58),
		Size = UDim2.new(1, -150, 0, 22),
		Color = Theme.Progress,
		Parent = frame,
	})
	UIKit.label({
		TextKey = "Fishing.Tension",
		TextSize = 14,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(16, 86),
		Size = UDim2.fromOffset(120, 18),
		Parent = frame,
	})
	panel.Tension = UIKit.bar({
		Position = UDim2.fromOffset(16, 104),
		Size = UDim2.new(1, -150, 0, 22),
		Color = Theme.Tension,
		Parent = frame,
	})
	UIKit.label({
		TextKey = "Fishing.Stamina",
		TextSize = 14,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(16, 132),
		Size = UDim2.fromOffset(160, 18),
		Parent = frame,
	})
	panel.Stamina = UIKit.bar({
		Position = UDim2.fromOffset(16, 150),
		Size = UDim2.new(1, -150, 0, 18),
		Color = Color3.fromRGB(90, 200, 110),
		Parent = frame,
	})
	panel.Hint = UIKit.label({
		Text = "",
		TextSize = 15,
		Font = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 180),
		Size = UDim2.new(1, -134, 0, 24),
		Parent = frame,
	})

	local holdButton = UIKit.button({
		TextKey = "Fishing.HoldButton",
		TextSize = 22,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 10),
		Size = UDim2.fromOffset(110, 110),
		BackgroundColor3 = Theme.Good,
		AutoButtonColor = false,
		Parent = frame,
	})
	holdButton.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			holdSources.Button = true
		end
	end)
	holdButton.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			holdSources.Button = false
		end
	end)
	panel.HoldButton = holdButton
end

local function updateReelPanel()
	local sim = reel and reel.Sim
	if not sim then
		return
	end
	panel.Progress:Set(sim.Progress, string.format("%d%%", math.floor(sim.Progress * 100)))
	panel.Tension:Set(sim.Tension, string.format("%d%%", math.floor(sim.Tension * 100)))
	local staminaRatio = sim.Stamina / sim.Params.StaminaMax
	panel.Stamina:Set(
		staminaRatio,
		string.format("%d / %d", math.max(0, math.floor(sim.Stamina)), sim.Params.StaminaMax)
	)
	panel.Stamina.Fill.BackgroundColor3 = if staminaRatio < 0.25
		then Color3.fromRGB(255, 140, 40)
		else Color3.fromRGB(90, 200, 110)
	local danger = sim.Tension > 0.75
	panel.Tension.Fill.BackgroundColor3 = if danger then Color3.fromRGB(255, 40, 40) else Theme.Tension
	if sim.Thrashing then
		panel.Hint.Text = Locale.T("Fishing.HintThrash")
		panel.Hint.TextColor3 = Theme.Bad
	elseif danger then
		panel.Hint.Text = Locale.T("Fishing.HintDanger")
		panel.Hint.TextColor3 = Theme.Warn
	elseif staminaRatio < 0.25 then
		panel.Hint.Text = Locale.T("Fishing.HintTired")
		panel.Hint.TextColor3 = Theme.Warn
	else
		panel.Hint.Text = Locale.T("Fishing.HintHold")
		panel.Hint.TextColor3 = Theme.SubText
	end
	panel.HoldButton.BackgroundColor3 = if isHolding() then Color3.fromRGB(60, 170, 95) else Theme.Good
end

local function finishReel(result)
	local finished = reel
	reel = nil
	panel.Frame.Visible = false
	CharacterFX.setReeling(false)
	CharacterFX.setHolding(false)
	FishingController.Phase = "Resolving"
	Net.fireServer("ReelResult", finished.SessionId, finished.Toggles)
	-- Phòng khi không nhận được phản hồi từ server
	task.delay(6, function()
		if FishingController.Phase == "Resolving" then
			FishingController.Phase = "Idle"
			hud():ClearStatus()
			hud():RefreshFishingBar()
		end
	end)
	if result == "Caught" then
		hud():SetStatus(Locale.T("Fishing.StatusCaught"), Theme.Good)
	elseif result == "Snapped" then
		hud():Flash(Locale.T("Fishing.FlashSnapped"), Theme.Bad)
		hud():ClearStatus()
	elseif result == "Exhausted" then
		hud():Flash(Locale.T("Fishing.FlashExhausted"), Theme.Warn)
		hud():ClearStatus()
	else
		hud():ClearStatus()
	end
end

local function stepReel(dt)
	if not reel or not reel.Sim then
		return
	end
	reel.Accumulator += dt
	local steps = 0
	while reel.Accumulator >= ReelSim.DT and steps < 10 do
		reel.Accumulator -= ReelSim.DT
		steps += 1
		local holding = isHolding()
		if holding ~= reel.LastHolding then
			table.insert(reel.Toggles, reel.Sim.Step + 1)
			reel.LastHolding = holding
			CharacterFX.setHolding(holding)
		end
		local result = ReelSim.step(reel.Sim, holding)
		if result then
			updateReelPanel()
			finishReel(result)
			return
		end
	end
	updateReelPanel()
end

local function startReel(payload)
	reel = {
		SessionId = payload.SessionId,
		Sim = ReelSim.new(payload.Params, payload.Seed),
		Toggles = {},
		LastHolding = false,
		Accumulator = 0,
	}
	FishingController.Phase = "Reeling"
	CharacterFX.setReeling(true)
	local rarity = Rarities[payload.Tier]
	panel.Title.Text = Locale.T("Fishing.ReelTitle", Locale.N(rarity))
	panel.Title.TextColor3 = rarity.Color
	panel.Frame.Visible = true
	hud():ClearStatus()
	updateReelPanel()
end

-- ===== Sự kiện từ server =====
local function describeFish(fish)
	local species = FishData.ById[fish.Species]
	local rarity = Rarities[fish.Tier]
	return Locale.T(
		"Fishing.FishDesc",
		species and Locale.N(species) or "?",
		Locale.N(rarity),
		fish.Level,
		Util.formatWeight(fish.Weight, Locale.Current)
	)
end

local function onFishingEvent(eventName, payload)
	if eventName == "Casted" then
		FishingController.Phase = "Waiting"
		CharacterFX.onCast(payload.BobberPosition, payload.InBubbles)
		if payload.InBubbles then
			-- Server chỉ gửi tên vùng tiếng Việt: tra ngược về dữ liệu vùng để dịch
			local zoneName = payload.ZoneName
			for _, zone in ZoneData do
				if type(zone) == "table" and zone.Name == zoneName then
					zoneName = Locale.N(zone)
					break
				end
			end
			hud():SetStatus(Locale.T("Fishing.CastedBubbles", zoneName), Theme.SubText)
		else
			hud():SetStatus(Locale.T("Fishing.CastedNoBubbles"), Theme.Warn)
		end
	elseif eventName == "Bite" then
		FishingController.Phase = "Intro"
		CharacterFX.onBite(payload.Tier)
		local rarity = Rarities[payload.Tier]
		hud():Flash(Locale.T("Fishing.BiteFlash"), rarity.Color)
		local text = if payload.Fights then Locale.T("Fishing.BiteFights") else Locale.T("Fishing.BiteReady")
		if payload.HookTooWeak then
			text ..= Locale.T("Fishing.HookTooWeak")
		end
		hud():SetStatus(text, if payload.Fights or payload.HookTooWeak then Theme.Warn else Theme.Text)
		task.delay(Config.Fishing.ReelIntroDelay, function()
			if FishingController.Phase == "Intro" then
				startReel(payload)
			end
		end)
	elseif eventName == "Ended" then
		if reel then
			reel = nil
			panel.Frame.Visible = false
			CharacterFX.setReeling(false)
		end
		local reason = payload.Reason
		if reason == "Cancelled" then
			CharacterFX.onReelCancel()
		else
			CharacterFX.onReelResult(reason, payload.Fish)
		end
		if reason == "Fight" then
			FishingController.Phase = "Fighting"
			hud():SetStatus(Locale.T("Fishing.FightStatus"), Theme.Warn)
		else
			FishingController.Phase = "Idle"
			hud():ClearStatus()
			if reason == "Caught" and payload.Fish then
				hud():Toast(Locale.T("Fishing.ToastCaught", describeFish(payload.Fish)), "Success")
			elseif reason == "Snapped" then
				hud():Toast(Locale.T("Fishing.ToastSnapped"), "Error")
			elseif reason == "Escaped" then
				hud():Toast(Locale.T("Fishing.ToastEscaped"), "Info")
			elseif reason == "Cancelled" then
				hud():Toast(Locale.T("Fishing.ToastCancelled"), "Info")
			elseif reason == "Interrupted" then
				hud():Toast(Locale.T("Fishing.ToastInterrupted"), "Info")
			end
			-- "Junk": server đã gửi thông báo thiếu mồi nền
		end
	elseif eventName == "GroundBait" then
		hud():SetGroundBaitTimer(os.clock() + payload.Duration)
		CharacterFX.onThrowGroundBait(payload.Position)
	elseif eventName == "GroundBaitExpired" then
		hud():SetGroundBaitTimer(nil)
	end
	hud():RefreshFishingBar()
end

-- Giao tranh kết thúc -> quay lại trạng thái câu
function FishingController:OnFightEnded()
	self.Phase = "Idle"
	hud():ClearStatus()
	hud():RefreshFishingBar()
end

function FishingController:Init(context)
	ctx = context
	CharacterFX.init(context)
	buildReelPanel(ctx.Gui)
	Net.onClientEvent("Fishing", onFishingEvent)
end

function FishingController:Start()
	ctx.StateController.Changed:Connect(function()
		ensureSelection()
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton1 and not processed then
			holdSources.Mouse = true
		end
		if processed then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.E then
			if self.Phase == "Reeling" or self.Phase == "Intro" then
				holdSources.Key = true
			else
				self:CastOrCancel()
			end
		elseif key == Enum.KeyCode.R then
			self:AttachBait()
		elseif key == Enum.KeyCode.G then
			self:ThrowGroundBait()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdSources.Mouse = false
		elseif input.KeyCode == Enum.KeyCode.E then
			holdSources.Key = false
		end
	end)

	RunService.RenderStepped:Connect(stepReel)

	-- Chết / hồi sinh: đặt lại trạng thái
	Players.LocalPlayer.CharacterAdded:Connect(function()
		holdSources.Key, holdSources.Mouse, holdSources.Button = false, false, false
	end)
end

return FishingController
