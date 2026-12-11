-- Danh sách cảnh cần chụp. Mỗi cảnh: { Name, Title, Open(ctx), Wait?, Cleanup? }.
-- ctx.Controllers.<Tên>Controller, ctx.UIKit, ctx.ItemInfo, ctx.Runtime (fireClient để giả lập sự kiện server).

local roblox = require("@lune/roblox")

local Scenes = {}

local function richScenes()
	local list = {}
	local function add(name, title, open, extra)
		local scene = { Name = name, Title = title, Open = open }
		for key, value in extra or {} do
			scene[key] = value
		end
		table.insert(list, scene)
	end

	add("hud", "HUD (màn hình chính)", function() end)
	-- Bảng mọi biểu tượng (huy hiệu + biểu tượng trần) và vài ô vật phẩm: kiểm hình vẽ thay emoji
	add("icons", "Bảng biểu tượng", function(ctx)
		local client = ctx.Runtime.ClientFolder
		local Icons = ctx.Runtime.require(client.UI.Icons)
		local ItemIcons = ctx.Runtime.require(client.UI.ItemIcons)
		local IconShapes = ctx.Runtime.require(client.UI.IconShapes)
		local Instance = ctx.Runtime.Instance
		local sheet = Instance.new("Frame")
		sheet.Name = "IconSheet"
		sheet.Size = roblox.UDim2.fromScale(1, 1)
		sheet.BackgroundColor3 = roblox.Color3.fromRGB(38, 96, 168)
		sheet.ZIndex = 50
		sheet.Parent = ctx.Runtime.PlayerGui.FishingGameUI.Root
		local grid = Instance.new("UIGridLayout")
		grid.CellSize = roblox.UDim2.fromOffset(92, 92)
		grid.CellPadding = roblox.UDim2.fromOffset(6, 6)
		grid.SortOrder = ctx.Runtime.Enum.SortOrder.LayoutOrder
		grid.Parent = sheet
		local names = table.clone(Icons.Names)
		table.insert(names, "Shoe")
		for index, name in names do
			local cell = Instance.new("Frame")
			cell.BackgroundTransparency = 1
			cell.LayoutOrder = index
			cell.ZIndex = 51
			cell.Parent = sheet
			Icons.badge(
				name,
				{
					Size = roblox.UDim2.fromOffset(46, 46),
					Position = roblox.UDim2.fromOffset(0, 4),
					ZIndex = 52,
					Parent = cell,
				}
			)
			Icons.make(
				name,
				{
					Size = roblox.UDim2.fromOffset(40, 40),
					Position = roblox.UDim2.fromOffset(50, 7),
					ZIndex = 52,
					Parent = cell,
				}
			)
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Text = name .. (if IconShapes.has(name) then "" else " ?")
			label.TextColor3 = roblox.Color3.new(1, 1, 1)
			label.TextSize = 12
			label.Font = ctx.Runtime.Enum.Font.GothamBold
			label.Position = roblox.UDim2.fromOffset(0, 56)
			label.Size = roblox.UDim2.fromOffset(92, 18)
			label.ZIndex = 52
			label.Parent = cell
		end
		for index, id in
			{
				"Rod_1",
				"Rod_7",
				"Hook_4",
				"Bait_3_Q2",
				"GroundBait_5_Q3",
				"Material_9",
				"Armor_3",
				"Charm_4",
				"Potion_Large",
				"Waste",
				"Wheat",
				"Junk_Shoe",
			}
		do
			local cell = Instance.new("Frame")
			cell.BackgroundTransparency = 1
			cell.LayoutOrder = 1000 + index
			cell.ZIndex = 51
			cell.Parent = sheet
			ItemIcons.tile(
				id,
				{
					Size = roblox.UDim2.fromOffset(84, 84),
					Count = index * 3,
					Equipped = index == 2,
					ZIndex = 52,
					Parent = cell,
				}
			)
		end
	end, {
		Cleanup = function(ctx)
			local sheet = ctx.Runtime.PlayerGui.FishingGameUI.Root:FindFirstChild("IconSheet")
			if sheet then
				sheet:Destroy()
			end
		end,
	})
	add("hud-toast", "HUD + thông báo", function(ctx)
		local hud = ctx.Controllers.HudController
		hud:Toast("Bắt được Cá Ngừ Vây Vàng 12.4 kg!", "Success")
		hud:Toast("Không đủ xu", "Error")
		hud:SetStatus("Cá cắn câu! Giữ để kéo, thả khi dây căng", ctx.UIKit.Theme.Warn)
	end)
	for _, tab in { "Stats", "Gear", "Skills", "Bag", "Items", "Codex" } do
		add("character-" .. string.lower(tab), "Nhân vật — " .. tab, function(ctx)
			ctx.Controllers.CharacterController:Toggle(tab)
		end)
	end
	add("character-statpopup", "Nhân vật — hộp tăng chỉ số", function(ctx)
		ctx.Controllers.CharacterController:Toggle("Stats")
		ctx.Runtime.step(0.5)
		ctx.Controllers.CharacterController:OpenStatPopup("STR")
	end)
	for _, tab in { "Rod", "Hook", "Gear", "Consumables", "Sell", "Essence", "Skills", "Robux" } do
		add("shop-" .. string.lower(tab), "Cửa hàng — " .. tab, function(ctx)
			ctx.Controllers.ShopController:Open(tab)
		end)
	end
	-- Chợ Ngọc: tin giả (server gửi qua remote "Market")
	local function marketItems()
		local items = {}
		for i, id in
			{ "Rod_5", "Hook_4", "Bait_3", "Material_6", "Potion_Large", "Charm_2", "Armor_3", "GroundBait_4" }
		do
			table.insert(items, {
				Id = "m" .. i,
				ItemId = id,
				Count = if i % 3 == 0 then 12 else 1,
				Price = 40 * i,
				SellerName = "NgưDân" .. i,
				Expires = os.time() + 7200,
			})
		end
		return { Items = items, Page = 1, Pages = 3, Total = 30 }
	end
	add("market-buy", "Chợ Ngọc — Mua", function(ctx)
		ctx.Controllers.MarketController:Open("Buy")
		ctx.Runtime.fireClient("Market", "Browse", marketItems())
	end)
	add("market-sell", "Chợ Ngọc — Bán", function(ctx)
		ctx.Controllers.MarketController:Open("Sell")
	end)
	add("market-mine", "Chợ Ngọc — Tin của tôi", function(ctx)
		local data = ctx.Controllers.StateController:Data()
		local now = ctx.Runtime.EpochStart
		data.Market = {
			Listings = {
				a = {
					Id = "a",
					ItemId = "Bait_3",
					Count = 10,
					Price = 120,
					Created = now,
					Expires = now + 9000,
					State = "Active",
				},
				b = {
					Id = "b",
					ItemId = "Rod_3",
					Count = 1,
					Price = 300,
					Created = now - 9,
					Expires = now - 5,
					State = "Active",
				},
			},
			Buying = {},
			History = {
				{ Kind = "Sold", ItemId = "Hook_3", Count = 1, Price = 200, Pearls = 190 },
				{ Kind = "Bought", ItemId = "Material_5", Count = 5, Price = 50, Pearls = 50 },
				{ Kind = "Expired", ItemId = "Potion_Small", Count = 3, Price = 20 },
			},
		}
		ctx.Controllers.MarketController:Open("Mine")
	end)
	add("market-sellpopup", "Chợ Ngọc — bảng đăng bán", function(ctx)
		ctx.Controllers.MarketController:Open("Sell")
		ctx.Runtime.step(0.3)
		ctx.Controllers.MarketController:OpenSell("Bait_1")
	end)
	for _, tab in { "GroundBait", "Bait", "Gut", "Materials" } do
		add("craft-" .. string.lower(tab), "Chế tạo — " .. tab, function(ctx)
			ctx.Controllers.CraftingController:Open(tab)
		end)
	end
	add("quest", "Nhiệm vụ (Bà Năm)", function(ctx)
		ctx.Controllers.QuestController:Open()
	end)
	add("training", "Rèn luyện", function(ctx)
		ctx.Controllers.TrainingController:Open("Gym", "STR")
	end)
	add("map", "Bản đồ", function(ctx)
		ctx.Controllers.TeleportController:ToggleMap()
	end)
	add("help-groundbait", "Cách lấy mồi nền", function(ctx)
		ctx.Controllers.HelpController:Show("GroundBait")
	end)
	add("help-bait", "Cách lấy mồi câu", function(ctx)
		ctx.Controllers.HelpController:Show("Bait")
	end)
	add("iteminfo", "Thông tin vật phẩm", function(ctx)
		ctx.Controllers.CharacterController:Toggle("Items")
		ctx.Runtime.step(0.5)
		local info = ctx.ItemInfo
		if info.show then
			info.show("Rod_7")
		elseif info.Show then
			info.Show("Rod_7")
		end
	end)
	add("settings", "Cài đặt", function(ctx)
		ctx.Controllers.SettingsController:Open()
	end)
	add("daily", "Quà ngày", function(ctx)
		ctx.Controllers.DailyController:Open()
	end)
	add("dev", "Bảng thử (dev)", function(ctx)
		ctx.Runtime.Player:SetAttribute("DevPanel", true)
		ctx.Runtime.step(0.2)
		local button = ctx.Runtime.PlayerGui.FishingGameUI.Root:FindFirstChild("DevButton")
		if button then
			button.Activated:Fire()
		end
	end, {
		Cleanup = function(ctx)
			ctx.Runtime.Player:SetAttribute("DevPanel", nil)
		end,
	})
	add("language", "Chọn ngôn ngữ", function(ctx)
		local controller = ctx.Controllers.LanguageController
		if controller.OpenPicker then
			controller:OpenPicker()
		end
	end)
	add("reel", "Kéo cá (mini-game)", function(ctx)
		local Shared = ctx.Runtime.Services.ReplicatedStorage.Shared
		local ReelSim = ctx.Runtime.require(Shared.ReelSim)
		local derived = ctx.Payload.Derived
		ctx.Runtime.fireClient("Fishing", "Casted", { InBubbles = true, ZoneName = "" })
		ctx.Runtime.fireClient("Fishing", "Bite", {
			SessionId = 1,
			Seed = 12345,
			Params = ReelSim.makeParams(5, derived.ReelPower, derived.TensionResist, derived.MaxStamina),
			Tier = 5,
			Fights = false,
			HookTooWeak = true,
		})
	end, {
		Wait = 2.5,
		Cleanup = function(ctx)
			ctx.Runtime.fireClient("Fishing", "Ended", { Reason = "Cancelled" })
		end,
	})
	add("combat", "Giao tranh", function(ctx)
		ctx.Runtime.fireClient("Combat", "Start", {
			SpeciesId = "Anchovy",
			FishName = "Cá Cơm",
			Tier = 6,
			Level = 22,
			MaxHP = 5400,
			Intro = 0,
			Mana = 60,
			MaxMana = 100,
			ManaRegen = 2,
			LaneSpacing = 6,
			WaterY = 0,
			FishPosition = roblox.Vector3.new(0, -2, -24),
			LeapHeight = 8,
		})
	end, {
		Wait = 1.5,
		Cleanup = function(ctx)
			ctx.Runtime.fireClient(
				"Combat",
				"End",
				{ Result = "Fled", SpeciesId = "Anchovy", FishName = "Cá Cơm" }
			)
		end,
	})
	return list
end

local function newScenes()
	return {
		-- Vào game lần đầu: bảng chọn ngôn ngữ (KeepOpen: không đóng cửa sổ đã tự mở)
		{
			Name = "new-language",
			Title = "Người chơi mới — chọn ngôn ngữ",
			Open = function() end,
			KeepOpen = true,
		},
		{
			Name = "new-welcome",
			Title = "Người chơi mới — chào mừng",
			KeepOpen = true,
			Wait = 2,
			Open = function(ctx)
				ctx.Payload.Data.Settings = { Language = "vi", LanguageChosen = true }
				ctx.UIKit.closeAllWindows()
				ctx.Runtime.fireClient("State", ctx.Payload)
			end,
		},
		{
			Name = "new-bag",
			Title = "Người chơi mới — giỏ cá rỗng",
			Open = function(ctx)
				ctx.Controllers.CharacterController:Toggle("Bag")
			end,
		},
		{
			Name = "new-gut",
			Title = "Người chơi mới — mổ cá khi giỏ rỗng",
			Open = function(ctx)
				ctx.Controllers.CraftingController:Open("Gut")
			end,
		},
		{
			Name = "new-tutorial",
			Title = "Người chơi mới — hướng dẫn bước 2",
			Wait = 2,
			Open = function(ctx)
				ctx.Payload.Data.Tutorial =
					{ Started = true, Step = 2, Progress = 0, Done = false, Skipped = false }
				ctx.Runtime.fireClient("State", ctx.Payload)
			end,
		},
	}
end

function Scenes.list(profile)
	if profile == "new" then
		return newScenes()
	end
	return richScenes()
end

return Scenes
