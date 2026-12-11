// Song ngữ vi / en. Chữ của game Roblox lấy từ GAME_DATA.Lang (shared/Lang); chữ riêng của bản web ở WEB dưới đây.
(function (root) {
  "use strict";
  var G = root.TTCC;
  var U = G.util;
  var I = (G.I18n = {});
  var WEB = {
    "Web.Title": ["Thị Trấn Câu Cá", "Fishing Town"],
    "Web.Subtitle": ["Bản thử trên trình duyệt", "Browser test build"],
    "Web.Play": ["▶ Chơi", "▶ Play"],
    "Web.Continue": ["▶ Chơi tiếp", "▶ Continue"],
    "Web.NewGame": ["Ván mới", "New game"],
    "Web.NewGameConfirm": ["Xóa tiến trình và chơi lại từ đầu?", "Erase progress and start over?"],
    "Web.TestNote": ["Bản thử offline: tiến trình lưu trên máy này. Bản chính thức trên Roblox.", "Offline test: progress is saved on this device. The full game is on Roblox."],
    "Web.Rotate": ["Xoay ngang điện thoại để chơi", "Rotate your phone to landscape"],
    "Web.PlaceDock": ["Câu cá", "Fish"],
    "Web.PlaceShop": ["Ông Tư", "Shop"],
    "Web.PlaceCraft": ["Chế tạo", "Craft"],
    "Web.PlaceFarm": ["Phân & lúa", "Farm"],
    "Web.PlaceQuest": ["Bà Năm", "Quests"],
    "Web.PlaceTraining": ["Tập", "Train"],
    "Web.PlaceCharacter": ["Nhân vật", "Hero"],
    "Web.Menu": ["Menu", "Menu"],
    "Web.TapWater": ["Chạm mặt nước để câu", "Tap the water to fish"],
    "Web.HoldToReel": ["Giữ để KÉO", "Hold to REEL"],
    "Web.Waiting": ["Chờ cá cắn…", "Waiting for a bite…"],
    "Web.TapToCancel": ["chạm để thu câu", "tap to reel in"],
    "Web.AutoGroundBait": ["Rải mồi nền…", "Throwing ground bait…"],
    "Web.AutoAttach": ["Gắn mồi…", "Attaching bait…"],
    "Web.GroundBait": ["Mồi nền", "Ground bait"],
    "Web.Bait": ["Mồi câu", "Bait"],
    "Web.None": ["Hết", "None"],
    "Web.Zone": ["Vùng", "Zone"],
    "Web.Bag": ["Giỏ", "Bag"],
    "Web.Skip": ["Bỏ qua", "Skip"],
    "Web.Go": ["📍 Đi", "📍 Go"],
    "Web.Start": ["Bắt đầu", "Start"],
    "Web.WelcomeTitle": ["Chào mừng tới Thị Trấn Câu Cá!", "Welcome to Fishing Town!"],
    "Web.WelcomeText": ["Làm theo hướng dẫn ngắn để nhận quà.", "Follow a short guide to earn gifts."],
    "Web.Save": ["💾 Lưu", "💾 Save"],
    "Web.Saved": ["Đã lưu", "Saved"],
    "Web.Export": ["⬇ Xuất file lưu", "⬇ Export save"],
    "Web.Import": ["⬆ Nhập file lưu", "⬆ Import save"],
    "Web.Imported": ["Đã nhập file lưu", "Save imported"],
    "Web.ImportBad": ["File lưu không hợp lệ", "Invalid save file"],
    "Web.ImportTampered": ["File lưu đã bị sửa tay — không nhập", "Save file was edited by hand — not imported"],
    "Web.Feedback": ["📋 Góp ý / báo lỗi", "📋 Feedback / bug"],
    "Web.FeedbackHint": ["Viết góp ý, bấm Sao chép rồi dán gửi cho chủ game (Zalo, Discord, Messenger…).", "Write your feedback, press Copy, then paste it to the game owner (Discord, Messenger…)."],
    "Web.FeedbackPlaceholder": ["Bạn thấy gì? Lỗi ở đâu? Chỗ nào khó hiểu?", "What did you notice? Any bug? Anything confusing?"],
    "Web.Copy": ["📋 Sao chép báo cáo", "📋 Copy report"],
    "Web.Copied": ["Đã sao chép! Dán gửi cho chủ game nhé.", "Copied! Paste it to the game owner."],
    "Web.CopyManual": ["Không tự sao chép được — hãy bôi đen và sao chép.", "Couldn't copy automatically — select and copy it."],
    "Web.Language": ["🌐 English", "🌐 Tiếng Việt"],
    "Web.Close": ["✕", "✕"],
    "Web.Sell": ["Bán", "Sell"],
    "Web.SellAll": ["Bán hết", "Sell all"],
    "Web.Buy": ["Mua", "Buy"],
    "Web.Owned": ["Đã có", "Owned"],
    "Web.Equip": ["Đeo", "Equip"],
    "Web.Equipped": ["Đang đeo", "Equipped"],
    "Web.Gut": ["Mổ", "Gut"],
    "Web.GutAll": ["Mổ hết", "Gut all"],
    "Web.Craft": ["Chế", "Craft"],
    "Web.Outhouse": ["Nhà xí", "Outhouse"],
    "Web.Wheat": ["Ruộng lúa", "Wheat field"],
    "Web.Ready": ["Sẵn sàng", "Ready"],
    "Web.Accept": ["Nhận", "Accept"],
    "Web.TurnIn": ["Trả", "Turn in"],
    "Web.NoQuestYet": ["Xong hướng dẫn trước đã nhé!", "Finish the guide first!"],
    "Web.Train": ["Tập", "Train"],
    "Web.Training": ["Đang tập", "Training"],
    "Web.TrainKeep": ["Ở lại đây đến khi xong (có thể để máy chạy).", "Stay here until it finishes (you can leave it running)."],
    "Web.PearlsOnlyRobux": ["💎 Ngọc trai chỉ có khi nạp Robux trên bản Roblox. Bản thử web không bán ngọc.", "💎 Pearls only come from Robux on the Roblox version. The web test does not sell pearls."],
    "Web.Victory": ["CHIẾN THẮNG!", "VICTORY!"],
    "Web.Defeat": ["GỤC NGÃ…", "DEFEATED…"],
    "Web.Escaped": ["Cá trốn mất", "The fish escaped"],
    "Web.Fled": ["Đã bỏ chạy", "You fled"],
    "Web.NewSpecies": ["Loài mới!", "New species!"],
    "Web.Dev": ["Bảng dev (chỉ để thử)", "Dev panel (testing only)"],
    "Web.DevCoins": ["+100k xu", "+100k coins"],
    "Web.DevPearls": ["+1000 ngọc (thử)", "+1000 pearls (test)"],
    "Web.DevLevel": ["+1 cấp", "+1 level"],
    "Web.DevItems": ["+mồi & thuốc", "+bait & potions"],
    "Web.DevPremium": ["Bật/tắt Premium", "Toggle Premium"],
    "Web.DevTrain": ["Xong buổi tập", "Finish training"],
    "Web.DevResetDay": ["Reset lượt tập", "Reset training day"],
    "Web.DevFight": ["Đánh cá cấp %d", "Fight tier %d fish"],
    "Web.DevHeal": ["Hồi máu", "Heal"],
    "Web.DevSpeed": ["Tốc độ x%d", "Speed x%d"],
    "Web.Version": ["Phiên bản %s", "Version %s"],
    "Web.OfficialOnly": ["Bản chính thức của Thị Trấn Câu Cá ở", "The official Fishing Town build is at"],
    "Web.OfficialOpen": ["Mở bản chính thức", "Open the official build"],
    "Web.Copyright": ["© %s %s. Bảo lưu mọi quyền.", "© %s %s. All rights reserved."],
    "Web.Stats": ["Chỉ số", "Stats"],
    "Web.Gear": ["Trang bị", "Gear"],
    "Web.ItemsTab": ["Túi đồ", "Items"],
    "Web.BagTab": ["Giỏ cá", "Fish bag"],
    "Web.Skills": ["Kỹ năng", "Skills"],
    "Web.Codex": ["Bộ sưu tập", "Codex"],
    "Web.Upgrade": ["Nâng", "Upgrade"],
    "Web.Form": ["Thức %d", "Form %d"],
    "Web.Locked": ["🔒 Cấp %d", "🔒 Lv.%d"],
    "Web.Repair": ["Sửa", "Repair"],
    "Web.Essence": ["Tinh hoa", "Essence"],
    "Web.Empty": ["Trống", "Empty"],
    "Web.Price": ["Giá", "Price"],
    "Web.Cost": ["%s xu", "%s coins"],
    "Web.Need": ["Cần", "Need"],
    "Web.HowGetGroundBait": ["Mồi nền: thu 💩 ở nhà xí + gặt 🌾 rồi chế ở Bàn Chế Tạo.", "Ground bait: get 💩 at the outhouse + harvest 🌾, then craft it."],
    "Web.HowGetBait": ["Mồi câu: mua ở tiệm Ông Tư hoặc chế từ 💩.", "Bait: buy at the shop or craft from 💩."],
    "Web.LevelReq": ["Cần cấp %d", "Needs Lv.%d"],
    "Web.Sound": ["🔊 Âm thanh", "🔊 Sound"],
    "Web.Reset": ["🗑 Xóa tiến trình", "🗑 Erase progress"],
  };
  var L = G.D.Lang;
  Object.keys(WEB).forEach(function (k) { L.vi[k] = WEB[k][0]; L.en[k] = WEB[k][1]; });

  I.lang = "vi";
  I.set = function (lang) { I.lang = lang === "en" ? "en" : "vi"; };
  I.guess = function () {
    var n = (root.navigator && (root.navigator.language || "")) || "";
    return n.toLowerCase().indexOf("vi") === 0 ? "vi" : "en";
  };
  I.has = function (key) { return L.vi[key] !== undefined; };
  // Dịch một tham số: số / chuỗi / {n: mục} / {f: mục, field} / {t: khóa, a: [...]} / {join: [...], sep}
  I.arg = function (a) {
    if (a === null || a === undefined) return "";
    if (typeof a !== "object") return a;
    if (a.n) return I.N(a.n);
    if (a.f) return I.field(a.f, a.field);
    if (a.t) return I.T.apply(null, [a.t].concat(a.a || []));
    if (a.join) return a.join.map(I.arg).join(a.sep || "");
    return "";
  };
  I.T = function (key) {
    var table = L[I.lang] || L.vi;
    var template = table[key] !== undefined ? table[key] : L.vi[key] !== undefined ? L.vi[key] : key;
    var args = Array.prototype.slice.call(arguments, 1).map(I.arg);
    return args.length ? U.sprintf(template, args) : template;
  };
  I.field = function (entry, field) {
    if (!entry) return "";
    if (I.lang === "en" && entry[field + "En"] !== undefined) return entry[field + "En"];
    return entry[field] || "";
  };
  I.N = function (entry) { return I.field(entry, "Name"); };
  I.Desc = function (entry) { return I.field(entry, "Desc"); };
  I.num = function (n) { return U.formatNumber(n); };
  I.weight = function (kg) { return U.formatWeight(kg, I.lang); };
})(typeof window !== "undefined" ? window : globalThis);
