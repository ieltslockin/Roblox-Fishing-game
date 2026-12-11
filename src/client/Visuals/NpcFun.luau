-- NpcFun (HÌNH ẢNH — phiên đồ họa): Ông Tám Mỏ Hỗn + con cá trêu người câu hụt.
--   * Ông Tám (model gắn tag NpcFunRules.Tag, server: Services/NpcFunService):
--       - chửi vu vơ khi người chơi này đứng gần (NpcScorn10–16), chửi "câu cá vạn kid" khi ai đó gần ông câu hụt
--         (attribute JeerSerial — mọi người cùng thấy);
--       - BẤM / CHẠM vào ông = đấm (remote NpcHit "Punch"); GIỮ Rules.HoldToKick giây = đá xuống hồ ("Kick").
--         Đứng gần thì hiện gợi ý + thanh giữ; chuột trỏ vào ông thì viền vàng + con trỏ bàn tay;
--       - bị đấm (HitSerial): chữ "BỐP!", sao quay quanh đầu, kêu đau, người đánh vung nắm đấm;
--       - bị đá: bay vòng ra hồ, té nước, ngụp lặn, bơi vào, bò lên cầu tàu, đứng dậy (tính theo KickAt của server);
--       - Bruise (0..1): da tím dần, mắt gấu trúc, cục u trên đầu; tự hồi khi server giảm Bruise.
--     Server không di chuyển model: client PivotTo cục bộ (mượt), xong chuỗi thì trả về đúng chỗ cũ (Home).
--   * NpcFun.fishTaunt(viTriPhao): người chơi này câu hụt -> con cá nhảy khỏi mặt nước, nói "Mẹo gì thế, mẹo mày bé"
--     rồi lặn mất (chỉ người câu thấy).
-- ReduceEffects / ReducedMotion: bỏ lộn vòng, rung lắc; vẫn giữ thoại và màu bầm.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Rules = require(Shared.NpcFunRules)

local FXKit = require(script.Parent:WaitForChild("FXKit"))
local Anim = require(script.Parent:WaitForChild("ProceduralAnim"))
local MovementFX = require(script.Parent:WaitForChild("MovementFX"))

local NpcFun = {}

local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)
local rad = math.rad
local INK = Color3.fromRGB(30, 24, 24)
local PURPLE = Color3.fromRGB(118, 64, 168)
local BRUISE_EYE = Color3.fromRGB(42, 28, 54)
local WATER = Color3.fromRGB(200, 236, 255)
local TAUNT_RANGE = 35
local SCORN_FIRST, SCORN_LAST = 10, 16
local OUCH_LINES = 5

local entries = {} -- [Model] = trạng thái hiển thị của từng Ông Tám

local function localRoot()
	local character = Players.LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

-- ===== Chữ: bong bóng thoại, chữ hoạt hình =====
local function bubble(adornee, text, opts)
	opts = opts or {}
	local old = adornee:FindFirstChild("FunBubble")
	if old then
		old:Destroy()
	end
	local duration = opts.Duration or 3
	local gui = Instance.new("BillboardGui")
	gui.Name = "FunBubble"
	gui.Size = UDim2.fromOffset(opts.Width or 270, 60)
	gui.StudsOffsetWorldSpace = Vector3.new(0, opts.Height or 3.7, 0)
	gui.MaxDistance = 80
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Adornee = adornee
	local color = opts.Color or Color3.fromRGB(255, 255, 255)
	local tail = Instance.new("Frame")
	tail.AnchorPoint = Vector2.new(0.5, 0.5)
	tail.Position = UDim2.new(0.5, 0, 1, -4)
	tail.Size = UDim2.fromOffset(16, 16)
	tail.Rotation = 45
	tail.BackgroundColor3 = color
	tail.BorderSizePixel = 0
	tail.ZIndex = 1
	tail.Parent = gui
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, -8)
	label.BackgroundColor3 = color
	label.TextColor3 = INK
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = text
	label.ZIndex = 2
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Color = INK
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = label
	local padding = Instance.new("UIPadding")
	for _, side in { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } do
		padding[side] = UDim.new(0, 7)
	end
	padding.Parent = label
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 22
	limit.Parent = label
	label.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = gui
	gui.Parent = adornee
	FXKit.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	task.delay(duration - 0.35, function()
		if gui.Parent then
			FXKit.tween(label, 0.3, { BackgroundTransparency = 1, TextTransparency = 1 })
			FXKit.tween(stroke, 0.3, { Transparency = 1 })
			FXKit.tween(tail, 0.3, { BackgroundTransparency = 1 })
		end
	end)
	Debris:AddItem(gui, duration)
	return gui
end

-- Chữ tượng thanh kiểu truyện tranh ("BỐP!") bật ra rồi mờ dần
local function comicText(position, text)
	local anchor =
		FXKit.part({ Name = "ComicText", Size = Vector3.one * 0.2, Position = position, Transparency = 1 })
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(170, 74)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.Adornee = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.LuckiestGuy
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = Color3.fromRGB(255, 228, 60)
	label.TextStrokeColor3 = Color3.fromRGB(175, 25, 20)
	label.TextStrokeTransparency = 0
	label.Rotation = math.random(-16, 16)
	label.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = gui
	gui.Parent = anchor
	FXKit.tween(scale, 0.18, { Scale = 1.15 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	FXKit.tween(gui, 0.75, { StudsOffsetWorldSpace = Vector3.new(0, 1.4, 0) })
	task.delay(0.45, function()
		FXKit.tween(label, 0.3, { TextTransparency = 1, TextStrokeTransparency = 1 })
	end)
	Debris:AddItem(anchor, 0.9)
end

-- Sao quay quanh đầu sau cú đấm
local function dizzy(head, seconds)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Dizzy"
	gui.Size = UDim2.fromOffset(120, 40)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 1.6, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 60
	gui.Adornee = head
	local stars = {}
	for i = 1, 3 do
		local star = Instance.new("TextLabel")
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Size = UDim2.fromOffset(26, 26)
		star.BackgroundTransparency = 1
		star.Font = Enum.Font.GothamBlack
		star.TextScaled = true
		star.Text = if i == 2 then "✧" else "✦"
		star.TextColor3 = Color3.fromRGB(255, 220, 70)
		star.TextStrokeTransparency = 0.2
		star.Parent = gui
		stars[i] = star
	end
	gui.Parent = head
	FXKit.run(seconds, function(_, elapsed)
		for i, star in stars do
			local angle = elapsed * 7 + i * (math.pi * 2 / 3)
			star.Position = UDim2.fromScale(0.5 + math.cos(angle) * 0.4, 0.5 + math.sin(angle) * 0.3)
			star.TextTransparency = if math.sin(angle) < -0.2 then 0.5 else 0
		end
	end, function()
		return gui.Parent ~= nil
	end, function()
		gui:Destroy()
	end)
end

local function splash(position, size)
	FXKit.crystalSplash(position, WATER, size, if FXKit.reducedMotion() then 6 else 12)
	FXKit.ring(position + UP * 0.05, 1, size * 1.4, WATER, 0.6)
	FXKit.burst(position, {
		Color = WATER,
		Count = math.floor(size * 3),
		Speed = NumberRange.new(10, 18),
		Spread = Vector2.new(25, 25),
		Direction = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -50, 0),
		Lifetime = NumberRange.new(0.5, 0.9),
		LightEmission = 0.3,
	})
end

-- ===== Ông Tám: bầm tím =====
local function buildBruise(entry)
	local head = entry.Head
	local face = head:FindFirstChild("MemeFace")
	if face and face:IsA("SurfaceGui") then
		face.ZOffset = 1 -- mắt / miệng vẽ đè lên quầng thâm
	end
	local panda = Instance.new("SurfaceGui")
	panda.Name = "PandaEyes"
	panda.Face = Enum.NormalId.Front
	panda.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	panda.CanvasSize = Vector2.new(190, 170)
	panda.LightInfluence = 0.85
	panda.ZOffset = 0.5
	entry.Rings = {}
	for _, x in { 0.3, 0.7 } do
		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(x, 0.45)
		ring.Size = UDim2.fromScale(0.32, 0.27)
		ring.BackgroundColor3 = BRUISE_EYE
		ring.BackgroundTransparency = 1
		ring.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = ring
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 5
		stroke.Color = PURPLE
		stroke.Transparency = 1
		stroke.Parent = ring
		ring.Parent = panda
		table.insert(entry.Rings, { Frame = ring, Stroke = stroke })
	end
	panda.Parent = head
	-- Cục u trên đầu (nằm trong model để đi theo khi bay / bơi)
	entry.Bump = FXKit.part({
		Name = "Bump",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.3,
		CFrame = head.CFrame * CFrame.new(0.35, head.Size.Y / 2 + 0.2, 0),
		Color = Color3.fromRGB(236, 120, 140),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 1,
		Parent = entry.Model,
	})
end

local function applyBruise(entry, value)
	for part, color in entry.Skin do
		part.Color = color:Lerp(PURPLE, value * 0.8)
	end
	local eye = math.clamp((value - 0.15) / 0.45, 0, 1)
	for _, ring in entry.Rings do
		ring.Frame.BackgroundTransparency = 1 - eye * 0.9
		ring.Stroke.Transparency = 1 - eye * 0.75
	end
	local bump = math.clamp((value - 0.45) / 0.4, 0, 1)
	entry.Bump.Transparency = if bump > 0 then 0 else 1
	entry.Bump.Size = Vector3.one * (0.3 + bump * 0.55)
	entry.Bump.CFrame = entry.Head.CFrame * CFrame.new(0.35, entry.Head.Size.Y / 2 + 0.1 + bump * 0.15, 0)
end

-- ===== Ông Tám: động tác người đánh =====
local PUNCH = {
	Duration = 0.55,
	Out = 0.2,
	Keys = {
		{
			t = 0.08,
			pose = { rArmFwd = 50, rElbow = 110, lArmFwd = 70, lElbow = 100, torsoTurn = 25 },
			ease = "out",
		},
		{
			t = 0.16,
			pose = { rArmFwd = 92, rElbow = 0, lArmFwd = 60, lElbow = 110, torsoTurn = -30, torsoBend = 8 },
			ease = "out",
		},
		{
			t = 0.36,
			pose = { rArmFwd = 90, rElbow = 5, lArmFwd = 60, lElbow = 110, torsoTurn = -28, torsoBend = 8 },
		},
		{ t = 0.55, pose = {} },
	},
}
local KICK = {
	Duration = 0.75,
	Out = 0.25,
	Keys = {
		{
			t = 0.12,
			pose = {
				rLegFwd = 70,
				rKnee = 95,
				lKnee = 15,
				torsoBend = -6,
				rArmFwd = 30,
				lArmFwd = 40,
				rArmOut = 30,
				lArmOut = 30,
			},
			ease = "out",
		},
		{
			t = 0.22,
			pose = {
				rLegFwd = 100,
				lKnee = 10,
				torsoBend = -22,
				rArmFwd = 10,
				lArmFwd = 10,
				rArmOut = 55,
				lArmOut = 55,
			},
			ease = "out",
		},
		{
			t = 0.45,
			pose = { rLegFwd = 95, rKnee = 5, lKnee = 10, torsoBend = -20, rArmOut = 55, lArmOut = 55 },
		},
		{ t = 0.75, pose = {} },
	},
}

local function playStrike(character, kind, target)
	local rig = Anim.rigFor(character)
	if character == Players.LocalPlayer.Character then
		MovementFX.faceToward(target, 0.1)
	end
	if rig then
		rig:play(if kind == "Kick" then KICK else PUNCH)
	end
end

-- Lắc người cục bộ (giật lùi khi bị đấm, cười gập bụng khi chửi). fn(t) -> CFrame lệch so với Home hoặc nil = xong
local function setPose(entry, seconds, fn)
	if FXKit.reducedMotion() then
		return
	end
	local start = os.clock()
	entry.Pose = function()
		local t = os.clock() - start
		if t >= seconds then
			return nil
		end
		return fn(t / seconds)
	end
end

local function laugh(entry)
	setPose(entry, 0.9, function(a)
		local hop = math.abs(math.sin(a * math.pi * 4))
		return CFrame.new(0, hop * 0.45, 0) * CFrame.Angles(rad(-10) * hop, 0, 0)
	end)
end

local function onHit(entry)
	local model = entry.Model
	local kind = model:GetAttribute("HitKind")
	local hitter = Players:GetPlayerByUserId(tonumber(model:GetAttribute("HitBy")) or 0)
	if hitter and hitter.Character then
		playStrike(hitter.Character, kind, entry.Head.Position)
	end
	task.delay(if kind == "Kick" then 0.2 else 0.14, function()
		local head = entry.Head
		local offset = Vector3.new(math.random() * 2 - 1, 1 + math.random(), math.random() * 2 - 1)
		comicText(
			head.Position + offset,
			Locale.T(if kind == "Kick" then "World.TamKickFx" else "World.TamPow")
		)
		FXKit.burst(head.Position, {
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(255, 220, 80)),
			Count = 12,
			Speed = NumberRange.new(6, 12),
			Spread = Vector2.new(180, 180),
			LightEmission = 1,
			Lifetime = NumberRange.new(0.15, 0.35),
		})
		if kind ~= "Kick" then
			bubble(head, Locale.T("World.TamOuch" .. math.random(1, OUCH_LINES)), {
				Duration = 2.2,
				Color = Color3.fromRGB(255, 226, 226),
			})
			dizzy(head, 1.6)
			local side = if math.random() < 0.5 then -1 else 1
			setPose(entry, 0.4, function(a)
				local k = math.sin(a * math.pi)
				return CFrame.Angles(rad(16) * k, rad(10) * k * side, rad(6) * k * side)
			end)
		end
	end)
end

local function onJeer(entry)
	if entry.Model:GetAttribute("State") ~= "Idle" then
		return
	end
	bubble(entry.Head, Locale.T("World.NpcScorn9"), { Duration = 3.2, Color = Color3.fromRGB(255, 240, 196) })
	laugh(entry)
	entry.NextTaunt = os.clock() + 9
end

-- ===== Ông Tám: bị đá bay ra hồ rồi bò về =====
local function onPhase(entry, phase, land)
	local head = entry.Head
	if phase == "Flying" then
		bubble(head, Locale.T("World.TamFly"), { Duration = 1.4, Color = Color3.fromRGB(255, 226, 226) })
	elseif phase == "Splash" then
		splash(Vector3.new(land.X, entry.WaterY, land.Z), 8)
		bubble(head, Locale.T("World.TamWater"), { Duration = 1.8, Color = Color3.fromRGB(214, 238, 255) })
	elseif phase == "Swimming" then
		bubble(head, Locale.T("World.TamSwim"), { Duration = 2.4, Color = Color3.fromRGB(214, 238, 255) })
	elseif phase == "Climbing" then
		splash(Vector3.new(head.Position.X, entry.WaterY, head.Position.Z), 3)
	elseif phase == "Standing" then
		bubble(head, Locale.T("World.TamBack"), { Duration = 2.8, Color = Color3.fromRGB(255, 240, 196) })
	end
end

local function kickCFrame(entry, phase, a, reduced)
	local home = entry.Home
	local rot = home - home.Position
	local back = -home.LookVector * FLAT
	back = if back.Magnitude > 0.01 then back.Unit else Vector3.new(0, 0, -1)
	local floatY = entry.WaterY - 0.9 -- thân ngập, đầu nhô khỏi mặt nước
	local base = Vector3.new(home.X, floatY, home.Z)
	local land = base + back * Rules.KickDistance
	local edge = base + back * 2.4
	local crawl = home.Position + back * 0.4 - UP * 2.4
	if phase == "Flying" then
		local position = FXKit.arc(home.Position, land, Rules.FlyHeight, a)
		local spin = if reduced then rad(40) * math.sin(a * math.pi) else a * math.pi * 2
		return CFrame.new(position) * rot * CFrame.Angles(spin, 0, 0), land
	elseif phase == "Splash" then
		local dunk = (1 - FXKit.easeOut(math.min(1, a * 3))) * 1.6
		local bob = if reduced then 0 else math.sin(a * math.pi * 6) * 0.25
		local tilt = if reduced then 0 else math.sin(a * math.pi * 8) * rad(18)
		return CFrame.new(land - UP * dunk + UP * bob) * rot * CFrame.Angles(0, 0, tilt), land
	elseif phase == "Swimming" then
		local stroke = if reduced then 0 else math.sin(a * math.pi * 10)
		local position = land:Lerp(edge, FXKit.smooth(a)) + UP * stroke * 0.15
		return CFrame.new(position) * rot * CFrame.Angles(rad(-70), 0, 0) * CFrame.Angles(
			0,
			stroke * rad(14),
			0
		),
			land
	elseif phase == "Climbing" then
		local e = FXKit.smooth(a)
		local position = edge:Lerp(crawl, e) + UP * math.sin(e * math.pi) * 1.2
		return CFrame.new(position) * rot * CFrame.Angles(rad(-70 - 10 * e), 0, 0), land
	elseif phase == "Standing" then
		local from = CFrame.new(crawl) * rot * CFrame.Angles(rad(-80), 0, 0)
		return from:Lerp(home, FXKit.easeOut(a)), land
	end
	return home, land
end

local function stepEntry(entry, dt)
	local model = entry.Model
	-- Bầm tím: tiến dần tới giá trị server
	local target = tonumber(model:GetAttribute("Bruise")) or 0
	if math.abs(target - entry.Shown) > 0.002 then
		entry.Shown += (target - entry.Shown) * math.min(1, dt * 10)
		if math.abs(target - entry.Shown) <= 0.002 then
			entry.Shown = target
		end
		applyBruise(entry, entry.Shown)
	end

	local serial = model:GetAttribute("HitSerial") or 0
	if serial ~= entry.HitSerial then
		entry.HitSerial = serial
		onHit(entry)
	end
	local jeer = model:GetAttribute("JeerSerial") or 0
	if jeer ~= entry.JeerSerial then
		entry.JeerSerial = jeer
		onJeer(entry)
	end

	if model:GetAttribute("State") == "Kicked" then
		local kickAt = tonumber(model:GetAttribute("KickAt")) or workspace:GetServerTimeNow()
		local phase, a = Rules.phaseAt(workspace:GetServerTimeNow() - kickAt)
		local cf, land = kickCFrame(entry, phase, a, FXKit.reducedMotion())
		if phase ~= entry.Phase then
			if entry.Phase ~= nil or phase == "Flying" then
				onPhase(entry, phase, land)
			end
			entry.Phase = phase
		end
		if phase == "Swimming" and os.clock() >= (entry.NextWake or 0) then
			entry.NextWake = os.clock() + 0.45
			FXKit.ring(Vector3.new(cf.X, entry.WaterY + 0.05, cf.Z), 1, 4, WATER, 0.7)
		end
		entry.Pose = nil
		entry.Moved = true
		model:PivotTo(cf)
		return
	end
	entry.Phase = nil
	if entry.Pose then
		local offset = entry.Pose()
		if offset then
			model:PivotTo(entry.Home * offset)
			entry.Moved = true
		else
			entry.Pose = nil
		end
	end
	if not entry.Pose and entry.Moved then
		entry.Moved = false
		model:PivotTo(entry.Home)
	end

	-- Chửi vu vơ khi người chơi này đứng gần
	local now = os.clock()
	if now >= entry.NextTaunt then
		entry.NextTaunt = now + math.random(9, 14)
		local root = localRoot()
		if root and (root.Position - entry.Head.Position).Magnitude <= TAUNT_RANGE then
			bubble(
				entry.Head,
				Locale.T("World.NpcScorn" .. math.random(SCORN_FIRST, SCORN_LAST)),
				{ Duration = 3.4 }
			)
			laugh(entry)
		end
	end
end

-- Gợi ý dưới chân ông khi đứng gần: "Bấm: Đấm • Giữ: Đá xuống hồ" + thanh giữ để đá
local function buildHint(entry)
	local torso = entry.Model:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "HitHint"
	gui.Size = UDim2.fromOffset(250, 40)
	gui.StudsOffsetWorldSpace = Vector3.new(0, -2.7, 0)
	gui.MaxDistance = Rules.HitRange + 8
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.Enabled = false
	gui.Adornee = torso
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 24)
	label.BackgroundColor3 = INK
	label.BackgroundTransparency = 0.25
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = Locale.T("World.TamHint")
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.PaddingTop = UDim.new(0, 3)
	padding.PaddingBottom = UDim.new(0, 3)
	padding.Parent = label
	label.Parent = gui
	local track = Instance.new("Frame")
	track.Position = UDim2.new(0.15, 0, 0, 29)
	track.Size = UDim2.new(0.7, 0, 0, 9)
	track.BackgroundColor3 = INK
	track.BackgroundTransparency = 0.3
	track.Visible = false
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0.5, 0)
	trackCorner.Parent = track
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 96, 70)
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill
	fill.Parent = track
	track.Parent = gui
	gui.Parent = torso
	entry.Hint = { Gui = gui, Label = label, Track = track, Fill = fill }
end

local function setup(model)
	if entries[model] or not model:IsA("Model") then
		return
	end
	local head = model:WaitForChild("Head", 10)
	if not head or not head:IsA("BasePart") or not model.Parent then
		return
	end
	local home = model:GetAttribute("Home")
	local entry = {
		Model = model,
		Head = head,
		Home = if typeof(home) == "CFrame" then home else model:GetPivot(),
		WaterY = tonumber(model:GetAttribute("WaterY")) or -1,
		Skin = {},
		Shown = 0,
		HitSerial = model:GetAttribute("HitSerial") or 0,
		JeerSerial = model:GetAttribute("JeerSerial") or 0,
		NextTaunt = os.clock() + 4 + math.random() * 4,
		Moved = false,
	}
	local skin = model:GetAttribute("SkinColor")
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local color = part.Color
			local close = typeof(skin) == "Color3"
				and math.abs(color.R - skin.R)
						+ math.abs(color.G - skin.G)
						+ math.abs(color.B - skin.B)
					< 0.03
			if part == head or close then
				entry.Skin[part] = color
			end
		end
	end
	buildBruise(entry)
	buildHint(entry)
	entries[model] = entry
end

-- ===== Con cá trêu người câu hụt =====
local FISH = 1.5 -- tỉ lệ (cá to hơn thật cho dễ thấy trong video)

local function buildFish()
	local parts = {}
	local function add(props, offset, isTail)
		props.Material = props.Material or Enum.Material.SmoothPlastic
		local part, mesh
		if props.Sphere then
			props.Sphere = nil
			part, mesh = FXKit.spindle(props)
		else
			part = FXKit.part(props)
		end
		table.insert(parts, { Part = part, Offset = offset, Tail = isTail, Mesh = mesh })
		return part
	end
	local body = add({
		Name = "FishBody",
		Size = Vector3.new(1.6, 0.95, 0.6) * FISH,
		Color = Color3.fromRGB(255, 140, 50),
		Sphere = true,
	}, CFrame.identity)
	add({
		Name = "FishBelly",
		Size = Vector3.new(1.1, 0.5, 0.5) * FISH,
		Color = Color3.fromRGB(255, 226, 190),
		Sphere = true,
	}, CFrame.new(Vector3.new(0.1, -0.2, -0.05) * FISH))
	add(
		{ Name = "FishFin", Size = Vector3.new(0.5, 0.32, 0.08) * FISH, Color = Color3.fromRGB(235, 95, 40) },
		CFrame.new(Vector3.new(0, 0.5, 0) * FISH) * CFrame.Angles(0, 0, rad(-20))
	)
	add(
		{ Name = "FishTail", Size = Vector3.new(0.6, 0.6, 0.1) * FISH, Color = Color3.fromRGB(235, 95, 40) },
		CFrame.Angles(0, 0, rad(45)),
		true
	)
	add({
		Name = "FishEye",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.34 * FISH,
		Color = Color3.new(1, 1, 1),
	}, CFrame.new(Vector3.new(0.48, 0.14, -0.22) * FISH))
	add({
		Name = "FishPupil",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.17 * FISH,
		Color = INK,
	}, CFrame.new(Vector3.new(0.53, 0.14, -0.35) * FISH))
	add(
		{ Name = "FishMouth", Size = Vector3.new(0.18, 0.06, 0.06) * FISH, Color = INK },
		CFrame.new(Vector3.new(0.74, -0.1, -0.22) * FISH) * CFrame.Angles(0, 0, rad(18))
	)
	return parts, body
end

function NpcFun.fishTaunt(bobber)
	if typeof(bobber) ~= "Vector3" then
		return
	end
	local root = localRoot()
	local toward = if root then (root.Position - bobber) * FLAT else Vector3.new(0, 0, 1)
	toward = if toward.Magnitude > 0.1 then toward.Unit else Vector3.new(0, 0, 1)
	local water = bobber.Y
	local surface = Vector3.new(bobber.X, water, bobber.Z) + toward * 1.5
	local start = surface - UP * 1.2
	local top = surface + toward * 1.2 + UP * 3.6
	local dive = surface + toward * 2.4 - UP * 1.4
	local parts, body = buildFish()
	local dived = false

	local function place(position, pitch, wiggle)
		local camera = workspace.CurrentCamera
		local face = if camera then (camera.CFrame.Position - position) * FLAT else toward
		face = if face.Magnitude > 0.1 then face.Unit else toward
		local base = CFrame.lookAt(position, position + face) * CFrame.Angles(0, 0, pitch)
		for _, item in parts do
			if item.Tail then
				item.Part.CFrame = base
					* CFrame.new(-0.78 * FISH, 0, 0)
					* CFrame.Angles(0, wiggle, 0)
					* CFrame.new(-0.22 * FISH, 0, 0)
					* item.Offset
			else
				item.Part.CFrame = base * item.Offset
			end
		end
	end

	splash(surface, 4)
	place(start, rad(75), 0)
	local JUMP, HOVER, DIVE = 0.5, 2.5, 0.6
	FXKit.run(
		JUMP + HOVER + DIVE,
		function(_, t)
			if t < JUMP then
				local a = t / JUMP
				place(start:Lerp(top, FXKit.easeOut(a)), rad(75) * (1 - a), math.sin(t * 30) * rad(30))
			elseif t < JUMP + HOVER then
				local h = t - JUMP
				place(top + UP * math.sin(h * 4) * 0.18, math.sin(h * 3) * rad(8), math.sin(h * 18) * rad(25))
			else
				local a = math.min(1, (t - JUMP - HOVER) / DIVE)
				local position = FXKit.arc(top, dive, 1.2, a)
				place(position, rad(-80) * a, math.sin(t * 30) * rad(30))
				if not dived and position.Y <= water then
					dived = true
					splash(Vector3.new(position.X, water, position.Z), 4)
				end
			end
		end,
		nil,
		function()
			for _, item in parts do
				item.Part:Destroy()
			end
		end
	)
	task.delay(JUMP, function()
		if body.Parent then
			bubble(body, Locale.T("World.FishTaunt"), {
				Duration = HOVER,
				Height = 2.4,
				Width = 250,
				Color = Color3.fromRGB(255, 246, 214),
			})
		end
	end)
end

-- ===== Bấm / chạm vào ông: đấm; giữ: đấm rồi đá xuống hồ =====
local POINTER = "rbxasset://SystemCursors/PointingHand"
local DRAG_TOLERANCE = 24 -- px: kéo xa hơn = đang xoay camera, không tính giữ để đá
local HOVER_RANGE = 30
local press = nil -- { Entry, Input, Start, From, Moved }
local hoverEntry = nil
local savedIcon = nil
local farUntil = 0

-- Ông Tám dưới điểm màn hình. viewport = true: toạ độ có tính thanh trên cùng (GetMouseLocation)
local function entryAt(position, viewport)
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = if viewport
		then camera:ViewportPointToRay(position.X, position.Y)
		else camera:ScreenPointToRay(position.X, position.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { camera, FXKit.folder() }
	local character = Players.LocalPlayer.Character
	if character then
		table.insert(exclude, character)
	end
	params.FilterDescendantsInstances = exclude
	local result = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	local model = result and result.Instance:FindFirstAncestorWhichIsA("Model")
	while model and not entries[model] do
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return model and entries[model]
end

local function distanceTo(entry)
	local root = localRoot()
	local npcRoot = entry.Model.PrimaryPart
	if not root or not npcRoot then
		return math.huge
	end
	return (root.Position - npcRoot.Position).Magnitude
end

local function isIdle(entry)
	return entry.Model:GetAttribute("State") == "Idle"
end

local function strike(entry, kind)
	if distanceTo(entry) > Rules.HitRange then
		if os.clock() >= farUntil then
			farUntil = os.clock() + 3
			bubble(
				entry.Head,
				Locale.T("World.TamFar"),
				{ Duration = 2.2, Color = Color3.fromRGB(255, 240, 196) }
			)
			laugh(entry)
		end
		return false
	end
	Net.fireServer("NpcHit", kind)
	return true
end

local function onInputBegan(input, processed)
	local kind = input.UserInputType
	if
		processed
		or press
		or (kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch)
	then
		return
	end
	local entry = entryAt(Vector2.new(input.Position.X, input.Position.Y), false)
	if not entry or not isIdle(entry) then
		return
	end
	-- Vừa bấm là đấm luôn; còn giữ tiếp thì stepPress đá
	if strike(entry, "Punch") then
		press = {
			Entry = entry,
			Input = input,
			Start = os.clock(),
			From = if kind == Enum.UserInputType.Touch
				then Vector2.new(input.Position.X, input.Position.Y)
				else UserInputService:GetMouseLocation(),
			Moved = false,
		}
	end
end

local function onInputChanged(input)
	if press and input == press.Input and input.UserInputType == Enum.UserInputType.Touch then
		local now = Vector2.new(input.Position.X, input.Position.Y)
		if (now - press.From).Magnitude > DRAG_TOLERANCE then
			press.Moved = true
		end
	end
end

local function onInputEnded(input)
	if not press then
		return
	end
	local kind = input.UserInputType
	if
		input == press.Input
		or (kind == Enum.UserInputType.MouseButton1 and press.Input.UserInputType == kind)
	then
		press = nil
	end
end

local function stepPress()
	if not press then
		return
	end
	local entry = press.Entry
	if not entry.Model.Parent or not isIdle(entry) then
		press = nil
		return
	end
	if press.Input.UserInputType == Enum.UserInputType.MouseButton1 then
		if (UserInputService:GetMouseLocation() - press.From).Magnitude > DRAG_TOLERANCE then
			press.Moved = true
		end
	end
	if not press.Moved and os.clock() - press.Start >= Rules.HoldToKick then
		strike(entry, "Kick")
		press = nil
	end
end

local function setHover(entry)
	if entry == hoverEntry then
		return
	end
	if hoverEntry and hoverEntry.Highlight then
		hoverEntry.Highlight.Enabled = false
	end
	hoverEntry = entry
	if entry then
		if not entry.Highlight then
			local highlight = Instance.new("Highlight")
			highlight.Name = "HoverOutline"
			highlight.FillTransparency = 1
			highlight.OutlineColor = Color3.fromRGB(255, 214, 70)
			highlight.DepthMode = Enum.HighlightDepthMode.Occluded
			highlight.Adornee = entry.Model
			highlight.Parent = entry.Model
			entry.Highlight = highlight
		end
		entry.Highlight.Enabled = true
		if savedIcon == nil then
			savedIcon = UserInputService.MouseIcon
		end
		UserInputService.MouseIcon = POINTER
	elseif savedIcon ~= nil then
		if UserInputService.MouseIcon == POINTER then
			UserInputService.MouseIcon = savedIcon
		end
		savedIcon = nil
	end
end

-- Gợi ý + thanh giữ + viền khi trỏ chuột
local function stepInput()
	stepPress()
	local hovered = nil
	for model, entry in entries do
		local idle = isIdle(entry)
		local distance = distanceTo(entry)
		local hint = entry.Hint
		if hint then
			local show = idle and distance <= Rules.HitRange + 4
			if show ~= hint.Gui.Enabled then
				hint.Gui.Enabled = show
				if show then
					hint.Label.Text = Locale.T("World.TamHint")
				end
			end
			local charging = press ~= nil and press.Entry == entry and not press.Moved
			hint.Track.Visible = charging
			if charging then
				hint.Fill.Size =
					UDim2.fromScale(math.clamp((os.clock() - press.Start) / Rules.HoldToKick, 0, 1), 1)
			end
		end
		if
			not hovered
			and idle
			and model.Parent
			and UserInputService.MouseEnabled
			and distance <= HOVER_RANGE
			and entryAt(UserInputService:GetMouseLocation(), true) == entry
		then
			hovered = entry
		end
	end
	setHover(hovered)
end

function NpcFun.start()
	for _, model in CollectionService:GetTagged(Rules.Tag) do
		task.spawn(setup, model)
	end
	CollectionService:GetInstanceAddedSignal(Rules.Tag):Connect(setup)
	RunService.RenderStepped:Connect(function(dt)
		for model, entry in entries do
			if not model.Parent then
				entries[model] = nil
				continue
			end
			local ok, err = pcall(stepEntry, entry, dt)
			if not ok then
				warn("[NpcFun] " .. tostring(err))
				entry.Pose = nil
			end
		end
		local ok, err = pcall(stepInput)
		if not ok then
			warn("[NpcFun] " .. tostring(err))
			press = nil
		end
	end)
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputChanged:Connect(onInputChanged)
	UserInputService.InputEnded:Connect(onInputEnded)
end

return NpcFun
