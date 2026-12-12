-- CombatController: trạng thái giao tranh với cá.
--   * Cá ở DƯỚI NƯỚC, gồng đòn (quả cầu sáng ở mặt nước + ô đỏ dưới chân) rồi bắn đòn lên làn của bạn.
--   * Nút ◀ / ▶ (hoặc A / D, phím mũi tên): né sang làn trái / phải.
--   * Bảng kỹ năng 1-6: kỹ năng 1 "Quất Cần" là đòn mặc định dùng cần câu đánh cá.
--     Kỹ năng yếu đánh ngay; kỹ năng mạnh chuyển sang CUTSCENE, cá mất máu sau cutscene.
--   * Cá hiếm (từ Sử Thi) có cutscene xuất hiện riêng.
--   * H: uống bình máu.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishAttackData = require(Shared.FishAttackData)
local FishData = require(Shared.FishData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local SkillData = require(Shared.SkillData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)
local Icons = require(UI.Icons)
local CombatFX = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("CombatFX"))
local CharacterFX = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("CharacterFX"))

local CombatController = {}

local ctx
local player = Players.LocalPlayer
local fight = nil
local ui = {}
local skillButtons = {} -- [skillId] = { Button, Overlay, Timer, Lock }
local cooldownEnds = {} -- [skillId] = { End, Duration }
local potionCooldownEnd = 0
local lastLaneChange = 0
local statusToken = 0

-- Biểu tượng nút kỹ năng theo loại
local SKILL_ICONS = { Damage = "Sword", Stun = "Skill", Heal = "Heart", Buff = "STR" }

local KEY_TO_SKILL = {}
for _, skill in SkillData.List do
	KEY_TO_SKILL[Enum.KeyCode[skill.Key]] = skill.Id
end

local function hud()
	return ctx.HudController
end

local function cutscene()
	return ctx.CutsceneController
end

local function getRoot()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return root, character
	end
	return nil
end

local function tempStatus(text, color, duration)
	statusToken += 1
	local token = statusToken
	hud():SetStatus(text, color)
	task.delay(duration or 1.2, function()
		if statusToken == token then
			hud():ClearStatus()
		end
	end)
end

-- ===== Làn né =====
local function computeAnchor(root, character, fishPosition, spacing)
	local origin = root.Position
	local look = Vector3.new(fishPosition.X - origin.X, 0, fishPosition.Z - origin.Z)
	if look.Magnitude < 0.1 then
		look = root.CFrame.LookVector
	end
	local base = CFrame.lookAt(origin, origin + look.Unit)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true
	local function ground(position)
		return workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), params)
	end
	-- Dịch tâm sang ngang để cả 3 làn đều có chỗ đứng (ví dụ khi đứng sát mép cầu cảng)
	for _, shift in { 0, -2, 2, -4, 4, -6, 6, -8, 8 } do
		local center = base * CFrame.new(shift, 0, 0)
		local allGround = true
		for lane = -1, 1 do
			if not ground((center * CFrame.new(lane * spacing, 0, 0)).Position) then
				allGround = false
				break
			end
		end
		if allGround then
			local hit = ground(center.Position)
			return center, hit and hit.Position.Y or origin.Y - 3
		end
	end
	local hit = ground(origin)
	return base, hit and hit.Position.Y or origin.Y - 3
end

local function lanePosition(lane)
	return fight.Anchor * CFrame.new(lane * fight.Spacing, 0, 0)
end

local function refreshLaneDots()
	for lane, dot in ui.LaneDots do
		dot.BackgroundColor3 = if fight and fight.Lane == lane then Theme.Accent else Theme.PanelLight
	end
end

local function moveToLane(lane, instant)
	local root = getRoot()
	if not root or not fight then
		return
	end
	local target = lanePosition(lane)
	local position = Vector3.new(target.Position.X, root.Position.Y, target.Position.Z)
	local goal = CFrame.lookAt(position, position + fight.Anchor.LookVector)
	if instant then
		root.CFrame = goal
	else
		TweenService:Create(root, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { CFrame = goal }):Play()
	end
end

function CombatController:Dodge(direction)
	if not fight or cutscene():IsPlaying() then
		return
	end
	local newLane = math.clamp(fight.Lane + direction, -1, 1)
	local now = os.clock()
	if newLane == fight.Lane or now - lastLaneChange < Config.Combat.LaneSwitchCooldown then
		return
	end
	lastLaneChange = now
	fight.Lane = newLane
	Net.fireServer("Dodge", newLane)
	CharacterFX.onDodge(direction)
	moveToLane(newLane)
	refreshLaneDots()
end

-- ===== Cảnh báo & hiệu ứng (hình ảnh nằm trong Visuals/CombatFX) =====
local function laneCFrames()
	local result = {}
	for lane = -1, 1 do
		local cf = lanePosition(lane)
		result[lane] = CFrame.new(cf.Position.X, fight.GroundY, cf.Position.Z) * fight.Anchor.Rotation
	end
	return result
end

local function cancelAttackFx()
	CombatFX.cancelAttack()
end

local function flashScreen()
	ui.Flash.BackgroundTransparency = 0.55
	TweenService:Create(ui.Flash, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
end

local function damageNumber(text, color)
	if fight then
		CombatFX.damageNumber(fight.Surface, text, color)
	end
end

-- ===== Kỹ năng =====
-- Mana dự đoán phía client (server là nguồn chính xác, gửi lại sau mỗi lần dùng kỹ năng)
local function currentMana()
	if not fight then
		return 0
	end
	return math.min(fight.MaxMana, fight.Mana + fight.ManaRegen * (os.clock() - fight.ManaTime))
end

local function setMana(value)
	if fight then
		fight.Mana = value
		fight.ManaTime = os.clock()
	end
end

function CombatController:UseSkill(skillId)
	if not fight then
		return
	end
	local skill = SkillData.ById[skillId]
	local data = ctx.StateController:Data()
	if not skill or not data then
		return
	end
	if data.Level < skill.UnlockLevel then
		hud():Toast(Locale.T("Combat.SkillLocked", Locale.N(skill), skill.UnlockLevel), "Error")
		return
	end
	if cutscene():IsPlaying() or os.clock() < fight.BusyUntil then
		return -- đang chiếu cutscene
	end
	local cooldown = cooldownEnds[skillId]
	if cooldown and os.clock() < cooldown.End then
		return
	end
	if currentMana() + 0.01 < (skill.ManaCost or 0) then
		tempStatus(Locale.T("Combat.NoManaHint", skill.ManaCost), Theme.Warn)
		return
	end
	Net.fireServer("UseSkill", skillId)
end

-- Chế độ quay tự động (Controllers/AutoDirector): kỹ năng dùng được ngay không (không hiện thông báo)
function CombatController:CanUseSkill(skillId)
	local skill = SkillData.ById[skillId]
	local data = ctx.StateController:Data()
	if not fight or not skill or not data or data.Level < skill.UnlockLevel then
		return false
	end
	if cutscene():IsPlaying() or os.clock() < fight.BusyUntil then
		return false
	end
	local cooldown = cooldownEnds[skillId]
	if cooldown and os.clock() < cooldown.End then
		return false
	end
	return currentMana() + 0.01 >= (skill.ManaCost or 0)
end

-- Chế độ quay tự động: làn đang đứng + đòn sắp tới (Lanes = các làn bị đánh, Unavoidable)
function CombatController:AutoInfo()
	if not fight then
		return nil
	end
	return { Lane = fight.Lane, Pending = fight.PendingAttack }
end

function CombatController:UsePotion()
	if os.clock() < potionCooldownEnd then
		return
	end
	Net.fireServer("UsePotion")
end

local function refreshSkillBar()
	local data = ctx.StateController:Data()
	local level = data and data.Level or 1
	local now = os.clock()
	local mana = currentMana()
	if fight then
		ui.Mana:Set(
			mana / math.max(1, fight.MaxMana),
			Locale.T("Combat.ManaBar", math.floor(mana), fight.MaxMana)
		)
	end
	for skillId, entry in skillButtons do
		local skill = SkillData.ById[skillId]
		local locked = level < skill.UnlockLevel
		entry.Lock.Visible = locked
		local form, formIndex = SkillData.formFor(skill, data and data.SkillLevels[skillId] or 1)
		entry.Form.Text = if form then Locale.N(form) else Locale.N(skill)
		entry.Stars.Text = string.rep("★", formIndex)
		local cost = skill.ManaCost or 0
		entry.Cost.TextColor3 = if mana + 0.01 < cost then Theme.Bad else Color3.fromRGB(120, 190, 255)
		local cooldown = cooldownEnds[skillId]
		local remaining = cooldown and cooldown.End - now or 0
		if remaining > 0 and not locked then
			entry.Overlay.Visible = true
			entry.Overlay.Size = UDim2.fromScale(1, math.clamp(remaining / cooldown.Duration, 0, 1))
			entry.Timer.Text = string.format(if remaining < 10 then "%.1f" else "%d", remaining)
		else
			entry.Overlay.Visible = false
			entry.Timer.Text = ""
		end
	end
	local potionRemaining = potionCooldownEnd - now
	ui.Potion.Text = if potionRemaining > 0
		then Locale.T("Combat.PotionCooldown", potionRemaining)
		else Locale.T("Combat.PotionButton")
end

-- ===== Giao diện =====
local function buildUI(root)
	-- Điện thoại ngang: đẩy nút né / bỏ chạy / bình máu lên khỏi cần điều khiển và nút nhảy của Roblox
	local lift = if UIKit.Compact then 150 else 0
	ui.Flash = UIKit.create("Frame", {
		Name = "DamageFlash",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(255, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = root,
	})

	ui.Container = UIKit.create("Frame", {
		Name = "Combat",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = root,
	})

	-- Thanh máu cá (giữa trên)
	local top = UIKit.panel({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 60),
		Size = UDim2.fromOffset(440, 74),
		Parent = ui.Container,
	})
	ui.FishName = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = top,
	})
	ui.FishHP = UIKit.bar({
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.new(1, -28, 0, 22),
		Color = Theme.HP,
		TextSize = 14,
		Parent = top,
	})

	-- Bảng kỹ năng (giữa dưới)
	local bar = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(6 * 92, 92),
		Parent = ui.Container,
	})
	UIKit.list(bar, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	for index, skill in SkillData.List do
		local button = UIKit.button({
			Text = "",
			Size = UDim2.fromOffset(84, 84),
			LayoutOrder = index,
			BackgroundColor3 = if skill.Default then Color3.fromRGB(150, 100, 40) else Theme.Button,
			ClipsDescendants = true,
			Parent = bar,
		}, function()
			CombatController:UseSkill(skill.Id)
		end)
		UIKit.stroke(button, Theme.Accent, 1.5, 0.4)
		UIKit.label({
			Text = tostring(index),
			Font = Theme.FontBold,
			TextSize = 14,
			TextColor3 = Theme.Accent,
			Position = UDim2.fromOffset(6, 4),
			Size = UDim2.fromOffset(20, 16),
			Parent = button,
		})
		-- Tên thức hiện tại (theo cấp kỹ năng): SkillData.formFor
		local formLabel = UIKit.label({
			Text = Locale.N(skill),
			Font = Theme.FontBlack,
			TextSize = 13,
			TextScaled = true,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			Size = UDim2.new(1, -8, 0, 30),
			ZIndex = 2,
			Parent = button,
		})
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 14, Parent = formLabel })
		UIKit.textStroke(formLabel, 1.5)
		local formStars = UIKit.label({
			Text = "",
			Font = Theme.FontBlack,
			TextSize = 13,
			TextColor3 = Theme.Accent,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 4),
			Size = UDim2.fromOffset(40, 14),
			ZIndex = 2,
			Parent = button,
		})
		Icons.make(SKILL_ICONS[skill.Kind] or "Skill", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.4),
			Size = UDim2.fromOffset(40, 40),
			Parent = button,
		})
		local overlay = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 3,
			Parent = button,
		})
		local timer = UIKit.label({
			Text = "",
			Font = Theme.FontBold,
			TextSize = 22,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 4,
			TextStrokeTransparency = 0.3,
			Parent = button,
		})
		local lock = UIKit.label({
			TextKey = "Combat.SkillLock",
			TextArgs = { skill.UnlockLevel },
			Font = Theme.FontBold,
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundTransparency = 0.25,
			BackgroundColor3 = Color3.fromRGB(20, 20, 25),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 5,
			Visible = false,
			Parent = button,
		})
		local costLabel = UIKit.label({
			Text = if (skill.ManaCost or 0) > 0 then "💧" .. skill.ManaCost else "",
			Font = Theme.FontBold,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -5, 0, 4),
			Size = UDim2.fromOffset(40, 14),
			ZIndex = 2,
			Parent = button,
		})
		skillButtons[skill.Id] = {
			Button = button,
			Overlay = overlay,
			Timer = timer,
			Lock = lock,
			Cost = costLabel,
			Form = formLabel,
			Stars = formStars,
		}
	end

	-- Chỉ báo làn
	ui.Mana = UIKit.bar({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -106),
		Size = UDim2.fromOffset(420, 16),
		Color = Color3.fromRGB(70, 130, 255),
		TextSize = 12,
		Parent = ui.Container,
	})
	local lanes = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -130),
		Size = UDim2.fromOffset(120, 16),
		Parent = ui.Container,
	})
	UIKit.list(lanes, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
	ui.LaneDots = {}
	for lane = -1, 1 do
		local dot = UIKit.create("Frame", {
			Size = UDim2.fromOffset(28, 12),
			BackgroundColor3 = Theme.PanelLight,
			BorderSizePixel = 0,
			LayoutOrder = lane + 2,
			Parent = lanes,
		})
		UIKit.corner(dot, 6)
		ui.LaneDots[lane] = dot
	end

	-- Nút né trái / phải
	UIKit.button({
		TextKey = "Combat.DodgeLeft",
		TextSize = 18,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -24 - lift),
		Size = UDim2.fromOffset(130, 100),
		BackgroundColor3 = Color3.fromRGB(60, 120, 170),
		Parent = ui.Container,
	}, function()
		CombatController:Dodge(-1)
	end)
	UIKit.button({
		TextKey = "Combat.DodgeRight",
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24 - lift),
		Size = UDim2.fromOffset(130, 100),
		BackgroundColor3 = Color3.fromRGB(60, 120, 170),
		Parent = ui.Container,
	}, function()
		CombatController:Dodge(1)
	end)

	-- Bình máu & bỏ chạy
	ui.Potion = UIKit.button({
		TextKey = "Combat.PotionButton",
		TextSize = 15,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -136 - lift),
		Size = UDim2.fromOffset(150, 40),
		BackgroundColor3 = Color3.fromRGB(170, 60, 80),
		Parent = ui.Container,
	}, function()
		CombatController:UsePotion()
	end)
	UIKit.button({
		TextKey = "Combat.Flee",
		TextSize = 15,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -136 - lift),
		Size = UDim2.fromOffset(130, 40),
		BackgroundColor3 = Theme.ButtonDisabled,
		Parent = ui.Container,
	}, function()
		Net.fireServer("FleeFight")
	end)
end

-- ===== Sự kiện từ server =====
local function cutsceneInfo(extra)
	local info = {
		Surface = fight.Surface,
		Color = Rarities[fight.Tier].Color,
		FishName = fight.Species and Locale.N(fight.Species) or fight.FishName,
		Level = fight.Level,
		RarityName = Locale.N(Rarities[fight.Tier]),
		Tier = fight.Tier,
		LeapHeight = fight.LeapHeight,
	}
	for key, value in extra do
		info[key] = value
	end
	return info
end

local function onStart(payload)
	local root, character = getRoot()
	if not root then
		return
	end
	local anchor, groundY = computeAnchor(root, character, payload.FishPosition, payload.LaneSpacing)
	fight = {
		FishName = payload.FishName,
		Species = FishData.ById[payload.SpeciesId],
		Tier = payload.Tier,
		Level = payload.Level,
		MaxHP = payload.MaxHP,
		FishPosition = payload.FishPosition,
		Surface = Vector3.new(payload.FishPosition.X, payload.WaterY, payload.FishPosition.Z),
		LeapHeight = payload.LeapHeight or 8,
		Spacing = payload.LaneSpacing,
		Anchor = anchor,
		GroundY = groundY,
		Lane = 0,
		AttackToken = 0,
		BusyUntil = 0,
		Mana = payload.Mana or 0,
		MaxMana = payload.MaxMana or 0,
		ManaRegen = payload.ManaRegen or 0,
		ManaTime = os.clock(),
	}
	local rarity = Rarities[payload.Tier]
	ui.FishName.Text = Locale.T(
		"Combat.FishHeader",
		fight.Species and Locale.N(fight.Species) or payload.FishName,
		Locale.N(rarity),
		payload.Level
	)
	ui.FishName.TextColor3 = rarity.Color
	-- Boss Thế Giới: máu chung có thể đã bị người khác đánh bớt
	local startHP = payload.HP or payload.MaxHP
	ui.FishHP:Set(
		startHP / math.max(1, payload.MaxHP),
		Locale.T("Combat.HpBar", Util.formatNumber(startHP), Util.formatNumber(payload.MaxHP))
	)
	ui.Container.Visible = true
	hud():SetFishingBarVisible(false)
	CharacterFX.setFighting(true)
	moveToLane(0, true)
	refreshLaneDots()

	local intro = payload.Intro or 0
	if intro > 0 then
		-- Cá hiếm: cutscene xuất hiện riêng
		fight.BusyUntil = os.clock() + intro
		cutscene():Play("FishIntro", cutsceneInfo({ Duration = intro }))
		task.delay(intro + 0.1, function()
			if fight and fight.FishName == payload.FishName then
				hud():Flash(Locale.T("Combat.FightFlash"), Theme.Warn)
				tempStatus(Locale.T("Combat.FightHintIntro"), Theme.Text, 2.5)
			end
		end)
	else
		CombatFX.splash(fight.Surface, rarity.Color, 12)
		hud():Flash(Locale.T("Combat.FightFlash"), Theme.Warn)
		tempStatus(Locale.T("Combat.FightHint"), Theme.Text, 3)
	end
end

local function onEnd(payload)
	cutscene():Stop()
	cancelAttackFx()
	local species = (fight and fight.Species) or FishData.ById[payload.SpeciesId]
	local fishName = species and Locale.N(species) or payload.FishName
	fight = nil
	CharacterFX.setFighting(false)
	CharacterFX.onFightEnded(payload.Result)
	ui.Container.Visible = false
	hud():SetFishingBarVisible(true)
	statusToken += 1
	local result = payload.Result
	if result == "Victory" then
		hud():Flash(Locale.T("Combat.VictoryFlash"), Theme.Good)
		hud():Toast(Locale.T("Combat.VictoryToast", fishName, Util.formatNumber(payload.XP or 0)), "Success")
	elseif result == "Defeat" then
		hud():Flash(Locale.T("Combat.DefeatFlash"), Theme.Bad)
		hud():Toast(Locale.T("Combat.DefeatToast", fishName), "Error")
	elseif result == "Fled" then
		hud():Toast(Locale.T("Combat.FledToast", fishName), "Info")
	elseif result ~= "BossOver" then -- boss bị hạ / bỏ đi: WorldBossController tự thông báo
		hud():Toast(Locale.T("Combat.EscapedToast", fishName), "Info")
	end
	ctx.FishingController:OnFightEnded()
end

local function onSkill(payload)
	local skill = SkillData.ById[payload.SkillId]
	cooldownEnds[payload.SkillId] = { End = os.clock() + payload.Cooldown, Duration = payload.Cooldown }
	if payload.Mana then
		setMana(payload.Mana)
	end
	if not skill then
		return
	end
	local length = payload.Cutscene or 0
	CharacterFX.onSkill(skill.Id, length > 0, payload.Form)
	if length > 0 then
		-- Kỹ năng mạnh: chuyển sang cutscene ngay, cá mất máu khi cutscene kết thúc
		cancelAttackFx()
		fight.BusyUntil = os.clock() + length
		cutscene():Play(
			skill.Id,
			cutsceneInfo({ Duration = length, BuffDuration = skill.Duration, Form = payload.Form })
		)
	else
		local root = getRoot()
		CombatFX.skill(skill.Id, root and root.Position, fight.Surface, payload.Form)
	end
end

local function onSkillHit(payload)
	if payload.Damage then
		if payload.Crit then
			damageNumber(
				Locale.T("Combat.Crit", Util.formatNumber(payload.Damage)),
				Color3.fromRGB(255, 200, 40)
			)
		else
			damageNumber(Util.formatNumber(payload.Damage), Color3.new(1, 1, 1))
		end
	end
	if payload.Heal then
		tempStatus(Locale.T("Combat.Heal", payload.Heal), Theme.Good)
	elseif payload.Buff then
		tempStatus(Locale.T("Combat.Buff", payload.Buff), Theme.Warn)
	elseif payload.Stun then
		tempStatus(Locale.T("Combat.Stun", payload.Stun), Theme.XP)
	end
	ui.FishHP:Set(
		payload.FishHP / payload.FishMaxHP,
		Locale.T("Combat.HpBar", Util.formatNumber(payload.FishHP), Util.formatNumber(payload.FishMaxHP))
	)
end

local function onCombatEvent(eventName, payload)
	if eventName == "Start" then
		onStart(payload)
	elseif eventName == "End" then
		onEnd(payload)
	elseif eventName == "PotionUsed" then
		potionCooldownEnd = os.clock() + payload.Cooldown
		tempStatus(Locale.T("Combat.PotionUsed"), Theme.Good)
	elseif not fight then
		return
	elseif eventName == "Windup" then
		local attack = FishAttackData.ById[payload.AttackId]
		fight.PendingAttack = {
			Attack = attack,
			Lanes = payload.Lanes,
			LaneCFrames = laneCFrames(),
			LaneWidth = fight.Spacing,
			Surface = fight.Surface,
			Duration = payload.Duration,
			Unavoidable = payload.Unavoidable == true,
		}
		CombatFX.telegraph(fight.PendingAttack)
		statusToken += 1
		local name = attack and string.upper(Locale.N(attack)) or Locale.T("Combat.AttackUnknown")
		if payload.Unavoidable then
			hud():SetStatus(Locale.T("Combat.WindupUnavoidable", name), Color3.fromRGB(200, 120, 255))
		else
			hud():SetStatus(Locale.T("Combat.Windup", name), Theme.Bad)
		end
	elseif eventName == "AttackCancelled" then
		cancelAttackFx()
		if not cutscene():IsPlaying() then
			tempStatus(Locale.T("Combat.AttackCancelled"), Theme.XP)
		end
	elseif eventName == "Impact" then
		CombatFX.impact(fight.PendingAttack, payload.Hit)
		fight.PendingAttack = nil
		if payload.Hit then
			flashScreen()
			CharacterFX.onHit(payload.Damage, payload.Unavoidable == true)
			if payload.Unavoidable then
				tempStatus(Locale.T("Combat.HitUnavoidable", payload.Damage), Color3.fromRGB(200, 120, 255))
			else
				tempStatus(Locale.T("Combat.Hit", payload.Damage), Theme.Bad)
			end
		else
			tempStatus(Locale.T("Combat.Dodged"), Theme.Good)
		end
	elseif eventName == "Skill" then
		onSkill(payload)
	elseif eventName == "NoMana" then
		setMana(payload.Mana)
		tempStatus(Locale.T("Combat.NoMana", payload.Cost), Theme.Warn)
	elseif eventName == "FishHP" then
		-- Boss Thế Giới: người khác đánh làm máu chung thay đổi
		if fight then
			ui.FishHP:Set(
				payload.FishHP / math.max(1, payload.FishMaxHP),
				Locale.T(
					"Combat.HpBar",
					Util.formatNumber(payload.FishHP),
					Util.formatNumber(payload.FishMaxHP)
				)
			)
		end
	elseif eventName == "SkillHit" then
		onSkillHit(payload)
	end
end

function CombatController:IsFighting()
	return fight ~= nil
end

function CombatController:Init(context)
	ctx = context
	CombatFX.init(context)
	buildUI(ctx.Gui)
	Net.onClientEvent("Combat", onCombatEvent)
end

function CombatController:Start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.H then
			self:UsePotion()
			return
		end
		if not fight then
			return
		end
		if key == Enum.KeyCode.A or key == Enum.KeyCode.Left then
			self:Dodge(-1)
		elseif key == Enum.KeyCode.D or key == Enum.KeyCode.Right then
			self:Dodge(1)
		elseif KEY_TO_SKILL[key] then
			self:UseSkill(KEY_TO_SKILL[key])
		end
	end)

	RunService.RenderStepped:Connect(function()
		if fight then
			refreshSkillBar()
		end
	end)
end

return CombatController
