-- WorldService: gọi World/MapBuilder dựng map thị trấn ven biển MẪU (để chơi thử ngay), tự thêm ProximityPrompt
-- cho các vật thể được gắn tag và cung cấp hàm tra cứu vùng câu / NPC / nơi tập luyện.
--
-- Khi bạn tự dựng map đẹp trong Roblox Studio:
--   1. Đặt toàn bộ map vào một Model tên "Map" trong Workspace -> script sẽ không dựng map mẫu nữa.
--   2. Mỗi vùng câu: một Part trong suốt (Anchored, CanCollide = false), gắn tag "FishingZone",
--      attribute "ZoneId" = "Harbor" | "OpenSea" | "Abyss". Mặt trên của Part = mặt nước.
--   3. NPC bán hàng: Model gắn tag "ShopNPC". NPC giao nhiệm vụ: Model gắn tag "QuestNPC".
--   4. Bàn chế tạo / thớt mổ cá: Model gắn tag "CraftStation".
--      Nhà xí: Model gắn tag "Outhouse". Mỗi cây lúa mì: Model gắn tag "Wheat".
--   5. Nơi tập luyện: Model gắn tag "TrainingFacility", attribute FacilityId = "Gym" | "Dojo" | "Meditation".
--      (Script tự thêm ProximityPrompt (phím F) cho mọi thứ được gắn tag nếu chưa có.)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local ZoneData = require(Shared.ZoneData)

local MapBuilder = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("MapBuilder"))

local WorldService = {}

WorldService.Tags = {
	Zone = "FishingZone",
	Shop = "ShopNPC",
	Quest = "QuestNPC",
	Craft = "CraftStation",
	Outhouse = "Outhouse",
	Wheat = "Wheat",
	Training = "TrainingFacility",
	Market = "MarketStall",
}

local INTERACTIONS = {
	ShopNPC = { Interaction = "Shop", ActionText = "Mua bán" },
	QuestNPC = { Interaction = "Quest", ActionText = "Nhận nhiệm vụ" },
	CraftStation = {
		Interaction = "Craft",
		ActionText = "Chế tạo / Mổ cá",
		ObjectText = "Bàn Chế Tạo",
	},
	Outhouse = {
		Interaction = "Outhouse",
		ActionText = "Thu phân thải",
		ObjectText = "Nhà Xí",
		HoldDuration = 1.2,
	},
	Wheat = {
		Interaction = "Wheat",
		ActionText = "Gặt lúa mì",
		ObjectText = "Lúa Mì",
		HoldDuration = 0.5,
		Distance = 8,
	},
	MarketStall = {
		Interaction = "Market",
		ActionText = "Vào chợ",
		ObjectText = "Quầy Chợ Ngọc",
	},
	TrainingFacility = {
		Interaction = "Training",
		ActionText = "Tập luyện",
		ObjectText = "Nơi tập luyện",
		Distance = 14,
	},
}

local function ensurePrompt(model, tag)
	local settings = INTERACTIONS[tag]
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("ProximityPrompt") and descendant:GetAttribute("Interaction") then
			return
		end
	end
	local anchor = (
		model:IsA("Model") and (model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true))
	) or (model:IsA("BasePart") and model)
	if not anchor then
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = settings.ActionText
	prompt.ObjectText = humanoid and humanoid.DisplayName
		or model:GetAttribute("DisplayName")
		or settings.ObjectText
		or model.Name
	prompt.KeyboardKeyCode = Enum.KeyCode.F -- phím E dành cho thả câu
	prompt.HoldDuration = settings.HoldDuration or 0
	prompt.MaxActivationDistance = settings.Distance or 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Interaction", settings.Interaction)
	if model:GetAttribute("FacilityId") then
		prompt:SetAttribute("FacilityId", model:GetAttribute("FacilityId"))
	end
	prompt.Parent = anchor
end

-- ===== Tra cứu =====

-- Tìm vùng câu chứa điểm (theo mặt phẳng ngang). Trả về zonePart, zoneInfo, độ cao mặt nước.
function WorldService:FindZoneAt(position)
	for _, zonePart in CollectionService:GetTagged(self.Tags.Zone) do
		if zonePart:IsA("BasePart") then
			local localPos = zonePart.CFrame:PointToObjectSpace(position)
			local half = zonePart.Size / 2
			if math.abs(localPos.X) <= half.X and math.abs(localPos.Z) <= half.Z then
				local zoneInfo = ZoneData[zonePart:GetAttribute("ZoneId") or ""]
				if zoneInfo then
					local waterY = (zonePart.CFrame * CFrame.new(0, half.Y, 0)).Position.Y
					return zonePart, zoneInfo, waterY
				end
			end
		end
	end
	return nil
end

local function instancePosition(instance)
	if instance:IsA("Model") then
		return instance:GetPivot().Position
	elseif instance:IsA("BasePart") then
		return instance.Position
	end
	return nil
end

-- Người chơi có đứng gần một NPC mang tag này không
function WorldService:IsNear(player, tag)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	for _, instance in CollectionService:GetTagged(tag) do
		local position = instancePosition(instance)
		if position and (position - root.Position).Magnitude <= Config.InteractDistance then
			return true
		end
	end
	return false
end

-- Instance gần nhất mang tag (lọc thêm bằng predicate nếu có). Trả về instance, khoảng cách.
function WorldService:FindNearest(player, tag, predicate)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local best, bestDistance = nil, math.huge
	for _, instance in CollectionService:GetTagged(tag) do
		local position = instancePosition(instance)
		if position and (not predicate or predicate(instance)) then
			local distance = (position - root.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = instance, distance
			end
		end
	end
	return best, bestDistance
end

local services

function WorldService:Init(allServices)
	services = allServices
end

function WorldService:Start()
	if Config.World.BuildPlaceholderMap and not workspace:FindFirstChild(Config.World.MapName) then
		MapBuilder.build(self.Tags)
	end

	-- Báo cho nhiệm vụ / hướng dẫn: người chơi vừa nói chuyện hoặc dùng một chỗ (Quest, Shop, Craft, ...)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		local interaction = prompt:GetAttribute("Interaction")
		if typeof(interaction) == "string" and services.PlayerService:GetData(player) then
			services.PlayerService.Events.Interacted:Fire(player, interaction)
		end
	end)

	for tag in INTERACTIONS do
		for _, instance in CollectionService:GetTagged(tag) do
			ensurePrompt(instance, tag)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(instance)
			ensurePrompt(instance, tag)
		end)
	end

	if #CollectionService:GetTagged(self.Tags.Zone) == 0 then
		warn(
			"[WorldService] Không có Part nào gắn tag FishingZone — người chơi sẽ không câu được cá."
		)
	end

	-- Người chơi rơi xuống nước sâu ngoài khơi thì đưa về thị trấn (map mẫu không có bờ ngoài khơi)
	task.spawn(function()
		while true do
			task.wait(2)
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if root and root.Position.Y < -60 then
					character:PivotTo(CFrame.new(-60, 5, 0))
				end
			end
		end
	end)
end

return WorldService
