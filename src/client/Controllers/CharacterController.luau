-- CharacterController: bảng Nhân Vật — chỉ số (cộng điểm), trang bị, kỹ năng, túi cá, bộ sưu tập.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local FishData = require(Shared.FishData)
local Formulas = require(Shared.Formulas)
local ItemData = require(Shared.ItemData)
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
local TAB_NAMES = { "Chỉ số", "Trang bị", "Kỹ năng", "Giỏ cá", "Túi đồ", "Bộ sưu tập" }

local function percent(value)
	return string.format("%.1f%%", value * 100)
end

local function statsTab(state)
	local data, derived, totals = state.Data, state.Derived, state.Totals
	UIKit.infoRow(list, 0, string.format(
		"Cấp %d  •  Kinh nghiệm %s / %s  •  Điểm chỉ số còn lại: %d\nLên cấp CHỈ bằng cách đánh chết cá phản kháng (cá càng mạnh càng nhiều kinh nghiệm).",
		data.Level,
		Util.formatNumber(data.XP),
		Util.formatNumber(state.XPToNext),
		data.StatPoints
	), if data.StatPoints > 0 then Theme.Good else Theme.SubText)

	for index, stat in Config.StatOrder do
		local info = Config.StatInfo[stat]
		local base = data.Stats[stat]
		local trained = data.Trained[stat]
		local essence = data.Essence[stat]
		local gear = totals[stat] - base - trained - essence
		local description = string.format("%s\nGốc %d • Rèn luyện %d/%d • Tinh hoa %d • Trang bị %d", info.Desc, base, trained, Config.Training.MaxPerStat, essence, gear)
		local buttons = {}
		for _, amount in { 1, 5 } do
			table.insert(buttons, {
				Text = "+" .. amount,
				Width = 60,
				Enabled = data.StatPoints >= amount,
				Color = Theme.Good,
				OnClick = function()
					Net.fireServer("AllocateStat", stat, amount)
				end,
			})
		end
		UIKit.itemRow(list, index, string.format("%s %s (%s): %d", info.Icon or "", info.Name, stat, totals[stat]), Theme.Accent, description, buttons)
	end

	local fine, perfect = Formulas.craftQualityChances(derived.Luck)
	UIKit.infoRow(list, 20, table.concat({
		string.format("⚔ Sát thương (Sức Mạnh): %s  •  Chí mạng %s", Util.formatNumber(derived.ATK), percent(derived.CritChance)),
		string.format("❤ Máu tối đa (Sinh Lực): %s  •  🛡 Giáp %d → giảm %s sát thương", Util.formatNumber(derived.MaxHP), derived.Defense, percent(derived.DamageReduction)),
		string.format("💪 Độ bền kéo cá (Bền Bỉ): %s — hết độ bền là buông cần", Util.formatNumber(derived.MaxStamina)),
		string.format("💧 Mana (Tinh Thần): %s  •  hồi %.1f/giây khi giao tranh", Util.formatNumber(derived.MaxMana), derived.ManaRegen),
		string.format("🍀 May mắn: %d (chưa tính mồi)  •  Chế tạo: Tốt %s, Hoàn Hảo %s", derived.Luck, percent(fine), percent(perfect)),
		string.format("💰 Sức Hút: giá bán cá x%.2f  •  %s cơ hội +1 nguyên liệu khi mổ cá", derived.SellMultiplier, percent(derived.GutBonusChance)),
	}, "\n"), Theme.Text)
	local training = data.Training or {}
	local limit = Formulas.trainingDailyLimit(state.Premium)
	local used = if training.Day == Formulas.dayIndex(workspace:GetServerTimeNow()) then training.Used or 0 else 0
	UIKit.infoRow(list, 21, string.format(
		"🏋 Rèn luyện hôm nay: %d / %d lần%s. Tới Phòng Gym, Võ Đường hoặc Chỗ Ngồi Thiền để tăng 2 chỉ số (+%d mỗi chỉ số, tối đa %d).",
		used,
		limit,
		if state.Premium then " (Premium)" else "",
		Config.Training.StatGain,
		Config.Training.MaxPerStat
	), Theme.SubText)
end

local function gearTab(state)
	local data = state.Data
	local order = 0
	for _, slot in ItemData.Slots do
		order += 1
		local equipped = ItemData.ById[data.Equipped[slot] or ""]
		UIKit.infoRow(list, order, string.format("%s đang dùng: %s", ItemData.SlotNames[slot], equipped and equipped.Name or "(trống)"), Theme.Accent)
		for _, item in ItemData.ByType[slot] do
			if (data.Inventory[item.Id] or 0) > 0 then
				order += 1
				local isEquipped = data.Equipped[slot] == item.Id
				local broken = slot == "Rod" and data.BrokenRods[item.Id]
				UIKit.itemRow(list, order, item.Name .. (if broken then "  (GÃY)" else ""), if broken then Theme.Bad else Theme.Text, item.Desc, {
					{
						Text = if isEquipped then "Đang dùng" else "Trang bị",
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
	UIKit.infoRow(list, order, "Mua thêm trang bị ở tiệm Ông Tư.")
end

local function skillsTab(state)
	local data, derived = state.Data, state.Derived
	UIKit.infoRow(list, 0, "Dùng kỹ năng bằng phím 1-6 khi giao tranh. Nâng cấp kỹ năng ở tiệm Ông Tư.")
	for index, skill in SkillData.List do
		local level = data.SkillLevels[skill.Id] or 1
		local locked = data.Level < skill.UnlockLevel
		local cooldown = Formulas.skillCooldown(skill, derived)
		local cutscene = if (skill.Cutscene or 0) > 0 then "  •  🎬 Cutscene" else ""
		UIKit.itemRow(
			list,
			index,
			string.format("[%d] %s %s", index, skill.Name, if locked then "🔒 cấp " .. skill.UnlockLevel else "— cấp " .. level),
			if locked then Theme.SubText else Theme.Text,
			string.format("%s\nTốn %d mana • Hồi chiêu %.1fs%s", skill.Desc, skill.ManaCost or 0, cooldown, cutscene),
			{}
		)
	end
end

local function bagTab(state)
	local data = state.Data
	UIKit.infoRow(list, 0, string.format("Giỏ cá: %d / %d con.\nBán cá ở tiệm Ông Tư để lấy xu, hoặc mổ cá ở Bàn Chế Tạo để lấy nguyên liệu (cấp nguyên liệu = độ hiếm của cá).", #data.FishBag, Config.FishBagCapacity))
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
		local value = species and Formulas.fishPrice(species, fish.Weight, state.Derived.SellMultiplier) or 0
		UIKit.itemRow(list, index, string.format("%s  [%s]", species and species.Name or "?", rarity.Name), rarity.Color, string.format("Lv.%d • %s • giá %s xu", fish.Level, Util.formatWeight(fish.Weight), Util.formatNumber(value)), {})
	end
end

-- Túi đồ: nguyên liệu, mồi, thuốc, đồ linh tinh
local ITEM_GROUPS = {
	{ Title = "Nguyên liệu thô", Types = { "Gathered" } },
	{ Title = "Nguyên liệu mổ cá", Types = { "Material" } },
	{ Title = "Mồi nền", Types = { "GroundBait" } },
	{ Title = "Mồi câu", Types = { "Bait" } },
	{ Title = "Bình máu", Types = { "Potion" } },
	{ Title = "Linh tinh", Types = { "Junk" } },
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
				table.insert(entries, string.format("%s x%s", item.Name, Util.formatNumber(count)))
			end
		end
		if #entries > 0 then
			any = true
			order += 1
			UIKit.infoRow(list, order, group.Title .. ":\n" .. table.concat(entries, "   •   "), Theme.Text)
		end
	end
	local attached = ItemData.ById[data.AttachedBait or ""]
	order += 1
	UIKit.infoRow(list, order, "Mồi đang gắn trên cần: " .. (if attached then attached.Name else "chưa có"), Theme.Accent)
	if not any then
		UIKit.infoRow(list, order + 1, "Túi đồ trống. Thu phân thải ở nhà xí, gặt lúa mì ngoài ruộng hoặc mổ cá để có nguyên liệu.")
	end
end

local function codexTab(state)
	local codex = state.Data.Codex
	local found = Util.count(codex)
	UIKit.infoRow(list, 0, string.format("Đã khám phá %d / %d loài cá.", found, #FishData.List), Theme.Accent)
	for index, species in FishData.List do
		local rarity = Rarities[species.Tier]
		local best = codex[species.Id]
		if best then
			UIKit.itemRow(list, index, string.format("%s  [%s]", species.Name, rarity.Name), rarity.Color, "Con nặng nhất: " .. Util.formatWeight(best), {})
		else
			UIKit.itemRow(list, index, "???  [" .. rarity.Name .. "]", Theme.SubText, "Chưa câu được loài này.", {})
		end
	end
end

local function render()
	if not window or not window:IsOpen() then
		return
	end
	local state = ctx.StateController.State
	if not state then
		return
	end
	local scroll = list.CanvasPosition
	UIKit.clear(list)
	local tab = tabs.Current
	if tab == "Chỉ số" then
		statsTab(state)
	elseif tab == "Trang bị" then
		gearTab(state)
	elseif tab == "Kỹ năng" then
		skillsTab(state)
	elseif tab == "Giỏ cá" then
		bagTab(state)
	elseif tab == "Túi đồ" then
		itemsTab(state)
	elseif tab == "Bộ sưu tập" then
		codexTab(state)
	end
	list.CanvasPosition = scroll
end

function CharacterController:Toggle(tabName)
	if window:IsOpen() and tabs.Current == tabName then
		window:Close()
		return
	end
	window:Open()
	tabs:Select(tabName or tabs.Current)
end

function CharacterController:Init(context)
	ctx = context
	window = UIKit.window(ctx.Gui, "👤 Nhân Vật", 740, 500)
	tabs = UIKit.tabs(window.Content, TAB_NAMES, function()
		list.CanvasPosition = Vector2.zero
		render()
	end)
	list = UIKit.scroll({ Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 1, -40), Parent = window.Content })
end

function CharacterController:Start()
	ctx.StateController.Changed:Connect(render)
end

return CharacterController
