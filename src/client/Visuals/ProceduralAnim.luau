-- ProceduralAnim (HÌNH ẢNH — phần của phiên đồ họa): hoạt ảnh nhân vật THỦ TỤC cho người chơi phía client.
-- Không cần upload animation: mỗi khung (RunService.Stepped, chạy SAU Animator) ghi đè/hòa trộn Motor6D.Transform.
--
-- LƯU Ý: Motor6D.Transform đổi trên client KHÔNG được sao chép sang server / người chơi khác.
-- Người chơi khác chỉ thấy tư thế mặc định. Muốn mọi người cùng thấy: upload animation trong Studio rồi dán
-- AnimationId vào bảng ANIMATION_IDS trong CharacterFX (track chạy qua Animator thì được sao chép).
--
-- Mô tả tư thế bằng các góc "ngữ nghĩa" (độ), giống nhau cho R15 và R6:
--   rArmFwd / lArmFwd   : giơ tay ra trước (90 = ngang vai, 180 = thẳng lên trời, âm = vung ra sau)
--   rArmOut / lArmOut   : dang tay sang ngang (âm = khép vào trước ngực)
--   rArmTwist / lArmTwist: xoay cánh tay quanh trục của nó
--   rElbow / lElbow     : gập khuỷu (chỉ R15; R6 cộng một nửa vào rArmFwd cho gần giống)
--   torsoBend           : cúi người tới trước (âm = ngả ra sau)
--   torsoTurn           : xoay người sang trái;  torsoSide: nghiêng người sang phải
--   neckNod             : cúi đầu (âm = ngẩng);  neckTurn: quay đầu sang trái;  neckTilt: nghiêng đầu sang phải
--   rLegFwd / lLegFwd   : đưa chân ra trước;  rLegOut / lLegOut: dạng chân;  rKnee / lKnee: gập gối (chỉ R15)
--   rootDrop            : hạ thấp cả người (stud, âm = bật lên);  rootBend/rootSide/rootTurn: nghiêng/xoay cả người
--   rootShift           : dịch cả người sang phải (stud)
-- Góc được đổi thành phép quay trong hệ trục của Part0 rồi "liên hợp" với C0 (T = C0rot⁻¹ · R · C0rot), nên
-- không phụ thuộc trục khớp R6 (C0 xoay 90°) hay R15 (C0 không xoay).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ProceduralAnim = {}

local FIELDS = {
	"rArmFwd",
	"rArmOut",
	"rArmTwist",
	"rElbow",
	"lArmFwd",
	"lArmOut",
	"lArmTwist",
	"lElbow",
	"torsoBend",
	"torsoTurn",
	"torsoSide",
	"neckNod",
	"neckTurn",
	"neckTilt",
	"rLegFwd",
	"rLegOut",
	"rKnee",
	"lLegFwd",
	"lLegOut",
	"lKnee",
	"rootDrop",
	"rootBend",
	"rootSide",
	"rootTurn",
	"rootShift",
}

local JOINTS_R15 = {
	RightShoulder = "rShoulder",
	LeftShoulder = "lShoulder",
	RightElbow = "rElbow",
	LeftElbow = "lElbow",
	Neck = "neck",
	Waist = "waist",
	Root = "root",
	RightHip = "rHip",
	LeftHip = "lHip",
	RightKnee = "rKnee",
	LeftKnee = "lKnee",
}

local JOINTS_R6 = {
	["Right Shoulder"] = "rShoulder",
	["Left Shoulder"] = "lShoulder",
	Neck = "neck",
	RootJoint = "root",
	["Right Hip"] = "rHip",
	["Left Hip"] = "lHip",
}

local rad = math.rad
local player = Players.LocalPlayer

local rig = nil -- { Character, Humanoid, IsR15, Joints = { [key] = { Motor, Rot, RotInv } }, Written = {} }
local clip = nil -- { Duration, Keys, Events, Shake, Start, From, Fired }
local state = nil -- { Name, Fn, Start }
local transition = nil -- { From, Start, Duration }
local current = {}
local weight = 0
local characterCallbacks = {}
local started = false

for _, field in FIELDS do
	current[field] = 0
end

-- ===== Tư thế =====
local function emptyPose()
	local pose = {}
	for _, field in FIELDS do
		pose[field] = 0
	end
	return pose
end

local NEUTRAL = emptyPose()

local function copyPose(pose)
	local result = {}
	for _, field in FIELDS do
		result[field] = pose[field] or 0
	end
	return result
end

local function lerpPose(a, b, t)
	local result = {}
	for _, field in FIELDS do
		local va = a[field] or 0
		result[field] = va + ((b[field] or 0) - va) * t
	end
	return result
end

ProceduralAnim.FIELDS = FIELDS
ProceduralAnim.copy = copyPose
ProceduralAnim.lerp = lerpPose

-- Cộng thêm các giá trị (dùng cho trạng thái lặp: tư thế gốc + dao động)
function ProceduralAnim.add(base, extra)
	local result = copyPose(base)
	for field, value in extra do
		result[field] = (result[field] or 0) + value
	end
	return result
end

local EASING = {
	linear = function(t)
		return t
	end,
	["in"] = function(t)
		return t * t * t
	end,
	out = function(t)
		local u = 1 - t
		return 1 - u * u * u
	end,
	inout = function(t)
		return t * t * (3 - 2 * t)
	end,
	back = function(t)
		local c = 1.7
		local u = t - 1
		return 1 + (c + 1) * u * u * u + c * u * u
	end,
}

local function sampleClip(c, t)
	local prevT, prevPose = 0, c.From
	for _, key in c.Keys do
		if t <= key.t then
			local span = key.t - prevT
			local a = if span > 0 then math.clamp((t - prevT) / span, 0, 1) else 1
			a = (EASING[key.ease or "inout"] or EASING.inout)(a)
			return lerpPose(prevPose, key.pose, a)
		end
		prevT, prevPose = key.t, key.pose
	end
	return copyPose(prevPose)
end

-- ===== Khớp =====
local function jointCFrame(key, p, isR15)
	if key == "rShoulder" then
		local fwd = p.rArmFwd + (if isR15 then 0 else p.rElbow * 0.5)
		return CFrame.Angles(rad(fwd), rad(p.rArmTwist), rad(p.rArmOut))
	elseif key == "lShoulder" then
		local fwd = p.lArmFwd + (if isR15 then 0 else p.lElbow * 0.5)
		return CFrame.Angles(rad(fwd), rad(-p.lArmTwist), rad(-p.lArmOut))
	elseif key == "rElbow" then
		return CFrame.Angles(rad(p.rElbow), 0, 0)
	elseif key == "lElbow" then
		return CFrame.Angles(rad(p.lElbow), 0, 0)
	elseif key == "neck" then
		return CFrame.Angles(rad(-p.neckNod), rad(p.neckTurn), rad(-p.neckTilt))
	elseif key == "waist" then
		return CFrame.Angles(rad(-p.torsoBend), rad(p.torsoTurn), rad(-p.torsoSide))
	elseif key == "root" then
		local drop = p.rootDrop
		if not isR15 and drop > 0 and (p.rLegFwd + p.lLegFwd) * 0.5 < 60 then
			drop *= 0.35 -- R6 không gập gối được: hạ ít để chân không lún xuống sàn
		end
		local cf = CFrame.new(p.rootShift, -drop, 0)
			* CFrame.Angles(rad(-p.rootBend), rad(p.rootTurn), rad(-p.rootSide))
		if not isR15 then
			cf *= CFrame.Angles(rad(-p.torsoBend), rad(p.torsoTurn), rad(-p.torsoSide))
		end
		return cf
	elseif key == "rHip" then
		return CFrame.Angles(rad(p.rLegFwd), 0, rad(p.rLegOut))
	elseif key == "lHip" then
		return CFrame.Angles(rad(p.lLegFwd), 0, rad(-p.lLegOut))
	elseif key == "rKnee" then
		return CFrame.Angles(rad(-p.rKnee), 0, 0)
	elseif key == "lKnee" then
		return CFrame.Angles(rad(-p.lKnee), 0, 0)
	end
	return CFrame.identity
end

ProceduralAnim.jointCFrame = jointCFrame -- để kiểm thử

local function restoreAll()
	if not rig then
		return
	end
	for joint, written in rig.Written do
		if joint.Motor.Parent and joint.Motor.Transform == written then
			joint.Motor.Transform = CFrame.identity
		end
	end
	table.clear(rig.Written)
end

local function scanJoints(character, isR15)
	local names = if isR15 then JOINTS_R15 else JOINTS_R6
	local joints = {}
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") then
			local key = names[descendant.Name]
			if key and not joints[key] then
				local rot = descendant.C0.Rotation
				joints[key] = { Motor = descendant, Rot = rot, RotInv = rot:Inverse() }
			end
		end
	end
	return joints
end

local function bindCharacter(character)
	restoreAll()
	clip = nil
	state = nil
	transition = nil
	weight = 0
	current = emptyPose()
	rig = nil
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or player.Character ~= character then
		return
	end
	local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	rig = {
		Character = character,
		Humanoid = humanoid,
		IsR15 = isR15,
		Joints = scanJoints(character, isR15),
		Written = {},
	}
	-- Motor6D có thể được tạo sau (nạp ngoại hình): quét lại khi có khớp mới
	character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("Motor6D") and rig and rig.Character == character then
			rig.Joints = scanJoints(character, isR15)
		end
	end)
	for _, callback in characterCallbacks do
		task.spawn(callback, character)
	end
end

local function step(dt)
	if not rig or not rig.Humanoid.Parent or rig.Humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	local target, targetWeight

	-- Sự kiện trong clip (ví dụ: lúc buông tay ném mồi)
	if clip and clip.Events then
		local t = now - clip.Start
		for index, event in clip.Events do
			if not clip.Fired[index] and t >= event.t then
				clip.Fired[index] = true
				task.spawn(event.fn)
			end
		end
	end

	local statePose = state and state.Fn(now - state.Start)
	if clip then
		local t = now - clip.Start
		if t < clip.Duration then
			target = sampleClip(clip, t)
			if clip.Shake and clip.Shake > 0 then
				local s = clip.Shake
				target.torsoBend += math.sin(t * 41) * s
				target.torsoSide += math.sin(t * 37 + 1) * s * 0.6
				target.rArmFwd += math.sin(t * 45 + 2) * s
				target.lArmFwd += math.sin(t * 43 + 3) * s
			end
			targetWeight = 1
		else
			transition = { From = sampleClip(clip, clip.Duration), Start = now, Duration = clip.Out or 0.25 }
			clip = nil
		end
	end
	if not target and transition then
		local a = (now - transition.Start) / transition.Duration
		if a < 1 then
			a = EASING.inout(a)
			target = lerpPose(transition.From, statePose or NEUTRAL, a)
			targetWeight = if statePose then 1 else 1 - a
		else
			transition = nil
		end
	end
	if not target then
		target = statePose or NEUTRAL
		targetWeight = if statePose then 1 else 0
	end

	-- Làm mượt: tư thế bám theo mục tiêu rất nhanh, trọng số hòa trộn chậm hơn một chút
	local poseRate = 1 - math.exp(-28 * dt)
	for _, field in FIELDS do
		local value = current[field]
		current[field] = value + ((target[field] or 0) - value) * poseRate
	end
	local weightRate = if targetWeight > weight then 22 else 12
	weight += (targetWeight - weight) * (1 - math.exp(-weightRate * dt))
	if targetWeight <= 0 and weight < 0.002 then
		weight = 0
		restoreAll()
		return
	end

	local isR15 = rig.IsR15
	local written = rig.Written
	for key, joint in rig.Joints do
		local motor = joint.Motor
		if motor.Parent then
			local pose = jointCFrame(key, current, isR15)
			local goal = joint.RotInv * pose * joint.Rot
			local base = motor.Transform
			-- Khớp không được Animator ghi trong khung này: coi tư thế gốc là đứng thẳng
			if written[joint] and base == written[joint] then
				base = CFrame.identity
			end
			local final = base:Lerp(goal, weight)
			motor.Transform = final
			written[joint] = final
		end
	end
end

-- ===== API =====
function ProceduralAnim.start()
	if started then
		return
	end
	started = true
	player.CharacterAdded:Connect(bindCharacter)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end
	RunService.Stepped:Connect(function(_, dt)
		step(math.min(dt, 0.1))
	end)
end

-- clip = { Duration = giây, Keys = { { t = giây, pose = {...}, ease = "inout" | "in" | "out" | "back" | "linear" } },
--          Events = { { t = giây, fn = function } }, Shake = độ rung (độ), Out = giây hòa về trạng thái sau clip }
function ProceduralAnim.play(newClip)
	if not rig then
		return
	end
	local c = table.clone(newClip)
	c.Start = os.clock()
	c.From = copyPose(current)
	c.Fired = {}
	clip = c
	transition = nil
end

function ProceduralAnim.stopClip()
	if clip then
		transition = { From = copyPose(current), Start = os.clock(), Duration = 0.2 }
		clip = nil
	end
end

-- Trạng thái lặp: fn(t) -> pose. Gọi với fn = nil để bỏ.
function ProceduralAnim.setState(name, fn)
	if fn then
		if state and state.Name == name then
			state.Fn = fn
			return
		end
		state = { Name = name, Fn = fn, Start = os.clock() }
	else
		state = nil
	end
end

-- Bỏ trạng thái (chỉ khi đúng tên, nếu có truyền tên)
function ProceduralAnim.clearState(name)
	if state and (name == nil or state.Name == name) then
		state = nil
		if not clip then
			transition = { From = copyPose(current), Start = os.clock(), Duration = 0.3 }
		end
	end
end

function ProceduralAnim.stateName()
	return state and state.Name
end

function ProceduralAnim.isPlayingClip()
	return clip ~= nil
end

function ProceduralAnim.isR15()
	return rig ~= nil and rig.IsR15
end

function ProceduralAnim.character()
	return rig and rig.Character
end

function ProceduralAnim.humanoid()
	return rig and rig.Humanoid
end

function ProceduralAnim.onCharacterChanged(callback)
	table.insert(characterCallbacks, callback)
end

return ProceduralAnim
