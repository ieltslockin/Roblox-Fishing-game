-- MapBuilder (HÌNH ẢNH — phần của phiên đồ họa): dựng map thị trấn ven biển MẪU bằng code.
-- WorldService gọi MapBuilder.build(tags) khi Workspace chưa có Model tên Config.World.MapName.
--
-- HỢP ĐỒNG với phần hệ thống (đừng phá vỡ khi làm lại map / dựng map trong Studio):
--   * Vùng câu: Part trong suốt, CanCollide = false, tag "FishingZone", attribute ZoneId = "Harbor" | "OpenSea" | "Abyss".
--     Mặt trên của Part = mặt nước. Nhân vật phải đứng được ở mép nước / cầu cảng cạnh vùng câu.
--   * NPC bán hàng: Model tag "ShopNPC" (có Humanoid để hiện DisplayName). NPC nhiệm vụ: Model tag "QuestNPC".
--   * Bàn chế tạo: Model tag "CraftStation". Nhà xí: Model tag "Outhouse". Mỗi khóm lúa mì: Model tag "Wheat"
--     (các Part tên "Ear" sẽ bị ẩn phía client khi người chơi vừa gặt).
--   * Nơi tập luyện: Model tag "TrainingFacility", attribute FacilityId = "Gym" | "Dojo" | "Meditation",
--     attribute DisplayName (tên hiện trên prompt). Người chơi phải ở trong Config.Training.Radius stud quanh pivot.
--   * WorldService tự thêm ProximityPrompt (phím F) cho mọi Model có các tag trên.
--   * Map đặt trong Model tên "Map" ở Workspace; có SpawnLocation.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local ZoneData = require(Shared.ZoneData)

local MapBuilder = {}

local tags = {}

-- ===== Tiện ích dựng khối =====
local function part(props)
	local p = Instance.new(props.ClassName or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		if key ~= "ClassName" and key ~= "Parent" then
			p[key] = value
		end
	end
	p.Parent = props.Parent
	return p
end

local function surfaceText(target, face, text, textColor, background)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = target
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = background or Color3.fromRGB(60, 40, 25)
	label.BackgroundTransparency = background and 0 or 1
	label.TextColor3 = textColor or Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.04, 0)
	padding.PaddingRight = UDim.new(0.04, 0)
	padding.PaddingTop = UDim.new(0.06, 0)
	padding.PaddingBottom = UDim.new(0.06, 0)
	padding.Parent = label
	return gui
end

local function billboard(adornee, text, color, offsetY)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(220, 40)
	gui.StudsOffset = Vector3.new(0, offsetY or 3, 0)
	gui.MaxDistance = 120
	gui.AlwaysOnTop = false
	gui.Adornee = adornee
	gui.Parent = adornee
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.Parent = gui
	return gui
end

-- ===== NPC =====
local SKIN = Color3.fromRGB(234, 190, 150)

local function buildNpc(parent, info)
	local model = Instance.new("Model")
	model.Name = info.Name
	local cf = info.CFrame

	local function body(name, size, offset, color)
		return part({
			Name = name,
			Size = size,
			CFrame = cf * CFrame.new(offset),
			Color = color,
			Parent = model,
		})
	end

	local root = body("HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0), info.Shirt)
	root.Transparency = 1
	root.CanCollide = false
	body("Torso", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0), info.Shirt)
	body("Left Arm", Vector3.new(1, 2, 1), Vector3.new(-1.5, 3, 0), SKIN)
	body("Right Arm", Vector3.new(1, 2, 1), Vector3.new(1.5, 3, 0), SKIN)
	body("Left Leg", Vector3.new(1, 2, 1), Vector3.new(-0.5, 1, 0), info.Pants)
	body("Right Leg", Vector3.new(1, 2, 1), Vector3.new(0.5, 1, 0), info.Pants)
	local head = body("Head", Vector3.new(2, 1, 1), Vector3.new(0, 4.5, 0), SKIN)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	local face = Instance.new("Decal")
	face.Name = "face"
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Parent = head
	if info.Hat then
		part({
			Name = "Hat",
			Size = Vector3.new(2.6, 0.4, 2.6),
			CFrame = cf * CFrame.new(0, 5.25, 0),
			Color = info.Hat,
			CanCollide = false,
			Parent = model,
		})
	end

	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayName = info.DisplayName
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.Parent = model
	model.PrimaryPart = root

	billboard(head, info.Role, Color3.fromRGB(255, 215, 90), 3.2)
	CollectionService:AddTag(model, info.Tag)
	model.Parent = parent
	return model
end

-- ===== Công trình =====
local function buildStall(parent, origin, roofColor, title)
	-- Quầy hàng: mặt trước hướng theo LookVector của origin
	local wood = Color3.fromRGB(150, 105, 65)
	local function at(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	local model = Instance.new("Model")
	model.Name = title
	part({ Name = "Floor", Size = Vector3.new(24, 0.6, 24), CFrame = at(0, 0.3, 0), Color = wood, Material = Enum.Material.WoodPlanks, Parent = model })
	part({ Name = "BackWall", Size = Vector3.new(24, 12, 1), CFrame = at(0, 6.5, 11.5), Color = Color3.fromRGB(235, 225, 200), Parent = model })
	part({ Name = "LeftWall", Size = Vector3.new(1, 12, 24), CFrame = at(-11.5, 6.5, 0), Color = Color3.fromRGB(235, 225, 200), Parent = model })
	part({ Name = "RightWall", Size = Vector3.new(1, 12, 24), CFrame = at(11.5, 6.5, 0), Color = Color3.fromRGB(235, 225, 200), Parent = model })
	part({ Name = "Roof", Size = Vector3.new(27, 1, 27), CFrame = at(0, 13, 0), Color = roofColor, Parent = model })
	part({
		Name = "Awning",
		Size = Vector3.new(24, 0.4, 5),
		CFrame = at(0, 11, -13.5) * CFrame.Angles(math.rad(-18), 0, 0),
		Color = roofColor,
		Parent = model,
	})
	part({ Name = "Counter", Size = Vector3.new(14, 3, 2), CFrame = at(0, 2.1, -8), Color = wood, Material = Enum.Material.Wood, Parent = model })
	local sign = part({ Name = "Sign", Size = Vector3.new(16, 3, 0.4), CFrame = at(0, 15.5, -11), Color = wood, Parent = model })
	surfaceText(sign, Enum.NormalId.Front, title, Color3.fromRGB(255, 230, 150), Color3.fromRGB(90, 55, 30))
	model.Parent = parent
	return model
end

local function buildHouse(parent, position, bodyColor, roofColor)
	local model = Instance.new("Model")
	model.Name = "House"
	part({ Name = "Body", Size = Vector3.new(16, 10, 14), CFrame = CFrame.new(position + Vector3.new(0, 5, 0)), Color = bodyColor, Parent = model })
	part({
		Name = "RoofLeft",
		Size = Vector3.new(18, 1, 9),
		CFrame = CFrame.new(position + Vector3.new(0, 12, -3.3)) * CFrame.Angles(math.rad(30), 0, 0),
		Color = roofColor,
		Parent = model,
	})
	part({
		Name = "RoofRight",
		Size = Vector3.new(18, 1, 9),
		CFrame = CFrame.new(position + Vector3.new(0, 12, 3.3)) * CFrame.Angles(math.rad(-30), 0, 0),
		Color = roofColor,
		Parent = model,
	})
	part({ Name = "Door", Size = Vector3.new(3, 6, 0.4), CFrame = CFrame.new(position + Vector3.new(0, 3, 7.1)), Color = Color3.fromRGB(110, 70, 40), Parent = model })
	model.Parent = parent
end

local function buildPalm(parent, position)
	local model = Instance.new("Model")
	model.Name = "Palm"
	part({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(14, 1.4, 1.4),
		CFrame = CFrame.new(position + Vector3.new(0, 7, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(140, 100, 60),
		Material = Enum.Material.Wood,
		Parent = model,
	})
	for i = 0, 5 do
		local angle = math.rad(i * 60)
		part({
			Name = "Leaf",
			Size = Vector3.new(1.6, 0.3, 8),
			CFrame = CFrame.new(position + Vector3.new(0, 14, 0)) * CFrame.Angles(0, angle, 0) * CFrame.new(0, -1, -3.5) * CFrame.Angles(math.rad(-20), 0, 0),
			Color = Color3.fromRGB(60, 160, 70),
			Material = Enum.Material.Grass,
			CanCollide = false,
			Parent = model,
		})
	end
	model.Parent = parent
end

local function buildLamp(parent, position)
	part({ Name = "LampPost", Size = Vector3.new(0.6, 9, 0.6), CFrame = CFrame.new(position + Vector3.new(0, 4.5, 0)), Color = Color3.fromRGB(50, 50, 55), Material = Enum.Material.Metal, Parent = parent })
	local bulb = part({ Name = "Lamp", Size = Vector3.new(1.4, 1.4, 1.4), CFrame = CFrame.new(position + Vector3.new(0, 9.5, 0)), Color = Color3.fromRGB(255, 220, 150), Material = Enum.Material.Neon, Parent = parent })
	local light = Instance.new("PointLight")
	light.Range = 18
	light.Brightness = 1.5
	light.Color = Color3.fromRGB(255, 210, 150)
	light.Parent = bulb
end

local function buildZoneGate(parent, x, text, color)
	local wood = Color3.fromRGB(120, 85, 55)
	part({ Name = "GatePost", Size = Vector3.new(1, 11, 1), CFrame = CFrame.new(x, 6, -8.5), Color = wood, Parent = parent })
	part({ Name = "GatePost", Size = Vector3.new(1, 11, 1), CFrame = CFrame.new(x, 6, 8.5), Color = wood, Parent = parent })
	local board = part({ Name = "GateBoard", Size = Vector3.new(0.6, 3, 18), CFrame = CFrame.new(x, 12, 0), Color = wood, Parent = parent })
	surfaceText(board, Enum.NormalId.Left, text, color, Color3.fromRGB(40, 30, 25))
	surfaceText(board, Enum.NormalId.Right, text, color, Color3.fromRGB(40, 30, 25))
end

-- Nhà xí gỗ nhỏ: nơi thu "phân thải" (nguyên liệu mồi nền cấp 1). Cửa hướng theo LookVector của origin.
local function buildOuthouse(parent, origin)
	local wood = Color3.fromRGB(125, 90, 55)
	local dark = Color3.fromRGB(95, 65, 40)
	local function at(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	local model = Instance.new("Model")
	model.Name = "Outhouse"
	local floor = part({ Name = "Floor", Size = Vector3.new(6, 0.6, 6), CFrame = at(0, 0.3, 0), Color = dark, Material = Enum.Material.WoodPlanks, Parent = model })
	part({ Name = "Back", Size = Vector3.new(6, 9, 0.5), CFrame = at(0, 5, 2.75), Color = wood, Material = Enum.Material.WoodPlanks, Parent = model })
	part({ Name = "Left", Size = Vector3.new(0.5, 9, 6), CFrame = at(-2.75, 5, 0), Color = wood, Material = Enum.Material.WoodPlanks, Parent = model })
	part({ Name = "Right", Size = Vector3.new(0.5, 9, 6), CFrame = at(2.75, 5, 0), Color = wood, Material = Enum.Material.WoodPlanks, Parent = model })
	part({ Name = "FrontTop", Size = Vector3.new(6, 2, 0.5), CFrame = at(0, 8.5, -2.75), Color = wood, Material = Enum.Material.WoodPlanks, Parent = model })
	part({
		Name = "Roof",
		Size = Vector3.new(7, 0.5, 7.5),
		CFrame = at(0, 9.9, 0) * CFrame.Angles(math.rad(-12), 0, 0),
		Color = Color3.fromRGB(90, 110, 80),
		Material = Enum.Material.CorrodedMetal,
		Parent = model,
	})
	-- Cánh cửa mở hé có lỗ hình trăng khuyết
	local door = part({
		Name = "Door",
		Size = Vector3.new(4.5, 7, 0.3),
		CFrame = at(-2.5, 4, -2.8) * CFrame.Angles(0, math.rad(-35), 0) * CFrame.new(2.25, 0, 0),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = model,
	})
	surfaceText(door, Enum.NormalId.Front, "☾", Color3.fromRGB(40, 25, 15))
	part({ Name = "Seat", Size = Vector3.new(4, 2, 2.5), CFrame = at(0, 1.6, 1.3), Color = dark, Material = Enum.Material.Wood, Parent = model })
	local hole = part({ Name = "Hole", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 1.6, 1.6), CFrame = at(0, 2.62, 1.3) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(40, 30, 20), CanCollide = false, Parent = model })
	-- Mấy con ruồi bay vo ve
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, 1, 0)
	attachment.Parent = hole
	local flies = Instance.new("ParticleEmitter")
	flies.Name = "Flies"
	flies.Color = ColorSequence.new(Color3.fromRGB(20, 20, 20))
	flies.Size = NumberSequence.new(0.15)
	flies.Lifetime = NumberRange.new(1.5, 2.5)
	flies.Speed = NumberRange.new(1, 3)
	flies.Rate = 6
	flies.SpreadAngle = Vector2.new(180, 180)
	flies.RotSpeed = NumberRange.new(-200, 200)
	flies.Parent = attachment
	billboard(floor, "🚽 NHÀ XÍ (thu phân thải)", Color3.fromRGB(230, 200, 140), 11.5)
	model.PrimaryPart = floor
	CollectionService:AddTag(model, tags.Outhouse)
	model.Parent = parent
	return model
end

-- Một cây lúa mì: vài thân vàng + bông lúa. Mỗi người chơi gặt được riêng (hồi lại theo thời gian).
local function buildWheat(parent, position, index)
	local model = Instance.new("Model")
	model.Name = "Wheat_" .. index
	local base = part({
		Name = "Base",
		Size = Vector3.new(3, 0.3, 3),
		CFrame = CFrame.new(position + Vector3.new(0, 0.15, 0)),
		Color = Color3.fromRGB(110, 80, 50),
		Material = Enum.Material.Ground,
		CanCollide = false,
		Parent = model,
	})
	for i = 1, 5 do
		local angle = (i / 5) * math.pi * 2
		local offset = Vector3.new(math.cos(angle) * 0.8, 0, math.sin(angle) * 0.8)
		local height = 3.6 + (i % 3) * 0.4
		part({
			Name = "Stalk",
			Size = Vector3.new(0.15, height, 0.15),
			CFrame = CFrame.new(position + offset + Vector3.new(0, height / 2, 0)) * CFrame.Angles(math.rad((i % 2) * 8 - 4), 0, math.rad((i % 3) * 6 - 6)),
			Color = Color3.fromRGB(200, 175, 80),
			CanCollide = false,
			Parent = model,
		})
		part({
			Name = "Ear",
			Size = Vector3.new(0.45, 1.2, 0.45),
			CFrame = CFrame.new(position + offset + Vector3.new(0, height + 0.5, 0)),
			Color = Color3.fromRGB(235, 200, 90),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			Parent = model,
		})
	end
	model.PrimaryPart = base
	CollectionService:AddTag(model, tags.Wheat)
	model.Parent = parent
	return model
end

local function buildWheatField(parent, minX, maxX, minZ, maxZ)
	local field = Instance.new("Model")
	field.Name = "WheatField"
	local center = Vector3.new((minX + maxX) / 2, 0, (minZ + maxZ) / 2)
	local soil = part({
		Name = "Soil",
		Size = Vector3.new(maxX - minX, 0.4, maxZ - minZ),
		CFrame = CFrame.new(center + Vector3.new(0, -0.05, 0)),
		Color = Color3.fromRGB(120, 85, 55),
		Material = Enum.Material.Ground,
		Parent = field,
	})
	-- Hàng rào thấp (chừa lối vào phía đường)
	local fence = Color3.fromRGB(150, 115, 75)
	part({ Name = "Fence", Size = Vector3.new(maxX - minX, 1.6, 0.4), CFrame = CFrame.new(center.X, 0.8, minZ), Color = fence, Parent = field })
	part({ Name = "Fence", Size = Vector3.new(0.4, 1.6, maxZ - minZ), CFrame = CFrame.new(minX, 0.8, center.Z), Color = fence, Parent = field })
	part({ Name = "Fence", Size = Vector3.new(0.4, 1.6, maxZ - minZ), CFrame = CFrame.new(maxX, 0.8, center.Z), Color = fence, Parent = field })
	local gap = 8
	local halfWidth = (maxX - minX) / 2
	local sideLength = halfWidth - gap / 2
	part({ Name = "Fence", Size = Vector3.new(sideLength, 1.6, 0.4), CFrame = CFrame.new(minX + sideLength / 2, 0.8, maxZ), Color = fence, Parent = field })
	part({ Name = "Fence", Size = Vector3.new(sideLength, 1.6, 0.4), CFrame = CFrame.new(maxX - sideLength / 2, 0.8, maxZ), Color = fence, Parent = field })
	billboard(soil, "🌾 RUỘNG LÚA MÌ", Color3.fromRGB(255, 225, 120), 7)

	local index = 0
	local columns, rows = 4, 3
	local stepX = (maxX - minX) / columns
	local stepZ = (maxZ - minZ - 6) / rows
	for row = 0, rows - 1 do
		for column = 0, columns - 1 do
			index += 1
			local x = minX + stepX * (column + 0.5)
			local z = minZ + 3 + stepZ * (row + 0.5) - 2
			buildWheat(field, Vector3.new(x, 0, z), index)
		end
	end
	field.Parent = parent
	return field
end

-- Bàn chế tạo + thớt mổ cá. Mặt trước hướng theo LookVector của origin.
local function buildCraftStation(parent, origin)
	local wood = Color3.fromRGB(140, 95, 55)
	local function at(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	local model = Instance.new("Model")
	model.Name = "CraftStation"
	local platform = part({ Name = "Platform", Size = Vector3.new(16, 0.4, 10), CFrame = at(0, 0.2, 0), Color = Color3.fromRGB(150, 140, 125), Material = Enum.Material.Slate, Parent = model })
	-- Mái che
	for _, x in { -7, 7 } do
		for _, z in { -4, 4 } do
			part({ Name = "Post", Size = Vector3.new(0.6, 9, 0.6), CFrame = at(x, 4.6, z), Color = wood, Parent = model })
		end
	end
	part({ Name = "Roof", Size = Vector3.new(17, 0.5, 11), CFrame = at(0, 9.3, 0), Color = Color3.fromRGB(70, 130, 90), Parent = model })
	-- Bàn chế tạo (bên trái) với nồi trộn mồi
	part({ Name = "Workbench", Size = Vector3.new(6, 3, 3), CFrame = at(-3.5, 1.9, 2), Color = wood, Material = Enum.Material.Wood, Parent = model })
	part({
		Name = "MixingPot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.6, 2.2, 2.2),
		CFrame = at(-4.5, 4.2, 2) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(70, 70, 75),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	part({ Name = "Sack", Size = Vector3.new(1.4, 1.6, 1.2), CFrame = at(-2, 4.2, 2.2), Color = Color3.fromRGB(210, 190, 140), Material = Enum.Material.Fabric, Parent = model })
	-- Thớt mổ cá (bên phải) với con dao và con cá
	part({ Name = "GuttingTable", Size = Vector3.new(6, 3, 3), CFrame = at(3.5, 1.9, 2), Color = Color3.fromRGB(110, 80, 50), Material = Enum.Material.Wood, Parent = model })
	part({ Name = "Board", Size = Vector3.new(4, 0.3, 2.2), CFrame = at(3.5, 3.55, 2), Color = Color3.fromRGB(220, 190, 140), Material = Enum.Material.Wood, Parent = model })
	part({ Name = "Fish", Shape = Enum.PartType.Ball, Size = Vector3.new(2.4, 0.7, 0.9), CFrame = at(3.2, 3.95, 2), Color = Color3.fromRGB(120, 160, 190), Parent = model })
	part({ Name = "Knife", Size = Vector3.new(1.4, 0.08, 0.3), CFrame = at(4.8, 3.75, 1.4) * CFrame.Angles(0, math.rad(20), 0), Color = Color3.fromRGB(210, 215, 225), Material = Enum.Material.Metal, Parent = model })
	local sign = part({ Name = "Sign", Size = Vector3.new(12, 2, 0.3), CFrame = at(0, 7.8, -4.5), Color = wood, Parent = model })
	surfaceText(sign, Enum.NormalId.Front, "BÀN CHẾ TẠO & THỚT MỔ CÁ", Color3.fromRGB(255, 235, 170), Color3.fromRGB(60, 45, 30))
	surfaceText(sign, Enum.NormalId.Back, "BÀN CHẾ TẠO & THỚT MỔ CÁ", Color3.fromRGB(255, 235, 170), Color3.fromRGB(60, 45, 30))
	model.PrimaryPart = platform
	CollectionService:AddTag(model, tags.Craft)
	model.Parent = parent
	return model
end

-- ===== Nơi tập luyện (phòng gym, võ đường quyền pháp, chỗ ngồi thiền) =====
local function facilityModel(facilityId, displayName, origin)
	local model = Instance.new("Model")
	model.Name = "Training_" .. facilityId
	model:SetAttribute("FacilityId", facilityId)
	model:SetAttribute("DisplayName", displayName)
	local floor = part({ Name = "Floor", Size = Vector3.new(18, 0.5, 16), CFrame = origin * CFrame.new(0, 0.25, 0), Color = Color3.fromRGB(120, 120, 125), Material = Enum.Material.Concrete, Parent = model })
	model.PrimaryPart = floor
	billboard(floor, displayName, Color3.fromRGB(255, 220, 120), 11)
	return model, floor
end

local function buildGym(parent, origin)
	local model = facilityModel("Gym", "🏋 Phòng Gym", origin)
	local metal = Color3.fromRGB(60, 60, 65)
	for _, x in { -5, 5 } do
		part({ Name = "Bench", Size = Vector3.new(2, 1.5, 6), CFrame = origin * CFrame.new(x, 1.25, 2), Color = Color3.fromRGB(40, 40, 45), Parent = model })
		part({ Name = "Bar", Shape = Enum.PartType.Cylinder, Size = Vector3.new(6, 0.3, 0.3), CFrame = origin * CFrame.new(x, 4, -0.5), Color = metal, Material = Enum.Material.Metal, Parent = model })
		for _, side in { -1, 1 } do
			part({ Name = "Plate", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 2, 2), CFrame = origin * CFrame.new(x + side * 2.6, 4, -0.5), Color = Color3.fromRGB(30, 30, 30), Parent = model })
		end
	end
	part({ Name = "Mirror", Size = Vector3.new(16, 7, 0.3), CFrame = origin * CFrame.new(0, 4, 7.8), Color = Color3.fromRGB(200, 220, 235), Material = Enum.Material.Glass, Transparency = 0.3, Parent = model })
	CollectionService:AddTag(model, tags.Training)
	model.Parent = parent
end

local function buildDojo(parent, origin)
	local model = facilityModel("Dojo", "🥋 Võ Đường Quyền Pháp", origin)
	part({ Name = "Tatami", Size = Vector3.new(16, 0.2, 14), CFrame = origin * CFrame.new(0, 0.6, 0), Color = Color3.fromRGB(200, 185, 130), Material = Enum.Material.Fabric, Parent = model })
	for _, x in { -5, 0, 5 } do
		part({ Name = "WoodenDummy", Shape = Enum.PartType.Cylinder, Size = Vector3.new(5, 1.4, 1.4), CFrame = origin * CFrame.new(x, 3.2, 5) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(130, 90, 55), Material = Enum.Material.Wood, Parent = model })
		part({ Name = "DummyArm", Size = Vector3.new(2.4, 0.3, 0.3), CFrame = origin * CFrame.new(x, 3.6, 4.2), Color = Color3.fromRGB(110, 75, 45), Parent = model })
	end
	for _, x in { -8.5, 8.5 } do
		part({ Name = "Pillar", Size = Vector3.new(1, 10, 1), CFrame = origin * CFrame.new(x, 5.5, 7.5), Color = Color3.fromRGB(150, 40, 35), Parent = model })
	end
	part({ Name = "Beam", Size = Vector3.new(19, 1, 1.2), CFrame = origin * CFrame.new(0, 10.5, 7.5), Color = Color3.fromRGB(40, 30, 25), Parent = model })
	CollectionService:AddTag(model, tags.Training)
	model.Parent = parent
end

local function buildMeditation(parent, origin)
	local model = facilityModel("Meditation", "🧘 Chỗ Ngồi Thiền", origin)
	model.PrimaryPart.Color = Color3.fromRGB(150, 150, 140)
	model.PrimaryPart.Material = Enum.Material.Slate
	for i = 0, 5 do
		local angle = math.rad(i * 60)
		part({ Name = "Cushion", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 2.4, 2.4), CFrame = origin * CFrame.new(math.cos(angle) * 5, 0.75, math.sin(angle) * 5) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(190, 80, 60), Material = Enum.Material.Fabric, Parent = model })
	end
	part({ Name = "Trunk", Size = Vector3.new(1.4, 10, 1.4), CFrame = origin * CFrame.new(0, 5.5, 0), Color = Color3.fromRGB(110, 80, 55), Material = Enum.Material.Wood, Parent = model })
	part({ Name = "Canopy", Shape = Enum.PartType.Ball, Size = Vector3.new(12, 8, 12), CFrame = origin * CFrame.new(0, 11, 0), Color = Color3.fromRGB(240, 160, 190), Material = Enum.Material.Grass, CanCollide = false, Parent = model })
	CollectionService:AddTag(model, tags.Training)
	model.Parent = parent
end

local function buildZone(parent, zoneId, minX, maxX)
	local zone = part({
		Name = "Zone_" .. zoneId,
		Size = Vector3.new(maxX - minX, 8, 440),
		CFrame = CFrame.new((minX + maxX) / 2, -5, 0), -- mặt trên ở y = -1 (mặt nước)
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
	})
	zone:SetAttribute("ZoneId", zoneId)
	CollectionService:AddTag(zone, tags.Zone)
end

function MapBuilder.build(worldTags)
	tags = worldTags
	local map = Instance.new("Model")
	map.Name = Config.World.MapName

	-- Địa hình: đất liền (x < 0), bãi cát, biển (x > 10)
	local terrain = workspace.Terrain
	terrain:FillBlock(CFrame.new(-170, -8, 0), Vector3.new(340, 16, 440), Enum.Material.Grass)
	terrain:FillBlock(CFrame.new(-10, -8, 0), Vector3.new(40, 16, 440), Enum.Material.Sand)
	terrain:FillBlock(CFrame.new(270, -10.5, 0), Vector3.new(520, 19, 440), Enum.Material.Water)
	terrain:FillBlock(CFrame.new(270, -26, 0), Vector3.new(520, 12, 440), Enum.Material.Sand)
	terrain:FillBlock(CFrame.new(18, -14, 0), Vector3.new(16, 12, 440), Enum.Material.Sand)

	-- Cầu cảng dài ra biển (x từ -10 đến 370)
	local pier = Instance.new("Model")
	pier.Name = "Pier"
	for i = 0, 18 do
		local x = -10 + i * 20 + 10
		part({
			Name = "Deck",
			Size = Vector3.new(20, 1, 16),
			CFrame = CFrame.new(x, 0, 0), -- mặt sàn ở y = 0.5, thấp để đi từ bãi cát lên dễ dàng
			Color = if i % 2 == 0 then Color3.fromRGB(160, 115, 70) else Color3.fromRGB(150, 105, 62),
			Material = Enum.Material.WoodPlanks,
			Parent = pier,
		})
		for _, z in { -7, 7 } do
			part({
				Name = "Pillar",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(22, 1.2, 1.2),
				CFrame = CFrame.new(x - 10, -11, z) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(100, 70, 45),
				Material = Enum.Material.Wood,
				Parent = pier,
			})
		end
	end
	pier.Parent = map

	-- Vùng câu
	local zones = Instance.new("Folder")
	zones.Name = "FishingZones"
	buildZone(zones, "Harbor", 10, 130)
	buildZone(zones, "OpenSea", 130, 250)
	buildZone(zones, "Abyss", 250, 530)
	zones.Parent = map

	local gates = Instance.new("Folder")
	gates.Name = "ZoneGates"
	local function gateText(zoneId)
		local zone = ZoneData[zoneId]
		return string.format("%s  •  Cấp %d+", string.upper(zone.Name), zone.RequiredLevel)
	end
	buildZoneGate(gates, 12, gateText("Harbor"), Color3.fromRGB(150, 230, 255))
	buildZoneGate(gates, 130, gateText("OpenSea"), Color3.fromRGB(120, 170, 255))
	buildZoneGate(gates, 250, gateText("Abyss"), Color3.fromRGB(200, 120, 255))
	gates.Parent = map

	-- Thị trấn
	local town = Instance.new("Folder")
	town.Name = "Town"
	part({ Name = "Road", Size = Vector3.new(84, 0.5, 10), CFrame = CFrame.new(-52, -0.05, 0), Color = Color3.fromRGB(160, 150, 135), Material = Enum.Material.Cobblestone, Parent = town })
	part({ Name = "ShopRoad", Size = Vector3.new(8, 0.5, 26), CFrame = CFrame.new(-95, -0.05, -17), Color = Color3.fromRGB(160, 150, 135), Material = Enum.Material.Cobblestone, Parent = town })
	part({ Name = "QuestRoad", Size = Vector3.new(8, 0.5, 26), CFrame = CFrame.new(-95, -0.05, 17), Color = Color3.fromRGB(160, 150, 135), Material = Enum.Material.Cobblestone, Parent = town })
	part({ Name = "FarmPath", Size = Vector3.new(72, 0.4, 6), CFrame = CFrame.new(-130, -0.1, 0), Color = Color3.fromRGB(150, 120, 85), Material = Enum.Material.Ground, Parent = town })

	-- Khu chế tạo cạnh bãi biển, nhà xí và ruộng lúa mì ở cuối làng
	buildCraftStation(town, CFrame.lookAt(Vector3.new(-36, 0, -24), Vector3.new(-36, 0, 0)))
	buildOuthouse(town, CFrame.lookAt(Vector3.new(-115, 0, -14), Vector3.new(-115, 0, 0)))
	buildWheatField(town, -162, -124, -46, -12)

	-- Khu tập luyện phía bắc thị trấn
	buildGym(town, CFrame.lookAt(Vector3.new(-62, 0, 44), Vector3.new(-62, 0, 0)))
	buildDojo(town, CFrame.lookAt(Vector3.new(-32, 0, 44), Vector3.new(-32, 0, 0)))
	buildMeditation(town, CFrame.new(-135, 0, 36))

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(-60, 0.3, 0)
	spawn.Color = Color3.fromRGB(90, 170, 220)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Parent = town

	local shopOrigin = CFrame.lookAt(Vector3.new(-95, 0, -44), Vector3.new(-95, 0, 0))
	buildStall(town, shopOrigin, Color3.fromRGB(200, 60, 50), "TIỆM TẠP HÓA ÔNG TƯ")
	buildNpc(town, {
		Name = "ShopKeeper",
		DisplayName = "Ông Tư",
		Role = "Bán Mọi Thứ",
		CFrame = shopOrigin * CFrame.new(0, 0.6, -4),
		Shirt = Color3.fromRGB(200, 70, 60),
		Pants = Color3.fromRGB(60, 60, 80),
		Hat = Color3.fromRGB(220, 190, 120),
		Tag = tags.Shop,
	})

	local questOrigin = CFrame.lookAt(Vector3.new(-95, 0, 44), Vector3.new(-95, 0, 0))
	buildStall(town, questOrigin, Color3.fromRGB(50, 110, 200), "NHÀ LÀNG - BÀ NĂM")
	buildNpc(town, {
		Name = "QuestGiver",
		DisplayName = "Bà Năm",
		Role = "Giao Nhiệm Vụ",
		CFrame = questOrigin * CFrame.new(0, 0.6, -4),
		Shirt = Color3.fromRGB(70, 120, 200),
		Pants = Color3.fromRGB(50, 50, 60),
		Tag = tags.Quest,
	})

	-- Bảng hướng dẫn cạnh chỗ hồi sinh
	local board = part({
		Name = "GuideBoard",
		Size = Vector3.new(18, 10, 0.5),
		CFrame = CFrame.lookAt(Vector3.new(-60, 6, -12), Vector3.new(-60, 6, 0)),
		Color = Color3.fromRGB(110, 75, 45),
		Parent = town,
	})
	surfaceText(
		board,
		Enum.NormalId.Front,
		"THỊ TRẤN VEN BIỂN\nG: rải mồi nền (tạo BỌT NƯỚC) • R: gắn mồi • E: thả câu vào bọt\nKhông có bọt nước = chỉ câu được giày!\nNhà xí + ruộng lúa → mồi nền cấp 1 (Bàn Chế Tạo)\nMổ cá → nguyên liệu mồi cấp cao • Giữ/nhả để kéo cá\nA/D né đòn • 1-6 dùng kỹ năng",
		Color3.fromRGB(255, 240, 200),
		Color3.fromRGB(60, 40, 25)
	)

	for _, pos in { Vector3.new(-150, 0, -80), Vector3.new(-150, 0, 80), Vector3.new(-175, 0, 0), Vector3.new(-55, 0, -95), Vector3.new(-55, 0, 95), Vector3.new(-200, 0, -60), Vector3.new(-200, 0, 60) } do
		buildHouse(town, pos, Color3.fromRGB(math.random(200, 250), math.random(190, 240), math.random(160, 220)), Color3.fromRGB(math.random(120, 200), math.random(50, 90), math.random(40, 70)))
	end
	for _, z in { -150, -110, -70, -30, 30, 70, 110, 150 } do
		buildPalm(town, Vector3.new(-18 + math.random(-6, 6), 0, z + math.random(-5, 5)))
	end
	for _, x in { -80, -55, -30 } do
		buildLamp(town, Vector3.new(x, 0, -7))
		buildLamp(town, Vector3.new(x, 0, 7))
	end
	town.Parent = map

	map.Parent = workspace

	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.2
	Lighting.OutdoorAmbient = Color3.fromRGB(140, 140, 150)
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.25
		atmosphere.Haze = 1
		atmosphere.Color = Color3.fromRGB(200, 220, 240)
		atmosphere.Parent = Lighting
	end
end

return MapBuilder
