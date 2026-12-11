-- Kit (HÌNH ẢNH — phiên đồ họa): bộ công cụ dựng khối dùng chung cho MapBuilder và các module con trong World/.
--   * part(props)      : Part neo cứng, mặt trơn. props.ClassName = "WedgePart" | "CornerWedgePart" | ...
--   * decor(props)     : như part nhưng là đồ trang trí (CanQuery/CanTouch = false, không va chạm nếu props.Solid ~= true)
--   * nightLight(...)  : đăng ký đèn / cửa sổ để Environment bật tắt theo ngày đêm
--   * surfaceText / billboard / label : chữ trên bề mặt và chữ nổi
--   * rng              : Random cố định hạt giống để map dựng ra lần nào cũng giống nhau

local Kit = {}

Kit.rng = Random.new(20261211)

-- Danh sách đèn ban đêm: { Part, Light, DayColor, NightColor, DayMaterial }
Kit.NightLights = {}

-- Bảng màu chung lấy cảm hứng từ phim (gỗ cầu tàu, ghế nhựa đỏ, mái tôn, tường vàng nhạt...)
Kit.Colors = {
	Wood = Color3.fromRGB(150, 108, 70),
	WoodDark = Color3.fromRGB(96, 68, 44),
	WoodPale = Color3.fromRGB(190, 150, 105),
	Pile = Color3.fromRGB(62, 50, 40),
	Iron = Color3.fromRGB(45, 47, 52),
	Concrete = Color3.fromRGB(175, 170, 160),
	Paving = Color3.fromRGB(196, 186, 168),
	Cobble = Color3.fromRGB(150, 140, 128),
	StoolRed = Color3.fromRGB(205, 38, 38),
	StoolBlue = Color3.fromRGB(40, 110, 200),
	TinRoof = Color3.fromRGB(150, 160, 165),
	TileRoof = Color3.fromRGB(180, 80, 50),
	Glass = Color3.fromRGB(70, 95, 115),
	WarmLight = Color3.fromRGB(255, 205, 140),
	Gold = Color3.fromRGB(240, 190, 60),
	Leaf = Color3.fromRGB(70, 150, 70),
	LeafDark = Color3.fromRGB(45, 115, 55),
	Sand = Color3.fromRGB(226, 205, 160),
}

local function apply(p, props, skip)
	for key, value in props do
		if not skip[key] then
			p[key] = value
		end
	end
end

local SKIP = { ClassName = true, Parent = true, Solid = true, Decor = true }

function Kit.part(props)
	local p = Instance.new(props.ClassName or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	apply(p, props, SKIP)
	p.Parent = props.Parent
	return p
end

-- Đồ trang trí: không bị raycast (camera, chuột, logic) chạm vào, không va chạm trừ khi Solid = true
function Kit.decor(props)
	local p = Instance.new(props.ClassName or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanQuery = false
	p.CanTouch = false
	p.CanCollide = props.Solid == true
	apply(p, props, SKIP)
	p.Parent = props.Parent
	return p
end

function Kit.model(name, parent)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

function Kit.folder(name, parent)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- Khối trụ đứng theo trục Y (Part.Cylinder mặc định nằm theo trục X).
-- props.Size = (đường kính, chiều cao, đường kính). props.Decor = true -> đồ trang trí.
function Kit.pillar(props)
	props.Shape = Enum.PartType.Cylinder
	props.CFrame = props.CFrame * CFrame.Angles(0, 0, math.rad(90))
	local size = props.Size
	props.Size = Vector3.new(size.Y, size.X, size.Z)
	if props.Decor then
		return Kit.decor(props)
	end
	return Kit.part(props)
end

-- Đĩa phẳng nằm ngang (trụ dẹt)
function Kit.disc(props)
	props.Shape = Enum.PartType.Cylinder
	local size = props.Size
	props.Size = Vector3.new(size.Y, size.X, size.Z)
	props.CFrame = props.CFrame * CFrame.Angles(0, 0, math.rad(90))
	return Kit.decor(props)
end

-- Thanh nối hai điểm (dây, cột xiên, gióng tre...)
function Kit.beam(a, b, thickness, props)
	local length = (b - a).Magnitude
	props.Size = Vector3.new(thickness, thickness, length)
	props.CFrame = CFrame.lookAt((a + b) / 2, b)
	return Kit.decor(props)
end

-- Đăng ký phần phát sáng ban đêm. light có thể nil (chỉ đổi vật liệu / màu, ví dụ cửa sổ)
function Kit.nightLight(partInstance, light, nightColor)
	table.insert(Kit.NightLights, {
		Part = partInstance,
		Light = light,
		DayColor = partInstance.Color,
		NightColor = nightColor or Kit.Colors.WarmLight,
		DayMaterial = partInstance.Material,
	})
	if light then
		light.Enabled = false
	end
end

function Kit.pointLight(parent, color, range, brightness)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

-- Chữ trên mặt Part
function Kit.surfaceText(target, face, text, textColor, background, font)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.4
	gui.Parent = target
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = background or Color3.fromRGB(60, 40, 25)
	label.BackgroundTransparency = if background then 0 else 1
	label.TextColor3 = textColor or Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = font or Enum.Font.GothamBlack
	label.Text = text
	label.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.05, 0)
	padding.PaddingRight = UDim.new(0.05, 0)
	padding.PaddingTop = UDim.new(0.08, 0)
	padding.PaddingBottom = UDim.new(0.08, 0)
	padding.Parent = label
	return gui, label
end

-- Biển hiệu: một tấm bảng có chữ hai mặt (hoặc một mặt)
function Kit.sign(parent, cframe, size, text, textColor, background, twoSided)
	local board = Kit.decor({
		Name = "Sign",
		Size = size,
		CFrame = cframe,
		Color = background,
		Material = Enum.Material.SmoothPlastic,
		Solid = true,
		Parent = parent,
	})
	Kit.surfaceText(board, Enum.NormalId.Front, text, textColor, background)
	if twoSided then
		Kit.surfaceText(board, Enum.NormalId.Back, text, textColor, background)
	end
	return board
end

function Kit.billboard(adornee, text, color, offsetY, width)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromOffset(width or 240, 40)
	gui.StudsOffset = Vector3.new(0, offsetY or 3, 0)
	gui.MaxDistance = 110
	gui.LightInfluence = 0
	gui.Adornee = adornee
	gui.Parent = adornee
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.25
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.Text = text
	label.Parent = gui
	return gui
end

-- Hạt bay lơ lửng (bụi, đom đóm, khói...) gắn vào một Attachment
function Kit.emitter(parent, props)
	local attachment = Instance.new("Attachment")
	attachment.Position = props.Offset or Vector3.zero
	attachment.Parent = parent
	local emitter = Instance.new("ParticleEmitter")
	for key, value in props do
		if key ~= "Offset" then
			emitter[key] = value
		end
	end
	emitter.Parent = attachment
	return emitter
end

-- Màu ngẫu nhiên quanh một màu gốc (biến thiên nhẹ độ sáng)
function Kit.vary(color, amount)
	local h, s, v = color:ToHSV()
	local d = (Kit.rng:NextNumber() - 0.5) * 2 * (amount or 0.08)
	return Color3.fromHSV(h, s, math.clamp(v + d, 0, 1))
end

function Kit.pick(list)
	return list[Kit.rng:NextInteger(1, #list)]
end

-- Điểm đến của dịch chuyển nhanh (TeleportService): Part vô hình tag "TeleportPoint", attribute Destination.
-- Nhân vật đứng tại vị trí Part (mặt đất), quay mặt theo LookVector.
function Kit.teleportPoint(parent, destination, position, lookAt)
	local point = Kit.decor({
		Name = "TeleportPoint_" .. destination,
		Size = Vector3.new(2, 0.2, 2),
		CFrame = CFrame.lookAt(position, Vector3.new(lookAt.X, position.Y, lookAt.Z)),
		Transparency = 1,
		Parent = parent,
	})
	point:SetAttribute("Destination", destination)
	game:GetService("CollectionService"):AddTag(point, "TeleportPoint")
	return point
end

-- Đếm số BasePart trong một cây Instance (dùng để kiểm hiệu năng)
function Kit.countParts(root)
	local count = 0
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

return Kit
