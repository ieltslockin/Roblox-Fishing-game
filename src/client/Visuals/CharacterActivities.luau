-- CharacterActivities (HÌNH ẢNH — phần của phiên đồ họa): hoạt ảnh CHẾ TẠO, MỔ CÁ và TẬP LUYỆN cho MỌI nhân vật.
-- Điều khiển bằng attribute server đặt trên Model nhân vật (được sao chép tới mọi client):
--   CraftAction      = "Craft" | "Gut" trong Config.Crafting.ActionTime / GutActionTime giây, rồi về nil
--   CraftItem        = Id vật phẩm làm ra (mồi câu / mồi nền / nguyên liệu)
--   TrainingFacility = "Gym" | "Dojo" | "Meditation" khi đang tập (nil khi không)
-- Mỗi client tự dựng tư thế (ProceduralAnim), đạo cụ và hiệu ứng cho từng nhân vật nó thấy -> ai cũng thấy.
-- Nhân vật di chuyển -> dừng ngay, gỡ hết đạo cụ; đứng yên lại mà vẫn đang tập -> tập tiếp.
-- Đạo cụ được đặt bằng động học thuận (Rig:solve) nên khớp tay/chân với mọi kích cỡ rig R15 / R6.
-- Người chơi này: CharacterFX.setTraining (TrainingController) vẫn bật được tập luyện khi chưa có attribute.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local ItemData = require(Shared.ItemData)
local Rarities = require(Shared.Rarities)
local Locale = require(Shared.Locale)

local FXKit = require(script.Parent:WaitForChild("FXKit"))
local Anim = require(script.Parent:WaitForChild("ProceduralAnim"))
local BaitModels = require(script.Parent:WaitForChild("BaitModels"))

local Activities = {}

local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)
local rad = math.rad

local VIEW_DISTANCE = 160 -- nhân vật người khác ở xa hơn thì không dựng
local RESUME_DELAY = 0.35 -- đứng yên bao lâu thì tập tiếp
local DUMMY_REACH = 7 -- mộc nhân trong tầm này thì quay mặt vào và tóe lửa trên mộc nhân
local TRAINING = { Gym = true, Dojo = true, Meditation = true }
local CRAFT = { Craft = true, Gut = true }
local ANIMATION_KEY = {
	Gym = "Train_Gym",
	Dojo = "Train_Dojo",
	Meditation = "Train_Meditation",
	Craft = "Craft",
	Gut = "Gut",
}

local WOOD = Color3.fromRGB(150, 100, 55)
local WOOD_LIGHT = Color3.fromRGB(215, 180, 130)
local MUD = Color3.fromRGB(120, 90, 55)
local FLESH = Color3.fromRGB(240, 150, 130)
local WATER = Color3.fromRGB(200, 232, 255)

local player = Players.LocalPlayer
local hooks = {} -- CharacterFX: hasAnimation(key), setLoop(name, key, fn), clearLoop(name)
local watched = {} -- [character] = watch
local localFacility = nil
local started = false
local BUILDERS = {}

-- ===== Tiện ích =====
local function craftTime(kind)
	local crafting = Config.Crafting
	local value = crafting and crafting[if kind == "Gut" then "GutActionTime" else "ActionTime"]
	if type(value) == "number" and value > 0 then
		return value
	end
	return if kind == "Gut" then 1.6 else 2.2
end

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function with(base, extra)
	local pose = Anim.copy(base)
	for field, value in extra do
		pose[field] = value
	end
	return pose
end

-- Chuỗi khung lặp: keys = { { giây, tư thế }, ... }; khung cuối = độ dài chu kỳ (nên trùng khung đầu)
local function sampleLoop(keys, t)
	local period = keys[#keys][1]
	t %= period
	for index = 2, #keys do
		local key = keys[index]
		if t <= key[1] then
			local prev = keys[index - 1]
			local span = key[1] - prev[1]
			return Anim.lerp(prev[2], key[2], smooth(if span > 0 then (t - prev[1]) / span else 1))
		end
	end
	return Anim.copy(keys[#keys][2])
end

-- Các mốc (trong chu kỳ) vừa đi qua giữa hai thời điểm
local function crossed(from, to, period, marks)
	local hits = {}
	if to <= from then
		return hits
	end
	for _, mark in marks do
		local at = if type(mark) == "table" then mark[1] else mark
		local k = math.floor((to - at) / period)
		if k >= 0 and at + k * period > from then
			table.insert(hits, mark)
		end
	end
	return hits
end

local function rarityColor(tier)
	local rarity = Rarities[math.clamp(tier or 1, 1, #Rarities)]
	return rarity and rarity.Color or WHITE
end

local function itemTier(itemId)
	local item = itemId and ItemData.ById[itemId]
	return math.clamp(item and item.Tier or 1, 1, #Rarities), item
end

local function handName(rig, side)
	return if rig.IsR15 then side .. "Hand" else side .. " Arm"
end

local function footName(rig, side)
	return if rig.IsR15 then side .. "Foot" else side .. " Leg"
end

-- Điểm cầm trong hệ trục của part bàn tay (R6: đầu dưới cánh tay)
local function gripOffset(part)
	if part.Name == "Right Arm" or part.Name == "Left Arm" then
		return CFrame.new(0, -part.Size.Y / 2 + 0.15, 0)
	end
	return CFrame.new(0, -0.05, 0)
end

-- Bàn tay ở tư thế `pose`: (CFrame part, CFrame điểm cầm, part) trong hệ trục HumanoidRootPart
local function solveHand(rig, pose, side)
	local name = handName(rig, side)
	local part = rig.Character:FindFirstChild(name)
	local cf = part and rig:solve(pose, name)
	if not cf then
		return nil
	end
	return cf, cf * gripOffset(part), part
end

-- Đầu mút (bàn tay / bàn chân) ở tư thế `pose`, hệ trục HumanoidRootPart
local function solveTip(rig, pose, name)
	local part = rig.Character:FindFirstChild(name)
	local cf = part and rig:solve(pose, name)
	if not cf then
		return nil
	end
	if name == "Right Arm" or name == "Left Arm" or name == "Right Leg" or name == "Left Leg" then
		return (cf * CFrame.new(0, -part.Size.Y / 2, 0)).Position
	end
	return cf.Position
end

-- Từ tâm HumanoidRootPart xuống mặt đất
local function groundOffset(rig, root)
	if rig.IsR15 then
		return rig.Humanoid.HipHeight + root.Size.Y / 2
	end
	return root.Size.Y / 2 + 2
end

-- Điểm thấp nhất của các part ở tư thế `pose` (hệ trục HumanoidRootPart)
local function lowestPoint(rig, pose, names)
	local low = math.huge
	for _, name in names do
		local part = rig.Character:FindFirstChild(name)
		local cf = part and rig:solve(pose, name)
		if cf then
			local size = part.Size
			local half = math.abs(cf.RightVector.Y) * size.X / 2
				+ math.abs(cf.UpVector.Y) * size.Y / 2
				+ math.abs(cf.LookVector.Y) * size.Z / 2
			low = math.min(low, cf.Position.Y - half)
		end
	end
	return if low == math.huge then nil else low
end

local function prop(session, props)
	local part = FXKit.part(props)
	table.insert(session.Props, part)
	return part
end

local function spindle(session, props)
	local part = FXKit.spindle(props)
	table.insert(session.Props, part)
	return part
end

-- Hàn part vào `to` (đạo cụ đi theo tay / thân)
local function attach(part, to, c0)
	part.Anchored = false
	part.Massless = true
	part.CFrame = to.CFrame * c0
	local weld = Instance.new("Weld")
	weld.Part0 = to
	weld.Part1 = part
	weld.C0 = c0
	weld.Parent = part
	return part
end

local function sparkles(parent, color, rate)
	local attachment = Instance.new("Attachment")
	attachment.Parent = parent
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(WHITE, color)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.18),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = NumberRange.new(0.5, 1)
	emitter.Speed = NumberRange.new(1, 2.5)
	emitter.SpreadAngle = Vector2.new(40, 40)
	emitter.Acceleration = Vector3.new(0, 1.5, 0)
	emitter.Drag = 2
	emitter.Rate = rate or 8
	emitter.Parent = attachment
	return emitter
end

-- Chữ nổi "+ Tên vật phẩm"
local function floatLabel(position, text, color)
	local anchor =
		FXKit.part({ Name = "ItemLabel", Size = Vector3.one * 0.2, Position = position, Transparency = 1 })
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(240, 42)
	gui.StudsOffset = Vector3.new(0, 1.2, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 90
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
	stroke.Thickness = 3
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 0.15
	stroke.Parent = label
	FXKit.tween(anchor, 1.4, { Position = position + UP * 1.1 })
	task.delay(0.95, function()
		FXKit.tween(label, 0.4, { TextTransparency = 1 })
		FXKit.tween(stroke, 0.4, { Transparency = 1 })
	end)
	Debris:AddItem(anchor, 1.45)
end

-- Mô hình vật phẩm bật lên: mồi câu (mô hình mồi), mồi nền (nắm mồi + vành sáng), nguyên liệu (miếng phi lê + tinh thể)
local function buildItemModel(item, tier, color)
	if item and item.Type == "Bait" then
		return BaitModels.build(tier, 2.6)
	end
	local parts, offsets = {}, {}
	local function add(part, offset)
		table.insert(parts, part)
		table.insert(offsets, offset)
	end
	if item and item.Type == "GroundBait" then
		add(
			FXKit.spindle({
				Name = "MashBall",
				Size = Vector3.one * 0.95,
				Color = MUD:Lerp(color, 0.35),
				Material = Enum.Material.Sand,
			}),
			CFrame.identity
		)
		add(
			FXKit.part({
				Name = "Band",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.1, 1.15, 1.15),
				Color = color,
				Transparency = 0.25,
			}),
			CFrame.Angles(0, 0, rad(90))
		)
	else
		add(
			FXKit.spindle({
				Name = "Fillet",
				Size = Vector3.new(0.95, 0.45, 0.65),
				Color = FLESH,
				Material = Enum.Material.SmoothPlastic,
			}),
			CFrame.identity
		)
		add(
			FXKit.spindle({
				Name = "Skin",
				Size = Vector3.new(0.9, 0.18, 0.62),
				Color = Color3.fromRGB(190, 200, 210):Lerp(color, 0.35),
				Material = Enum.Material.SmoothPlastic,
			}),
			CFrame.new(0, 0.17, 0)
		)
		add(
			FXKit.part({ Name = "Shard", Size = Vector3.one * 0.3, Color = color }),
			CFrame.new(0.2, 0.34, 0) * CFrame.Angles(rad(45), rad(45), 0)
		)
	end
	return {
		Parts = parts,
		Place = function(cf)
			for index, part in parts do
				part.CFrame = cf * offsets[index]
			end
		end,
		Destroy = function()
			for _, part in parts do
				part:Destroy()
			end
		end,
	}
end

-- Vật phẩm làm xong bật lên trên đầu theo màu độ hiếm, hiện tên rồi bay vào người
local function popItem(character, origin, itemId)
	local tier, item = itemTier(itemId)
	local color = rarityColor(tier)
	local model = buildItemModel(item, tier, color)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 7
	light.Brightness = 1.6
	light.Parent = model.Parts[1]
	local base = {}
	for index, part in model.Parts do
		base[index] = part.Transparency
	end
	local head = character:FindFirstChild("Head")
	local apex = (if head then head.Position else origin + UP * 3) + UP * 2.3
	model.Place(CFrame.new(origin))

	local flash = FXKit.part({
		Name = "PopFlash",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.6,
		Position = origin,
		Color = color,
		Transparency = 0.2,
	})
	FXKit.tween(flash, 0.25, { Size = Vector3.one * 2.4, Transparency = 1 })
	Debris:AddItem(flash, 0.3)
	FXKit.burst(origin, {
		Color = ColorSequence.new(WHITE, color),
		Count = 14,
		Speed = NumberRange.new(4, 9),
		Spread = Vector2.new(35, 35),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.3, 0.6),
		Acceleration = Vector3.new(0, -12, 0),
		Size = NumberSequence.new(0.25, 0),
	})

	local shown = false
	FXKit.run(
		1.75,
		function(_, elapsed)
			local position
			if elapsed < 0.45 then
				local a = FXKit.easeOut(elapsed / 0.45)
				position = origin:Lerp(apex, a) + UP * math.sin(a * math.pi) * 0.8
			elseif elapsed < 1.25 then
				if not shown then
					shown = true
					FXKit.ring(apex - UP * 0.2, 0.6, 4.2, color, 0.45)
					FXKit.burst(apex, {
						Color = ColorSequence.new(WHITE, color),
						Count = 18,
						Speed = NumberRange.new(3, 7),
						Spread = Vector2.new(180, 180),
						LightEmission = 1,
						Lifetime = NumberRange.new(0.4, 0.8),
						Acceleration = Vector3.zero,
						Drag = 3,
						Size = NumberSequence.new(0.3, 0),
					})
					local name = if item then Locale.N(item) else tostring(itemId or "?")
					floatLabel(apex, "+ " .. name, color)
				end
				position = apex + UP * math.sin((elapsed - 0.45) * 4) * 0.12
			else
				local torso = character.Parent
					and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso"))
				local a = FXKit.easeIn((elapsed - 1.25) / 0.5)
				position = apex:Lerp(if torso then torso.Position else apex, a)
				for index, part in model.Parts do
					part.Transparency = base[index] + (1 - base[index]) * a * 0.85
				end
			end
			model.Place(CFrame.new(position) * CFrame.Angles(0.35, elapsed * 4, 0))
		end,
		nil,
		function()
			model.Destroy()
		end
	)
end

-- ===== Tư thế: phòng tập (tạ tay) =====
local HANG = {
	rArmFwd = 6,
	rArmOut = 8,
	rElbow = 14,
	lArmFwd = 6,
	lArmOut = 8,
	lElbow = 14,
	rLegOut = 6,
	lLegOut = 6,
	rKnee = 6,
	lKnee = 6,
	rootDrop = 0.06,
}
local CURL_R = with(HANG, { rArmFwd = 22, rElbow = 138, torsoSide = -3, neckNod = 6 })
local CURL_L = with(HANG, { lArmFwd = 22, lElbow = 138, torsoSide = 3, neckNod = 6 })
local RACK = with(HANG, {
	rArmFwd = 96,
	rArmOut = 16,
	rElbow = 132,
	lArmFwd = 96,
	lArmOut = 16,
	lElbow = 132,
	rKnee = 10,
	lKnee = 10,
	rootDrop = 0.12,
})
local PRESS = with(HANG, {
	rArmFwd = 172,
	rArmOut = 12,
	rElbow = 6,
	lArmFwd = 172,
	lArmOut = 12,
	lElbow = 6,
	torsoBend = -3,
	neckNod = -10,
})
local GYM_KEYS = {
	{ 0, HANG },
	{ 0.45, CURL_R },
	{ 0.65, CURL_R },
	{ 1.1, HANG },
	{ 1.55, CURL_L },
	{ 1.75, CURL_L },
	{ 2.2, HANG },
	{ 2.65, CURL_R },
	{ 2.85, CURL_R },
	{ 3.3, HANG },
	{ 3.75, CURL_L },
	{ 3.95, CURL_L },
	{ 4.4, HANG },
	{ 4.9, RACK },
	{ 5.45, PRESS },
	{ 5.75, PRESS },
	{ 6.25, RACK },
	{ 6.8, PRESS },
	{ 7.1, PRESS },
	{ 7.6, RACK },
	{ 8.2, HANG },
}
local GYM_PERIOD = GYM_KEYS[#GYM_KEYS][1]
local GYM_SWEAT = { 0.6, 1.7, 2.8, 3.9, 5.6, 6.95 }

local function dumbbell(session, hand)
	local handle = prop(session, {
		Name = "Dumbbell",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.05, 0.2, 0.2),
		Color = Color3.fromRGB(180, 185, 195),
		Material = Enum.Material.Metal,
	})
	attach(handle, hand, gripOffset(hand))
	for _, side in { -1, 1 } do
		local plate = prop(session, {
			Name = "Plate",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.28, 0.8, 0.8),
			Color = Color3.fromRGB(38, 40, 46),
			Material = Enum.Material.SmoothPlastic,
		})
		attach(plate, handle, CFrame.new(side * 0.42, 0, 0))
		local rim = prop(session, {
			Name = "PlateRim",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.06, 0.84, 0.84),
			Color = Color3.fromRGB(205, 55, 45),
			Material = Enum.Material.SmoothPlastic,
		})
		attach(rim, handle, CFrame.new(side * 0.58, 0, 0))
	end
end

function BUILDERS.Gym(session)
	local character = session.Character
	for _, side in { "Right", "Left" } do
		local hand = character:FindFirstChild(handName(session.Rig, side))
		if hand then
			dumbbell(session, hand)
		end
	end
	session.Pose = function(t)
		local pose = sampleLoop(GYM_KEYS, t)
		pose.torsoBend += math.sin(t * 2.2) * 1.2
		return pose
	end
	local last = 0
	session.Update = function(_, t)
		if #crossed(last, t, GYM_PERIOD, GYM_SWEAT) > 0 then
			local head = character:FindFirstChild("Head")
			if head then
				FXKit.burst(head.Position + UP * 0.3, {
					Color = WATER,
					Count = 5,
					Speed = NumberRange.new(3, 5),
					Spread = Vector2.new(60, 60),
					LightEmission = 0.3,
					Lifetime = NumberRange.new(0.4, 0.6),
					Size = NumberSequence.new(0.2, 0.08),
				})
			end
		end
		last = t
	end
end

-- ===== Tư thế: võ đường (đấm + đá vào mộc nhân) =====
local STANCE = {
	rArmFwd = 70,
	rArmOut = -12,
	rElbow = 118,
	lArmFwd = 78,
	lArmOut = -10,
	lElbow = 112,
	torsoTurn = 14,
	torsoBend = 5,
	lLegFwd = 20,
	rLegFwd = -14,
	lKnee = 16,
	rKnee = 24,
	rLegOut = 7,
	lLegOut = 5,
	rootDrop = 0.32,
	neckNod = -2,
	neckTurn = -10,
}
local JAB_L = with(STANCE, { lArmFwd = 92, lArmOut = -4, lElbow = 4, torsoTurn = -6, neckTurn = 0 })
local CROSS_R = with(STANCE, {
	rArmFwd = 92,
	rArmOut = -10,
	rElbow = 4,
	torsoTurn = 34,
	rootTurn = 6,
	lArmFwd = 70,
	lElbow = 125,
	neckTurn = -18,
})
local CHAMBER_R =
	with(STANCE, { rLegFwd = 78, rKnee = 105, rLegOut = 0, torsoBend = -6, rootDrop = 0.12, lKnee = 10 })
local KICK_R = with(STANCE, {
	rLegFwd = 88,
	rKnee = 4,
	rLegOut = 0,
	torsoBend = -14,
	rootDrop = 0.1,
	lKnee = 8,
	rArmFwd = 40,
	rArmOut = 20,
	rElbow = 60,
})
local CHAMBER_L =
	with(STANCE, { lLegFwd = 80, lKnee = 105, torsoBend = -6, rootDrop = 0.12, rKnee = 10, torsoTurn = -4 })
local KICK_L = with(STANCE, {
	lLegFwd = 90,
	lKnee = 4,
	torsoBend = -14,
	rootDrop = 0.1,
	rKnee = 8,
	torsoTurn = -10,
	lArmFwd = 40,
	lArmOut = 20,
	lElbow = 60,
})
-- Combo: hai cặp đấm thẳng trái - phải, đá thẳng chân phải, đá chân trái (giữ thế duỗi một nhịp ngắn cho rõ)
local DOJO_KEYS = {
	{ 0, STANCE },
	{ 0.14, JAB_L },
	{ 0.2, JAB_L },
	{ 0.38, STANCE },
	{ 0.52, CROSS_R },
	{ 0.6, CROSS_R },
	{ 0.84, STANCE },
	{ 0.98, JAB_L },
	{ 1.04, JAB_L },
	{ 1.2, STANCE },
	{ 1.34, CROSS_R },
	{ 1.42, CROSS_R },
	{ 1.66, STANCE },
	{ 1.88, CHAMBER_R },
	{ 2.04, KICK_R },
	{ 2.16, KICK_R },
	{ 2.34, CHAMBER_R },
	{ 2.56, STANCE },
	{ 2.8, CHAMBER_L },
	{ 2.96, KICK_L },
	{ 3.08, KICK_L },
	{ 3.26, CHAMBER_L },
	{ 3.5, STANCE },
	{ 4.2, STANCE },
}
local DOJO_PERIOD = DOJO_KEYS[#DOJO_KEYS][1]
-- { giây, đầu mút, tư thế lúc trúng, đòn mạnh? }
local DOJO_HITS = {
	{ 0.17, "LeftHand", JAB_L, false },
	{ 0.56, "RightHand", CROSS_R, true },
	{ 1.01, "LeftHand", JAB_L, false },
	{ 1.38, "RightHand", CROSS_R, true },
	{ 2.1, "RightFoot", KICK_R, true },
	{ 3.02, "LeftFoot", KICK_L, true },
}

local dummies = nil
local function findDummies()
	if dummies and #dummies > 0 and dummies[1].Parent then
		return dummies
	end
	dummies = {}
	local map = workspace:FindFirstChild("Map")
	for _, descendant in (map or workspace):GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name == "WoodenDummy" then
			table.insert(dummies, descendant)
		end
	end
	return dummies
end

local function nearestDummy(position)
	local best, bestDistance = nil, DUMMY_REACH
	for _, dummy in findDummies() do
		local offset = dummy.Position - position
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		if distance < bestDistance then
			best, bestDistance = dummy, distance
		end
	end
	return best
end

-- Góc (độ, dương = quay trái) để mặt nhân vật hướng về `target`
local function facingTurn(root, target)
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local to = target - root.Position
	to = Vector3.new(to.X, 0, to.Z)
	if to.Magnitude < 0.5 or flat.Magnitude < 0.01 then
		return 0
	end
	flat, to = flat.Unit, to.Unit
	return math.deg(math.atan2(flat:Cross(to).Y, flat:Dot(to)))
end

local function impact(point, normal, strong, onWood)
	local star = FXKit.part({
		Name = "HitStar",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.4,
		Position = point,
		Color = Color3.fromRGB(255, 240, 200),
		Transparency = 0.1,
	})
	FXKit.tween(star, 0.16, { Size = Vector3.one * (if strong then 2.2 else 1.5), Transparency = 1 })
	Debris:AddItem(star, 0.2)
	local ring = FXKit.part({
		Name = "HitRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.05, 0.6, 0.6),
		CFrame = CFrame.lookAt(point, point + normal) * CFrame.Angles(0, rad(90), 0),
		Color = WHITE,
		Transparency = 0.2,
	})
	FXKit.tween(ring, 0.22, {
		Size = Vector3.new(0.05, if strong then 3.4 else 2.4, if strong then 3.4 else 2.4),
		Transparency = 1,
	})
	Debris:AddItem(ring, 0.25)
	FXKit.burst(point, {
		Color = ColorSequence.new(WHITE, Color3.fromRGB(255, 200, 90)),
		Count = if strong then 12 else 8,
		Speed = NumberRange.new(6, 12),
		Spread = Vector2.new(80, 80),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.12, 0.28),
		Acceleration = Vector3.zero,
		Size = NumberSequence.new(0.22, 0),
	})
	if onWood then
		FXKit.burst(point, {
			Color = Color3.fromRGB(170, 120, 70),
			Count = 5,
			Speed = NumberRange.new(3, 6),
			Spread = Vector2.new(60, 60),
			LightEmission = 0,
			Lifetime = NumberRange.new(0.4, 0.7),
			Size = NumberSequence.new(0.16, 0.05),
		})
	end
end

function BUILDERS.Dojo(session)
	local rig, root = session.Rig, session.Root
	session.Turn = 0
	-- Đầu mút lúc trúng đòn (hệ trục HumanoidRootPart, chưa xoay người)
	local reach = {}
	for index, hit in DOJO_HITS do
		local side = if string.find(hit[2], "Left") then "Left" else "Right"
		local name = if string.find(hit[2], "Foot") then footName(rig, side) else handName(rig, side)
		reach[index] = solveTip(rig, hit[3], name)
	end
	session.Pose = function(t)
		local pose = sampleLoop(DOJO_KEYS, t)
		pose.rootDrop += math.sin(t * 9) * 0.04
		pose.rootTurn += session.Turn
		return pose
	end
	local last = 0
	session.Update = function(dt, t)
		local dummy = nearestDummy(root.Position)
		local goal = if dummy then math.clamp(facingTurn(root, dummy.Position), -120, 120) else 0
		session.Turn += (goal - session.Turn) * math.min(1, dt * 6)
		for _, hit in crossed(last, t, DOJO_PERIOD, DOJO_HITS) do
			local index = table.find(DOJO_HITS, hit)
			local tip = reach[index]
			if tip then
				local facing = root.CFrame * CFrame.Angles(0, rad(session.Turn), 0)
				local point = facing * tip
				local normal = -facing.LookVector
				local onWood = false
				if dummy then
					local center = dummy.Position
					local away = root.Position - center
					away = Vector3.new(away.X, 0, away.Z)
					away = if away.Magnitude > 0.01 then away.Unit else normal
					local half = dummy.Size.Y / 2
					local y = math.clamp(point.Y, center.Y - half + 0.3, center.Y + half - 0.3)
					point = Vector3.new(center.X, y, center.Z) + away * (dummy.Size.X / 2 + 0.1)
					normal = away
					onWood = true
				end
				impact(point, normal, hit[4], onWood)
			end
		end
		last = t
	end
end

-- ===== Tư thế: thiền (ngồi kiết già, lơ lửng, hào quang) =====
-- Kiết già (R15): đùi nằm ngang chĩa ra trước-ngoài, trục gối dựng đứng nên cẳng chân gập ngang vào trong,
-- hai cẳng chân bắt chéo trước bụng; hai tay đặt lên gối
local LOTUS_R15 = {
	rLegFwd = -6,
	lLegFwd = -6,
	rLegOut = -90,
	lLegOut = -90,
	rLegTwist = -135,
	lLegTwist = -135,
	rKnee = 130,
	lKnee = 130,
	rArmFwd = 22,
	rArmOut = 6,
	rElbow = 20,
	lArmFwd = 22,
	lArmOut = 6,
	lElbow = 20,
	torsoBend = 2,
	neckNod = 8,
}
local LOTUS_R6 = {
	rLegFwd = 90,
	lLegFwd = 90,
	rLegOut = 12,
	lLegOut = 12,
	rArmFwd = 30,
	rArmOut = 18,
	lArmFwd = 30,
	lArmOut = 18,
	torsoBend = 2,
	neckNod = 8,
}
local HOVER = 0.55
local AURA = Color3.fromRGB(255, 226, 160)
local AURA_COOL = Color3.fromRGB(160, 225, 255)

function BUILDERS.Meditation(session)
	local rig, root, character = session.Rig, session.Root, session.Character
	local base = Anim.copy(if rig.IsR15 then LOTUS_R15 else LOTUS_R6)
	local legs = if rig.IsR15
		then { "RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }
		else { "Right Leg", "Left Leg" }
	local ground = -groundOffset(rig, root)
	local low = lowestPoint(rig, base, legs)
	base.rootDrop = if low then math.max(0, low - ground - HOVER) else 0.4

	session.Pose = function(t)
		local pose = Anim.copy(base)
		local breath = math.sin(t * 1.3)
		pose.rootDrop -= 0.15 * breath
		pose.torsoBend += breath * 1.5
		pose.neckNod += breath
		return pose
	end

	local aura = prop(session, {
		Name = "MeditationAura",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 6.4,
		Color = AURA,
		Material = Enum.Material.ForceField,
		Transparency = 0.55,
		CFrame = root.CFrame,
	})
	local light = Instance.new("PointLight")
	light.Color = AURA
	light.Range = 10
	light.Brightness = 0.9
	light.Shadows = false
	light.Parent = aura
	local ring = prop(session, {
		Name = "MeditationRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08, 6.2, 6.2),
		Color = AURA_COOL,
		Transparency = 0.6,
	})
	local petals = {}
	for index = 1, 8 do
		petals[index] = prop(session, {
			Name = "LotusPetal",
			Size = Vector3.new(0.5, 0.06, 1.1),
			Color = if index % 2 == 0 then Color3.fromRGB(255, 190, 215) else AURA,
			Transparency = 0.35,
		})
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "MeditationMotes"
	attachment.Parent = aura
	table.insert(session.Props, attachment)
	local motes = Instance.new("ParticleEmitter")
	motes.Color = ColorSequence.new(AURA, AURA_COOL)
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.22),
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

	local lastPulse = 0
	session.Update = function(_, t)
		local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or root
		local floor = root.Position + UP * ground
		local glow = 0.5 + 0.5 * math.sin(t * 1.3)
		aura.CFrame = CFrame.new(torso.Position)
		aura.Transparency = 0.5 + 0.12 * glow
		light.Brightness = 0.7 + 0.4 * glow
		local spin = t * 0.35
		ring.CFrame = FXKit.flatCFrame(floor + UP * 0.08, spin)
		local d = 6.2 + math.sin(t * 1.3) * 0.35
		ring.Size = Vector3.new(0.08, d, d)
		for index, petal in petals do
			local angle = spin + index / #petals * math.pi * 2
			local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 2.2
			petal.CFrame = CFrame.lookAt(floor + offset + UP * 0.12, floor + offset * 1.6 + UP * 0.5)
		end
		if t - lastPulse >= 4.5 then
			lastPulse = t
			FXKit.ring(floor + UP * 0.1, 3, 12, AURA, 1.2, Enum.Material.Neon, 0.5)
		end
	end
end

-- ===== Chế tạo: bưng bát trộn mồi, khuấy tóe sáng =====
local STIR = {
	lArmFwd = 38,
	lArmOut = -14,
	lElbow = 78,
	rArmFwd = 44,
	rArmOut = -16,
	rElbow = 72,
	torsoBend = 8,
	neckNod = 22,
	rKnee = 8,
	lKnee = 8,
	rootDrop = 0.08,
}

function BUILDERS.Craft(session)
	local rig, root = session.Rig, session.Root
	local tier = itemTier(session.Watch.Item)
	local color = rarityColor(tier)
	local duration = craftTime("Craft")
	session.Pose = function(t)
		local a = t * math.pi * 2 / 0.8
		local pose = Anim.copy(STIR)
		pose.rArmFwd += 7 * math.sin(a)
		pose.rArmOut += 7 * math.cos(a)
		pose.rElbow += 8 * math.sin(a + 1)
		pose.torsoSide += 1.5 * math.sin(a)
		pose.neckTurn += 4 * math.cos(a)
		return pose
	end

	local lPartCF, lGrip, lPart = solveHand(rig, STIR, "Left")
	local rPartCF, rGrip, rPart = solveHand(rig, STIR, "Right")
	if not lPartCF or not rPartCF then
		return
	end
	-- Bát: giữa hai tay, đáy tựa lên tay trái, dựng thẳng theo hướng người
	local center = Vector3.new((lGrip.X + rGrip.X) / 2, lGrip.Y + 0.22, math.min(lGrip.Z, rGrip.Z) - 0.05)
	local bowlCF = CFrame.new(center) * CFrame.Angles(0, 0, rad(90)) -- trục X của Cylinder dựng đứng
	local bowl = prop(session, {
		Name = "CraftBowl",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.5, 1.45, 1.45),
		Color = WOOD,
		Material = Enum.Material.Wood,
		CFrame = root.CFrame * bowlCF,
	})
	attach(bowl, lPart, lPartCF:Inverse() * bowlCF)
	local rim = prop(session, {
		Name = "BowlRim",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, 1.6, 1.6),
		Color = Color3.fromRGB(110, 70, 35),
		Material = Enum.Material.Wood,
	})
	attach(rim, bowl, CFrame.new(0.24, 0, 0))
	local mash = prop(session, {
		Name = "BowlMash",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08, 1.25, 1.25),
		Color = MUD,
		Material = Enum.Material.Sand,
	})
	attach(mash, bowl, CFrame.new(0.27, 0, 0))
	local glitter = sparkles(mash, color, 8)
	glitter.EmissionDirection = Enum.NormalId.Right -- trục X của đĩa = hướng lên

	-- Thìa gỗ: từ nắm tay phải chọc xuống lòng bát (hàn vào tay -> khuấy theo tay)
	local tip = center + UP * 0.12
	local grip = rGrip.Position
	local direction = tip - grip
	if direction.Magnitude > 0.2 then
		local unit = direction.Unit
		local length = math.min(direction.Magnitude + 0.35, 3.2)
		local from = grip - unit * 0.35
		local spoonCF = CFrame.lookAt((from + from + unit * length) / 2, from + unit * length)
		local spoon = prop(session, {
			Name = "CraftSpoon",
			Size = Vector3.new(0.12, 0.12, length),
			Color = WOOD_LIGHT,
			Material = Enum.Material.Wood,
		})
		attach(spoon, rPart, rPartCF:Inverse() * spoonCF)
		local head = prop(session, {
			Name = "SpoonHead",
			Size = Vector3.new(0.34, 0.06, 0.42),
			Color = WOOD_LIGHT,
			Material = Enum.Material.Wood,
		})
		attach(head, spoon, CFrame.new(0, 0, -length / 2 + 0.2))
	end

	local last = 0
	session.Update = function(_, t)
		mash.Color = MUD:Lerp(color, math.clamp(t / duration, 0, 1) * 0.75)
		if #crossed(last, t, 0.6, { 0.3 }) > 0 then
			FXKit.burst(mash.Position + UP * 0.2, {
				Color = ColorSequence.new(WHITE, color),
				Count = 6,
				Speed = NumberRange.new(2, 4),
				Spread = Vector2.new(30, 30),
				LightEmission = 1,
				Lifetime = NumberRange.new(0.4, 0.7),
				Acceleration = Vector3.new(0, 2, 0),
				Drag = 2,
				Size = NumberSequence.new(0.2, 0),
			})
		end
		last = t
	end
	session.Finish = function()
		popItem(session.Character, mash.Position + UP * 0.3, session.Watch.Item)
	end
end

-- ===== Mổ cá: thớt trên ghế đẩu thấp, dao phay chặt, nước bắn =====
local GUT_UP = {
	torsoBend = 24,
	neckNod = 18,
	rKnee = 14,
	lKnee = 14,
	rootDrop = 0.2,
	rLegOut = 7,
	lLegOut = 7,
	lArmFwd = 52,
	lArmOut = -6,
	lElbow = 42,
	rArmFwd = 112,
	rArmOut = -4,
	rElbow = 100,
}
local GUT_DOWN = with(GUT_UP, { rArmFwd = 58, rElbow = 38, torsoBend = 28 })
local CHOP_PERIOD = 0.42
local CHOP_AT = 0.28 * CHOP_PERIOD

function BUILDERS.Gut(session)
	local rig, root = session.Rig, session.Root
	local tier = itemTier(session.Watch.Item)
	local color = rarityColor(tier)
	session.Pose = function(t)
		local p = (t % CHOP_PERIOD) / CHOP_PERIOD
		local a
		if p < 0.28 then
			a = (p / 0.28) ^ 2
		elseif p < 0.4 then
			a = 1
		else
			a = 1 - smooth((p - 0.4) / 0.6)
		end
		return Anim.lerp(GUT_UP, GUT_DOWN, a)
	end

	local rPartCF, rGrip, rPart = solveHand(rig, GUT_DOWN, "Right")
	if not rPartCF then
		return
	end
	local ground = -groundOffset(rig, root)
	local grip = rGrip.Position
	-- Dao phay ngang tầm nắm tay lúc chặt xuống: lưỡi chìa ra trước, mép dưới chạm thớt
	local bladeCF = CFrame.new(grip) * CFrame.new(0, -0.12, -0.62)
	local boardTop = math.max(grip.Y - 0.36, ground + 0.45)
	local function world(cf)
		return root.CFrame * cf
	end
	local handle = prop(session, {
		Name = "CleaverHandle",
		Size = Vector3.new(0.14, 0.16, 0.5),
		Color = Color3.fromRGB(70, 45, 30),
		Material = Enum.Material.Wood,
	})
	attach(handle, rPart, rPartCF:Inverse() * CFrame.new(grip))
	local blade = prop(session, {
		Name = "CleaverBlade",
		Size = Vector3.new(0.05, 0.48, 0.85),
		Color = Color3.fromRGB(205, 212, 222),
		Material = Enum.Material.Metal,
	})
	attach(blade, rPart, rPartCF:Inverse() * bladeCF)

	-- Ghế đẩu + thớt + cá (đứng yên tại chỗ suốt lượt mổ)
	local boardCenter = Vector3.new(grip.X - 0.55, boardTop - 0.08, grip.Z - 0.6)
	prop(session, {
		Name = "GutBoard",
		Size = Vector3.new(2.6, 0.16, 1.4),
		CFrame = world(CFrame.new(boardCenter)),
		Color = WOOD_LIGHT,
		Material = Enum.Material.Wood,
	})
	local slabTop = boardTop - 0.16
	if slabTop - ground > 0.35 then
		prop(session, {
			Name = "Stool",
			Size = Vector3.new(2.9, 0.22, 1.6),
			CFrame = world(CFrame.new(boardCenter.X, slabTop - 0.11, boardCenter.Z)),
			Color = Color3.fromRGB(60, 110, 190),
			Material = Enum.Material.SmoothPlastic,
		})
		local legHeight = slabTop - 0.22 - ground
		if legHeight > 0.1 then
			for _, sx in { -1.25, 1.25 } do
				for _, sz in { -0.6, 0.6 } do
					prop(session, {
						Name = "StoolLeg",
						Size = Vector3.new(0.2, legHeight, 0.2),
						CFrame = world(
							CFrame.new(boardCenter.X + sx, ground + legHeight / 2, boardCenter.Z + sz)
						),
						Color = Color3.fromRGB(50, 95, 170),
						Material = Enum.Material.SmoothPlastic,
					})
				end
			end
		end
	end
	local fishCenter = Vector3.new(grip.X - 0.75, boardTop + 0.2, grip.Z - 0.6)
	local skin = Color3.fromRGB(185, 195, 205):Lerp(color, 0.4)
	spindle(session, {
		Name = "GutFish",
		Size = Vector3.new(1.9, 0.36, 0.72),
		CFrame = world(CFrame.new(fishCenter)),
		Color = skin,
		Material = Enum.Material.SmoothPlastic,
	})
	prop(session, {
		Name = "GutFishTail",
		Size = Vector3.new(0.5, 0.06, 0.5),
		CFrame = world(CFrame.new(fishCenter + Vector3.new(-1.05, 0, 0)) * CFrame.Angles(0, rad(45), 0)),
		Color = skin:Lerp(Color3.new(0, 0, 0), 0.15),
		Material = Enum.Material.SmoothPlastic,
	})
	prop(session, {
		Name = "GutFishEye",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.12,
		CFrame = world(CFrame.new(fishCenter + Vector3.new(0.7, 0.16, -0.1))),
		Color = Color3.fromRGB(20, 20, 25),
		Material = Enum.Material.SmoothPlastic,
	})
	local chopPoint = world(CFrame.new(grip.X, boardTop + 0.1, grip.Z - 0.62)).Position

	local last, chops = 0, 0
	session.Update = function(_, t)
		if #crossed(last, t, CHOP_PERIOD, { CHOP_AT }) > 0 then
			chops += 1
			FXKit.burst(chopPoint, {
				Color = WATER,
				Count = 7,
				Speed = NumberRange.new(4, 7),
				Spread = Vector2.new(50, 50),
				LightEmission = 0.2,
				Lifetime = NumberRange.new(0.3, 0.5),
				Acceleration = Vector3.new(0, -25, 0),
				Size = NumberSequence.new(0.18, 0),
			})
			FXKit.burst(chopPoint, {
				Color = FLESH,
				Count = 3,
				Speed = NumberRange.new(2, 4),
				Spread = Vector2.new(60, 60),
				LightEmission = 0,
				Lifetime = NumberRange.new(0.3, 0.5),
				Acceleration = Vector3.new(0, -25, 0),
				Size = NumberSequence.new(0.14, 0.05),
			})
			if chops <= 4 then
				-- Miếng cá đã chặt nằm lại trên thớt
				spindle(session, {
					Name = "GutChunk",
					Size = Vector3.new(0.32, 0.2, 0.36),
					CFrame = world(
						CFrame.new(grip.X + 0.05 + chops * 0.08, boardTop + 0.1, grip.Z - 0.95 + chops * 0.17)
					),
					Color = FLESH,
					Material = Enum.Material.SmoothPlastic,
				})
			end
		end
		last = t
	end
	session.Finish = function()
		popItem(session.Character, chopPoint + UP * 0.4, session.Watch.Item)
	end
end

-- ===== Phiên hoạt động của từng nhân vật =====
local function drivePose(session)
	if not session.Pose then
		return
	end
	local key = ANIMATION_KEY[session.Kind]
	if session.Watch.IsLocal and hooks.setLoop then
		hooks.setLoop("Activity", key, session.Pose)
	elseif not (hooks.hasAnimation and hooks.hasAnimation(key)) then
		-- Có AnimationId thì track của chủ nhân vật đã được sao chép tới đây: không chồng tư thế thủ tục
		session.Rig:setState("Activity", session.Pose)
	end
end

local function releasePose(session)
	if session.Watch.IsLocal and hooks.clearLoop then
		hooks.clearLoop("Activity")
	else
		session.Rig:clearState("Activity")
	end
end

local function endSession(watch, completed)
	local session = watch.Session
	if not session then
		return
	end
	watch.Session = nil
	releasePose(session)
	if completed and session.Finish then
		local ok, err = pcall(session.Finish)
		if not ok then
			warn("[CharacterActivities] " .. session.Kind .. ": " .. tostring(err))
		end
	end
	for _, instance in session.Props do
		instance:Destroy()
	end
end

local function startSession(watch, kind, humanoid, root)
	local rig = Anim.rigFor(watch.Character)
	if not rig then
		return
	end
	local session = {
		Kind = kind,
		Watch = watch,
		Rig = rig,
		Root = root,
		Humanoid = humanoid,
		Character = watch.Character,
		Start = os.clock(),
		Props = {},
	}
	watch.Session = session
	local ok, err = pcall(BUILDERS[kind], session)
	if not ok then
		warn("[CharacterActivities] " .. kind .. ": " .. tostring(err))
		endSession(watch, false)
		return
	end
	drivePose(session)
end

local function desired(watch)
	local character = watch.Character
	local craft = character:GetAttribute("CraftAction")
	if CRAFT[craft] then
		return craft
	end
	local facility = character:GetAttribute("TrainingFacility")
	if facility == nil and watch.IsLocal then
		facility = localFacility
	end
	return if TRAINING[facility] then facility else nil
end

local function isMoving(watch, humanoid, root)
	if watch.IsLocal and humanoid.MoveDirection.Magnitude > 0.05 then
		return true
	end
	local velocity = root.AssemblyLinearVelocity
	if Vector3.new(velocity.X, 0, velocity.Z).Magnitude > (if watch.IsLocal then 4 else 2.5) then
		return true
	end
	return math.abs(velocity.Y) > 8 -- nhảy / rơi
end

local function unwatch(character)
	local watch = watched[character]
	if not watch then
		return
	end
	endSession(watch, false)
	for _, connection in watch.Connections do
		connection:Disconnect()
	end
	watched[character] = nil
	Anim.release(character)
end

local function watchCharacter(character, owner)
	if watched[character] then
		return
	end
	local watch = {
		Character = character,
		IsLocal = owner == player,
		Still = 0,
		Stamp = 0, -- tăng mỗi lần CraftAction đổi
		Cancelled = -1, -- lượt chế tạo bị hủy vì đi lại (không chạy lại)
		Item = character:GetAttribute("CraftItem"),
		Connections = {},
	}
	local function captureItem()
		local item = character:GetAttribute("CraftItem")
		if item ~= nil then
			watch.Item = item
		end
	end
	table.insert(
		watch.Connections,
		character:GetAttributeChangedSignal("CraftAction"):Connect(function()
			watch.Stamp += 1
			captureItem()
		end)
	)
	table.insert(watch.Connections, character:GetAttributeChangedSignal("CraftItem"):Connect(captureItem))
	watched[character] = watch
end

local function update(dt)
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position
	for character, watch in watched do
		if not character.Parent then
			unwatch(character)
			continue
		end
		local humanoid = watch.Humanoid
		if not humanoid or humanoid.Parent ~= character then
			humanoid = character:FindFirstChildOfClass("Humanoid")
			watch.Humanoid = humanoid
		end
		local root = humanoid and (humanoid.RootPart or character:FindFirstChild("HumanoidRootPart"))
		if not humanoid or not root or humanoid.Health <= 0 then
			endSession(watch, false)
			continue
		end
		local moving = isMoving(watch, humanoid, root)
		watch.Still = if moving then 0 else watch.Still + dt
		local wanted = desired(watch)
		local want = wanted
		if want and CRAFT[want] and watch.Cancelled == watch.Stamp then
			want = nil
		end
		if want and not watch.IsLocal and eye and (root.Position - eye).Magnitude > VIEW_DISTANCE then
			want = nil
		end
		local session = watch.Session
		if session and moving then
			-- Đi lại: dừng ngay. Lượt chế tạo đang dở thì bỏ, không bật vật phẩm.
			if CRAFT[session.Kind] then
				watch.Cancelled = watch.Stamp
			end
			endSession(watch, false)
			session = nil
		elseif session and session.Kind ~= want then
			-- Chỉ bật vật phẩm khi server đã xóa CraftAction (xong lượt), không phải khi ra khỏi tầm nhìn
			local completed = CRAFT[session.Kind]
				and wanted ~= session.Kind
				and os.clock() - session.Start >= craftTime(session.Kind) * 0.5
			endSession(watch, completed)
			session = nil
		end
		if not session and want and not moving and (CRAFT[want] or watch.Still >= RESUME_DELAY) then
			startSession(watch, want, humanoid, root)
		end
		session = watch.Session
		if session and session.Update then
			local ok, err = pcall(session.Update, dt, os.clock() - session.Start)
			if not ok then
				warn("[CharacterActivities] " .. session.Kind .. ": " .. tostring(err))
				endSession(watch, false)
			end
		end
	end
end

local function watchPlayer(owner)
	owner.CharacterAdded:Connect(function(character)
		watchCharacter(character, owner)
	end)
	if owner.Character then
		watchCharacter(owner.Character, owner)
	end
end

-- ===== API =====
-- options (CharacterFX): hasAnimation(key), setLoop(name, key, fn), clearLoop(name)
function Activities.start(options)
	if started then
		return
	end
	started = true
	hooks = options or {}
	Players.PlayerAdded:Connect(watchPlayer)
	for _, owner in Players:GetPlayers() do
		watchPlayer(owner)
	end
	RunService.Heartbeat:Connect(function(dt)
		update(math.min(dt, 0.1))
	end)
end

-- TrainingController (qua CharacterFX.setTraining): người chơi này đang tập ở đâu (nil = không)
function Activities.setLocalTraining(facilityId)
	localFacility = if TRAINING[facilityId] then facilityId else nil
end

-- Hoạt động đang chạy của một nhân vật ("Gym" | "Dojo" | "Meditation" | "Craft" | "Gut" | nil)
function Activities.current(character)
	local watch = watched[character]
	return watch and watch.Session and watch.Session.Kind
end

return Activities
