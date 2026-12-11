-- MovementFX (HÌNH ẢNH — phần của phiên đồ họa): cảm giác điều khiển nhân vật.
-- Lớp CỘNG THÊM lên hoạt ảnh chạy / đứng mặc định của Roblox (ProceduralAnim Rig:setOverlay), cho mọi nhân vật gần:
--   * Chạy: nghiêng tới khi tăng tốc, ngả nhẹ khi phanh, nghiêng vào vòng cua, nhún theo nhịp bước, đầu giữ thăng bằng.
--   * Đứng yên: thở nhẹ, thỉnh thoảng nhìn quanh.
--   * Nhảy: nén nhanh lúc bật, duỗi người trên không, nén + vòng bụi khi tiếp đất.
--   * Bước chân: bụi trên cát / cỏ / đất, bắn nước khi lội chỗ nước nông.
--   * Cần câu đeo sau lưng nhún theo từng bước.
--   * Camera (chỉ người chơi này): trễ bám rất nhẹ theo hướng chạy (tắt khi bật giảm chuyển động).
--   * faceToward(): xoay người mượt về phía điểm chạm nước trước khi rải mồi / quăng câu.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FXKit = require(script.Parent:WaitForChild("FXKit"))
local Anim = require(script.Parent:WaitForChild("ProceduralAnim"))

local MovementFX = {}

local UP = Vector3.yAxis
local RANGE = 110 -- nhân vật xa hơn thì bỏ lớp cộng thêm
local STEP_RANGE = 70 -- bụi chân chỉ vẽ cho nhân vật trong tầm này
local STRIDE = 3.6 -- stud mỗi bước chạy

local player = Players.LocalPlayer
local tracked = {} -- [character] = state
local started = false
local turning = nil -- { Root, From, To, Start, Duration }

local DUST = {
	[Enum.Material.Sand] = Color3.fromRGB(225, 205, 160),
	[Enum.Material.Grass] = Color3.fromRGB(150, 175, 110),
	[Enum.Material.LeafyGrass] = Color3.fromRGB(150, 175, 110),
	[Enum.Material.Ground] = Color3.fromRGB(165, 140, 110),
	[Enum.Material.Mud] = Color3.fromRGB(125, 100, 75),
	[Enum.Material.Sandstone] = Color3.fromRGB(215, 190, 150),
	[Enum.Material.Cobblestone] = Color3.fromRGB(180, 175, 165),
}

local function exp(rate, dt)
	return 1 - math.exp(-rate * dt)
end

local function wrapAngle(a)
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function groundOffset(state)
	local humanoid, root = state.Humanoid, state.Root
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		return humanoid.HipHeight + root.Size.Y / 2
	end
	return root.Size.Y / 2 + 2
end

-- ===== Bụi chân / bắn nước =====
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false

local function footstep(state, side)
	local root = state.Root
	local right = root.CFrame.RightVector
	local foot = root.Position - UP * (groundOffset(state) - 0.3) + right * side * 0.5
	rayParams.FilterDescendantsInstances = { state.Character, FXKit.folder() }
	local hit = workspace:Raycast(foot + UP * 2.5, -UP * 5, rayParams)
	if not hit then
		return
	end
	if hit.Material == Enum.Material.Water then
		FXKit.crystalSplash(hit.Position, Color3.fromRGB(225, 240, 255), 2.2, 4)
		FXKit.ring(
			hit.Position + UP * 0.05,
			0.6,
			3,
			Color3.fromRGB(220, 240, 255),
			0.35,
			Enum.Material.Neon,
			0.4
		)
		return
	end
	local color = DUST[hit.Material]
	if not color then
		return
	end
	FXKit.burst(hit.Position + UP * 0.2, {
		Color = color,
		Count = 4,
		Speed = NumberRange.new(1.5, 3),
		Spread = Vector2.new(70, 70),
		LightEmission = 0,
		Lifetime = NumberRange.new(0.35, 0.6),
		Acceleration = Vector3.new(0, 1.5, 0),
		Drag = 3,
		Size = NumberSequence.new(0.5, 1.3),
		Transparency = NumberSequence.new(0.45, 1),
	})
end

local function landingDust(state, strength)
	local root = state.Root
	local feet = root.Position - UP * (groundOffset(state) - 0.1)
	rayParams.FilterDescendantsInstances = { state.Character, FXKit.folder() }
	local hit = workspace:Raycast(feet + UP * 2, -UP * 5, rayParams)
	local color = hit and DUST[hit.Material] or Color3.fromRGB(210, 205, 195)
	local position = if hit then hit.Position else feet
	if hit and hit.Material == Enum.Material.Water then
		FXKit.crystalSplash(position, Color3.fromRGB(225, 240, 255), 4 + strength * 3, 7)
		return
	end
	FXKit.ring(position + UP * 0.05, 1, 4 + strength * 4, color, 0.35, Enum.Material.SmoothPlastic, 0.35)
	FXKit.burst(position + UP * 0.2, {
		Color = color,
		Count = math.floor(6 + strength * 8),
		Speed = NumberRange.new(3, 6),
		Spread = Vector2.new(85, 85),
		LightEmission = 0,
		Lifetime = NumberRange.new(0.35, 0.6),
		Acceleration = Vector3.new(0, 1, 0),
		Drag = 4,
		Size = NumberSequence.new(0.6, 1.5),
		Transparency = NumberSequence.new(0.4, 1),
	})
end

-- ===== Cần câu sau lưng =====
local function backRodWeld(state)
	local model = state.Character:FindFirstChild("BackRodVisual")
	if not model then
		state.RodWeld = nil
		return nil
	end
	if state.RodWeld and state.RodWeld.Parent and state.RodWeld:IsDescendantOf(model) then
		return state.RodWeld
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Weld") then
			state.RodWeld = descendant
			state.RodBase = descendant.C0
			return descendant
		end
	end
	return nil
end

-- ===== Lớp cộng thêm =====
local function overlayFor(state)
	return function(dt)
		local root, humanoid = state.Root, state.Humanoid
		if not root.Parent or humanoid.Health <= 0 or dt <= 0 then
			return nil
		end
		local velocity = root.AssemblyLinearVelocity
		local flat = Vector3.new(velocity.X, 0, velocity.Z)
		local speed = flat.Magnitude
		local look = root.CFrame.LookVector
		local facing = Vector3.new(look.X, 0, look.Z)
		facing = if facing.Magnitude > 1e-3 then facing.Unit else Vector3.new(0, 0, -1)
		local forward = flat:Dot(facing)
		local accel = (forward - state.PrevForward) / dt
		state.PrevForward = forward
		local yaw = math.atan2(-look.X, -look.Z)
		local yawRate = wrapAngle(yaw - state.PrevYaw) / dt
		state.PrevYaw = yaw

		local airborne = math.abs(velocity.Y) > 6
		local grounded = not airborne
		local run = math.clamp(speed / 16, 0, 1)

		-- Nghiêng tới theo tốc độ + gia tốc, nghiêng vào vòng cua (lọc mượt)
		local leanTarget = if grounded then run * 5 + math.clamp(accel * 0.35, -7, 8) else 0
		local bankTarget = if grounded then math.clamp(yawRate * speed * 0.22, -11, 11) else 0
		state.Lean += (leanTarget - state.Lean) * exp(7, dt)
		state.Bank += (bankTarget - state.Bank) * exp(8, dt)

		-- Nhịp bước: pha tăng theo quãng đường; nhún thấp nhất lúc đặt chân
		local bounce = 0
		if grounded and speed > 1.5 then
			state.Phase += speed * dt / STRIDE
			local stepIndex = math.floor(state.Phase)
			if stepIndex ~= state.LastStep then
				state.LastStep = stepIndex
				state.PendingStep = if stepIndex % 2 == 0 then 1 else -1
			end
			bounce = (0.5 + 0.5 * math.cos(state.Phase * 2 * math.pi)) * 0.09 * run
		end

		-- Nhảy: bật (nén nhanh), trên không (duỗi), tiếp đất (nén + bụi)
		local now = os.clock()
		if velocity.Y > 10 and state.PrevVertical < 4 then
			state.TakeoffAt = now
		end
		if grounded and state.PrevVertical < -14 then
			state.LandAt = now
			state.LandStrength = math.clamp(-state.PrevVertical / 50, 0.3, 1)
			state.PendingLand = state.LandStrength
		end
		state.PrevVertical = velocity.Y
		local pop = math.clamp(1 - (now - state.TakeoffAt) / 0.12, 0, 1)
		local land = math.clamp(1 - (now - state.LandAt) / 0.24, 0, 1) * state.LandStrength
		local stretch = if airborne then math.clamp(velocity.Y / 30, -0.6, 1) else 0
		state.Stretch += (stretch - state.Stretch) * exp(10, dt)

		-- Đứng yên: thở + thỉnh thoảng nhìn quanh
		-- Đang có tư thế riêng (câu cá, giao tranh, góc nhìn thứ nhất...) thì không thở / nhìn quanh
		local rig = state.Rig
		local busy = rig ~= nil and (rig.State ~= nil or rig.Clip ~= nil or rig.Weight > 0.05)
		local idle = 0
		if grounded and speed < 0.6 and not busy then
			state.IdleTime += dt
			idle = math.clamp((state.IdleTime - 0.4) / 0.6, 0, 1)
		else
			state.IdleTime = 0
		end
		local t = now + state.Seed
		local breath = math.sin(t * 1.9) * idle
		local glance = math.noise(t * 0.25, state.Seed) * 40 * idle

		local pose = {
			rootBend = state.Lean + land * 8 - pop * 6,
			rootSide = -state.Bank,
			rootDrop = bounce + land * 0.45 + pop * 0.3 - math.max(0, state.Stretch) * 0.12 + breath * 0.02,
			torsoBend = breath * 1.5 + land * 6,
			torsoTurn = -state.Bank * 0.4,
			neckNod = -state.Lean * 0.6 - land * 4 + breath * 1,
			neckTurn = glance + state.Bank * 0.5,
			rKnee = land * 40 + pop * 30 + math.max(0, -state.Stretch) * 25,
			lKnee = land * 40 + pop * 30 + math.max(0, state.Stretch) * 35,
			rLegFwd = land * 10 + math.max(0, state.Stretch) * 8,
			lLegFwd = land * 10 + math.max(0, state.Stretch) * 18,
			rArmFwd = math.max(0, state.Stretch) * 25 + land * 10,
			lArmFwd = math.max(0, state.Stretch) * 25 + land * 10,
			rArmOut = math.max(0, -state.Stretch) * 30,
			lArmOut = math.max(0, -state.Stretch) * 30,
		}
		return pose
	end
end

-- ===== Theo dõi nhân vật =====
local function untrack(character)
	local state = tracked[character]
	if not state then
		return
	end
	tracked[character] = nil
	if state.Rig and state.Rig.Overlay then
		state.Rig:setOverlay(nil)
	end
	if state.RodWeld and state.RodWeld.Parent and state.RodBase then
		state.RodWeld.C0 = state.RodBase
	end
end

local function track(character)
	if tracked[character] then
		return
	end
	tracked[character] = {
		Character = character,
		IsLocal = character == player.Character,
		Phase = 0,
		LastStep = 0,
		Lean = 0,
		Bank = 0,
		Stretch = 0,
		PrevForward = 0,
		PrevYaw = 0,
		PrevVertical = 0,
		TakeoffAt = -10,
		LandAt = -10,
		LandStrength = 0,
		IdleTime = 0,
		Seed = math.random() * 100,
	}
end

local function attachRig(state)
	if state.Rig then
		return true
	end
	local humanoid = state.Character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and (humanoid.RootPart or state.Character:FindFirstChild("HumanoidRootPart"))
	if not humanoid or not root then
		return false
	end
	local rig = Anim.rigFor(state.Character)
	if not rig then
		return false
	end
	state.Humanoid, state.Root, state.Rig = humanoid, root, rig
	state.PrevYaw = math.atan2(-root.CFrame.LookVector.X, -root.CFrame.LookVector.Z)
	rig:setOverlay(overlayFor(state))
	return true
end

local function update(dt)
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position
	for character, state in tracked do
		if not character.Parent then
			untrack(character)
			continue
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		local distance = if root and eye then (root.Position - eye).Magnitude else 0
		if distance > RANGE and not state.IsLocal then
			if state.Rig then
				state.Rig:setOverlay(nil)
				state.Rig = nil
			end
			continue
		end
		if not attachRig(state) then
			continue
		end
		-- Bụi chân, tiếp đất
		if state.PendingStep then
			local side = state.PendingStep
			state.PendingStep = nil
			if distance <= STEP_RANGE then
				footstep(state, side)
			end
		end
		if state.PendingLand then
			local strength = state.PendingLand
			state.PendingLand = nil
			if distance <= STEP_RANGE then
				landingDust(state, strength)
			end
		end
		-- Cần câu sau lưng nhún theo bước
		local weld = backRodWeld(state)
		if weld and state.RodBase then
			local velocity = state.Root.AssemblyLinearVelocity
			local run = math.clamp(Vector3.new(velocity.X, 0, velocity.Z).Magnitude / 16, 0, 1)
			local wave = math.sin(state.Phase * 2 * math.pi)
			weld.C0 = state.RodBase
				* CFrame.new(0, math.abs(wave) * 0.08 * run, 0)
				* CFrame.Angles(math.rad(4) * wave * run, 0, math.rad(2) * wave * run)
		end
		-- Camera trễ bám nhẹ (người chơi này, camera mặc định)
		if state.IsLocal then
			local offset = Vector3.zero
			if camera and camera.CameraType == Enum.CameraType.Custom and not FXKit.reducedMotion() then
				local velocity = state.Root.AssemblyLinearVelocity
				local localVelocity =
					state.Root.CFrame:VectorToObjectSpace(Vector3.new(velocity.X, 0, velocity.Z))
				offset = -localVelocity * 0.018
				if offset.Magnitude > 0.35 then
					offset = offset.Unit * 0.35
				end
			end
			state.Follow = (state.Follow or Vector3.zero):Lerp(offset, exp(4, dt))
			FXKit.setFollowOffset(if state.Follow.Magnitude > 0.01 then state.Follow else Vector3.zero)
		end
	end
	-- Xoay người mượt (chạm nước để câu)
	if turning then
		local root = turning.Root
		local a = math.clamp((os.clock() - turning.Start) / turning.Duration, 0, 1)
		if not root.Parent then
			turning = nil
		else
			local eased = 1 - (1 - a) ^ 3
			local yaw = turning.From + wrapAngle(turning.To - turning.From) * eased
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
			if a >= 1 then
				turning = nil
			end
		end
	end
end

local function watchPlayer(owner)
	owner.CharacterAdded:Connect(track)
	if owner.Character then
		track(owner.Character)
	end
end

-- ===== API =====
function MovementFX.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(watchPlayer)
	for _, owner in Players:GetPlayers() do
		watchPlayer(owner)
	end
	RunService.Heartbeat:Connect(function(dt)
		update(math.min(dt, 0.1))
	end)
end

-- Xoay nhân vật của người chơi này về phía `position` (chỉ khi đang đứng yên), mượt trong `seconds` giây
function MovementFX.faceToward(position, seconds)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or not position or humanoid.MoveDirection.Magnitude > 0.05 then
		return
	end
	local to = Vector3.new(position.X - root.Position.X, 0, position.Z - root.Position.Z)
	if to.Magnitude < 1 then
		return
	end
	local look = root.CFrame.LookVector
	local from = math.atan2(-look.X, -look.Z)
	local target = math.atan2(-to.X, -to.Z)
	if math.abs(wrapAngle(target - from)) < math.rad(8) then
		return
	end
	turning = { Root = root, From = from, To = target, Start = os.clock(), Duration = seconds or 0.2 }
end

return MovementFX
