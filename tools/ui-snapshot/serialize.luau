-- Ghi cây GUI (ScreenGui trong PlayerGui) ra bảng thuần để encode JSON.
-- Mỗi nút: { c = lớp, n = tên, p = { thuộc tính }, k = { con } }.
-- Kiểu dữ liệu: UDim2 -> {xs, xo, ys, yo}; UDim -> {s, o}; Vector2 -> {x, y}; Color3 -> {r, g, b} (0..255);
-- EnumItem -> tên; ColorSequence -> {{t, r, g, b}}; NumberSequence -> {{t, v}}; Font -> {family, weight, style}.

local Serialize = {}

local GUI_OBJECT = {
	"Size",
	"Position",
	"AnchorPoint",
	"Visible",
	"ZIndex",
	"LayoutOrder",
	"BackgroundColor3",
	"BackgroundTransparency",
	"BorderSizePixel",
	"BorderColor3",
	"BorderMode",
	"ClipsDescendants",
	"Rotation",
	"AutomaticSize",
	"SizeConstraint",
	"Active",
}
local TEXT = {
	"Text",
	"TextColor3",
	"TextTransparency",
	"TextSize",
	"TextScaled",
	"TextWrapped",
	"TextXAlignment",
	"TextYAlignment",
	"Font",
	"FontFace",
	"RichText",
	"TextStrokeColor3",
	"TextStrokeTransparency",
	"TextTruncate",
	"LineHeight",
	"MaxVisibleGraphemes",
	"PlaceholderText",
}
local IMAGE = {
	"Image",
	"ImageColor3",
	"ImageTransparency",
	"ScaleType",
	"ImageRectOffset",
	"ImageRectSize",
	"SliceCenter",
	"SliceScale",
	"TileSize",
}
local BUTTON = { "AutoButtonColor", "Selected" }
local SCROLL = {
	"CanvasSize",
	"AutomaticCanvasSize",
	"ScrollBarThickness",
	"ScrollBarImageColor3",
	"ScrollBarImageTransparency",
	"CanvasPosition",
	"ScrollingDirection",
	"VerticalScrollBarInset",
	"HorizontalScrollBarInset",
	"ScrollingEnabled",
}

local CLASS_PROPS = {
	Frame = { GUI_OBJECT },
	CanvasGroup = { GUI_OBJECT, { "GroupTransparency", "GroupColor3" } },
	TextLabel = { GUI_OBJECT, TEXT },
	TextButton = { GUI_OBJECT, TEXT, BUTTON },
	TextBox = { GUI_OBJECT, TEXT },
	ImageLabel = { GUI_OBJECT, IMAGE },
	ImageButton = { GUI_OBJECT, IMAGE, BUTTON },
	ScrollingFrame = { GUI_OBJECT, SCROLL },
	ViewportFrame = { GUI_OBJECT, { "Ambient", "ImageColor3", "ImageTransparency" } },
	VideoFrame = { GUI_OBJECT },
	UICorner = { { "CornerRadius" } },
	UIStroke = { { "Color", "Thickness", "Transparency", "ApplyStrokeMode", "LineJoinMode", "Enabled" } },
	UIGradient = { { "Color", "Transparency", "Rotation", "Offset", "Enabled" } },
	UIPadding = { { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } },
	UIListLayout = {
		{
			"FillDirection",
			"Padding",
			"SortOrder",
			"HorizontalAlignment",
			"VerticalAlignment",
			"Wraps",
			"HorizontalFlex",
			"VerticalFlex",
			"ItemLineAlignment",
		},
	},
	UIGridLayout = {
		{
			"CellSize",
			"CellPadding",
			"FillDirection",
			"FillDirectionMaxCells",
			"SortOrder",
			"HorizontalAlignment",
			"VerticalAlignment",
			"StartCorner",
		},
	},
	UIAspectRatioConstraint = { { "AspectRatio", "AspectType", "DominantAxis" } },
	UISizeConstraint = { { "MinSize", "MaxSize" } },
	UITextSizeConstraint = { { "MinTextSize", "MaxTextSize" } },
	UIScale = { { "Scale" } },
	UIFlexItem = { { "FlexMode", "GrowRatio", "ShrinkRatio" } },
}

local function round(x)
	return math.floor(x * 1000 + 0.5) / 1000
end

local function encode(value)
	local kind = typeof(value)
	if kind == "UDim2" then
		return { round(value.X.Scale), round(value.X.Offset), round(value.Y.Scale), round(value.Y.Offset) }
	elseif kind == "UDim" then
		return { round(value.Scale), round(value.Offset) }
	elseif kind == "Vector2" then
		return { round(value.X), round(value.Y) }
	elseif kind == "Color3" then
		return { math.floor(value.R * 255 + 0.5), math.floor(value.G * 255 + 0.5), math.floor(value.B * 255 + 0.5) }
	elseif kind == "EnumItem" then
		return value.Name
	elseif kind == "ColorSequence" then
		local result = {}
		for _, kp in value.Keypoints do
			table.insert(result, {
				round(kp.Time),
				math.floor(kp.Value.R * 255 + 0.5),
				math.floor(kp.Value.G * 255 + 0.5),
				math.floor(kp.Value.B * 255 + 0.5),
			})
		end
		return result
	elseif kind == "NumberSequence" then
		local result = {}
		for _, kp in value.Keypoints do
			table.insert(result, { round(kp.Time), round(kp.Value) })
		end
		return result
	elseif kind == "Font" then
		return { family = value.Family, weight = value.Weight.Name, style = value.Style.Name }
	elseif kind == "Rect" then
		return { round(value.Min.X), round(value.Min.Y), round(value.Max.X), round(value.Max.Y) }
	elseif kind == "number" then
		return round(value)
	elseif kind == "string" or kind == "boolean" then
		return value
	elseif type(value) == "table" and value.Name and value.__fakeEnum then
		return value.Name
	end
	return nil
end

local function node(Runtime, inst)
	local className = inst.ClassName
	local groups = CLASS_PROPS[className]
	if not groups then
		return nil
	end
	local props = {}
	for _, group in groups do
		for _, key in group do
			local ok, value = pcall(function()
				return inst[key]
			end)
			if ok and value ~= nil then
				local encoded = encode(value)
				if encoded ~= nil then
					props[key] = encoded
				end
			end
		end
	end
	-- Font / FontFace: chỉ giữ cái code đã đặt (đặt Font thì FontFace thật cũng đổi theo)
	local raw = Runtime.State[inst].Props
	if raw.FontFace == nil then
		props.FontFace = nil
	elseif raw.Font == nil then
		props.Font = nil
	end
	local result = { c = className, n = inst.Name, p = props, k = {} }
	local attrs = Runtime.State[inst].Attributes
	if attrs.Icon then
		result.icon = attrs.Icon
	end
	if attrs.ItemId then
		result.item = attrs.ItemId
	end
	if attrs.Disabled then
		result.disabled = true
	end
	local function addChildren(parent)
		for _, child in Runtime.State[parent].Children do
			if child.ClassName == "Folder" then
				addChildren(child)
			else
				local childNode = node(Runtime, child)
				if childNode then
					table.insert(result.k, childNode)
				end
			end
		end
	end
	addChildren(inst)
	return result
end

function Serialize.playerGui(Runtime, meta)
	local guis = {}
	for _, gui in Runtime.State[Runtime.PlayerGui].Children do
		if gui.ClassName == "ScreenGui" then
			local root = { c = "ScreenGui", n = gui.Name, p = {}, k = {} }
			root.p.Enabled = gui.Enabled ~= false
			root.p.DisplayOrder = gui.DisplayOrder or 0
			root.p.IgnoreGuiInset = gui.IgnoreGuiInset == true
			root.p.ZIndexBehavior = encode(gui.ZIndexBehavior) or "Sibling"
			for _, child in Runtime.State[gui].Children do
				local childNode = node(Runtime, child)
				if childNode then
					table.insert(root.k, childNode)
				end
			end
			table.insert(guis, root)
		end
	end
	return {
		viewport = meta.Viewport,
		inset = meta.Inset,
		touch = meta.Touch,
		scene = meta.Scene,
		title = meta.Title,
		guis = guis,
	}
end

return Serialize
