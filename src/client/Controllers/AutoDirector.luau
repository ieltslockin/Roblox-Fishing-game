-- AutoDirector (CHỈ chế độ dev): quay devlog TỰ ĐỘNG — chạy lần lượt FilmScenes.AutoOrder, mỗi cảnh:
--   1. gửi DevCommand("Scene", id) để server dựng cảnh (cấp, đồ, dịch chuyển, cá dàn dựng, boss...);
--   2. đặt góc máy theo scene.Camera (camera thường của Roblox, chỉ xoay hướng + khoảng cách);
--   3. bật quay video (CaptureService:StartVideoCaptureAsync) nếu được;
--   4. nhân vật TỰ LÁI: thả câu, tự kéo cá (FishingController:SetAutoReel), tự né / tung chiêu khi giao tranh,
--      đấm / đá Ông Tám, đi tới nhà xí / ruộng lúa và bấm nút tương tác, chế mồi, mở bảng chỉ số, tập gym;
--   5. dừng quay, giữ lại đoạn video.
-- Hết lượt: mời lưu mọi đoạn vào thư viện Captures của Roblox (PromptSaveCapturesToGallery).
-- Mọi lệnh gọi CaptureService đều bọc pcall: máy / bản Studio không hỗ trợ quay thì vẫn chạy cảnh, báo lý do cuối lượt.
-- Không phải controller (không có trong ORDER của Main.client): DevController require và gọi.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FilmScenes = require(Shared.FilmScenes)
local Net = require(Shared.Net)
local SkillData = require(Shared.SkillData)

local AutoDirector = {}

local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)
local rad = math.rad
local localPlayer = Players.LocalPlayer

local ctx
local running = false
local token = 0

local function character()
	return localPlayer.Character
end

local function rootPart()
	local c = character()
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function humanoid()
	local c = character()
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function alive(t)
	return running and token == t
end

-- Chờ `seconds` giây; trả về false nếu lượt quay bị dừng giữa chừng
local function pause(t, seconds)
	local deadline = os.clock() + seconds
	while os.clock() < deadline do
		if not alive(t) then
			return false
		end
		task.wait(0.1)
	end
	return alive(t)
end

local function waitUntil(t, predicate, timeout)
	local deadline = os.clock() + timeout
	while os.clock() < deadline do
		if not alive(t) then
			return false
		end
		if predicate() then
			return true
		end
		task.wait(0.15)
	end
	return false
end

-- ===== Quay video (CaptureService) =====
local captureService = nil
do
	local ok, service = pcall(function()
		return game:GetService("CaptureService")
	end)
	captureService = if ok then service else nil
end

local recordError = nil -- lý do không quay được (hiện cuối lượt)

local function startClip(captures)
	if not captureService then
		recordError = "CaptureService"
		return false
	end
	local ok, result = pcall(function()
		return captureService:StartVideoCaptureAsync(function(...)
			local args = table.pack(...)
			for index = 1, args.n do
				if typeof(args[index]) == "Instance" then
					table.insert(captures, args[index])
				end
			end
		end, {})
	end)
	if not ok then
		recordError = tostring(result)
		return false
	end
	if typeof(result) == "EnumItem" and result.Name ~= "Success" then
		recordError = result.Name
		return false
	end
	return true
end

local function stopClip()
	if captureService then
		pcall(function()
			captureService:StopVideoCapture()
		end)
	end
end

local function saveCaptures(captures, onDone)
	if #captures == 0 or not captureService then
		onDone(false)
		return
	end
	local ok = pcall(function()
		captureService:PromptSaveCapturesToGallery(captures, function()
			onDone(true)
		end)
	end)
	if not ok then
		onDone(false)
	end
end

-- ===== Góc máy =====
-- Đặt hướng camera (camera thường vẫn bám theo nhân vật) + ép khoảng cách zoom trong chốc lát
local function frameCamera(preset)
	local root = rootPart()
	local camera = workspace.CurrentCamera
	if not preset or not root or not camera then
		return
	end
	local look = root.CFrame.LookVector * FLAT
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local direction = CFrame.Angles(0, rad(preset.Yaw), 0):VectorToWorldSpace(look)
	local pitch = rad(preset.Pitch)
	local distance = preset.Distance
	local focus = root.Position + UP * 1.5
	local position = focus + direction * math.cos(pitch) * distance + UP * math.sin(pitch) * distance
	camera.CameraType = Enum.CameraType.Custom
	camera.CFrame = CFrame.lookAt(position, focus)
	local minZoom, maxZoom = localPlayer.CameraMinZoomDistance, localPlayer.CameraMaxZoomDistance
	localPlayer.CameraMinZoomDistance = distance
	localPlayer.CameraMaxZoomDistance = distance
	task.delay(0.5, function()
		localPlayer.CameraMinZoomDistance = minZoom
		localPlayer.CameraMaxZoomDistance = maxZoom
	end)
end

-- ===== Tự lái: đi bộ, bấm nút tương tác =====
local function walkTo(t, position, within, timeout)
	local h, root = humanoid(), rootPart()
	if not h or not root then
		return false
	end
	h:MoveTo(position)
	return waitUntil(t, function()
		local r = rootPart()
		return r ~= nil and ((r.Position - position) * FLAT).Magnitude <= within
	end, timeout or 6)
end

local function promptPosition(prompt)
	local parent = prompt.Parent
	if parent and parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent and parent:IsA("BasePart") then
		return parent.Position
	elseif parent and parent:IsA("Model") then
		return parent:GetPivot().Position
	end
	return nil
end

-- Các nút tương tác có Interaction này, gần nhân vật nhất trước
local function promptsFor(interaction, limit)
	local root = rootPart()
	if not root then
		return {}
	end
	local found = {}
	for _, instance in workspace:GetDescendants() do
		if instance:IsA("ProximityPrompt") and instance:GetAttribute("Interaction") == interaction then
			local position = promptPosition(instance)
			if position then
				table.insert(found, { Prompt = instance, Position = position })
			end
		end
	end
	table.sort(found, function(a, b)
		return (a.Position - root.Position).Magnitude < (b.Position - root.Position).Magnitude
	end)
	local result = {}
	for index = 1, math.min(limit or #found, #found) do
		result[index] = found[index]
	end
	return result
end

local function usePrompt(t, entry)
	local prompt = entry.Prompt
	walkTo(t, entry.Position, math.max(2, prompt.MaxActivationDistance - 3), 6)
	if not alive(t) then
		return false
	end
	pcall(function()
		prompt:InputHoldBegin()
	end)
	pause(t, prompt.HoldDuration + 0.15)
	pcall(function()
		prompt:InputHoldEnd()
	end)
	return alive(t)
end

-- ===== Tự lái: câu cá =====
local function waterPoint(direction, distances)
	local root, c = rootPart(), character()
	if not root then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { c, workspace.CurrentCamera }
	params.IgnoreWater = false
	for _, distance in distances do
		local point = root.Position + direction * distance
		local hit = workspace:Raycast(point + UP * 60, -UP * 160, params)
		if hit and hit.Material == Enum.Material.Water then
			return hit.Position
		end
	end
	return nil
end

-- Thả câu (về phía `toward` nếu có, không thì phía trước mặt) và chờ tới khi xong lượt câu (kể cả giao tranh)
local NORMAL_CAST = { 22, 18, 28, 14, 34, 40 }
local BOSS_CAST = { 30, 26, 34, 22 } -- phao phải rơi trong JoinRadius (45) quanh tâm boss

local function fishOnce(t, toward, fightSeconds)
	local root = rootPart()
	local fishing = ctx.FishingController
	if not root or not fishing then
		return false
	end
	local direction = if toward then (toward - root.Position) * FLAT else root.CFrame.LookVector * FLAT
	direction = if direction.Magnitude > 0.01 then direction.Unit else Vector3.new(0, 0, -1)
	local target = waterPoint(direction, if toward then BOSS_CAST else NORMAL_CAST)
	if not target then
		return false
	end
	fishing:SetAutoReel(true)
	fishing:AutoFishAt(target)
	local combat = ctx.CombatController
	-- Chờ bắt đầu (rải mồi, gắn mồi, thả phao) rồi chờ xong
	waitUntil(t, function()
		return fishing.Phase ~= "Idle" or combat:IsFighting()
	end, 10)
	waitUntil(t, function()
		return combat:IsFighting() or (fishing.Phase == "Idle")
	end, 45)
	if combat:IsFighting() then
		AutoDirector.fight(t, fightSeconds or 40)
	end
	return alive(t)
end

-- ===== Tự lái: giao tranh =====
function AutoDirector.fight(t, seconds)
	local combat = ctx.CombatController
	local deadline = os.clock() + seconds
	while alive(t) and os.clock() < deadline and combat:IsFighting() do
		local info = combat:AutoInfo()
		local pending = info and info.Pending
		if pending and not pending.Unavoidable and table.find(pending.Lanes or {}, info.Lane) then
			-- né sang làn an toàn kề bên (ưu tiên phía còn rộng)
			for _, step in { if info.Lane <= 0 then 1 else -1, if info.Lane <= 0 then -1 else 1 } do
				local lane = info.Lane + step
				if lane >= -1 and lane <= 1 and not table.find(pending.Lanes, lane) then
					combat:Dodge(step)
					break
				end
			end
		else
			local h = humanoid()
			local ratio = if h then h.Health / math.max(1, h.MaxHealth) else 1
			for index = #SkillData.List, 1, -1 do
				local skill = SkillData.List[index]
				if
					(skill.Kind ~= "Heal" or ratio < 0.5)
					and (skill.Kind ~= "Buff" or index == #SkillData.List)
					and combat:CanUseSkill(skill.Id)
				then
					combat:UseSkill(skill.Id)
					break
				end
			end
		end
		task.wait(0.2)
	end
	if alive(t) and combat:IsFighting() then
		Net.fireServer("FleeFight") -- hết giờ cảnh: rút khỏi trận
	end
end

-- ===== Kịch bản từng cảnh (Setup -> hàm). Trả về khi cảnh quay xong =====
local SCRIPTS = {}

function SCRIPTS.GiantFish(t)
	pause(t, 0.8)
	fishOnce(t)
	pause(t, 2.5)
end

function SCRIPTS.TapWater(t)
	pause(t, 0.8)
	fishOnce(t)
	pause(t, 2)
end

function SCRIPTS.RareFight(t)
	pause(t, 0.8)
	fishOnce(t, nil, 40)
	pause(t, 2.5)
end

function SCRIPTS.TamMiss(t)
	pause(t, 0.8)
	fishOnce(t)
	pause(t, 4) -- ông chê + cá nhảy lên trêu
end

function SCRIPTS.TamKick(t, clip)
	pause(t, 1.2)
	for _ = 1, 4 do
		Net.fireServer("NpcHit", "Punch")
		if not pause(t, 0.75) then
			return
		end
	end
	pause(t, 0.6)
	Net.fireServer("NpcHit", "Kick")
	pause(t, 4.5) -- bay vòng + té nước
	clip.stop()
	pause(t, 4) -- chờ ông bò về chỗ (không quay) để cảnh sau đá lại được
end

function SCRIPTS.TamClimb(t)
	pause(t, 10) -- server tự đá sau 1 giây: ngụp lặn, bơi vào, bò lên, đứng dậy
end

function SCRIPTS.Outhouse(t)
	local entries = promptsFor("Outhouse", 1)
	if entries[1] then
		usePrompt(t, entries[1])
	end
	pause(t, 7)
end

function SCRIPTS.Wheat(t)
	for _, entry in promptsFor("Wheat", 3) do
		if not usePrompt(t, entry) then
			return
		end
		pause(t, 1.6)
	end
	pause(t, 1)
end

local function openPanel(kind)
	if kind == "Craft" and ctx.CraftingController then
		ctx.CraftingController:Open("GroundBait")
	elseif kind == "Stats" and ctx.CharacterController then
		ctx.CharacterController:Toggle("Stats")
	elseif kind == "Training" and ctx.TrainingController then
		ctx.TrainingController:Open(FilmScenes.TrainingFacility)
	end
end
AutoDirector.openPanel = openPanel

local function closePanels()
	local UIKit = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("UIKit"))
	UIKit.closeAllWindows()
end

function SCRIPTS.Craft(t)
	openPanel("Craft")
	pause(t, 1.5)
	for _ = 1, 2 do
		Net.fireServer("Craft", FilmScenes.CraftRecipe, 1)
		if not pause(t, 2.8) then
			return
		end
	end
	closePanels()
	pause(t, 1)
end

function SCRIPTS.Stats(t)
	openPanel("Stats")
	pause(t, 4)
	closePanels()
end

function SCRIPTS.Training(t)
	openPanel("Training")
	pause(t, 1.8)
	local stats = FilmScenes.TrainingStats
	Net.fireServer("StartTraining", FilmScenes.TrainingFacility, stats[1], stats[2])
	pause(t, 1)
	closePanels()
	pause(t, 7)
	Net.fireServer("CancelTraining")
end

local function bossFight(t, seconds)
	pause(t, 1)
	local boss = Config.WorldBoss.Position
	fishOnce(t, boss, seconds)
end

function SCRIPTS.BossDodge(t)
	bossFight(t, 18)
	Net.fireServer("DevCommand", "BossSkip")
	pause(t, 2)
end

function SCRIPTS.BossCrowd(t)
	-- Mọi cửa sổ dev khác tự vào trận theo attribute FilmCrowd (AutoDirector.crowd)
	bossFight(t, 22)
	Net.fireServer("DevCommand", "BossSkip")
	pause(t, 2)
end

-- ===== Chạy cả lượt =====
-- options: { Record = bool, OnStatus = function(index, total, scene) (nil = ẩn; chỉ gọi lúc chưa quay),
--            OnDone = function(report) }
function AutoDirector.start(context, options)
	if running then
		return false
	end
	ctx = context
	running = true
	token += 1
	local t = token
	recordError = nil
	task.spawn(function()
		local captures = {}
		local done, skipped = 0, 0
		local order = FilmScenes.AutoOrder
		local ok, err = pcall(function()
			for index, id in order do
				if not alive(t) then
					break
				end
				local scene = FilmScenes.ById[id]
				if scene.MinPlayers and #Players:GetPlayers() < scene.MinPlayers then
					skipped += 1
					continue
				end
				options.OnStatus(index, #order, scene)
				Net.fireServer("DevCommand", "Scene", id)
				if not pause(t, 1.8) then
					break
				end
				frameCamera(scene.Camera)
				pause(t, 0.4)
				options.OnStatus(nil) -- ẩn chữ trạng thái trước khi quay
				local recording = options.Record and startClip(captures)
				local clip = {
					stop = function()
						if recording then
							recording = false
							stopClip()
						end
					end,
				}
				local run = SCRIPTS[scene.Setup]
				if run then
					run(t, clip, scene)
				end
				clip.stop()
				ctx.FishingController:SetAutoReel(false)
				done += 1
				pause(t, 0.8)
			end
		end)
		stopClip()
		if ctx.FishingController then
			ctx.FishingController:SetAutoReel(false)
		end
		local stopped = not alive(t)
		running = false
		task.wait(2) -- chờ đoạn cuối về (onCaptureReady)
		local report = {
			Done = done,
			Skipped = skipped,
			Stopped = stopped,
			Error = if ok then nil else tostring(err),
			Clips = #captures,
			RecordError = if options.Record then recordError else nil,
		}
		saveCaptures(captures, function(saved)
			report.Saved = saved
			options.OnDone(report)
		end)
	end)
	return true
end

function AutoDirector.stop()
	running = false
	stopClip()
end

function AutoDirector.isRunning()
	return running
end

-- Cảnh boss đông người: cửa sổ dev KHÔNG chạy tự động cũng tự vào trận (Studio: Test > Clients and Servers)
function AutoDirector.crowd(context)
	if running then
		return
	end
	ctx = context
	running = true
	token += 1
	local t = token
	task.spawn(function()
		pcall(bossFight, t, 30)
		ctx.FishingController:SetAutoReel(false)
		if token == t then
			running = false
		end
	end)
end

return AutoDirector
