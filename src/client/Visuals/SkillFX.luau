-- SkillFX (HÌNH ẢNH — phần của phiên đồ họa): 18 chiêu giao tranh = 6 kỹ năng × 3 "thức" (mở ở cấp kỹ năng 1/10/20).
-- Phong cách võ hiệp chibi: vệt chém trắng, nứt đất, hào quang, linh thú trong suốt, chớp sáng lớn — mạnh nhưng dễ đọc.
--
--   Kỹ năng nhanh (Cutscene = 0: RodStrike, Harpoon, SecondWind): SkillFX.quick() — nhân vật ra đòn ≤ ~0.6 s,
--     không chiếm camera, giao tranh vẫn chạy.
--   Kỹ năng có cutscene (ShockNet, SeaFury, Whirlpool): CutsceneController dựng camera; hiệu ứng thế giới dùng các
--     hàm dựng ở đây (bát quái, âm dương, rồng lửa, tứ linh, vòi rồng nước, rẽ biển...).
--   Người chơi khác: attribute SkillCast = "<SkillId>:<thức>:<serial>" trên nhân vật -> mọi client tự diễn bản
--     gọn (tư thế + hiệu ứng tại chỗ, không camera).
-- Tôn trọng GuiService.ReducedMotionEnabled: ít rung, ít chớp (SkillFX.motion()).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Locale = require(Shared.Locale)
local SkillData = require(Shared.SkillData)

local FXKit = require(script.Parent:WaitForChild("FXKit"))
local Anim = require(script.Parent:WaitForChild("ProceduralAnim"))

local SkillFX = {}

local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local GOLD = Color3.fromRGB(255, 205, 80)
local rad = math.rad
local WATER_Y = -1 -- mặt nước (hợp đồng MapBuilder)
local REMOTE_DISTANCE = 220

local player = Players.LocalPlayer
local rng = Random.new()

SkillFX.COLORS = {
	RodStrike = Color3.fromRGB(255, 235, 160),
	Harpoon = Color3.fromRGB(170, 225, 255),
	SecondWind = Color3.fromRGB(90, 255, 140),
	ShockNet = Color3.fromRGB(255, 240, 130),
	SeaFury = Color3.fromRGB(255, 110, 50),
	Whirlpool = Color3.fromRGB(90, 200, 255),
}

-- ===== Giảm chuyển động =====
function SkillFX.reducedMotion()
	return FXKit.reducedMotion()
end

-- Hệ số rung / chớp / đấm FOV: 1 bình thường, nhỏ khi người chơi bật giảm chuyển động
function SkillFX.motion()
	return if SkillFX.reducedMotion() then 0.25 else 1
end

-- ===== Thức =====
function SkillFX.parseCast(value)
	if type(value) ~= "string" then
		return nil
	end
	local id, form, serial = string.match(value, "^([%w_]+):(%d+):?(%d*)")
	if not id then
		return nil
	end
	return id, tonumber(form), serial
end

-- Thức của kỹ năng vừa dùng: tham số tường minh > attribute SkillCast của nhân vật > thức 1
function SkillFX.formOf(skillId, explicit, character)
	if type(explicit) == "number" and explicit >= 1 then
		return math.clamp(math.floor(explicit), 1, 3)
	end
	character = character or player.Character
	local id, form = SkillFX.parseCast(character and character:GetAttribute("SkillCast"))
	if id == skillId and form then
		return math.clamp(form, 1, 3)
	end
	return 1
end

function SkillFX.formEntry(skillId, form)
	local skill = SkillData.ById[skillId]
	local forms = skill and skill.Forms
	return skill, forms and forms[form] or nil
end

-- Tên thức theo ngôn ngữ người chơi (chưa có dữ liệu thức thì dùng tên kỹ năng)
function SkillFX.formName(skillId, form)
	local skill, entry = SkillFX.formEntry(skillId, form)
	if entry then
		return Locale.N(entry)
	end
	return if skill then Locale.N(skill) else skillId
end

-- ===== Tiện ích dựng hình =====
local function track(bag, instance)
	if bag then
		table.insert(bag, instance)
	end
	return instance
end

local function part(bag, props)
	return track(bag, FXKit.part(props))
end

local function ball(bag, props)
	props.Shape = Enum.PartType.Ball
	return part(bag, props)
end

local function spindle(bag, props)
	return track(bag, (FXKit.spindle(props)))
end

local function clearBag(bag)
	for _, item in bag do
		if typeof(item) == "Instance" then
			item:Destroy()
		elseif type(item) == "function" then
			pcall(item)
		end
	end
	table.clear(bag)
end

-- Chạy update(t, a) mỗi khung trong `seconds` giây rồi dọn bag
local function play(seconds, bag, update)
	FXKit.run(
		seconds,
		function(a, t)
			update(t, a)
		end,
		nil,
		function()
			clearBag(bag)
		end
	)
end

-- Đặt part thành đoạn thẳng a -> b
local function segment(p, a, b, width, thickness)
	local length = (b - a).Magnitude
	p.Size = Vector3.new(width, thickness or width, math.max(0.05, length))
	if length > 1e-3 then
		p.CFrame = CFrame.lookAt((a + b) / 2, b)
	else
		p.CFrame = CFrame.new(a)
	end
end

local function flat(direction)
	local v = Vector3.new(direction.X, 0, direction.Z)
	return if v.Magnitude > 1e-3 then v.Unit else Vector3.new(0, 0, -1)
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Quả cầu chớp sáng + vòng + hạt
function SkillFX.lightBurst(position, color, size)
	size = size or 4
	local flash = FXKit.part({
		Name = "SkillFlash",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * size * 0.3,
		Position = position,
		Color = color:Lerp(WHITE, 0.5),
		Transparency = 0.05,
	})
	FXKit.tween(flash, 0.28, { Size = Vector3.one * size * 1.6, Transparency = 1 })
	Debris:AddItem(flash, 0.32)
	FXKit.ring(position, size * 0.4, size * 2.6, color, 0.4)
	FXKit.burst(position, {
		Color = ColorSequence.new(WHITE, color),
		Count = math.floor(10 + size * 3),
		Speed = NumberRange.new(size * 1.5, size * 3.5),
		Spread = Vector2.new(180, 180),
		LightEmission = 1,
		Acceleration = Vector3.zero,
		Drag = 3,
		Lifetime = NumberRange.new(0.3, 0.6),
		Size = NumberSequence.new(0.35, 0),
	})
end

-- Vòng xung kích đứng (mặt vòng quay về `normal`)
function SkillFX.verticalRing(position, normal, fromSize, toSize, color, seconds)
	local ring = FXKit.part({
		Name = "SkillRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08, fromSize, fromSize),
		CFrame = CFrame.lookAt(position, position + normal) * CFrame.Angles(0, rad(90), 0),
		Color = color,
		Transparency = 0.15,
	})
	FXKit.tween(ring, seconds, { Size = Vector3.new(0.08, toSize, toSize), Transparency = 1 })
	Debris:AddItem(ring, seconds + 0.05)
end

-- Nứt đất tỏa quanh tâm: vết nứt tối + lõi sáng màu, đá văng (tự dọn)
function SkillFX.groundCrack(center, radius, color, count, seconds)
	count = count or 9
	seconds = seconds or 1.2
	local bag = {}
	local glows = {}
	for i = 1, count do
		local angle = i / count * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local from = center
		local reach = radius * rng:NextNumber(0.6, 1)
		for step = 1, 3 do
			angle += rng:NextNumber(-0.45, 0.45)
			local to = from + Vector3.new(math.cos(angle), 0, math.sin(angle)) * reach / 3
			local width = 0.5 * (1 - (step - 1) / 3) + 0.12
			local dark = part(bag, {
				Name = "Crack",
				Color = Color3.fromRGB(45, 35, 30),
				Material = Enum.Material.Slate,
			})
			segment(dark, from + UP * 0.04, to + UP * 0.04, width, 0.06)
			local glow = part(bag, { Name = "CrackGlow", Color = color, Transparency = 0.1 })
			segment(glow, from + UP * 0.08, to + UP * 0.08, width * 0.35, 0.05)
			table.insert(glows, glow)
			from = to
		end
	end
	-- Đá vụn bật lên
	local rocks = {}
	for i = 1, math.floor(count * 0.8) do
		local angle = rng:NextNumber(0, math.pi * 2)
		local rock = part(bag, {
			Name = "Rock",
			Size = Vector3.one * rng:NextNumber(0.3, 0.7),
			Position = center
				+ Vector3.new(math.cos(angle), 0.2, math.sin(angle)) * rng:NextNumber(0.5, radius * 0.6),
			Color = Color3.fromRGB(120, 110, 100),
			Material = Enum.Material.Slate,
		})
		rocks[i] = {
			Part = rock,
			Velocity = Vector3.new(math.cos(angle) * 4, rng:NextNumber(10, 16), math.sin(angle) * 4),
			Spin = rng:NextNumber(-8, 8),
		}
	end
	FXKit.burst(center + UP * 0.3, {
		Color = Color3.fromRGB(180, 160, 130),
		Count = 16,
		Speed = NumberRange.new(4, 9),
		Spread = Vector2.new(80, 80),
		LightEmission = 0,
		Lifetime = NumberRange.new(0.5, 0.9),
		Acceleration = Vector3.new(0, -8, 0),
		Size = NumberSequence.new(0.8, 1.6),
		Transparency = NumberSequence.new(0.3, 1),
	})
	local last = 0
	play(seconds, bag, function(t)
		local dt = t - last
		last = t
		local fade = math.clamp((t - seconds * 0.55) / (seconds * 0.45), 0, 1)
		for _, glow in glows do
			glow.Transparency = 0.1 + 0.9 * fade
		end
		for _, rock in rocks do
			rock.Velocity += Vector3.new(0, -45 * dt, 0)
			local p = rock.Part
			p.CFrame = (p.CFrame + rock.Velocity * dt)
				* CFrame.Angles(rock.Spin * dt, rock.Spin * dt * 0.7, 0)
			p.Transparency = fade
		end
	end)
end

-- Vệt quất cong (Bezier) hiện dần từ đầu tới cuối rồi tan; onStrike gọi lúc chạm đích
function SkillFX.lash(from, control, to, color, width, onStrike, reveal)
	reveal = reveal or 0.12
	local count = 12
	local bag = {}
	local points = {}
	for i = 0, count do
		points[i] = FXKit.bezier(from, control, to, i / count)
	end
	local segments = {}
	for i = 1, count do
		local w = (width or 0.4) * (0.3 + 0.7 * math.sin(i / count * math.pi))
		local p = part(bag, {
			Name = "Lash",
			Color = color:Lerp(WHITE, i / count * 0.6),
			Transparency = 1,
		})
		segment(p, points[i - 1], points[i], w)
		p.Size += Vector3.new(0, 0, 0.15)
		segments[i] = p
	end
	local struck = false
	play(reveal + 0.35, bag, function(t)
		local shown = math.clamp(t / reveal, 0, 1)
		local fade = math.clamp((t - reveal - 0.03) / 0.3, 0, 1)
		for i, p in segments do
			p.Transparency = if i / count <= shown then 0.05 + 0.95 * fade else 1
		end
		if shown >= 1 and not struck then
			struck = true
			if onStrike then
				onStrike()
			end
		end
	end)
end

-- Vệt sáng trắng kéo trên mặt nước từ a tới b (đường rẽ nước)
local function waterStreak(a, b, color, seconds)
	local streak = FXKit.part({ Name = "WaterStreak", Color = color, Transparency = 0.1 })
	segment(streak, a, b, 0.6, 0.08)
	FXKit.tween(streak, seconds, { Transparency = 1, Size = streak.Size + Vector3.new(1.4, 0, 0) })
	Debris:AddItem(streak, seconds + 0.05)
end

-- ===== Linh thú / pháp tướng (mô hình khối trong suốt) =====
-- Mỗi hàm trả về { Parts, Place(cf, t), Fade(a) }; part tạo vào `bag`.
local function rig(bag, pieces)
	local parts = {}
	for index, piece in pieces do
		local props = piece.Props
		props.Transparency = props.Transparency or 0.3
		parts[index] = if piece.Spindle then spindle(bag, props) else part(bag, props)
	end
	local base = {}
	for index, p in parts do
		base[index] = p.Transparency
	end
	return {
		Parts = parts,
		Place = function(cf, t)
			for index, piece in pieces do
				local offset = piece.Offset
				if piece.Animate then
					offset = piece.Animate(t or 0, offset)
				end
				parts[index].CFrame = cf * offset
			end
		end,
		Fade = function(a)
			for index, p in parts do
				p.Transparency = base[index] + (1 - base[index]) * math.clamp(a, 0, 1)
			end
		end,
	}
end

-- Bạch hổ: thân trắng xanh, vằn lam, chân guồng chạy; hướng -Z là đầu
function SkillFX.tiger(bag, scale)
	scale = scale or 1
	local s = scale
	local body = Color3.fromRGB(235, 245, 255)
	local stripe = Color3.fromRGB(80, 130, 220)
	local glow = Enum.Material.Neon
	local pieces = {
		{
			Spindle = true,
			Props = { Size = Vector3.new(1.5, 1.3, 3.4) * s, Color = body, Material = glow },
			Offset = CFrame.new(),
		},
		{
			Props = { Size = Vector3.new(1.25, 1.1, 1.2) * s, Color = body, Material = glow },
			Offset = CFrame.new(0, 0.45 * s, -2 * s),
		},
		{
			Props = { Size = Vector3.new(0.7, 0.5, 0.5) * s, Color = body, Material = glow },
			Offset = CFrame.new(0, 0.25 * s, -2.75 * s),
		},
	}
	for _, side in { -1, 1 } do
		table.insert(pieces, {
			Props = { Size = Vector3.new(0.3, 0.4, 0.2) * s, Color = body, Material = glow },
			Offset = CFrame.new(side * 0.45 * s, 1.1 * s, -1.9 * s),
		})
		table.insert(pieces, {
			Props = {
				Size = Vector3.new(0.14, 0.14, 0.14) * s,
				Color = Color3.fromRGB(120, 200, 255),
				Transparency = 0,
			},
			Offset = CFrame.new(side * 0.32 * s, 0.6 * s, -2.62 * s),
		})
	end
	for index, z in { -1.1, 1.1, -1.1, 1.1 } do
		local side = if index <= 2 then -1 else 1
		local phase = if index % 2 == 0 then math.pi else 0
		table.insert(pieces, {
			Props = { Size = Vector3.new(0.38, 1.3, 0.38) * s, Color = body, Material = glow },
			Offset = CFrame.new(side * 0.5 * s, -0.75 * s, z * s),
			Animate = function(t, offset)
				return offset
					* CFrame.new(0, 0.55 * s, 0)
					* CFrame.Angles(math.sin(t * 22 + phase) * 0.9, 0, 0)
					* CFrame.new(0, -0.55 * s, 0)
			end,
		})
	end
	for i = 1, 4 do
		table.insert(pieces, {
			Props = { Size = Vector3.new(1.55, 0.14, 0.16) * s, Color = stripe, Transparency = 0.2 },
			Offset = CFrame.new(0, 0.45 * s, (-1.2 + i * 0.55) * s)
				* CFrame.Angles(0, 0, rad(if i % 2 == 0 then 12 else -12)),
		})
	end
	table.insert(pieces, {
		Props = { Size = Vector3.new(0.22, 0.22, 2) * s, Color = body, Material = glow },
		Offset = CFrame.new(0, 0.5 * s, 2.3 * s),
		Animate = function(t, offset)
			return offset * CFrame.Angles(rad(30) + math.sin(t * 10) * 0.3, math.sin(t * 7) * 0.4, 0)
		end,
	})
	return rig(bag, pieces)
end

-- Kim thân: pháp tướng vàng nhiều tay sau lưng (gốc = chân pháp tướng, -Z = phía trước)
function SkillFX.guardian(bag, scale)
	local s = scale or 1
	local gold = Color3.fromRGB(255, 210, 90)
	local skin = Enum.Material.ForceField
	local pieces = {
		{
			Props = { Size = Vector3.new(3.4, 4, 1.8) * s, Color = gold, Material = skin, Transparency = 0.2 },
			Offset = CFrame.new(0, 5 * s, 0),
		},
		{
			Props = {
				Size = Vector3.new(2.2, 2.1, 2) * s,
				Color = gold,
				Material = skin,
				Transparency = 0.15,
			},
			Offset = CFrame.new(0, 8.2 * s, 0),
		},
		{
			Props = {
				Size = Vector3.new(1, 0.9, 1) * s,
				Color = gold,
				Material = Enum.Material.Neon,
				Transparency = 0.2,
			},
			Offset = CFrame.new(0, 9.7 * s, 0),
		},
		{
			Props = {
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.12, 5.4, 5.4) * s,
				Color = Color3.fromRGB(255, 240, 170),
				Transparency = 0.45,
			},
			Offset = CFrame.new(0, 8.3 * s, 1.3 * s) * CFrame.Angles(0, rad(90), 0),
		},
		{
			Props = { Size = Vector3.new(3, 0.5, 2) * s, Color = gold, Material = skin, Transparency = 0.25 },
			Offset = CFrame.new(0, 2.6 * s, 0),
		},
	}
	-- 4 cặp tay xòe như cánh quạt, lòng bàn tay sáng
	for pair = 1, 4 do
		for _, side in { -1, 1 } do
			local angle = rad(-35 + (pair - 1) * 32) * side
			local open = function(t, offset)
				local spread = smooth(t)
				return offset
					* CFrame.Angles(0, 0, angle * spread + side * rad(8))
					* CFrame.new(side * 2.2 * s, 0, 0)
			end
			table.insert(pieces, {
				Props = {
					Size = Vector3.new(4.2, 0.7, 0.7) * s,
					Color = gold,
					Material = skin,
					Transparency = 0.25,
				},
				Offset = CFrame.new(side * 1.7 * s, (6.4 - pair * 0.35) * s, 0.2 * s),
				Animate = open,
			})
			table.insert(pieces, {
				Props = {
					Size = Vector3.new(0.9, 1.1, 0.35) * s,
					Color = Color3.fromRGB(255, 245, 200),
					Material = Enum.Material.Neon,
					Transparency = 0.2,
				},
				Offset = CFrame.new(side * 1.7 * s, (6.4 - pair * 0.35) * s, 0.2 * s),
				Animate = function(t, offset)
					return open(t, offset) * CFrame.new(side * 2.4 * s, 0.2 * s, 0)
				end,
			})
		end
	end
	return rig(bag, pieces)
end

-- Rắn / rồng: chuỗi cầu theo đường bay path(t), đầu có sừng và mắt; trả về { Head, Update(t), Fade(a) }
function SkillFX.serpent(bag, color, segments, size, path)
	local balls = {}
	for i = 1, segments do
		local d = size * (1 - (i - 1) / segments * 0.65)
		balls[i] = ball(bag, {
			Name = "Serpent",
			Size = Vector3.one * d,
			Color = color:Lerp(WHITE, if i % 3 == 0 then 0.35 else 0),
			Transparency = 0.15,
		})
	end
	local head = part(bag, {
		Name = "SerpentHead",
		Size = Vector3.new(1, 0.75, 1.5) * size,
		Color = color:Lerp(WHITE, 0.25),
		Material = Enum.Material.Glass,
		Transparency = 0.1,
	})
	local extras = {}
	for _, side in { -1, 1 } do
		table.insert(extras, {
			Part = part(bag, { Name = "Horn", Size = Vector3.new(0.14, 0.14, 0.9) * size, Color = WHITE }),
			Offset = CFrame.new(side * 0.3 * size, 0.45 * size, 0.55 * size)
				* CFrame.Angles(rad(30), side * rad(15), 0),
		})
		table.insert(extras, {
			Part = ball(bag, {
				Name = "Eye",
				Size = Vector3.one * 0.22 * size,
				Color = Color3.fromRGB(255, 240, 120),
				Transparency = 0,
			}),
			Offset = CFrame.new(side * 0.35 * size, 0.18 * size, -0.4 * size),
		})
		table.insert(extras, {
			Part = part(bag, {
				Name = "Whisker",
				Size = Vector3.new(0.06, 0.06, 1.2) * size,
				Color = color:Lerp(WHITE, 0.5),
			}),
			Offset = CFrame.new(side * 0.4 * size, -0.1 * size, -0.6 * size)
				* CFrame.Angles(0, side * rad(40), 0)
				* CFrame.new(0, 0, 0.5 * size),
		})
	end
	local history = {}
	local all = { head }
	for _, b in balls do
		table.insert(all, b)
	end
	for _, extra in extras do
		table.insert(all, extra.Part)
	end
	local base = {}
	for index, p in all do
		base[index] = p.Transparency
	end
	return {
		Head = head,
		Update = function(t)
			local position, ahead = path(t), path(t + 0.03)
			table.insert(history, 1, position)
			if #history > segments * 3 + 2 then
				table.remove(history)
			end
			local direction = ahead - position
			if direction.Magnitude < 1e-3 then
				direction = Vector3.new(0, 0, -1)
			end
			local cf = CFrame.lookAt(position, position + direction)
			head.CFrame = cf
			for _, extra in extras do
				extra.Part.CFrame = cf * extra.Offset
			end
			for i, b in balls do
				local p = history[math.min(#history, i * 3)] or position
				b.CFrame = CFrame.new(p + UP * math.sin(t * 9 + i) * 0.15 * size)
			end
		end,
		Fade = function(a)
			for index, p in all do
				p.Transparency = base[index] + (1 - base[index]) * math.clamp(a, 0, 1)
			end
		end,
	}
end

-- Kỳ lân (lân) vàng: thân, đầu một sừng, bờm, bốn chân
local function qilin(bag)
	local gold = Color3.fromRGB(255, 200, 60)
	local pieces = {
		{
			Spindle = true,
			Props = { Size = Vector3.new(1.2, 1.1, 2.6), Color = gold },
			Offset = CFrame.new(),
		},
		{ Props = { Size = Vector3.new(0.9, 0.9, 1), Color = gold }, Offset = CFrame.new(0, 0.7, -1.5) },
		{
			Props = { Size = Vector3.new(0.18, 0.18, 0.9), Color = WHITE, Transparency = 0 },
			Offset = CFrame.new(0, 1.35, -1.6) * CFrame.Angles(rad(55), 0, 0),
		},
		{
			Props = { Size = Vector3.new(1.1, 0.5, 0.4), Color = Color3.fromRGB(255, 120, 60) },
			Offset = CFrame.new(0, 1, -1.05),
		},
		{
			Props = { Size = Vector3.new(0.2, 0.2, 1.2), Color = Color3.fromRGB(255, 120, 60) },
			Offset = CFrame.new(0, 0.4, 1.5) * CFrame.Angles(rad(35), 0, 0),
		},
	}
	for index, z in { -0.8, 0.8, -0.8, 0.8 } do
		local side = if index <= 2 then -1 else 1
		local phase = if index % 2 == 0 then math.pi else 0
		table.insert(pieces, {
			Props = { Size = Vector3.new(0.3, 1, 0.3), Color = gold },
			Offset = CFrame.new(side * 0.4, -0.7, z),
			Animate = function(t, offset)
				return offset * CFrame.Angles(math.sin(t * 12 + phase) * 0.6, 0, 0)
			end,
		})
	end
	return rig(bag, pieces)
end

-- Rùa (quy): mai ngọc lục, đầu, bốn vây bơi
local function turtle(bag)
	local jade = Color3.fromRGB(60, 200, 170)
	local pieces = {
		{
			Spindle = true,
			Props = {
				Size = Vector3.new(2.4, 0.9, 2.8),
				Color = jade,
				Material = Enum.Material.Glass,
				Transparency = 0.2,
			},
			Offset = CFrame.new(),
		},
		{
			Spindle = true,
			Props = { Size = Vector3.new(2.6, 0.3, 3), Color = Color3.fromRGB(170, 255, 220) },
			Offset = CFrame.new(0, -0.25, 0),
		},
		{
			Spindle = true,
			Props = { Size = Vector3.new(0.7, 0.6, 0.9), Color = Color3.fromRGB(170, 255, 220) },
			Offset = CFrame.new(0, 0.05, -1.8),
		},
	}
	for index, z in { -0.9, 0.9, -0.9, 0.9 } do
		local side = if index <= 2 then -1 else 1
		table.insert(pieces, {
			Props = { Size = Vector3.new(1, 0.12, 0.5), Color = Color3.fromRGB(170, 255, 220) },
			Offset = CFrame.new(side * 1.3, -0.2, z),
			Animate = function(t, offset)
				return offset * CFrame.Angles(0, math.sin(t * 6 + index) * 0.5 * side, 0)
			end,
		})
	end
	return rig(bag, pieces)
end

-- Phượng hoàng: thân lửa, đôi cánh vỗ, đuôi ba lông dài
local function phoenix(bag)
	local fire = Color3.fromRGB(255, 120, 40)
	local pieces = {
		{
			Spindle = true,
			Props = { Size = Vector3.new(0.8, 0.8, 1.6), Color = fire },
			Offset = CFrame.new(),
		},
		{
			Props = { Size = Vector3.new(0.5, 0.5, 0.6), Color = Color3.fromRGB(255, 200, 80) },
			Offset = CFrame.new(0, 0.4, -0.9),
		},
	}
	for _, side in { -1, 1 } do
		table.insert(pieces, {
			Props = { Size = Vector3.new(2.6, 0.08, 1.1), Color = Color3.fromRGB(255, 170, 60) },
			Offset = CFrame.new(side * 0.3, 0.1, 0),
			Animate = function(t, offset)
				return offset
					* CFrame.Angles(0, 0, side * math.sin(t * 14) * 0.7)
					* CFrame.new(side * 1.3, 0, 0)
			end,
		})
	end
	for i = -1, 1 do
		table.insert(pieces, {
			Props = { Size = Vector3.new(0.14, 0.06, 2.4), Color = if i == 0 then GOLD else fire },
			Offset = CFrame.new(i * 0.2, 0, 1.8) * CFrame.Angles(0, i * rad(18), 0),
			Animate = function(t, offset)
				return offset * CFrame.Angles(math.sin(t * 5 + i) * 0.25, 0, 0)
			end,
		})
	end
	return rig(bag, pieces)
end

-- Hoa sen phát sáng (gốc = tâm đài sen trên mặt đất); open 0..1 = cánh khép -> nở
function SkillFX.lotus(bag, radius)
	local petals = {}
	for ringIndex, info in
		{
			{ Count = 8, R = 1, Tilt = 30, Color = Color3.fromRGB(255, 170, 210) },
			{ Count = 8, R = 0.6, Tilt = 55, Color = Color3.fromRGB(255, 230, 240) },
		}
	do
		for i = 1, info.Count do
			local angle = (i + ringIndex * 0.5) / info.Count * math.pi * 2
			local p = spindle(bag, {
				Name = "LotusPetal",
				Size = Vector3.new(0.7, 0.12, 1.5) * radius / 2,
				Color = info.Color,
				Transparency = 0.15,
			})
			table.insert(petals, { Part = p, Angle = angle, R = info.R, Tilt = info.Tilt })
		end
	end
	local pad = part(bag, {
		Name = "LotusPad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, radius * 2.4, radius * 2.4),
		Color = Color3.fromRGB(120, 255, 170),
		Material = Enum.Material.ForceField,
		Transparency = 0.2,
	})
	return {
		Place = function(center, open, spin)
			pad.CFrame = FXKit.flatCFrame(center + UP * 0.05, spin)
			for _, petal in petals do
				local angle = petal.Angle + spin
				local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local tilt = rad(lerp(85, petal.Tilt, open))
				local base = center + outward * radius * petal.R * 0.55 + UP * 0.2
				petal.Part.CFrame = CFrame.lookAt(base, base + outward)
					* CFrame.Angles(tilt, 0, 0)
					* CFrame.new(0, 0, -0.35 * radius)
			end
		end,
		Fade = function(a)
			pad.Transparency = 0.2 + 0.8 * a
			for _, petal in petals do
				petal.Part.Transparency = 0.15 + 0.85 * a
			end
		end,
	}
end

-- Âm dương: đĩa phẳng nằm ngang có SurfaceGui (nửa trắng nửa đen + hai chấm); quay quanh trục đứng
function SkillFX.yinYang(bag, radius)
	local disc = part(bag, {
		Name = "YinYang",
		Size = Vector3.new(radius * 2, 0.1, radius * 2),
		Transparency = 1,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.CanvasSize = Vector2.new(512, 512)
	gui.LightInfluence = 0
	gui.Brightness = 2
	gui.Parent = disc
	local function circle(parent, size, center, color, z)
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Size = UDim2.fromScale(size, size)
		frame.Position = UDim2.fromScale(center.X, center.Y)
		frame.BackgroundColor3 = color
		frame.BorderSizePixel = 0
		frame.ZIndex = z
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
		frame.Parent = parent
		return frame
	end
	local rim = circle(gui, 1, Vector2.new(0.5, 0.5), GOLD, 1)
	local base = circle(gui, 0.94, Vector2.new(0.5, 0.5), WHITE, 2)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, WHITE),
		ColorSequenceKeypoint.new(0.499, WHITE),
		ColorSequenceKeypoint.new(0.5, BLACK),
		ColorSequenceKeypoint.new(1, BLACK),
	})
	gradient.Parent = base
	circle(gui, 0.47, Vector2.new(0.5, 0.265), WHITE, 3)
	circle(gui, 0.47, Vector2.new(0.5, 0.735), BLACK, 3)
	circle(gui, 0.12, Vector2.new(0.5, 0.265), BLACK, 4)
	circle(gui, 0.12, Vector2.new(0.5, 0.735), WHITE, 4)
	local glow = part(bag, {
		Name = "YinYangGlow",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.06, radius * 2.3, radius * 2.3),
		Color = Color3.fromRGB(230, 240, 255),
		Transparency = 0.55,
	})
	return {
		Place = function(center, spin, scale)
			scale = scale or 1
			disc.Size = Vector3.new(radius * 2 * scale, 0.1, radius * 2 * scale)
			disc.CFrame = CFrame.new(center) * CFrame.Angles(0, spin, 0)
			glow.Size = Vector3.new(0.06, radius * 2.3 * scale, radius * 2.3 * scale)
			glow.CFrame = FXKit.flatCFrame(center - UP * 0.05, spin)
		end,
		Fade = function(a)
			rim.BackgroundTransparency = a
			gui.Enabled = a < 0.98
			glow.Transparency = 0.55 + 0.45 * a
		end,
	}
end

-- Bát quái: bát giác vàng + 8 quẻ (vạch liền / đứt) + đĩa giữa; Place(center, spin, scale)
local TRIGRAMS = { "111", "110", "101", "100", "011", "010", "001", "000" }
function SkillFX.bagua(bag, radius, color)
	color = color or GOLD
	local bars = {}
	local function bar(offset, length, yaw, width)
		table.insert(bars, {
			Part = part(bag, { Name = "Bagua", Color = color, Transparency = 0.05 }),
			Offset = offset,
			Length = length,
			Yaw = yaw,
			Width = width or 0.28,
		})
	end
	local apothem = math.cos(math.pi / 8)
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local side = 2 * math.sin(math.pi / 8)
		-- cạnh bát giác ngoài
		bar(dir * apothem, side, angle, 0.18)
		-- quẻ: 3 vạch song song cạnh, từ ngoài vào trong
		local code = TRIGRAMS[i + 1]
		for line = 1, 3 do
			local r = apothem * (0.86 - (line - 1) * 0.1)
			local length = side * (0.86 - (line - 1) * 0.12) * 0.8
			if string.sub(code, line, line) == "1" then
				bar(dir * r, length, angle)
			else
				local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
				bar(dir * r + tangent * length * 0.3, length * 0.38, angle)
				bar(dir * r - tangent * length * 0.3, length * 0.38, angle)
			end
		end
	end
	local disc = part(bag, {
		Name = "BaguaDisc",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08, radius * 2, radius * 2),
		Color = color,
		Material = Enum.Material.ForceField,
		Transparency = 0.25,
	})
	local inner = part(bag, {
		Name = "BaguaInner",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, radius * 0.9, radius * 0.9),
		Color = color:Lerp(WHITE, 0.5),
		Transparency = 0.35,
	})
	local api = {}
	function api.vertex(center, spin, scale, index)
		local angle = (index - 0.5) / 8 * math.pi * 2 + spin
		return center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * scale
	end
	function api.Place(center, spin, scale)
		local frameCF = CFrame.new(center) * CFrame.Angles(0, -spin, 0)
		for _, b in bars do
			-- frameCF xoay offset một góc +spin; trục X của thanh nằm theo tiếp tuyến cạnh
			local p = frameCF * (b.Offset * radius * scale)
			local angle = b.Yaw + spin
			b.Part.Size = Vector3.new(b.Length * radius * scale, 0.1, b.Width * math.max(0.3, scale))
			b.Part.CFrame = CFrame.new(p + UP * 0.12) * CFrame.Angles(0, -angle - math.pi / 2, 0)
		end
		disc.Size = Vector3.new(0.08, radius * 2 * scale, radius * 2 * scale)
		disc.CFrame = FXKit.flatCFrame(center + UP * 0.05, spin)
		inner.Size = Vector3.new(0.1, radius * 0.9 * scale, radius * 0.9 * scale)
		inner.CFrame = FXKit.flatCFrame(center + UP * 0.08, -spin * 2)
	end
	function api.Fade(a)
		for _, b in bars do
			b.Part.Transparency = 0.05 + 0.95 * a
		end
		disc.Transparency = 0.25 + 0.75 * a
		inner.Transparency = 0.35 + 0.65 * a
	end
	return api
end

-- Cột sáng đứng từ `base` cao `height`
function SkillFX.lightPillar(bag, base, height, width, color)
	local pillar = part(bag, {
		Name = "LightPillar",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, width, width),
		CFrame = CFrame.new(base + UP * height / 2) * CFrame.Angles(0, 0, rad(90)),
		Color = color,
		Transparency = 0.15,
	})
	return pillar
end

-- Vòi rồng nước: các vòng xoắn chồng lên nhau; Place(base, height, t, fade)
function SkillFX.waterSpout(bag, radius, rings)
	rings = rings or 12
	local list = {}
	for i = 1, rings do
		list[i] = part(bag, {
			Name = "Spout",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.6, radius * 2, radius * 2),
			Color = Color3.fromRGB(120, 200, 240):Lerp(WHITE, (i % 3) * 0.15),
			Material = Enum.Material.Glass,
			Transparency = 0.35,
		})
	end
	local core = part(bag, {
		Name = "SpoutCore",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, radius, radius),
		Color = Color3.fromRGB(200, 240, 255),
		Transparency = 0.4,
	})
	return {
		Place = function(base, height, t, fade)
			for i, ring in list do
				local h = (i - 0.5) / rings
				local r = radius * (0.55 + 0.45 * math.abs(h - 0.35) / 0.65 + 0.15 * math.sin(t * 6 + i))
				local sway = Vector3.new(math.sin(t * 3 + h * 4), 0, math.cos(t * 2.5 + h * 3))
					* h
					* radius
					* 0.6
				ring.Size = Vector3.new(height / rings * 1.1, r * 2, r * 2)
				ring.CFrame = CFrame.new(base + UP * h * height + sway)
					* CFrame.Angles(0, t * 8 + i, 0)
					* CFrame.Angles(0, 0, rad(90))
				ring.Transparency = 0.35 + 0.65 * (fade or 0)
			end
			core.Size = Vector3.new(math.max(0.1, height), radius * 0.6, radius * 0.6)
			core.CFrame = CFrame.new(base + UP * height / 2) * CFrame.Angles(0, 0, rad(90))
			core.Transparency = 0.4 + 0.6 * (fade or 0)
		end,
	}
end

-- Hào quang buff bám người (lửa đỏ hoặc vàng) trong `seconds` giây; tự gỡ khi chết / hết giờ
function SkillFX.aura(character, kind, seconds)
	local torso = character
		and (
			character:FindFirstChild("UpperTorso")
			or character:FindFirstChild("Torso")
			or character:FindFirstChild("HumanoidRootPart")
		)
	if not torso then
		return
	end
	local old = torso:FindFirstChild("SkillAura")
	if old then
		old:Destroy()
	end
	local fire = kind == "Fire"
	local colorA = if fire then Color3.fromRGB(255, 220, 120) else Color3.fromRGB(255, 245, 200)
	local colorB = if fire then Color3.fromRGB(255, 70, 20) else GOLD
	local attachment = Instance.new("Attachment")
	attachment.Name = "SkillAura"
	attachment.Position = Vector3.new(0, -0.6, 0)
	attachment.Parent = torso
	local flames = Instance.new("ParticleEmitter")
	flames.Color = ColorSequence.new(colorA, colorB)
	flames.LightEmission = 1
	flames.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4),
		NumberSequenceKeypoint.new(1, 0),
	})
	flames.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	flames.Lifetime = NumberRange.new(0.5, 0.9)
	flames.Speed = NumberRange.new(3, 6)
	flames.SpreadAngle = Vector2.new(25, 25)
	flames.Acceleration = Vector3.new(0, 4, 0)
	flames.EmissionDirection = Enum.NormalId.Top
	flames.Shape = Enum.ParticleEmitterShape.Box
	flames.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	flames.Rate = 40
	flames.Parent = attachment
	local light = Instance.new("PointLight")
	light.Color = colorB
	light.Range = 10
	light.Brightness = 1.6
	light.Parent = attachment
	Debris:AddItem(attachment, seconds)
	return attachment
end

-- ===== Mục tiêu =====
-- Mặt nước chỗ con cá giao tranh gần `position` nhất (cho góc nhìn người chơi khác)
function SkillFX.fishNear(position, maxDistance)
	local best, bestDistance = nil, maxDistance or 80
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("CombatFish") then
			local ok, pivot = pcall(child.GetPivot, child)
			if ok then
				local p = pivot.Position
				local distance = Vector2.new(p.X - position.X, p.Z - position.Z).Magnitude
				if distance < bestDistance then
					best, bestDistance = child, distance
				end
			end
		end
	end
	return best
end

local function surfaceOf(model)
	local ok, pivot = pcall(model.GetPivot, model)
	if not ok then
		return nil
	end
	return Vector3.new(pivot.Position.X, WATER_Y, pivot.Position.Z)
end
SkillFX.surfaceOf = surfaceOf

-- Đầu cần (Attachment "Tip" của cần đang cầm) của một nhân vật
function SkillFX.rodTip(character)
	if character then
		for _, descendant in character:GetDescendants() do
			if
				descendant:IsA("Attachment")
				and descendant.Name == "Tip"
				and descendant.Parent:IsA("BasePart")
			then
				return (descendant.Parent.CFrame * descendant.CFrame).Position
			end
		end
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position + root.CFrame.LookVector * 3 + UP * 3 or nil
end

local function context(character, rootPosition, surface)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	rootPosition = rootPosition or (root and root.Position) or Vector3.zero
	if not surface then
		local fish = SkillFX.fishNear(rootPosition)
		surface = fish and surfaceOf(fish)
			or rootPosition
				+ (root and flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)) * 14
				- UP * 3
	end
	local toFish = flat(surface - rootPosition)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local ground = rootPosition
		- UP
			* (if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15
				then humanoid.HipHeight + (root and root.Size.Y / 2 or 1)
				else 3)
	return {
		Character = character,
		Root = rootPosition,
		Ground = ground,
		Surface = surface,
		ToFish = toFish,
		Right = toFish:Cross(UP).Unit,
		Tip = SkillFX.rodTip(character) or rootPosition + UP * 3,
	}
end
SkillFX.context = context

-- ===== Chiêu nhanh (không cutscene) =====
-- Mọi hàm nhận ctx (SkillFX.context) và tự canh giờ khớp tư thế nhân vật (SkillFX.clip).
local QUICK = { RodStrike = {}, Harpoon = {}, SecondWind = {} }

local function localShake(ctx, amount, seconds)
	if ctx.Character == player.Character then
		FXKit.shake(amount * SkillFX.motion(), seconds)
	end
end

-- Quất Cần: một vệt cong vàng quất từ trên đầu xuống mặt nước, bọt tinh thể bắn tung
QUICK.RodStrike[1] = function(ctx)
	local from = ctx.Root + UP * 4 + ctx.ToFish
	local control = (from + ctx.Surface) / 2 + UP * 7
	task.delay(0.1, function()
		SkillFX.lash(from, control, ctx.Surface, SkillFX.COLORS.RodStrike, 0.4, function()
			FXKit.crystalSplash(ctx.Surface, Color3.fromRGB(230, 245, 255), 7, 9)
			FXKit.ring(ctx.Surface + UP * 0.1, 1, 9, Color3.fromRGB(255, 230, 150), 0.4)
		end)
	end)
end

-- Quất Cần Liên Hoàn: ba vệt trắng liên tiếp (phải, trái, bổ dọc), đòn cuối nổ sáng
QUICK.RodStrike[2] = function(ctx)
	local mid = (ctx.Root + ctx.Surface) / 2
	local lashes = {
		{ At = 0.06, From = ctx.Root + UP * 4 + ctx.Right * 2.5, Bend = UP * 5 + ctx.Right * 5 },
		{ At = 0.2, From = ctx.Root + UP * 4 - ctx.Right * 2.5, Bend = UP * 5 - ctx.Right * 5 },
		{ At = 0.36, From = ctx.Root + UP * 5.5, Bend = UP * 9 },
	}
	for index, lash in lashes do
		task.delay(lash.At, function()
			local last = index == #lashes
			local target = ctx.Surface
				+ ctx.Right * (if index == 1 then 1.2 elseif index == 2 then -1.2 else 0)
			SkillFX.lash(lash.From, mid + lash.Bend, target, WHITE, if last then 0.55 else 0.35, function()
				FXKit.crystalSplash(target, WHITE, if last then 10 else 5, if last then 12 else 6)
				if last then
					SkillFX.lightBurst(ctx.Surface + UP, SkillFX.COLORS.RodStrike, 4)
					SkillFX.verticalRing(ctx.Surface + UP * 2, -ctx.ToFish, 2, 12, WHITE, 0.35)
					localShake(ctx, 0.25, 0.2)
				else
					FXKit.ring(target + UP * 0.1, 1, 6, WHITE, 0.3)
				end
			end, 0.08)
		end)
	end
end

-- Bàn Thạch Phá Lãng: dậm chân bám đất (nứt đất), rồi một roi bổ dọc xẻ đôi mặt nước thành một đường
QUICK.RodStrike[3] = function(ctx)
	task.delay(0.2, function()
		SkillFX.groundCrack(ctx.Ground, 5, Color3.fromRGB(255, 190, 90), 10, 1.3)
		FXKit.ring(ctx.Ground + UP * 0.1, 1, 10, Color3.fromRGB(230, 200, 150), 0.45, Enum.Material.Neon, 0.3)
		localShake(ctx, 0.3, 0.25)
	end)
	task.delay(0.34, function()
		local from = ctx.Root + UP * 5.5
		SkillFX.lash(
			from,
			(from + ctx.Surface) / 2 + UP * 6,
			ctx.Surface,
			SkillFX.COLORS.RodStrike,
			0.6,
			function()
				local start = Vector3.new(ctx.Root.X, WATER_Y, ctx.Root.Z) + ctx.ToFish * 4
				local finish = ctx.Surface + ctx.ToFish * 7
				local length = (finish - start).Magnitude
				local steps = math.clamp(math.floor(length / 2.2), 4, 18)
				for i = 0, steps do
					task.delay(i * 0.018, function()
						local p = start:Lerp(finish, i / steps)
						FXKit.crystalSplash(p, WHITE, 3 + i / steps * 4, 4)
					end)
				end
				waterStreak(start + UP * 0.05, finish + UP * 0.05, WHITE, 0.7)
				SkillFX.lightBurst(ctx.Surface + UP, SkillFX.COLORS.RodStrike, 5)
				FXKit.crystalSplash(ctx.Surface, WHITE, 12, 14)
				localShake(ctx, 0.4, 0.3)
			end,
			0.08
		)
	end)
end

-- Lao móc: lao kim loại bay vòng (dây sáng nối về tay), cắm xuống nước
local function harpoon(from, target, color, onHit, flight, arc)
	local bag = {}
	local shaft = part(bag, {
		Name = "Harpoon",
		Size = Vector3.new(0.25, 0.25, 3.4),
		Position = from,
		Color = Color3.fromRGB(150, 155, 165),
		Material = Enum.Material.Metal,
	})
	local tip = spindle(bag, {
		Name = "HarpoonTip",
		Size = Vector3.new(0.55, 0.55, 1.2),
		Position = from,
		Color = color,
		Material = Enum.Material.Metal,
	})
	FXKit.trail(tip, ColorSequence.new(WHITE, color), 0.5, 0.2, 0.8)
	local rope =
		part(bag, { Name = "HarpoonRope", Color = Color3.fromRGB(255, 220, 140), Transparency = 0.2 })
	flight = flight or 0.22
	local done = false
	play(flight + 0.45, bag, function(t)
		local a = math.clamp(t / flight, 0, 1)
		local position = FXKit.arc(from, target, arc or 2.5, a)
		local ahead = FXKit.arc(from, target, arc or 2.5, math.min(1, a + 0.05))
		local direction = ahead - position
		local cf = if direction.Magnitude > 1e-3 then CFrame.lookAt(position, ahead) else shaft.CFrame
		shaft.CFrame = cf
		tip.CFrame = cf * CFrame.new(0, 0, -2.1)
		segment(rope, from, (cf * CFrame.new(0, 0, 1.7)).Position, 0.12)
		if a >= 1 then
			local fade = math.clamp((t - flight) / 0.4, 0, 1)
			shaft.Transparency, tip.Transparency, rope.Transparency = fade, fade, 0.2 + 0.8 * fade
			if not done then
				done = true
				onHit(target)
			end
		end
	end)
end

-- Phóng Lao Móc: lao bay như giáo, để vệt sáng, tóe nước lớn
QUICK.Harpoon[1] = function(ctx)
	task.delay(0.2, function()
		harpoon(ctx.Root + UP * 1.5, ctx.Surface - UP * 0.6, Color3.fromRGB(225, 230, 240), function(target)
			FXKit.crystalSplash(target + UP * 0.6, WHITE, 10, 12)
			FXKit.ring(target + UP * 0.7, 1, 12, Color3.fromRGB(200, 235, 255), 0.5)
		end)
	end)
end

-- Hàn Băng Liên Tiễn: năm móc băng xòe hình quạt, nổ sương giá, gai băng mọc trên mặt nước
local ICE = Color3.fromRGB(190, 235, 255)
local function iceSpikes(position, count, height)
	local bag = {}
	local spikes = {}
	for i = 1, count do
		local angle = i / count * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(0.4, 1.4)
		local h = height * rng:NextNumber(0.6, 1.1)
		local spike = spindle(bag, {
			Name = "IceSpike",
			Size = Vector3.new(0.5, 0.5, h),
			Color = ICE:Lerp(WHITE, rng:NextNumber(0, 0.5)),
			Material = Enum.Material.Glass,
			Transparency = 0.15,
		})
		local tilt = CFrame.Angles(rad(-90 + rng:NextNumber(-25, 25)), 0, rad(rng:NextNumber(-25, 25)))
		spikes[i] = { Part = spike, Base = position + offset, Tilt = tilt, Height = h }
	end
	play(1.1, bag, function(t)
		local grow = FXKit.easeOut(math.clamp(t / 0.12, 0, 1))
		local fade = math.clamp((t - 0.7) / 0.4, 0, 1)
		for _, spike in spikes do
			spike.Part.Size = Vector3.new(0.5, 0.5, math.max(0.05, spike.Height * grow))
			spike.Part.CFrame = CFrame.new(spike.Base)
				* spike.Tilt
				* CFrame.new(0, 0, -spike.Height * grow / 2)
			spike.Part.Transparency = 0.15 + 0.85 * fade
		end
	end)
end

QUICK.Harpoon[2] = function(ctx)
	local from = ctx.Root + UP * 2 + ctx.ToFish
	for k = -2, 2 do
		task.delay(0.26 + (math.abs(k) * 0.03), function()
			local target = ctx.Surface + ctx.Right * (k * 2) - ctx.ToFish * (math.abs(k) * 0.9)
			harpoon(from, target, ICE, function(hit)
				iceSpikes(hit, 3, 2.2)
				FXKit.crystalSplash(hit, ICE, 4, 5)
				if k == 0 then
					FXKit.ring(ctx.Surface + UP * 0.1, 1, 11, ICE, 0.6, Enum.Material.ForceField, 0)
					SkillFX.lightBurst(ctx.Surface + UP, ICE, 3)
					FXKit.burst(ctx.Surface + UP * 1.5, {
						Color = ColorSequence.new(WHITE, ICE),
						Count = 30,
						Speed = NumberRange.new(4, 10),
						Spread = Vector2.new(180, 180),
						LightEmission = 0.6,
						Acceleration = Vector3.new(0, -4, 0),
						Drag = 2,
						Lifetime = NumberRange.new(0.6, 1.1),
						Size = NumberSequence.new(0.25, 0.05),
					})
				end
			end, 0.24, 3)
		end)
	end
end

-- Bạch Hổ Xuyên Lãng: hồn bạch hổ trong suốt phóng dọc dây câu, vồ xuyên qua con cá rồi lặn mất
QUICK.Harpoon[3] = function(ctx)
	task.delay(0.24, function()
		local bag = {}
		local tiger = SkillFX.tiger(bag, 1.3)
		local from = ctx.Tip + UP * 0.5
		local through = ctx.Surface + ctx.ToFish * 5 - UP * 2.5
		local flight = 0.5
		local struck = false
		play(flight + 0.1, bag, function(t)
			local a = math.clamp(t / flight, 0, 1)
			local position = FXKit.arc(from, through, 4, a)
			local ahead = FXKit.arc(from, through, 4, math.min(1, a + 0.04))
			local direction = ahead - position
			local cf = if direction.Magnitude > 1e-3
				then CFrame.lookAt(position, ahead)
				else CFrame.new(position)
			tiger.Place(cf, t)
			tiger.Fade(if a < 0.12 then 1 - a / 0.12 elseif a > 0.85 then (a - 0.85) / 0.15 else 0)
			if a >= 0.72 and not struck then
				struck = true
				local center = ctx.Surface + UP * 1.2
				-- ba vết vuốt chéo quay về phía người chơi
				local face = CFrame.lookAt(center, center - ctx.ToFish)
				for i = -1, 1 do
					local claw = FXKit.part({
						Name = "Claw",
						Size = Vector3.new(0.25, 5, 0.1),
						CFrame = face * CFrame.new(i * 0.9, 0, 0) * CFrame.Angles(0, 0, rad(30)),
						Color = WHITE,
						Transparency = 0.05,
					})
					FXKit.tween(claw, 0.35, { Transparency = 1, Size = Vector3.new(0.05, 6, 0.1) })
					Debris:AddItem(claw, 0.4)
				end
				SkillFX.verticalRing(center, -ctx.ToFish, 2, 14, Color3.fromRGB(220, 240, 255), 0.4)
				SkillFX.lightBurst(center, Color3.fromRGB(170, 210, 255), 5)
				FXKit.crystalSplash(ctx.Surface, WHITE, 12, 14)
				localShake(ctx, 0.35, 0.3)
			end
		end)
	end)
end

-- Hồi Sức: hít sâu, lá xanh xoáy quanh người bay lên
QUICK.SecondWind[1] = function(ctx)
	local green = SkillFX.COLORS.SecondWind
	local bag = {}
	local leaves = {}
	for i = 1, 16 do
		leaves[i] = part(bag, {
			Name = "Leaf",
			Size = Vector3.new(0.55, 0.05, 0.3),
			Color = Color3.fromRGB(70, 200, 90):Lerp(green, (i % 4) / 4),
			Transparency = 0.05,
		})
	end
	FXKit.ring(ctx.Ground + UP * 0.05, 2, 10, green, 0.6, Enum.Material.ForceField, 0)
	play(1.1, bag, function(t)
		local a = math.clamp(t / 1.1, 0, 1)
		for i, leaf in leaves do
			local angle = t * 6 + i / #leaves * math.pi * 2
			local radius = 2.6 - a * 1.2 + math.sin(i) * 0.3
			local height = a * 6 + (i % 4) * 0.35
			local p = ctx.Ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius + UP * height
			leaf.CFrame = CFrame.new(p) * CFrame.Angles(t * 9 + i, t * 5, t * 7 + i * 0.5)
			leaf.Transparency = 0.05 + 0.95 * math.max(0, (a - 0.75) / 0.25)
		end
	end)
	FXKit.burst(ctx.Root, {
		Color = ColorSequence.new(WHITE, green),
		Count = 18,
		Speed = NumberRange.new(3, 6),
		Spread = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 6, 0),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.6, 1),
	})
	FXKit.flashCharacter(ctx.Character, green, 0.5)
end

-- Liên Hoa Tĩnh Tọa: đài sen sáng nở dưới chân, ngồi kiết già một nhịp, cánh sen bay lên
QUICK.SecondWind[2] = function(ctx)
	local pink = Color3.fromRGB(255, 170, 210)
	local bag = {}
	local lotus = SkillFX.lotus(bag, 2.6)
	local glow = Instance.new("PointLight")
	glow.Color = pink
	glow.Range = 12
	glow.Brightness = 2
	glow.Parent = bag[#bag]
	local floating = {}
	for i = 1, 8 do
		floating[i] = spindle(bag, {
			Name = "FloatPetal",
			Size = Vector3.new(0.35, 0.06, 0.7),
			Color = pink:Lerp(WHITE, (i % 3) * 0.25),
			Transparency = 1,
		})
	end
	play(1.4, bag, function(t)
		local open = FXKit.easeOut(math.clamp(t / 0.22, 0, 1))
		lotus.Place(ctx.Ground, open, t * 0.6)
		lotus.Fade(math.clamp((t - 1) / 0.4, 0, 1))
		for i, petal in floating do
			local s = math.clamp((t - 0.3 - i * 0.03) / 1, 0, 1)
			local angle = i / #floating * math.pi * 2 + t
			local p = ctx.Ground
				+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * (1.5 + s * 1.5)
				+ UP * (0.5 + s * 5)
			petal.CFrame = CFrame.new(p) * CFrame.Angles(t * 3 + i, t * 2, 0)
			petal.Transparency = if s <= 0 then 1 else 0.1 + 0.9 * s
		end
	end)
	FXKit.burst(ctx.Ground + UP * 0.6, {
		Color = ColorSequence.new(pink, SkillFX.COLORS.SecondWind),
		Count = 22,
		Speed = NumberRange.new(2, 5),
		Spread = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, 4, 0),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.7, 1.2),
	})
	FXKit.flashCharacter(ctx.Character, pink, 0.6)
end

-- Kim Thân Hộ Thể: pháp tướng vàng nhiều tay trồi lên sau lưng, cột sáng vàng hồi máu
QUICK.SecondWind[3] = function(ctx)
	local gold = Color3.fromRGB(255, 215, 100)
	local bag = {}
	local guardian = SkillFX.guardian(bag, 1)
	local behind = ctx.Ground - ctx.ToFish * 3
	local pillar = SkillFX.lightPillar(bag, ctx.Ground, 14, 3.2, gold)
	pillar.Transparency = 1
	play(1.7, bag, function(t)
		local rise = FXKit.easeOut(math.clamp(t / 0.35, 0, 1))
		local open = math.clamp((t - 0.25) / 0.35, 0, 1)
		local cf = CFrame.lookAt(behind, behind + ctx.ToFish) * CFrame.new(0, (rise - 1) * 7, 0)
		guardian.Place(cf, open)
		guardian.Fade(if t < 0.2 then 1 - t / 0.2 else math.clamp((t - 1.25) / 0.45, 0, 1))
		pillar.Transparency = if t < 0.15
			then 1 - t / 0.15 * 0.6
			else 0.4 + 0.6 * math.clamp((t - 0.6) / 0.6, 0, 1)
	end)
	FXKit.burst(ctx.Root, {
		Color = ColorSequence.new(WHITE, gold),
		Count = 26,
		Speed = NumberRange.new(3, 7),
		Spread = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 5, 0),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.6, 1.1),
	})
	FXKit.flashCharacter(ctx.Character, gold, 0.7)
end

-- Hiệu ứng chiêu nhanh. character = người ra chiêu (nil = người chơi này)
function SkillFX.quick(skillId, form, character, rootPosition, surface)
	local set = QUICK[skillId]
	local effect = set and (set[form] or set[1])
	if not effect then
		return false
	end
	local ctx = context(character or player.Character, rootPosition, surface)
	local ok, err = pcall(effect, ctx)
	if not ok then
		warn("[SkillFX] " .. skillId .. ": " .. tostring(err))
	end
	return true
end

-- ===== Cảnh của chiêu có cutscene (dùng chung: cutscene của mình + bản gọn cho người chơi khác) =====
-- run = { Bag, every(fn(t)), at(giây, fn), shake(amount), flash(color, strength), grade(props, seconds)?,
--         Local = true khi là cutscene của mình, BuffDuration }
local SCENES = { ShockNet = {}, SeaFury = {}, Whirlpool = {} }

local function fishModel(ctx)
	return SkillFX.fishNear(ctx.Surface, 30)
end

local function highlightFish(run, ctx, fill, outline, fillTransparency)
	local fish = fishModel(ctx)
	if not fish then
		return nil
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "SkillHold"
	highlight.FillColor = fill
	highlight.OutlineColor = outline
	highlight.FillTransparency = fillTransparency or 0.35
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = fish
	track(run.Bag, highlight)
	return highlight
end

-- Lưới Điện (bản gọn cho người chơi khác; cutscene của mình có bản riêng trong CutsceneController)
SCENES.ShockNet[1] = function(ctx, D, run)
	local volt = SkillFX.COLORS.ShockNet
	local cyan = Color3.fromRGB(110, 220, 255)
	local bars = {}
	for i = 1, 10 do
		bars[i] = part(run.Bag, { Name = "Net", Color = if i % 2 == 0 then cyan else volt })
	end
	local bolts = {}
	for i = 1, 6 do
		bolts[i] = part(run.Bag, { Name = "Bolt", Color = volt, Transparency = 1 })
	end
	run.every(function(t)
		local a = math.clamp((t - D * 0.15) / (D * 0.3), 0, 1)
		local center = ctx.Surface + UP * (8 * (1 - FXKit.easeIn(a)) + 0.6)
		local half = 1 + 5 * FXKit.easeOut(a)
		for i, b in bars do
			local k = ((i - 1) % 5 - 2) / 2 * half
			if i <= 5 then
				segment(b, center + Vector3.new(k, 0, -half), center + Vector3.new(k, 0, half), 0.16)
			else
				segment(b, center + Vector3.new(-half, 0, k), center + Vector3.new(half, 0, k), 0.16)
			end
			b.Transparency = if a <= 0 then 1 else 0.05
		end
		local live = t > D * 0.45
		for _, bolt in bolts do
			if live and rng:NextNumber() < 0.5 then
				local p = ctx.Surface
					+ Vector3.new(rng:NextNumber(-5, 5), rng:NextNumber(0, 3), rng:NextNumber(-5, 5))
				segment(
					bolt,
					p,
					p + Vector3.new(rng:NextNumber(-3, 3), rng:NextNumber(-1, 3), rng:NextNumber(-3, 3)),
					0.25
				)
				bolt.Transparency = 0
			else
				bolt.Transparency = 1
			end
		end
	end)
	run.at(D * 0.45, function()
		SkillFX.lightBurst(ctx.Surface + UP, volt, 5)
		FXKit.crystalSplash(ctx.Surface, volt, 10, 10)
	end)
end

-- Bát Quái Khóa Ngư: bát quái mở dưới cá, tám cột sáng quẻ dựng lên, xích sáng ghim chặt
SCENES.ShockNet[2] = function(ctx, D, run)
	local gold = GOLD
	local center = ctx.Surface + UP * 0.15
	local radius = 7
	local bagua = SkillFX.bagua(run.Bag, radius, gold)
	local pillars, chains = {}, {}
	for i = 1, 8 do
		pillars[i] = part(run.Bag, {
			Name = "TrigramPillar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.1, 1.1, 1.1),
			Color = gold:Lerp(WHITE, 0.4),
			Transparency = 1,
		})
		chains[i] =
			part(run.Bag, { Name = "LockChain", Color = Color3.fromRGB(255, 240, 170), Transparency = 1 })
	end
	local holder = part(
		run.Bag,
		{ Name = "BaguaLight", Size = Vector3.one, Position = center + UP * 3, Transparency = 1 }
	)
	local light = Instance.new("PointLight")
	light.Color = gold
	light.Range = 30
	light.Brightness = 0
	light.Parent = holder
	local fishCenter = ctx.Surface + UP * 1.5
	run.every(function(t)
		local open = FXKit.easeOut(math.clamp((t - D * 0.12) / (D * 0.25), 0, 1))
		local spin = t * (1.6 - open) + open * 0.6
		local fade = math.clamp((t - D * 0.9) / (D * 0.1), 0, 1)
		bagua.Place(center, spin, math.max(0.05, open))
		bagua.Fade(if open <= 0 then 1 else fade)
		light.Brightness = 4 * open * (1 - fade)
		local rise = FXKit.easeOut(math.clamp((t - D * 0.42) / (D * 0.12), 0, 1))
		local lock = math.clamp((t - D * 0.58) / (D * 0.08), 0, 1)
		for i, pillar in pillars do
			local base = bagua.vertex(center, spin, math.max(0.05, open), i)
			local height = 16 * rise
			pillar.Size = Vector3.new(math.max(0.1, height), 1.1, 1.1)
			pillar.CFrame = CFrame.new(base + UP * height / 2) * CFrame.Angles(0, 0, rad(90))
			pillar.Transparency = if rise <= 0 then 1 else 0.2 + 0.8 * fade
			local from = base + UP * 5 * rise
			segment(chains[i], from, from:Lerp(fishCenter, lock), 0.18)
			chains[i].Transparency = if lock <= 0 then 1 else 0.05 + 0.95 * fade
		end
	end)
	run.at(D * 0.6, function()
		highlightFish(run, ctx, gold, WHITE, 0.4)
		SkillFX.lightBurst(fishCenter, gold, 6)
		run.shake(0.5)
		run.flash(gold, 0.6)
	end)
end

-- Âm Dương Định Hải: đĩa âm dương khổng lồ xoay trên biển, trời tối, cá đông cứng trong ánh đen trắng
SCENES.ShockNet[3] = function(ctx, D, run)
	local radius = 10
	local disc = SkillFX.yinYang(run.Bag, radius)
	local beam = SkillFX.lightPillar(run.Bag, ctx.Surface, 40, 5, WHITE)
	beam.Transparency = 1
	local ringA = part(run.Bag, {
		Name = "SealRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, 1, 1),
		Color = BLACK,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 1,
	})
	if run.grade then
		run.grade({ Saturation = -1, Brightness = -0.12, Contrast = 0.35 }, D * 0.25)
	end
	run.every(function(t)
		local open = FXKit.easeOut(math.clamp((t - D * 0.08) / (D * 0.25), 0, 1))
		local fade = math.clamp((t - D * 0.9) / (D * 0.1), 0, 1)
		local spin = t * (6 - 4.5 * open)
		disc.Place(ctx.Surface + UP * 0.12, spin, math.max(0.05, open))
		disc.Fade(if open <= 0 then 1 else fade)
		local freeze = math.clamp((t - D * 0.35) / (D * 0.1), 0, 1)
		beam.Transparency = if freeze <= 0 then 1 else 0.55 + 0.45 * math.max(fade, 1 - freeze)
		local pulse = math.clamp((t - D * 0.7) / (D * 0.2), 0, 1)
		local d = 4 + pulse * 30
		ringA.Size = Vector3.new(0.1, d, d)
		ringA.CFrame = FXKit.flatCFrame(ctx.Surface + UP * 0.2)
		ringA.Transparency = if pulse <= 0 then 1 else 0.2 + 0.8 * pulse
	end)
	run.at(D * 0.35, function()
		highlightFish(run, ctx, WHITE, BLACK, 0.1)
		SkillFX.lightBurst(ctx.Surface + UP * 1.5, WHITE, 6)
		run.flash(WHITE, 0.7)
		run.shake(0.4)
	end)
	run.at(D * 0.7, function()
		FXKit.ring(ctx.Surface + UP * 0.25, 4, 34, WHITE, D * 0.25)
	end)
end

-- Cuồng Nộ Biển Cả (bản gọn): nứt đất đỏ, bùng hào quang
SCENES.SeaFury[1] = function(ctx, D, run)
	local red = SkillFX.COLORS.SeaFury
	run.at(D * 0.25, function()
		SkillFX.groundCrack(ctx.Ground, 6, red, 10, 1.4)
		FXKit.ring(ctx.Ground + UP * 0.1, 2, 14, red, 0.5)
	end)
	run.at(D * 0.7, function()
		SkillFX.lightBurst(ctx.Root, red, 6)
		run.shake(0.5)
		if not run.Local then
			SkillFX.aura(ctx.Character, "Fire", (run.BuffDuration or 8) + D * 0.3)
		end
	end)
end

-- Hỏa Long Nhập Thể: rồng lửa quấn xoắn quanh người rồi lao vào ngực; hào quang lửa suốt thời gian tăng lực
SCENES.SeaFury[2] = function(ctx, D, run)
	local fire = Color3.fromRGB(255, 110, 30)
	local chest = ctx.Root + UP * 0.8
	local start = D * 0.08
	local coil = D * 0.62
	local dive = D * 0.12
	local dragon = SkillFX.serpent(run.Bag, fire, 14, 1.5, function(t)
		local local_t = t - start
		if local_t <= coil then
			local a = math.clamp(local_t / coil, 0, 1)
			local angle = local_t * 7
			local radius = 4.5 - 1.2 * a
			return ctx.Ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius + UP * (1 + a * 7)
		end
		local a = math.clamp((local_t - coil) / dive, 0, 1)
		local angle = coil * 7
		local from = ctx.Ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 3.3 + UP * 8
		return from:Lerp(chest, FXKit.easeIn(a))
	end)
	local flames = Instance.new("ParticleEmitter")
	flames.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), fire)
	flames.LightEmission = 1
	flames.Size = NumberSequence.new(1.6, 0)
	flames.Transparency = NumberSequence.new(0.3, 1)
	flames.Lifetime = NumberRange.new(0.3, 0.6)
	flames.Speed = NumberRange.new(1, 3)
	flames.SpreadAngle = Vector2.new(180, 180)
	flames.Rate = 60
	flames.Parent = dragon.Head
	run.at(D * 0.05, function()
		FXKit.burst(ctx.Ground + UP * 0.5, {
			Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), fire),
			Count = 30,
			Speed = NumberRange.new(5, 11),
			Spread = Vector2.new(30, 30),
			Acceleration = Vector3.new(0, 8, 0),
			LightEmission = 1,
			Lifetime = NumberRange.new(0.5, 0.9),
		})
		SkillFX.groundCrack(ctx.Ground, 4, fire, 8, 1.2)
	end)
	run.every(function(t)
		if t >= start then
			dragon.Update(t)
		end
		dragon.Fade(if t < start then 1 elseif t > start + coil + dive then 1 else 0)
	end)
	run.at(start + coil + dive, function()
		SkillFX.lightBurst(chest, fire, 7)
		SkillFX.verticalRing(chest, ctx.ToFish, 2, 16, fire, 0.4)
		run.shake(0.7)
		run.flash(fire, 0.6)
		SkillFX.aura(ctx.Character, "Fire", (run.BuffDuration or 8) + D * 0.2)
	end)
end

-- Tứ Linh Hộ Thể: long, lân, quy, phụng lượn quanh người rồi hòa thành hào quang vàng
SCENES.SeaFury[3] = function(ctx, D, run)
	local chest = ctx.Root + UP * 0.8
	local beasts = {
		{ Model = qilin(run.Bag), Height = 1.4, Phase = 0, Bob = 0.3 },
		{ Model = turtle(run.Bag), Height = 1.2, Phase = math.pi * 0.5, Bob = 0.2 },
		{ Model = phoenix(run.Bag), Height = 5.5, Phase = math.pi, Bob = 0.6 },
	}
	local orbit = { From = D * 0.1, To = D * 0.72, Merge = D * 0.86 }
	local function orbitPoint(t, phase, height)
		local angle = t * 2.6 + phase
		local merge = math.clamp((t - orbit.To) / (orbit.Merge - orbit.To), 0, 1)
		local radius = 6.5 * (1 - FXKit.easeIn(merge)) + 0.3
		local p = ctx.Ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius + UP * height
		return p:Lerp(chest, FXKit.easeIn(merge)), angle, merge
	end
	local dragon = SkillFX.serpent(run.Bag, Color3.fromRGB(80, 230, 170), 10, 1.1, function(t)
		return (orbitPoint(t, math.pi * 1.5, 4 + math.sin(t * 3) * 0.6))
	end)
	local ring = FXKit.ring(ctx.Ground + UP * 0.1, 2, 14, GOLD, D * 0.4)
	track(run.Bag, ring)
	run.every(function(t)
		local visible = t >= orbit.From
		for _, beast in beasts do
			local p, angle, merge =
				orbitPoint(t, beast.Phase, beast.Height + math.sin(t * 4 + beast.Phase) * beast.Bob)
			local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
			beast.Model.Place(CFrame.lookAt(p, p + tangent), t)
			beast.Model.Fade(if not visible then 1 else merge)
		end
		dragon.Update(t)
		local _, _, merge = orbitPoint(t, 0, 0)
		dragon.Fade(if not visible then 1 else merge)
	end)
	run.at(orbit.Merge, function()
		SkillFX.lightBurst(chest, GOLD, 8)
		FXKit.ring(ctx.Ground + UP * 0.1, 2, 20, GOLD, 0.6)
		run.shake(0.6)
		run.flash(GOLD, 0.6)
		SkillFX.aura(ctx.Character, "Gold", (run.BuffDuration or 8) + D * 0.15)
	end)
end

-- Xoáy Nước Thần (bản gọn): vòng xoáy kéo xuống rồi cột nước hất lên
SCENES.Whirlpool[1] = function(ctx, D, run)
	local rings = {}
	for i = 1, 4 do
		rings[i] = part(run.Bag, {
			Name = "Whirl",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.1, 4, 4),
			Color = Color3.fromRGB(120, 210, 255):Lerp(WHITE, i * 0.12),
			Material = Enum.Material.ForceField,
			Transparency = 0.3,
		})
	end
	local spout = SkillFX.waterSpout(run.Bag, 2.4, 8)
	run.every(function(t)
		for i, ring in rings do
			local d = (16 - i * 3) * (1 - 0.3 * math.sin(t * 3 + i))
			ring.Size = Vector3.new(0.1, d, d)
			ring.CFrame = FXKit.flatCFrame(ctx.Surface + UP * (0.1 - i * 0.05), t * (3 + i))
			ring.Transparency = if t > D * 0.85 then 1 else 0.3
		end
		local rise = math.clamp((t - D * 0.6) / (D * 0.15), 0, 1)
		spout.Place(ctx.Surface, 18 * rise, t, if rise <= 0 or t > D * 0.95 then 1 else 0)
	end)
	run.at(D * 0.75, function()
		FXKit.crystalSplash(ctx.Surface, WHITE, 18, 16)
		run.shake(0.6)
	end)
end

-- Long Quyển Hải: vòi rồng nước trồi lên, đầu rồng nước vươn ra rồi giáng xuống con cá
SCENES.Whirlpool[2] = function(ctx, D, run)
	local water = Color3.fromRGB(90, 190, 255)
	local spout = SkillFX.waterSpout(run.Bag, 3.2, 14)
	local top = 22
	local emerge, loop, slam = D * 0.4, D * 0.35, D * 0.12
	local dragon = SkillFX.serpent(run.Bag, water, 14, 1.8, function(t)
		local local_t = t - emerge
		local peak = ctx.Surface + UP * top
		if local_t <= loop then
			local a = local_t / loop
			local angle = a * math.pi * 2
			return peak + Vector3.new(math.cos(angle) * 7, 3 + math.sin(a * math.pi) * 4, math.sin(angle) * 7)
		end
		local a = math.clamp((local_t - loop) / slam, 0, 1)
		local from = peak + Vector3.new(7, 3, 0)
		return from:Lerp(ctx.Surface, FXKit.easeIn(a))
	end)
	run.every(function(t)
		local rise = FXKit.easeOut(math.clamp((t - D * 0.08) / (D * 0.35), 0, 1))
		local collapse = math.clamp((t - (emerge + loop + slam)) / (D * 0.08), 0, 1)
		spout.Place(
			ctx.Surface,
			math.max(0.1, top * rise * (1 - collapse)),
			t,
			if rise <= 0 then 1 else collapse
		)
		if t >= emerge then
			dragon.Update(t)
		end
		dragon.Fade(if t < emerge or t > emerge + loop + slam + 0.05 then 1 else 0)
	end)
	run.at(D * 0.06, function()
		FXKit.ring(ctx.Surface + UP * 0.1, 2, 14, water, 0.6)
	end)
	run.at(emerge, function()
		FXKit.crystalSplash(ctx.Surface + UP * top, WHITE, 10, 10)
	end)
	run.at(emerge + loop + slam, function()
		FXKit.crystalSplash(ctx.Surface, WHITE, 26, 20)
		FXKit.ring(ctx.Surface + UP * 0.2, 3, 44, water:Lerp(WHITE, 0.4), 0.8)
		SkillFX.lightBurst(ctx.Surface + UP * 2, water, 8)
		run.shake(0.9)
		run.flash(WHITE, 0.7)
	end)
end

-- Khai Hải Phá Thiên: giơ cần, biển rẽ đôi, cột sáng xé mây, một nhát giáng xuống với sóng xung kích lớn
SCENES.Whirlpool[3] = function(ctx, D, run)
	local water = Color3.fromRGB(70, 160, 230)
	local start = Vector3.new(ctx.Root.X, WATER_Y, ctx.Root.Z) + ctx.ToFish * 4
	local finish = ctx.Surface + ctx.ToFish * 14
	local length = (finish - start).Magnitude
	local mid = (start + finish) / 2
	local along = CFrame.lookAt(mid, finish)
	local walls = {}
	for i, side in { -1, 1 } do
		walls[i] = {
			Side = side,
			Body = part(run.Bag, {
				Name = "WaterWall",
				Size = Vector3.new(3, 1, length),
				Color = water,
				Material = Enum.Material.Glass,
				Transparency = 0.3,
			}),
			Foam = part(
				run.Bag,
				{ Name = "WallFoam", Size = Vector3.new(3.4, 0.5, length), Color = WHITE, Transparency = 0.2 }
			),
		}
	end
	local trench = part(run.Bag, {
		Name = "Trench",
		Size = Vector3.new(1, 0.1, length),
		Color = Color3.fromRGB(40, 60, 80),
		Material = Enum.Material.Sand,
		Transparency = 1,
	})
	local tipGlow = ball(
		run.Bag,
		{ Name = "RodGlow", Size = Vector3.one * 1.2, Position = ctx.Tip, Color = GOLD, Transparency = 1 }
	)
	local glow = Instance.new("PointLight")
	glow.Color = GOLD
	glow.Range = 16
	glow.Brightness = 0
	glow.Parent = tipGlow
	local pillar = SkillFX.lightPillar(run.Bag, ctx.Surface, 260, 1, Color3.fromRGB(255, 250, 220))
	pillar.Transparency = 1
	local cloud = part(run.Bag, {
		Name = "CloudTear",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.5, 1, 1),
		Color = WHITE,
		Transparency = 1,
	})
	local slamAt = D * 0.8
	run.every(function(t)
		local charge = math.clamp(t / (D * 0.2), 0, 1)
		local tip = SkillFX.rodTip(ctx.Character) or ctx.Tip
		tipGlow.Position = tip
		tipGlow.Transparency = if t > slamAt then 1 else 0.6 - 0.5 * charge
		glow.Brightness = if t > slamAt then 0 else 4 * charge
		local part_a = FXKit.easeOut(math.clamp((t - D * 0.15) / (D * 0.3), 0, 1))
		local crash = math.clamp((t - slamAt - 0.05) / (D * 0.1), 0, 1)
		local height = 11 * part_a * (1 - crash)
		local gap = 1 + 6 * part_a
		for _, wall in walls do
			local offset = along * CFrame.new(wall.Side * (gap + 1.5), height / 2, 0)
			wall.Body.Size = Vector3.new(3, math.max(0.1, height), length)
			wall.Body.CFrame = offset
			wall.Foam.CFrame = offset * CFrame.new(0, height / 2 + 0.2, 0)
			wall.Body.Transparency = if height < 0.2 then 1 else 0.3
			wall.Foam.Transparency = if height < 0.2 then 1 else 0.2
		end
		trench.Size = Vector3.new(gap * 2, 0.1, length)
		trench.CFrame = along * CFrame.new(0, 0.06, 0)
		trench.Transparency = if part_a <= 0 or crash >= 1 then 1 else 0.15 + 0.85 * crash
		local beam = math.clamp((t - D * 0.42) / (D * 0.12), 0, 1)
		local fade = math.clamp((t - slamAt) / (D * 0.15), 0, 1)
		local width = 9 * FXKit.easeOut(beam) * (1 - fade) + 0.1
		pillar.Size = Vector3.new(260, width, width)
		pillar.Transparency = if beam <= 0 then 1 else 0.15 + 0.85 * fade
		local tear = 20 + 120 * FXKit.easeOut(beam)
		cloud.Size = Vector3.new(0.5, tear, tear)
		cloud.CFrame = FXKit.flatCFrame(ctx.Surface + UP * 140)
		cloud.Transparency = if beam <= 0 then 1 else 0.3 + 0.7 * fade
	end)
	run.at(D * 0.42, function()
		run.flash(Color3.fromRGB(255, 250, 220), 0.5)
		run.shake(0.4)
	end)
	run.at(slamAt, function()
		SkillFX.lightBurst(ctx.Surface + UP * 2, Color3.fromRGB(255, 245, 200), 12)
		FXKit.crystalSplash(ctx.Surface, WHITE, 32, 24)
		FXKit.ring(ctx.Surface + UP * 0.2, 4, 70, WHITE, 1)
		FXKit.ring(ctx.Surface + UP * 0.3, 2, 40, GOLD, 0.7)
		run.shake(1.2)
		run.flash(WHITE, 0.9)
		for i = 0, 6 do
			task.delay(i * 0.03, function()
				for _, side in { -1, 1 } do
					local p = (along * CFrame.new(side * 7, 0, -length / 2 + i / 6 * length)).Position
					FXKit.crystalSplash(Vector3.new(p.X, WATER_Y, p.Z), WHITE, 6, 5)
				end
			end)
		end
	end)
end

-- Cảnh chiêu (dùng cho cutscene). Trả về false nếu thức này không có cảnh dùng chung.
function SkillFX.scene(skillId, form, ctx, duration, run)
	local set = SCENES[skillId]
	local scene = set and set[form]
	if not scene then
		return false
	end
	scene(ctx, duration, run)
	return true
end

-- ===== Tư thế nhân vật (ProceduralAnim clip) =====
local STANCE = {
	rLegOut = 14,
	lLegOut = 14,
	rLegFwd = 10,
	lLegFwd = -8,
	rKnee = 25,
	lKnee = 22,
	rootDrop = 0.35,
	torsoBend = 10,
	rArmFwd = 55,
	rElbow = 45,
	lArmFwd = 45,
	lArmOut = -10,
	lElbow = 80,
	neckNod = -4,
}

local function pose(extra)
	local result = table.clone(STANCE)
	for field, value in extra do
		result[field] = value
	end
	return result
end

local POWER = pose({
	rLegOut = 22,
	lLegOut = 22,
	rKnee = 40,
	lKnee = 40,
	rootDrop = 0.7,
	rArmOut = 55,
	lArmOut = 55,
	rArmFwd = 25,
	lArmFwd = 25,
	rElbow = 115,
	lElbow = 115,
	torsoBend = 8,
	neckNod = -6,
})

local LASH_UP = { rArmFwd = 175, rElbow = 40, torsoBend = -10, torsoTurn = -10, lArmFwd = 30 }
local LASH_DOWN = { rArmFwd = 60, rElbow = 0, torsoBend = 22, torsoTurn = 15, lArmFwd = 20, rLegFwd = 12 }
local LOTUS = {
	rLegFwd = -6,
	lLegFwd = -6,
	rLegOut = -90,
	lLegOut = -90,
	rLegTwist = -135,
	lLegTwist = -135,
	rKnee = 130,
	lKnee = 130,
	rootDrop = 1.55,
	rArmFwd = 60,
	rArmOut = -35,
	rElbow = 95,
	lArmFwd = 60,
	lArmOut = -35,
	lElbow = 95,
	neckNod = 10,
}
local PRAY = pose({
	rArmFwd = 62,
	rArmOut = -36,
	rElbow = 95,
	lArmFwd = 62,
	lArmOut = -36,
	lElbow = 95,
	neckNod = 12,
	torsoBend = 2,
})

local QUICK_CLIPS = {
	RodStrike = {
		{
			Duration = 0.45,
			Keys = {
				{ t = 0.12, pose = LASH_UP, ease = "out" },
				{ t = 0.24, pose = LASH_DOWN, ease = "in" },
				{ t = 0.45, pose = STANCE },
			},
		},
		{
			Duration = 0.58,
			Keys = {
				{
					t = 0.07,
					pose = { rArmFwd = 160, rArmOut = 20, torsoTurn = -15, torsoBend = -6 },
					ease = "out",
				},
				{
					t = 0.14,
					pose = { rArmFwd = 55, rArmOut = -10, torsoTurn = 18, torsoBend = 18 },
					ease = "in",
				},
				{
					t = 0.21,
					pose = { rArmFwd = 150, rArmOut = -30, torsoTurn = 20, torsoBend = -6 },
					ease = "out",
				},
				{
					t = 0.28,
					pose = { rArmFwd = 55, rArmOut = 15, torsoTurn = -15, torsoBend = 18 },
					ease = "in",
				},
				{
					t = 0.36,
					pose = { rArmFwd = 178, rElbow = 30, torsoBend = -12, lArmFwd = 40 },
					ease = "out",
				},
				{
					t = 0.44,
					pose = { rArmFwd = 45, rElbow = 0, torsoBend = 26, rootDrop = 0.5, rLegFwd = 16 },
					ease = "in",
				},
				{ t = 0.58, pose = STANCE },
			},
		},
		{
			Duration = 0.6,
			Keys = {
				{
					t = 0.12,
					pose = pose({ rLegFwd = 60, rKnee = 85, lKnee = 10, rootDrop = 0.1, torsoBend = -4 }),
					ease = "out",
				},
				{
					t = 0.2,
					pose = pose({ rLegOut = 26, lLegOut = 26, rKnee = 45, lKnee = 45, rootDrop = 0.8 }),
					ease = "in",
				},
				{
					t = 0.32,
					pose = pose({
						rLegOut = 26,
						lLegOut = 26,
						rKnee = 45,
						lKnee = 45,
						rootDrop = 0.8,
						rArmFwd = 178,
						rElbow = 30,
						lArmFwd = 160,
						torsoBend = -12,
					}),
					ease = "out",
				},
				{
					t = 0.42,
					pose = pose({
						rLegOut = 26,
						lLegOut = 26,
						rKnee = 50,
						lKnee = 50,
						rootDrop = 0.9,
						rArmFwd = 40,
						rElbow = 0,
						lArmFwd = 30,
						torsoBend = 30,
					}),
					ease = "in",
				},
				{ t = 0.6, pose = STANCE },
			},
		},
	},
	Harpoon = {
		{
			Duration = 0.55,
			Keys = {
				{
					t = 0.2,
					pose = {
						rArmFwd = -35,
						rArmOut = 20,
						rElbow = 60,
						torsoTurn = -30,
						lArmFwd = 70,
						lLegFwd = 15,
					},
					ease = "out",
				},
				{
					t = 0.3,
					pose = {
						rArmFwd = 120,
						rElbow = 5,
						torsoTurn = 25,
						torsoBend = 14,
						lArmFwd = 0,
						rLegFwd = 15,
					},
					ease = "in",
				},
				{ t = 0.55, pose = STANCE },
			},
		},
		{
			Duration = 0.55,
			Keys = {
				{
					t = 0.18,
					pose = pose({
						rArmFwd = -30,
						lArmFwd = -30,
						rArmOut = 30,
						lArmOut = 30,
						rElbow = 40,
						lElbow = 40,
						torsoBend = -10,
					}),
					ease = "out",
				},
				{
					t = 0.28,
					pose = pose({
						rArmFwd = 100,
						lArmFwd = 100,
						rArmOut = 28,
						lArmOut = 28,
						rElbow = 0,
						lElbow = 0,
						torsoBend = 16,
						rootDrop = 0.5,
					}),
					ease = "in",
				},
				{ t = 0.55, pose = STANCE },
			},
		},
		{
			Duration = 0.6,
			Keys = {
				{
					t = 0.14,
					pose = pose({
						rArmFwd = 40,
						rElbow = 100,
						torsoTurn = -25,
						rootDrop = 0.45,
						lArmFwd = 70,
					}),
					ease = "out",
				},
				{
					t = 0.26,
					pose = pose({
						rArmFwd = 95,
						rElbow = 0,
						torsoTurn = 22,
						torsoBend = 14,
						lLegFwd = 28,
						lKnee = 35,
						rootDrop = 0.55,
						lArmFwd = -20,
					}),
					ease = "in",
				},
				{ t = 0.6, pose = STANCE },
			},
		},
	},
	SecondWind = {
		{
			Duration = 0.6,
			Keys = {
				{
					t = 0.2,
					pose = {
						rArmOut = 110,
						lArmOut = 110,
						rArmFwd = 20,
						lArmFwd = 20,
						torsoBend = -14,
						neckNod = -25,
						rootDrop = -0.1,
					},
					ease = "out",
				},
				{
					t = 0.42,
					pose = {
						rArmOut = 115,
						lArmOut = 115,
						rArmFwd = 22,
						lArmFwd = 22,
						torsoBend = -16,
						neckNod = -28,
					},
				},
				{ t = 0.6, pose = STANCE },
			},
		},
		{
			Duration = 0.62,
			Keys = {
				{ t = 0.16, pose = LOTUS, ease = "out" },
				{ t = 0.46, pose = LOTUS },
				{ t = 0.62, pose = STANCE },
			},
		},
		{
			Duration = 0.6,
			Keys = {
				{ t = 0.15, pose = PRAY, ease = "out" },
				{ t = 0.45, pose = PRAY },
				{ t = 0.6, pose = STANCE },
			},
		},
	},
}

-- Tư thế suốt cutscene (D giây) theo kỹ năng / thức
local function cutsceneClip(skillId, form, D)
	local keys
	if skillId == "ShockNet" and form == 2 then
		local seal = pose({
			rArmFwd = 80,
			rArmOut = -32,
			rElbow = 70,
			lArmFwd = 80,
			lArmOut = -32,
			lElbow = 70,
			torsoBend = 4,
		})
		local press = pose({
			rArmFwd = 50,
			rArmOut = -20,
			rElbow = 10,
			lArmFwd = 50,
			lArmOut = -20,
			lElbow = 10,
			torsoBend = 18,
			rootDrop = 0.6,
		})
		keys = {
			{ t = 0.15, pose = seal, ease = "out" },
			{ t = D * 0.5, pose = seal },
			{ t = D * 0.6, pose = press, ease = "in" },
			{ t = D, pose = press },
		}
	elseif skillId == "ShockNet" and form == 3 then
		local spread = pose({
			rArmOut = 88,
			lArmOut = 88,
			rArmFwd = 10,
			lArmFwd = 10,
			rElbow = 5,
			lElbow = 5,
			torsoBend = -8,
			neckNod = -12,
		})
		local push = pose({
			rArmFwd = 70,
			lArmFwd = 70,
			rArmOut = 10,
			lArmOut = 10,
			rElbow = 5,
			lElbow = 5,
			torsoBend = 14,
			rootDrop = 0.6,
		})
		keys = {
			{ t = D * 0.2, pose = spread, ease = "out" },
			{ t = D * 0.32, pose = spread },
			{ t = D * 0.42, pose = push, ease = "in" },
			{ t = D, pose = push },
		}
	elseif skillId == "SeaFury" and form == 2 then
		local open = pose({
			rArmOut = 100,
			lArmOut = 100,
			rArmFwd = 20,
			lArmFwd = 20,
			rElbow = 20,
			lElbow = 20,
			torsoBend = -10,
			neckNod = -18,
		})
		local fists = pose({
			rArmFwd = 50,
			lArmFwd = 50,
			rArmOut = -40,
			lArmOut = -40,
			rElbow = 120,
			lElbow = 120,
			torsoBend = 12,
			rootDrop = 0.7,
			rKnee = 40,
			lKnee = 40,
		})
		keys = {
			{ t = D * 0.15, pose = open, ease = "out" },
			{ t = D * 0.7, pose = open },
			{ t = D * 0.82, pose = fists, ease = "in" },
			{ t = D, pose = POWER },
		}
	elseif skillId == "SeaFury" and form == 3 then
		local open = pose({
			rArmOut = 90,
			lArmOut = 90,
			rArmFwd = 5,
			lArmFwd = 5,
			rElbow = 0,
			lElbow = 0,
			torsoBend = -6,
			neckNod = -10,
		})
		local cross = pose({
			rArmFwd = 70,
			lArmFwd = 70,
			rArmOut = -50,
			lArmOut = -50,
			rElbow = 90,
			lElbow = 90,
			torsoBend = 8,
			rootDrop = 0.6,
		})
		keys = {
			{ t = D * 0.15, pose = open, ease = "out" },
			{ t = D * 0.78, pose = open },
			{ t = D * 0.88, pose = cross, ease = "in" },
			{ t = D, pose = POWER },
		}
	elseif skillId == "Whirlpool" and form == 2 then
		local raise = pose({ rArmFwd = 150, rElbow = 20, lArmFwd = 60, torsoBend = -10, neckNod = -20 })
		local cast =
			pose({ rArmFwd = 60, rElbow = 0, torsoBend = 24, torsoTurn = 15, rootDrop = 0.6, rLegFwd = 16 })
		keys = {
			{ t = D * 0.12, pose = raise, ease = "out" },
			{ t = D * 0.7, pose = raise },
			{ t = D * 0.8, pose = cast, ease = "in" },
			{ t = D, pose = cast },
		}
	elseif skillId == "Whirlpool" and form == 3 then
		local raise = pose({
			rArmFwd = 178,
			rElbow = 10,
			lArmFwd = 170,
			lElbow = 10,
			rArmOut = -8,
			lArmOut = -8,
			torsoBend = -14,
			neckNod = -25,
			rootDrop = 0.2,
		})
		local slam = pose({
			rArmFwd = 40,
			rElbow = 0,
			lArmFwd = 30,
			torsoBend = 32,
			rootDrop = 0.95,
			rKnee = 55,
			lKnee = 55,
			rLegOut = 24,
			lLegOut = 24,
		})
		keys = {
			{ t = D * 0.15, pose = raise, ease = "out" },
			{ t = D * 0.74, pose = raise },
			{ t = D * 0.8, pose = slam, ease = "in" },
			{ t = D, pose = slam },
		}
	else
		keys = {
			{ t = 0.2, pose = POWER, ease = "out" },
			{ t = D - 0.3, pose = Anim.add(POWER, { rootDrop = 0.1, torsoBend = -4 }) },
			{ t = D, pose = STANCE },
		}
	end
	return { Duration = D, Shake = 2.5, Keys = keys }
end

-- Clip tư thế cho một chiêu. duration: số giây cutscene (0 / nil = chiêu nhanh)
function SkillFX.clip(skillId, form, duration)
	if duration and duration > 0 then
		return cutsceneClip(skillId, form, math.max(0.8, duration))
	end
	local set = QUICK_CLIPS[skillId]
	return set and (set[form] or set[1])
end

-- ===== Người chơi khác: attribute SkillCast =====
local hooks = {}
local started = false

local function remoteRunner(duration, buff)
	local bag = {}
	local updaters = {}
	local start = os.clock()
	local connection
	connection = RunService.Heartbeat:Connect(function()
		local t = os.clock() - start
		for _, fn in updaters do
			local ok, err = pcall(fn, t)
			if not ok then
				warn("[SkillFX] " .. tostring(err))
				table.clear(updaters)
			end
		end
		if t > duration + 0.4 then
			connection:Disconnect()
			clearBag(bag)
		end
	end)
	return {
		Bag = bag,
		Local = false,
		BuffDuration = buff,
		every = function(fn)
			table.insert(updaters, fn)
		end,
		at = function(seconds, fn)
			task.delay(seconds, function()
				local ok, err = pcall(fn)
				if not ok then
					warn("[SkillFX] " .. tostring(err))
				end
			end)
		end,
		shake = function() end,
		flash = function() end,
	}
end

-- Cảnh chiêu tại chỗ cho chính người chơi này khi bật "Tắt cutscene kỹ năng" (không chiếm camera).
-- Tư thế đã do CharacterFX.onSkill phát; ở đây chỉ dựng hiệu ứng thế giới đúng thời lượng.
function SkillFX.playInPlace(skillId, form, surface, duration, buffDuration)
	local ctx = context(player.Character, nil, surface)
	local run = remoteRunner(duration, buffDuration)
	run.Local = false -- hào quang buff do cảnh tự gắn như với người chơi khác
	local ok, err = pcall(SkillFX.scene, skillId, form, ctx, duration, run)
	if not ok then
		warn("[SkillFX] " .. skillId .. ": " .. tostring(err))
	end
end

-- Diễn chiêu của nhân vật người chơi khác (tư thế + hiệu ứng tại chỗ, không đụng camera)
function SkillFX.playRemote(character, skillId, form)
	local skill = SkillData.ById[skillId]
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not skill or not root then
		return
	end
	local camera = workspace.CurrentCamera
	if camera and (camera.CFrame.Position - root.Position).Magnitude > REMOTE_DISTANCE then
		return
	end
	local duration = skill.Cutscene or 0
	local clip = SkillFX.clip(skillId, form, duration)
	local key = if duration > 0 then "Skill_Cutscene" else "Skill_" .. skillId
	if clip and not (hooks.hasAnimation and hooks.hasAnimation(key)) then
		local rigObject = Anim.rigFor(character)
		if rigObject then
			rigObject:play(clip)
		end
	end
	if duration <= 0 then
		SkillFX.quick(skillId, form, character)
		return
	end
	local ctx = context(character)
	local run = remoteRunner(duration, skill.Duration)
	local ok, err = pcall(SkillFX.scene, skillId, form, ctx, duration, run)
	if not ok then
		warn("[SkillFX] " .. skillId .. ": " .. tostring(err))
	end
end

local function watchCharacter(character)
	local last = character:GetAttribute("SkillCast")
	character:GetAttributeChangedSignal("SkillCast"):Connect(function()
		local value = character:GetAttribute("SkillCast")
		if value == last then
			return
		end
		last = value
		local skillId, form = SkillFX.parseCast(value)
		if skillId then
			SkillFX.playRemote(character, skillId, form or 1)
		end
	end)
end

local function watchPlayer(owner)
	if owner == player then
		return -- chiêu của mình do CombatController điều khiển (có cutscene)
	end
	owner.CharacterAdded:Connect(watchCharacter)
	if owner.Character then
		watchCharacter(owner.Character)
	end
end

-- options (CharacterFX): hasAnimation(key)
function SkillFX.start(options)
	if started then
		return
	end
	started = true
	hooks = options or {}
	Players.PlayerAdded:Connect(watchPlayer)
	for _, owner in Players:GetPlayers() do
		watchPlayer(owner)
	end
end

return SkillFX
