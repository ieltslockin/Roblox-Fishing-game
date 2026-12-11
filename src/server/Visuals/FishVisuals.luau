-- FishVisuals (HÌNH ẢNH — phần của phiên đồ họa): mô hình cá khi giao tranh, gợn sóng, thanh máu nổi, chuyển động.
-- CombatService chỉ gọi các hàm dưới đây; muốn thay bằng mesh/model thật thì sửa trong file này,
-- giữ nguyên chữ ký hàm:
--   buildFishModel(species, tier, level, cframe, barHeight) -> model, healthFill (Frame có Size theo % máu)
--   buildRipple(position, size, color) -> Part
--   animateFish(fight, now)          (fight.Model, fight.BaseCFrame, fight.Phase, fight.IntroStart, fight.IntroDuration,
--                                      fight.LeapHeight, fight.ShotStart, fight.Depth, fight.StunUntil, fight.Pending)
--   updateHealthBar(fight)           (fight.HealthFill, fight.HP, fight.MaxHP)
--   despawnFish(fight, defeated)     (fight.Model, fight.Ripple)
--
-- Mô hình cá dựng thủ tục trong FishBuilder (theo các trường hình ảnh của FishData). Model có attribute
-- CombatFish = true, SpeciesId, Tier và Attachment "MouthAttachment" trong Part "Head".
--
-- HỢP ĐỒNG THỜI GIAN cutscene xuất hiện (cá hiếm, CutsceneController "FishIntro" dựa vào mốc này),
-- t = (now - IntroStart) / IntroDuration:
--   0 -> 0.2     quẫy sát mặt nước (sủi bọt, vệt sóng)
--   0.2          phá mặt nước (bắn nước)
--   0.2 -> 0.62  nhảy vọt theo parabol, đỉnh ở t = 0.41, cao LeapHeight so với vị trí gốc
--   0.62         rơi lại xuống nước, đầu cắm xuống (bắn nước)
--   0.62 -> 1    lặn về vị trí gốc

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Locale = require(Shared.Locale)
local Rarities = require(Shared.Rarities)

local FishBuilder = require(script.Parent:WaitForChild("FishBuilder"))

local FishVisuals = {}

local INTRO_BREACH = 0.2
local INTRO_APEX = 0.41
local INTRO_REENTRY = 0.62
local SHOT_TIME = 0.5

local rigs = setmetatable({}, { __mode = "k" }) -- [model] = rig (FishBuilder)
local ripples = setmetatable({}, { __mode = "k" }) -- [ripple Part] = { Splash, Foam, Size }

local TAU = math.pi * 2

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- ===== Thanh máu nổi =====
local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

local function buildHealthGui(adornee, species, tier, level, barHeight)
	local rarity = Rarities[tier] or Rarities[1]
	local gui = Instance.new("BillboardGui")
	gui.Name = "HealthGui"
	gui.Size = UDim2.fromOffset(230, 64)
	gui.StudsOffsetWorldSpace = Vector3.new(0, barHeight, 0)
	gui.MaxDistance = 160
	gui.LightInfluence = 0
	gui.Adornee = adornee

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = if tier >= 5 then Color3.new(1, 1, 1) else Color3.fromRGB(12, 20, 34)
	panel.BackgroundTransparency = 0.2
	panel.BorderSizePixel = 0
	panel.Parent = gui
	corner(panel, 10)
	local stroke = Instance.new("UIStroke")
	stroke.Color = rarity.Color
	stroke.Thickness = if tier >= 5 then 2.5 else 1.5
	stroke.Transparency = 0.1
	stroke.Parent = panel
	if tier >= 5 then
		local glow = Instance.new("UIGradient")
		glow.Color =
			ColorSequence.new(Color3.fromRGB(12, 20, 34), rarity.Color:Lerp(Color3.fromRGB(12, 20, 34), 0.7))
		glow.Rotation = 90
		glow.Parent = panel
	end

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "FishName"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Position = UDim2.fromOffset(8, 4)
	nameLabel.Size = UDim2.new(1, -16, 0, 22)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = Color3.fromRGB(245, 245, 250)
	nameLabel.TextStrokeTransparency = 0.4
	nameLabel.Text = string.format("%s  Lv.%d", species.Name, level)
	-- Song ngữ: client tự dịch theo khóa World.Fish_<Id> (nếu đã có trong shared/Lang/World.luau)
	local nameKey = "World.Fish_" .. species.Id
	if Locale.has(nameKey) then
		nameLabel:SetAttribute("LocKey", nameKey)
		nameLabel:SetAttribute("LocArg1", level)
	end
	nameLabel.Parent = panel

	local rarityLabel = Instance.new("TextLabel")
	rarityLabel.Name = "Rarity"
	rarityLabel.BackgroundTransparency = 1
	rarityLabel.Position = UDim2.fromOffset(8, 26)
	rarityLabel.Size = UDim2.new(1, -16, 0, 14)
	rarityLabel.Font = Enum.Font.GothamBold
	rarityLabel.TextScaled = true
	rarityLabel.TextColor3 = rarity.Color
	rarityLabel.TextStrokeTransparency = 0.5
	local stars = string.rep("★", math.min(tier, 5))
	rarityLabel.Text = stars .. "  " .. rarity.Name
	local rarityKey = "World.Rarity_" .. tier
	if Locale.has(rarityKey) then
		rarityLabel:SetAttribute("LocKey", rarityKey)
		rarityLabel:SetAttribute("LocArg1", stars)
	end
	rarityLabel.Parent = panel

	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Position = UDim2.fromOffset(8, 44)
	back.Size = UDim2.new(1, -16, 0, 12)
	back.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	back.BorderSizePixel = 0
	back.ClipsDescendants = true
	back.Parent = panel
	corner(back, 6)

	local lag = Instance.new("Frame")
	lag.Name = "Lag"
	lag.Size = UDim2.fromScale(1, 1)
	lag.BackgroundColor3 = Color3.fromRGB(255, 235, 200)
	lag.BorderSizePixel = 0
	lag.Parent = back
	corner(lag, 6)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = back
	corner(fill, 6)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromRGB(255, 90, 80), Color3.fromRGB(200, 30, 50))
	gradient.Rotation = 90
	gradient.Parent = fill

	gui.Parent = adornee
	return fill
end

-- ===== Mô hình =====
function FishVisuals.buildFishModel(species, tier, level, cframe, barHeight)
	local model, rig = FishBuilder.build(species, tier, cframe)
	rig.Tau = math.random() * TAU
	rigs[model] = rig
	local fill = buildHealthGui(rig.Body, species, tier, level, barHeight)
	rig.HealthGui = rig.Body:FindFirstChild("HealthGui")
	model.Parent = workspace
	return model, fill
end

-- Boss thế giới (WorldBossService): mô hình cá thường phóng to + thanh máu lớn, nhìn thấy từ xa
function FishVisuals.buildBossModel(species, tier, level, cframe, barHeight)
	local model, fill = FishVisuals.buildFishModel(species, tier, level, cframe, barHeight)
	local gui = fill:FindFirstAncestorOfClass("BillboardGui")
	if gui then
		gui.Size = UDim2.fromOffset(420, 96)
		gui.MaxDistance = 1500
		gui.AlwaysOnTop = true
	end
	model.Name = "WorldBoss"
	return model, fill
end

function FishVisuals.updateHealthBar(fight)
	local fill = fight.HealthFill
	if not fill or not fill.Parent then
		return
	end
	local ratio = math.clamp(fight.HP / math.max(fight.MaxHP, 1), 0, 1)
	TweenService
		:Create(fill, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(ratio, 1) })
		:Play()
	local lag = fill.Parent:FindFirstChild("Lag")
	if lag then
		TweenService
			:Create(lag, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.3), {
				Size = UDim2.fromScale(ratio, 1),
			})
			:Play()
	end
end

-- ===== Gợn sóng trên mặt nước chỉ chỗ cá đang ẩn =====
local function ringSegments(parent, position, radius, color, transparency)
	local count = 12
	local segment = TAU * radius / count * 1.08
	for i = 0, count - 1 do
		local a = i / count * TAU
		local p = position + Vector3.new(math.cos(a) * radius, 0.04, math.sin(a) * radius)
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		local part = Instance.new("Part")
		part.Name = "Ring"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Size = Vector3.new(0.22, 0.08, segment)
		part.CFrame = CFrame.lookAt(p, p + tangent)
		part.Color = color
		part.Material = Enum.Material.Neon
		part.Transparency = transparency
		part.Parent = parent
	end
end

function FishVisuals.buildRipple(position, size, color)
	local ripple = Instance.new("Part")
	ripple.Name = "FishRipple"
	ripple.Shape = Enum.PartType.Cylinder
	ripple.Size = Vector3.new(0.12, size, size)
	ripple.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ripple.Color = color
	ripple.Material = Enum.Material.Neon
	ripple.Transparency = 0.86
	ripple.Anchored = true
	ripple.CanCollide = false
	ripple.CanQuery = false
	ripple.CanTouch = false
	ripple.CastShadow = false

	local ringColor = color:Lerp(Color3.new(1, 1, 1), 0.45)
	ringSegments(ripple, position, size * 0.32, ringColor, 0.5)
	ringSegments(ripple, position, size * 0.5, ringColor, 0.72)

	-- Attachment hướng lên trời (đĩa Cylinder đã xoay 90 độ)
	local attachment = Instance.new("Attachment")
	attachment.Name = "SurfaceAttachment"
	attachment.CFrame = CFrame.Angles(0, 0, math.rad(-90))
	attachment.Parent = ripple

	-- Vòng bọt loang phẳng trên mặt nước
	local foam = Instance.new("ParticleEmitter")
	foam.Name = "Foam"
	foam.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	foam.EmissionDirection = Enum.NormalId.Top
	foam.Speed = NumberRange.new(0.2, 0.4)
	foam.SpreadAngle = Vector2.new(0, 0)
	foam.Lifetime = NumberRange.new(1.6, 2.2)
	foam.Rate = 3
	foam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.15),
		NumberSequenceKeypoint.new(1, size * 0.6),
	})
	foam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	foam.Color = ColorSequence.new(ringColor)
	foam.LightEmission = 0.5
	foam.Parent = attachment

	-- Bọt nước bắn lên (chỉ phát khi cá phá mặt nước / rơi xuống / nổi lên)
	local splash = Instance.new("ParticleEmitter")
	splash.Name = "Splash"
	splash.EmissionDirection = Enum.NormalId.Top
	splash.Rate = 0
	splash.Speed = NumberRange.new(10 + size * 0.5, 18 + size * 0.8)
	splash.SpreadAngle = Vector2.new(28, 28)
	splash.Acceleration = Vector3.new(0, -45, 0)
	splash.Lifetime = NumberRange.new(0.7, 1.15)
	splash.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5 + size * 0.03),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	splash.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	splash.Color = ColorSequence.new(Color3.fromRGB(235, 248, 255), ringColor)
	splash.LightEmission = 0.35
	splash.Drag = 0.5
	splash.Parent = attachment

	ripple.Parent = workspace
	ripples[ripple] = { Splash = splash, Foam = foam, Size = size }
	return ripple
end

local function emitSplash(ripple, amount)
	local info = ripple and ripples[ripple]
	if info and info.Splash.Parent then
		info.Splash:Emit(amount)
	end
end

local function setFoamRate(ripple, rate)
	local info = ripple and ripples[ripple]
	if info and info.Foam.Rate ~= rate then
		info.Foam.Rate = rate
	end
end

-- ===== Chuyển động =====

-- Độ lệch ngang (hoặc dọc với cá voi) của sống lưng tại z, và độ dốc để xoay Part theo đường cong
local function spineAt(rig, z, tau, ampMul, curl)
	local L = rig.L
	local s = math.clamp((z - rig.Front) / L, 0, 1)
	local mode = rig.Mode
	local w, dw
	if mode == "Serpent" then
		w, dw = 0.35 + 0.65 * s, 0.65
	elseif mode == "Ray" then
		local r = math.max(0, (s - 0.55) / 0.45)
		w, dw = r * r, (if r > 0 then 2 * r / 0.45 else 0)
	elseif mode == "Squid" then
		w, dw = 0.18, 0
	elseif mode == "Stiff" then
		w, dw = 0.04 + 0.6 * s ^ 4, 2.4 * s ^ 3
	else
		w, dw = 0.12 + 0.88 * s * s, 1.76 * s
	end
	local k2 = rig.K * TAU
	local theta = tau - k2 * s
	local A = rig.Amp * L * ampMul
	local sinT, cosT = math.sin(theta), math.cos(theta)
	local d = A * w * sinT + curl * L * 0.16 * s * s
	local slope = (A * (dw * sinT - w * k2 * cosT) + curl * L * 0.32 * s) / L
	return d, slope
end

-- Đặt toàn bộ Part của cá theo root + trạng thái bơi
local function poseFish(rig, root, now, tau, ampMul, curl, mouth, finMul)
	local records = rig.Records
	local cfs = rig.CFrames or table.create(#records)
	rig.CFrames = cfs
	local vertical = rig.Mode == "Vertical"
	for index, rec in records do
		local localCF
		if rec.Orbit then
			local orbit = rec.Orbit
			local a = now * orbit.Speed + orbit.Phase
			local pos = CFrame.Angles(0, 0, orbit.Tilt)
				* Vector3.new(
					math.cos(a) * orbit.Radius,
					math.sin(a) * orbit.Radius,
					math.sin(a * 0.5) * orbit.Span
				)
			local tangent = CFrame.Angles(0, 0, orbit.Tilt) * Vector3.new(-math.sin(a), math.cos(a), 0)
			localCF = CFrame.lookAt(pos, pos + tangent)
		else
			if rec.Hinge then
				local angle
				if rec.Drive == "Jaw" then
					angle = -rec.Amp * mouth
				elseif rec.Drive == "Flicker" then
					angle = rec.Amp * math.sin(now * rec.Freq + rec.Phase)
				else
					angle = rec.Amp * finMul * math.sin(tau * rec.Freq + rec.Phase)
				end
				localCF = rec.Hinge * CFrame.fromAxisAngle(rec.Axis, angle) * rec.FromHinge
			else
				localCF = rec.Rest
			end
			if rec.Bend ~= 0 then
				local d, slope = spineAt(rig, rec.Z, tau, ampMul * rec.Bend, curl)
				local z = rec.Z
				if vertical then
					localCF = CFrame.new(0, d, z)
						* CFrame.Angles(-math.atan(slope), 0, 0)
						* CFrame.new(0, 0, -z)
						* localCF
				else
					localCF = CFrame.new(d, 0, z)
						* CFrame.Angles(0, math.atan(slope), 0)
						* CFrame.new(0, 0, -z)
						* localCF
				end
			end
		end
		cfs[index] = root * localCF
	end
	workspace:BulkMoveTo(rig.Parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	rig.LastRoot = root
end

local function poseStars(rig, root, now, visible)
	if visible and not rig.Stars then
		rig.Stars = FishBuilder.makeStars(rig)
	elseif not visible and rig.Stars then
		for _, star in rig.Stars do
			star:Destroy()
		end
		rig.Stars = nil
	end
	if not rig.Stars then
		return
	end
	local center = (root * CFrame.new(rig.HeadTop)).Position
	center = Vector3.new(center.X, math.max(center.Y, root.Position.Y + rig.HeadTop.Y), center.Z)
	local radius = math.max(1, rig.L * 0.1)
	local cfs = {}
	for i, _ in rig.Stars do
		local a = now * 3.2 + (i - 1) / #rig.Stars * TAU
		local p = center + Vector3.new(math.cos(a) * radius, math.sin(a * 2) * 0.25, math.sin(a) * radius)
		cfs[i] = CFrame.new(p) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, math.rad(45) + now * 4)
	end
	workspace:BulkMoveTo(rig.Stars, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

local function setCharge(rig, amount, color)
	local charge = rig.Charge
	if not charge then
		return
	end
	local transparency = 1 - 0.85 * amount
	if math.abs(charge.Transparency - transparency) > 0.02 then
		charge.Transparency = transparency
	end
	if color and charge.Color ~= color then
		charge.Color = color
		rig.ChargeLight.Color = color
	end
	local brightness = amount * 4
	if math.abs(rig.ChargeLight.Brightness - brightness) > 0.05 then
		rig.ChargeLight.Brightness = brightness
	end
end

-- Vị trí cá theo thời gian (bơi dưới nước, nhảy vọt trong cutscene xuất hiện, gồng đòn, trồi lên khi bắn, choáng)
function FishVisuals.animateFish(fight, now)
	local model = fight.Model
	local rig = model and rigs[model]
	if not rig then
		if model and model.Parent then
			model:PivotTo(fight.BaseCFrame * CFrame.new(0, math.sin(now * 2 + fight.Phase) * 0.4, 0))
		end
		return
	end
	local dt = math.clamp(now - (rig.LastNow or now), 0, 0.1)
	rig.LastNow = now
	local L = rig.L
	local depth = fight.Depth

	-- Mặc định: bơi lơ lửng dưới nước, nhấp nhô và đảo nhẹ
	local x, y, fwd = 0, math.sin(now * 1.6 + fight.Phase) * 0.35, 0
	local pitch = math.sin(now * 0.9 + fight.Phase) * 0.05
	local yaw = math.sin(now * 0.45 + fight.Phase) * 0.14
	local roll = 0
	local speed, ampMul, curl, mouth, finMul = 1, 1, 0, 0.1 + 0.1 * math.sin(now * 1.3), 1
	local charge, chargeColor = 0, nil
	local stunned = now < fight.StunUntil
	local intro = fight.IntroDuration > 0 and now - fight.IntroStart < fight.IntroDuration

	if intro then
		local t = (now - fight.IntroStart) / fight.IntroDuration
		yaw *= 0.3
		if t < INTRO_BREACH then
			-- Quẫy sát mặt nước
			local u = t / INTRO_BREACH
			y = depth * 0.85 * smooth(u)
			pitch = 0.45 * u
			speed, ampMul, finMul = 3.2, 1.7, 2
			x = math.sin(now * 23) * L * 0.015
			setFoamRate(fight.Ripple, 30)
		elseif t < INTRO_REENTRY then
			-- Nhảy vọt: parabol, đỉnh ở t = INTRO_APEX
			if not rig.IntroBreached then
				rig.IntroBreached = true
				emitSplash(fight.Ripple, 40 + rig.Tier * 6)
				setFoamRate(fight.Ripple, 3)
			end
			local u = (t - INTRO_BREACH) / (INTRO_REENTRY - INTRO_BREACH)
			local apexU = (INTRO_APEX - INTRO_BREACH) / (INTRO_REENTRY - INTRO_BREACH)
			-- parabol qua (0, depth), (apexU, LeapHeight), (1, depth)
			local p = if u < apexU then u / apexU else (1 - u) / (1 - apexU)
			y = depth + (fight.LeapHeight - depth) * (1 - (1 - p) * (1 - p))
			fwd = -math.sin(math.pi * u) * L * 0.3
			pitch = 1.15 * math.cos(math.pi * u)
			if rig.Tier >= 8 then
				roll = TAU * smooth(u)
			else
				roll = math.sin(math.pi * u) * 0.55
			end
			curl = math.sin(TAU * u) * 0.9
			speed, ampMul, finMul = 2, 0.6, 1.6
			mouth = 0.5 + 0.4 * math.sin(math.pi * u)
		else
			-- Rơi xuống nước rồi lặn về chỗ cũ
			if not rig.IntroLanded then
				rig.IntroLanded = true
				emitSplash(fight.Ripple, 55 + rig.Tier * 8)
				setFoamRate(fight.Ripple, 18)
			end
			local u = (t - INTRO_REENTRY) / (1 - INTRO_REENTRY)
			y = depth * (1 - smooth(u))
			pitch = -1.15 * (1 - smooth(u))
			speed, ampMul = 2.2, 1.3
			if u > 0.6 then
				setFoamRate(fight.Ripple, 3)
			end
		end
	elseif fight.ShotStart and now - fight.ShotStart < SHOT_TIME then
		-- Trồi lên phun đòn
		local u = (now - fight.ShotStart) / SHOT_TIME
		local s = math.sin(math.pi * u)
		y += s * depth * 0.7
		pitch = 0.6 * s
		mouth = s
		speed, ampMul = 2, 1.3
	end

	if stunned then
		-- Choáng: lật nghiêng lắc lư, bơi yếu, vòng sao trên đầu
		roll = 1.15 + math.sin(now * 5) * 0.25
		pitch += math.sin(now * 3.1) * 0.08
		speed, ampMul, finMul = 0.35, 0.4, 0.3
		mouth = 0.35
	elseif fight.Pending and not intro then
		-- Gồng đòn: ngóc đầu, rung mạnh dần, miệng tụ sáng theo màu đòn
		local pending = fight.Pending
		if rig.PendingRef ~= pending then
			rig.PendingRef = pending
			rig.PendingStart = now
		end
		local span = math.max(0.05, (pending.ImpactAt or now) - rig.PendingStart)
		local p = math.clamp((now - rig.PendingStart) / span, 0, 1)
		pitch += 0.28 * p
		local shake = L * 0.012 * p
		x += math.sin(now * 41) * shake
		y += math.cos(now * 37) * shake * 0.6
		speed, ampMul = 1.6 + p * 1.6, 1.1 + p * 0.5
		mouth = math.max(mouth, 0.25 + 0.6 * p)
		charge = p
		chargeColor = pending.Attack and pending.Attack.Color
	end
	if not fight.Pending then
		rig.PendingRef = nil
	end

	rig.Tau = (rig.Tau or 0) + dt * rig.Omega * speed
	local root = fight.BaseCFrame
		* CFrame.new(x, y, fwd)
		* CFrame.Angles(0, yaw, 0)
		* CFrame.Angles(pitch, 0, 0)
		* CFrame.Angles(0, 0, roll)
	poseFish(rig, root, now, rig.Tau, ampMul, curl, mouth, finMul)
	poseStars(rig, root, now, stunned and not intro)
	setCharge(rig, charge, chargeColor)
	if rig.Light then
		local target = rig.LightBrightness * (1 + charge * 1.5)
		if math.abs(rig.Light.Brightness - target) > 0.05 then
			rig.Light.Brightness = target
		end
	end
end

-- ===== Kết thúc trận =====
local function fadeOut(rig, alpha)
	for _, rec in rig.Records do
		local part = rec.Part
		local base = rec.BaseTransparency
		local transparency = base + (1 - base) * alpha
		if part.Transparency < transparency then
			part.Transparency = transparency
		end
	end
	if rig.Stars then
		for _, star in rig.Stars do
			star.Transparency = alpha
		end
	end
end

local function stopEffects(rig)
	for _, descendant in rig.Model:GetDescendants() do
		local effect = descendant:IsA("ParticleEmitter")
			or descendant:IsA("Trail")
			or descendant:IsA("PointLight")
			or descendant:IsA("BillboardGui")
		if effect then
			descendant.Enabled = false
		end
	end
end

function FishVisuals.despawnFish(fight, defeated)
	local model = fight.Model
	local ripple = fight.Ripple
	local rig = model and rigs[model]
	if not rig then
		if ripple then
			ripple:Destroy()
		end
		if model then
			model:Destroy()
		end
		return
	end
	setCharge(rig, 0)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BillboardGui") then
			descendant.Enabled = false
		end
	end
	local start = os.clock()
	local startRoot = rig.LastRoot or fight.BaseCFrame
	local depth = fight.Depth or 3
	local L = rig.L
	local duration = if defeated then 2.2 else 1.8
	local splashed = false
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		local t = (os.clock() - start) / duration
		if t >= 1 or not model.Parent then
			connection:Disconnect()
			rigs[model] = nil
			if ripple then
				ripples[ripple] = nil
				ripple:Destroy()
			end
			model:Destroy()
			return
		end
		local now = os.clock()
		local root
		if defeated then
			-- Ngửa bụng, nổi lên mặt nước rồi tan biến
			local flip = smooth(t / 0.35)
			local rise = smooth(t / 0.6)
			root = startRoot * CFrame.new(0, depth * 0.95 * rise, 0) * CFrame.Angles(0, 0, math.pi * flip)
			rig.Tau += dt * rig.Omega * (1 - flip) * 0.6
			poseFish(rig, root, now, rig.Tau, math.max(0, 0.6 - t), 0, 0.5, 0.2)
			if not splashed and t > 0.55 then
				splashed = true
				emitSplash(ripple, 25)
				stopEffects(rig)
			end
			if t > 0.5 then
				fadeOut(rig, (t - 0.5) / 0.5)
			end
		else
			-- Bỏ trốn: quay đầu, quẫy mạnh, lặn xuống sâu
			local turn = smooth(t / 0.35)
			local dash = math.max(0, t - 0.2) / 0.8
			root = startRoot
				* CFrame.Angles(0, math.pi * turn, 0)
				* CFrame.new(0, -dash * L * 0.6, -dash * dash * L * 3)
				* CFrame.Angles(-0.35 * dash, 0, 0)
			rig.Tau += dt * rig.Omega * 3
			poseFish(rig, root, now, rig.Tau, 1.6, 0, 0.1, 2)
			if t > 0.35 then
				fadeOut(rig, (t - 0.35) / 0.65)
			end
			if not splashed then
				splashed = true
				emitSplash(ripple, 15)
				stopEffects(rig)
			end
		end
		poseStars(rig, root, now, false)
	end)
end

return FishVisuals
