// Lõi bản web: bảng tra cứu dựng từ window.GAME_DATA (xuất từ src/shared) + hàm tiện ích.
// Không dùng ES module: mọi file gắn vào một biến toàn cục TTCC để mở được bằng file://.
(function (root) {
  "use strict";
  var G = (root.TTCC = root.TTCC || {});
  var D = root.GAME_DATA;
  if (!D) throw new Error("Thiếu data.js (window.GAME_DATA)");
  G.D = D;
  G.C = D.Config;

  // ===== Bảng tra cứu =====
  G.Items = {};
  G.ItemsByType = {};
  D.Items.List.forEach(function (item, index) {
    item.Order = index + 1;
    G.Items[item.Id] = item;
    (G.ItemsByType[item.Type] = G.ItemsByType[item.Type] || []).push(item);
  });
  G.Fish = {};
  G.FishByTier = {};
  D.Fish.forEach(function (fish) {
    G.Fish[fish.Id] = fish;
    (G.FishByTier[fish.Tier] = G.FishByTier[fish.Tier] || []).push(fish);
  });
  G.Recipes = {};
  D.Recipes.forEach(function (r) { G.Recipes[r.Id] = r; });
  G.Skills = {};
  D.Skills.List.forEach(function (s) { G.Skills[s.Id] = s; });
  G.Attacks = {};
  D.FishAttacks.forEach(function (a) { G.Attacks[a.Id] = a; });
  G.ZoneList = Object.keys(D.Zones).map(function (k) { return D.Zones[k]; })
    .sort(function (a, b) { return a.RequiredLevel - b.RequiredLevel; });
  G.QuestById = {};
  D.Quests.Chain.forEach(function (q, i) { q.Index = i + 1; G.QuestById[q.Id] = q; });
  D.Tutorial.forEach(function (s, i) { s.Index = i + 1; });

  // Độ hiếm theo số thứ tự 1..10 (Lua dùng mảng bắt đầu từ 1)
  G.rarity = function (tier) { return D.Rarities[tier - 1]; };
  G.isGear = function (item) {
    return item.Type === "Rod" || item.Type === "Hook" || item.Type === "Armor" || item.Type === "Charm";
  };
  G.qualityVariant = function (baseId, quality) {
    return quality <= 1 ? baseId : baseId + "_Q" + quality;
  };

  // ===== Tiện ích (giống shared/Util.luau) =====
  var U = (G.util = {});
  U.clamp = function (x, a, b) { return x < a ? a : x > b ? b : x; };
  U.deepCopy = function (v) { return v == null ? v : JSON.parse(JSON.stringify(v)); };
  U.round = function (n, decimals) {
    var m = Math.pow(10, decimals || 0);
    return Math.floor(n * m + 0.5) / m;
  };
  // 1234 -> "1.234", 1234567 -> "1,23Tr"
  U.formatNumber = function (n) {
    n = Math.floor(n || 0);
    var abs = Math.abs(n);
    if (abs >= 1e9) return (n / 1e9).toFixed(2).replace(".", ",") + "T";
    if (abs >= 1e6) return (n / 1e6).toFixed(2).replace(".", ",") + "Tr";
    var text = String(abs).replace(/\B(?=(\d{3})+(?!\d))/g, ".");
    return (n < 0 ? "-" : "") + text;
  };
  U.formatWeight = function (kg, lang) {
    if (kg >= 1000) return (kg / 1000).toFixed(2) + (lang === "en" ? " t" : " tấn");
    if (kg >= 1) return kg.toFixed(2) + " kg";
    return Math.floor(kg * 1000 + 0.5) + " g";
  };
  // string.format tối giản: %d %i %s %.Nf %0Nd %%
  U.sprintf = function (template, args) {
    var i = 0;
    return String(template).replace(/%(%|[-0]?\d*(?:\.\d+)?[disfx])/g, function (m, spec) {
      if (spec === "%") return "%";
      var v = args[i++];
      var type = spec.charAt(spec.length - 1);
      var mm = /^([-0]?)(\d*)(?:\.(\d+))?/.exec(spec);
      var flag = mm[1], width = parseInt(mm[2] || "0", 10), prec = mm[3];
      var s;
      if (type === "d" || type === "i") s = String(Math.trunc(Number(v) || 0));
      else if (type === "f") s = (Number(v) || 0).toFixed(prec === undefined ? 6 : parseInt(prec, 10));
      else if (type === "x") s = (Math.trunc(Number(v) || 0)).toString(16);
      else s = v == null ? "" : String(v);
      while (s.length < width) s = flag === "0" ? (s.charAt(0) === "-" ? "-0" + s.slice(1) : "0" + s) : flag === "-" ? s + " " : " " + s;
      return s;
    });
  };

  // Bộ sinh số ngẫu nhiên có seed (mulberry32) — để chơi tự động / kiểm thử lặp lại được
  G.makeRng = function (seed) {
    var a = (seed >>> 0) || 0x9e3779b9;
    var fn = function () {
      a = (a + 0x6d2b79f5) | 0;
      var t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
    fn.int = function (lo, hi) { return lo + Math.floor(fn() * (hi - lo + 1)); };
    return fn;
  };
})(typeof window !== "undefined" ? window : globalThis);
