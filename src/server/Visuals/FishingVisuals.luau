-- FishingVisuals (HÌNH ẢNH — phần của phiên đồ họa): cần câu trên tay, phao, dây câu, bọt nước của mồi nền.
-- FishingService chỉ gọi các hàm dưới đây (giữ nguyên chữ ký khi thay đổi):
--   createVisuals(character, bobberPosition) -> bảng { Bobber = Part, ... } (mọi Instance trong bảng sẽ bị Destroy khi thu câu)
--   destroyVisuals(visuals)
--   createBubbles(position, groundBaitItem, ownerName) -> Instance (bị Destroy khi bọt nước tan)
--
-- Cần câu khác nhau theo cấp (Rod_1..Rod_10 trong ItemData): cần tre -> trúc già -> sợi thủy tinh -> carbon -> hợp kim
-- -> titan -> san hô đỏ -> ngọc trai -> thủy thần (đầu chĩa ba) -> Long Vương (mạ vàng, đầu rồng).
-- Cấp cần lấy theo thứ tự: tham số thứ 3 (rodId, nếu phiên hệ thống truyền thêm) -> attribute "EquippedRod" trên
-- người chơi/nhân vật -> đọc dữ liệu qua PlayerService (chỉ đọc) -> mặc định cấp 1.
-- Cần câu là Model con của nhân vật, có Attachment tên "Tip" ở đầu cần (CharacterFX dùng để vẽ vệt sáng).
-- Bọt nước khác nhau theo cấp mồi nền: màu vụn mồi, lượng bọt, vòng đánh dấu bán kính, ánh sáng, hạt.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local ItemData = require(Shared.ItemData)
local Rarities = require(Shared.Rarities)

local FishingVisuals = {}

local rad = math.rad

local function makeVisualPart(props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		part[key] = value
	end
	return part
end

-- ===== Cấp cần đang trang bị =====
local function rodTierFromId(rodId)
	local item = typeof(rodId) == "string" and ItemData.ById[rodId]
	if item and item.Type == "Rod" then
		return item.Tier
	end
	return nil
end

local playerService = nil
local function resolveRodTier(character, rodId)
	local tier = rodTierFromId(rodId) or rodTierFromId(character:GetAttribute("EquippedRod"))
	if tier then
		return tier
	end
	local player = Players:GetPlayerFromCharacter(character)
	if not player then
		return 1
	end
	tier = rodTierFromId(player:GetAttribute("EquippedRod"))
	if tier then
		return tier
	end
	if playerService == nil then
		local ok, module = pcall(function()
			return require(script.Parent.Parent:WaitForChild("Services"):WaitForChild("PlayerService"))
		end)
		playerService = if ok then module else false
	end
	if playerService then
		local ok, data = pcall(playerService.GetData, playerService, player)
		if ok and data and data.Equipped then
			return rodTierFromId(data.Equipped.Rod) or 1
		end
	end
	return 1
end

-- ===== Kiểu dáng 10 cấp cần =====
-- Length: chiều dài; Blank: màu thân cần; Material; Grip: màu cán; Guide: màu khoen; Line: màu dây;
-- Reel: có máy câu; Glow: màu phát sáng (nil = không); Head: đầu cần đặc biệt
local ROD_STYLES = {
	{
		Length = 7,
		Blank = Color3.fromRGB(204, 170, 96),
		Material = Enum.Material.Wood,
		Grip = Color3.fromRGB(150, 115, 60),
		Nodes = Color3.fromRGB(140, 105, 45),
		Line = Color3.fromRGB(235, 235, 235),
	},
	{
		Length = 7.5,
		Blank = Color3.fromRGB(120, 105, 60),
		Material = Enum.Material.Wood,
		Grip = Color3.fromRGB(90, 60, 35),
		Nodes = Color3.fromRGB(70, 55, 30),
		Binding = Color3.fromRGB(180, 40, 40),
		Line = Color3.fromRGB(235, 235, 235),
	},
	{
		Length = 8,
		Blank = Color3.fromRGB(245, 235, 190),
		Material = Enum.Material.Glass,
		Transparency = 0.2,
		Grip = Color3.fromRGB(30, 30, 32),
		Guide = Color3.fromRGB(200, 200, 205),
		Reel = Color3.fromRGB(70, 70, 75),
		Line = Color3.fromRGB(255, 250, 200),
	},
	{
		Length = 8.5,
		Blank = Color3.fromRGB(25, 25, 28),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.2,
		Grip = Color3.fromRGB(200, 40, 40),
		Guide = Color3.fromRGB(220, 50, 50),
		Reel = Color3.fromRGB(180, 180, 190),
		Stripe = Color3.fromRGB(220, 50, 50),
		Line = Color3.fromRGB(240, 240, 240),
	},
	{
		Length = 8.5,
		Blank = Color3.fromRGB(190, 195, 205),
		Material = Enum.Material.Metal,
		Grip = Color3.fromRGB(40, 90, 200),
		Guide = Color3.fromRGB(40, 120, 230),
		Reel = Color3.fromRGB(40, 90, 200),
		Line = Color3.fromRGB(180, 220, 255),
	},
	{
		Length = 9,
		Blank = Color3.fromRGB(120, 128, 138),
		Material = Enum.Material.DiamondPlate,
		Grip = Color3.fromRGB(240, 130, 30),
		Guide = Color3.fromRGB(255, 150, 40),
		Reel = Color3.fromRGB(90, 95, 100),
		Stripe = Color3.fromRGB(255, 150, 40),
		Line = Color3.fromRGB(255, 220, 170),
	},
	{
		Length = 9,
		Blank = Color3.fromRGB(225, 75, 65),
		Material = Enum.Material.Pebble,
		Grip = Color3.fromRGB(120, 30, 30),
		Guide = Color3.fromRGB(255, 230, 220),
		Reel = Color3.fromRGB(200, 60, 55),
		Glow = Color3.fromRGB(255, 110, 90),
		Head = "Coral",
		Line = Color3.fromRGB(255, 200, 190),
	},
	{
		Length = 9.5,
		Blank = Color3.fromRGB(245, 240, 250),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.35,
		Grip = Color3.fromRGB(180, 160, 220),
		Guide = Color3.fromRGB(255, 255, 255),
		Reel = Color3.fromRGB(220, 210, 240),
		Glow = Color3.fromRGB(230, 210, 255),
		Head = "Pearl",
		Line = Color3.fromRGB(240, 230, 255),
	},
	{
		Length = 10,
		Blank = Color3.fromRGB(70, 200, 230),
		Material = Enum.Material.Glass,
		Transparency = 0.15,
		Grip = Color3.fromRGB(20, 70, 110),
		Guide = Color3.fromRGB(150, 240, 255),
		Reel = Color3.fromRGB(30, 110, 160),
		Glow = Color3.fromRGB(80, 220, 255),
		Head = "Trident",
		Line = Color3.fromRGB(120, 230, 255),
		Core = Color3.fromRGB(150, 240, 255),
	},
	{
		Length = 10,
		Blank = Color3.fromRGB(240, 190, 60),
		Material = Enum.Material.Foil,
		Grip = Color3.fromRGB(150, 25, 25),
		Guide = Color3.fromRGB(255, 240, 160),
		Reel = Color3.fromRGB(255, 210, 80),
		Glow = Color3.fromRGB(255, 200, 70),
		Head = "Dragon",
		Line = Color3.fromRGB(255, 215, 90),
		Core = Color3.fromRGB(255, 230, 140),
	},
}

local function rodPiece(model, handle, name, size, offset, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	for key, value in props or {} do
		p[key] = value
	end
	p.CFrame = handle.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = p
	weld.Parent = p
	p.Parent = model
	return p
end

-- Dựng cần câu trong hệ tọa độ "grip": gốc ở tay, cần chĩa theo -Z
-- Tư thế cầm cần trên tay (cần chĩa ra trước, ngóc lên 40°)
local function handGrip(hand)
	local gripOffset = if hand.Name == "RightHand" then 0 else hand.Size.Y / 2 - 0.2
	return hand.CFrame * CFrame.new(0, -gripOffset, -0.1) * CFrame.Angles(rad(40), 0, 0)
end

-- Dựng cần gắn vào `hand` (Part bất kỳ: bàn tay hoặc thân). options: { Name, Grip (CFrame thế giới), TipName }
local function buildRod(character, hand, tier, options)
	options = options or {}
	local style = ROD_STYLES[math.clamp(tier, 1, #ROD_STYLES)]
	local model = Instance.new("Model")
	model.Name = options.Name or "FishingRodVisual"
	local grip = options.Grip or handGrip(hand)

	-- Cán (Part gốc, hàn vào tay bằng Weld để giữ đúng góc dù tay cử động)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.32, 0.32, 1.8)
	handle.Color = style.Grip
	handle.Material = Enum.Material.Fabric
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.CFrame = grip * CFrame.new(0, 0, 0.2)
	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = handle
	weld.C0 = hand.CFrame:ToObjectSpace(handle.CFrame)
	weld.Parent = handle
	handle.Parent = model
	model.PrimaryPart = handle

	local length = style.Length
	local blankProps = {
		Material = style.Material,
		Transparency = style.Transparency or 0,
		Reflectance = style.Reflectance or 0,
	}
	-- Thân cần thuôn dần (3 khúc)
	local sections = { { 0.22, 0.42 }, { 0.17, 0.33 }, { 0.12, 0.25 } }
	local z = -0.7
	local blanks = {}
	for i, section in sections do
		local segLength = (length - 0.7) * section[2] / 1.0
		blanks[i] = rodPiece(
			model,
			handle,
			"Blank",
			Vector3.new(section[1], section[1], segLength),
			CFrame.new(0, 0, -0.2 + z - segLength / 2),
			style.Blank,
			blankProps
		)
		z -= segLength
	end
	local tipZ = -0.2 + z
	-- Lõi phát sáng bên trong (cần thủy tinh / thần khí)
	if style.Core then
		rodPiece(
			model,
			handle,
			"Core",
			Vector3.new(0.07, 0.07, length - 1),
			CFrame.new(0, 0, -0.2 - (length - 1) / 2 - 0.6),
			style.Core,
			{
				Material = Enum.Material.Neon,
			}
		)
	end
	-- Mắt tre (cần tre, trúc)
	if style.Nodes then
		for i = 1, 5 do
			rodPiece(
				model,
				handle,
				"Node",
				Vector3.new(0.27, 0.27, 0.1),
				CFrame.new(0, 0, -0.9 - i * (length - 1) / 6),
				style.Nodes
			)
		end
	end
	if style.Binding then
		for i = 1, 3 do
			rodPiece(
				model,
				handle,
				"Binding",
				Vector3.new(0.26, 0.26, 0.18),
				CFrame.new(0, 0, -1.4 - i * 1.6),
				style.Binding
			)
		end
	end
	if style.Stripe then
		rodPiece(
			model,
			handle,
			"Stripe",
			Vector3.new(0.25, 0.25, 0.5),
			CFrame.new(0, 0, -1.4),
			style.Stripe,
			{ Material = Enum.Material.Neon }
		)
	end
	-- Khoen dẫn dây
	if style.Guide then
		for i = 1, 4 do
			local gz = -1.6 - (i - 1) * (length - 2.2) / 4
			rodPiece(
				model,
				handle,
				"Guide",
				Vector3.new(0.08, 0.3 - i * 0.04, 0.08),
				CFrame.new(0, -0.2, gz),
				style.Guide,
				{
					Material = if tier >= 7 then Enum.Material.Neon else Enum.Material.Metal,
				}
			)
		end
	end
	-- Máy câu
	if style.Reel then
		rodPiece(
			model,
			handle,
			"ReelFoot",
			Vector3.new(0.12, 0.35, 0.4),
			CFrame.new(0, -0.3, -0.35),
			style.Reel,
			{ Material = Enum.Material.Metal }
		)
		rodPiece(
			model,
			handle,
			"Reel",
			Vector3.new(0.5, 0.75, 0.75),
			CFrame.new(0, -0.65, -0.35),
			style.Reel,
			{
				Shape = Enum.PartType.Cylinder,
				Material = Enum.Material.Metal,
			}
		)
		rodPiece(
			model,
			handle,
			"ReelHandle",
			Vector3.new(0.35, 0.08, 0.08),
			CFrame.new(0.4, -0.65, -0.2),
			Color3.fromRGB(30, 30, 30)
		)
	end
	-- Đầu cần đặc biệt
	if style.Head == "Coral" then
		for i, angle in { -35, 25, -15 } do
			rodPiece(
				model,
				handle,
				"CoralBranch",
				Vector3.new(0.12, 0.6 + i * 0.15, 0.12),
				CFrame.new(0, 0.1, tipZ + 1.2 + i * 0.5) * CFrame.Angles(0, 0, rad(angle)),
				style.Blank,
				{
					Material = Enum.Material.Pebble,
				}
			)
		end
	elseif style.Head == "Pearl" then
		for i = 1, 3 do
			rodPiece(
				model,
				handle,
				"Pearl",
				Vector3.one * (0.3 - i * 0.04),
				CFrame.new(0, 0, -1.2 - i * 2.4),
				Color3.fromRGB(250, 245, 255),
				{
					Shape = Enum.PartType.Ball,
					Reflectance = 0.4,
				}
			)
		end
	elseif style.Head == "Trident" then
		for _, x in { -0.28, 0, 0.28 } do
			rodPiece(
				model,
				handle,
				"Prong",
				Vector3.new(0.08, 0.08, if x == 0 then 0.9 else 0.65),
				CFrame.new(x, 0, tipZ - 0.25),
				style.Guide,
				{
					Material = Enum.Material.Neon,
				}
			)
		end
		rodPiece(
			model,
			handle,
			"ProngBar",
			Vector3.new(0.65, 0.08, 0.08),
			CFrame.new(0, 0, tipZ + 0.1),
			style.Guide,
			{ Material = Enum.Material.Neon }
		)
	elseif style.Head == "Dragon" then
		-- Đầu rồng vàng ở gốc cần + sừng, mắt đỏ
		rodPiece(
			model,
			handle,
			"DragonHead",
			Vector3.new(0.5, 0.45, 0.8),
			CFrame.new(0, 0.05, 1.25),
			style.Blank,
			{ Material = Enum.Material.Foil }
		)
		rodPiece(
			model,
			handle,
			"DragonJaw",
			Vector3.new(0.42, 0.15, 0.55),
			CFrame.new(0, -0.22, 1.55),
			style.Blank,
			{ Material = Enum.Material.Foil }
		)
		for _, x in { -0.18, 0.18 } do
			rodPiece(
				model,
				handle,
				"DragonHorn",
				Vector3.new(0.07, 0.07, 0.6),
				CFrame.new(x, 0.3, 0.95) * CFrame.Angles(rad(30), 0, 0),
				Color3.fromRGB(255, 245, 210)
			)
			rodPiece(
				model,
				handle,
				"DragonEye",
				Vector3.one * 0.1,
				CFrame.new(x * 1.25, 0.12, 1.45),
				Color3.fromRGB(255, 40, 30),
				{ Material = Enum.Material.Neon }
			)
		end
		for i = 1, 3 do
			rodPiece(
				model,
				handle,
				"ScaleRing",
				Vector3.new(0.3, 0.3, 0.12),
				CFrame.new(0, 0, -1.5 - i * 2.3),
				Color3.fromRGB(200, 40, 30),
				{ Material = Enum.Material.Neon }
			)
		end
	end

	-- Đầu cần: Attachment "Tip"
	local tipPart = blanks[#blanks]
	local tip = Instance.new("Attachment")
	tip.Name = options.TipName or "Tip"
	-- Trục X của Tip chĩa dọc theo cần (để dây câu rời đầu cần theo hướng cần rồi mới võng xuống)
	tip.CFrame =
		CFrame.fromMatrix(Vector3.new(0, 0, -tipPart.Size.Z / 2), Vector3.new(0, 0, -1), Vector3.yAxis)
	tip.Parent = tipPart
	if style.Glow then
		local light = Instance.new("PointLight")
		light.Color = style.Glow
		light.Range = 8 + tier
		light.Brightness = 0.8 + (tier - 6) * 0.2
		light.Shadows = false
		light.Parent = tipPart
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Name = "RodAura"
		sparkle.Color = ColorSequence.new(style.Glow, Color3.new(1, 1, 1))
		sparkle.LightEmission = 1
		sparkle.Size =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
		sparkle.Transparency = NumberSequence.new(0.2, 1)
		sparkle.Lifetime = NumberRange.new(0.5, 1)
		sparkle.Speed = NumberRange.new(0.3, 1)
		sparkle.Rate = 4 + (tier - 6) * 4
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Shape = Enum.ParticleEmitterShape.Box
		sparkle.Parent = tipPart
	end
	model:SetAttribute("RodTier", tier)
	model.Parent = character
	return model, tip, style
end

-- ===== Phao đỏ trắng (motif của phim) =====
local function buildBobber(position, tier)
	local bobber = makeVisualPart({
		Name = "Bobber",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.8, 0.8, 0.8),
		Color = Color3.fromRGB(230, 45, 45),
		Material = Enum.Material.SmoothPlastic,
		Position = position,
	})
	local function attach(name, size, offset, color, props)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		for key, value in props or {} do
			p[key] = value
		end
		p.CFrame = bobber.CFrame * offset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = bobber
		weld.Part1 = p
		weld.Parent = p
		p.Parent = bobber
		return p
	end
	attach(
		"BobberTop",
		Vector3.new(0.62, 0.62, 0.62),
		CFrame.new(0, 0.32, 0),
		Color3.fromRGB(250, 250, 250),
		{ Shape = Enum.PartType.Ball }
	)
	local antenna = attach(
		"Antenna",
		Vector3.new(0.07, 0.6, 0.07),
		CFrame.new(0, 0.85, 0),
		Color3.fromRGB(255, 220, 60),
		{
			Material = if tier >= 5 then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		}
	)
	if tier >= 7 then
		local light = Instance.new("PointLight")
		light.Range = 6
		light.Brightness = 1
		light.Color = Color3.fromRGB(255, 220, 120)
		light.Parent = antenna
	end
	return bobber
end

-- ===== Hình ảnh: cần câu trên tay, phao, dây câu =====
function FishingVisuals.createVisuals(character, bobberPosition, rodId)
	local visuals = {}
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	local tier = resolveRodTier(character, rodId)

	local bobber = buildBobber(bobberPosition, tier)
	bobber.Parent = workspace
	visuals.Bobber = bobber
	local bobberAttachment = Instance.new("Attachment")
	bobberAttachment.Name = "LineEnd"
	-- Trục X hướng lên: dây câu đi thẳng xuống phao
	bobberAttachment.CFrame = CFrame.fromMatrix(Vector3.new(0, 0.3, 0), Vector3.yAxis, Vector3.new(-1, 0, 0))
	bobberAttachment.Parent = bobber

	-- Tóe nước nhỏ khi phao rơi xuống
	local plop = Instance.new("ParticleEmitter")
	plop.Name = "Plop"
	plop.Color = ColorSequence.new(Color3.fromRGB(235, 248, 255))
	plop.Transparency = NumberSequence.new(0.2, 1)
	plop.Size = NumberSequence.new(0.35, 0.1)
	plop.Lifetime = NumberRange.new(0.4, 0.7)
	plop.Speed = NumberRange.new(5, 8)
	plop.Acceleration = Vector3.new(0, -30, 0)
	plop.SpreadAngle = Vector2.new(35, 35)
	plop.EmissionDirection = Enum.NormalId.Top
	plop.Rate = 0
	plop.Parent = bobberAttachment
	task.defer(function()
		if plop.Parent then
			plop:Emit(14)
		end
	end)

	if hand then
		local rod, tip, style = buildRod(character, hand, tier)
		visuals.Rod = rod
		local line = Instance.new("Beam")
		line.Name = "FishingLine"
		line.Attachment0 = tip
		line.Attachment1 = bobberAttachment
		line.Width0 = 0.05
		line.Width1 = 0.04
		line.Color = ColorSequence.new(style.Line)
		line.LightEmission = if tier >= 8 then 0.8 else 0
		line.Transparency = NumberSequence.new(0.1)
		line.FaceCamera = true
		line.Segments = 16
		line.CurveSize0 = 3
		line.CurveSize1 = -2.5
		line.Parent = rod
	end
	return visuals
end

function FishingVisuals.destroyVisuals(visuals)
	if not visuals then
		return
	end
	for _, instance in visuals do
		if typeof(instance) == "Instance" then
			instance:Destroy()
		end
	end
end

-- ===== Bọt nước theo cấp mồi nền =====
-- Màu vụn mồi nổi trên mặt nước (cấp 1 phân + lúa ... cấp 10 vĩnh hằng)
local CRUMBS = {
	Color3.fromRGB(120, 90, 50),
	Color3.fromRGB(170, 170, 160),
	Color3.fromRGB(240, 150, 130),
	Color3.fromRGB(200, 90, 70),
	Color3.fromRGB(60, 150, 80),
	Color3.fromRGB(215, 225, 235),
	Color3.fromRGB(255, 130, 90),
	Color3.fromRGB(150, 20, 30),
	Color3.fromRGB(255, 245, 200),
	Color3.fromRGB(255, 255, 255),
}

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)),
	ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 80)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(120, 255, 120)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(90, 200, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(170, 110, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 120, 220)),
})

-- Vòng tròn đánh dấu bán kính bọt nước: 4 Beam cong (xấp xỉ đường tròn bằng Bezier), không tốn Part
local function radiusRing(parent, radius, color, width, transparency)
	local k = 0.5523 * radius
	local attachments = {}
	for i = 0, 3 do
		local angle = i * math.pi / 2
		local position = Vector3.new(math.cos(angle) * radius, 0.08, math.sin(angle) * radius)
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local attachment = Instance.new("Attachment")
		attachment.Name = "Ring" .. i
		attachment.CFrame = CFrame.fromMatrix(position, tangent, Vector3.yAxis)
		attachment.Parent = parent
		attachments[i] = attachment
	end
	for i = 0, 3 do
		local beam = Instance.new("Beam")
		beam.Name = "RadiusRing"
		beam.Attachment0 = attachments[i]
		beam.Attachment1 = attachments[(i + 1) % 4]
		beam.CurveSize0 = k
		beam.CurveSize1 = k
		beam.Segments = 12
		beam.Width0 = width
		beam.Width1 = width
		beam.FaceCamera = true
		beam.LightEmission = 0.6
		beam.Color = ColorSequence.new(color)
		beam.Transparency = NumberSequence.new(transparency)
		beam.Parent = parent
	end
end

-- Hạt phát ra trên cả mặt đĩa bọt (gắn thẳng vào Part, Shape = Box, hướng +X cục bộ = lên trời)
local function emitterOn(parent, props)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.EmissionDirection = Enum.NormalId.Right
	for key, value in props do
		emitter[key] = value
	end
	emitter.Parent = parent
	return emitter
end

-- Bọt nước: đĩa bọt + vụn mồi + hạt bong bóng + vòng bán kính (mọi người đều thấy)
function FishingVisuals.createBubbles(position, item, ownerName)
	local radius = Config.Fishing.GroundBaitRadius
	local tier = math.clamp(item.Tier or 1, 1, 10)
	local rarity = Rarities[tier]
	local rarityColor = rarity.Color
	local foamColor = Color3.fromRGB(238, 246, 252):Lerp(rarityColor, 0.15 + tier * 0.02)

	-- Đĩa bọt chính (Part gốc, đặt ngang mặt nước, thân trụ nằm theo trục X nên xoay 90°)
	local foam = makeVisualPart({
		Name = "Bubbles_" .. ownerName,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, radius * 0.75, radius * 0.75),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, rad(90)),
		Color = foamColor,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.45,
	})
	-- Lưu ý: đĩa bọt là trụ nằm theo trục X đã xoay 90°, nên trục +X cục bộ của nó = hướng lên trời
	local function onFlat(offset)
		return CFrame.new(position) * CFrame.new(offset)
	end

	-- Vệt bọt loang (đĩa nhỏ lệch tâm)
	for i = 1, 4 do
		local angle = i * 1.7
		local distance = radius * (0.25 + (i % 2) * 0.2)
		local patch = makeVisualPart({
			Name = "FoamPatch",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.1, radius * (0.18 + (i % 3) * 0.07), radius * (0.18 + (i % 3) * 0.07)),
			CFrame = onFlat(Vector3.new(math.cos(angle) * distance, 0.02, math.sin(angle) * distance))
				* CFrame.Angles(0, 0, rad(90)),
			Color = foamColor,
			Transparency = 0.5,
		})
		patch.Parent = foam
	end
	-- Vụn mồi nổi lềnh bềnh
	local crumbColor = CRUMBS[tier]
	for i = 1, 6 + tier do
		local angle = i * 2.39996
		local distance = math.sqrt(i / (6 + tier)) * radius * 0.45
		local crumb = makeVisualPart({
			Name = "Crumb",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.45, 0.25, 0.45) * (0.8 + (i % 3) * 0.25),
			CFrame = onFlat(Vector3.new(math.cos(angle) * distance, 0.1, math.sin(angle) * distance)),
			Color = if tier == 10 then Color3.fromHSV((i * 0.13) % 1, 0.5, 1) else crumbColor,
			Material = if tier >= 6 then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		})
		crumb.Parent = foam
	end
	-- Vòng đánh dấu bán kính câu được (phao phải rơi trong vòng này)
	radiusRing(foam, radius, rarityColor:Lerp(Color3.new(1, 1, 1), 0.35), 0.35 + tier * 0.03, 0.35)
	if tier >= 5 then
		radiusRing(foam, radius * 0.92, rarityColor, 0.18, 0.5)
	end

	-- Bong bóng sủi lên
	emitterOn(foam, {
		Name = "Bubbles",
		Color = if tier == 10 then RAINBOW else ColorSequence.new(Color3.fromRGB(240, 250, 255), rarityColor),
		LightEmission = 0.2 + tier * 0.06,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.6) }),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(0.6, 1.2),
		Speed = NumberRange.new(2, 4),
		Rate = 30 + tier * 8,
		SpreadAngle = Vector2.new(10, 10),
	})
	-- Cấp 1: vài con ruồi (mồi nền phân lúa, nhại cảnh phim)
	if tier == 1 then
		emitterOn(foam, {
			Name = "Flies",
			Color = ColorSequence.new(Color3.fromRGB(20, 20, 20)),
			Size = NumberSequence.new(0.15),
			Lifetime = NumberRange.new(1.5, 2.5),
			Speed = NumberRange.new(1, 3),
			Rate = 4,
			SpreadAngle = Vector2.new(180, 180),
			RotSpeed = NumberRange.new(-200, 200),
		})
	end
	-- Cấp 4+: ánh sáng dưới nước
	if tier >= 4 then
		local light = Instance.new("PointLight")
		light.Color = rarityColor
		light.Range = 10 + tier * 1.5
		light.Brightness = 0.6 + tier * 0.12
		light.Shadows = false
		light.Parent = foam
	end
	-- Cấp 6+: hạt sáng lơ lửng xoay quanh bọt
	if tier >= 6 then
		emitterOn(foam, {
			Name = "Motes",
			Color = if tier == 10 then RAINBOW else ColorSequence.new(rarityColor, Color3.new(1, 1, 1)),
			LightEmission = 1,
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.3, 0.35),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Transparency = NumberSequence.new(0.1),
			Lifetime = NumberRange.new(1.5, 3),
			Speed = NumberRange.new(0.5, 1.5),
			RotSpeed = NumberRange.new(-120, 120),
			Rate = 6 + (tier - 6) * 6,
			SpreadAngle = Vector2.new(25, 25),
		})
	end
	-- Cấp 8+: cột sáng mờ từ trời rọi xuống
	if tier >= 8 then
		local shaft = makeVisualPart({
			Name = "LightShaft",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(40, radius * 0.5, radius * 0.5),
			CFrame = onFlat(Vector3.new(0, 20, 0)) * CFrame.Angles(0, 0, rad(90)),
			Color = rarityColor:Lerp(Color3.new(1, 1, 1), 0.4),
			Material = Enum.Material.Neon,
			Transparency = 0.88,
		})
		shaft.Parent = foam
	end
	-- Nhãn nhỏ: bọt của ai, cấp nào
	local label = Instance.new("BillboardGui")
	label.Name = "ChumLabel"
	label.Size = UDim2.fromOffset(200, 26)
	label.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
	label.MaxDistance = 60
	label.LightInfluence = 0
	label.Parent = foam
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = rarityColor:Lerp(Color3.new(1, 1, 1), 0.3)
	text.TextStrokeTransparency = 0.35
	text.Text = string.format("🫧 %s • %s", ownerName, rarity.Name)
	-- Song ngữ: client dịch theo khóa World.ChumLabel (tham số: tên người rải, cấp mồi nền)
	text:SetAttribute("LocKey", "World.ChumLabel")
	text:SetAttribute("LocArg1", ownerName)
	text:SetAttribute("LocArg2", tier)
	text.Parent = label

	foam.Parent = workspace
	return foam
end

-- ===== Cần câu theo người: đeo chéo sau lưng khi đi lại, cầm trên tay khi giao tranh =====
-- Server đặt attribute trên Model nhân vật: EquippedRod (Rod_1..Rod_10), RodInHand (đang câu / giao tranh).
--   * Có "FishingRodVisual" (đang câu, createVisuals dựng) -> không vẽ thêm.
--   * RodInHand = true (giao tranh)  -> "HeldRodVisual" trên tay phải (có Attachment "Tip" cho vệt Quất Cần).
--   * còn lại                        -> "BackRodVisual" đeo chéo sau lưng (Tip đặt tên "BackTip").
-- Mọi Part: Massless, không va chạm, CanQuery/CanTouch = false. Dựng phía server nên ai cũng thấy.
local function torsoOf(character)
	return character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
end

local function backGrip(torso)
	-- Cán ở hông phải phía sau, cần chĩa chéo lên qua vai trái
	local base = Vector3.new(0.55, -0.8, torso.Size.Z / 2 + 0.28)
	local direction = Vector3.new(-0.42, 0.9, 0).Unit
	return torso.CFrame * CFrame.lookAt(base, base + direction, Vector3.zAxis)
end

local function refreshCarriedRod(character)
	if not character.Parent then
		return
	end
	local inHand = character:GetAttribute("RodInHand") == true
	local fishing = character:FindFirstChild("FishingRodVisual") ~= nil
	local tier = resolveRodTier(character, character:GetAttribute("EquippedRod"))
	local wantBack = not inHand and not fishing
	local wantHeld = inHand and not fishing
	for name, wanted in { BackRodVisual = wantBack, HeldRodVisual = wantHeld } do
		local existing = character:FindFirstChild(name)
		if existing and (not wanted or existing:GetAttribute("RodTier") ~= tier) then
			existing:Destroy()
			existing = nil
		end
		if wanted and not existing then
			if name == "BackRodVisual" then
				local torso = torsoOf(character)
				if torso then
					buildRod(
						character,
						torso,
						tier,
						{ Name = name, Grip = backGrip(torso), TipName = "BackTip" }
					)
				end
			else
				local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
				if hand then
					buildRod(character, hand, tier, { Name = name })
				end
			end
		end
	end
end

FishingVisuals.refreshCarriedRod = refreshCarriedRod

local watched = setmetatable({}, { __mode = "k" })
local function watchCharacter(character)
	if watched[character] then
		return
	end
	watched[character] = true
	local pending = false
	local function schedule()
		if pending then
			return
		end
		pending = true
		task.defer(function()
			pending = false
			refreshCarriedRod(character)
		end)
	end
	character:GetAttributeChangedSignal("RodInHand"):Connect(schedule)
	character:GetAttributeChangedSignal("EquippedRod"):Connect(schedule)
	character.ChildAdded:Connect(function(child)
		if child.Name == "FishingRodVisual" or child.Name == "UpperTorso" or child.Name == "Torso" then
			schedule()
		end
	end)
	character.ChildRemoved:Connect(function(child)
		if child.Name == "FishingRodVisual" then
			schedule()
		end
	end)
	-- Chờ thân nhân vật có đủ (Torso / UpperTorso) rồi mới đeo cần
	task.spawn(function()
		local deadline = os.clock() + 10
		while character.Parent and not torsoOf(character) and os.clock() < deadline do
			task.wait(0.2)
		end
		schedule()
	end)
end

function FishingVisuals.startRodWatcher()
	local function onPlayer(player)
		if player.Character then
			watchCharacter(player.Character)
		end
		player.CharacterAdded:Connect(watchCharacter)
	end
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
end

-- Tự chạy khi FishingService nạp module này trên server
task.defer(function()
	FishingVisuals.startRodWatcher()
end)

return FishingVisuals
