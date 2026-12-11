-- TitleTags: tên danh hiệu (màu độ hiếm của bậc) trên đầu MỌI người chơi, đọc attribute TitleTier trên Player.
-- Nằm phía trên tên (Humanoid.DisplayName, có tiền tố [VIP] nếu có). Chỉ client này thấy bảng chữ của nó,
-- nên chữ theo ngôn ngữ của người xem. Lên danh hiệu mới (người chơi này): bắn hạt sáng quanh nhân vật.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Rarities = require(Shared.Rarities)
local Locale = require(Shared.Locale)

local FXKit = require(script.Parent:WaitForChild("FXKit"))

local TitleTags = {}

local tags = {} -- [Player] = TextLabel

local function refresh(player)
	local label = tags[player]
	if not label or not label.Parent then
		return
	end
	local tier = player:GetAttribute("TitleTier") or 0
	local title = Config.Titles[tier]
	label.Parent.Enabled = title ~= nil
	if title then
		label.Text = "[" .. Locale.N(title) .. "]"
		label.TextColor3 = Rarities[tier].Color
	end
end

local function attach(player, character)
	local head = character:WaitForChild("Head", 10)
	if not head or tags[player] and tags[player]:IsDescendantOf(head) then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "TitleTag"
	gui.Size = UDim2.fromOffset(260, 22)
	gui.StudsOffset = Vector3.new(0, 3.1, 0)
	gui.MaxDistance = 70
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextStrokeTransparency = 0.25
	label.Parent = gui
	gui.Adornee = head
	gui.Parent = head
	tags[player] = label
	refresh(player)
end

local function celebrate(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local tier = player:GetAttribute("TitleTier") or 0
	if not root or not Rarities[tier] or FXKit.reducedMotion() then
		return
	end
	local color = Rarities[tier].Color
	FXKit.burst(root.Position + Vector3.new(0, 2, 0), {
		Color = ColorSequence.new(color, Color3.new(1, 1, 1)),
		Count = 26 + tier * 3,
		Speed = NumberRange.new(6, 14),
		Lifetime = NumberRange.new(0.6, 1.1),
		Acceleration = Vector3.new(0, -6, 0),
		Spread = Vector2.new(180, 180),
		LightEmission = 0.8,
	})
	FXKit.ring(root.Position - Vector3.new(0, 2.8, 0), 2, 14, color, 0.7)
	local label = tags[player]
	if label and label.Parent then
		FXKit.tween(label.Parent, 0.15, { Size = UDim2.fromOffset(330, 30) })
		task.delay(0.35, function()
			if label.Parent then
				FXKit.tween(label.Parent, 0.4, { Size = UDim2.fromOffset(260, 22) })
			end
		end)
	end
end

local function track(player)
	local last = player:GetAttribute("TitleTier") or 0
	player:GetAttributeChangedSignal("TitleTier"):Connect(function()
		local now = player:GetAttribute("TitleTier") or 0
		refresh(player)
		if player == Players.LocalPlayer and now > last then
			celebrate(player)
		end
		last = now
	end)
	player.CharacterAdded:Connect(function(character)
		attach(player, character)
	end)
	if player.Character then
		task.spawn(attach, player, player.Character)
	end
end

function TitleTags.start()
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		tags[player] = nil
	end)
	Locale.Changed:Connect(function()
		for player in tags do
			refresh(player)
		end
	end)
end

return TitleTags
