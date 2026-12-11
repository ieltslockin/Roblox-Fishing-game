-- CombatFX (HÌNH ẢNH — phần của phiên đồ họa): hiệu ứng giao tranh phía client.
-- CombatController (logic) chỉ gọi các hàm dưới đây; muốn làm đẹp thì sửa file này, giữ nguyên chữ ký:
--   CombatFX.init(context)
--   CombatFX.telegraph(info)        cá gồng đòn và bắn lên, đạn phải "rơi" đúng lúc info.Duration kết thúc
--        info = { Attack = FishAttackData entry | nil, Lanes = { -1 | 0 | 1 },
--                 LaneCFrames = { [lane] = CFrame mặt đất giữa làn }, LaneWidth = số,
--                 Surface = Vector3 (mặt nước trên đầu cá), Duration = giây, Unavoidable = boolean }
--   CombatFX.cancelAttack()         đòn bị hủy (cá choáng / người chơi vào cutscene)
--   CombatFX.clearWarnings()        đòn đã trúng: xóa ô cảnh báo
--   CombatFX.impact(info, hit)      lúc đòn trúng (hit = người chơi bị trúng)
--   CombatFX.damageNumber(position, text, color)
--   CombatFX.skill(skillId, rootPosition, surface)   hiệu ứng nhanh cho kỹ năng KHÔNG có cutscene
--   CombatFX.splash(position, color, size)
--
-- Mỗi đòn của cá có kiểu riêng (bảng STYLES + HANDLERS): WaterJet, BubbleBomb, VenomSpike, TidalWave, Maelstrom
-- và 2 đòn diện rộng Tsunami, AbyssRoar (không né được, cảnh báo phủ cả 3 làn).
-- Thời gian tính theo mốc tuyệt đối: đạn chạm làn đúng lúc os.clock() = lúc bắt đầu + info.Duration.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local FXKit = require(script.Parent:WaitForChild("FXKit"))
local Locale = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Locale"))
local CharacterFX = require(script.Parent:WaitForChild("CharacterFX"))

local CombatFX = {}

local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)

local ctx
local warnings = {} -- Instance cảnh báo / đạn của đòn hiện tại
local cleanups = {} -- hàm dọn dẹp (ví dụ trả lại màu trời)
local token = 0

-- ===== Kiểu từng đòn =====
-- Travel: thời gian đạn bay (giây, tối đa 60% thời gian gồng). ChargeSize: cỡ quả cầu gồng ở mặt nước.
local STYLES = {
	WaterJet = { Color = Color3.fromRGB(90, 190, 255), Travel = 0.35, ChargeSize = 2.6 },
	BubbleBomb = { Color = Color3.fromRGB(170, 230, 255), Travel = 0.55, ChargeSize = 3 },
	VenomSpike = { Color = Color3.fromRGB(150, 255, 110), Travel = 0.3, ChargeSize = 2.4 },
	TidalWave = { Color = Color3.fromRGB(40, 120, 255), Travel = 0.65, ChargeSize = 3.4 },
	Maelstrom = { Color = Color3.fromRGB(190, 90, 255), Travel = 0.6, ChargeSize = 3.6 },
	Tsunami = {
		Color = Color3.fromRGB(30, 110, 230),
		Travel = 0.9,
		ChargeSize = 5,
		Unavoidable = true,
		Tint = Color3.fromRGB(175, 195, 235),
	},
	AbyssRoar = {
		Color = Color3.fromRGB(130, 50, 220),
		Travel = 0.5,
		ChargeSize = 5,
		Unavoidable = true,
		Tint = Color3.fromRGB(205, 170, 255),
	},
}

local WARN_COLOR = Color3.fromRGB(255, 45, 45)
local UNAVOIDABLE_COLOR = Color3.fromRGB(170, 60, 255)

-- ===== Tiện ích =====
local function track(instance)
	table.insert(warnings, instance)
	return instance
end

local function invisibleAnchor(position)
	local anchor = track(
		FXKit.part({ Name = "Anchor", Size = Vector3.one * 0.2, Position = position, Transparency = 1 })
	)
	local attachment = Instance.new("Attachment")
	attachment.Parent = anchor
	return anchor, attachment
end

local function beam(a0, a1, color, width0, width1)
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Color = if typeof(color) == "ColorSequence" then color else ColorSequence.new(color)
	b.Width0 = width0
	b.Width1 = width1
	b.LightEmission = 1
	b.FaceCamera = true
	b.Segments = 10
	b.Transparency = NumberSequence.new(0.1, 0.35)
	b.Parent = a0.Parent
	return b
end

local function setCylinder(part, center, length, diameter, axis)
	-- Cylinder: trục X là chiều dài. axis: hướng trục (mặc định thẳng đứng)
	axis = (axis or UP).Unit
	local cf
	if math.abs(axis.Y) > 0.99 then
		cf = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	else
		cf = CFrame.lookAt(center, center + axis) * CFrame.Angles(0, math.rad(90), 0)
	end
	part.Size = Vector3.new(length, diameter, diameter)
	part.CFrame = cf
end

local function lookAlong(position, direction)
	if direction.Magnitude < 1e-3 then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, position + direction)
end

-- Làm tối trời phía client (ColorCorrection riêng, không đụng Lighting của server)
local function darkenSky(tint, seconds, alive)
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "CombatFX_Darken"
	effect.Parent = Lighting
	FXKit.tween(
		effect,
		seconds,
		{ Brightness = -0.12, Contrast = 0.12, Saturation = -0.25, TintColor = tint }
	)
	local released = false
	local function release()
		if released then
			return
		end
		released = true
		FXKit.tween(effect, 0.8, { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = WHITE })
		Debris:AddItem(effect, 0.85)
	end
	table.insert(cleanups, release)
	-- Chốt an toàn: không bao giờ để trời tối mãi
	task.delay(seconds + 4, release)
	if alive and not alive() then
		release()
	end
	return release
end

function CombatFX.splash(position, color, size)
	if ctx and ctx.CutsceneController and ctx.CutsceneController.splash then
		ctx.CutsceneController.splash(position, color, size)
	else
		FXKit.ring(position + UP * 0.1, 2, size or 12, color or Color3.fromRGB(220, 240, 255), 0.6)
	end
end

function CombatFX.clearWarnings()
	for _, instance in warnings do
		instance:Destroy()
	end
	table.clear(warnings)
	local pending = table.clone(cleanups)
	table.clear(cleanups)
	for _, fn in pending do
		pcall(fn)
	end
end

function CombatFX.cancelAttack()
	token += 1
	CombatFX.clearWarnings()
end

-- ===== Ô cảnh báo dưới chân =====
local function warningTile(cframe, width, length, color, text)
	local tile = track(FXKit.part({
		Name = "AttackWarning",
		Size = Vector3.new(width, 0.1, length),
		CFrame = cframe * CFrame.new(0, 0.14, 0),
		Transparency = 1,
	}))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.Parent = tile

	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = color
	back.BackgroundTransparency = 0.7
	back.BorderSizePixel = 0
	back.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Color = color:Lerp(WHITE, 0.35)
	stroke.Thickness = 7
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = back

	-- Vạch đếm ngược đầy dần
	local fill = Instance.new("Frame")
	fill.AnchorPoint = Vector2.new(0.5, 1)
	fill.Position = UDim2.fromScale(0.5, 1)
	fill.Size = UDim2.fromScale(1, 0)
	fill.BackgroundColor3 = color
	fill.BackgroundTransparency = 0.45
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 10)
	fillCorner.Parent = fill

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.9, 0.45)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = WHITE
	label.Text = text
	label.ZIndex = 3
	label.Parent = back
	local labelStroke = Instance.new("UIStroke")
	labelStroke.Thickness = 3
	labelStroke.Color = Color3.new(0, 0, 0)
	labelStroke.Transparency = 0.3
	labelStroke.Parent = label

	-- Viền phát sáng quanh ô (Neon mỏng)
	local glow = track(FXKit.part({
		Name = "WarningGlow",
		Size = Vector3.new(width + 0.3, 0.06, length + 0.3),
		CFrame = cframe * CFrame.new(0, 0.08, 0),
		Color = color,
		Transparency = 0.75,
	}))

	return {
		Back = back,
		Fill = fill,
		Stroke = stroke,
		Label = label,
		Glow = glow,
		Phase = 0,
	}
end

local function updateTile(tile, alpha, dt)
	-- Nhấp nháy nhanh dần khi sắp tới lúc đòn rơi
	tile.Phase += dt * (5 + 30 * alpha * alpha)
	local flicker = 0.5 + 0.5 * math.sin(tile.Phase)
	tile.Fill.Size = UDim2.fromScale(1, alpha)
	tile.Back.BackgroundTransparency = 0.78 - 0.3 * flicker * alpha
	tile.Stroke.Transparency = 0.45 * (1 - flicker)
	tile.Label.TextTransparency = 0.35 * (1 - flicker)
	tile.Glow.Transparency = 0.85 - 0.45 * flicker * (0.3 + 0.7 * alpha)
end

-- ===== Quả cầu gồng ở mặt nước =====
local function makeCharge(env, size)
	local surface = env.Surface
	local color = env.Color
	local orb = track(FXKit.part({
		Name = "Charge",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.4,
		Position = surface + UP * 0.4,
		Color = color,
		Transparency = 0.15,
	}))
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 4
	light.Brightness = 2
	light.Parent = orb
	local attachment = Instance.new("Attachment")
	attachment.Parent = orb
	local motes = Instance.new("ParticleEmitter")
	motes.Color = ColorSequence.new(WHITE, color)
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new(0.1, 1)
	motes.Lifetime = NumberRange.new(0.4, 0.7)
	motes.Speed = NumberRange.new(2, 5)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Rate = 25
	motes.Parent = attachment

	local rings = {}
	for i = 1, 2 do
		rings[i] = track(FXKit.part({
			Name = "ChargeRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.1, 1, 1),
			Position = surface,
			Color = color:Lerp(WHITE, 0.4),
			Transparency = 0.45,
			Material = Enum.Material.ForceField,
		}))
	end
	local foam = track(FXKit.disc(surface + UP * 0.06, 1, WHITE, 0.55, Enum.Material.SmoothPlastic, 0.08))

	return {
		Update = function(t, elapsed)
			local s = 0.4 + (size - 0.4) * FXKit.easeIn(t)
			orb.Size = Vector3.one * s
			orb.Position = surface + UP * (0.2 + s * 0.35 + math.sin(elapsed * 9) * 0.1)
			light.Range = 4 + 14 * t
			light.Brightness = 1.5 + 3 * t
			motes.Rate = 20 + 60 * t
			for i, ring in rings do
				local spin = elapsed * (4 + i * 2) * (if i == 1 then 1 else -1)
				local d = s * (1.6 + 0.3 * i)
				ring.Size = Vector3.new(0.1, d, d)
				ring.CFrame = CFrame.new(orb.Position)
					* CFrame.Angles(spin, spin * 0.6, math.rad(90) + math.rad(25 * i))
			end
			local foamSize = 1 + size * 2.4 * t
			foam.Size = Vector3.new(0.08, foamSize, foamSize)
			foam.Transparency = 0.55 + 0.2 * math.sin(elapsed * 12)
		end,
		Release = function()
			local position = orb.Position
			orb:Destroy()
			foam:Destroy()
			for _, ring in rings do
				ring:Destroy()
			end
			FXKit.burst(position, {
				Color = ColorSequence.new(WHITE, color),
				Count = 18,
				Speed = NumberRange.new(10, 18),
				Spread = Vector2.new(50, 50),
				LightEmission = 1,
			})
			CombatFX.splash(surface, color, size * 3)
		end,
	}
end

-- ===== Các đòn =====
-- Mỗi handler: Start(env) tạo phần gồng, Update(env, elapsed, dt) mỗi khung, Land(env) lúc đạn chạm làn.
-- env.LaunchAt: mốc (giây từ lúc bắt đầu) đạn rời mặt nước; env.Travel: thời gian bay.
local HANDLERS = {}

local function travelAlpha(env, elapsed)
	return math.clamp((elapsed - env.LaunchAt) / env.Travel, 0, 1)
end

-- Gọi Release của quả cầu gồng đúng một lần khi tới lúc bắn
local function launchOnce(env, elapsed, onLaunch)
	if not env.Launched and elapsed >= env.LaunchAt then
		env.Launched = true
		if env.Charge then
			env.Charge.Release()
			env.Charge = nil
		end
		onLaunch()
	end
	if env.Charge then
		env.Charge.Update(math.clamp(elapsed / math.max(env.LaunchAt, 0.01), 0, 1), elapsed)
	end
end

-- Tia nước áp lực: đầu đạn trắng xanh + dải tia nước (Beam) nối từ mặt nước
HANDLERS.WaterJet = {
	Start = function(env)
		env.Charge = makeCharge(env, STYLES.WaterJet.ChargeSize)
	end,
	Update = function(env, elapsed)
		launchOnce(env, elapsed, function()
			env.Shots = {}
			local _, source = invisibleAnchor(env.Surface)
			for _, lane in env.Lanes do
				local target = env.Targets[lane]
				local head = track(FXKit.spindle({
					Name = "WaterJet",
					Size = Vector3.new(1, 1, 3.4),
					Position = env.Surface,
					Color = WHITE:Lerp(env.Color, 0.3),
				}))
				FXKit.trail(head, ColorSequence.new(WHITE, env.Color), 1, 0.2, 0.8)
				local tip = Instance.new("Attachment")
				tip.Parent = head
				beam(source, tip, ColorSequence.new(env.Color, WHITE), 1.6, 0.7)
				table.insert(env.Shots, { Head = head, Target = target })
			end
		end)
		if env.Shots then
			local a = travelAlpha(env, elapsed)
			for _, shot in env.Shots do
				local position = FXKit.arc(env.Surface, shot.Target, 3.5, a)
				local ahead = FXKit.arc(env.Surface, shot.Target, 3.5, math.min(1, a + 0.05))
				shot.Head.CFrame = lookAlong(position, ahead - position)
			end
		end
	end,
	Land = function(env)
		for _, lane in env.Lanes do
			local target = env.Targets[lane]
			FXKit.crystalSplash(target, env.Color, 7, 9)
			FXKit.ring(target + UP * 0.1, 1, 9, env.Color:Lerp(WHITE, 0.5), 0.45)
		end
	end,
}

-- Bom bong bóng: bong bóng thủy tinh to bay vòng cao rồi nổ tung thành bong bóng nhỏ
HANDLERS.BubbleBomb = {
	Start = function(env)
		env.Charge = makeCharge(env, STYLES.BubbleBomb.ChargeSize)
		env.Orbiters = {}
		for i = 1, 4 do
			env.Orbiters[i] = track(FXKit.part({
				Name = "Bubble",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 0.7,
				Position = env.Surface,
				Color = env.Color:Lerp(WHITE, 0.5),
				Material = Enum.Material.Glass,
				Transparency = 0.35,
			}))
		end
	end,
	Update = function(env, elapsed)
		if env.Orbiters and not env.Launched then
			for i, bubble in env.Orbiters do
				local angle = elapsed * 3 + i * math.pi / 2
				local radius = 1.5 + 0.8 * math.sin(elapsed * 2 + i)
				bubble.Position = env.Surface
					+ Vector3.new(
						math.cos(angle) * radius,
						0.6 + 0.8 * math.sin(elapsed * 4 + i),
						math.sin(angle) * radius
					)
			end
		end
		launchOnce(env, elapsed, function()
			for _, bubble in env.Orbiters do
				bubble:Destroy()
			end
			env.Shots = {}
			for _, lane in env.Lanes do
				local shell = track(FXKit.part({
					Name = "BubbleBomb",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * 2.6,
					Position = env.Surface,
					Color = env.Color:Lerp(WHITE, 0.4),
					Material = Enum.Material.Glass,
					Transparency = 0.3,
				}))
				shell.Reflectance = 0.25
				local core = track(FXKit.part({
					Name = "BubbleCore",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * 1.1,
					Position = env.Surface,
					Color = env.Color,
					Transparency = 0.25,
				}))
				FXKit.trail(core, env.Color, 1, 0.3, 0.7)
				table.insert(env.Shots, { Shell = shell, Core = core, Target = env.Targets[lane] + UP * 1.2 })
			end
		end)
		if env.Shots then
			local a = travelAlpha(env, elapsed)
			for _, shot in env.Shots do
				local position = FXKit.arc(env.Surface, shot.Target, 10, a)
				local wobble = math.sin(elapsed * 18) * 0.3
				shot.Shell.Size = Vector3.new(2.6 + wobble, 2.6 - wobble, 2.6 + wobble * 0.5)
				shot.Shell.CFrame = CFrame.new(position) * CFrame.Angles(0, elapsed * 3, 0)
				shot.Core.Position = position
			end
		end
	end,
	Land = function(env)
		local rng = Random.new()
		for _, lane in env.Lanes do
			local center = env.Targets[lane] + UP * 1.2
			FXKit.ring(center - UP * 1.05, 1, 10, env.Color:Lerp(WHITE, 0.6), 0.5)
			for _ = 1, 7 do
				local mini = FXKit.part({
					Name = "MiniBubble",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * rng:NextNumber(0.4, 0.9),
					Position = center,
					Color = env.Color:Lerp(WHITE, 0.5),
					Material = Enum.Material.Glass,
					Transparency = 0.3,
				})
				local dir =
					Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.2, 1), rng:NextNumber(-1, 1)).Unit
				FXKit.tween(mini, 0.5, { Position = center + dir * rng:NextNumber(3, 6), Transparency = 1 })
				Debris:AddItem(mini, 0.55)
			end
			FXKit.burst(center, {
				Color = ColorSequence.new(WHITE, env.Color),
				Count = 22,
				Speed = NumberRange.new(8, 16),
				Spread = Vector2.new(180, 180),
				LightEmission = 0.8,
			})
		end
	end,
}

-- Gai độc: gai xanh xoay vút tới, cắm xuống sàn, để lại vũng độc sủi bọt
HANDLERS.VenomSpike = {
	Start = function(env)
		env.Charge = makeCharge(env, STYLES.VenomSpike.ChargeSize)
		env.Spines = {}
		for i = 1, 5 do
			local angle = i / 5 * math.pi * 2
			local base = env.Surface + Vector3.new(math.cos(angle) * 1.8, -0.4, math.sin(angle) * 1.8)
			env.Spines[i] = {
				Part = track(FXKit.spindle({
					Name = "Spine",
					Size = Vector3.new(0.35, 0.35, 0.3),
					CFrame = CFrame.lookAt(
						base,
						base + Vector3.new(math.cos(angle) * 0.5, 1, math.sin(angle) * 0.5)
					),
					Color = env.Color,
				})),
				Base = base,
				Dir = Vector3.new(math.cos(angle) * 0.5, 1, math.sin(angle) * 0.5).Unit,
			}
		end
	end,
	Update = function(env, elapsed)
		if env.Spines and not env.Launched then
			local t = math.clamp(elapsed / math.max(env.LaunchAt, 0.01), 0, 1)
			for _, spine in env.Spines do
				local length = 0.3 + 2.4 * FXKit.easeOut(t)
				spine.Part.Size = Vector3.new(0.35, 0.35, length)
				spine.Part.CFrame =
					CFrame.lookAt(spine.Base + spine.Dir * length / 2, spine.Base + spine.Dir * length)
			end
		end
		launchOnce(env, elapsed, function()
			for _, spine in env.Spines do
				spine.Part:Destroy()
			end
			env.Shots = {}
			for _, lane in env.Lanes do
				local core = track(FXKit.spindle({
					Name = "VenomSpike",
					Size = Vector3.new(0.55, 0.55, 4),
					Position = env.Surface,
					Color = env.Color,
				}))
				FXKit.trail(core, ColorSequence.new(env.Color, Color3.fromRGB(40, 120, 30)), 0.8, 0.25, 0.7)
				local blades = {}
				for i = 1, 2 do
					blades[i] = track(FXKit.part({
						Name = "SpikeBlade",
						Size = Vector3.new(0.08, 1, 2.6),
						Position = env.Surface,
						Color = Color3.fromRGB(60, 160, 50),
						Material = Enum.Material.SmoothPlastic,
					}))
				end
				table.insert(
					env.Shots,
					{ Core = core, Blades = blades, Target = env.Targets[lane] + UP * 0.6 }
				)
			end
		end)
		if env.Shots then
			local a = travelAlpha(env, elapsed)
			for _, shot in env.Shots do
				local position = FXKit.arc(env.Surface, shot.Target, 2.5, a)
				local ahead = FXKit.arc(env.Surface, shot.Target, 2.5, math.min(1, a + 0.05))
				local cf = lookAlong(position, ahead - position)
				shot.Core.CFrame = cf
				for i, blade in shot.Blades do
					blade.CFrame = cf * CFrame.Angles(0, 0, elapsed * 25 + i * math.pi / 2)
				end
			end
		end
	end,
	Land = function(env)
		for _, lane in env.Lanes do
			local ground = env.Targets[lane]
			-- Gai cắm nghiêng xuống sàn
			local look = env.LaneLook[lane] or Vector3.xAxis
			local stuck = FXKit.spindle({
				Name = "StuckSpike",
				Size = Vector3.new(0.5, 0.5, 3.6),
				CFrame = CFrame.lookAt(ground + UP * 1.1 + look * 0.7, ground - UP * 0.4),
				Color = env.Color,
			})
			FXKit.tween(stuck, 1.2, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			Debris:AddItem(stuck, 1.25)
			-- Vũng độc sủi bọt
			local puddle =
				FXKit.disc(ground + UP * 0.1, 1, Color3.fromRGB(90, 200, 60), 0.3, Enum.Material.Neon, 0.06)
			FXKit.tween(puddle, 0.25, { Size = Vector3.new(0.06, 5, 5) })
			local bubbles = Instance.new("ParticleEmitter")
			bubbles.Color = ColorSequence.new(env.Color, Color3.fromRGB(40, 110, 30))
			bubbles.LightEmission = 0.6
			bubbles.Size =
				NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.5) })
			bubbles.Transparency = NumberSequence.new(0.2, 1)
			bubbles.Lifetime = NumberRange.new(0.4, 0.8)
			bubbles.Speed = NumberRange.new(1, 3)
			bubbles.SpreadAngle = Vector2.new(25, 25)
			bubbles.Rate = 25
			bubbles.EmissionDirection = Enum.NormalId.Right -- trục X của Cylinder hướng lên
			bubbles.Parent = puddle -- gắn thẳng vào Part: hạt phát ra trên khắp mặt vũng
			task.delay(1.1, function()
				bubbles.Enabled = false
				if puddle.Parent then
					FXKit.tween(puddle, 0.5, { Transparency = 1 })
				end
			end)
			Debris:AddItem(puddle, 1.7)
			FXKit.burst(ground + UP * 0.5, {
				Color = ColorSequence.new(env.Color, Color3.fromRGB(30, 90, 20)),
				Count = 16,
				Speed = NumberRange.new(6, 12),
				Spread = Vector2.new(70, 70),
			})
		end
	end,
}

-- Sóng dữ: bức tường sóng có ngọn bọt trắng cuộn từ biển vào làn
local function makeWave(width, height, color)
	local body = track(FXKit.part({
		Name = "WaveBody",
		Size = Vector3.new(width, height, 1.6),
		Color = color,
		Material = Enum.Material.Glass,
		Transparency = 0.2,
	}))
	local crest = track(FXKit.part({
		Name = "WaveCrest",
		Size = Vector3.new(width + 0.4, 0.8, 2.4),
		Color = Color3.fromRGB(235, 248, 255),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.1,
	}))
	local spray = Instance.new("ParticleEmitter")
	spray.Color = ColorSequence.new(WHITE, color:Lerp(WHITE, 0.5))
	spray.LightEmission = 0.3
	spray.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.4) })
	spray.Transparency = NumberSequence.new(0.2, 1)
	spray.Lifetime = NumberRange.new(0.3, 0.6)
	spray.Speed = NumberRange.new(4, 9)
	spray.SpreadAngle = Vector2.new(40, 60)
	spray.Acceleration = Vector3.new(0, -25, 0)
	spray.Rate = 60 + width * 8
	spray.Parent = crest -- gắn thẳng vào Part: bọt bắn dọc cả ngọn sóng
	return body, crest
end

local function placeWave(body, crest, base, facing, height, lean)
	-- base: chân sóng (mặt nước), facing: hướng sóng chạy tới (ngang)
	local cf = CFrame.lookAt(base, base + facing) * CFrame.Angles(-math.rad(lean), 0, 0)
	body.Size = Vector3.new(body.Size.X, height, body.Size.Z)
	body.CFrame = cf * CFrame.new(0, height / 2, 0)
	crest.CFrame = cf * CFrame.new(0, height, -0.7) * CFrame.Angles(-math.rad(25 + lean * 0.5), 0, 0)
end

HANDLERS.TidalWave = {
	Start = function(env)
		env.Charge = makeCharge(env, STYLES.TidalWave.ChargeSize)
		env.Dome = track(FXKit.part({
			Name = "Swell",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(4, 0.5, 4),
			Position = env.Surface,
			Color = env.Color,
			Material = Enum.Material.Glass,
			Transparency = 0.25,
		}))
	end,
	Update = function(env, elapsed)
		if env.Dome and env.Dome.Parent and not env.Launched then
			local t = FXKit.easeOut(elapsed / math.max(env.LaunchAt, 0.01))
			env.Dome.Size = Vector3.new(4 + 8 * t, 0.5 + 5 * t, 4 + 8 * t)
		end
		launchOnce(env, elapsed, function()
			env.Dome:Destroy()
			env.Shots = {}
			for _, lane in env.Lanes do
				local target = env.Targets[lane]
				local look = env.LaneLook[lane]
				local distance = math.max(8, (env.Surface - target):Dot(look))
				local start = Vector3.new(target.X, env.Surface.Y, target.Z) + look * distance
				local body, crest = makeWave(env.LaneWidth - 0.4, 1, env.Color)
				table.insert(
					env.Shots,
					{ Body = body, Crest = crest, Start = start, Target = target, Facing = -look }
				)
			end
		end)
		if env.Shots then
			local a = travelAlpha(env, elapsed)
			for _, shot in env.Shots do
				local base = shot.Start:Lerp(shot.Target, FXKit.easeIn(a * 0.6 + a * a * 0.4))
				local height = 1 + 4 * FXKit.easeOut(math.min(1, a * 1.6))
				placeWave(shot.Body, shot.Crest, base, shot.Facing, height, 35 * a * a)
			end
		end
	end,
	Land = function(env)
		for _, lane in env.Lanes do
			local target = env.Targets[lane]
			FXKit.crystalSplash(target, env.Color, 9, 12)
			FXKit.ring(target + UP * 0.1, 2, 14, env.Color:Lerp(WHITE, 0.4), 0.6)
			FXKit.burst(target + UP * 1.5, {
				Color = ColorSequence.new(WHITE, env.Color),
				Count = 30,
				Speed = NumberRange.new(10, 20),
				Spread = Vector2.new(80, 80),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.9),
					NumberSequenceKeypoint.new(1, 0),
				}),
			})
		end
	end,
}

-- Lốc xoáy biển: xoáy tím ở mặt nước, rồi các vòi rồng xoay lao vào làn
local function makeTwister(color)
	local rings = {}
	for i = 1, 5 do
		rings[i] = track(FXKit.part({
			Name = "TwisterRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 1, 1),
			Color = color:Lerp(WHITE, (i - 1) * 0.08),
			Material = Enum.Material.ForceField,
			Transparency = 0.15,
		}))
	end
	local core = track(FXKit.part({
		Name = "TwisterCore",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(6, 1.2, 1.2),
		Color = color,
		Material = Enum.Material.Glass,
		Transparency = 0.45,
	}))
	return rings, core
end

local function placeTwister(rings, core, base, height, elapsed, scale)
	for i, ring in rings do
		local f = (i - 1) / (#rings - 1)
		local diameter = (1.2 + 4 * f) * scale
		local spin = elapsed * (10 - i)
		local wobble = Vector3.new(math.cos(elapsed * 7 + i), 0, math.sin(elapsed * 7 + i)) * 0.25 * f
		ring.Size = Vector3.new(0.3, diameter, diameter)
		ring.CFrame = FXKit.flatCFrame(base + UP * (height * f) + wobble, spin)
	end
	setCylinder(core, base + UP * height * 0.5, height, 1.2 * scale)
end

HANDLERS.Maelstrom = {
	Start = function(env)
		env.Charge = makeCharge(env, STYLES.Maelstrom.ChargeSize)
		env.Vortex = {}
		for i = 1, 3 do
			env.Vortex[i] = track(
				FXKit.disc(
					env.Surface + UP * (0.05 * i),
					1,
					env.Color:Lerp(Color3.new(), 0.2 * i),
					0.3,
					Enum.Material.ForceField,
					0.1
				)
			)
		end
	end,
	Update = function(env, elapsed)
		if env.Vortex and not env.Launched then
			local t = FXKit.easeOut(elapsed / math.max(env.LaunchAt, 0.01))
			for i, disc in env.Vortex do
				local d = (3 + 5 * (4 - i)) * t + 1
				disc.Size = Vector3.new(0.1, d, d)
				disc.CFrame = FXKit.flatCFrame(env.Surface + UP * (0.05 * i), elapsed * (3 + i * 2))
			end
		end
		launchOnce(env, elapsed, function()
			for _, disc in env.Vortex do
				disc:Destroy()
			end
			env.Shots = {}
			for _, lane in env.Lanes do
				local rings, core = makeTwister(env.Color)
				table.insert(env.Shots, { Rings = rings, Core = core, Target = env.Targets[lane] })
			end
		end)
		if env.Shots then
			local a = travelAlpha(env, elapsed)
			for _, shot in env.Shots do
				local base = FXKit.arc(env.Surface, shot.Target, 4, a)
				placeTwister(shot.Rings, shot.Core, base, 7, elapsed, 0.6 + 0.4 * a)
			end
		end
	end,
	Land = function(env)
		for _, lane in env.Lanes do
			local target = env.Targets[lane]
			FXKit.ring(target + UP * 0.1, 2, 13, env.Color, 0.55, Enum.Material.ForceField, 0)
			FXKit.ring(target + UP * 0.15, 1, 8, env.Color:Lerp(WHITE, 0.5), 0.4)
			FXKit.burst(target + UP * 2, {
				Color = ColorSequence.new(env.Color, Color3.fromRGB(40, 10, 70)),
				Count = 26,
				Speed = NumberRange.new(6, 14),
				Spread = Vector2.new(180, 180),
				LightEmission = 0.9,
			})
		end
	end,
}

-- Sóng Thần (diện rộng): trời tối, một bức tường sóng khổng lồ dựng lên sau lưng cá rồi đổ ập qua cả 3 làn
HANDLERS.Tsunami = {
	Start = function(env)
		env.Charge = makeCharge(env, STYLES.Tsunami.ChargeSize)
		darkenSky(STYLES.Tsunami.Tint, math.max(0.3, env.LaunchAt), env.Alive)
		local center = env.Targets[0]
		local look = env.LaneLook[0]
		local distance = math.max(12, (env.Surface - center):Dot(look)) + 6
		env.WaveStart = Vector3.new(center.X, env.Surface.Y - 0.5, center.Z) + look * distance
		env.WaveTarget = center
		env.WaveFacing = -look
		env.Body, env.Crest = makeWave(env.LaneWidth * 3 + 10, 1, env.Color)
	end,
	Update = function(env, elapsed)
		if not env.Launched then
			local t = FXKit.easeOut(elapsed / math.max(env.LaunchAt, 0.01))
			placeWave(env.Body, env.Crest, env.WaveStart, env.WaveFacing, 1 + 15 * t, 0)
		end
		launchOnce(env, elapsed, function() end)
		if env.Launched then
			local a = travelAlpha(env, elapsed)
			local base = env.WaveStart:Lerp(env.WaveTarget, FXKit.easeIn(a))
			placeWave(env.Body, env.Crest, base, env.WaveFacing, 16 - 6 * a, 50 * a * a)
		end
	end,
	Land = function(env)
		for lane = -1, 1 do
			local target = env.Targets[lane]
			FXKit.crystalSplash(target, env.Color, 12, 12)
			FXKit.burst(target + UP * 2, {
				Color = ColorSequence.new(WHITE, env.Color),
				Count = 35,
				Speed = NumberRange.new(14, 26),
				Spread = Vector2.new(70, 70),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1.2),
					NumberSequenceKeypoint.new(1, 0),
				}),
			})
		end
		FXKit.ring(env.Targets[0] + UP * 0.1, 4, 40, env.Color:Lerp(WHITE, 0.3), 0.8)
		FXKit.shake(0.6, 0.7)
	end,
}

-- Tiếng Gầm Vực Sâu (diện rộng): trời tím đen, đôi mắt phát sáng nổi lên, sóng âm dội liên tiếp rồi một
-- vòng xung kích khổng lồ quét qua cả 3 làn
HANDLERS.AbyssRoar = {
	Start = function(env)
		env.Charge = makeCharge(env, STYLES.AbyssRoar.ChargeSize)
		darkenSky(STYLES.AbyssRoar.Tint, math.max(0.3, env.LaunchAt), env.Alive)
		local side = env.LaneLook[0]:Cross(UP).Unit
		env.Eyes = {}
		for i, s in { -1, 1 } do
			local eye = track(FXKit.part({
				Name = "AbyssEye",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.9, 0.5, 0.9),
				Position = env.Surface + side * s * 1.8 - UP * 0.6,
				Color = Color3.fromRGB(210, 255, 150),
			}))
			local light = Instance.new("PointLight")
			light.Color = eye.Color
			light.Range = 8
			light.Brightness = 3
			light.Parent = eye
			env.Eyes[i] = eye
		end
		env.Pit = track(
			FXKit.disc(
				env.Surface + UP * 0.04,
				2,
				Color3.fromRGB(15, 5, 30),
				0.2,
				Enum.Material.SmoothPlastic,
				0.06
			)
		)
		env.NextPulse = 0
	end,
	Update = function(env, elapsed)
		if not env.Launched then
			local t = FXKit.easeOut(elapsed / math.max(env.LaunchAt, 0.01))
			for _, eye in env.Eyes do
				local base = eye:GetAttribute("BaseY") or eye.Position.Y
				eye:SetAttribute("BaseY", base)
				eye.Position = Vector3.new(eye.Position.X, base + 0.7 * t, eye.Position.Z)
			end
			local d = 2 + 14 * t
			env.Pit.Size = Vector3.new(0.06, d, d)
			-- Sóng âm dội dồn dập
			if elapsed >= env.NextPulse then
				env.NextPulse = elapsed + math.max(0.12, 0.4 - 0.25 * t)
				FXKit.ring(
					env.Surface + UP * 0.2,
					2,
					10 + 10 * t,
					env.Color,
					0.5,
					Enum.Material.ForceField,
					0
				)
				FXKit.shake(0.05 + 0.1 * t, 0.2)
			end
		end
		launchOnce(env, elapsed, function()
			env.Wall = track(FXKit.part({
				Name = "RoarWave",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(6, 2, 2),
				Color = env.Color,
				Material = Enum.Material.ForceField,
				Transparency = 0,
			}))
			local center = env.Targets[0]
			env.RoarRadius = Vector3.new(center.X - env.Surface.X, 0, center.Z - env.Surface.Z).Magnitude + 2
		end)
		if env.Wall then
			local a = travelAlpha(env, elapsed)
			local d = 2 + env.RoarRadius * 2 * FXKit.easeIn(a)
			env.Wall.Size = Vector3.new(6, d, d)
			env.Wall.CFrame = FXKit.flatCFrame(env.Surface + UP * 2, elapsed * 2)
		end
	end,
	Land = function(env)
		for lane = -1, 1 do
			local target = env.Targets[lane]
			FXKit.burst(target + UP * 2, {
				Color = ColorSequence.new(env.Color, Color3.fromRGB(20, 0, 40)),
				Count = 30,
				Speed = NumberRange.new(10, 22),
				Spread = Vector2.new(90, 90),
				LightEmission = 0.8,
			})
			FXKit.ring(target + UP * 0.1, 2, 12, env.Color, 0.5, Enum.Material.ForceField, 0)
		end
		FXKit.ring(env.Targets[0] + UP * 0.2, 6, 46, env.Color:Lerp(WHITE, 0.3), 0.7)
		FXKit.shake(0.7, 0.8)
	end,
}

-- ===== Gồng đòn & bắn =====
function CombatFX.telegraph(info)
	CombatFX.cancelAttack()
	if not info or not info.LaneCFrames then
		return
	end
	local myToken = token
	local function alive()
		return token == myToken
	end

	local attack = info.Attack
	local id = (attack and attack.Id) or info.AttackId or (if info.Unavoidable then "Tsunami" else "WaterJet")
	local handler = HANDLERS[id]
	local style = STYLES[id]
	if not handler then
		-- Đòn chưa có hình riêng: dùng kiểu tia nước (hoặc Sóng Thần nếu không né được) với màu của đòn
		handler = if info.Unavoidable then HANDLERS.Tsunami else HANDLERS.WaterJet
		style = if info.Unavoidable then STYLES.Tsunami else STYLES.WaterJet
	end
	local unavoidable = info.Unavoidable == true or style.Unavoidable == true
	local color = (attack and attack.Color) or style.Color
	local duration = math.max(0.25, info.Duration or 1)
	local travel = math.min(style.Travel, duration * 0.6)
	local laneWidth = info.LaneWidth or 5
	if unavoidable then
		-- Không né được: nhân vật hạ thấp người gồng chịu, camera rung nhẹ lúc cá tụ lực
		CharacterFX.onBrace(duration)
		FXKit.shake(0.25, duration * 0.6)
	end

	local lanes = {}
	if unavoidable then
		lanes = { -1, 0, 1 }
	else
		for _, lane in info.Lanes or {} do
			if info.LaneCFrames[lane] then
				table.insert(lanes, lane)
			end
		end
	end
	local targets, looks = {}, {}
	for lane, cf in info.LaneCFrames do
		targets[lane] = cf.Position
		looks[lane] = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z).Unit
	end
	if not targets[0] then
		return
	end

	-- Ô cảnh báo
	local tiles = {}
	if unavoidable then
		local center = info.LaneCFrames[0]
		table.insert(
			tiles,
			warningTile(center, laneWidth * 3 - 0.4, 9, UNAVOIDABLE_COLOR, Locale.T("World.Unavoidable"))
		)
	else
		for _, lane in lanes do
			table.insert(tiles, warningTile(info.LaneCFrames[lane], laneWidth - 0.8, 8, WARN_COLOR, "⚠"))
		end
	end

	local env = {
		Info = info,
		Color = color,
		Lanes = lanes,
		Targets = targets,
		LaneLook = looks,
		LaneWidth = laneWidth,
		Surface = info.Surface,
		Duration = duration,
		Travel = travel,
		LaunchAt = duration - travel,
		Alive = alive,
		Launched = false,
	}
	handler.Start(env)

	local landed = false
	local last = 0
	FXKit.run(duration, function(alpha, elapsed)
		local dt = elapsed - last
		last = elapsed
		for _, tile in tiles do
			updateTile(tile, alpha, dt)
		end
		handler.Update(env, elapsed, dt)
		if alpha >= 1 and not landed then
			landed = true
			handler.Land(env)
			-- Ẩn đạn còn sót (impact từ server sẽ dọn nốt cảnh báo)
			if env.Shots then
				for _, shot in env.Shots do
					for _, value in shot do
						if typeof(value) == "Instance" then
							value:Destroy()
						elseif type(value) == "table" then
							for _, item in value do
								if typeof(item) == "Instance" then
									item:Destroy()
								end
							end
						end
					end
				end
			end
			if env.Wall then
				env.Wall:Destroy()
			end
			if env.Body then
				env.Body:Destroy()
				env.Crest:Destroy()
			end
		end
	end, alive)
end

-- ===== Lúc đòn trúng =====
local function localCharacter()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return character, root
end

function CombatFX.impact(info, hit)
	CombatFX.clearWarnings()
	local character, root = localCharacter()
	local unavoidable = info and info.Unavoidable
	if hit then
		FXKit.shake(if unavoidable then 0.8 else 0.45, if unavoidable then 0.6 else 0.4)
		FXKit.flashCharacter(character, Color3.fromRGB(255, 50, 50), 0.35)
		if root then
			FXKit.burst(root.Position, {
				Color = ColorSequence.new(Color3.fromRGB(255, 230, 200), Color3.fromRGB(255, 60, 40)),
				Count = 14,
				Speed = NumberRange.new(8, 14),
				Spread = Vector2.new(180, 180),
				LightEmission = 1,
				Lifetime = NumberRange.new(0.2, 0.4),
			})
		end
	else
		FXKit.shake(0.12, 0.25)
		if root then
			-- Vệt gió né đòn quanh chân
			FXKit.ring(
				root.Position - UP * 2.8,
				1.5,
				7,
				Color3.fromRGB(230, 245, 255),
				0.35,
				Enum.Material.ForceField,
				0.1
			)
		end
	end
end

-- ===== Số sát thương bay lên =====
function CombatFX.damageNumber(position, text, color)
	-- Chữ chí mạng do CombatController truyền vào (Combat.Crit: "CHÍ MẠNG %s" / "CRIT %s")
	local critPrefix = string.match(Locale.T("Combat.Crit", ""), "^(.-)%s*$")
	local crit = string.find(text, "CHÍ MẠNG", 1, true) ~= nil
		or string.find(text, "CRIT", 1, true) ~= nil
		or (critPrefix ~= "" and string.find(text, critPrefix, 1, true) ~= nil)
	local rng = Random.new()
	local anchor = FXKit.part({
		Name = "DamageNumber",
		Transparency = 1,
		Size = Vector3.one * 0.2,
		Position = position
			+ Vector3.new(rng:NextNumber(-2, 2), 2.5 + rng:NextNumber() * 2, rng:NextNumber(-2, 2)),
	})
	local gui = Instance.new("BillboardGui")
	gui.Size = if crit then UDim2.fromOffset(360, 90) else UDim2.fromOffset(240, 60)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 250
	gui.Adornee = anchor
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Rotation = if crit then rng:NextNumber(-8, 8) else rng:NextNumber(-3, 3)
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = if crit then 4 else 3
	stroke.Color = if crit then Color3.fromRGB(110, 40, 0) else Color3.fromRGB(20, 20, 30)
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = label

	-- Bật nảy: phóng to vượt mức rồi về cỡ thật
	FXKit.tween(
		scale,
		0.16,
		{ Scale = if crit then 1.5 else 1.25 },
		Enum.EasingStyle.Back,
		Enum.EasingDirection.Out
	)
	task.delay(0.16, function()
		FXKit.tween(scale, 0.12, { Scale = 1 })
	end)
	FXKit.tween(anchor, 1.1, { Position = anchor.Position + Vector3.new(0, if crit then 6 else 4.5, 0) })
	task.delay(0.55, function()
		FXKit.tween(label, 0.5, { TextTransparency = 1 })
		FXKit.tween(stroke, 0.5, { Transparency = 1 })
	end)
	Debris:AddItem(anchor, 1.2)
	if crit then
		FXKit.burst(anchor.Position, {
			Color = ColorSequence.new(Color3.fromRGB(255, 240, 150), Color3.fromRGB(255, 160, 30)),
			Count = 16,
			Speed = NumberRange.new(8, 14),
			Spread = Vector2.new(180, 180),
			LightEmission = 1,
			Acceleration = Vector3.zero,
			Lifetime = NumberRange.new(0.3, 0.5),
		})
	end
end

-- ===== Hiệu ứng nhanh cho kỹ năng yếu (không có cutscene) =====
local QUICK = {}

-- Quất Cần: một vệt cong sáng vàng quất từ trên đầu xuống mặt nước, bọt tinh thể bắn tung
function QUICK.RodStrike(rootPosition, surface)
	local toFish = Vector3.new(surface.X - rootPosition.X, 0, surface.Z - rootPosition.Z)
	toFish = if toFish.Magnitude > 0.1 then toFish.Unit else Vector3.new(1, 0, 0)
	local from = rootPosition + UP * 4 + toFish
	local control = (from + surface) / 2 + UP * 7
	local count = 12
	local segments = {}
	local points = {}
	for i = 0, count do
		points[i] = FXKit.bezier(from, control, surface, i / count)
	end
	for i = 1, count do
		local a, b = points[i - 1], points[i]
		local width = 0.12 + 0.28 * math.sin(i / count * math.pi)
		local segment = FXKit.part({
			Name = "RodWhip",
			Size = Vector3.new(width, width, (b - a).Magnitude + 0.15),
			CFrame = CFrame.lookAt((a + b) / 2, b),
			Color = Color3.fromRGB(255, 235, 160):Lerp(WHITE, i / count * 0.6),
			Transparency = 1,
		})
		segments[i] = segment
	end
	local struck = false
	FXKit.run(
		0.45,
		function(_, elapsed)
			local reveal = math.clamp(elapsed / 0.12, 0, 1)
			local fade = math.clamp((elapsed - 0.15) / 0.3, 0, 1)
			for i, segment in segments do
				local shown = i / count <= reveal
				segment.Transparency = if shown then 0.05 + 0.95 * fade else 1
			end
			if reveal >= 1 and not struck then
				struck = true
				FXKit.crystalSplash(surface, Color3.fromRGB(230, 245, 255), 7, 9)
				FXKit.ring(surface + UP * 0.1, 1, 9, Color3.fromRGB(255, 230, 150), 0.4)
			end
		end,
		nil,
		function()
			for _, segment in segments do
				segment:Destroy()
			end
		end
	)
end

-- Phóng Lao Móc: lao kim loại bay vòng có dây sáng nối về tay, cắm xuống nước, tóe nước lớn
function QUICK.Harpoon(rootPosition, surface)
	local from = rootPosition + UP * 1.5
	local shaft = FXKit.part({
		Name = "Harpoon",
		Size = Vector3.new(0.25, 0.25, 3.4),
		Position = from,
		Color = Color3.fromRGB(150, 155, 165),
		Material = Enum.Material.Metal,
	})
	local tip = FXKit.spindle({
		Name = "HarpoonTip",
		Size = Vector3.new(0.55, 0.55, 1.2),
		Position = from,
		Color = Color3.fromRGB(225, 230, 240),
		Material = Enum.Material.Metal,
	})
	FXKit.trail(tip, ColorSequence.new(WHITE, Color3.fromRGB(150, 210, 255)), 0.5, 0.2, 0.8)
	local hand =
		FXKit.part({ Name = "RopeAnchor", Size = Vector3.one * 0.2, Position = from, Transparency = 1 })
	local handAttachment = Instance.new("Attachment")
	handAttachment.Parent = hand
	local tail = Instance.new("Attachment")
	tail.Position = Vector3.new(0, 0, 1.7)
	tail.Parent = shaft
	local rope =
		beam(handAttachment, tail, ColorSequence.new(Color3.fromRGB(255, 220, 140), WHITE), 0.18, 0.12)
	rope.CurveSize0 = -1.5
	local target = surface - UP * 0.6
	FXKit.run(
		0.22,
		function(a)
			local position = FXKit.arc(from, target, 2.5, a)
			local ahead = FXKit.arc(from, target, 2.5, math.min(1, a + 0.05))
			local cf = lookAlong(position, ahead - position)
			shaft.CFrame = cf
			tip.CFrame = cf * CFrame.new(0, 0, -2.1)
		end,
		nil,
		function()
			FXKit.crystalSplash(surface, WHITE, 10, 12)
			FXKit.ring(surface + UP * 0.1, 1, 12, Color3.fromRGB(200, 235, 255), 0.5)
			FXKit.tween(shaft, 0.5, { Transparency = 1 })
			FXKit.tween(tip, 0.5, { Transparency = 1 })
			FXKit.tween(rope, 0.4, { Width0 = 0, Width1 = 0 })
			Debris:AddItem(shaft, 0.55)
			Debris:AddItem(tip, 0.55)
			Debris:AddItem(hand, 0.55)
		end
	)
end

-- Hồi Sức: vòng sáng xanh lá bốc lên, hạt ánh sáng xoắn ốc quanh người
function QUICK.SecondWind(rootPosition)
	local green = Color3.fromRGB(90, 255, 140)
	local ground = rootPosition - UP * 2.9
	local ring = FXKit.disc(ground, 3, green, 0.2, Enum.Material.Neon, 0.3)
	local rise = {
		Size = Vector3.new(0.3, 8, 8),
		CFrame = FXKit.flatCFrame(rootPosition + UP * 2.5),
		Transparency = 1,
	}
	FXKit.tween(ring, 0.9, rise)
	Debris:AddItem(ring, 0.95)
	FXKit.ring(ground + UP * 0.05, 2, 10, green, 0.6, Enum.Material.ForceField, 0)
	local motes = {}
	for i = 1, 10 do
		motes[i] = FXKit.part({
			Name = "HealMote",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.45,
			Position = ground,
			Color = green:Lerp(WHITE, (i % 3) * 0.25),
			Transparency = 0.1,
		})
		FXKit.trail(motes[i], green, 0.35, 0.2, 1)
	end
	FXKit.run(
		0.95,
		function(a, elapsed)
			for i, mote in motes do
				local angle = elapsed * 7 + i / #motes * math.pi * 2
				local radius = 2.2 - a * 0.8
				local height = (a * 6 + (i % 4) * 0.4) - 0.2
				mote.Position = ground
					+ Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
				mote.Transparency = 0.1 + 0.9 * math.max(0, (a - 0.7) / 0.3)
			end
		end,
		nil,
		function()
			for _, mote in motes do
				mote:Destroy()
			end
		end
	)
	FXKit.burst(rootPosition, {
		Color = ColorSequence.new(WHITE, green),
		Count = 20,
		Speed = NumberRange.new(3, 7),
		Spread = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 6, 0),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.6, 1),
	})
	FXKit.flashCharacter(Players.LocalPlayer.Character, green, 0.5)
end

function CombatFX.skill(skillId, rootPosition, surface)
	local effect = QUICK[skillId]
	if effect and rootPosition and surface then
		effect(rootPosition, surface)
	end
end

function CombatFX.init(context)
	ctx = context
end

return CombatFX
