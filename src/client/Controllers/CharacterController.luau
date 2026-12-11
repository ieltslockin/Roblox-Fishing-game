-- CharacterController: bảng Nhân Vật — chỉ số, trang bị, kỹ năng, giỏ cá, túi đồ, bộ sưu tập.
-- Tab Chỉ số: mỗi chỉ số có nút [+]. Bấm vào hiện 2 cách tăng chỉ số:
--   * Lên cấp (+điểm, tăng theo ĐƠN VỊ): cộng điểm đang có, hoặc dịch chuyển tới bãi câu (cách duy nhất để lên cấp).
--   * Rèn luyện (+%, tăng theo PHẦN TRĂM): dịch chuyển tới nơi tập gợi ý, mở sẵn cửa sổ rèn luyện với chỉ số đó.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Rarities = require(Shared.Rarities)
local SkillData = require(Shared.SkillData)
local Util = require(Shared.Util)

local UI = script.Parent.Parent:WaitForChild("UI")
local UIKit = require(UI.UIKit)
local Theme = require(UI.Theme)

local CharacterController = {}

local ctx
local window, tabs, list
local popup, popupList
local popupStat -- chỉ số đang mở trong hộp [+]

local TABS = {
	{ Id = "Stats", Key = "Character.TabStats" },
	{ Id = "Gear", Key = "Character.TabGear" },
	{ Id = "Skills", Key = "Character.TabSkills" },
	{ Id = "Bag", Key = "Character.TabBag" },
	{ Id = "Items", Key = "Character.TabItems" },
	{ Id = "Codex", Key = "Character.TabCodex" },
}
-- Tên tab cũ (tiếng Việt) vẫn dùng được với Toggle
local LEGACY_TABS = {
	["Chỉ số"] = "Stats",
	["Trang bị"] = "Gear",
	["Kỹ năng"] = "Skills",
	["Giỏ cá"] = "Bag",
	["Túi đồ"] = "Items",
	["Bộ sưu tập"] = "Codex",
}

local function percent(value)
	return string.format("%.1f%%", value * 100)
end

local function trainingToday(state)
	local training = state.Data.Training or {}
	local used = if training.Day == Formulas.dayIndex(workspace:GetServerTimeNow())
		then training.Used or 0
		else 0
	return used, Formulas.trainingDailyLimit(state.Premium)
end

-- Dòng "→ tác dụng" của từng chỉ số
local function statEffect(stat, derived)
	if stat == "STR" then
		return Locale.T("Character.EffectSTR", Util.formatNumber(derived.ATK))
	elseif stat == "VIT" then
		return Locale.T("Character.EffectVIT", Util.formatNumber(derived.MaxHP))
	elseif stat == "END" then
		return Locale.T("Character.EffectEND", Util.formatNumber(derived.MaxStamina))
	elseif stat == "INT" then
		return Locale.T("Character.EffectINT", Util.formatNumber(derived.MaxMana), derived.ManaRegen)
	elseif stat == "LUK" then
		local fine, perfect = Formulas.craftQualityChances(derived.Luck)
		return Locale.T("Character.EffectLUK", derived.Luck, percent(fine), percent(perfect))
	elseif stat == "CHA" then
		return Locale.T("Character.EffectCHA", derived.SellMultiplier, percent(derived.GutBonusChance))
	end
	return ""
end

-- ===== Hộp [+]: 2 cách tăng chỉ số =====
local function renderPopup()
	if not popup or not popup:IsOpen() or not popupStat then
		return
	end
	local state = ctx.StateController.State
	if not state then
		return
	end
	local data, derived = state.Data, state.Derived
	local stat = popupStat
	local info = Config.StatInfo[stat]
	local entry = Formulas.statBreakdown(data)[stat]
	local training = Config.Training
	local facility = training.Facilities[training.StatFacility[stat]]
	local used, limit = trainingToday(state)
	UIKit.clear(popupList)
	popup:SetTitle("Character.PopupTitle", info.Icon, Locale.N(info))

	UIKit.infoRow(
		popupList,
		0,
		Locale.T("Character.PopupCurrent", Locale.N(info), entry.Total, Locale.D(info))
			.. "\n"
			.. statEffect(stat, derived),
		Theme.Text
	)

	-- Cách 1: lên cấp (đơn vị)
	local levelButtons = {}
	for _, amount in { 1, 5 } do
		if data.StatPoints >= amount then
			table.insert(levelButtons, {
				Text = "+" .. amount,
				Width = 52,
				Color = Theme.Good,
				OnClick = function()
					Net.fireServer("AllocateStat", stat, amount)
				end,
			})
		end
	end
	table.insert(levelButtons, {
		Text = Locale.T("Teleport.GoFishing"),
		Width = 150,
		Color = Color3.fromRGB(40, 120, 190),
		OnClick = function()
			popup:Close()
			ctx.TeleportController:Go("Fishing")
		end,
	})
	UIKit.itemRow(
		popupList,
		1,
		Locale.T("Character.LevelOptionTitle", Config.StatPointsPerLevel),
		Theme.Accent,
		Locale.T("Character.LevelOptionDesc", data.StatPoints),
		levelButtons
	)

	-- Cách 2: rèn luyện (phần trăm)
	local trained = entry.Percent
	local maxed = trained >= training.MaxPercent
	UIKit.itemRow(
		popupList,
		2,
		Locale.T("Character.TrainOptionTitle", training.PercentPerSession),
		Theme.Accent,
		Locale.T(
			"Character.TrainOptionDesc",
			trained,
			training.MaxPercent,
			used,
			limit,
			facility.Icon,
			Locale.N(facility)
		),
		{
			{
				Text = if maxed
					then Locale.T("Character.TrainMaxed")
					else Locale.T("Teleport.GoTo", Locale.N(facility)),
				Width = 230,
				Enabled = not maxed,
				Color = Color3.fromRGB(140, 90, 200),
				OnClick = function()
					popup:Close()
					ctx.TeleportController:Go("Training", stat)
				end,
			},
		}
	)
end

function CharacterController:OpenStatPopup(stat)
	if not Config.StatInfo[stat] then
		return
	end
	popupStat = stat
	popup:Open()
	renderPopup()
end

-- ===== Tab Chỉ số =====
local function statsTab(state)
	local data, derived = state.Data, state.Derived
	UIKit.infoRow(
		list,
		0,
		Locale.T(
			"Character.Header",
			data.Level,
			Util.formatNumber(data.XP),
			Util.formatNumber(state.XPToNext),
			data.StatPoints
		),
		if data.StatPoints > 0 then Theme.Good else Theme.SubText
	)

	local breakdown = Formulas.statBreakdown(data)
	for index, stat in Config.StatOrder do
		local info = Config.StatInfo[stat]
		local entry = breakdown[stat]
		local description = Locale.T(
			"Character.StatBreakdown",
			entry.Base,
			entry.Essence,
			entry.Gear,
			entry.Percent
		) .. "\n" .. statEffect(stat, derived)
		local hasPoints = data.StatPoints > 0
		UIKit.itemRow(
			list,
			index,
			Locale.T("Character.StatTitle", info.Icon or "", Locale.N(info), entry.Total),
			Theme.Accent,
			description,
			{
				{
					Text = if hasPoints
						then Locale.T("Character.PlusButtonPoints", data.StatPoints)
						else Locale.T("Character.PlusButton"),
					Width = if hasPoints then 80 else 52,
					Color = Theme.Good,
					OnClick = function()
						CharacterController:OpenStatPopup(stat)
					end,
				},
			}
		)
	end

	UIKit.infoRow(
		list,
		20,
		Locale.T(
			"Character.Summary",
			Util.formatNumber(derived.ATK),
			percent(derived.CritChance),
			Util.formatNumber(derived.MaxHP),
			derived.Defense,
			percent(derived.DamageReduction),
			Util.formatNumber(derived.MaxStamina),
			Util.formatNumber(derived.MaxMana),
			derived.ManaRegen,
			derived.Luck,
			derived.SellMultiplier
		),
		Theme.Text
	)
	local used, limit = trainingToday(state)
	UIKit.infoRow(
		list,
		21,
		Locale.T("Character.TrainingToday", used, limit, if state.Premium then " (Premium)" else ""),
		Theme.SubText
	)
end

-- ===== Tab Trang bị =====
local function gearTab(state)
	local data = state.Data
	local order = 0
	for _, slot in ItemData.Slots do
		order += 1
		local equipped = ItemData.ById[data.Equipped[slot] or ""]
		local equippedName = if equipped then Locale.N(equipped) else Locale.T("Character.Empty")
		UIKit.infoRow(
			list,
			order,
			Locale.T("Character.SlotEquipped", Locale.T("Common.Slot" .. slot), equippedName),
			Theme.Accent
		)
		for _, item in ItemData.ByType[slot] do
			if (data.Inventory[item.Id] or 0) > 0 then
				order += 1
				local isEquipped = data.Equipped[slot] == item.Id
				local broken = slot == "Rod" and data.BrokenRods[item.Id]
				local title = Locale.N(item) .. (if broken then Locale.T("Character.Broken") else "")
				UIKit.itemRow(list, order, title, if broken then Theme.Bad else Theme.Text, Locale.D(item), {
					{
						Text = if isEquipped
							then Locale.T("Character.InUse")
							else Locale.T("Character.Equip"),
						Enabled = not isEquipped,
						Color = Theme.Good,
						OnClick = function()
							Net.fireServer("EquipItem", item.Id)
						end,
					},
				})
			end
		end
	end
	order += 1
	UIKit.itemRow(list, order, Locale.T("Character.BuyMore"), Theme.SubText, "", {
		{
			Text = Locale.T("Character.GoShop"),
			Width = 140,
			OnClick = function()
				ctx.TeleportController:Go("Shop")
			end,
		},
	})
end

-- ===== Tab Kỹ năng =====
local function skillsTab(state)
	local data, derived = state.Data, state.Derived
	UIKit.infoRow(list, 0, Locale.T("Character.SkillsInfo"))
	for index, skill in SkillData.List do
		local level = data.SkillLevels[skill.Id] or 1
		local locked = data.Level < skill.UnlockLevel
		local cooldown = Formulas.skillCooldown(skill, derived)
		local cutscene = if (skill.Cutscene or 0) > 0 then Locale.T("Character.SkillCutscene") else ""
		UIKit.itemRow(
			list,
			index,
			if locked
				then Locale.T("Character.SkillLocked", index, Locale.N(skill), skill.UnlockLevel)
				else Locale.T("Character.SkillLevel", index, Locale.N(skill), level),
			if locked then Theme.SubText else Theme.Text,
			Locale.T("Character.SkillDesc", Locale.D(skill), skill.ManaCost or 0, cooldown, cutscene),
			{}
		)
	end
end

-- ===== Tab Giỏ cá =====
local function bagTab(state)
	local data = state.Data
	UIKit.infoRow(list, 0, Locale.T("Character.BagInfo", #data.FishBag, Config.FishBagCapacity))
	local fishes = table.clone(data.FishBag)
	table.sort(fishes, function(a, b)
		if a.Tier ~= b.Tier then
			return a.Tier > b.Tier
		end
		return a.Weight > b.Weight
	end)
	for index, fish in fishes do
		local species = FishData.ById[fish.Species]
		local rarity = Rarities[fish.Tier]
		local value = if species
			then Formulas.fishPrice(species, fish.Weight, state.Derived.SellMultiplier)
			else 0
		UIKit.itemRow(
			list,
			index,
			Locale.T("Character.FishTitle", if species then Locale.N(species) else "?", Locale.N(rarity)),
			rarity.Color,
			Locale.T(
				"Character.FishDesc",
				fish.Level,
				Util.formatWeight(fish.Weight, Locale.Current),
				Util.formatNumber(value)
			),
			{}
		)
	end
end

-- ===== Tab Túi đồ: nguyên liệu, mồi, thuốc, đồ linh tinh =====
local ITEM_GROUPS = {
	{ Key = "Character.GroupGathered", Types = { "Gathered" } },
	{ Key = "Character.GroupMaterial", Types = { "Material" } },
	{ Key = "Character.GroupGroundBait", Types = { "GroundBait" } },
	{ Key = "Character.GroupBait", Types = { "Bait" } },
	{ Key = "Character.GroupPotion", Types = { "Potion" } },
	{ Key = "Character.GroupJunk", Types = { "Junk" } },
}

local function itemsTab(state)
	local data = state.Data
	local order = 0
	local any = false
	for _, group in ITEM_GROUPS do
		local entries = {}
		for _, item in ItemData.List do
			local count = data.Inventory[item.Id] or 0
			if count > 0 and table.find(group.Types, item.Type) then
				table.insert(
					entries,
					Locale.T("Character.ItemCount", Locale.N(item), Util.formatNumber(count))
				)
			end
		end
		if #entries > 0 then
			any = true
			order += 1
			UIKit.infoRow(
				list,
				order,
				Locale.T(group.Key) .. ":\n" .. table.concat(entries, "   •   "),
				Theme.Text
			)
		end
	end
	local attached = ItemData.ById[data.AttachedBait or ""]
	order += 1
	local attachedName = if attached then Locale.N(attached) else Locale.T("Character.NoBait")
	UIKit.infoRow(list, order, Locale.T("Character.AttachedBait", attachedName), Theme.Accent)
	if not any then
		UIKit.infoRow(list, order + 1, Locale.T("Character.ItemsEmpty"))
	end
end

-- ===== Tab Bộ sưu tập =====
local function codexTab(state)
	local codex = state.Data.Codex
	local found = Util.count(codex)
	UIKit.infoRow(list, 0, Locale.T("Character.CodexInfo", found, #FishData.List), Theme.Accent)
	for index, species in FishData.List do
		local rarity = Rarities[species.Tier]
		local best = codex[species.Id]
		if best then
			UIKit.itemRow(
				list,
				index,
				Locale.T("Character.FishTitle", Locale.N(species), Locale.N(rarity)),
				rarity.Color,
				Locale.T("Character.CodexBest", Util.formatWeight(best, Locale.Current)),
				{}
			)
		else
			UIKit.itemRow(
				list,
				index,
				Locale.T("Character.FishTitle", "???", Locale.N(rarity)),
				Theme.SubText,
				Locale.T("Character.CodexUnknown"),
				{}
			)
		end
	end
end

local RENDERERS = {
	Stats = statsTab,
	Gear = gearTab,
	Skills = skillsTab,
	Bag = bagTab,
	Items = itemsTab,
	Codex = codexTab,
}

local function render()
	renderPopup()
	if not window or not window:IsOpen() then
		return
	end
	local state = ctx.StateController.State
	if not state then
		return
	end
	local scroll = list.CanvasPosition
	UIKit.clear(list)
	RENDERERS[tabs.Current](state)
	list.CanvasPosition = scroll
end

-- tabId: "Stats" | "Gear" | "Skills" | "Bag" | "Items" | "Codex" (tên tab tiếng Việt cũ cũng được)
function CharacterController:Toggle(tabId)
	tabId = LEGACY_TABS[tabId] or tabId
	if not RENDERERS[tabId] then
		tabId = nil
	end
	if window:IsOpen() and tabs.Current == tabId then
		window:Close()
		return
	end
	window:Open()
	tabs:Select(tabId or tabs.Current)
end

function CharacterController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "Character.WindowTitle", 760, 520)
	tabs = UIKit.tabs(window.Content, TABS, function()
		list.CanvasPosition = Vector2.zero
		render()
	end)
	list = UIKit.scroll({
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		Parent = window.Content,
	})

	popup = UIKit.window(ctx.Gui, "Character.WindowTitle", 640, 340, { Popup = true })
	popupList = UIKit.scroll({ Size = UDim2.fromScale(1, 1), Parent = popup.Content })
end

function CharacterController:Start()
	ctx.StateController.Changed:Connect(render)
	Locale.Changed:Connect(render)
end

return CharacterController
