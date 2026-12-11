-- CutsceneController: các đoạn cắt cảnh trong giao tranh.
--   * FishIntro : cá hiếm xuất hiện — nhảy vọt khỏi mặt nước, hiện tên và độ hiếm
--   * ShockNet / SeaFury / Whirlpool : kỹ năng mạnh của người chơi
-- Trong lúc chiếu: camera chuyển sang chế độ Scriptable, giao diện ẩn, hiện viền đen điện ảnh.
--
-- Muốn thêm hoạt ảnh nhân vật: tạo Animation trong Animation Editor của Studio rồi
-- điền AnimationId vào bảng ANIMATIONS bên dưới (để trống = không chạy hoạt ảnh).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local CutsceneController = {}

local ANIMATIONS = {
	ShockNet = "",
	SeaFury = "",
	Whirlpool = "",
}

local ctx
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local playing = nil -- { Token, Cleanup }
local gui = {}

local UP = Vector3.yAxis

-- ===== Tiện ích =====
local function letterbox(visible)
	local height = if visible then UDim2.fromScale(1, 0.13) else UDim2.fromScale(1, 0)
	TweenService:Create(gui.Top, TweenInfo.new(0.3), { Size = height }):Play()
	TweenService:Create(gui.Bottom, TweenInfo.new(0.3), { Size = height }):Play()
	if not visible then
		gui.Title.Text = ""
		gui.Subtitle.Text = ""
	end
end

local function showTitle(text, color, subtitle)
	gui.Title.Text = text
	gui.Title.TextColor3 = color or Theme.Accent
	gui.Subtitle.Text = subtitle or ""
	gui.Title.TextTransparency = 1
	TweenService:Create(gui.Title, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
end

local function getCharacter()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character, root, humanoid
end

local function vfxPart(cleanup, props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = props.Material or Enum.Material.Neon
	part.Shape = props.Shape or Enum.PartType.Block
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color
	part.Transparency = props.Transparency or 0
	part.Parent = workspace
	table.insert(cleanup, part)
	return part
end

local function flatCylinder(cleanup, position, diameter, color, material, transparency)
	return vfxPart(cleanup, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, diameter, diameter),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material,
		Transparency = transparency,
	})
end

-- Vòng nước bắn tung tóe
function CutsceneController.splash(position, color, size, cleanup)
	local list = cleanup or {}
	local ring = flatCylinder(list, position + Vector3.new(0, 0.1, 0), 2, color or Color3.fromRGB(220, 240, 255), Enum.Material.Neon, 0.2)
	TweenService:Create(ring, TweenInfo.new(0.6, Enum.EasingStyle.Quad), {
		Size = Vector3.new(0.2, size or 14, size or 14),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.7)
end

local function fovPunch(amount)
	camera.FieldOfView = 70 - (amount or 12)
	TweenService:Create(camera, TweenInfo.new(0.45, Enum.EasingStyle.Back), { FieldOfView = 70 }):Play()
end

local function playAnimation(name, cleanup)
	local id = ANIMATIONS[name]
	local _, _, humanoid = getCharacter()
	if not id or id == "" or not humanoid then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, track = pcall(animator.LoadAnimation, animator, animation)
	if ok and track then
		track:Play()
		table.insert(cleanup, function()
			track:Stop()
		end)
	end
end

-- Các hướng dùng để đặt camera: từ mặt nước chỗ cá -> phía người chơi
local function frame(info)
	local _, root = getCharacter()
	local playerPos = root and root.Position or info.Surface + Vector3.new(-20, 3, 0)
	local toPlayer = Vector3.new(playerPos.X - info.Surface.X, 0, playerPos.Z - info.Surface.Z)
	toPlayer = if toPlayer.Magnitude > 0.1 then toPlayer.Unit else Vector3.new(-1, 0, 0)
	local right = toPlayer:Cross(UP).Unit
	return playerPos, toPlayer, right
end

-- ===== Kịch bản cutscene =====
local SEQUENCES = {}

function SEQUENCES.FishIntro(info, h)
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	h.set(CFrame.lookAt(playerPos + toPlayer * 6 + right * 3 + UP * 5, surface))
	h.tween(CFrame.lookAt(surface + toPlayer * 14 + right * 6 + UP * 2, surface + UP * info.LeapHeight * 0.6), 0.9)
	if not h.wait(0.6) then
		return
	end
	CutsceneController.splash(surface, info.Color, 16)
	showTitle("⚠ CÁ " .. string.upper(info.RarityName) .. " XUẤT HIỆN!", info.Color, string.format("%s  •  Lv.%d", info.FishName, info.Level))
	fovPunch(10)
	if not h.wait(0.4) then
		return
	end
	h.tween(CFrame.lookAt(surface + toPlayer * 18 - right * 7 + UP * 6, surface + UP * info.LeapHeight * 0.5), 1.4)
	if not h.wait(1.4) then
		return
	end
	CutsceneController.splash(surface, info.Color, 20)
	fovPunch(8)
	h.tween(CFrame.lookAt(playerPos + toPlayer * 8 + UP * 6, surface), 0.7)
	h.wait(0.75)
end

function SEQUENCES.ShockNet(info, h)
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	playAnimation("ShockNet", h.cleanup)
	showTitle("LƯỚI ĐIỆN", Color3.fromRGB(120, 220, 255))
	h.set(CFrame.lookAt(playerPos + toPlayer * 5 + right * 2.5 + UP * 3, surface))
	if not h.wait(0.3) then
		return
	end
	local net = vfxPart(h.cleanup, {
		Size = Vector3.new(7, 0.3, 7),
		CFrame = CFrame.new(playerPos + UP * 2),
		Color = Color3.fromRGB(90, 200, 255),
		Material = Enum.Material.ForceField,
	})
	TweenService:Create(net, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { CFrame = CFrame.new(surface + UP * 0.5) * CFrame.Angles(0, math.rad(45), 0) }):Play()
	h.tween(CFrame.lookAt((playerPos + surface) / 2 + right * 14 + UP * 5, (playerPos + surface) / 2), 0.6)
	if not h.wait(0.6) then
		return
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 240, 120)
	light.Range = 30
	light.Brightness = 6
	light.Parent = net
	local bolts = {}
	for i = 1, 7 do
		bolts[i] = vfxPart(h.cleanup, {
			Size = Vector3.new(0.25, 0.25, 6 + math.random() * 4),
			CFrame = CFrame.new(surface + UP * (1 + math.random() * 3)) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			Color = Color3.fromRGB(255, 245, 140),
		})
	end
	h.tween(CFrame.lookAt(surface + toPlayer * 10 + UP * 4, surface + UP), 0.5)
	fovPunch(14)
	for flicker = 1, 7 do
		for _, bolt in bolts do
			bolt.Transparency = if flicker % 2 == 0 then 0.8 else 0
			bolt.CFrame = CFrame.new(surface + UP * (1 + math.random() * 3)) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		end
		if not h.wait(0.1) then
			return
		end
	end
	CutsceneController.splash(surface, Color3.fromRGB(255, 245, 140), 14)
	h.wait(0.2)
end

function SEQUENCES.SeaFury(info, h)
	local character, root = getCharacter()
	if not root then
		return
	end
	local playerPos = root.Position
	local _, toPlayer = frame(info)
	playAnimation("SeaFury", h.cleanup)
	showTitle("CUỒNG NỘ BIỂN CẢ", Color3.fromRGB(255, 130, 50), "+50% sát thương")

	-- Hào quang giữ lại suốt thời gian hiệu lực
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(255, 120, 40)
	highlight.OutlineColor = Color3.fromRGB(255, 60, 30)
	highlight.FillTransparency = 0.55
	highlight.Parent = character
	Debris:AddItem(highlight, info.Duration + (info.BuffDuration or 8))

	local aura = vfxPart(h.cleanup, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 2, 2),
		CFrame = CFrame.new(playerPos - UP * 2.8) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 110, 40),
		Transparency = 0.3,
	})
	TweenService:Create(aura, TweenInfo.new(1.6, Enum.EasingStyle.Quad), { Size = Vector3.new(14, 9, 9), CFrame = CFrame.new(playerPos + UP * 3) * CFrame.Angles(0, 0, math.rad(90)), Transparency = 0.85 }):Play()

	local start = os.clock()
	local baseAngle = math.atan2(-toPlayer.Z, -toPlayer.X)
	while h.alive() do
		local t = (os.clock() - start) / (info.Duration - 0.2)
		if t >= 1 then
			break
		end
		local angle = baseAngle + math.rad(-70 + 140 * t)
		local radius = 9 - t * 2
		camera.CFrame = CFrame.lookAt(playerPos + Vector3.new(math.cos(angle) * radius, 2 + t * 2, math.sin(angle) * radius), playerPos + UP * 1.5)
		RunService.RenderStepped:Wait()
	end
	fovPunch(10)
end

function SEQUENCES.Whirlpool(info, h)
	local playerPos, toPlayer, right = frame(info)
	local surface = info.Surface
	playAnimation("Whirlpool", h.cleanup)
	showTitle("XOÁY NƯỚC THẦN", Color3.fromRGB(80, 220, 255), "Tuyệt kỹ")
	h.set(CFrame.lookAt(surface + toPlayer * 20 + UP * 26, surface))

	local rings = {}
	for i, diameter in { 10, 17, 24 } do
		rings[i] = flatCylinder(h.cleanup, surface + UP * (0.15 * i), 2, Color3.fromRGB(40 + i * 40, 160 + i * 20, 255), Enum.Material.ForceField, 0.1)
		TweenService:Create(rings[i], TweenInfo.new(1.2, Enum.EasingStyle.Quad), { Size = Vector3.new(0.2, diameter, diameter) }):Play()
	end
	local spin = 0
	local connection = RunService.RenderStepped:Connect(function(dt)
		spin += dt * 4
		for i, ring in rings do
			ring.CFrame = CFrame.new(surface + UP * (0.15 * i)) * CFrame.Angles(0, spin * (if i % 2 == 0 then -1 else 1) * (1 + i * 0.3), math.rad(90))
		end
	end)
	table.insert(h.cleanup, function()
		connection:Disconnect()
	end)
	h.tween(CFrame.lookAt(surface + toPlayer * 24 + right * 8 + UP * 10, surface + UP * 2), 1.4)
	if not h.wait(1.4) then
		return
	end

	local column = vfxPart(h.cleanup, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 9, 9),
		CFrame = CFrame.new(surface) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(110, 200, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.25,
	})
	TweenService:Create(column, TweenInfo.new(0.8, Enum.EasingStyle.Quad), {
		Size = Vector3.new(45, 9, 9),
		CFrame = CFrame.new(surface + UP * 22.5) * CFrame.Angles(0, 0, math.rad(90)),
	}):Play()
	h.tween(CFrame.lookAt(surface + toPlayer * 30 + UP * 8, surface + UP * 22), 1.0)
	if not h.wait(1.2) then
		return
	end
	TweenService:Create(column, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = Vector3.new(1, 12, 12),
		CFrame = CFrame.new(surface) * CFrame.Angles(0, 0, math.rad(90)),
	}):Play()
	if not h.wait(0.35) then
		return
	end
	CutsceneController.splash(surface, Color3.fromRGB(200, 240, 255), 40)
	fovPunch(16)
	h.tween(CFrame.lookAt(playerPos + toPlayer * 8 + UP * 6, surface), 0.5)
	h.wait(0.6)
end

-- ===== Điều khiển =====
function CutsceneController:IsPlaying()
	return playing ~= nil
end

function CutsceneController:Stop()
	if not playing then
		return
	end
	local current = playing
	playing = nil
	for _, item in current.Cleanup do
		if typeof(item) == "Instance" then
			item:Destroy()
		elseif type(item) == "function" then
			pcall(item)
		end
	end
	letterbox(false)
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = 70
	local _, _, humanoid = getCharacter()
	if humanoid then
		camera.CameraSubject = humanoid
	end
	ctx.Gui.Visible = true
end

-- kind: "FishIntro" hoặc Id kỹ năng. info: { Surface, Duration, Color, FishName, Level, RarityName, LeapHeight }
function CutsceneController:Play(kind, info)
	local sequence = SEQUENCES[kind]
	if not sequence then
		return false
	end
	self:Stop()
	local token = {}
	local cleanup = {}
	playing = { Token = token, Cleanup = cleanup }

	local function alive()
		return playing ~= nil and playing.Token == token
	end
	local helpers = {
		cleanup = cleanup,
		alive = alive,
		wait = function(seconds)
			task.wait(seconds)
			return alive()
		end,
		set = function(cframe)
			camera.CFrame = cframe
		end,
		tween = function(cframe, seconds)
			TweenService:Create(camera, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = cframe }):Play()
		end,
	}

	ctx.Gui.Visible = false
	camera.CameraType = Enum.CameraType.Scriptable
	letterbox(true)
	task.spawn(function()
		local ok, err = pcall(sequence, info, helpers)
		if not ok then
			warn("[Cutscene] " .. tostring(err))
		end
		if alive() then
			self:Stop()
		end
	end)
	-- Chốt an toàn: không bao giờ kẹt camera quá lâu
	task.delay((info.Duration or 3) + 1.5, function()
		if alive() then
			self:Stop()
		end
	end)
	return true
end

function CutsceneController:Init(context)
	ctx = context
	local screen = UIKit.create("ScreenGui", {
		Name = "CutsceneGui",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 10,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	gui.Top = UIKit.create("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(1, 0), Parent = screen })
	gui.Bottom = UIKit.create("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), Parent = screen })
	gui.Title = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 42,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.84),
		Size = UDim2.new(1, 0, 0, 50),
		ZIndex = 2,
		Parent = screen,
	})
	gui.Subtitle = UIKit.label({
		Text = "",
		Font = Theme.FontBold,
		TextSize = 24,
		TextColor3 = Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.84, 4),
		Size = UDim2.new(1, 0, 0, 30),
		ZIndex = 2,
		Parent = screen,
	})
end

return CutsceneController
