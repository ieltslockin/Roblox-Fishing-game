-- ProceduralAnim (HÌNH ẢNH — phần của phiên đồ họa): hoạt ảnh nhân vật THỦ TỤC cho người chơi phía client.
-- Không cần upload animation: mỗi khung (RunService.Stepped, chạy SAU Animator) ghi đè/hòa trộn Motor6D.Transform.
--
-- LƯU Ý: Motor6D.Transform đổi trên client KHÔNG được sao chép sang server / người chơi khác.
-- Vì vậy mỗi client tự dựng tư thế cho MỌI nhân vật nó thấy: rig chính (người chơi này) dùng API cấp module,
-- nhân vật người chơi khác có rig riêng qua ProceduralAnim.rigFor(character) (CharacterActivities điều khiển
-- bằng attribute được sao chép). Hoặc upload animation trong Studio rồi dán AnimationId vào ANIMATION_IDS
-- trong CharacterFX (track chạy qua Animator thì được sao chép).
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
--   rLegTwist / lLegTwist: xoay đùi quanh trục dọc (sau khi dạng) — dùng cho thế ngồi kiết già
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
	"rLegTwist",
	"rKnee",
	"lLegFwd",
	"lLegOut",
	"lLegTwist",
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

-- Mỗi nhân vật một Rig: { Character, Humanoid, IsR15, Joints, Written, Clip, State, Transition, Current, Weight }
-- localRig = nhân vật của người chơi này (API cấp module); others = nhân vật người chơi khác (CharacterActivities)
local Rig = {}
Rig.__index = Rig
local localRig = nil
local others = {} -- [character] = Rig
local characterCallbacks = {}
local started = false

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
		return CFrame.Angles(rad(p.rLegFwd), rad(p.rLegTwist), rad(p.rLegOut))
	elseif key == "lHip" then
		return CFrame.Angles(rad(p.lLegFwd), rad(-p.lLegTwist), rad(-p.lLegOut))
	elseif key == "rKnee" then
		return CFrame.Angles(rad(-p.rKnee), 0, 0)
	elseif key == "lKnee" then
		return CFrame.Angles(rad(-p.lKnee), 0, 0)
	end
	return CFrame.identity
end

ProceduralAnim.jointCFrame = jointCFrame -- để kiểm thử

local function scanJoints(character, isR15)
	local names = if isR15 then JOINTS_R15 else JOINTS_R6
	local joints = {}
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") then
			local key = names[descendant.Name]
			if key and not joints[key] then
				local rot = descendant.C0.Rotation
				joints[key] = { Key = key, Motor = descendant, Rot = rot, RotInv = rot:Inverse() }
			end
		end
	end
	return joints
end

-- ===== Rig =====
local function newRig(character, humanoid)
	local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local self = setmetatable({
		Character = character,
		Humanoid = humanoid,
		IsR15 = isR15,
		Joints = scanJoints(character, isR15),
		Written = {},
		Clip = nil, -- { Duration, Keys, Events, Shake, Start, From, Fired }
		State = nil, -- { Name, Fn, Start }
		Transition = nil, -- { From, Start, Duration }
		Current = emptyPose(),
		Weight = 0,
	}, Rig)
	-- Motor6D có thể được tạo sau (nạp ngoại hình): quét lại khi có khớp mới
	self.Connection = character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("Motor6D") then
			self.Joints = scanJoints(character, isR15)
		end
	end)
	return self
end

function Rig:restore()
	for joint, written in self.Written do
		if joint.Motor.Parent and joint.Motor.Transform == written then
			joint.Motor.Transform = CFrame.identity
		end
	end
	table.clear(self.Written)
end

-- Chỉ ghi lớp cộng thêm lên tư thế Animator của khung này
function Rig:writeOverlay(overlay)
	local written = self.Written
	local isR15 = self.IsR15
	for key, joint in self.Joints do
		local motor = joint.Motor
		if motor.Parent then
			local base = motor.Transform
			if written[joint] and base == written[joint] then
				base = CFrame.identity
			end
			local final = base * (joint.RotInv * jointCFrame(key, overlay, isR15) * joint.Rot)
			motor.Transform = final
			written[joint] = final
		end
	end
end

-- Lớp cộng thêm: fn(dt) -> tư thế (các góc CỘNG vào tư thế hiện tại) hoặc nil. nil = bỏ lớp.
function Rig:setOverlay(fn)
	self.Overlay = fn
end

function Rig:destroy()
	self:restore()
	if self.Connection then
		self.Connection:Disconnect()
		self.Connection = nil
	end
	self.Clip = nil
	self.State = nil
	self.Transition = nil
	if others[self.Character] == self then
		others[self.Character] = nil
	end
end

function Rig:step(dt)
	local humanoid = self.Humanoid
	if not humanoid.Parent or humanoid.Health <= 0 then
		return
	end
	-- Lớp cộng thêm (MovementFX: nghiêng khi chạy / rẽ, nhún bước, co giãn khi nhảy) chồng lên mọi thứ
	local overlay = self.Overlay and self.Overlay(dt)
	if overlay then
		overlay = copyPose(overlay)
	end
	self.CurrentOverlay = overlay
	if not self.Clip and not self.State and not self.Transition and self.Weight == 0 then
		if overlay then
			self:writeOverlay(overlay)
		elseif next(self.Written) then
			self:restore()
		end
		return -- rảnh: không ghi gì, để Animator toàn quyền
	end
	local now = os.clock()
	local clip = self.Clip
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

	local state = self.State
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
			self.Transition =
				{ From = sampleClip(clip, clip.Duration), Start = now, Duration = clip.Out or 0.25 }
			self.Clip = nil
		end
	end
	local transition = self.Transition
	if not target and transition then
		local a = (now - transition.Start) / transition.Duration
		if a < 1 then
			a = EASING.inout(a)
			target = lerpPose(transition.From, statePose or NEUTRAL, a)
			targetWeight = if statePose then 1 else 1 - a
		else
			self.Transition = nil
		end
	end
	if not target then
		target = statePose or NEUTRAL
		targetWeight = if statePose then 1 else 0
	end

	-- Làm mượt: tư thế bám theo mục tiêu rất nhanh, trọng số hòa trộn chậm hơn một chút
	local current = self.Current
	local poseRate = 1 - math.exp(-28 * dt)
	for _, field in FIELDS do
		local value = current[field]
		current[field] = value + ((target[field] or 0) - value) * poseRate
	end
	local weightRate = if targetWeight > self.Weight then 22 else 12
	self.Weight += (targetWeight - self.Weight) * (1 - math.exp(-weightRate * dt))
	if targetWeight <= 0 and self.Weight < 0.002 then
		self.Weight = 0
		if overlay then
			self:writeOverlay(overlay)
		else
			self:restore()
		end
		return
	end

	local isR15 = self.IsR15
	local written = self.Written
	local weight = self.Weight
	for key, joint in self.Joints do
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
			if overlay then
				final *= joint.RotInv * jointCFrame(key, overlay, isR15) * joint.Rot
			end
			motor.Transform = final
			written[joint] = final
		end
	end
end

-- clip = { Duration = giây, Keys = { { t = giây, pose = {...}, ease = "inout" | "in" | "out" | "back" | "linear" } },
--          Events = { { t = giây, fn = function } }, Shake = độ rung (độ), Out = giây hòa về trạng thái sau clip }
function Rig:play(newClip)
	local c = table.clone(newClip)
	c.Start = os.clock()
	c.From = copyPose(self.Current)
	c.Fired = {}
	self.Clip = c
	self.Transition = nil
end

function Rig:stopClip()
	if self.Clip then
		self.Transition = { From = copyPose(self.Current), Start = os.clock(), Duration = 0.2 }
		self.Clip = nil
	end
end

-- Trạng thái lặp: fn(t) -> pose. Gọi với fn = nil để bỏ.
function Rig:setState(name, fn)
	if fn then
		if self.State and self.State.Name == name then
			self.State.Fn = fn
			return
		end
		self.State = { Name = name, Fn = fn, Start = os.clock() }
	else
		self.State = nil
	end
end

-- Bỏ trạng thái (chỉ khi đúng tên, nếu có truyền tên)
function Rig:clearState(name)
	if self.State and (name == nil or self.State.Name == name) then
		self.State = nil
		if not self.Clip then
			self.Transition = { From = copyPose(self.Current), Start = os.clock(), Duration = 0.3 }
		end
	end
end

-- Động học thuận: CFrame của `partName` trong hệ trục HumanoidRootPart khi nhân vật ở tư thế `pose`
-- (trọng số 1, các khớp khác đứng thẳng). Dùng để đặt đạo cụ khớp đúng vị trí tay/chân với mọi kích cỡ rig.
function Rig:solve(pose, partName)
	local character = self.Character
	local target = character:FindFirstChild(partName)
	local root = self.Humanoid.RootPart or character:FindFirstChild("HumanoidRootPart")
	if not target or not root then
		return nil
	end
	local byPart1, jointOf = {}, {}
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") and descendant.Part1 then
			byPart1[descendant.Part1] = descendant
		end
	end
	for _, joint in self.Joints do
		jointOf[joint.Motor] = joint
	end
	local full = copyPose(pose)
	local chain = {}
	local part = target
	while part and part ~= root and #chain < 12 do
		local motor = byPart1[part]
		if not motor then
			return nil
		end
		table.insert(chain, 1, motor)
		part = motor.Part0
	end
	if part ~= root then
		return nil
	end
	local cf = CFrame.identity
	for _, motor in chain do
		local joint = jointOf[motor]
		local transform = if joint
			then joint.RotInv * jointCFrame(joint.Key, full, self.IsR15) * joint.Rot
			else CFrame.identity
		cf = cf * motor.C0 * transform * motor.C1:Inverse()
	end
	return cf
end

-- ===== Gắn nhân vật =====
local function bindCharacter(character)
	if localRig then
		localRig:destroy()
		localRig = nil
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or player.Character ~= character then
		return
	end
	if others[character] then
		others[character]:destroy()
	end
	localRig = newRig(character, humanoid)
	for _, callback in characterCallbacks do
		task.spawn(callback, character)
	end
end

local function stepAll(dt)
	if localRig then
		localRig:step(dt)
	end
	for character, rig in others do
		if character.Parent then
			rig:step(dt)
		else
			rig:destroy()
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
		stepAll(math.min(dt, 0.1))
	end)
end

-- Rig của một nhân vật bất kỳ (của mình: rig chính; người chơi khác: tạo khi cần). nil nếu chưa có Humanoid.
function ProceduralAnim.rigFor(character)
	if not character then
		return nil
	end
	if localRig and localRig.Character == character then
		return localRig
	end
	if character == player.Character then
		return nil -- rig chính đang được gắn
	end
	local rig = others[character]
	if rig then
		return rig
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	rig = newRig(character, humanoid)
	others[character] = rig
	return rig
end

-- Bỏ rig của người chơi khác (trả khớp về cho Animator)
function ProceduralAnim.release(character)
	local rig = others[character]
	if rig then
		rig:destroy()
	end
end

function ProceduralAnim.play(newClip)
	if localRig then
		localRig:play(newClip)
	end
end

function ProceduralAnim.stopClip()
	if localRig then
		localRig:stopClip()
	end
end

function ProceduralAnim.setState(name, fn)
	if localRig then
		localRig:setState(name, fn)
	end
end

function ProceduralAnim.clearState(name)
	if localRig then
		localRig:clearState(name)
	end
end

function ProceduralAnim.stateName()
	return localRig and localRig.State and localRig.State.Name
end

function ProceduralAnim.isPlayingClip()
	return localRig ~= nil and localRig.Clip ~= nil
end

function ProceduralAnim.isR15()
	return localRig ~= nil and localRig.IsR15
end

function ProceduralAnim.character()
	return localRig and localRig.Character
end

function ProceduralAnim.humanoid()
	return localRig and localRig.Humanoid
end

function ProceduralAnim.onCharacterChanged(callback)
	table.insert(characterCallbacks, callback)
end

return ProceduralAnim
