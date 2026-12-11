-- Leaderboards: bảng gỗ xếp hạng toàn server ở quảng trường thị trấn (SurfaceGui, mỗi cột top 10).
-- MapBuilder.build gọi Leaderboards.build(map); LeaderboardService gọi Leaderboards.update(bảng, các dòng).
--   Bảng gỗ 1 (phía bắc quảng trường): Cấp cao nhất | Cá nặng nhất
--   Bảng gỗ 2 (phía nam quảng trường): Tổng xu kiếm được
-- Tiêu đề dùng attribute "LocKey" nên LanguageController tự dịch theo ngôn ngữ người xem.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)

local Leaderboards = {}

local TITLE_KEYS = { Level = "Retention.LbLevel", Weight = "Retention.LbWeight", Coins = "Retention.LbCoins" }
local PLAZA = Vector3.new(-72, 0, 0)
local BOARDS = {
	{ Name = "LeaderboardNorth", Offset = Vector3.new(7, 0, -11), Columns = { "Level", "Weight" } },
	{ Name = "LeaderboardSouth", Offset = Vector3.new(7, 0, 11), Columns = { "Coins" } },
}

local PX_W, PX_H = 1000, 700 -- điểm ảnh canvas của SurfaceGui (mỗi bảng gỗ 10 x 7 stud)
local WOOD = Color3.fromRGB(110, 75, 45)
local PANEL = Color3.fromRGB(46, 32, 22)
local GOLD = Color3.fromRGB(255, 205, 90)
local TEXT = Color3.fromRGB(250, 240, 215)

local columns = {} -- [bảng] = { Rows = { { Name, Value } }, Empty = TextLabel }
local latest = {} -- [bảng] = các dòng mới nhất (vẽ ngay khi bảng gỗ được dựng sau)

local function text(parent, props)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = TEXT
	label.TextXAlignment = Enum.TextXAlignment.Left
	for key, value in props do
		label[key] = value
	end
	label.Parent = parent
	return label
end

local function localized(label, key)
	label:SetAttribute("LocKey", key)
	label.Text = Locale.get("vi", key)
end

local function buildColumn(gui, board, x, width)
	local frame = Instance.new("Frame")
	frame.Name = "Column_" .. board
	frame.BackgroundColor3 = PANEL
	frame.BorderSizePixel = 0
	frame.Position = UDim2.fromOffset(x, 90)
	frame.Size = UDim2.fromOffset(width, PX_H - 110)
	frame.Parent = gui
	local title = text(gui, {
		Name = "Title_" .. board,
		Font = Enum.Font.GothamBlack,
		TextSize = 40,
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(x, 28),
		Size = UDim2.fromOffset(width, 54),
	})
	localized(title, TITLE_KEYS[board])
	local rowHeight = (PX_H - 130) / Config.Leaderboard.Top
	local rows = {}
	for index = 1, Config.Leaderboard.Top do
		local y = 10 + (index - 1) * rowHeight
		local rank = text(frame, {
			Name = "Rank" .. index,
			Text = tostring(index),
			TextSize = 30,
			TextColor3 = if index <= 3 then GOLD else TEXT,
			Position = UDim2.fromOffset(14, y),
			Size = UDim2.fromOffset(46, rowHeight),
		})
		rank.TextTransparency = 1
		local name = text(frame, {
			Name = "Name" .. index,
			Text = "",
			TextSize = 28,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(62, y),
			Size = UDim2.new(1, -62 - 150, 0, rowHeight),
		})
		local value = text(frame, {
			Name = "Value" .. index,
			Text = "",
			TextSize = 28,
			TextColor3 = GOLD,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.new(1, -150, 0, y),
			Size = UDim2.fromOffset(136, rowHeight),
		})
		rows[index] = { Rank = rank, Name = name, Value = value }
	end
	local empty = text(frame, {
		Name = "Empty",
		TextSize = 30,
		TextColor3 = Color3.fromRGB(190, 175, 150),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
		Position = UDim2.fromOffset(20, 0),
		Size = UDim2.new(1, -40, 1, 0),
	})
	localized(empty, "Retention.LbLoading")
	columns[board] = { Rows = rows, Empty = empty }
end

local function buildBoard(map, spec)
	local model = Instance.new("Model")
	model.Name = spec.Name
	local position = PLAZA + spec.Offset
	local facing = CFrame.lookAt(Vector3.new(position.X, 0, position.Z), Vector3.new(PLAZA.X, 0, PLAZA.Z))
	local function piece(name, size, cframe, color)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Size = size
		part.CFrame = cframe
		part.Color = color
		part.Material = Enum.Material.Wood
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = model
		return part
	end
	for _, side in { -1, 1 } do
		piece("Post", Vector3.new(0.7, 4.2, 0.7), facing * CFrame.new(side * 5.2, 2.1, 0.2), WOOD)
	end
	piece("Frame", Vector3.new(11, 7.8, 0.5), facing * CFrame.new(0, 5.1, 0.25), WOOD)
	local face = piece("Face", Vector3.new(10, 7, 0.3), facing * CFrame.new(0, 5.1, 0), PANEL)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Gui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(PX_W, PX_H)
	gui.LightInfluence = 0.3
	gui.Parent = face
	local background = Instance.new("Frame")
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Color3.fromRGB(70, 48, 32)
	background.BorderSizePixel = 0
	background.Parent = gui
	local count = #spec.Columns
	local gap = 20
	local width = (PX_W - gap * (count + 1)) / count
	for index, board in spec.Columns do
		buildColumn(background, board, gap + (index - 1) * (width + gap), width)
	end
	model.Parent = map
end

-- rows: { { Name = tên, Value = chữ hiển thị } } đã sắp theo thứ hạng
function Leaderboards.update(board, rows)
	latest[board] = rows
	local column = columns[board]
	if not column then
		return
	end
	for index, row in column.Rows do
		local entry = rows[index]
		row.Rank.TextTransparency = if entry then 0 else 1
		row.Name.Text = if entry then entry.Name else ""
		row.Value.Text = if entry then entry.Value else ""
	end
	column.Empty.Visible = #rows == 0
	column.Empty:SetAttribute("LocKey", "Retention.LbEmpty")
	column.Empty.Text = Locale.get("vi", "Retention.LbEmpty")
end

function Leaderboards.build(map)
	for _, spec in BOARDS do
		buildBoard(map, spec)
	end
	for board, rows in latest do
		Leaderboards.update(board, rows)
	end
end

return Leaderboards
