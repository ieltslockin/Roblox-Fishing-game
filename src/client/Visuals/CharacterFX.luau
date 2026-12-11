-- CharacterFX (HÌNH ẢNH — phần của phiên đồ họa): hoạt ảnh & hiệu ứng của nhân vật người chơi phía client.
-- Logic game (FishingController, CombatController, TrainingController) gọi các hàm dưới đây vào đúng thời điểm.
-- Giữ nguyên tên và tham số hàm. Mọi hàm trả về ngay.
--
-- Hoạt ảnh:
--   * Nếu ANIMATION_IDS[<hành động>] có ID (upload trong Studio rồi dán vào) -> phát qua Humanoid.Animator.
--     Track chạy qua Animator ĐƯỢC sao chép: người chơi khác cũng thấy.
--   * Nếu để trống -> hoạt ảnh THỦ TỤC (Visuals/ProceduralAnim: ghi Motor6D.Transform, hỗ trợ R15 và R6).
--     Lưu ý: Motor6D.Transform đổi trên client KHÔNG sao chép cho người chơi khác — chỉ bạn thấy tư thế này.
--   * Hiệu ứng (hạt mồi bay, tia sáng, thanh tạ, hào quang thiền...) chạy cả hai trường hợp.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Rarities = require(Shared.Rarities)
local SkillData = require(Shared.SkillData)

local FXKit = require(script.Parent:WaitForChild("FXKit"))
local Anim = require(script.Parent:WaitForChild("ProceduralAnim"))
local FirstPerson = require(script.Parent:WaitForChild("FirstPerson"))

local CharacterFX = {}

-- Dán AnimationId (ví dụ "rbxassetid://1234567890" hoặc chỉ "1234567890"). Để "" = dùng hoạt ảnh thủ tục.
-- Hành động lặp (ReelIdle, ReelPull, ReelSlack, FightStance, Train_*) nên đặt Looped trong Animation Editor;
-- code cũng tự đặt track.Looped = true cho các khóa đó.
local ANIMATION_IDS = {
	ThrowGroundBait = "", -- rải mồi nền
	AttachBait = "", -- gắn mồi
	Cast = "", -- quăng câu
	ReelIdle = "", -- (lặp) cầm cần chờ cá cắn
	ReelPull = "", -- (lặp) giữ để kéo cá
	ReelSlack = "", -- (lặp) nhả cho dây chùng
	ReelCancel = "", -- thu câu khi chưa có cá
	Bite = "", -- cá cắn câu, giật mình
	Caught = "", -- kéo được cá, ăn mừng
	Snapped = "", -- đứt dây, chúi người
	Escaped = "", -- cá thoát / câu được rác, cúi đầu
	FightStance = "", -- (lặp) thế thủ khi giao tranh
	Dodge_Left = "",
	Dodge_Right = "",
	Hit = "", -- trúng đòn
	Skill_RodStrike = "",
	Skill_Harpoon = "",
	Skill_SecondWind = "",
	Skill_Cutscene = "", -- dùng chung cho kỹ năng mạnh có cutscene (gồng sức)
	Victory = "",
	Defeat = "",
	Train_Gym = "", -- (lặp) nâng tạ
	Train_Dojo = "", -- (lặp) đấm cọc gỗ
	Train_Meditation = "", -- (lặp) ngồi thiền
	Teleport = "", -- xuất hiện sau dịch chuyển nhanh
	Brace = "", -- gồng người chịu đòn diện rộng không né được
}

local LOOPED = {
	ReelIdle = true,
	ReelPull = true,
	ReelSlack = true,
	FightStance = true,
	Train_Gym = true,
	Train_Dojo = true,
	Train_Meditation = true,
}

local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 205, 70)

local player = Players.LocalPlayer

-- ===== Track AnimationId =====
local tracks = {} -- [key] = AnimationTrack (của nhân vật hiện tại)
local loopTrack = nil -- track lặp đang chạy
local loopKey = nil

local function normalizeId(id)
	if type(id) ~= "string" or id == "" then
		return nil
	end
	if string.match(id, "^%d+$") then
		return "rbxassetid://" .. id
	end
	return id
end

local function getTrack(key)
	local id = normalizeId(ANIMATION_IDS[key])
	if not id then
		return nil
	end
	if tracks[key] then
		return tracks[key]
	end
	local humanoid = Anim.humanoid()
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, track = pcall(animator.LoadAnimation, animator, animation)
	if not ok or not track then
		return nil
	end
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = LOOPED[key] == true
	tracks[key] = track
	return track
end

-- Hành động một lần: ưu tiên AnimationId, không có thì clip thủ tục. Hiệu ứng (events) chạy cả hai trường hợp.
local function playAction(key, clip)
	local track = getTrack(key)
	if track then
		track:Play(0.08)
		for _, event in clip.Events or {} do
			task.delay(event.t, event.fn)
		end
		return
	end
	Anim.play(clip)
end

local function stopLoopTrack()
	if loopTrack then
		loopTrack:Stop(0.25)
		loopTrack = nil
		loopKey = nil
	end
end

-- Trạng thái lặp: name = tên trạng thái trong ProceduralAnim, key = khóa ANIMATION_IDS, fn = tư thế theo thời gian
local function setLoop(name, key, fn)
	local track = getTrack(key)
	if track then
		Anim.clearState()
		if loopKey ~= key then
			stopLoopTrack()
			track:Play(0.25)
			loopTrack = track
			loopKey = key
		end
		return
	end
	stopLoopTrack()
	Anim.setState(name, fn)
end

local function clearLoop(name)
	if name == nil or Anim.stateName() == name or loopKey then
		stopLoopTrack()
		Anim.clearState(name)
	end
end

-- ===== Tiện ích nhân vật =====
local function character()
	return player.Character
end

local function rootPart()
	local c = character()
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function handPart(side)
	local c = character()
	if not c then
		return nil
	end
	if side == "Left" then
		return c:FindFirstChild("LeftHand") or c:FindFirstChild("Left Arm")
	end
	return c:FindFirstChild("RightHand") or c:FindFirstChild("Right Arm")
end

local function handPosition(side)
	local hand = handPart(side)
	if not hand then
		local root = rootPart()
		return root and root.Position or Vector3.zero
	end
	if hand.Name == "Right Arm" or hand.Name == "Left Arm" then
		return (hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, 0)).Position
	end
	return hand.Position
end

local function headPosition()
	local c = character()
	local head = c and c:FindFirstChild("Head")
	if head then
		return head.Position
	end
	local root = rootPart()
	return root and root.Position + UP * 2 or Vector3.zero
end

-- Khoảng cách từ tâm HumanoidRootPart xuống mặt đất
local function groundOffset()
	local root = rootPart()
	local humanoid = Anim.humanoid()
	if not root or not humanoid then
		return 3
	end
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		return humanoid.HipHeight + root.Size.Y / 2
	end
	return root.Size.Y / 2 + 2
end

local function rarityColor(tier)
	local rarity = Rarities[tier or 1]
	return rarity and rarity.Color or WHITE
end

-- Chữ nổi trên đầu (ví dụ "!" khi cá cắn)
local function headPopup(text, color, seconds, big)
	local anchor = FXKit.part({
		Name = "HeadPopup",
		Size = Vector3.one * 0.2,
		Position = headPosition() + UP * 2.2,
		Transparency = 1,
	})
	local gui = Instance.new("BillboardGui")
	gui.Size = if big then UDim2.fromOffset(160, 160) else UDim2.fromOffset(110, 110)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = anchor
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 0.2
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.1
	scale.Parent = label
	FXKit.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	FXKit.tween(anchor, seconds, { Position = anchor.Position + UP * 1.2 })
	task.delay(seconds * 0.6, function()
		FXKit.tween(label, seconds * 0.4, { TextTransparency = 1 })
		FXKit.tween(stroke, seconds * 0.4, { Transparency = 1 })
	end)
	Debris:AddItem(anchor, seconds + 0.05)
end

-- Pháo giấy màu
local function confetti(position, color, count)
	FXKit.burst(position, {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color),
			ColorSequenceKeypoint.new(0.5, GOLD),
			ColorSequenceKeypoint.new(1, WHITE),
		}),
		Count = count or 30,
		Speed = NumberRange.new(10, 18),
		Spread = Vector2.new(40, 40),
		Acceleration = Vector3.new(0, -20, 0),
		Lifetime = NumberRange.new(0.8, 1.4),
		LightEmission = 0.6,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 0.25),
		}),
		Squash = NumberSequence.new(0.6),
	})
end

-- ===== Tư thế mẫu =====
-- Cầm cần chờ cá: tay phải giơ cần ra trước, tay trái đỡ phía dưới
local HOLD = {
	rArmFwd = 45,
	rElbow = 35,
	lArmFwd = 38,
	lArmOut = -25,
	lElbow = 55,
	torsoBend = 4,
	neckNod = 8,
}

-- Thế thủ giao tranh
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

local NEUTRAL = {}

local function holdState(t)
	return Anim.add(HOLD, { rArmFwd = math.sin(t * 1.6) * 2, torsoBend = math.sin(t * 1.6) * 1.5 })
end

local function stanceState(t)
	local breath = math.sin(t * 3)
	return Anim.add(STANCE, { torsoBend = breath * 2, rootDrop = breath * 0.05, rArmFwd = breath * 2 })
end

-- ===== Trạng thái câu cá =====
local lastBobber = nil
local holding = false
local reeling = false
local fighting = false

local PULL = {
	torsoBend = -16,
	rArmFwd = 55,
	rElbow = 70,
	lArmFwd = 50,
	lArmOut = -18,
	lElbow = 75,
	rLegFwd = 22,
	rKnee = 18,
	lLegFwd = -12,
	lKnee = 8,
	rootDrop = 0.2,
	neckNod = 5,
}
local SLACK = {
	torsoBend = 6,
	rArmFwd = 75,
	rElbow = 20,
	lArmFwd = 60,
	lArmOut = -20,
	lElbow = 35,
	rLegFwd = 8,
	rKnee = 6,
	neckNod = 6,
}

local function reelState(t)
	if holding then
		local tremble = math.sin(t * 38) * 2.5
		return Anim.add(PULL, {
			torsoBend = tremble,
			rArmFwd = tremble,
			rElbow = math.sin(t * 9) * 10, -- quay máy câu
			lElbow = math.sin(t * 9 + 1) * 6,
		})
	end
	local sway = math.sin(t * 2.2)
	return Anim.add(SLACK, { torsoBend = sway * 3, rArmFwd = sway * 3, torsoSide = sway * 2 })
end

local function applyReelLoop()
	if not reeling then
		return
	end
	setLoop("Reel", if holding then "ReelPull" else "ReelSlack", reelState)
end

local function goIdleHold()
	setLoop("Hold", "ReelIdle", holdState)
end

-- Vệt sáng ở đầu cần khi quất (nếu cần câu có Attachment tên "Tip")
local function rodTipTrail(color, seconds)
	local c = character()
	if not c then
		return
	end
	local tip = nil
	for _, descendant in c:GetDescendants() do
		if
			descendant:IsA("Attachment")
			and descendant.Name == "Tip"
			and descendant.Parent:IsA("BasePart")
		then
			tip = descendant
			break
		end
	end
	if not tip then
		return
	end
	local other = Instance.new("Attachment")
	other.Name = "FXTipTrail"
	other.CFrame = tip.CFrame * CFrame.new(0, 0.35, 0)
	other.Parent = tip.Parent
	local trail = Instance.new("Trail")
	trail.Attachment0 = tip
	trail.Attachment1 = other
	trail.Color = ColorSequence.new(WHITE, color)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Lifetime = 0.25
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = tip.Parent
	task.delay(seconds, function()
		trail:Destroy()
		other:Destroy()
	end)
end

-- ===== Câu cá =====
-- ===== Góc nhìn thứ nhất: rải mồi nền + gắn mồi vào móc =====
-- Thời lượng khớp thời gian chờ của server (Config.Fishing.*ActionTime) để chuỗi "chạm mặt nước" liền mạch.
local function actionTime(field, default)
	local fishing = Config.Fishing
	local value = fishing and fishing[field]
	return if type(value) == "number" and value > 0 then value else default
end

-- Mô hình mồi theo cấp (Giun Đất ... Mồi Hoàng Kim): danh sách khối { Shape, Size, Offset, Color, Neon }
local BAIT_SHAPES = {
	{ -- 1 giun đất: ba đốt hồng nâu cong
		{
			"Ball",
			Vector3.new(0.16, 0.16, 0.28),
			CFrame.new(0, 0, -0.18) * CFrame.Angles(0, 0.5, 0),
			Color3.fromRGB(200, 120, 110),
		},
		{ "Ball", Vector3.new(0.17, 0.17, 0.3), CFrame.new(0, 0, 0), Color3.fromRGB(185, 105, 95) },
		{
			"Ball",
			Vector3.new(0.15, 0.15, 0.26),
			CFrame.new(0.08, 0, 0.18) * CFrame.Angles(0, -0.6, 0),
			Color3.fromRGB(205, 130, 120),
		},
	},
	{ -- 2 dế mèn
		{ "Ball", Vector3.new(0.22, 0.18, 0.4), CFrame.new(0, 0, 0), Color3.fromRGB(70, 50, 30) },
		{
			"Block",
			Vector3.new(0.4, 0.03, 0.03),
			CFrame.new(0, -0.05, 0.08) * CFrame.Angles(0, 0, 0.4),
			Color3.fromRGB(50, 35, 20),
		},
	},
	{ -- 3 tôm tươi: thân cong cam + đuôi
		{ "Ball", Vector3.new(0.2, 0.2, 0.3), CFrame.new(0, 0, -0.12), Color3.fromRGB(245, 140, 90) },
		{
			"Ball",
			Vector3.new(0.17, 0.17, 0.26),
			CFrame.new(0, -0.06, 0.1) * CFrame.Angles(0.6, 0, 0),
			Color3.fromRGB(240, 120, 80),
		},
		{ "Block", Vector3.new(0.18, 0.03, 0.12), CFrame.new(0, -0.14, 0.24), Color3.fromRGB(250, 160, 110) },
	},
	{ -- 4 mực ống
		{ "Block", Vector3.new(0.16, 0.16, 0.36), CFrame.new(0, 0, 0), Color3.fromRGB(245, 235, 225) },
		{ "Block", Vector3.new(0.04, 0.04, 0.22), CFrame.new(-0.04, 0, 0.28), Color3.fromRGB(235, 200, 200) },
		{ "Block", Vector3.new(0.04, 0.04, 0.22), CFrame.new(0.04, 0, 0.28), Color3.fromRGB(235, 200, 200) },
	},
	{ -- 5 cá mồi bạc
		{ "Ball", Vector3.new(0.14, 0.2, 0.42), CFrame.new(0, 0, 0), Color3.fromRGB(205, 215, 225) },
		{ "Block", Vector3.new(0.03, 0.16, 0.12), CFrame.new(0, 0, 0.26), Color3.fromRGB(180, 190, 205) },
	},
	{ -- 6 cua biển: mai + hai càng
		{
			"Cylinder",
			Vector3.new(0.1, 0.34, 0.34),
			CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(230, 110, 60),
		},
		{ "Ball", Vector3.new(0.12, 0.1, 0.16), CFrame.new(-0.2, 0, -0.14), Color3.fromRGB(215, 90, 50) },
		{ "Ball", Vector3.new(0.12, 0.1, 0.16), CFrame.new(0.2, 0, -0.14), Color3.fromRGB(215, 90, 50) },
	},
	{ -- 7 sò huyết
		{ "Ball", Vector3.new(0.3, 0.16, 0.26), CFrame.new(0, 0, 0), Color3.fromRGB(120, 40, 45) },
	},
	{ -- 8 bạch tuộc con
		{ "Ball", Vector3.new(0.24, 0.24, 0.24), CFrame.new(0, 0.05, 0), Color3.fromRGB(150, 80, 170) },
		{
			"Block",
			Vector3.new(0.04, 0.2, 0.04),
			CFrame.new(-0.07, -0.12, 0) * CFrame.Angles(0, 0, 0.4),
			Color3.fromRGB(170, 100, 190),
		},
		{
			"Block",
			Vector3.new(0.04, 0.2, 0.04),
			CFrame.new(0.07, -0.12, 0) * CFrame.Angles(0, 0, -0.4),
			Color3.fromRGB(170, 100, 190),
		},
	},
	{ -- 9 mồi ngọc trai
		{ "Ball", Vector3.new(0.22, 0.22, 0.22), CFrame.new(0, 0, 0), Color3.fromRGB(250, 245, 255), true },
	},
	{ -- 10 mồi hoàng kim
		{ "Ball", Vector3.new(0.26, 0.22, 0.24), CFrame.new(0, 0, 0), Color3.fromRGB(255, 205, 70), true },
	},
}

local function buildBait(tier)
	local spec = BAIT_SHAPES[math.clamp(tier, 1, #BAIT_SHAPES)]
	local parts = {}
	for _, piece in spec do
		local shape = piece[1]
		local p = FXKit.part({
			Name = "Bait",
			Shape = Enum.PartType[shape],
			Size = piece[2],
			Color = piece[4],
			Material = if piece[5] then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		})
		table.insert(parts, { Part = p, Offset = piece[3] })
	end
	if tier >= 9 then
		local light = Instance.new("PointLight")
		light.Color = spec[1][4]
		light.Range = 4
		light.Brightness = 1.5
		light.Parent = parts[1].Part
	end
	return {
		Place = function(cf)
			for _, entry in parts do
				entry.Part.CFrame = cf * entry.Offset
			end
		end,
		Destroy = function()
			for _, entry in parts do
				entry.Part:Destroy()
			end
		end,
	}
end

-- CFrame bàn tay (R15: Hand; R6: đầu dưới cánh tay)
local function handCFrame(side)
	local hand = handPart(side)
	if not hand then
		local root = rootPart()
		return root and root.CFrame or CFrame.new()
	end
	if hand.Name == "Right Arm" or hand.Name == "Left Arm" then
		return hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, 0)
	end
	return hand.CFrame
end

local function feetFront(distance)
	local root = rootPart()
	if not root then
		return Vector3.zero
	end
	return root.Position - UP * (groundOffset() - 0.1) + root.CFrame.LookVector * (distance or 1.6)
end

function CharacterFX.onThrowGroundBait(waterPosition)
	local D = actionTime("GroundBaitActionTime", 1.5)
	local tScoop, tWind, tThrow = D * 0.3, D * 0.45, D * 0.52
	local alive = true
	-- Xô mồi nền ở tay trái + nắm mồi ở tay phải (chỉ phía mình)
	local bucket = FXKit.part({
		Name = "GroundBaitBucket",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.9, 1.1, 1.1),
		Color = Color3.fromRGB(60, 120, 200),
		Material = Enum.Material.SmoothPlastic,
	})
	local mash = FXKit.part({
		Name = "GroundBaitMash",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, 0.95, 0.95),
		Color = Color3.fromRGB(140, 100, 55),
		Material = Enum.Material.Sand,
	})
	local handful = FXKit.part({
		Name = "Handful",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.45,
		Color = Color3.fromRGB(150, 105, 55),
		Material = Enum.Material.Sand,
		Transparency = 1,
	})
	local leadBall = nil
	local function bucketCFrame()
		return CFrame.new(handCFrame("Left").Position + Vector3.new(0, -0.35, 0))
			* CFrame.Angles(0, 0, math.pi / 2)
	end
	FXKit.run(D, function(_, elapsed)
		bucket.CFrame = bucketCFrame()
		mash.CFrame = bucketCFrame() * CFrame.new(0.4, 0, 0)
		local inHand = elapsed > tScoop * 0.8 and elapsed < tThrow
		handful.Transparency = if inHand then 0 else 1
		handful.Position = handCFrame("Right").Position
	end, function()
		return alive
	end, function()
		bucket:Destroy()
		mash:Destroy()
		handful:Destroy()
	end)

	-- Góc nhìn thứ nhất: nhìn xuống xô -> ngẩng lên theo nắm mồi bay ra mặt nước
	local started = os.clock()
	FirstPerson.enter(function()
		local elapsed = os.clock() - started
		if elapsed < tWind then
			return bucket.Position + Vector3.new(0, 0.3, 0)
		elseif leadBall and leadBall.Parent then
			return leadBall.Position
		end
		return waterPosition or (handCFrame("Right").Position + rootPart().CFrame.LookVector * 10)
	end)
	FirstPerson.release(D + 0.15) -- gắn mồi ngay sau đó thì giữ nguyên góc nhìn

	playAction("ThrowGroundBait", {
		Duration = D,
		Keys = {
			-- Bốc mồi: tay trái nâng xô trước bụng, tay phải thọc vào xô
			{
				t = tScoop * 0.5,
				pose = {
					lArmFwd = 70,
					lArmOut = -18,
					lElbow = 60,
					rArmFwd = 55,
					rArmOut = -32,
					rElbow = 55,
					torsoBend = 14,
					neckNod = 30,
				},
				ease = "out",
			},
			{
				t = tScoop,
				pose = {
					lArmFwd = 70,
					lArmOut = -18,
					lElbow = 60,
					rArmFwd = 48,
					rArmOut = -34,
					rElbow = 40,
					torsoBend = 16,
					neckNod = 32,
				},
			},
			-- Lấy đà: tay phải vung ra sau vai, người xoay
			{
				t = tWind,
				pose = {
					lArmFwd = 45,
					lArmOut = 10,
					lElbow = 40,
					rArmFwd = 150,
					rArmOut = 20,
					rElbow = 95,
					torsoTurn = -22,
					torsoBend = -4,
				},
				ease = "out",
			},
			-- Ném + vung theo đà
			{
				t = tThrow,
				pose = { rArmFwd = 95, rElbow = 5, torsoTurn = 18, torsoBend = 12, lArmFwd = 20 },
				ease = "in",
			},
			{ t = D * 0.8, pose = { rArmFwd = 60, rElbow = 10, torsoTurn = 8, torsoBend = 6, lArmFwd = 15 } },
			{ t = D, pose = NEUTRAL },
		},
		Events = {
			{
				t = tThrow,
				fn = function()
					if not waterPosition then
						return
					end
					local from = handCFrame("Right").Position
					local rng = Random.new()
					local colors = {
						Color3.fromRGB(150, 105, 55),
						Color3.fromRGB(200, 165, 80),
						Color3.fromRGB(120, 85, 45),
					}
					local flight = math.max(0.35, D - tThrow - 0.25)
					for i = 1, 9 do
						local target = waterPosition
							+ Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
						local ball = FXKit.part({
							Name = "BaitBall",
							Shape = Enum.PartType.Ball,
							Size = Vector3.one * rng:NextNumber(0.35, 0.6),
							Position = from,
							Color = colors[(i % 3) + 1],
							Material = Enum.Material.Sand,
						})
						if i == 1 then
							leadBall = ball
						end
						local height = rng:NextNumber(5, 8)
						local seconds = flight * rng:NextNumber(0.9, 1.1)
						FXKit.run(
							seconds,
							function(a)
								ball.Position = FXKit.arc(from, target, height, a)
							end,
							nil,
							function()
								if i % 3 == 0 then
									FXKit.ring(target + UP * 0.05, 0.5, 4, Color3.fromRGB(220, 240, 255), 0.5)
								end
								ball:Destroy()
							end
						)
					end
					task.delay(flight, function()
						FXKit.crystalSplash(waterPosition, Color3.fromRGB(230, 245, 255), 6, 8)
					end)
				end,
			},
		},
	})
	task.delay(D + 0.2, function()
		alive = false
	end)
end

function CharacterFX.onAttachBait(baitId)
	local D = actionTime("AttachBaitActionTime", 1.4)
	local tier = tonumber(string.match(tostring(baitId or ""), "_(%d+)$")) or 1
	local tPick, tLift, tHook = D * 0.22, D * 0.38, D * 0.6
	local alive = true
	-- Hộp mồi dưới chân, móc câu ở tay trái, con mồi theo tay phải rồi nằm trên móc
	local tinPosition = feetFront(1.4)
	local tin = FXKit.part({
		Name = "BaitTin",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.5, 1, 1),
		CFrame = CFrame.new(tinPosition + UP * 0.25) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(170, 175, 180),
		Material = Enum.Material.Metal,
	})
	local soil = FXKit.part({
		Name = "BaitTinSoil",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.05, 0.85, 0.85),
		CFrame = CFrame.new(tinPosition + UP * 0.5) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(90, 65, 40),
		Material = Enum.Material.Ground,
	})
	local shank = FXKit.part({
		Name = "HookShank",
		Size = Vector3.new(0.05, 0.4, 0.05),
		Color = Color3.fromRGB(200, 205, 215),
		Material = Enum.Material.Metal,
	})
	local bend = FXKit.part({
		Name = "HookBend",
		Size = Vector3.new(0.05, 0.05, 0.2),
		Color = Color3.fromRGB(200, 205, 215),
		Material = Enum.Material.Metal,
	})
	local barb = FXKit.part({
		Name = "HookBarb",
		Size = Vector3.new(0.05, 0.16, 0.05),
		Color = Color3.fromRGB(200, 205, 215),
		Material = Enum.Material.Metal,
	})
	local line = FXKit.part({
		Name = "HookLine",
		Size = Vector3.new(0.03, 1.6, 0.03),
		Color = Color3.fromRGB(240, 240, 240),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.2,
	})
	local bait = buildBait(tier)
	local hooked = false
	local function hookCFrame()
		local root = rootPart()
		local facing = if root then root.CFrame - root.CFrame.Position else CFrame.new()
		return CFrame.new(handCFrame("Left").Position + UP * 0.25) * facing
	end
	FXKit.run(D, function(_, elapsed)
		local hookCF = hookCFrame()
		shank.CFrame = hookCF
		bend.CFrame = hookCF * CFrame.new(0, -0.2, -0.08)
		barb.CFrame = hookCF * CFrame.new(0, -0.13, -0.18)
		line.CFrame = hookCF * CFrame.new(0, 1, 0)
		if hooked then
			bait.Place(
				hookCF * CFrame.new(0, -0.1, -0.12) * CFrame.Angles(0, 0, math.sin(elapsed * 18) * 0.25)
			)
		elseif elapsed < tPick then
			bait.Place(CFrame.new(tinPosition + UP * 0.6) * CFrame.Angles(0, elapsed * 4, 0))
		else
			bait.Place(
				handCFrame("Right")
					* CFrame.new(0, -0.15, -0.1)
					* CFrame.Angles(0, math.sin(elapsed * 22) * 0.4, 0)
			)
		end
	end, function()
		return alive
	end, function()
		for _, part in { tin, soil, shank, bend, barb, line } do
			part:Destroy()
		end
		bait.Destroy()
	end)

	-- Góc nhìn thứ nhất: nhìn hộp mồi -> nhìn tay xỏ mồi vào móc
	local started = os.clock()
	FirstPerson.enter(function()
		if os.clock() - started < tPick then
			return tinPosition + UP * 0.3
		end
		return shank.Position + Vector3.new(0, -0.3, 0)
	end)
	-- Về góc thứ ba đúng lúc server thả câu (Config.Fishing.AttachBaitActionTime)
	FirstPerson.release(math.max(0, D - 0.35))

	playAction("AttachBait", {
		Duration = D,
		Keys = {
			-- Cúi bốc mồi trong hộp, tay trái giơ móc
			{
				t = tPick,
				pose = {
					lArmFwd = 72,
					lArmOut = -12,
					lElbow = 55,
					rArmFwd = 32,
					rArmOut = -10,
					rElbow = 20,
					torsoBend = 22,
					neckNod = 30,
					rootDrop = 0.25,
					rKnee = 18,
					lKnee = 18,
				},
				ease = "out",
			},
			-- Nhấc mồi lên ngang ngực
			{
				t = tLift,
				pose = {
					lArmFwd = 75,
					lArmOut = -18,
					lElbow = 60,
					rArmFwd = 70,
					rArmOut = -25,
					rElbow = 75,
					torsoBend = 10,
					neckNod = 28,
				},
			},
			-- Xỏ mồi vào móc (hai tay chụm lại, rung nhẹ)
			{
				t = tHook,
				pose = {
					lArmFwd = 76,
					lArmOut = -26,
					lElbow = 62,
					rArmFwd = 74,
					rArmOut = -36,
					rElbow = 80,
					torsoBend = 10,
					neckNod = 30,
				},
			},
			-- Giơ móc lên ngắm, tay phải hạ xuống
			{
				t = D * 0.82,
				pose = { lArmFwd = 95, lArmOut = -14, lElbow = 50, rArmFwd = 25, rElbow = 20, neckNod = 18 },
				ease = "out",
			},
			{ t = D, pose = NEUTRAL },
		},
		Events = {
			{
				t = tHook,
				fn = function()
					hooked = true
					FXKit.burst(shank.Position, {
						Color = ColorSequence.new(WHITE, rarityColor(tier)),
						Count = 8 + tier,
						Speed = NumberRange.new(2, 5),
						Spread = Vector2.new(180, 180),
						Acceleration = Vector3.new(0, 4, 0),
						LightEmission = 1,
						Size = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 0.2),
							NumberSequenceKeypoint.new(1, 0),
						}),
					})
				end,
			},
		},
	})
	task.delay(D + 0.1, function()
		alive = false
	end)
end

function CharacterFX.onCast(bobberPosition, inBubbles)
	-- Đang ở góc thứ nhất (gắn mồi xong) thì về góc thứ ba mượt
	FirstPerson.release(0)
	lastBobber = bobberPosition
	goIdleHold()
	playAction("Cast", {
		Duration = 0.8,
		Keys = {
			{
				t = 0.28,
				pose = {
					rArmFwd = 170,
					rArmOut = 10,
					rElbow = 50,
					lArmFwd = 30,
					lElbow = 30,
					torsoBend = -12,
					torsoTurn = -15,
					neckNod = -10,
					rLegFwd = -10,
					lLegFwd = 15,
				},
				ease = "out",
			},
			{
				t = 0.36,
				pose = {
					rArmFwd = 172,
					rArmOut = 10,
					rElbow = 55,
					lArmFwd = 30,
					lElbow = 30,
					torsoBend = -14,
					torsoTurn = -16,
					neckNod = -10,
					rLegFwd = -10,
					lLegFwd = 15,
				},
			},
			{
				t = 0.5,
				pose = {
					rArmFwd = 75,
					rElbow = 5,
					lArmFwd = 45,
					lArmOut = -20,
					torsoBend = 20,
					torsoTurn = 12,
					neckNod = 5,
					rLegFwd = 15,
					lLegFwd = -10,
					rKnee = 10,
				},
				ease = "in",
			},
			{ t = 0.8, pose = HOLD },
		},
		Events = {
			{
				t = 0.4,
				fn = function()
					rodTipTrail(Color3.fromRGB(200, 235, 255), 0.4)
				end,
			},
			{
				t = 0.65,
				fn = function()
					if bobberPosition then
						FXKit.ring(bobberPosition + UP * 0.05, 0.6, 4, WHITE, 0.5)
						if inBubbles then
							FXKit.burst(bobberPosition, {
								Color = ColorSequence.new(WHITE, Color3.fromRGB(170, 230, 255)),
								Count = 10,
								Speed = NumberRange.new(2, 5),
								Spread = Vector2.new(40, 40),
								Acceleration = Vector3.new(0, 2, 0),
								LightEmission = 0.8,
							})
						end
					end
				end,
			},
		},
	})
end

function CharacterFX.onReelCancel()
	reeling = false
	holding = false
	clearLoop()
	playAction("ReelCancel", {
		Duration = 0.6,
		Keys = {
			{
				t = 0.2,
				pose = { rArmFwd = 95, rElbow = 60, torsoBend = -8, lArmFwd = 40, lElbow = 40 },
				ease = "out",
			},
			{ t = 0.6, pose = NEUTRAL },
		},
	})
end

function CharacterFX.onBite(tier)
	FirstPerson.cancel()
	local color = rarityColor(tier)
	goIdleHold()
	playAction("Bite", {
		Duration = 0.55,
		Keys = {
			{
				t = 0.08,
				pose = {
					torsoBend = -18,
					rArmFwd = 85,
					rElbow = 40,
					lArmFwd = 60,
					lElbow = 60,
					neckNod = -12,
					rootDrop = -0.25,
				},
				ease = "out",
			},
			{
				t = 0.3,
				pose = {
					torsoBend = -10,
					rArmFwd = 70,
					rElbow = 45,
					lArmFwd = 55,
					lElbow = 60,
					rootDrop = 0.2,
					rKnee = 20,
					lKnee = 20,
				},
			},
			{ t = 0.55, pose = HOLD },
		},
	})
	local big = (tier or 1) >= 5
	headPopup(if big then "!!" else "!", color, 0.9, big)
	if lastBobber then
		FXKit.ring(lastBobber + UP * 0.05, 1, if big then 10 else 6, color, 0.5)
		if big then
			FXKit.crystalSplash(lastBobber, color, 5, 8)
		end
	end
end

function CharacterFX.setReeling(active)
	reeling = active == true
	if reeling then
		applyReelLoop()
	elseif Anim.stateName() == "Reel" or loopKey == "ReelPull" or loopKey == "ReelSlack" then
		holding = false
		goIdleHold()
	end
end

function CharacterFX.setHolding(isHolding)
	isHolding = isHolding == true
	if holding == isHolding then
		return
	end
	holding = isHolding
	applyReelLoop()
end

local RESULT_CLIPS = {
	Caught = {
		Key = "Caught",
		Duration = 1.3,
		Keys = {
			{
				t = 0.2,
				pose = {
					rArmFwd = 175,
					rArmOut = 10,
					rElbow = 10,
					lArmFwd = 165,
					lArmOut = 15,
					torsoBend = -10,
					neckNod = -15,
					rootDrop = -0.6,
				},
				ease = "out",
			},
			{
				t = 0.45,
				pose = {
					rArmFwd = 170,
					rArmOut = 15,
					lArmFwd = 160,
					lArmOut = 20,
					rootDrop = 0.25,
					rKnee = 25,
					lKnee = 25,
					neckNod = -10,
				},
			},
			{
				t = 0.7,
				pose = {
					rArmFwd = 175,
					rArmOut = 10,
					lArmFwd = 165,
					lArmOut = 15,
					rootDrop = -0.35,
					neckNod = -15,
				},
				ease = "out",
			},
			{ t = 1.0, pose = { rArmFwd = 160, rArmOut = 20, lArmFwd = 150, lArmOut = 25, neckNod = -8 } },
			{ t = 1.3, pose = NEUTRAL },
		},
	},
	Snapped = {
		Key = "Snapped",
		Duration = 1.1,
		Keys = {
			{
				t = 0.12,
				pose = {
					torsoBend = 35,
					rootBend = 8,
					rArmFwd = 100,
					rElbow = 10,
					lArmFwd = 80,
					lArmOut = 30,
					neckNod = 20,
					rLegFwd = -20,
					lLegFwd = 30,
					lKnee = 20,
				},
				ease = "out",
			},
			{
				t = 0.5,
				pose = {
					torsoBend = 28,
					rArmFwd = 20,
					lArmFwd = 10,
					rArmOut = 30,
					lArmOut = 30,
					neckNod = 35,
					rootDrop = 0.2,
				},
			},
			{ t = 1.1, pose = NEUTRAL },
		},
	},
	Escaped = {
		Key = "Escaped",
		Duration = 1.2,
		Keys = {
			{
				t = 0.3,
				pose = {
					torsoBend = 18,
					neckNod = 35,
					rArmFwd = 8,
					lArmFwd = 8,
					rootDrop = 0.15,
					rKnee = 8,
					lKnee = 8,
				},
			},
			{
				t = 0.9,
				pose = {
					torsoBend = 20,
					neckNod = 38,
					rArmFwd = 5,
					lArmFwd = 5,
					rootDrop = 0.18,
					rKnee = 10,
					lKnee = 10,
				},
			},
			{ t = 1.2, pose = NEUTRAL },
		},
	},
	Junk = {
		Key = "Escaped",
		Duration = 1.3,
		Keys = {
			{
				t = 0.3,
				pose = {
					neckNod = 25,
					neckTilt = 15,
					rArmFwd = 150,
					rArmOut = 20,
					rElbow = 130,
					torsoBend = 8,
				},
			},
			{
				t = 0.55,
				pose = {
					neckNod = 25,
					neckTilt = 15,
					rArmFwd = 150,
					rArmOut = 20,
					rElbow = 110,
					torsoBend = 8,
				},
			},
			{
				t = 0.8,
				pose = {
					neckNod = 28,
					neckTilt = 18,
					rArmFwd = 150,
					rArmOut = 20,
					rElbow = 130,
					torsoBend = 10,
				},
			},
			{ t = 1.3, pose = NEUTRAL },
		},
	},
	Exhausted = {
		Key = "Escaped",
		Duration = 1.4,
		Keys = {
			{
				t = 0.35,
				pose = {
					torsoBend = 35,
					rArmFwd = 50,
					rElbow = 10,
					lArmFwd = 50,
					lElbow = 10,
					neckNod = 15,
					rKnee = 25,
					lKnee = 25,
					rootDrop = 0.4,
				},
			},
			{
				t = 1.0,
				pose = {
					torsoBend = 30,
					rArmFwd = 48,
					rElbow = 10,
					lArmFwd = 48,
					lElbow = 10,
					neckNod = 10,
					rKnee = 22,
					lKnee = 22,
					rootDrop = 0.35,
				},
			},
			{ t = 1.4, pose = NEUTRAL },
		},
	},
}

function CharacterFX.onReelResult(reason, fish)
	reeling = false
	holding = false
	if reason == "Fight" then
		-- Cá phản kháng: giữ cần, sắp vào thế thủ (setFighting(true) sẽ gọi ngay sau)
		clearLoop()
		playAction("Bite", {
			Duration = 0.5,
			Keys = {
				{
					t = 0.15,
					pose = {
						torsoBend = -20,
						rArmFwd = 95,
						rElbow = 30,
						lArmFwd = 70,
						lElbow = 50,
						rootDrop = 0.3,
						rKnee = 25,
						lKnee = 25,
					},
				},
				{ t = 0.5, pose = STANCE },
			},
		})
		return
	end
	clearLoop()
	local definition = RESULT_CLIPS[reason]
	if not definition then
		return
	end
	local clip = {
		Duration = definition.Duration,
		Keys = definition.Keys,
		Events = {},
	}
	if reason == "Caught" then
		local color = rarityColor(fish and fish.Tier)
		table.insert(clip.Events, {
			t = 0.2,
			fn = function()
				confetti(headPosition() + UP * 2, color, 20 + (fish and fish.Tier or 1) * 4)
			end,
		})
	elseif reason == "Snapped" then
		table.insert(clip.Events, {
			t = 0.05,
			fn = function()
				FXKit.burst(handPosition("Right"), {
					Color = ColorSequence.new(WHITE, Color3.fromRGB(255, 200, 80)),
					Count = 14,
					Speed = NumberRange.new(8, 14),
					Spread = Vector2.new(180, 180),
					LightEmission = 1,
					Lifetime = NumberRange.new(0.2, 0.4),
				})
			end,
		})
	end
	playAction(definition.Key, clip)
end

-- ===== Giao tranh =====
function CharacterFX.setFighting(active)
	if active then
		FirstPerson.cancel()
	end
	fighting = active == true
	if fighting then
		reeling = false
		holding = false
		setLoop("Fight", "FightStance", stanceState)
	else
		clearLoop()
	end
end

function CharacterFX.onDodge(direction)
	local dir = if direction and direction < 0 then -1 else 1
	playAction(if dir < 0 then "Dodge_Left" else "Dodge_Right", {
		Duration = 0.34,
		Out = 0.15,
		Keys = {
			{
				t = 0.1,
				pose = Anim.add(STANCE, {
					rootSide = 16 * dir,
					torsoSide = 10 * dir,
					rLegOut = if dir > 0 then 14 else -6,
					lLegOut = if dir < 0 then 14 else -6,
					rootDrop = 0.15,
					rArmOut = 20,
					lArmOut = 20,
				}),
				ease = "out",
			},
			{ t = 0.34, pose = STANCE },
		},
	})
	local root = rootPart()
	if root then
		local feet = root.Position - UP * (groundOffset() - 0.2)
		FXKit.burst(feet, {
			Color = Color3.fromRGB(210, 200, 180),
			Count = 8,
			Speed = NumberRange.new(3, 6),
			Spread = Vector2.new(70, 70),
			LightEmission = 0,
			Acceleration = Vector3.new(0, -4, 0),
			Lifetime = NumberRange.new(0.3, 0.5),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.6),
				NumberSequenceKeypoint.new(1, 1.2),
			}),
		})
	end
end

function CharacterFX.onHit(_damage, unavoidable)
	local strength = if unavoidable then 1.5 else 1
	playAction("Hit", {
		Duration = 0.45,
		Out = 0.2,
		Keys = {
			{
				t = 0.06,
				pose = {
					torsoBend = -28 * strength,
					neckNod = -25,
					rArmOut = 45,
					lArmOut = 45,
					rArmFwd = 30,
					lArmFwd = 30,
					rootDrop = 0.2 * strength,
					rootBend = -6 * strength,
					rKnee = 15,
					lKnee = 15,
				},
				ease = "out",
			},
			{ t = 0.45, pose = if fighting then STANCE else NEUTRAL },
		},
	})
end

local SKILL_CLIPS = {
	RodStrike = {
		Duration = 0.45,
		Keys = {
			{
				t = 0.12,
				pose = { rArmFwd = 175, rElbow = 40, torsoBend = -10, torsoTurn = -10, lArmFwd = 30 },
				ease = "out",
			},
			{
				t = 0.24,
				pose = {
					rArmFwd = 60,
					rElbow = 0,
					torsoBend = 22,
					torsoTurn = 15,
					lArmFwd = 20,
					rLegFwd = 12,
				},
				ease = "in",
			},
			{ t = 0.45, pose = STANCE },
		},
	},
	Harpoon = {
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
	SecondWind = {
		Duration = 0.9,
		Keys = {
			{
				t = 0.25,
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
				t = 0.65,
				pose = {
					rArmOut = 115,
					lArmOut = 115,
					rArmFwd = 22,
					lArmFwd = 22,
					torsoBend = -16,
					neckNod = -28,
				},
			},
			{ t = 0.9, pose = STANCE },
		},
	},
}

-- Thế gồng sức (dùng chung cho kỹ năng có cutscene)
local POWER = {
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
}

function CharacterFX.onSkill(skillId, hasCutscene)
	if hasCutscene then
		local skill = SkillData.ById[skillId]
		local duration = math.max(0.8, skill and skill.Cutscene or 2)
		playAction("Skill_Cutscene", {
			Duration = duration,
			Shake = 2.5,
			Keys = {
				{ t = 0.2, pose = POWER, ease = "out" },
				{ t = duration - 0.3, pose = Anim.add(POWER, { rootDrop = 0.1, torsoBend = -4 }) },
				{ t = duration, pose = STANCE },
			},
		})
		local root = rootPart()
		if root then
			local feet = root.Position - UP * (groundOffset() - 0.15)
			FXKit.ring(feet, 2, 12, GOLD, 0.6, Enum.Material.Neon, 0.2)
			FXKit.burst(feet + UP * 0.5, {
				Color = ColorSequence.new(WHITE, GOLD),
				Count = 24,
				Speed = NumberRange.new(4, 10),
				Spread = Vector2.new(30, 30),
				Acceleration = Vector3.new(0, 6, 0),
				LightEmission = 1,
				Lifetime = NumberRange.new(0.6, 1.1),
			})
		end
		return
	end
	local definition = SKILL_CLIPS[skillId]
	if definition then
		playAction("Skill_" .. skillId, definition)
	end
end

function CharacterFX.onFightEnded(result)
	fighting = false
	local humanoid = Anim.humanoid()
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	if result == "Victory" then
		playAction("Victory", {
			Duration = 1.8,
			Events = {
				{
					t = 0.25,
					fn = function()
						confetti(headPosition() + UP * 2, GOLD, 45)
					end,
				},
			},
			Keys = {
				{
					t = 0.2,
					pose = {
						rArmFwd = 170,
						rArmOut = 25,
						lArmFwd = 170,
						lArmOut = 25,
						rootDrop = -0.7,
						torsoBend = -10,
						neckNod = -20,
					},
					ease = "out",
				},
				{
					t = 0.5,
					pose = {
						rArmFwd = 165,
						rArmOut = 30,
						lArmFwd = 165,
						lArmOut = 30,
						rootDrop = 0.3,
						rKnee = 30,
						lKnee = 30,
					},
				},
				{
					t = 0.75,
					pose = {
						rArmFwd = 172,
						rArmOut = 25,
						lArmFwd = 172,
						lArmOut = 25,
						rootDrop = -0.6,
						neckNod = -20,
					},
					ease = "out",
				},
				{
					t = 1.05,
					pose = { rArmFwd = 160, rArmOut = 35, lArmFwd = 160, lArmOut = 35, rootDrop = 0.1 },
				},
				{
					t = 1.5,
					pose = { rArmFwd = 165, rArmOut = 30, lArmFwd = 165, lArmOut = 30, neckNod = -12 },
				},
				{ t = 1.8, pose = NEUTRAL },
			},
		})
	elseif result == "Defeat" then
		playAction("Defeat", {
			Duration = 2.2,
			Keys = {
				{
					t = 0.4,
					pose = {
						rootDrop = 1.1,
						rLegFwd = 80,
						rKnee = 95,
						lLegFwd = -10,
						lKnee = 95,
						torsoBend = 25,
						neckNod = 30,
						rArmFwd = 10,
						lArmFwd = 10,
					},
					ease = "out",
				},
				{
					t = 1.9,
					pose = {
						rootDrop = 1.1,
						rLegFwd = 80,
						rKnee = 95,
						lLegFwd = -10,
						lKnee = 95,
						torsoBend = 30,
						neckNod = 38,
						rArmFwd = 5,
						lArmFwd = 5,
					},
				},
				{ t = 2.2, pose = NEUTRAL },
			},
		})
	elseif result == "Fled" or result == "Escaped" then
		playAction("Escaped", {
			Duration = 1.0,
			Keys = {
				{
					t = 0.25,
					pose = {
						rArmOut = 35,
						lArmOut = 35,
						rArmFwd = 20,
						lArmFwd = 20,
						rElbow = 90,
						lElbow = 90,
						neckTilt = 15,
						torsoBend = -4,
					},
					ease = "out",
				},
				{
					t = 0.7,
					pose = {
						rArmOut = 35,
						lArmOut = 35,
						rArmFwd = 22,
						lArmFwd = 22,
						rElbow = 85,
						lElbow = 85,
						neckTilt = 18,
					},
				},
				{ t = 1.0, pose = NEUTRAL },
			},
		})
	end
end

-- ===== Tập luyện =====
local training = nil -- { Id, Props = {Instance}, Connection }

local function weldToHand(part, side, offset)
	local hand = handPart(side)
	if not hand then
		part:Destroy()
		return false
	end
	local isArm = hand.Name == "Right Arm" or hand.Name == "Left Arm"
	local grip = if isArm then CFrame.new(0, -hand.Size.Y / 2, 0) else CFrame.new()
	part.Anchored = false
	part.Massless = true
	part.CFrame = hand.CFrame * grip * offset
	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = part
	weld.C0 = grip * offset
	weld.Parent = part
	part.Parent = character()
	return true
end

-- Thanh tạ hình ảnh (chỉ client) hàn vào tay phải; tâm thanh nằm giữa hai tay
local function buildBarbell()
	local isR15 = Anim.isR15()
	local halfSpan = if isR15 then 1.25 else 1.5
	local bar = FXKit.part({
		Name = "TrainingBarbell",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(7, 0.28, 0.28),
		Color = Color3.fromRGB(170, 175, 185),
		Material = Enum.Material.Metal,
	})
	local parts = { bar }
	for _, side in { -1, 1 } do
		for i, size in { 2.4, 1.8 } do
			local plate = FXKit.part({
				Name = "Plate",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.35, size, size),
				Color = if i == 1 then Color3.fromRGB(35, 35, 40) else Color3.fromRGB(200, 50, 45),
				Material = Enum.Material.SmoothPlastic,
			})
			plate.CFrame = bar.CFrame * CFrame.new(side * (2.7 + (i - 1) * 0.36), 0, 0)
			table.insert(parts, plate)
		end
	end
	if not weldToHand(bar, "Right", CFrame.new(-halfSpan, 0, 0)) then
		for _, p in parts do
			p:Destroy()
		end
		return {}
	end
	for index = 2, #parts do
		local plate = parts[index]
		local offset = plate.CFrame
		plate.CFrame = bar.CFrame * offset
		plate.Anchored = false
		plate.Massless = true
		local weld = Instance.new("Weld")
		weld.Part0 = bar
		weld.Part1 = plate
		weld.C0 = offset
		weld.Parent = plate
		plate.Parent = bar.Parent
	end
	return parts
end

local function gymState(t)
	local p = (t % 2.4) / 2.4
	local lift = 0.5 - 0.5 * math.cos(p * math.pi * 2)
	return {
		rArmFwd = 100 + 75 * lift,
		rArmOut = 12,
		rElbow = 5 + 100 * (1 - lift),
		lArmFwd = 100 + 75 * lift,
		lArmOut = 12,
		lElbow = 5 + 100 * (1 - lift),
		torsoBend = -4 * lift,
		rKnee = 20 * (1 - lift),
		lKnee = 20 * (1 - lift),
		rLegOut = 8,
		lLegOut = 8,
		rootDrop = 0.3 * (1 - lift),
		neckNod = -8 * lift,
	}
end

local DOJO_PERIOD = 1.0
local function punchPulse(x)
	-- 0..1 trong nửa chu kỳ: duỗi nhanh, thu về chậm hơn
	if x <= 0 or x >= 1 then
		return 0
	end
	if x < 0.3 then
		return math.sin(x / 0.3 * math.pi / 2)
	end
	return 0.5 + 0.5 * math.cos((x - 0.3) / 0.7 * math.pi)
end

local function dojoState(t)
	local p = (t % DOJO_PERIOD) / DOJO_PERIOD
	local right = punchPulse(p * 2)
	local left = punchPulse(p * 2 - 1)
	return {
		rArmFwd = 75 + 15 * right,
		rArmOut = -8 - 4 * right,
		rElbow = 115 * (1 - right),
		lArmFwd = 75 + 15 * left,
		lArmOut = -8 - 4 * left,
		lElbow = 115 * (1 - left),
		torsoTurn = 20 * right - 20 * left,
		torsoBend = 6,
		rLegFwd = -15,
		lLegFwd = 18,
		rKnee = 22,
		lKnee = 15,
		rLegOut = 8,
		lLegOut = 8,
		rootDrop = 0.3,
		neckNod = -3,
	}
end

local function hipHeight()
	local humanoid = Anim.humanoid()
	return if humanoid and humanoid.HipHeight > 0.5 then humanoid.HipHeight else 2
end

local function meditationState(t)
	local breath = math.sin(t * 1.2)
	local pose
	if Anim.isR15() then
		-- Ngồi quỳ (seiza): đùi ra trước, cẳng chân gập dưới đùi, hai tay đặt lên gối
		pose = {
			rLegFwd = 92,
			lLegFwd = 92,
			rLegOut = 8,
			lLegOut = 8,
			rKnee = 165,
			lKnee = 165,
			rootDrop = hipHeight() * 0.67,
			rArmFwd = 38,
			rArmOut = 10,
			rElbow = 45,
			lArmFwd = 38,
			lArmOut = 10,
			lElbow = 45,
		}
	else
		-- R6 không gập gối: ngồi duỗi chân, tay đặt lên đùi
		pose = {
			rLegFwd = 90,
			lLegFwd = 90,
			rLegOut = 6,
			lLegOut = 6,
			rootDrop = 1.5,
			rArmFwd = 40,
			rArmOut = 8,
			lArmFwd = 40,
			lArmOut = 8,
		}
	end
	pose.torsoBend = 2 + breath * 2
	pose.neckNod = 10 + breath * 1.5
	pose.rootDrop += breath * 0.03
	return pose
end

local function stopTraining()
	if not training then
		return
	end
	local current = training
	training = nil
	if current.Connection then
		current.Connection:Disconnect()
	end
	for _, instance in current.Props do
		instance:Destroy()
	end
	clearLoop()
end

-- Dịch chuyển nhanh (TeleportController gọi lúc màn đen sắp mở): vòng nước + bọt + cột sáng, tiếp đất thủ thế
function CharacterFX.onTeleport(_destination)
	local c = character()
	local root = c and c:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local feet = root.Position - Vector3.new(0, 2.9, 0)
	local water = Color3.fromRGB(120, 210, 255)
	FXKit.ring(feet + Vector3.new(0, 0.1, 0), 1, 14, water, 0.6)
	FXKit.ring(feet + Vector3.new(0, 0.15, 0), 1, 8, Color3.fromRGB(240, 250, 255), 0.45)
	FXKit.crystalSplash(feet, water, 8, 10)
	local column = FXKit.part({
		Name = "TeleportColumn",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 3, 3),
		CFrame = CFrame.new(feet + Vector3.new(0, 4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = water,
		Transparency = 0.35,
	})
	FXKit.tween(column, 0.5, { Size = Vector3.new(12, 0.4, 0.4), Transparency = 1 })
	Debris:AddItem(column, 0.6)
	FXKit.burst(feet + Vector3.new(0, 1, 0), {
		Color = water,
		Count = 14,
		Speed = NumberRange.new(6, 12),
		Lifetime = NumberRange.new(0.5, 0.8),
		Acceleration = Vector3.new(0, 6, 0),
	})
	FXKit.flashCharacter(c, water, 0.35)
	playAction("Teleport", {
		Duration = 0.7,
		Keys = {
			{
				t = 0.12,
				pose = {
					rootDrop = 0.9,
					rKnee = 55,
					lKnee = 55,
					torsoBend = 25,
					rArmOut = 35,
					lArmOut = 35,
					neckNod = 10,
				},
				ease = "out",
			},
			{
				t = 0.4,
				pose = {
					rootDrop = 0.1,
					rArmOut = 60,
					lArmOut = 60,
					rArmFwd = 20,
					lArmFwd = 20,
					neckNod = -8,
				},
			},
			{ t = 0.7, pose = NEUTRAL },
		},
	})
end

-- Thở phào nhẹ nhõm (cutscene đi cầu): vươn vai, ngửa mặt, xoa bụng
function CharacterFX.onRelief()
	playAction("Teleport", {
		Duration = 1.3,
		Keys = {
			{
				t = 0.35,
				pose = {
					rArmFwd = 170,
					lArmFwd = 170,
					rArmOut = 20,
					lArmOut = 20,
					torsoBend = -12,
					neckNod = -20,
				},
				ease = "out",
			},
			{
				t = 0.8,
				pose = { rArmFwd = 30, rElbow = 70, lArmFwd = 30, lElbow = 70, torsoBend = 6, neckNod = 6 },
			},
			{ t = 1.3, pose = NEUTRAL },
		},
	})
end

-- Đòn diện rộng không né được (CombatFX gọi lúc cá gồng đòn): khuỵu thấp, hai tay bắt chéo che mặt, run nhẹ
function CharacterFX.onBrace(duration)
	local hold = math.max(0.3, (duration or 1.5) - 0.15)
	local brace = {
		rLegOut = 22,
		lLegOut = 22,
		rKnee = 40,
		lKnee = 40,
		rootDrop = 0.7,
		torsoBend = 22,
		rArmFwd = 95,
		rArmOut = -25,
		rElbow = 95,
		lArmFwd = 95,
		lArmOut = -25,
		lElbow = 95,
		neckNod = 18,
	}
	playAction("Brace", {
		Duration = hold + 0.15,
		Keys = {
			{ t = 0.18, pose = brace, ease = "out" },
			{ t = hold * 0.5, pose = Anim.add(brace, { torsoBend = 2, rootDrop = 0.05 }) },
			{ t = hold, pose = Anim.add(brace, { torsoBend = -2, rootDrop = -0.05 }) },
			{ t = hold + 0.15, pose = if fighting then STANCE else NEUTRAL },
		},
	})
end

function CharacterFX.setTraining(facilityId)
	if training and training.Id == facilityId then
		return
	end
	stopTraining()
	if facilityId ~= "Gym" and facilityId ~= "Dojo" and facilityId ~= "Meditation" then
		return
	end
	local root = rootPart()
	if not root then
		return
	end
	local session = { Id = facilityId, Props = {}, Start = os.clock() }
	training = session

	if facilityId == "Gym" then
		setLoop("Train", "Train_Gym", gymState)
		for _, part in buildBarbell() do
			table.insert(session.Props, part)
		end
		local lastRep = 0
		session.Connection = RunService.Heartbeat:Connect(function()
			local rep = math.floor((os.clock() - session.Start) / 2.4)
			if rep ~= lastRep then
				lastRep = rep
				if rep % 2 == 0 then
					-- Giọt mồ hôi bắn ra
					FXKit.burst(headPosition(), {
						Color = Color3.fromRGB(200, 235, 255),
						Count = 4,
						Speed = NumberRange.new(3, 5),
						Spread = Vector2.new(60, 60),
						LightEmission = 0.3,
						Lifetime = NumberRange.new(0.4, 0.6),
						Size = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 0.2),
							NumberSequenceKeypoint.new(1, 0.1),
						}),
					})
				end
			end
		end)
	elseif facilityId == "Dojo" then
		setLoop("Train", "Train_Dojo", dojoState)
		local lastPunch = -1
		session.Connection = RunService.Heartbeat:Connect(function()
			local t = os.clock() - session.Start
			-- Tay duỗi hết ở 30% mỗi nửa chu kỳ
			local punch = math.floor((t - DOJO_PERIOD * 0.15) / (DOJO_PERIOD / 2))
			if punch ~= lastPunch and punch >= 0 then
				lastPunch = punch
				local side = if punch % 2 == 0 then "Right" else "Left"
				local r = rootPart()
				local forward = r and r.CFrame.LookVector or Vector3.zero
				FXKit.burst(handPosition(side) + forward * 0.6, {
					Color = ColorSequence.new(WHITE, Color3.fromRGB(255, 220, 160)),
					Count = 6,
					Speed = NumberRange.new(4, 8),
					Spread = Vector2.new(50, 50),
					Direction = Enum.NormalId.Front,
					Acceleration = Vector3.zero,
					LightEmission = 0.8,
					Lifetime = NumberRange.new(0.15, 0.3),
				})
			end
		end)
	else
		setLoop("Train", "Train_Meditation", meditationState)
		-- Hạt sáng bay lên quanh người + vòng sáng dưới đất
		local attachment = Instance.new("Attachment")
		attachment.Name = "MeditationAura"
		attachment.Parent = root
		local motes = Instance.new("ParticleEmitter")
		motes.Color = ColorSequence.new(Color3.fromRGB(255, 235, 170), Color3.fromRGB(150, 230, 255))
		motes.LightEmission = 1
		motes.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.25),
			NumberSequenceKeypoint.new(1, 0),
		})
		motes.Transparency = NumberSequence.new(0.2, 1)
		motes.Lifetime = NumberRange.new(1.5, 2.5)
		motes.Speed = NumberRange.new(0.5, 1.5)
		motes.SpreadAngle = Vector2.new(180, 180)
		motes.Acceleration = Vector3.new(0, 1.2, 0)
		motes.Drag = 1
		motes.Rate = 10
		motes.Parent = attachment
		table.insert(session.Props, attachment)
		local ring =
			FXKit.disc(root.Position, 6, Color3.fromRGB(170, 220, 255), 0.6, Enum.Material.ForceField, 0.1)
		ring.Name = "MeditationRing"
		table.insert(session.Props, ring)
		session.Connection = RunService.RenderStepped:Connect(function()
			local r = rootPart()
			if not r then
				return
			end
			local t = os.clock() - session.Start
			local d = 6 + math.sin(t * 1.2) * 0.4
			ring.Size = Vector3.new(0.1, d, d)
			ring.CFrame = FXKit.flatCFrame(r.Position - UP * (groundOffset() - 0.08), t * 0.4)
		end)
	end
end

-- context: bảng chung của client (context.Gui, context.<TênController>)
function CharacterFX.init(_context)
	Anim.start()
	Anim.onCharacterChanged(function()
		-- Nhân vật mới: track cũ thuộc Animator cũ, trạng thái cũ không còn ý nghĩa
		table.clear(tracks)
		loopTrack = nil
		loopKey = nil
		reeling = false
		holding = false
		fighting = false
		if training then
			local current = training
			training = nil
			if current.Connection then
				current.Connection:Disconnect()
			end
			for _, instance in current.Props do
				instance:Destroy()
			end
		end
	end)
end

return CharacterFX
