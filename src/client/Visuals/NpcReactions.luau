-- NpcReactions: NPC (World/Characters — người khối, mọi Part neo cứng) phản ứng khi người chơi này đi ngang.
--   * Danh hiệu cao (>= Config.TitleNpc.RespectMin): quay về phía người chơi, cúi chào (hoặc chắp tay), thoại kính trọng.
--   * Danh hiệu thấp (<= ScornMax): liếc nhìn rồi quay đi, khoanh tay, lắc đầu, thoại khinh bỉ (hài hước).
--   * Ở giữa: quay nhìn, gật đầu.
-- Chỉ chạy phía client (người khác không thấy). Mỗi NPC có thời gian chờ, tối đa MAX_ACTIVE NPC cùng lúc.
-- Tư thế: đặt CFrame các Part theo nhóm (đầu / thân trên / tay) quanh khớp ảo rồi trả đúng CFrame gốc khi xong.
-- NPC đang câu (có dây câu) hoặc ngồi ghế chỉ xoay đầu, không xoay cả người. Tay đang cầm đồ thì không đổi tư thế tay.
-- ReduceEffects: không cử động, chỉ hiện bong bóng thoại.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local NpcFunRules = require(Shared.NpcFunRules)

local FXKit = require(script.Parent:WaitForChild("FXKit"))

local NpcReactions = {}

local RANGE = 10 -- stud
local COOLDOWN = 25 -- giây giữa 2 lần phản ứng của cùng một NPC
local MAX_ACTIVE = 3
local DURATION = 3.2
local LINES = { Respect = 8, Nod = 6, Scorn = 8 }
local rad = math.rad

-- Tư thế tay (cùng tham số với Characters.POSES: pitch, roll, bend, twist)
local ARMS = {
	Pray = { R = { 55, 0, 75, 32 }, L = { 55, 0, 75, -32 } },
	Crossed = { R = { 70, 0, 80, 35 }, L = { 70, 0, 80, -35 } },
}
local NOT_HELD = { Line = true, Bobber = true, BobberTop = true, StoolTop = true, StoolLeg = true }

local npcs = {} -- [Model] = true
local cooldown = {} -- [Model] = os.clock() được phản ứng lại
local active = {} -- [Model] = true
local activeCount = 0

local function isNpc(model)
	return model:IsA("Model")
		and not CollectionService:HasTag(model, NpcFunRules.Tag) -- Ông Tám có hoạt cảnh riêng (NpcFun)
		and model:FindFirstChild("RightArmUpper") ~= nil
		and model:FindFirstChild("Torso") ~= nil
		and model:FindFirstChild("Head") ~= nil
		and Players:GetPlayerFromCharacter(model) == nil
end

local function consider(instance)
	if instance:IsA("Humanoid") and instance.Parent and isNpc(instance.Parent) then
		npcs[instance.Parent] = true
	end
end

local function category(titleTier)
	if titleTier >= Config.TitleNpc.RespectMin then
		return "Respect"
	elseif titleTier <= Config.TitleNpc.ScornMax then
		return "Scorn"
	end
	return "Nod"
end

-- ===== Bong bóng thoại =====
local function bubble(head, text, kind)
	local gui = Instance.new("BillboardGui")
	gui.Name = "NpcBubble"
	gui.Size = UDim2.fromOffset(250, 54)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.6, 0)
	gui.MaxDistance = 40
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.Adornee = head
	local frame = Instance.new("TextLabel")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = if kind == "Respect"
		then Color3.fromRGB(255, 236, 170)
		elseif kind == "Scorn" then Color3.fromRGB(236, 226, 226)
		else Color3.fromRGB(250, 250, 250)
	frame.BackgroundTransparency = 0.05
	frame.TextColor3 = Color3.fromRGB(34, 28, 28)
	frame.Font = Enum.Font.GothamBold
	frame.TextScaled = true
	frame.TextWrapped = true
	frame.Text = text
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame
	local padding = Instance.new("UIPadding")
	for _, side in { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } do
		padding[side] = UDim.new(0, 6)
	end
	padding.Parent = frame
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 20
	limit.Parent = frame
	frame.Parent = gui
	gui.Parent = head
	task.delay(DURATION - 0.4, function()
		if gui.Parent then
			FXKit.tween(frame, 0.35, { BackgroundTransparency = 1, TextTransparency = 1 })
		end
	end)
	task.delay(DURATION, function()
		gui:Destroy()
	end)
end

-- ===== Khung xương ảo =====
local function armPose(torsoCF, side, angles)
	local pitch, roll, bend, twist = rad(angles[1]), rad(angles[2]), rad(angles[3]), rad(angles[4])
	local upperCF = torsoCF * CFrame.new(side * 1.5, 1, 0) * CFrame.Angles(pitch, twist, roll)
	local lowerCF = upperCF * CFrame.new(0, -1, 0) * CFrame.Angles(bend, 0, 0)
	return upperCF * CFrame.new(0, -0.5, 0), lowerCF * CFrame.new(0, -0.5, 0)
end

-- Gom Part của NPC theo nhóm, lưu CFrame gốc (gọi lúc NPC đang ở tư thế gốc)
local function buildRig(model)
	local root, torso, head = model:FindFirstChild("HumanoidRootPart"), model.Torso, model.Head
	if not (root and torso:IsA("BasePart") and head:IsA("BasePart")) then
		return nil
	end
	local rig = {
		Model = model,
		Root = root.CFrame,
		Torso = torso.CFrame,
		Hip = torso.CFrame * CFrame.new(0, -1, 0),
		Neck = torso.CFrame * CFrame.new(0, 1, 0),
		Parts = {},
		CanTurn = true,
		ArmsFree = true,
	}
	local hands = {}
	for _, side in { -1, 1 } do
		local name = if side > 0 then "RightArmLower" else "LeftArmLower"
		local lower = model:FindFirstChild(name)
		if lower and lower:IsA("BasePart") then
			hands[side] = (lower.CFrame * CFrame.new(0, -0.5, 0)).Position
		end
	end
	local headSpace = head.CFrame
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or part == root then
			continue
		end
		local name = part.Name
		local kind
		if NOT_HELD[name] then
			kind = "Fixed"
			rig.CanTurn = false
		elseif name:match("^%a+ArmUpper$") or name:match("^%a+ArmLower$") then
			kind = name:match("^(%a+)Arm") -- "Right" | "Left"
		else
			local rel = headSpace:PointToObjectSpace(part.Position)
			if math.abs(rel.X) < 1.9 and math.abs(rel.Z) < 1.9 and rel.Y > -0.9 and rel.Y < 2.6 then
				kind = "Head"
			elseif rig.Torso:PointToObjectSpace(part.Position).Y > -1.1 then
				kind = "Upper"
			else
				kind = "Lower"
			end
			-- Đồ cầm tay (cần câu, mic, điện thoại...) sát bàn tay: giữ tay như cũ
			for _, hand in hands do
				if kind ~= "Head" and (part.Position - hand).Magnitude < 1.3 and name ~= "Torso" then
					rig.ArmsFree = false
				end
			end
		end
		table.insert(rig.Parts, { Part = part, Orig = part.CFrame, Kind = kind })
	end
	return rig
end

-- Đặt tư thế: yaw (cả người), headYaw/headPitch, bow (cúi ở hông), armBlend 0..1 về `arms`
local function pose(rig, s, arms)
	local body = rig.Root * CFrame.Angles(0, s.Yaw, 0) * rig.Root:Inverse()
	local bow = rig.Hip * CFrame.Angles(-s.Bow, 0, 0) * rig.Hip:Inverse()
	local neck = rig.Neck * CFrame.Angles(s.HeadPitch, s.HeadYaw, 0) * rig.Neck:Inverse()
	local armTargets = {}
	if arms and rig.ArmsFree and s.ArmBlend > 0 then
		for _, side in { 1, -1 } do
			local upper, lower = armPose(rig.Torso, side, if side > 0 then arms.R else arms.L)
			local prefix = if side > 0 then "Right" else "Left"
			armTargets[prefix .. "ArmUpper"] = upper
			armTargets[prefix .. "ArmLower"] = lower
		end
	end
	local parts, frames = {}, {}
	for _, entry in rig.Parts do
		local cf = entry.Orig
		local kind = entry.Kind
		if kind == "Head" then
			cf = body * bow * neck * cf
		elseif kind == "Upper" then
			cf = body * bow * cf
		elseif kind == "Right" or kind == "Left" then
			local target = armTargets[entry.Part.Name]
			if target then
				cf = cf:Lerp(target, s.ArmBlend)
			end
			cf = body * bow * cf
		elseif kind == "Lower" then
			cf = body * cf
		end
		table.insert(parts, entry.Part)
		table.insert(frames, cf)
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function restore(rig)
	local parts, frames = {}, {}
	for _, entry in rig.Parts do
		if entry.Part.Parent then
			table.insert(parts, entry.Part)
			table.insert(frames, entry.Orig)
		end
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Góc (radian, quanh trục Y của NPC) để nhìn về điểm `target`
local function angleTo(rig, target)
	local rel = rig.Root:PointToObjectSpace(target)
	return math.atan2(-rel.X, -rel.Z)
end

local function wrap(angle)
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function ease(t)
	return FXKit.smooth(math.clamp(t, 0, 1))
end

-- Đường cong tư thế theo thời gian (0..DURATION)
local function curve(kind, rig, look, t)
	local s = { Yaw = 0, HeadYaw = 0, HeadPitch = 0, Bow = 0, ArmBlend = 0 }
	local turnIn, turnOut = ease(t / 0.45), 1 - ease((t - (DURATION - 0.6)) / 0.6)
	local turn = math.min(turnIn, turnOut)
	local bodyShare = if rig.CanTurn then math.clamp(look, -rad(70), rad(70)) else 0
	local headShare = math.clamp(look - bodyShare, -rad(55), rad(55))
	if kind == "Scorn" then
		-- Liếc nhìn rồi quay đi, khoanh tay, lắc đầu
		local away = ease((t - 0.7) / 0.5)
		local glance = turn * (1 - away)
		s.Yaw = bodyShare * glance - (if rig.CanTurn then math.sign(look) * rad(35) else 0) * away * turnOut
		s.HeadYaw = headShare * glance - math.sign(look) * rad(30) * away * turnOut
		s.HeadYaw += math.sin(t * 14) * rad(14) * math.clamp((t - 1.2) / 0.3, 0, 1) * turnOut
		s.HeadPitch = rad(-8) * away * turnOut -- hếch mặt lên
		s.ArmBlend = ease((t - 0.6) / 0.4) * turnOut
	else
		s.Yaw = bodyShare * turn
		s.HeadYaw = headShare * turn
		if kind == "Respect" then
			local bowT = math.min(ease((t - 0.5) / 0.4), 1 - ease((t - 1.7) / 0.5))
			s.Bow = (if rig.CanTurn then rad(30) else 0) * bowT -- đang câu: chỉ cúi đầu, không lệch dây câu
			s.HeadPitch = rad(15) * bowT
			s.ArmBlend = ease((t - 0.4) / 0.4) * turnOut
		else
			s.HeadPitch = math.max(0, math.sin((t - 0.5) * 9))
				* rad(18)
				* (if t > 0.5 and t < 1.9 then 1 else 0)
		end
	end
	return s
end

local function react(model, root, kind)
	active[model] = true
	activeCount += 1
	cooldown[model] = os.clock() + COOLDOWN
	local head = model:FindFirstChild("Head")
	if head then
		bubble(head, Locale.T("World.Npc" .. kind .. math.random(1, LINES[kind])), kind)
	end
	local rig = not FXKit.reducedMotion() and buildRig(model)
	local arms = if kind == "Respect" then ARMS.Pray elseif kind == "Scorn" then ARMS.Crossed else nil
	if not rig then
		task.delay(DURATION, function()
			active[model] = nil
			activeCount -= 1
		end)
		return
	end
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if not model.Parent or t >= DURATION then
			connection:Disconnect()
			if model.Parent then
				restore(rig)
			end
			active[model] = nil
			activeCount -= 1
			return
		end
		local look = wrap(angleTo(rig, root.Position))
		pose(rig, curve(kind, rig, look, t), arms)
	end)
end

local function scan()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or activeCount >= MAX_ACTIVE then
		return
	end
	-- Chỉ khi đang đi (không phản ứng với người đứng yên một chỗ)
	if Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude < 2 then
		return
	end
	local now = os.clock()
	local best, bestDistance = nil, RANGE
	for model in npcs do
		if not model.Parent then
			npcs[model] = nil
			continue
		end
		if active[model] or (cooldown[model] or 0) > now then
			continue
		end
		local npcRoot = model:FindFirstChild("HumanoidRootPart")
		local distance = npcRoot and (npcRoot.Position - root.Position).Magnitude
		if distance and distance < bestDistance then
			best, bestDistance = model, distance
		end
	end
	if best then
		react(best, root, category(Players.LocalPlayer:GetAttribute("TitleTier") or 0))
	end
end

function NpcReactions.start()
	for _, instance in workspace:GetDescendants() do
		consider(instance)
	end
	workspace.DescendantAdded:Connect(consider)
	task.spawn(function()
		while true do
			task.wait(0.4)
			scan()
		end
	end)
end

return NpcReactions
