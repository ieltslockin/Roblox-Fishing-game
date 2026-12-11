-- CombatFX (HÌNH ẢNH — phần của phiên đồ họa): hiệu ứng giao tranh phía client.
-- CombatController (logic) chỉ gọi các hàm dưới đây; muốn làm đẹp thì sửa file này, giữ nguyên chữ ký:
--   CombatFX.init(context)
--   CombatFX.telegraph(info)        cá gồng đòn và bắn lên, đạn phải "rơi" đúng lúc info.Duration kết thúc
--        info = { Attack = FishAttackData entry | nil, Lanes = { -1 | 0 | 1 },
--                 LaneCFrames = { [lane] = CFrame mặt đất giữa làn }, LaneWidth = số,
--                 Surface = Vector3 (mặt nước trên đầu cá), Duration = giây, Unavoidable = boolean }
--   CombatFX.cancelAttack()         đòn bị hủy (cá choáng / người chơi vào cutscene)
--   CombatFX.clearWarnings()        đòn đã trúng: xóa ô cảnh báo
--   CombatFX.impact(info, hit)      lúc đòn trúng (hit = người chơi bị trúng)
--   CombatFX.damageNumber(position, text, color)
--   CombatFX.skill(skillId, rootPosition, surface)   hiệu ứng nhanh cho kỹ năng KHÔNG có cutscene
--   CombatFX.splash(position, color, size)

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local CombatFX = {}

local ctx
local folder = nil
local warnings = {} -- Instance cảnh báo / đạn của đòn hiện tại
local token = 0

local function fxPart(props)
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "CombatFX"
		folder.Parent = workspace
	end
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = props.Material or Enum.Material.Neon
	part.Shape = props.Shape or Enum.PartType.Block
	part.Size = props.Size or Vector3.one
	part.CFrame = props.CFrame or CFrame.new(props.Position or Vector3.zero)
	part.Color = props.Color or Color3.new(1, 1, 1)
	part.Transparency = props.Transparency or 0
	part.Parent = folder
	return part
end

local function trail(part, color)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.4, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.4, 0)
	a1.Parent = part
	local t = Instance.new("Trail")
	t.Attachment0 = a0
	t.Attachment1 = a1
	t.Color = ColorSequence.new(color)
	t.Transparency = NumberSequence.new(0.2, 1)
	t.Lifetime = 0.25
	t.LightEmission = 0.6
	t.FaceCamera = true
	t.Parent = part
end

-- Bay theo đường cong từ `from` tới `to` trong `duration` giây
local function flyArc(part, from, to, duration, arcHeight, alive)
	local start = os.clock()
	local function at(a)
		return from:Lerp(to, a) + Vector3.yAxis * math.sin(a * math.pi) * arcHeight
	end
	while part.Parent do
		local a = math.clamp((os.clock() - start) / duration, 0, 1)
		local position = at(a)
		local ahead = at(math.min(1, a + 0.05))
		if (ahead - position).Magnitude > 0.01 then
			part.CFrame = CFrame.lookAt(position, ahead)
		else
			part.Position = position
		end
		if a >= 1 or (alive and not alive()) then
			break
		end
		RunService.Heartbeat:Wait()
	end
end

function CombatFX.splash(position, color, size)
	if ctx and ctx.CutsceneController then
		ctx.CutsceneController.splash(position, color, size)
	end
end

function CombatFX.clearWarnings()
	for _, instance in warnings do
		instance:Destroy()
	end
	table.clear(warnings)
end

function CombatFX.cancelAttack()
	token += 1
	CombatFX.clearWarnings()
end

local PROJECTILE_SHAPES = {
	WaterJet = { Size = Vector3.new(0.9, 0.9, 3), Shape = Enum.PartType.Block },
	BubbleBomb = { Size = Vector3.one * 1.6, Shape = Enum.PartType.Ball },
	VenomSpike = { Size = Vector3.new(0.5, 0.5, 3.5), Shape = Enum.PartType.Block },
	TidalWave = { Size = Vector3.new(4, 3, 1.2), Shape = Enum.PartType.Block },
	Maelstrom = { Size = Vector3.one * 2.6, Shape = Enum.PartType.Ball },
}

function CombatFX.telegraph(info)
	CombatFX.cancelAttack()
	local myToken = token
	local function alive()
		return token == myToken
	end
	local color = info.Attack and info.Attack.Color or Color3.fromRGB(90, 190, 255)
	local warnColor = if info.Unavoidable then Color3.fromRGB(170, 60, 255) else Color3.fromRGB(255, 40, 40)

	-- Ô cảnh báo dưới chân
	for _, lane in info.Lanes do
		local cf = info.LaneCFrames[lane]
		if cf then
			local marker = fxPart({
				Color = warnColor,
				Transparency = 0.55,
				Size = Vector3.new(info.LaneWidth - 0.8, 0.2, 8),
				CFrame = cf * CFrame.new(0, 0.15, 0),
			})
			marker.Name = "AttackWarning"
			TweenService:Create(marker, TweenInfo.new(info.Duration, Enum.EasingStyle.Linear), { Transparency = 0.1 }):Play()
			table.insert(warnings, marker)
		end
	end

	-- Quả cầu năng lượng lớn dần ở mặt nước
	local travel = math.min(0.45, info.Duration * 0.5)
	local charge = fxPart({ Shape = Enum.PartType.Ball, Position = info.Surface, Size = Vector3.one * 0.5, Color = color, Transparency = 0.25 })
	table.insert(warnings, charge)
	local chargeSize = if info.Unavoidable then 6 else 3.2
	TweenService:Create(charge, TweenInfo.new(info.Duration - travel, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = Vector3.one * chargeSize,
		Transparency = 0.05,
	}):Play()

	task.delay(info.Duration - travel, function()
		if not alive() then
			return
		end
		charge:Destroy()
		CombatFX.splash(info.Surface, color, if info.Unavoidable then 24 else 10)
		local shape = PROJECTILE_SHAPES[info.Attack and info.Attack.Id or ""] or PROJECTILE_SHAPES.BubbleBomb
		for _, lane in info.Lanes do
			local cf = info.LaneCFrames[lane]
			if cf then
				local target = (cf * CFrame.new(0, 1.2, 0)).Position
				local projectile = fxPart({ Shape = shape.Shape, Position = info.Surface, Size = shape.Size, Color = color, Transparency = 0.1 })
				table.insert(warnings, projectile)
				trail(projectile, color)
				task.spawn(function()
					flyArc(projectile, info.Surface, target, travel, 6, alive)
					if alive() then
						CombatFX.splash(target - Vector3.new(0, 1, 0), color, 8)
					end
					projectile:Destroy()
				end)
			end
		end
	end)
end

function CombatFX.impact(_info, _hit)
	CombatFX.clearWarnings()
end

-- Số sát thương bay lên
function CombatFX.damageNumber(position, text, color)
	local anchor = fxPart({
		Transparency = 1,
		Size = Vector3.one * 0.2,
		Position = position + Vector3.new(math.random(-20, 20) / 10, 2.5 + math.random() * 2, math.random(-20, 20) / 10),
	})
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(240, 50)
	gui.AlwaysOnTop = true
	gui.Adornee = anchor
	gui.Parent = anchor
	local label = UIKit.label({
		Text = text,
		Font = Theme.FontBold,
		TextSize = 30,
		TextColor3 = color,
		TextStrokeTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	TweenService:Create(anchor, TweenInfo.new(1.1), { Position = anchor.Position + Vector3.new(0, 5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(1.1), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 1.2)
end

-- Hiệu ứng nhanh cho kỹ năng yếu (không có cutscene)
local QUICK = {}

function QUICK.RodStrike(rootPosition, surface)
	local from = rootPosition + Vector3.new(0, 1.5, 0)
	local length = (surface - from).Magnitude
	local whip = fxPart({
		Size = Vector3.new(0.15, 0.15, length),
		CFrame = CFrame.lookAt(from, surface) * CFrame.new(0, 0, -length / 2),
		Color = Color3.fromRGB(255, 230, 160),
		Transparency = 0.1,
	})
	TweenService:Create(whip, TweenInfo.new(0.25), { Transparency = 1 }):Play()
	Debris:AddItem(whip, 0.3)
	CombatFX.splash(surface, Color3.fromRGB(230, 245, 255), 7)
end

function QUICK.Harpoon(rootPosition, surface)
	local from = rootPosition + Vector3.new(0, 1.5, 0)
	local spear = fxPart({ Size = Vector3.new(0.3, 0.3, 3), Color = Color3.fromRGB(200, 205, 215), Material = Enum.Material.Metal, Position = from })
	trail(spear, Color3.fromRGB(255, 255, 255))
	task.spawn(function()
		flyArc(spear, from, surface, 0.22, 2)
		spear:Destroy()
		CombatFX.splash(surface, Color3.fromRGB(255, 255, 255), 11)
	end)
end

function QUICK.SecondWind(rootPosition)
	local ring = fxPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 3, 3),
		CFrame = CFrame.new(rootPosition - Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(90, 255, 140),
		Transparency = 0.2,
	})
	TweenService:Create(ring, TweenInfo.new(0.8), {
		Size = Vector3.new(0.3, 8, 8),
		CFrame = CFrame.new(rootPosition + Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.9)
end

function CombatFX.skill(skillId, rootPosition, surface)
	local effect = QUICK[skillId]
	if effect and rootPosition then
		effect(rootPosition, surface)
	end
end

function CombatFX.init(context)
	ctx = context
end

return CombatFX
