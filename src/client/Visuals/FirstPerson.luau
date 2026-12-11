-- FirstPerson (HÌNH ẢNH — phiên đồ họa): góc nhìn thứ nhất tạm thời cho các thao tác cận cảnh
-- (rải mồi nền, gắn mồi vào móc). Camera đặt ngang mắt, chỉ hiện hai tay (và đồ cầm tay), ẩn đầu / thân / phụ kiện.
--   FirstPerson.enter(lookFn)   bật (hoặc giữ) góc thứ nhất; lookFn() trả về điểm cần nhìn (Vector3)
--   FirstPerson.setLook(lookFn) đổi điểm nhìn khi đang bật
--   FirstPerson.release(delay)  sau `delay` giây thì trả camera về góc thứ ba mượt mà (bật lại trước đó thì hủy)
--   FirstPerson.cancel()        cắt về camera thường ngay (cá cắn, thả câu, vào giao tranh...)
-- Không chặn điều khiển. Không bật nếu camera đang do cutscene điều khiển.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FirstPerson = {}

local player = Players.LocalPlayer
local BIND = "CharacterFX_FirstPerson"
local BLEND_IN = 0.22
local BLEND_OUT = 0.35

local state = nil -- { SavedCFrame, SavedType, Look, Current, Started, ReleaseToken, Returning }
local token = 0

local ARM_NAMES = {
	LeftUpperArm = true,
	LeftLowerArm = true,
	LeftHand = true,
	RightUpperArm = true,
	RightLowerArm = true,
	RightHand = true,
	["Left Arm"] = true,
	["Right Arm"] = true,
}

local function camera()
	return workspace.CurrentCamera
end

local function head()
	local character = player.Character
	return character and character:FindFirstChild("Head")
end

-- Hiện tay + đồ cầm tay (FPVisible), ẩn phần còn lại (chạy sau camera module mỗi khung hình)
local function applyVisibility(visibleArms)
	local character = player.Character
	if not character then
		return
	end
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			local show = ARM_NAMES[descendant.Name] == true or descendant:GetAttribute("FPVisible") == true
			if visibleArms then
				descendant.LocalTransparencyModifier = if show then 0 else 1
			else
				descendant.LocalTransparencyModifier = 0
			end
		elseif descendant:IsA("Decal") then
			descendant.LocalTransparencyModifier = if visibleArms then 1 else 0
		end
	end
end

local function eyeCFrame(lookPosition)
	local h = head()
	if not h then
		return nil
	end
	-- Mắt: nhích lên và ra trước mặt một chút để không thấy lòng đầu
	local eye = (h.CFrame * CFrame.new(0, 0.15, -0.35)).Position
	local target = lookPosition or (eye + h.CFrame.LookVector * 5 - Vector3.new(0, 2, 0))
	if (target - eye).Magnitude < 0.05 then
		target = eye + h.CFrame.LookVector
	end
	return CFrame.lookAt(eye, target)
end

local function stop(restoreType)
	RunService:UnbindFromRenderStep(BIND)
	applyVisibility(false)
	local cam = camera()
	if state and restoreType and cam.CameraType == Enum.CameraType.Scriptable then
		cam.CameraType = state.SavedType
	end
	state = nil
end

local function step(dt)
	if not state then
		return
	end
	local cam = camera()
	if state.Returning then
		local a = math.clamp((os.clock() - state.Returning) / BLEND_OUT, 0, 1)
		local eased = 1 - (1 - a) ^ 3
		cam.CFrame = state.ReturnFrom:Lerp(state.SavedCFrame, eased)
		if a > 0.6 then
			applyVisibility(false)
		else
			applyVisibility(true)
		end
		if a >= 1 then
			stop(true)
		end
		return
	end
	local ok, look = pcall(state.Look)
	local desired = eyeCFrame(if ok then look else nil)
	if not desired then
		stop(true)
		return
	end
	local blendIn = math.clamp((os.clock() - state.Started) / BLEND_IN, 0, 1)
	-- Vào: trượt từ góc thứ ba tới mắt; đang bật: bám mượt theo điểm nhìn
	if blendIn < 1 then
		state.Current = state.SavedCFrame:Lerp(desired, 1 - (1 - blendIn) ^ 2)
	else
		state.Current = state.Current:Lerp(desired, 1 - math.exp(-dt * 14))
	end
	cam.CFrame = state.Current
	applyVisibility(true)
end

function FirstPerson.active()
	return state ~= nil and not state.Returning
end

function FirstPerson.enter(lookFn)
	local cam = camera()
	if not head() then
		return false
	end
	token += 1
	if state then
		-- Đang bật (hoặc đang trả về): tiếp tục, đổi điểm nhìn
		state.Look = lookFn or state.Look
		if state.Returning then
			state.Returning = nil
			state.Started = os.clock() - BLEND_IN
			state.Current = cam.CFrame
		end
		return true
	end
	if cam.CameraType == Enum.CameraType.Scriptable then
		return false -- cutscene đang điều khiển camera
	end
	state = {
		SavedCFrame = cam.CFrame,
		SavedType = cam.CameraType,
		Look = lookFn or function()
			return nil
		end,
		Current = cam.CFrame,
		Started = os.clock(),
	}
	cam.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, step)
	return true
end

function FirstPerson.setLook(lookFn)
	if state then
		state.Look = lookFn
	end
end

function FirstPerson.release(delay)
	if not state then
		return
	end
	token += 1
	local myToken = token
	task.delay(delay or 0, function()
		if state and token == myToken and not state.Returning then
			state.ReturnFrom = camera().CFrame
			state.Returning = os.clock()
		end
	end)
end

function FirstPerson.cancel()
	if state then
		token += 1
		local cam = camera()
		local saved = state.SavedCFrame
		stop(true)
		cam.CFrame = saved
	end
end

return FirstPerson
