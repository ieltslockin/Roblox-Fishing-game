-- FishBuilder (HÌNH ẢNH — phần của phiên đồ họa): dựng mô hình cá giao tranh bằng Part theo các trường hình ảnh
-- trong FishData (Body, Pattern, Tail, Dorsal, Features, Glow, EyeColor, Skin).
--
-- FishBuilder.build(species, tier, cframe) -> model, rig
--   Hệ tọa độ của cá: đầu hướng -Z, lưng +Y (giống CFrame.lookAt). Mọi Part neo (Anchored), không va chạm.
--   rig = {
--     Model, Body (Part thân chính), Head (Part đầu, có Attachment "MouthAttachment"),
--     Records = { { Part, Rest (CFrame trong hệ cá), Z (điểm uốn trên sống lưng), Bend (hệ số uốn),
--                   Hinge/FromHinge/Axis/Amp/Freq/Phase/Drive (khớp vây, râu, hàm...) } },
--     L (chiều dài), Front (z mũi), Mode ("Lateral" | "Serpent" | "Vertical" | "Ray" | "Squid" | "Stiff"),
--     Amp, K (biên độ & số bước sóng khi bơi), Omega (tốc độ vẫy), HeadTop, Mouth, Charge, Light, Orbits...
--   }
-- FishVisuals dùng rig để làm chuyển động (bơi, uốn thân, vẫy vây, há miệng, choáng, chết).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Rarities = require(Shared.Rarities)

local FishBuilder = {}

local RAD = math.rad
local ALONG = CFrame.Angles(0, RAD(90), 0) -- đặt sau CFrame.lookAt: trục Cylinder (X) trùng hướng nhìn
local WHITE = Color3.fromRGB(245, 244, 238)
local MOUTH = Color3.fromRGB(45, 18, 22)
local TOOTH = Color3.fromRGB(250, 248, 235)
local BARNACLE = Color3.fromRGB(214, 208, 192)
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE_TEXTURE = "rbxasset://textures/particles/fire_main.dds"

-- Tỉ lệ thân theo chiều dài L: H cao, W rộng, Len dài thân chính, Zc tâm thân, Ped cao cuống đuôi (theo H),
-- Tail cỡ đuôi, Eye cỡ mắt, EyeY độ cao mắt (theo nửa chiều cao đầu), HeadW/HeadH/HeadLen hình đầu
local PROFILES = {
	Slim = { H = 0.22, W = 0.15, Len = 0.8, Zc = -0.06, Ped = 0.38, Tail = 0.27, Eye = 0.075, EyeY = 0.25 },
	Torpedo = { H = 0.28, W = 0.24, Len = 0.78, Zc = -0.07, Ped = 0.26, Tail = 0.34, Eye = 0.065, EyeY = 0.2 },
	Deep = { H = 0.42, W = 0.2, Len = 0.76, Zc = -0.06, Ped = 0.3, Tail = 0.36, Eye = 0.075, EyeY = 0.32 },
	Bottom = {
		H = 0.2,
		W = 0.27,
		Len = 0.8,
		Zc = -0.05,
		Ped = 0.42,
		Tail = 0.26,
		Eye = 0.07,
		EyeY = 0.62,
		HeadW = 1.15,
		HeadH = 0.9,
	},
	Disc = { H = 0.74, W = 0.12, Len = 0.72, Zc = -0.04, Ped = 0.18, Tail = 0.4, Eye = 0.07, EyeY = 0.22 },
	Needle = { H = 0.1, W = 0.09, Len = 0.62, Zc = 0.06, Ped = 0.55, Tail = 0.2, Eye = 0.05, EyeY = 0.3 },
	Carp = { H = 0.36, W = 0.24, Len = 0.78, Zc = -0.06, Ped = 0.38, Tail = 0.34, Eye = 0.06, EyeY = 0.22 },
	Round = {
		H = 0.5,
		W = 0.44,
		Len = 0.72,
		Zc = -0.04,
		Ped = 0.3,
		Tail = 0.32,
		Eye = 0.06,
		EyeY = 0.3,
		HeadW = 1.12,
		HeadH = 1.06,
		HeadLen = 0.44,
	},
	Sword = { H = 0.2, W = 0.17, Len = 0.6, Zc = 0.04, Ped = 0.3, Tail = 0.36, Eye = 0.045, EyeY = 0.25 },
	Shark = { H = 0.2, W = 0.2, Len = 0.8, Zc = -0.04, Ped = 0.3, Tail = 0.36, Eye = 0.035, EyeY = 0.2 },
	Whale = { H = 0.27, W = 0.28, Len = 0.82, Zc = -0.04, Ped = 0.28, Tail = 0.4, Eye = 0.025, EyeY = -0.2 },
	Armored = { H = 0.3, W = 0.27, Len = 0.78, Zc = -0.05, Ped = 0.3, Tail = 0.34, Eye = 0.045, EyeY = 0.2 },
}

-- ===== Tiện ích =====
local function seedFor(id)
	local seed = 7
	for i = 1, #id do
		seed = (seed * 31 + string.byte(id, i)) % 2147483647
	end
	return seed
end

local function materialFor(name, fallback)
	if type(name) ~= "string" then
		return fallback
	end
	local ok, material = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and material then material else fallback
end

local function clampSize(size)
	return Vector3.new(math.max(size.X, 0.05), math.max(size.Y, 0.05), math.max(size.Z, 0.05))
end

-- Tạo một Part của cá. spec: Name, Shape ("Ball" | "Block" | "Wedge" | "Cyl"), Size, CF (trong hệ cá), Color,
-- Material, Transparency, Z, Bend, Hinge + Axis/Amp/Freq/Phase/Drive (khớp), Neon (true = phát sáng)
local function add(rig, spec)
	local shape = spec.Shape or "Ball"
	local p
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		p = Instance.new("Part")
		if shape == "Cyl" then
			p.Shape = Enum.PartType.Cylinder
		end
	end
	p.Name = spec.Name or "Part"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = spec.Shadow == true
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = clampSize(spec.Size)
	p.Color = spec.Color
	p.Material = if spec.Neon then Enum.Material.Neon else (spec.Material or rig.Skin)
	p.Transparency = spec.Transparency or 0
	if shape == "Ball" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.CFrame = rig.Root * spec.CF
	p.Parent = rig.Model
	local rec = {
		Part = p,
		Rest = spec.CF,
		Z = spec.Z or spec.CF.Position.Z,
		Bend = spec.Bend or 1,
		BaseTransparency = p.Transparency,
	}
	if spec.Hinge then
		rec.Hinge = spec.Hinge
		rec.FromHinge = spec.Hinge:Inverse() * spec.CF
		rec.Axis = spec.Axis or Vector3.zAxis
		rec.Amp = spec.Amp or 0.3
		rec.Freq = spec.Freq or 1
		rec.Phase = spec.Phase or 0
		rec.Drive = spec.Drive or "Flap"
	end
	table.insert(rig.Records, rec)
	return p, rec
end

-- Ellipsoid: { C = tâm, S = kích thước }
local function ellipsoid(center, size)
	return { C = center, S = size }
end

local function sliceFactor(e, z)
	local dz = (z - e.C.Z) / (e.S.Z / 2)
	local k = 1 - dz * dz
	return if k > 0 then math.sqrt(k) else 0
end

local function topY(e, z)
	return e.C.Y + e.S.Y / 2 * sliceFactor(e, z)
end

local function bottomY(e, z)
	return e.C.Y - e.S.Y / 2 * sliceFactor(e, z)
end

-- nửa bề rộng theo X của ellipsoid tại độ cao y, vị trí z
local function halfWidth(e, y, z)
	local dy = (y - e.C.Y) / (e.S.Y / 2)
	local dz = (z - e.C.Z) / (e.S.Z / 2)
	local k = 1 - dy * dy - dz * dz
	return if k > 0 then e.S.X / 2 * math.sqrt(k) else 0
end

-- Điểm trên bề mặt ellipsoid theo vị trí z và góc v quanh trục (0 = bên phải, 90° = lưng)
local function surfacePoint(e, z, v, inset)
	local f = sliceFactor(e, z) * (inset or 1)
	return Vector3.new(e.C.X + e.S.X / 2 * f * math.cos(v), e.C.Y + e.S.Y / 2 * f * math.sin(v), z)
end

-- Thùy vây / đuôi: ellipsoid mỏng dài `len` mọc từ `base` theo góc `a` trong mặt phẳng YZ (a > 0 chếch lên)
local function lobeCF(base, len, a)
	local dir = Vector3.new(0, math.sin(a), math.cos(a))
	return CFrame.new(base + dir * (len / 2)) * CFrame.Angles(-a, 0, 0)
end

-- Thùy nằm ngang (đuôi cá voi): góc b trong mặt phẳng XZ
local function flatLobeCF(base, len, b)
	local dir = Vector3.new(math.sin(b), 0, math.cos(b))
	return CFrame.new(base + dir * (len / 2)) * CFrame.Angles(0, b, 0)
end

-- Ống trụ nối a -> b
local function rodCF(a, b)
	return CFrame.lookAt((a + b) / 2, b) * ALONG
end

local function finMaterial(rig)
	return rig.FinNeon
end

-- ===== Mắt, miệng, răng, râu... =====
local function addEyes(rig, positions, size, eyeColor)
	local glowing = rig.Tier >= 5
	for _, info in positions do
		local position, side = info.Position, info.Side
		local eyeCF = CFrame.new(position)
		if glowing then
			add(rig, {
				Name = "Eye",
				Size = Vector3.one * size,
				CF = eyeCF,
				Color = eyeColor,
				Neon = true,
			})
			add(rig, {
				Name = "Pupil",
				Shape = "Block",
				Size = Vector3.new(size * 0.18, size * 0.62, size * 0.16),
				CF = CFrame.new(position + Vector3.new(side * size * 0.42, 0, 0)),
				Color = Color3.fromRGB(15, 10, 10),
				Material = Enum.Material.SmoothPlastic,
			})
		else
			add(rig, {
				Name = "Eye",
				Size = Vector3.one * size,
				CF = eyeCF,
				Color = WHITE,
				Material = Enum.Material.SmoothPlastic,
			})
			add(rig, {
				Name = "Pupil",
				Size = Vector3.new(size * 0.4, size * 0.6, size * 0.6),
				CF = CFrame.new(position + Vector3.new(side * size * 0.33, 0, -size * 0.05)),
				Color = eyeColor,
				Material = Enum.Material.SmoothPlastic,
			})
		end
	end
end

local function addWhiskers(rig, pairs, corner, length, thickness, droop)
	for i = 1, pairs do
		for _, side in { -1, 1 } do
			local spread = 0.35 + (i - 1) * 0.25
			local dir = Vector3.new(side * spread, -droop - (i - 1) * 0.15, 0.75 - (i - 1) * 0.2).Unit
			local base = Vector3.new(side * corner.X, corner.Y - (i - 1) * 0.02 * rig.L, corner.Z)
			local tip = base + dir * length * (1 - (i - 1) * 0.18)
			add(rig, {
				Name = "Whisker",
				Shape = "Cyl",
				Size = Vector3.new((tip - base).Magnitude, thickness, thickness),
				CF = rodCF(base, tip),
				Color = rig.Accent:Lerp(rig.Color, 0.3),
				Neon = rig.Glow >= 0.75,
				Hinge = CFrame.new(base),
				Axis = Vector3.new(0, 1, 0.4).Unit,
				Amp = 0.22,
				Freq = 0.8,
				Phase = i + side,
			})
		end
	end
end

-- Răng nanh xếp theo cung trước của ellipsoid đầu `head` tại độ cao `mouthY`, chĩa xuống
local function addFangs(rig, head, mouthY, count, size)
	local dy = (mouthY - head.C.Y) / (head.S.Y / 2)
	local k = math.sqrt(math.max(0.05, 1 - dy * dy))
	local a, c = head.S.X / 2 * k, head.S.Z / 2 * k
	for i = 1, count do
		local phi = RAD(-62 + (i - 1) / math.max(count - 1, 1) * 124)
		local position =
			Vector3.new(a * math.sin(phi), mouthY - size * 0.42, head.C.Z - c * math.cos(phi) + size * 0.2)
		add(rig, {
			Name = "Fang",
			Size = Vector3.new(size * 0.38, size, size * 0.38),
			CF = CFrame.new(position),
			Color = TOOTH,
			Material = Enum.Material.SmoothPlastic,
		})
	end
end

local function addHorns(rig, base, length, thickness, color)
	for _, side in { -1, 1 } do
		local a = base + Vector3.new(side * thickness * 1.6, 0, 0)
		local b = a + Vector3.new(side * 0.35, 0.75, 0.55).Unit * length
		add(rig, {
			Name = "Horn",
			Shape = "Cyl",
			Size = Vector3.new(length, thickness, thickness),
			CF = rodCF(a, b),
			Color = color,
			Neon = rig.Glow >= 0.9,
		})
		local mid = a:Lerp(b, 0.55)
		local c = mid + Vector3.new(side * 0.2, 0.9, -0.3).Unit * length * 0.45
		add(rig, {
			Name = "HornBranch",
			Shape = "Cyl",
			Size = Vector3.new(length * 0.45, thickness * 0.75, thickness * 0.75),
			CF = rodCF(mid, c),
			Color = color,
			Neon = rig.Glow >= 0.9,
		})
	end
end

-- Một dãy gai / bờm dọc lưng: z từ z0 tới z1, chân gai nằm trên đường topFn(z)
local function addSpineRow(rig, count, z0, z1, topFn, height, color, name, flicker)
	for i = 1, count do
		local u = if count == 1 then 0.5 else (i - 1) / (count - 1)
		local z = z0 + (z1 - z0) * u
		local h = height * (0.65 + 0.35 * math.sin(u * math.pi))
		local y = topFn(z)
		local len = math.max(0.12, (z1 - z0) / math.max(count, 1) * 0.9)
		add(rig, {
			Name = name or "Spike",
			Shape = "Wedge",
			Size = Vector3.new(math.max(0.08, rig.L * 0.012), h, len),
			CF = CFrame.new(0, y + h / 2 - h * 0.12, z),
			Color = color,
			Neon = flicker == true and rig.Glow >= 0.5,
			Material = if flicker then nil else rig.Skin,
			Transparency = if flicker then 0.15 else 0,
			Hinge = if flicker then CFrame.new(0, y, z) else nil,
			Axis = Vector3.zAxis,
			Amp = 0.18,
			Freq = 9,
			Phase = i * 1.3,
			Drive = if flicker then "Flicker" else nil,
		})
	end
end

-- ===== Đuôi =====
local function addTail(rig, base, size, style, flapAxis)
	local L = rig.L
	local color = rig.Accent:Lerp(rig.Color, 0.45)
	local neon = finMaterial(rig)
	local thick = math.max(0.08, L * 0.012)
	local function lobe(len, width, a, extra)
		local spec = {
			Name = "Tail",
			Size = Vector3.new(thick, width, len),
			CF = lobeCF(base, len, a),
			Color = (extra and extra.Color) or color,
			Neon = (extra and extra.Neon) or neon,
			Transparency = (extra and extra.Transparency) or (if neon then 0.2 else 0.05),
			Z = base.Z,
			Hinge = CFrame.new(base),
			Axis = flapAxis or Vector3.yAxis,
			Amp = (extra and extra.Amp) or 0.32,
			Freq = 1,
			Phase = (extra and extra.Phase) or -1.3,
			Drive = extra and extra.Drive,
		}
		return add(rig, spec)
	end
	if style == "Fork" then
		lobe(size * 0.75, size * 0.26, RAD(36))
		lobe(size * 0.75, size * 0.26, RAD(-36))
	elseif style == "Lunate" then
		lobe(size * 0.9, size * 0.2, RAD(52))
		lobe(size * 0.9, size * 0.2, RAD(-52))
		lobe(size * 0.25, size * 0.3, 0)
	elseif style == "Round" then
		lobe(size * 0.5, size * 0.72, 0, { Phase = -1.1 })
	elseif style == "Fan" then
		lobe(size * 0.7, size * 0.3, RAD(32))
		lobe(size * 0.7, size * 0.3, RAD(-32))
		lobe(size * 0.55, size * 0.28, 0, { Color = rig.Accent })
	elseif style == "Veil" then
		for i, a in { 26, -26, 6 } do
			lobe(size * 1.45, size * 0.36, RAD(a - 10), {
				Transparency = 0.35,
				Amp = 0.55,
				Phase = -1.6 - i * 0.4,
				Color = rig.Accent:Lerp(rig.Belly, 0.35),
			})
		end
	elseif style == "Shark" then
		lobe(size * 1.0, size * 0.22, RAD(48))
		lobe(size * 0.5, size * 0.2, RAD(-38))
	elseif style == "Fluke" then
		for _, side in { -1, 1 } do
			local len = size * 0.8
			add(rig, {
				Name = "Tail",
				Size = Vector3.new(size * 0.32, thick * 1.4, len),
				CF = flatLobeCF(base, len, side * RAD(55)),
				Color = color,
				Neon = false,
				Z = base.Z,
				Hinge = CFrame.new(base),
				Axis = Vector3.xAxis,
				Amp = 0.3,
				Freq = 1,
				Phase = -1.3,
			})
		end
	elseif style == "Flame" then
		local colors = { rig.Accent, rig.Belly, rig.Accent:Lerp(Color3.new(1, 1, 1), 0.3), rig.Color }
		for i, a in { 40, -40, 14, -14 } do
			local _, rec = lobe(size * (0.95 - (i - 1) * 0.08), size * 0.24, RAD(a), {
				Color = colors[i],
				Neon = rig.Glow >= 0.5,
				Transparency = 0.15,
				Amp = 0.4,
				Phase = -1.3 - i * 0.5,
			})
			if i == 1 then
				local fire = Instance.new("ParticleEmitter")
				fire.Name = "Flame"
				fire.Texture = FIRE_TEXTURE
				fire.LightEmission = 1
				fire.LightInfluence = 0
				fire.Color = ColorSequence.new(rig.Belly, rig.Accent)
				fire.Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, size * 0.35),
					NumberSequenceKeypoint.new(1, 0),
				})
				fire.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.25),
					NumberSequenceKeypoint.new(1, 1),
				})
				fire.Lifetime = NumberRange.new(0.35, 0.6)
				fire.Rate = 24
				fire.Speed = NumberRange.new(1, 3)
				fire.SpreadAngle = Vector2.new(30, 30)
				fire.EmissionDirection = Enum.NormalId.Back
				fire.Parent = rec.Part
			end
		end
	elseif style == "Whip" then
		local tip = base + Vector3.new(0, 0, size)
		add(rig, {
			Name = "Tail",
			Shape = "Cyl",
			Size = Vector3.new(size, L * 0.025, L * 0.025),
			CF = rodCF(base, tip),
			Color = rig.Color:Lerp(rig.Accent, 0.3),
			Z = base.Z + size * 0.5,
		})
	elseif style == "Point" then
		add(rig, {
			Name = "Tail",
			Size = Vector3.new(size * 0.18, size * 0.3, size * 0.7),
			CF = CFrame.new(base + Vector3.new(0, 0, size * 0.3)),
			Color = color,
			Neon = neon,
			Z = base.Z + size * 0.2,
		})
	end
end

-- ===== Vây lưng =====
local function addDorsal(rig, body, style, z0, z1)
	local L = rig.L
	local color = rig.Accent:Lerp(rig.Color, 0.35)
	local neon = finMaterial(rig)
	local thick = math.max(0.08, L * 0.012)
	local zm = (z0 + z1) / 2
	local top = topY(body, zm)
	if style == "Fan" then
		local h = math.max(0.3, body.S.Y * 0.3)
		local len = (z1 - z0) * 0.8
		add(rig, {
			Name = "Dorsal",
			Shape = "Wedge",
			Size = Vector3.new(thick, h, len),
			CF = CFrame.new(0, top + h / 2 - h * 0.15, zm),
			Color = color,
			Neon = neon,
			Transparency = if neon then 0.2 else 0,
			Hinge = CFrame.new(0, top, zm),
			Axis = Vector3.zAxis,
			Amp = 0.1,
			Freq = 1,
			Phase = -0.6,
		})
	elseif style == "Spiky" then
		local count = math.clamp(rig.Features.Spikes or 6, 3, 10)
		addSpineRow(rig, count, z0, z1, function(z)
			return topY(body, z) - body.S.Y * 0.04
		end, math.max(0.35, body.S.Y * 0.42), color, "Spine")
		-- màng vây mờ giữa các gai
		local h = math.max(0.25, body.S.Y * 0.26)
		add(rig, {
			Name = "Dorsal",
			Size = Vector3.new(thick * 0.7, h * 2, (z1 - z0) * 1.05),
			CF = CFrame.new(0, topY(body, zm) - body.S.Y * 0.04, zm),
			Color = rig.Accent:Lerp(rig.Belly, 0.3),
			Transparency = 0.35,
			Neon = neon,
		})
	elseif style == "Sail" then
		local h = math.max(0.6, body.S.Y * 1.2)
		add(rig, {
			Name = "Dorsal",
			Size = Vector3.new(thick, h * 2, (z1 - z0) * 1.15),
			CF = CFrame.new(0, topY(body, zm) - body.S.Y * 0.05, zm - (z1 - z0) * 0.08),
			Color = rig.Accent,
			Neon = neon,
			Transparency = 0.12,
			Hinge = CFrame.new(0, top, zm),
			Axis = Vector3.zAxis,
			Amp = 0.08,
			Freq = 1,
			Phase = -0.4,
		})
		-- tia gai trên cánh buồm
		addSpineRow(rig, 4, z0 + (z1 - z0) * 0.15, z1 - (z1 - z0) * 0.2, function(z)
			return topY(body, z)
		end, h * 0.95, rig.Accent:Lerp(Color3.new(0, 0, 0), 0.35), "SailRay")
	elseif style == "Shark" then
		local h = math.max(0.4, body.S.Y * 0.7)
		local len = (z1 - z0) * 0.7
		add(rig, {
			Name = "Dorsal",
			Shape = "Wedge",
			Size = Vector3.new(thick * 1.4, h, len),
			CF = CFrame.new(0, top + h / 2 - h * 0.12, zm),
			Color = rig.Color:Lerp(rig.Accent, 0.3),
			Neon = false,
		})
	elseif style == "Long" then
		local h = math.max(0.2, body.S.Y * 0.18)
		add(rig, {
			Name = "Dorsal",
			Size = Vector3.new(thick * 0.8, h * 2, (z1 - z0) * 1.1),
			CF = CFrame.new(0, topY(body, zm) - body.S.Y * 0.02, zm + (z1 - z0) * 0.05),
			Color = color,
			Neon = neon,
			Transparency = if neon then 0.2 else 0.05,
		})
	elseif style == "Flame" then
		addSpineRow(rig, 5, z0, z1, function(z)
			return topY(body, z) - body.S.Y * 0.05
		end, math.max(0.4, body.S.Y * 0.5), rig.Accent, "FlameFin", true)
	end
end

-- ===== Hoa văn =====
local function addPattern(rig, body, front, rng)
	local L = rig.L
	local pattern = rig.Species.Pattern or "None"
	local accent = rig.Accent
	local neon = rig.Glow >= 0.7
	local bodyLen = body.S.Z
	if pattern == "Stripe" then
		add(rig, {
			Name = "Stripe",
			Size = Vector3.new(body.S.X * 1.03, body.S.Y * 0.1, bodyLen * 0.84),
			CF = CFrame.new(body.C + Vector3.new(0, body.S.Y * 0.04, bodyLen * 0.04)),
			Color = accent,
			Neon = neon,
		})
	elseif pattern == "Bands" then
		for i = 1, 4 do
			local z = front + bodyLen * (0.3 + (i - 1) * 0.15)
			local f = sliceFactor(body, z)
			add(rig, {
				Name = "Band",
				Size = Vector3.new(body.S.X * f * 1.04, body.S.Y * f * 1.04, math.max(0.1, L * 0.045)),
				CF = CFrame.new(0, body.C.Y, z),
				Color = accent,
				Neon = neon,
			})
		end
	elseif pattern == "Spots" or pattern == "Stars" then
		local count = if pattern == "Stars" then 16 else 10
		for _ = 1, count do
			local z = front + bodyLen * (0.18 + rng:NextNumber() * 0.65)
			local v = RAD(20 + rng:NextNumber() * 140)
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			local point = surfacePoint(body, z, v, 0.96)
			point = Vector3.new(point.X * side, point.Y, point.Z)
			local s = L
				* (
					if pattern == "Stars"
						then 0.012 + rng:NextNumber() * 0.018
						else 0.035 + rng:NextNumber() * 0.03
				)
			add(rig, {
				Name = if pattern == "Stars" then "Star" else "Spot",
				Size = Vector3.one * math.max(0.12, s),
				CF = CFrame.new(point),
				Color = accent,
				Neon = neon or pattern == "Stars",
			})
		end
	elseif pattern == "Patches" then
		for i = 1, 3 do
			local z = front + bodyLen * (0.22 + (i - 1) * 0.24)
			local f = sliceFactor(body, z)
			local dx = (rng:NextNumber() - 0.5) * body.S.X * 0.3
			add(rig, {
				Name = "Patch",
				Size = Vector3.new(body.S.X * 0.85 * f, body.S.Y * 0.62 * f, bodyLen * 0.2),
				CF = CFrame.new(dx, body.C.Y + body.S.Y * 0.2 * f, z),
				Color = accent,
				Neon = neon,
			})
		end
	elseif pattern == "Scales" then
		-- đường bên lấp lánh: các vảy hình thoi dọc thân
		for i = 1, 6 do
			local z = front + bodyLen * (0.22 + (i - 1) * 0.11)
			for _, side in { -1, 1 } do
				local x = halfWidth(body, body.C.Y + body.S.Y * 0.08, z) * side
				local s = math.max(0.12, L * 0.035)
				add(rig, {
					Name = "Scale",
					Shape = "Block",
					Size = Vector3.new(s * 0.3, s, s),
					CF = CFrame.new(x, body.C.Y + body.S.Y * 0.08, z) * CFrame.Angles(RAD(45), 0, 0),
					Color = accent:Lerp(Color3.new(1, 1, 1), 0.25),
					Neon = rig.Glow >= 0.5,
				})
			end
		end
	elseif pattern == "Grooves" then
		for i = -2, 2 do
			add(rig, {
				Name = "Groove",
				Size = Vector3.new(math.max(0.1, L * 0.012), math.max(0.1, L * 0.012), bodyLen * 0.38),
				CF = CFrame.new(
					i * body.S.X * 0.1,
					bottomY(body, front + bodyLen * 0.3) + L * 0.008,
					front + bodyLen * 0.3
				),
				Color = rig.Belly:Lerp(rig.Accent, 0.6),
				Neon = neon,
			})
		end
	end
end

-- ===== Hiệu ứng theo độ hiếm =====
local function addRarityEffects(rig)
	local tier = rig.Tier
	local rarityColor = rig.RarityColor
	local body = rig.Body
	-- Quả cầu tụ lực ở miệng (FishVisuals bật khi cá gồng đòn)
	local charge = add(rig, {
		Name = "Charge",
		Size = Vector3.one * math.max(0.6, rig.L * 0.09),
		CF = CFrame.new(rig.Mouth + Vector3.new(0, 0, -rig.L * 0.04)),
		Color = rarityColor,
		Neon = true,
		Transparency = 1,
	})
	rig.Charge = charge
	local chargeLight = Instance.new("PointLight")
	chargeLight.Name = "ChargeLight"
	chargeLight.Range = 8 + rig.L * 0.5
	chargeLight.Brightness = 0
	chargeLight.Shadows = false
	chargeLight.Color = rarityColor
	chargeLight.Parent = charge
	rig.ChargeLight = chargeLight

	if tier >= 5 then
		local light = Instance.new("PointLight")
		light.Name = "RarityLight"
		light.Color = rarityColor:Lerp(rig.Accent, 0.35)
		light.Range = 6 + tier * 1.6 + rig.L * 0.4
		light.Brightness = 0.5 + tier * 0.18
		light.Shadows = false
		light.Parent = body
		rig.Light = light
		rig.LightBrightness = light.Brightness

		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Name = "Sparkles"
		sparkles.Texture = SPARKLE_TEXTURE
		sparkles.Color = ColorSequence.new(rarityColor, rig.Accent)
		sparkles.LightEmission = 1
		sparkles.LightInfluence = 0
		sparkles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25 + rig.L * 0.02),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparkles.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		sparkles.Lifetime = NumberRange.new(1, 1.8)
		sparkles.Rate = 3 + tier * 1.5
		sparkles.Speed = NumberRange.new(0.4, 1.4)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.RotSpeed = NumberRange.new(-120, 120)
		sparkles.Drag = 1
		sparkles.Parent = body
	end

	if tier >= 8 then
		-- Khí xoáy: các luồng sáng quay quanh thân cá
		rig.Orbits = {}
		local radius = math.max(rig.BodySize.X, rig.BodySize.Y) * 0.75 + 0.6
		local count = if tier >= 10 then 4 else 3
		for i = 1, count do
			local wisp = add(rig, {
				Name = "Wisp",
				Size = Vector3.new(0.25, 0.25, math.max(0.8, rig.L * 0.08)),
				CF = CFrame.new(0, radius, 0),
				Color = if i % 2 == 0 then rig.Accent else rarityColor,
				Neon = true,
				Transparency = 0.2,
				Bend = 0,
			})
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(0.15, 0, 0)
			a0.Parent = wisp
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(-0.15, 0, 0)
			a1.Parent = wisp
			local trail = Instance.new("Trail")
			trail.Attachment0 = a0
			trail.Attachment1 = a1
			trail.Color = ColorSequence.new(rarityColor, rig.Accent)
			trail.Transparency = NumberSequence.new(0.2, 1)
			trail.Lifetime = 0.45
			trail.LightEmission = 1
			trail.FaceCamera = true
			trail.WidthScale = NumberSequence.new(1, 0.2)
			trail.Parent = wisp
			local rec = rig.Records[#rig.Records]
			rec.Orbit = {
				Radius = radius * (0.9 + (i % 2) * 0.25),
				Speed = 2.2 + i * 0.35,
				Phase = i * (math.pi * 2 / count),
				Tilt = RAD(-25 + i * 17),
				Span = rig.L * 0.32,
			}
			table.insert(rig.Orbits, rec)
		end
	end

	if tier >= 10 then
		local prism = Instance.new("ParticleEmitter")
		prism.Name = "Prism"
		prism.Texture = SPARKLE_TEXTURE
		prism.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
			ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 190, 70)),
			ColorSequenceKeypoint.new(0.4, Color3.fromRGB(250, 255, 110)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(90, 255, 160)),
			ColorSequenceKeypoint.new(0.8, Color3.fromRGB(90, 170, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(210, 110, 255)),
		})
		prism.LightEmission = 1
		prism.LightInfluence = 0
		prism.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(0.5, 0.9),
			NumberSequenceKeypoint.new(1, 0),
		})
		prism.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		prism.Lifetime = NumberRange.new(1.4, 2.4)
		prism.Rate = 16
		prism.Speed = NumberRange.new(1, 2.5)
		prism.SpreadAngle = Vector2.new(180, 180)
		prism.RotSpeed = NumberRange.new(-200, 200)
		prism.Drag = 0.6
		prism.Parent = body
	end
end

-- ===== Các dáng thân =====
local BUILDERS = {}

-- Cá "chuẩn": thân ellipsoid + bụng + cuống đuôi + đầu + vây + đuôi (đa số loài)
local function buildStandard(rig)
	local sp = rig.Species
	local L = rig.L
	local features = rig.Features
	local prof = PROFILES[sp.Body] or PROFILES.Slim
	local H, W = prof.H * L, prof.W * L
	local bodyLen = prof.Len * L
	local zc = prof.Zc * L
	local body = ellipsoid(Vector3.new(0, 0, zc), Vector3.new(W, H, bodyLen))
	local front = zc - bodyLen / 2
	rig.BodySize = body.S

	rig.Body =
		add(rig, { Name = "Body", Size = body.S, CF = CFrame.new(body.C), Color = sp.Color, Shadow = true })
	add(rig, {
		Name = "Belly",
		Size = Vector3.new(W * 0.96, H * 0.62, bodyLen * 0.97),
		CF = CFrame.new(0, -H * 0.2, zc),
		Color = sp.Belly,
	})
	-- Cuống đuôi
	local pedLen = 0.32 * L
	local pedZ = 0.3 * L
	add(rig, {
		Name = "Peduncle",
		Size = Vector3.new(W * 0.42, H * prof.Ped * 1.15, pedLen),
		CF = CFrame.new(0, 0, pedZ),
		Color = sp.Color,
	})
	-- Đầu
	local headLen = (prof.HeadLen or 0.34) * L
	local headZ = front + headLen / 2 - 0.01 * L
	local head = ellipsoid(
		Vector3.new(0, 0, headZ),
		Vector3.new(W * 0.92 * (prof.HeadW or 1), H * 0.86 * (prof.HeadH or 1), headLen)
	)
	if sp.Body == "Shark" then
		head = ellipsoid(
			Vector3.new(0, H * 0.02, headZ - 0.02 * L),
			Vector3.new(W * 0.82, H * 0.78, headLen * 1.1)
		)
	end
	rig.Head = add(rig, { Name = "Head", Size = head.S, CF = CFrame.new(head.C), Color = sp.Color })
	local headFront = head.C.Z - head.S.Z / 2
	rig.Front = math.min(front, headFront)

	-- Miệng (viền môi tối lộ ra hai bên má và mũi) + hàm dưới
	local bigMouth = features.BigMouth == true
	local mouthY = if sp.Body == "Shark" then -H * 0.26 else -H * 0.08
	local mouthZ = if sp.Body == "Shark" then headFront + 0.12 * L else headFront + 0.05 * L
	local lipHalf = math.max(halfWidth(head, mouthY, mouthZ), halfWidth(body, mouthY, mouthZ))
	local mouthW = lipHalf * 2 * 1.06 + 0.06
	rig.Mouth = Vector3.new(0, mouthY, mouthZ - 0.06 * L)
	if sp.Body == "Whale" then
		add(rig, {
			Name = "MouthLine",
			Size = Vector3.new(W * 1.0, math.max(0.1, H * 0.04), 0.3 * L),
			CF = CFrame.new(0, -H * 0.12, headFront + 0.17 * L),
			Color = MOUTH,
		})
	else
		add(rig, {
			Name = "Mouth",
			Size = Vector3.new(
				mouthW,
				H * (if bigMouth then 0.13 else 0.065),
				(if bigMouth then 0.16 else 0.12) * L
			),
			CF = CFrame.new(0, mouthY, mouthZ),
			Color = MOUTH,
			Material = Enum.Material.SmoothPlastic,
		})
	end
	add(rig, {
		Name = "Jaw",
		Size = Vector3.new(
			mouthW * 0.9,
			H * (if bigMouth then 0.2 else 0.13),
			(if bigMouth then 0.2 else 0.15) * L
		),
		CF = CFrame.new(0, mouthY - H * (if bigMouth then 0.1 else 0.065), mouthZ + 0.02 * L),
		Color = sp.Belly,
		Hinge = CFrame.new(0, mouthY, mouthZ + 0.09 * L),
		Axis = Vector3.xAxis,
		Amp = if bigMouth then 0.6 else 0.45,
		Drive = "Jaw",
	})
	if features.Fangs then
		addFangs(
			rig,
			head,
			mouthY,
			if bigMouth then 7 else 5,
			math.max(0.15, L * (if bigMouth then 0.045 else 0.032))
		)
	end

	-- Mỏ / đầu đặc biệt
	if sp.Body == "Sword" then
		local tip = Vector3.new(0, H * 0.02, -0.5 * L)
		local root = Vector3.new(0, H * 0.02, headFront + 0.04 * L)
		add(rig, {
			Name = "Bill",
			Shape = "Cyl",
			Size = Vector3.new((tip - root).Magnitude, math.max(0.12, L * 0.03), math.max(0.12, L * 0.03)),
			CF = rodCF(root, tip),
			Color = sp.Color:Lerp(rig.Accent, 0.2),
		})
		rig.Front = -0.5 * L
	elseif sp.Body == "Needle" then
		for _, dy in { 0.02, -0.03 } do
			local tip = Vector3.new(0, H * dy, -0.5 * L)
			local root = Vector3.new(0, H * dy, headFront + 0.03 * L)
			add(rig, {
				Name = "Beak",
				Shape = "Cyl",
				Size = Vector3.new(
					(tip - root).Magnitude,
					math.max(0.08, L * 0.016),
					math.max(0.08, L * 0.016)
				),
				CF = rodCF(root, tip),
				Color = sp.Color:Lerp(rig.Accent, 0.4),
			})
		end
		rig.Front = -0.5 * L
	end
	if features.Hammer then
		add(rig, {
			Name = "Hammer",
			Size = Vector3.new(W * 2.6, H * 0.34, 0.13 * L),
			CF = CFrame.new(0, H * 0.06, headFront + 0.06 * L),
			Color = sp.Color,
		})
	end
	if features.Plates then
		local plateColor = sp.Color:Lerp(rig.Accent, 0.5)
		-- Mũ giáp hộp chỉ cho cá giáp cổ đại (placoderm); loài khác chỉ có giáp lưng
		if sp.Body == "Armored" or features.Beak == true then
			add(rig, {
				Name = "Helmet",
				Shape = "Block",
				Size = Vector3.new(head.S.X * 1.04, head.S.Y * 0.78, head.S.Z * 0.78),
				CF = CFrame.new(0, H * 0.06, headZ + head.S.Z * 0.06),
				Color = plateColor,
				Material = rig.Skin,
			})
		end
		for i = 1, 4 do
			local z = front + bodyLen * (0.42 + (i - 1) * 0.12)
			add(rig, {
				Name = "Plate",
				Shape = "Block",
				Size = Vector3.new(
					W * 0.7 * sliceFactor(body, z) + 0.2,
					math.max(0.15, L * 0.03),
					bodyLen * 0.1
				),
				CF = CFrame.new(0, topY(body, z) - L * 0.012, z) * CFrame.Angles(RAD(-6), 0, 0),
				Color = plateColor:Lerp(sp.Color, 0.3),
				Material = rig.Skin,
			})
		end
	end
	if features.Beak then
		add(rig, {
			Name = "Beak",
			Shape = "Wedge",
			Size = Vector3.new(W * 0.5, H * 0.32, 0.16 * L),
			CF = CFrame.new(0, -H * 0.04, headFront - 0.02 * L) * CFrame.Angles(0, math.pi, 0),
			Color = rig.Accent,
			Material = rig.Skin,
		})
		rig.Front = math.min(rig.Front, headFront - 0.1 * L)
	end

	-- Mắt
	local eyeSize = math.max(0.28, prof.Eye * L * (if features.BigEyes then 1.5 else 1))
	local eyeZ = headFront + (if sp.Body == "Round" then 0.15 else 0.1) * L
	local eyeY = head.C.Y + head.S.Y / 2 * prof.EyeY
	if sp.Body == "Whale" then
		eyeZ = headFront + 0.24 * L
	end
	local eyePositions = {}
	if features.Hammer then
		for _, side in { -1, 1 } do
			table.insert(eyePositions, {
				Position = Vector3.new(side * W * 1.28, H * 0.06, headFront + 0.06 * L),
				Side = side,
			})
		end
	else
		local x = math.max(halfWidth(head, eyeY, eyeZ), halfWidth(body, eyeY, eyeZ)) - eyeSize * 0.12
		for _, side in { -1, 1 } do
			table.insert(eyePositions, { Position = Vector3.new(side * x, eyeY, eyeZ), Side = side })
		end
	end
	addEyes(rig, eyePositions, eyeSize, sp.EyeColor)

	-- Vây ngực
	local finColor = rig.Accent:Lerp(sp.Color, 0.4)
	local finZ = headFront + 0.3 * L
	local finY = -H * 0.16
	local stiffFins = sp.Body == "Whale" or sp.Body == "Shark"
	local pectoralLen = (if sp.Body == "Whale" then 0.3 elseif sp.Body == "Shark" then 0.24 else 0.13) * L
	local pectoralColor = if stiffFins
		then sp.Color:Lerp(rig.Accent, 0.15)
		else sp.Color:Lerp(rig.Accent, 0.3):Lerp(Color3.new(1, 1, 1), 0.2)
	local pectoralRoll = if sp.Body == "Whale" or sp.Body == "Shark" then 58 else 32
	for _, side in { -1, 1 } do
		local x = halfWidth(body, finY, finZ) * side
		local hinge = CFrame.new(x, finY, finZ)
		local lobeFin = features.LobeFins == true
		add(rig, {
			Name = "Pectoral",
			Size = Vector3.new(
				math.max(0.08, L * (if lobeFin then 0.05 else 0.014)),
				pectoralLen * (if lobeFin then 0.45 else 0.55),
				pectoralLen
			),
			CF = hinge
				* CFrame.Angles(0, side * RAD(28), -side * RAD(pectoralRoll))
				* CFrame.new(side * pectoralLen * 0.12, 0, pectoralLen * 0.42),
			Color = if lobeFin then sp.Color:Lerp(rig.Accent, 0.25) else pectoralColor,
			Neon = finMaterial(rig) and not lobeFin and not stiffFins,
			Transparency = if lobeFin or stiffFins then 0 else 0.3,
			Hinge = hinge,
			Axis = Vector3.zAxis,
			Amp = side * (if sp.Body == "Whale" or sp.Body == "Shark" then 0.12 else 0.35),
			Freq = 1.3,
			Phase = if side > 0 then 0 else math.pi,
		})
	end
	-- Vây bụng + vây hậu môn
	if sp.Body ~= "Whale" then
		local analZ = zc + bodyLen * 0.3
		add(rig, {
			Name = "Anal",
			Size = Vector3.new(math.max(0.08, L * 0.012), H * 0.4, bodyLen * 0.2),
			CF = CFrame.new(0, bottomY(body, analZ) + H * 0.02, analZ),
			Color = finColor,
			Neon = finMaterial(rig),
			Transparency = if finMaterial(rig) then 0.2 else 0,
		})
	end
	if features.Finlets then
		for i = 1, 4 do
			local z = 0.18 * L + (i - 1) * 0.055 * L
			for _, dir in { 1, -1 } do
				local s = math.max(0.12, L * 0.03)
				add(rig, {
					Name = "Finlet",
					Shape = "Wedge",
					Size = Vector3.new(math.max(0.06, L * 0.008), s, s),
					CF = CFrame.new(0, dir * H * prof.Ped * 0.55, z)
						* CFrame.Angles(if dir > 0 then 0 else math.pi, 0, 0),
					Color = rig.Accent,
					Neon = finMaterial(rig),
				})
			end
		end
	end
	if features.Gills then
		for i = 1, 3 do
			local z = headFront + (0.22 + i * 0.035) * L
			for _, side in { -1, 1 } do
				local x = halfWidth(body, 0, z) * side * 1.0
				add(rig, {
					Name = "Gill",
					Shape = "Block",
					Size = Vector3.new(math.max(0.06, L * 0.006), H * 0.42, math.max(0.08, L * 0.01)),
					CF = CFrame.new(x, -H * 0.02, z),
					Color = sp.Color:Lerp(Color3.new(0, 0, 0), 0.5),
					Material = Enum.Material.SmoothPlastic,
				})
			end
		end
	end

	-- Vây lưng
	local dorsalZ0 = front + bodyLen * (if sp.Dorsal == "Long" then 0.3 else 0.36)
	local dorsalZ1 = front + bodyLen * (if sp.Dorsal == "Long" or sp.Dorsal == "Sail" then 0.92 else 0.66)
	addDorsal(rig, body, sp.Dorsal or "Fan", dorsalZ0, dorsalZ1)
	if (features.Spikes or 0) > 0 and sp.Dorsal ~= "Spiky" and sp.Body ~= "Puffer" then
		addSpineRow(rig, features.Spikes, front + bodyLen * 0.2, front + bodyLen * 0.8, function(z)
			return topY(body, z)
		end, math.max(0.3, H * 0.25), rig.Accent, "Spike")
	end

	-- Đuôi
	local tailBase = Vector3.new(0, 0, 0.43 * L)
	local tailFlap = if sp.Body == "Whale" then Vector3.xAxis else Vector3.yAxis
	addTail(rig, tailBase, prof.Tail * L, sp.Tail or "Fork", tailFlap)

	-- Râu, sừng, bờm, đèn mồi, hà
	if (features.Whiskers or 0) > 0 then
		local corner = Vector3.new(lipHalf * 0.85, mouthY, mouthZ + 0.03 * L)
		local droop = if sp.Body == "Bottom" then 0.5 else 0.15
		local length = (
			if sp.Body == "Bottom" then 0.34 elseif sp.Body == "Carp" or sp.Body == "Round" then 0.17 else 0.24
		) * L
		addWhiskers(rig, features.Whiskers, corner, length, math.max(0.07, L * 0.01), droop)
	end
	if features.Horns then
		addHorns(
			rig,
			Vector3.new(0, topY(head, headZ) - H * 0.05, headZ),
			0.2 * L,
			math.max(0.1, L * 0.016),
			rig.Accent
		)
	end
	if features.Mane then
		addSpineRow(rig, 5, headZ, headZ + 0.22 * L, function(z)
			return math.max(topY(head, z), topY(body, z)) - H * 0.06
		end, H * 0.42, rig.Accent:Lerp(rig.Belly, 0.25), "Mane", true)
	end
	if features.Lure then
		local base = Vector3.new(0, topY(head, headZ) - H * 0.04, headZ - 0.04 * L)
		local bend = base + Vector3.new(0, 0.18 * L, -0.08 * L)
		local tip = bend + Vector3.new(0, -0.02 * L, -0.12 * L)
		local hinge = CFrame.new(base)
		for _, segment in { { base, bend }, { bend, tip } } do
			add(rig, {
				Name = "LureStalk",
				Shape = "Cyl",
				Size = Vector3.new(
					(segment[2] - segment[1]).Magnitude,
					math.max(0.08, L * 0.012),
					math.max(0.08, L * 0.012)
				),
				CF = rodCF(segment[1], segment[2]),
				Color = sp.Color:Lerp(rig.Accent, 0.2),
				Hinge = hinge,
				Axis = Vector3.xAxis,
				Amp = 0.12,
				Freq = 0.7,
			})
		end
		local bulb = add(rig, {
			Name = "Lure",
			Size = Vector3.one * math.max(0.4, L * 0.06),
			CF = CFrame.new(tip),
			Color = rig.Accent,
			Neon = true,
			Hinge = hinge,
			Axis = Vector3.xAxis,
			Amp = 0.12,
			Freq = 0.7,
		})
		local light = Instance.new("PointLight")
		light.Color = rig.Accent
		light.Range = 10 + L * 0.5
		light.Brightness = 1.5
		light.Shadows = false
		light.Parent = bulb
	end
	if features.Barnacles then
		for _ = 1, 7 do
			local z = front + bodyLen * (0.1 + rig.Rng:NextNumber() * 0.5)
			local v = RAD(35 + rig.Rng:NextNumber() * 110)
			local p = surfacePoint(body, z, v, 0.97)
			local side = if rig.Rng:NextNumber() < 0.5 then -1 else 1
			add(rig, {
				Name = "Barnacle",
				Size = Vector3.one * math.max(0.15, L * (0.025 + rig.Rng:NextNumber() * 0.02)),
				CF = CFrame.new(p.X * side, p.Y, p.Z),
				Color = BARNACLE,
				Material = Enum.Material.Slate,
			})
		end
	end

	addPattern(rig, body, front, rig.Rng)
end

for _, body in { "Slim", "Torpedo", "Deep", "Bottom", "Disc", "Needle", "Carp", "Round", "Sword", "Shark" } do
	BUILDERS[body] = buildStandard
end
BUILDERS.Armored = buildStandard

function BUILDERS.Whale(rig)
	buildStandard(rig)
	rig.Mode = "Vertical"
	rig.Amp = 0.045
	rig.K = 0.6
end

-- Cá đuối: thân dẹt + hai cánh vỗ + đuôi roi
function BUILDERS.Ray(rig)
	local sp = rig.Species
	local L = rig.L
	local zc = -0.2 * L
	local core = ellipsoid(Vector3.new(0, 0, zc), Vector3.new(0.34 * L, 0.11 * L, 0.58 * L))
	rig.BodySize = Vector3.new(0.8 * L, 0.11 * L, 0.58 * L)
	rig.Front = zc - core.S.Z / 2
	rig.Body = add(
		rig,
		{ Name = "Body", Size = core.S, CF = CFrame.new(core.C), Color = sp.Color, Shadow = true, Bend = 0 }
	)
	add(rig, {
		Name = "Belly",
		Size = Vector3.new(core.S.X * 0.95, core.S.Y * 0.6, core.S.Z * 0.95),
		CF = CFrame.new(0, -core.S.Y * 0.22, zc),
		Color = sp.Belly,
		Bend = 0,
	})
	rig.Head = add(rig, {
		Name = "Head",
		Size = Vector3.new(0.2 * L, 0.09 * L, 0.16 * L),
		CF = CFrame.new(0, 0.005 * L, rig.Front + 0.08 * L),
		Color = sp.Color,
		Bend = 0,
	})
	rig.Mouth = Vector3.new(0, -0.04 * L, rig.Front + 0.08 * L)
	add(rig, {
		Name = "Mouth",
		Size = Vector3.new(0.08 * L, 0.015 * L + 0.05, 0.03 * L),
		CF = CFrame.new(rig.Mouth),
		Color = MOUTH,
		Bend = 0,
	})
	for _, side in { -1, 1 } do
		local hinge = CFrame.new(side * 0.1 * L, 0, zc)
		local wingCF = hinge * CFrame.new(side * 0.16 * L, 0, 0.02 * L) * CFrame.Angles(0, side * RAD(8), 0)
		add(rig, {
			Name = "Wing",
			Size = Vector3.new(0.46 * L, 0.06 * L, 0.56 * L),
			CF = wingCF,
			Color = sp.Color,
			Hinge = hinge,
			Axis = Vector3.zAxis,
			Amp = -side * 0.32,
			Freq = 1,
			Bend = 0,
		})
		add(rig, {
			Name = "WingBelly",
			Size = Vector3.new(0.44 * L, 0.04 * L, 0.53 * L),
			CF = wingCF * CFrame.new(0, -0.012 * L, 0),
			Color = sp.Belly,
			Hinge = hinge,
			Axis = Vector3.zAxis,
			Amp = -side * 0.32,
			Freq = 1,
			Bend = 0,
		})
		-- đốm trên cánh, vỗ cùng cánh
		for j = 1, 3 do
			local spot = hinge * CFrame.new(side * (0.1 + j * 0.07) * L, 0.022 * L, (j - 2) * 0.08 * L)
			add(rig, {
				Name = "Spot",
				Size = Vector3.new(0.05 * L, 0.02 * L + 0.05, 0.05 * L),
				CF = spot,
				Color = rig.Accent,
				Neon = rig.Glow >= 0.7,
				Hinge = hinge,
				Axis = Vector3.zAxis,
				Amp = -side * 0.32,
				Freq = 1,
				Bend = 0,
			})
		end
	end
	addEyes(rig, {
		{ Position = Vector3.new(-0.07 * L, 0.05 * L, rig.Front + 0.12 * L), Side = -1 },
		{ Position = Vector3.new(0.07 * L, 0.05 * L, rig.Front + 0.12 * L), Side = 1 },
	}, math.max(0.25, 0.04 * L), sp.EyeColor)
	-- Đuôi roi + gai độc
	local base = Vector3.new(0, 0, zc + core.S.Z / 2 - 0.02 * L)
	addTail(rig, base, 0.5 * L, "Whip")
	add(rig, {
		Name = "Stinger",
		Shape = "Wedge",
		Size = Vector3.new(0.06 * L + 0.05, 0.05 * L, 0.12 * L),
		CF = CFrame.new(0, 0.03 * L, base.Z + 0.12 * L) * CFrame.Angles(0, math.pi, 0),
		Color = rig.Accent,
		Neon = rig.Glow >= 0.5,
	})
	rig.Mode = "Ray"
end

-- Mực khổng lồ: thân ống + vây đuôi + 8 tay + 2 xúc tu dài vươn về phía trước
function BUILDERS.Squid(rig)
	local sp = rig.Species
	local L = rig.L
	local mantle = ellipsoid(Vector3.new(0, 0, 0.2 * L), Vector3.new(0.26 * L, 0.25 * L, 0.56 * L))
	rig.BodySize = mantle.S
	rig.Body = add(
		rig,
		{ Name = "Body", Size = mantle.S, CF = CFrame.new(mantle.C), Color = sp.Color, Shadow = true }
	)
	add(rig, {
		Name = "Belly",
		Size = Vector3.new(mantle.S.X * 0.95, mantle.S.Y * 0.62, mantle.S.Z * 0.96),
		CF = CFrame.new(0, -mantle.S.Y * 0.2, mantle.C.Z),
		Color = sp.Belly,
	})
	for _, side in { -1, 1 } do
		local hinge = CFrame.new(side * 0.03 * L, 0, 0.42 * L)
		add(rig, {
			Name = "MantleFin",
			Size = Vector3.new(0.22 * L, 0.025 * L + 0.05, 0.16 * L),
			CF = hinge * CFrame.new(side * 0.09 * L, 0, 0) * CFrame.Angles(0, side * RAD(20), 0),
			Color = rig.Accent:Lerp(sp.Color, 0.5),
			Neon = finMaterial(rig),
			Hinge = hinge,
			Axis = Vector3.zAxis,
			Amp = -side * 0.35,
			Freq = 1.2,
		})
	end
	local headZ = -0.1 * L
	rig.Head = add(rig, {
		Name = "Head",
		Size = Vector3.new(0.21 * L, 0.2 * L, 0.18 * L),
		CF = CFrame.new(0, 0, headZ),
		Color = sp.Color,
	})
	addEyes(rig, {
		{ Position = Vector3.new(-0.095 * L, 0.025 * L, headZ), Side = -1 },
		{ Position = Vector3.new(0.095 * L, 0.025 * L, headZ), Side = 1 },
	}, math.max(0.35, 0.075 * L), sp.EyeColor)
	local ringZ = -0.18 * L
	rig.Mouth = Vector3.new(0, 0, ringZ)
	rig.Front = -0.5 * L
	-- 8 tay quanh miệng: mỗi tay 2 đốt, đốt ngoài lượn mạnh hơn
	for i = 0, 7 do
		local a = i * math.pi / 4
		local radial = Vector3.new(math.cos(a), math.sin(a), 0)
		local dir = (radial * 0.28 + Vector3.new(0, 0, -1)).Unit
		local base = Vector3.new(0, 0, ringZ) + radial * 0.06 * L
		local mid = base + dir * 0.15 * L
		local tip = mid + (radial * 0.12 + Vector3.new(0, 0, -1)).Unit * 0.13 * L
		local axis = radial:Cross(dir).Unit
		add(rig, {
			Name = "Arm",
			Shape = "Cyl",
			Size = Vector3.new(0.15 * L, 0.04 * L, 0.04 * L),
			CF = rodCF(base, mid),
			Color = sp.Color,
			Hinge = CFrame.new(base),
			Axis = axis,
			Amp = 0.12,
			Freq = 1.4,
			Phase = i * 0.8,
			Bend = 0.4,
		})
		add(rig, {
			Name = "ArmTip",
			Shape = "Cyl",
			Size = Vector3.new(0.13 * L, 0.028 * L, 0.028 * L),
			CF = rodCF(mid, tip),
			Color = rig.Accent:Lerp(sp.Color, 0.4),
			Hinge = CFrame.new(mid),
			Axis = axis,
			Amp = 0.38,
			Freq = 1.4,
			Phase = i * 0.8 - 0.9,
			Bend = 0.4,
		})
	end
	-- 2 xúc tu dài có chùy
	for _, side in { -1, 1 } do
		local base = Vector3.new(side * 0.04 * L, -0.02 * L, ringZ)
		local mid = base + Vector3.new(side * 0.06, -0.02, -1).Unit * 0.2 * L
		local tip = mid + Vector3.new(side * 0.1, 0.05, -1).Unit * 0.14 * L
		local axis = Vector3.yAxis
		add(rig, {
			Name = "Tentacle",
			Shape = "Cyl",
			Size = Vector3.new(0.2 * L, 0.025 * L, 0.025 * L),
			CF = rodCF(base, mid),
			Color = sp.Color,
			Hinge = CFrame.new(base),
			Axis = axis,
			Amp = 0.1 * side,
			Freq = 0.9,
			Phase = side,
			Bend = 0.4,
		})
		add(rig, {
			Name = "Club",
			Size = Vector3.new(0.05 * L, 0.04 * L, 0.12 * L),
			CF = CFrame.new(tip),
			Color = rig.Accent,
			Neon = rig.Glow >= 0.4,
			Hinge = CFrame.new(mid),
			Axis = axis,
			Amp = 0.3 * side,
			Freq = 0.9,
			Phase = side - 0.8,
			Bend = 0.4,
		})
	end
	-- Đốm sắc tố trên thân
	for _ = 1, 8 do
		local z = mantle.C.Z + (rig.Rng:NextNumber() - 0.5) * mantle.S.Z * 0.7
		local v = RAD(25 + rig.Rng:NextNumber() * 130)
		local p = surfacePoint(mantle, z, v, 0.96)
		local side = if rig.Rng:NextNumber() < 0.5 then -1 else 1
		add(rig, {
			Name = "Spot",
			Size = Vector3.one * math.max(0.15, 0.03 * L),
			CF = CFrame.new(p.X * side, p.Y, p.Z),
			Color = rig.Accent,
			Neon = rig.Glow >= 0.4,
		})
	end
	rig.Mode = "Squid"
end

-- Cá nóc: quả cầu gai
function BUILDERS.Puffer(rig)
	local sp = rig.Species
	local L = rig.L
	local body = ellipsoid(Vector3.new(0, 0, -0.02 * L), Vector3.new(0.62 * L, 0.58 * L, 0.66 * L))
	rig.BodySize = body.S
	rig.Front = body.C.Z - body.S.Z / 2
	rig.Body =
		add(rig, { Name = "Body", Size = body.S, CF = CFrame.new(body.C), Color = sp.Color, Shadow = true })
	add(rig, {
		Name = "Belly",
		Size = Vector3.new(body.S.X * 0.96, body.S.Y * 0.6, body.S.Z * 0.96),
		CF = CFrame.new(0, -body.S.Y * 0.2, body.C.Z),
		Color = sp.Belly,
	})
	rig.Head = add(rig, {
		Name = "Head",
		Size = Vector3.new(0.3 * L, 0.26 * L, 0.2 * L),
		CF = CFrame.new(0, 0, rig.Front + 0.1 * L),
		Color = sp.Color,
	})
	rig.Mouth = Vector3.new(0, -0.05 * L, rig.Front + 0.01 * L)
	add(rig, {
		Name = "Mouth",
		Size = Vector3.new(0.1 * L, 0.07 * L, 0.06 * L),
		CF = CFrame.new(rig.Mouth),
		Color = WHITE,
	})
	-- Gai phân bố đều (xoắn Fibonacci), bỏ vùng mặt
	local count = math.clamp(rig.Features.Spikes or 16, 8, 24)
	local golden = math.pi * (3 - math.sqrt(5))
	local placed = 0
	for i = 0, count * 2 do
		if placed >= count then
			break
		end
		local y = 1 - (i + 0.5) / (count * 2 + 1) * 2
		local r = math.sqrt(1 - y * y)
		local theta = golden * i
		local n = Vector3.new(math.cos(theta) * r, y, math.sin(theta) * r)
		if n.Z > -0.55 then
			placed += 1
			local base = body.C
				+ Vector3.new(n.X * body.S.X / 2, n.Y * body.S.Y / 2, n.Z * body.S.Z / 2) * 0.92
			local tip = base + n * 0.13 * L
			add(rig, {
				Name = "Spike",
				Shape = "Cyl",
				Size = Vector3.new(0.13 * L, math.max(0.07, 0.02 * L), math.max(0.07, 0.02 * L)),
				CF = rodCF(base, tip),
				Color = rig.Accent:Lerp(sp.Belly, 0.3),
				Neon = rig.Glow >= 0.6,
			})
		end
	end
	addEyes(rig, {
		{ Position = Vector3.new(-0.2 * L, 0.1 * L, rig.Front + 0.14 * L), Side = -1 },
		{ Position = Vector3.new(0.2 * L, 0.1 * L, rig.Front + 0.14 * L), Side = 1 },
	}, math.max(0.3, 0.11 * L), sp.EyeColor)
	for _, side in { -1, 1 } do
		local hinge = CFrame.new(side * 0.28 * L, -0.04 * L, -0.02 * L)
		add(rig, {
			Name = "Pectoral",
			Size = Vector3.new(0.02 * L + 0.05, 0.12 * L, 0.12 * L),
			CF = hinge * CFrame.new(side * 0.03 * L, 0, 0.05 * L) * CFrame.Angles(0, side * RAD(30), 0),
			Color = rig.Accent:Lerp(sp.Color, 0.5),
			Transparency = 0.2,
			Hinge = hinge,
			Axis = Vector3.yAxis,
			Amp = side * 0.5,
			Freq = 2.2,
		})
	end
	addDorsal(rig, body, "Fan", 0.12 * L, 0.3 * L)
	addTail(rig, Vector3.new(0, 0, 0.3 * L), 0.26 * L, sp.Tail or "Round")
	addPattern(rig, body, rig.Front, rig.Rng)
	rig.Mode = "Stiff"
end

-- Rắn biển / rồng: thân nhiều đốt
local function buildSegmented(rig, dragon)
	local sp = rig.Species
	local L = rig.L
	local features = rig.Features
	local count = if dragon then 9 else 10
	local radius0 = (if dragon then 0.058 else 0.062) * L
	local z0, z1 = -0.34 * L, 0.42 * L
	local step = (z1 - z0) / (count - 1)
	local segments = {}
	for i = 1, count do
		local u = (i - 1) / (count - 1)
		local r = radius0 * (1 - 0.6 * u ^ 1.4)
		local z = z0 + (i - 1) * step
		local color = sp.Color
		if sp.Pattern == "Bands" and i % 2 == 0 then
			color = sp.Color:Lerp(rig.Accent, 0.4)
		end
		local seg = add(rig, {
			Name = if i == 1 then "Body" else "Segment",
			Size = Vector3.new(r * 2, r * 2.1, step * 2.3),
			CF = CFrame.new(0, 0, z),
			Color = color,
			Shadow = i <= 3,
			Material = if sp.Pattern == "Scales" then Enum.Material.Foil else nil,
		})
		if i == 1 then
			rig.Body = seg
		end
		add(rig, {
			Name = "BellyPlate",
			Size = Vector3.new(r * 1.6, r * 1.1, step * 1.5),
			CF = CFrame.new(0, -r * 0.5, z),
			Color = sp.Belly,
		})
		segments[i] = { Z = z, R = r }
	end
	rig.BodySize = Vector3.new(radius0 * 2, radius0 * 2, L)
	-- Đầu
	local headZ = z0 - step * 0.9
	local headR = radius0 * (if dragon then 1.3 else 1.3)
	rig.Head = add(rig, {
		Name = "Head",
		Size = Vector3.new(headR * 2.1, headR * 1.7, 0.15 * L),
		CF = CFrame.new(0, headR * 0.1, headZ),
		Color = sp.Color,
	})
	local snoutZ = headZ - 0.08 * L
	add(rig, {
		Name = "Snout",
		Size = Vector3.new(headR * 1.5, headR * 1.0, 0.11 * L),
		CF = CFrame.new(0, -headR * 0.05, snoutZ),
		Color = sp.Color:Lerp(rig.Accent, 0.15),
	})
	rig.Front = snoutZ - 0.06 * L
	rig.Mouth = Vector3.new(0, -headR * 0.45, snoutZ - 0.02 * L)
	add(rig, {
		Name = "Jaw",
		Size = Vector3.new(headR * 1.4, headR * 0.6, 0.14 * L),
		CF = CFrame.new(0, -headR * 0.62, snoutZ + 0.02 * L),
		Color = sp.Belly,
		Hinge = CFrame.new(0, -headR * 0.5, headZ + 0.02 * L),
		Axis = Vector3.xAxis,
		Amp = 0.55,
		Drive = "Jaw",
	})
	if features.Fangs then
		local snout =
			ellipsoid(Vector3.new(0, -headR * 0.05, snoutZ), Vector3.new(headR * 1.5, headR * 1.0, 0.11 * L))
		addFangs(rig, snout, -headR * 0.4, 4, math.max(0.15, 0.03 * L))
	end
	addEyes(rig, {
		{ Position = Vector3.new(-headR * 0.85, headR * 0.45, headZ - 0.02 * L), Side = -1 },
		{ Position = Vector3.new(headR * 0.85, headR * 0.45, headZ - 0.02 * L), Side = 1 },
	}, math.max(0.3, headR * 0.55), sp.EyeColor)
	if (features.Whiskers or 0) > 0 then
		addWhiskers(
			rig,
			features.Whiskers,
			Vector3.new(headR * 0.6, -headR * 0.2, snoutZ - 0.02 * L),
			0.24 * L,
			math.max(0.08, L * 0.008),
			0.05
		)
	end
	if features.Horns then
		addHorns(
			rig,
			Vector3.new(0, headR * 0.8, headZ + 0.03 * L),
			0.16 * L,
			math.max(0.1, L * 0.012),
			rig.Accent
		)
	end
	-- Bờm (rồng) trên cổ, gai dọc lưng trên các đốt lẻ
	if features.Mane then
		for i = 1, 4 do
			local seg = segments[math.min(i, count)]
			add(rig, {
				Name = "Mane",
				Shape = "Wedge",
				Size = Vector3.new(math.max(0.1, L * 0.012), seg.R * 1.7, step * 0.9),
				CF = CFrame.new(0, seg.R * 0.9, seg.Z - step * 0.2) * CFrame.Angles(RAD(-20), 0, 0),
				Color = rig.Accent:Lerp(sp.Belly, 0.3),
				Neon = rig.Glow >= 0.8,
				Transparency = 0.1,
				Hinge = CFrame.new(0, seg.R * 0.7, seg.Z),
				Axis = Vector3.zAxis,
				Amp = 0.2,
				Freq = 8,
				Phase = i,
				Drive = "Flicker",
			})
		end
	end
	local spikeEvery = if dragon then 2 else 1
	for i = 2, count, spikeEvery do
		local seg = segments[i]
		if sp.Dorsal == "Long" and not dragon then
			add(rig, {
				Name = "Ridge",
				Size = Vector3.new(math.max(0.08, L * 0.008), seg.R * 1.5, step * 1.3),
				CF = CFrame.new(0, seg.R * 0.95, seg.Z),
				Color = rig.Accent,
				Neon = rig.Glow >= 0.5,
				Transparency = 0.15,
			})
		elseif (features.Spikes or 0) > 0 then
			add(rig, {
				Name = "Spike",
				Shape = "Wedge",
				Size = Vector3.new(math.max(0.08, L * 0.008), seg.R * 1.1, step * 0.7),
				CF = CFrame.new(0, seg.R * 1.35, seg.Z),
				Color = rig.Accent,
				Neon = rig.Glow >= 0.6,
			})
		end
	end
	-- Chân rồng
	if features.Legs then
		for legIndex, segIndex in { 2, 6 } do
			local seg = segments[segIndex]
			for _, side in { -1, 1 } do
				local hip = Vector3.new(side * seg.R * 0.8, -seg.R * 0.4, seg.Z)
				local foot = hip + Vector3.new(side * 0.06 * L, -0.07 * L, 0.03 * L)
				local hinge = CFrame.new(hip)
				local phase = legIndex * 1.7 + (if side > 0 then 0 else math.pi)
				add(rig, {
					Name = "Leg",
					Shape = "Cyl",
					Size = Vector3.new((foot - hip).Magnitude, seg.R * 0.55, seg.R * 0.55),
					CF = rodCF(hip, foot),
					Color = sp.Color,
					Hinge = hinge,
					Axis = Vector3.xAxis,
					Amp = 0.45,
					Freq = 1,
					Phase = phase,
				})
				add(rig, {
					Name = "Claw",
					Size = Vector3.new(seg.R * 0.9, seg.R * 0.45, seg.R * 0.9),
					CF = CFrame.new(foot),
					Color = rig.Accent,
					Neon = rig.Glow >= 0.8,
					Hinge = hinge,
					Axis = Vector3.xAxis,
					Amp = 0.45,
					Freq = 1,
					Phase = phase,
				})
			end
		end
	end
	addTail(rig, Vector3.new(0, 0, z1 + step * 0.5), 0.2 * L, sp.Tail or "Point")
	rig.Mode = "Serpent"
	rig.Amp = 0.075
	rig.K = 1.4
end

function BUILDERS.Serpent(rig)
	buildSegmented(rig, false)
end

function BUILDERS.Dragon(rig)
	buildSegmented(rig, true)
end

-- ===== Dựng =====
function FishBuilder.build(species, tier, cframe)
	local model = Instance.new("Model")
	model.Name = "Fish_" .. species.Id
	model:SetAttribute("CombatFish", true)
	model:SetAttribute("SpeciesId", species.Id)
	model:SetAttribute("Tier", tier)

	local rarity = Rarities[tier] or Rarities[1]
	local glow = math.max(species.Glow or 0, if tier >= 5 then 0.2 + (tier - 5) * 0.1 else 0)
	local rig = {
		Model = model,
		Species = species,
		Tier = tier,
		L = species.Length,
		Root = cframe,
		Records = {},
		Features = species.Features or {},
		Color = species.Color,
		Belly = species.Belly or species.Color:Lerp(Color3.new(1, 1, 1), 0.5),
		Accent = species.Accent or species.Color:Lerp(Color3.new(0, 0, 0), 0.35),
		Glow = glow,
		FinNeon = glow >= 0.6,
		RarityColor = rarity.Color,
		Skin = materialFor(species.Skin, Enum.Material.SmoothPlastic),
		Rng = Random.new(seedFor(species.Id)),
		Mode = "Lateral",
		Amp = 0.06,
		K = 0.75,
		Front = -species.Length / 2,
		Mouth = Vector3.new(0, 0, -species.Length / 2),
	}

	local builder = BUILDERS[species.Body or "Slim"] or buildStandard
	builder(rig)
	-- Hoa văn "Scales" (không chỉ định Skin): thân óng ánh như vảy kim loại
	if species.Pattern == "Scales" and not species.Skin then
		for _, rec in rig.Records do
			local name = rec.Part.Name
			if name == "Body" or name == "Head" or name == "Peduncle" or name == "Segment" then
				rec.Part.Material = Enum.Material.Foil
			end
		end
	end

	addRarityEffects(rig)

	-- Điểm miệng cho client (cutscene / hiệu ứng)
	local mouthAttachment = Instance.new("Attachment")
	mouthAttachment.Name = "MouthAttachment"
	mouthAttachment.Position = rig.Head.CFrame:PointToObjectSpace(cframe * rig.Mouth)
	mouthAttachment.Parent = rig.Head

	-- Đỉnh đầu (vòng sao choáng) và tốc độ vẫy
	local headLocal = cframe:ToObjectSpace(rig.Head.CFrame).Position
	rig.HeadTop = headLocal + Vector3.new(0, rig.Head.Size.Y * 0.5 + math.max(0.8, rig.L * 0.06), 0)
	rig.Omega = if rig.Mode == "Serpent" then 5 / (1 + rig.L * 0.05) else 9 / (1 + rig.L * 0.12)

	model.PrimaryPart = rig.Body
	rig.Parts = {}
	for index, rec in rig.Records do
		rig.Parts[index] = rec.Part
	end
	return model, rig
end

-- Vòng sao vàng quay trên đầu khi cá bị choáng
function FishBuilder.makeStars(rig)
	local stars = {}
	local size = math.max(0.45, rig.L * 0.045)
	for i = 1, 5 do
		local star = Instance.new("Part")
		star.Name = "StunStar"
		star.Anchored = true
		star.CanCollide = false
		star.CanQuery = false
		star.CanTouch = false
		star.CastShadow = false
		star.Size = Vector3.new(size, size, size * 0.25)
		star.Color = if i % 2 == 0 then Color3.fromRGB(255, 255, 190) else Color3.fromRGB(255, 220, 60)
		star.Material = Enum.Material.Neon
		star.Parent = rig.Model
		stars[i] = star
	end
	return stars
end

return FishBuilder
