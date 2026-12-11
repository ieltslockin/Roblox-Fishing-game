-- Town (HÌNH ẢNH — phiên đồ họa): thị trấn ven biển kiểu Việt Nam pha chút tiên hiệp (theo phim).
--   * Phố ven biển (lan can, cọ, xe nước mía, bàn ghế nhựa), cổng làng có tượng cá vàng, quảng trường + đài phun nước
--   * Phố nhà ống nhiều màu (ban công, mái tôn, bồn nước inox, biển hiệu), cột điện dây chằng chịt, xe máy
--   * Tiệm Ông Tư, nhà Bà Năm (nhà cấp bốn sân gạch), chòi chế tạo + thớt mổ cá, hồ câu + nhà xí trên cọc,
--     ruộng lúa mì, khu tập luyện (Gym, Võ Đường, Thiền), dãy cao ốc phía xa, đồi núi bao quanh.
--
-- Mọi tọa độ: x < 10 là đất liền, mặt đất y = 0. Hướng biển: +X.

local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.Kit)
local Characters = require(script.Parent.Characters)
local Harbor = require(script.Parent.Harbor)

local Town = {}

local C = Kit.Colors
local rad = math.rad
local rng = Kit.rng
local part, decor = Kit.part, Kit.decor

local tags = {}

-- ===== Tiện ích dựng nhà =====
-- Mái hai dốc: cf = tâm đỉnh tường, nóc chạy theo trục X cục bộ, hai mái đổ về ±Z
local function gableRoof(parent, cf, width, depth, rise, color, material, overhang)
	local o = overhang or 1
	for _, side in { -1, 1 } do
		decor({
			Name = "Roof",
			ClassName = "WedgePart",
			Size = Vector3.new(width + o * 2, rise, depth / 2 + o),
			CFrame = cf
				* CFrame.new(0, rise / 2, side * (depth / 4 + o / 2))
				* CFrame.Angles(0, if side < 0 then 0 else math.pi, 0),
			Color = color,
			Material = material or Enum.Material.Slate,
			Solid = true,
			Parent = parent,
		})
	end
	decor({
		Name = "Ridge",
		Size = Vector3.new(width + o * 2, 0.35, 0.6),
		CFrame = cf * CFrame.new(0, rise + 0.1, 0),
		Color = color:Lerp(Color3.new(0, 0, 0), 0.25),
		Parent = parent,
	})
end

local function window(parent, cf, size)
	decor({
		Name = "WindowFrame",
		Size = size + Vector3.new(0.4, 0.4, 0),
		CFrame = cf * CFrame.new(0, 0, 0.05),
		Color = Color3.fromRGB(235, 235, 228),
		Parent = parent,
	})
	local glass = decor({
		Name = "Window",
		Size = size + Vector3.new(0, 0, 0.1),
		CFrame = cf,
		Color = C.Glass,
		Material = Enum.Material.Glass,
		Reflectance = 0.15,
		Parent = parent,
	})
	Kit.nightLight(glass, nil, Color3.fromRGB(255, 214, 150))
	return glass
end

local SHOP_SIGNS = {
	{ "CÀ PHÊ VỢT", Color3.fromRGB(120, 60, 30), Color3.fromRGB(255, 230, 180) },
	{ "PHỞ BÒ GIA TRUYỀN", Color3.fromRGB(200, 40, 40), Color3.fromRGB(255, 240, 120) },
	{ "SỬA XE MÁY", Color3.fromRGB(30, 80, 160), Color3.fromRGB(255, 255, 255) },
	{ "CẦN CÂU • MỒI CÂU", Color3.fromRGB(20, 120, 110), Color3.fromRGB(255, 255, 200) },
	{ "BÁNH MÌ NÓNG GIÒN", Color3.fromRGB(230, 160, 30), Color3.fromRGB(90, 30, 10) },
	{ "HẢI SẢN TƯƠI SỐNG", Color3.fromRGB(30, 110, 190), Color3.fromRGB(255, 240, 120) },
	{ "TIỆM VÀNG KIM CÂN", Color3.fromRGB(160, 20, 20), Color3.fromRGB(255, 210, 80) },
	{ "NHÀ NGHỈ BIỂN XANH", Color3.fromRGB(40, 140, 90), Color3.fromRGB(255, 255, 255) },
	{ "KARAOKE CÁ VOI", Color3.fromRGB(110, 40, 150), Color3.fromRGB(255, 200, 255) },
	{ "TẠP HÓA CÔ BA", Color3.fromRGB(190, 80, 30), Color3.fromRGB(255, 250, 220) },
	{ "NƯỚC ĐÁ • BIA HƠI", Color3.fromRGB(30, 90, 60), Color3.fromRGB(255, 240, 150) },
	{ "CƠM TẤM SƯỜN", Color3.fromRGB(200, 120, 30), Color3.fromRGB(60, 20, 10) },
}
local FACADES = {
	Color3.fromRGB(245, 222, 140),
	Color3.fromRGB(170, 215, 195),
	Color3.fromRGB(240, 185, 170),
	Color3.fromRGB(170, 200, 235),
	Color3.fromRGB(245, 240, 225),
	Color3.fromRGB(225, 200, 235),
	Color3.fromRGB(250, 205, 120),
	Color3.fromRGB(200, 225, 150),
}

-- Nhà ống: front = CFrame mặt đất giữa mặt tiền, LookVector hướng ra phố
local function tubeHouse(parent, front, width, floors, signIndex, simple)
	local model = Kit.model("TubeHouse", parent)
	local depth = 16
	local storey = 7
	local height = floors * storey
	local color = Kit.pick(FACADES)
	local function at(x, y, z)
		return front * CFrame.new(x, y, z)
	end
	part({
		Name = "Body",
		Size = Vector3.new(width, height, depth),
		CFrame = at(0, height / 2, depth / 2),
		Color = color,
		Material = Enum.Material.Concrete,
		Parent = model,
	})
	-- Nhà hàng sau (simple): chỉ thân nhà, cửa sổ tầng trên và mái — đỡ tốn Part
	if not simple then
		-- Tầng trệt: cửa cuốn kéo lên một nửa, lòng nhà tối
		decor({
			Name = "ShopInside",
			Size = Vector3.new(width - 1.6, 5.2, 0.3),
			CFrame = at(0, 2.6, 0.2),
			Color = Color3.fromRGB(40, 34, 30),
			Parent = model,
		})
		decor({
			Name = "Shutter",
			Size = Vector3.new(width - 1.6, 2.2, 0.25),
			CFrame = at(0, 4.1, -0.05),
			Color = Color3.fromRGB(150, 155, 160),
			Material = Enum.Material.CorrodedMetal,
			Parent = model,
		})
		local inner = decor({
			Name = "ShopLight",
			Size = Vector3.new(width - 2.4, 0.3, 0.3),
			CFrame = at(0, 2.8, 0.1),
			Color = Color3.fromRGB(255, 240, 200),
			Parent = model,
		})
		Kit.nightLight(inner, nil, Color3.fromRGB(255, 240, 200))
		local sign = SHOP_SIGNS[(signIndex - 1) % #SHOP_SIGNS + 1]
		Kit.sign(
			model,
			at(0, 6.1, -0.3),
			Vector3.new(width - 0.6, 1.5, 0.3),
			sign[1],
			sign[3],
			sign[2],
			false
		)
		-- Mái hiên bạt sọc che trước cửa hàng
		local stripeA = Kit.pick({
			Color3.fromRGB(210, 50, 45),
			Color3.fromRGB(40, 120, 200),
			Color3.fromRGB(40, 150, 90),
			Color3.fromRGB(240, 170, 40),
		})
		local stripes = 5
		for i = 0, stripes - 1 do
			decor({
				Name = "Awning",
				Size = Vector3.new((width - 0.4) / stripes, 0.15, 3),
				CFrame = at(-width / 2 + 0.2 + (width - 0.4) / stripes * (i + 0.5), 5.15, -1.35)
					* CFrame.Angles(rad(18), 0, 0),
				Color = if i % 2 == 0 then stripeA else Color3.fromRGB(245, 242, 235),
				Material = Enum.Material.Fabric,
				Parent = model,
			})
		end
		-- Biển dọc (đặc trưng phố Việt) ở một số nhà
		if rng:NextNumber() < 0.5 then
			local vertical, verticalLabel = Kit.sign(
				model,
				at(width / 2 - 0.4, 9.5, -1) * CFrame.Angles(0, rad(90), 0),
				Vector3.new(1.4, 5, 0.25),
				sign[1],
				sign[3],
				sign[2],
				true
			)
			verticalLabel.TextWrapped = true
			for _, gui in vertical:GetChildren() do
				local label = gui:FindFirstChildWhichIsA("TextLabel")
				if label then
					label.TextWrapped = true
				end
			end
			Kit.nightLight(vertical, nil, sign[2]:Lerp(Color3.new(1, 1, 1), 0.2))
		end
	end
	-- Các tầng trên: cửa sổ + ban công + chậu cây + cục nóng điều hòa
	for floor = 1, floors - 1 do
		local y = floor * storey
		window(model, at(0, y + 3.4, -0.08), Vector3.new(width * 0.5, 3.2, 0.2))
		if simple then
			continue
		end
		-- Cửa chớp xanh hai bên cửa sổ
		for _, sx in { -1, 1 } do
			decor({
				Name = "Shutter",
				Size = Vector3.new(width * 0.13, 3.3, 0.15),
				CFrame = at(sx * (width * 0.25 + width * 0.08), y + 3.4, -0.12),
				Color = Color3.fromRGB(70, 140, 110),
				Material = Enum.Material.WoodPlanks,
				Parent = model,
			})
		end
		decor({
			Name = "Balcony",
			Size = Vector3.new(width - 0.4, 0.35, 1.8),
			CFrame = at(0, y + 0.9, -0.9),
			Color = color:Lerp(Color3.new(1, 1, 1), 0.3),
			Solid = true,
			Parent = model,
		})
		decor({
			Name = "Railing",
			Size = Vector3.new(width - 0.4, 1.1, 0.15),
			CFrame = at(0, y + 1.6, -1.75),
			Color = Color3.fromRGB(60, 60, 64),
			Material = Enum.Material.DiamondPlate,
			Transparency = 0.15,
			Parent = model,
		})
		if rng:NextNumber() < 0.6 then
			decor({
				Name = "Plant",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1.4, 1.2, 1.4),
				CFrame = at(width / 2 - 1.2, y + 2, -1),
				Color = Kit.vary(C.Leaf, 0.1),
				Material = Enum.Material.Grass,
				Parent = model,
			})
		end
		if rng:NextNumber() < 0.5 then
			decor({
				Name = "ACUnit",
				Size = Vector3.new(1.6, 1.1, 0.8),
				CFrame = at(-width / 2 + 1.3, y + 5.6, -0.4),
				Color = Color3.fromRGB(230, 230, 230),
				Parent = model,
			})
		end
	end
	-- Mái: mái tôn dốc hoặc sân thượng có bồn nước inox
	if rng:NextNumber() < 0.45 then
		gableRoof(
			model,
			at(0, height, depth / 2),
			width,
			depth,
			3,
			Kit.vary(C.TinRoof, 0.1),
			Enum.Material.CorrodedMetal,
			0.4
		)
	else
		decor({
			Name = "Parapet",
			Size = Vector3.new(width, 1, 0.4),
			CFrame = at(0, height + 0.5, 0.2),
			Color = color,
			Parent = model,
		})
		decor({
			Name = "WaterTank",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(3, 1.8, 1.8),
			CFrame = at(1, height + 2.4, depth - 3),
			Color = Color3.fromRGB(205, 210, 215),
			Material = Enum.Material.Metal,
			Parent = model,
		})
		decor({
			Name = "TankStand",
			Size = Vector3.new(2.4, 1.4, 1.4),
			CFrame = at(1, height + 0.7, depth - 3),
			Color = C.Iron,
			Parent = model,
		})
	end
	return model
end

-- ===== Cây cối =====
local function palm(parent, position, height)
	local h = height or (12 + rng:NextNumber() * 4)
	local lean = rng:NextNumber() * 0.25
	local yaw = rng:NextNumber() * math.pi * 2
	local base = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	local segments = 4
	local top = base
	for i = 1, segments do
		local cf = base
			* CFrame.Angles(lean * i / segments, 0, 0)
			* CFrame.new(0, h / segments * (i - 0.5), 0)
		decor({
			Name = "Trunk",
			Size = Vector3.new(1.1 - i * 0.1, h / segments + 0.2, 1.1 - i * 0.1),
			CFrame = cf,
			Color = Color3.fromRGB(150, 115, 75),
			Material = Enum.Material.Wood,
			Parent = parent,
		})
		top = cf * CFrame.new(0, h / segments / 2, 0)
	end
	for i = 0, 6 do
		local angle = i / 7 * math.pi * 2
		decor({
			Name = "Frond",
			Size = Vector3.new(1.7, 0.22, 4),
			CFrame = CFrame.new(top.Position)
				* CFrame.Angles(0, angle, 0)
				* CFrame.Angles(rad(12), 0, 0)
				* CFrame.new(0, 0, -2),
			Color = Kit.vary(Color3.fromRGB(70, 165, 75), 0.08),
			Material = Enum.Material.Grass,
			Parent = parent,
		})
		-- Nửa ngoài của tàu lá rủ xuống
		decor({
			Name = "FrondTip",
			Size = Vector3.new(1.4, 0.2, 4),
			CFrame = CFrame.new(top.Position)
				* CFrame.Angles(0, angle, 0)
				* CFrame.Angles(rad(12), 0, 0)
				* CFrame.new(0, 0, -3.9)
				* CFrame.Angles(rad(-38), 0, 0)
				* CFrame.new(0, 0, -1.9),
			Color = Kit.vary(Color3.fromRGB(60, 150, 70), 0.08),
			Material = Enum.Material.Grass,
			Parent = parent,
		})
	end
	for i = 0, 2 do
		decor({
			Name = "Coconut",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.8,
			CFrame = CFrame.new(top.Position) * CFrame.Angles(0, i * 2.1, 0) * CFrame.new(0.5, -0.7, 0),
			Color = Color3.fromRGB(90, 120, 50),
			Parent = parent,
		})
	end
end

local function roundTree(parent, position, scale, blossom)
	local s = scale or 1
	decor({
		Name = "Trunk",
		Size = Vector3.new(1.2, 6, 1.2) * s,
		CFrame = CFrame.new(position + Vector3.new(0, 3 * s, 0)),
		Color = Color3.fromRGB(110, 80, 55),
		Material = Enum.Material.Wood,
		Solid = true,
		Parent = parent,
	})
	local leaf = if blossom then Color3.fromRGB(245, 170, 200) else C.Leaf
	for i, offset in { Vector3.new(0, 7.5, 0), Vector3.new(1.8, 6.4, 0.8), Vector3.new(-1.6, 6.6, -0.9) } do
		decor({
			Name = "Canopy",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * (if i == 1 then 6.5 else 4.5) * s,
			CFrame = CFrame.new(position + offset * s),
			Color = Kit.vary(leaf, 0.07),
			Material = Enum.Material.Grass,
			Parent = parent,
		})
	end
end

local function bush(parent, position)
	decor({
		Name = "Bush",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(3, 2, 3),
		CFrame = CFrame.new(position + Vector3.new(0, 0.6, 0)),
		Color = Kit.vary(C.LeafDark, 0.08),
		Material = Enum.Material.Grass,
		Parent = parent,
	})
end

-- ===== Đồ đường phố =====
local function motorbike(parent, cf)
	local model = Kit.model("Motorbike", parent)
	local color = Kit.pick({
		Color3.fromRGB(200, 30, 30),
		Color3.fromRGB(30, 30, 35),
		Color3.fromRGB(240, 240, 240),
		Color3.fromRGB(40, 90, 170),
	})
	for _, z in { -1.6, 1.6 } do
		decor({
			Name = "Wheel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 1.4, 1.4),
			CFrame = cf * CFrame.new(0, 0.7, z),
			Color = Color3.fromRGB(25, 25, 25),
			Parent = model,
		})
	end
	decor({
		Name = "Body",
		Size = Vector3.new(0.9, 0.9, 2.6),
		CFrame = cf * CFrame.new(0, 1.3, 0.2),
		Color = color,
		Solid = true,
		Parent = model,
	})
	decor({
		Name = "Seat",
		Size = Vector3.new(0.85, 0.3, 1.8),
		CFrame = cf * CFrame.new(0, 1.9, 0.5),
		Color = Color3.fromRGB(30, 25, 22),
		Parent = model,
	})
	decor({
		Name = "Shield",
		Size = Vector3.new(0.9, 1.6, 0.4),
		CFrame = cf * CFrame.new(0, 1.7, -1.2) * CFrame.Angles(rad(15), 0, 0),
		Color = color,
		Parent = model,
	})
	decor({
		Name = "Handlebar",
		Size = Vector3.new(1.6, 0.15, 0.15),
		CFrame = cf * CFrame.new(0, 2.6, -1.4),
		Color = Color3.fromRGB(60, 60, 60),
		Parent = model,
	})
	decor({
		Name = "Headlight",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.4,
		CFrame = cf * CFrame.new(0, 2.3, -1.6),
		Color = Color3.fromRGB(255, 250, 220),
		Material = Enum.Material.Neon,
		Parent = model,
	})
end

local function plasticTable(parent, position, stoolColor)
	Kit.disc({
		Name = "TableTop",
		Size = Vector3.new(3, 0.2, 3),
		CFrame = CFrame.new(position + Vector3.new(0, 1.8, 0)),
		Color = Color3.fromRGB(235, 235, 230),
		Parent = parent,
	})
	decor({
		Name = "TableLeg",
		Size = Vector3.new(0.3, 1.8, 0.3),
		CFrame = CFrame.new(position + Vector3.new(0, 0.9, 0)),
		Color = Color3.fromRGB(200, 200, 200),
		Solid = true,
		Parent = parent,
	})
	for i = 0, 3 do
		local angle = i * math.pi / 2 + 0.4
		decor({
			Name = "Stool",
			Size = Vector3.new(1.3, 1, 1.3),
			CFrame = CFrame.new(position + Vector3.new(math.cos(angle) * 2.3, 0.5, math.sin(angle) * 2.3))
				* CFrame.Angles(0, angle, 0),
			Color = stoolColor or C.StoolRed,
			Solid = true,
			Parent = parent,
		})
	end
end

local function bench(parent, cf)
	decor({
		Name = "BenchSeat",
		Size = Vector3.new(5, 0.3, 1.4),
		CFrame = cf * CFrame.new(0, 1.3, 0),
		Color = C.Wood,
		Material = Enum.Material.Wood,
		Solid = true,
		Parent = parent,
	})
	decor({
		Name = "BenchBack",
		Size = Vector3.new(5, 1.2, 0.25),
		CFrame = cf * CFrame.new(0, 2.1, 0.6) * CFrame.Angles(rad(-10), 0, 0),
		Color = C.Wood,
		Material = Enum.Material.Wood,
		Parent = parent,
	})
	for _, x in { -2.1, 2.1 } do
		decor({
			Name = "BenchLeg",
			Size = Vector3.new(0.3, 1.3, 1.2),
			CFrame = cf * CFrame.new(x, 0.65, 0),
			Color = C.Iron,
			Parent = parent,
		})
	end
end

-- Xe nước mía / sạp dừa trên phố biển
local function vendorCart(parent, cf, title, goodsColor)
	local model = Kit.model("VendorCart", parent)
	decor({
		Name = "Cart",
		Size = Vector3.new(5, 2.4, 2.4),
		CFrame = cf * CFrame.new(0, 1.8, 0),
		Color = Color3.fromRGB(70, 140, 200),
		Solid = true,
		Parent = model,
	})
	decor({
		Name = "GlassBox",
		Size = Vector3.new(4.4, 1.6, 2),
		CFrame = cf * CFrame.new(0, 3.8, 0),
		Color = Color3.fromRGB(220, 240, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.5,
		Parent = model,
	})
	for i = 0, 4 do
		decor({
			Name = "Goods",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.8,
			CFrame = cf * CFrame.new(-1.6 + i * 0.8, 3.4, 0),
			Color = goodsColor,
			Parent = model,
		})
	end
	for _, x in { -1.8, 1.8 } do
		decor({
			Name = "Wheel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 1.2, 1.2),
			CFrame = cf * CFrame.new(x, 0.6, 1.3) * CFrame.Angles(0, rad(90), 0),
			Color = Color3.fromRGB(30, 30, 30),
			Parent = model,
		})
	end
	Kit.sign(
		model,
		cf * CFrame.new(0, 5.2, -0.2),
		Vector3.new(4.6, 1.1, 0.2),
		title,
		Color3.fromRGB(255, 255, 255),
		Color3.fromRGB(200, 40, 40),
		true
	)
	Harbor.umbrella(
		model,
		(cf * CFrame.new(0, 0, 0.5)).Position,
		{ Color3.fromRGB(250, 200, 40), Color3.fromRGB(40, 160, 90) }
	)
	return model
end

-- ===== Phố ven biển, đường xá, quảng trường =====
local function buildStreets(town)
	local streets = Kit.folder("Streets", town)
	-- Phố đi bộ ven biển + lan can (chừa lối xuống bãi cát và lối lên cầu tàu)
	part({
		Name = "Promenade",
		Size = Vector3.new(16, 0.4, 420),
		CFrame = CFrame.new(-38, 0, 0),
		Color = C.Paving,
		Material = Enum.Material.Pavement,
		Parent = streets,
	})
	local gaps = { { -9, 9 }, { 64, 74 }, { -74, -64 }, { 136, 146 }, { -146, -136 } }
	local function inGap(z)
		for _, gap in gaps do
			if z > gap[1] - 1.5 and z < gap[2] + 1.5 then
				return true
			end
		end
		return false
	end
	local railStart = nil
	for z = -208, 208, 6 do
		local blocked = inGap(z)
		if not blocked then
			decor({
				Name = "BalusterPost",
				Size = Vector3.new(0.5, 1.6, 0.5),
				CFrame = CFrame.new(-30.4, 1, z),
				Color = Color3.fromRGB(235, 232, 222),
				Solid = true,
				Parent = streets,
			})
			railStart = railStart or z
		end
		if (blocked or z + 6 > 208) and railStart then
			local railEnd = if blocked then z - 6 else z
			if railEnd > railStart then
				decor({
					Name = "Rail",
					Size = Vector3.new(0.55, 0.3, railEnd - railStart),
					CFrame = CFrame.new(-30.4, 1.9, (railStart + railEnd) / 2),
					Color = Color3.fromRGB(240, 238, 230),
					Solid = true,
					Parent = streets,
				})
			end
			railStart = nil
		end
	end
	-- Đường chính, vỉa hè, đường chợ (dọc), đường Võ (khu tập luyện), lối ra ruộng
	part({
		Name = "MainStreet",
		Size = Vector3.new(190, 0.3, 12),
		CFrame = CFrame.new(-141, -0.05, 0),
		Color = Color3.fromRGB(95, 95, 100),
		Material = Enum.Material.Asphalt,
		Parent = streets,
	})
	for _, side in { -1, 1 } do
		part({
			Name = "Sidewalk",
			Size = Vector3.new(190, 0.4, 3.5),
			CFrame = CFrame.new(-141, 0.05, side * 7.75),
			Color = Color3.fromRGB(200, 160, 140),
			Material = Enum.Material.Brick,
			Parent = streets,
		})
	end
	for i = 0, 18 do
		decor({
			Name = "LaneMark",
			Size = Vector3.new(4, 0.05, 0.35),
			CFrame = CFrame.new(-56 - i * 9.5, 0.12, 0),
			Color = Color3.fromRGB(240, 240, 235),
			Parent = streets,
		})
	end
	part({
		Name = "MarketStreet",
		Size = Vector3.new(10, 0.3, 300),
		CFrame = CFrame.new(-122, -0.04, 0),
		Color = Color3.fromRGB(105, 103, 106),
		Material = Enum.Material.Asphalt,
		Parent = streets,
	})
	part({
		Name = "TrainingRoad",
		Size = Vector3.new(124, 0.3, 8),
		CFrame = CFrame.new(-108, -0.03, 56),
		Color = C.Cobble,
		Material = Enum.Material.Cobblestone,
		Parent = streets,
	})
	part({
		Name = "FarmPath",
		Size = Vector3.new(80, 0.3, 6),
		CFrame = CFrame.new(-120, -0.06, -58),
		Color = Color3.fromRGB(160, 125, 90),
		Material = Enum.Material.Ground,
		Parent = streets,
	})
	-- Quảng trường + đài phun nước có tượng cá chép
	part({
		Name = "Plaza",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 28, 28),
		CFrame = CFrame.new(-72, 0.02, 0) * CFrame.Angles(0, 0, rad(90)),
		Color = Color3.fromRGB(210, 200, 182),
		Material = Enum.Material.Pavement,
		Parent = streets,
	})
	local fountain = Kit.model("Fountain", streets)
	Kit.pillar({
		Name = "Basin",
		Size = Vector3.new(10, 1.4, 10),
		CFrame = CFrame.new(-78, 0.7, 0),
		Color = Color3.fromRGB(190, 185, 175),
		Material = Enum.Material.Marble,
		Parent = fountain,
	})
	Kit.disc({
		Name = "FountainWater",
		Size = Vector3.new(9, 0.2, 9),
		CFrame = CFrame.new(-78, 1.35, 0),
		Color = Color3.fromRGB(90, 170, 220),
		Material = Enum.Material.Glass,
		Transparency = 0.25,
		Parent = fountain,
	})
	Kit.pillar({
		Name = "Column",
		Size = Vector3.new(1.6, 4, 1.6),
		CFrame = CFrame.new(-78, 3, 0),
		Color = Color3.fromRGB(200, 195, 185),
		Material = Enum.Material.Marble,
		Parent = fountain,
	})
	local carp = decor({
		Name = "CarpStatue",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.6, 1.8, 4),
		CFrame = CFrame.new(-78, 6.2, 0) * CFrame.Angles(rad(-55), 0, 0),
		Color = C.Gold,
		Material = Enum.Material.Foil,
		Parent = fountain,
	})
	decor({
		Name = "CarpTail",
		ClassName = "WedgePart",
		Size = Vector3.new(0.3, 2, 1.6),
		CFrame = carp.CFrame * CFrame.new(0, 0.3, 2.4) * CFrame.Angles(rad(-25), 0, 0),
		Color = C.Gold,
		Material = Enum.Material.Foil,
		Parent = fountain,
	})
	Kit.emitter(carp, {
		Offset = Vector3.new(0, 0, -2),
		Color = ColorSequence.new(Color3.fromRGB(220, 240, 255)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Size = NumberSequence.new(0.35, 0.15),
		Lifetime = NumberRange.new(0.8, 1.1),
		Speed = NumberRange.new(9, 11),
		Acceleration = Vector3.new(0, -30, 0),
		Rate = 60,
		EmissionDirection = Enum.NormalId.Front,
		SpreadAngle = Vector2.new(8, 8),
	})
	return streets
end

-- ===== Tiệm Ông Tư =====
local function buildShop(town)
	local shop = Kit.model("OngTuShop", town)
	local front = CFrame.lookAt(Vector3.new(-100, 0, -12), Vector3.new(-100, 0, 10))
	local function at(x, y, z)
		return front * CFrame.new(x, y, z)
	end
	local wall = Color3.fromRGB(245, 225, 170)
	part({
		Name = "Floor",
		Size = Vector3.new(22, 0.4, 20),
		CFrame = at(0, 0.2, 10),
		Color = Color3.fromRGB(180, 150, 120),
		Material = Enum.Material.WoodPlanks,
		Parent = shop,
	})
	part({
		Name = "BackWall",
		Size = Vector3.new(22, 14, 1),
		CFrame = at(0, 7, 19.5),
		Color = wall,
		Material = Enum.Material.Concrete,
		Parent = shop,
	})
	for _, side in { -1, 1 } do
		part({
			Name = "SideWall",
			Size = Vector3.new(1, 14, 20),
			CFrame = at(side * 10.5, 7, 10),
			Color = wall,
			Material = Enum.Material.Concrete,
			Parent = shop,
		})
		part({
			Name = "FrontPillar",
			Size = Vector3.new(1.4, 7, 1.4),
			CFrame = at(side * 10.3, 3.5, 0.3),
			Color = wall:Lerp(Color3.new(0, 0, 0), 0.1),
			Parent = shop,
		})
	end
	part({
		Name = "UpperFloor",
		Size = Vector3.new(22, 7, 1),
		CFrame = at(0, 10.5, 0.5),
		Color = wall,
		Material = Enum.Material.Concrete,
		Parent = shop,
	})
	window(shop, at(-5, 10.6, -0.05), Vector3.new(6, 3.4, 0.2))
	window(shop, at(5, 10.6, -0.05), Vector3.new(6, 3.4, 0.2))
	part({
		Name = "Ceiling",
		Size = Vector3.new(22, 0.6, 20),
		CFrame = at(0, 7.3, 10),
		Color = Color3.fromRGB(230, 220, 200),
		Parent = shop,
	})
	gableRoof(shop, at(0, 14, 10), 22, 20, 4, C.TileRoof, Enum.Material.Slate, 1)
	-- Mái hiên tôn đỏ + biển hiệu lớn
	decor({
		Name = "Awning",
		Size = Vector3.new(24, 0.3, 5),
		CFrame = at(0, 7.2, -2.2) * CFrame.Angles(rad(14), 0, 0),
		Color = Color3.fromRGB(200, 50, 40),
		Material = Enum.Material.CorrodedMetal,
		Parent = shop,
	})
	Kit.sign(
		shop,
		at(0, 15.6, -0.6),
		Vector3.new(18, 3, 0.4),
		"TIỆM TẠP HÓA ÔNG TƯ",
		Color3.fromRGB(255, 230, 120),
		Color3.fromRGB(160, 30, 30),
		false
	)
	Kit.sign(
		shop,
		at(0, 8.6, -0.9),
		Vector3.new(12, 1.2, 0.2),
		"MUA BÁN • SỬA CẦN • ĐỦ THỨ TRÊN ĐỜI",
		Color3.fromRGB(40, 30, 20),
		Color3.fromRGB(255, 215, 90),
		false
	)
	-- Quầy + kệ hàng nhiều màu
	part({
		Name = "Counter",
		Size = Vector3.new(12, 3, 2),
		CFrame = at(0, 1.9, 4),
		Color = C.Wood,
		Material = Enum.Material.Wood,
		Parent = shop,
	})
	decor({
		Name = "CounterTop",
		Size = Vector3.new(12.4, 0.25, 2.4),
		CFrame = at(0, 3.5, 4),
		Color = Color3.fromRGB(240, 235, 225),
		Material = Enum.Material.Marble,
		Parent = shop,
	})
	local goodsColors = {
		Color3.fromRGB(220, 60, 50),
		Color3.fromRGB(250, 200, 50),
		Color3.fromRGB(60, 150, 220),
		Color3.fromRGB(80, 190, 100),
		Color3.fromRGB(240, 130, 40),
		Color3.fromRGB(240, 240, 240),
	}
	for _, side in { -1, 1 } do
		for level = 0, 2 do
			decor({
				Name = "Shelf",
				Size = Vector3.new(1.6, 0.3, 14),
				CFrame = at(side * 9.2, 1.5 + level * 1.9, 11),
				Color = C.WoodDark,
				Parent = shop,
			})
			for i = 0, 5 do
				decor({
					Name = "Goods",
					Size = Vector3.new(1.1, 1 + (i % 2) * 0.4, 1.6),
					CFrame = at(side * 9.2, 2.2 + level * 1.9 + (i % 2) * 0.2, 5.5 + i * 2.2),
					Color = goodsColors[(i + level + (side > 0 and 2 or 0)) % #goodsColors + 1],
					Parent = shop,
				})
			end
		end
	end
	-- Giá cần câu sau quầy (đủ màu theo cấp cần)
	local rodColors = {
		Color3.fromRGB(200, 165, 90),
		Color3.fromRGB(120, 90, 50),
		Color3.fromRGB(240, 240, 235),
		Color3.fromRGB(30, 30, 35),
		Color3.fromRGB(190, 195, 205),
		Color3.fromRGB(130, 140, 150),
		Color3.fromRGB(230, 80, 70),
		Color3.fromRGB(245, 240, 250),
		Color3.fromRGB(60, 200, 230),
		C.Gold,
	}
	for i, color in rodColors do
		decor({
			Name = "DisplayRod",
			Size = Vector3.new(0.15, 10, 0.15),
			CFrame = at(-6.3 + i * 1.15, 6, 18.6) * CFrame.Angles(0, 0, rad(4)),
			Color = color,
			Material = if i >= 7 then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			Parent = shop,
		})
	end
	-- Bể cá cảnh
	decor({
		Name = "Aquarium",
		Size = Vector3.new(5, 3, 2),
		CFrame = at(-6, 5.2, 4),
		Color = Color3.fromRGB(110, 190, 230),
		Material = Enum.Material.Glass,
		Transparency = 0.4,
		Parent = shop,
	})
	for i = 1, 3 do
		decor({
			Name = "AquariumFish",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.3, 0.4, 0.7),
			CFrame = at(-7.5 + i * 0.9, 4.6 + i * 0.5, 4) * CFrame.Angles(0, rad(90), 0),
			Color = Kit.pick({
				Color3.fromRGB(255, 140, 40),
				Color3.fromRGB(255, 220, 60),
				Color3.fromRGB(240, 70, 70),
			}),
			Material = Enum.Material.Neon,
			Parent = shop,
		})
	end
	local lamp = decor({
		Name = "ShopLamp",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.9,
		CFrame = at(0, 6.4, 8),
		Color = Color3.fromRGB(255, 240, 200),
		Parent = shop,
	})
	Kit.nightLight(lamp, Kit.pointLight(lamp, C.WarmLight, 22, 1.4))
	-- Ghế nhựa trước tiệm
	for i = 0, 2 do
		decor({
			Name = "Stool",
			Size = Vector3.new(1.4, 1, 1.4),
			CFrame = at(-8 + i * 1.8, 0.5, -3.5),
			Color = if i == 1 then C.StoolBlue else C.StoolRed,
			Solid = true,
			Parent = shop,
		})
	end
	Characters.build(town, {
		Name = "ShopKeeper",
		DisplayName = "Ông Tư",

		NameKey = "World.NameOngTu",

		CardKey = "World.CardOngTu",
		Card = "Bán Mọi Thứ",
		Look = Characters.LOOKS.OngTu,
		Pose = "Stoop",
		CFrame = at(0, 0.4, 6.5),
		Tag = tags.Shop,
	})
	return shop
end

-- ===== Nhà Bà Năm (nhà cấp bốn, sân gạch, chõng tre, bảng nhiệm vụ) =====
local function buildQuestHouse(town)
	local home = Kit.model("BaNamHouse", town)
	local front = CFrame.lookAt(Vector3.new(-100, 0, 12), Vector3.new(-100, 0, -10))
	local function at(x, y, z)
		return front * CFrame.new(x, y, z)
	end
	-- Sân gạch + tường rào thấp (cổng ở giữa)
	part({
		Name = "Yard",
		Size = Vector3.new(24, 0.3, 16),
		CFrame = at(0, 0.1, 8),
		Color = Color3.fromRGB(185, 95, 70),
		Material = Enum.Material.Brick,
		Parent = home,
	})
	for _, side in { -1, 1 } do
		decor({
			Name = "FenceWall",
			Size = Vector3.new(8.5, 2.2, 0.6),
			CFrame = at(side * 7.75, 1.1, 0.3),
			Color = Color3.fromRGB(230, 225, 210),
			Material = Enum.Material.Concrete,
			Solid = true,
			Parent = home,
		})
		decor({
			Name = "SideFence",
			Size = Vector3.new(0.6, 2.2, 16),
			CFrame = at(side * 11.7, 1.1, 8),
			Color = Color3.fromRGB(230, 225, 210),
			Material = Enum.Material.Concrete,
			Solid = true,
			Parent = home,
		})
		decor({
			Name = "GatePost",
			Size = Vector3.new(1.2, 3.6, 1.2),
			CFrame = at(side * 3.4, 1.8, 0.3),
			Color = Color3.fromRGB(200, 190, 170),
			Solid = true,
			Parent = home,
		})
	end
	-- Nhà
	local wall = Color3.fromRGB(240, 230, 190)
	part({
		Name = "House",
		Size = Vector3.new(24, 9, 13),
		CFrame = at(0, 4.5, 22.5),
		Color = wall,
		Material = Enum.Material.Concrete,
		Parent = home,
	})
	gableRoof(home, at(0, 9, 22.5), 24, 13, 4.5, Color3.fromRGB(175, 75, 45), Enum.Material.Slate, 2)
	decor({
		Name = "Porch",
		Size = Vector3.new(24, 0.5, 4),
		CFrame = at(0, 0.25, 14),
		Color = Color3.fromRGB(200, 190, 175),
		Material = Enum.Material.Slate,
		Parent = home,
	})
	for _, x in { -10.5, -3.5, 3.5, 10.5 } do
		decor({
			Name = "PorchPillar",
			Size = Vector3.new(0.8, 8, 0.8),
			CFrame = at(x, 4.25, 12.6),
			Color = Color3.fromRGB(150, 60, 45),
			Solid = true,
			Parent = home,
		})
	end
	decor({
		Name = "PorchRoof",
		Size = Vector3.new(26, 0.4, 5),
		CFrame = at(0, 8.4, 13.6) * CFrame.Angles(rad(12), 0, 0),
		Color = Color3.fromRGB(175, 75, 45),
		Material = Enum.Material.Slate,
		Parent = home,
	})
	decor({
		Name = "Door",
		Size = Vector3.new(4, 6.5, 0.3),
		CFrame = at(0, 3.25, 15.9),
		Color = Color3.fromRGB(120, 70, 40),
		Material = Enum.Material.Wood,
		Parent = home,
	})
	window(home, at(-7, 4.5, 15.9), Vector3.new(4, 3, 0.2))
	window(home, at(7, 4.5, 15.9), Vector3.new(4, 3, 0.2))
	local bulb = decor({
		Name = "Bulb",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.6,
		CFrame = at(0, 7.4, 13.5),
		Color = Color3.fromRGB(255, 230, 170),
		Parent = home,
	})
	Kit.nightLight(bulb, Kit.pointLight(bulb, Color3.fromRGB(255, 200, 120), 20, 1.4))
	Kit.sign(
		home,
		at(0, 10.5, 15.5),
		Vector3.new(10, 1.6, 0.3),
		"NHÀ BÀ NĂM",
		Color3.fromRGB(255, 240, 200),
		Color3.fromRGB(120, 40, 30),
		false
	)
	-- Chõng tre, chậu cây, giếng nước, dây phơi
	decor({
		Name = "Daybed",
		Size = Vector3.new(6, 0.4, 3),
		CFrame = at(-6.5, 1.6, 8.5),
		Color = Color3.fromRGB(205, 175, 105),
		Material = Enum.Material.Wood,
		Solid = true,
		Parent = home,
	})
	for _, x in { -9, -4 } do
		for _, z in { 7.3, 9.7 } do
			decor({
				Name = "DaybedLeg",
				Size = Vector3.new(0.3, 1.4, 0.3),
				CFrame = at(x, 0.7, z),
				Color = Color3.fromRGB(160, 130, 80),
				Parent = home,
			})
		end
	end
	Kit.pillar({
		Name = "Well",
		Size = Vector3.new(3.4, 2.2, 3.4),
		CFrame = at(7.5, 1.1, 8),
		Color = Color3.fromRGB(150, 145, 135),
		Material = Enum.Material.Cobblestone,
		Decor = true,
		Solid = true,
		Parent = home,
	})
	Kit.disc({
		Name = "WellWater",
		Size = Vector3.new(2.6, 0.1, 2.6),
		CFrame = at(7.5, 2, 8),
		Color = Color3.fromRGB(40, 70, 80),
		Material = Enum.Material.Glass,
		Parent = home,
	})
	for _, x in { -10.5, -1.5, 1.5, 10.5 } do
		decor({
			Name = "Pot",
			Size = Vector3.new(1.3, 1, 1.3),
			CFrame = at(x, 0.5, 1.6),
			Color = Color3.fromRGB(170, 90, 60),
			Parent = home,
		})
		bush(home, (at(x, 0.7, 1.6)).Position)
	end
	Kit.beam(
		at(-11, 4.5, 4).Position,
		at(11, 4.5, 4).Position,
		0.06,
		{ Name = "Clothesline", Color = Color3.fromRGB(220, 220, 220), Parent = home }
	)
	for i = 0, 3 do
		decor({
			Name = "Laundry",
			Size = Vector3.new(1.4, 1.8, 0.08),
			CFrame = at(-6 + i * 3.6, 3.5, 4),
			Color = Kit.pick({
				Color3.fromRGB(200, 60, 60),
				Color3.fromRGB(80, 140, 220),
				Color3.fromRGB(240, 240, 240),
				Color3.fromRGB(200, 180, 230),
			}),
			Material = Enum.Material.Fabric,
			Parent = home,
		})
	end
	-- Bảng nhiệm vụ
	local board = decor({
		Name = "QuestBoard",
		Size = Vector3.new(6, 4, 0.4),
		CFrame = at(4.5, 3.4, 3) * CFrame.Angles(0, math.pi, 0),
		Color = Color3.fromRGB(110, 75, 45),
		Material = Enum.Material.Wood,
		Solid = true,
		Parent = home,
	})
	Kit.surfaceText(
		board,
		Enum.NormalId.Back,
		"📜 BẢNG NHIỆM VỤ",
		Color3.fromRGB(255, 235, 180),
		Color3.fromRGB(80, 50, 30)
	)
	for _, x in { 2.6, 4.6, 6.4 } do
		decor({
			Name = "QuestNote",
			Size = Vector3.new(1.3, 1.5, 0.05),
			CFrame = at(x, 2.9 + (x % 2) * 0.3, 2.75) * CFrame.Angles(0, 0, rad(x * 3)),
			Color = Color3.fromRGB(250, 240, 200),
			Parent = home,
		})
	end
	for _, side in { -1, 1 } do
		decor({
			Name = "BoardLeg",
			Size = Vector3.new(0.3, 2, 0.3),
			CFrame = at(4.5 + side * 2.6, 1, 3),
			Color = Color3.fromRGB(90, 60, 35),
			Parent = home,
		})
	end
	Characters.build(town, {
		Name = "QuestGiver",
		DisplayName = "Bà Năm",

		NameKey = "World.NameBaNam",

		CardKey = "World.CardBaNam",
		Card = "Giao Nhiệm Vụ",
		Look = Characters.LOOKS.BaNam,
		Pose = "Stand",
		CFrame = at(0, 0.25, 5),
		Tag = tags.Quest,
	})
	return home
end

-- ===== Chòi chế tạo + thớt mổ cá =====
local function buildCraftStation(town)
	local origin = CFrame.lookAt(Vector3.new(-60, 0, -26), Vector3.new(-60, 0, 0))
	local function at(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	local model = Instance.new("Model")
	model.Name = "CraftStation"
	local bamboo = Color3.fromRGB(190, 165, 95)
	local platform = part({
		Name = "Platform",
		Size = Vector3.new(16, 0.4, 11),
		CFrame = at(0, 0.2, 0),
		Color = Color3.fromRGB(165, 130, 90),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	for _, x in { -7.3, 7.3 } do
		for _, z in { -4.8, 4.8 } do
			decor({
				Name = "BambooPost",
				Size = Vector3.new(0.6, 9, 0.6),
				CFrame = at(x, 4.6, z),
				Color = bamboo,
				Material = Enum.Material.Wood,
				Solid = true,
				Parent = model,
			})
		end
	end
	gableRoof(model, at(0, 9, 0), 16, 11, 3.2, Color3.fromRGB(175, 150, 85), Enum.Material.Grass, 1.6)
	-- Bàn chế tạo + nồi trộn mồi bốc hơi + bao tải
	part({
		Name = "Workbench",
		Size = Vector3.new(6, 3, 3),
		CFrame = at(-3.6, 1.9, 2),
		Color = C.Wood,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	local pot = Kit.pillar({
		Name = "MixingPot",
		Size = Vector3.new(2.2, 1.6, 2.2),
		CFrame = at(-4.8, 4.2, 2),
		Color = Color3.fromRGB(60, 60, 65),
		Material = Enum.Material.Metal,
		Decor = true,
		Parent = model,
	})
	Kit.disc({
		Name = "BaitMash",
		Size = Vector3.new(1.9, 0.1, 1.9),
		CFrame = at(-4.8, 4.95, 2),
		Color = Color3.fromRGB(130, 100, 50),
		Material = Enum.Material.Mud,
		Parent = model,
	})
	Kit.emitter(pot, {
		Offset = Vector3.new(0.9, 0, 0),
		Color = ColorSequence.new(Color3.fromRGB(230, 225, 210)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Size = NumberSequence.new(0.6, 1.6),
		Lifetime = NumberRange.new(1.5, 2.5),
		Speed = NumberRange.new(1, 2),
		Rate = 6,
		EmissionDirection = Enum.NormalId.Right,
		SpreadAngle = Vector2.new(20, 20),
	})
	decor({
		Name = "Sack",
		Size = Vector3.new(1.4, 1.7, 1.2),
		CFrame = at(-2, 4.2, 2.2),
		Color = Color3.fromRGB(210, 190, 140),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	decor({
		Name = "Sack",
		Size = Vector3.new(1.6, 2, 1.4),
		CFrame = at(-6.6, 1, -3.4),
		Color = Color3.fromRGB(200, 180, 130),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	decor({
		Name = "Barrel",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2.4, 1.8, 1.8),
		CFrame = at(-6.4, 1.6, 4.2) * CFrame.Angles(0, 0, rad(90)),
		Color = Color3.fromRGB(120, 80, 45),
		Material = Enum.Material.Wood,
		Parent = model,
	})
	-- Thớt mổ cá: cá, dao, xô
	part({
		Name = "GuttingTable",
		Size = Vector3.new(6, 3, 3),
		CFrame = at(3.6, 1.9, 2),
		Color = Color3.fromRGB(110, 80, 50),
		Material = Enum.Material.Wood,
		Parent = model,
	})
	decor({
		Name = "Board",
		Size = Vector3.new(4, 0.3, 2.2),
		CFrame = at(3.6, 3.55, 2),
		Color = Color3.fromRGB(220, 190, 140),
		Material = Enum.Material.Wood,
		Parent = model,
	})
	decor({
		Name = "Fish",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.4, 0.7, 0.9),
		CFrame = at(3.2, 3.95, 2),
		Color = Color3.fromRGB(120, 160, 190),
		Parent = model,
	})
	decor({
		Name = "FishTail",
		ClassName = "WedgePart",
		Size = Vector3.new(0.15, 0.7, 0.6),
		CFrame = at(1.8, 3.95, 2) * CFrame.Angles(0, rad(-90), 0),
		Color = Color3.fromRGB(100, 140, 170),
		Parent = model,
	})
	decor({
		Name = "Knife",
		Size = Vector3.new(1.4, 0.08, 0.3),
		CFrame = at(4.9, 3.75, 1.4) * CFrame.Angles(0, rad(20), 0),
		Color = Color3.fromRGB(210, 215, 225),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	Kit.disc({
		Name = "Bucket",
		Size = Vector3.new(1.3, 1.3, 1.3),
		CFrame = at(6.6, 0.85, -2.5),
		Color = C.StoolBlue,
		Parent = model,
	})
	-- Cá khô phơi trên dây
	Kit.beam(
		at(-7.3, 7.4, -4.8).Position,
		at(7.3, 7.4, -4.8).Position,
		0.06,
		{ Name = "DryingLine", Color = Color3.fromRGB(200, 200, 200), Parent = model }
	)
	for i = 0, 5 do
		decor({
			Name = "DriedFish",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.3, 1.4, 0.6),
			CFrame = at(-5 + i * 2, 6.6, -4.8),
			Color = Color3.fromRGB(190, 150, 90),
			Parent = model,
		})
	end
	local sign = Kit.sign(
		model,
		at(0, 8, -5.6),
		Vector3.new(12, 1.8, 0.3),
		"BÀN CHẾ TẠO & THỚT MỔ CÁ",
		Color3.fromRGB(255, 235, 170),
		Color3.fromRGB(60, 45, 30),
		true
	)
	sign.Name = "Sign"
	local lamp = decor({
		Name = "Lantern",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.8,
		CFrame = at(0, 7.6, 1),
		Color = Color3.fromRGB(255, 210, 140),
		Parent = model,
	})
	Kit.nightLight(lamp, Kit.pointLight(lamp, C.WarmLight, 18, 1.3))
	model.PrimaryPart = platform
	CollectionService:AddTag(model, tags.Craft)
	model.Parent = town
	return model
end

-- ===== Hồ câu dịch vụ Anh Phát + nhà xí trên cọc ("WC • cá ăn tại chỗ") =====
local function buildOuthousePond(town)
	local center = Vector3.new(-95, 0, -82)
	local terrain = workspace.Terrain
	terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -1.5, 0)), 3, 13, Enum.Material.Air)
	terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -3.5, 0)), 5, 13, Enum.Material.Water)
	terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -7, 0)), 2, 14, Enum.Material.Mud)
	local pond = Kit.model("ServicePond", town)
	-- Bờ đá + ghế nhựa đỏ quanh hồ
	for i = 0, 15 do
		local angle = i / 16 * math.pi * 2
		decor({
			Name = "BankStone",
			Size = Vector3.new(4.5, 0.8, 1.6),
			CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * 13.6, 0, math.sin(angle) * 13.6))
				* CFrame.Angles(0, -angle + math.pi / 2, 0),
			Color = Kit.vary(Color3.fromRGB(150, 145, 135), 0.08),
			Material = Enum.Material.Cobblestone,
			Solid = true,
			Parent = pond,
		})
	end
	for i = 0, 4 do
		local angle = math.rad(200 + i * 30)
		decor({
			Name = "PondStool",
			Size = Vector3.new(1.4, 1, 1.4),
			CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * 16, 0.5, math.sin(angle) * 16)),
			Color = C.StoolRed,
			Solid = true,
			Parent = pond,
		})
	end
	Kit.sign(
		pond,
		CFrame.lookAt(center + Vector3.new(10, 4.5, 15.5), center + Vector3.new(10, 4.5, 30)),
		Vector3.new(14, 2.2, 0.3),
		"HỒ CÂU DỊCH VỤ ANH PHÁT",
		Color3.fromRGB(255, 255, 255),
		Color3.fromRGB(30, 110, 190),
		true
	)
	for _, x in { 3.5, 16.5 } do
		decor({
			Name = "SignPost",
			Size = Vector3.new(0.4, 4, 0.4),
			CFrame = CFrame.new(center + Vector3.new(x, 2, 15.5)),
			Color = C.WoodDark,
			Parent = pond,
		})
	end
	Characters.build(pond, {
		Name = "AnhPhat",
		DisplayName = "Anh Phát",

		NameKey = "World.NamePhat",

		CardKey = "World.CardPhat",
		Card = "Chủ hồ câu dịch vụ",
		Look = Characters.LOOKS.Phat,
		Pose = "Shout",
		CFrame = CFrame.lookAt(center + Vector3.new(-9, 0, 17), center + Vector3.new(-9, 0, 40)),
	})

	-- Nhà xí trên cọc giữa hồ (HỢP ĐỒNG: tag Outhouse, PrimaryPart = sàn)
	local origin = CFrame.lookAt(center + Vector3.new(0, 0.6, 0), center + Vector3.new(0, 0.6, 20))
	local function at(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	local wood = Color3.fromRGB(125, 90, 55)
	local dark = Color3.fromRGB(95, 65, 40)
	local model = Instance.new("Model")
	model.Name = "Outhouse"
	local floor = part({
		Name = "Floor",
		Size = Vector3.new(8, 0.6, 8),
		CFrame = at(0, 0, 0),
		Color = dark,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	for _, x in { -3.6, 3.6 } do
		for _, z in { -3.6, 3.6 } do
			decor({
				Name = "Stilt",
				Size = Vector3.new(0.6, 6, 0.6),
				CFrame = at(x, -3, z),
				Color = C.Pile,
				Material = Enum.Material.Wood,
				Parent = model,
			})
		end
	end
	-- Cầu ván từ bờ ra
	-- Cầu ván dốc nhẹ từ bờ (mặt đất y = 0) lên sàn nhà xí
	part({
		Name = "Boardwalk",
		Size = Vector3.new(3.2, 0.4, 12.2),
		CFrame = at(0, -0.35, -10) * CFrame.Angles(rad(-4.3), 0, 0),
		Color = C.Wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	for _, z in { -6, -12 } do
		for _, x in { -1.4, 1.4 } do
			decor({
				Name = "BoardwalkPost",
				Size = Vector3.new(0.4, 4, 0.4),
				CFrame = at(x, -1.8, z),
				Color = C.Pile,
				Parent = model,
			})
		end
	end
	part({
		Name = "Back",
		Size = Vector3.new(6, 9, 0.5),
		CFrame = at(0, 4.8, 2.75),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	part({
		Name = "Left",
		Size = Vector3.new(0.5, 9, 6),
		CFrame = at(-2.75, 4.8, 0),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	part({
		Name = "Right",
		Size = Vector3.new(0.5, 9, 6),
		CFrame = at(2.75, 4.8, 0),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	part({
		Name = "FrontTop",
		Size = Vector3.new(6, 2, 0.5),
		CFrame = at(0, 8.3, -2.75),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	decor({
		Name = "Roof",
		Size = Vector3.new(7.5, 0.4, 8),
		CFrame = at(0, 9.7, 0) * CFrame.Angles(rad(-12), 0, 0),
		Color = Color3.fromRGB(150, 160, 160),
		Material = Enum.Material.CorrodedMetal,
		Parent = model,
	})
	local door = decor({
		Name = "Door",
		Size = Vector3.new(4.5, 7, 0.3),
		CFrame = at(-2.5, 3.8, -2.8) * CFrame.Angles(0, rad(-35), 0) * CFrame.new(2.25, 0, 0),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	Kit.surfaceText(door, Enum.NormalId.Front, "☾", Color3.fromRGB(40, 25, 15))
	local wc = Kit.sign(
		model,
		at(0, 10.8, -3.2),
		Vector3.new(6.5, 1.6, 0.25),
		"WC • CÁ ĂN TẠI CHỖ",
		Color3.fromRGB(30, 30, 30),
		Color3.fromRGB(250, 220, 60),
		true
	)
	wc.Name = "WCSign"
	decor({
		Name = "Seat",
		Size = Vector3.new(4, 2, 2.5),
		CFrame = at(0, 1.3, 1.3),
		Color = dark,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	local hole = decor({
		Name = "Hole",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, 1.6, 1.6),
		CFrame = at(0, 2.32, 1.3) * CFrame.Angles(0, 0, rad(90)),
		Color = Color3.fromRGB(40, 30, 20),
		Parent = model,
	})
	Kit.emitter(hole, {
		Offset = Vector3.new(0, 0, 0),
		Name = "Flies",
		Color = ColorSequence.new(Color3.fromRGB(20, 20, 20)),
		Size = NumberSequence.new(0.15),
		Lifetime = NumberRange.new(1.5, 2.5),
		Speed = NumberRange.new(1, 3),
		Rate = 6,
		SpreadAngle = Vector2.new(180, 180),
		RotSpeed = NumberRange.new(-200, 200),
	})
	-- Đàn cá chờ dưới nhà xí (gợn nước + bóng cá)
	for i = 0, 4 do
		local angle = i / 5 * math.pi * 2
		decor({
			Name = "PondFish",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.6, 0.4, 1.6),
			CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * 5, -1.5, math.sin(angle) * 5))
				* CFrame.Angles(0, -angle, 0),
			Color = Color3.fromRGB(40, 40, 45),
			Parent = model,
		})
	end
	Kit.billboard(floor, "🚽 NHÀ XÍ (thu phân thải)", Color3.fromRGB(230, 200, 140), 12.5)
	model.PrimaryPart = floor
	CollectionService:AddTag(model, tags.Outhouse)
	model.Parent = town
	return model
end

-- ===== Ruộng lúa mì (HỢP ĐỒNG: mỗi khóm Model tag Wheat, các Part tên "Ear") =====
local function buildWheat(parent, position, index)
	local model = Instance.new("Model")
	model.Name = "Wheat_" .. index
	local base = part({
		Name = "Base",
		Size = Vector3.new(3.2, 0.4, 3.2),
		CFrame = CFrame.new(position + Vector3.new(0, 0.2, 0)),
		Color = Color3.fromRGB(105, 75, 48),
		Material = Enum.Material.Ground,
		CanCollide = false,
		Parent = model,
	})
	for i = 1, 6 do
		local angle = (i / 6) * math.pi * 2 + index
		local offset = Vector3.new(math.cos(angle) * 0.85, 0, math.sin(angle) * 0.85)
		local height = 3.4 + ((i + index) % 3) * 0.45
		local tilt = CFrame.Angles(rad(((i * 7) % 11) - 5), 0, rad(((i * 5) % 9) - 4))
		local stalkBase = CFrame.new(position + offset) * tilt
		decor({
			Name = "Stalk",
			Size = Vector3.new(0.15, height, 0.15),
			CFrame = stalkBase * CFrame.new(0, height / 2, 0),
			Color = Color3.fromRGB(200, 178, 85),
			Parent = model,
		})
		decor({
			Name = "Ear",
			Size = Vector3.new(0.5, 1.3, 0.5),
			CFrame = stalkBase * CFrame.new(0, height + 0.5, 0) * CFrame.Angles(rad(15), 0, 0),
			Color = Color3.fromRGB(238, 200, 88),
			Material = Enum.Material.Fabric,
			Parent = model,
		})
	end
	model.PrimaryPart = base
	CollectionService:AddTag(model, tags.Wheat)
	model.Parent = parent
	return model
end

local function buildWheatField(town)
	local minX, maxX, minZ, maxZ = -178, -136, -100, -64
	local field = Kit.model("WheatField", town)
	local center = Vector3.new((minX + maxX) / 2, 0, (minZ + maxZ) / 2)
	local soil = part({
		Name = "Soil",
		Size = Vector3.new(maxX - minX, 0.4, maxZ - minZ),
		CFrame = CFrame.new(center + Vector3.new(0, -0.05, 0)),
		Color = Color3.fromRGB(120, 85, 55),
		Material = Enum.Material.Ground,
		Parent = field,
	})
	for i = 0, 7 do
		decor({
			Name = "Furrow",
			Size = Vector3.new(maxX - minX - 2, 0.1, 0.8),
			CFrame = CFrame.new(center.X, 0.17, minZ + 3 + i * 4.4),
			Color = Color3.fromRGB(95, 65, 40),
			Parent = field,
		})
	end
	-- Hàng rào gỗ (chừa cổng phía đông, hướng ra đường chợ)
	local fence = Color3.fromRGB(150, 115, 75)
	local function rail(a, b)
		Kit.beam(
			a + Vector3.new(0, 1.3, 0),
			b + Vector3.new(0, 1.3, 0),
			0.3,
			{ Name = "FenceRail", Color = fence, Solid = true, Parent = field }
		)
		Kit.beam(
			a + Vector3.new(0, 0.6, 0),
			b + Vector3.new(0, 0.6, 0),
			0.3,
			{ Name = "FenceRail", Color = fence, Parent = field }
		)
		for t = 0, 1, 0.25 do
			decor({
				Name = "FencePost",
				Size = Vector3.new(0.4, 1.8, 0.4),
				CFrame = CFrame.new(a:Lerp(b, t) + Vector3.new(0, 0.9, 0)),
				Color = fence:Lerp(Color3.new(0, 0, 0), 0.15),
				Parent = field,
			})
		end
	end
	rail(Vector3.new(minX, 0, minZ), Vector3.new(maxX, 0, minZ))
	rail(Vector3.new(minX, 0, maxZ), Vector3.new(maxX, 0, maxZ))
	rail(Vector3.new(minX, 0, minZ), Vector3.new(minX, 0, maxZ))
	rail(Vector3.new(maxX, 0, minZ), Vector3.new(maxX, 0, center.Z - 4))
	rail(Vector3.new(maxX, 0, center.Z + 4), Vector3.new(maxX, 0, maxZ))
	Kit.billboard(soil, "🌾 RUỘNG LÚA MÌ", Color3.fromRGB(255, 225, 120), 7)
	-- Bù nhìn đội nón lá
	local scarecrow = CFrame.new(center + Vector3.new(0, 0, 0))
	decor({
		Name = "ScarecrowPole",
		Size = Vector3.new(0.4, 7, 0.4),
		CFrame = scarecrow * CFrame.new(0, 3.5, 0),
		Color = C.WoodDark,
		Parent = field,
	})
	decor({
		Name = "ScarecrowArms",
		Size = Vector3.new(5, 0.3, 0.3),
		CFrame = scarecrow * CFrame.new(0, 5, 0),
		Color = C.WoodDark,
		Parent = field,
	})
	decor({
		Name = "ScarecrowShirt",
		Size = Vector3.new(2.4, 2.4, 0.8),
		CFrame = scarecrow * CFrame.new(0, 4.6, 0),
		Color = Color3.fromRGB(70, 110, 170),
		Material = Enum.Material.Fabric,
		Parent = field,
	})
	decor({
		Name = "ScarecrowHead",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 1.4,
		CFrame = scarecrow * CFrame.new(0, 6.6, 0),
		Color = Color3.fromRGB(220, 200, 140),
		Material = Enum.Material.Fabric,
		Parent = field,
	})
	for i = 0, 3 do
		Kit.disc({
			Name = "NonLa",
			Size = Vector3.new(3 - i * 0.7, 0.25, 3 - i * 0.7),
			CFrame = scarecrow * CFrame.new(0, 7.3 + i * 0.25, 0),
			Color = Color3.fromRGB(230, 210, 150),
			Material = Enum.Material.Fabric,
			Parent = field,
		})
	end
	-- Rơm cuộn
	for _, offset in { Vector3.new(-25, 0, 6), Vector3.new(-25, 0, 10), Vector3.new(-21, 0, 8) } do
		decor({
			Name = "HayBale",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(2.4, 2.6, 2.6),
			CFrame = CFrame.new(center + offset + Vector3.new(0, 1.3, 0)) * CFrame.Angles(0, rad(90), 0),
			Color = Color3.fromRGB(215, 185, 100),
			Material = Enum.Material.Fabric,
			Solid = true,
			Parent = field,
		})
	end
	-- 12 khóm lúa (4 x 3)
	local index = 0
	local columns, rows = 4, 3
	local stepX = (maxX - minX) / columns
	local stepZ = (maxZ - minZ) / rows
	for row = 0, rows - 1 do
		for column = 0, columns - 1 do
			index += 1
			local x = minX + stepX * (column + 0.5)
			local z = minZ + stepZ * (row + 0.5)
			if math.abs(x - center.X) < 3 and math.abs(z - center.Z) < 3 then
				z += 4 -- tránh bù nhìn
			end
			buildWheat(field, Vector3.new(x, 0, z), index)
		end
	end
	return field
end

-- ===== Khu tập luyện (HỢP ĐỒNG: tag TrainingFacility, FacilityId, DisplayName, PrimaryPart = sàn ở tâm) =====
local function facilityModel(facilityId, displayName, origin, size, color, material)
	local model = Instance.new("Model")
	model.Name = "Training_" .. facilityId
	model:SetAttribute("FacilityId", facilityId)
	model:SetAttribute("DisplayName", displayName)
	local floor = part({
		Name = "Floor",
		Size = size,
		CFrame = origin * CFrame.new(0, size.Y / 2, 0),
		Color = color,
		Material = material,
		Parent = model,
	})
	model.PrimaryPart = floor
	Kit.billboard(floor, displayName, Color3.fromRGB(255, 220, 120), 12)
	return model, floor
end

local function buildGym(town)
	local origin = CFrame.lookAt(Vector3.new(-66, 0, 74), Vector3.new(-66, 0, 40))
	local function at(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	local model = facilityModel(
		"Gym",
		"🏋 Phòng Gym",
		origin,
		Vector3.new(20, 0.5, 16),
		Color3.fromRGB(45, 45, 50),
		Enum.Material.Rubber
	)
	local metal = Color3.fromRGB(60, 60, 65)
	-- Khung thép + mái tôn
	for _, x in { -9.5, 9.5 } do
		for _, z in { -7.5, 7.5 } do
			decor({
				Name = "Post",
				Size = Vector3.new(0.6, 10, 0.6),
				CFrame = at(x, 5, z),
				Color = Color3.fromRGB(230, 180, 40),
				Material = Enum.Material.Metal,
				Solid = true,
				Parent = model,
			})
		end
	end
	decor({
		Name = "Roof",
		Size = Vector3.new(22, 0.4, 18),
		CFrame = at(0, 10.2, 0) * CFrame.Angles(rad(5), 0, 0),
		Color = Color3.fromRGB(70, 140, 190),
		Material = Enum.Material.CorrodedMetal,
		Parent = model,
	})
	Kit.sign(
		model,
		at(0, 11.6, -8.8),
		Vector3.new(12, 1.8, 0.3),
		"PHÒNG GYM CƠ BẮP BIỂN",
		Color3.fromRGB(255, 255, 255),
		Color3.fromRGB(200, 40, 40),
		true
	)
	-- 2 ghế đẩy ngực + tạ đòn
	for _, x in { -5, 5 } do
		decor({
			Name = "Bench",
			Size = Vector3.new(1.8, 1.4, 5.5),
			CFrame = at(x, 1.2, 1.5),
			Color = Color3.fromRGB(30, 30, 35),
			Material = Enum.Material.Leather,
			Solid = true,
			Parent = model,
		})
		for _, side in { -1, 1 } do
			decor({
				Name = "RackPost",
				Size = Vector3.new(0.3, 3.4, 0.3),
				CFrame = at(x + side * 1.4, 2.2, -0.9),
				Color = metal,
				Material = Enum.Material.Metal,
				Parent = model,
			})
		end
		decor({
			Name = "Bar",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(6.5, 0.3, 0.3),
			CFrame = at(x, 3.8, -0.9),
			Color = Color3.fromRGB(200, 200, 205),
			Material = Enum.Material.Metal,
			Parent = model,
		})
		for _, side in { -1, 1 } do
			decor({
				Name = "Plate",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.45, 2.2, 2.2),
				CFrame = at(x + side * 2.7, 3.8, -0.9),
				Color = Color3.fromRGB(25, 25, 28),
				Parent = model,
			})
			decor({
				Name = "PlateRim",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.5, 1, 1),
				CFrame = at(x + side * 2.7, 3.8, -0.9),
				Color = Color3.fromRGB(200, 40, 40),
				Parent = model,
			})
		end
	end
	-- Giá tạ đơn + bao cát + lốp xe
	decor({
		Name = "DumbbellRack",
		Size = Vector3.new(7, 1.6, 1.4),
		CFrame = at(0, 1.3, 6.6),
		Color = metal,
		Parent = model,
	})
	for i = 0, 4 do
		decor({
			Name = "Dumbbell",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.2, 0.6, 0.6),
			CFrame = at(-2.8 + i * 1.4, 2.4, 6.6) * CFrame.Angles(0, rad(90), 0),
			Color = Color3.fromRGB(30, 30, 30),
			Parent = model,
		})
	end
	decor({
		Name = "PunchBagChain",
		Size = Vector3.new(0.15, 3, 0.15),
		CFrame = at(8, 8.5, 5),
		Color = metal,
		Parent = model,
	})
	Kit.pillar({
		Name = "PunchBag",
		Size = Vector3.new(1.8, 4, 1.8),
		CFrame = at(8, 5, 5),
		Color = Color3.fromRGB(180, 40, 40),
		Material = Enum.Material.Leather,
		Decor = true,
		Solid = true,
		Parent = model,
	})
	decor({
		Name = "Tire",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.4, 4, 4),
		CFrame = at(-8, 0.95, 5) * CFrame.Angles(0, 0, rad(90)),
		Color = Color3.fromRGB(25, 25, 25),
		Parent = model,
	})
	decor({
		Name = "Mirror",
		Size = Vector3.new(16, 6, 0.3),
		CFrame = at(0, 4, 7.8),
		Color = Color3.fromRGB(200, 220, 235),
		Material = Enum.Material.Glass,
		Reflectance = 0.35,
		Transparency = 0.2,
		Parent = model,
	})
	local lamp = decor({
		Name = "GymLight",
		Size = Vector3.new(6, 0.3, 0.6),
		CFrame = at(0, 9.6, 0),
		Color = Color3.fromRGB(240, 250, 255),
		Parent = model,
	})
	Kit.nightLight(
		lamp,
		Kit.pointLight(lamp, Color3.fromRGB(230, 240, 255), 22, 1.2),
		Color3.fromRGB(230, 245, 255)
	)
	-- Huấn luyện viên đứng giữa hai ghế tạ, nhìn ra phía người chơi tới
	Characters.build(model, {
		Name = "Coach",
		DisplayName = "HLV Cơ Bắp",
		NameKey = "World.NameCoachGym",
		Card = "Huấn luyện viên • Nâng tạ",
		CardKey = "World.CardCoachGym",
		Look = Characters.LOOKS.CoachGym,
		Pose = "ArmsCrossed",
		CFrame = CFrame.lookAt(Vector3.new(-66, 0.5, 73), Vector3.new(-66, 0.5, 60)),
	})
	CollectionService:AddTag(model, tags.Training)
	model.Parent = town
end

local function buildDojo(town)
	local origin = CFrame.lookAt(Vector3.new(-100, 0, 76), Vector3.new(-100, 0, 40))
	local function at(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	local model = facilityModel(
		"Dojo",
		"🥋 Võ Đường Quyền Pháp",
		origin,
		Vector3.new(22, 0.5, 18),
		Color3.fromRGB(160, 115, 70),
		Enum.Material.WoodPlanks
	)
	local lacquer = Color3.fromRGB(165, 35, 30)
	decor({
		Name = "Tatami",
		Size = Vector3.new(16, 0.15, 12),
		CFrame = at(0, 0.55, -0.5),
		Color = Color3.fromRGB(205, 190, 130),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	for _, x in { -10, 0, 10 } do
		for _, z in { -8, 8 } do
			decor({
				Name = "Pillar",
				Size = Vector3.new(1.1, 11, 1.1),
				CFrame = at(x, 6.3, z),
				Color = lacquer,
				Solid = true,
				Parent = model,
			})
		end
	end
	decor({
		Name = "Beam",
		Size = Vector3.new(23, 1, 1.2),
		CFrame = at(0, 11.5, -8),
		Color = Color3.fromRGB(40, 30, 25),
		Parent = model,
	})
	decor({
		Name = "Beam",
		Size = Vector3.new(23, 1, 1.2),
		CFrame = at(0, 11.5, 8),
		Color = Color3.fromRGB(40, 30, 25),
		Parent = model,
	})
	gableRoof(model, at(0, 12, 0), 22, 17, 5, Color3.fromRGB(60, 70, 80), Enum.Material.Slate, 2)
	-- Đầu đao cong 4 góc
	for _, x in { -12.5, 12.5 } do
		for _, z in { -10, 10 } do
			decor({
				Name = "Eave",
				ClassName = "WedgePart",
				Size = Vector3.new(1.2, 1.6, 2),
				CFrame = at(x, 12.6, z) * CFrame.Angles(0, if z > 0 then 0 else math.pi, 0),
				Color = Color3.fromRGB(60, 70, 80),
				Parent = model,
			})
		end
	end
	Kit.sign(
		model,
		at(0, 10, -8.7),
		Vector3.new(10, 2, 0.3),
		"VÕ ĐƯỜNG QUYỀN PHÁP",
		Color3.fromRGB(255, 220, 120),
		Color3.fromRGB(120, 20, 20),
		true
	)
	-- Mộc nhân (cọc gỗ tập đấm)
	for _, x in { -6, 0, 6 } do
		Kit.pillar({
			Name = "WoodenDummy",
			Size = Vector3.new(1.4, 5, 1.4),
			CFrame = at(x, 3.4, 5),
			Color = Color3.fromRGB(130, 90, 55),
			Material = Enum.Material.Wood,
			Decor = true,
			Solid = true,
			Parent = model,
		})
		for i, y in { 4.4, 3.8, 2.4 } do
			decor({
				Name = "DummyArm",
				Size = Vector3.new(0.3, 0.3, 1.8),
				CFrame = at(x + (if i == 1 then -0.4 elseif i == 2 then 0.4 else 0), y, 4.1)
					* CFrame.Angles(rad(if i == 3 then 20 else -8), 0, 0),
				Color = Color3.fromRGB(110, 75, 45),
				Parent = model,
			})
		end
	end
	-- Giá binh khí + trống
	decor({
		Name = "WeaponRack",
		Size = Vector3.new(0.6, 5, 5),
		CFrame = at(-10.5, 3.3, 0),
		Color = Color3.fromRGB(90, 60, 35),
		Parent = model,
	})
	for i = 0, 3 do
		decor({
			Name = "Staff",
			Size = Vector3.new(0.2, 6.5, 0.2),
			CFrame = at(-10.1, 3.9, -1.8 + i * 1.2),
			Color = Color3.fromRGB(170, 130, 80),
			Parent = model,
		})
	end
	decor({
		Name = "Drum",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2.6, 3.2, 3.2),
		CFrame = at(10, 3, 2) * CFrame.Angles(0, rad(90), 0),
		Color = lacquer,
		Parent = model,
	})
	for _, x in { -6, 6 } do
		local lantern = decor({
			Name = "RedLantern",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.4, 1.7, 1.4),
			CFrame = at(x, 9.6, -8),
			Color = Color3.fromRGB(220, 40, 35),
			Parent = model,
		})
		Kit.nightLight(
			lantern,
			Kit.pointLight(lantern, Color3.fromRGB(255, 110, 70), 16, 1.2),
			Color3.fromRGB(255, 90, 60)
		)
	end
	-- Võ sư đứng cạnh hàng mộc nhân
	Characters.build(model, {
		Name = "Coach",
		DisplayName = "Võ Sư Hùng",
		NameKey = "World.NameCoachDojo",
		Card = "Huấn luyện viên • Quyền pháp",
		CardKey = "World.CardCoachDojo",
		Look = Characters.LOOKS.CoachDojo,
		Pose = "Pray",
		CFrame = CFrame.lookAt(Vector3.new(-104.5, 0.5, 69), Vector3.new(-100, 0.5, 62)),
	})
	CollectionService:AddTag(model, tags.Training)
	model.Parent = town
end

local function buildMeditation(town)
	local origin = CFrame.lookAt(Vector3.new(-142, 0, 78), Vector3.new(-142, 0, 40))
	local function at(x, y, z)
		return origin * CFrame.new(x, y, z)
	end
	-- Hồ sen quanh đài thiền
	local terrain = workspace.Terrain
	local center = origin.Position
	terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -1.5, 0)), 3, 16, Enum.Material.Air)
	terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -3.4, 0)), 4.8, 16, Enum.Material.Water)
	local model = facilityModel(
		"Meditation",
		"🧘 Chỗ Ngồi Thiền",
		origin,
		Vector3.new(18, 0.8, 16),
		Color3.fromRGB(150, 150, 140),
		Enum.Material.Slate
	)
	model.PrimaryPart.CFrame = origin * CFrame.new(0, 0.2, 0)
	-- Cầu đá dẫn vào đài
	part({
		Name = "StoneBridge",
		Size = Vector3.new(4, 0.6, 9),
		CFrame = at(0, 0.1, -12),
		Color = Color3.fromRGB(160, 158, 150),
		Material = Enum.Material.Slate,
		Parent = model,
	})
	for i = 0, 5 do
		local angle = math.rad(i * 60)
		decor({
			Name = "Cushion",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.5, 2.4, 2.4),
			CFrame = at(math.cos(angle) * 5, 0.85, math.sin(angle) * 5) * CFrame.Angles(0, 0, rad(90)),
			Color = Color3.fromRGB(190, 80, 60),
			Material = Enum.Material.Fabric,
			Parent = model,
		})
	end
	-- Cây hoa anh đào giữa đài + cánh hoa rơi
	decor({
		Name = "Trunk",
		Size = Vector3.new(1.4, 10, 1.4),
		CFrame = at(0, 5.6, 0),
		Color = Color3.fromRGB(110, 80, 55),
		Material = Enum.Material.Wood,
		Solid = true,
		Parent = model,
	})
	local canopy = decor({
		Name = "Canopy",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(13, 8, 13),
		CFrame = at(0, 11.5, 0),
		Color = Color3.fromRGB(245, 165, 195),
		Material = Enum.Material.Grass,
		Parent = model,
	})
	decor({
		Name = "Canopy",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(8, 6, 8),
		CFrame = at(4, 10, 2),
		Color = Color3.fromRGB(250, 185, 210),
		Material = Enum.Material.Grass,
		Parent = model,
	})
	Kit.emitter(canopy, {
		Offset = Vector3.new(0, -2, 0),
		Color = ColorSequence.new(Color3.fromRGB(255, 190, 215)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.8, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Size = NumberSequence.new(0.25),
		Lifetime = NumberRange.new(4, 6),
		Speed = NumberRange.new(0.5, 1.5),
		Acceleration = Vector3.new(0.6, -1.2, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		Rate = 6,
		SpreadAngle = Vector2.new(180, 180),
		Shape = Enum.ParticleEmitterShape.Sphere,
	})
	-- Lá sen + hoa sen trên mặt hồ
	for i = 0, 13 do
		local angle = i / 14 * math.pi * 2
		local radius = 11.5 + (i % 3) * 1.3
		local position = center + Vector3.new(math.cos(angle) * radius, -0.9, math.sin(angle) * radius)
		if math.abs(math.cos(angle)) > 0.2 or math.sin(angle) > 0 then
			Kit.disc({
				Name = "LotusPad",
				Size = Vector3.new(2.2, 0.08, 2.2),
				CFrame = CFrame.new(position),
				Color = Color3.fromRGB(60, 150, 70),
				Parent = model,
			})
			if i % 2 == 0 then
				decor({
					Name = "Lotus",
					Shape = Enum.PartType.Ball,
					Size = Vector3.new(0.9, 0.7, 0.9),
					CFrame = CFrame.new(position + Vector3.new(0.3, 0.4, 0)),
					Color = Color3.fromRGB(250, 150, 190),
					Parent = model,
				})
			end
		end
	end
	-- Đèn đá + lư hương bốc khói
	for _, offset in
		{ Vector3.new(-8, 0, -7), Vector3.new(8, 0, -7), Vector3.new(-8, 0, 7), Vector3.new(8, 0, 7) }
	do
		decor({
			Name = "StoneLanternBase",
			Size = Vector3.new(0.9, 2, 0.9),
			CFrame = at(offset.X, 1.6, offset.Z),
			Color = Color3.fromRGB(140, 138, 130),
			Material = Enum.Material.Slate,
			Parent = model,
		})
		local light = decor({
			Name = "StoneLantern",
			Size = Vector3.new(1.5, 1.2, 1.5),
			CFrame = at(offset.X, 3.2, offset.Z),
			Color = Color3.fromRGB(150, 148, 140),
			Material = Enum.Material.Slate,
			Parent = model,
		})
		Kit.nightLight(light, nil, Color3.fromRGB(255, 200, 120))
	end
	local incense = Kit.pillar({
		Name = "IncenseBurner",
		Size = Vector3.new(1.6, 1.2, 1.6),
		CFrame = at(0, 1.4, -5.5),
		Color = Color3.fromRGB(150, 110, 50),
		Material = Enum.Material.Metal,
		Decor = true,
		Parent = model,
	})
	Kit.emitter(incense, {
		Offset = Vector3.new(0.6, 0, 0),
		Color = ColorSequence.new(Color3.fromRGB(220, 220, 225)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Size = NumberSequence.new(0.2, 1),
		Lifetime = NumberRange.new(2.5, 4),
		Speed = NumberRange.new(1, 1.6),
		Rate = 5,
		EmissionDirection = Enum.NormalId.Right,
		SpreadAngle = Vector2.new(6, 6),
	})
	-- Đom đóm quanh đài
	Kit.emitter(model.PrimaryPart, {
		Offset = Vector3.new(0, 3, 0),
		Color = ColorSequence.new(Color3.fromRGB(255, 240, 150)),
		LightEmission = 1,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Size = NumberSequence.new(0.18),
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(0.3, 0.8),
		Rate = 4,
		Shape = Enum.ParticleEmitterShape.Box,
		SpreadAngle = Vector2.new(180, 180),
	})
	Kit.sign(
		model,
		at(0, 3, -16.5),
		Vector3.new(8, 1.4, 0.3),
		"CHỖ NGỒI THIỀN",
		Color3.fromRGB(80, 50, 30),
		Color3.fromRGB(240, 225, 190),
		true
	)
	-- Sư thầy ngồi thiền trên bồ đoàn, quay vào gốc cây
	Characters.build(model, {
		Name = "Coach",
		DisplayName = "Sư Thầy Tĩnh",
		NameKey = "World.NameCoachMeditation",
		Card = "Huấn luyện viên • Thiền định",
		CardKey = "World.CardCoachMeditation",
		Look = Characters.LOOKS.CoachMeditation,
		Pose = "SitPray",
		Stool = false,
		StoolHeight = 0.55,
		CFrame = CFrame.lookAt(Vector3.new(-145.5, 0.6, 74.5), Vector3.new(-142, 0.6, 78)),
	})
	CollectionService:AddTag(model, tags.Training)
	model.Parent = town
end

-- ===== Dãy cao ốc phía xa + đồi núi =====
local function buildSkyline(town)
	local sky = Kit.folder("Skyline", town)
	local palette = {
		Color3.fromRGB(235, 235, 230),
		Color3.fromRGB(210, 220, 230),
		Color3.fromRGB(190, 200, 215),
		Color3.fromRGB(240, 225, 205),
		Color3.fromRGB(170, 190, 210),
	}
	local z = -230
	while z < 230 do
		local width = 18 + rng:NextNumber() * 14
		local height = 50 + rng:NextNumber() * 75
		local x = -335 - rng:NextNumber() * 35
		local color = Kit.pick(palette)
		local base = CFrame.new(x, 0, z + width / 2)
		decor({
			Name = "Tower",
			Size = Vector3.new(20, height, width - 2),
			CFrame = base * CFrame.new(0, height / 2, 0),
			Color = color,
			Material = Enum.Material.Concrete,
			Parent = sky,
		})
		-- Mặt kính: một tấm kính lớn + lưới khung bê tông (ngang mỗi tầng, dọc chia ô) cho ra lưới cửa sổ
		decor({
			Name = "Glazing",
			Size = Vector3.new(0.3, height - 6, width - 4),
			CFrame = base * CFrame.new(10.05, height / 2, 0),
			Color = Color3.fromRGB(80, 110, 140),
			Material = Enum.Material.Glass,
			Reflectance = 0.3,
			Parent = sky,
		})
		for band = 1, math.floor((height - 6) / 4.5) do
			decor({
				Name = "FloorBand",
				Size = Vector3.new(0.5, 1.1, width - 3.6),
				CFrame = base * CFrame.new(10.1, 3 + band * 4.5, 0),
				Color = color,
				Material = Enum.Material.Concrete,
				Parent = sky,
			})
		end
		local columns = math.max(3, math.floor((width - 4) / 3.2))
		for c = 1, columns - 1 do
			decor({
				Name = "Mullion",
				Size = Vector3.new(0.5, height - 6, 0.7),
				CFrame = base * CFrame.new(10.1, height / 2, -(width - 4) / 2 + (width - 4) / columns * c),
				Color = color,
				Material = Enum.Material.Concrete,
				Parent = sky,
			})
		end
		if rng:NextNumber() < 0.5 then
			decor({
				Name = "Crown",
				Size = Vector3.new(12, 6, width * 0.5),
				CFrame = base * CFrame.new(-2, height + 3, 0),
				Color = color:Lerp(Color3.new(0, 0, 0), 0.1),
				Material = Enum.Material.Concrete,
				Parent = sky,
			})
			decor({
				Name = "Beacon",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 1.2,
				CFrame = base * CFrame.new(-2, height + 6.8, 0),
				Color = Color3.fromRGB(255, 60, 60),
				Material = Enum.Material.Neon,
				Parent = sky,
			})
		end
		z += width + 2 + rng:NextNumber() * 4
	end
	local terrain = workspace.Terrain
	-- Đồi bao hai đầu thị trấn + núi xa phía sau
	for _, zEdge in { -255, 255 } do
		for x = -330, 0, 45 do
			terrain:FillBall(
				Vector3.new(x, -6, zEdge + rng:NextNumber() * 10),
				28 + rng:NextNumber() * 14,
				Enum.Material.Grass
			)
		end
	end
	for zz = -300, 300, 70 do
		terrain:FillBall(Vector3.new(-440, 0, zz), 50 + rng:NextNumber() * 25, Enum.Material.Grass)
		terrain:FillBall(Vector3.new(-460, 30, zz + 30), 30, Enum.Material.Rock)
	end
end

-- ===== Lắp ráp =====
function Town.build(map, worldTags)
	tags = worldTags
	local town = Kit.folder("Town", map)
	buildStreets(town)

	-- Cổng làng có tượng cá chép vàng (như cảnh mở đầu phim)
	Harbor.buildGate(
		town,
		-50,
		0,
		18,
		"LÀNG CHÀI VẠN CÂN",
		Color3.fromRGB(255, 215, 90),
		Color3.fromRGB(170, 70, 45),
		C.Gold,
		0.2
	)

	buildShop(town)
	buildQuestHouse(town)
	buildCraftStation(town)
	buildOuthousePond(town)
	buildWheatField(town)
	buildGym(town)
	buildDojo(town)
	buildMeditation(town)

	-- Phố nhà ống hai bên đường chính
	local houses = Kit.folder("Houses", town)
	local signIndex = 0
	for _, side in { -1, 1 } do
		local x = -133
		while x > -228 do
			local width = 9 + rng:NextInteger(0, 2)
			signIndex += 1
			local position = Vector3.new(x - width / 2, 0, side * 9.6)
			tubeHouse(
				houses,
				CFrame.lookAt(position, position - Vector3.new(0, 0, side)),
				width,
				rng:NextInteger(2, 4),
				signIndex
			)
			if rng:NextNumber() < 0.6 then
				motorbike(
					houses,
					CFrame.new(x - width / 2 + 1.5, 0.25, side * 7.4)
						* CFrame.Angles(0, rad(90 + rng:NextNumber() * 20), 0)
				)
			end
			x -= width + 1
		end
	end
	-- Dãy nhà phía sau (cao hơn, nhô lên sau dãy mặt phố) cho phố dày đặc như phim
	for _, side in { -1, 1 } do
		local x = -134
		while x > -230 do
			local width = 9 + rng:NextInteger(0, 3)
			local position = Vector3.new(x - width / 2, 0, side * 27.4)
			tubeHouse(
				houses,
				CFrame.lookAt(position, position - Vector3.new(0, 0, side)),
				width,
				rng:NextInteger(3, 5),
				0,
				true
			)
			x -= width + 0.6
		end
	end
	-- Cây bóng mát dọc vỉa hè phía nam
	for _, x in { -86, -142, -168, -196, -222 } do
		roundTree(houses, Vector3.new(x, 0.25, -8.2), 0.6, false)
	end
	-- Quán cà phê góc quảng trường + nhà ven đường chợ
	tubeHouse(houses, CFrame.lookAt(Vector3.new(-75, 0, 16.5), Vector3.new(-75, 0, 0)), 14, 3, 1)
	tubeHouse(houses, CFrame.lookAt(Vector3.new(-75, 0, -16.5), Vector3.new(-75, 0, 0)), 12, 2, 5)
	for _, z in { 32, 46, -40, -128, 120, 134 } do
		tubeHouse(
			houses,
			CFrame.lookAt(Vector3.new(-133, 0, z), Vector3.new(-120, 0, z)),
			12,
			rng:NextInteger(2, 3),
			signIndex + z
		)
	end
	for i = 0, 2 do
		plasticTable(
			town,
			Vector3.new(-66 - i * 5.5, 0.2, 11 + (i % 2) * 1.5),
			if i == 1 then C.StoolBlue else C.StoolRed
		)
	end

	-- Phố biển: cọ, ghế đá, xe nước mía, sạp dừa, bàn ghế nhựa, cột đèn
	local promenade = Kit.folder("Promenade", town)
	for z = -196, 196, 22 do
		if math.abs(z) > 12 then
			palm(promenade, Vector3.new(-41 + rng:NextNumber() * 2, 0.2, z + rng:NextNumber() * 4))
		end
	end
	for z = -180, 180, 40 do
		if math.abs(z) > 12 then
			Harbor.lampPost(promenade, Vector3.new(-31.5, 0.2, z + 6))
			bench(promenade, CFrame.lookAt(Vector3.new(-33.5, 0.2, z - 6), Vector3.new(0, 0.2, z - 6)))
		end
	end
	vendorCart(
		promenade,
		CFrame.lookAt(Vector3.new(-42, 0.2, 30), Vector3.new(-30, 0.2, 30)),
		"NƯỚC MÍA SIÊU SẠCH",
		Color3.fromRGB(200, 230, 120)
	)
	vendorCart(
		promenade,
		CFrame.lookAt(Vector3.new(-42, 0.2, -38), Vector3.new(-30, 0.2, -38)),
		"DỪA TƯƠI",
		Color3.fromRGB(90, 150, 60)
	)
	-- Quầy Chợ Ngọc (chợ người chơi): xe hàng bày ngọc trai, phím F mở MarketController
	if tags.Market then
		local stall = vendorCart(
			promenade,
			CFrame.lookAt(Vector3.new(-42, 0.2, -58), Vector3.new(-30, 0.2, -58)),
			"CHỢ NGỌC",
			Color3.fromRGB(210, 190, 255)
		)
		stall:SetAttribute("DisplayName", "Chợ Ngọc")
		CollectionService:AddTag(stall, tags.Market)
	end
	for i = 0, 3 do
		plasticTable(
			promenade,
			Vector3.new(-40 + (i % 2) * 5, 0.2, 44 + i * 6),
			if i % 2 == 0 then C.StoolRed else C.StoolBlue
		)
	end
	-- Bảng LED "Hệ thống đo trọng lượng" cạnh lối lên cầu tàu
	local led = Kit.model("WeightBoard", promenade)
	for _, x in { -44, -32 } do
		decor({
			Name = "LedPost",
			Size = Vector3.new(0.6, 8, 0.6),
			CFrame = CFrame.new(x, 4, -18),
			Color = C.Iron,
			Parent = led,
		})
	end
	local screen = decor({
		Name = "LedScreen",
		Size = Vector3.new(14, 5, 0.6),
		CFrame = CFrame.lookAt(Vector3.new(-38, 9, -18), Vector3.new(-38, 9, 0)),
		Color = Color3.fromRGB(15, 15, 20),
		Parent = led,
	})
	local _, ledLabel = Kit.surfaceText(
		screen,
		Enum.NormalId.Front,
		"HỆ THỐNG ĐO TRỌNG LƯỢNG\nKỶ LỤC THỊ TRẤN: ??? CÂN",
		Color3.fromRGB(255, 70, 50),
		Color3.fromRGB(15, 10, 12),
		Enum.Font.Arcade
	)
	ledLabel.Name = "LedText"
	decor({
		Name = "LedFrame",
		Size = Vector3.new(14.6, 5.6, 0.4),
		CFrame = screen.CFrame * CFrame.new(0, 0, 0.2),
		Color = Color3.fromRGB(200, 40, 40),
		Material = Enum.Material.Neon,
		Parent = led,
	})

	-- Bãi biển: ô dù, ghế nằm, cọ, thuyền thúng (Harbor lo thuyền)
	local beach = Kit.folder("Beach", town)
	for z = -170, 170, 34 do
		if math.abs(z) > 20 then
			local x = -18 + rng:NextNumber() * 14
			Harbor.umbrella(beach, Vector3.new(x, 0, z), {
				Kit.pick({
					Color3.fromRGB(230, 60, 50),
					Color3.fromRGB(40, 120, 210),
					Color3.fromRGB(250, 200, 40),
				}),
				Color3.fromRGB(245, 245, 240),
			})
			decor({
				Name = "Lounger",
				Size = Vector3.new(2, 0.4, 5),
				CFrame = CFrame.new(x + 2.5, 0.6, z + 1) * CFrame.Angles(rad(-8), 0, 0),
				Color = Color3.fromRGB(245, 245, 240),
				Solid = true,
				Parent = beach,
			})
		end
	end
	for _, z in { -60, -110, 95, 160 } do
		palm(beach, Vector3.new(-6 + rng:NextNumber() * 8, 0, z), 14)
	end

	-- Cây xanh, bụi cây, cột điện với dây điện chằng chịt
	local greenery = Kit.folder("Greenery", town)
	for _, position in
		{
			Vector3.new(-60, 0, 30),
			Vector3.new(-86, 0, 48),
			Vector3.new(-118, 0, 92),
			Vector3.new(-160, 0, 50),
			Vector3.new(-190, 0, 60),
			Vector3.new(-200, 0, -40),
			Vector3.new(-120, 0, -112),
			Vector3.new(-70, 0, -60),
			Vector3.new(-56, 0, -100),
			Vector3.new(-170, 0, 110),
			Vector3.new(-80, 0, 120),
			Vector3.new(-210, 0, 120),
		}
	do
		roundTree(greenery, position, 0.9 + rng:NextNumber() * 0.5, false)
	end
	for i = 0, 9 do
		local angle = i / 10 * math.pi * 2
		local offset = Vector3.new(math.cos(angle) * 15.5, 0, math.sin(angle) * 15.5)
		if math.abs(offset.Z) > 8 then
			bush(greenery, Vector3.new(-72, 0, 0) + offset)
		end
	end
	for _, x in { -82, -118, -164, -176 } do
		bush(greenery, Vector3.new(x, 0, 62))
	end
	for z = -150, 150, 30 do
		bush(greenery, Vector3.new(-238, 0, z + rng:NextNumber() * 8))
	end
	local poles = {}
	for x = -58, -226, -24 do
		local pole = decor({
			Name = "PowerPole",
			Size = Vector3.new(0.6, 12, 0.6),
			CFrame = CFrame.new(x, 6, 8.6),
			Color = Color3.fromRGB(150, 150, 145),
			Material = Enum.Material.Concrete,
			Solid = true,
			Parent = greenery,
		})
		decor({
			Name = "PoleArm",
			Size = Vector3.new(0.3, 0.3, 3),
			CFrame = CFrame.new(x, 11.3, 8.6),
			Color = C.Iron,
			Parent = greenery,
		})
		table.insert(poles, pole)
	end
	for i = 1, #poles - 1 do
		for w = -1, 1 do
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(0, 5.3, w * 1.3)
			a0.Parent = poles[i]
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(0, 5.3, w * 1.3)
			a1.Parent = poles[i + 1]
			local wire = Instance.new("Beam")
			wire.Attachment0 = a0
			wire.Attachment1 = a1
			wire.Width0, wire.Width1 = 0.08, 0.08
			wire.Color = ColorSequence.new(Color3.fromRGB(25, 25, 25))
			wire.Segments = 10
			wire.CurveSize0 = -1.5 - w * 0.4
			wire.CurveSize1 = 1.5 + w * 0.4
			wire.FaceCamera = true
			wire.Parent = poles[i]
		end
	end
	-- Dây cờ đuôi nheo vắt ngang đường
	for _, x in { -88, -140, -190 } do
		for i = 0, 9 do
			local z = -9 + i * 2
			decor({
				Name = "Pennant",
				ClassName = "WedgePart",
				Size = Vector3.new(0.05, 1.2, 1.2),
				CFrame = CFrame.new(x, 10.5 - math.sin(i / 9 * math.pi) * 1.2, z)
					* CFrame.Angles(rad(180), 0, 0),
				Color = Kit.pick({
					Color3.fromRGB(230, 50, 40),
					Color3.fromRGB(250, 200, 40),
					Color3.fromRGB(40, 140, 220),
					Color3.fromRGB(60, 180, 90),
				}),
				Parent = greenery,
			})
		end
	end
	-- Đèn đường dọc phố chính
	for x = -70, -226, -30 do
		Harbor.lampPost(greenery, Vector3.new(x, 0.25, -8.6))
	end

	-- Dàn nhân vật phim trong thị trấn
	local people = Kit.folder("TownPeople", town)
	Characters.build(people, {
		Name = "TuanReview",
		DisplayName = "Tuấn Review",

		NameKey = "World.NameTuan",

		CardKey = "World.CardTuan",
		Card = "KOL câu cá • 3 triệu follow",
		Look = Characters.LOOKS.Tuan,
		Pose = "Selfie",
		CFrame = CFrame.lookAt(Vector3.new(-57, 0.2, 11), Vector3.new(-70, 0.2, 4)),
	})
	Characters.build(people, {
		Name = "TieuMy",
		DisplayName = "Tiểu Mỹ",

		NameKey = "World.NameTieuMy",

		CardKey = "World.CardTieuMy",
		Card = "Chỉ thích người có thực lực",
		Look = Characters.LOOKS.TieuMy,
		Pose = "Stand",
		CFrame = CFrame.lookAt(Vector3.new(-36, 0.2, 22), Vector3.new(-20, 0.2, 20)),
	})

	-- Điểm dịch chuyển nhanh (đứng trước mặt từng nơi, quay vào trong)
	local points = Kit.folder("TeleportPoints", town)
	Kit.teleportPoint(points, "Training_Gym", Vector3.new(-66, 0.5, 69), Vector3.new(-66, 0, 80))
	Kit.teleportPoint(points, "Training_Dojo", Vector3.new(-100, 0.5, 70), Vector3.new(-100, 0, 82))
	Kit.teleportPoint(points, "Training_Meditation", Vector3.new(-142, 0.6, 72), Vector3.new(-142, 0, 80))
	Kit.teleportPoint(points, "Outhouse", Vector3.new(-95, 0, -63.5), Vector3.new(-95, 0, -82))
	Kit.teleportPoint(points, "Wheat", Vector3.new(-131, 0, -82), Vector3.new(-160, 0, -82))
	Kit.teleportPoint(points, "Shop", Vector3.new(-100, 0.25, -9), Vector3.new(-100, 0, -20))
	Kit.teleportPoint(points, "Quest", Vector3.new(-100, 0.25, 13.6), Vector3.new(-100, 0, 20))
	Kit.teleportPoint(points, "Craft", Vector3.new(-60, 0.4, -18.5), Vector3.new(-60, 0, -30))

	buildSkyline(town)
	return town
end

return Town
