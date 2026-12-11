-- FishVisuals (HÌNH ẢNH — phần của phiên đồ họa): mô hình cá khi giao tranh, gợn sóng, thanh máu nổi, chuyển động.
-- CombatService chỉ gọi các hàm dưới đây; muốn thay bằng mesh/model thật thì sửa trong file này,
-- giữ nguyên chữ ký hàm:
--   buildFishModel(species, tier, level, cframe, barHeight) -> model, healthFill (Frame có Size theo % máu)
--   buildRipple(position, size, color) -> Part
--   animateFish(fight, now)          (fight.Model, fight.BaseCFrame, fight.Phase, fight.IntroStart, fight.IntroDuration,
--                                      fight.LeapHeight, fight.ShotStart, fight.Depth, fight.StunUntil, fight.Pending)
--   updateHealthBar(fight)           (fight.HealthFill, fight.HP, fight.MaxHP)
--   despawnFish(fight, defeated)     (fight.Model, fight.Ripple)

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Rarities = require(Shared.Rarities)

local FishVisuals = {}

-- ===== Mô hình cá 3D dựng từ Part =====
local function fishPart(model, name, size, cframe, color, meshType)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	if meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = meshType
		mesh.Parent = p
	end
	p.Parent = model
	return p
end

function FishVisuals.buildFishModel(species, tier, level, cframe, barHeight)
	local model = Instance.new("Model")
	model.Name = "Fish_" .. species.Id
	local length = species.Length
	local height = length * 0.38
	local width = length * 0.28
	local color = species.Color
	local rarityColor = Rarities[tier].Color

	local body = fishPart(model, "Body", Vector3.new(width, height, length), cframe, color, Enum.MeshType.Sphere)
	fishPart(model, "Tail", Vector3.new(0.3, height * 1.1, length * 0.3), cframe * CFrame.new(0, 0, length * 0.55) * CFrame.Angles(math.rad(45), 0, 0), color:Lerp(Color3.new(0, 0, 0), 0.2))
	fishPart(model, "DorsalFin", Vector3.new(0.25, height * 0.5, length * 0.35), cframe * CFrame.new(0, height * 0.45, length * 0.05), color:Lerp(rarityColor, 0.4))
	for _, side in { -1, 1 } do
		fishPart(model, "Eye", Vector3.new(0.35, 0.35, 0.35) * math.max(1, length / 6), cframe * CFrame.new(side * width * 0.42, height * 0.12, -length * 0.32), Color3.new(0.05, 0.05, 0.05), Enum.MeshType.Sphere)
	end
	model.PrimaryPart = body

	if tier >= 5 then
		local light = Instance.new("PointLight")
		light.Color = rarityColor
		light.Range = 10 + tier * 2
		light.Brightness = 1 + tier * 0.2
		light.Parent = body
	end

	-- Thanh máu hiển thị cho mọi người chơi (nổi trên mặt nước)
	local gui = Instance.new("BillboardGui")
	gui.Name = "HealthGui"
	gui.Size = UDim2.fromOffset(200, 46)
	gui.StudsOffsetWorldSpace = Vector3.new(0, barHeight, 0)
	gui.MaxDistance = 150
	gui.Adornee = body
	gui.Parent = body
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, 0, 0, 22)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = rarityColor
	nameLabel.TextStrokeTransparency = 0.2
	nameLabel.Text = string.format("%s  Lv.%d", species.Name, level)
	nameLabel.Parent = gui
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Position = UDim2.fromOffset(0, 26)
	back.Size = UDim2.new(1, 0, 0, 14)
	back.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(230, 60, 60)
	fill.BorderSizePixel = 0
	fill.Parent = back

	model.Parent = workspace
	return model, fill
end

-- Vệt gợn sóng trên mặt nước chỉ chỗ cá đang ẩn
function FishVisuals.buildRipple(position, size, color)
	local ripple = Instance.new("Part")
	ripple.Name = "FishRipple"
	ripple.Shape = Enum.PartType.Cylinder
	ripple.Size = Vector3.new(0.15, size, size)
	ripple.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ripple.Color = color
	ripple.Material = Enum.Material.Neon
	ripple.Transparency = 0.75
	ripple.Anchored = true
	ripple.CanCollide = false
	ripple.CanQuery = false
	ripple.CanTouch = false
	ripple.Parent = workspace
	return ripple
end

function FishVisuals.despawnFish(fight, defeated)
	if fight.Ripple then
		fight.Ripple:Destroy()
	end
	local model = fight.Model
	task.spawn(function()
		local start = model:GetPivot()
		for i = 1, 20 do
			local offset = if defeated then CFrame.new(0, i * 0.15, 0) * CFrame.Angles(0, 0, math.rad(i * 9)) else CFrame.new(0, -i * 0.3, i * 0.6)
			model:PivotTo(start * offset)
			for _, descendant in model:GetDescendants() do
				if descendant:IsA("BasePart") then
					descendant.Transparency = i / 20
				end
			end
			task.wait(0.04)
		end
		model:Destroy()
	end)
end

function FishVisuals.updateHealthBar(fight)
	if fight.HealthFill then
		fight.HealthFill.Size = UDim2.fromScale(math.clamp(fight.HP / fight.MaxHP, 0, 1), 1)
	end
end

-- Vị trí cá theo thời gian (nhấp nhô dưới nước, nhảy vọt trong cutscene xuất hiện, trồi lên khi bắn)
function FishVisuals.animateFish(fight, now)
	local offset = CFrame.new(0, math.sin(now * 2 + fight.Phase) * 0.4, 0)
	if fight.IntroDuration > 0 and now - fight.IntroStart < fight.IntroDuration then
		local t = (now - fight.IntroStart) / fight.IntroDuration
		-- 0 -> 0.25: trồi lên; 0.25 -> 0.75: vọt lên không trung; 0.75 -> 1: lặn xuống
		local height = 0
		if t < 0.75 then
			height = math.sin(math.clamp(t / 0.75, 0, 1) * math.pi) * fight.LeapHeight
		end
		offset = CFrame.new(0, height, 0) * CFrame.Angles(math.rad(-50) * math.cos(t * math.pi * 1.33), 0, 0)
	elseif fight.ShotStart then
		local t = (now - fight.ShotStart) / 0.5
		if t >= 1 then
			fight.ShotStart = nil
		else
			offset *= CFrame.new(0, math.sin(t * math.pi) * fight.Depth * 0.7, 0) * CFrame.Angles(math.rad(-35) * math.sin(t * math.pi), 0, 0)
		end
	end
	if now < fight.StunUntil then
		offset *= CFrame.Angles(0, 0, math.sin(now * 25) * 0.25)
	elseif fight.Pending then
		offset *= CFrame.Angles(math.rad(-15), 0, 0) -- ngóc đầu gồng đòn
	end
	fight.Model:PivotTo(fight.BaseCFrame * offset)
end


return FishVisuals
