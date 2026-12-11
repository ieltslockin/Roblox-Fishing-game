-- CutsceneController (HÌNH ẢNH — phiên đồ họa): các đoạn cắt cảnh trong giao tranh, phong cách các đoạn edit chiêu
-- thức của phim "Câu Cá Vạn Cân" (thẻ chiêu vàng "THỨC THỨ ...", tia tốc độ, chớp trắng, vòng phù văn, slow motion).
--   * FishIntro : cá hiếm xuất hiện. Khác nhau theo độ hiếm (5 Sử Thi -> 10 Vĩnh Hằng): bọt sủi, mặt nước phồng,
--                 vương miện gai nước, đồng hồ phù văn vàng, cột sáng từ trời, trời đỏ + nứt trời + bảng hệ thống.
--                 Khớp mốc nhảy của cá phía server (FishVisuals): phá mặt nước t = 0.2, đỉnh t = 0.41, rơi lại t = 0.62.
--   * ShockNet  : "Lưới Điện" — lưới vàng-lam bung ra trùm lên cá, sét giật.
--   * SeaFury   : "Cuồng Nộ Biển Cả" — tụ lực, nứt sàn vàng, hào quang lửa bùng lên, vòng xung kích.
--   * Whirlpool : "Xoáy Nước Thần" — hai rồng nước xoắn từ đầu cần lao ra, xoáy nước khổng lồ, cột nước, sóng đập.
-- API giữ nguyên: Play(kind, info), Stop(), IsPlaying(), CutsceneController.splash(position, color, size).
-- Cutscene luôn kết thúc ĐÚNG info.Duration giây (server trừ máu cá đúng lúc đó).
--
-- Muốn thêm hoạt ảnh nhân vật upload trong Studio: điền AnimationId vào bảng ANIMATIONS (để trống = bỏ qua;
-- CharacterFX đã lo tư thế thủ tục khi dùng kỹ năng).

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Locale = require(Shared.Locale)
local Rarities = require(Shared.Rarities)
local SkillData = require(Shared.SkillData)

local SkillFX = require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("SkillFX"))

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local CutsceneController = {}

local ANIMATIONS = {
	ShockNet = "",
	SeaFury = "",
	Whirlpool = "",
}

local ctx
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local playing = nil -- { Token, Cleanup, Updaters }
local gui = {}
local fxFolder = nil

local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 205, 80)
local rad = math.rad
local ORDINALS = { "NHẤT", "HAI", "BA", "TƯ", "NĂM", "SÁU", "BẢY", "TÁM", "CHÍN", "MƯỜI" }
local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X" }

-- Viết hoa có dấu tiếng Việt (string.upper của Luau chỉ đổi chữ ASCII)
local VI_LOWER =
	"àáảãạăắằẳẵặâấầẩẫậđèéẻẽẹêếềểễệìíỉĩịòóỏõọôốồổỗộơớờởỡợùúủũụưứừửữựỳýỷỹỵ"
local VI_UPPER =
	"ÀÁẢÃẠĂẮẰẲẴẶÂẤẦẨẪẬĐÈÉẺẼẸÊẾỀỂỄỆÌÍỈĨỊÒÓỎÕỌÔỐỒỔỖỘƠỚỜỞỠỢÙÚỦŨỤƯỨỪỬỮỰỲÝỶỸỴ"
local UPPER_MAP = {}
do
	local lows, ups = {}, {}
	for _, code in utf8.codes(VI_LOWER) do
		table.insert(lows, code)
	end
	for _, code in utf8.codes(VI_UPPER) do
		table.insert(ups, code)
	end
	for index, code in lows do
		UPPER_MAP[code] = ups[index]
	end
end
local function upper(text)
	local out = {}
	for _, code in utf8.codes(text) do
		local mapped = UPPER_MAP[code]
		if mapped then
			table.insert(out, utf8.char(mapped))
		elseif code < 128 then
			table.insert(out, string.upper(utf8.char(code)))
		else
			table.insert(out, utf8.char(code))
		end
	end
	return table.concat(out)
end
-- Chữ riêng của cutscene nằm trong shared/Lang/World.luau (khóa "World.Cutscene...")

local function folder()
	if not fxFolder or not fxFolder.Parent then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "CutsceneFX"
		fxFolder.Parent = workspace
	end
	return fxFolder
end

-- ===== Part hiệu ứng =====
local function vfxPart(cleanup, props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = props.Material or Enum.Material.Neon
	part.Shape = props.Shape or Enum.PartType.Block
	part.Size = props.Size or Vector3.one
	part.CFrame = props.CFrame or CFrame.new(props.Position or Vector3.zero)
	part.Color = props.Color or WHITE
	part.Transparency = props.Transparency or 0
	part.Parent = folder()
	if cleanup then
		table.insert(cleanup, part)
	end
	return part
end

local function wedge(cleanup, props)
	local part = Instance.new("WedgePart")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = props.Material or Enum.Material.Glass
	part.Size = props.Size
	part.CFrame = props.CFrame or CFrame.new()
	part.Color = props.Color or WHITE
	part.Transparency = props.Transparency or 0
	part.Parent = folder()
	if cleanup then
		table.insert(cleanup, part)
	end
	return part
end

local function flatCylinder(cleanup, position, diameter, color, material, transparency, thickness)
	return vfxPart(cleanup, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thickness or 0.2, diameter, diameter),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, rad(90)),
		Color = color,
		Material = material,
		Transparency = transparency,
	})
end

local function tween(instance, seconds, props, style, direction)
	local t = TweenService:Create(
		instance,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

-- ===== Mô phỏng mảnh văng (giọt nước tinh thể, mảnh gỗ, tia lửa) — dùng chung, một vòng RenderStepped =====
local shards = {}
local shardConnection = nil
local function stepShards(dt)
	for i = #shards, 1, -1 do
		local s = shards[i]
		s.Age += dt
		if s.Age >= s.Life or not s.Part.Parent then
			if s.Part.Parent then
				s.Part:Destroy()
			end
			table.remove(shards, i)
		else
			s.Velocity += Vector3.new(0, -s.Gravity * dt, 0)
			local position = s.Part.Position + s.Velocity * dt
			s.Part.CFrame = CFrame.lookAt(position, position + s.Velocity) * s.Spin
			s.Part.Transparency = s.Fade0 + (1 - s.Fade0) * math.clamp((s.Age / s.Life - 0.6) / 0.4, 0, 1)
		end
	end
	if #shards == 0 and shardConnection then
		shardConnection:Disconnect()
		shardConnection = nil
	end
end

local function launchShard(part, velocity, life, gravity)
	table.insert(shards, {
		Part = part,
		Velocity = velocity,
		Life = life,
		Age = 0,
		Gravity = gravity or 60,
		Fade0 = part.Transparency,
		Spin = CFrame.Angles(math.random() * 6, math.random() * 6, 0),
	})
	if not shardConnection then
		shardConnection = RunService.RenderStepped:Connect(stepShards)
	end
end

-- Vòng nước bắn tung tóe: vòng sáng loang + gai nước tinh thể văng lên (như cảnh tóe nước trong phim)
function CutsceneController.splash(position, color, size, _cleanup)
	local s = size or 14
	local tint = color or Color3.fromRGB(220, 240, 255)
	local ring = flatCylinder(nil, position + Vector3.new(0, 0.1, 0), 2, tint, Enum.Material.Neon, 0.25)
	tween(ring, 0.6, { Size = Vector3.new(0.2, s, s), Transparency = 1 })
	Debris:AddItem(ring, 0.7)
	local foam = flatCylinder(
		nil,
		position + Vector3.new(0, 0.05, 0),
		s * 0.3,
		Color3.fromRGB(240, 248, 255),
		Enum.Material.SmoothPlastic,
		0.3
	)
	tween(foam, 0.9, { Size = Vector3.new(0.15, s * 0.7, s * 0.7), Transparency = 1 })
	Debris:AddItem(foam, 1)
	local count = math.clamp(math.floor(s / 2), 5, 14)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + math.random() * 0.4
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local shard = wedge(nil, {
			Size = Vector3.new(0.18, 0.5 + math.random() * 0.5, 0.25 + s * 0.03),
			CFrame = CFrame.new(position + out * s * 0.12),
			Color = Color3.fromRGB(235, 248, 255):Lerp(tint, 0.25),
			Material = Enum.Material.Glass,
			Transparency = 0.15,
		})
		launchShard(
			shard,
			out * (s * 0.6 + math.random() * 6) + UP * (12 + math.random() * s * 0.9),
			0.9 + math.random() * 0.4
		)
	end
end

-- ===== Vòng tròn sắc nét bằng 4 Beam cong (không tốn Part) — dùng cho vòng phù văn / sóng xung kích =====
local function beamRing(cleanup, center, radius, color, width, transparency, emission)
	local holder = vfxPart(cleanup, { Size = Vector3.one * 0.2, Position = center, Transparency = 1 })
	local attachments = {}
	local beams = {}
	for i = 0, 3 do
		local attachment = Instance.new("Attachment")
		attachment.Parent = holder
		attachments[i] = attachment
	end
	for i = 0, 3 do
		local beam = Instance.new("Beam")
		beam.Attachment0 = attachments[i]
		beam.Attachment1 = attachments[(i + 1) % 4]
		beam.Segments = 14
		beam.FaceCamera = true
		beam.LightEmission = emission or 1
		beam.Color = ColorSequence.new(color)
		beam.Width0 = width
		beam.Width1 = width
		beam.Transparency = NumberSequence.new(transparency or 0)
		beam.Parent = holder
		beams[i + 1] = beam
	end
	local ringObject = { Holder = holder, Beams = beams }
	function ringObject.set(r, w, tr, spin)
		local k = 0.5523 * r
		for i = 0, 3 do
			local angle = i * math.pi / 2 + (spin or 0)
			local position = Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
			local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
			attachments[i].CFrame = CFrame.fromMatrix(position, tangent, UP)
		end
		for _, beam in beams do
			beam.CurveSize0 = k
			beam.CurveSize1 = k
			if w then
				beam.Width0 = w
				beam.Width1 = w
			end
			if tr then
				beam.Transparency = NumberSequence.new(tr)
			end
		end
	end
	ringObject.set(radius)
	return ringObject
end

-- ===== Giao diện: thẻ chiêu, tia tốc độ, chớp màn hình, bảng hệ thống =====
local function letterbox(visible)
	local height = if visible then UDim2.fromScale(1, 0.12) else UDim2.fromScale(1, 0)
	tween(gui.Top, 0.3, { Size = height })
	tween(gui.Bottom, 0.3, { Size = height })
	if not visible then
		gui.Title.Text = ""
		gui.Subtitle.Text = ""
		gui.Card.Visible = false
		gui.System.Visible = false
		gui.Speed.Visible = false
		gui.Flash.BackgroundTransparency = 1
	end
end

local function flash(color, strength, seconds)
	-- Giảm chuyển động (GuiService.ReducedMotionEnabled): chớp nhẹ hơn nhiều
	local scale = if SkillFX.reducedMotion() then 0.3 else 1
	gui.Flash.BackgroundColor3 = color or WHITE
	gui.Flash.BackgroundTransparency = 1 - (strength or 0.85) * scale
	tween(gui.Flash, seconds or 0.35, { BackgroundTransparency = 1 })
end

local function showTitle(text, color, subtitle)
	gui.Title.Text = text
	gui.Title.TextColor3 = color or Theme.Accent
	gui.Subtitle.Text = subtitle or ""
	gui.Title.TextTransparency = 1
	tween(gui.Title, 0.25, { TextTransparency = 0 })
end

-- Thẻ chiêu kiểu phim: dòng nhỏ "THỨC THỨ ..." + tên chiêu chữ vàng lớn, bật phóng to rồi đứng yên
local function moveCard(small, big, color)
	local card = gui.Card
	card.Visible = true
	gui.CardSmall.Text = small
	gui.CardSmall.TextColor3 = Color3.fromRGB(255, 240, 210)
	gui.CardBig.Text = big
	gui.CardGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 200)),
		ColorSequenceKeypoint.new(0.5, color or GOLD),
		ColorSequenceKeypoint.new(1, (color or GOLD):Lerp(Color3.fromRGB(120, 60, 10), 0.45)),
	})
	gui.CardScale.Scale = 1.6
	gui.CardBig.TextTransparency = 1
	gui.CardSmall.TextTransparency = 1
	tween(gui.CardScale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(gui.CardBig, 0.15, { TextTransparency = 0 })
	tween(gui.CardSmall, 0.3, { TextTransparency = 0 })
end

local function speedLines(on, color)
	gui.Speed.Visible = on
	if on then
		for _, line in gui.SpeedLines do
			line.BackgroundColor3 = color or WHITE
		end
	end
end

-- Bảng "hệ thống" kiểu game trong phim (nền xanh than, viền xanh, chữ vàng / đỏ nhấp nháy)
local function systemWindow(lines, warn)
	local window = gui.System
	window.Visible = true
	gui.SystemText.Text = table.concat(lines, "\n")
	gui.SystemStroke.Color = if warn then Color3.fromRGB(255, 70, 60) else Color3.fromRGB(90, 200, 255)
	window.Size = UDim2.fromOffset(420, 0)
	tween(window, 0.25, { Size = UDim2.fromOffset(420, 40 + #lines * 26) }, Enum.EasingStyle.Back)
end

-- ===== Nhân vật, cá, khung hình =====
local function getCharacter()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character, root, humanoid
end

local function findFish(surface)
	local best, bestDistance = nil, 40
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("CombatFish") then
			local p = child:GetPivot().Position
			local distance = Vector2.new(p.X - surface.X, p.Z - surface.Z).Magnitude
			if distance < bestDistance then
				best, bestDistance = child, distance
			end
		end
	end
	return best
end

local function rodTip()
	local character = player.Character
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
	local _, root = getCharacter()
	return root and root.Position + root.CFrame.LookVector * 4 + UP * 3 or nil
end

-- Các hướng: từ mặt nước chỗ cá -> phía người chơi
local function frame(info)
	local _, root = getCharacter()
	local playerPos = root and root.Position or info.Surface + Vector3.new(-20, 3, 0)
	local toPlayer = Vector3.new(playerPos.X - info.Surface.X, 0, playerPos.Z - info.Surface.Z)
	toPlayer = if toPlayer.Magnitude > 0.1 then toPlayer.Unit else Vector3.new(-1, 0, 0)
	local right = toPlayer:Cross(UP).Unit
	return playerPos, toPlayer, right
end

local function playAnimation(name, cleanup)
	local id = ANIMATIONS[name]
	local _, _, humanoid = getCharacter()
	if not id or id == "" or not humanoid then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, track = pcall(animator.LoadAnimation, animator, animation)
	if ok and track then
		track:Play()
		table.insert(cleanup, function()
			track:Stop()
		end)
	end
end

-- Lọc màu tạm thời khi chiếu (tạo phía client, xóa khi dừng)
local function grade(cleanup, props, seconds)
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "CutsceneGrade"
	effect.Parent = Lighting
	table.insert(cleanup, effect)
	tween(effect, seconds or 0.4, props)
	return effect
end

-- Vòng phù văn dưới chân / trên mặt nước: 2 vòng tròn sáng + chữ phù văn xoay
local function runeCircle(h, center, radius, color, spinSpeed)
	local outer = beamRing(h.cleanup, center + UP * 0.15, radius * 0.2, color, 0.35, 0.1)
	local inner = beamRing(h.cleanup, center + UP * 0.15, radius * 0.15, color:Lerp(WHITE, 0.4), 0.18, 0.2)
	local disc =
		flatCylinder(h.cleanup, center + UP * 0.1, radius * 2, color, Enum.Material.ForceField, 0.2, 0.1)
	local glyphs = {}
	for i = 1, 8 do
		glyphs[i] = vfxPart(h.cleanup, {
			Size = Vector3.new(0.5, 0.08, radius * 0.18),
			Position = center,
			Color = color:Lerp(WHITE, 0.3),
		})
	end
	local born = os.clock()
	h.every(function()
		local t = os.clock() - born
		local grow = math.clamp(t / 0.35, 0, 1)
		local r = radius * (0.2 + 0.8 * (1 - (1 - grow) ^ 3))
		outer.set(r, 0.35, 0.1, t * (spinSpeed or 1))
		inner.set(r * 0.72, 0.18, 0.2, -t * (spinSpeed or 1) * 1.6)
		disc.Size = Vector3.new(0.1, r * 2, r * 2)
		for i, glyph in glyphs do
			local angle = i / #glyphs * math.pi * 2 + t * (spinSpeed or 1)
			local p = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * r * 0.86 + UP * 0.2
			glyph.CFrame = CFrame.lookAt(p, center + UP * 0.2) * CFrame.Angles(0, rad(90), 0)
		end
	end)
	return disc
end

-- Rồng năng lượng: chuỗi khối đi theo một đường bay (đầu có sừng, mắt sáng), thân bám theo vết đầu
local function dragon(h, color, segments, path)
	local parts = {}
	for i = 1, segments do
		local size = 2.2 * (1 - (i - 1) / segments * 0.7)
		parts[i] = vfxPart(h.cleanup, {
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size,
			Color = color:Lerp(WHITE, (i % 3 == 0) and 0.35 or 0),
			Material = Enum.Material.Neon,
			Transparency = 0.15,
		})
	end
	local head = vfxPart(h.cleanup, {
		Size = Vector3.new(2.2, 1.6, 3.2),
		Color = color:Lerp(WHITE, 0.25),
		Material = Enum.Material.Glass,
		Transparency = 0.1,
	})
	local horns = {}
	for i, side in { -1, 1 } do
		horns[i] = {
			Side = side,
			Part = wedge(
				h.cleanup,
				{ Size = Vector3.new(0.3, 1.4, 1.6), Color = WHITE, Material = Enum.Material.Neon }
			),
		}
	end
	local eyes = {}
	for i, side in { -1, 1 } do
		eyes[i] = {
			Side = side,
			Part = vfxPart(h.cleanup, {
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 0.45,
				Color = Color3.fromRGB(255, 240, 120),
			}),
		}
	end
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 26
	light.Brightness = 3
	light.Parent = head
	local born = os.clock()
	local trail = {}
	h.every(function()
		local t = os.clock() - born
		local position, ahead = path(t), path(t + 0.03)
		table.insert(trail, 1, position)
		if #trail > segments * 3 + 2 then
			table.remove(trail)
		end
		local direction = ahead - position
		if direction.Magnitude < 1e-3 then
			direction = Vector3.new(0, 0, -1)
		end
		local headCF = CFrame.lookAt(position, position + direction)
		head.CFrame = headCF
		for _, horn in horns do
			horn.Part.CFrame = headCF * CFrame.new(horn.Side * 0.6, 1, 1) * CFrame.Angles(rad(-25), 0, 0)
		end
		for _, eye in eyes do
			eye.Part.CFrame = headCF * CFrame.new(eye.Side * 0.75, 0.35, -0.9)
		end
		for i, segment in parts do
			local index = math.min(#trail, i * 3)
			local p = trail[index] or position
			segment.CFrame = CFrame.new(p + Vector3.new(0, math.sin(t * 9 + i) * 0.25, 0))
		end
	end)
	return head
end

-- ===== Kịch bản cutscene =====
local SEQUENCES = {}

local function rarityTier(info)
	if info.Tier then
		return info.Tier
	end
	for _, rarity in Rarities do
		if
			rarity.Name == info.RarityName
			or rarity.NameEn == info.RarityName
			or rarity.Color == info.Color
		then
			return rarity.Tier
		end
	end
	return 5
end

-- Đồng hồ phù văn vàng (cá Cổ Đại; nhại cảnh "Nghịch Thời Thức"): vòng ngoài vạch số, kim quay, tia nắng
local function goldenClock(h, center, facing, radius)
	local cf = CFrame.lookAt(center, center + facing)
	local board =
		vfxPart(h.cleanup, { Size = Vector3.new(radius * 2, radius * 2, 0.1), CFrame = cf, Transparency = 1 })
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(400, 400)
	surface.LightInfluence = 0
	surface.Brightness = 2.5
	surface.AlwaysOnTop = false
	surface.Parent = board
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = surface
	local function circle(scale, thickness, transparency)
		local c = Instance.new("Frame")
		c.AnchorPoint = Vector2.new(0.5, 0.5)
		c.Position = UDim2.fromScale(0.5, 0.5)
		c.Size = UDim2.fromScale(scale, scale)
		c.BackgroundTransparency = 1
		c.Parent = root
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = c
		local stroke = Instance.new("UIStroke")
		stroke.Color = GOLD
		stroke.Thickness = thickness
		stroke.Transparency = transparency or 0
		stroke.Parent = c
		return c
	end
	circle(0.98, 6)
	circle(0.84, 3, 0.2)
	circle(0.5, 4)
	circle(0.18, 8)
	local numerals = { "XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI" }
	for i, text in numerals do
		local angle = (i - 1) / 12 * math.pi * 2
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5 + math.sin(angle) * 0.4, 0.5 - math.cos(angle) * 0.4)
		label.Size = UDim2.fromScale(0.12, 0.07)
		label.Rotation = math.deg(angle)
		label.Font = Enum.Font.Antique
		label.TextScaled = true
		label.TextColor3 = GOLD
		label.Text = text
		label.Parent = root
	end
	local hands = {}
	for i, length in { 0.36, 0.26 } do
		local hand = Instance.new("Frame")
		hand.AnchorPoint = Vector2.new(0.5, 1)
		hand.Position = UDim2.fromScale(0.5, 0.5)
		hand.Size = UDim2.fromScale(0.018 * (3 - i), length)
		hand.BackgroundColor3 = Color3.fromRGB(255, 235, 170)
		hand.BorderSizePixel = 0
		hand.Parent = root
		hands[i] = hand
	end
	-- Hand quay quanh tâm: dùng khung chứa xoay
	for _, hand in hands do
		local pivot = Instance.new("Frame")
		pivot.AnchorPoint = Vector2.new(0.5, 0.5)
		pivot.Position = UDim2.fromScale(0.5, 0.5)
		pivot.Size = UDim2.fromScale(1, 1)
		pivot.BackgroundTransparency = 1
		pivot.Parent = root
		hand.Parent = pivot
	end
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 40
	light.Brightness = 3
	light.Parent = board
	local born = os.clock()
	h.every(function()
		local t = os.clock() - born
		root.Rotation = t * 12
		hands[1].Parent.Rotation = t * 400
		hands[2].Parent.Rotation = t * 40
		local grow = math.clamp(t / 0.3, 0, 1)
		board.Size = Vector3.new(radius * 2 * grow, radius * 2 * grow, 0.1)
	end)
	return board
end

-- Nứt trời: các đường gấp khúc trắng sáng trên bầu trời (cá Vĩnh Hằng; nhại "Nhất Điếu Khai Thiên")
local function skyCrack(h, origin, toward, length)
	local right = toward:Cross(UP).Unit
	local point = origin
	for i = 1, 9 do
		local nextPoint = point + UP * (length / 9) + right * (math.random() - 0.5) * length * 0.22
		local segment = vfxPart(h.cleanup, {
			Size = Vector3.new(0.6, 0.6, (nextPoint - point).Magnitude),
			CFrame = CFrame.lookAt((point + nextPoint) / 2, nextPoint),
			Color = Color3.fromRGB(255, 250, 235),
			Transparency = 1,
		})
		task.delay(i * 0.035, function()
			if segment.Parent then
				segment.Transparency = 0
			end
		end)
		if i % 3 == 0 then
			local branchEnd = nextPoint + right * (math.random() - 0.5) * length * 0.3 + UP * length * 0.05
			vfxPart(h.cleanup, {
				Size = Vector3.new(0.35, 0.35, (branchEnd - nextPoint).Magnitude),
				CFrame = CFrame.lookAt((nextPoint + branchEnd) / 2, branchEnd),
				Color = Color3.fromRGB(255, 240, 200),
			})
		end
		point = nextPoint
	end
end

function SEQUENCES.FishIntro(info, h)
	local D = info.Duration
	local tier = rarityTier(info)
	local color = info.Color or Rarities[tier].Color
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	local leap = info.LeapHeight or 10
	local fish = findFish(surface)
	local introStart = os.clock()
	local function fishPosition()
		if fish and fish.Parent then
			return fish:GetPivot().Position
		end
		-- Không thấy model cá (chưa sao chép kịp): ước lượng theo đường nhảy chuẩn
		local a = math.clamp(((os.clock() - introStart) / D - 0.2) / 0.42, 0, 1)
		return surface + UP * math.sin(a * math.pi) * leap
	end

	-- Mở màn: góc sau vai người chơi nhìn ra mặt nước đang sủi
	h.set(CFrame.lookAt(playerPos + toPlayer * 7 + right * 3 + UP * 4, surface))
	h.tween(
		CFrame.lookAt(surface + toPlayer * 20 + right * 9 + UP * 3, surface + UP * 2),
		D * 0.2,
		Enum.EasingStyle.Sine
	)
	local bubbles = flatCylinder(
		h.cleanup,
		surface + UP * 0.05,
		4,
		Color3.fromRGB(235, 245, 255):Lerp(color, 0.3),
		Enum.Material.SmoothPlastic,
		0.3
	)
	tween(bubbles, D * 0.2, { Size = Vector3.new(0.2, 14 + tier, 14 + tier) })
	if tier >= 6 then
		-- Mặt nước phồng lên như quả đồi
		local dome = vfxPart(h.cleanup, {
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(4, 1, 4),
			Position = surface,
			Color = Color3.fromRGB(40, 110, 130),
			Material = Enum.Material.Glass,
			Transparency = 0.2,
		})
		tween(
			dome,
			D * 0.2,
			{ Size = Vector3.new(10 + tier * 2, 4 + tier * 0.5, 10 + tier * 2) },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		h.at(D * 0.2, function()
			dome:Destroy()
		end)
	end
	if tier >= 7 then
		grade(
			h.cleanup,
			{ TintColor = Color3.fromRGB(255, 190, 180), Saturation = 0.2, Contrast = 0.15 },
			D * 0.2
		)
	end
	if tier >= 10 then
		grade(
			h.cleanup,
			{ TintColor = Color3.fromRGB(255, 120, 90), Brightness = -0.05, Contrast = 0.25 },
			D * 0.2
		)
	end
	h.shake(0.15 + tier * 0.03, 0.5)

	-- t = 0.2: cá phá mặt nước
	h.at(D * 0.2, function()
		CutsceneController.splash(surface, color, 18 + tier * 1.5)
		h.shake(0.4 + tier * 0.06, 3)
		h.fovPunch(10)
		if tier >= 7 then
			-- Vương miện gai nước tinh thể dựng đứng quanh chỗ cá vọt lên
			for i = 1, 14 do
				local angle = i / 14 * math.pi * 2
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local spike = wedge(h.cleanup, {
					Size = Vector3.new(0.6, 1, 1.4),
					CFrame = CFrame.lookAt(surface + out * 4, surface + out * 8)
						* CFrame.Angles(rad(-10), 0, 0),
					Color = Color3.fromRGB(230, 245, 255),
					Material = Enum.Material.Glass,
					Transparency = 0.1,
				})
				tween(spike, 0.35, { Size = Vector3.new(0.6, 7 + tier * 0.6, 2.2) }, Enum.EasingStyle.Back)
				task.delay(0.6, function()
					if spike.Parent then
						tween(spike, 0.5, { Transparency = 1, Size = Vector3.new(0.6, 1, 1.4) })
					end
				end)
			end
		end
		if tier >= 9 then
			-- Cột sáng từ trời giáng xuống
			local pillar = vfxPart(h.cleanup, {
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(300, 2, 2),
				CFrame = CFrame.new(surface + UP * 150) * CFrame.Angles(0, 0, rad(90)),
				Color = color:Lerp(WHITE, 0.5),
				Transparency = 0.2,
			})
			tween(pillar, 0.25, { Size = Vector3.new(300, 14, 14) }, Enum.EasingStyle.Quad)
			task.delay(D * 0.45, function()
				if pillar.Parent then
					tween(pillar, 0.4, { Transparency = 1 })
				end
			end)
			flash(WHITE, 0.9, 0.5)
		end
	end)

	-- Bay lên: camera bám theo cá, góc thấp nhìn lên (anh hùng), chậm lại ở đỉnh
	h.at(D * 0.22, function()
		local start = os.clock()
		h.track(function()
			local t = os.clock() - start
			local p = fishPosition()
			local orbit = rad(-25 + t * 18)
			local side = toPlayer * math.cos(orbit) + right * math.sin(orbit)
			return CFrame.lookAt(surface + side * (20 + tier) + UP * 1.5, p + UP * 1)
		end)
	end)

	-- Đỉnh cú nhảy (t = 0.41): thẻ tên, bảng hệ thống, hiệu ứng riêng theo độ hiếm
	h.at(D * 0.38, function()
		speedLines(true, color)
		local subtitle = string.format("%s  •  Lv.%d", info.FishName or "?", info.Level or 1)
		moveCard(
			Locale.T("World.CutsceneFishAppears", upper(info.RarityName or "")),
			upper(info.FishName or ""),
			color
		)
		gui.CardSmall.TextColor3 = color:Lerp(WHITE, 0.5)
		showTitle("", color, subtitle)
		h.fovPunch(14)
		h.shake(0.3, 2)
		if tier >= 8 then
			goldenClock(h, fishPosition() - toPlayer * 6 + UP * 2, toPlayer, 10 + tier)
			grade(h.cleanup, { Saturation = -0.55, TintColor = Color3.fromRGB(255, 225, 175) }, 0.15)
		end
		if tier >= 10 then
			skyCrack(h, surface - toPlayer * 60 + UP * 20, toPlayer, 120)
			systemWindow({
				Locale.T("World.CutsceneWorldBoss"),
				upper(info.FishName or "???"),
				Locale.T("World.CutsceneLevelRarity", info.Level or 0, info.RarityName or ""),
				Locale.T("World.CutsceneCannotMeasure"),
			}, true)
		elseif tier >= 8 then
			systemWindow({
				Locale.T("World.CutsceneScale"),
				upper(info.FishName or "???"),
				Locale.T("World.CutsceneRarityLevel", info.RarityName or "", info.Level or 0),
			}, false)
		end
		if tier >= 9 then
			-- Cánh hoa / hạt sáng bay quanh cá
			local holder = vfxPart(
				h.cleanup,
				{ Size = Vector3.new(16, 8, 16), Position = fishPosition(), Transparency = 1 }
			)
			local emitter = Instance.new("ParticleEmitter")
			emitter.Color = ColorSequence.new(color, WHITE)
			emitter.LightEmission = 1
			emitter.Size =
				NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
			emitter.Lifetime = NumberRange.new(0.8, 1.4)
			emitter.Speed = NumberRange.new(4, 10)
			emitter.SpreadAngle = Vector2.new(180, 180)
			emitter.Rate = 80
			emitter.Parent = holder
		end
	end)
	h.at(D * 0.55, function()
		speedLines(false)
	end)

	-- t = 0.62: cá đâm sầm xuống nước
	h.at(D * 0.62, function()
		CutsceneController.splash(surface, color, 24 + tier * 2)
		local shock = beamRing(h.cleanup, surface + UP * 0.2, 3, color:Lerp(WHITE, 0.4), 0.8, 0.1)
		local born = os.clock()
		h.every(function()
			local t = math.clamp((os.clock() - born) / 0.8, 0, 1)
			shock.set(3 + t * (30 + tier * 3), 0.8 * (1 - t) + 0.1, t)
		end)
		h.shake(0.6 + tier * 0.08, 2.5)
		h.fovPunch(8)
		flash(color:Lerp(WHITE, 0.6), 0.5, 0.3)
	end)
	-- Kết: kéo camera về sau lưng người chơi nhìn ra cá
	h.at(D * 0.72, function()
		h.untrack()
		h.tween(CFrame.lookAt(playerPos + toPlayer * 9 + UP * 6, surface), D * 0.26, Enum.EasingStyle.Sine)
	end)
end

-- Thẻ tên chiêu: dòng nhỏ "<KỸ NĂNG> • THỨC THỨ <N>" + tên thức chữ lớn (theo ngôn ngữ người chơi)
local function skillCard(id, form)
	local skill = SkillData.ById[id]
	form = form or 1
	local ordinal = if Locale.Current == "en" then ROMAN[form] else ORDINALS[form]
	local skillName = if skill then Locale.N(skill) else id
	return Locale.T("World.CutsceneForm", upper(skillName), ordinal or tostring(form)),
		upper(SkillFX.formName(id, form))
end

function SEQUENCES.ShockNet(info, h)
	local D = info.Duration
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	local cyan = Color3.fromRGB(110, 220, 255)
	local volt = Color3.fromRGB(255, 240, 130)
	playAnimation("ShockNet", h.cleanup)

	-- 0 -> 0.3: cận người chơi, vòng phù văn lam dưới chân, thẻ chiêu
	h.set(CFrame.lookAt(playerPos - toPlayer * 4 + right * 4 + UP * 1, playerPos + UP * 1.5))
	h.tween(CFrame.lookAt(playerPos - toPlayer * 5 + right * 2.5 + UP * 2.5, playerPos + UP * 2), D * 0.18)
	runeCircle(h, playerPos - UP * 2.9, 5, cyan, 2)
	local small, big = skillCard("ShockNet", info.Form)
	h.at(D * 0.05, function()
		moveCard(small, big, cyan)
		speedLines(true, cyan)
		h.fovPunch(8)
	end)

	-- 0.2 -> 0.5: lưới vàng-lam bung từ đầu cần bay trùm xuống cá
	h.at(D * 0.2, function()
		speedLines(false)
		local tip = rodTip() or playerPos + UP * 3
		local mid = (tip + surface) / 2 + UP * 6
		h.tween(CFrame.lookAt(mid + right * 18 + UP * 2, mid - UP * 2), D * 0.3, Enum.EasingStyle.Sine)
		local strands = {}
		for i = -3, 3 do
			strands[#strands + 1] = { Axis = "X", Offset = i }
			strands[#strands + 1] = { Axis = "Z", Offset = i }
		end
		local parts = {}
		for i = 1, #strands do
			parts[i] = vfxPart(
				h.cleanup,
				{ Size = Vector3.new(0.18, 0.18, 1), Color = if i % 2 == 0 then cyan else GOLD }
			)
		end
		local born = os.clock()
		local flight = D * 0.28
		h.every(function()
			local a = math.clamp((os.clock() - born) / flight, 0, 1)
			local eased = 1 - (1 - a) ^ 2
			local center = tip:Lerp(surface + UP * 0.6, eased) + UP * math.sin(a * math.pi) * 6
			local half = 0.8 + eased * 6.5
			local spin = CFrame.Angles(0, a * 1.5, 0)
			for i, strand in strands do
				local offset = strand.Offset / 3 * half
				local cf = CFrame.new(center) * spin
				if strand.Axis == "X" then
					parts[i].CFrame = cf * CFrame.new(offset, 0, 0)
				else
					parts[i].CFrame = cf * CFrame.new(0, 0, offset) * CFrame.Angles(0, rad(90), 0)
				end
				parts[i].Size = Vector3.new(0.18, 0.18, half * 2)
			end
		end)
		-- Dây vàng nối đầu cần tới lưới
		local line = vfxPart(h.cleanup, { Size = Vector3.new(0.12, 0.12, 1), Color = GOLD })
		h.every(function()
			local a = math.clamp((os.clock() - born) / flight, 0, 1)
			local target = tip:Lerp(surface + UP * 0.6, 1 - (1 - a) ^ 2) + UP * math.sin(a * math.pi) * 6
			line.Size = Vector3.new(0.12, 0.12, math.max(0.1, (target - tip).Magnitude))
			line.CFrame = CFrame.lookAt((tip + target) / 2, target)
		end)
	end)

	-- 0.5 -> 0.88: lưới chụp xuống, sét giật liên hồi, chớp vàng, rung
	h.at(D * 0.5, function()
		h.tween(CFrame.lookAt(surface + toPlayer * 13 + right * 4 + UP * 5, surface + UP), D * 0.1)
		flash(volt, 0.8, 0.25)
		h.shake(0.6, 3)
		h.fovPunch(14)
		CutsceneController.splash(surface, volt, 16)
		local holder =
			vfxPart(h.cleanup, { Size = Vector3.one, Position = surface + UP * 3, Transparency = 1 })
		local light = Instance.new("PointLight")
		light.Color = volt
		light.Range = 40
		light.Brightness = 7
		light.Parent = holder
		local bolts = {}
		for i = 1, 9 do
			bolts[i] = vfxPart(
				h.cleanup,
				{ Size = Vector3.new(0.3, 0.3, 4), Color = if i % 3 == 0 then cyan else volt }
			)
		end
		local last = 0
		h.every(function()
			local now = os.clock()
			if now - last < 0.06 then
				return
			end
			last = now
			light.Brightness = 3 + math.random() * 6
			for _, bolt in bolts do
				local a = surface
					+ Vector3.new(math.random() * 14 - 7, math.random() * 4, math.random() * 14 - 7)
				local b = a + Vector3.new(math.random() * 6 - 3, math.random() * 5 - 1, math.random() * 6 - 3)
				bolt.Size = Vector3.new(0.3, 0.3, (b - a).Magnitude)
				bolt.CFrame = CFrame.lookAt((a + b) / 2, b)
				bolt.Transparency = if math.random() < 0.25 then 1 else 0
			end
		end)
		local stunRing = beamRing(h.cleanup, surface + UP * 0.3, 4, volt, 0.5, 0.1)
		local born = os.clock()
		h.every(function()
			local t = os.clock() - born
			stunRing.set(4 + math.sin(t * 20) * 0.6, 0.5, 0.1, t * 6)
		end)
	end)
	h.at(D * 0.88, function()
		h.tween(CFrame.lookAt(playerPos + toPlayer * 8 + UP * 6, surface), D * 0.11, Enum.EasingStyle.Sine)
	end)
end

function SEQUENCES.SeaFury(info, h)
	local D = info.Duration
	local character, root = getCharacter()
	if not root then
		return
	end
	local playerPos, toPlayer, right = frame(info)
	local feet = playerPos - UP * 2.9
	local ember = Color3.fromRGB(255, 120, 40)
	local hot = Color3.fromRGB(255, 220, 120)
	playAnimation("SeaFury", h.cleanup)
	local small, big = skillCard("SeaFury", info.Form)

	-- Hào quang giữ lại suốt thời gian hiệu lực (sau cutscene)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(255, 120, 40)
	highlight.OutlineColor = Color3.fromRGB(255, 60, 30)
	highlight.FillTransparency = 0.6
	highlight.Parent = character
	Debris:AddItem(highlight, D + (info.BuffDuration or 8))

	-- 0 -> 0.35: tụ lực — góc thấp anh hùng, đốm vàng bị hút về người, gió
	h.set(CFrame.lookAt(playerPos - toPlayer * 6 + right * 3 - UP * 1.8, playerPos + UP * 1.5))
	h.tween(
		CFrame.lookAt(playerPos - toPlayer * 4.5 + right * 2 - UP * 1.2, playerPos + UP * 2),
		D * 0.33,
		Enum.EasingStyle.Sine
	)
	grade(
		h.cleanup,
		{ TintColor = Color3.fromRGB(255, 215, 180), Contrast = 0.15, Saturation = 0.15 },
		D * 0.3
	)
	local motes = {}
	for i = 1, 16 do
		local angle = i / 16 * math.pi * 2
		local start = playerPos + Vector3.new(math.cos(angle) * 9, math.random() * 5 - 2, math.sin(angle) * 9)
		motes[i] = {
			Start = start,
			Part = vfxPart(
				h.cleanup,
				{ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.35, Position = start, Color = hot }
			),
		}
	end
	local born = os.clock()
	h.every(function()
		local a = math.clamp((os.clock() - born) / (D * 0.33), 0, 1)
		for i, mote in motes do
			if mote.Part.Parent then
				local swirl = CFrame.Angles(0, a * 3 + i, 0)
				local offset = swirl:VectorToWorldSpace(mote.Start - playerPos) * (1 - a)
				mote.Part.Position = playerPos + offset
				mote.Part.Transparency = a * 0.8
			end
		end
	end)
	h.shake(0.12, 0.6)
	h.at(D * 0.12, function()
		moveCard(small, big, ember)
	end)

	-- 0.35: DROP — nứt sàn vàng, mảnh gỗ văng, lửa bùng, vòng xung kích, chớp trắng
	h.at(D * 0.35, function()
		flash(WHITE, 0.9, 0.35)
		speedLines(true, ember)
		h.shake(1, 3)
		h.fovPunch(18)
		for _, mote in motes do
			mote.Part:Destroy()
		end
		-- Vết nứt vàng tỏa ra từ chân
		for i = 1, 10 do
			local angle = i / 10 * math.pi * 2 + math.random() * 0.3
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local length = 4 + math.random() * 5
			local crack = vfxPart(h.cleanup, {
				Size = Vector3.new(0.25, 0.08, 0.1),
				CFrame = CFrame.lookAt(feet + UP * 0.08 + out * 0.5, feet + UP * 0.08 + out * 2),
				Color = hot,
			})
			tween(crack, 0.25, {
				Size = Vector3.new(0.25, 0.08, length),
				CFrame = CFrame.lookAt(
					feet + UP * 0.08 + out * (0.5 + length / 2),
					feet + UP * 0.08 + out * (length + 1)
				),
			})
		end
		-- Mảnh ván văng lên (slow motion nhẹ)
		for i = 1, 10 do
			local angle = i / 10 * math.pi * 2
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local chip = vfxPart(nil, {
				Size = Vector3.new(0.4, 0.15, 1.2 + math.random()),
				Position = feet + out * 2 + UP * 0.3,
				Color = Color3.fromRGB(150, 108, 70),
				Material = Enum.Material.Wood,
			})
			launchShard(chip, out * (6 + math.random() * 6) + UP * (14 + math.random() * 8), 1.2, 30)
		end
		-- Lửa hào quang quanh người (3 lớp: ngoài đỏ cam, giữa cam, lõi vàng)
		local flameRoot =
			vfxPart(h.cleanup, { Size = Vector3.new(3, 5, 3), Position = playerPos, Transparency = 1 })
		for i, spec in
			{
				{ 9, ember, Color3.fromRGB(200, 40, 20) },
				{ 6, Color3.fromRGB(255, 160, 50), ember },
				{ 3.5, hot, Color3.fromRGB(255, 160, 50) },
			}
		do
			local fire = Instance.new("Fire")
			fire.Size = spec[1]
			fire.Heat = 12 + i * 4
			fire.Color = spec[2]
			fire.SecondaryColor = spec[3]
			fire.Parent = flameRoot
		end
		local light = Instance.new("PointLight")
		light.Color = ember
		light.Range = 30
		light.Brightness = 5
		light.Parent = flameRoot
		local aura = vfxPart(h.cleanup, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 2, 2),
			CFrame = CFrame.new(feet) * CFrame.Angles(0, 0, rad(90)),
			Color = ember,
			Transparency = 0.3,
		})
		tween(aura, D * 0.5, {
			Size = Vector3.new(12, 9, 9),
			CFrame = CFrame.new(playerPos + UP * 3) * CFrame.Angles(0, 0, rad(90)),
			Transparency = 0.9,
		})
		local shock = beamRing(h.cleanup, feet + UP * 0.2, 1, hot, 1.2, 0)
		local shockBorn = os.clock()
		h.every(function()
			local t = math.clamp((os.clock() - shockBorn) / 0.7, 0, 1)
			shock.set(1 + t * 28, 1.2 * (1 - t) + 0.1, t)
		end)
		-- Quay vòng quanh người chơi (giữ góc thấp)
		local orbitBorn = os.clock()
		local baseAngle = math.atan2(-toPlayer.Z, -toPlayer.X)
		h.track(function()
			local t = (os.clock() - orbitBorn) / (D * 0.6)
			local angle = baseAngle + rad(-60 + 150 * math.clamp(t, 0, 1))
			local radius = 9 - math.clamp(t, 0, 1) * 2
			return CFrame.lookAt(
				playerPos + Vector3.new(math.cos(angle) * radius, 0.5 + t * 2.5, math.sin(angle) * radius),
				playerPos + UP * 1.8
			)
		end)
	end)
	h.at(D * 0.6, function()
		speedLines(false)
	end)
	h.at(D * 0.94, function()
		h.untrack()
		h.fovPunch(8)
	end)
end

function SEQUENCES.Whirlpool(info, h)
	local D = info.Duration
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	local aqua = Color3.fromRGB(80, 220, 255)
	local deep = Color3.fromRGB(30, 120, 220)
	playAnimation("Whirlpool", h.cleanup)
	local small, big = skillCard("Whirlpool", info.Form)

	-- 0 -> 0.18: hô chiêu — cận mặt, vòng phù văn, gió lạnh
	h.set(CFrame.lookAt(playerPos - toPlayer * 5 + right * 1.5 + UP * 2.2, playerPos + UP * 2))
	h.tween(CFrame.lookAt(playerPos - toPlayer * 3.5 + right * 1 + UP * 2.4, playerPos + UP * 2.2), D * 0.16)
	runeCircle(h, playerPos - UP * 2.9, 6, aqua, 1.5)
	grade(
		h.cleanup,
		{ TintColor = Color3.fromRGB(200, 230, 255), Contrast = 0.18, Saturation = 0.1 },
		D * 0.2
	)
	h.at(D * 0.04, function()
		moveCard(small, big, aqua)
		h.fovPunch(10)
		h.shake(0.25, 1)
	end)

	-- 0.18 -> 0.48: SONG LONG — hai rồng nước bung từ đầu cần, xoắn theo dây ra tới cá rồi lặn xuống
	h.at(D * 0.18, function()
		flash(WHITE, 0.85, 0.3)
		speedLines(true, aqua)
		h.shake(0.7, 2)
		local tip = rodTip() or playerPos + UP * 3
		local flight = D * 0.32
		local function helix(side)
			return function(t)
				local a = math.clamp(t / flight, 0, 1)
				local base = tip:Lerp(surface, a)
				local arcUp = UP * math.sin(a * math.pi) * 10
				local radius = 1.5 + a * 6
				local spin = a * math.pi * 5 + (if side > 0 then 0 else math.pi)
				local offset = right * math.cos(spin) * radius + UP * math.sin(spin) * radius
				if t > flight then
					-- Lặn xuống dưới mặt nước quanh cá
					local dive = math.clamp((t - flight) / 0.4, 0, 1)
					return surface + right * side * 4 * (1 - dive) - UP * dive * 12 + toPlayer * -2
				end
				return base + arcUp + offset
			end
		end
		dragon(h, aqua, 14, helix(1))
		dragon(h, deep:Lerp(WHITE, 0.25), 14, helix(-1))
		local mid = (tip + surface) / 2
		h.tween(
			CFrame.lookAt(mid + right * 26 + UP * 9 - toPlayer * 4, mid + UP * 3),
			flight,
			Enum.EasingStyle.Sine
		)
	end)

	-- 0.5 -> 0.72: xoáy nước khổng lồ (vòng xoay nhiều tầng, phễu), nhìn từ trên cao
	h.at(D * 0.5, function()
		speedLines(false)
		h.tween(CFrame.lookAt(surface + toPlayer * 22 + UP * 26, surface), D * 0.2, Enum.EasingStyle.Sine)
		CutsceneController.splash(surface, aqua, 30)
		local rings = {}
		for i = 1, 5 do
			rings[i] = beamRing(
				h.cleanup,
				surface + UP * 0.2 - UP * (i - 1) * 1.2,
				2,
				aqua:Lerp(deep, i / 5),
				1.1 - i * 0.12,
				0.1
			)
		end
		local funnel = flatCylinder(h.cleanup, surface + UP * 0.1, 4, deep, Enum.Material.Glass, 0.25, 0.3)
		local born = os.clock()
		h.every(function()
			local t = os.clock() - born
			local grow = math.clamp(t / 0.6, 0, 1)
			for i, ring in rings do
				local r = (20 - i * 3) * grow + 1
				ring.set(r, nil, nil, t * (4 + i) * (if i % 2 == 0 then -1 else 1))
			end
			funnel.Size = Vector3.new(0.3, 30 * grow + 2, 30 * grow + 2)
			funnel.CFrame = CFrame.new(surface + UP * 0.05) * CFrame.Angles(0, t * 3, rad(90))
		end)
		h.shake(0.5, 0.8)
	end)

	-- 0.72 -> 0.86: cột nước phun thẳng lên trời
	h.at(D * 0.72, function()
		local column = vfxPart(h.cleanup, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1, 10, 10),
			CFrame = CFrame.new(surface) * CFrame.Angles(0, 0, rad(90)),
			Color = Color3.fromRGB(140, 215, 255),
			Material = Enum.Material.Glass,
			Transparency = 0.2,
		})
		tween(column, D * 0.12, {
			Size = Vector3.new(60, 12, 12),
			CFrame = CFrame.new(surface + UP * 30) * CFrame.Angles(0, 0, rad(90)),
		})
		local core = vfxPart(h.cleanup, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1, 4, 4),
			CFrame = CFrame.new(surface) * CFrame.Angles(0, 0, rad(90)),
			Color = WHITE,
			Transparency = 0.1,
		})
		tween(core, D * 0.12, {
			Size = Vector3.new(62, 4, 4),
			CFrame = CFrame.new(surface + UP * 31) * CFrame.Angles(0, 0, rad(90)),
		})
		h.tween(
			CFrame.lookAt(surface + toPlayer * 34 + right * 6 + UP * 6, surface + UP * 24),
			D * 0.12,
			Enum.EasingStyle.Sine
		)
		h.shake(0.9, 1.5)
		h.fovPunch(12)
	end)

	-- 0.86 -> 1: sóng đập xuống, vòng xung kích lan rộng, camera về chỗ người chơi
	h.at(D * 0.86, function()
		flash(Color3.fromRGB(220, 245, 255), 0.9, 0.4)
		CutsceneController.splash(surface, Color3.fromRGB(220, 245, 255), 44)
		local shock = beamRing(h.cleanup, surface + UP * 0.3, 4, WHITE, 1.4, 0)
		local born = os.clock()
		h.every(function()
			local t = math.clamp((os.clock() - born) / 0.6, 0, 1)
			shock.set(4 + t * 46, 1.4 * (1 - t) + 0.1, t)
		end)
		h.shake(1.2, 4)
		h.fovPunch(16)
		h.tween(CFrame.lookAt(playerPos + toPlayer * 8 + UP * 6, surface), D * 0.13, Enum.EasingStyle.Sine)
	end)
end

-- ===== Thức 2-3 của ba kỹ năng có cutscene: hiệu ứng thế giới dùng chung SkillFX.scene, ở đây chỉ dựng camera =====
local function sceneRunner(h, info)
	local born = os.clock()
	return {
		Bag = h.cleanup,
		Local = true,
		BuffDuration = info.BuffDuration,
		every = function(fn)
			h.every(function()
				fn(os.clock() - born)
			end)
		end,
		at = h.at,
		shake = function(amount)
			h.shake(amount)
		end,
		flash = function(color, strength)
			flash(color, strength, 0.3)
		end,
		grade = function(props, seconds)
			grade(h.cleanup, props, seconds)
		end,
	}
end

-- Mở đầu chung: cận người chơi + thẻ tên thức + tia tốc độ
local function formOpening(id, info, h, color, playerPos, toPlayer, right)
	h.set(CFrame.lookAt(playerPos - toPlayer * 4 + right * 4 + UP * 1, playerPos + UP * 1.5))
	h.tween(CFrame.lookAt(playerPos - toPlayer * 5 + right * 2.5 + UP * 2.5, playerPos + UP * 2), 0.4)
	local small, big = skillCard(id, info.Form)
	h.at(0.08, function()
		moveCard(small, big, color)
		speedLines(true, color)
		h.fovPunch(8)
	end)
	h.at(0.45, function()
		speedLines(false)
	end)
end

local function formScene(id, info, h)
	local character = player.Character
	local ctx = SkillFX.context(character, nil, info.Surface)
	SkillFX.scene(id, info.Form, ctx, info.Duration, sceneRunner(h, info))
	return ctx
end

-- Bát Quái Khóa Ngư: nhìn từ trên xuống bát quái mở ra, hạ góc thấp khi cột sáng dựng, chốt khóa
function SEQUENCES.ShockNet_2(info, h)
	local D = info.Duration
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	formOpening("ShockNet", info, h, GOLD, playerPos, toPlayer, right)
	runeCircle(h, playerPos - UP * 2.9, 4, GOLD, 2)
	formScene("ShockNet", info, h)
	h.at(D * 0.15, function()
		h.tween(CFrame.lookAt(surface + toPlayer * 6 + UP * 22, surface), D * 0.25, Enum.EasingStyle.Sine)
	end)
	h.at(D * 0.44, function()
		h.tween(CFrame.lookAt(surface + toPlayer * 14 + right * 6 + UP * 2, surface + UP * 6), D * 0.14)
	end)
	h.at(D * 0.6, function()
		h.fovPunch(12)
	end)
	h.at(D * 0.86, function()
		h.tween(CFrame.lookAt(playerPos + toPlayer * 8 + UP * 6, surface), D * 0.13, Enum.EasingStyle.Sine)
	end)
end

-- Âm Dương Định Hải: cần cẩu lên thẳng trên đĩa âm dương đang xoay, hạ xuống cá đông cứng, lùi rộng khi sóng đen trắng
function SEQUENCES.ShockNet_3(info, h)
	local D = info.Duration
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	formOpening("ShockNet", info, h, WHITE, playerPos, toPlayer, right)
	formScene("ShockNet", info, h)
	h.at(D * 0.1, function()
		h.tween(CFrame.lookAt(surface + UP * 30 + toPlayer * 0.5, surface), D * 0.22, Enum.EasingStyle.Sine)
	end)
	h.at(D * 0.36, function()
		h.tween(CFrame.lookAt(surface + toPlayer * 9 + right * 3 + UP * 2.5, surface + UP * 1.5), D * 0.1)
	end)
	h.at(D * 0.68, function()
		h.tween(
			CFrame.lookAt(surface + toPlayer * 24 + right * 10 + UP * 12, surface),
			D * 0.18,
			Enum.EasingStyle.Sine
		)
	end)
	h.at(D * 0.88, function()
		h.tween(CFrame.lookAt(playerPos + toPlayer * 8 + UP * 6, surface), D * 0.11, Enum.EasingStyle.Sine)
	end)
end

-- Camera quay quanh người chơi (cho các thức tăng lực)
local function orbitTrack(h, playerPos, toPlayer, radius, height, speed, lookHeight)
	local born = os.clock()
	local base = math.atan2(-toPlayer.Z, -toPlayer.X)
	h.track(function()
		local angle = base + (os.clock() - born) * speed
		local eye = playerPos + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius + UP * height
		return CFrame.lookAt(eye, playerPos + UP * (lookHeight or 1.5))
	end)
end

-- Hỏa Long Nhập Thể: camera vòng quanh theo rồng lửa, đẩy sát ngực khi rồng nhập thể
function SEQUENCES.SeaFury_2(info, h)
	local D = info.Duration
	local playerPos, toPlayer, right = frame(info)
	local fire = Color3.fromRGB(255, 110, 30)
	formOpening("SeaFury", info, h, fire, playerPos, toPlayer, right)
	formScene("SeaFury", info, h)
	h.at(D * 0.12, function()
		orbitTrack(h, playerPos, toPlayer, 11, 4, 1.4, 3)
	end)
	h.at(D * 0.72, function()
		h.untrack()
		h.tween(
			CFrame.lookAt(playerPos - toPlayer * 5 + right * 1.5 + UP * 1.6, playerPos + UP * 1.2),
			D * 0.1
		)
	end)
	h.at(D * 0.86, function()
		h.tween(
			CFrame.lookAt(playerPos - toPlayer * 8 + right * 3 + UP * 2.5, playerPos + UP * 1.5),
			D * 0.13
		)
	end)
end

-- Tứ Linh Hộ Thể: góc thấp vòng rộng thấy cả bốn linh thú, đẩy vào khi hòa thành hào quang vàng
function SEQUENCES.SeaFury_3(info, h)
	local D = info.Duration
	local playerPos, toPlayer, right = frame(info)
	formOpening("SeaFury", info, h, GOLD, playerPos, toPlayer, right)
	formScene("SeaFury", info, h)
	h.at(D * 0.12, function()
		orbitTrack(h, playerPos, toPlayer, 14, 1.5, -1, 3.5)
	end)
	h.at(D * 0.76, function()
		h.untrack()
		h.tween(CFrame.lookAt(playerPos - toPlayer * 6 + UP * 2, playerPos + UP * 1.2), D * 0.1)
	end)
	h.at(D * 0.9, function()
		h.tween(CFrame.lookAt(playerPos - toPlayer * 9 - right * 3 + UP * 3, playerPos + UP * 1.5), D * 0.09)
	end)
end

-- Long Quyển Hải: góc nghiêng thấy vòi rồng trồi lên, ngước theo đầu rồng, theo cú giáng xuống
function SEQUENCES.Whirlpool_2(info, h)
	local D = info.Duration
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	local water = Color3.fromRGB(90, 190, 255)
	formOpening("Whirlpool", info, h, water, playerPos, toPlayer, right)
	formScene("Whirlpool", info, h)
	h.at(D * 0.1, function()
		h.tween(
			CFrame.lookAt(surface + toPlayer * 30 + right * 18 + UP * 6, surface + UP * 10),
			D * 0.25,
			Enum.EasingStyle.Sine
		)
	end)
	h.at(D * 0.4, function()
		h.tween(
			CFrame.lookAt(surface + toPlayer * 26 - right * 10 + UP * 4, surface + UP * 24),
			D * 0.3,
			Enum.EasingStyle.Sine
		)
	end)
	h.at(D * 0.75, function()
		h.tween(CFrame.lookAt(surface + toPlayer * 22 + right * 6 + UP * 9, surface + UP * 2), D * 0.1)
	end)
	h.at(D * 0.88, function()
		h.fovPunch(16)
	end)
	h.at(D * 0.9, function()
		h.tween(CFrame.lookAt(playerPos + toPlayer * 9 + UP * 7, surface), D * 0.09, Enum.EasingStyle.Sine)
	end)
end

-- Khai Hải Phá Thiên: góc thấp người chơi giơ cần, toàn cảnh biển rẽ đôi, ngước lên cột sáng xé mây, giáng xuống
function SEQUENCES.Whirlpool_3(info, h)
	local D = info.Duration
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	local toFish = -toPlayer
	formOpening("Whirlpool", info, h, GOLD, playerPos, toPlayer, right)
	h.at(0.05, function()
		h.tween(CFrame.lookAt(playerPos + toFish * 3 + right * 2 - UP * 1.5, playerPos + UP * 4), 0.5)
	end)
	formScene("Whirlpool", info, h)
	h.at(D * 0.18, function()
		h.tween(
			CFrame.lookAt(playerPos - toFish * 6 + UP * 16, surface + toFish * 6),
			D * 0.24,
			Enum.EasingStyle.Sine
		)
	end)
	h.at(D * 0.44, function()
		h.tween(
			CFrame.lookAt(surface + toPlayer * 20 + right * 8 + UP * 3, surface + UP * 60),
			D * 0.22,
			Enum.EasingStyle.Sine
		)
	end)
	h.at(D * 0.72, function()
		h.set(CFrame.lookAt(playerPos + toFish * 3.5 + right * 1.5 + UP * 1.5, playerPos + UP * 3))
	end)
	h.at(D * 0.79, function()
		h.set(CFrame.lookAt(playerPos - toFish * 7 + right * 4 + UP * 7, surface))
		h.fovPunch(18)
	end)
	h.at(D * 0.9, function()
		h.tween(CFrame.lookAt(playerPos - toFish * 9 + UP * 6, surface), D * 0.09, Enum.EasingStyle.Sine)
	end)
end

-- Cutscene đi cầu (nhà xí hết phân): cửa đóng, nhà xí rung lắc, ruồi bay, cá dưới hồ nhảy tưng bừng,
-- "phù" bung cửa, nhân vật bước ra thở phào. info = { Duration = 7, Outhouse = Model, Position = Vector3 }
function SEQUENCES.Poop(info, h)
	local D = info.Duration
	local outhouse = info.Outhouse
	local character, root = getCharacter()
	local pivot = if outhouse and outhouse.Parent
		then outhouse:GetPivot()
		else CFrame.new(info.Position or (root and root.Position) or Vector3.zero)
	local center = pivot.Position
	-- Hướng mặt tiền (phía cửa) = LookVector của pivot nhà xí (map mẫu: sàn nhà xí quay về phía cầu ván)
	local look = pivot.LookVector
	local front = Vector3.new(look.X, 0, look.Z)
	if front.Magnitude < 0.1 and root then
		front = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z)
	end
	front = if front.Magnitude > 0.1 then front.Unit else Vector3.new(0, 0, 1)
	local side = front:Cross(UP).Unit
	local door = outhouse and outhouse:FindFirstChild("Door", true)
	local doorOpen = door and door.CFrame
	local doorClosed = nil
	if door then
		-- Bản lề ở mép trái cánh cửa: xoay cánh cửa về phẳng với mặt tiền
		local hinge = door.CFrame * CFrame.new(-door.Size.X / 2, 0, 0)
		doorClosed = CFrame.lookAt(hinge.Position, hinge.Position + front) * CFrame.new(door.Size.X / 2, 0, 0)
		table.insert(h.cleanup, function()
			if door.Parent then
				door.CFrame = doorOpen
			end
		end)
	end
	-- Ẩn nhân vật (chỉ phía mình) trong lúc "ở bên trong"
	local hidden = {}
	local function setHidden(on)
		if not character then
			return
		end
		for _, descendant in character:GetDescendants() do
			if descendant:IsA("BasePart") or descendant:IsA("Decal") then
				descendant.LocalTransparencyModifier = if on then 1 else 0
				hidden[descendant] = true
			end
		end
	end
	table.insert(h.cleanup, function()
		for instance in hidden do
			if instance.Parent then
				instance.LocalTransparencyModifier = 0
			end
		end
	end)
	-- Rung lắc cả nhà xí (chỉ phía client, trả lại vị trí cũ khi xong)
	local shaking = false
	if outhouse and outhouse.Parent then
		table.insert(h.cleanup, function()
			if outhouse.Parent then
				outhouse:PivotTo(pivot)
			end
		end)
		h.every(function()
			if shaking and outhouse.Parent then
				local t = os.clock() * 22
				outhouse:PivotTo(
					pivot * CFrame.Angles(math.noise(t, 0.5) * 0.06, 0, math.noise(t, 2.5) * 0.08)
				)
			end
		end)
	end

	-- 0 -> 0.9: cảnh rộng nhà xí, nhân vật bước vào, cửa đóng sập
	h.set(CFrame.lookAt(center + front * 22 + side * 6 + UP * 7, center + UP * 4))
	h.tween(
		CFrame.lookAt(center + front * 15 + side * 4 + UP * 5, center + UP * 4),
		D * 0.25,
		Enum.EasingStyle.Sine
	)
	showTitle(Locale.T("World.PoopTitle"), Color3.fromRGB(255, 215, 120))
	h.at(0.45, function()
		setHidden(true)
		if door and doorClosed then
			tween(door, 0.25, { CFrame = doorClosed }, Enum.EasingStyle.Back)
		end
	end)
	h.at(0.75, function()
		h.shake(0.35, 3)
		CutsceneController.splash(center + front * 3 - UP * 0.4, Color3.fromRGB(200, 230, 255), 6)
	end)

	-- 1.0 -> 5.0: rung lắc, ruồi, mùi bốc lên, cá nhảy, biểu tượng 💩 bật ra
	h.at(1, function()
		shaking = true
		local flies =
			vfxPart(h.cleanup, { Size = Vector3.new(6, 6, 6), Position = center + UP * 5, Transparency = 1 })
		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new(Color3.fromRGB(25, 25, 25))
		emitter.Size = NumberSequence.new(0.18)
		emitter.Lifetime = NumberRange.new(1.5, 2.5)
		emitter.Speed = NumberRange.new(2, 4)
		emitter.RotSpeed = NumberRange.new(-300, 300)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Rate = 18
		emitter.Parent = flies
		-- Vệt mùi xanh lượn sóng bốc lên từ mái
		local wisps = {}
		for i = 1, 3 do
			wisps[i] = vfxPart(h.cleanup, {
				Size = Vector3.new(0.25, 0.25, 2.2),
				Color = Color3.fromRGB(140, 210, 80),
				Transparency = 0.25,
			})
		end
		local born = os.clock()
		h.every(function()
			local t = os.clock() - born
			for i, wisp in wisps do
				local phase = (t * 0.6 + i / 3) % 1
				local position = center
					+ UP * (9 + phase * 6)
					+ side * ((i - 2) * 1.6 + math.sin(t * 5 + i) * 0.6)
				wisp.CFrame = CFrame.new(position) * CFrame.Angles(math.sin(t * 4 + i) * 0.6, 0, rad(90))
				wisp.Transparency = 0.25 + phase * 0.75
			end
		end)
	end)
	h.at(1.6, function()
		local bubble = vfxPart(
			h.cleanup,
			{ Size = Vector3.one * 0.2, Position = center + UP * 12 + side * 2, Transparency = 1 }
		)
		local gui0 = Instance.new("BillboardGui")
		gui0.Size = UDim2.fromOffset(120, 120)
		gui0.LightInfluence = 0
		gui0.AlwaysOnTop = true
		gui0.Parent = bubble
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.TextScaled = true
		label.Text = "💩"
		label.Parent = gui0
		local scale = Instance.new("UIScale")
		scale.Scale = 0.2
		scale.Parent = label
		tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		h.fovPunch(6)
	end)
	h.at(2, function()
		-- Cá dưới hồ nhảy lên tưng bừng (nhại "cá ăn tại chỗ")
		for i = 1, 6 do
			task.delay(i * 0.35, function()
				if not h.alive() then
					return
				end
				local angle = math.random() * math.pi * 2
				local from = center
					+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * (5 + math.random() * 3)
					- UP * 0.6
				local fish = vfxPart(nil, {
					Shape = Enum.PartType.Ball,
					Size = Vector3.new(0.6, 0.5, 1.4),
					Position = from,
					Color = Color3.fromRGB(70, 75, 85),
					Material = Enum.Material.SmoothPlastic,
				})
				launchShard(fish, Vector3.new(math.random() * 4 - 2, 16, math.random() * 4 - 2), 1.1, 30)
				CutsceneController.splash(from + UP * 0.5, Color3.fromRGB(210, 235, 255), 5)
			end)
		end
		h.tween(
			CFrame.lookAt(center + front * 10 - side * 5 + UP * 3, center + UP * 6),
			D * 0.35,
			Enum.EasingStyle.Sine
		)
		h.shake(0.5, 1)
	end)

	-- ~5.0: "PHÙ!" — mây trắng bung, cửa bật mở
	h.at(D * 0.72, function()
		shaking = false
		if outhouse and outhouse.Parent then
			outhouse:PivotTo(pivot)
		end
		if door and doorOpen then
			tween(door, 0.2, { CFrame = doorOpen }, Enum.EasingStyle.Back)
		end
		flash(WHITE, 0.6, 0.3)
		h.shake(0.8, 4)
		for _ = 1, 10 do
			local puff = vfxPart(h.cleanup, {
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * (1.2 + math.random() * 1.2),
				Position = center + front * 3 + UP * 3,
				Color = Color3.fromRGB(245, 245, 240),
				Material = Enum.Material.SmoothPlastic,
				Transparency = 0.1,
			})
			local direction = (front + side * (math.random() - 0.5) * 1.6 + UP * (math.random() * 0.8)).Unit
			tween(puff, 0.9, {
				Position = puff.Position + direction * (5 + math.random() * 4),
				Size = puff.Size * 2.2,
				Transparency = 1,
			})
		end
		setHidden(false)
		h.tween(
			CFrame.lookAt(center + front * 12 + side * 3 + UP * 4, center + front * 2 + UP * 3),
			D * 0.2,
			Enum.EasingStyle.Sine
		)
	end)
	-- 5.6 -> 7: bước ra, vươn vai thở phào, lấp lánh
	h.at(D * 0.8, function()
		gui.Title.Text = ""
		showTitle("", WHITE, Locale.T("World.PoopRelief"))
		local ok, CharacterFX = pcall(function()
			return require(script.Parent.Parent:WaitForChild("Visuals"):WaitForChild("CharacterFX"))
		end)
		if ok and CharacterFX.onRelief then
			CharacterFX.onRelief()
		end
		if root then
			local sparkle = vfxPart(
				h.cleanup,
				{ Size = Vector3.new(3, 5, 3), Position = root.Position, Transparency = 1 }
			)
			local emitter = Instance.new("ParticleEmitter")
			emitter.Color = ColorSequence.new(Color3.fromRGB(255, 240, 160), WHITE)
			emitter.LightEmission = 1
			emitter.Size =
				NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
			emitter.Lifetime = NumberRange.new(0.6, 1)
			emitter.Speed = NumberRange.new(2, 4)
			emitter.SpreadAngle = Vector2.new(180, 180)
			emitter.Rate = 25
			emitter.Parent = sparkle
		end
	end)
end

-- ===== Điều khiển =====
function CutsceneController:IsPlaying()
	return playing ~= nil
end

function CutsceneController:Stop()
	if not playing then
		return
	end
	local current = playing
	playing = nil
	if current.Connection then
		current.Connection:Disconnect()
	end
	for _, item in current.Cleanup do
		if typeof(item) == "Instance" then
			item:Destroy()
		elseif type(item) == "function" then
			pcall(item)
		end
	end
	letterbox(false)
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = 70
	local _, _, humanoid = getCharacter()
	if humanoid then
		camera.CameraSubject = humanoid
	end
	ctx.Gui.Visible = true
end

-- kind: "FishIntro" hoặc Id kỹ năng. info: { Surface, Duration, Color, FishName, Level, RarityName, LeapHeight, Tier? }
function CutsceneController:Play(kind, info)
	if SkillData.ById[kind] then
		-- Kỹ năng: chọn kịch bản theo thức (info.Form từ server, thiếu thì đọc attribute SkillCast)
		info.Form = SkillFX.formOf(kind, info.Form, player.Character)
		-- Cài đặt "Tắt cutscene kỹ năng": không chiếm camera, chỉ diễn hiệu ứng tại chỗ đúng thời lượng
		if player:GetAttribute("SkipSkillCutscenes") == true then
			self:Stop()
			SkillFX.playInPlace(kind, info.Form, info.Surface, info.Duration or 2, info.BuffDuration)
			return true
		end
	end
	local sequence = SEQUENCES[kind .. "_" .. tostring(info.Form or 1)] or SEQUENCES[kind]
	if not sequence then
		return false
	end
	self:Stop()
	local token = {}
	local cleanup = {}
	local updaters = {}
	local state = { Token = token, Cleanup = cleanup }
	playing = state
	local duration = info.Duration or 3
	local started = os.clock()

	local function alive()
		return playing ~= nil and playing.Token == token
	end

	-- Camera: tween giữa hai CFrame, hoặc bám theo hàm track; cộng rung (shake) và đấm FOV
	local rig = {
		From = camera.CFrame,
		To = camera.CFrame,
		Start = started,
		Length = 0,
		Style = Enum.EasingStyle.Sine,
		Track = nil,
		Shake = 0,
		ShakeDecay = 3,
		Fov = 70,
	}
	local function currentBase()
		if rig.Track then
			return rig.Track()
		end
		local a = if rig.Length <= 0 then 1 else math.clamp((os.clock() - rig.Start) / rig.Length, 0, 1)
		local eased = TweenService:GetValue(a, rig.Style, Enum.EasingDirection.InOut)
		return rig.From:Lerp(rig.To, eased)
	end

	local helpers = {
		cleanup = cleanup,
		alive = alive,
		wait = function(seconds)
			task.wait(seconds)
			return alive()
		end,
		set = function(cframe)
			rig.Track = nil
			rig.From, rig.To, rig.Length = cframe, cframe, 0
		end,
		tween = function(cframe, seconds, style)
			local base = currentBase()
			rig.Track = nil
			rig.From, rig.To = base, cframe
			rig.Start, rig.Length = os.clock(), seconds
			rig.Style = style or Enum.EasingStyle.Sine
		end,
		track = function(fn)
			rig.Track = fn
		end,
		untrack = function()
			if rig.Track then
				local base = rig.Track()
				rig.Track = nil
				rig.From, rig.To, rig.Length = base, base, 0
			end
		end,
		shake = function(amount, decay)
			rig.Shake = math.max(rig.Shake, math.min(amount * SkillFX.motion(), 1.4))
			rig.ShakeDecay = decay or 3
		end,
		fovPunch = function(amount)
			rig.Fov = 70 - (amount or 12) * SkillFX.motion()
		end,
		every = function(fn)
			table.insert(updaters, fn)
		end,
		at = function(seconds, fn)
			local delay = seconds - (os.clock() - started)
			task.delay(math.max(0, delay), function()
				if alive() then
					local ok, err = pcall(fn)
					if not ok then
						warn("[Cutscene] " .. tostring(err))
					end
				end
			end)
		end,
	}

	state.Connection = RunService.RenderStepped:Connect(function(dt)
		if not alive() then
			return
		end
		for _, fn in updaters do
			local ok, err = pcall(fn, dt)
			if not ok then
				warn("[Cutscene] " .. tostring(err))
				table.clear(updaters)
				break
			end
		end
		rig.Shake = math.max(0, rig.Shake - rig.ShakeDecay * dt * rig.Shake - dt * 0.05)
		local t = os.clock() * 18
		local shakeCF = CFrame.Angles(
			math.noise(t, 0.3) * rig.Shake * 0.06,
			math.noise(t, 1.7) * rig.Shake * 0.06,
			math.noise(t, 3.1) * rig.Shake * 0.04
		)
		local ok, base = pcall(currentBase)
		if ok and base then
			camera.CFrame = base * shakeCF
		end
		rig.Fov += (70 - rig.Fov) * math.min(1, dt * 6)
		camera.FieldOfView = rig.Fov
	end)

	ctx.Gui.Visible = false
	camera.CameraType = Enum.CameraType.Scriptable
	letterbox(true)
	task.spawn(function()
		local ok, err = pcall(sequence, info, helpers)
		if not ok then
			warn("[Cutscene] " .. tostring(err))
		end
	end)
	-- Kết thúc đúng info.Duration (server trừ máu cá đúng lúc đó)
	task.delay(duration, function()
		if alive() then
			self:Stop()
		end
	end)
	return true
end

function CutsceneController:Init(context)
	ctx = context
	local screen = UIKit.create("ScreenGui", {
		Name = "CutsceneGui",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 10,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	-- Tia tốc độ tỏa từ tâm màn hình (bật khi tung chiêu)
	gui.Speed = UIKit.create(
		"Frame",
		{ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = screen }
	)
	gui.SpeedLines = {}
	for i = 1, 28 do
		local angle = i / 28 * math.pi * 2 + (i % 2) * 0.07
		local distance = 0.42 + (i % 3) * 0.05
		local line = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(
				0.5 + math.cos(angle) * distance,
				0.5 + math.sin(angle) * distance * 1.6
			),
			Size = UDim2.new(0.22 + (i % 4) * 0.04, 0, 0, 3 + (i % 3)),
			Rotation = math.deg(angle),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Parent = gui.Speed,
		})
		gui.SpeedLines[i] = line
	end
	gui.Top = UIKit.create("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 0),
		ZIndex = 3,
		Parent = screen,
	})
	gui.Bottom = UIKit.create("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		ZIndex = 3,
		Parent = screen,
	})
	gui.Flash = UIKit.create("Frame", {
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
		Parent = screen,
	})

	-- Thẻ chiêu kiểu phim
	gui.Card = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromScale(0.8, 0.22),
		Visible = false,
		ZIndex = 4,
		Parent = screen,
	})
	gui.CardScale = UIKit.create("UIScale", { Scale = 1, Parent = gui.Card })
	gui.CardSmall = UIKit.label({
		Text = "",
		Font = Enum.Font.GothamBold,
		TextSize = 26,
		TextColor3 = Color3.fromRGB(255, 240, 210),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		Size = UDim2.fromScale(1, 0.28),
		ZIndex = 4,
		Parent = gui.Card,
	})
	gui.CardBig = UIKit.label({
		Text = "",
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = WHITE,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromScale(0, 0.28),
		Size = UDim2.fromScale(1, 0.72),
		ZIndex = 4,
		Parent = gui.Card,
	})
	gui.CardGradient = UIKit.create("UIGradient", { Rotation = 90, Parent = gui.CardBig })
	UIKit.create("UIStroke", { Color = Color3.fromRGB(60, 25, 5), Thickness = 3, Parent = gui.CardBig })

	-- Bảng hệ thống
	gui.System = UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(420, 0),
		BackgroundColor3 = Color3.fromRGB(12, 24, 52),
		BackgroundTransparency = 0.1,
		ClipsDescendants = true,
		Visible = false,
		ZIndex = 5,
		Parent = screen,
	})
	UIKit.corner(gui.System, 6)
	gui.SystemStroke =
		UIKit.create("UIStroke", { Color = Color3.fromRGB(90, 200, 255), Thickness = 2, Parent = gui.System })
	gui.SystemText = UIKit.label({
		Text = "",
		Font = Enum.Font.GothamBold,
		TextSize = 20,
		TextColor3 = Color3.fromRGB(255, 225, 120),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
		Parent = gui.System,
	})

	gui.Title = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 42,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.85),
		Size = UDim2.new(1, 0, 0, 50),
		ZIndex = 4,
		Parent = screen,
	})
	gui.Subtitle = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 24,
		TextColor3 = Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.85, 4),
		Size = UDim2.new(1, 0, 0, 30),
		ZIndex = 4,
		Parent = screen,
	})
end

return CutsceneController
