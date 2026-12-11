-- Environment (HÌNH ẢNH — phiên đồ họa): ánh sáng, bầu trời, khí quyển, mây, nước, chu kỳ ngày đêm, đèn ban đêm,
-- chùm sáng hải đăng và âm thanh môi trường.
--   * Tông màu theo phim: chiều vàng ấm (giờ vàng) là "mặc định", bình minh hồng, đêm xanh tím có đèn vàng.
--   * Environment.apply()        : dựng Lighting + hậu kỳ (chỉ tạo nếu chưa có — không đè thiết lập tay trong Studio)
--   * Environment.start()        : chạy chu kỳ ngày đêm (nếu Config.DayNight bật), bật/tắt đèn, quay đèn hải đăng
--   * Environment.AMBIENT_SOUNDS : dán SoundId (rbxassetid://...) để bật âm thanh sóng biển, hải âu, gió, dế...

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Kit)

local Environment = {}

Environment.Config = {
	DayNight = true,
	MinutesPerDay = 20, -- một ngày trong game kéo dài bao nhiêu phút thật
	NightSpeed = 2, -- ban đêm trôi nhanh gấp mấy lần
	GoldenSpeed = 0.45, -- giờ vàng (15h30 - 18h30, tông màu chủ đạo của phim) trôi chậm lại
	StartTime = 16.6, -- bắt đầu vào buổi chiều vàng
}

-- Âm thanh môi trường: để trống = tắt. Upload âm thanh (hoặc chọn trong Toolbox) rồi dán id vào đây.
Environment.AMBIENT_SOUNDS = {
	Waves = { Id = "", Volume = 0.5, Position = Vector3.new(0, 2, 0), Range = 140 },
	Seagulls = { Id = "", Volume = 0.35, Position = Vector3.new(60, 12, 0), Range = 180 },
	Town = { Id = "", Volume = 0.3, Position = Vector3.new(-110, 4, 0), Range = 120 },
	Night = { Id = "", Volume = 0.35, Position = Vector3.new(-120, 4, 40), Range = 200, NightOnly = true },
	Abyss = { Id = "", Volume = 0.6, Position = Vector3.new(400, 2, 0), Range = 160 },
}

-- Khóa màu theo giờ (ClockTime). Nội suy tuyến tính giữa các mốc.
local KEYS = {
	{
		T = 0,
		Ambient = Color3.fromRGB(45, 55, 95),
		Atmo = Color3.fromRGB(55, 65, 110),
		Decay = Color3.fromRGB(25, 30, 60),
		Tint = Color3.fromRGB(190, 205, 255),
		Haze = 1.2,
		Bright = 1.2,
		Density = 0.36,
	},
	{
		T = 5.2,
		Ambient = Color3.fromRGB(80, 75, 115),
		Atmo = Color3.fromRGB(150, 120, 160),
		Decay = Color3.fromRGB(80, 70, 110),
		Tint = Color3.fromRGB(230, 215, 240),
		Haze = 1.6,
		Bright = 1.6,
		Density = 0.38,
	},
	{
		T = 6.3,
		Ambient = Color3.fromRGB(160, 120, 130),
		Atmo = Color3.fromRGB(245, 175, 160),
		Decay = Color3.fromRGB(160, 110, 130),
		Tint = Color3.fromRGB(255, 225, 220),
		Haze = 2,
		Bright = 2.2,
		Density = 0.36,
	},
	{
		T = 8.5,
		Ambient = Color3.fromRGB(150, 150, 160),
		Atmo = Color3.fromRGB(205, 218, 235),
		Decay = Color3.fromRGB(110, 120, 140),
		Tint = Color3.fromRGB(255, 250, 245),
		Haze = 1.4,
		Bright = 2.8,
		Density = 0.3,
	},
	{
		T = 12,
		Ambient = Color3.fromRGB(160, 160, 165),
		Atmo = Color3.fromRGB(200, 218, 238),
		Decay = Color3.fromRGB(110, 120, 140),
		Tint = Color3.fromRGB(255, 255, 255),
		Haze = 1.2,
		Bright = 3,
		Density = 0.28,
	},
	{
		T = 15,
		Ambient = Color3.fromRGB(165, 150, 140),
		Atmo = Color3.fromRGB(225, 200, 170),
		Decay = Color3.fromRGB(130, 115, 115),
		Tint = Color3.fromRGB(255, 240, 220),
		Haze = 1.5,
		Bright = 2.8,
		Density = 0.3,
	},
	{
		T = 16.8,
		Ambient = Color3.fromRGB(175, 140, 115),
		Atmo = Color3.fromRGB(235, 170, 115),
		Decay = Color3.fromRGB(150, 100, 90),
		Tint = Color3.fromRGB(255, 222, 190),
		Haze = 2,
		Bright = 2.5,
		Density = 0.34,
	},
	{
		T = 18.2,
		Ambient = Color3.fromRGB(165, 105, 95),
		Atmo = Color3.fromRGB(240, 120, 80),
		Decay = Color3.fromRGB(140, 70, 80),
		Tint = Color3.fromRGB(255, 200, 170),
		Haze = 2.4,
		Bright = 2,
		Density = 0.38,
	},
	{
		T = 19.4,
		Ambient = Color3.fromRGB(90, 80, 125),
		Atmo = Color3.fromRGB(110, 90, 140),
		Decay = Color3.fromRGB(60, 50, 90),
		Tint = Color3.fromRGB(215, 200, 245),
		Haze = 1.6,
		Bright = 1.5,
		Density = 0.36,
	},
	{
		T = 24,
		Ambient = Color3.fromRGB(45, 55, 95),
		Atmo = Color3.fromRGB(55, 65, 110),
		Decay = Color3.fromRGB(25, 30, 60),
		Tint = Color3.fromRGB(190, 205, 255),
		Haze = 1.2,
		Bright = 1.2,
		Density = 0.36,
	},
}

local fx = {}

local function findOrCreate(parent, className, name)
	local existing = parent:FindFirstChildOfClass(className)
	if existing then
		return existing, false
	end
	local instance = Instance.new(className)
	instance.Name = name or className
	instance.Parent = parent
	return instance, true
end

function Environment.apply()
	Lighting.ClockTime = Environment.Config.StartTime
	Lighting.GeographicLatitude = 16
	Lighting.Brightness = 2.6
	Lighting.Ambient = Color3.fromRGB(70, 70, 80)
	Lighting.OutdoorAmbient = Color3.fromRGB(170, 145, 125)
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	Lighting.ExposureCompensation = 0.1

	local atmosphere, newAtmosphere = findOrCreate(Lighting, "Atmosphere")
	if newAtmosphere then
		atmosphere.Density = 0.34
		atmosphere.Offset = 0.12
		atmosphere.Glare = 0.6
		atmosphere.Haze = 2
	end
	fx.Atmosphere = atmosphere

	local sky, newSky = findOrCreate(Lighting, "Sky")
	if newSky then
		sky.CelestialBodiesShown = true
		sky.StarCount = 3000
		sky.SunAngularSize = 16
		sky.MoonAngularSize = 9
	end

	local bloom, newBloom = findOrCreate(Lighting, "BloomEffect", "Bloom")
	if newBloom then
		bloom.Intensity = 0.7
		bloom.Size = 32
		bloom.Threshold = 1.15
	end
	-- Độ sâu trường ảnh nhẹ: xa mờ dần như ống kính phim
	local depth, newDepth = findOrCreate(Lighting, "DepthOfFieldEffect", "DepthOfField")
	if newDepth then
		depth.FarIntensity = 0.12
		depth.FocusDistance = 40
		depth.InFocusRadius = 70
		depth.NearIntensity = 0
	end
	fx.Bloom = bloom
	local rays, newRays = findOrCreate(Lighting, "SunRaysEffect", "SunRays")
	if newRays then
		rays.Intensity = 0.14
		rays.Spread = 0.75
	end
	local grade, newGrade = findOrCreate(Lighting, "ColorCorrectionEffect", "Grade")
	if newGrade then
		grade.Brightness = 0.03
		grade.Contrast = 0.16
		grade.Saturation = 0.18
	end
	fx.Grade = grade

	local terrain = workspace.Terrain
	local clouds = findOrCreate(terrain, "Clouds")
	clouds.Cover = 0.58
	clouds.Density = 0.55
	clouds.Color = Color3.fromRGB(255, 248, 240)
	fx.Clouds = clouds
	terrain.WaterColor = Color3.fromRGB(24, 96, 118)
	terrain.WaterTransparency = 0.55
	terrain.WaterReflectance = 0.75
	terrain.WaterWaveSize = 0.22
	terrain.WaterWaveSpeed = 11
end

local function lerpKey(a, b, t)
	return {
		Ambient = a.Ambient:Lerp(b.Ambient, t),
		Atmo = a.Atmo:Lerp(b.Atmo, t),
		Decay = a.Decay:Lerp(b.Decay, t),
		Tint = a.Tint:Lerp(b.Tint, t),
		Haze = a.Haze + (b.Haze - a.Haze) * t,
		Bright = a.Bright + (b.Bright - a.Bright) * t,
		Density = a.Density + (b.Density - a.Density) * t,
	}
end

function Environment.sample(clock)
	for i = 1, #KEYS - 1 do
		local a, b = KEYS[i], KEYS[i + 1]
		if clock >= a.T and clock <= b.T then
			return lerpKey(a, b, (clock - a.T) / (b.T - a.T))
		end
	end
	return KEYS[1]
end

function Environment.isNight(clock)
	return clock < 6.1 or clock > 18.4
end

local nightOn = nil
local function setNightLights(on)
	if nightOn == on then
		return
	end
	nightOn = on
	for _, entry in Kit.NightLights do
		local p = entry.Part
		if p.Parent then
			if on then
				p.Color = entry.NightColor
				p.Material = Enum.Material.Neon
			else
				p.Color = entry.DayColor
				p.Material = entry.DayMaterial
			end
			if entry.Light then
				entry.Light.Enabled = on
			end
		end
	end
	for _, sound in fx.NightSounds or {} do
		if on then
			sound:Resume()
		else
			sound:Pause()
		end
	end
end

-- ===== Boss thế giới: trời đỏ, sóng lớn (WorldBossService gọi Environment.setBossMode) =====
local BOSS_KEY = {
	Ambient = Color3.fromRGB(150, 40, 36),
	Atmo = Color3.fromRGB(170, 24, 20),
	Decay = Color3.fromRGB(90, 6, 10),
	Tint = Color3.fromRGB(255, 130, 118),
	Haze = 2.6,
	Bright = 1.7,
	Density = 0.42,
}
local boss = { Target = 0, Blend = 0, FadeSeconds = 8, Saved = nil, Loop = nil }
local started = false

local function applyBossWater()
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	if not terrain then
		return
	end
	if boss.Blend > 0 and not boss.Saved then
		boss.Saved = {
			WaveSize = terrain.WaterWaveSize,
			WaveSpeed = terrain.WaterWaveSpeed,
			Color = terrain.WaterColor,
		}
	end
	local saved = boss.Saved
	if not saved then
		return
	end
	local t = boss.Blend
	terrain.WaterWaveSize = saved.WaveSize + (1 - saved.WaveSize) * t
	terrain.WaterWaveSpeed = saved.WaveSpeed + (26 - saved.WaveSpeed) * t
	terrain.WaterColor = saved.Color:Lerp(Color3.fromRGB(70, 20, 30), t * 0.6)
	if t <= 0 then
		boss.Saved = nil
	end
end

local function stepBoss(dt)
	if boss.Blend == boss.Target then
		return false
	end
	local step = dt / math.max(0.1, boss.FadeSeconds)
	if boss.Blend < boss.Target then
		boss.Blend = math.min(boss.Target, boss.Blend + step)
	else
		boss.Blend = math.max(boss.Target, boss.Blend - step)
	end
	applyBossWater()
	return true
end

local function applyClock(clock)
	local key = Environment.sample(clock)
	if boss.Blend > 0 then
		key = lerpKey(key, BOSS_KEY, boss.Blend)
	end
	Lighting.OutdoorAmbient = key.Ambient
	Lighting.Brightness = key.Bright
	if fx.Atmosphere then
		fx.Atmosphere.Color = key.Atmo
		fx.Atmosphere.Decay = key.Decay
		fx.Atmosphere.Haze = key.Haze
		fx.Atmosphere.Density = key.Density
	end
	if fx.Grade then
		fx.Grade.TintColor = key.Tint
	end
	if fx.Clouds then
		fx.Clouds.Color = key.Atmo:Lerp(Color3.new(1, 1, 1), 0.55)
	end
	setNightLights(Environment.isNight(clock))
end

local function startSounds()
	fx.NightSounds = {}
	for name, info in Environment.AMBIENT_SOUNDS do
		if info.Id ~= "" then
			local emitter = Kit.decor({
				Name = "Ambient_" .. name,
				Size = Vector3.one,
				CFrame = CFrame.new(info.Position),
				Transparency = 1,
				Parent = workspace,
			})
			local sound = Instance.new("Sound")
			sound.SoundId = info.Id
			sound.Volume = info.Volume
			sound.Looped = true
			sound.RollOffMode = Enum.RollOffMode.InverseTapered
			sound.RollOffMaxDistance = info.Range
			sound.Parent = emitter
			sound:Play()
			if info.NightOnly then
				table.insert(fx.NightSounds, sound)
			end
		end
	end
end

-- Bật / tắt không khí boss: bầu trời chuyển đỏ dần trong fadeSeconds giây rồi trả lại như cũ
function Environment.setBossMode(on, fadeSeconds)
	boss.Target = if on then 1 else 0
	boss.FadeSeconds = fadeSeconds or boss.FadeSeconds
	if started or boss.Loop then
		return
	end
	-- Map dựng tay (Environment.start không chạy): tự chạy vòng chuyển màu riêng
	boss.Loop = RunService.Heartbeat:Connect(function(dt)
		if stepBoss(dt) then
			applyClock(tonumber(Lighting.ClockTime) or 14)
		end
	end)
end

function Environment.start()
	started = true
	startSounds()
	local config = Environment.Config
	applyClock(Lighting.ClockTime)
	local hoursPerSecond = 24 / (config.MinutesPerDay * 60)
	local accumulator = 0
	local beams = CollectionService:GetTagged("MapLighthouseBeam")
	local beamAngle = 0
	local clock = Lighting.ClockTime
	RunService.Heartbeat:Connect(function(dt)
		if config.DayNight then
			local speed = if Environment.isNight(clock)
				then config.NightSpeed
				elseif clock > 15.5 and clock < 18.6 then config.GoldenSpeed
				else 1
			clock = (clock + dt * hoursPerSecond * speed) % 24
		else
			clock = Lighting.ClockTime
		end
		accumulator += dt
		if accumulator >= 0.2 then
			stepBoss(accumulator)
			accumulator = 0
			if config.DayNight then
				Lighting.ClockTime = clock
			end
			applyClock(clock)
		end
		-- Chùm sáng hải đăng quét vòng tròn ban đêm
		beamAngle += dt * 0.6
		local night = Environment.isNight(clock)
		for _, beam in beams do
			local pivot = beam:GetAttribute("Pivot")
			if pivot then
				beam.Transparency = if night then 0.82 else 1
				if night then
					beam.CFrame = CFrame.new(pivot) * CFrame.Angles(0, beamAngle, 0) * CFrame.new(30, 0, 0)
				end
			end
		end
	end)
end

return Environment
