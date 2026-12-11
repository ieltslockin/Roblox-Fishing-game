-- LanguageController: song ngữ Tiếng Việt / English phía client.
--   * Nút 🌐 đổi ngôn ngữ (góc trên trái) và bảng chọn ngôn ngữ ở lần đầu vào game.
--   * Dịch chữ trên ProximityPrompt (phím F) theo attribute "Interaction" (prompt do server tạo, dùng chung).
--   * Dịch chữ trong thế giới 3D: TextLabel / TextButton / TextBox có attribute "LocKey"
--     (tham số tùy chọn "LocArg1".."LocArg3"), Humanoid có attribute "LocKey" -> DisplayName.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local LanguageController = {}

local ctx
local picker
local askedThisSession = false

local PROMPT_KEYS = {
	Shop = { Action = "Common.PromptShopAction" },
	Quest = { Action = "Common.PromptQuestAction" },
	Craft = { Action = "Common.PromptCraftAction", Object = "Common.PromptCraftObject" },
	Outhouse = { Action = "Common.PromptOuthouseAction", Object = "Common.PromptOuthouseObject" },
	Wheat = { Action = "Common.PromptWheatAction", Object = "Common.PromptWheatObject" },
	Training = { Action = "Common.PromptTrainingAction", Object = "Common.PromptTrainingObject" },
	NpcPunch = { Action = "World.TamPunch" },
	NpcKick = { Action = "World.TamKick" },
	Market = { Action = "Market.PromptAction", Object = "Market.PromptObject" },
}

function LanguageController:Set(lang)
	lang = Locale.normalize(lang)
	if not lang then
		return
	end
	Locale.setCurrent(lang) -- đổi ngay trên máy, server lưu lại và gửi state mới
	Net.fireServer("SetLanguage", lang)
end

function LanguageController:Toggle()
	self:Set(if Locale.Current == "vi" then "en" else "vi")
end

-- ===== Dịch chữ trong thế giới =====
local function localizePrompt(prompt)
	local keys = PROMPT_KEYS[prompt:GetAttribute("Interaction") or ""]
	if not keys then
		return
	end
	-- ActionKey (thuộc tính phía client) cho phép đổi chữ hành động tạm thời, vd. nhà xí trống -> "Đi cầu"
	local actionKey = prompt:GetAttribute("ActionKey")
	prompt.ActionText = Locale.T(if type(actionKey) == "string" then actionKey else keys.Action)
	local facility = Config.Training.Facilities[prompt:GetAttribute("FacilityId") or ""]
	local model = prompt:FindFirstAncestorWhichIsA("Model")
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if facility then
		prompt.ObjectText = facility.Icon .. " " .. Locale.N(facility)
	elseif humanoid then
		prompt.ObjectText = humanoid.DisplayName
	elseif keys.Object then
		prompt.ObjectText = Locale.T(keys.Object)
	end
end

local function localizeInstance(instance)
	if instance:IsA("ProximityPrompt") then
		localizePrompt(instance)
		return
	end
	local key = instance:GetAttribute("LocKey")
	if type(key) ~= "string" then
		return
	end
	local args = {}
	for index = 1, 3 do
		local arg = instance:GetAttribute("LocArg" .. index)
		if arg == nil then
			break
		end
		table.insert(args, arg)
	end
	local text = Locale.T(key, table.unpack(args))
	if instance:IsA("Humanoid") then
		instance.DisplayName = text
	elseif instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
		instance.Text = text
	end
end

local function localizeWorld()
	for _, instance in workspace:GetDescendants() do
		localizeInstance(instance)
	end
end

-- ===== Bảng chọn ngôn ngữ lần đầu =====
local function buildPicker()
	picker = UIKit.window(ctx.Gui, "Common.LanguagePickTitle", 520, 230, { Popup = true })
	UIKit.label({
		TextKey = "Common.LanguagePickDesc",
		TextWrapped = true,
		TextColor3 = Theme.SubText,
		Size = UDim2.new(1, 0, 0, 40),
		Parent = picker.Content,
	})
	local row = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 60),
		Size = UDim2.new(1, 0, 0, 70),
		Parent = picker.Content,
	})
	UIKit.list(row, Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Center)
	for index, lang in Locale.Languages do
		UIKit.button({
			TextKey = if lang == "vi" then "Common.LanguageVietnamese" else "Common.LanguageEnglish",
			TextSize = 22,
			Size = UDim2.fromOffset(220, 64),
			LayoutOrder = index,
			BackgroundColor3 = Theme.Good,
			Parent = row,
		}, function()
			LanguageController:Set(lang)
			picker:Close()
		end)
	end
	-- Đóng (✕ hoặc bấm ra ngoài) cũng coi như đồng ý ngôn ngữ đang đoán
	picker.OnClose = function()
		local data = ctx.StateController:Data()
		if data and not data.Settings.LanguageChosen then
			Net.fireServer("SetLanguage", Locale.Current)
		end
	end
end

local function maybeAskLanguage()
	local data = ctx.StateController:Data()
	if askedThisSession or not data or not data.Settings or data.Settings.LanguageChosen then
		return
	end
	askedThisSession = true
	picker:Open()
end

function LanguageController:Init(context)
	ctx = context
	UIKit.button({
		Name = "LanguageButton",
		TextKey = "Common.LanguageButton",
		TextSize = 16,
		Position = UDim2.fromOffset(14, 136),
		Size = UDim2.fromOffset(76, 40),
		BackgroundColor3 = Theme.PanelLight,
		Parent = ctx.Gui,
	}, function()
		self:Toggle()
	end)
	buildPicker()
end

function LanguageController:Start()
	localizeWorld()
	workspace.DescendantAdded:Connect(localizeInstance)
	Locale.Changed:Connect(localizeWorld)
	ctx.StateController:Observe(maybeAskLanguage)
end

return LanguageController
