-- Characters (HÌNH ẢNH — phiên đồ họa): NPC người khối theo phong cách phim "Câu Cá Vạn Cân".
--   * Đầu khối vuông to, tóc khối (dựng, vuốt, búi, dài...), mặt kiểu meme vẽ nét mực (SurfaceGui),
--     áo quần theo vai (áo phông có sao, áo ba lỗ, áo lụa đỏ viền vàng, đạo bào, áo bà ba tím hoa...).
--   * Tay, chân chia 2 đốt để tạo dáng ngồi ghế nhựa, cầm cần, khoanh tay...
--   * Mọi Part neo cứng (NPC đứng yên); có Humanoid để hiện tên (DisplayName).
--
-- Characters.build(parent, spec) -> model
--   spec = { Name, DisplayName, Card = "dòng phụ", CFrame (chân, nhìn theo LookVector), Look = LOOKS.x hoặc bảng,
--            Pose = "Stand" | "Sit" | "SitFish" | "StandFish" | "ArmsCrossed" | "Wave" | "HoldFront" | "Stoop",
--            StoolHeight, Tag, ShowName }
-- Characters.LOOKS: các tạo hình dựng sẵn (dàn nhân vật phim + quần chúng)

local CollectionService = game:GetService("CollectionService")

local Kit = require(script.Parent.Kit)

local Characters = {}

local INK = Color3.fromRGB(28, 22, 22)
local HEAD = Vector3.new(1.9, 1.7, 1.7)
local rad = math.rad

local function hex(value)
	return Color3.fromHex(value)
end

-- ===== Tạo hình (theo bảng nhân vật trong phim; dùng chung kiểu tóc / màu da) =====
local LOOKS = {}
Characters.LOOKS = LOOKS

-- Bin: cần thủ "phế vật", áo phông đỏ ngôi sao vàng, quần đùi xanh, tóc nâu dựng
LOOKS.Bin = {
	Skin = hex("#f2c9a0"),
	Hair = { Style = "Spiky", Color = hex("#6b4226") },
	Shirt = { Style = "Tee", Color = hex("#c8473e"), Emblem = "★", EmblemColor = hex("#ffd84a") },
	Pants = { Style = "Shorts", Color = hex("#2c5aa8") },
	Shoes = { Style = "Sandal", Color = hex("#3a3a3a") },
	Face = { Brow = "Flat", Eyes = "Half", Mouth = "Flat" },
	Props = { "RodBamboo" },
}
-- Bố Bin: áo ba lỗ lấm lem, râu lởm chởm, tóc muối tiêu, bát mì tôm không rời tay
LOOKS.BoBin = {
	Skin = hex("#e3ac80"),
	Hair = { Style = "Short", Color = hex("#6e6a66") },
	Shirt = { Style = "Tank", Color = hex("#e8e4da"), Smudges = true },
	Pants = { Style = "Shorts", Color = hex("#3b3f46") },
	Shoes = { Style = "Sandal", Color = hex("#5a4a3a") },
	Face = { Brow = "Lazy", Eyes = "Half", Mouth = "Flat", Stubble = true, Wrinkles = true },
	Props = { "NoodleBowl" },
}
-- Ông Tám Mỏ Hỗn: ông già áo ba lỗ số 8, ria mép, miệng lúc nào cũng mở để chửi người câu cá
LOOKS.OngTam = {
	Skin = hex("#d99a6c"),
	Hair = { Style = "Short", Color = hex("#a9a49e") },
	Shirt = { Style = "Tank", Color = hex("#5f86b8"), Emblem = "8", EmblemColor = hex("#ffffff") },
	Pants = { Style = "Shorts", Color = hex("#6b4a2e") },
	Shoes = { Style = "Sandal", Color = hex("#2a2a2a") },
	Face = {
		Brow = "Angry",
		BrowColor = hex("#e2e2e6"),
		Eyes = "Normal",
		Mouth = "Open",
		Mustache = true,
		Wrinkles = true,
	},
	Props = {},
}
-- Long thiếu gia: tóc vàng vuốt keo, áo lụa đỏ viền vàng, kính râm, dây chuyền vàng, cần mạ vàng
LOOKS.Long = {
	Skin = hex("#f3d2b0"),
	Hair = { Style = "Swoop", Color = hex("#d8b24a") },
	Shirt = { Style = "Silk", Color = hex("#b81f24"), Accent = hex("#f0c040") },
	Pants = { Style = "Long", Color = hex("#1c1c22") },
	Shoes = { Style = "Shoe", Color = hex("#f2f2f2") },
	Face = { Brow = "OneUp", Eyes = "Normal", Mouth = "Smirk", Shades = true },
	Props = { "RodGold", "Chain" },
}
LOOKS.Lackey = {
	Skin = hex("#d9a066"),
	Hair = { Style = "Buzz", Color = hex("#141216") },
	Shirt = { Style = "Tee", Color = hex("#1b1b20") },
	Pants = { Style = "Long", Color = hex("#202028") },
	Shoes = { Style = "Shoe", Color = hex("#101012") },
	Face = { Brow = "Angry", Eyes = "Normal", Mouth = "Flat", Shades = true },
	Props = {},
}
LOOKS.Lackey2 = {
	Skin = hex("#c68642"),
	Hair = { Style = "Buzz", Color = hex("#0e0e10") },
	Shirt = { Style = "Tee", Color = hex("#1b1b20") },
	Pants = { Style = "Long", Color = hex("#202028") },
	Shoes = { Style = "Shoe", Color = hex("#101012") },
	Face = { Brow = "Angry", Eyes = "Normal", Mouth = "Frown", Shades = true },
	Props = { "Cashbox" },
}
-- Hồ trưởng lão: tóc bạc dài búi củ hành, râu trắng xồm, đạo bào, cầm micro
LOOKS.Ho = {
	Skin = hex("#e6b892"),
	Hair = { Style = "Elder", Color = hex("#ececf0") },
	Shirt = { Style = "Robe", Color = hex("#d9d9df"), Accent = hex("#7a5a9a") },
	Pants = { Style = "Robe", Color = hex("#d9d9df") },
	Shoes = { Style = "Shoe", Color = hex("#2a2a30") },
	Face = { Brow = "Raised", BrowColor = hex("#dcdce0"), Eyes = "Small", Mouth = "Hidden", Beard = true },
	Props = { "Beard", "Mic" },
}
-- Tiểu Mỹ: tóc dài nâu, áo trắng hàng hiệu, túi xách, điện thoại (người lớn; tạo dáng đứng bình thường)
LOOKS.TieuMy = {
	Skin = hex("#f6d6b8"),
	Hair = { Style = "Long", Color = hex("#3a2418") },
	Shirt = { Style = "Tee", Color = hex("#f4f1ec"), Emblem = "✦", EmblemColor = hex("#c9a24a") },
	Pants = { Style = "Long", Color = hex("#d9c3a8") },
	Shoes = { Style = "Shoe", Color = hex("#c8a070") },
	Face = { Brow = "Flat", Eyes = "Lashes", Mouth = "Pout", Blush = true },
	Props = { "Phone", "Handbag" },
}
-- Tuấn Review: KOL câu cá, tóc vàng tro vuốt, áo phông đen sao hồng, gậy gimbal + đèn vòng
LOOKS.Tuan = {
	Skin = hex("#f0c49c"),
	Hair = { Style = "Swoop", Color = hex("#cdb894") },
	Shirt = { Style = "Tee", Color = hex("#1d1d22"), Emblem = "★", EmblemColor = hex("#ff7aa8") },
	Pants = { Style = "Long", Color = hex("#3d4e6e") },
	Shoes = { Style = "Shoe", Color = hex("#f2f2f2") },
	Face = { Brow = "Raised", Eyes = "Wide", Mouth = "Grin" },
	Props = { "Gimbal" },
}
-- Anh Phát: chủ hồ câu dịch vụ, áo ba lỗ trắng, quần đùi xanh than, ria mép, loa cầm tay, túi đeo hông
LOOKS.Phat = {
	Skin = hex("#c08452"),
	Hair = { Style = "Short", Color = hex("#16130f") },
	Shirt = { Style = "Tank", Color = hex("#f4f4f0") },
	Pants = { Style = "Shorts", Color = hex("#1f2c4a") },
	Shoes = { Style = "Sandal", Color = hex("#2f6fd0") },
	Face = { Brow = "Thick", Eyes = "Normal", Mouth = "Open", Mustache = true },
	Props = { "Megaphone", "Waistbag" },
}
-- Ông Tư (chủ tiệm): dáng ông nội — mũ cối, tóc bạc cắt ngắn, áo kaki, quần kaki, dép cao su
LOOKS.OngTu = {
	Skin = hex("#d6a072"),
	Hair = { Style = "Buzz", Color = hex("#ececf0") },
	Shirt = { Style = "Khaki", Color = hex("#8f8a5a") },
	Pants = { Style = "Long", Color = hex("#7d7850") },
	Shoes = { Style = "Sandal", Color = hex("#2a2a2a") },
	Face = { Brow = "Raised", BrowColor = hex("#dcdce0"), Eyes = "Small", Mouth = "Smile", Wrinkles = true },
	Props = { "MuCoi" },
}
-- Bà Năm (giao nhiệm vụ): dáng bà nội — búi tóc bạc, áo bà ba tím nhạt hoa nhỏ, quần đen, chổi
LOOKS.BaNam = {
	Skin = hex("#e2b48c"),
	Hair = { Style = "Bun", Color = hex("#9c9ca2") },
	Shirt = { Style = "BaBa", Color = hex("#c9b4dc"), Accent = hex("#b07ab8") },
	Pants = { Style = "Long", Color = hex("#1e1e22") },
	Shoes = { Style = "Sandal", Color = hex("#6a3a2a") },
	Face = { Brow = "Worried", BrowColor = hex("#8a8a90"), Eyes = "Small", Mouth = "Smile", Wrinkles = true },
	Props = { "Broom" },
}
-- Huấn luyện viên ở 3 nơi tập
LOOKS.CoachGym = {
	Skin = hex("#c68642"),
	Hair = { Style = "Buzz", Color = hex("#141216") },
	Shirt = { Style = "Tank", Color = hex("#d83a32") },
	Pants = { Style = "Shorts", Color = hex("#1c1c22") },
	Shoes = { Style = "Shoe", Color = hex("#f2f2f2") },
	Face = { Brow = "Thick", Eyes = "Normal", Mouth = "Grin" },
	Props = { "Cap", "Chain" },
}
LOOKS.CoachDojo = {
	Skin = hex("#e0ac7e"),
	Hair = { Style = "Short", Color = hex("#3a3a40") },
	Shirt = { Style = "Robe", Color = hex("#f4f2ec"), Accent = hex("#151515") },
	Pants = { Style = "Robe", Color = hex("#f4f2ec") },
	Shoes = { Style = "Sandal", Color = hex("#2a2a2a") },
	Face = { Brow = "Angry", Eyes = "Small", Mouth = "Flat", Mustache = true },
	Props = {},
}
LOOKS.CoachMeditation = {
	Skin = hex("#e8b98f"),
	Hair = { Style = "None", Color = hex("#e8b98f") },
	Shirt = { Style = "Robe", Color = hex("#e8892a"), Accent = hex("#b5531c") },
	Pants = { Style = "Robe", Color = hex("#e8892a") },
	Shoes = { Style = "Sandal", Color = hex("#5a3a2a") },
	Face = { Brow = "Raised", Eyes = "Closed", Mouth = "Smile" },
	Props = {},
}

-- Quần chúng: cần thủ trên ghế nhựa (nón lá, mũ tai bèo...)
LOOKS.Npc1 = {
	Skin = hex("#c68642"),
	Hair = { Style = "Buzz", Color = hex("#1a1a1a") },
	Shirt = { Style = "Tee", Color = hex("#4f7d5c") },
	Pants = { Style = "Shorts", Color = hex("#4a4038") },
	Shoes = { Style = "Sandal", Color = hex("#2a2a2a") },
	Face = { Brow = "Flat", Eyes = "Half", Mouth = "Flat" },
	Props = { "RodCheap", "NonLa" },
}
LOOKS.Npc2 = {
	Skin = hex("#f1c27d"),
	Hair = { Style = "Short", Color = hex("#3a2a1a") },
	Shirt = { Style = "Tee", Color = hex("#3a78b8") },
	Pants = { Style = "Shorts", Color = hex("#2a2a30") },
	Shoes = { Style = "Sandal", Color = hex("#c03030") },
	Face = { Brow = "Raised", Eyes = "Normal", Mouth = "Smile" },
	Props = { "RodCheap", "BucketHat" },
}
LOOKS.Npc3 = {
	Skin = hex("#e0ac7e"),
	Hair = { Style = "Spiky", Color = hex("#2b1a10") },
	Shirt = { Style = "Tank", Color = hex("#e2b04a") },
	Pants = { Style = "Shorts", Color = hex("#5a5a62") },
	Shoes = { Style = "Sandal", Color = hex("#2a2a2a") },
	Face = { Brow = "Angry", Eyes = "Normal", Mouth = "Grin" },
	Props = { "RodCheap", "Cap" },
}
LOOKS.Npc4 = {
	Skin = hex("#8d5524"),
	Hair = { Style = "Short", Color = hex("#0e0e10") },
	Shirt = { Style = "Tee", Color = hex("#e8e8e0"), Emblem = "⚓", EmblemColor = hex("#2a4a7a") },
	Pants = { Style = "Long", Color = hex("#3a4a5a") },
	Shoes = { Style = "Sandal", Color = hex("#2a2a2a") },
	Face = { Brow = "Thick", Eyes = "Half", Mouth = "Flat", Stubble = true },
	Props = { "RodCheap" },
}
LOOKS.Npc5 = {
	Skin = hex("#ffdbac"),
	Hair = { Style = "Bun", Color = hex("#3a2418") },
	Shirt = { Style = "BaBa", Color = hex("#8fc6a0"), Accent = hex("#f0f0d0") },
	Pants = { Style = "Long", Color = hex("#2a2a2e") },
	Shoes = { Style = "Sandal", Color = hex("#a04040") },
	Face = { Brow = "Flat", Eyes = "Small", Mouth = "Smile", Blush = true },
	Props = { "NonLa" },
}
LOOKS.Npc6 = {
	Skin = hex("#e8b98f"),
	Hair = { Style = "Bald", Color = hex("#c9c9cf") },
	Shirt = { Style = "Tank", Color = hex("#d0d6dc") },
	Pants = { Style = "Shorts", Color = hex("#6a4a2a") },
	Shoes = { Style = "Sandal", Color = hex("#2a2a2a") },
	Face = { Brow = "Lazy", BrowColor = hex("#c9c9cf"), Eyes = "Half", Mouth = "O", Wrinkles = true },
	Props = { "RodCheap" },
}

-- Biến thể ngẫu nhiên của một tạo hình (đổi màu áo, quần, dép) để đám đông không giống hệt nhau
local SHIRTS = {
	Color3.fromRGB(200, 60, 55),
	Color3.fromRGB(60, 110, 190),
	Color3.fromRGB(240, 240, 232),
	Color3.fromRGB(80, 150, 95),
	Color3.fromRGB(235, 185, 60),
	Color3.fromRGB(40, 40, 46),
	Color3.fromRGB(150, 90, 170),
	Color3.fromRGB(230, 130, 70),
	Color3.fromRGB(120, 170, 200),
}
local PANTS = {
	Color3.fromRGB(40, 70, 140),
	Color3.fromRGB(50, 50, 56),
	Color3.fromRGB(110, 90, 65),
	Color3.fromRGB(70, 80, 70),
	Color3.fromRGB(30, 40, 70),
}
local SKINS = { "#f2c9a0", "#e0ac7e", "#c68642", "#d9a066", "#f1c27d", "#8d5524", "#ffdbac" }

function Characters.variant(look, rng)
	local copy = table.clone(look)
	copy.Shirt = table.clone(look.Shirt)
	copy.Pants = table.clone(look.Pants)
	copy.Shirt.Color = SHIRTS[rng:NextInteger(1, #SHIRTS)]
	copy.Pants.Color = PANTS[rng:NextInteger(1, #PANTS)]
	copy.Skin = Color3.fromHex(SKINS[rng:NextInteger(1, #SKINS)])
	if copy.Shirt.Emblem and rng:NextNumber() < 0.5 then
		copy.Shirt.Emblem = nil
	end
	return copy
end

-- ===== Mặt kiểu meme (nét mực đậm) =====
local function gui(class, parent, props)
	local instance = Instance.new(class)
	if instance:IsA("GuiObject") then
		instance.BorderSizePixel = 0
	end
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function corner(parent, scale)
	gui("UICorner", parent, { CornerRadius = UDim.new(scale or 0.5, 0) })
end

local function stroke(parent, thickness, color)
	gui(
		"UIStroke",
		parent,
		{ Thickness = thickness, Color = color or INK, LineJoinMode = Enum.LineJoinMode.Round }
	)
end

-- Thanh mực (lông mày, miệng, nếp nhăn)
local function bar(parent, x, y, w, h, rotation, color, transparency)
	local frame = gui("Frame", parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
		Rotation = rotation or 0,
		BackgroundColor3 = color or INK,
		BackgroundTransparency = transparency or 0,
	})
	corner(frame, 0.5)
	return frame
end

-- Nét cong (nửa elip có viền): "Bottom" = cười, "Top" = mếu / mí mắt
local function arc(parent, x, y, w, h, half, thickness, color)
	local clip = gui("Frame", parent, {
		AnchorPoint = Vector2.new(0.5, if half == "Bottom" then 0 else 1),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h / 2),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	})
	local ring = gui("Frame", clip, {
		Position = UDim2.fromScale(0, if half == "Bottom" then -1 else 0),
		Size = UDim2.fromScale(1, 2),
		BackgroundTransparency = 1,
	})
	corner(ring, 0.5)
	stroke(ring, thickness or 4, color)
	return clip
end

local function eye(face, x, style, skin, lookX)
	local y = 0.44
	if style == "Closed" then
		arc(face, x, y - 0.02, 0.18, 0.08, "Bottom", 4)
		return
	end
	local w, h = 0.2, 0.13
	if style == "Wide" then
		w, h = 0.22, 0.17
	elseif style == "Small" then
		w, h = 0.15, 0.09
	end
	local white = gui("Frame", face, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
		BackgroundColor3 = Color3.fromRGB(248, 246, 240),
	})
	corner(white, 0.5)
	stroke(white, 2.5)
	local pupil = gui("Frame", white, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5 + (lookX or 0), 0.55),
		Size = UDim2.fromScale(if style == "Wide" then 0.28 else 0.36, if style == "Wide" then 0.4 else 0.62),
		BackgroundColor3 = INK,
	})
	corner(pupil, 0.5)
	gui("Frame", pupil, {
		Position = UDim2.fromScale(0.55, 0.15),
		Size = UDim2.fromScale(0.3, 0.3),
		BackgroundColor3 = Color3.new(1, 1, 1),
	})
	-- Mí trên đậm (đặc trưng mặt meme)
	bar(face, x, y - h / 2 + 0.005, w * 1.08, 0.03, 0)
	if style == "Half" then
		-- Mắt lờ đờ: mí da che nửa trên
		gui("Frame", white, {
			Size = UDim2.fromScale(1.1, 0.48),
			Position = UDim2.fromScale(-0.05, -0.02),
			BackgroundColor3 = skin,
			ZIndex = 2,
		})
		bar(face, x, y - 0.005, w * 1.05, 0.028, 0).ZIndex = 3
	elseif style == "Lashes" then
		for i = -1, 1 do
			bar(face, x + (x > 0.5 and 1 or -1) * (w / 2 + 0.01), y - h / 2 + i * 0.02, 0.05, 0.015, i * 25)
		end
	end
end

local function brow(face, x, side, style, color)
	-- side: -1 = mép trái khung hình (mày phải của nhân vật), 1 = mép phải
	local y, rotation, w, h = 0.27, 0, 0.24, 0.06
	if style == "Angry" then
		rotation, y = 14 * -side, 0.3
	elseif style == "Worried" then
		rotation = -12 * -side
	elseif style == "Raised" then
		y = 0.22
	elseif style == "Thick" then
		h, w = 0.085, 0.26
	elseif style == "Lazy" then
		rotation, y = 6 * side, 0.3
	elseif style == "OneUp" then
		if side > 0 then
			y, rotation = 0.2, -8
		else
			rotation = 4
		end
	end
	local b = bar(face, x, y, w, h, rotation, color)
	if style == "Raised" or style == "OneUp" and side > 0 then
		b.Size = UDim2.fromScale(w, h * 0.9)
	end
end

local function mouth(face, style)
	local x, y = 0.5, 0.74
	if style == "Hidden" then
		return
	elseif style == "Flat" then
		bar(face, x, y, 0.26, 0.032, 0)
	elseif style == "Smirk" then
		bar(face, x + 0.02, y, 0.26, 0.03, -7)
		bar(face, x + 0.15, y - 0.03, 0.06, 0.028, -40)
	elseif style == "Smile" then
		arc(face, x, y - 0.06, 0.3, 0.12, "Bottom", 4)
	elseif style == "Frown" then
		arc(face, x, y + 0.04, 0.24, 0.1, "Top", 4)
	elseif style == "O" then
		local o = gui("Frame", face, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(0.1, 0.1),
			BackgroundColor3 = Color3.fromRGB(90, 30, 30),
		})
		corner(o, 0.5)
		stroke(o, 3)
	elseif style == "Pout" then
		local lips = gui("Frame", face, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(0.13, 0.06),
			BackgroundColor3 = Color3.fromRGB(225, 110, 130),
		})
		corner(lips, 0.5)
		stroke(lips, 2, Color3.fromRGB(150, 50, 70))
	else -- Grin / Open: miệng há thấy răng
		local open = style == "Open"
		local m = gui("Frame", face, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(if open then 0.24 else 0.34, if open then 0.17 else 0.1),
			BackgroundColor3 = if open then Color3.fromRGB(110, 30, 35) else Color3.fromRGB(250, 250, 245),
			ClipsDescendants = true,
		})
		corner(m, 0.4)
		stroke(m, 3)
		if open then
			gui(
				"Frame",
				m,
				{ Size = UDim2.fromScale(1, 0.3), BackgroundColor3 = Color3.fromRGB(250, 250, 245) }
			)
			gui("Frame", m, {
				Position = UDim2.fromScale(0.2, 0.65),
				Size = UDim2.fromScale(0.6, 0.4),
				BackgroundColor3 = Color3.fromRGB(220, 90, 100),
			})
		else
			gui("Frame", m, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0, 0.5),
				Size = UDim2.new(1, 0, 0, 2),
				BackgroundColor3 = INK,
			})
		end
	end
end

local function drawFace(head, look)
	local face = look.Face or {}
	local surface = gui("SurfaceGui", head, {
		Name = "MemeFace",
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
		CanvasSize = Vector2.new(190, 170),
		LightInfluence = 0.85,
	})
	local canvas = gui("Frame", surface, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	local browColor = face.BrowColor or look.Hair.Color:Lerp(INK, 0.6)
	if face.Stubble then
		local shade = gui("Frame", canvas, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.6),
			Size = UDim2.fromScale(0.78, 0.4),
			BackgroundColor3 = Color3.fromRGB(70, 60, 55),
			BackgroundTransparency = 0.72,
		})
		corner(shade, 0.35)
		for i = 1, 14 do
			local px = 0.16 + ((i * 37) % 68) / 100
			local py = 0.68 + ((i * 23) % 26) / 100
			bar(canvas, px, py, 0.018, 0.022, 0, INK, 0.35)
		end
	end
	if face.Wrinkles then
		arc(canvas, 0.5, 0.08, 0.36, 0.06, "Bottom", 2, Color3.fromRGB(120, 80, 60))
		arc(canvas, 0.5, 0.13, 0.26, 0.05, "Bottom", 2, Color3.fromRGB(120, 80, 60))
		bar(canvas, 0.2, 0.62, 0.02, 0.14, 12, Color3.fromRGB(150, 100, 80), 0.3)
		bar(canvas, 0.8, 0.62, 0.02, 0.14, -12, Color3.fromRGB(150, 100, 80), 0.3)
	end
	if face.Shades then
		for _, x in { 0.3, 0.7 } do
			local lens = gui("Frame", canvas, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(x, 0.44),
				Size = UDim2.fromScale(0.3, 0.17),
				BackgroundColor3 = Color3.fromRGB(18, 18, 24),
			})
			corner(lens, 0.3)
			stroke(lens, 3, Color3.fromRGB(200, 170, 60))
			bar(lens, 0.3, 0.3, 0.3, 0.12, -20, Color3.new(1, 1, 1), 0.3)
		end
		bar(canvas, 0.5, 0.42, 0.14, 0.03, 0, Color3.fromRGB(200, 170, 60))
	else
		eye(canvas, 0.3, face.Eyes or "Normal", look.Skin, 0.08)
		eye(canvas, 0.7, face.Eyes or "Normal", look.Skin, 0.08)
	end
	brow(canvas, 0.3, -1, face.Brow or "Flat", browColor)
	brow(canvas, 0.7, 1, face.Brow or "Flat", browColor)
	-- Mũi: nét gãy nhẹ + bóng
	bar(canvas, 0.53, 0.56, 0.025, 0.12, 8, Color3.fromRGB(110, 70, 55), 0.25)
	bar(canvas, 0.5, 0.62, 0.08, 0.022, 0, Color3.fromRGB(110, 70, 55), 0.25)
	if face.Mustache then
		bar(canvas, 0.41, 0.67, 0.18, 0.055, 10, INK)
		bar(canvas, 0.59, 0.67, 0.18, 0.055, -10, INK)
	end
	if face.Blush then
		for _, x in { 0.2, 0.8 } do
			for i = -1, 1 do
				bar(canvas, x + i * 0.045, 0.6, 0.02, 0.07, 30, Color3.fromRGB(235, 100, 120), 0.2)
			end
		end
	end
	mouth(canvas, face.Mouth or "Flat")
end

-- ===== Thân người khối & tạo dáng =====
-- Góc khớp (độ): Pitch dương = đưa ra trước. Elbow/Knee: gập đốt dưới.
local POSES = {
	Stand = {},
	Stoop = { Lean = 10, Head = -6 },
	ArmsCrossed = { RArm = { 70, 0, 80, 35 }, LArm = { 70, 0, 80, -35 } },
	Wave = { RArm = { 160, 20, 30, 0 }, LArm = { 0, -6 } },
	HoldFront = { RArm = { 30, 0, 60, 0 }, LArm = { 30, 0, 60, 0 } },
	StandFish = { RArm = { 45, 0, 35, 0 }, LArm = { 40, 0, 50, -25 }, Lean = 4 },
	Sit = { Sit = true, RArm = { 20, 0, 40, 0 }, LArm = { 20, 0, 40, 0 } },
	SitFish = { Sit = true, RArm = { 45, 0, 30, 0 }, LArm = { 35, 0, 55, -28 }, Lean = 6 },
	SitEat = { Sit = true, RArm = { 35, 0, 80, 20 }, LArm = { 30, 0, 70, -20 }, Lean = 8, Head = 10 },
	Shout = { RArm = { 80, 0, 100, 25 }, LArm = { 10, -10 }, Lean = -4, Head = -5 },
	Announce = { LArm = { 60, 0, 100, -25 }, RArm = { 25, 15, 25, 0 }, Head = -4 },
	Selfie = { RArm = { 120, 10, 10, 0 }, LArm = { 15, -20, 30, 0 }, Head = -8 },
	Pray = { RArm = { 55, 0, 75, 32 }, LArm = { 55, 0, 75, -32 } },
	SitPray = { Sit = true, RArm = { 55, 0, 75, 32 }, LArm = { 55, 0, 75, -32 } },
}
Characters.POSES = POSES

local function limbParts(model, name, color1, color2, pivot, angles)
	local pitch, roll, bend, twist = angles[1] or 0, angles[2] or 0, angles[3] or 0, angles[4] or 0
	local upperCF = pivot * CFrame.Angles(rad(pitch), rad(twist), rad(roll))
	local upper = Kit.part({
		Name = name .. "Upper",
		Size = Vector3.new(1, 1.02, 1),
		CFrame = upperCF * CFrame.new(0, -0.5, 0),
		Color = color1,
		CanCollide = false,
		Parent = model,
	})
	local joint = upperCF * CFrame.new(0, -1, 0)
	local lowerCF = joint * CFrame.Angles(rad(bend), 0, 0)
	local lower = Kit.part({
		Name = name .. "Lower",
		Size = Vector3.new(1, 1, 1),
		CFrame = lowerCF * CFrame.new(0, -0.5, 0),
		Color = color2,
		CanCollide = false,
		Parent = model,
	})
	return upper, lower, lowerCF * CFrame.new(0, -1, 0)
end

-- Tóc khối gắn trên đầu
local function buildHair(model, headCF, hair)
	local style, color = hair.Style, hair.Color
	local top = HEAD.Y / 2
	local function block(name, size, offset, extra)
		return Kit.decor({
			Name = name,
			Size = size,
			CFrame = headCF * CFrame.new(offset) * (extra or CFrame.identity),
			Color = color,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end
	if style == "None" then
		return
	end
	if style == "Bald" then
		block("HairSide", Vector3.new(0.16, 0.5, 1.2), Vector3.new(-HEAD.X / 2 - 0.05, 0.1, 0.2))
		block("HairSide", Vector3.new(0.16, 0.5, 1.2), Vector3.new(HEAD.X / 2 + 0.05, 0.1, 0.2))
		block("HairBack", Vector3.new(HEAD.X + 0.1, 0.5, 0.16), Vector3.new(0, 0.05, HEAD.Z / 2 + 0.05))
		return
	end
	local thickness = if style == "Buzz" then 0.16 else 0.38
	block(
		"HairTop",
		Vector3.new(HEAD.X + 0.1, thickness, HEAD.Z + 0.1),
		Vector3.new(0, top + thickness / 2 - 0.04, 0)
	)
	local backLength = if style == "Long" or style == "Elder"
		then 2.6
		else if style == "Buzz" then 0.9 else 1.1
	block(
		"HairBack",
		Vector3.new(HEAD.X + 0.1, backLength, 0.3),
		Vector3.new(0, top - backLength / 2 + 0.1, HEAD.Z / 2 + 0.1)
	)
	if style ~= "Buzz" then
		for _, side in { -1, 1 } do
			local sideLength = if style == "Long" or style == "Elder" then 2.0 else 0.7
			block(
				"HairSide",
				Vector3.new(0.22, sideLength, if style == "Long" then 1.5 else 1.0),
				Vector3.new(side * (HEAD.X / 2 + 0.08), top - sideLength / 2, 0.25)
			)
		end
	end
	if style == "Spiky" then
		for i = 1, 7 do
			local x = -0.7 + (i - 1) * 0.23
			local z = if i % 2 == 0 then 0.25 else -0.3
			local height = 0.6 + (i % 3) * 0.18
			Kit.decor({
				Name = "Spike",
				ClassName = "WedgePart",
				Size = Vector3.new(0.4, height, 0.7),
				CFrame = headCF * CFrame.new(x, top + 0.3 + height / 2, z) * CFrame.Angles(
					rad(-15 + (i % 2) * 10),
					rad(if i % 2 == 0 then 180 else 0),
					rad((x * 12))
				),
				Color = color,
				Parent = model,
			})
		end
	elseif style == "Swoop" then
		-- Mái vuốt cao ra trước (Long, Tuấn)
		Kit.decor({
			Name = "Quiff",
			ClassName = "WedgePart",
			Size = Vector3.new(HEAD.X + 0.12, 0.75, 1.3),
			CFrame = headCF * CFrame.new(0, top + 0.5, -0.35) * CFrame.Angles(0, rad(180), 0),
			Color = color,
			Parent = model,
		})
		block("Fringe", Vector3.new(HEAD.X + 0.1, 0.3, 0.5), Vector3.new(0, top + 0.12, -HEAD.Z / 2 + 0.1))
		block(
			"SwoopSide",
			Vector3.new(HEAD.X + 0.14, 0.35, 0.9),
			Vector3.new(0, top + 0.3, 0.45),
			CFrame.Angles(rad(12), 0, 0)
		)
	elseif style == "Short" then
		block("Fringe", Vector3.new(HEAD.X + 0.1, 0.25, 0.35), Vector3.new(0, top - 0.05, -HEAD.Z / 2 + 0.05))
		-- Vài lọn tóc nhô lên cho tóc có khối
		for i, offset in
			{
				Vector3.new(-0.45, top + 0.42, -0.35),
				Vector3.new(0.3, top + 0.45, -0.1),
				Vector3.new(-0.1, top + 0.4, 0.4),
			}
		do
			block(
				"Tuft",
				Vector3.new(0.75 - i * 0.08, 0.25, 0.7),
				offset,
				CFrame.Angles(rad(-8 + i * 6), rad(i * 25), rad(4 - i * 3))
			)
		end
	elseif style == "Bun" then
		Kit.decor({
			Name = "Bun",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.95,
			CFrame = headCF * CFrame.new(0, top + 0.1, HEAD.Z / 2 + 0.45),
			Color = color,
			Parent = model,
		})
	elseif style == "Elder" or style == "Long" then
		block("Fringe", Vector3.new(HEAD.X + 0.1, 0.3, 0.4), Vector3.new(0, top - 0.02, -HEAD.Z / 2 + 0.1))
		if style == "Elder" then
			-- Búi tóc củ hành trên đỉnh
			Kit.pillar({
				Name = "Topknot",
				Size = Vector3.new(0.7, 0.4, 0.7),
				CFrame = headCF * CFrame.new(0, top + 0.55, 0.1),
				Color = color,
				Decor = true,
				Parent = model,
			})
			Kit.decor({
				Name = "TopknotBall",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 0.75,
				CFrame = headCF * CFrame.new(0, top + 0.95, 0.1),
				Color = color,
				Parent = model,
			})
		end
	end
end

local function steppedCone(model, cf, radius, height, steps, color, material)
	for i = 0, steps - 1 do
		local t = i / steps
		Kit.disc({
			Name = "Cone",
			Size = Vector3.new(radius * 2 * (1 - t) + 0.15, height / steps, radius * 2 * (1 - t) + 0.15),
			CFrame = cf * CFrame.new(0, height / steps * (i + 0.5), 0),
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end
end

-- Đạo cụ: cần câu, bát mì, micro, loa, nón lá...
local PROPS = {}

local function rodPart(model, hand, length, color, material, tilt)
	local base = hand * CFrame.Angles(rad(tilt or -40), 0, 0)
	local rod = Kit.decor({
		Name = "Rod",
		Size = Vector3.new(0.14, 0.14, length),
		CFrame = base * CFrame.new(0, 0, -length / 2 + 0.6),
		Color = color,
		Material = material,
		Parent = model,
	})
	return rod, base * CFrame.new(0, 0, -length + 0.6)
end

local function fishingLine(model, from, toPosition)
	Kit.beam(from, toPosition, 0.04, {
		Name = "Line",
		Color = Color3.fromRGB(235, 235, 235),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.3,
		Parent = model,
	})
end

function PROPS.RodBamboo(model, ctx)
	local rod, tip = rodPart(model, ctx.RightHand, 9, hex("#c9a45a"), Enum.Material.Wood, ctx.RodTilt)
	for i = 1, 4 do
		Kit.decor({
			Name = "Node",
			Size = Vector3.new(0.2, 0.2, 0.12),
			CFrame = rod.CFrame * CFrame.new(0, 0, -4.5 + i * 1.8),
			Color = hex("#8a6a30"),
			Parent = model,
		})
	end
	ctx.RodTip = tip
end

function PROPS.RodGold(model, ctx)
	local rod, tip = rodPart(model, ctx.RightHand, 8.5, Kit.Colors.Gold, Enum.Material.Foil, ctx.RodTilt)
	Kit.pointLight(rod, Color3.fromRGB(255, 210, 90), 6, 0.6)
	Kit.decor({
		Name = "Reel",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 0.6, 0.6),
		CFrame = rod.CFrame * CFrame.new(0, -0.3, 3.4),
		Color = hex("#fff0b0"),
		Material = Enum.Material.Foil,
		Parent = model,
	})
	ctx.RodTip = tip
end

function PROPS.RodCheap(model, ctx)
	local _, tip =
		rodPart(model, ctx.RightHand, 7.5, hex("#2a2a2e"), Enum.Material.SmoothPlastic, ctx.RodTilt)
	ctx.RodTip = tip
end

-- Hướng thân (bỏ vị trí) để đặt đạo cụ cầm tay cho dễ đoán
local function facing(ctx, position)
	return CFrame.new(position) * (ctx.Torso - ctx.Torso.Position)
end

function PROPS.NoodleBowl(model, ctx)
	local bowlCF = facing(ctx, ctx.LeftHand.Position + Vector3.new(0, 0.15, 0))
	local bowl = Kit.disc({
		Name = "Bowl",
		Size = Vector3.new(1.1, 0.5, 1.1),
		CFrame = bowlCF,
		Color = hex("#f4f4f0"),
		Parent = model,
	})
	Kit.disc({
		Name = "Noodles",
		Size = Vector3.new(0.95, 0.08, 0.95),
		CFrame = bowlCF * CFrame.new(0, 0.24, 0),
		Color = hex("#f2d27a"),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	Kit.beam(
		bowlCF.Position + Vector3.new(0.15, 0.3, 0),
		ctx.RightHand.Position + Vector3.new(0, 0.2, 0),
		0.06,
		{ Name = "Chopstick", Color = hex("#c89a5a"), Parent = model }
	)
	-- Hơi nóng bốc lên
	Kit.emitter(bowl, {
		Offset = Vector3.new(0.4, 0, 0),
		Color = ColorSequence.new(Color3.fromRGB(245, 245, 245)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Size = NumberSequence.new(0.25, 0.6),
		Lifetime = NumberRange.new(1.2, 2),
		Speed = NumberRange.new(0.6, 1.2),
		Rate = 3,
		EmissionDirection = Enum.NormalId.Right,
		SpreadAngle = Vector2.new(15, 15),
	})
end

function PROPS.Mic(model, ctx)
	local hand = ctx.LeftHand
	Kit.decor({
		Name = "MicHandle",
		Size = Vector3.new(0.2, 0.8, 0.2),
		CFrame = hand * CFrame.new(0, -0.3, 0),
		Color = hex("#202024"),
		Parent = model,
	})
	Kit.decor({
		Name = "MicHead",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.42,
		CFrame = hand * CFrame.new(0, -0.8, 0),
		Color = hex("#9a9aa2"),
		Material = Enum.Material.DiamondPlate,
		Parent = model,
	})
end

function PROPS.Megaphone(model, ctx)
	local cf = facing(ctx, ctx.RightHand.Position)
	for i, size in { 0.45, 0.7, 0.95, 1.2 } do
		Kit.decor({
			Name = "Megaphone",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, size, size),
			CFrame = cf * CFrame.new(0, 0, -0.1 - i * 0.28) * CFrame.Angles(0, rad(90), 0),
			Color = if i == 4 then hex("#f4f4f0") else hex("#e04a2a"),
			Parent = model,
		})
	end
end

function PROPS.Phone(model, ctx)
	local position = ctx.LeftHand.Position + Vector3.new(0, 0.2, 0)
	local phone = Kit.decor({
		Name = "Phone",
		Size = Vector3.new(0.5, 0.9, 0.08),
		CFrame = CFrame.lookAt(position, ctx.Head.Position),
		Color = hex("#1a1a1e"),
		Parent = model,
	})
	Kit.decor({
		Name = "Screen",
		Size = Vector3.new(0.42, 0.8, 0.02),
		CFrame = phone.CFrame * CFrame.new(0, 0, -0.05),
		Color = hex("#8ad0ff"),
		Material = Enum.Material.Neon,
		Parent = model,
	})
end

function PROPS.Handbag(model, ctx)
	Kit.decor({
		Name = "Handbag",
		Size = Vector3.new(0.5, 0.8, 1.1),
		CFrame = facing(ctx, ctx.RightHand.Position - Vector3.new(0, 0.55, 0)),
		Color = hex("#c9a24a"),
		Material = Enum.Material.Leather,
		Parent = model,
	})
end

function PROPS.Gimbal(model, ctx)
	local hand = ctx.RightHand.Position
	local look = ctx.Torso.LookVector
	local tip = hand + look * 0.8 + Vector3.new(0, 1.8, 0)
	Kit.beam(hand, tip, 0.16, { Name = "Stick", Color = hex("#2a2a30"), Parent = model })
	local ringCF = CFrame.lookAt(tip, ctx.Head.Position) * CFrame.Angles(0, rad(90), 0)
	local ring = Kit.decor({
		Name = "RingLight",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, 1.6, 1.6),
		CFrame = ringCF,
		Color = hex("#fffaf0"),
		Material = Enum.Material.Neon,
		Parent = model,
	})
	Kit.decor({
		Name = "RingHole",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.16, 1.1, 1.1),
		CFrame = ringCF,
		Color = hex("#202024"),
		Parent = model,
	})
	Kit.pointLight(ring, Color3.fromRGB(255, 250, 235), 8, 1.2)
end

function PROPS.Broom(model, ctx)
	local base = facing(ctx, ctx.LeftHand.Position) * CFrame.Angles(0, 0, rad(8))
	Kit.decor({
		Name = "BroomHandle",
		Size = Vector3.new(0.14, 3.3, 0.14),
		CFrame = base * CFrame.new(0, -0.25, 0),
		Color = hex("#a07a4a"),
		Parent = model,
	})
	Kit.decor({
		Name = "BroomStraw",
		ClassName = "WedgePart",
		Size = Vector3.new(0.3, 1.0, 1.4),
		CFrame = base * CFrame.new(0, -1.55, 0) * CFrame.Angles(0, rad(90), rad(180)),
		Color = hex("#d8b86a"),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
end

function PROPS.Cashbox(model, ctx)
	Kit.decor({
		Name = "Cashbox",
		Size = Vector3.new(0.6, 1.1, 1.6),
		CFrame = facing(ctx, ctx.RightHand.Position - Vector3.new(0, 0.6, 0)),
		Color = hex("#c0c0c8"),
		Material = Enum.Material.DiamondPlate,
		Parent = model,
	})
end

function PROPS.Beard(model, ctx)
	for i, offset in
		{ Vector3.new(0, -1.15, -0.65), Vector3.new(-0.5, -0.95, -0.6), Vector3.new(0.5, -0.95, -0.6) }
	do
		Kit.decor({
			Name = "Beard",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(if i == 1 then 1.3 else 0.9, if i == 1 then 1.5 else 1.0, 0.9),
			CFrame = ctx.Head * CFrame.new(offset),
			Color = hex("#f0f0f2"),
			Material = Enum.Material.Fabric,
			Parent = model,
		})
	end
end

function PROPS.Chain(model, ctx)
	for i = -3, 3 do
		Kit.decor({
			Name = "Chain",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.22,
			CFrame = ctx.Torso * CFrame.new(i * 0.18, 0.75 - (3 - math.abs(i)) * 0.16, -0.52),
			Color = Kit.Colors.Gold,
			Material = Enum.Material.Foil,
			Parent = model,
		})
	end
end

function PROPS.Waistbag(model, ctx)
	Kit.decor({
		Name = "Waistbag",
		Size = Vector3.new(1.1, 0.5, 0.4),
		CFrame = ctx.Torso * CFrame.new(0.3, -0.75, -0.65),
		Color = hex("#202024"),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
end

local function hatBase(ctx)
	return ctx.Head * CFrame.new(0, HEAD.Y / 2 + 0.05, 0)
end

function PROPS.NonLa(model, ctx)
	steppedCone(model, hatBase(ctx), 1.7, 1.1, 5, hex("#e6d29a"), Enum.Material.Fabric)
end

function PROPS.MuCoi(model, ctx)
	local base = hatBase(ctx)
	Kit.disc({
		Name = "Brim",
		Size = Vector3.new(2.7, 0.12, 2.9),
		CFrame = base * CFrame.new(0, 0.05, 0),
		Color = hex("#b8ad78"),
		Parent = model,
	})
	Kit.decor({
		Name = "Dome",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.1, 1.3, 2.2),
		CFrame = base * CFrame.new(0, 0.25, 0),
		Color = hex("#b8ad78"),
		Parent = model,
	})
	Kit.disc({
		Name = "Band",
		Size = Vector3.new(2.05, 0.18, 2.15),
		CFrame = base * CFrame.new(0, 0.18, 0),
		Color = hex("#6a6440"),
		Parent = model,
	})
end

function PROPS.BucketHat(model, ctx)
	local base = hatBase(ctx)
	Kit.disc({
		Name = "Brim",
		Size = Vector3.new(2.8, 0.12, 2.8),
		CFrame = base,
		Color = hex("#7a8a5a"),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	Kit.disc({
		Name = "Crown",
		Size = Vector3.new(2.1, 0.7, 2.1),
		CFrame = base * CFrame.new(0, 0.35, 0),
		Color = hex("#7a8a5a"),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
end

function PROPS.Cap(model, ctx)
	local base = hatBase(ctx)
	Kit.decor({
		Name = "Cap",
		Size = Vector3.new(HEAD.X + 0.15, 0.45, HEAD.Z + 0.15),
		CFrame = base * CFrame.new(0, 0.1, 0),
		Color = hex("#d03030"),
		Parent = model,
	})
	Kit.decor({
		Name = "Visor",
		Size = Vector3.new(HEAD.X, 0.1, 0.9),
		CFrame = base * CFrame.new(0, -0.05, -HEAD.Z / 2 - 0.4),
		Color = hex("#d03030"),
		Parent = model,
	})
end

-- ===== Áo quần =====
local function clothing(look)
	local skin, shirt, pants = look.Skin, look.Shirt, look.Pants
	local sleeveUpper, sleeveLower = shirt.Color, skin
	if shirt.Style == "Tank" then
		sleeveUpper = skin
	elseif
		shirt.Style == "Silk"
		or shirt.Style == "Robe"
		or shirt.Style == "BaBa"
		or shirt.Style == "Khaki"
	then
		sleeveLower = shirt.Color
	end
	local thigh, shin = pants.Color, skin
	if pants.Style == "Long" or pants.Style == "Robe" then
		shin = pants.Color
	end
	return sleeveUpper, sleeveLower, thigh, shin
end

local function decorateTorso(model, torso, look)
	local shirt = look.Shirt
	if shirt.Emblem then
		local gui0 = Instance.new("SurfaceGui")
		gui0.Face = Enum.NormalId.Front
		gui0.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui0.CanvasSize = Vector2.new(100, 100)
		gui0.LightInfluence = 1
		gui0.Parent = torso
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0.6, 0.6)
		label.Position = UDim2.fromScale(0.2, 0.18)
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.TextColor3 = shirt.EmblemColor or Color3.new(1, 1, 1)
		label.Text = shirt.Emblem
		label.Parent = gui0
	end
	if shirt.Style == "Tank" then
		-- Cổ khoét sâu + vai trần
		Kit.decor({
			Name = "Neck",
			Size = Vector3.new(0.9, 0.45, 0.06),
			CFrame = torso.CFrame * CFrame.new(0, 0.8, -0.5),
			Color = look.Skin,
			Parent = model,
		})
		for _, side in { -1, 1 } do
			Kit.decor({
				Name = "Shoulder",
				Size = Vector3.new(0.35, 0.9, 1.04),
				CFrame = torso.CFrame * CFrame.new(side * 0.84, 0.56, 0),
				Color = look.Skin,
				Parent = model,
			})
		end
	elseif shirt.Style == "Silk" then
		-- Ve áo chữ V vàng + hoa văn rồng vàng (vệt chéo)
		for _, side in { -1, 1 } do
			Kit.decor({
				Name = "Lapel",
				Size = Vector3.new(0.18, 1.3, 0.06),
				CFrame = torso.CFrame
					* CFrame.new(side * 0.28, 0.45, -0.52)
					* CFrame.Angles(0, 0, rad(side * 22)),
				Color = shirt.Accent,
				Material = Enum.Material.Foil,
				Parent = model,
			})
		end
		Kit.decor({
			Name = "VNeck",
			ClassName = "WedgePart",
			Size = Vector3.new(0.04, 0.7, 0.5),
			CFrame = torso.CFrame * CFrame.new(0, 0.62, -0.5) * CFrame.Angles(rad(90), 0, rad(90)),
			Color = look.Skin,
			Parent = model,
		})
		for i = 1, 3 do
			Kit.decor({
				Name = "Embroidery",
				Size = Vector3.new(0.5, 0.12, 0.05),
				CFrame = torso.CFrame
					* CFrame.new(-0.55 + i * 0.25, -0.35 - i * 0.12, -0.52)
					* CFrame.Angles(0, 0, rad(25)),
				Color = shirt.Accent,
				Material = Enum.Material.Foil,
				Parent = model,
			})
		end
	elseif shirt.Style == "Robe" then
		Kit.decor({
			Name = "Sash",
			Size = Vector3.new(2.06, 0.3, 1.06),
			CFrame = torso.CFrame * CFrame.new(0, -0.55, 0),
			Color = shirt.Accent,
			Parent = model,
		})
		Kit.decor({
			Name = "Collar",
			Size = Vector3.new(0.2, 1.4, 0.06),
			CFrame = torso.CFrame * CFrame.new(0.1, 0.25, -0.52) * CFrame.Angles(0, 0, rad(-25)),
			Color = shirt.Accent,
			Parent = model,
		})
	elseif shirt.Style == "BaBa" then
		-- Hàng cúc giữa + hoa nhỏ trên áo
		local g = Instance.new("SurfaceGui")
		g.Face = Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		g.CanvasSize = Vector2.new(100, 100)
		g.Parent = torso
		for i = 1, 9 do
			local flower = Instance.new("TextLabel")
			flower.BackgroundTransparency = 1
			flower.Size = UDim2.fromScale(0.16, 0.16)
			flower.Position = UDim2.fromScale(((i * 37) % 85) / 100, ((i * 53) % 85) / 100)
			flower.TextScaled = true
			flower.Font = Enum.Font.GothamBold
			flower.TextColor3 = shirt.Accent
			flower.Text = "✿"
			flower.Parent = g
		end
		for i = 0, 4 do
			local button = Instance.new("Frame")
			button.BorderSizePixel = 0
			button.Size = UDim2.fromScale(0.06, 0.06)
			button.Position = UDim2.fromScale(0.52, 0.12 + i * 0.17)
			button.BackgroundColor3 = Color3.fromRGB(245, 240, 246)
			button.Parent = g
			corner(button, 0.5)
		end
	elseif shirt.Style == "Khaki" then
		for _, side in { -1, 1 } do
			Kit.decor({
				Name = "Pocket",
				Size = Vector3.new(0.55, 0.5, 0.06),
				CFrame = torso.CFrame * CFrame.new(side * 0.5, 0.35, -0.52),
				Color = shirt.Color:Lerp(Color3.new(0, 0, 0), 0.15),
				Parent = model,
			})
		end
	end
	if shirt.Smudges then
		for i = 1, 3 do
			Kit.decor({
				Name = "Smudge",
				Size = Vector3.new(0.3 + i * 0.08, 0.25, 0.04),
				CFrame = torso.CFrame * CFrame.new(-0.6 + i * 0.4, -0.6 + (i % 2) * 0.7, -0.51),
				Color = Color3.fromRGB(150, 130, 110),
				Transparency = 0.3,
				Parent = model,
			})
		end
	end
end

function Characters.build(parent, spec)
	local look = spec.Look
	local pose = POSES[spec.Pose or "Stand"] or POSES.Stand
	local model = Instance.new("Model")
	model.Name = spec.Name
	local cf = spec.CFrame

	local sitting = pose.Sit == true
	local stoolHeight = spec.StoolHeight or 1.0
	local hipY = if sitting then stoolHeight + 0.5 else 2
	local lean = pose.Lean or 0
	local hip = cf * CFrame.new(0, hipY, 0) * CFrame.Angles(rad(-lean), 0, 0)
	local torsoCF = hip * CFrame.new(0, 1, 0)

	local sleeveUpper, sleeveLower, thigh, shin = clothing(look)
	local root = Kit.part({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2, 2, 1),
		CFrame = cf * CFrame.new(0, hipY + 1, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	local torso = Kit.part({
		Name = "Torso",
		Size = Vector3.new(2, 2, 1),
		CFrame = torsoCF,
		Color = look.Shirt.Color,
		Parent = model,
	})
	if look.Shirt.Style == "Robe" or look.Pants.Style == "Robe" then
		torso.Size = Vector3.new(2.05, 2, 1.05)
	end
	decorateTorso(model, torso, look)
	-- Cạp quần: tách bạch áo và quần cho dáng người rõ hơn
	if look.Pants.Style ~= "Robe" then
		Kit.decor({
			Name = "Waistband",
			Size = Vector3.new(2.04, 0.28, 1.04),
			CFrame = torsoCF * CFrame.new(0, -0.86, 0),
			Color = look.Pants.Color:Lerp(Color3.new(0, 0, 0), 0.25),
			Parent = model,
		})
	end

	local headCF = torsoCF
		* CFrame.new(0, 1, 0)
		* CFrame.Angles(rad(-(pose.Head or 0)), 0, 0)
		* CFrame.new(0, HEAD.Y / 2, 0)
	local head = Kit.part({
		Name = "Head",
		Size = HEAD,
		CFrame = headCF,
		Color = look.Skin,
		CanCollide = false,
		Parent = model,
	})
	drawFace(head, look)
	buildHair(model, headCF, look.Hair)

	-- Tay (vai ở mép trên thân)
	local rArmAngles = pose.RArm or { 0, 4 }
	local lArmAngles = pose.LArm or { 0, -4 }
	local _, _, rHand =
		limbParts(model, "RightArm", sleeveUpper, sleeveLower, torsoCF * CFrame.new(1.5, 1, 0), {
			rArmAngles[1],
			rArmAngles[2],
			rArmAngles[3],
			rArmAngles[4],
		})
	local _, _, lHand =
		limbParts(model, "LeftArm", sleeveUpper, sleeveLower, torsoCF * CFrame.new(-1.5, 1, 0), {
			lArmAngles[1],
			lArmAngles[2],
			lArmAngles[3],
			lArmAngles[4],
		})

	-- Chân (ngồi ghế nhựa thấp: đùi chếch xuống tới gối, cẳng chân thẳng đứng chạm đất)
	local legAngles = { 0, 0, 0 }
	if sitting then
		local down = math.deg(math.asin(math.clamp(hipY - 1, -1, 1)))
		legAngles = { 90 - down, 0, -(90 - down) }
	end
	local feet = {}
	for _, side in { -1, 1 } do
		local spread = if sitting then side * 4 else side * 1
		local _, _, foot = limbParts(
			model,
			if side > 0 then "RightLeg" else "LeftLeg",
			thigh,
			shin,
			cf * CFrame.new(side * 0.5, hipY, 0),
			{ legAngles[1], spread, legAngles[3], 0 }
		)
		feet[side] = foot
		local shoe = look.Shoes or { Style = "Shoe", Color = INK }
		Kit.decor({
			Name = "Shoe",
			Size = if shoe.Style == "Sandal"
				then Vector3.new(1.05, 0.14, 1.15)
				else Vector3.new(1.08, 0.35, 1.2),
			CFrame = CFrame.new(foot.Position)
				* (cf - cf.Position)
				* CFrame.new(0, if shoe.Style == "Sandal" then 0.07 else 0.17, -0.06),
			Color = shoe.Color,
			Parent = model,
		})
	end

	if sitting and spec.Stool ~= false then
		-- Ghế nhựa đỏ huyền thoại
		local stoolColor = spec.StoolColor or Kit.Colors.StoolRed
		Kit.decor({
			Name = "StoolTop",
			Size = Vector3.new(1.9, 0.25, 1.9),
			CFrame = cf * CFrame.new(0, stoolHeight - 0.12, 0.2),
			Color = stoolColor,
			Solid = true,
			Parent = model,
		})
		for _, x in { -0.75, 0.75 } do
			for _, z in { -0.55, 0.95 } do
				Kit.decor({
					Name = "StoolLeg",
					Size = Vector3.new(0.25, stoolHeight - 0.2, 0.25),
					CFrame = cf * CFrame.new(x, (stoolHeight - 0.2) / 2, z),
					Color = stoolColor,
					Parent = model,
				})
			end
		end
	end

	local ctx = {
		RightHand = rHand,
		LeftHand = lHand,
		Head = headCF,
		Torso = torsoCF,
		RodTilt = spec.RodTilt,
	}
	for _, name in look.Props or {} do
		local builder = PROPS[name]
		if builder then
			builder(model, ctx)
		end
	end
	if ctx.RodTip and spec.LineTo then
		fishingLine(model, ctx.RodTip.Position, spec.LineTo)
		-- Phao đỏ trắng (motif của phim)
		Kit.decor({
			Name = "Bobber",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.55,
			CFrame = CFrame.new(spec.LineTo + Vector3.new(0, 0.2, 0)),
			Color = Color3.fromRGB(225, 40, 40),
			Parent = model,
		})
		Kit.decor({
			Name = "BobberTop",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.4,
			CFrame = CFrame.new(spec.LineTo + Vector3.new(0, 0.5, 0)),
			Color = Color3.fromRGB(250, 250, 250),
			Parent = model,
		})
	end

	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayName = spec.DisplayName or ""
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.DisplayDistanceType = if spec.ShowName == false
		then Enum.HumanoidDisplayDistanceType.None
		else Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.NameDisplayDistance = 60
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.EvaluateStateMachine = false
	if spec.NameKey then
		humanoid:SetAttribute("LocKey", spec.NameKey)
	end
	humanoid.Parent = model
	model.PrimaryPart = root

	if spec.Card then
		-- Thẻ nhân vật kiểu phim: chữ đồng, dòng phụ nhỏ
		local card = Instance.new("BillboardGui")
		card.Name = "CharacterCard"
		card.Size = UDim2.fromOffset(240, 26)
		card.StudsOffsetWorldSpace = Vector3.new(0, HEAD.Y + 2.4, 0)
		card.MaxDistance = 45
		card.LightInfluence = 0
		card.Adornee = head
		card.Parent = head
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = spec.CardColor or Color3.fromRGB(255, 214, 120)
		label.TextStrokeTransparency = 0.3
		label.Text = spec.Card
		if spec.CardKey then
			label:SetAttribute("LocKey", spec.CardKey)
		end
		label.Parent = card
	end
	if spec.Tag then
		CollectionService:AddTag(model, spec.Tag)
	end
	model.Parent = parent
	return model, ctx
end

return Characters
