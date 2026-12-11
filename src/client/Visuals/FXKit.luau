-- FXKit (HÌNH ẢNH — phần của phiên đồ họa): bộ công cụ hiệu ứng dùng chung phía client
-- (CombatFX, CharacterFX). Mọi Part tạo ra đều Anchored, không va chạm, không chặn raycast.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local FXKit = {}

local UP = Vector3.yAxis
local folder = nil

function FXKit.folder()
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "ClientFX"
		folder.Parent = workspace
	end
	return folder
end

-- Tạo Part hiệu ứng. props: Size, CFrame | Position, Color, Material, Shape, Transparency, Parent, Name
function FXKit.part(props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Locked = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Name = props.Name or "FX"
	part.Material = props.Material or Enum.Material.Neon
	part.Shape = props.Shape or Enum.PartType.Block
	part.Size = props.Size or Vector3.one
	part.CFrame = props.CFrame or CFrame.new(props.Position or Vector3.zero)
	part.Color = props.Color or Color3.new(1, 1, 1)
	part.Transparency = props.Transparency or 0
	part.Parent = props.Parent or FXKit.folder()
	return part
end

-- Quả cầu kéo dài (dùng SpecialMesh hình cầu): gai, giọt nước, hạt mồi
function FXKit.spindle(props)
	local part = FXKit.part(props)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part, mesh
end

-- Đĩa phẳng nằm ngang (trục X của Cylinder dựng đứng)
function FXKit.flatCFrame(position, spin)
	return CFrame.new(position) * CFrame.Angles(0, spin or 0, 0) * CFrame.Angles(0, 0, math.rad(90))
end

function FXKit.disc(position, diameter, color, transparency, material, thickness)
	return FXKit.part({
		Name = "Disc",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thickness or 0.15, diameter, diameter),
		CFrame = FXKit.flatCFrame(position),
		Color = color,
		Transparency = transparency or 0.2,
		Material = material or Enum.Material.Neon,
	})
end

function FXKit.tween(instance, seconds, goal, style, direction)
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		goal
	)
	tween:Play()
	return tween
end

-- Vòng sóng xung kích lan ra rồi tan
function FXKit.ring(position, fromSize, toSize, color, seconds, material, startTransparency)
	local ring = FXKit.disc(position, fromSize, color, startTransparency or 0.15, material)
	FXKit.tween(ring, seconds, { Size = Vector3.new(0.05, toSize, toSize), Transparency = 1 })
	Debris:AddItem(ring, seconds + 0.05)
	return ring
end

-- Bắn hạt một lần tại một điểm (ParticleEmitter:Emit)
-- opts: Color (Color3 | ColorSequence), Count, Size, Speed (NumberRange), Lifetime, Spread, LightEmission,
--       Acceleration, Direction (NormalId), Drag, Texture, Squash
function FXKit.burst(position, opts)
	local anchor =
		FXKit.part({ Name = "Burst", Size = Vector3.one * 0.2, Position = position, Transparency = 1 })
	local attachment = Instance.new("Attachment")
	attachment.Parent = anchor
	local emitter = Instance.new("ParticleEmitter")
	local color = opts.Color or Color3.new(1, 1, 1)
	emitter.Color = if typeof(color) == "ColorSequence" then color else ColorSequence.new(color)
	emitter.LightEmission = opts.LightEmission or 0.5
	emitter.Size = opts.Size
		or NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(1, 0),
		})
	emitter.Transparency = opts.Transparency
		or NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.7, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
	emitter.Speed = opts.Speed or NumberRange.new(8, 16)
	local lifetime = opts.Lifetime or NumberRange.new(0.4, 0.8)
	emitter.Lifetime = lifetime
	emitter.SpreadAngle = opts.Spread or Vector2.new(60, 60)
	emitter.EmissionDirection = opts.Direction or Enum.NormalId.Top
	emitter.Acceleration = opts.Acceleration or Vector3.new(0, -30, 0)
	emitter.Drag = opts.Drag or 1
	emitter.RotSpeed = NumberRange.new(-180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	if opts.Texture then
		emitter.Texture = opts.Texture
	end
	if opts.Squash then
		emitter.Squash = opts.Squash
	end
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(opts.Count or 20)
	Debris:AddItem(anchor, lifetime.Max + 0.2)
	return anchor
end

-- Bọt nước tinh thể kiểu video: các gai nước trắng tỏa lên từ mặt nước rồi tan
function FXKit.crystalSplash(position, color, size, count)
	size = size or 6
	count = count or 10
	local rng = Random.new()
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local tilt = math.rad(rng:NextNumber(15, 55))
		local length = size * rng:NextNumber(0.35, 0.7)
		local dir =
			Vector3.new(math.cos(angle) * math.sin(tilt), math.cos(tilt), math.sin(angle) * math.sin(tilt))
		local base = position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * size * 0.08
		local spike = FXKit.spindle({
			Name = "SplashSpike",
			Size = Vector3.new(size * 0.06, size * 0.06, 0.2),
			CFrame = CFrame.lookAt(base, base + dir),
			Color = (color or Color3.new(1, 1, 1)):Lerp(Color3.new(1, 1, 1), rng:NextNumber(0.3, 0.8)),
			Material = Enum.Material.Glass,
			Transparency = 0.15,
		})
		local seconds = rng:NextNumber(0.35, 0.55)
		local tipDistance = length * 0.5
		FXKit.tween(spike, seconds * 0.45, {
			Size = Vector3.new(size * 0.05, size * 0.05, length),
			CFrame = CFrame.lookAt(base + dir * tipDistance, base + dir * (tipDistance + 1)),
		})
		task.delay(seconds * 0.45, function()
			if spike.Parent then
				FXKit.tween(spike, seconds * 0.55, {
					Size = Vector3.new(0.05, 0.05, length * 0.6),
					CFrame = CFrame.lookAt(
						base + dir * length * 0.9 - UP * size * 0.15,
						base + dir * length * 2
					),
					Transparency = 1,
				}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
		end)
		Debris:AddItem(spike, seconds + 0.1)
	end
	FXKit.burst(position + UP * 0.2, {
		Color = ColorSequence.new(Color3.new(1, 1, 1), color or Color3.fromRGB(190, 230, 255)),
		Count = math.floor(10 + size * 2),
		Speed = NumberRange.new(size * 1.5, size * 3),
		Spread = Vector2.new(35, 35),
		Lifetime = NumberRange.new(0.4, 0.9),
		Acceleration = Vector3.new(0, -45, 0),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.08),
			NumberSequenceKeypoint.new(1, 0),
		}),
	})
end

-- Bezier bậc 2
function FXKit.bezier(a, b, c, t)
	local u = 1 - t
	return a * (u * u) + b * (2 * u * t) + c * (t * t)
end

-- Vị trí theo đường cong parabol từ from tới to, cao arcHeight ở giữa
function FXKit.arc(from, to, arcHeight, t)
	return from:Lerp(to, t) + UP * math.sin(t * math.pi) * arcHeight
end

function FXKit.smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function FXKit.easeOut(t)
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) * (1 - t)
end

function FXKit.easeIn(t)
	t = math.clamp(t, 0, 1)
	return t * t
end

-- Vệt sáng bám theo Part (Trail giữa 2 Attachment)
function FXKit.trail(part, color, width, lifetime, lightEmission)
	local half = (width or 0.8) / 2
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, half, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -half, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = if typeof(color) == "ColorSequence" then color else ColorSequence.new(color)
	trail.Transparency = NumberSequence.new(0.15, 1)
	trail.Lifetime = lifetime or 0.25
	trail.LightEmission = lightEmission or 0.6
	trail.FaceCamera = true
	trail.MinLength = 0.05
	trail.Parent = part
	return trail
end

-- Chạy hàm update(alpha, elapsed) mỗi khung trong `seconds` giây. Dừng sớm nếu alive() = false.
-- Trả về ngay; onDone(completed) gọi khi kết thúc.
function FXKit.run(seconds, update, alive, onDone)
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - start
		local ok = alive == nil or alive()
		if not ok then
			connection:Disconnect()
			if onDone then
				onDone(false)
			end
			return
		end
		local alpha = if seconds > 0 then math.clamp(elapsed / seconds, 0, 1) else 1
		update(alpha, elapsed)
		if alpha >= 1 then
			connection:Disconnect()
			if onDone then
				onDone(true)
			end
		end
	end)
	return connection
end

-- ===== Camera: rung + trễ bám nhẹ (qua Humanoid.CameraOffset để không phá camera mặc định) =====
-- Rung luôn bị chặn trần (tối đa 0.8 stud, 0.8 giây) và giảm mạnh khi người chơi bật
-- GuiService.ReducedMotionEnabled. Chỉ tác dụng với camera mặc định (Custom): góc nhìn thứ nhất / cutscene
-- dùng camera Scriptable nên không bị ảnh hưởng.
local GuiService = game:GetService("GuiService")
local shakes = {}
local follow = Vector3.zero -- độ trễ bám camera (MovementFX đặt), hệ trục HumanoidRootPart
local cameraConnection = nil
local MAX_SHAKE = 0.8
local MAX_SHAKE_TIME = 0.8

-- Giảm chuyển động: cài đặt "Giảm hiệu ứng" trong game (attribute ReduceEffects trên LocalPlayer,
-- SettingsController đặt) hoặc tùy chọn hệ thống GuiService.ReducedMotionEnabled
function FXKit.reducedMotion()
	if Players.LocalPlayer and Players.LocalPlayer:GetAttribute("ReduceEffects") == true then
		return true
	end
	local ok, value = pcall(function()
		return GuiService.ReducedMotionEnabled
	end)
	return ok and value == true
end

local function localHumanoid()
	local character = Players.LocalPlayer.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function ensureCamera()
	if cameraConnection then
		return
	end
	local rng = Random.new()
	cameraConnection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local amount = 0
		for i = #shakes, 1, -1 do
			local shake = shakes[i]
			local t = (now - shake.Start) / shake.Duration
			if t >= 1 then
				table.remove(shakes, i)
			else
				amount = math.max(amount, shake.Intensity * (1 - t) * (1 - t))
			end
		end
		local humanoid = localHumanoid()
		if #shakes == 0 and follow.Magnitude < 1e-3 then
			if humanoid then
				humanoid.CameraOffset = Vector3.zero
			end
			cameraConnection:Disconnect()
			cameraConnection = nil
			return
		end
		if humanoid then
			humanoid.CameraOffset = follow
				+ Vector3.new(
					rng:NextNumber(-1, 1) * amount,
					rng:NextNumber(-1, 1) * amount,
					rng:NextNumber(-1, 1) * amount * 0.5
				)
		end
	end)
end

function FXKit.shake(intensity, seconds)
	local scale = if FXKit.reducedMotion() then 0.2 else 1
	intensity = math.min(intensity or 0, MAX_SHAKE) * scale
	seconds = math.clamp(seconds or 0.3, 0.05, MAX_SHAKE_TIME)
	if intensity <= 0.005 then
		return
	end
	table.insert(shakes, { Intensity = intensity, Start = os.clock(), Duration = seconds })
	ensureCamera()
end

-- Độ lệch bám camera (stud, hệ trục nhân vật) — MovementFX gọi mỗi khung
function FXKit.setFollowOffset(offset)
	follow = offset or Vector3.zero
	if follow.Magnitude >= 1e-3 then
		ensureCamera()
	end
end

-- Chớp sáng viền nhân vật (Highlight) rồi tắt dần
function FXKit.flashCharacter(character, color, seconds)
	if not character then
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "FXFlash"
	highlight.FillColor = color
	highlight.OutlineColor = color
	highlight.FillTransparency = 0.35
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = character
	FXKit.tween(highlight, seconds or 0.3, { FillTransparency = 1, OutlineTransparency = 1 })
	Debris:AddItem(highlight, (seconds or 0.3) + 0.05)
end

return FXKit
