-- FishingController: điều khiển 3 thao tác câu cá và mini-game "nhấp nhả" kéo cá.
--   CHẠM / BẤM VÀO MẶT NƯỚC: server tự rải mồi nền -> gắn mồi -> thả câu đúng chỗ chạm (Net "AutoFish").
--     Thiếu mồi nền / mồi câu: server báo "NeedGroundBait" / "NeedBait" -> mở bảng cách kiếm (HelpController).
--   Phím tắt: G: rải mồi nền đang chọn  |  R: gắn mồi đang chọn  |  E: thả câu / thu câu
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
local Motion = require(UI.Motion)
local Icons = require(UI.Icons)
local CharacterFX = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("CharacterFX"))

local FishingController = {}
FishingController.Phase = "Idle" -- Idle | Waiting | Intro | Reeling | Resolving | Fighting

local ctx
local selectedBait = nil
local selectedGroundBait = nil
local reel = nil -- { SessionId, Sim, Toggles, LastHolding, Accumulator, Policy }
local autoReel = false -- chế độ quay tự động (Controllers/AutoDirector): tự giữ / nhả theo chiến thuật tính trước
local holdSources = { Key = false, Mouse = false, Button = false }
local mouseDown = nil -- { Position, Time } lần nhấn chuột trái gần nhất (để phân biệt bấm với kéo camera)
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
		ctx.HelpController:Show("Bait")
	end
end

function FishingController:ThrowGroundBait()
	if self.Phase == "Fighting" then
		return
	end
	ensureSelection()
	if not selectedGroundBait then
		hud():Toast(Locale.T("Fishing.NoGroundBait"), "Error")
		ctx.HelpController:Show("GroundBait")
		return
	end
	Net.fireServer("ThrowGroundBait", selectedGroundBait)
end

function FishingController:CastOrCancel()
	if self.Phase == "Idle" or self.Phase == "Waiting" then
		Net.fireServer("Cast")
	end
end

-- ===== Chạm vào mặt nước =====
local CLICK_MOVE_TOLERANCE = 10
local CLICK_MAX_TIME = 0.45

-- Vòng gợn nước phía client đánh dấu chỗ chạm
local function ripple(position)
	local camera = workspace.CurrentCamera
	for index = 1, 2 do
		task.delay((index - 1) * 0.15, function()
			local ring = Instance.new("Part")
			ring.Name = "TapRipple"
			ring.Shape = Enum.PartType.Cylinder
			ring.Anchored = true
			ring.CanCollide = false
			ring.CanQuery = false
			ring.CanTouch = false
			ring.CastShadow = false
			ring.Material = Enum.Material.Neon
			ring.Color = if index == 1 then Color3.fromRGB(255, 255, 255) else Theme.Water
			ring.Transparency = 0.25
			ring.Size = Vector3.new(0.08, 1, 1)
			ring.CFrame = CFrame.new(position + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
			ring.Parent = camera
			local size = if index == 1 then 7 else 11
			Motion.tween(ring, 0.7, { Size = Vector3.new(0.08, size, size), Transparency = 1 })
			task.delay(0.75, function()
				ring:Destroy()
			end)
		end)
	end
end

-- Điểm trên mặt nước dưới vị trí màn hình (nil nếu không trúng nước)
local function waterAt(screenPosition)
	local camera = workspace.CurrentCamera
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { camera }
	local character = Players.LocalPlayer.Character
	if character then
		table.insert(exclude, character)
	end
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = false
	local result = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	if result and result.Material == Enum.Material.Water then
		return result.Position
	end
	return nil
end

-- Trả về true nếu cú chạm đã được dùng để câu
function FishingController:TapWater(screenPosition)
	if self.Phase ~= "Idle" and self.Phase ~= "Waiting" then
		return false
	end
	if ctx.CombatController and ctx.CombatController:IsFighting() then
		return false
	end
	local hit = waterAt(screenPosition)
	if not hit then
		return false
	end
	return self:AutoFishAt(hit)
end

-- Thả câu vào một điểm trên mặt nước (chạm nước, hoặc chế độ quay tự động)
function FishingController:AutoFishAt(hit)
	if self.Phase ~= "Idle" and self.Phase ~= "Waiting" then
		return false
	end
	if ctx.CombatController and ctx.CombatController:IsFighting() then
		return false
	end
	ripple(hit)
	ensureSelection()
	Net.fireServer("AutoFish", hit, selectedGroundBait, selectedBait)
	if self.Phase == "Idle" then
		hud():SetBusy(true)
	end
	return true
end

-- ===== Mini-game kéo cá =====
local function reelBar(parent, iconName, color, y, height)
	local bar = UIKit.bar({
		Position = UDim2.fromOffset(58, y),
		Size = UDim2.new(1, -220, 0, height),
		Color = color,
		TextSize = 15,
		Parent = parent,
	})
	UIKit.corner(bar.Frame, 10)
	UIKit.corner(bar.Fill, 10)
	UIKit.stroke(bar.Frame, Theme.Outline, 2, 0)
	Icons.badge(iconName, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(12, y + height / 2),
		Size = UDim2.fromOffset(height + 14, height + 14),
		Parent = parent,
	})
	return bar
end

local function buildReelPanel(root)
	local frame = UIKit.panel({
		Name = "ReelPanel",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(600, 196),
		Visible = false,
		Parent = root,
	})
	panel.Frame = frame
	panel.Title = UIKit.label({
		Text = "",
		Font = Theme.FontBlack,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, -160, 0, 30),
		Parent = frame,
	})
	UIKit.textStroke(panel.Title, 2)
	panel.Progress = reelBar(frame, "Fish", Theme.Progress, 46, 30)
	panel.Tension = reelBar(frame, "Rod", Theme.Tension, 90, 30)
	panel.Stamina = reelBar(frame, "END", Color3.fromRGB(90, 200, 110), 134, 20)
	panel.Hint = UIKit.label({
		Text = "",
		TextSize = 17,
		Font = Theme.FontBlack,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 162),
		Size = UDim2.new(1, -160, 0, 26),
		Parent = frame,
	})
	UIKit.textStroke(panel.Hint, 1.5)

	local holdButton, _, caption = UIKit.iconButton("Hand", {
		CaptionKey = "Hud.HoldToReel",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(140, 140),
		BackgroundColor3 = Theme.Good,
		Parent = frame,
	})
	UIKit.corner(holdButton, 70)
	caption.TextSize = 24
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
	local holding = isHolding()
	panel.HoldButton.BackgroundColor3 = if holding then Color3.fromRGB(46, 140, 80) else Theme.Good
	Motion.scaleOf(panel.HoldButton).Scale = if holding then Motion.PressScale else 1
end

local function finishReel(result)
	local finished = reel
	reel = nil
	panel.Frame.Visible = false
	hud():SetFishingBarVisible(true)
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
		local holding = if reel.Policy then reel.Policy(reel.Sim) else isHolding()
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

-- Chế độ tự động: thử các ngưỡng (lực căng, thể lực) trên chính mô phỏng của lượt cắn (cùng seed với server)
-- và trả về chiến thuật kéo lên được cá; không có thì dùng ngưỡng mặc định.
local function planAutoReel(params, seed)
	local function policyFor(tension, stamina)
		return function(state)
			return not state.Thrashing
				and state.Tension < tension
				and state.Stamina > params.StaminaMax * stamina
		end
	end
	for _, tension in { 0.75, 0.6, 0.85, 0.5, 0.92, 0.4, 0.3 } do
		for _, stamina in { 0.12, 0.3, 0.5, 0.05 } do
			local policy = policyFor(tension, stamina)
			local state = ReelSim.new(params, seed)
			local guard = 0
			while not state.Result and guard < 20000 do
				guard += 1
				ReelSim.step(state, policy(state))
			end
			if state.Result == "Caught" then
				return policy
			end
		end
	end
	return policyFor(0.75, 0.12)
end

function FishingController:SetAutoReel(enabled)
	autoReel = enabled == true
end

local function startReel(payload)
	reel = {
		SessionId = payload.SessionId,
		Sim = ReelSim.new(payload.Params, payload.Seed),
		Toggles = {},
		LastHolding = false,
		Accumulator = 0,
		Policy = if autoReel then planAutoReel(payload.Params, payload.Seed) else nil,
	}
	FishingController.Phase = "Reeling"
	CharacterFX.setReeling(true)
	local rarity = Rarities[payload.Tier]
	panel.Title.Text = Locale.T("Fishing.ReelTitle", Locale.N(rarity))
	panel.Title.TextColor3 = rarity.Color
	hud():SetFishingBarVisible(false)
	Motion.fade(panel.Frame, true)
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
	-- Tắt đồng hồ "đang chuẩn bị" với mọi sự kiện trừ GroundBait (tự câu vẫn đang chạy tiếp).
	-- "AutoStopped" { Reason = Busy | NoCharacter | CastProblem | Interrupted }: server dừng tự câu giữa chừng.
	-- Dự phòng: HudController:SetBusy tự tắt sau 8 giây.
	if eventName ~= "GroundBait" then
		hud():SetBusy(false)
	end
	if eventName == "NeedGroundBait" or eventName == "NeedBait" then
		if ctx.HelpController then
			ctx.HelpController:Show(if eventName == "NeedBait" then "Bait" else "GroundBait")
		end
	elseif eventName == "Casted" then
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
			hud():SetFishingBarVisible(true)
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
			mouseDown = { Position = Vector2.new(input.Position.X, input.Position.Y), Time = os.clock() }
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
	UserInputService.InputEnded:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdSources.Mouse = false
			-- Bấm (không kéo) chuột trái vào mặt nước = câu
			local down = mouseDown
			mouseDown = nil
			local position = Vector2.new(input.Position.X, input.Position.Y)
			if
				down
				and not processed
				and os.clock() - down.Time <= CLICK_MAX_TIME
				and (position - down.Position).Magnitude <= CLICK_MOVE_TOLERANCE
			then
				self:TapWater(position)
			end
		elseif input.KeyCode == Enum.KeyCode.E then
			holdSources.Key = false
		end
	end)

	-- Điện thoại: chạm (không vuốt) vào mặt nước = câu
	UserInputService.TouchTapInWorld:Connect(function(position, processedByUI)
		if not processedByUI then
			self:TapWater(position)
		end
	end)

	RunService.RenderStepped:Connect(stepReel)

	-- Chết / hồi sinh: đặt lại trạng thái
	Players.LocalPlayer.CharacterAdded:Connect(function()
		holdSources.Key, holdSources.Mouse, holdSources.Button = false, false, false
	end)
end

return FishingController
