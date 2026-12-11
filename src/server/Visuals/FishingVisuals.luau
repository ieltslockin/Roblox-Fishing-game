-- FishingVisuals (HÌNH ẢNH — phần của phiên đồ họa): cần câu trên tay, phao, dây câu, bọt nước của mồi nền.
-- FishingService chỉ gọi các hàm dưới đây (giữ nguyên chữ ký khi thay đổi):
--   createVisuals(character, bobberPosition) -> bảng { Bobber = Part, ... } (mọi Instance trong bảng sẽ bị Destroy khi thu câu)
--   destroyVisuals(visuals)
--   createBubbles(position, groundBaitItem, ownerName) -> Instance (bị Destroy khi bọt nước tan)

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Rarities = require(Shared.Rarities)

local FishingVisuals = {}

local function makeVisualPart(props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	for key, value in props do
		part[key] = value
	end
	return part
end

-- ===== Hình ảnh: cần câu trên tay, phao, dây câu =====
function FishingVisuals.createVisuals(character, bobberPosition)
	local visuals = {}
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")

	local bobber = makeVisualPart({
		Name = "Bobber",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.8, 0.8, 0.8),
		Color = Color3.fromRGB(235, 60, 60),
		Material = Enum.Material.SmoothPlastic,
		Position = bobberPosition,
	})
	bobber.Parent = workspace
	visuals.Bobber = bobber
	local bobberAttachment = Instance.new("Attachment")
	bobberAttachment.Parent = bobber

	if hand then
		local rod = Instance.new("Part")
		rod.Name = "FishingRodVisual"
		rod.Size = Vector3.new(0.2, 0.2, 7)
		rod.Color = Color3.fromRGB(120, 80, 45)
		rod.Material = Enum.Material.Wood
		rod.CanCollide = false
		rod.CanQuery = false
		rod.CanTouch = false
		rod.Massless = true
		rod.CFrame = hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, 0) * CFrame.Angles(math.rad(40), 0, 0) * CFrame.new(0, 0, -3.3)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hand
		weld.Part1 = rod
		weld.Parent = rod
		rod.Parent = character
		visuals.Rod = rod

		local tip = Instance.new("Attachment")
		tip.Name = "Tip"
		tip.Position = Vector3.new(0, 0, -3.5)
		tip.Parent = rod

		local line = Instance.new("Beam")
		line.Attachment0 = tip
		line.Attachment1 = bobberAttachment
		line.Width0 = 0.05
		line.Width1 = 0.05
		line.Color = ColorSequence.new(Color3.fromRGB(240, 240, 240))
		line.FaceCamera = true
		line.Segments = 12
		line.CurveSize0 = -2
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

-- Bọt nước: đĩa bọt trắng + hạt bong bóng sủi lên (mọi người đều thấy)
function FishingVisuals.createBubbles(position, item, ownerName)
	local radius = Config.Fishing.GroundBaitRadius
	local rarity = Rarities[item.Tier]
	local foam = makeVisualPart({
		Name = "Bubbles_" .. ownerName,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.15, radius * 2, radius * 2),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(235, 245, 255):Lerp(rarity.Color, 0.25),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.7,
	})
	local attachment = Instance.new("Attachment")
	attachment.Parent = foam
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Bubbles"
	emitter.Shape = Enum.ParticleEmitterShape.Disc
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.Color = ColorSequence.new(Color3.fromRGB(240, 250, 255), rarity.Color)
	emitter.LightEmission = 0.3
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.7) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Speed = NumberRange.new(2, 4)
	emitter.Rate = 40 + item.Tier * 6
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.SpreadAngle = Vector2.new(10, 10)
	-- Đĩa xoay 90 độ nên "Top" của attachment cần xoay ngược lại để hướng lên trời
	attachment.CFrame = CFrame.Angles(0, 0, math.rad(-90))
	emitter.Parent = attachment
	foam.Parent = workspace
	return foam
end


return FishingVisuals
