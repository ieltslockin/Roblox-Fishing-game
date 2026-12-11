-- Harbor (HÌNH ẢNH — phiên đồ họa): bến cảng, cầu tàu dài ra 3 vùng biển, cổng vùng, thuyền, phao, hải đăng.
-- Theo phong cách phim: cầu tàu gỗ dài trên cọc, gờ thấp hai bên, cột đèn tròn, ghế nhựa đỏ + ô che,
-- sàn câu rộng ở cuối cầu, tàu cá xanh có băng rôn.
--
-- Mặt sàn cầu tàu: y = 0.5. Mặt nước: y = -1 (đỉnh các Part vùng câu).

local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ZoneData = require(Shared.ZoneData)
local NpcFunRules = require(Shared.NpcFunRules)

local Kit = require(script.Parent.Kit)
local Characters = require(script.Parent.Characters)

local Harbor = {}

local C = Kit.Colors
local rad = math.rad
local rng = Kit.rng

Harbor.DeckTop = 0.5
Harbor.WaterY = -1
Harbor.PierStart = -30
Harbor.PierEnd = 372
Harbor.PierHalfWidth = 7

-- Các sàn câu rộng (x giữa, nửa dài theo x, nửa rộng theo z)
Harbor.Platforms = {
	{ Name = "HarborDeck", X = 75, HalfX = 15, HalfZ = 20 },
	{ Name = "OpenSeaDeck", X = 195, HalfX = 15, HalfZ = 20 },
	{ Name = "AbyssDeck", X = 351, HalfX = 21, HalfZ = 22 },
}

Harbor.ZoneColors = {
	Harbor = Color3.fromRGB(120, 220, 255),
	OpenSea = Color3.fromRGB(90, 150, 255),
	Abyss = Color3.fromRGB(190, 110, 255),
}

-- ===== Cầu tàu =====
-- Tông gỗ ván (sáng / sẫm xen kẽ như cầu tàu trong phim)
local PLANK_TONES = {
	Color3.fromRGB(160, 116, 74),
	Color3.fromRGB(148, 104, 64),
	Color3.fromRGB(170, 126, 82),
	Color3.fromRGB(138, 98, 62),
	Color3.fromRGB(155, 112, 70),
}

-- Lớp sàn liền bên dưới (va chạm + raycast ổn định), mặt trên thấp hơn mặt ván 0.1 -> khe ván tối
local function deckBase(parent, centerX, lengthX, centerZ, widthZ)
	Kit.part({
		Name = "Deck",
		Size = Vector3.new(lengthX, 1, widthZ),
		CFrame = CFrame.new(centerX, Harbor.DeckTop - 0.6, centerZ),
		Color = Color3.fromRGB(58, 42, 30),
		Material = Enum.Material.Wood,
		Parent = parent,
	})
end

-- Ván lát ngang từng tấm: khe nhỏ, lệch góc nhẹ, màu gỗ thay đổi
local function planks(parent, x0, x1, centerZ, widthZ)
	local pitch = 0.95
	local count = math.floor((x1 - x0) / pitch)
	local step = (x1 - x0) / count
	for i = 0, count - 1 do
		local x = x0 + step * (i + 0.5)
		Kit.part({
			Name = "Plank",
			Size = Vector3.new(step - 0.1, 0.3, widthZ - 0.1),
			CFrame = CFrame.new(x, Harbor.DeckTop - 0.15 - rng:NextNumber() * 0.03, centerZ)
				* CFrame.Angles(0, rad((rng:NextNumber() - 0.5) * 1.2), 0),
			Color = Kit.vary(PLANK_TONES[rng:NextInteger(1, #PLANK_TONES)], 0.04),
			Material = Enum.Material.Wood,
			Parent = parent,
		})
	end
end

local function pile(parent, x, z, top)
	Kit.pillar({
		Name = "Pile",
		Size = Vector3.new(1.1, 18, 1.1),
		CFrame = CFrame.new(x, top - 9, z),
		Color = C.Pile,
		Material = Enum.Material.Wood,
		Decor = true,
		Parent = parent,
	})
end

local function lampPost(parent, position, color)
	Kit.decor({
		Name = "LampPost",
		Size = Vector3.new(0.35, 6, 0.35),
		CFrame = CFrame.new(position + Vector3.new(0, 3, 0)),
		Color = C.Iron,
		Material = Enum.Material.Metal,
		Solid = true,
		Parent = parent,
	})
	Kit.decor({
		Name = "LampArm",
		Size = Vector3.new(0.25, 0.25, 1.2),
		CFrame = CFrame.new(position + Vector3.new(0, 5.9, 0)),
		Color = C.Iron,
		Parent = parent,
	})
	local globe = Kit.decor({
		Name = "Lamp",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.9,
		CFrame = CFrame.new(position + Vector3.new(0, 6.5, 0)),
		Color = Color3.fromRGB(250, 240, 220),
		Material = Enum.Material.SmoothPlastic,
		Parent = parent,
	})
	Kit.nightLight(globe, Kit.pointLight(globe, color or C.WarmLight, 20, 1.6))
end

local function umbrella(parent, position, colors)
	local tilt = CFrame.Angles(rad(5), 0, rad(-4))
	Kit.decor({
		Name = "UmbrellaPole",
		Size = Vector3.new(0.2, 7.6, 0.2),
		CFrame = CFrame.new(position + Vector3.new(0, 3.8, 0)) * tilt,
		Color = Color3.fromRGB(235, 235, 235),
		Parent = parent,
	})
	local top = (CFrame.new(position) * tilt * CFrame.new(0, 7.4, 0)).Position
	-- Tán ô hình vòm: bán cầu dẹt (mặt dưới ẩn bởi đĩa viền) + diềm viền + chóp
	Kit.decor({
		Name = "Canopy",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(7.4, 2.6, 7.4),
		CFrame = CFrame.new(top) * tilt,
		Color = colors[1],
		Material = Enum.Material.Fabric,
		Parent = parent,
	})
	Kit.disc({
		Name = "CanopyRim",
		Size = Vector3.new(7.5, 0.18, 7.5),
		CFrame = CFrame.new(top) * tilt,
		Color = colors[2] or colors[1],
		Material = Enum.Material.Fabric,
		Parent = parent,
	})
	Kit.decor({
		Name = "CanopyTip",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.5,
		CFrame = CFrame.new(top) * tilt * CFrame.new(0, 1.35, 0),
		Color = colors[2] or colors[1],
		Parent = parent,
	})
end

local function bucket(parent, position, color)
	Kit.disc({
		Name = "Bucket",
		Size = Vector3.new(1.1, 1.1, 1.1),
		CFrame = CFrame.new(position + Vector3.new(0, 0.55, 0)),
		Color = color or C.StoolBlue,
		Parent = parent,
	})
end

local function cooler(parent, position, angle)
	local base = CFrame.new(position) * CFrame.Angles(0, angle or 0, 0)
	Kit.decor({
		Name = "Cooler",
		Size = Vector3.new(2, 1.3, 1.3),
		CFrame = base * CFrame.new(0, 0.65, 0),
		Color = Color3.fromRGB(240, 240, 240),
		Solid = true,
		Parent = parent,
	})
	Kit.decor({
		Name = "CoolerLid",
		Size = Vector3.new(2.05, 0.25, 1.35),
		CFrame = base * CFrame.new(0, 1.4, 0),
		Color = Color3.fromRGB(40, 120, 210),
		Parent = parent,
	})
end

local function bollard(parent, x, z)
	Kit.pillar({
		Name = "Bollard",
		Size = Vector3.new(0.8, 1, 0.8),
		CFrame = CFrame.new(x, Harbor.DeckTop + 0.5, z),
		Color = Color3.fromRGB(40, 40, 44),
		Material = Enum.Material.Metal,
		Decor = true,
		Parent = parent,
	})
end

local function buildPier(parent)
	local pier = Kit.model("Pier", parent)
	local half = Harbor.PierHalfWidth
	-- Sàn chính: lớp đế liền + ván lát ngang
	deckBase(pier, (Harbor.PierStart + Harbor.PierEnd) / 2, Harbor.PierEnd - Harbor.PierStart, 0, half * 2)
	planks(pier, Harbor.PierStart, Harbor.PierEnd, 0, half * 2)
	-- Dầm dọc hai bên mép sàn
	for _, side in { -1, 1 } do
		Kit.decor({
			Name = "Stringer",
			Size = Vector3.new(Harbor.PierEnd - 10, 0.7, 0.5),
			CFrame = CFrame.new((10 + Harbor.PierEnd) / 2, Harbor.DeckTop - 0.85, side * (half - 0.1)),
			Color = Color3.fromRGB(70, 52, 38),
			Material = Enum.Material.Wood,
			Parent = pier,
		})
	end
	-- Gờ thấp hai bên (chừa chỗ ở các sàn rộng)
	local function kerb(x0, x1, z)
		if x1 - x0 < 1 then
			return
		end
		Kit.part({
			Name = "Kerb",
			Size = Vector3.new(x1 - x0, 0.3, 0.45),
			CFrame = CFrame.new((x0 + x1) / 2, Harbor.DeckTop + 0.15, z),
			Color = C.WoodDark,
			Material = Enum.Material.Wood,
			Parent = pier,
		})
	end
	local cuts = { { Harbor.PierStart, 10 } }
	for _, platform in Harbor.Platforms do
		table.insert(cuts, { platform.X - platform.HalfX, platform.X + platform.HalfX })
	end
	table.sort(cuts, function(a, b)
		return a[1] < b[1]
	end)
	local cursor = Harbor.PierStart
	for _, cut in cuts do
		for _, z in { -half + 0.22, half - 0.22 } do
			kerb(math.max(cursor, 10), cut[1], z)
		end
		cursor = math.max(cursor, cut[2])
	end

	-- Cọc + xà ngang dưới sàn
	for px = 10, Harbor.PierEnd, 10 do
		for _, z in { -half + 0.6, half - 0.6 } do
			pile(pier, px, z, Harbor.DeckTop - 1)
		end
		Kit.decor({
			Name = "CrossBeam",
			Size = Vector3.new(0.8, 0.8, half * 2),
			CFrame = CFrame.new(px, Harbor.DeckTop - 1.4, 0),
			Color = C.Pile,
			Material = Enum.Material.Wood,
			Parent = pier,
		})
	end

	-- Sàn câu rộng
	for _, platform in Harbor.Platforms do
		local deck = Kit.model(platform.Name, pier)
		for _, side in { -1, 1 } do
			local z0 = half
			local z1 = platform.HalfZ
			deckBase(deck, platform.X, platform.HalfX * 2, side * (z0 + z1) / 2, z1 - z0)
			planks(
				deck,
				platform.X - platform.HalfX,
				platform.X + platform.HalfX,
				side * (z0 + z1) / 2,
				z1 - z0
			)
			Kit.part({
				Name = "Kerb",
				Size = Vector3.new(platform.HalfX * 2, 0.3, 0.45),
				CFrame = CFrame.new(platform.X, Harbor.DeckTop + 0.15, side * (platform.HalfZ - 0.22)),
				Color = C.WoodDark,
				Parent = deck,
			})
			for px = platform.X - platform.HalfX + 1, platform.X + platform.HalfX - 1, 8 do
				pile(deck, px, side * (platform.HalfZ - 0.8), Harbor.DeckTop - 1)
				bollard(deck, px, side * (platform.HalfZ - 1))
			end
		end
	end

	-- Cột đèn (so le hai bên) + ghế nhựa, ô, xô, thùng đá
	local lampSide = 1
	for lx = 0, Harbor.PierEnd - 4, 26 do
		lampPost(pier, Vector3.new(lx, Harbor.DeckTop, lampSide * (half - 0.6)))
		lampSide = -lampSide
	end
	local stoolColors = { C.StoolRed, C.StoolRed, C.StoolBlue, Color3.fromRGB(40, 160, 90) }
	for sx = 18, Harbor.PierEnd - 30, 13 do
		if rng:NextNumber() < 0.55 then
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			local base = Vector3.new(sx + rng:NextNumber() * 3, Harbor.DeckTop, side * (half - 1.6))
			Kit.decor({
				Name = "EmptyStool",
				Size = Vector3.new(1.6, 1, 1.6),
				CFrame = CFrame.new(base + Vector3.new(0, 0.5, 0))
					* CFrame.Angles(0, rng:NextNumber() * 3, 0),
				Color = Kit.pick(stoolColors),
				Solid = true,
				Parent = pier,
			})
			if rng:NextNumber() < 0.5 then
				bucket(
					pier,
					base + Vector3.new(1.8, 0, 0),
					Kit.pick({ C.StoolBlue, Color3.fromRGB(240, 200, 40) })
				)
			else
				cooler(pier, base + Vector3.new(2, 0, 0), rng:NextNumber() * 2)
			end
		end
	end
	return pier
end

Harbor.lampPost = lampPost
Harbor.umbrella = umbrella
Harbor.bucket = bucket
Harbor.cooler = cooler

-- ===== Cổng vùng: kiểu cổng làng mái ngói cong, bảng ghi cấp yêu cầu, tượng cá trên nóc =====
local function fishStatue(parent, cf, scale, color, glow)
	local body = Kit.decor({
		Name = "FishStatue",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.2, 1.4, 3.2) * scale,
		CFrame = cf,
		Color = color,
		Material = Enum.Material.Foil,
		Parent = parent,
	})
	Kit.decor({
		Name = "FishTail",
		ClassName = "WedgePart",
		Size = Vector3.new(0.25, 1.6, 1.2) * scale,
		CFrame = cf * CFrame.new(0, 0.5 * scale, 1.9 * scale) * CFrame.Angles(rad(-30), 0, 0),
		Color = color,
		Material = Enum.Material.Foil,
		Parent = parent,
	})
	Kit.decor({
		Name = "FishFin",
		ClassName = "WedgePart",
		Size = Vector3.new(0.2, 0.8, 1.2) * scale,
		CFrame = cf * CFrame.new(0, 0.8 * scale, 0.2 * scale),
		Color = color,
		Material = Enum.Material.Foil,
		Parent = parent,
	})
	for _, side in { -1, 1 } do
		Kit.decor({
			Name = "FishEye",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.3 * scale,
			CFrame = cf * CFrame.new(side * 0.5 * scale, 0.2 * scale, -1.1 * scale),
			Color = Color3.fromRGB(20, 20, 20),
			Parent = parent,
		})
	end
	if glow then
		Kit.pointLight(body, color, 12 * scale, 0.8)
	end
	return body
end

function Harbor.buildGate(parent, x, z, width, text, textColor, roofColor, statueColor, baseY)
	local gate = Kit.model("ZoneGate", parent)
	local half = width / 2
	local ground = baseY or Harbor.DeckTop
	local pillarColor = Color3.fromRGB(150, 45, 40)
	for _, side in { -1, 1 } do
		Kit.decor({
			Name = "GatePillar",
			Size = Vector3.new(1.6, 11, 1.6),
			CFrame = CFrame.new(x, ground + 5.5, z + side * half),
			Color = pillarColor,
			Solid = true,
			Parent = gate,
		})
		Kit.decor({
			Name = "PillarCap",
			Size = Vector3.new(2.1, 0.6, 2.1),
			CFrame = CFrame.new(x, ground + 11.3, z + side * half),
			Color = Color3.fromRGB(230, 200, 120),
			Parent = gate,
		})
		-- Đèn lồng đỏ treo hai bên
		local lantern = Kit.decor({
			Name = "Lantern",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.1, 1.3, 1.1),
			CFrame = CFrame.new(x - 1.3, ground + 8.2, z + side * (half - 1.6)),
			Color = Color3.fromRGB(220, 50, 40),
			Material = Enum.Material.SmoothPlastic,
			Parent = gate,
		})
		Kit.nightLight(
			lantern,
			Kit.pointLight(lantern, Color3.fromRGB(255, 120, 80), 12, 1.2),
			Color3.fromRGB(255, 90, 60)
		)
	end
	Kit.decor({
		Name = "Lintel",
		Size = Vector3.new(1.4, 1.2, width + 2.6),
		CFrame = CFrame.new(x, ground + 10.2, z),
		Color = pillarColor,
		Parent = gate,
	})
	-- Mái ngói 2 mái + đầu đao cong
	for _, side in { -1, 1 } do
		Kit.decor({
			Name = "Roof",
			ClassName = "WedgePart",
			Size = Vector3.new(width + 5, 1.6, 2.4),
			CFrame = CFrame.new(x + side * 1.2, ground + 12.3, z) * CFrame.Angles(0, rad(-side * 90), 0),
			Color = roofColor,
			Material = Enum.Material.Slate,
			Parent = gate,
		})
		Kit.decor({
			Name = "Eave",
			ClassName = "WedgePart",
			Size = Vector3.new(1.4, 1.4, 1.8),
			CFrame = CFrame.new(x, ground + 12.6, z + side * (half + 3.2))
				* CFrame.Angles(0, rad(if side > 0 then 0 else 180), 0),
			Color = roofColor,
			Material = Enum.Material.Slate,
			Parent = gate,
		})
	end
	Kit.decor({
		Name = "Ridge",
		Size = Vector3.new(0.6, 0.6, width + 5),
		CFrame = CFrame.new(x, ground + 13.3, z),
		Color = Color3.fromRGB(230, 200, 120),
		Parent = gate,
	})
	local board = Kit.decor({
		Name = "GateBoard",
		Size = Vector3.new(0.5, 2.6, width - 1.5),
		CFrame = CFrame.new(x, ground + 8.4, z),
		Color = Color3.fromRGB(40, 30, 25),
		Parent = gate,
	})
	Kit.surfaceText(board, Enum.NormalId.Left, text, textColor, Color3.fromRGB(40, 30, 25))
	Kit.surfaceText(board, Enum.NormalId.Right, text, textColor, Color3.fromRGB(40, 30, 25))
	Kit.decor({
		Name = "BoardGlow",
		Size = Vector3.new(0.3, 2.9, width - 1.2),
		CFrame = CFrame.new(x, ground + 8.4, z),
		Color = textColor,
		Material = Enum.Material.Neon,
		Transparency = 0.2,
		Parent = gate,
	})
	if statueColor then
		fishStatue(
			gate,
			CFrame.new(x, ground + 15.6, z) * CFrame.Angles(rad(-15), 0, 0),
			1.6,
			statueColor,
			true
		)
	end
	return gate
end

-- ===== Thuyền =====
local function basketBoat(parent, position)
	-- Thuyền thúng tròn
	local boat = Kit.decor({
		Name = "BasketBoat",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(5, 2.4, 5),
		CFrame = CFrame.new(position),
		Color = Color3.fromRGB(120, 95, 60),
		Material = Enum.Material.Fabric,
		Parent = parent,
	})
	Kit.disc({
		Name = "Rim",
		Size = Vector3.new(5.2, 0.35, 5.2),
		CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0)),
		Color = Color3.fromRGB(90, 70, 45),
		Parent = parent,
	})
	Kit.beam(
		position + Vector3.new(-1.5, 0.8, 0.5),
		position + Vector3.new(2.5, 1.5, -3),
		0.18,
		{ Name = "Oar", Color = C.WoodPale, Parent = parent }
	)
	return boat
end

local function trawler(parent, cf, hullColor, bannerText)
	local boat = Kit.model("FishingBoat", parent)
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	Kit.decor({
		Name = "Hull",
		Size = Vector3.new(6, 3, 14),
		CFrame = at(0, 0, 0),
		Color = hullColor,
		Solid = true,
		Parent = boat,
	})
	Kit.decor({
		Name = "Bow",
		ClassName = "WedgePart",
		Size = Vector3.new(6, 3, 4),
		CFrame = at(0, 0, -9) * CFrame.Angles(0, rad(180), 0),
		Color = hullColor,
		Solid = true,
		Parent = boat,
	})
	Kit.decor({
		Name = "Stripe",
		Size = Vector3.new(6.1, 0.5, 14.1),
		CFrame = at(0, 1.3, 0),
		Color = Color3.fromRGB(190, 35, 30),
		Parent = boat,
	})
	Kit.decor({
		Name = "Cabin",
		Size = Vector3.new(4, 3, 4.5),
		CFrame = at(0, 3, 3),
		Color = Color3.fromRGB(240, 240, 235),
		Solid = true,
		Parent = boat,
	})
	local window = Kit.decor({
		Name = "CabinWindow",
		Size = Vector3.new(3.2, 1, 0.2),
		CFrame = at(0, 3.6, 0.7),
		Color = C.Glass,
		Material = Enum.Material.Glass,
		Parent = boat,
	})
	Kit.nightLight(window, nil, C.WarmLight)
	Kit.decor({
		Name = "CabinRoof",
		Size = Vector3.new(4.6, 0.4, 5.2),
		CFrame = at(0, 4.7, 3),
		Color = Color3.fromRGB(40, 90, 160),
		Parent = boat,
	})
	Kit.decor({
		Name = "Mast",
		Size = Vector3.new(0.3, 10, 0.3),
		CFrame = at(0, 6.5, -2),
		Color = C.WoodDark,
		Parent = boat,
	})
	local flag = Kit.decor({
		Name = "Banner",
		Size = Vector3.new(0.15, 2.2, 6),
		CFrame = at(0, 9.5, -5.2),
		Color = Color3.fromRGB(200, 30, 30),
		Material = Enum.Material.Fabric,
		Parent = boat,
	})
	Kit.surfaceText(
		flag,
		Enum.NormalId.Left,
		bannerText,
		Color3.fromRGB(255, 220, 90),
		Color3.fromRGB(200, 30, 30)
	)
	Kit.surfaceText(
		flag,
		Enum.NormalId.Right,
		bannerText,
		Color3.fromRGB(255, 220, 90),
		Color3.fromRGB(200, 30, 30)
	)
	-- Đôi mắt vẽ ở mũi thuyền (thuyền chài Việt)
	for _, side in { -1, 1 } do
		Kit.decor({
			Name = "BoatEye",
			Size = Vector3.new(0.1, 0.8, 1.4),
			CFrame = at(side * 3.02, 0.4, -6.5),
			Color = Color3.fromRGB(250, 250, 245),
			Parent = boat,
		})
		Kit.decor({
			Name = "BoatPupil",
			Size = Vector3.new(0.12, 0.5, 0.5),
			CFrame = at(side * 3.04, 0.4, -6.7),
			Color = Color3.fromRGB(20, 20, 20),
			Parent = boat,
		})
	end
	local lamp = Kit.decor({
		Name = "MastLamp",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.6,
		CFrame = at(0, 11.7, -2),
		Color = Color3.fromRGB(255, 240, 200),
		Parent = boat,
	})
	Kit.nightLight(lamp, Kit.pointLight(lamp, C.WarmLight, 16, 1))
	return boat
end

-- ===== Phao đánh dấu ranh giới vùng =====
local function buoy(parent, position, color)
	Kit.decor({
		Name = "Buoy",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.8, 1.8, 1.8),
		CFrame = CFrame.new(position + Vector3.new(0, 0.1, 0)),
		Color = Color3.fromRGB(230, 60, 50),
		Parent = parent,
	})
	Kit.decor({
		Name = "BuoyBand",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 1.9, 1.9),
		CFrame = CFrame.new(position + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, rad(90)),
		Color = Color3.fromRGB(245, 245, 245),
		Parent = parent,
	})
	local top = Kit.decor({
		Name = "BuoyLight",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.6,
		CFrame = CFrame.new(position + Vector3.new(0, 1.3, 0)),
		Color = color,
		Material = Enum.Material.Neon,
		Parent = parent,
	})
	return top
end

-- ===== Hải đăng trên đảo đá =====
local function lighthouse(parent, position)
	local model = Kit.model("Lighthouse", parent)
	local terrain = workspace.Terrain
	terrain:FillBall(position + Vector3.new(0, -6, 0), 14, Enum.Material.Rock)
	terrain:FillBall(position + Vector3.new(6, -7, 8), 9, Enum.Material.Basalt)
	terrain:FillBall(position + Vector3.new(-8, -8, -5), 8, Enum.Material.Rock)
	local base = position + Vector3.new(0, 4, 0)
	for i = 0, 5 do
		Kit.pillar({
			Name = "Tower",
			Size = Vector3.new(6 - i * 0.5, 4, 6 - i * 0.5),
			CFrame = CFrame.new(base + Vector3.new(0, i * 4 + 2, 0)),
			Color = if i % 2 == 0 then Color3.fromRGB(245, 245, 240) else Color3.fromRGB(200, 40, 40),
			Decor = true,
			Solid = true,
			Parent = model,
		})
	end
	local roomY = base.Y + 25
	Kit.disc({
		Name = "Gallery",
		Size = Vector3.new(5.5, 0.4, 5.5),
		CFrame = CFrame.new(base.X, roomY - 0.8, base.Z),
		Color = C.Iron,
		Parent = model,
	})
	local lantern = Kit.pillar({
		Name = "LanternRoom",
		Size = Vector3.new(3.2, 3, 3.2),
		CFrame = CFrame.new(base.X, roomY + 0.8, base.Z),
		Color = Color3.fromRGB(255, 240, 190),
		Material = Enum.Material.Glass,
		Transparency = 0.2,
		Decor = true,
		Parent = model,
	})
	Kit.nightLight(
		lantern,
		Kit.pointLight(lantern, Color3.fromRGB(255, 235, 170), 40, 2),
		Color3.fromRGB(255, 240, 180)
	)
	Kit.decor({
		Name = "Cap",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(3.8, 2.4, 3.8),
		CFrame = CFrame.new(base.X, roomY + 2.6, base.Z),
		Color = Color3.fromRGB(200, 40, 40),
		Parent = model,
	})
	-- Chùm sáng quay (Environment cho quay ban đêm)
	local beam = Kit.decor({
		Name = "LighthouseBeam",
		Size = Vector3.new(60, 2.5, 2.5),
		CFrame = CFrame.new(base.X + 30, roomY + 0.8, base.Z),
		Color = Color3.fromRGB(255, 245, 200),
		Material = Enum.Material.Neon,
		Transparency = 1,
		CastShadow = false,
		Parent = model,
	})
	beam:SetAttribute("Pivot", Vector3.new(base.X, roomY + 0.8, base.Z))
	CollectionService:AddTag(beam, "MapLighthouseBeam")
	return model
end

-- ===== Xác tàu đắm + đá ngầm ở Vực Thẳm =====
local function shipwreck(parent, position)
	local model = Kit.model("Shipwreck", parent)
	local cf = CFrame.new(position) * CFrame.Angles(rad(8), rad(35), rad(-24))
	Kit.decor({
		Name = "WreckHull",
		Size = Vector3.new(8, 5, 22),
		CFrame = cf,
		Color = Color3.fromRGB(70, 60, 50),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	Kit.decor({
		Name = "WreckBow",
		ClassName = "WedgePart",
		Size = Vector3.new(8, 5, 6),
		CFrame = cf * CFrame.new(0, 0, -14) * CFrame.Angles(0, rad(180), 0),
		Color = Color3.fromRGB(70, 60, 50),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	Kit.decor({
		Name = "BrokenMast",
		Size = Vector3.new(0.6, 16, 0.6),
		CFrame = cf * CFrame.new(0, 8, -2) * CFrame.Angles(rad(14), 0, rad(10)),
		Color = Color3.fromRGB(50, 42, 36),
		Parent = model,
	})
	local tatter = Kit.decor({
		Name = "TornSail",
		Size = Vector3.new(0.1, 6, 5),
		CFrame = cf * CFrame.new(0, 11, -2) * CFrame.Angles(rad(14), rad(90), rad(10)),
		Color = Color3.fromRGB(180, 170, 150),
		Material = Enum.Material.Fabric,
		Transparency = 0.15,
		Parent = model,
	})
	Kit.emitter(tatter, {
		Color = ColorSequence.new(Color3.fromRGB(170, 120, 255)),
		LightEmission = 1,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Size = NumberSequence.new(0.3),
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(0.5, 1),
		Rate = 2,
		SpreadAngle = Vector2.new(180, 180),
	})
	return model
end

local function seaRocks()
	local terrain = workspace.Terrain
	local spots = {
		{ Vector3.new(420, -6, -150), 12 },
		{ Vector3.new(445, -8, -168), 9 },
		{ Vector3.new(470, -5, 160), 14 },
		{ Vector3.new(500, -9, 120), 10 },
		{ Vector3.new(160, -10, -175), 8 },
		{ Vector3.new(90, -11, 170), 7 },
		{ Vector3.new(520, -4, -40), 11 },
	}
	for _, spot in spots do
		terrain:FillBall(spot[1], spot[2], Enum.Material.Rock)
		terrain:FillBall(
			spot[1] + Vector3.new(spot[2] * 0.5, -2, spot[2] * 0.4),
			spot[2] * 0.7,
			Enum.Material.Basalt
		)
	end
	-- Vòm đá đen ở Vực Thẳm
	for i = 0, 6 do
		local a = i / 6 * math.pi
		terrain:FillBall(
			Vector3.new(470 + math.cos(a) * 22, -4 + math.sin(a) * 22, 40),
			6,
			Enum.Material.Basalt
		)
	end
end

-- ===== Vùng câu (HỢP ĐỒNG) =====
local function buildZone(parent, tags, zoneId, minX, maxX)
	local zone = Kit.part({
		Name = "Zone_" .. zoneId,
		Size = Vector3.new(maxX - minX, 8, 440),
		CFrame = CFrame.new((minX + maxX) / 2, Harbor.WaterY - 4, 0), -- mặt trên ở y = -1 (mặt nước)
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
	})
	zone:SetAttribute("ZoneId", zoneId)
	CollectionService:AddTag(zone, tags.Zone)
	return zone
end

-- ===== Dàn nhân vật trên cầu tàu =====
local function populate(parent)
	local npcs = Kit.folder("PierPeople", parent)
	local deck = Harbor.DeckTop
	local half = Harbor.PierHalfWidth
	local function facingOut(x, side)
		local position = Vector3.new(x, deck, side * (half - 1.3))
		return CFrame.lookAt(position, position + Vector3.new(0, 0, side))
	end
	local function lineTo(x, side, distance)
		return Vector3.new(x + rng:NextNumber() * 2 - 1, Harbor.WaterY, side * (half + distance))
	end

	-- Bin và Bố Bin ngồi cạnh nhau trên ghế nhựa đỏ (Bến Cảng)
	Characters.build(npcs, {
		Name = "Bin",
		DisplayName = "Bin",

		NameKey = "World.NameBin",

		CardKey = "World.CardBin",
		Card = "Cảnh giới: 1 cân",
		Look = Characters.LOOKS.Bin,
		Pose = "SitFish",
		CFrame = facingOut(38, 1),
		LineTo = lineTo(38, 1, 14),
	})
	Characters.build(npcs, {
		Name = "BoBin",
		DisplayName = "Bố Bin",

		NameKey = "World.NameBoBin",

		CardKey = "World.CardBoBin",
		Card = "Thất nghiệp • mì tôm",
		Look = Characters.LOOKS.BoBin,
		Pose = "SitEat",
		CFrame = facingOut(42.5, 1),
	})
	-- Ông Tám Mỏ Hỗn: đứng mép cầu tàu đối diện nhà Bin, quay lưng ra hồ, chửi người câu cá.
	-- Người chơi đấm (E) / đá (R) được (Services/NpcFunService + client Visuals/NpcFun).
	do
		local position = Vector3.new(40, deck, -(half - 1.3))
		local tam = Characters.build(npcs, {
			Name = "OngTam",
			DisplayName = "Ông Tám Mỏ Hỗn",
			NameKey = "World.NameOngTam",
			CardKey = "World.CardOngTam",
			Card = "Chuyên gia chửi người câu cá",
			CardColor = Color3.fromRGB(255, 150, 120),
			Look = Characters.LOOKS.OngTam,
			Pose = "Shout",
			CFrame = CFrame.lookAt(position, position + Vector3.new(0, 0, 1)),
			Tag = NpcFunRules.Tag,
		})
		tam:SetAttribute("Home", tam.PrimaryPart.CFrame)
		tam:SetAttribute("WaterY", Harbor.WaterY)
		tam:SetAttribute("SkinColor", Characters.LOOKS.OngTam.Skin)
		local torso = tam:FindFirstChild("Torso")
		for index, action in
			{
				{ "NpcPunch", "Đấm", Enum.KeyCode.E, Enum.KeyCode.ButtonX },
				{ "NpcKick", "Đá", Enum.KeyCode.R, Enum.KeyCode.ButtonY },
			}
		do
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = action[1]
			prompt:SetAttribute("Interaction", action[1])
			prompt.ActionText = action[2]
			prompt.ObjectText = "Ông Tám Mỏ Hỗn"
			prompt.KeyboardKeyCode = action[3]
			prompt.GamepadKeyCode = action[4]
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			prompt.UIOffset = Vector2.new(0, (index - 1) * 72)
			prompt.Parent = torso
		end
	end
	umbrella(
		npcs,
		Vector3.new(40, deck, half - 3.2),
		{ Color3.fromRGB(220, 50, 40), Color3.fromRGB(245, 245, 240) }
	)

	-- Hồ trưởng lão đứng trước cổng Biển Khơi, cầm micro
	Characters.build(npcs, {
		Name = "HoTruongLao",
		DisplayName = "Hồ Trưởng Lão",

		NameKey = "World.NameHo",

		CardKey = "World.CardHo",
		Card = "Quản lý giải đấu",
		Look = Characters.LOOKS.Ho,
		Pose = "Announce",
		CFrame = CFrame.lookAt(Vector3.new(124, deck, -4.6), Vector3.new(110, deck, -2)),
	})

	-- Long thiếu gia + hai đàn em ở sàn câu cuối cầu (Vực Thẳm)
	local endX = Harbor.PierEnd - 2.5
	Characters.build(npcs, {
		Name = "LongThieuGia",
		DisplayName = "Long Thiếu Gia",

		NameKey = "World.NameLong",

		CardKey = "World.CardLong",
		Card = "Kỷ lục: 18.000 cân",
		CardColor = Color3.fromRGB(255, 200, 60),
		Look = Characters.LOOKS.Long,
		Pose = "StandFish",
		CFrame = CFrame.lookAt(Vector3.new(endX, deck, 6), Vector3.new(endX + 10, deck, 6)),
		LineTo = Vector3.new(endX + 18, Harbor.WaterY, 8),
	})
	Characters.build(npcs, {
		Name = "Lackey",
		DisplayName = "Đàn em",

		NameKey = "World.NameLackey",
		Look = Characters.LOOKS.Lackey,
		Pose = "ArmsCrossed",
		CFrame = CFrame.lookAt(Vector3.new(endX - 5, deck, 9.5), Vector3.new(endX + 5, deck, 9.5)),
	})
	Characters.build(npcs, {
		Name = "Lackey2",
		DisplayName = "Đàn em",

		NameKey = "World.NameLackey",
		Look = Characters.LOOKS.Lackey2,
		Pose = "Stand",
		CFrame = CFrame.lookAt(Vector3.new(endX - 5, deck, 2.5), Vector3.new(endX + 5, deck, 2.5)),
	})
	umbrella(
		npcs,
		Vector3.new(endX - 9, deck, 6),
		{ Color3.fromRGB(240, 190, 50), Color3.fromRGB(200, 30, 30) }
	)

	-- Quần chúng cần thủ: kín hai mép cầu tàu và mép ngoài các sàn rộng (như cảnh cầu tàu trong phim)
	local extras = { "Npc1", "Npc2", "Npc3", "Npc4", "Npc5", "Npc6" }
	local umbrellaColors = {
		Color3.fromRGB(40, 110, 200),
		Color3.fromRGB(230, 70, 60),
		Color3.fromRGB(250, 200, 50),
		Color3.fromRGB(60, 170, 110),
		Color3.fromRGB(240, 120, 170),
	}
	local reserved = { { 8, 16 }, { 34, 47 }, { 119, 135 }, { 245, 255 } }
	local function free(x)
		for _, range in reserved do
			if x > range[1] and x < range[2] then
				return false
			end
		end
		for _, platform in Harbor.Platforms do
			if math.abs(x - platform.X) < platform.HalfX + 1 then
				return false
			end
		end
		return true
	end
	local spots = {}
	for x = 18, 326, 8.5 do
		if free(x) and rng:NextNumber() < 0.7 then
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			table.insert(spots, { CFrame = facingOut(x, side), X = x, Side = side, Edge = half })
		end
	end
	for _, platform in Harbor.Platforms do
		for x = platform.X - platform.HalfX + 3, platform.X + platform.HalfX - 3, 6.5 do
			for _, side in { -1, 1 } do
				local nearLong = platform.Name == "AbyssDeck" and side > 0 and x > Harbor.PierEnd - 16
				if not nearLong and rng:NextNumber() < 0.55 then
					local position = Vector3.new(x, deck, side * (platform.HalfZ - 1.6))
					table.insert(spots, {
						CFrame = CFrame.lookAt(position, position + Vector3.new(0, 0, side)),
						X = x,
						Side = side,
						Edge = platform.HalfZ,
					})
				end
			end
		end
	end
	for index, spot in spots do
		local lookName = extras[rng:NextInteger(1, #extras)]
		local look = Characters.variant(Characters.LOOKS[lookName], rng)
		local sits = lookName ~= "Npc5" or rng:NextNumber() < 0.5
		Characters.build(npcs, {
			Name = "Angler_" .. index,
			DisplayName = "",
			ShowName = false,
			Look = look,
			Pose = if sits then "SitFish" else "StandFish",
			StoolColor = Kit.pick({ C.StoolRed, C.StoolRed, C.StoolRed, C.StoolBlue }),
			CFrame = spot.CFrame,
			LineTo = Vector3.new(
				spot.X + rng:NextNumber() * 3 - 1.5,
				Harbor.WaterY,
				spot.Side * (spot.Edge + 9 + rng:NextNumber() * 8)
			),
		})
		-- Xô mồi / thùng đá bên cạnh, ô che cho một số người
		local beside = Vector3.new(spot.X + 1.9, deck, spot.Side * (spot.Edge - 2.2))
		if rng:NextNumber() < 0.5 then
			bucket(
				npcs,
				beside,
				Kit.pick({ C.StoolBlue, Color3.fromRGB(240, 200, 40), Color3.fromRGB(60, 160, 90) })
			)
		elseif rng:NextNumber() < 0.5 then
			cooler(npcs, beside, rng:NextNumber() * 2)
		end
		if index % 3 ~= 0 then
			umbrella(npcs, Vector3.new(spot.X - 2, deck, spot.Side * (spot.Edge - 3.2)), {
				Kit.pick(umbrellaColors),
				Color3.fromRGB(245, 245, 240),
			})
		end
	end
	return npcs
end

function Harbor.build(map, tags)
	local harbor = Kit.folder("Harbor", map)
	buildPier(harbor)

	-- Vùng câu
	local zones = Kit.folder("FishingZones", map)
	buildZone(zones, tags, "Harbor", 10, 130)
	buildZone(zones, tags, "OpenSea", 130, 250)
	buildZone(zones, tags, "Abyss", 250, 530)

	-- Cổng vùng (ghi cấp yêu cầu)
	local gates = Kit.folder("ZoneGates", map)
	local function gateText(zoneId)
		local zone = ZoneData[zoneId]
		return {
			Text = string.format("%s\nCẤP %d+", Kit.upper(zone.Name), zone.RequiredLevel),
			Key = "World.Gate" .. zoneId,
			Args = { zone.RequiredLevel },
		}
	end
	Harbor.buildGate(
		gates,
		12,
		0,
		17,
		gateText("Harbor"),
		Harbor.ZoneColors.Harbor,
		Color3.fromRGB(60, 120, 90),
		nil
	)
	Harbor.buildGate(
		gates,
		130,
		0,
		17,
		gateText("OpenSea"),
		Harbor.ZoneColors.OpenSea,
		Color3.fromRGB(50, 80, 140),
		Color3.fromRGB(120, 190, 255)
	)
	Harbor.buildGate(
		gates,
		250,
		0,
		17,
		gateText("Abyss"),
		Harbor.ZoneColors.Abyss,
		Color3.fromRGB(60, 40, 80),
		Color3.fromRGB(200, 120, 255)
	)

	-- Phao ranh giới vùng (dãy phao đỏ trắng, đèn màu vùng)
	local buoys = Kit.folder("Buoys", harbor)
	for _, line in { { 130, Harbor.ZoneColors.OpenSea }, { 250, Harbor.ZoneColors.Abyss } } do
		for z = -200, 200, 25 do
			if math.abs(z) > 24 then
				local light = buoy(buoys, Vector3.new(line[1], Harbor.WaterY, z), line[2])
				if z % 100 == 0 then
					Kit.nightLight(light, Kit.pointLight(light, line[2], 10, 1), line[2])
				end
			end
		end
	end

	-- Thuyền
	local boats = Kit.folder("Boats", harbor)
	for _, spot in
		{
			Vector3.new(4, -1.2, -22),
			Vector3.new(-2, -0.6, 30),
			Vector3.new(16, -1.3, 45),
			Vector3.new(8, -1.3, -48),
		}
	do
		basketBoat(boats, spot)
	end
	trawler(
		boats,
		CFrame.new(351, -0.6, -32) * CFrame.Angles(0, rad(90), 0),
		Color3.fromRGB(47, 95, 154),
		"CÂU CÁ VẠN CÂN"
	)
	trawler(
		boats,
		CFrame.new(100, -0.6, -58) * CFrame.Angles(0, rad(20), 0),
		Color3.fromRGB(40, 140, 110),
		"LÀNG CHÀI"
	)
	trawler(
		boats,
		CFrame.new(232, -0.6, 72) * CFrame.Angles(0, rad(100), 0),
		Color3.fromRGB(180, 60, 40),
		"TÀU CÁ 07"
	)

	-- Điểm dịch chuyển tới chỗ câu của từng vùng (mép ngoài sàn câu rộng, quay ra biển)
	local points = Kit.folder("TeleportPoints", harbor)
	for _, entry in { { "Harbor", 75 }, { "OpenSea", 195 }, { "Abyss", 345 } } do
		local platform = nil
		for _, p in Harbor.Platforms do
			if math.abs(p.X - entry[2]) < p.HalfX then
				platform = p
			end
		end
		local z = (platform and platform.HalfZ or Harbor.PierHalfWidth) - 3
		Kit.teleportPoint(
			points,
			"Fishing_" .. entry[1],
			Vector3.new(entry[2], Harbor.DeckTop, z),
			Vector3.new(entry[2], 0, z + 10)
		)
	end
	lighthouse(harbor, Vector3.new(300, -1, -150))
	shipwreck(harbor, Vector3.new(430, -3, 110))
	seaRocks()
	populate(harbor)
	return harbor
end

return Harbor
