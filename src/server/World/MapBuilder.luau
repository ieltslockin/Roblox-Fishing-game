-- MapBuilder (HÌNH ẢNH — phần của phiên đồ họa): dựng map thị trấn ven biển bằng code.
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
--
-- Bố cục (x tăng ra biển, mặt đất y = 0, mặt nước y = -1, sàn cầu tàu y = 0.5):
--   * Thị trấn x -230..-46 (phố chính dọc z = 0), phố đi bộ ven biển x -46..-30, bãi cát x -30..10.
--   * Cầu tàu z = 0 từ x = -30 tới 372, cổng vùng ở x = 12 / 130 / 250, sàn câu rộng ở mỗi vùng.
--   * Vùng câu: Harbor x 10..130, OpenSea 130..250, Abyss 250..530 (z -220..220).
-- Các phần dựng nằm trong module con: Kit (công cụ), Characters (NPC kiểu phim), Harbor (cầu tàu, cổng, thuyền),
-- Town (thị trấn), Environment (ánh sáng, ngày đêm, âm thanh).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local Kit = require(script.Parent.Kit)
local Harbor = require(script.Parent.Harbor)
local Town = require(script.Parent.Town)
local Environment = require(script.Parent.Environment)
local Leaderboards = require(script.Parent.Leaderboards)

local MapBuilder = {}

local function buildTerrain()
	local terrain = workspace.Terrain
	-- Đất liền (cỏ) + bãi cát
	terrain:FillBlock(CFrame.new(-210, -8, 0), Vector3.new(420, 16, 640), Enum.Material.Grass)
	terrain:FillBlock(CFrame.new(-10, -8, 0), Vector3.new(40, 16, 640), Enum.Material.Sand)
	-- Biển gần (sâu) + biển xa (nông, chỉ để có đường chân trời)
	terrain:FillBlock(CFrame.new(285, -10.5, 0), Vector3.new(550, 19, 640), Enum.Material.Water)
	terrain:FillBlock(CFrame.new(285, -23, 0), Vector3.new(550, 6, 640), Enum.Material.Sand)
	terrain:FillBlock(CFrame.new(980, -3, 0), Vector3.new(840, 4, 1400), Enum.Material.Water)
	terrain:FillBlock(CFrame.new(980, -7, 0), Vector3.new(840, 4, 1400), Enum.Material.Sand)
	for _, side in { -1, 1 } do
		terrain:FillBlock(CFrame.new(285, -3, side * 510), Vector3.new(550, 4, 380), Enum.Material.Water)
		terrain:FillBlock(CFrame.new(285, -7, side * 510), Vector3.new(550, 4, 380), Enum.Material.Sand)
	end
	-- Bờ cát thoải dần xuống nước (đường mép nước quanh x = 14)
	terrain:FillWedge(
		CFrame.new(30, -5, 0) * CFrame.Angles(0, math.rad(-90), 0),
		Vector3.new(640, 10, 40),
		Enum.Material.Sand
	)
	-- Đá lởm chởm dưới chân phố biển
	for z = -200, 200, 40 do
		terrain:FillBall(Vector3.new(-29, -2.5, z + 13), 3.2, Enum.Material.Rock)
	end
end

local function buildSpawn(map)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(9, 0.4, 9)
	spawn.CFrame = CFrame.lookAt(Vector3.new(-63, 0.2, 0), Vector3.new(0, 0.2, 0))
	spawn.Color = Color3.fromRGB(230, 200, 120)
	spawn.Material = Enum.Material.Marble
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Parent = map
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(200, 200)
	gui.LightInfluence = 1
	gui.Parent = spawn
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = Color3.fromRGB(150, 90, 30)
	label.Text = "⚓"
	label.Parent = gui

	-- Bảng hướng dẫn cạnh chỗ hồi sinh
	local board = Kit.part({
		Name = "GuideBoard",
		Size = Vector3.new(18, 10, 0.5),
		CFrame = CFrame.lookAt(Vector3.new(-66, 6, -12.5), Vector3.new(-66, 6, 0)),
		Color = Color3.fromRGB(110, 75, 45),
		Parent = map,
	})
	Kit.surfaceText(board, Enum.NormalId.Front, {
		Text = "THỊ TRẤN VEN BIỂN\nG: rải mồi nền (tạo BỌT NƯỚC) • R: gắn mồi • E: thả câu vào bọt\nKhông có bọt nước = chỉ câu được giày!\nNhà xí + ruộng lúa → mồi nền cấp 1 (Bàn Chế Tạo)\nMổ cá → nguyên liệu mồi cấp cao • Giữ/nhả để kéo cá\nA/D né đòn • 1-6 dùng kỹ năng",
		Key = "World.GuideBoard",
	}, Color3.fromRGB(255, 240, 200), Color3.fromRGB(60, 40, 25), Enum.Font.GothamBold)
	for _, x in { -74, -58 } do
		Kit.decor({
			Name = "BoardLeg",
			Size = Vector3.new(0.6, 1.2, 0.6),
			CFrame = CFrame.new(x, 0.6, -12.5),
			Color = Color3.fromRGB(90, 60, 35),
			Parent = map,
		})
	end
end

function MapBuilder.build(worldTags)
	-- Baseplate của template Studio che mất mặt biển -> gỡ đi (map mẫu tự có địa hình)
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate:Destroy()
	end

	local map = Instance.new("Model")
	map.Name = Config.World.MapName

	buildTerrain()
	Harbor.build(map, worldTags)
	Town.build(map, worldTags)
	buildSpawn(map)
	Leaderboards.build(map) -- bảng xếp hạng gỗ ở quảng trường

	map.Parent = workspace
	Environment.apply()
	Environment.start()
	print(string.format("[MapBuilder] Đã dựng map: %d part", Kit.countParts(map)))
	return map
end

return MapBuilder
