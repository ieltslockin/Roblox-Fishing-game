-- BaitModels (HÌNH ẢNH — phần của phiên đồ họa): mô hình mồi câu 1-10 dựng bằng Part (phía client).
-- Dùng chung cho CharacterFX (gắn mồi vào móc) và CharacterActivities (vật phẩm bật lên khi chế tạo).

local FXKit = require(script.Parent:WaitForChild("FXKit"))

local BaitModels = {}

-- Mô hình mồi theo cấp (Giun Đất ... Mồi Hoàng Kim): danh sách khối { Shape, Size, Offset, Color, Neon }
BaitModels.SHAPES = {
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

-- Dựng mồi cấp `tier`, phóng to `scale` lần (mặc định 1). Trả về { Place(cf), Destroy(), Parts }
function BaitModels.build(tier, scale)
	scale = scale or 1
	local spec = BaitModels.SHAPES[math.clamp(tier, 1, #BaitModels.SHAPES)]
	local parts = {}
	for _, piece in spec do
		local shape = piece[1]
		local p = FXKit.part({
			Name = "Bait",
			Shape = Enum.PartType[shape],
			Size = piece[2] * scale,
			Color = piece[4],
			Material = if piece[5] then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		})
		local offset = piece[3]
		table.insert(parts, { Part = p, Offset = offset.Rotation + offset.Position * scale })
	end
	if tier >= 9 then
		local light = Instance.new("PointLight")
		light.Color = spec[1][4]
		light.Range = 4 * scale
		light.Brightness = 1.5
		light.Parent = parts[1].Part
	end
	local list = {}
	for _, entry in parts do
		table.insert(list, entry.Part)
	end
	return {
		Parts = list,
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

return BaitModels
